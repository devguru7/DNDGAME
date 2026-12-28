extends RefCounted
## The deck of the small games: which card is dealt for which slot. A file of cards is found by itself, core/games/cards/<engine>.gd, and
## comes in only when its engine is there: core/games/<engine>.gd. A slot without cards has no game, and the deed goes as it would.
## The agreement is docs/2d/GAMES.md.

const Gestures := preload("res://core/games/gestures.gd")

const RULES := "res://core/games/%s.gd"
const CARDS := "res://core/games/cards"

static var on := true # false: as if there were no card at all; the suites that are not about the games ask for it

static var _cards: Array[Dictionary] = [] # every card of every engine, each with "engine"
static var _engines := {} # name -> its rules


static func engine(name: String) -> GDScript:
	_read()
	return _engines.get(name)


static func engines() -> Array:
	_read()
	return _engines.keys()


static func all() -> Array[Dictionary]:
	_read()
	return _cards


static func card(id: String) -> Dictionary:
	_read()
	for one: Dictionary in _cards:
		if one["id"] == id:
			return one
	return {}


static func of(slot: String) -> Array[Dictionary]:
	_read()
	return _cards.filter(func(one: Dictionary) -> bool: return slot in one["slots"]) if on else [] as Array[Dictionary]


## The next card of a slot, "" for none. bag: what this hero has not seen since the bag was filled, by the slot; it is changed. All the
## cards come once, then all again, and one engine does not come twice running while there is another. rather: the player's favourite.
static func draw(bag: Dictionary, slot: String, luck: RandomNumberGenerator, rather := "") -> String:
	var ids := of(slot).map(func(one: Dictionary) -> String: return one["id"])
	if ids.is_empty():
		return ""
	if rather in ids:
		return rather
	var mine: Dictionary = bag.get_or_add(slot, {"left": [], "last": ""})
	mine["left"] = mine["left"].filter(func(id: String) -> bool: return id in ids)
	if mine["left"].is_empty():
		mine["left"] = ids.duplicate()
	var fresh: Array = mine["left"].filter(func(id: String) -> bool: return card(id)["engine"] != mine["last"])
	if fresh.is_empty() and ids.any(func(id: String) -> bool: return card(id)["engine"] != mine["last"]): # only the same engine is left: the others come again
		fresh = ids.filter(func(id: String) -> bool: return card(id)["engine"] != mine["last"])
	if fresh.is_empty():
		fresh = mine["left"]
	var out: String = fresh[luck.randi_range(0, fresh.size() - 1)]
	mine["left"].erase(out)
	mine["last"] = card(out)["engine"]
	return out


## What the server and the panel reckon alike.
static func challenge(id: String, hero: Dictionary, deal: int, ease: float) -> Dictionary:
	var one := card(id)
	return engine(one["engine"]).challenge(one, hero, deal, ease) if not one.is_empty() else {}


static func _read() -> void:
	if not _engines.is_empty():
		return
	for file: String in ResourceLoader.list_directory(CARDS):
		var name := file.get_basename()
		if not file.ends_with(".gd") or not ResourceLoader.exists(RULES % name):
			continue
		_engines[name] = load(RULES % name)
		for one: Dictionary in load(CARDS.path_join(file)).CARDS:
			_cards.append(one.merged({"engine": name}))
	for one: Dictionary in Gestures.cards():
		_engines[one["engine"]] = load(RULES % one["engine"])
		_cards.append(one)
