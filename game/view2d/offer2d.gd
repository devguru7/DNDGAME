extends Node2D
## What the keys would do with whoever is under the pointer at arm's length, over his name: view/at_hand.gd. Always plain to read,
## though the name under it may be faint.

const World := preload("res://view2d/world2d.gd")

const COLOR := Color(1.0, 0.92, 0.55)
const SIZE := 14
const OUTLINE := 5
const LINE := 1.2
const GAP := 4.0

var view: Node
var rows := PackedStringArray()


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the names have found their place
	z_index = 1


func _process(_delta: float) -> void:
	position = view.world2d.words.position
	var id: int = view.at_hand.whom()
	var now: PackedStringArray = view.at_hand.words() if id != 0 else PackedStringArray()
	visible = not now.is_empty() and view.figures.has(id)
	if not visible:
		rows = PackedStringArray()
		return
	var figure: Node3D = view.figures[id]
	var over: Rect2 = figure.plate.box()
	position += Vector2(over.get_center().x, over.position.y - GAP)
	if now != rows:
		rows = now
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for i in rows.size():
		var wide := font.get_string_size(rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
		var at := Vector2(-wide / 2, -SIZE * LINE * (rows.size() - 1 - i))
		draw_string_outline(font, at, rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, OUTLINE, Color(0, 0, 0, 0.85))
		draw_string(font, at, rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, COLOR)
