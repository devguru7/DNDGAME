"""Cross-check four public event traces from the optional cargo regression.
The self-test only validates this parser. It never writes game evidence.
"""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import sys

ACTORS = ("server", "gm", "fighter", "wizard")
STEPS = ("gm_take", "ai_resume", "rope_cut", "cargo_hit", "settled")
FIELDS = {"run", "process", "kind", "event", "tick", "hp"}

def required(ok: bool, why: str) -> None:
    if not ok:
        raise ValueError(why)

def verify(traces: dict[str, list[dict]], run: str) -> None:
    required(set(traces) == set(ACTORS), "need one stream per participant")
    expected = None
    for actor in ACTORS:
        events = traces[actor]
        required(len(events) == len(STEPS), f"{actor}: missing or duplicate record")
        sequence = []
        for i, rec in enumerate(events):
            prefix = f"{actor} line {i+1}: "
            required(type(rec) is dict and set(rec) == FIELDS, prefix + "fields")
            required(rec["run"] == run and rec["process"] == actor, prefix + "wrong run/process")
            required(rec["kind"] == STEPS[i], prefix + "wrong stage")
            required(all(type(rec[k]) is int and rec[k] >= 0 for k in ("event","tick","hp")),prefix + "bad integer")
            required(rec["hp"] == (44 if i < 3 else 32), prefix + "wrong HP")
            sequence.append((rec["event"],rec["tick"],rec["kind"],rec["hp"]))
        required(all(a[0]<b[0] and a[1]<b[1] for a,b in zip(sequence,sequence[1:])), actor+": unstable order")
        required(sequence[3][1]-sequence[2][1]==30, actor+": wrong cargo timer")
        required(sequence[4][1]-sequence[3][1]>=15, actor+": settlement too early")
        if expected is None:
            expected = sequence
        required(sequence == expected, actor+": divergent event stream")

def self_test() -> None:
    samples = {who: [dict(run="demo",process=who,kind=kind,event=1+i,tick=t,hp=h)
             for i,(kind,t,h) in enumerate(zip(STEPS,[3,5,10,40,60],[44,44,44,32,32]))] for who in ACTORS}
    verify(samples,"demo")
    import copy
    cases = [
        lambda tr: tr.pop("gm"),
        lambda tr: tr["wizard"].pop(),
        lambda tr: tr["gm"].append(tr["gm"][-1]),
        lambda tr: tr["server"][3].update(hp=20),
        lambda tr: tr["fighter"][3].update(tick=41),
        lambda tr: tr["fighter"][1].update(run="old"),
        lambda tr: tr["gm"][2].update(event=2),
        lambda tr: tr["gm"][3].update(kind="unknown"),
        lambda tr: tr["gm"][3].update(extra=1),
        lambda tr: tr["fighter"][0].update(process="server"),
        lambda tr: tr["fighter"][1].update(tick=6),
        lambda tr: tr["server"][4].update(tick=43),
    ]
    for n, mutate in enumerate(cases):
        other = copy.deepcopy(samples)
        mutate(other)
        try:
            verify(other,"demo")
        except ValueError:
            continue
        raise RuntimeError(f"bad fixture {n} was accepted")
    print("PASS validator self-test: 1 valid fixture, 12 rejected. No game session tested.")

def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("folder",type=Path,nargs="?")
    ap.add_argument("--run")
    ap.add_argument("--self-test",action="store_true")
    args = ap.parse_args()
    if args.self_test:
        if args.folder or args.run:
            ap.error("use self-test separately")
        self_test()
        return
    if not args.folder or not args.run or args.run == "demo":
        ap.error("specify a folder and --run with a fresh ID")
    results = {}
    for who in ACTORS:
        p = args.folder/(who+".jsonl")
        required(p.stat().st_size < 65536, "oversize public trace")
        results[who] = [json.loads(line) for line in p.read_text(encoding="utf-8-sig").splitlines()]
    verify(results,args.run)
    print("PASS cargo traces: four streams agree on 5 milestones. Verify process provenance separately.")
if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as e:
        sys.exit("FAIL: "+str(e))
