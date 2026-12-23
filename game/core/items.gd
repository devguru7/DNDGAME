extends RefCounted
## Things that can be found, worn, thrown, drunk and handed over: SRD 5.2.1 as data, and
## the one place that works out what they do to a hero's numbers. The server uses it for
## the rules, the screen for the words "will become"; neither has formulas of its own.

const Skills := preload("res://core/skills.gd")

const BAG := 8 # places for what is not worn; a stack takes one
const BONDS := 3 # magic things a hero may be attuned to, p. 102
const LEVEL := 5
const CASTING := {"wizard": "int", "sorcerer": "cha", "warlock": "cha", "bard": "cha", "paladin": "cha", "priest": "wis", "druid": "wis", "ranger": "wis"}
const BARE := ["wizard", "sorcerer", "monk", "barbarian"] # wear no armour and carry no shield
const SHIELDED := ["fighter", "priest", "paladin", "druid"]

## Places on the body and how many things fit there. "" is carried, not worn.
const SLOTS := {
	"head": ["Голова", 1], "neck": ["Шея", 1], "cloak": ["Плечи", 1], "hands": ["Руки", 1], "ring": ["Кольца", 2],
	"feet": ["Ноги", 1], "main": ["Оружие", 1], "off": ["Щит", 1], "": ["При себе", 3],
}
## What a hero may strike or shoot with: the ability it goes by, "melee" or "bow".
const ARMS := {
	"Меч": ["longsword", ["str"], "melee"], "Секира": ["greataxe", ["str"], "melee"], "Топорик": ["handaxe", ["str"], "melee"],
	"Булава": ["mace", ["str"], "melee"], "Короткий меч": ["shortsword", ["str", "dex"], "melee"], "Скимитар": ["scimitar", ["str", "dex"], "melee"],
	"Кинжал": ["dagger", ["str", "dex"], "melee"], "Брошенный кинжал": ["dagger", ["str", "dex"], "melee"], "Лук": ["shortbow", ["dex"], "bow"],
	"Длинный лук": ["longbow", ["dex"], "bow"], "Клинок договора": ["pact", ["cha"], "melee"], "Посох": ["staff", ["str"], "melee"],
	"Удар": ["fist", ["str", "dex"], "melee"], "Нога": ["fist", ["str", "dex"], "melee"],
}

## slot: where it is worn; bond: needs attunement; who: classes that may use it, "cast"
## for any that casts spells; use: what the key does with it; charges: how often.
## Numbers: ac, saves, checks, score (an ability becomes this), eager (advantage in a
## skill), arm with edge (a weapon and its bonus), aim (spell attacks), shots (bows).
const ALL := {
	"cloak_protection": {"name": "Плащ защиты", "page": 216, "slot": "cloak", "bond": true, "ac": 1, "saves": 1, "text": "+1 к КД и ко всем спасброскам"},
	"ring_protection": {"name": "Кольцо защиты", "page": 238, "slot": "ring", "bond": true, "ac": 1, "saves": 1, "text": "+1 к КД и ко всем спасброскам"},
	"cloak_elvenkind": {"name": "Плащ эльфов", "page": 215, "slot": "cloak", "bond": true, "eager": ["stealth"], "blur": 5, "text": "преимущество в Скрытности; высматривать вас труднее"},
	"boots_elvenkind": {"name": "Сапоги эльфов", "page": 213, "slot": "feet", "eager": ["stealth"], "text": "шаги бесшумны, преимущество в Скрытности"},
	"gauntlets_ogre": {"name": "Рукавицы силы огра", "page": 223, "slot": "hands", "bond": true, "score": {"str": 19}, "text": "Сила становится 19"},
	"headband_intellect": {"name": "Обруч интеллекта", "page": 225, "slot": "head", "bond": true, "score": {"int": 19}, "text": "Интеллект становится 19"},
	"amulet_health": {"name": "Амулет здоровья", "page": 209, "slot": "neck", "bond": true, "score": {"con": 19}, "text": "Телосложение становится 19"},
	"luckstone": {"name": "Камень удачи", "page": 248, "slot": "", "bond": true, "checks": 1, "saves": 1, "text": "+1 к проверкам и спасброскам"},
	"periapt_closure": {"name": "Подвеска заживления", "page": 234, "slot": "neck", "bond": true, "text": "спасбросок от смерти не бывает ниже 10; кости отдыха лечат вдвое"},
	"bracers_defense": {"name": "Наручи защиты", "page": 214, "slot": "hands", "bond": true, "who": BARE, "ac": 2, "text": "+2 к КД без доспеха и щита"},
	"bracers_archery": {"name": "Наручи лучника", "page": 214, "slot": "hands", "bond": true, "who": ["rogue", "ranger"], "shots": 2, "text": "+2 к урону из лука"},
	"war_wand": {"name": "Жезл боевого мага +1", "page": 251, "slot": "main", "bond": true, "who": "cast", "aim": 1, "text": "+1 к атакам заклинаниями, половина укрытия не мешает"},
	"shield_1": {"name": "Щит +1", "page": 243, "slot": "off", "who": SHIELDED, "guard": 1, "text": "ещё +1 к КД, пока щит в руке"},
	"longsword_1": {"name": "Длинный меч +1", "page": 253, "slot": "main", "arm": "longsword", "edge": 1, "who": ["fighter", "paladin"], "text": "+1 к попаданию и урону мечом"},
	"greataxe_1": {"name": "Секира +1", "page": 253, "slot": "main", "arm": "greataxe", "edge": 1, "who": ["barbarian"], "text": "+1 к попаданию и урону секирой"},
	"mace_1": {"name": "Булава +1", "page": 253, "slot": "main", "arm": "mace", "edge": 1, "who": ["priest"], "text": "+1 к попаданию и урону булавой"},
	"shortsword_1": {"name": "Короткий меч +1", "page": 253, "slot": "main", "arm": "shortsword", "edge": 1, "who": ["rogue", "ranger"], "text": "+1 к попаданию и урону коротким мечом"},
	"dagger_1": {"name": "Кинжал +1", "page": 253, "slot": "main", "arm": "dagger", "edge": 1, "who": ["bard", "monk"], "text": "+1 к попаданию и урону кинжалом, и брошенным"},
	"shortbow_1": {"name": "Короткий лук +1", "page": 253, "slot": "main", "arm": "shortbow", "edge": 1, "who": ["rogue"], "text": "+1 к попаданию и урону из короткого лука"},
	"longbow_1": {"name": "Длинный лук +1", "page": 253, "slot": "main", "arm": "longbow", "edge": 1, "who": ["ranger"], "text": "+1 к попаданию и урону из длинного лука"},
	"ring_evasion": {"name": "Кольцо уклонения", "page": 238, "slot": "ring", "bond": true, "charges": 3, "text": "проваленный спасбросок Ловкости станет успехом: реакция и заряд"},
	"pearl_power": {"name": "Жемчужина силы", "page": 234, "slot": "", "bond": true, "who": "cast", "charges": 1, "use": "pearl", "text": "вернёт одну ячейку до 3 круга"},
	"wand_missiles": {"name": "Жезл волшебных стрел", "page": 251, "slot": "", "charges": 7, "use": "missiles", "text": "Волшебная стрела без ячейки; Shift — три заряда разом"},
	"potion_healing": {"name": "Зелье лечения", "page": 236, "belt": "potions", "hold": 5, "text": "лечит 2d4+2"},
	"arrows": {"name": "Стрелы", "page": 94, "belt": "arrows", "hold": 120, "who": ["rogue", "ranger"], "text": "запас для лука"},
	"potion_greater": {"name": "Большое зелье лечения", "page": 236, "stack": 5, "use": "drink", "heal": [4, 4, 4], "text": "лечит 4d4+4, себя или соседа"},
	"potion_heroism": {"name": "Зелье героизма", "page": 236, "stack": 5, "use": "drink", "brew": "heroism", "text": "10 временных HP и Благословение до отдыха"},
	"potion_giant": {"name": "Зелье силы холмового великана", "page": 235, "stack": 5, "use": "drink", "brew": "giant", "text": "Сила становится 21 до отдыха"},
	"potion_invisibility": {"name": "Зелье невидимости", "page": 236, "stack": 5, "use": "drink", "brew": "invisible", "text": "невидимость, пока не нападёте и не колдуете"},
	"potion_resistance": {"name": "Зелье сопротивления излучению", "page": 236, "stack": 5, "use": "drink", "brew": "resist_radiant", "text": "урон светом, и лучом маяка тоже, вполовину до отдыха"},
	"antitoxin": {"name": "Противоядие", "page": 96, "stack": 5, "use": "drink", "brew": "antitoxin", "text": "преимущество в спасбросках от яда до отдыха"},
	"acid": {"name": "Склянка кислоты", "page": 94, "stack": 5, "use": "throw", "dice": [2, 6], "harm": "acid", "text": "бросок до 6 м: 2d6 кислотой, спасбросок ЛОВ спасает"},
	"alchemist_fire": {"name": "Алхимический огонь", "page": 94, "stack": 5, "use": "throw", "dice": [1, 4], "harm": "fire", "text": "бросок до 6 м: 1d4 и цель горит; спасбросок ЛОВ спасает. Поджигает верёвку"},
	"caltrops": {"name": "Калтропы", "page": 96, "stack": 5, "use": "scatter", "text": "рассыпать под ноги: наступившему ЛОВ 15 или 1 урона и остановка"},
	"potion_speed": {"name": "Зелье скорости", "page": 236, "stack": 5, "use": "drink", "brew": "haste", "text": "минута Ускорения: шаг вдвое, +2 к КД, лишняя атака в раунд; без усталости после"},
	"boots_speed": {"name": "Сапоги скорости", "page": 214, "slot": "feet", "bond": true, "charges": 10, "use": "heels", "text": "щёлкнуть каблуками: минуту шаг вдвое, вдогонку бьют с помехой; 10 минут в день"},
	"scroll_missiles": {"name": "Свиток волшебной стрелы", "page": 244, "stack": 5, "use": "scroll", "spell": "missiles", "circle": 1, "list": ["wizard", "sorcerer"], "text": "I круг без ячейки: три стрелы по врагу"},
	"scroll_cure": {"name": "Свиток лечения ран", "page": 244, "stack": 5, "use": "scroll", "spell": "cure", "circle": 1, "list": ["bard", "priest", "druid", "paladin", "ranger"], "text": "I круг без ячейки: касанием 2d8 и ваша характеристика"},
	"scroll_bless": {"name": "Свиток благословения", "page": 244, "stack": 5, "use": "scroll", "spell": "bless", "circle": 1, "list": ["priest", "paladin"], "text": "I круг без ячейки: троим +1d4 к атакам и спасброскам"},
	"scroll_misty": {"name": "Свиток туманного шага", "page": 244, "stack": 5, "use": "scroll", "spell": "misty", "aim": "place", "circle": 2, "list": ["wizard", "sorcerer", "warlock"], "text": "II круг без ячейки: шаг на 9 м к прицелу"},
	"scroll_fireball": {"name": "Свиток огненного шара", "page": 244, "stack": 5, "use": "scroll", "spell": "fireball", "circle": 3, "list": ["wizard", "sorcerer"], "text": "III круг без ячейки: 8d6 огнём, спасбросок ЛОВ 15"},
	"scroll_haste": {"name": "Свиток ускорения", "page": 244, "stack": 5, "use": "scroll", "spell": "haste", "circle": 3, "list": ["wizard", "sorcerer"], "text": "III круг: товарищу или себе минута Ускорения, пока держите концентрацию; потом раунд усталости"},
	"scroll_revivify": {"name": "Свиток возрождения", "page": 244, "stack": 5, "use": "scroll", "spell": "revivify", "circle": 3, "list": ["priest", "druid", "paladin", "ranger"], "text": "III круг: погибший меньше минуты назад рядом с вами встаёт с 1 HP"},
	"healer_kit": {"name": "Набор целителя", "page": 97, "charges": 10, "text": "первая помощь (E) стабилизирует без броска"},
}
## What the belt holds goes by these numbers in commands, everything else by its own.
const BELTS := {-1: "potion_healing", -2: "arrows"}
const BREWS := {
	"heroism": "героизм", "giant": "сила великана", "resist_radiant": "свет вполовину", "antitoxin": "противоядие",
}


static func fits(kind: String, cls: String, casts: bool) -> bool:
	if ALL[kind].has("list"): # a scroll
		return cls in ALL[kind]["list"]
	var who: Variant = ALL[kind].get("who", [])
	return casts if who is String else (who as Array).is_empty() or cls in who


static func wearable(kind: String) -> bool:
	return ALL[kind].has("slot")


static func arm_of(weapon: String) -> Array:
	return ARMS.get(weapon.trim_suffix(" вдогонку").trim_suffix(" с размаха"), [])


## A hero's own numbers with everything that works on them laid over. The untouched ones
## stay under "bare"; with nothing to add the result is the bare numbers themselves.
static func fitted(own: Dictionary, kinds: Array, brews: Dictionary = {}) -> Dictionary:
	var bare: Dictionary = own.get("bare", own)
	if kinds.is_empty() and not brews.has("giant"):
		return bare
	var out := bare.duplicate(true)
	out["bare"] = bare
	var gear := {"ac": 0, "guard": 0, "saves": 0, "checks": 0, "aim": 0, "shots": 0, "blur": 0, "eager": [], "edges": {}, "worn": kinds.duplicate()}
	var scores := {"str": 21} if brews.has("giant") else {}
	for kind: String in kinds:
		var facts: Dictionary = ALL[kind]
		for field: String in ["ac", "guard", "saves", "checks", "aim", "shots", "blur"]:
			gear[field] += int(facts.get(field, 0))
		gear["eager"].append_array(facts.get("eager", []))
		if facts.has("arm"):
			gear["edges"][facts["arm"]] = maxi(facts["edge"], gear["edges"].get(facts["arm"], 0))
		for ability: String in facts.get("score", {}):
			scores[ability] = maxi(facts["score"][ability], scores.get(ability, 0))
	for ability: String in scores:
		var gain := Skills.modifier(maxi(scores[ability], int(bare["abilities"][ability]))) - Skills.modifier(int(bare["abilities"][ability]))
		out["abilities"][ability] = maxi(scores[ability], int(bare["abilities"][ability]))
		out[ability + "_save"] += gain
		if ability == "str":
			out["athletics"] += gain
		if ability == "con":
			out["max_hp"] += gain * LEVEL
	for ability: String in ["str", "dex", "con", "int", "wis", "cha"]:
		out[ability + "_save"] += gear["saves"]
	out["ac"] += gear["ac"]
	out["athletics"] += gear["checks"]
	out["gear"] = gear
	return out


## What the worn things add to one attack: [to hit, damage]. A weapon counts with the
## better of its abilities; everything shot that is no weapon is a spell.
static func edge(stats: Dictionary, weapon: String, ranged: bool) -> Array[int]:
	if not stats.has("gear"):
		return [0, 0]
	var gear: Dictionary = stats["gear"]
	var arm := arm_of(weapon)
	if arm.is_empty():
		return [gear["aim"] if ranged else 0, 0]
	var plus: int = gear["edges"].get(arm[0], 0)
	var best := func(from: Dictionary) -> int: return (arm[1] as Array).map(func(ability: String) -> int: return Skills.modifier(int(from["abilities"][ability]))).max()
	var gain: int = maxi(0, best.call(stats) - best.call(stats["bare"]))
	return [plus + gain, plus + gain + (gear["shots"] as int if arm[2] == "bow" else 0)]


## Problems in the table itself; an empty list means it is sound.
static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for kind: String in ALL:
		var facts: Dictionary = ALL[kind]
		for field: String in ["name", "page", "text"]:
			if not facts.has(field):
				out.append("%s: нет поля %s" % [kind, field])
		if facts.has("slot") and not SLOTS.has(facts["slot"]):
			out.append("%s: нет такого места на теле" % kind)
		if facts.has("arm") and not ARMS.values().any(func(arm: Array) -> bool: return arm[0] == facts["arm"]):
			out.append("%s: нет такого оружия" % kind)
		if int(facts.has("slot")) + int(facts.has("belt")) + int(facts.has("stack")) + int(kind == "healer_kit") != 1:
			out.append("%s: непонятно, где лежит" % kind)
		if facts.has("brew") and not BREWS.has(facts["brew"]) and facts["brew"] not in ["invisible", "haste"]:
			out.append("%s: нет такого действия" % kind)
		if facts.get("use", "") == "scroll" and (not facts.has("spell") or int(facts.get("circle", 0)) not in [1, 2, 3] or facts.get("list", []).is_empty() or not facts["list"].all(func(cls: String) -> bool: return CASTING.has(cls))):
			out.append("%s: свиток описан не до конца" % kind)
	return out
