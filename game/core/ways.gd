extends RefCounted
## Dice or hands: how a hero does a thing in the new way of fighting. Every player picks it for each sort of deed and for oneself; the
## world, its foes and its rules are the same for all. The plan is docs/2d/HYBRID.md, whom it asks is sim/way.gd.

const DICE := "dice"
const HANDS := "hands"
## The sorts of deeds: a blow or a shot of the left button, a way out of a foe's blow, a spell, and a check with the saving throws.
const SORTS := {"attack": "Атака", "guard": "Защита", "spell": "Заклинания", "check": "Проверки"}
## Armor on top of his own for a hero who meets blows by the dice: it stands for the steps he does not have to take. By the bots, see docs/2d/STATUS.
const DICE_GUARD := 4
const NAMES := {DICE: "кубик", HANDS: "руками"}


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
