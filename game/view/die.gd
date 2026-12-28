extends Control
## The d20 that is thrown now, large and in pixels: it tumbles, shows its face and is gone. The game does not wait for it: the server has
## decided long ago, the panel only says so; 0.6 s and all of it is gone, as docs/2d/HYBRID.md asks. After a hit the dice of the damage fall
## beside it. With the pictures of assets/sprites/dice they are the dice; without them the d20 is drawn by the code and there are no others.

const Frames := preload("res://view/frames.gd")
const Digits := preload("res://view/digits.gd")
const PX := 2.0 # pixels of the window in one of a picture
const ROLL := 0.22 # seconds a die of the pictures tumbles, however long its strip is
const AFTER := 0.06 # the dice of the damage stop so much later
const APART := 62.0 # pixels between the dice of the damage
const MOST := 6 # of them are shown
const FRONT := Vector2(0, 1) # from the middle of a picture to the middle of its front face

const TUMBLES := 0.3 # seconds before the face is seen
const LASTS := 0.6 # and in all
const CELL := 4.0 # pixels of the window in one of the die
const SIDE := 22 # pixels of the die
const CORNERS := [Vector2(11, 0), Vector2(21, 6), Vector2(21, 15), Vector2(11, 21), Vector2(0, 15), Vector2(0, 6)]
const INNER := [Vector2(11, 4), Vector2(18, 15), Vector2(4, 15)] # the face in front
const PLAIN := Color(0.32, 0.36, 0.58)
const THEIRS := Color(0.55, 0.25, 0.25)
const GOLD := Color(0.95, 0.75, 0.2)
const DULL := Color(0.3, 0.3, 0.34)

var face := 0 # what it came to, 0 for none
var good := false
var theirs := false # thrown against the hero, not by him
var passed := INF
var harm: Array = [] # what the dice of the damage came to
var sides := 0 # and how many sides they have
var _texture: ImageTexture
var _drawn := Color.BLACK


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	size = Vector2(SIDE, SIDE) * CELL
	visible = false


## at: its middle on the screen. A new throw takes the place of the one before it.
func throw(value: int, hit: bool, at: Vector2, against := false, damage: Array = [], of_sides := 0) -> void:
	face = value
	good = hit
	theirs = against
	harm = damage.slice(0, MOST) if hit and strip("d%d_roll" % of_sides) != {} else []
	sides = of_sides
	passed = 0.0
	visible = true
	position = (at - size / 2).round()
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	passed += delta
	visible = passed < LASTS
	queue_redraw()


static func strip(name: String) -> Dictionary:
	return Frames.Art.strip("dice/" + name)


func tumbles() -> float:
	return TUMBLES if strip("d20_roll").is_empty() else ROLL


## The number that is up now: any while it tumbles.
func shown() -> int:
	return face if passed >= tumbles() else 1 + (hash([face, int(passed / 0.045)]) & 0xffff) % 20


func tint() -> Color:
	if passed >= TUMBLES and face in [1, 20]:
		return GOLD if face == 20 else DULL
	return THEIRS if theirs else PLAIN


func _draw() -> void:
	if not strip("d20_roll").is_empty():
		_pictures()
		return
	if tint() != _drawn:
		_drawn = tint()
		_texture = ImageTexture.create_from_image(picture(_drawn))
	var hop := Vector2(sin(passed * 40.0) * 8.0, -absf(sin(passed / TUMBLES * PI * 1.5)) * 22.0) if passed < TUMBLES else Vector2.ZERO
	draw_texture_rect(_texture, Rect2((hop / CELL).round() * CELL, size), false)
	var font := get_theme_default_font()
	var at := (hop / CELL).round() * CELL + Vector2(0, size.y * 0.6)
	draw_string_outline(font, at, str(shown()), HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, 6, Color.BLACK)
	draw_string(font, at, str(shown()), HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, Color.WHITE if passed < TUMBLES else Color(0.75, 1.0, 0.7) if good != theirs else Color(1.0, 0.65, 0.6))


## The strips: the d20 falls, then its face with the number, which shines on a 20 and cracks on a 1; to the left of it the damage.
func _pictures() -> void:
	var whose := "_foe" if theirs else ""
	var middle := size / 2.0
	_harm(middle)
	if passed < ROLL:
		var roll := strip("d20_roll" + whose)
		_frame(roll, Frames.Art.frame_at(roll, passed / ROLL * roll["begins"][-1]), middle)
		return
	var end := strip("d20_crit" + whose if face == 20 else "d20_fail" + whose) if face in [1, 20] else {}
	if end.is_empty():
		_lie("d20_face" + whose, middle)
	else:
		_frame(end, Frames.Art.frame_at(end, (passed - ROLL) / (LASTS - ROLL) * end["begins"][-1]), middle)
	Digits.write(self, str(face), middle + FRONT * PX, PX, Color(0.75, 1.0, 0.7) if good != theirs else Color.WHITE)


func _harm(middle: Vector2) -> void:
	var small := strip("d%d_roll" % sides)
	for i in harm.size():
		var at := middle - Vector2(APART * (i + 1), 0)
		if passed < ROLL + AFTER:
			_frame(small, (Frames.Art.frame_at(small, passed / (ROLL + AFTER) * small["begins"][-1]) + i) % (small["begins"].size() - 1), at)
		else:
			_lie("d%d_face" % sides, at)
			Digits.write(self, str(int(harm[i])), at + FRONT * PX, PX)


func _frame(roll: Dictionary, number: int, at: Vector2) -> void:
	var one: Vector2 = roll["frame"]
	draw_texture_rect_region(roll["picture"], Rect2((at - one * PX / 2.0).round(), one * PX), Rect2(Vector2(one.x * number, 0), one))


func _lie(name: String, at: Vector2) -> void:
	var sheet := Frames.Art.picture("dice/" + name)
	if sheet != null:
		draw_texture_rect(sheet, Rect2((at - sheet.get_size() * PX / 2.0).round(), sheet.get_size() * PX), false)


## The die as a picture: three shades and a dark rim.
static func picture(color: Color) -> Image:
	var image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var rim := PackedVector2Array(CORNERS)
	var front := PackedVector2Array(INNER)
	for y in SIDE:
		for x in SIDE:
			var spot := Vector2(x + 0.5, y + 0.5)
			if Geometry2D.is_point_in_polygon(spot, front):
				image.set_pixel(x, y, color.lightened(0.2))
			elif Geometry2D.is_point_in_polygon(spot, rim):
				image.set_pixel(x, y, color if y < 15 else color.darkened(0.3))
	for i in CORNERS.size():
		_line(image, CORNERS[i], CORNERS[(i + 1) % CORNERS.size()], Color(0.05, 0.05, 0.1))
	for i in INNER.size():
		_line(image, INNER[i], INNER[(i + 1) % INNER.size()], color.darkened(0.45))
	for pair: Array in [[0, 0], [1, 0], [2, 1], [3, 1], [3, 2], [4, 2], [5, 0]]:
		_line(image, CORNERS[pair[0]], INNER[pair[1]], color.darkened(0.45))
	return image


static func _line(image: Image, from: Vector2, to: Vector2, color: Color) -> void:
	var steps := int(maxf(absf(to.x - from.x), absf(to.y - from.y)))
	for i in steps + 1:
		var at := from.lerp(to, float(i) / maxi(1, steps)).round()
		image.set_pixelv(Vector2i(at).clamp(Vector2i.ZERO, Vector2i(SIDE - 1, SIDE - 1)), color)
