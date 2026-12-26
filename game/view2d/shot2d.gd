extends "res://view2d/rings2d.gd"
## Where a shot of the left button, or of the key held down, would go in the flat picture: the way over the floor to the very place where the
## server would end it, what it ends in, how far the hands tremble, and the circles around whoever it passes. The same shot is told of in the
## 3D window by view/shot_zone.gd; view/aiming.gd has reckoned it. In the old way of fighting, where a d20 decides, there is only the way.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Forms := preload("res://core/forms.gd")
const Flights := preload("res://view2d/flights2d.gd")

const DASH := Vector2(5.0, 4.0) # pixels of a dash and of the gap after it
const LONG_GAP := 9.0 # past the near range, where nothing is forgiven
const SURE := Color("ffd070") # the way to somebody in the old way of fighting
const STOPPED := Color("ff7a5a") # what ends before it gets there

## {"from", "to": of the world, "near": the near range, "end": "wall", "floor", "air", "body", "wind", "far" for out of range, "clean", "sure": whether it is for
## somebody, "shakes"}; {} when nothing would fly.
var path: Dictionary = {}


## shot: as Aiming.foresee tells of it, {} for none; aim: from Aiming.look(), {} when nothing is to be seen.
func follow(shot: Dictionary, aim: Dictionary) -> void:
	path = {}
	circles = []
	var me: Node3D = view.figures.get(view._my_id())
	if me == null or me.data.is_empty() or me.data["hp"] <= 0:
		return
	var eye: Vector3 = me.position + Vector3(0, Forms.eyes(me.data), 0)
	if shot.is_empty():
		_by_dice(me, eye, aim)
		return
	var end := "far" if shot["far"] else "body" if shot["clean"] != "" else "wind" if shot["wind"] else Flights.stopped(shot["to"]) if shot["wall"] else "air"
	path = {"from": eye, "to": shot["to"], "near": shot["near"], "end": end, "clean": shot["clean"], "sure": shot["clean"] != "" and not shot["far"], "shakes": shot["shakes"], "point": shot["point"]}
	if shot.has("zone") and not shot["far"]:
		_circle(shot, eye)


## A straight line to what is pointed at, or to the wall before it, as sim/shots.gd has it.
func _by_dice(me: Node3D, eye: Vector3, aim: Dictionary) -> void:
	if aim.is_empty() or view._aiming.new_way() or me.data["form"] != "" or not C.HEROES.has(me.kind) or view._aiming.arm(aim) > 0.0:
		return
	var arm := Arms.left(me.kind, me.data["weapon"])
	if not Arms.shoots(arm) or aim.has("dry"):
		return
	var goal: Vector3 = aim["aim"]
	var hit: Dictionary = view.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID))
	var far := eye.distance_to(goal) > float(Arms.ALL[arm]["far"])
	var aimed: bool = aim["target"] != 0 or aim["rope"] or aim["brace"] != ""
	var end := "far" if far else "body" if aimed and hit.is_empty() else "air" if hit.is_empty() else Flights.stopped(hit["position"])
	path = {"from": eye, "to": goal if hit.is_empty() else hit["position"], "near": INF, "end": end, "clean": "", "sure": end == "body", "shakes": false, "point": goal}


func _circle(shot: Dictionary, eye: Vector3) -> void:
	var id: int = shot["by"] if shot["by"] is int else 0
	if id != 0 and not (view.figures.has(id) and view.figures[id].token.visible):
		return
	var token: Node2D = view.figures[id].token if id != 0 else null
	var drawn := func(metres: float) -> float: return token.drawn(metres) if token != null else metres * World.METRE
	var body: Dictionary = shot["body"]
	var rings: Array[float] = []
	for border: float in shot["zone"]:
		rings.append(drawn.call(border))
	# Beside the body is beside it in the picture, over it is further on: so the mark is in a circle exactly when the shot is.
	var off: Vector3 = shot["at"] - Geometry3D.get_closest_point_to_segment(shot["at"], body["low"], body["high"])
	var way := Vector2(shot["at"].x - eye.x, shot["at"].z - eye.z).normalized()
	var aside := way.orthogonal() * Vector2(off.x, off.z).dot(way.orthogonal()) + way * off.y
	circles.append({"id": id, "at": body["low"].lerp(body["high"], 0.5), "rings": rings, "off": aside.normalized() * float(drawn.call(shot["gap"])), "clean": shot["clean"]})


func color() -> Color:
	return STOPPED if path["end"] == "far" else COLORS[path["clean"]] if path["clean"] != "" else SURE if path["sure"] else AWAY


func _draw_floor() -> void:
	if path.is_empty():
		return
	var from: Vector3 = path["from"]
	var to: Vector3 = path["to"]
	var near: float = path["near"]
	var paint := Color(color(), 0.95 if path["sure"] else 0.6)
	_floor.draw_set_transform(-_floor.position) # from here on everything is a place on the ground
	if path["shakes"]:
		var way := World.spot(path["point"] - from)
		for side: float in [-1.0, 1.0]:
			var edge := way.normalized().rotated(deg_to_rad(Hand.TREMBLE.x) * side) * World.spot(to - from).length()
			_floor.draw_line(World.spot(from) + Token.MIDDLE, World.spot(from) + Token.MIDDLE + edge, Color(AWAY, 0.3), 1.0)
	var whole := maxf(1.0, World.spot(to - from).length())
	var step := 0.0
	while step < whole:
		var next := minf(step + DASH.x, whole)
		_floor.draw_line(Flights.seen(from, to, near, step / whole), Flights.seen(from, to, near, next / whole), paint, 1.0)
		step = next + (LONG_GAP if next / World.METRE > near else DASH.y)
	var end := Flights.seen(from, to, near, 1.0)
	var ahead := World.spot(to - from).normalized()
	var across := ahead.orthogonal()
	match path["end"]:
		"wall": # it runs into something
			for part: Array in [[4.0, Token.INK], [2.0, STOPPED]]:
				_floor.draw_line(end - across * 5.0, end + across * 5.0, part[1], part[0])
		"floor": # it goes into the floor
			for way: Vector2 in [Vector2(3, 2), Vector2(3, -2)]:
				_floor.draw_line(end - way, end + way, STOPPED, 1.0)
		"far": # it is not loosed at all
			for way: Vector2 in [Vector2(4, 4), Vector2(4, -4)]:
				for part: Array in [[3.0, Token.INK], [1.0, STOPPED]]:
					_floor.draw_line(end - way, end + way, part[1], part[0])
		"air", "wind": # it flies on, or away
			_floor.draw_polyline(PackedVector2Array([end - ahead * 4.0 + across * 3.0, end, end - ahead * 4.0 - across * 3.0]), paint, 1.0)
