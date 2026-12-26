extends Node2D
## The arrows at the edge of the flat picture: a shot flies further than the window shows. Each stands on the straight way from the hero to
## a foe he sees there, says how far it is, and may be pointed at instead of the foe (pointer2d.gd). It lies over the picture, in the
## units of the window, under the interface.

const Arms := preload("res://core/arms.gd")
const Rings := preload("res://view2d/rings2d.gd")
const Token := preload("res://view2d/token2d.gd")

const ROOM := {"left": 28.0, "top": 70.0, "right": 28.0, "bottom": 110.0} # of the window left to the interface
const SIZE := 13.0 # from the middle of an arrow to its point
const GRIP := 16.0 # how near the pointer is on it
const LETTERS := 14
const HEAP := Color("f0c850") # arrows to be picked up

var view: Node
## Foe -> [where its arrow is in the window, which way it points, metres].
var marks: Dictionary = {}
## The same of those the hero does not see, or who are too far for a shot, while what they do is a danger to him, and then what
## Dangers.called says of it: nobody to point at.
var threats: Dictionary = {}


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the camera


func _process(_delta: float) -> void:
	marks = _seek()
	threats = _threaten()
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
	var inside := room(window)
	for id: int in view._aiming.foes(me):
		var foe: Node3D = view.figures[id]
		var to: Vector2 = view.to_screen(foe.position)
		var away := me.position.distance_to(foe.position)
		if window.has_point(to) or not foe.visible or away > float(Arms.ALL["shortbow"]["far"]) or not inside.has_point(from) or not view.pointer.sees(foe).is_finite():
			continue
		out[id] = [edge(inside, from, to), (to - from).normalized(), away]
	return out


func _threaten() -> Dictionary:
	var out := {}
	var me: Node3D = view.figures.get(view._my_id())
	for id: int in view.dangers.called: # none when there is no hero
		var foe: Node3D = view.figures.get(id)
		if foe == null or marks.has(id) or get_viewport_rect().has_point(view.to_screen(foe.position)) or not room(get_viewport_rect()).has_point(view.to_screen(me.position)):
			continue
		var from: Vector2 = view.to_screen(me.position)
		var to: Vector2 = view.to_screen(foe.position)
		out[id] = [edge(room(get_viewport_rect()), from, to), (to - from).normalized(), me.position.distance_to(foe.position), view.dangers.called[id]]
	return out


## What of this part of the window the interface leaves.
static func room(part: Rect2) -> Rect2:
	return part.grow_individual(-ROOM["left"], -ROOM["top"], -ROOM["right"], -ROOM["bottom"])


## Where the way from inside this room to outside leaves it.
static func edge(within: Rect2, from: Vector2, to: Vector2) -> Vector2:
	var way := to - from
	var share := 1.0
	for axis: int in 2:
		if way[axis] != 0.0:
			share = minf(share, ((within.end if way[axis] > 0.0 else within.position)[axis] - from[axis]) / way[axis])
	return from + way * share


func _draw() -> void:
	_draw_called()
	var clean: String = view.aimed.path.get("clean", "")
	for id: int in marks:
		if clean != "" and view.shot_now().get("by") is int and view.shot_now()["by"] == id: # his circles are past the edge too
			draw_arc(marks[id][0], GRIP + 3.0, 0.0, TAU, 40, Token.INK, 5.0, true)
			draw_arc(marks[id][0], GRIP + 3.0, 0.0, TAU, 40, Rings.COLORS[clean], 3.0, true)
		var danger: Array = view.dangers.called.get(id, [])
		arrow(self, marks[id][0], marks[id][1], Token.FOE if danger.is_empty() else danger[1], ("" if danger.is_empty() else danger[0] + " · ") + "%d м" % roundi(marks[id][2]))
	for one: Array in threats.values():
		arrow(self, one[0], one[1], one[3][1], "%s · %d м" % [one[3][0], roundi(one[2])])


## The nearest arrows to pick up, while the quiver is nearly empty.
func _draw_called() -> void:
	var heap: Dictionary = view._gear.called
	var me: Node3D = view.figures.get(view._my_id())
	if heap.is_empty() or me == null:
		return
	var window := get_viewport_rect()
	var to: Vector2 = view.to_screen(heap["at"])
	var text := "%s · %d м" % [view._gear._named(heap), ceili(me.position.distance_to(heap["at"]))]
	if window.has_point(to):
		words(self, to + Vector2(0, 28), text, HEAP)
	elif room(window).has_point(view.to_screen(me.position)):
		var from: Vector2 = view.to_screen(me.position)
		arrow(self, edge(room(window), from, to), (to - from).normalized(), HEAP, text)


## An arrow there that points this way, and the words behind it.
static func arrow(on: Node2D, at: Vector2, way: Vector2, color: Color, text: String) -> void:
	for part: Array in [[3.0, Token.INK], [0.0, color]]:
		var size: float = SIZE + part[0]
		on.draw_colored_polygon(PackedVector2Array([at + way * size, at - way * size * 0.6 + way.orthogonal() * size * 0.75, at - way * size * 0.6 - way.orthogonal() * size * 0.75]), part[1])
	var wide := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x
	words(on, at - way * (SIZE + 3.0 + absf(way.x) * wide / 2 + absf(way.y) * LETTERS / 2), text, Token.PALE)


## A line with its middle there.
static func words(on: Node2D, at: Vector2, text: String, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var start := (at + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x / 2, LETTERS * 0.35)).round()
	on.draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, 5, Color.BLACK)
	on.draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, color)
