extends RefCounted
## Dice or hands: how a hero does a thing in the new way of fighting. Every player picks it for each sort of deed and for oneself; the
## world, its foes and its rules are the same for all. The plan is docs/2d/HYBRID.md, whom it asks is sim/way.gd.

const DICE := "dice"
const HANDS := "hands"
## The sorts of deeds: a blow or a shot of the left button, a way out of a foe's blow, a spell, and a check with the saving throws.
const SORTS := {"attack": "Атака", "guard": "Защита", "spell": "Заклинания", "check": "Проверки"}
## Armor on top of his own for a hero who meets blows by the dice, in place of the steps he does not have to take: [up to this armor, so
## much]. Lighter armor is helped by a point more, or it would pay dearer for the dice: measured by tests/duel.gd, see docs/2d/STATUS.
const DICE_GUARD := [[14, 5], [99, 4]]
const NAMES := {DICE: "кубик", HANDS: "руками"}

## The rule of the table, for the master to set: everybody as he likes, or all of them one way.
const TABLES := {"each": "Каждый сам", DICE: "Всё кубиком", HANDS: "Всё руками"}
## What can be done the other way once: the deeds that begin with a key of the hero.
const FOR_ONCE := ["attack", "spell"]


## How this sort of thing is done now. ways: what the player has chosen, table: a key of TABLES, once: he wants the next deed the other way.
static func now(ways: Dictionary, table: String, once: bool, sort: String) -> String:
	if table != "each":
		return table
	return other(ways[sort]) if once and sort in FOR_ONCE else ways[sort]


## armor: his own, without anything raised for a moment.
static func guard(armor: int) -> int:
	for row: Array in DICE_GUARD:
		if armor <= row[0]:
			return row[1]
	return 0


static func fresh() -> Dictionary:
	var out := {}
	for sort: String in SORTS:
		out[sort] = HANDS
	return out


static func other(way: String) -> String:
	return HANDS if way == DICE else DICE


## What a file or a client brings: anything unknown in it is as it was at the beginning.
static func cleaned(from: Variant) -> Dictionary:
	var out := fresh()
	for sort: String in SORTS:
		if from is Dictionary and NAMES.has(from.get(sort)):
			out[sort] = from[sort]
	return out
