extends "res://view2d/rings2d.gd"
## The blow of the left button in the flat picture. On the floor: how far the arm gets and how far aside, and the line the blow goes
## along; it is bright once the arm gets to somebody. Around whoever would be struck: the circles of rings2d.gd, the same three
## borders as the strip under the crosshair of the 3D window (view/hand_zone.gd) has. The blow lands if its line crosses the outer one.
## Nothing is reckoned here: view/aiming.gd says it all.

const C := preload("res://core/config.gd")
const Reach := preload("res://core/reach.gd")

const FLOOR := Color("f0ece0")
const STEP := 5.0 # degrees from one corner of the arc to the next

## On the floor: {"arc": degrees to each side of the look, "look": radians in the picture, "far": metres, "to": pixels from the hero to the end of the
## line, "gets": whether the arm gets to somebody, "clean"}; {} when the left button does not strike at arm's length, or nobody is near.
var ground: Dictionary = {}


## aim: as Aiming.look() tells of it, {} when nothing is to be seen; chased: the blow of R at whoever leaves.
func follow(aim: Dictionary, chased: Dictionary) -> void:
	ground = {}
	circles = []
	var me: Node3D = view.figures.get(view._my_id())
	if me == null or me.data.is_empty() or me.data["hp"] <= 0:
		return
	if not chased.is_empty():
		_circle(me, chased, view.client.snap["ask"]["source"])
	if aim.is_empty():
		return
	if aim.has("zone") and (circles.is_empty() or circles[0]["id"] != aim.get("struck", 0)):
		_circle(me, aim, aim.get("struck", 0))
	var arc: float = view._aiming.arm(aim)
	var gets: bool = aim.has("at")
	if arc == 0.0 or not gets and not _anybody(me):
		return
	var look: Vector3 = view._aiming.way()
	var blow := Hand.line(me.position, look, aim["at"]) if gets else look
	ground = {"arc": arc, "look": Vector2(look.x, look.z).angle(), "far": C.REACH, "to": Vector2(blow.x, blow.z).normalized() * C.REACH * World.METRE, "gets": gets, "clean": aim.get("clean", "")}


## A foe the player sees is near enough to think of a blow.
func _anybody(me: Node3D) -> bool:
	return view._aiming.foes(me).any(func(id: int) -> bool:
		var foe: Node3D = view.figures[id]
		return foe.visible and Reach.near(me.position, foe.position, foe.radius + Hand.FORESEEN))


func _circle(me: Node3D, aim: Dictionary, id: int) -> void:
	if not aim.has("zone") or id != 0 and not (view.figures.has(id) and view.figures[id].token.visible):
		return
	var body: Vector3 = aim["body"]
	var token: Node2D = view.figures[id].token if id != 0 else null
	var drawn := func(metres: float) -> float: return token.drawn(metres) if token != null else metres * World.METRE
	var away := Reach.flat(me.position, body)
	var rings: Array[float] = []
	for border: float in aim["zone"]: # degrees seen from the hero, as wide there as a circle that the line only touches
		rings.append(drawn.call(away * sin(deg_to_rad(minf(border, 90.0)))))
	var blow := Hand.line(me.position, view._aiming.way(), aim["at"])
	var way := Vector2(blow.x, blow.z).normalized()
	var to := Vector2(body.x - me.position.x, body.z - me.position.z)
	var past := way * to.dot(way) - to # from the middle of the body to the nearest place of the line
	circles.append({"id": id, "at": body, "rings": rings, "off": past.normalized() * float(drawn.call(past.length())), "clean": aim["clean"]})


func _draw_floor() -> void:
	if ground.is_empty():
		return
	var far: float = ground["far"] * World.METRE
	var arc: float = ground["arc"]
	var around := arc >= 180.0
	var edge := PackedVector2Array()
	var steps := ceili(minf(arc, 180.0) * 2.0 / STEP)
	for i in steps + 1:
		edge.append(Vector2.from_angle(ground["look"] + deg_to_rad(minf(arc, 180.0)) * (2.0 * i / steps - 1.0)) * far)
	var gets: bool = ground["gets"]
	_floor.draw_colored_polygon(edge.slice(1) if around else edge + PackedVector2Array([Vector2.ZERO]), Color(FLOOR, 0.16 if gets else 0.07))
	_floor.draw_polyline(edge, Color(FLOOR, 0.9 if gets else 0.35), 1.0)
	if not around:
		for end: Vector2 in [edge[0], edge[-1]]:
			_floor.draw_line(Vector2.ZERO, end, Color(FLOOR, 0.35 if gets else 0.15), 1.0)
	_floor.draw_line(Vector2.ZERO, ground["to"], Color(COLORS.get(ground["clean"], AWAY), 0.9 if gets else 0.35), 1.0)
