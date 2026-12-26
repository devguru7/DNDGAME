extends Node2D
## The marks the players and the master leave for one another in the flat picture: a ring on the floor with the name of whoever has
## left it; past the edge of the window an arrow there, with the name and how far it is. It lies over the picture, in the units of the
## window, under the interface, like the arrows of far2d.gd.

const Far := preload("res://view2d/far2d.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const LASTS := 5.0 # seconds
const SHRINKS := 0.5 # of them the ring closes on its place, to catch the eye
const RADIUS := 0.6 # metres
const COLOR := Color(1.0, 0.85, 0.3)
const DEEPER := 70.0 # so much further from the edge than the arrows of foes: a foe one has marked has one of those too
const PANEL := 300.0 # of the window, on the right: the panel of the master

var view: Node
## {"who": the name, "at": the place of the world, "left": seconds}, the newest last.
var marks: Array[Dictionary] = []


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the camera


func add(who: String, at: Vector3) -> void:
	marks.append({"who": who, "at": at, "left": LASTS})


func _process(delta: float) -> void:
	for mark in marks:
		mark["left"] -= delta
	marks = marks.filter(func(mark: Dictionary) -> bool: return mark["left"] > 0.0)
	queue_redraw()


## How a mark is shown now: {"at": where in the window, "text", "way": where the arrow points, ZERO for a ring}.
func shown(mark: Dictionary) -> Dictionary:
	var seen := get_viewport_rect()
	if view.master:
		seen.size.x -= PANEL
	var to: Vector2 = view.to_screen(mark["at"])
	if seen.has_point(to):
		return {"at": to, "text": mark["who"], "way": Vector2.ZERO}
	var here: Vector3 = view.figures[view._my_id()].position if view.figures.has(view._my_id()) else view._gm_focus
	var inside := Far.room(seen).grow(-DEEPER)
	var from: Vector2 = view.to_screen(here)
	if not inside.has_point(from):
		from = inside.get_center()
	return {"at": Far.edge(inside, from, to), "text": "%s · %d м" % [mark["who"], roundi(Vector2(mark["at"].x - here.x, mark["at"].z - here.z).length())], "way": (to - from).normalized()}


func _draw() -> void:
	var metre: float = World.METRE * view.world2d._zoom().x
	for mark in marks:
		var here := shown(mark)
		var at: Vector2 = here["at"]
		if here["way"] != Vector2.ZERO:
			Far.arrow(self, at, here["way"], COLOR, here["text"])
			continue
		var wide := metre * RADIUS * (1.0 + 2.0 * maxf(0.0, (mark["left"] - LASTS + SHRINKS) / SHRINKS))
		for part: Array in [[7.0, Token.INK], [3.0, COLOR]]:
			draw_arc(at, wide, 0.0, TAU, 40, part[1], part[0])
			draw_circle(at, part[0], part[1])
		Far.words(self, at - Vector2(0, metre * RADIUS + 14.0), here["text"], COLOR)
