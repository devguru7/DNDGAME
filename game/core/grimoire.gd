extends RefCounted
## The magic a hero prepares beyond the four class keys: SRD 5.2.1, circles 0–III. Every
## spell is a line of facts; sim/grimoire.gd turns the facts into rules, view/grimoire_view.gd
## into light and sound, and the page of the book into words. Lengths are in metres.
##
## shape: bolt (an attack roll), burst, cone, line, cube (from the hero), mind (saves of
## chosen foes), ally, allies, self, zone (stays where it was put), aura (goes with the hero),
## servant (a thing that is sent), auto (a reaction that comes by itself), call (somebody
## comes and then takes orders, see core/pets.gd). It is also how the spell is aimed.
## play: the game of the hands, only where it is not the way the class casts, see plays.gd.
## dice, more: the pool and what every circle above the lowest adds. half: a save halves.
## aims: how many foes or friends; wider: one more for every circle above. keep: needs
## concentration. calm: only while nobody looks for the party. ritual: takes no slot, and a
## wizard reads it from the book without preparing. own: the touch cannot be lent. again: what a second press costs while the spell lasts. mute: no words are
## said, so silence does not stop it. quench: open flames inside
## go out, magic ones do not. voice: the name and the short formula.

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Skills := preload("res://core/skills.gd")
const Pets := preload("res://core/pets.gd")
const Stocks := preload("res://core/stocks.gd")

const MARK := "spell:" # how concentration on such a spell is called
const MINUTE := C.MINUTE
const HOUR := C.HOUR
const DAY := 24 * HOUR

const HARMS := {"acid": "кислота", "bludgeoning": "дробящий", "cold": "холод", "fire": "огонь", "force": "сила", "lightning": "молния", "necrotic": "тлен", "piercing": "колющий",
	"poison": "яд", "psychic": "разум", "radiant": "свет", "slashing": "рубящий", "thunder": "гром"}
const BY := {"acid": "кислотой", "bludgeoning": "дробящего", "cold": "холодом", "fire": "огнём", "force": "силой", "lightning": "молнией", "necrotic": "тленом", "piercing": "колющего",
	"poison": "ядом", "psychic": "по разуму", "radiant": "светом", "slashing": "рубящего", "thunder": "громом"}
const SCHOOLS := {"abjuration": "Ограждение", "conjuration": "Вызов", "divination": "Прорицание", "enchantment": "Очарование", "evocation": "Воплощение",
	"illusion": "Иллюзия", "necromancy": "Некромантия", "transmutation": "Преобразование"}
const SAVES := {"str": "СИЛ", "dex": "ЛОВ", "con": "ТЕЛ", "int": "ИНТ", "wis": "МУД", "cha": "ХАР"}
const FIVE := ["cold", "fire", "acid", "lightning", "thunder"]
const ELEVEN := ["bludgeoning", "piercing", "slashing", "cold", "fire", "poison", "radiant", "thunder", "acid", "lightning", "necrotic"]
const MINDS := ["str", "dex", "int", "wis", "cha"]

const ALL := {
	"acid_splash": {"name": "Брызги кислоты", "page": 107, "school": "evocation", "circle": 0, "who": ["sorcerer", "wizard"], "shape": "burst", "range": 18.0, "radius": 1.5, "save": "dex", "dice": [2, 6], "harm": "acid",
		"text": "пузырь лопается и обдаёт всех рядом", "voice": ["Брызги кислоты", "Кислота, лейся"]},
	"guidance": {"name": "Указание", "page": 138, "school": "divination", "circle": 0, "who": ["priest", "druid"], "shape": "ally", "touch": true, "lasts": MINUTE, "keep": true, "pick": "skill",
		"text": "+1d4 к проверкам выбранного навыка", "voice": ["Указание", "Путь, откройся"]},
	"produce_flame": {"name": "Сотворение пламени", "page": 156, "school": "conjuration", "circle": 0, "who": ["druid"], "shape": "self", "time": "bonus", "lasts": 10 * MINUTE, "again": "main", "range": 18.0, "dice": [2, 8], "harm": "fire", "bolt": true,
		"text": "огонь в ладони светит; ещё раз — бросить во врага, верёвку или скобу", "voice": ["Сотворение пламени", "Огонь, гори"]},
	"ray_of_frost": {"name": "Луч холода", "page": 157, "school": "evocation", "circle": 0, "who": ["sorcerer", "wizard"], "shape": "bolt", "range": 18.0, "dice": [2, 8], "harm": "cold",
		"text": "раненый на раунд медленнее на 3 м", "voice": ["Луч холода", "Холод, ударь"]},
	"resistance": {"name": "Стойкость", "page": 158, "school": "abjuration", "circle": 0, "who": ["priest", "druid"], "shape": "ally", "touch": true, "lasts": MINUTE, "keep": true, "pick": "eleven",
		"text": "раз в раунд урон выбранного вида меньше на 1d4", "voice": ["Стойкость", "Тело, терпи"]},
	"shillelagh": {"name": "Дубинка", "page": 162, "school": "transmutation", "circle": 0, "who": ["druid"], "shape": "self", "time": "bonus", "lasts": MINUTE,
		"text": "ЛКМ вблизи бьёт посохом: 1d10+4 силой", "voice": ["Дубинка", "Посох, бей крепче"]},
	"shocking_grasp": {"name": "Электрошок", "page": 162, "school": "evocation", "circle": 0, "who": ["sorcerer", "wizard"], "shape": "bolt", "touch": true, "dice": [2, 8], "harm": "lightning",
		"text": "раненый до своего хода не бьёт вдогонку: можно отойти", "voice": ["Электрошок", "Искра, ударь"]},
	"spare_the_dying": {"name": "Уход за умирающим", "page": 163, "school": "necromancy", "circle": 0, "who": ["priest", "druid"], "shape": "ally", "range": 9.0, "dying": true,
		"text": "умирающий больше не бросает спасброски от смерти", "voice": ["Уход за умирающим", "Смерть, отступи"]},
	"true_strike": {"name": "Меткий удар", "page": 171, "school": "divination", "circle": 0, "who": ["bard", "sorcerer", "warlock", "wizard"], "shape": "bolt", "touch": true, "own": true, "mute": true, "dice": [1, 6], "harm": "radiant",
		"text": "удар своим оружием вашей колдовской силой, +1d6 светом", "voice": ["Меткий удар", "Рука, бей метко"]},

	"bane": {"name": "Порча", "page": 112, "school": "enchantment", "circle": 1, "who": ["bard", "priest", "warlock"], "shape": "mind", "range": 9.0, "aims": 3, "wider": 1, "save": "cha", "lasts": MINUTE, "keep": true,
		"text": "−1d4 к атакам и спасброскам", "voice": ["Порча", "Удача, покинь"]},
	"burning_hands": {"name": "Огненные ладони", "page": 114, "school": "evocation", "circle": 1, "who": ["sorcerer", "wizard"], "shape": "cone", "length": 4.5, "save": "dex", "dice": [3, 6], "more": 1, "half": true, "harm": "fire",
		"text": "поджигает верёвку", "voice": ["Огненные ладони", "Ладони, жгите"]},
	"color_spray": {"name": "Сверкающие брызги", "page": 116, "school": "illusion", "circle": 1, "who": ["bard", "sorcerer", "wizard"], "shape": "cone", "length": 4.5, "save": "con", "ail": "blinded", "for": C.ROUND,
		"text": "слепнут на раунд", "voice": ["Сверкающие брызги", "Краски, ударьте"]},
	"divine_favor": {"name": "Божественное благоволение", "page": 125, "school": "transmutation", "circle": 1, "who": ["paladin"], "shape": "self", "time": "bonus", "lasts": MINUTE,
		"text": "удары вашим оружием +1d4 светом", "voice": ["Божественное благоволение", "Небо, помоги"]},
	"expeditious_retreat": {"name": "Поспешное отступление", "page": 129, "school": "transmutation", "circle": 1, "who": ["sorcerer", "warlock", "wizard"], "shape": "self", "time": "bonus", "lasts": 10 * MINUTE, "keep": true, "again": "bonus",
		"text": "рывок сейчас и ещё раз каждым бонусным действием", "voice": ["Поспешное отступление", "Ноги, бегите"]},
	"feather_fall": {"name": "Падение пёрышком", "page": 130, "school": "transmutation", "circle": 1, "who": ["bard", "sorcerer", "wizard"], "shape": "auto", "play": "window", "range": 18.0,
		"text": "реакцией, само: упавший с галереи рядом с вами не ранен и сразу на ногах", "voice": []},
	"find_familiar": {"name": "Поиск фамильяра", "page": 130, "school": "conjuration", "circle": 1, "who": ["wizard"], "shape": "call", "range": 3.0, "calm": true, "ritual": true, "pick": "familiar",
		"text": "дух-помощник: мешает врагу под чужой удар, переносит ваши касания, видит за вас", "voice": ["Поиск помощника", "Верный дух, явись"]},
	"fog_cloud": {"name": "Туманное облако", "page": 133, "school": "conjuration", "circle": 1, "who": ["druid", "ranger", "sorcerer", "wizard"], "shape": "zone", "range": 36.0, "radius": 6.0, "grow": 6.0, "lasts": HOUR, "keep": true, "veil": true,
		"text": "внутрь и наружу не видит никто", "voice": ["Туманное облако", "Туман, спрячь"]},
	"goodberry": {"name": "Чудо-ягоды", "page": 137, "school": "conjuration", "circle": 1, "who": ["druid", "ranger"], "shape": "self", "lasts": DAY, "again": "bonus",
		"text": "десять ягод; ещё раз — съесть одну или дать товарищу рядом: 1 HP, и упавший встаёт", "voice": ["Чудо ягоды", "Ягоды, растите"]},
	"grease": {"name": "Скольжение", "page": 137, "school": "conjuration", "circle": 1, "who": ["sorcerer", "wizard"], "shape": "zone", "range": 18.0, "square": 3.0, "save": "dex", "lasts": MINUTE, "each": true, "rough": true, "flat": true,
		"text": "вошедший падает; идти вдвое труднее", "voice": ["Скольжение", "Земля, стань льдом"]},
	"guiding_bolt": {"name": "Направляющий снаряд", "page": 138, "school": "evocation", "circle": 1, "who": ["priest"], "shape": "bolt", "range": 36.0, "dice": [4, 6], "more": 1, "harm": "radiant",
		"text": "следующий удар по раненому точнее", "voice": ["Направляющий снаряд", "Луч, направь"]},
	"heroism": {"name": "Героизм", "page": 140, "school": "enchantment", "circle": 1, "who": ["bard", "paladin"], "shape": "allies", "touch": true, "aims": 1, "wider": 1, "lasts": MINUTE, "keep": true,
		"text": "не боится и каждый раунд получает временные HP", "voice": ["Героизм", "Сердце, крепись"]},
	"hideous_laughter": {"name": "Жуткий смех", "page": 140, "school": "enchantment", "circle": 1, "who": ["bard", "warlock", "wizard"], "shape": "mind", "range": 9.0, "aims": 1, "wider": 1, "save": "wis", "lasts": MINUTE, "keep": true, "ail": "incapacitated", "repeats": true,
		"text": "падает и хохочет; каждый раунд и от каждой раны пробует опомниться", "voice": ["Жуткий смех", "Смейся до слёз"]},
	"ice_knife": {"name": "Ледяной нож", "page": 141, "school": "conjuration", "circle": 1, "who": ["druid", "sorcerer", "wizard"], "shape": "bolt", "range": 18.0, "mute": true, "dice": [1, 10], "harm": "piercing", "burst": [2, 6], "more": 1, "radius": 1.5, "save": "dex",
		"text": "и промах взрывается: ЛОВ или 2d6 холодом цели и всем рядом", "voice": ["Ледяной нож", "Осколки, летите"]},
	"inflict_wounds": {"name": "Нанесение ран", "page": 143, "school": "necromancy", "circle": 1, "who": ["priest"], "shape": "mind", "touch": true, "aims": 1, "save": "con", "dice": [2, 10], "more": 1, "half": true, "harm": "necrotic",
		"text": "самый сильный удар I круга, но рукой: подойдите вплотную", "voice": ["Нанесение ран", "Тлен, коснись"]},
	"jump": {"name": "Прыжок", "page": 143, "school": "transmutation", "circle": 1, "who": ["druid", "ranger", "sorcerer", "wizard"], "shape": "allies", "touch": true, "time": "bonus", "aims": 1, "wider": 1, "lasts": MINUTE,
		"text": "раз в раунд уход уносит на 9 м", "voice": ["Прыжок", "Ноги, прыгайте"]},
	"mage_armor": {"name": "Доспехи мага", "page": 145, "school": "abjuration", "circle": 1, "who": ["sorcerer", "wizard"], "shape": "ally", "touch": true, "lasts": 8 * HOUR,
		"text": "КД 13 + Ловкость тому, кто без доспехов", "voice": ["Доспехи мага", "Воздух, стань бронёй"]},
	"sanctuary": {"name": "Убежище", "page": 159, "school": "abjuration", "circle": 1, "who": ["priest"], "shape": "ally", "time": "bonus", "range": 9.0, "lasts": MINUTE, "save": "wis",
		"text": "ударивший бросает МУД или теряет удар; кончится, когда хранимый сам нападёт или колдует", "voice": ["Убежище", "Вражда, утихни"]},
	"sleep": {"name": "Усыпление", "page": 163, "school": "enchantment", "circle": 1, "who": ["bard", "sorcerer", "wizard"], "shape": "burst", "range": 18.0, "radius": 1.5, "chosen": true, "save": "wis", "lasts": MINUTE, "keep": true, "ail": "incapacitated",
		"text": "сперва цепенеет, через раунд засыпает; рана или товарищ разбудят", "voice": ["Усыпление", "Веки, опуститесь"]},
	"thunderwave": {"name": "Волна грома", "page": 169, "school": "evocation", "circle": 1, "who": ["bard", "druid", "sorcerer", "wizard"], "shape": "cube", "length": 4.5, "width": 4.5, "save": "con", "dice": [2, 8], "more": 1, "half": true, "harm": "thunder",
		"text": "отбрасывает на 3 м; слышно издалека", "voice": ["Волна грома", "Гром, отбрось"]},

	"acid_arrow": {"name": "Кислотная стрела", "page": 107, "school": "evocation", "circle": 2, "who": ["wizard"], "shape": "bolt", "range": 27.0, "dice": [4, 4], "more": 1, "harm": "acid",
		"text": "через раунд ещё 2d4; промах обдаёт половиной", "voice": ["Кислотная стрела", "Кислота, жги"]},
	"aid": {"name": "Подмога", "page": 107, "school": "abjuration", "circle": 2, "who": ["bard", "priest", "druid", "paladin", "ranger"], "shape": "allies", "range": 9.0, "aims": 3, "lasts": 8 * HOUR,
		"text": "+5 к максимуму и к самим HP, поднимает упавшего; ячейка III — +10", "voice": ["Подмога", "Силы, вернитесь"]},
	"barkskin": {"name": "Дубовая кора", "page": 112, "school": "transmutation", "circle": 2, "who": ["druid", "ranger"], "shape": "ally", "touch": true, "time": "bonus", "lasts": HOUR,
		"text": "КД не ниже 17", "voice": ["Дубовая кора", "Кожа, стань корой"]},
	"blindness": {"name": "Слепота или глухота", "page": 113, "school": "transmutation", "circle": 2, "who": ["bard", "priest", "sorcerer", "wizard"], "shape": "mind", "range": 36.0, "aims": 1, "wider": 1, "save": "con", "lasts": MINUTE, "ail": "blinded", "repeats": true, "pick": "blindness",
		"text": "каждый раунд пробует прозреть", "voice": ["Слепота", "Тьма, закрой глаза"]},
	"blur": {"name": "Размытый образ", "page": 114, "school": "illusion", "circle": 2, "who": ["sorcerer", "wizard"], "shape": "self", "lasts": MINUTE, "keep": true,
		"text": "по вам бьют с помехой", "voice": ["Размытый образ", "Образ, исчезни"]},
	"enhance_ability": {"name": "Улучшение характеристики", "page": 127, "school": "transmutation", "circle": 2, "who": ["bard", "priest", "druid", "ranger", "sorcerer", "wizard"], "shape": "allies", "touch": true, "aims": 1, "wider": 1, "lasts": HOUR, "keep": true, "pick": "ability",
		"text": "преимущество на проверки выбранной характеристики", "voice": ["Улучшение характеристики", "Сила, приди"]},
	"enlarge": {"name": "Увеличение или уменьшение", "page": 127, "school": "transmutation", "circle": 2, "who": ["bard", "druid", "sorcerer", "wizard"], "shape": "any", "range": 9.0, "save": "con", "lasts": MINUTE, "keep": true,
		"text": "свой растёт: удары +1d4, СИЛ с преимуществом; враг мельчает: удары −1d4, СИЛ с помехой", "voice": ["Увеличение", "Тело, стань иным"]},
	"find_steed": {"name": "Поиск скакуна", "page": 130, "school": "conjuration", "circle": 2, "who": ["paladin"], "shape": "call", "range": 9.0, "pick": "steed",
		"text": "скакун вдвое быстрее вас; раз за вылазку без ячейки; E рядом — в седло", "voice": ["Поиск скакуна", "Скакун, явись"]},
	"flame_blade": {"name": "Горящий клинок", "page": 132, "school": "evocation", "circle": 2, "who": ["druid", "sorcerer"], "shape": "self", "time": "bonus", "lasts": 10 * MINUTE, "keep": true, "again": "main", "dice": [3, 6], "more": 1, "harm": "fire",
		"text": "ещё раз — удар: 3d6 огнём и ваш модификатор", "voice": ["Горящий клинок", "Клинок, гори"]},
	"flaming_sphere": {"name": "Пылающий шар", "page": 132, "school": "conjuration", "circle": 2, "who": ["druid", "sorcerer", "wizard"], "shape": "servant", "range": 18.0, "radius": 1.5, "each": true, "save": "dex", "dice": [2, 6], "more": 1, "half": true, "harm": "fire", "lasts": MINUTE, "keep": true, "again": "bonus", "roams": 9.0,
		"text": "жжёт всех рядом; ещё раз — катится на врага", "voice": ["Пылающий шар", "Шар, катись"]},
	"gust_of_wind": {"name": "Порыв ветра", "page": 138, "school": "evocation", "circle": 2, "who": ["druid", "ranger", "sorcerer", "wizard"], "shape": "aura", "length": 18.0, "width": 3.0, "save": "str", "lasts": MINUTE, "keep": true, "each": true, "again": "bonus",
		"text": "отбрасывает на 4,5 м, против ветра идти вдвое труднее, туман и смрад рассеиваются; ещё раз — повернуть", "voice": ["Порыв ветра", "Ветер, гони"]},
	"heat_metal": {"name": "Раскалённый металл", "page": 139, "school": "transmutation", "circle": 2, "who": ["bard", "druid"], "shape": "metal", "range": 18.0, "dice": [2, 8], "more": 1, "harm": "fire", "save": "con", "lasts": MINUTE, "keep": true, "again": "bonus",
		"text": "без спасброска от урона, и раунд бьёт с помехой; ещё раз — жечь снова", "voice": ["Раскалённый металл", "Железо, стань огнём"]},
	"lesser_restoration": {"name": "Малое восстановление", "page": 144, "school": "abjuration", "circle": 2, "who": ["bard", "priest", "druid", "paladin", "ranger"], "shape": "ally", "touch": true, "time": "bonus",
		"text": "снимает слепоту, глухоту, паралич или яд", "voice": ["Малое восстановление", "Недуг, уйди"]},
	"magic_weapon": {"name": "Магическое оружие", "page": 146, "school": "transmutation", "circle": 2, "who": ["paladin", "ranger", "sorcerer", "wizard"], "shape": "ally", "touch": true, "time": "bonus", "lasts": HOUR,
		"text": "+1 к попаданию и урону оружием, ячейкой III — +2; к зачарованному не прибавляется", "voice": ["Магическое оружие", "Сталь, проснись"]},
	"mind_spike": {"name": "Мысленный шип", "page": 149, "school": "divination", "circle": 2, "who": ["sorcerer", "warlock", "wizard"], "shape": "mind", "range": 36.0, "mute": true, "aims": 1, "save": "wis", "dice": [3, 8], "more": 1, "half": true, "harm": "psychic", "lasts": HOUR, "keep": true,
		"text": "не устоявшего вы чувствуете и сквозь стены", "voice": ["Мысленный шип", "Мысль, ударь"]},
	"mirror_image": {"name": "Отражения", "page": 150, "school": "illusion", "circle": 2, "who": ["bard", "sorcerer", "warlock", "wizard"], "shape": "self", "lasts": MINUTE,
		"text": "три двойника принимают удары на себя", "voice": ["Отражения", "Зеркала, явитесь"]},
	"moonbeam": {"name": "Лунный луч", "page": 150, "school": "evocation", "circle": 2, "who": ["druid"], "shape": "servant", "range": 36.0, "radius": 1.5, "each": true, "save": "con", "dice": [2, 10], "more": 1, "half": true, "harm": "radiant", "lasts": MINUTE, "keep": true, "again": "main", "roams": 18.0,
		"text": "жжёт стоящих в столбе света; ещё раз — передвинуть", "voice": ["Лунный луч", "Луна, спустись"]},
	"phantasmal_force": {"name": "Воображаемая сила", "page": 151, "school": "illusion", "circle": 2, "who": ["bard", "sorcerer", "wizard"], "shape": "mind", "range": 18.0, "aims": 1, "save": "int", "dice": [2, 8], "harm": "psychic", "lasts": MINUTE, "keep": true,
		"text": "призрак ранит каждый раунд, пока враг его не разгадает", "voice": ["Воображаемая сила", "Кошмар, явись"]},
	"prayer_of_healing": {"name": "Молитва лечения", "page": 154, "school": "abjuration", "circle": 2, "who": ["priest", "paladin"], "shape": "allies", "play": "hold", "range": 9.0, "aims": 5, "heal": [2, 8], "more": 1, "calm": true,
		"text": "вне боя: короткий отдых всем рядом; каждому раз за вылазку", "voice": ["Молитва лечения", "Свет, исцели"]},
	"protection_from_poison": {"name": "Защита от яда", "page": 157, "school": "abjuration", "circle": 2, "who": ["priest", "druid", "paladin", "ranger"], "shape": "ally", "touch": true, "lasts": HOUR,
		"text": "снимает отравление; яд вполовину, спасброски от него с преимуществом", "voice": ["Защита от яда", "Яд, отступи"]},
	"shatter": {"name": "Дребезги", "page": 161, "school": "evocation", "circle": 2, "who": ["bard", "sorcerer", "wizard"], "shape": "burst", "range": 18.0, "radius": 3.0, "save": "con", "dice": [3, 8], "more": 1, "half": true, "harm": "thunder",
		"text": "ломает скобы; созданиям из камня и металла труднее устоять", "voice": ["Дребезги", "Грохот, разбей"]},
	"silence": {"name": "Тишина", "page": 162, "school": "illusion", "circle": 2, "who": ["bard", "priest", "ranger"], "shape": "zone", "range": 36.0, "radius": 6.0, "lasts": 10 * MINUTE, "keep": true, "flat": false,
		"text": "внутри глохнут, гром не ранит, слова заклинаний не звучат", "voice": ["Тишина", "Звуки, замолчите"]},
	"spiritual_weapon": {"name": "Духовное оружие", "page": 165, "school": "evocation", "circle": 2, "who": ["priest"], "shape": "servant", "time": "bonus", "range": 18.0, "dice": [1, 8], "more": 1, "harm": "force", "lasts": MINUTE, "keep": true, "again": "bonus", "roams": 6.0,
		"text": "призрачный молот бьёт сразу и каждым бонусным действием", "voice": ["Духовное оружие", "Молот, карай"]},
	"warding_bond": {"name": "Охраняющая связь", "page": 173, "school": "abjuration", "circle": 2, "who": ["priest", "paladin"], "shape": "ally", "touch": true, "other": true, "lasts": HOUR,
		"text": "товарищу КД и спасброски +1 и любой урон вполовину; столько же получаете вы; рвётся дальше 18 м", "voice": ["Охраняющая связь", "Боль, раздели"]},
	"web": {"name": "Паутина", "page": 174, "school": "conjuration", "circle": 2, "who": ["sorcerer", "wizard"], "shape": "zone", "range": 18.0, "square": 6.0, "save": "dex", "lasts": HOUR, "keep": true, "each": true, "rough": true, "flat": true, "ail": "restrained",
		"text": "опутывает; вырваться — Атлетика; горит от огня, 2d4 тем, кто внутри", "voice": ["Паутина", "Нити, свяжите"]},

	"animate_dead": {"name": "Восставший мертвец", "page": 108, "school": "necromancy", "circle": 3, "who": ["priest", "wizard"], "shape": "call", "range": 3.0, "calm": true,
		"text": "убитый человек встаёт зомби, груда костей — скелетом с луком; послушен сутки, каждый приказ — бонусное действие", "voice": ["Восставший мертвец", "Мёртвые, встаньте"]},
	"beacon_of_hope": {"name": "Маяк надежды", "page": 112, "school": "abjuration", "circle": 3, "who": ["priest"], "shape": "allies", "range": 9.0, "aims": 6, "lasts": MINUTE, "keep": true,
		"text": "МУД и спасброски от смерти с преимуществом, лечение по максимуму", "voice": ["Маяк надежды", "Надежда, свети"]},
	"bestow_curse": {"name": "Проклятие", "page": 112, "school": "necromancy", "circle": 3, "who": ["bard", "priest", "wizard"], "shape": "mind", "touch": true, "aims": 1, "save": "wis", "lasts": MINUTE, "keep": true, "pick": "curse",
		"text": "девять проклятий на выбор: хуже бьёт, теряет ход, ваши раны больнее", "voice": ["Проклятие", "Судьба, отвернись"]},
	"blink": {"name": "Мерцание", "page": 113, "school": "transmutation", "circle": 3, "who": ["sorcerer", "wizard"], "shape": "self", "lasts": MINUTE,
		"text": "каждый раунд на 4–6 исчезаете на половину раунда: вас не достать", "voice": ["Мерцание", "Мир, отпусти"]},
	"conjure_animals": {"name": "Призыв животных", "page": 117, "school": "conjuration", "circle": 3, "who": ["druid", "ranger"], "shape": "servant", "range": 18.0, "radius": 4.5, "each": true, "foes": true, "save": "dex", "dice": [3, 10], "more": 1, "harm": "slashing", "lasts": 10 * MINUTE, "keep": true, "again": "free", "roams": 9.0,
		"text": "призрачная стая рвёт врагов рядом с собой; ещё раз — послать дальше", "voice": ["Призыв животных", "Стая, рви"]},
	"fly": {"name": "Полёт", "page": 133, "school": "transmutation", "circle": 3, "who": ["sorcerer", "warlock", "wizard"], "shape": "allies", "touch": true, "aims": 1, "wider": 1, "lasts": 10 * MINUTE, "keep": true,
		"text": "вдвое быстрее над самым полом: ни лёд, ни шипы, ни провал перил не мешают", "voice": ["Полёт", "Крылья, поднимите"]},
	"lightning_bolt": {"name": "Молния", "page": 144, "school": "evocation", "circle": 3, "who": ["sorcerer", "wizard"], "shape": "line", "length": 30.0, "width": 1.5, "save": "dex", "dice": [8, 6], "more": 1, "half": true, "harm": "lightning",
		"text": "насквозь до первой стены", "voice": ["Молния", "Молния, ударь"]},
	"mass_healing_word": {"name": "Множественное лечащее слово", "page": 148, "school": "abjuration", "circle": 3, "who": ["bard", "priest"], "shape": "allies", "time": "bonus", "range": 18.0, "aims": 6, "heal": [2, 4], "more": 1,
		"text": "сперва лежащим, потом самым раненым", "voice": ["Множественное лечащее слово", "Жизнь, вернись всем"], "heard": ["множественное лечащий слово", "множественное лечащего слово"]},
	"protection_from_energy": {"name": "Защита от энергии", "page": 157, "school": "abjuration", "circle": 3, "who": ["priest", "druid", "ranger", "sorcerer", "wizard"], "shape": "ally", "touch": true, "lasts": HOUR, "keep": true, "pick": "five",
		"text": "выбранный вид урона вполовину", "voice": ["Защита от энергии", "Стихия, смирись"]},
	"sleet_storm": {"name": "Метель", "page": 163, "school": "conjuration", "circle": 3, "who": ["druid", "sorcerer", "wizard"], "shape": "zone", "range": 45.0, "radius": 6.0, "save": "dex", "lasts": MINUTE, "keep": true, "each": true, "rough": true, "veil": true, "quench": true,
		"text": "ничего не видно, вошедший падает и теряет сосредоточение, открытый огонь гаснет", "voice": ["Метель", "Метель, накрой"]},
	"slow": {"name": "Замедление", "page": 163, "school": "transmutation", "circle": 3, "who": ["bard", "sorcerer", "wizard"], "shape": "mind", "range": 36.0, "aims": 6, "near": 6.0, "save": "wis", "lasts": MINUTE, "keep": true, "repeats": true,
		"text": "вдвое медленнее, КД и ЛОВ −2, без реакций", "voice": ["Замедление", "Время, замри"]},
	"spirit_guardians": {"name": "Духовные стражи", "page": 164, "school": "conjuration", "circle": 3, "who": ["priest"], "shape": "aura", "radius": 4.5, "foes": true, "save": "wis", "dice": [3, 8], "more": 1, "half": true, "harm": "radiant", "lasts": 10 * MINUTE, "keep": true, "each": true,
		"text": "духи кружат вокруг вас, враги рядом вдвое медленнее", "voice": ["Духовные стражи", "Духи, храните"]},
	"stinking_cloud": {"name": "Зловонное облако", "page": 165, "school": "conjuration", "circle": 3, "who": ["bard", "sorcerer", "wizard"], "shape": "zone", "range": 27.0, "radius": 6.0, "save": "con", "lasts": MINUTE, "keep": true, "each": true, "veil": true, "ail": "poisoned", "for": C.ROUND,
		"text": "отравленный раунд не может ни бить, ни колдовать", "voice": ["Зловонное облако", "Смрад, души"]},
	"vampiric_touch": {"name": "Касание вампира", "page": 171, "school": "necromancy", "circle": 3, "who": ["sorcerer", "warlock", "wizard"], "shape": "bolt", "touch": true, "own": true, "dice": [3, 6], "more": 1, "harm": "necrotic", "lasts": MINUTE, "keep": true, "again": "main",
		"text": "половина урона лечит вас; ещё раз — новое касание", "voice": ["Касание вампира", "Жизнь, перейди"]},
	"wind_wall": {"name": "Стена ветров", "page": 174, "school": "evocation", "circle": 3, "who": ["druid", "ranger"], "shape": "zone", "range": 36.0, "wall": 15.0, "save": "str", "dice": [4, 8], "half": true, "harm": "bludgeoning", "lasts": MINUTE, "keep": true, "flat": true,
		"text": "ранит тех, под кем встала; стрелы сквозь неё не летят", "voice": ["Стена ветров", "Ветер, встань стеной"]},
}

## Cantrips and spells of level 5 (SRD tables of the classes) without those on the keys.
const ROOM := {"bard": [2, 6], "priest": [3, 7], "druid": [2, 6], "paladin": [0, 3], "ranger": [0, 1], "sorcerer": [4, 7], "warlock": [2, 2], "wizard": [3, 4]}
## What the subclass keeps prepared whatever is chosen. The druid keeps the polar land.
const ALWAYS := {"priest": ["aid", "lesser_restoration", "mass_healing_word"], "druid": ["ray_of_frost", "fog_cloud", "sleet_storm"], "paladin": ["find_steed", "aid"], "sorcerer": ["fly"], "warlock": ["burning_hands", "stinking_cloud"]}
const FIRST := {
	"bard": ["true_strike", "thunderwave", "hideous_laughter", "heroism", "shatter", "mirror_image", "mass_healing_word"],
	"priest": ["guidance", "resistance", "spare_the_dying", "guiding_bolt", "sanctuary", "inflict_wounds", "bane", "spiritual_weapon", "spirit_guardians", "beacon_of_hope"],
	"druid": ["produce_flame", "shillelagh", "thunderwave", "goodberry", "moonbeam", "barkskin", "conjure_animals", "wind_wall"],
	"paladin": ["divine_favor", "heroism", "magic_weapon"],
	"ranger": ["goodberry"],
	"sorcerer": ["ray_of_frost", "shocking_grasp", "acid_splash", "true_strike", "burning_hands", "blur", "mirror_image", "web", "shatter", "lightning_bolt", "slow"],
	"warlock": ["true_strike", "hideous_laughter", "vampiric_touch"],
	"wizard": ["ray_of_frost", "shocking_grasp", "acid_splash", "mage_armor", "sleep", "web", "lightning_bolt", "find_familiar"],
}
const KEYS := 4 # how many of them lie on keys of their own

const PICKS := {
	"blindness": [["blinded", "слепота"], ["deafened", "глухота"]],
	"curse": [["harm", "ваши удары и заклинания +1d8 тленом"], ["aim", "вас бьёт с помехой"], ["waste", "раунд за раундом МУД или теряет ход"],
		["str", "Сила: проверки и спасброски с помехой"], ["dex", "Ловкость: проверки и спасброски с помехой"], ["con", "Телосложение: проверки и спасброски с помехой"],
		["int", "Интеллект: проверки и спасброски с помехой"], ["wis", "Мудрость: проверки и спасброски с помехой"], ["cha", "Харизма: проверки и спасброски с помехой"]],
}
const METAL := ["guard", "keeper"] # a coat of chain and an iron anchor; the lookout wears leather
const SLEEPLESS := ["construct", "undead"]


## What this hero may choose from: [cantrips, spells of the circles there are slots for].
static func list_of(kind: String) -> Array:
	var highest := 0
	var slots := Stocks.slots_of(kind)
	for i in slots.size():
		if slots[i] > 0:
			highest = i + 1
	return ALL.keys().filter(func(id: String) -> bool: return (kind in ALL[id]["who"] or id in ALWAYS.get(kind, [])) and int(ALL[id]["circle"]) <= highest)


## Everything the hero can cast now, the chosen first.
static func ready(kind: String, studied: Array) -> Array:
	var out := studied.duplicate()
	for id: String in ALWAYS.get(kind, []):
		if id not in out:
			out.append(id)
	return out


## Why a spell cannot be added, or "". room: how many there may be, where it is not that of the class.
static func refusal(kind: String, studied: Array, id: String, room: Array = []) -> String:
	if not ROOM.has(kind):
		return "Этот герой не колдует"
	if id not in list_of(kind):
		return "Этого заклинания нет в списке вашего класса"
	if id in ALWAYS.get(kind, []):
		return "Оно у вас всегда наготове"
	if ritual(kind, id):
		return ""
	var simple: bool = ALL[id]["circle"] == 0
	var taken := studied.filter(func(other: String) -> bool: return (ALL[other]["circle"] == 0) == simple and not ritual(kind, other)).size()
	if taken >= int((ROOM[kind] if room.is_empty() else room)[0 if simple else 1]):
		return "Мест для %s больше нет: сначала уберите другое" % ("заговоров" if simple else "заклинаний")
	return ""


## Ritual Adept: a wizard reads rituals from the book, so they take no place among the prepared.
static func ritual(kind: String, id: String) -> bool:
	return kind == "wizard" and ALL[id].get("ritual", false)


## [[key, words], …] of a spell with a choice, the default first.
static func picks(id: String) -> Array:
	match ALL[id].get("pick", ""):
		"skill":
			return Skills.LIST.keys().map(func(skill: String) -> Array: return [skill, Skills.LIST[skill][1]])
		"ability":
			return MINDS.map(func(ability: String) -> Array: return [ability, Skills.ABILITY_NAMES[ability]])
		"five":
			return FIVE.map(func(harm: String) -> Array: return [harm, HARMS[harm]])
		"eleven":
			return ELEVEN.map(func(harm: String) -> Array: return [harm, HARMS[harm]])
		"blindness", "curse":
			return PICKS[ALL[id]["pick"]]
		"familiar":
			return Pets.FORMS.keys().map(func(form: String) -> Array: return [form, "%s: %s" % [Pets.FORMS[form]["name"].to_lower(), Pets.FORMS[form]["text"]]])
		"steed":
			return Pets.SPIRITS.keys().map(func(spirit: String) -> Array: return [spirit, "%s: %s" % [Pets.SPIRITS[spirit]["name"].to_lower(), Pets.SPIRITS[spirit]["text"]]])
	return []


static func pick_or_first(id: String, pick: String) -> String:
	var all := picks(id)
	if all.is_empty():
		return ""
	return pick if all.any(func(entry: Array) -> bool: return entry[0] == pick) else str(all[0][0])


static func metres(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0").replace(".", ",") + " м"


## "2d8", or with a higher slot what the pool grows to.
static func pool(id: String, circle: int, field := "dice") -> Array:
	var base: Array = ALL[id][field]
	return [int(base[0]) + int(ALL[id].get("more", 0)) * maxi(0, circle - int(ALL[id]["circle"])), base[1]]


static func aims(id: String, circle: int) -> int:
	return int(ALL[id].get("aims", 1)) + int(ALL[id].get("wider", 0)) * maxi(0, circle - int(ALL[id]["circle"]))


static func radius(id: String, circle: int) -> float:
	return float(ALL[id].get("radius", 0.0)) + float(ALL[id].get("grow", 0.0)) * maxi(0, circle - int(ALL[id]["circle"]))


## The line of facts: circle, price, reach, shape, save and dice, straight from the table.
static func facts(id: String) -> String:
	var spell: Dictionary = ALL[id]
	var out := PackedStringArray(["заговор" if spell["circle"] == 0 else ["I", "II", "III"][int(spell["circle"]) - 1] + " круг"])
	out.append({"bonus": "бонусное", "main": "действие"}[spell.get("time", "main")] if spell["shape"] != "auto" else "реакция")
	if spell.get("touch", false):
		out.append("касанием")
	elif spell.has("range"):
		out.append("до " + metres(spell["range"]))
	match str(spell["shape"]):
		"cone":
			out.append("конус " + metres(spell["length"]))
		"line":
			out.append("полоса %s × %s" % [metres(spell["length"]).trim_suffix(" м"), metres(spell["width"])])
		"cube":
			out.append("квадрат перед вами " + metres(spell["length"]))
		"aura":
			out.append("вокруг вас " + metres(spell["radius"]) if spell.has("radius") else "полоса от вас %s × %s" % [metres(spell["length"]).trim_suffix(" м"), metres(spell["width"])])
	if spell["shape"] in ["burst", "zone", "servant"] and spell.has("radius"):
		out.append("круг " + metres(spell["radius"]))
	if spell.has("square"):
		out.append("квадрат " + metres(spell["square"]))
	if spell.has("wall"):
		out.append("стена " + metres(spell["wall"]))
	if int(spell.get("aims", 1)) > 1:
		out.append("целей до %d" % spell["aims"])
	if spell.has("save"):
		out.append("спасбросок " + str(SAVES[spell["save"]]))
	if spell.has("dice"):
		out.append("%dd%d %s%s" % [spell["dice"][0], spell["dice"][1], BY[spell["harm"]], ", устоявшему половина" if spell.get("half", false) else ""])
	if spell.has("heal"):
		out.append("лечит %dd%d%s" % [spell["heal"][0], spell["heal"][1], " и ваш модификатор" if id == "mass_healing_word" else ""])
	if spell.get("ritual", false):
		out.append("ритуал без ячейки")
	if spell.get("calm", false):
		out.append("вне боя")
	if spell.get("keep", false):
		out.append("концентрация")
	if spell.has("lasts"):
		out.append(Clock.span(int(spell["lasts"])))
	return ", ".join(out)


## One line for the page and for the hint: facts and what they do not say.
static func about(id: String) -> String:
	return facts(id) + ("" if ALL[id]["text"] == "" else ". " + str(ALL[id]["text"]).left(1).to_upper() + str(ALL[id]["text"]).substr(1))


static func title(conc: String) -> String:
	return ALL.get(conc.trim_prefix(MARK), {}).get("name", "")


## Problems in the table itself; an empty list means it is sound.
static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in ALL:
		var spell: Dictionary = ALL[id]
		for field: String in ["name", "page", "school", "circle", "who", "shape", "text", "voice"]:
			if not spell.has(field):
				out.append("%s: нет поля %s" % [id, field])
		for kind: String in spell["who"]:
			if not ROOM.has(kind):
				out.append("%s: нет класса %s" % [id, kind])
		if spell["shape"] not in ["bolt", "burst", "cone", "line", "cube", "mind", "ally", "allies", "any", "metal", "self", "zone", "aura", "servant", "auto", "call"]:
			out.append("%s: неизвестная форма %s" % [id, spell["shape"]])
		if spell.has("dice") and not HARMS.has(spell.get("harm", "")):
			out.append("%s: чем ранит" % id)
		if spell.get("keep", false) and not spell.has("lasts"):
			out.append("%s: сколько держится" % id)
		if spell["shape"] in ["bolt", "burst", "mind", "ally", "allies", "zone", "servant", "call"] and not spell.get("touch", false) and not spell.has("range"):
			out.append("%s: как далеко" % id)
		if spell.has("pick") and picks(id).is_empty():
			out.append("%s: из чего выбирать" % id)
		if spell["shape"] != "auto" and spell["voice"].size() != 2:
			out.append("%s: нужны две формулы" % id)
	for kind: String in ROOM:
		var studied: Array = []
		for id: String in FIRST[kind]:
			var reason := refusal(kind, studied, id)
			if reason != "":
				out.append("%s, %s: %s" % [kind, id, reason])
			studied.append(id)
		for id: String in ALWAYS.get(kind, []):
			if not ALL.has(id):
				out.append("%s: нет заклинания %s" % [kind, id])
	return out
