"""Open a local room: server, game master, fighter and wizard. For developers.

python3 tools/thirdbell/run_local.py                 three windows, Ctrl+C to stop
python3 tools/thirdbell/run_local.py --shots DIR     take screenshots and exit (use xvfb-run without a display)
Godot comes from GODOT_BIN or PATH.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import tempfile
import time

GAME = Path(__file__).resolve().parents[2] / "game"


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", type=int, default=7777)
    ap.add_argument("--shots", type=Path, help="save screenshots here and exit")
    args = ap.parse_args()
    godot = os.getenv("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
    if not godot:
        raise SystemExit("Set GODOT_BIN to the Godot 4.8 executable")
    tokens = {"gm": secrets.token_hex(8), "hero": secrets.token_hex(8)}
    jobs: list[subprocess.Popen] = []
    with tempfile.TemporaryDirectory(prefix="thirdbell-local-") as tmp:
        ready = Path(tmp) / "ready"
        server_args = ["--server", f"--port={args.port}", f"--ready-file={ready}"]
        if args.shots:
            args.shots.mkdir(parents=True, exist_ok=True)
            server_args.append("--scenario")
        jobs.append(subprocess.Popen([godot, "--headless", "--path", str(GAME), "--", *server_args],
                                     env=dict(os.environ, TB_ROSTER=json.dumps(tokens))))
        try:
            until = time.monotonic() + 20
            while not ready.exists():
                if time.monotonic() > until or jobs[0].poll() is not None:
                    raise SystemExit("Server did not start")
                time.sleep(0.05)
            for index, (name, role, cls) in enumerate([("gm", "gm", "fighter"), ("fighter", "hero", "fighter"),
                                                       ("wizard", "hero", "wizard")]):
                extra = ["--join", f"--port={args.port}", f"--class={cls}", f"--name={name}"]
                if args.shots:
                    extra.append(f"--shots={args.shots.resolve()}")
                window = ["--position", f"{40 + index * 90},{40 + index * 90}"]
                jobs.append(subprocess.Popen([godot, *window, "--path", str(GAME), "--", *extra],
                                             env=dict(os.environ, TB_TICKET=tokens[role])))
                time.sleep(0.4)
            deadline = time.monotonic() + 90 if args.shots else float("inf")
            while any(job.poll() is None for job in jobs[1:]) and time.monotonic() < deadline:
                time.sleep(0.2)
        except KeyboardInterrupt:
            pass
        finally:
            for job in jobs:
                if job.poll() is None:
                    job.terminate()
                    try:
                        job.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        job.kill()


if __name__ == "__main__":
    main()
