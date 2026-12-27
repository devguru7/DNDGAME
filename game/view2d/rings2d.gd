extends Node2D
## The circles around whoever a blow (blow2d.gd) or a shot (shot2d.gd) of the player is for, as core/hand.gd has them: perfect, clean, and the
## blue band beyond the body, which the bonus to hit forgives. The mark is where the blow or the shot passes. They lie over the picture in
## the units of the window, too fine for its pixels; what else there is to see of either is drawn on the floor of the picture itself.

const Hand := preload("res://core/hand.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

## The colours of the three borders. What is forgiven is not red as in the 3D window: the frame of a foe is.
const COLORS := {"poor": Color("7ec8ff"), "clean": Color("ffffff"), "perfect": Color("ffb826")}
const BEHIND := 0.25 # how much is seen of the name of somebody else that lies over the foe it is for
const SIDES := 64 # corners of a circle
const AWAY := Color(0.75, 0.8, 0.85) # of what goes past

var view: Node
## The circles: {"id": the foe or 0, "at": the place of the world of a thing, "edges": of perfect, clean and poor, the line around the middle in pixels of
## the picture; "rings": how far it goes aside; "tall": and up, for around a picture they are as tall as it is; "off": from the middle to
## where the line passes, "clean": "" for past it}.
var circles: Array[Dictionary] = []

var _floor := Node2D.new()


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the bodies and the camera
	_floor.draw.connect(_draw_floor)
	view.world2d.ground.add_child(_floor)
	view.world2d.ground.move_child(view.world2d.bodies, -1)


## The middle of a circle on the ground of the picture.
func middle(circle: Dictionary) -> Vector2:
	return view.figures[circle["id"]].token.middle() if circle["id"] != 0 else World.whole(World.spot(circle["at"])) + Token.MIDDLE - Vector2(0, Token.chest())


## A circle around this foe, 0 for a thing that stands there. borders: metres from the middle of the body; past: metres and the way from it to where the
## line passes.
func _add_circle(id: int, at: Vector3, borders: Array, past: Vector2, clean: String) -> void:
	var token: Node2D = view.figures[id].token if id != 0 else null
	var drawn := func(metres: float, way: Vector2) -> Vector2: return token.drawn(metres, way) if token != null else way * metres * World.METRE
	var edges: Array[PackedVector2Array] = []
	for border: float in borders:
		var edge := PackedVector2Array()
		for i in SIDES + 1:
			edge.append(drawn.call(border, Vector2.from_angle(TAU * i / SIDES)))
		edges.append(edge)
	circles.append({"id": id, "at": at, "edges": edges, "rings": edges.map(func(edge: PackedVector2Array) -> float: return edge[0].x), "tall": edges.map(func(edge: PackedVector2Array) -> float: return edge[SIDES / 4].y),
		"off": drawn.call(past.length(), past.normalized()), "clean": clean})


func _process(_delta: float) -> void:
	position = view.world2d.words.position # it goes with the names, and is over them
	var me: Node3D = view.figures.get(view._my_id())
	if me != null:
		_floor.position = World.whole(World.spot(me.position)) + Token.MIDDLE
	circles = circles.filter(func(circle: Dictionary) -> bool: return circle["id"] == 0 or view.figures.has(circle["id"]))
	for id: int in view.figures:
		var plate: Node2D = view.figures[id].plate
		if circles.any(func(circle: Dictionary) -> bool: return circle["id"] != id and _covered(circle, plate)):
			plate.modulate.a = BEHIND # until its next frame
	_floor.queue_redraw()
	queue_redraw()


func _covered(circle: Dictionary, plate: Node2D) -> bool:
	var far: Vector2 = Vector2(circle["rings"][2], circle["tall"][2]) * view.world2d._zoom()
	return plate.visible and plate.box().intersects(Rect2(view.world2d.in_window(middle(circle)) - far, far * 2.0))


## What is drawn on the floor around the hero.
func _draw_floor() -> void:
	pass


func _draw() -> void:
	for circle: Dictionary in circles:
		var at: Vector2 = view.world2d.in_window(middle(circle))
		var zoom: float = view.world2d._zoom().x
		var clean: String = circle["clean"]
		var words: Array = Hand.SHARES.keys()
		var edges: Array = circle["edges"].map(func(edge: PackedVector2Array) -> PackedVector2Array: return Transform2D(0.0, Vector2.ONE * zoom, 0.0, at) * edge)
		for i in SIDES: # what is forgiven past the body
			if edges[2][i].distance_to(edges[1][i]) + edges[2][i + 1].distance_to(edges[1][i + 1]) > 1.0:
				draw_primitive(PackedVector2Array([edges[1][i], edges[2][i], edges[2][i + 1], edges[1][i + 1]]), PackedColorArray([Color(COLORS["poor"], 0.45 if clean == "poor" else 0.25)]), PackedVector2Array())
		for i: int in [2, 1, 0]:
			var now: bool = clean == words[i]
			draw_polyline(edges[i], Color(Token.INK, 0.8), 5.0 if now else 3.0, true)
			draw_polyline(edges[i], Color(COLORS[words[i]], 1.0 if now else 0.7), 3.0 if now else 1.5, true)
		var mark: Vector2 = at + circle["off"] * zoom
		if clean == "": # a cross for a blow that goes past, a full mark for one that lands
			for part: Array in [[5.0, Token.INK], [2.0, AWAY]]:
				for way: Vector2 in [Vector2(5, 5), Vector2(5, -5)]:
					draw_line(mark - way, mark + way, part[1], part[0], true)
		else:
			for part: Array in [[7.0, Token.INK], [5.0, COLORS[clean]]]:
				var size: float = part[0]
				draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -size), mark + Vector2(size, 0), mark + Vector2(0, size), mark + Vector2(-size, 0)]), part[1])
