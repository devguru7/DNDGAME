extends RefCounted
## The new way of fighting: the keeper throws a harpoon on a chain at whoever stays out of the reach of its anchor, a guard the end of its own
## chain at whoever keeps just away from it. A narrow strip on
## the floor shows where it will fly, stops following a little before that, and whoever steps aside is whole. The first one in it is
## wounded and hauled towards the keeper, and is free again at once. The numbers are the row "harpoon" of C.MONSTERS; the strip lies
## with the other warnings in the match, and the way to whoever is found is that of every blow, see sim/threats.gd.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Blows := preload("res://sim/blows.gd")
const Flight := preload("res://sim/flight.gd")

const KIND := "harpoon"
const GAP := 0.2 # metres left between the two when it has hauled somebody all the way


# --- begun -------------------------------------------------------------------

## By its own will: at somebody it sees, too far for the anchor and near enough for the chain. Not when a wave is about to be ready, nor
## under the light of the lantern: nobody should have two of them to get away from at once. Whether it has begun.
static func begins(m: Node, body: Actor, target: Actor) -> bool:
	var move := body.move(KIND)
	if m.combat != Combat.NEW or move.is_empty() or m.tick < m.brains[body.id].harpoon_at or not Tempo.main_ready(m, body):
		return false
	if move.get("stands", false) and m.Leap.leaves(body, target): # after whoever goes away it leaps
		return false
	var far := body.flat_distance(target.position)
	var wave: int = m.brains[body.id].wave_at
	if far < move["decide"][0] or far > move["decide"][1] or wave > m.tick and wave < _free(m, move) or not Ailments.sees(body, target) or m.Threats.hazard_of(m, 0, "beam"):
		return false
	_start(m, body, target)
	return true


## The master throws it with a body of his own: at whoever is ahead of it, or straight on.
static func by_hand(m: Node, body: Actor) -> String:
	var move := body.move(KIND)
	if m.combat != Combat.NEW:
		return "Такое есть только в новом бою"
	if move.is_empty():
		return "Это умение стража и смотрителя"
	if body.prone:
		return "Лёжа %s не бросить" % move.get("thing", "гарпун")
	if body.windup_until > m.tick:
		return "Он уже замахнулся"
	if m.tick < m.brains[body.id].harpoon_at:
		return ("Цепь снова будет готова через " if move.has("thing") else "Гарпун снова будет готов через ") + HandRules.seconds(m.brains[body.id].harpoon_at - m.tick)
	var why := Tempo.main_refusal(m, body)
	if why == "":
		_start(m, body, m.Threats._hero_ahead(m, body, move["by_hand"]["length"], move["by_hand"]["angle"]))
	return why


## The first tick a wave may be raised at when this is thrown now: whoever is hauled needs a moment to walk off.
static func _free(m: Node, move: Dictionary) -> int:
	return m.tick + m.Threats.windup(m, move) + int(move["apart"])


static func _start(m: Node, body: Actor, target: Actor) -> void:
	var move := body.move(KIND)
	var brain: RefCounted = m.brains[body.id]
	brain.harpoon_at = m.tick + int(move["every"])
	brain.wave_at = maxi(brain.wave_at, _free(m, move))
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	body.windup_until = m.tick + m.Threats.windup(m, move)
	m.Guard.notes(m, body)
	body.windup_target = 0
	if target != null:
		body.face_towards(target.position)
	m.Threats._warn(m, {"kind": move["warns"], "owner": body.id, "from": body.position, "dir": body.forward(), "length": move["length"], "width": move["width"],
		"until": body.windup_until, "lock_at": body.windup_until - int(move["lock"]), "target": target.id if target != null else 0})
	m.Threats._points(m, body, m.hazards[-1], target)
	m.emit("harpoon_warning", {"actor": body.id, "until": body.windup_until})


# --- come true ---------------------------------------------------------------

## Its way, see Flight.course: like that of an arrow, but it is too heavy for a wall of wind.
static func flies(m: Node, body: Actor, threat: Dictionary, those: Array) -> Dictionary:
	var move := body.move(KIND)
	return Flight.arrow(m, body, threat["flies"], move["length"], those, move["width"] / 2, [])


## The first one in the strip, a rider for himself and his steed.
static func found(m: Node, body: Actor, threat: Dictionary, rolling: Array) -> Array[Actor]:
	var out: Array[Actor] = []
	var met: Variant = flies(m, body, threat, m._party().filter(func(actor: Actor) -> bool: return actor.rider == 0 and actor not in rolling and m.line_clear(body.eye(), actor.eye())))["by"]
	if met != null:
		out.append(m.actors[met])
	return out


static func land(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor], met: Array[Actor]) -> void:
	body.windup_until = 0
	var move := body.move(KIND)
	var reached := met + victims
	m.emit("harpoon", {"actor": body.id, "from": body.eye(), "to": flies(m, body, threat, [])["to"] if reached.is_empty() else Flight.sights(reached[0])})
	if reached.is_empty():
		m.emit("whiff", {"actor": body.id})
	for victim: Actor in victims if m.guard_attacks else []:
		var options := {"type": move["harm"]}
		if Blows.strike(m, body, victim, move["name"], move["dice"][0], move["dice"][1], move["dice"][2], true, options) and options.get("dealt", 0) > 0 and not victim.dead:
			_haul(m, body, victim, move["pull"], options.get("chance", 1.0))


## Straight towards the keeper, no nearer than beside it, and as with every push a wall or a column on the way stops it.
static func _haul(m: Node, body: Actor, victim: Actor, pull: float, part: float) -> void:
	var from := victim.position
	var way := body.position - from
	var far := minf(pull, body.flat_distance(from) - body.radius - victim.radius - GAP)
	var saddle := victim.mount
	if far > 0.0:
		m._push(victim, way * (far / body.flat_distance(from)), part)
		if victim.mount == saddle and victim.flat_distance(from) > 0.1: # a rider may be thrown out of it instead
			m.emit("hauled", {"actor": victim.id, "by": body.id, "far": victim.flat_distance(from)})
