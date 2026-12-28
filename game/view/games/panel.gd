extends Control
## The frame of every small game on the screen: the word of command first, then the game, its name and the time that is left. The engine's
## own panel, view/games/<engine>_panel.gd, draws inside of it and writes down what the player does; the marks are the server's.
## The agreement is docs/2d/GAMES.md.

const Deck := preload("res://core/games/deck.gd")

signal done(inputs: Array)
signal cancelled

const WORD := 400 # ms the word of command stands before the game
const AFTER := 260 # ms the panel stays after it, with the word how it went
const MOST := 64 # records the server reads
const PAD := 12.0
const Frames := preload("res://view/frames.gd")
const FRAMES := {"ring": "ring", "assign": "arrange", "balance": "balance", "sling": "hold"} # an engine -> its picture in ui/
const EDGE := 8 # how far the frame goes around the panel, so that what is in it has its old room
const DARK := Color(0.05, 0.06, 0.1, 0.82)
const RIM := Color(0.75, 0.66, 0.42)
const LIGHT := Color(1.0, 0.95, 0.8)
const TINTS := {"perfect": Color(1.0, 0.8, 0.25), "clean": Color(0.75, 0.95, 0.7), "poor": Color(0.85, 0.65, 0.5), "fumble": Color(0.7, 0.35, 0.35)}

var game: Dictionary = {}
var ctx: Dictionary = {} # "at": the middle on the screen, "name", "verb", "hint": what to press, "about": what it is for, over the frame, "late": ms his presses come later than he makes them
var inputs: Array = []
var ended := false
var said := "" # how it was missed, in words of the engine
var over := "" # the grade, once it is played; "" for a game called off
var clock := Callable() # a test holds the time itself
var _opened := 0
var _shut := 0
var _shake := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func open(challenge: Dictionary, more: Dictionary) -> void:
	game = challenge
	ctx = more
	_opened = _msec() + word()
	size = box() + Vector2(PAD, PAD) * 2 + Vector2(0, 40)
	var window := Vector2(get_viewport_rect().size.x, more.get("floor", get_viewport_rect().size.y)) # the plates of the hero stay free
	position = (Vector2(more.get("at", window / 2)) - size / 2).clamp(Vector2(4, 4), (window - size - Vector2(4, 4)).max(Vector2(4, 4))).round()
	queue_redraw()


## How long the word of command stands before this game, in ms.
func word() -> int:
	return WORD


## Milliseconds from the opening; before nought the word still stands.
func now() -> int:
	return _msec() - _opened


func _msec() -> int:
	return clock.call() if clock.is_valid() else Time.get_ticks_msec()


## The place the engine draws in, in pixels.
func box() -> Vector2:
	return Vector2(150, 150)


## The player has done something the engine counts.
func note(what: String, value: Variant) -> void:
	if inputs.size() < MOST:
		inputs.append([what, value, maxi(0, now() - int(ctx.get("late", 0)))])


## True: the event was for the game.
func feed(_event: InputEvent) -> bool:
	return false


func take() -> Array:
	return inputs


## It is played. grade: how the panel itself reckons it went; the server says it for good.
func finish(grade: String) -> void:
	if ended:
		return
	ended = true
	over = grade
	if grade != "":
		said = Deck.engine(game["engine"]).after(game, inputs)
	_shut = _msec() + (AFTER if grade != "" else 0)
	if grade == "":
		cancelled.emit()
	else:
		if grade == "fumble":
			_shake = 1.0
		done.emit(inputs)


## Nothing more to see of it.
func gone() -> bool:
	return ended and _msec() >= _shut


func _process(_delta: float) -> void:
	if not game.is_empty():
		follow()
		queue_redraw()


## Every frame: the engine ends its game here.
func follow() -> void:
	pass


func _draw() -> void:
	if game.is_empty():
		return
	var shift := Vector2(sin(_msec() * 0.09) * 4.0 * _shake, 0)
	draw_set_transform(shift.round())
	var frame := Frames.box("ui/" + str(FRAMES.get(game["engine"], "")))
	if frame != null:
		draw_style_box(frame, Rect2(Vector2.ZERO, size).grow(EDGE))
		if over != "":
			draw_rect(Rect2(Vector2.ZERO, size).grow(-1), TINTS[over], false, 2.0)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), DARK)
		draw_rect(Rect2(Vector2.ZERO, size), TINTS.get(over, RIM), false, 2.0)
	var font := get_theme_default_font()
	draw_string(font, Vector2(PAD, 18), str(ctx.get("name", "")) if said == "" else said, HORIZONTAL_ALIGNMENT_CENTER, size.x - PAD * 2, 13, RIM)
	if str(ctx.get("about", "")) != "":
		var wide := font.get_string_size(ctx["about"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + PAD * 2
		var above := -26.0 if frame == null else -26.0 - EDGE
		draw_rect(Rect2((size.x - wide) / 2, above, wide, 22), DARK)
		draw_string(font, Vector2((size.x - wide) / 2 + PAD, above + 16), ctx["about"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, LIGHT)
	var place := Rect2(Vector2(PAD, 24), Vector2(size.x - PAD * 2, box().y))
	if now() < 0:
		draw_string(font, place.get_center() + Vector2(-place.size.x / 2, 12), str(ctx.get("verb", "")), HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 32, LIGHT)
	else:
		paint(place)
	var under := size.y - 14.0
	if over != "":
		draw_string(font, Vector2(PAD, under + 4), str(ctx.get("words", {}).get(over, "")), HORIZONTAL_ALIGNMENT_CENTER, size.x - PAD * 2, 18, TINTS.get(over, LIGHT))
	else:
		draw_string(font, Vector2(PAD, under), str(ctx.get("hint", "")), HORIZONTAL_ALIGNMENT_CENTER, size.x - PAD * 2, 12, Color(LIGHT, 0.75))
		var part := clampf(1.0 - float(now()) / maxf(1.0, game["ms"]), 0.0, 1.0)
		draw_rect(Rect2(PAD, size.y - 7, (size.x - PAD * 2) * part, 3), RIM)


## The engine's own picture.
func paint(_place: Rect2) -> void:
	pass
