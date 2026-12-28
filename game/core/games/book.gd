extends RefCounted
## The living book of the wizard in the new way of fighting (docs/2d/BOOK.md): which spells lie in it and on which leaf, what is prepared, the runes of
## every spell and how well they were laid. The book is a choice and no engine of the deck; what the server makes of it is sim/book.gd, the window
## view/games/book_panel.gd. No numbers of the spells themselves are here.

const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Stocks := preload("res://core/stocks.gd")

const CLASS := "wizard"
const LEAVES := 9
const ON_LEAF := 4
const ROOM := [3, 9] # cantrips beside the bolt of the left button, and spells
## The spells of the class that have to be prepared like any other, and the number they are cast by (Powers.skill), 0 for a reaction.
const OWN := {"fireball": 1, "misty_step": 2, "magic_missile": 4, "shield": 0}
## Always at hand and takes no room.
const FREE := {"ice": 3}
const UNLEAVED := ["shield", "feather_fall"] # reactions come by themselves
const LAID := [["ray_of_frost", "shocking_grasp", "acid_splash"], ["magic_missile", "sleep", "mage_armor", "find_familiar"], ["fireball", "burning_hands", "flaming_sphere"],
	["lightning_bolt", "ice"], ["misty_step", "web"]]
const NAMES := ["Заговоры", "I круг", "Огонь", "Молнии и лёд", "Разное"] # of the leaves above, while nothing was moved

const RUNES := 4 # how many a spell has, each a digit from 1 to 4
## ms: laid without a mistake sooner than this is perfect, sooner than that is clean. Every point of Intelligence gives a little more.
const FAST := 1200
const SLOW := 2500
const WITS := 150
## Nobody lays four of them faster.
const HUMAN := 160


static func has(id: String) -> bool:
	return OWN.has(id) or FREE.has(id) or Grimoire.ALL.has(id) and CLASS in Grimoire.ALL[id]["who"]


## Its line in the table it comes from: "name", "circle", "voice".
static func entry(id: String) -> Dictionary:
	return Grimoire.ALL[id] if Grimoire.ALL.has(id) else Abilities.ALL[id]


## The spell a command of the class casts, "" for none of the book. n: as of Powers.skill.
static func by_number(n: int) -> String:
	for id: String in OWN:
		if n > 0 and OWN[id] == n:
			return id
	return "ice" if n == FREE["ice"] else ""


static func number(id: String) -> int:
	return OWN.get(id, FREE.get(id, 0))


# --- what is prepared ------------------------------------------------------------

## studied: of the grimoire. shut: those of OWN the wizard has put away.
static func prepared(id: String, studied: Array, shut: Array) -> bool:
	return FREE.has(id) or (id not in shut if OWN.has(id) else id in studied)


## A ritual is read from the leaf without preparing, while nobody looks for the party.
static func ritual(id: String) -> bool:
	return Grimoire.ALL.has(id) and Grimoire.ritual(CLASS, id)


static func room(shut: Array) -> Array:
	return [ROOM[0], ROOM[1] - OWN.size() + shut.size()]


## How many places are taken: [cantrips, spells].
static func taken(studied: Array, shut: Array) -> Array:
	var simple := studied.filter(func(id: String) -> bool: return Grimoire.ALL[id]["circle"] == 0).size()
	return [simple, studied.filter(func(id: String) -> bool: return Grimoire.ALL[id]["circle"] > 0 and not ritual(id)).size() + OWN.size() - shut.size()]


## Why this set cannot be, or "".
static func refusal(studied: Array, shut: Array) -> String:
	for id: Variant in shut:
		if not id is String or not OWN.has(id) or shut.count(id) > 1:
			return "Такого заклинания в книге нет"
	return ""


# --- the leaves -----------------------------------------------------------------

## The leaves of this wizard: as he has laid them, or as they come, and whatever is prepared and lies nowhere goes where there is room.
static func leaves(own: Array, studied: Array) -> Array:
	var out: Array = (own if not own.is_empty() else LAID).map(func(leaf: Array) -> Array: return leaf.duplicate())
	for id: String in OWN.keys() + FREE.keys() + studied:
		if id in UNLEAVED or leaf_of(out, id) != -1:
			continue
		var simple: bool = entry(id)["circle"] == 0
		var there := -1
		for i in range(0 if simple else 1, out.size()):
			if out[i].size() < ON_LEAF:
				there = i
		if simple and out[0].size() < ON_LEAF:
			there = 0
		if there != -1:
			out[there].append(id)
		elif out.size() < LEAVES:
			out.append([id])
	return out


static func leaf_of(laid: Array, id: String) -> int:
	for i in laid.size():
		if id in laid[i]:
			return i
	return -1


static func title(own: Array, leaf: int) -> String:
	return NAMES[leaf] if own.is_empty() and leaf < NAMES.size() else "Лист %d" % (leaf + 1)


## Why the leaves cannot lie so, or "".
static func unfit(laid: Variant) -> String:
	if not laid is Array or laid.size() > LEAVES:
		return "В книге не больше %d листов" % LEAVES
	var seen := {}
	for leaf: Variant in laid:
		if not leaf is Array or leaf.size() > ON_LEAF:
			return "На листе не больше %d заклинаний" % ON_LEAF
		for id: Variant in leaf:
			if not id is String or not has(id) or id in UNLEAVED or seen.has(id):
				return "Такого листа быть не может"
			seen[id] = true
	return ""


# --- the runes ------------------------------------------------------------------

## Four digits from 1 to 4, no two spells of the wizard alike, the same in every game.
static func runes(id: String) -> Array[int]:
	var all: Array = OWN.keys() + FREE.keys() + Grimoire.ALL.keys().filter(func(other: String) -> bool: return CLASS in Grimoire.ALL[other]["who"])
	var left := (all.find(id) * 101 + 27) % 256 # 101 has nothing in common with 256: every spell has its own number
	var out: Array[int] = []
	for i in RUNES:
		out.append(left % 4 + 1)
		left /= 4
	return out


## [sooner than this is perfect, sooner than that is clean], in ms. wits: the modifier of Intelligence. ease: how strict the games are for this player.
static func times(wits: int, ease_now: float) -> Array[int]:
	return [roundi((FAST + WITS * maxi(wits, 0)) * ease_now), roundi((SLOW + WITS * maxi(wits, 0)) * ease_now)]


## inputs: [[the digit, 0, ms since the runes were shown], …]. "" when they are not laid to the end or no hand could lay them so.
static func grade(id: String, inputs: Variant, wits: int, ease_now: float) -> String:
	if not inputs is Array or inputs.size() != RUNES:
		return ""
	var wrong := 0
	var last := 0.0
	var signs := runes(id)
	for i in RUNES:
		var one: Variant = inputs[i]
		if not one is Array or one.size() != 3 or not one[0] is int or not (one[2] is int or one[2] is float) or not is_finite(one[2]) or one[2] < last:
			return ""
		last = one[2]
		wrong += int(one[0] != signs[i])
	if last < HUMAN:
		return ""
	var limits := times(wits, ease_now)
	return "poor" if wrong > 0 or last > limits[1] else "perfect" if last <= limits[0] else "clean"


## What the formula is worth when it is said aloud, and the mere name of the spell.
const SAID := {"formula": "perfect", "name": "clean"}
