extends Control
## The battle screen of a hero in the flat picture: three plates along the bottom of the window, the middle of it free for those who fight.
## It takes the place of the lines of words under the crosshair (Hud._self, _health, _abilities, the plates of the turn and of the ways); a
## window without the pictures, the picture in 3D, the old way of fighting and the master have those lines as ever.

const HeroPlate := preload("res://view/hero_plate.gd")
const DeedBar := preload("res://view/deed_bar.gd")
const SidePlate := preload("res://view/side_plate.gd")
const Frames := preload("res://view/frames.gd")

const EDGE := 12.0
const GAP := 10.0
const PAD := Vector2(22, 15) # between its edge and them
const TIP := 340.0 # how wide the words over a button may be

var hero := HeroPlate.new()
var deeds := DeedBar.new()
var side := SidePlate.new()
var tip := Control.new()
var _said: Array = [] # [name, about] of what is under the mouse
var _at := Vector2.ZERO # the middle of the top of it


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	for one: Control in [hero, deeds, side, tip]:
		add_child(one)
	tip.mouse_filter = MOUSE_FILTER_IGNORE
	tip.texture_filter = TEXTURE_FILTER_NEAREST
	tip.draw.connect(_tell)


## on: the hero stands in the world and nothing else has taken the screen. whole: every line about him, held: the name of the spell he keeps.
func follow(view: Node, state: Dictionary, tick: float, on: bool, whole := "", held := "", few := false) -> void:
	visible = on and Frames.on()
	if not visible:
		return
	var window := get_viewport_rect().size
	hero.follow(state, tick, held, whole, view._controls.let_spell_go)
	side.follow(view, state, view.client.snap["table"])
	hero.position = Vector2(EDGE, window.y - EDGE - hero.size.y)
	side.position = Vector2(window.x - EDGE - side.size.x, window.y - EDGE - side.size.y)
	var between := side.position.x - hero.size.x - EDGE - GAP * 2
	deeds.room = between
	deeds.follow(view, state, tick, few)
	if deeds.lines > 2 or deeds.size.x > between:
		deeds.room = window.x - EDGE * 2
		deeds.lay()
	var low := window.y - EDGE
	if deeds.size.x > between: # a narrow window: the two at the sides stand over it
		for one: Control in [hero, side]:
			one.position.y -= deeds.size.y + GAP
		deeds.position = Vector2((window.x - deeds.size.x) / 2, low - deeds.size.y).round()
	else:
		deeds.position = Vector2(clampf((window.x - deeds.size.x) / 2, hero.size.x + EDGE + GAP, side.position.x - GAP - deeds.size.x), low - deeds.size.y).round()
	var at: Vector2 = view.pointer.at if view.pointer != null else Vector2.INF
	_said = []
	for plate: Control in [hero, deeds, side]:
		plate.hover(at)
		if plate.over != -1:
			var spot: Dictionary = plate.spots[plate.over]
			_said = [spot["name"], spot["about"]]
			_at = Vector2(plate.position.x + (spot["at"] as Rect2).get_center().x, plate.position.y - 4) # over the whole plate: nothing on it is covered
	tip.queue_redraw()


## The left button over something that can be pressed: it is not for the world.
func take(event: InputEvent, view: Node) -> bool:
	if not visible or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not view._has_mouse():
		return false
	if not event.pressed:
		for plate: Control in [hero, deeds, side]:
			plate.down = -1
		return false
	for plate: Control in [hero, deeds, side]:
		if plate.press(event.position):
			view._controls.by_click = view._controls.held != 0 # no key is down: the place is agreed to with the left button
			return true
	return false


## The lowest a window may come that is not to lie on any of the plates.
func low() -> float:
	var out := get_viewport_rect().size.y
	if visible:
		for plate: Control in [hero, deeds, side]:
			out = minf(out, plate.position.y)
	return out


## Whether the mouse is over something of theirs.
func over() -> bool:
	return visible and [hero, deeds, side].any(func(plate: Control) -> bool: return plate.over != -1)


func _tell() -> void:
	if _said.is_empty():
		return
	var font := get_theme_default_font()
	var window := get_viewport_rect().size
	var about: String = _said[1]
	var wide := font.get_string_size(_said[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	for line: String in about.split("\n"):
		wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	wide = minf(wide, TIP) + 2.0
	var tall := 0.0 if about == "" else font.get_multiline_string_size(about, HORIZONTAL_ALIGNMENT_LEFT, wide, 14).y + 4
	var head := font.get_multiline_string_size(_said[0], HORIZONTAL_ALIGNMENT_LEFT, wide, 16).y
	var box := Vector2(maxf(wide + PAD.x * 2, 64), maxf(head + tall + PAD.y * 2, 48))
	var at := Vector2(clampf(_at.x - box.x / 2, 4, window.x - box.x - 4), maxf(4, _at.y - box.y)).round()
	tip.draw_style_box(Frames.box("tooltip"), Rect2(at, box))
	tip.draw_multiline_string(font, at + PAD + Vector2(0, font.get_ascent(16)), _said[0], HORIZONTAL_ALIGNMENT_LEFT, wide, 16, -1, Frames.GOLD)
	if about != "":
		tip.draw_multiline_string(font, at + PAD + Vector2(0, 3 + head + font.get_ascent(14)), about, HORIZONTAL_ALIGNMENT_LEFT, wide, 14, -1, Frames.TEXT)
