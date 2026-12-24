extends RefCounted
## Every ability of a hero under one permanent name. The interface, the book, the voice
## and the checks read this table; the rules themselves stay in sim/powers.gd, and every
## number shown to the player comes from config.gd, where the server takes it too.
##
## key: 0 is the left button, 1-4 the ability keys; alt: together with Shift. voice: the game name and the short
## formula of a spell; both mean the same action. heard: how the recogniser writes the same
## words, because its dictionary lacks some of them. aim: what has to be pointed at; "ally"
## falls back to the hero, "friend" is somebody else. with: a spell without a key of its own
## is reached through this one.

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Arms := preload("res://core/arms.gd")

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

	"fists": {"class": "monk", "key": 0, "name": "Удар рукой или ногой", "aim": "foe"},
	"flurry": {"class": "monk", "key": 1, "name": "Шквал ударов", "aim": "foe"},
	"flurry_style": {"class": "monk", "key": 1, "alt": true, "name": "Приём шквала", "aim": "self"},
	"wind_step": {"class": "monk", "key": 2, "name": "Поступь ветра", "aim": "self"},
	"patience": {"class": "monk", "key": 2, "alt": true, "name": "Терпеливая оборона", "aim": "self"},
	"stunning_strike": {"class": "monk", "key": 3, "name": "Оглушающий удар", "aim": "self"},
	"renewal": {"class": "monk", "key": 3, "alt": true, "name": "Собраться с духом", "aim": "self"},
	"dagger": {"class": "monk", "key": 4, "name": "Метнуть кинжал", "aim": "foe"},

	"oath_sword": {"class": "paladin", "key": 0, "name": "Удар мечом", "aim": "foe"},
	"smite": {"class": "paladin", "key": 1, "name": "Кара наготове", "aim": "self"},
	"smite_choice": {"class": "paladin", "key": 1, "alt": true, "name": "Выбрать кару", "aim": "self"},
	"divine_smite": {"class": "paladin", "key": -1, "with": 1, "name": "Божественная кара", "aim": "self", "circle": 1,
		"voice": ["Божественная кара", "Свет, карай"], "heard": []},
	"searing_smite": {"class": "paladin", "key": -2, "with": 1, "name": "Жгучая кара", "aim": "self", "circle": 1,
		"voice": ["Жгучая кара", "Огонь, карай"], "heard": []},
	"shining_smite": {"class": "paladin", "key": -3, "with": 1, "name": "Сияющая кара", "aim": "self", "circle": 2,
		"voice": ["Сияющая кара", "Заря, карай"], "heard": []},
	"lay_on_hands": {"class": "paladin", "key": 2, "name": "Наложение рук", "aim": "ally",
		"voice": ["Наложение рук", "Руки, лечите"], "heard": []},
	"portion": {"class": "paladin", "key": 2, "alt": true, "name": "Сколько отдать", "aim": "self"},
	"sacred_weapon": {"class": "paladin", "key": 3, "name": "Священное оружие", "aim": "self",
		"voice": ["Священное оружие", "Сталь, сияй"], "heard": []},
	"divine_sense": {"class": "paladin", "key": 3, "alt": true, "name": "Божественное чутьё", "aim": "self"},
	"command": {"class": "paladin", "key": 4, "name": "Властный приказ", "aim": "foe", "circle": 1,
		"voice": ["Властный приказ", "Враг, повинуйся"], "heard": []},
	"vow_faith": {"class": "paladin", "key": 4, "alt": true, "name": "Щит веры", "aim": "ally", "circle": 1,
		"voice": ["Щит веры", "Вера, храни"], "heard": ["веры храни"]},

	"ranger_weapons": {"class": "ranger", "key": 0, "name": "Лук и клинки", "aim": "foe"},
	"hunters_mark": {"class": "ranger", "key": 1, "name": "Метка охотника", "aim": "foe", "circle": 1,
		"voice": ["Метка охотника", "Добыча, беги"], "heard": []},
	"hunters_prey": {"class": "ranger", "key": 1, "alt": true, "name": "Приём охотника", "aim": "self"},
	"ensnare": {"class": "ranger", "key": 2, "name": "Цепкие лозы", "aim": "self", "circle": 1,
		"voice": ["Цепкие лозы", "Лозы, держите"], "heard": []},
	"longstrider": {"class": "ranger", "key": 2, "alt": true, "name": "Скороход", "aim": "ally", "circle": 1,
		"voice": ["Скороход", "Попутный ветер"], "heard": []},
	"spike_growth": {"class": "ranger", "key": 3, "name": "Заросли шипов", "aim": "place", "circle": 2,
		"voice": ["Заросли шипов", "Шипы, растите"], "heard": []},
	"trackless": {"class": "ranger", "key": 3, "alt": true, "name": "Тихий шаг", "aim": "self", "circle": 2,
		"voice": ["Тихий шаг", "Шаги, тише"], "heard": []},
	"hound": {"class": "ranger", "key": 4, "name": "Команда собаке", "aim": "foe"},
	"hound_attack": {"class": "ranger", "key": -1, "with": 4, "name": "Собака: взять", "aim": "foe",
		"voice": ["Пёс, взять", "Взять его"], "heard": []},
	"hound_heel": {"class": "ranger", "key": -2, "with": 4, "name": "Собака: рядом", "aim": "self",
		"voice": ["Пёс, рядом", "Пёс, ко мне"], "heard": []},
	"hound_stay": {"class": "ranger", "key": -3, "with": 4, "name": "Собака: место", "aim": "self",
		"voice": ["Пёс, место", "Пёс, сидеть"], "heard": []},
	"ranger_healing": {"class": "ranger", "key": 4, "alt": true, "name": "Лечение ран", "aim": "ally", "circle": 1,
		"voice": ["Лечение ран", "Раны, затянитесь"], "heard": ["раны затяните с", "раны затяните"]},

	# Orders to whoever came at a call; heard only while that companion lives (see game_view.gd).
	"familiar_attack": {"class": "pet", "key": -4, "spell": "find_familiar", "order": "attack", "name": "Помощник: мешать", "aim": "foe",
		"voice": ["Помощник, отвлеки", "Дух, отвлеки"], "heard": []},
	"familiar_heel": {"class": "pet", "key": -5, "spell": "find_familiar", "order": "heel", "name": "Помощник: ко мне", "aim": "self",
		"voice": ["Помощник, ко мне", "Дух, ко мне"], "heard": []},
	"familiar_go": {"class": "pet", "key": -6, "spell": "find_familiar", "order": "go", "name": "Помощник: туда", "aim": "place",
		"voice": ["Помощник, туда", "Дух, разведай"], "heard": []},
	"familiar_eyes": {"class": "pet", "key": -7, "spell": "find_familiar", "order": "special", "name": "Помощник: его глазами", "aim": "self",
		"voice": ["Помощник, покажи", "Дух, покажи"], "heard": []},
	"steed_attack": {"class": "pet", "key": -8, "spell": "find_steed", "order": "attack", "name": "Скакун: бить", "aim": "foe",
		"voice": ["Скакун, бей", "Верный друг, вперёд"], "heard": []},
	"steed_heel": {"class": "pet", "key": -9, "spell": "find_steed", "order": "heel", "name": "Скакун: ко мне", "aim": "self",
		"voice": ["Скакун, ко мне", "Верный друг, ко мне"], "heard": []},
	"steed_stay": {"class": "pet", "key": -10, "spell": "find_steed", "order": "stay", "name": "Скакун: ждать", "aim": "self",
		"voice": ["Скакун, стой", "Верный друг, стой"], "heard": []},
	"dead_attack": {"class": "pet", "key": -11, "spell": "animate_dead", "order": "attack", "name": "Мертвецы: взять", "aim": "foe",
		"voice": ["Мертвецы, взять", "Мёртвые, взять"], "heard": []},
	"dead_heel": {"class": "pet", "key": -12, "spell": "animate_dead", "order": "heel", "name": "Мертвецы: ко мне", "aim": "self",
		"voice": ["Мертвецы, ко мне", "Мёртвые, ко мне"], "heard": []},
	"dead_stay": {"class": "pet", "key": -13, "spell": "animate_dead", "order": "stay", "name": "Мертвецы: ждать", "aim": "self",
		"voice": ["Мертвецы, место", "Мёртвые, стойте"], "heard": []},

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

	"sorcerous_burst": {"class": "sorcerer", "key": 0, "name": "Вспышка силы", "aim": "foe", "circle": 0, "word": "вспышка",
		"voice": ["Вспышка силы", "Стихия, бей"], "heard": []},
	"chromatic_orb": {"class": "sorcerer", "key": 1, "name": "Цветная сфера", "aim": "foe", "circle": 1,
		"voice": ["Цветная сфера", "Сфера, скачи"], "heard": []},
	"element": {"class": "sorcerer", "key": 1, "alt": true, "name": "Сменить стихию", "aim": "self"},
	"dragon_breath": {"class": "sorcerer", "key": 2, "name": "Дыхание дракона", "aim": "ally", "circle": 2,
		"voice": ["Дыхание дракона", "Дракон, дыши"], "heard": []},
	"innate_sorcery": {"class": "sorcerer", "key": 2, "alt": true, "name": "Врождённая магия", "aim": "self",
		"voice": ["Врождённая магия", "Кровь, проснись"], "heard": []},
	"sorcerer_fireball": {"class": "sorcerer", "key": 3, "name": "Огненный шар", "aim": "place", "circle": 3, "word": "шар",
		"voice": ["Огненный шар", "Пламя, взорвись"],
		"heard": ["пламя взорви", "пламя взорви с", "пламя взорвите", "пламя зори с"]},
	"dread": {"class": "sorcerer", "key": 3, "alt": true, "name": "Ужас", "aim": "line", "circle": 3,
		"voice": ["Волна ужаса", "Ужас, гони"], "heard": []},
	"metamagic": {"class": "sorcerer", "key": 4, "name": "Приём метамагии", "aim": "self"},
	"font_of_magic": {"class": "sorcerer", "key": 4, "alt": true, "name": "Источник магии", "aim": "self"},
	"sorcerer_shield": {"class": "sorcerer", "key": -1, "name": "Щит", "aim": "self", "circle": 1,
		"voice": ["Щит", "Щит, прикрой"], "heard": []},

	"eldritch_blast": {"class": "warlock", "key": 0, "name": "Мистический заряд", "aim": "foe", "circle": 0, "word": "заряд",
		"voice": ["Мистический заряд", "Бездна, ударь"], "heard": []},
	"hex": {"class": "warlock", "key": 1, "name": "Сглаз", "aim": "foe", "circle": 3,
		"voice": ["Сглаз", "Дурной глаз"], "heard": []},
	"hex_ability": {"class": "warlock", "key": 1, "alt": true, "name": "Чему мешает сглаз", "aim": "self"},
	"darkness": {"class": "warlock", "key": 2, "name": "Тьма", "aim": "place", "circle": 3,
		"voice": ["Тьма, накрой", "Ночь, опустись"], "heard": []},
	"suggestion": {"class": "warlock", "key": 2, "alt": true, "name": "Внушение", "aim": "foe", "circle": 3,
		"voice": ["Внушение", "Уходи и забудь"], "heard": []},
	"scorching_ray": {"class": "warlock", "key": 3, "name": "Палящие лучи", "aim": "foe", "circle": 3,
		"voice": ["Палящий луч", "Лучи, жгите"], "heard": []},
	"hold_person": {"class": "warlock", "key": 3, "alt": true, "name": "Удержание личности", "aim": "foe", "circle": 3,
		"voice": ["Удержание личности", "Замри, человек"], "heard": []},
	"pact_way": {"class": "warlock", "key": 4, "name": "Сменить оружие договора", "aim": "self"},
	"pact_panel": {"class": "warlock", "key": 4, "alt": true, "name": "Договор и воззвания", "aim": "self"},
	"hellish_rebuke": {"class": "warlock", "key": -1, "name": "Адское возмездие", "aim": "self", "circle": 3,
		"voice": ["Адское возмездие", "Пламя, отомсти"], "heard": []},
	"pact_blade": {"class": "warlock", "key": -2, "with": 4, "name": "Клинок договора", "aim": "self", "way": "blade",
		"voice": ["Клинок договора", "Клинок, явись"], "heard": []},
	"tome_flame": {"class": "warlock", "key": -3, "with": 4, "name": "Священное пламя", "aim": "foe", "circle": 0, "way": "flame",
		"voice": ["Священное пламя", "Свет, порази"], "heard": []},
	"tome_mock": {"class": "warlock", "key": -4, "with": 4, "name": "Злая насмешка", "aim": "foe", "circle": 0, "way": "mock",
		"voice": ["Злая насмешка", "Хохот, порази"], "heard": []},

	"sacred_flame": {"class": "priest", "key": 0, "name": "Священное пламя", "aim": "foe", "circle": 0,
		"voice": ["Священное пламя", "Свет, порази"], "heard": []},
	"healing_word": {"class": "priest", "key": 1, "name": "Лечащее слово", "aim": "ally", "circle": 1,
		"voice": ["Лечащее слово", "Раны, затянитесь"],
		"heard": ["лечащий слово", "лечащего слово", "раны затяните с", "раны затяните"]},
	"bless": {"class": "priest", "key": 2, "name": "Благословение", "aim": "allies", "circle": 1,
		"voice": ["Благословение", "Свет, направляй"], "heard": []},
	"shield_of_faith": {"class": "priest", "key": 3, "name": "Щит веры", "aim": "ally", "circle": 1,
		"voice": ["Щит веры", "Вера, храни"], "heard": ["веры храни"]},
	"divine_spark": {"class": "priest", "key": 4, "name": "Божественная искра", "aim": "any",
		"voice": ["Божественная искра", "Искра, гори"], "heard": []},

	"vicious_mockery": {"class": "bard", "key": 0, "name": "Злая насмешка", "aim": "foe", "circle": 0,
		"voice": ["Злая насмешка", "Хохот, порази"], "heard": []},
	"bardic_inspiration": {"class": "bard", "key": 1, "name": "Вдохновение", "aim": "friend",
		"voice": ["Вдохновение", "Песня, веди"], "heard": []},
	"dissonant_whispers": {"class": "bard", "key": 2, "name": "Шёпот разлада", "aim": "foe", "circle": 1,
		"voice": ["Шёпот разлада", "Страх, гони"], "heard": []},
	"hypnotic_pattern": {"class": "bard", "key": 3, "name": "Гипнотический узор", "aim": "place", "circle": 3,
		"voice": ["Гипнотический узор", "Узор, замани"], "heard": []},
	"bard_healing": {"class": "bard", "key": 4, "name": "Лечащее слово", "aim": "ally", "circle": 1,
		"voice": ["Лечащее слово", "Раны, затянитесь"],
		"heard": ["лечащий слово", "лечащего слово", "раны затяните с", "раны затяните"]},

	"starry_wisp": {"class": "druid", "key": 0, "name": "Звёздный огонёк", "aim": "foe", "circle": 0,
		"voice": ["Звёздный огонёк", "Звезда, сияй"], "heard": []},
	"wild_shape": {"class": "druid", "key": 1, "name": "Звериный облик", "aim": "self",
		"voice": ["Звериный облик", "Зверь, проснись"], "heard": []},
	"entangle": {"class": "druid", "key": 2, "name": "Цепкие корни", "aim": "place", "circle": 1,
		"voice": ["Цепкие корни", "Корни, держите"], "heard": []},
	"lands_aid": {"class": "druid", "key": 2, "alt": true, "name": "Дары земли", "aim": "place",
		"voice": ["Дары земли", "Земля, исцели"], "heard": []},
	"call_lightning": {"class": "druid", "key": 3, "name": "Призыв молнии", "aim": "place", "circle": 3,
		"voice": ["Призыв молнии", "Небо, ударь"], "heard": []},
	"cure_wounds": {"class": "druid", "key": 4, "name": "Лечение ран", "aim": "ally", "circle": 1,
		"voice": ["Лечение ран", "Раны, затянитесь"], "heard": ["раны затяните с", "раны затяните"]},
}


static func of(kind: String) -> Array:
	return ALL.keys().filter(func(id: String) -> bool: return ALL[id]["class"] == kind)


static func spoken(kind: String) -> Array:
	return of(kind).filter(func(id: String) -> bool: return ALL[id].has("voice"))


static func by_key(kind: String, key: int, alt := false) -> String:
	for id: String in ALL:
		if ALL[id]["class"] == kind and ALL[id]["key"] == key and ALL[id].has("alt") == alt:
			return id
	return ""


## What the ability does, with the numbers the server uses.
static func about(id: String) -> String:
	match id:
		"fire_bolt":
			return "враг или верёвка, до %d м" % Arms.ALL["fire_bolt"]["far"]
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
			return "враг, до %d м, спасбросок ЛОВ" % Arms.ALL["sacred_flame"]["far"]
		"sorcerous_burst":
			return "враг, скоба или верёвка, до %d м: %s вашей стихией, восьмёрки добавляют кость" % [Arms.ALL["sorcerous_burst"]["far"], Arms.text("sorcerous_burst")]
		"chromatic_orb":
			return "враг, до %d м: 3d8 вашей стихией; две одинаковые кости — скачет к следующему" % C.ORB_RANGE
		"dragon_breath":
			return "касанием: союзник или вы %s дышите стихией, конус %s м, 3d6" % [Clock.A_MINUTE, str(C.BREATH_LENGTH).replace(".", ",")]
		"innate_sorcery":
			return Clock.A_MINUTE + ": атаки заклинаний с преимуществом, СЛ спасброска +1"
		"sorcerer_fireball":
			return "взрыв %d м, до %d м, задевает и своих" % [C.FIREBALL_RADIUS, C.FIREBALL_RANGE]
		"dread":
			return "конус %d м, спасбросок МУД или бегут прочь каждый раунд" % C.DREAD_LENGTH
		"sorcerer_shield":
			return "КД +%d при первом попадании" % C.SHIELD_AC
		"eldritch_blast":
			return "два луча по %s, до %d м; щёлкните по второй цели — и второй луч уйдёт в неё" % [Arms.text("eldritch_blast"), Arms.ALL["eldritch_blast"]["far"]]
		"hex":
			return "враг, до %d м: каждое ваше попадание +1d6; с павшего переходит даром" % C.HEX_RANGE
		"darkness":
			return "шар %s м, до %d м: внутрь и наружу не видит никто, кроме вас" % [str(C.GLOOM_RADIUS).replace(".", ","), C.GLOOM_RANGE]
		"suggestion":
			return "враг, до %d м, спасбросок МУД или уходит, пока его не ранят" % C.SUGGEST_RANGE
		"scorching_ray":
			return "четыре луча по 2d6 огнём, до %d м; каждый можно послать в своего врага" % C.BLAST_RANGE
		"hold_person":
			return "до двух людей, %d м, спасбросок МУД или не шевелятся; вблизи по ним только криты" % C.HOLD_RANGE
		"hellish_rebuke":
			return "ранившему вас: %dd10 огнём, спасбросок ЛОВ — половина" % C.REBUKE_DICE
		"pact_blade":
			return "клинок из пустоты: %s, до него рукой подать" % Arms.text("pact")
		"tome_flame":
			return "из книги: враг, до %d м, спасбросок ЛОВ" % Arms.ALL["sacred_flame"]["far"]
		"tome_mock":
			return "из книги: враг, до %d м, спасбросок МУД; следующий его удар с помехой" % Arms.ALL["vicious_mockery"]["far"]
		"healing_word", "bard_healing":
			return "союзник или вы, до %d м" % C.HEAL_RANGE
		"bless":
			return "вы и ближние, до %d м, +1d4" % C.BLESS_RANGE
		"shield_of_faith", "vow_faith":
			return "союзник или вы, КД +%d" % C.FAITH_AC
		"divine_spark":
			return "лечит своего или жжёт врага, до %d м" % C.SPARK_RANGE
		"vicious_mockery":
			return "враг, до %d м, спасбросок МУД; следующий его удар с помехой" % Arms.ALL["vicious_mockery"]["far"]
		"bardic_inspiration":
			return "союзник, до %d м: кость d%d к проваленному броску" % [C.BARD_RANGE, C.BARDIC_DIE]
		"dissonant_whispers":
			return "враг, до %d м, спасбросок МУД или бежит прочь" % C.BARD_RANGE
		"hypnotic_pattern":
			return "квадрат %d × %d м, до %d м, завораживает" % [C.PATTERN_SIZE, C.PATTERN_SIZE, C.PATTERN_RANGE]
		"starry_wisp":
			return "враг, скоба или верёвка, до %d м; невидимка светится" % Arms.ALL["starry_wisp"]["far"]
		"wild_shape":
			return "выбранный зверь и обратно; в нём не колдуют"
		"entangle":
			return "квадрат %d × %d м, до %d м, спасбросок СИЛ или держат" % [C.ENTANGLE_SIZE, C.ENTANGLE_SIZE, C.ENTANGLE_RANGE]
		"lands_aid":
			return "круг %d м: врагам 2d6, самому раненому своему +2d6; тратит облик" % C.LAND_RADIUS
		"call_lightning":
			return "3d10, до %d м; пока держите тучу, ячейка нужна только на первую" % C.STORM_RANGE
		"cure_wounds":
			return "касанием: союзник или вы, 2d8+4"
		"ranger_healing":
			return "касанием: союзник или вы, 2d8+3"
		"hunters_mark":
			return "враг, до %d м: каждое ваше попадание +1d6; с павшего переходит даром" % C.MARK_RANGE
		"ensnare":
			return "следующее попадание: спасбросок СИЛ или лозы держат и ранят, 1d6 каждые %s" % Clock.ROUND
		"longstrider":
			return "касанием: союзник или вы, на треть быстрее целый час"
		"spike_growth":
			return "круг %d м, до %d м: 2d4 за каждые полтора метра пути, и своим тоже" % [C.SPIKE_RADIUS, C.SPIKE_RANGE]
		"trackless":
			return "вы и ближние, %d м: Скрытность +%d; ещё раз — спрятаться" % [C.TRACKLESS_RADIUS, C.TRACKLESS_BONUS]
		"hound_attack":
			return "собака бежит к врагу и кусает; павшего меняет на следующего"
		"hound_heel":
			return "собака возвращается к вам"
		"hound_stay":
			return "собака ждёт там, где стоит"
		"familiar_attack":
			return "летит или бежит к врагу и мешает ему: следующий удар точнее"
		"familiar_heel", "steed_heel", "dead_heel":
			return "возвращается к вам"
		"familiar_go":
			return "туда, куда вы смотрите, и ждать"
		"familiar_eyes":
			return "%s видите его глазами" % Clock.during(C.ROUND)
		"steed_attack", "dead_attack":
			return "бьёт врага под прицелом"
		"steed_stay", "dead_stay":
			return "ждёт там, где стоит"
		"divine_smite":
			return "следующее попадание: +2d8 светом; промах ничего не тратит"
		"searing_smite":
			return "следующее попадание: +1d6 огнём, и цель горит каждые %s" % Clock.ROUND
		"shining_smite":
			return "следующее попадание: +2d6 светом, и по цели бьют с преимуществом"
		"lay_on_hands":
			return "касанием: союзник или вы, из запаса в %d HP; яд снимается за %d" % [C.LAY_POOL, C.LAY_CURE]
		"sacred_weapon":
			return "меч светится %s: +%d к попаданию" % [Clock.TEN_MINUTES, C.BLADE_BONUS]
		"command":
			return "враг, до %d м, спасбросок МУД или падает и теряет ход" % C.COMMAND_RANGE
	return ""


## Problems in the table itself; an empty list means it is sound.
static func faults(table: Dictionary = ALL) -> PackedStringArray:
	var out := PackedStringArray()
	var keys := {}
	var phrases := {}
	for id: String in table:
		var entry: Dictionary = table[id]
		if entry["class"] == "pet":
			if not entry.has("spell") or not entry.has("order") or entry.has("circle"):
				out.append("%s: кому приказ и какой" % id)
		elif not C.HEROES.has(entry["class"]):
			out.append("%s: нет класса %s" % [id, entry["class"]])
		var place := "%s %d%s" % [entry["class"], entry["key"], " Shift" if entry.has("alt") else ""]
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
