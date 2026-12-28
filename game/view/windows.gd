extends RefCounted
## The clothes of every window of the game: one theme made of the frames of view/frames.gd for buttons, fields, lists, sliders and tabs.
## Whoever builds a window calls dress(); without the pictures it says no, and the window wears what it wore before.

const Frames := preload("res://view/frames.gd")

const NIGHT := Color("14121c") # what a field is filled with
const EDGE := Color("5a6070")
const LEATHER := Color("85603a")
const SAND := Color("d9ae72") # a field on paper

static var _themes: Dictionary = {} # dark or on paper -> Theme


## panel: whose windows' words, buttons and all that is in it are to look alike. frame: a picture of a panel; "panel_paper" writes with ink.
static func dress(window: Control, frame := "panel", pad := 20) -> bool:
	if not Frames.on():
		return false
	window.theme = theme(frame == "panel_paper")
	if window is PanelContainer:
		window.add_theme_stylebox_override("panel", Frames.box(frame, pad))
	return true


## The one button of a window that matters most, in the full frame.
static func main(button: Button) -> void:
	if not Frames.on():
		return
	for state: Array in [["normal", "normal"], ["hover", "hover"], ["pressed", "pressed"], ["disabled", "disabled"]]:
		button.add_theme_stylebox_override(state[0], _sides(Frames.box("button_" + state[1], 12), 24, 10))
	button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 48.0)


## A picture of the interface that never stretches, for a corner of a row.
static func mark(name: String) -> TextureRect:
	var out := TextureRect.new()
	out.texture = Frames.big(name)
	out.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	out.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## The picture of a thing by its kind; what has none lies in a bag.
static func thing(kind: String) -> String:
	return "items/" + kind if Frames.big("items/" + kind) != null else "interface/icons/bag"


## The frame of a line one can press: chosen or not, under the pointer or not.
static func row(button: Button, chosen: bool, paper := false) -> void:
	var ink := Frames.INK if paper else Frames.TEXT
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var fill := Color(LEATHER, 0.55 if chosen else 0.25 if state == "hover" else 0.0)
		button.add_theme_stylebox_override(state, _flat(fill, Frames.GOLD if chosen and not paper else ink if chosen else Color.TRANSPARENT, 6, 3))
	for name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(name, ink)


## A button that stays chosen: brighter, under a golden line.
static func chip(button: Button, on: bool) -> void:
	for state: String in ["normal", "hover"]:
		if on:
			button.add_theme_stylebox_override(state, _flat(Color(LEATHER, 0.7), Frames.GOLD, 10, 5))
		else:
			button.remove_theme_stylebox_override(state)
	button.add_theme_color_override("font_color", Frames.GOLD if on else Frames.TEXT)


static func theme(paper := false) -> Theme:
	if not _themes.has(paper):
		_themes[paper] = _make(paper)
	return _themes[paper]


static func _make(paper: bool) -> Theme:
	var out := Theme.new()
	var ink := Frames.INK if paper else Frames.TEXT
	var pale := Color(ink, 0.6) if paper else Frames.DIM
	out.set_color("font_color", "Label", ink)
	out.set_stylebox("panel", "PanelContainer", Frames.box("panel_paper" if paper else "panel", 20))
	out.set_stylebox("panel", "TooltipPanel", Frames.box("tooltip", 14))
	out.set_color("font_color", "TooltipLabel", Frames.TEXT)
	var plain: Array = [_flat(SAND, Frames.INK), _flat(SAND.lightened(0.25), Frames.INK), _flat(LEATHER, Frames.INK), _flat(Color(SAND, 0.4), Color(Frames.INK, 0.4))] if paper \
		else [_key(1.0), _key(1.6), _key(0.6), _key(0.7)]
	for kind: String in ["Button", "OptionButton", "MenuButton"]:
		for i in 4:
			out.set_stylebox(["normal", "hover", "pressed", "disabled"][i], kind, plain[i])
		out.set_stylebox("hover_pressed", kind, plain[2])
		out.set_stylebox("focus", kind, _ring(Frames.INK if paper else Frames.GOLD))
	for kind: String in ["Button", "OptionButton", "MenuButton", "CheckButton", "CheckBox"]:
		for name: String in ["font_color", "font_hover_color", "font_focus_color"]:
			out.set_color(name, kind, ink)
		out.set_color("font_pressed_color", kind, ink if paper or kind.begins_with("Check") else Frames.GOLD)
		out.set_color("font_hover_pressed_color", kind, ink if paper or kind.begins_with("Check") else Frames.GOLD)
		out.set_color("font_disabled_color", kind, pale)
	out.set_icon("arrow", "OptionButton", Frames.piece("arrow_down"))
	for kind: String in ["CheckButton", "CheckBox"]:
		for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			out.set_stylebox(state, kind, _flat(Color(LEATHER, 0.3 if state.begins_with("hover") else 0.0), Color.TRANSPARENT, 4, 2))
		out.set_stylebox("focus", kind, _ring(Frames.INK if paper else Frames.GOLD))
		for icon: String in ["checked", "checked_disabled", "radio_checked", "checked_mirrored"]:
			out.set_icon(icon, kind, Frames.piece("checkbox_on"))
		for icon: String in ["unchecked", "unchecked_disabled", "radio_unchecked", "unchecked_mirrored"]:
			out.set_icon(icon, kind, Frames.piece("checkbox"))
	for kind: String in ["LineEdit", "TextEdit"]:
		out.set_stylebox("normal", kind, _flat(SAND.lightened(0.15) if paper else NIGHT, LEATHER if paper else EDGE))
		out.set_stylebox("read_only", kind, _flat(Color(NIGHT, 0.4), EDGE))
		out.set_stylebox("focus", kind, _ring(Frames.INK if paper else Frames.GOLD))
		out.set_color("font_color", kind, ink)
		out.set_color("font_placeholder_color", kind, pale)
		out.set_color("caret_color", kind, ink)
	out.set_stylebox("panel", "PopupMenu", Frames.box("tooltip", 14))
	out.set_stylebox("hover", "PopupMenu", _flat(LEATHER, Color.TRANSPARENT, 4, 2))
	out.set_color("font_color", "PopupMenu", Frames.TEXT)
	out.set_color("font_hover_color", "PopupMenu", Frames.TEXT)
	out.set_color("font_disabled_color", "PopupMenu", Frames.DIM)
	for icon: Array in [["checked", "checkbox_on"], ["radio_checked", "checkbox_on"], ["unchecked", "checkbox"], ["radio_unchecked", "checkbox"]]:
		out.set_icon(icon[0], "PopupMenu", Frames.piece(icon[1]))
	out.set_stylebox("slider", "HSlider", _sides(Frames.box("slider", 0), 8, 16))
	for part: String in ["grabber_area", "grabber_area_highlight"]:
		out.set_stylebox(part, "HSlider", StyleBoxEmpty.new())
	for icon: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		out.set_icon(icon, "HSlider", Frames.piece("slider_thumb"))
	out.set_stylebox("scroll", "VScrollBar", _sides(Frames.box("scroll", 0), 12, 0))
	for part: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		out.set_stylebox(part, "VScrollBar", _sides(Frames.box("scroll_thumb", 0), 0, 14))
	out.set_stylebox("panel", "TabContainer", _flat(Color(NIGHT, 0.0 if paper else 0.45), LEATHER, 12, 12))
	out.set_stylebox("tab_selected", "TabContainer", _sides(Frames.box("tab_active", 0), 20, 8))
	for state: Array in [["tab_unselected", 1.0], ["tab_hovered", 1.4], ["tab_disabled", 0.7]]:
		var tab: StyleBoxTexture = _sides(Frames.box("tab", 0), 20, 8)
		tab.modulate_color = Color(state[1], state[1], state[1])
		out.set_stylebox(state[0], "TabContainer", tab)
	out.set_color("font_selected_color", "TabContainer", Frames.GOLD)
	out.set_color("font_unselected_color", "TabContainer", Frames.DIM)
	out.set_color("font_hovered_color", "TabContainer", Frames.TEXT)
	out.set_stylebox("background", "ProgressBar", _flat(NIGHT, LEATHER, 2, 2))
	out.set_stylebox("fill", "ProgressBar", _flat(Color("4a9ac8"), Color.TRANSPARENT, 0, 0))
	var line := StyleBoxLine.new()
	line.color = Color(LEATHER, 0.8)
	line.thickness = Frames.PX
	out.set_stylebox("separator", "HSeparator", line)
	return out


static func _sides(box: StyleBoxTexture, across: int, down: int) -> StyleBoxTexture:
	var out: StyleBoxTexture = box.duplicate()
	out.content_margin_left = across
	out.content_margin_right = across
	out.content_margin_top = down
	out.content_margin_bottom = down
	return out


static func _key(light: float) -> StyleBoxTexture:
	var out := _sides(Frames.box("key", 0), 12, 5)
	out.modulate_color = Color(light, light, light)
	return out


static func _flat(fill: Color, edge: Color, across := 10, down := 5) -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = fill
	out.border_color = edge
	out.set_border_width_all(Frames.PX)
	out.anti_aliasing = false
	out.content_margin_left = across
	out.content_margin_right = across
	out.content_margin_top = down
	out.content_margin_bottom = down
	return out


static func _ring(color: Color) -> StyleBoxFlat:
	var out := _flat(Color.TRANSPARENT, color)
	out.draw_center = false
	return out
