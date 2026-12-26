extends Node2D
## The blow of the left button in the flat picture. On the floor: how far the arm gets and how far aside, and the line the blow goes
## along; it is bright once the arm gets to somebody. Around whoever would be struck: the circles of core/hand.gd, the same three
## borders as the strip under the crosshair of the 3D window (view/hand_zone.gd) has. The blow lands if its line crosses the outer one; what the
## bonus to hit forgives is the blue band beyond the body, and the mark is where the line passes. Nothing is reckoned here:
## view/aiming.gd says it all. The floor is in the picture, the circles are over it in the units of the window, too fine for its pixels.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

## The colours of the three borders. What is forgiven is not red as in the 3D window: the frame of a foe is.
const COLORS := {"poor": Color("7ec8ff"), "clean": Color("ffffff"), "perfect": Color("ffb826")}
const BEHIND := 0.25 # how much is seen of the name of somebody else that lies over the foe the blow is for
const FLOOR := Color("f0ece0")
const AWAY := Color(0.75, 0.8, 0.85) # of a blow that goes past
const STEP := 5.0 # degrees from one corner of the arc to the next

var view: Node
## On the floor: {"arc": degrees to each side of the look, "look": radians in the picture, "far": metres, "to": pixels from the hero to the end of the
## line, "gets": whether the arm gets to somebody, "clean"}; {} when the left button does not strike at arm's length, or nobody is near.
var ground: Dictionary = {}
## The circles: {"id": the foe or 0, "at": the place of the world of a thing, "rings": pixels of the picture for perfect, clean and poor,
## "off": pixels from the middle to where the line passes, "clean": "" for past it}.
var circles: Array[Dictionary] = []

var _floor := Node2D.new()


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the bodies and the camera
	_floor.draw.connect(_draw_floor)
	view.world2d.ground.add_child(_floor)
	view.world2d.ground.move_child(view.world2d.bodies, -1)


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


## The middle of a circle on the ground of the picture.
func middle(circle: Dictionary) -> Vector2:
	return view.figures[circle["id"]].token.middle() if circle["id"] != 0 else World.whole(World.spot(circle["at"])) + Token.MIDDLE


func _process(_delta: float) -> void:
	position = view.world2d.words.position # it goes with the names, and is over them
	var me: Node3D = view.figures.get(view._my_id())
	if me != null:
		_floor.position = World.whole(World.spot(me.position)) + Token.MIDDLE
	circles = circles.filter(func(circle: Dictionary) -> bool: return circle["id"] == 0 or view.figures.has(circle["id"]))
	for id: int in view.figures:
		var plate: Node2D = view.figures[id].plate
		plate.modulate.a = BEHIND if circles.any(func(circle: Dictionary) -> bool: return circle["id"] != id and _covered(circle, plate)) else 1.0
	_floor.queue_redraw()
	queue_redraw()


func _covered(circle: Dictionary, plate: Node2D) -> bool:
	var far: float = circle["rings"][2] * view.world2d._zoom().x
	return plate.visible and plate.box().intersects(Rect2(view.world2d.in_window(middle(circle)), Vector2.ZERO).grow(far))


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


func _draw() -> void:
	for circle: Dictionary in circles:
		var at: Vector2 = view.world2d.in_window(middle(circle))
		var zoom: float = view.world2d._zoom().x
		var clean: String = circle["clean"]
		var words: Array = Hand.SHARES.keys()
		var body: float = circle["rings"][1] * zoom
		var whole: float = circle["rings"][2] * zoom
		if whole - body > 1.0:
			draw_arc(at, (whole + body) / 2.0, 0.0, TAU, 64, Color(COLORS["poor"], 0.45 if clean == "poor" else 0.25), whole - body)
		for i: int in [2, 1, 0]:
			var now: bool = clean == words[i]
			var ring: float = circle["rings"][i] * zoom
			draw_arc(at, ring, 0.0, TAU, 64, Color(Token.INK, 0.8), 5.0 if now else 3.0, true)
			draw_arc(at, ring, 0.0, TAU, 64, Color(COLORS[words[i]], 1.0 if now else 0.7), 3.0 if now else 1.5, true)
		var mark: Vector2 = at + circle["off"] * zoom
		if clean == "": # a cross for a blow that goes past, a full mark for one that lands
			for part: Array in [[5.0, Token.INK], [2.0, AWAY]]:
				for way: Vector2 in [Vector2(5, 5), Vector2(5, -5)]:
					draw_line(mark - way, mark + way, part[1], part[0], true)
		else:
			for part: Array in [[7.0, Token.INK], [5.0, COLORS[clean]]]:
				var size: float = part[0]
				draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -size), mark + Vector2(size, 0), mark + Vector2(0, size), mark + Vector2(-size, 0)]), part[1])
