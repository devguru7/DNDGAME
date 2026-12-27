#!/usr/bin/env bash
# Переносит готовые картинки художника в игру: art_ready/ из ветки gpt/a1-sprites → game/assets/sprites/.
#   tools/art.sh            взять свежие с GitHub, проверить, положить и импортировать
# Запускать можно сколько угодно раз: чего у художника больше нет, того не станет и в игре. Ветку художника не трогает.
# Другая ветка — переменная ART_BRANCH, свой Godot — GODOT_BIN.
set -euo pipefail
cd "$(dirname "$0")/.."
BRANCH="${ART_BRANCH:-gpt/a1-sprites}"
INTO=game/assets/sprites
CACHE="${THIRDBELL_CACHE:-$HOME/.cache/thirdbell-4.8}"
G="${GODOT_BIN:-$CACHE/Godot_v4.8-stable_linux.x86_64}"

git fetch -q origin "+refs/heads/$BRANCH:refs/remotes/origin/$BRANCH" || echo "GitHub не отвечает, беру то, что скачано раньше" >&2
FROM="$(git rev-parse --verify -q "refs/remotes/origin/$BRANCH")" || { echo "нет ветки $BRANCH" >&2; exit 1; }
NEW="$(mktemp -d)"
trap 'rm -rf "$NEW"' EXIT
git archive "$FROM" art_ready | tar -x -C "$NEW"

# Картинка — это картинка, данные — это данные: ничего другого из чужой ветки в игру не идёт.
find "$NEW/art_ready" -type f ! -name '*.png' ! -name '*.json' -printf 'не беру: %P\n' -delete
find "$NEW/art_ready" ! -type f ! -type d -printf 'не беру: %P\n' -delete

mkdir -p "$INTO"
find "$INTO" -type f ! -name '*.import' -delete
cp -r "$NEW/art_ready/." "$INTO/"
find "$INTO" -name '*.import' | while read -r note; do [ -e "${note%.import}" ] || rm "$note"; done
find "$INTO" -type d -empty -delete
echo "взято из $BRANCH ${FROM:0:7}: $(find "$INTO" -name '*.png' | wc -l) картинок"
git status --short "$INTO" | grep -v '\.import$' | head -20 || true

if [ -x "$G" ]; then
	"$G" --headless --path game --import >/dev/null 2>&1
	echo "импорт готов; дальше: tools/t.sh test_art2d, потом tools/t.sh"
else
	echo "Godot не найден: импорт сделает tools/t.sh"
fi
