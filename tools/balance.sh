#!/usr/bin/env bash
# Партии ботов нового боя: сколько побед в финале у партий из 1–5 героев. Из корня:
#   tools/balance.sh                 средний и новичок, по 4 партии каждого размера, зёрна 1–3
#   ODDS='[[100, 90, 70], [260, 90, 100], …]' tools/balance.sh   примерить числа из core/finale.gd
#   FROM= tools/balance.sh          вся миссия, а не только финал
#   WAYS="dice hands" LEVELS=middle tools/balance.sh   одни и те же бои кубиком и руками; сами удары без партии — tests/duel.gd
#   LEVELS="skilled" SEEDS="1 2" MORE="odds=before" tools/balance.sh
# Каждый процесс — одна партия «Маяка» до конца (goal=keeper), секунд пять. Подробности — $OUT.
cd "$(dirname "$0")/.." || exit 1
G=$(ls ~/.cache/thirdbell-4.8/Godot_v4.8-stable_linux.x86_64 2>/dev/null || echo "${GODOT_BIN:-godot}")
OUT=${OUT:-${TMPDIR:-/tmp}/tb_balance.txt}; : > "$OUT"
PARTIES=${PARTIES:-"fighter paladin ranger priest fighter,wizard barbarian,priest rogue,bard paladin,warlock fighter,wizard,priest barbarian,rogue,druid monk,sorcerer,priest paladin,ranger,bard fighter,wizard,priest,rogue barbarian,warlock,druid,ranger monk,paladin,sorcerer,bard fighter,warlock,priest,ranger fighter,wizard,priest,rogue,bard barbarian,monk,druid,sorcerer,ranger paladin,warlock,priest,rogue,wizard fighter,barbarian,bard,druid,ranger"}
COPY=$(mktemp -d); trap 'rm -rf "$COPY"' EXIT; cp -r game "$COPY/"; cd "$COPY" || exit 1 # правки в игре партиям не мешают
[ -n "$ODDS" ] && sed -i "s/^\t\"new\": .*/\t\"new\": $ODDS,/" game/core/finale.gd # примерить другие числа смотрителя
one() { r=$(timeout 200 "$1" --headless --path game --script res://tests/sessions.gd -- party="$2" level="$3" seed="$4" goal=keeper from=${FROM-finale} way="$7" $5 2>&1 | grep "^SESSION\|^HANDS\|SCRIPT ERROR\|^FAIL" | tr '\n' ' '); echo "level=$3 $r" >> "$6"; }
export -f one
for w in ${WAYS:-hands}; do for l in ${LEVELS:-middle novice}; do for p in $PARTIES; do for s in ${SEEDS:-1 2 3}; do echo "$p $l $s $w"; done; done; done; done \
	| xargs -P "${JOBS:-4}" -L 1 bash -c 'one "$0" "$3" "$4" "$5" "$1" "$2" "$6"' "$G" "${MORE:-}" "$OUT"
python3 - "$OUT" <<'P'
import collections, re, sys
won, all_, time = (collections.defaultdict(int) for _ in range(3))
bad = 0
dealt, taken = collections.defaultdict(int), collections.defaultdict(int)
for row in open(sys.argv[1]):
    f = dict(re.findall(r"(\w+)=(\S+)", row))
    if "party" not in f or "way" not in f or "SCRIPT ERROR" in row: bad += 1; continue
    size, name = f["party"].count(",") + 1, f["way"] + " " + f["level"]
    for key in ((name, "все"), (name, str(size)), (name, f["party"])):
        all_[key] += 1; won[key] += f["result"] in ("slain", "surrender", "mirrors")
        time[key] += int(f["finale"][:-1]); dealt[key] += int(f["dealt"]); taken[key] += int(f["taken"])
for key in sorted(all_, key=lambda k: (k[0], k[1] != "все", len(k[1]) > 1, k[1])):
    sec = max(1, time[key])
    print("%-13s %-44s %3d%% из %d, финал %d с, в минуту: наносят %d, получают от ударов %d" % (key[0], key[1], 100 * won[key] // all_[key], all_[key], time[key] // all_[key], 60 * dealt[key] // sec, 60 * taken[key] // sec))
if bad: print("без итога:", bad)
P
