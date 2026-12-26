#!/usr/bin/env bash
# Тихий прогон тестов игры: в консоль только итог и то, что упало. Полный вывод идёт в файл.
#   tools/t.sh                  все наборы
#   tools/t.sh test_turns       один или несколько наборов через запятую
# Лежать должен в tools/. Свой Godot можно задать переменной GODOT_BIN.
set -u
cd "$(dirname "$0")/.." || exit 2
CACHE="${THIRDBELL_CACHE:-$HOME/.cache/thirdbell-4.8}"
G="${GODOT_BIN:-}"
if [ -z "$G" ]; then
	G="$CACHE/Godot_v4.8-stable_linux.x86_64"
	if [ ! -x "$G" ]; then
		python3 tools/thirdbell/cloud.py prepare --install >/dev/null || exit 2
		python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$G.zip" "$CACHE" || exit 2
		chmod +x "$G"
	fi
fi
LOG="${TMPDIR:-/tmp}/tb_test.log"
BAD='SCRIPT ERROR|Parse Error|^ERROR:|^FAIL'
if ! timeout 600 "$G" --headless --path game --import >"$LOG" 2>&1 || grep -qE "$BAD" "$LOG"; then
	grep -E "$BAD" "$LOG" | head -20
	echo "импорт не прошёл, полный лог: $LOG"
	exit 1
fi
only=()
[ $# -gt 0 ] && only=(-- "only=$1")
timeout 900 "$G" --headless --path game --script res://tests/run.gd "${only[@]}" >"$LOG" 2>&1
code=$?
grep -E "$BAD" "$LOG" | grep -vE '^FAILED ' | head -30
grep -qE "$BAD" "$LOG" && code=1
if [ $# -gt 0 ]; then
	grep -E '^PART ' "$LOG" # часть наборов: строки PASS игра не печатает
else
	grep -E '^(PASS game|FAILED )' "$LOG" | tail -1
	grep -qE '^PASS game checks=[1-9]' "$LOG" || code=1
fi
echo "код $code, полный лог: $LOG"
exit "$code"
