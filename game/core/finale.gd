extends RefCounted
## How hard the keeper of the light is for a party of one to five. The party is counted when
## the third bell starts running and stays the same until the end of the attempt.

const Combat := preload("res://core/combat.gd")

## [the keeper's health, ticks from one blow to the next, its damage in percent].
## Three blows in a round are one every 60 ticks: the wind-up of 33 has to fit in with room to step back.
const ODDS := {
	"party": [[100, 90, 70], [260, 90, 100], [390, 60, 100], [520, 60, 120], [650, 60, 120]],
	"new": [[85, 90, 60], [200, 90, 80], [320, 60, 88], [390, 60, 92], [480, 60, 95]], # in the new way of fighting: tools/balance.sh plays it, the targets are 2.10 of docs/redesign/REDESIGN_TASKS.md
	"before": [[130, 90, 100], [260, 90, 100], [390, 90, 100], [520, 90, 100], [650, 90, 100]], # up to the 0.7-p build
}
static var used := "party" # "before" brings the old finale back; the bots change it to compare the two


## What the body of the keeper gets on top of its line in C.MONSTERS.
static func odds(heroes: int, combat := Combat.OLD) -> Dictionary:
	var rows: Array = ODDS["new" if used == "party" and combat == Combat.NEW else used]
	var row: Array = rows[clampi(heroes, 1, rows.size()) - 1]
	return {"max_hp": row[0], "interval": row[1], "might": row[2]}


## A roll of damage after the might of the one who strikes, rounded down like every half.
static func blow(stats: Dictionary, rolled: int) -> int:
	return rolled * int(stats.get("might", 100)) / 100
