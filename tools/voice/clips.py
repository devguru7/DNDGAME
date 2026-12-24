#!/usr/bin/env python3
"""Synthesizes the phrases of the game for game/tests/voice_bench.gd. Nobody's real voice is in them.

  godot --headless --path game --script res://tests/voice_bench.gd -- plan=/folder/plan.json
  python3 tools/voice/clips.py /folder/plan.json /folder/clips [orders|formulas|talk|all]
  TB_VOICE_KIT=$PWD/dist/voice/linux/voice TB_CLIPS=/folder/clips godot --headless --path game \\
      --script res://tests/voice_bench.gd -- slice=0/4 [snr=10] [live=1]

orders: what companions are told; formulas: everything else that casts; talk: what must not.
Needs RHVoice with Russian voices (apt: rhvoice, rhvoice-russian). The clips stay out of Git.
"""
import json
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

VOICES = Path("/usr/share/RHVoice/voices")
RUSSIAN = "aleksandr aleksandr-hq anna arina artemiy elena evgeniy-rus irina mikhail pavel tatiana victoria vitaliy yuriy".split()
RATES = (92, 108, 122)  # how fast a formula is said, in percent; talk is always at 100
ORDERS = ("familiar_", "steed_", "dead_")


def main():
    plan, folder = json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2])
    wanted = sys.argv[3] if len(sys.argv) > 3 else "all"
    folder.mkdir(parents=True, exist_ok=True)
    voices = [name for name in RUSSIAN if (VOICES / name).is_dir()]
    if not voices:
        sys.exit("Нет голосов RHVoice")
    sounds, rows = {}, []
    for at, (ability, kind, text, keys) in enumerate(plan):
        sort = "talk" if ability == "" else "orders" if ability.startswith(ORDERS) else "formulas"
        if wanted not in (sort, "all"):
            continue
        for number, voice in enumerate(voices):
            if sort == "orders":
                rates = RATES
            elif sort == "formulas":
                rates = (RATES[(at + number) % 3],)
            else:  # two voices for each line and class, not the same two
                rates = (100,) if (at + number) % len(voices) < 2 else ()
            for rate in rates:
                said = text + ("." if ability and (at + number) % 2 else "!" if ability else "")
                name = sounds.setdefault((voice, rate, said), "%s-%d-%d" % (voice, rate, len(sounds)))
                rows.append([name, ability, kind, text, voice, keys])

    def speak(item):
        (voice, rate, said), name = item
        subprocess.run(["RHVoice-test", "-p", voice, "-r", str(rate), "-o", str(folder / (name + ".wav"))],
                       input=said.encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)

    with ThreadPoolExecutor(4) as pool:
        list(pool.map(speak, sounds.items()))
    rows.sort(key=lambda row: (row[2], row[5]))  # the recogniser is set up anew for every other list
    (folder / "list.json").write_text(json.dumps(rows, ensure_ascii=False))
    print("%d голосов, %d записей, %d проверок: формул %d, разговоров %d" % (
        len(voices), len(sounds), len(rows), sum(1 for row in rows if row[1]), sum(1 for row in rows if not row[1])))


main()
