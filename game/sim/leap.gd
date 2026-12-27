extends RefCounted
## The new way of fighting: a foe leaps after whoever runs from it. It crouches, and a circle on the floor shows where it will come
## down: there where the one it goes for will be by then, if they just go on. A little before it takes off the circle stays where it
## is, and whoever walks out of it is whole. The numbers are the row "leap" of C.MONSTERS; the circle lies with the other warnings in
## the match, and what the leap does to whoever is found goes the way of every blow, see sim/threats.gd.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Blows := preload("res://sim/blows.gd")

const KIND := "leap"
const STRIDE := 0.25 # how often the floor under the way is looked at, in metres
const NOWHERE := "Прыгнуть некуда: впереди стена, пропасть или слишком высоко"


# --- begun -------------------------------------------------------------------

## By its own will: after somebody it sees, who goes away from it and will still be near enough by then. Whether it has begun.
static func begins(m: Node, body: Actor, target: Actor) -> bool:
	var move := body.move(KIND)
	if move.is_empty() or m.combat != Combat.NEW or m.tick < m.brains[body.id].leap_at or body.order == "hold" or not Tempo.main_ready(m, body) or _unable(m, body) != "":
		return false
	var far := body.flat_distance(target.position)
	if far < move["decide"][0] or far > move["decide"][1] or not _leaves(body, target) or not Ailments.sees(body, target):
		return false
	var ticks: int = m.Threats.windup(m, move) + int(move["flight"])
	var at := _place(m, body, target, ticks)
	if body.flat_distance(_there(target, ticks)) > move["length"] or not at.is_finite() or m.Grimoire.harmful(m, stands(body, at)):
		return false
	if body.order == "guard" and at.distance_to(m.brains[body.id].guard_point) > C.GUARD_LEASH:
		return false
	_start(m, body, at, target)
	return true


## The master leaps with a body of his own: after whoever is ahead of it, or straight on as far as it goes.
static func by_hand(m: Node, body: Actor) -> String:
	var move := body.move(KIND)
	if m.combat != Combat.NEW:
		return "Такое есть только в новом бою"
	if move.is_empty():
		return "Это умение стража"
	var why := _unable(m, body)
	if why == "" and m.tick < m.brains[body.id].leap_at:
		why = "Прыгнуть этот враг сможет через " + HandRules.seconds(m.brains[body.id].leap_at - m.tick)
	if why == "":
		why = Tempo.main_refusal(m, body)
	if why != "":
		return why
	var target: Actor = m.Threats._hero_ahead(m, body, move["by_hand"]["length"], move["by_hand"]["angle"])
	var at := Vector3.INF
	if target != null:
		at = _place(m, body, target, m.Threats.windup(m, move) + int(move["flight"]))
	else:
		var far: float = move["decide"][1]
		while far >= C.REACH and not at.is_finite():
			var spot := _floor(body.position + body.forward() * far)
			at = spot if reaches(m, body, spot) else at
			far -= 2.0 * STRIDE
	if not at.is_finite():
		return NOWHERE
	_start(m, body, at, target)
	return ""


static func _start(m: Node, body: Actor, at: Vector3, target: Actor) -> void:
	var move := body.move(KIND)
	m.brains[body.id].leap_at = m.tick + int(move["every"])
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	var off: int = m.tick + m.Threats.windup(m, move)
	body.windup_until = off + int(move["flight"])
	m.Guard.notes(m, body)
	body.windup_target = 0
	body.face_towards(at)
	m.Threats._warn(m, {"kind": move["warns"], "owner": body.id, "from": at, "dir": body.forward(), "length": move["length"], "width": move["width"],
		"until": body.windup_until, "lock_at": off - int(move["lock"]), "off": off, "target": target.id if target != null else 0})
	m.emit("leap", {"actor": body.id, "until": body.windup_until})


## Why it may not leave the floor at all, or "".
static func _unable(m: Node, body: Actor) -> String:
	if body.prone:
		return "Лёжа не прыгнуть"
	if body.under("still") or body.pinned_until > m.tick:
		return "Его что-то держит: с места не сойти"
	return "Он держит добычу" if body.grappling != 0 else ""


static func _leaves(body: Actor, target: Actor) -> bool:
	return target.moving and Reach.ahead(body.position, (target.position - body.position) * Vector3(1, 0, 1), body.position + target.velocity, 60.0)


# --- where to ----------------------------------------------------------------

## Where this one will be after so many ticks, going on as now.
static func _there(target: Actor, ticks: int) -> Vector3:
	return target.position + target.velocity * (float(ticks) / C.TPS if target.moving else 0.0)


static func _floor(at: Vector3) -> Vector3:
	return Vector3(at.x, Map.height_at(at.x, at.z), at.z)


## The middle of the circle for somebody who comes to where they go in so many ticks; not so far when there is a wall or an edge in
## the way. INF: nowhere.
static func _place(m: Node, body: Actor, target: Actor, ticks: int) -> Vector3:
	for part: float in [1.0, 0.5, 0.0]:
		var at := _floor(target.position.lerp(_there(target, ticks), part))
		if reaches(m, body, at):
			return at
	return Vector3.INF


## The place it comes down on itself: an arm short of the middle, so as not to land on anybody's head.
static func stands(body: Actor, at: Vector3) -> Vector3:
	var way := Vector3(at.x - body.position.x, 0, at.z - body.position.z)
	return _floor(body.position + way.limit_length(maxf(0.0, way.length() - float(body.move(KIND)["short"]))))


## Whether it can leap from where it is to a circle there: near enough, not too high, over a floor all the way, through nothing,
## with room to stand, and no nearer to what it fears.
static func reaches(m: Node, body: Actor, at: Vector3) -> bool:
	var move := body.move(KIND)
	var from := body.position
	var far := body.flat_distance(at)
	if far > float(move["length"]) or Landing.forbids(from, at, body.fears, false) != "":
		return false
	for i in ceili(far / STRIDE) + 1:
		var under := from.lerp(at, minf(1.0, i * STRIDE / maxf(far, 0.01)))
		if not Map.walkable(under.x, under.z) or Map.height_at(under.x, under.z) > from.y + float(move["rise"]):
			return false
	return m.line_clear(body.eye(), at + Vector3(0, 1.0, 0)) \
		and Landing.room(m.get_world_3d().direct_space_state, stands(body, at), body.radius, [body.get_rid()], C.LAYER_WORLD, body.tall)


## A tick of the match for a circle that has not stopped yet.
static func follow(m: Node, body: Actor, hazard: Dictionary, target: Actor) -> void:
	var at := _place(m, body, target, hazard["until"] - m.tick)
	if at.is_finite():
		hazard["from"] = at
		body.face_towards(at)
		hazard["dir"] = body.forward()


# --- in the air --------------------------------------------------------------

## A tick of the match, when everybody has made their step. It goes over whoever is under it. Held, thrown down or shut in while it
## crouches, it does not take off, and what it has paid is gone.
static func step(m: Node) -> void:
	for hazard: Dictionary in m.hazards:
		if hazard["kind"] != KIND:
			continue
		var body: Actor = m.actors.get(hazard["owner"])
		if body == null or not body.can_act() or body.windup_until == 0:
			continue
		if m.tick == hazard["off"] - HandRules.ASK_TICKS:
			m.Reactions.at_leaper(m, body)
		if m.tick < hazard["off"]:
			continue
		if m.tick == hazard["off"]:
			if _unable(m, body) != "" or not reaches(m, body, hazard["from"]):
				body.windup_until = 0
				continue
			hazard["start"] = body.position
			hazard["to"] = stands(body, hazard["from"])
		elif hazard.has("start"):
			var way: Vector3 = (hazard["start"] as Vector3).lerp(hazard["to"], float(m.tick - hazard["off"]) / (hazard["until"] - hazard["off"]))
			body.position = Vector3(way.x, maxf(way.y, Map.height_at(way.x, way.z)), way.z)
			if m.tick == hazard["until"]:
				_touch_down(m, body, hazard)


## Beside whoever stands on its place, never into them.
static func _touch_down(m: Node, body: Actor, hazard: Dictionary) -> void:
	var back: Vector3 = -hazard["dir"]
	for far: float in [0.0, 0.4, 0.8]:
		for side: float in [0.0, 45.0, -45.0, 90.0, -90.0]:
			var at := _floor(hazard["to"] + back.rotated(Vector3.UP, deg_to_rad(side)) * far)
			if Map.walkable(at.x, at.z) and absf(at.y - body.position.y) < Reach.RISE and m.line_clear(body.eye(), at + Vector3(0, 1.0, 0)) and m.room_at(body, at):
				body.position = at
				return


# --- come true ---------------------------------------------------------------

## Everybody in the circle, a rider for himself and his steed. A wall keeps it off, and whoever has charmed the leaper is not hurt.
static func found(m: Node, body: Actor, threat: Dictionary) -> Array[Actor]:
	var out: Array[Actor] = []
	var from: Vector3 = threat["from"]
	for actor: Actor in m._party():
		if not actor.dead and actor.rider == 0 and not Ailments.charmed_by(body, actor) and Reach.near(from, actor.position, 0.0, threat["width"]) and m.line_clear(from + Vector3(0, 1.0, 0), actor.eye()):
			out.append(actor)
	return out


static func land(m: Node, body: Actor, victims: Array[Actor], met: Array[Actor]) -> void:
	body.windup_until = 0
	var move := body.move(KIND)
	if victims.is_empty():
		m.emit("whiff", {"actor": body.id} if met.is_empty() else {"actor": body.id, "met": true})
	for victim: Actor in victims if m.guard_attacks else []:
		Blows.strike(m, body, victim, move["name"], move["dice"][0], move["dice"][1], move["dice"][2], false, {"type": move["harm"]})
