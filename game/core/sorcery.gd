extends RefCounted
## What a sorcerer can do to a spell: elements, Metamagic and the shapes that follow from
## them. The server decides with these functions and the client draws the same answer
## before anything is spent, so the changed spell is seen before it is cast.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")

## breathed: a dragon can exhale it. Psychic force belongs to the cantrip alone.
const ELEMENTS := {
	"fire": {"name": "огонь", "by": "огнём", "breathed": true},
	"cold": {"name": "холод", "by": "холодом", "breathed": true},
	"lightning": {"name": "молния", "by": "молнией", "breathed": true},
	"acid": {"name": "кислота", "by": "кислотой", "breathed": true},
	"poison": {"name": "яд", "by": "ядом", "breathed": true},
	"thunder": {"name": "гром", "by": "громом", "breathed": false},
	"psychic": {"name": "разум", "by": "по разуму", "breathed": false},
}
## The sorcerer of level 5 knows two of these. free: may join another one on the same spell.
const CRAFTS := {
	"careful": {"name": "Бережное", "cost": 1, "text": "до %d своих в области не страдают" % C.CHARISMA},
	"distant": {"name": "Далёкое", "cost": 1, "text": "вдвое дальше; касание — до 9 м"},
	"empowered": {"name": "Усиленное", "cost": 1, "free": true, "text": "перебросит до %d слабых костей урона" % C.CHARISMA},
	"extended": {"name": "Продлённое", "cost": 1, "text": "вдвое дольше, концентрация держится крепче"},
	"heightened": {"name": "Неодолимое", "cost": 2, "text": "ближайший к середине враг спасается с помехой"},
	"quickened": {"name": "Ускоренное", "cost": 2, "text": "бонусным действием; ячейка — одна за раунд"},
	"seeking": {"name": "Ищущее", "cost": 1, "free": true, "text": "промах бросается заново"},
	"subtle": {"name": "Безмолвное", "cost": 1, "text": "без слов и жестов: не выдаёт скрытого"},
	"transmuted": {"name": "Превращённое", "cost": 1, "text": "урон заклинания — вашей стихией"},
}
const KNOWN := 2
const SLOT_PRICE := [2, 3, 5] # sorcery points for a slot of circle I, II, III

## What Metamagic can take hold of. harm: a type fixed by the spell itself; own: the type
## is chosen while casting anyway; lasts: a minute or more.
const SPELLS := {
	"sorcerous_burst": {"circle": 0, "attack": true, "own": true, "damage": true, "range": Arms.ALL["sorcerous_burst"]["far"], "action": true},
	"chromatic_orb": {"circle": 1, "attack": true, "own": true, "damage": true, "range": C.ORB_RANGE, "action": true},
	"dragon_breath": {"circle": 2, "own": true, "range": C.REACH, "lasts": true},
	"sorcerer_fireball": {"circle": 3, "save": true, "damage": true, "harm": "fire", "range": C.FIREBALL_RANGE, "action": true},
	"dread": {"circle": 3, "save": true, "lasts": true, "action": true},
}


## "" when this option changes this spell, otherwise why it does not.
static func misfit(craft: String, spell: String, element: String) -> String:
	var facts: Dictionary = SPELLS[spell]
	match craft:
		"careful", "heightened":
			return "" if facts.has("save") else "от него не спасаются"
		"distant":
			return "" if facts.has("range") else "оно исходит от вас"
		"empowered":
			return "" if facts.has("damage") else "урона нет"
		"extended":
			return "" if facts.has("lasts") else "оно мгновенное"
		"quickened":
			return "" if facts.has("action") else "оно и так бонусным действием"
		"seeking":
			return "" if facts.has("attack") else "попадать не нужно"
		"transmuted":
			if not facts.has("harm"):
				return "стихию вы и так выбираете" if facts.has("own") else "урона нет"
			if element == "psychic":
				return "разум не стихия"
			return "" if element != facts["harm"] else "стихия та же"
	return ""


## Two options on one spell: only when one of them says so itself.
static func together(first: String, second: String) -> bool:
	return first == second or CRAFTS[first].has("free") or CRAFTS[second].has("free")


## The options held ready that this casting will pay for at once.
static func applied(ready: Array, spell: String, element: String) -> Array:
	return ready.filter(func(craft: String) -> bool: return not CRAFTS[craft].has("free") and misfit(craft, spell, element) == "")


static func price(crafts: Array) -> int:
	var sum := 0
	for craft: String in crafts:
		sum += int(CRAFTS[craft]["cost"])
	return sum


## What key 4 readies next: nothing, the first, the second, both when they go together.
static func next_ready(known: Array, ready: Array) -> Array:
	if known.size() < 2:
		return []
	var turns: Array = [[], [known[0]], [known[1]]]
	if together(known[0], known[1]):
		turns.append(known.duplicate())
	for i in turns.size():
		if turns[i] == ready:
			return turns[(i + 1) % turns.size()]
	return []


static func reach(spell: String, crafts: Array) -> float:
	var plain := float(SPELLS[spell].get("range", 0.0))
	return plain if "distant" not in crafts else (C.TOUCH_FAR if plain <= C.REACH else plain * 2.0)


static func element_of(spell: String, crafts: Array, element: String) -> String:
	return element if SPELLS[spell].has("own") or "transmuted" in crafts else str(SPELLS[spell].get("harm", ""))


## Why this element cannot be used for this spell, or "".
static func wrong_element(spell: String, element: String) -> String:
	if spell == "chromatic_orb" and element == "psychic":
		return "Сфера не бывает из разума: смените стихию"
	if spell == "dragon_breath" and not ELEMENTS[element]["breathed"]:
		return "Дракон не дышит %s: смените стихию" % {"thunder": "громом", "psychic": "мыслью"}[element]
	return ""


## The cone of SRD 5.2.1: as wide at every point as that point is far from its tip.
static func in_cone(tip: Vector3, dir: Vector3, length: float, point: Vector3, radius: float) -> bool:
	var to := point - tip
	var along := to.dot(dir)
	return along > 0.0 and along <= length + radius and (to - dir * along).length() <= along * 0.5 + radius


## Careful Spell: the caster first, then the companions with the least health.
## people: [[id, hp, is it a hero], ...]
static func spared(me: int, people: Array) -> Array:
	var order := people.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool:
		if (a[0] == me) != (b[0] == me):
			return a[0] == me
		if a[2] != b[2]:
			return a[2]
		return a[1] < b[1] or a[1] == b[1] and a[0] < b[0])
	return order.slice(0, C.CHARISMA).map(func(entry: Array) -> int: return entry[0])


## Heightened Spell: of the foes caught, the one nearest to where the spell is aimed.
## foes: [[id, distance], ...]
static func pressed(foes: Array) -> int:
	var best := 0
	var near := INF
	for entry: Array in foes:
		if entry[1] < near:
			near = entry[1]
			best = entry[0]
	return best


## Whether rolling these dice again is worth a point, and which of them.
static func weak_dice(faces: Array, sides: int) -> Array:
	var order := range(faces.size())
	order.sort_custom(func(a: int, b: int) -> bool: return faces[a] < faces[b] or faces[a] == faces[b] and a < b)
	var chosen: Array = []
	var gain := 0.0
	for i: int in order.slice(0, C.CHARISMA):
		var more := (sides + 1) / 2.0 - float(faces[i])
		if more > 0.0:
			chosen.append(i)
			gain += more
	return chosen if gain >= 2.0 else []


static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for spell: String in SPELLS:
		if not preload("res://core/abilities.gd").ALL.has(spell):
			out.append("%s: нет в реестре умений" % spell)
		if SPELLS[spell].has("harm") and not ELEMENTS.has(SPELLS[spell]["harm"]):
			out.append("%s: неизвестная стихия" % spell)
	for craft: String in CRAFTS:
		if not SPELLS.keys().any(func(spell: String) -> bool: return misfit(craft, spell, "cold") == ""):
			out.append("%s: не подходит ни к одному заклинанию" % craft)
	return out
