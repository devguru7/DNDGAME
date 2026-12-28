extends RefCounted
## The hands of a bot in the new way of fighting: how well a player of a certain skill points a blow and gets out of the way of one. It
## only chooses the aim and the moment of a key, as a player would; the server judges both by its own rules.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const Deck := preload("res://core/games/deck.gd")
const Actor := preload("res://sim/actor.gd")

## hits: the part of the blows that meet; grades: how those are shared between perfect, clean and poor, so that a hit is worth 0.9, 1.0
## and 1.1 of the plain damage; leaves: the part of the foes' blows they get out of the way of. From docs/redesign/REDESIGN_TASKS.md, 2.10.
## error: by how many ms a press of a small game goes wrong, lapse: how often it goes wrong altogether, from docs/2d/DIFFICULTY.md.
const LEVELS := {
	"novice": {"hits": 0.65, "grades": [0.15, 0.37, 0.48], "leaves": 0.25, "error": 110.0, "lapse": 0.04},
	"middle": {"hits": 0.78, "grades": [0.30, 0.40, 0.30], "leaves": 0.40, "error": 70.0, "lapse": 0.02},
	"skilled": {"hits": 0.90, "grades": [0.50, 0.33, 0.17], "leaves": 0.60, "error": 45.0, "lapse": 0.01},
	"sure": {"hits": 1.0, "grades": [1.0, 0.0, 0.0], "leaves": 0.0, "error": 0.0, "lapse": 0.0}, # the bots as they were before
}
const PLAIN_ODDS := [7.0, false, false] # of a shot the server tells nothing of
const PRESS := 3 # ticks before the blow the key goes down

var level := {}
var dice := RandomNumberGenerator.new()
var came := 0 # blows that would have found a hero
var left := 0 # those the hero tried to get out of the way of
var _seen := {} # "hero source tick" -> whether the hero reacts


func _init(name: String, a_seed: int) -> void:
	level = LEVELS[name]
	dice.seed = a_seed


## Where the hand points instead of the middle of this foe.
func point(m: Node, hero: Actor, foe: Actor, at: Vector3) -> Vector3:
	var flat := Vector3(foe.position.x - hero.position.x, 0, foe.position.z - hero.position.z)
	if flat.length() < 0.05:
		return at
	var side := 1.0 if dice.randf() < 0.5 else -1.0
	var near: Dictionary = m.Hand.foretells(m, hero)
	var dex := int(foe.stats["dex_save"])
	if near.has(foe.id):
		var off := _off(Hand.zone(Hand.half(hero.position, foe.position, foe.radius), near[foe.id][0], hero.kind, dex), 8.0)
		return hero.position + flat.rotated(Vector3.UP, deg_to_rad(off) * side) + Vector3(0, at.y - hero.position.y, 0)
	var odds: Array = m.Flight.foretells(m, hero).get("odds", {}).get(foe.id, PLAIN_ODDS)
	var aside := _off(Hand.zone(foe.radius, Hand.drift(odds[0], odds[1], odds[2]), hero.kind, dex), 0.5)
	return at + flat.normalized().cross(Vector3.UP) * aside * side


## The middle of the ring this hand has found, or so much beyond the last of them.
func _off(borders: Array[float], beyond: float) -> float:
	if dice.randf() >= level["hits"]:
		return borders[2] + beyond
	var luck := dice.randf()
	if luck < level["grades"][0]:
		return 0.0
	return (borders[0] + borders[1]) / 2 if luck < level["grades"][0] + level["grades"][1] else (borders[1] + borders[2]) / 2


## Whoever meets blows by the dice gets out of the marked places only.
## Once for each blow on its way: whether the hero does something about it, and then the block at its time, or a roll where no block helps.
func guard(m: Node, hero: Actor) -> void:
	var blows: Array = ([] if m.Way.dices(m, hero, "guard") else m.Block.foretells(m, hero).get("blows", [])) + m.Roll.foretells(m, hero)
	for blow: Array in blows:
		if blow[1] - m.tick > PRESS:
			continue
		var key := "%d %d %d" % [hero.id, blow[0], blow[1]]
		if not _seen.has(key):
			came += 1
			_seen[key] = dice.randf() < level["leaves"]
			left += int(_seen[key])
		elif not _seen[key]:
			continue
		if not _seen[key]:
			continue
		_seen[key] = false # pressed once
		if blow.size() == 3 and blow[2] == "" and m.command(hero.id, "block", {}) == "":
			continue
		var source: Actor = m.actors.get(blow[0])
		var way := Vector2(0, 1) if source == null else Vector2(hero.position.z - source.position.z, source.position.x - hero.position.x).normalized()
		m.command(hero.id, "dodge", {"dir": way * (1.0 if dice.randf() < 0.5 else -1.0)})


## The small game of this slot, played as this hand can: the field "game" of the command, {} where no card is dealt.
func play(m: Node, hero: Actor, slot: String, foe := 0) -> Dictionary:
	var offer: Dictionary = m.Games.offers(m, hero).get(slot, {})
	if offer.is_empty():
		return {}
	var row: Array = offer["foes"].get(foe, [offer["ease"], 1, []])
	var out := {"slot": slot, "deal": offer["deal"], "ease": row[0]}
	for i in row[1]:
		out[["inputs", "second"][i]] = presses(Deck.challenge(offer["card"], {}, offer["deal"] + i, row[0]))
	return out


## The presses of this hand: every one off by its error, and now and then nowhere near.
func presses(game: Dictionary) -> Array:
	return Deck.engine(game["engine"]).sample(game, "perfect").map(func(record: Array) -> Array:
		var off := dice.randfn(0.0, level["error"]) if dice.randf() >= level["lapse"] else 400.0
		return [record[0], record[1], maxi(0, roundi(record[2] + off))])
