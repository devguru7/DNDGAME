extends RefCounted
## What a hero sends flying: an arrow, a bolt, a ray, a thrown blade. Where it goes, what stops it and
## whom it meets are found here for all of them. Whether it may be loosed, what it costs and what
## follows a hit belong to whoever looses it. Every function takes the match.
##
## A mark says where it is sent: {"target": the id of a foe or 0, "rope", "brace": its id or "",
## "aim": the point looked at}. The rope goes before a brace, a brace before a foe. In the new way of
## fighting a shot goes where the player looks instead, see sim/flight.gd.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Map := preload("res://core/map.gd")
const Actor := preload("res://sim/actor.gd")
const Flight := preload("res://sim/flight.gd")
const Way := preload("res://sim/way.gd")


class Shot:
	var event := "" # told as it leaves; "" for a touch, nothing flies then
	var told := {} # what that event says besides who, from where and to where
	var arm := "" # the key of core/arms.gd a thing knows it by
	var name := "" # for the log
	var dice := [] # [count, sides, bonus]
	var ranged := true
	var options := {} # for Blows.strike
	var near := INF # metres before it falls and goes astray, and how far it gets at all; only the new way asks here
	var far := INF
	var things := true # whether it can harm the rope and the braces at all; only the new way asks here
	var keeps := false # and whether it is kept until there is somebody to loose it at
	var past_walls := false # a brace is struck whatever stands in between: only the gifts of a species do so, and only in the old way, see PROGRESS.md, 2

	func _init(seen: String, weapon: String, pool: Array, more: Dictionary) -> void:
		event = seen
		name = weapon
		dice = pool
		options = more


## A shot of a line of core/arms.gd. more: options of the blow besides its type and its key.
static func of(key: String, event: String, more: Dictionary = {}) -> Shot:
	var line: Dictionary = Arms.ALL[key]
	var options := {"type": line["harm"], "arm": key}
	options.merge(more, true)
	var shot := Shot.new(event, line["name"], line["dice"], options)
	shot.arm = key
	shot.near = line.get("near", INF)
	shot.far = line.get("far", INF)
	return shot


static func mark(target: Actor, to_rope: bool, brace: String, aim: Vector3) -> Dictionary:
	return {"target": target.id if target != null else 0, "rope": to_rope, "brace": brace, "aim": aim}


## The mark of a shot the player points themselves. By hand what stands there is found by the
## flight, and loose() writes it into the mark; what was named only says what the player meant.
static func pointed(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, aim: Vector3) -> Dictionary:
	var at := mark(target, to_rope, brace, aim)
	return at if not Way.by_hand(m, actor) else at.merged({"target": 0, "flies": true}, true)


static func point(m: Node, at: Dictionary) -> Vector3:
	if at.has("flies"):
		return at["aim"]
	if at["rope"]:
		return C.ROPE_POINT
	if at["brace"] != "":
		return Map.BRACES[at["brace"]]["point"]
	var target: Actor = m.actors.get(at["target"])
	return target.eye() if target != null else at["aim"]


## Metres from the eyes, for the range of the weapon.
static func distance(m: Node, actor: Actor, at: Dictionary) -> float:
	return actor.eye().distance_to(point(m, at))


## The whole flight, at once and in a straight line. True: a foe was hit.
static func loose(m: Node, actor: Actor, at: Dictionary, shot: Shot) -> bool:
	if at.has("flies"):
		return Flight.loose(m, actor, at, shot)
	var from := actor.eye()
	var goal := point(m, at)
	var wall: Dictionary = m.ray(from, goal)
	if shot.event != "":
		var told := {"actor": actor.id, "from": from, "to": goal if wall.is_empty() else wall["position"]}
		told.merge(shot.told)
		m.emit(shot.event, told)
	if not wall.is_empty() and not (shot.past_walls and at["brace"] != ""):
		m.emit("wall", {"at": wall["position"]})
		m.Throw.lies(m, actor, shot, wall["position"], null)
		return false
	var hit := meet(m, actor, at, shot)
	m.Throw.lies(m, actor, shot, goal, m.actors.get(at["target"]) if hit else null)
	return hit


## The end of the flight, when nothing has stopped it. True: a foe was hit.
static func meet(m: Node, actor: Actor, at: Dictionary, shot: Shot) -> bool:
	var target: Actor = m.actors.get(at["target"])
	if at["rope"] and m.cargo == "intact":
		m._hit_rope(actor, shot.name, shot.dice[0], shot.dice[1], shot.dice[2], shot.arm)
	elif at["brace"] != "":
		m._hit_brace(actor, at["brace"], shot.name, shot.dice[0], shot.dice[1], shot.dice[2], shot.arm)
	elif target != null and target.in_fight():
		return m.Blows.strike(m, actor, target, shot.name, shot.dice[0], shot.dice[1], shot.dice[2], shot.ranged, shot.options)
	return false
