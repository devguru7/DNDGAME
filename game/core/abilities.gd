extends RefCounted
## Every ability of a hero under one permanent name. The interface, the book, the voice
## and the checks read this table; the rules themselves stay in sim/powers.gd, and every
## number shown to the player comes from config.gd, where the server takes it too.
##
## key: 0 is the left button, 1-4 the ability keys; alt: together with Shift. voice: the game name and the short
## formula of a spell; both mean the same action. heard: how the recogniser writes the same
## words, because its dictionary lacks some of them. aim: how it is aimed, a line of AIMS; the
## spells of the book call the same "shape". play: the game of the hands in the new way of
## fighting, only where it is not the way the class casts, see plays.gd. with: a spell without a
## key of its own is reached through this one. keeps: it needs concentration, and this is its word in Actor.conc. quick: the main bonus action of the class, one for each, which in the new way
## of fighting has a second key of its own (view/controls.gd, quick).

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Arms := preload("res://core/arms.gd")
const Stocks := preload("res://core/stocks.gd")
const Turns := preload("res://core/turns.gd")

## What of his turn a hero gives for what is no spell of a circle, and for a spell that is not a whole action: for the panel of the screen
## only, the server has its own say in the files of the classes, and test_deed_bar.gd holds the two together. Whatever is not here takes a
## whole action when it has a circle, else nothing.
const TAKES := {"shove": Turns.BLOW, "grapple": Turns.BLOW, "heave": Turns.BLOW, "hatchet": Turns.BLOW, "dagger": Turns.BLOW,
	"divine_spark": Turns.MAGIC, "lands_aid": Turns.MAGIC, "second_wind": Turns.BONUS, "misty_step": Turns.BONUS, "cunning_action": Turns.BONUS,
	"hide": Turns.BONUS, "healing_word": Turns.BONUS, "shield_of_faith": Turns.BONUS, "rage": Turns.BONUS, "bardic_inspiration": Turns.BONUS,
	"bard_healing": Turns.BONUS, "wild_shape": Turns.BONUS, "flurry": Turns.BONUS, "wind_step": Turns.BONUS, "patience": Turns.BONUS,
	"lay_on_hands": Turns.BONUS, "divine_sense": Turns.BONUS, "vow_faith": Turns.BONUS, "hunters_mark": Turns.BONUS, "hound": Turns.BONUS, "ensnare": "",
	"dragon_breath": Turns.BONUS, "innate_sorcery": Turns.BONUS, "hex": Turns.BONUS, "pact_way": Turns.BONUS}
## And out of which stock (core/stocks.gd), when it is not a slot.
const SPENDS := {"second_wind": "winds", "action_surge": "surges", "rage": "rages", "hatchet": "hatchets", "bardic_inspiration": "verses", "wild_shape": "shapes",
	"lands_aid": "shapes", "flurry": "poise", "wind_step": "poise", "patience": "poise", "dagger": "daggers", "lay_on_hands": "lay", "divine_spark": "sparks",
	"sacred_weapon": "sparks", "divine_sense": "sparks", "innate_sorcery": "innates"}

## What has to be under the crosshair, and whether the place or the bodies are shown while the key
## is down and the thing happens when it is let go. The screen draws and the keys send by this.
const AIMS := {
	"self": false, # nobody: the hero, or what the hero is about to do
	"foe": false,
	"beside": false, # a foe the hands reach; with nobody under the crosshair, the nearest around
	"foes": true, # a foe, and the game finds whom else it takes
	"ally": false, # a companion, or else the hero
	"friend": false, # a companion and never the hero
	"touch": false, # a companion; or else whoever lies at arm's length, the hero, the worst wounded beside
	"any": false, # a companion is helped, a foe is hurt
	"allies": true, # the hero and those around, the one under the crosshair first
	"place": true, # a point of the floor, or the foe under the crosshair
	"line": true, # a strip or a cone from the hero, wherever they look
}

const ALL := {
	"sword": {"class": "fighter", "key": 0, "name": "Удар мечом", "aim": "foe", "play": "aim"},
	"shove": {"class": "fighter", "key": 1, "name": "Толкнуть", "aim": "beside", "play": "none"},
	"second_wind": {"class": "fighter", "key": 2, "quick": true, "name": "Второе дыхание", "aim": "self", "play": "none"},
	"action_surge": {"class": "fighter", "key": 3, "name": "Всплеск действий", "aim": "self", "play": "none"},
	"grapple": {"class": "fighter", "key": 4, "name": "Захват", "aim": "beside", "play": "rhythm"},
	"rogue_strike": {"class": "rogue", "key": 0, "name": "Выстрел или укол", "aim": "foe", "play": "aim"},
	"swap_weapon": {"class": "rogue", "key": 1, "name": "Сменить оружие", "aim": "self", "play": "none"},
	"cunning_action": {"class": "rogue", "key": 2, "quick": true, "name": "Отход или рывок", "aim": "self", "play": "none"},
	"hide": {"class": "rogue", "key": 3, "name": "Спрятаться", "aim": "self", "play": "none"},
	"cunning_strike": {"class": "rogue", "key": 4, "name": "Скрытый удар", "aim": "self", "play": "none"},
	"great_axe": {"class": "barbarian", "key": 0, "name": "Удар секирой", "aim": "foe", "play": "aim"},
	"heave": {"class": "barbarian", "key": 1, "name": "Отбросить", "aim": "beside", "play": "none"},
	"rage": {"class": "barbarian", "key": 2, "quick": true, "name": "Ярость", "aim": "self", "play": "rhythm"},
	"reckless": {"class": "barbarian", "key": 3, "name": "Безрассудная атака", "aim": "self", "play": "none"},
	"hatchet": {"class": "barbarian", "key": 4, "name": "Метнуть топорик", "aim": "foe", "play": "aim"},

	"fists": {"class": "monk", "key": 0, "name": "Удар рукой или ногой", "aim": "foe", "play": "aim"},
	"flurry": {"class": "monk", "key": 1, "quick": true, "name": "Шквал ударов", "aim": "beside", "play": "notes"},
	"flurry_style": {"class": "monk", "key": 1, "alt": true, "name": "Приём шквала", "aim": "self", "play": "none"},
	"wind_step": {"class": "monk", "key": 2, "name": "Поступь ветра", "aim": "self", "play": "none"},
	"patience": {"class": "monk", "key": 2, "alt": true, "name": "Терпеливая оборона", "aim": "self", "play": "none"},
	"stunning_strike": {"class": "monk", "key": 3, "name": "Оглушающий удар", "aim": "self", "play": "aim"},
	"renewal": {"class": "monk", "key": 3, "alt": true, "name": "Собраться с духом", "aim": "self", "play": "none"},
	"dagger": {"class": "monk", "key": 4, "name": "Метнуть кинжал", "aim": "foe", "play": "aim"},

	"oath_sword": {"class": "paladin", "key": 0, "name": "Удар мечом", "aim": "foe", "play": "aim"},
	"smite": {"class": "paladin", "key": 1, "name": "Кара наготове", "aim": "self", "play": "window"},
	"smite_choice": {"class": "paladin", "key": 1, "alt": true, "name": "Выбрать кару", "aim": "self", "play": "none"},
	"divine_smite": {"class": "paladin", "key": -1, "with": 1, "name": "Божественная кара", "aim": "self", "play": "window", "circle": 1,
		"voice": ["Божественная кара", "Свет, карай"], "heard": []},
	"searing_smite": {"class": "paladin", "key": -2, "with": 1, "name": "Жгучая кара", "aim": "self", "play": "window", "circle": 1,
		"voice": ["Жгучая кара", "Огонь, карай"], "heard": []},
	"shining_smite": {"class": "paladin", "key": -3, "with": 1, "name": "Сияющая кара", "aim": "self", "play": "window", "circle": 2,
		"voice": ["Сияющая кара", "Заря, карай"], "heard": []},
	"lay_on_hands": {"class": "paladin", "key": 2, "quick": true, "name": "Наложение рук", "aim": "touch", "play": "hold",
		"voice": ["Наложение рук", "Руки, лечите"], "heard": []},
	"portion": {"class": "paladin", "key": 2, "alt": true, "name": "Сколько отдать", "aim": "self", "play": "none"},
	"sacred_weapon": {"class": "paladin", "key": 3, "name": "Священное оружие", "aim": "self", "play": "hold",
		"voice": ["Священное оружие", "Сталь, сияй"], "heard": []},
	"divine_sense": {"class": "paladin", "key": 3, "alt": true, "name": "Божественное чутьё", "aim": "self", "play": "none"},
	"command": {"class": "paladin", "key": 4, "name": "Властный приказ", "aim": "foe", "play": "word", "circle": 1,
		"voice": ["Властный приказ", "Враг, повинуйся"], "heard": []},
	"vow_faith": {"class": "paladin", "key": 4, "alt": true, "name": "Щит веры", "aim": "ally", "circle": 1,
		"voice": ["Щит веры", "Вера, храни"], "heard": ["веры храни"]},

	"ranger_weapons": {"class": "ranger", "key": 0, "name": "Лук и клинки", "aim": "foe", "play": "draw"},
	"hunters_mark": {"class": "ranger", "keeps": "mark", "key": 1, "quick": true, "name": "Метка охотника", "aim": "foe", "circle": 1,
		"voice": ["Метка охотника", "Добыча, беги"], "heard": []},
	"hunters_prey": {"class": "ranger", "key": 1, "alt": true, "name": "Приём охотника", "aim": "self", "play": "none"},
	"ensnare": {"class": "ranger", "keeps": "ensnare", "key": 2, "name": "Цепкие лозы", "aim": "self", "play": "window", "circle": 1,
		"voice": ["Цепкие лозы", "Лозы, держите"], "heard": []},
	"longstrider": {"class": "ranger", "key": 2, "alt": true, "name": "Скороход", "aim": "ally", "circle": 1,
		"voice": ["Скороход", "Попутный ветер"], "heard": []},
	"spike_growth": {"class": "ranger", "keeps": "spikes", "key": 3, "name": "Заросли шипов", "aim": "place", "circle": 2,
		"voice": ["Заросли шипов", "Шипы, растите"], "heard": []},
	"trackless": {"class": "ranger", "keeps": "trackless", "key": 3, "alt": true, "name": "Тихий шаг", "aim": "self", "circle": 2,
		"voice": ["Тихий шаг", "Шаги, тише"], "heard": []},
	"hound": {"class": "ranger", "key": 4, "name": "Команда собаке", "aim": "foe", "play": "none"},
	"hound_attack": {"class": "ranger", "key": -1, "with": 4, "name": "Собака: взять", "aim": "foe", "play": "none",
		"voice": ["Пёс, взять", "Взять его"], "heard": []},
	"hound_heel": {"class": "ranger", "key": -2, "with": 4, "name": "Собака: рядом", "aim": "self", "play": "none",
		"voice": ["Пёс, рядом", "Пёс, ко мне"], "heard": []},
	"hound_stay": {"class": "ranger", "key": -3, "with": 4, "name": "Собака: место", "aim": "self", "play": "none",
		"voice": ["Пёс, место", "Пёс, сидеть"], "heard": []},
	"ranger_healing": {"class": "ranger", "key": 4, "alt": true, "name": "Лечение ран", "aim": "touch", "play": "hold", "circle": 1,
		"voice": ["Лечение ран", "Раны, затянитесь"], "heard": ["раны затяните с", "раны затяните"]},

	# Orders to whoever came at a call; heard only while that companion lives (see game_view.gd).
	"familiar_attack": {"class": "pet", "key": -4, "spell": "find_familiar", "order": "attack", "name": "Помощник: мешать", "aim": "foe", "play": "none",
		"voice": ["Помощник, отвлеки", "Дух, отвлеки"], "heard": []},
	"familiar_heel": {"class": "pet", "key": -5, "spell": "find_familiar", "order": "heel", "name": "Помощник: ко мне", "aim": "self", "play": "none",
		"voice": ["Помощник, ко мне", "Дух, ко мне"], "heard": []},
	"familiar_go": {"class": "pet", "key": -6, "spell": "find_familiar", "order": "go", "name": "Помощник: туда", "aim": "place", "play": "none",
		"voice": ["Помощник, туда", "Дух, разведай"], "heard": []},
	"familiar_eyes": {"class": "pet", "key": -7, "spell": "find_familiar", "order": "special", "name": "Помощник: его глазами", "aim": "self", "play": "none",
		"voice": ["Помощник, покажи", "Дух, покажи"], "heard": []},
	"steed_attack": {"class": "pet", "key": -8, "spell": "find_steed", "order": "attack", "name": "Скакун: бить", "aim": "foe", "play": "none",
		"voice": ["Скакун, бей", "Верный друг, вперёд"], "heard": []},
	"steed_heel": {"class": "pet", "key": -9, "spell": "find_steed", "order": "heel", "name": "Скакун: ко мне", "aim": "self", "play": "none",
		"voice": ["Скакун, ко мне", "Верный друг, ко мне"], "heard": []},
	"steed_stay": {"class": "pet", "key": -10, "spell": "find_steed", "order": "stay", "name": "Скакун: ждать", "aim": "self", "play": "none",
		"voice": ["Скакун, стой", "Верный друг, стой"], "heard": []},
	"dead_attack": {"class": "pet", "key": -11, "spell": "animate_dead", "order": "attack", "name": "Мертвецы: взять", "aim": "foe", "play": "none",
		"voice": ["Мертвецы, взять", "Мёртвые, взять"], "heard": []},
	"dead_heel": {"class": "pet", "key": -12, "spell": "animate_dead", "order": "heel", "name": "Мертвецы: ко мне", "aim": "self", "play": "none",
		"voice": ["Мертвецы, ко мне", "Мёртвые, ко мне"], "heard": []},
	"dead_stay": {"class": "pet", "key": -13, "spell": "animate_dead", "order": "stay", "name": "Мертвецы: ждать", "aim": "self", "play": "none",
		"voice": ["Мертвецы, место", "Мёртвые, стойте"], "heard": []},

	"fire_bolt": {"class": "wizard", "key": 0, "name": "Огненный снаряд", "aim": "foe", "play": "aim", "circle": 0, "word": "снаряд",
		"voice": ["Огненный снаряд", "Искра, лети"], "heard": []},
	"fireball": {"class": "wizard", "key": 1, "name": "Огненный шар", "aim": "place", "circle": 3, "word": "шар",
		"voice": ["Огненный шар", "Пламя, взорвись"],
		"heard": ["пламя взорви", "пламя взорви с", "пламя взорвите", "пламя зори с"]},
	"misty_step": {"class": "wizard", "key": 2, "quick": true, "name": "Туманный шаг", "aim": "place", "circle": 2,
		"voice": ["Туманный шаг", "Туман, перенеси"], "heard": []},
	"ice": {"class": "wizard", "keeps": "ice", "key": 3, "name": "Ледяная полоса", "aim": "line", "circle": 2,
		"voice": ["Ледяная полоса", "Лёд, стелись"], "heard": ["лёд стели", "лёд стели с"]},
	"magic_missile": {"class": "wizard", "key": 4, "name": "Волшебная стрела", "aim": "foe", "circle": 1,
		"voice": ["Волшебная стрела", "Стрелы, вперёд"], "heard": []},
	"shield": {"class": "wizard", "key": -1, "name": "Щит", "aim": "self", "play": "window", "circle": 1,
		"voice": ["Щит", "Щит, прикрой"], "heard": []},

	"sorcerous_burst": {"class": "sorcerer", "key": 0, "name": "Вспышка силы", "aim": "foe", "play": "aim", "circle": 0, "word": "вспышка",
		"voice": ["Вспышка силы", "Стихия, бей"], "heard": []},
	"chromatic_orb": {"class": "sorcerer", "key": 1, "name": "Цветная сфера", "aim": "foes", "circle": 1,
		"voice": ["Цветная сфера", "Сфера, скачи"], "heard": []},
	"element": {"class": "sorcerer", "key": 1, "alt": true, "name": "Сменить стихию", "aim": "self", "play": "none"},
	"dragon_breath": {"class": "sorcerer", "keeps": "breath", "key": 2, "name": "Дыхание дракона", "aim": "ally", "circle": 2,
		"voice": ["Дыхание дракона", "Дракон, дыши"], "heard": []},
	"innate_sorcery": {"class": "sorcerer", "key": 2, "alt": true, "quick": true, "name": "Врождённая магия", "aim": "self", "play": "none",
		"voice": ["Врождённая магия", "Кровь, проснись"], "heard": []},
	"sorcerer_fireball": {"class": "sorcerer", "key": 3, "name": "Огненный шар", "aim": "place", "circle": 3, "word": "шар",
		"voice": ["Огненный шар", "Пламя, взорвись"],
		"heard": ["пламя взорви", "пламя взорви с", "пламя взорвите", "пламя зори с"]},
	"dread": {"class": "sorcerer", "keeps": "dread", "key": 3, "alt": true, "name": "Ужас", "aim": "line", "circle": 3,
		"voice": ["Волна ужаса", "Ужас, гони"], "heard": []},
	"metamagic": {"class": "sorcerer", "key": 4, "name": "Приём метамагии", "aim": "self", "play": "none"},
	"font_of_magic": {"class": "sorcerer", "key": 4, "alt": true, "name": "Источник магии", "aim": "self", "play": "hold"},
	"sorcerer_shield": {"class": "sorcerer", "key": -1, "name": "Щит", "aim": "self", "play": "window", "circle": 1,
		"voice": ["Щит", "Щит, прикрой"], "heard": []},

	"eldritch_blast": {"class": "warlock", "key": 0, "name": "Мистический заряд", "aim": "foe", "play": "aim", "circle": 0, "word": "заряд",
		"voice": ["Мистический заряд", "Бездна, ударь"], "heard": []},
	"hex": {"class": "warlock", "keeps": "hex", "key": 1, "quick": true, "name": "Сглаз", "aim": "foe", "circle": 3,
		"voice": ["Сглаз", "Дурной глаз"], "heard": []},
	"hex_ability": {"class": "warlock", "key": 1, "alt": true, "name": "Чему мешает сглаз", "aim": "self", "play": "none"},
	"darkness": {"class": "warlock", "keeps": "darkness", "key": 2, "name": "Тьма", "aim": "place", "circle": 3,
		"voice": ["Тьма, накрой", "Ночь, опустись"], "heard": []},
	"suggestion": {"class": "warlock", "keeps": "suggestion", "key": 2, "alt": true, "name": "Внушение", "aim": "foe", "circle": 3,
		"voice": ["Внушение", "Уходи и забудь"], "heard": []},
	"scorching_ray": {"class": "warlock", "key": 3, "name": "Палящие лучи", "aim": "foe", "circle": 3,
		"voice": ["Палящий луч", "Лучи, жгите"], "heard": []},
	"hold_person": {"class": "warlock", "keeps": "hold", "key": 3, "alt": true, "name": "Удержание личности", "aim": "foes", "circle": 3,
		"voice": ["Удержание личности", "Замри, человек"], "heard": []},
	"pact_way": {"class": "warlock", "key": 4, "name": "Сменить оружие договора", "aim": "self", "play": "none"},
	"pact_panel": {"class": "warlock", "key": 4, "alt": true, "name": "Договор и воззвания", "aim": "self", "play": "none"},
	"hellish_rebuke": {"class": "warlock", "key": -1, "name": "Адское возмездие", "aim": "self", "play": "window", "circle": 3,
		"voice": ["Адское возмездие", "Пламя, отомсти"], "heard": []},
	"pact_blade": {"class": "warlock", "key": -2, "with": 4, "name": "Клинок договора", "aim": "self", "play": "none", "way": "blade",
		"voice": ["Клинок договора", "Клинок, явись"], "heard": []},
	"tome_flame": {"class": "warlock", "key": -3, "with": 4, "name": "Священное пламя", "aim": "foe", "circle": 0, "way": "flame",
		"voice": ["Священное пламя", "Свет, порази"], "heard": []},
	"tome_mock": {"class": "warlock", "key": -4, "with": 4, "name": "Злая насмешка", "aim": "foe", "circle": 0, "way": "mock",
		"voice": ["Злая насмешка", "Хохот, порази"], "heard": []},

	"sacred_flame": {"class": "priest", "key": 0, "name": "Священное пламя", "aim": "foe", "circle": 0,
		"voice": ["Священное пламя", "Свет, порази"], "heard": []},
	"healing_word": {"class": "priest", "key": 1, "quick": true, "name": "Лечащее слово", "aim": "ally", "circle": 1,
		"voice": ["Лечащее слово", "Раны, затянитесь"],
		"heard": ["лечащий слово", "лечащего слово", "раны затяните с", "раны затяните"]},
	"bless": {"class": "priest", "keeps": "bless", "key": 2, "name": "Благословение", "aim": "allies", "circle": 1,
		"voice": ["Благословение", "Свет, направляй"], "heard": []},
	"shield_of_faith": {"class": "priest", "keeps": "faith", "key": 3, "name": "Щит веры", "aim": "ally", "circle": 1,
		"voice": ["Щит веры", "Вера, храни"], "heard": ["веры храни"]},
	"divine_spark": {"class": "priest", "key": 4, "name": "Божественная искра", "aim": "any", "play": "aim",
		"voice": ["Божественная искра", "Искра, гори"], "heard": []},

	"vicious_mockery": {"class": "bard", "key": 0, "name": "Злая насмешка", "aim": "foe", "play": "word", "circle": 0,
		"voice": ["Злая насмешка", "Хохот, порази"], "heard": []},
	"bardic_inspiration": {"class": "bard", "key": 1, "quick": true, "name": "Вдохновение", "aim": "friend", "play": "notes",
		"voice": ["Вдохновение", "Песня, веди"], "heard": []},
	"dissonant_whispers": {"class": "bard", "key": 2, "name": "Шёпот разлада", "aim": "foe", "circle": 1,
		"voice": ["Шёпот разлада", "Страх, гони"], "heard": []},
	"hypnotic_pattern": {"class": "bard", "keeps": "hypnotic", "key": 3, "name": "Гипнотический узор", "aim": "place", "circle": 3,
		"voice": ["Гипнотический узор", "Узор, замани"], "heard": []},
	"bard_healing": {"class": "bard", "key": 4, "name": "Лечащее слово", "aim": "ally", "circle": 1,
		"voice": ["Лечащее слово", "Раны, затянитесь"],
		"heard": ["лечащий слово", "лечащего слово", "раны затяните с", "раны затяните"]},

	"starry_wisp": {"class": "druid", "key": 0, "name": "Звёздный огонёк", "aim": "foe", "play": "aim", "circle": 0,
		"voice": ["Звёздный огонёк", "Звезда, сияй"], "heard": []},
	"wild_shape": {"class": "druid", "key": 1, "quick": true, "name": "Звериный облик", "aim": "self", "play": "none",
		"voice": ["Звериный облик", "Зверь, проснись"], "heard": []},
	"entangle": {"class": "druid", "keeps": "entangle", "key": 2, "name": "Цепкие корни", "aim": "place", "circle": 1,
		"voice": ["Цепкие корни", "Корни, держите"], "heard": []},
	"lands_aid": {"class": "druid", "key": 2, "alt": true, "name": "Дары земли", "aim": "place", "play": "none",
		"voice": ["Дары земли", "Земля, исцели"], "heard": []},
	"call_lightning": {"class": "druid", "keeps": "storm", "key": 3, "name": "Призыв молнии", "aim": "place", "play": "aim", "circle": 3,
		"voice": ["Призыв молнии", "Небо, ударь"], "heard": []},
	"cure_wounds": {"class": "druid", "key": 4, "name": "Лечение ран", "aim": "touch", "play": "hold", "circle": 1,
		"voice": ["Лечение ран", "Раны, затянитесь"], "heard": ["раны затяните с", "раны затяните"]},
}


static var _of := {} # class -> its ids: asked several times a frame, and the table never changes


## Its ids in the order of the table; not to be written to.
static func of(kind: String) -> Array:
	if not _of.has(kind):
		_of[kind] = ALL.keys().filter(func(id: String) -> bool: return ALL[id]["class"] == kind)
		_of[kind].make_read_only()
	return _of[kind]


static func spoken(kind: String) -> Array:
	return of(kind).filter(func(id: String) -> bool: return ALL[id].has("voice"))


static func by_key(kind: String, key: int, alt := false) -> String:
	for id: String in of(kind):
		if ALL[id]["key"] == key and ALL[id].has("alt") == alt:
			return id
	return ""


## The main bonus action of this class.
static func quick(kind: String) -> String:
	for id: String in of(kind):
		if ALL[id].has("quick"):
			return id
	return ""


## What a key does now: with Shift, too, where Shift only makes the same thing stronger.
static func pressed(kind: String, key: int, alt: bool) -> String:
	var id := by_key(kind, key, alt)
	return id if id != "" or not alt else by_key(kind, key)


## Whether its place is shown first and it happens when the key is let go.
static func held(id: String) -> bool:
	return ALL.has(id) and AIMS[ALL[id]["aim"]]


## What of his turn this takes: a word of turns.gd, "" for nothing.
static func takes(id: String) -> String:
	return TAKES.get(id, Turns.MAGIC if ALL[id].has("circle") else "")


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
			return "касанием: союзник или вы, из запаса в %d HP; яд снимается за %d" % [Stocks.full("paladin", "lay"), C.LAY_CURE]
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
	var quick := {} # class -> how many
	for id: String in table:
		var entry: Dictionary = table[id]
		if entry["class"] == "pet":
			if not entry.has("spell") or not entry.has("order") or entry.has("circle"):
				out.append("%s: кому приказ и какой" % id)
		elif not C.HEROES.has(entry["class"]):
			out.append("%s: нет класса %s" % [id, entry["class"]])
		if not AIMS.has(entry.get("aim", "")):
			out.append("%s: неизвестно, на что наводить «%s»" % [id, entry.get("aim", "")])
		var place := "%s %d%s" % [entry["class"], entry["key"], " Shift" if entry.has("alt") else ""]
		if keys.has(place):
			out.append("%s и %s делят клавишу" % [id, keys[place]])
		keys[place] = id
		if entry.has("quick"):
			quick[entry["class"]] = quick.get(entry["class"], 0) + 1
			if int(entry["key"]) not in [1, 2, 3, 4]:
				out.append("%s: дубль есть только у клавиш 1–4" % id)
		if not entry.has("voice"):
			continue
		if entry["voice"].size() != 2 or about(id) == "":
			out.append("%s: нужны две формулы и описание" % id)
		for phrase: String in entry["voice"] + entry["heard"]:
			var plain: String = entry["class"] + "|" + normal(phrase)
			if phrases.has(plain) and phrases[plain] != id:
				out.append("«%s»: и %s, и %s" % [phrase, id, phrases[plain]])
			phrases[plain] = id
	for kind: String in C.HEROES:
		if quick.get(kind, 0) != 1:
			out.append("%s: главных бонусных действий %d, а нужно одно" % [kind, quick.get(kind, 0)])
	return out


## One spelling for comparing: lower case, е for ё, single spaces, no marks.
static func normal(text: String) -> String:
	var out := ""
	for letter in text.to_lower().replace("ё", "е"):
		out += letter if (letter >= "а" and letter <= "я") or (letter >= "0" and letter <= "9") else " "
	return " ".join(out.split(" ", false))
