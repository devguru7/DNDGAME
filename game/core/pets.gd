extends RefCounted
## Everybody who follows a hero without being one: the ranger's dog, a wizard's familiar, a
## paladin's steed and the raised dead. Numbers from the stat blocks of SRD 5.2.1. The server,
## the predicting client and the camera read the same table.

const C := preload("res://core/config.gd")
const Reach := preload("res://core/reach.gd")

## spell: what calls it. shape: the figure's motion. wings: it stays off the floor and nothing
## on the floor troubles it; its eyes are then at the height of a man's shoulder.
const KINDS := {
	"hound": {"name": "Собака", "ids": 50, "spell": "hound", "range": INF},
	"familiar": {"name": "Фамильяр", "ids": 60, "spell": "find_familiar", "range": 30.0},
	"steed": {"name": "Скакун", "ids": 70, "spell": "find_steed", "range": INF},
	"zombie": {"name": "Зомби", "ids": 200, "spell": "animate_dead", "range": 18.0},
	"skeleton": {"name": "Скелет", "ids": 200, "spell": "animate_dead", "range": 18.0},
}
const HORDE := 8 # how many raised dead one hero can lead here; the ids allow for it

const TINY := {"str_save": -4, "con_save": 0, "int_save": -4, "wis_save": 1, "cha_save": -2, "athletics": -4, "attack": 0, "dice": [0, 1, 0], "interval": C.ROUND, "sight": 18.0, "hit_die": 4,
	"skills": [], "expertise": [], "radius": 0.2}
## Forms of a familiar: beasts of challenge 0, turned into spirits.
const FORMS := {
	"owl": {"name": "Сова", "page": 358, "max_hp": 1, "ac": 11, "dex_save": 1, "wings": true, "speed": 2.0, "height": 1.9, "eyes": 1.7, "sense": 5, "dark": 36.0,
		"abilities": {"str": 3, "dex": 13, "con": 8, "int": 2, "wis": 12, "cha": 7}, "text": "летает, видит в темноте на 36 м"},
	"raven": {"name": "Ворон", "page": 359, "max_hp": 2, "ac": 12, "dex_save": 2, "wings": true, "speed": 5.0 / 3.0, "height": 1.9, "eyes": 1.7, "sense": 3, "dark": 0.0,
		"abilities": {"str": 2, "dex": 14, "con": 10, "int": 5, "wis": 13, "cha": 6}, "text": "летает, живучее совы"},
	"hawk": {"name": "Ястреб", "page": 355, "max_hp": 1, "ac": 13, "dex_save": 3, "wings": true, "speed": 2.0, "height": 1.9, "eyes": 1.7, "sense": 6, "dark": 0.0,
		"abilities": {"str": 5, "dex": 16, "con": 8, "int": 2, "wis": 14, "cha": 6}, "text": "летает, увёртливее прочих"},
	"cat": {"name": "Кошка", "page": 346, "max_hp": 2, "ac": 12, "dex_save": 4, "wings": false, "speed": 4.0 / 3.0, "height": 0.4, "eyes": 0.3, "sense": 3, "dark": 18.0,
		"abilities": {"str": 3, "dex": 15, "con": 10, "int": 3, "wis": 12, "cha": 7}, "text": "бегает у самой земли, видит в темноте на 18 м"},
	"rat": {"name": "Крыса", "page": 359, "max_hp": 1, "ac": 10, "dex_save": 0, "wings": false, "speed": 2.0 / 3.0, "height": 0.4, "eyes": 0.15, "sense": 2, "dark": 9.0,
		"abilities": {"str": 2, "dex": 11, "con": 9, "int": 2, "wis": 10, "cha": 4}, "text": "самая незаметная и самая медленная"},
}
## What an otherworldly steed is made of: SRD 5.2.1, page 131.
const SPIRITS := {
	"celestial": {"name": "Небесный конь", "harm": "radiant", "gift": "Исцеляющее касание", "text": "бьёт светом; раз за вылазку лечит 2d8 и круг"},
	"fey": {"name": "Лось чащи", "harm": "psychic", "gift": "Шаг фей", "text": "бьёт по разуму; раз за вылазку переносится с седоком на 18 м"},
	"fiend": {"name": "Адский скакун", "harm": "necrotic", "gift": "Жуткий взгляд", "text": "бьёт тленом; раз за вылазку пугает врага за 18 м"},
}
const STEED := {"name": "Скакун", "title": "Потусторонний скакун", "page": 131, "str_save": 4, "dex_save": 1, "con_save": 2, "int_save": -2, "wis_save": 1, "cha_save": -1, "athletics": 4,
	"abilities": {"str": 18, "dex": 12, "con": 14, "int": 6, "wis": 12, "cha": 8}, "hit_die": 10, "skills": [], "expertise": [], "interval": 60, "sight": 18.0,
	"radius": 0.5, "height": 1.7, "eyes": 1.75, "speed": 2.0}
const SADDLE := 0.7 # how much higher a rider sits
const TROT := 1.4 # the pace without the run key, in walks of a man; with it the full speed
const GIFT_RANGE := 18.0
const SEAT_RISE := 1.0 # how much higher or lower one may stand to climb into the saddle
const FALL_DC := 10
## What does not go with a saddle. The words fit the rider and a friend who casts at the rider.
const REINS := {
	"hide": "В седле не спрятаться: сперва нужно спешиться",
	"shape": "В седле не обернуться зверем: сперва нужно спешиться",
	"large": "В седле не вырасти: сперва нужно спешиться",
}

const ZOMBIE := {"name": "Зомби", "title": "Поднятый мертвец", "page": 343, "type": "undead", "max_hp": 15, "ac": 8, "str_save": 1, "dex_save": -2, "con_save": 3, "int_save": -4, "wis_save": 0, "cha_save": -3, "athletics": 1,
	"abilities": {"str": 13, "dex": 6, "con": 16, "int": 3, "wis": 6, "cha": 5}, "attack": 3, "weapon": "Удар мертвеца", "dice": [1, 8, 1], "harm": "bludgeoning", "interval": 90, "sight": 18.0, "hit_die": 8,
	"skills": [], "expertise": [], "immune": ["poison"], "condition_immune": ["poisoned"], "radius": 0.36, "height": 1.7, "eyes": 1.45, "speed": 2.0 / 3.0}
const SKELETON := {"name": "Скелет", "title": "Оживший скелет", "page": 325, "type": "undead", "max_hp": 13, "ac": 14, "str_save": 0, "dex_save": 3, "con_save": 2, "int_save": -2, "wis_save": -1, "cha_save": -3, "athletics": 0,
	"abilities": {"str": 10, "dex": 16, "con": 15, "int": 6, "wis": 8, "cha": 5}, "attack": 5, "weapon": "Короткий меч", "arm": "shortsword", "bow": "Короткий лук", "dice": [1, 6, 3], "harm": "piercing", "interval": 66, "sight": 24.0, "hit_die": 8,
	"skills": [], "expertise": [], "vulnerable": ["bludgeoning"], "immune": ["poison"], "condition_immune": ["poisoned"], "radius": 0.34, "height": 1.8, "eyes": 1.5, "speed": 1.0}

const BONES: Array[Vector3] = [Vector3(-9.2, 0, 6.4), Vector3(7.4, 0, -6.6)] # those the sea has given back


static func is_pet(kind: String) -> bool:
	return KINDS.has(kind)


## The numbers of one: circle only matters to a steed.
static func stats(kind: String, look: String, circle := 2) -> Dictionary:
	var out: Dictionary
	match kind:
		"hound":
			out = C.HOUND.duplicate(true)
			out["name"] = C.HOUND_NAMES.get(look, C.HOUND["name"])
			return out
		"familiar":
			var form: Dictionary = FORMS.get(look, FORMS["owl"])
			out = TINY.merged(form, true).duplicate(true)
			out["title"] = "Фамильяр"
			out["type"] = "fey"
		"steed":
			out = STEED.duplicate(true)
			out["name"] = SPIRITS[look if SPIRITS.has(look) else "celestial"]["name"]
			out["type"] = look
			out["ac"] = 10 + circle
			out["max_hp"] = 5 + 10 * circle
			out["dice"] = [1, 8, circle]
			out["attack"] = 0 # its owner's spell attack, see sim/pets.gd
		"zombie":
			out = ZOMBIE.duplicate(true)
		_:
			out = SKELETON.duplicate(true)
	out["speed"] = C.WALK_SPEED * float(out["speed"])
	return out


## Size of a body as the camera and the hints need it.
static func body(kind: String, look: String) -> Dictionary:
	match kind:
		"hound":
			return C.HOUND
		"familiar":
			return TINY.merged(FORMS.get(look, FORMS["owl"]), true)
		"steed":
			return STEED
		"zombie":
			return ZOMBIE
	return SKELETON


## The same by the name a snapshot carries, {} for anybody else.
static func shape(form_name: String) -> Dictionary:
	if FORMS.has(form_name):
		return body("familiar", form_name)
	return body(form_name, "") if KINDS.has(form_name) and form_name != "familiar" else {}


## The body of a figure that does not walk on two legs, "" for the raised dead.
static func form(kind: String, look: String) -> String:
	return look if kind == "familiar" else "" if kind in ["zombie", "skeleton"] else kind


static func winged(kind: String, look: String) -> bool:
	return kind == "familiar" and FORMS.get(look, {}).get("wings", false)


## Why this is not done in the saddle, "" on foot or when the saddle is no hindrance.
## The server and the screen ask the same; mount is the steed under the saddle, 0 for none.
static func reins(mount: int, deed: String) -> String:
	return "" if mount == 0 else REINS.get(deed, "")


## Near enough to put a foot in the stirrup.
static func by_saddle(hero: Vector3, steed: Vector3) -> bool:
	return Reach.within(hero, steed, STEED["radius"]) and absf(hero.y - steed.y) < SEAT_RISE


## Why one may not get into a saddle now, or "". The rider is in the words of Actor.state().
static func no_seat(rider: Dictionary) -> String:
	if rider.get("large", 0) > 0:
		return "Такому великану скакун не по росту"
	if rider["form"] != "":
		return "В зверином облике в седло не сесть"
	if rider["prone"]:
		return "Лёжа в седло не сесть: сначала встаньте"
	if rider["grappled"] != 0:
		return "Вас держат: в седло не сесть"
	return "Сначала отпустите того, кого держите" if rider["grappling"] != 0 else ""


## Problems in the tables; an empty list means they are sound.
static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	var looks := {"hound": C.HOUND_NAMES.keys(), "familiar": FORMS.keys(), "steed": SPIRITS.keys(), "zombie": ["guard"], "skeleton": [""]}
	for kind: String in KINDS:
		for look: String in looks[kind]:
			var data := stats(kind, look)
			for field: String in ["name", "title", "type", "max_hp", "ac", "attack", "dice", "interval", "sight", "abilities", "radius", "height", "eyes", "speed", "athletics", "hit_die"]:
				if not data.has(field):
					out.append("%s %s: нет поля %s" % [kind, look, field])
			for ability: String in ["str", "dex", "con", "int", "wis", "cha"]:
				if not data.has(ability + "_save") or not data["abilities"].has(ability):
					out.append("%s %s: нет %s" % [kind, look, ability])
			if float(data["height"]) < float(data["radius"]) * 2.0:
				out.append("%s %s: тело не сходится" % [kind, look])
	return out
