extends RefCounted
## How a leap looks (sim/leap.gd): the foe crouches while its circle grows brighter, then goes through the air to it. The way itself is
## the server's, only the height is drawn: a snapshot comes too seldom for a third of a second. The circle is in scenery.gd.

const C := preload("res://core/config.gd")

const CROUCH := 0.28 # metres down, the deeper the nearer the leap
const HEIGHT := 1.5 # in the middle of the way


## Every frame, when everybody else is in their places. tick: the server's now, as near as it is known.
static func show(figures: Dictionary, hazards: Array, tick: float) -> void:
	for figure: Node3D in figures.values():
		figure.hop = 0.0
	for hazard: Dictionary in hazards:
		if hazard["kind"] != "leap" or not figures.has(hazard["owner"]):
			continue
		var figure: Node3D = figures[hazard["owner"]]
		var way: float = (tick - hazard["off"]) / (hazard["until"] - hazard["off"])
		if not hazard.has("to") or way <= 0.0:
			figure.hop = -CROUCH * clampf(1.0 + (tick - hazard["off"]) / (C.TPS * 0.5), 0.0, 1.0)
			continue
		way = minf(way, 1.0)
		figure.position = (hazard["start"] as Vector3).lerp(hazard["to"], way)
		figure.hop = 4.0 * HEIGHT * way * (1.0 - way)


## In big letters for whoever it goes for, and for whoever stands in its circle; "" for everybody else.
static func alarm(hazard: Dictionary, me: Dictionary) -> String:
	if me.is_empty() or me.get("hp", 0) <= 0:
		return ""
	var off := Vector2(me["pos"].x - hazard["from"].x, me["pos"].z - hazard["from"].z).length()
	return "ПРЫЖОК!  Прочь из круга" if off <= hazard["width"] else "ПРЫЖОК!  Не войдите в круг" if hazard["target"] == me["id"] else ""
