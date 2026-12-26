extends Node2D
## The arrows at the edge of the flat picture: a shot flies further than the window shows. Each stands on the straight way from the hero to
## a foe he sees there, says how far it is, and may be pointed at instead of the foe (pointer2d.gd). It lies over the picture, in the
## units of the window, under the interface.

const Arms := preload("res://core/arms.gd")
const Token := preload("res://view2d/token2d.gd")

const ROOM := {"left": 28.0, "top": 70.0, "right": 28.0, "bottom": 110.0} # of the window left to the interface
const SIZE := 13.0 # from the middle of an arrow to its point
const GRIP := 16.0 # how near the pointer is on it
const LETTERS := 14

var view: Node
## Foe -> [where its arrow is in the window, which way it points, metres].
var marks: Dictionary = {}


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the camera


func _process(_delta: float) -> void:
	marks = _seek()
	queue_redraw()


## The foe whose arrow is there, or 0.
func under(at: Vector2) -> int:
	var best := 0
	for id: int in marks:
		if marks[id][0].distance_to(at) <= GRIP and (best == 0 or marks[id][0].distance_to(at) < marks[best][0].distance_to(at)):
			best = id
	return best


func _seek() -> Dictionary:
	var out := {}
	var me: Node3D = view.figures.get(view._my_id())
	if view.master or me == null or me.data.is_empty() or me.data["hp"] <= 0:
		return out
	var window := get_viewport_rect()
	var from: Vector2 = view.to_screen(me.position)
	var inside := window.grow_individual(-ROOM["left"], -ROOM["top"], -ROOM["right"], -ROOM["bottom"])
	for id: int in view._aiming.foes(me):
		var foe: Node3D = view.figures[id]
		var to: Vector2 = view.to_screen(foe.position)
		var away := me.position.distance_to(foe.position)
		if window.has_point(to) or not foe.visible or away > float(Arms.ALL["shortbow"]["far"]) or not inside.has_point(from) or not view.pointer.sees(foe).is_finite():
			continue
		out[id] = [_edge(inside, from, to), (to - from).normalized(), away]
	return out


## Where the way from inside this room to outside leaves it.
static func _edge(room: Rect2, from: Vector2, to: Vector2) -> Vector2:
	var way := to - from
	var share := 1.0
	for axis: int in 2:
		if way[axis] != 0.0:
			share = minf(share, ((room.end if way[axis] > 0.0 else room.position)[axis] - from[axis]) / way[axis])
	return from + way * share


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for id: int in marks:
		var at: Vector2 = marks[id][0]
		var way: Vector2 = marks[id][1]
		for part: Array in [[3.0, Token.INK], [0.0, Token.FOE]]:
			var size: float = SIZE + part[0]
			draw_colored_polygon(PackedVector2Array([at + way * size, at - way * size * 0.6 + way.orthogonal() * size * 0.75, at - way * size * 0.6 - way.orthogonal() * size * 0.75]), part[1])
		var text := "%d м" % roundi(marks[id][2])
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x
		var start := (at - way * (SIZE + 18.0) + Vector2(-wide / 2, LETTERS * 0.35)).round()
		draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, 5, Color.BLACK)
		draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, Token.PALE)
