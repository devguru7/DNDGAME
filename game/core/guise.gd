extends RefCounted
## How a hero looks besides the outfit: face, hair, colours. Appearance only: nothing here
## changes a number, a size on the server or a rule. It travels and is saved as one short
## line, "hair=braids;eyes=green". Both sides read it with clean(), so a line from outside
## can only choose from these tables.

const Kin := preload("res://core/kin.gd")

const LINE_LIMIT := 320
const BIO_LIMIT := 240

## id -> [name, colour]
const HUMAN_SKIN := {"porcelain": ["Фарфоровая", "f0cdb0"], "fair": ["Светлая", "e3b08a"], "tan": ["Загорелая", "c98f62"], "olive": ["Оливковая", "b98d5e"],
	"bronze": ["Бронзовая", "a06a42"], "brown": ["Коричневая", "7d4e30"], "dark": ["Тёмная", "56341f"], "ebony": ["Эбеновая", "3a2418"]}
const SKINS := {
	"human": HUMAN_SKIN, "elf": HUMAN_SKIN, "dwarf": HUMAN_SKIN, "gnome": HUMAN_SKIN, "halfling": HUMAN_SKIN,
	"elf:drow": {"ash": ["Пепельная", "6a6078"], "coal": ["Угольная", "3d3848"], "slate": ["Сланцевая", "56607a"], "lilac": ["Сиреневая", "8a7c9c"], "silver": ["Серебристая", "a9a3b8"]},
	"orc": {"green": ["Зелёная", "7d9360"], "moss": ["Болотная", "5f7a45"], "olive": ["Оливковая", "93925a"], "grey": ["Серая", "7f877c"], "stone": ["Каменная", "626c5e"], "clay": ["Глиняная", "8a5a48"]},
	"goliath": {"granite": ["Гранитная", "8f8f8b"], "ice": ["Ледяная", "8fb0c8"], "slate": ["Сланцевая", "5f6a78"], "sand": ["Песчаная", "a48c70"], "ash": ["Пепельная", "b9bcbd"], "ember": ["Обожжённая", "8c5a4a"]},
	"tiefling": {"red": ["Красная", "b24a3c"], "wine": ["Винная", "7a2a36"], "violet": ["Фиолетовая", "7e5698"], "blue": ["Синяя", "4f62a0"], "ash": ["Пепельная", "93a09c"],
		"fair": ["Светлая", "e3b08a"], "tan": ["Загорелая", "c98f62"], "brown": ["Коричневая", "7d4e30"]},
	"dragonborn": {"pale": ["Светлее", ""], "deep": ["Темнее", ""]}, # the colour itself tells the ancestry
}
const HAIR := {"bald": "Без волос", "crop": "Короткая стрижка", "side": "На пробор", "bob": "Каре", "curls": "Кудри", "long": "Длинные", "tail": "Хвост", "braids": "Две косы", "bun": "Пучок", "mohawk": "Гребень"}
const HAIR_COLOURS := {"black": ["Чёрный", "1e1a1c"], "dark": ["Тёмный", "3a2416"], "brown": ["Русый", "6b4023"], "chestnut": ["Каштановый", "8a4a26"], "red": ["Рыжий", "b3501f"],
	"blond": ["Золотистый", "d3a758"], "straw": ["Соломенный", "ead9a0"], "grey": ["Седой", "9a9894"], "white": ["Белый", "ece9e2"], "blue": ["Синий", "2f5f8f"], "green": ["Зелёный", "3f7a55"], "violet": ["Лиловый", "6d4a8f"]}
const BEARDS := {"none": "Без бороды", "goatee": "Эспаньолка", "short": "Короткая", "long": "Длинная", "moustache": "Усы", "braided": "С косами", "sides": "Бакенбарды"}
const EYES := {"brown": ["Карие", "5a3218"], "green": ["Зелёные", "2f7d4a"], "blue": ["Голубые", "2f6fb0"], "grey": ["Серые", "6d7f8c"], "amber": ["Янтарные", "c98a1e"], "red": ["Красные", "c0392b"], "violet": ["Фиолетовые", "7d4fb0"], "pale": ["Белёсые", "c9dbe2"]}
const FACES := {"sharp": "Острое", "soft": "Мягкое", "broad": "Грубое", "old": "В годах"}
const EARS := {"long": "В стороны", "up": "Вверх", "low": "Опущенные"}
const HORNS := {"ram": "Бараньи", "swept": "Высокие", "crown": "Короной", "back": "Назад", "short": "Короткие"}
const HORN_COLOURS := {"dark": ["Тёмные", "3a3230"], "bone": ["Костяные", "e6cf9f"], "ash": ["Серые", "8a857d"], "wine": ["Бурые", "6e2a24"], "black": ["Чёрные", "17151a"], "gold": ["Золочёные", "b98a3c"]}
const TIPS := {"spade": "Пика", "fork": "Раздвоенный", "tuft": "Кисточка"}
const SCARS := {"eye": "Через глаз", "cheek": "Два на щеке", "lip": "Через губу", "freckles": "Веснушки"}
const INKS := {"band": "Полоса через глаза", "stripes": "Полосы на щеках", "runes": "Руны на лбу", "half": "Половина лица"}
const INK_COLOURS := {"blue": ["Синяя", "28406a"], "black": ["Чёрная", "1c1a20"], "red": ["Красная", "8e2a24"], "green": ["Зелёная", "2d6a4a"], "white": ["Белая", "e6e4da"], "gold": ["Золотая", "c9962e"]}
const BUILDS := {"slim": "Худощавое", "broad": "Крепкое"}
const DYES := {"crimson": ["Багряный", "9c2f33"], "orange": ["Рыжий", "c8702c"], "gold": ["Золотой", "c9a23e"], "green": ["Зелёный", "3f7a45"], "teal": ["Бирюзовый", "1f7d80"], "blue": ["Синий", "2f5fa5"],
	"violet": ["Лиловый", "6a4a9a"], "rose": ["Розовый", "c56b8c"], "black": ["Чёрный", "2b2c33"], "white": ["Белый", "e4e2da"]}
const GEAR := {"off": "Снят"}

## Where the empty choice is simply one of the others.
const USUAL := {"ears": "long", "tip": "spade"}

## key -> [title, page of the editor, what the empty choice is called]
const PARTS := {
	"face": ["Черты", "head", "Обычные"], "skin": ["Кожа", "head", "Как у вида"], "eyes": ["Глаза", "head", "Обычные"],
	"gear": ["Головной убор", "head", "Надет"], "hair": ["Причёска", "head", "Как в облике"], "tint": ["Цвет волос", "head", "Как в облике"], "beard": ["Борода", "head", "Как в облике"],
	"ears": ["Уши", "head", "В стороны"], "horns": ["Рога", "head", "Как у вида"], "horntint": ["Цвет рогов", "head", "Как у вида"],
	"scar": ["Шрамы", "head", "Нет"], "ink": ["Татуировка", "head", "Нет"], "inktint": ["Цвет татуировки", "head", "Синяя"],
	"build": ["Телосложение", "body", "Обычное"], "dye": ["Цвет ткани", "body", "Как в облике"], "tip": ["Кончик хвоста", "body", "Пика"],
}

## Of an outfit: how much of the head it shows (0: the eyes, 1: the face, 2: the hair as
## well), what it is called, and the hair and beard of the person inside once it is off.
const HEADS := {
	"fighter:channel": [0, "шлем", "crop", "none"], "fighter:veteran": [0, "шлем", "crop", "short"], "fighter:beacon": [0, "шлем", "side", "none"],
	"wizard:stars": [1, "шляпа", "long", "long"], "wizard:storm": [2, "венец", "side", "none"], "wizard:charts": [1, "капюшон", "side", "short"],
	"rogue:shadow": [0, "капюшон с маской", "tail", "none"], "rogue:smuggler": [1, "платок", "crop", "short"], "rogue:scout": [1, "шапка", "side", "none"],
	"priest:lantern": [1, "венец-лучи", "side", "none"], "priest:tide": [1, "накидка", "bob", "none"], "priest:pilgrim": [1, "шляпа", "crop", "short"],
	"barbarian:whaler": [2, "", "tail", "long"], "barbarian:drifter": [1, "медвежья шкура", "long", "short"], "barbarian:breaker": [2, "", "mohawk", "short"],
	"bard:minstrel": [1, "шляпа", "side", "moustache"], "bard:herald": [1, "берет", "crop", "short"], "bard:skald": [2, "повязка", "long", "long"],
	"druid:kelp": [1, "коралловый венец", "long", "none"], "druid:antler": [1, "капюшон с рогами", "long", "none"], "druid:thorn": [1, "шляпа", "tail", "none"],
	"monk:silence": [0, "капюшон с маской", "bald", "none"], "monk:pier": [2, "повязка", "bun", "moustache"], "monk:heron": [2, "повязка", "tail", "none"],
	"paladin:dawn": [1, "крылатый шлем", "side", "none"], "paladin:harbor": [1, "шлем", "crop", "long"], "paladin:vow": [0, "глухой шлем", "crop", "short"],
	"ranger:trail": [0, "капюшон с шарфом", "side", "short"], "ranger:heron": [1, "шапка с очками", "curls", "none"], "ranger:ice": [1, "меховой капюшон", "bob", "none"],
	"sorcerer:tideborn": [1, "венец прилива", "long", "none"], "sorcerer:ember": [1, "огненный венец", "mohawk", "none"], "sorcerer:mist": [1, "туманные рога", "bob", "none"],
	"warlock:bell": [1, "колокол", "long", "none"], "warlock:eye": [0, "капюшон с повязкой", "bob", "none"], "warlock:anchor": [1, "платок", "braids", "short"],
}


static func head(outfit: String) -> Array:
	return HEADS.get(outfit, [2, "", "crop", "none"])


## What this species can choose for a part: id -> name or [name, colour]; {} when it has none.
static func options(part: String, kin: String, line := "") -> Dictionary:
	kin = kin if kin != "" else "human"
	match part:
		"skin": return SKINS.get(kin + ":" + line, SKINS[kin])
		"hair": return HAIR if kin != "dragonborn" else {}
		"tint": return HAIR_COLOURS if kin != "dragonborn" else {}
		"beard": return BEARDS if kin != "dragonborn" else {}
		"eyes": return EYES
		"face": # their own brows, noses and jaws leave no room for some
			if kin in ["human", "elf", "tiefling"]:
				return FACES
			return {"soft": FACES["soft"], "old": FACES["old"]} if kin in ["orc", "goliath", "dwarf", "gnome", "halfling"] else {}
		"ears": return EARS if kin == "elf" else {}
		"horns": return HORNS if kin in ["tiefling", "dragonborn"] else {}
		"horntint": return HORN_COLOURS if kin in ["tiefling", "dragonborn"] else {}
		"tip": return TIPS if kin == "tiefling" else {}
		"scar": return SCARS if kin != "dragonborn" else {"eye": SCARS["eye"]}
		"ink": return INKS if kin != "dragonborn" else {}
		"inktint": return INK_COLOURS if kin != "dragonborn" else {}
		"build": return BUILDS
		"dye": return DYES
		"gear": return GEAR
	return {}


static func title(part: String, kin: String, line: String, id: String) -> String:
	if id == "":
		return options(part, kin, line).get(USUAL.get(part, ""), PARTS[part][2])
	var found: Variant = options(part, kin, line).get(id, "")
	return found[0] if found is Array else str(found)


static func colour(part: String, kin: String, line: String, id: String) -> String:
	var found: Variant = options(part, kin, line).get(id, "")
	return found[1] if found is Array else ""


## Why a choice cannot be seen just now, "" when it can. The choice itself is kept.
static func hidden(part: String, outfit: String, chosen: Dictionary, kin := "") -> String:
	var worn := head(outfit)
	if part == "gear":
		return "у этого облика его нет" if worn[1] == "" else ""
	if part == "inktint":
		return "" if chosen.get("ink", "") != "" else "татуировки нет"
	if chosen.get("gear", "") == "off" and worn[1] != "":
		return ""
	if part == "hair" and worn[0] < 2:
		return "закрывает " + worn[1]
	if part in ["beard", "face", "scar", "ink"] and worn[0] < 1 and not (part == "beard" and kin == "dwarf"):
		return "закрывает " + worn[1]
	return ""


static func read(text: String) -> Dictionary:
	var out := {}
	if text.length() > LINE_LIMIT:
		return out
	for piece in text.split(";", false):
		if piece.get_slice_count("=") == 2 and PARTS.has(piece.get_slice("=", 0)):
			out[piece.get_slice("=", 0)] = piece.get_slice("=", 1)
	return out


static func write(chosen: Dictionary) -> String:
	var out := PackedStringArray()
	for part: String in PARTS: # always in the same order: equal looks give equal lines
		if str(chosen.get(part, "")) != "":
			out.append("%s=%s" % [part, chosen[part]])
	return ";".join(out)


## Only what this species really has, the rest is dropped.
static func fit(chosen: Dictionary, kin: String, line: String) -> Dictionary:
	var out := {}
	for part: String in chosen:
		if PARTS.has(part) and options(part, kin, line).has(chosen[part]):
			out[part] = chosen[part]
	return out


static func clean(text: String, kin: String, line: String) -> String:
	return write(fit(read(text), kin, line))


## Words about oneself: one paragraph, no control characters.
static func clean_bio(text: String) -> String:
	var out := ""
	for letter in text.left(BIO_LIMIT * 2):
		out += letter if letter.unicode_at(0) >= 32 and letter.unicode_at(0) != 127 else " "
	while "  " in out:
		out = out.replace("  ", " ")
	return out.strip_edges().left(BIO_LIMIT)


## Colours that go together: hair, eyes, cloth, tattoo.
const HARMONIES := [
	["red", "green", "green", "green"], ["black", "blue", "blue", "blue"], ["blond", "blue", "teal", "blue"], ["white", "violet", "violet", "white"],
	["dark", "amber", "crimson", "red"], ["chestnut", "brown", "gold", "black"], ["grey", "grey", "black", "black"], ["straw", "green", "rose", "gold"],
	["blue", "pale", "white", "blue"], ["violet", "violet", "black", "gold"], ["green", "amber", "green", "gold"], ["brown", "green", "orange", "green"],
]


## A whole new look that hangs together. Scars and tattoos stay rare, the outfit's own
## colour comes up often: it was painted by hand.
static func random(kin: String, line: String, rng: RandomNumberGenerator) -> Dictionary:
	var scheme: Array = HARMONIES[rng.randi() % HARMONIES.size()]
	var out := {"tint": scheme[0], "eyes": scheme[1]}
	if rng.randf() < 0.55:
		out["dye"] = scheme[2]
	for part: String in ["skin", "face", "hair", "beard", "ears", "horns", "horntint", "tip", "build"]:
		var from := options(part, kin, line).keys()
		if not from.is_empty() and rng.randf() < (0.85 if part in ["skin", "hair", "horns"] else 0.6):
			out[part] = from[rng.randi() % from.size()]
	if rng.randf() < 0.5:
		out["beard"] = "none"
	if rng.randf() < 0.3:
		out["scar"] = SCARS.keys()[rng.randi() % SCARS.size()]
	if rng.randf() < 0.25:
		out["ink"] = INKS.keys()[rng.randi() % INKS.size()]
		out["inktint"] = scheme[3]
	if rng.randf() < 0.5:
		out["gear"] = "off"
	return fit(out, kin, line)
