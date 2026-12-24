extends Control
## Around whom a shot is for, of the left button or of the key held down, in the new way of fighting: how far from the middle of
## the body it is still perfect, clean and forgiven, and the mark where it will pass or end. The mark
## moves away from the crosshair as the arrow falls and the hands tremble; its colour is what the server will answer.

const Hand := preload("res://core/hand.gd")
const HandZone := preload("res://view/hand_zone.gd")

const NOWHERE := Color(0.75, 0.8, 0.85) # the mark of a miss
const DARK := Color(0, 0, 0, 0.6)

## [how clean, points of its border], the widest first; empty when nobody is near the path.
var bands: Array = []
var mark := Vector2.ZERO
var clean := ""


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## view: the window of the game; on: whether there is a crosshair at all.
func follow(view: Node, on: bool) -> void:
	var shot: Dictionary = view.shot_now()
	var camera: Camera3D = view._camera
	bands = []
	visible = on and not shot.is_empty() and not shot["far"] and not camera.is_position_behind(shot["to"])
	if visible:
		clean = shot["clean"]
		mark = camera.unproject_position(shot["at"] if shot["by"] != null else shot["to"])
		if shot.has("zone") and not camera.is_position_behind(shot["body"]["low"]):
			for i: int in [2, 1, 0]:
				if i == 1 or shot["zone"][i] != shot["zone"][1]: # with nothing forgiven the body is the end
					bands.append([Hand.SHARES.keys()[i], _border(camera, shot["body"], shot["zone"][i])])
	queue_redraw()


## Everything this far from the middle line of the body, as the camera sees it.
static func _border(camera: Camera3D, body: Dictionary, wide: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 25:
		var turn := PI * i / 12.0
		var end: Vector3 = body["high"] if i <= 12 else body["low"]
		out.append(camera.unproject_position(end + camera.global_basis.x * cos(turn) * wide + camera.global_basis.y * sin(turn) * wide))
	out.append(out[0])
	return out


func _draw() -> void:
	for band: Array in bands:
		draw_polyline(band[1], DARK, 3.5)
		draw_polyline(band[1], HandZone.COLORS[band[0]], 1.5, true)
	draw_circle(mark, 6.5, Color.BLACK)
	draw_circle(mark, 5.0, HandZone.COLORS.get(clean, NOWHERE))
	if clean == "":
		draw_line(mark - Vector2(3, 3), mark + Vector2(3, 3), Color.BLACK, 1.5)
		draw_line(mark - Vector2(3, -3), mark + Vector2(3, -3), Color.BLACK, 1.5)
