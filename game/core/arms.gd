extends RefCounted
## What heroes strike with: every weapon in a hero's hand and every spell of the left button,
## one line each. The server takes its numbers from here and the screen its words, so a new
## weapon or another number is a change in this file only. Monsters have C.MONSTERS, beasts
## core/forms.gd, companions core/pets.gd. The later beams of a warlock are in core/pact.gd.

const C := preload("res://core/config.gd")
const Skills := preload("res://core/skills.gd")

## name: what the log and the panel call it. dice: [count, sides, bonus]; the bonus is the
## ability of the class that carries it. two: the die when both hands hold it. harm: the type;
## "" is chosen by the hero. every: ticks until the next blow; none, if it only strikes at the
## back of whoever leaves. near, far: metres without disadvantage and at all; without far it
## is an arm's length (C.REACH). to_hit: instead of the attack bonus of the class. mastery:
## see MASTERIES. by: the abilities a weapon goes by, the better one counts; a line without it
## is a spell and is said aloud. as: the weapon whose magic things fit this one, if not its
## own. bare: a hand, there is no weapon to enchant. arrow: it looses arrows. save: the target
## saves by this instead of an attack roll.
## weight: "light" or "heavy", for the small games, core/games/ease.gd. slip: what comes of a blow whose game went wrong, besides its
## being weak: [what waits, ticks, the words], docs/2d/DIFFICULTY.md; SLIPS says what may wait.
## Everybody asks for a weapon by its key; the name is only for the eyes.
const ALL := {
	"longsword": {"name": "Меч", "dice": [1, 8, 4], "two": 10, "harm": "slashing", "by": ["str"], "every": C.SWORD_INTERVAL, "mastery": "sap", "slip": ["block", 3, "клинок увело"]},
	"greataxe": {"name": "Секира", "dice": [1, 12, 4], "harm": "slashing", "by": ["str"], "every": C.AXE_INTERVAL, "mastery": "cleave", "weight": "heavy", "slip": ["roll", 30, "лезвие застряло"]},
	"handaxe": {"name": "Топорик", "dice": [1, 6, 4], "harm": "slashing", "by": ["str"], "every": C.AXE_INTERVAL, "near": 6.0, "far": 18.0, "mastery": "vex", "weight": "light", "slip": ["", 0, "удар обухом"]},
	"shortsword": {"name": "Короткий меч", "dice": [1, 6, 4], "harm": "piercing", "by": ["str", "dex"], "every": C.ROGUE_INTERVAL, "mastery": "vex", "weight": "light", "slip": ["roll", 15, "провалился вперёд"]},
	"scimitar": {"name": "Скимитар", "dice": [1, 6, 4], "harm": "slashing", "by": ["str", "dex"], "every": C.RANGER_INTERVAL, "mastery": "nick", "weight": "light", "slip": ["", 0, "второй клинок мимо"]}, # sets the pace of the ranger's pair
	"mace": {"name": "Булава", "dice": [1, 6, 0], "harm": "bludgeoning", "by": ["str"], "slip": ["block", 30, "рука звенит"]},
	"staff": {"name": "Посох", "dice": [1, 6, 0], "harm": "bludgeoning", "by": ["str"], "to_hit": 3, "slip": ["", 0, "не тем концом"]}, # a druid's own strength, not the wisdom of the spells
	"shillelagh": {"name": "Посох", "dice": [1, 10, 4], "harm": "force", "by": ["str"], "as": "staff", "every": C.DRUID_INTERVAL, "slip": ["", 0, "не тем концом"]}, # the same staff under the spell
	"dagger": {"name": "Кинжал", "dice": [1, 4, 2], "harm": "piercing", "by": ["str", "dex"], "every": C.ROGUE_INTERVAL, "weight": "light", "slip": ["attack", 30, "клинок выскальзывает"]},
	"thrown_dagger": {"name": "Брошенный кинжал", "dice": [1, C.FIST_DIE, 4], "harm": "piercing", "by": ["str", "dex"], "as": "dagger", "every": C.MONK_INTERVAL, "near": 6.0, "far": 18.0, "weight": "light", "slip": ["", 0, "царапнул"]},
	"fist": {"name": "Удар", "dice": [1, C.FIST_DIE, 4], "harm": "bludgeoning", "by": ["str", "dex"], "bare": true, "every": C.MONK_INTERVAL, "weight": "light", "slip": ["", 0, "дошёл один удар"]}, # which limb it is: Monk.MOVES
	"pact": {"name": "Клинок договора", "dice": [1, 8, C.WARLOCK_CHARISMA], "harm": "", "by": ["cha"], "every": C.SWORD_INTERVAL, "slip": ["attack", 30, "клинок мигнул"]},
	"shortbow": {"name": "Лук", "dice": [1, 6, 4], "harm": "piercing", "by": ["dex"], "arrow": true, "every": C.ROGUE_INTERVAL, "near": 24.0, "far": 96.0, "mastery": "vex", "weight": "light", "slip": ["arrow", 0, "тетива хлестнула, стрела у ног"]},
	"longbow": {"name": "Длинный лук", "dice": [1, 8, 4], "harm": "piercing", "by": ["dex"], "arrow": true, "every": C.RANGER_INTERVAL, "near": 45.0, "far": 180.0, "mastery": "slow", "weight": "heavy", "slip": ["arrow", 0, "стрела в землю"]},
	"fire_bolt": {"name": "Огненный снаряд", "dice": [2, 10, 0], "harm": "fire", "every": C.FIREBOLT_INTERVAL, "far": 36.0},
	"sacred_flame": {"name": "Священное пламя", "dice": [2, 8, 0], "harm": "radiant", "save": "dex", "every": C.PRIEST_INTERVAL, "far": 18.0},
	"starry_wisp": {"name": "Звёздный огонёк", "dice": [2, 8, 0], "harm": "radiant", "every": C.DRUID_INTERVAL, "far": 18.0},
	"sorcerous_burst": {"name": "Вспышка силы", "dice": [2, 8, 0], "harm": "", "every": C.SORCERER_INTERVAL, "far": 36.0},
	"eldritch_blast": {"name": "Мистический заряд", "dice": [1, 10, 0], "harm": "force", "every": C.WARLOCK_INTERVAL, "far": C.BLAST_RANGE, "beams": 2},
	"vicious_mockery": {"name": "Злая насмешка", "dice": [2, 6, 0], "harm": "psychic", "save": "wis", "every": C.BARD_INTERVAL, "far": C.BARD_RANGE},
}
## What a hit adds. sap: the target's next attack goes wrong. vex: the next one at it goes
## better. cleave: on into a second foe. nick: the other hand strikes too. slow: it limps.
const MASTERIES := ["sap", "vex", "cleave", "nick", "slow"]
const SLIPS := ["", "block", "roll", "attack", "arrow"] # nothing more, no block, no roll and no dash, no blow; the arrow lies at the feet
const ABILITIES := ["str", "dex", "con", "int", "wis", "cha"]
## What the left button strikes with. Where the hands may hold one thing or another,
## Actor.weapon says which; a ranger's takes the blade to whatever is at arm's length.
const LEFT := {
	"fighter": "longsword", "paladin": "longsword", "barbarian": "greataxe", "monk": "fist", "wizard": "fire_bolt", "priest": "sacred_flame",
	"bard": "vicious_mockery", "druid": "starry_wisp", "sorcerer": "sorcerous_burst",
	"rogue": {"bow": "shortbow", "sword": "shortsword"}, "ranger": {"bow": "longbow", "sword": "scimitar"},
	"warlock": {"beam": "eldritch_blast", "blade": "pact", "flame": "sacred_flame", "mock": "vicious_mockery"},
}
## What strikes at whoever walks out of reach. A druid in a hide uses its teeth, core/forms.gd.
const CHASE := {
	"fighter": "longsword", "paladin": "longsword", "barbarian": "greataxe", "rogue": "shortsword", "ranger": "scimitar", "priest": "mace",
	"bard": "dagger", "druid": "staff", "monk": "fist", "warlock": "pact",
}
## What a blow is met with by whoever has a bow or a spell in hand, or nothing that strikes; the others meet it with
## what the left button strikes with.
const GUARD := {
	"rogue": "shortsword", "priest": "mace", "bard": "dagger", "druid": "staff", "warlock": "dagger", "wizard": "staff", "sorcerer": "dagger",
}
## The plain weapon a caster has about them, for True Strike.
const SIDEARM := {"bard": "dagger", "sorcerer": "dagger", "warlock": "dagger", "wizard": "staff"}


## The key of what the left button of this class does now. A beast has its teeth, core/forms.gd.
static func left(kind: String, weapon: String) -> String:
	var held: Variant = LEFT.get(kind, "")
	return str(held.get(weapon, "")) if held is Dictionary else str(held)


## The key of what strikes at whoever walks away; "" when there is nothing, or something else is drawn.
static func chase(kind: String, weapon: String) -> String:
	var key: String = CHASE.get(kind, "")
	return "" if LEFT.get(kind) is Dictionary and left(kind, weapon) != key else key


## The key of what this hero strikes a rope or a lock with at arm's length: a bard keeps a dagger
## for a lock, a ranger puts the bow away. "" when the left button shoots or speaks there, or the
## blade cannot cut hemp. A beast has its own, core/forms.gd.
static func at_thing(kind: String, weapon: String, rope: bool) -> String:
	var key: String = {"bard": "dagger", "ranger": left("ranger", "sword")}.get(kind, left(kind, weapon))
	return "" if key == "" or ALL[key].has("far") or rope and not cuts(key) else key


## A weapon, a fist included; "" and a spell are not.
static func wields(key: String) -> bool:
	return ALL.get(key, {}).has("by")


## An attack roll from afar: a foe beside the shooter spoils it.
static func shoots(key: String) -> bool:
	return ALL.get(key, {}).has("far") and not ALL[key].has("save")


## Only a slashing blade cuts hemp by striking it; whatever wound the blade of a pact deals, it is one.
static func cuts(key: String) -> bool:
	return wields(key) and ALL[key]["harm"] in ["slashing", ""]


static func looses(key: String) -> bool:
	return ALL.get(key, {}).get("arrow", false)


## The key magic things know it by.
static func thing(key: String) -> String:
	return ALL[key].get("as", key)


## The die of one blow. grip, holding: Actor.grip and Actor.grappling; a sword in both hands
## gains by it as long as neither of them holds somebody.
static func sides(key: String, grip := "", holding := 0) -> int:
	return int(ALL[key]["two"]) if grip == "two" and holding == 0 and ALL[key].has("two") else int(ALL[key]["dice"][1])


static func masters(key: String, mastery: String) -> bool:
	return ALL[key].get("mastery", "") == mastery


## "1d8+4" for the screen.
static func text(key: String) -> String:
	var dice: Array = ALL[key]["dice"]
	return "%dd%d" % [dice[0], dice[1]] + ("+%d" % dice[2] if dice[2] != 0 else "")


## The bonus to hit with a weapon by one's own strength or skill, whatever the class casts its spells by.
static func own_bonus(key: String, abilities: Dictionary) -> int:
	return Skills.PROFICIENCY + int((ALL[key]["by"] as Array).map(func(ability: String) -> int: return Skills.modifier(int(abilities[ability]))).max())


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
		if arm.has("by") and ((arm["by"] as Array).is_empty() or not (arm["by"] as Array).all(func(ability: String) -> bool: return ability in ABILITIES)) or arm.has("save") and arm["save"] not in ABILITIES:
			out.append("%s: нет такой характеристики" % key)
		if arm.get("weight", "light") not in ["light", "heavy"] or arm.has("by") != arm.has("slip") or arm.has("slip") and (arm["slip"].size() != 3 or arm["slip"][0] not in SLIPS or arm["slip"][1] > C.TPS):
			out.append("%s: нет такого веса или осечки" % key)
		if arm.has("as") and not table.get(arm["as"], {}).has("by"):
			out.append("%s: нет оружия, на которое оно похоже" % key)
		if arm.has("arrow") and not arm.has("far"):
			out.append("%s: стрела без дальности" % key)
	for kind: String in C.HEROES:
		var held: Variant = LEFT.get(kind, "")
		for key: String in held.values() if held is Dictionary else [held]:
			if not table.has(key):
				out.append("%s: левой кнопке нечем бить: %s" % [kind, key])
	for holders: Dictionary in [CHASE, SIDEARM]:
		for kind: String in holders:
			if not C.HEROES.has(kind) or not table.has(holders[kind]):
				out.append("%s: нет класса или оружия %s" % [kind, holders[kind]])
			elif table[holders[kind]].has("far"):
				out.append("%s: %s не для ближнего боя" % [kind, holders[kind]])
	return out
