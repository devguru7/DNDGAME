extends RefCounted
## What heroes strike with: every weapon in a hero's hand and every spell of the left button,
## one line each. The server takes its numbers from here and the screen its words, so a new
## weapon or another number is a change in this file only. Monsters have C.MONSTERS, beasts
## core/forms.gd, companions core/pets.gd. The later beams of a warlock are in core/pact.gd.

const C := preload("res://core/config.gd")

## name: what the log and the panel call it. dice: [count, sides, bonus]; the bonus is the
## ability of the class that carries it. two: the die when both hands hold it. harm: the type;
## "" is chosen by the hero. every: ticks until the next blow; none, if it only strikes at the
## back of whoever leaves. near, far: metres without disadvantage and at all; without far it
## is an arm's length (C.REACH). to_hit: instead of the attack bonus of the class. mastery:
## see MASTERIES. The keys of real weapons are those of Items.ARMS.
const ALL := {
	"longsword": {"name": "Меч", "dice": [1, 8, 4], "two": 10, "harm": "slashing", "every": C.SWORD_INTERVAL, "mastery": "sap"},
	"greataxe": {"name": "Секира", "dice": [1, 12, 4], "harm": "slashing", "every": C.AXE_INTERVAL, "mastery": "cleave"},
	"handaxe": {"name": "Топорик", "dice": [1, 6, 4], "harm": "slashing", "every": C.AXE_INTERVAL, "near": 6.0, "far": 18.0, "mastery": "vex"},
	"shortsword": {"name": "Короткий меч", "dice": [1, 6, 4], "harm": "piercing", "every": C.ROGUE_INTERVAL, "mastery": "vex"},
	"scimitar": {"name": "Скимитар", "dice": [1, 6, 4], "harm": "slashing", "every": C.RANGER_INTERVAL, "mastery": "nick"}, # sets the pace of the ranger's pair
	"mace": {"name": "Булава", "dice": [1, 6, 0], "harm": "bludgeoning"},
	"staff": {"name": "Посох", "dice": [1, 6, 0], "harm": "bludgeoning", "to_hit": 3}, # a druid's own strength, not the wisdom of the spells
	"shillelagh": {"name": "Посох", "dice": [1, 10, 4], "harm": "force", "every": C.DRUID_INTERVAL}, # the same staff under the spell
	"dagger": {"name": "Кинжал", "dice": [1, 4, 2], "harm": "piercing", "every": C.ROGUE_INTERVAL},
	"thrown_dagger": {"name": "Брошенный кинжал", "dice": [1, C.FIST_DIE, 4], "harm": "piercing", "every": C.MONK_INTERVAL, "near": 6.0, "far": 18.0},
	"fist": {"name": "Удар", "dice": [1, C.FIST_DIE, 4], "harm": "bludgeoning", "every": C.MONK_INTERVAL}, # which limb it is: Monk.MOVES
	"pact": {"name": "Клинок договора", "dice": [1, 8, C.WARLOCK_CHARISMA], "harm": "", "every": C.SWORD_INTERVAL},
	"shortbow": {"name": "Лук", "dice": [1, 6, 4], "harm": "piercing", "every": C.ROGUE_INTERVAL, "near": 24.0, "far": 96.0, "mastery": "vex"},
	"longbow": {"name": "Длинный лук", "dice": [1, 8, 4], "harm": "piercing", "every": C.RANGER_INTERVAL, "near": 45.0, "far": 180.0, "mastery": "slow"},
	"fire_bolt": {"name": "Огненный снаряд", "dice": [2, 10, 0], "harm": "fire", "every": C.FIREBOLT_INTERVAL, "far": 36.0},
	"sacred_flame": {"name": "Священное пламя", "dice": [2, 8, 0], "harm": "radiant", "every": C.PRIEST_INTERVAL, "far": 18.0},
	"starry_wisp": {"name": "Звёздный огонёк", "dice": [2, 8, 0], "harm": "radiant", "every": C.DRUID_INTERVAL, "far": 18.0},
	"sorcerous_burst": {"name": "Вспышка силы", "dice": [2, 8, 0], "harm": "", "every": C.SORCERER_INTERVAL, "far": 36.0},
	"eldritch_blast": {"name": "Мистический заряд", "dice": [1, 10, 0], "harm": "force", "every": C.WARLOCK_INTERVAL, "far": C.BLAST_RANGE, "beams": 2},
	"vicious_mockery": {"name": "Злая насмешка", "dice": [2, 6, 0], "harm": "psychic", "every": C.BARD_INTERVAL, "far": C.BARD_RANGE},
}
## What a hit adds. sap: the target's next attack goes wrong. vex: the next one at it goes
## better. cleave: on into a second foe. nick: the other hand strikes too. slow: it limps.
const MASTERIES := ["sap", "vex", "cleave", "nick", "slow"]
## What strikes at whoever walks out of reach. A druid in a hide uses its teeth, core/forms.gd.
const CHASE := {
	"fighter": "longsword", "paladin": "longsword", "barbarian": "greataxe", "rogue": "shortsword", "ranger": "scimitar", "priest": "mace",
	"bard": "dagger", "druid": "staff", "monk": "fist", "warlock": "pact",
}
## The plain weapon a caster has about them, for True Strike.
const SIDEARM := {"bard": "dagger", "sorcerer": "dagger", "warlock": "dagger", "wizard": "staff"}


## The die of one blow. The fighter's sword alone gains by a second hand.
static func sides(key: String, two_hands := false) -> int:
	return int(ALL[key]["two"]) if two_hands else int(ALL[key]["dice"][1])


static func masters(key: String, mastery: String) -> bool:
	return ALL[key].get("mastery", "") == mastery


## "1d8+4" for the screen.
static func text(key: String) -> String:
	var dice: Array = ALL[key]["dice"]
	return "%dd%d" % [dice[0], dice[1]] + ("+%d" % dice[2] if dice[2] != 0 else "")


## Problems in the table itself; an empty list means it is sound.
static func faults(table: Dictionary = ALL) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in table:
		var arm: Dictionary = table[key]
		if str(arm.get("name", "")) == "" or not arm.has("harm"):
			out.append("%s: нет названия или вида урона" % key)
		var dice: Array = arm.get("dice", [])
		if dice.size() != 3 or int(dice[0]) < 1 or int(dice[1]) < 4 or int(dice[2]) < 0:
			out.append("%s: кости не [сколько, граней, прибавка]" % key)
		elif arm.has("two") and int(arm["two"]) <= int(dice[1]):
			out.append("%s: двумя руками не сильнее" % key)
		if arm.has("near") and float(arm["near"]) >= float(arm.get("far", 0.0)):
			out.append("%s: ближняя дальность не меньше дальней" % key)
		if int(arm.get("every", 1)) < 1 or not arm.has("every") and key not in CHASE.values():
			out.append("%s: нет перерыва между ударами" % key)
		if arm.has("mastery") and arm["mastery"] not in MASTERIES:
			out.append("%s: нет такого свойства" % key)
	for holders: Dictionary in [CHASE, SIDEARM]:
		for kind: String in holders:
			if not C.HEROES.has(kind) or not table.has(holders[kind]):
				out.append("%s: нет класса или оружия %s" % [kind, holders[kind]])
			elif table[holders[kind]].has("far"):
				out.append("%s: %s не для ближнего боя" % [kind, holders[kind]])
	return out
