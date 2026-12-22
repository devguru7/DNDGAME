"""Play a whole session against the unpacked Linux server package.

python3 tools/thirdbell/package_check.py [--zip dist/ThirdBell-Server-Linux.zip] [--bad-network]

The ZIP is unpacked into a folder with Cyrillic letters and spaces. Six clients run from
the source project and connect with the invitations the packaged server wrote. Half way
the server process is killed and started again, and the game continues from the save.
--bad-network puts a relay between them: 100 ms each way and 2 % loss.
This is one machine: it says nothing about the internet, Wi-Fi or Windows.
"""
from __future__ import annotations
import argparse
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import zipfile

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"


def start_server(binary: Path, data: Path, port: int, log: Path) -> subprocess.Popen:
    handle = log.open("ab")
    process = subprocess.Popen([str(binary), "--headless", "--", "--server", f"--port={port}",
                                "--public-address=127.0.0.1", f"--data={data}"],
                               cwd=binary.parent, stdout=handle, stderr=subprocess.STDOUT)
    ready = data / "invite-heroes.txt"
    deadline = time.time() + 30
    while time.time() < deadline:
        if process.poll() is not None:
            raise SystemExit(f"The server stopped at start, see {log}")
        if ready.exists() and b"DTLS" in log.read_bytes():
            time.sleep(1)
            return process
        time.sleep(0.2)
    process.kill()
    raise SystemExit("The server did not become ready")


def party(godot: str, part: int, data: Path, extra: list[str]) -> bool:
    command = [godot, "--headless", "--no-header", "--path", str(GAME), "--script", "res://tests/party.gd",
               "--", f"--part={part}", f"--data={data}", *extra]
    result = subprocess.run(command, capture_output=True, text=True, timeout=420)
    for line in result.stdout.splitlines():
        if line.startswith("PARTY") or line.startswith(("saved:", "loaded:")):
            print("  " + line)
    errors = [line for line in (result.stdout + result.stderr).splitlines() if "SCRIPT ERROR" in line]
    for line in errors[:5]:
        print("  " + line)
    return result.returncode == 0 and not errors and f"PARTY PASS part={part}" in result.stdout


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--zip", type=Path, default=ROOT / "dist" / "ThirdBell-Server-Linux.zip")
    ap.add_argument("--port", type=int, default=7841)
    ap.add_argument("--bad-network", action="store_true")
    args = ap.parse_args()
    godot = os.getenv("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
    if not godot:
        raise SystemExit("Set GODOT_BIN to the Godot 4.8 executable")
    if not args.zip.is_file():
        raise SystemExit(f"No package: {args.zip}. Build it with tools/thirdbell/cloud.py both")

    with tempfile.TemporaryDirectory(prefix="thirdbell-") as temporary:
        base = Path(temporary) / "Проверка сборки" / "сервер игры"
        data = Path(temporary) / "Проверка сборки" / "данные сервера"
        base.mkdir(parents=True)
        with zipfile.ZipFile(args.zip) as archive:
            archive.extractall(base)
        binary = base / "ThirdBellServer.x86_64"
        binary.chmod(0o755)
        print(f"Unpacked {args.zip.name}: {(base / 'BUILD.txt').read_text().split()[-1]}")
        log = Path(temporary) / "server.log"
        jobs: list[subprocess.Popen] = []
        try:
            extra: list[str] = []
            if args.bad_network:
                relay_ready = Path(temporary) / "relay-ready"
                jobs.append(subprocess.Popen([godot, "--headless", "--no-header", "--path", str(GAME), "--script",
                                              "res://tests/udp_proxy.gd", "--", f"--listen={args.port + 1}",
                                              f"--target={args.port}", "--delay=100", "--loss=2",
                                              f"--ready-file={relay_ready}"], stdout=subprocess.DEVNULL))
                extra = [f"--port={args.port + 1}"]
                print("Through a relay: 100 ms each way, 2 % loss")
            server = start_server(binary, data, args.port, log)
            jobs.append(server)
            first = party(godot, 1, data, extra)
            # A crash, not a polite shutdown: only what was already written survives.
            server.send_signal(signal.SIGKILL)
            server.wait()
            print("  the server process was killed")
            second = False
            if first:
                (data / "invite-heroes.txt").unlink()
                jobs.append(start_server(binary, data, args.port, log))
                second = party(godot, 2, data, extra)
            text = log.read_text(errors="replace")
            clean = "ERROR" not in text
            secret = (data / "codes.json").read_text() if (data / "codes.json").exists() else ""
            leaked = any(code in text for code in secret.replace('"', " ").split() if len(code) == 16)
            print(f"Server log: {'no errors' if clean else 'ERRORS'}, {'codes LEAKED' if leaked else 'no invitation codes'}")
            if not clean:
                print(text)
        finally:
            for job in jobs:
                if job.poll() is None:
                    job.kill()
                    job.wait()
        if not (first and second and clean and not leaked):
            sys.exit("PACKAGE CHECK FAILED")
        print("PASS package session: lobby, mission, save, server restart, load, finale, replay")


if __name__ == "__main__":
    main()
