extends RefCounted
## The nine species of SRD 5.2.1 (pages 84-86): what each of them brings to a hero besides
## the class. The server, the prediction, the menu and the screen read the same table. An
## empty species is a hero from an old save: a human body without any traits.

const Arms := preload("res://core/arms.gd")
const Skills := preload("res://core/skills.gd")

const PB := 3 # proficiency bonus at level 5: how often most gifts may be used

## height and eyes are metres of a standing body; feet: speed added to the 30 of the class,
## in fives; lines: the choice inside the species, id -> [name, what it gives, gifts];
## gifts are the active ones, in the order the key goes through them.
const ALL := {
	"human": {"name": "Человек", "page": 86, "height": 1.8, "eyes": 1.5, "radius": 0.4, "feet": 0,
		"hint": "начинает с вдохновением, учится чему захочет",
		"traits": ["Вдохновение после каждого долгого отдыха", "Владение ещё одним навыком"],
		"lines": {
			"skilled": ["Умелый", "черта «Умелый»: владение ещё тремя навыками", []],
			"savage": ["Дикий боец", "черта «Дикий атакующий»: раз в раунд кости оружия бросаются дважды, берётся лучший бросок", []],
		}},
	"elf": {"name": "Эльф", "page": 84, "height": 1.76, "eyes": 1.5, "radius": 0.4, "feet": 0,
		"hint": "врождённая магия, острые чувства, не поддаётся чарам",
		"traits": ["Преимущество спасброскам от очарования", "Владение Восприятием, Проницательностью или Выживанием"],
		"lines": {
			"high": ["Высший", "Туманный шаг раз в день без ячейки", ["step"]],
			"wood": ["Лесной", "шаг на 1,5 м длиннее; Скороход и Бесследное передвижение раз в день без ячейки", ["stride", "trackless"]],
			"drow": ["Дроу", "Волшебный огонь и Тьма раз в день без ячейки", ["faerie", "darkness"]],
		}},
	"dwarf": {"name": "Дварф", "page": 84, "height": 1.4, "eyes": 1.18, "radius": 0.4, "feet": 0,
		"hint": "крепче всех: лишние HP, яд почти не берёт, чувствует шаги через камень",
		"traits": ["+5 HP", "Сопротивление яду, преимущество спасброскам от отравления"],
		"lines": {"": ["", "", ["stone_sense"]]}},
	"gnome": {"name": "Гном", "page": 85, "height": 1.1, "eyes": 0.94, "radius": 0.3, "feet": 0,
		"hint": "мал ростом, разум не обмануть, умеет отвлечь стражу",
		"traits": ["Преимущество спасброскам Интеллекта, Мудрости и Харизмы"],
		"lines": {
			"forest": ["Лесной", "Малая иллюзия: звук в любом месте до 9 м уводит тех, кто вас не видит", ["illusion"]],
			"rock": ["Скальный", "до трёх заводных шкатулок: поставить у ног, а завести касанием может любой", ["toy"]],
		}},
	"goliath": {"name": "Голиаф", "page": 85, "height": 2.2, "eyes": 1.86, "radius": 0.4, "feet": 1,
		"hint": "великанская кровь: быстрее, выше и раз в день ещё больше",
		"traits": ["Шаг на 1,5 м длиннее"],
		"lines": {
			"cloud": ["Облачный", "трижды в день переносится до 9 м бонусным действием", ["jaunt", "large"]],
			"fire": ["Огненный", "трижды в день +1d10 огнём к попаданию", ["burn", "large"]],
			"frost": ["Ледяной", "трижды в день +1d6 холодом к попаданию, цель медленнее на 3 м", ["chill", "large"]],
			"hill": ["Холмовой", "трижды в день попадание валит с ног", ["tumble", "large"]],
			"stone": ["Каменный", "трижды в день реакцией гасит 1d12 + Телосложение урона", ["endure", "large"]],
			"storm": ["Штормовой", "трижды в день реакцией бьёт громом 1d8 того, кто ранил", ["thunder", "large"]],
		}},
	"halfling": {"name": "Полурослик", "page": 86, "height": 1.0, "eyes": 0.86, "radius": 0.3, "feet": 0,
		"hint": "удачлив, храбр, проскользнёт мимо любого и спрячется за спиной друга",
		"traits": ["Единица на d20 перебрасывается", "Преимущество спасброскам от испуга", "Проходит сквозь ряды тех, кто крупнее", "Прячется и за спиной того, кто крупнее"],
		"lines": {"": ["", "", ["hide"]]}},
	"orc": {"name": "Орк", "page": 86, "height": 1.95, "eyes": 1.64, "radius": 0.4, "feet": 0,
		"hint": "рвётся вперёд и встаёт там, где другие падают",
		"traits": ["Раз в день вместо 0 HP остаётся 1"],
		"lines": {"": ["", "", ["rush"]]}},
	"tiefling": {"name": "Тифлинг", "page": 86, "height": 1.8, "eyes": 1.5, "radius": 0.4, "feet": 0,
		"hint": "наследие нижних планов: сопротивление и своя магия",
		"traits": ["Сопротивление и заклинания зависят от наследия"],
		"lines": {
			"infernal": ["Адское", "сопротивление огню; Огненный снаряд; раз в день Адское возмездие и Тьма", ["fire_bolt", "retort", "darkness"]],
			"abyssal": ["Бездонное", "сопротивление яду; Ядовитые брызги; раз в день Луч болезни и Удержание личности", ["spray", "sickness", "hold"]],
			"chthonic": ["Хтоническое", "сопротивление некротическому урону; Леденящее касание; раз в день Псевдожизнь и Луч слабости", ["touch", "vigor", "enfeeble"]],
		}},
	"dragonborn": {"name": "Драконорождённый", "page": 84, "height": 1.95, "eyes": 1.64, "radius": 0.4, "feet": 0,
		"hint": "дышит стихией своего предка и сам её почти не боится",
		"traits": ["Сопротивление стихии предка", "Дыхание трижды в день: 2d10, спасбросок ЛОВ — половина"],
		"lines": {
			"red": ["Красный", "огонь", ["cone", "line"]], "gold": ["Золотой", "огонь", ["cone", "line"]], "brass": ["Латунный", "огонь", ["cone", "line"]],
			"blue": ["Синий", "молния", ["cone", "line"]], "bronze": ["Бронзовый", "молния", ["cone", "line"]],
			"white": ["Белый", "холод", ["cone", "line"]], "silver": ["Серебряный", "холод", ["cone", "line"]],
			"black": ["Чёрный", "кислота", ["cone", "line"]], "copper": ["Медный", "кислота", ["cone", "line"]],
			"green": ["Зелёный", "яд", ["cone", "line"]],
		}},
}
const BREATHS := {"red": "fire", "gold": "fire", "brass": "fire", "blue": "lightning", "bronze": "lightning", "white": "cold", "silver": "cold",
	"black": "acid", "copper": "acid", "green": "poison"}
const LEGACY := {"infernal": "fire", "abyssal": "poison", "chthonic": "necrotic"}

## What the gift key does. cost: action, bonus, attack (one blow of the class), none (a
## readiness that is switched); times: how often before a long rest, 0 for as often as you
## like; circle: a spell, so after the free casting a slot of that circle will do; aim: what
## has to be pointed at; keep: concentration; magic: the action is a spell, which the surge of a fighter does not give.
const GIFTS := {
	"step": {"name": "Туманный шаг", "cost": "bonus", "times": 1, "circle": 2, "aim": "place"},
	"stride": {"name": "Скороход", "cost": "action", "magic": true, "times": 1, "circle": 1, "aim": "ally"},
	"trackless": {"name": "Бесследное передвижение", "short": "Тихий шаг", "cost": "action", "magic": true, "times": 1, "circle": 2, "aim": "self", "keep": true},
	"faerie": {"name": "Волшебный огонь", "cost": "action", "magic": true, "times": 1, "circle": 1, "aim": "place", "keep": true},
	"darkness": {"name": "Тьма", "cost": "action", "magic": true, "times": 1, "circle": 2, "aim": "place", "keep": true},
	"stone_sense": {"name": "Чувство камня", "cost": "bonus", "times": PB, "aim": "self"},
	"illusion": {"name": "Звук-обманка", "cost": "action", "magic": true, "times": 0, "aim": "place"},
	"toy": {"name": "Заводная шкатулка", "short": "Шкатулка", "cost": "bonus", "times": 0, "aim": "self"},
	"jaunt": {"name": "Облачный прыжок", "cost": "bonus", "times": PB, "aim": "place"},
	"burn": {"name": "Огонь великана", "cost": "none", "times": PB, "aim": "self", "ready": true},
	"chill": {"name": "Стужа великана", "cost": "none", "times": PB, "aim": "self", "ready": true},
	"tumble": {"name": "Поступь холма", "cost": "none", "times": PB, "aim": "self", "ready": true},
	"endure": {"name": "Стойкость камня", "cost": "none", "times": PB, "aim": "self", "ready": true},
	"thunder": {"name": "Гром шторма", "cost": "none", "times": PB, "aim": "self", "ready": true},
	"large": {"name": "Великанский рост", "short": "Рост", "cost": "bonus", "times": 1, "aim": "self"},
	"hide": {"name": "Спрятаться", "cost": "action", "times": 0, "aim": "self"},
	"rush": {"name": "Прилив сил", "cost": "bonus", "times": PB, "aim": "self", "brief": true},
	"fire_bolt": {"name": "Огненный снаряд", "short": "Снаряд", "cost": "action", "magic": true, "times": 0, "aim": "foe", "things": true},
	"retort": {"name": "Адское возмездие", "short": "Возмездие", "cost": "none", "times": 1, "circle": 1, "aim": "self", "ready": true},
	"spray": {"name": "Ядовитые брызги", "cost": "action", "magic": true, "times": 0, "aim": "foe"},
	"sickness": {"name": "Луч болезни", "cost": "action", "magic": true, "times": 1, "circle": 1, "aim": "foe"},
	"hold": {"name": "Удержание личности", "short": "Удержание", "cost": "action", "magic": true, "times": 1, "circle": 2, "aim": "foe", "keep": true},
	"touch": {"name": "Леденящее касание", "cost": "action", "magic": true, "times": 0, "aim": "foe"},
	"vigor": {"name": "Псевдожизнь", "cost": "action", "magic": true, "times": 1, "circle": 1, "aim": "self"},
	"enfeeble": {"name": "Луч слабости", "cost": "action", "magic": true, "times": 1, "circle": 2, "aim": "foe", "keep": true},
	"cone": {"name": "Дыхание конусом", "cost": "attack", "times": PB, "aim": "front", "pool": "breath"},
	"line": {"name": "Дыхание полосой", "cost": "attack", "times": PB, "aim": "front", "pool": "breath"},
}

## What a gift sends flying: its dice, its harm, how many metres it gets. The last one is a touch.
const DARTS := {
	"fire_bolt": Arms.ALL["fire_bolt"],
	"spray": {"dice": [2, 12], "harm": "poison", "far": 9.0},
	"sickness": {"dice": [2, 8], "harm": "poison", "far": 18.0},
	"touch": {"dice": [2, 10], "harm": "necrotic", "far": 0.0},
}

## The first of these that the class does not teach is what a species adds.
const TAUGHT := ["perception", "stealth", "athletics", "persuasion", "medicine", "insight", "investigation", "sleight", "survival", "acrobatics",
	"arcana", "history", "intimidation", "deception", "nature", "religion", "animals", "performance"]
const KEEN := ["perception", "insight", "survival"]

const LARGE := {"height": 1.3, "radius": 0.6, "feet": 2} # height multiplies the own one


## "elf:wood" -> ["elf", "wood"]; anything unknown -> ["", ""], a human without traits.
static func split(origin: String) -> Array:
	var kin := origin.get_slice(":", 0)
	var line := origin.get_slice(":", 1) if ":" in origin else ""
	return [kin, line] if has(kin, line) else ["", ""]


static func join(kin: String, line: String) -> String:
	return "%s:%s" % [kin, line] if kin != "" else ""


static func has(kin: String, line: String) -> bool:
	return ALL.has(kin) and ALL[kin]["lines"].has(line)


## The nearest valid pair to what was asked for: a stranger is a human.
static func proper(kin: String, line: String) -> Array:
	if not ALL.has(kin):
		return ["human", "skilled"]
	return [kin, line if ALL[kin]["lines"].has(line) else ALL[kin]["lines"].keys()[0]]


static func title(kin: String, line: String) -> String:
	if not has(kin, line):
		return "Человек"
	var branch: String = ALL[kin]["lines"][line][0]
	return ALL[kin]["name"] if branch == "" or kin == "human" else "%s (%s)" % [ALL[kin]["name"], branch.to_lower()]


## What the menu tells about a choice, in a few lines.
static func describe(kin: String, line: String) -> String:
	var own: Dictionary = ALL[kin]
	var out: String = "%s — %s.\n%s." % [own["name"], own["hint"], ". ".join(own["traits"])]
	var branch: String = own["lines"][line][1]
	if branch != "":
		out += " %s." % (branch.left(1).to_upper() + branch.substr(1) if kin == "human" else "%s: %s" % [own["lines"][line][0], branch])
	return out


static func gifts(kin: String, line: String) -> Array:
	return ALL[kin]["lines"][line][2] if has(kin, line) else []


static func short(gift: String) -> String:
	return GIFTS[gift].get("short", GIFTS[gift]["name"])


## Two gifts may drink from one well: both shapes of a dragon's breath do.
static func pool(gift: String) -> String:
	return GIFTS[gift].get("pool", gift)


static func body(kin: String, large := false) -> Dictionary:
	var own: Dictionary = ALL.get(kin, ALL["human"])
	if not large:
		return {"height": own["height"], "eyes": own["eyes"], "radius": own["radius"]}
	return {"height": own["height"] * LARGE["height"], "eyes": own["eyes"] * LARGE["height"], "radius": LARGE["radius"]}


static func small(kin: String) -> bool:
	return kin in ["gnome", "halfling"]


## Speed added to the class, in steps of five feet.
static func feet(kin: String, line: String) -> int:
	return (int(ALL[kin]["feet"]) if ALL.has(kin) else 0) + int(kin == "elf" and line == "wood")


## The sheet of the class with the species written into it.
static func fit(sheet: Dictionary, kin: String, line: String) -> Dictionary:
	var out := sheet.duplicate()
	if not has(kin, line):
		return out
	out["kin"] = kin
	out["line"] = line
	var skills: Array = (out.get("skills", []) as Array).duplicate()
	var more := {"human": 4 if line == "skilled" else 1, "elf": 1}.get(kin, 0) as int
	for skill: String in KEEN if kin == "elf" else TAUGHT:
		if more > 0 and skill not in skills and skill not in out.get("expertise", []):
			skills.append(skill)
			more -= 1
	out["skills"] = skills
	var resist: Array = (out.get("resist", []) as Array).duplicate()
	match kin:
		"dwarf":
			out["max_hp"] = int(out["max_hp"]) + 5
			resist.append("poison")
		"tiefling":
			resist.append(LEGACY[line])
		"dragonborn":
			resist.append(BREATHS[line])
	if not resist.is_empty():
		out["resist"] = resist
	return out


## Whether the species helps a saving throw: any by its ability, or one against a condition.
static func favours(kin: String, ability: String, against := "") -> bool:
	match kin:
		"gnome":
			return ability in ["int", "wis", "cha"]
		"elf":
			return against == "charmed"
		"dwarf":
			return against == "poisoned"
		"halfling":
			return against == "frightened"
	return false


## Innate magic uses the best of Intelligence, Wisdom and Charisma.
static func wits(abilities: Dictionary) -> int:
	return maxi(Skills.modifier(int(abilities["int"])), maxi(Skills.modifier(int(abilities["wis"])), Skills.modifier(int(abilities["cha"]))))


static func dc(abilities: Dictionary, breath := false) -> int:
	return 8 + PB + (Skills.modifier(int(abilities["con"])) if breath else wits(abilities))


static func page(kin: String) -> int:
	return ALL[kin]["page"]
