extends Node2D
## The name, the hit points and the trouble of a body, over its token (token2d.gd). The letters are as fine as those of the interface,
## for they are drawn in the window and not in the picture; the words are of view/body.gd, the same as over a carved figure.

const Body := preload("res://view/body.gd")
const World := preload("res://view2d/world2d.gd")
const Token := preload("res://view2d/token2d.gd")
const SenseMark := preload("res://view/sense_mark.gd")
const WillMarks := preload("res://view/will_marks.gd")
const HandRules := preload("res://core/hand.gd")

const SIZE := 14
const PET_SIZE := 12 # the names of friends and foes come first
const OUTLINE := 5
const LINE := 1.15 # a line against the size of its letters
const DOT := 4.0 # of the will of a boss
const APART := 14.0

var body: Node3D # actor2d.gd
var rows: Array = [] # [text, color] from the lowest up

var _token: Token
var _world: World
var _will := -1


func _init(owner_body: Node3D, token: Token, world: World) -> void:
	body = owner_body
	_token = token
	_world = world
	process_priority = 2 # after the token has found its place
	visible = false


func _process(_delta: float) -> void:
	visible = _token.visible
	if not visible:
		return
	modulate.a = 1.0 # rings2d.gd may make it faint again
	position = _world.in_window(_token.position - Vector2(0, _token.top)).round()
	var now: Array = []
	var lines: PackedStringArray = body.title().split("\n", false)
	for i in range(lines.size() - 1, -1, -1):
		now.append([lines[i], body.title_color()])
	var senses: String = body.senses()
	if senses != "":
		now.append([SenseMark.WORDS[senses], SenseMark.COLORS[senses]])
	if now != rows or body.will != _will:
		rows = now
		_will = body.will
		queue_redraw()


## Where the letters are, in the units of the node this one is in.
func box() -> Rect2:
	var wide := 0.0
	for row: Array in rows:
		wide = maxf(wide, ThemeDB.fallback_font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, _letters()).x)
	var tall := _letters() * LINE * rows.size()
	return Rect2(position - Vector2(wide / 2, tall), Vector2(wide, tall))


func _letters() -> int:
	return PET_SIZE if Body.Pets.is_pet(body.kind) and body.kind != "hound" else SIZE


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var size := _letters()
	var up := -font.get_descent(size)
	if _will >= 0:
		for i in HandRules.BOSS_WILL:
			var at := Vector2((i - (HandRules.BOSS_WILL - 1) / 2.0) * APART, -DOT - 1)
			draw_circle(at, DOT + 1.5, Color.BLACK, true, -1.0, true)
			draw_circle(at, DOT, WillMarks.LIT if i < _will else WillMarks.SPENT, true, -1.0, true)
		up -= DOT * 2 + 3
	for row: Array in rows:
		var at := Vector2(-font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2, up).round()
		draw_string_outline(font, at, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE, Color.BLACK)
		draw_string(font, at, row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, row[1])
		up -= size * LINE
