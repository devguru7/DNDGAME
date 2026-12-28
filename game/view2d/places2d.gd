extends Node2D
## Where a spell or an ability would act, on the floor of the flat picture: the same shapes view/marker.gd puts into the 3D world, as game_view._place has
## reckoned them, the way to the place, and a yellow circle around every friend who stands in it. Nothing is reckoned here.

const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const FRIEND := Color("ffe23c")
const FILL := 0.2 # how much of the colour lies over the floor

var view: Node
var friends: Array[int] = [] # who of the player's own stands in it


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the bodies and the camera
	view.world2d.ground.add_child(self)
	view.world2d.ground.move_child(view.world2d.bodies, -1)


func _process(_delta: float) -> void:
	friends.clear()
	if not view._marker.marks.is_empty():
		for id: int in view._shown.get("ids", []):
			if view.figures.has(id) and not view._is_foe(view.figures[id]) and not (view._shown.get("friends", PackedStringArray()) as PackedStringArray).is_empty():
				friends.append(id)
	queue_redraw()


static func pixel(at: Vector3) -> Vector2:
	return World.spot(at) + Token.MIDDLE


## The outline of one shape of the marker in pixels of the picture.
static func outline(mark: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var at := pixel(mark["at"])
	if mark["shape"] == "ring":
		for i in 48:
			out.append(at + Vector2.from_angle(TAU * i / 48) * mark["radius"] * World.METRE)
		return out
	var along: Vector2 = Vector2(mark["dir"].x, mark["dir"].z) * World.METRE * mark["length"]
	var aside: Vector2 = along.orthogonal().normalized() * World.METRE * mark["width"] / 2.0
	if mark["shape"] == "cone":
		return PackedVector2Array([at, at + along + aside, at + along - aside])
	return PackedVector2Array([at + aside, at + along + aside, at + along - aside, at - aside])


func _draw() -> void:
	for mark: Dictionary in view._marker.marks:
		var line := outline(mark)
		if line.size() < 3 or mark.get("length", 1.0) < 0.1:
			continue
		if mark["filled"]:
			draw_colored_polygon(line, Color(mark["color"], FILL))
		line.append(line[0])
		draw_polyline(line, mark["color"], 1.0)
	for id in friends:
		draw_arc(view.figures[id].token.feet(), 9.0, 0.0, TAU, 32, FRIEND, 2.0)
