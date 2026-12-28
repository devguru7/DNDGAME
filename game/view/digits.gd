extends RefCounted
## Numbers in the figures of assets/sprites/dice/digits.png: ten of them, a plus and a minus, each with its own dark rim.

const Frames := preload("res://view/frames.gd")

const ORDER := "0123456789+-"
const GLYPH := Vector2(8, 12)
const STEP := 7.0 # from one to the next: their rims touch


## Whether these words are nothing but a number, and there are figures for it.
static func can(text: String) -> bool:
	if text == "" or Frames.Art.picture("dice/digits") == null:
		return false
	for sign: String in text:
		if not sign in ORDER:
			return false
	return true


static func wide(text: String, times: float) -> float:
	return ((text.length() - 1) * STEP + GLYPH.x) * times


## at: the middle of the number. times: pixels of `on` in one of the picture.
static func write(on: CanvasItem, text: String, at: Vector2, times: float, color := Color.WHITE) -> void:
	var sheet := Frames.Art.picture("dice/digits")
	var from := (at - Vector2(wide(text, times), GLYPH.y * times) / 2.0).round()
	for i in text.length():
		on.draw_texture_rect_region(sheet, Rect2(from + Vector2(i * STEP * times, 0), GLYPH * times), Rect2(Vector2(ORDER.find(text[i]) * GLYPH.x, 0), GLYPH), color)
