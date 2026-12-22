"""Third Bell: Linux x86_64, Python 3.10+, Godot 4.8 stable. No Git credentials needed."""
from __future__ import annotations
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GAME = ROOT / "game"
DIST = ROOT / "dist"
URL = "https://github.com/godotengine/godot/releases/download/4.8-stable/"
EDITOR = "Godot_v4.8-stable_linux.x86_64"
TEMPLATES = "Godot_v4.8-stable_export_templates.tpz"
CACHE = Path(os.environ.get("THIRDBELL_CACHE", str(Path.home()/".cache"/"thirdbell-4.8"))).resolve()
PACKAGES = {
    "windows": ("Windows Desktop", "ThirdBell.exe", "ThirdBell-Windows.zip", b"MZ"),
    "linux": ("Linux Server", "ThirdBellServer.x86_64", "ThirdBell-Server-Linux.zip", b"\x7fELF"),
}

def require(test, why):
    if not test:
        raise SystemExit(why)

def note(message):
    print(message, flush=True)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"],"a",encoding="utf-8") as f:
            print("- "+message, file=f)

def digest(p):
    h = hashlib.sha512()
    with p.open("rb") as f:
        for block in iter(lambda:f.read(1024*1024), b""):
            h.update(block)
    return h.hexdigest()

def obtain(filename):
    sums = {line.split()[1]:line.split()[0] for line in (HERE/"SHA512SUMS").read_text().splitlines() if line}
    expected = sums[filename]
    CACHE.mkdir(parents=True,exist_ok=True)
    path = CACHE/filename
    if path.is_file():
        require(digest(path)==expected, "Cached archive checksum mismatch: "+str(path))
        return path
    with tempfile.TemporaryDirectory(dir=CACHE) as tmp:
        part = Path(tmp)/filename
        print("Downloading",filename,flush=True)
        subprocess.run(["curl","--proto","=https","--proto-redir","=https","-fsSL","--retry","2",
                        "--connect-timeout","30","--max-time","600",URL+filename,"-o",str(part)],check=True,timeout=1050)
        require(digest(part)==expected, "Checksum mismatch: "+filename)
        part.replace(path)
    return path

def install(tmp, build):
    # Extract only the files needed into a fresh, disposable area.
    binary = tmp/"godot"
    with zipfile.ZipFile(obtain(EDITOR+".zip")) as z:
        with z.open(EDITOR) as src, binary.open("wb") as dest:
            shutil.copyfileobj(src,dest)
    binary.chmod(0o755)
    os.environ["XDG_DATA_HOME"] = str(tmp/"share")
    if build:
        dst = tmp/"share/godot/export_templates/4.8.stable"
        dst.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(obtain(TEMPLATES)) as z:
            for name in z.namelist():
                if re.fullmatch(r"templates/(windows_(release|debug)_x86_64(_console)?\.exe|linux_(release|debug)\.x86_64|version\.txt)",name):
                    with z.open(name) as src, (dst/Path(name).name).open("wb") as out:
                        shutil.copyfileobj(src,out)
        for name in ["windows_release_x86_64.exe","linux_release.x86_64"]:
            require((dst/name).is_file(),"Missing template: "+name)
    return str(binary)

def run(*args, marker=None):
    cmd = list(map(str,args))
    print("+",*cmd,flush=True)
    result = subprocess.run(cmd,cwd=ROOT,text=True,errors="replace",stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT,timeout=240)
    print(result.stdout,flush=True)
    bad = re.search(r"\b(?:SCRIPT ERROR|ERROR|Parse Error):",result.stdout)
    require(not result.returncode and not bad, "Command failed (see above)")
    if marker:
        require(re.search(marker,result.stdout,re.MULTILINE),"Expected success message missing: "+marker)

def package(engine, target, tmp):
    profile, exe, filename, magic = PACKAGES[target]
    folder = tmp/target
    folder.mkdir()
    binary = folder/exe
    run(*engine, "--export-release", profile, binary)
    require(binary.is_file(),"Missing executable: "+exe)
    with binary.open("rb") as f:
        require(f.read(len(magic))==magic,"Unexpected executable format")
    pck = binary.with_suffix(".pck")
    require(pck.is_file() and pck.stat().st_size > 0, "Expected separate PCK: "+str(pck))
    if target=="linux":
        binary.chmod(0o755)
    # The original prototype uses GDScript. Explicitly review additions before extending this allowlist.
    allow = {binary.name,pck.name}
    if target=="windows":
        allow |= {"ThirdBell.console.exe","libEGL.dll","libGLESv2.dll","D3D12Core.dll","dxil.dll","WinPixEventRuntime.dll"}
    for f in folder.iterdir():
        require(f.is_file() and not f.is_symlink() and f.name in allow, "Review unexpected export file: "+f.name)
    for source in [ROOT/"docs/THIRD_PARTY_NOTICES.txt", ROOT/"docs"/("WINDOWS.txt" if target=="windows" else "LINUX-SERVER.txt")]:
        require(source.is_file() and not source.is_symlink() and source.stat().st_size>0,"Missing documentation: "+str(source))
        shutil.copyfile(source,folder/source.name)
    revision = os.getenv("GITHUB_SHA","local")
    (folder/"BUILD.txt").write_text("Third Bell\nGodot 4.8.stable\n"+revision+"\n",encoding="utf-8")
    output = tmp/filename
    with zipfile.ZipFile(output,"w",zipfile.ZIP_DEFLATED,compresslevel=5) as z:
        for f in sorted(folder.iterdir()):
            z.write(f,f.name)
    with zipfile.ZipFile(output) as z:
        require(z.testzip() is None,"ZIP validation failed")
    return output

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("target",choices=["check","windows","both","prepare","prepare-all"])
    ap.add_argument("--install",action="store_true",help="Use official Linux downloads, also accepts a verified offline cache")
    arg = ap.parse_args()
    if arg.target in ("prepare","prepare-all"):
        obtain(EDITOR+".zip")
        if arg.target=="prepare-all":
            obtain(TEMPLATES)
        note("Verified download cache ready. No tests or exports run.")
        return
    build = arg.target!="check"
    project = (GAME/"project.godot").is_file()
    if not project and (GAME.exists() or build):
        raise SystemExit("Missing game/project.godot. The reference project cannot be exported as the game.")
    with tempfile.TemporaryDirectory(prefix="thirdbell-") as work:
        tmp = Path(work)
        binary = install(tmp,build) if arg.install else os.getenv("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
        require(binary,"Set GODOT_BIN or use --install on Linux x86_64")
        os.environ["GODOT_BIN"] = binary
        run(binary,"--version",marker=r"^4\.8\.stable(?:\.|$)")
        run(sys.executable,"checks/run_checks.py")
        run(sys.executable,"checks/check_scene.py","--self-test")
        note("Reference checks passed (isolated rules, tactics and loopback).")
        if not project:
            note("No game yet. Game tests and exports were NOT run.")
            return
        engine = [binary,"--headless","--path",GAME]
        require((GAME/"tests/run.gd").is_file(),"Missing game/tests/run.gd")
        run(*engine,"--import")
        run(*engine,"--script","res://tests/run.gd",marker=r"^PASS game checks=[1-9][0-9]*\s*$")
        note("Game test entry point passed. Review its coverage separately.")
        if not build:
            return
        require((GAME/"export_presets.cfg").is_file(),"Missing game/export_presets.cfg")
        require(not DIST.is_symlink(),"dist must be a regular directory")
        targets = ["windows","linux"] if arg.target=="both" else ["windows"]
        exports = [package(engine,t,tmp) for t in targets]
        DIST.mkdir(exist_ok=True)
        for out in exports:
            with tempfile.TemporaryDirectory(dir=DIST) as stage:
                path = Path(stage)/out.name
                shutil.copyfile(out,path)
                path.replace(DIST/out.name)
            note("Created "+out.name+". Runtime on the target OS requires separate verification.")

if __name__ == "__main__":
    main()
