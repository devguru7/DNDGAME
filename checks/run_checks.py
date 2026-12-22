"""Godot 4.8 loopback probe. Python 3.10+ standard library only."""
from __future__ import annotations
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import tempfile
import time

HERE = Path(__file__).resolve().parent
BIN = os.getenv("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
if not BIN:
    raise SystemExit("Set GODOT_BIN to a Godot 4.8 console executable")
BASE = [BIN, "--headless", "--path", str(HERE/"godot"), "--no-header"]
def run(mode: str) -> None:
    with tempfile.TemporaryDirectory(prefix="tb-check-") as tmp:
        path = Path(tmp)
        jobs = []
        keys = [secrets.token_hex(24) for _ in range(6)]
        env = dict(os.environ, TB_CHECK_DIR=tmp, TB_CHECK_TLS=str(int(mode=="DTLS")))
        def spawn(role: str, **extra: str) -> None:
            log = path/f"{role}.log"
            with log.open("wb") as out:
                p = subprocess.Popen(BASE+["--log-file",str(path/f"engine_{role}.log"),"--script","res://smoke.gd"],
                    stdout=out, stderr=subprocess.STDOUT, env=dict(env, **extra))
            jobs.append((role, p, log))
        def failed(error: str) -> None:
            for name,p,log in jobs:
                print(name,p.poll(),log.read_text(encoding="utf-8", errors="replace").strip()[-900:])
            raise RuntimeError(f"{mode}: {error}")
        try:
            spawn("server", TB_CHECK_KIND="server",TB_CHECK_ROSTER=json.dumps({k:i for i,k in enumerate(keys)}))
            until = time.monotonic()+14
            ready = path/"ready"
            while not ready.exists() or not ready.stat().st_size:
                if time.monotonic()>until or jobs[0][1].poll() is not None:
                    failed("server did not start")
                time.sleep(0.025)
            for i,key in enumerate(keys):
                spawn(f"client{i}", TB_CHECK_KIND="client",TB_CHECK_TICKET=key,TB_CHECK_EXPECT=str(i))
            until = time.monotonic()+28
            while any(p.poll() is None for _,p,_ in jobs):
                if time.monotonic()>until or any(p.poll() not in (0, None) for _,p,_ in jobs):
                    failed("process failed or timed out")
                time.sleep(.03)
            for name,p,log in jobs:
                result = log.read_text(encoding="utf-8", errors="replace")
                marker = ("PASS server participants=6 casts=2 rejected=1 distinct=1 hp=35 receipts=6"
                          if name == "server" else "PASS client="+name[6:]+" result/1/17/7/16/9/35")
                if p.returncode or marker not in result or "ERROR:" in result:
                    failed("missing or invalid result from "+name)
                print(mode, result.strip().splitlines()[-1])
        finally:
            for _,p,_ in jobs:
                if p.poll() is None:
                    p.kill()
                p.wait(timeout=4)
if __name__ == "__main__":
    print(subprocess.check_output([BIN,"--version"],timeout=12,text=True).strip())
    for script, marker in [("verify.gd","PASS rules checks=35"), ("test_combat.gd","PASS combat checks=120"), ("test_tactics.gd","PASS tactics checks=29")]:
        result = subprocess.run(BASE + ["--script","res://"+script], timeout=20, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        print(result.stdout.strip())
        if result.returncode or marker not in result.stdout or "ERROR:" in result.stdout:
            raise SystemExit("Reference test failure: "+script)
    for mode in ["ENet","DTLS"]:
        run(mode)
