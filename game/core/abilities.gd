extends RefCounted
## Every ability of a hero under one permanent name. The interface, the book, the voice
## and the checks read this table; the rules themselves stay in sim/powers.gd, and every
## number shown to the player comes from config.gd, where the server takes it too.
##
## key: 0 is the left button, 1-4 the ability keys. voice: the game name and the short
## formula of a spell; both mean the same action. heard: how the recogniser writes the same
## words, because its dictionary lacks some of them. aim: what has to be pointed at; "ally"
## falls back to the hero, "friend" is somebody else.

const C := preload("res://core/config.gd")

const ALL := {
	"sword": {"class": "fighter", "key": 0, "name": "Удар мечом", "aim": "foe"},
	"shove": {"class": "fighter", "key": 1, "name": "Толкнуть", "aim": "foe"},
	"second_wind": {"class": "fighter", "key": 2, "name": "Второе дыхание", "aim": "self"},
	"action_surge": {"class": "fighter", "key": 3, "name": "Всплеск действий", "aim": "self"},
	"grapple": {"class": "fighter", "key": 4, "name": "Захват", "aim": "foe"},
	"rogue_strike": {"class": "rogue", "key": 0, "name": "Выстрел или укол", "aim": "foe"},
	"swap_weapon": {"class": "rogue", "key": 1, "name": "Сменить оружие", "aim": "self"},
	"cunning_action": {"class": "rogue", "key": 2, "name": "Отход или рывок", "aim": "self"},
	"hide": {"class": "rogue", "key": 3, "name": "Спрятаться", "aim": "self"},
	"cunning_strike": {"class": "rogue", "key": 4, "name": "Скрытый удар", "aim": "self"},
	"great_axe": {"class": "barbarian", "key": 0, "name": "Удар секирой", "aim": "foe"},
	"heave": {"class": "barbarian", "key": 1, "name": "Отбросить", "aim": "foe"},
	"rage": {"class": "barbarian", "key": 2, "name": "Ярость", "aim": "self"},
	"reckless": {"class": "barbarian", "key": 3, "name": "Безрассудная атака", "aim": "self"},
	"hatchet": {"class": "barbarian", "key": 4, "name": "Метнуть топорик", "aim": "foe"},

	"fire_bolt": {"class": "wizard", "key": 0, "name": "Огненный снаряд", "aim": "foe", "circle": 0, "word": "снаряд",
		"voice": ["Огненный снаряд", "Искра, лети"], "heard": []},
	"fireball": {"class": "wizard", "key": 1, "name": "Огненный шар", "aim": "place", "circle": 3, "word": "шар",
		"voice": ["Огненный шар", "Пламя, взорвись"],
		"heard": ["пламя взорви", "пламя взорви с", "пламя взорвите", "пламя зори с"]},
	"misty_step": {"class": "wizard", "key": 2, "name": "Туманный шаг", "aim": "place", "circle": 2,
		"voice": ["Туманный шаг", "Туман, перенеси"], "heard": []},
	"ice": {"class": "wizard", "key": 3, "name": "Ледяная полоса", "aim": "line", "circle": 2,
		"voice": ["Ледяная полоса", "Лёд, стелись"], "heard": ["лёд стели", "лёд стели с"]},
	"magic_missile": {"class": "wizard", "key": 4, "name": "Волшебная стрела", "aim": "foe", "circle": 1,
		"voice": ["Волшебная стрела", "Стрелы, вперёд"], "heard": []},
	"shield": {"class": "wizard", "key": -1, "name": "Щит", "aim": "self", "circle": 1,
		"voice": ["Щит", "Щит, прикрой"], "heard": []},

	"sacred_flame": {"class": "priest", "key": 0, "name": "Священное пламя", "aim": "foe", "circle": 0,
		"voice": ["Священное пламя", "Свет, порази"], "heard": []},
	"healing_word": {"class": "priest", "key": 1, "name": "Лечащее слово", "aim": "ally", "circle": 1,
		"voice": ["Лечащее слово", "Раны, затянитесь"],
		"heard": ["лечащий слово", "лечащего слово", "раны затяните с", "раны затяните"]},
	"bless": {"class": "priest", "key": 2, "name": "Благословение", "aim": "allies", "circle": 1,
		"voice": ["Благословение", "Свет, направляй"], "heard": []},
	"shield_of_faith": {"class": "priest", "key": 3, "name": "Щит веры", "aim": "ally", "circle": 1,
		"voice": ["Щит веры", "Вера, храни"], "heard": []},
	"divine_spark": {"class": "priest", "key": 4, "name": "Божественная искра", "aim": "any",
		"voice": ["Божественная искра", "Искра, гори"], "heard": []},

	"vicious_mockery": {"class": "bard", "key": 0, "name": "Злая насмешка", "aim": "foe", "circle": 0,
		"voice": ["Злая насмешка", "Смех, порази"], "heard": []},
	"bardic_inspiration": {"class": "bard", "key": 1, "name": "Вдохновение", "aim": "friend",
		"voice": ["Вдохновение", "Песня, веди"], "heard": []},
	"dissonant_whispers": {"class": "bard", "key": 2, "name": "Шёпот разлада", "aim": "foe", "circle": 1,
		"voice": ["Шёпот разлада", "Страх, гони"], "heard": []},
	"hypnotic_pattern": {"class": "bard", "key": 3, "name": "Гипнотический узор", "aim": "place", "circle": 3,
		"voice": ["Гипнотический узор", "Узор, замани"], "heard": []},
	"bard_healing": {"class": "bard", "key": 4, "name": "Лечащее слово", "aim": "ally", "circle": 1,
		"voice": ["Лечащее слово", "Раны, затянитесь"],
		"heard": ["лечащий слово", "лечащего слово", "раны затяните с", "раны затяните"]},
}


static func of(kind: String) -> Array:
	return ALL.keys().filter(func(id: String) -> bool: return ALL[id]["class"] == kind)


static func spoken(kind: String) -> Array:
	return of(kind).filter(func(id: String) -> bool: return ALL[id].has("voice"))


static func by_key(kind: String, key: int) -> String:
	for id: String in ALL:
		if ALL[id]["class"] == kind and ALL[id]["key"] == key:
			return id
	return ""


## What the ability does, with the numbers the server uses.
static func about(id: String) -> String:
	match id:
		"fire_bolt":
			return "враг или верёвка, до %d м" % C.FIREBOLT_RANGE
		"fireball":
			return "взрыв %d м, до %d м, задевает и своих" % [C.FIREBALL_RADIUS, C.FIREBALL_RANGE]
		"misty_step":
			return "шаг до %d м в видимое место" % C.MISTY_RANGE
		"ice":
			return "полоса %d × %d м, замедляет" % [C.ICE_LENGTH, C.ICE_WIDTH]
		"magic_missile":
			return "три стрелы без промаха, до %d м" % C.MISSILE_RANGE
		"shield":
			return "КД +%d при первом попадании" % C.SHIELD_AC
		"sacred_flame":
			return "враг, до %d м, спасбросок ЛОВ" % C.FLAME_RANGE
		"healing_word", "bard_healing":
			return "союзник или вы, до %d м" % C.HEAL_RANGE
		"bless":
			return "вы и ближние, до %d м, +1d4" % C.BLESS_RANGE
		"shield_of_faith":
			return "союзник или вы, КД +%d" % C.FAITH_AC
		"divine_spark":
			return "лечит своего или жжёт врага, до %d м" % C.SPARK_RANGE
		"vicious_mockery":
			return "враг, до %d м, спасбросок МУД; следующий его удар с помехой" % C.BARD_RANGE
		"bardic_inspiration":
			return "союзник, до %d м: кость d%d к проваленному броску" % [C.BARD_RANGE, C.BARDIC_DIE]
		"dissonant_whispers":
			return "враг, до %d м, спасбросок МУД или бежит прочь" % C.BARD_RANGE
		"hypnotic_pattern":
			return "квадрат %d × %d м, до %d м, завораживает" % [C.PATTERN_SIZE, C.PATTERN_SIZE, C.PATTERN_RANGE]
	return ""


## Problems in the table itself; an empty list means it is sound.
static func faults(table: Dictionary = ALL) -> PackedStringArray:
	var out := PackedStringArray()
	var keys := {}
	var phrases := {}
	for id: String in table:
		var entry: Dictionary = table[id]
		if not C.HEROES.has(entry["class"]):
			out.append("%s: нет класса %s" % [id, entry["class"]])
		var place := "%s %d" % [entry["class"], entry["key"]]
		if keys.has(place):
			out.append("%s и %s делят клавишу" % [id, keys[place]])
		keys[place] = id
		if not entry.has("voice"):
			continue
		if entry["voice"].size() != 2 or about(id) == "":
			out.append("%s: нужны две формулы и описание" % id)
		for phrase: String in entry["voice"] + entry["heard"]:
			var plain: String = entry["class"] + "|" + normal(phrase)
			if phrases.has(plain) and phrases[plain] != id:
				out.append("«%s»: и %s, и %s" % [phrase, id, phrases[plain]])
			phrases[plain] = id
	return out


## One spelling for comparing: lower case, е for ё, single spaces, no marks.
static func normal(text: String) -> String:
	var out := ""
	for letter in text.to_lower().replace("ё", "е"):
		out += letter if (letter >= "а" and letter <= "я") or (letter >= "0" and letter <= "9") else " "
	return " ".join(out.split(" ", false))
