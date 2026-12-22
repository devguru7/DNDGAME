#!/usr/bin/env python3
"""Builds the optional "voice" folder that turns spoken Russian formulas into text.

  python3 tools/voice/build.py kit [windows|linux|all]   -> dist/voice/<system>/voice
  python3 tools/voice/build.py pack                      -> adds it to dist/ThirdBell-Windows.zip

Needs Godot 4.8 for its extension header, g++ for Linux and x86_64-w64-mingw32-g++-posix for
Windows. The recogniser and the model are downloaded once, checked by SHA-256 and kept in a
cache outside the repository. The dedicated server never gets this folder.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIST = ROOT / "dist"
CACHE = Path(os.environ.get("THIRDBELL_VOICE_CACHE", str(Path.home() / ".cache" / "thirdbell-voice"))).resolve()
SOURCE = ROOT / "native" / "voice" / "thirdbell_voice.cpp"
VOSK = "https://github.com/alphacep/vosk-api/releases/download/v0.3.45/"
MODEL = ("https://alphacephei.com/vosk/models/", "vosk-model-small-ru-0.22.zip",
         "961d5ff98a17f4aa6de69864d0aa71fa5bac682301d2b5d17a3f24c5c99a46d4")
SYSTEMS = {
    "windows": {"zip": (VOSK, "vosk-win64-0.3.45.zip", "f1dcc9cca460630f81ea8f71794f69c80bed6556d2a4e6237b5785e1d2dff34b"),
                "take": ["libvosk.dll", "libgcc_s_seh-1.dll", "libstdc++-6.dll", "libwinpthread-1.dll"],
                "bridge": "thirdbell_voice.dll",
                "compiler": ["x86_64-w64-mingw32-g++-posix", "-Wno-cast-function-type", "-static"], "libs": []},
    "linux": {"zip": (VOSK, "vosk-linux-x86_64-0.3.45.zip", "bbdc8ed85c43979f6443142889770ea95cbfbc56cffb5c5dcd73afa875c5fbb2"),
              "take": ["libvosk.so"], "bridge": "libthirdbell_voice.so",
              "compiler": ["g++", "-fPIC", "-fvisibility=hidden", "-static-libstdc++", "-static-libgcc"], "libs": ["-ldl"]},
}
EXTENSION = """[configuration]
entry_symbol="thirdbell_voice_init"
compatibility_minimum="4.8"
[libraries]
windows.x86_64="thirdbell_voice.dll"
linux.x86_64="libthirdbell_voice.so"
"""


def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def obtain(base, name, sha):
    path = CACHE / name
    if not path.is_file():
        CACHE.mkdir(parents=True, exist_ok=True)
        print("Скачивание", name, flush=True)
        part = path.with_suffix(".part")
        with urllib.request.urlopen(base + name, timeout=120) as source, open(part, "wb") as out:
            shutil.copyfileobj(source, out)
        part.replace(path)
    if digest(path) != sha:
        raise SystemExit(f"{path}: контрольная сумма не совпала. Удалите файл и повторите")
    return path


def unpack(path, folder, wanted=None):
    """Only plain files below one top folder; nothing may leave the target."""
    with zipfile.ZipFile(path) as z:
        for entry in z.infolist():
            inner = Path(*Path(entry.filename).parts[1:])
            if entry.is_dir() or not inner.parts or (wanted is not None and str(inner) not in wanted):
                continue
            target = (folder / inner).resolve()
            if folder.resolve() not in target.parents:
                raise SystemExit("Недопустимый путь в архиве: " + entry.filename)
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(entry) as source, open(target, "wb") as out:
                shutil.copyfileobj(source, out)


def kit(system):
    plan = SYSTEMS[system]
    engine = os.environ.get("GODOT", "godot")
    folder = DIST / "voice" / system / "voice"
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([engine, "--headless", "--dump-gdextension-interface"], cwd=tmp, check=True, timeout=120,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        built = Path(tmp) / plan["bridge"]
        compiler = plan["compiler"]
        subprocess.run([compiler[0], "-std=c++17", "-O2", "-Wall", "-Wextra", "-Werror", "-shared", "-s", *compiler[1:], "-I" + tmp,
                        "-o", str(built), str(SOURCE), *plan["libs"]], check=True, timeout=300)
        if folder.exists():
            shutil.rmtree(folder)
        folder.mkdir(parents=True)
        shutil.copy2(built, folder)
    unpack(obtain(*plan["zip"]), folder, plan["take"])
    unpack(obtain(*MODEL), folder / "model")
    (folder / "voice.gdextension").write_text(EXTENSION, encoding="utf-8")
    shutil.copy2(ROOT / "tools" / "voice" / "LICENSES.txt", folder)
    missing = [n for n in plan["take"] + ["model/am/final.mdl", "model/conf/model.conf"] if not (folder / n).is_file()]
    if missing:
        raise SystemExit("В комплекте не хватает: " + ", ".join(missing))
    size = sum(f.stat().st_size for f in folder.rglob("*") if f.is_file())
    print(f"Готово: {folder} ({size / 1e6:.0f} МБ)")


def pack():
    package = DIST / "ThirdBell-Windows.zip"
    folder = DIST / "voice" / "windows" / "voice"
    if not package.is_file() or not folder.is_dir():
        raise SystemExit("Сначала соберите клиент (cloud.py windows) и комплект (build.py kit windows)")
    fresh = package.with_suffix(".tmp")
    with zipfile.ZipFile(package) as old, zipfile.ZipFile(fresh, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as new:
        for entry in old.infolist():
            if not entry.filename.startswith("voice/"):
                new.writestr(entry, old.read(entry), zipfile.ZIP_DEFLATED, 9)
        for path in sorted(folder.rglob("*")):
            if path.is_file():
                new.write(path, "voice/" + path.relative_to(folder).as_posix())
    fresh.replace(package)
    print(f"Готово: {package} ({package.stat().st_size / 1e6:.0f} МБ), sha256 {digest(package)}")


if __name__ == "__main__":
    task = sys.argv[1] if len(sys.argv) > 1 else ""
    if task == "kit":
        which = sys.argv[2] if len(sys.argv) > 2 else "all"
        if which != "all" and which not in SYSTEMS:
            raise SystemExit(__doc__)
        for name in (SYSTEMS if which == "all" else [which]):
            kit(name)
    elif task == "pack":
        pack()
    else:
        raise SystemExit(__doc__)
