extends RefCounted
## The frames, buttons and marks of the interface, assets/sprites/interface: every pixel of them is PX pixels of the window, never smoothed.
## A frame grows along its sides and keeps its corners. Without the pictures everything here is null, and whoever asks draws as before.

const Art := preload("res://view2d/art2d.gd")

const PX := 2
const FOLDER := "interface/"
## How much of a picture along its sides never stretches, in its own pixels: [left, top, right, bottom]. The runes of a title are within
## 21 pixels of its ends.
const EDGES := {"title": [21, 10, 21, 10], "key": [4, 4, 4, 4], "bar_frame": [4, 4, 4, 4], "bar_health": [1, 2, 1, 1], "bar_turn": [1, 2, 1, 1], "bar_foe": [1, 2, 1, 1],
	"slider": [6, 6, 6, 6], "scroll": [4, 4, 4, 4], "scroll_thumb": [4, 7, 4, 7], "tab": [10, 9, 10, 9], "tab_active": [10, 9, 10, 9]}
const EDGE := [10, 10, 10, 10]

const TEXT := Color("f2e2c0")
const DIM := Color("a89a84")
const GOLD := Color("f0b64a")
const INK := Color("3a2218") # on paper
const BAD := Color("ff8a70")

static var _big: Dictionary = {} # a name with its folder -> the picture PX times larger
static var _boxes: Dictionary = {} # [name, padding] -> StyleBoxTexture


## Whether the interface has its pictures at all.
static func on() -> bool:
	return Art.picture(FOLDER + "panel") != null


## A picture with its folder, PX times larger; null when there is no such file.
static func big(name: String) -> Texture2D:
	var sheet := Art.picture(name)
	if sheet == null:
		return null
	if not _big.has(name):
		var image := Art.pixels(sheet)
		image.resize(image.get_width() * PX, image.get_height() * PX, Image.INTERPOLATE_NEAREST)
		_big[name] = ImageTexture.create_from_image(image)
	return _big[name]


static func piece(name: String) -> Texture2D:
	return big(FOLDER + name)


## A frame that stretches; it is among those of the interface unless its folder is named. pad: pixels of the window between its edge and what is in it.
static func box(name: String, pad := 14) -> StyleBoxTexture:
	var sheet := big(name if "/" in name else FOLDER + name)
	if sheet == null:
		return null
	if not _boxes.has([name, pad]):
		var style := StyleBoxTexture.new()
		style.texture = sheet
		var edge: Array = EDGES.get(name, EDGE)
		style.texture_margin_left = edge[0] * PX
		style.texture_margin_top = edge[1] * PX
		style.texture_margin_right = edge[2] * PX
		style.texture_margin_bottom = edge[3] * PX
		style.set_content_margin_all(pad)
		_boxes[[name, pad]] = style
	return _boxes[[name, pad]]


## A line of words that never leaves its room: the letters shrink first, and then the end of it goes. at: the left end of its line.
static func write(on: Control, at: Vector2, text: String, room: float, letters: int, color := TEXT, middle := false) -> void:
	var font := on.get_theme_default_font()
	var least := maxi(9, letters - 4)
	while letters > least and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
		letters -= 1
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
		while text.length() > 1 and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
			text = text.left(-1)
		text = text.strip_edges() + "…"
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT, room if middle else -1.0, letters, color)
