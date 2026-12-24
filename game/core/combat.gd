extends RefCounted
## The two ways of fighting. The master picks one in the room before the scene, everybody sees
## which, and it is saved with the game. A rule that differs asks the match: combat == NEW.

const OLD := "old"
const NEW := "new"

## note: what the players have to know before they agree to it, in four lines of the room at most: everything else is
## in docs/WINDOWS.txt. A key is written as the action in braces, the screen puts the player's own there.
const ALL := {
	OLD: {"name": "Старый бой", "note": ""},
	NEW: {"name": "Новый бой (в работе)", "note": "попадает прицел, а не кубик. От удара врага отойдите, отбейте его правой кнопкой или уйдите перекатом ({dodge}). Вопрос над прицелом — жмите {react}. За ход — действие, бонусное и реакция: три значка внизу, там же клавиши"},
}


## The line for the whole table.
static func title(mode: String) -> String:
	return ALL[mode]["name"] + ("" if ALL[mode]["note"] == "" else ": " + ALL[mode]["note"])


## A file from before the switch says nothing: it is the old way.
static func of_save(data: Dictionary) -> String:
	var mode := str(data.get("combat", OLD))
	return mode if ALL.has(mode) else OLD
