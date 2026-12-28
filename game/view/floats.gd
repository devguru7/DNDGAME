extends Node3D
## Short words over the fighters: damage, healing, "сбит с ног". Words over one body stand in
## a column and never lie on each other, whatever the angle of the camera: the column grows
## within the plane of the letters. A word keeps clear of the crosshair, is no larger over a
## friend beside the camera than over one a few steps away, and is silent about a body
## the player cannot see. The flat picture has the same columns with letters of its own: view2d/floats2d.gd.

const Forms := preload("res://core/forms.gd")
const PIXEL := 0.004 # metres in one pixel of a letter
const LIFE := 1.1 # seconds
const RISE := 205.0 # pixels of a letter a second
const GAP := 6.0
const OUTLINE := 16
const TALL := 1.25 # a line against the size of its letters
const NEAR := 5.0 # metres: closer than this a word stops growing
const SIGHT := 26.0 # half of the square around the crosshair, in pixels of the window
const TRIES := 8 # how many times a column steps over what is in its way before the next frame

var _figures: Dictionary
var _camera: Camera3D
var _piles: Dictionary = {} # whose -> {"at", "lift", "words": [{"label", "up", "wide", "tall", "left"}]}


func setup(figures: Dictionary, camera: Camera3D) -> void:
	_figures = figures
	_camera = camera


static func over(figure: Node3D) -> Vector3:
	return figure.position + Vector3(0, 3.4 if figure.kind == "keeper" else maxf(1.2, Forms.height(figure.data) + 0.2), 0)


## id: a figure, or 0 for a word at a place.
func say(id: int, text: String, color: Color, at := Vector3.ZERO, size := 72) -> void:
	var whose: Variant = at
	if _figures.has(id):
		if not _figures[id].visible: # a number in the dark would show where to strike
			return
		whose = id
		at = over(_figures[id])
	var label := _letters(text, color, size)
	var pile: Dictionary = _piles.get_or_add(whose, {"at": at, "lift": 0.0, "words": []})
	var word := {"label": label, "up": 0.0, "tall": size * TALL, "left": LIFE,
		"wide": _width(text, size)}
	if not pile["words"].is_empty():
		var last: Dictionary = pile["words"].back()
		word["up"] = maxf(0.0, last["up"] + (last["tall"] + word["tall"]) / 2 + GAP)
	pile["words"].append(word)
	_place(whose)


func _width(text: String, size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + OUTLINE


func _letters(text: String, color: Color, size: int) -> Node:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.font_size = size
	label.outline_size = OUTLINE
	label.pixel_size = PIXEL
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	return label


func _process(delta: float) -> void:
	for whose: Variant in _piles.keys():
		var words: Array = _piles[whose]["words"]
		for word: Dictionary in words:
			word["up"] += RISE * delta
			word["left"] -= delta
		while not words.is_empty() and words[0]["left"] <= 0.0: # they come and go in turn
			words.pop_front()["label"].queue_free()
		if words.is_empty():
			_piles.erase(whose)
		else:
			_place(whose)


func _place(whose: Variant) -> void:
	var pile: Dictionary = _piles[whose]
	var seen := _stands(whose, pile)
	var taken := _taken(whose)
	for again in TRIES:
		var clear := true
		for word: Dictionary in pile["words"]:
			for place: Rect2 in taken:
				var where := _rect(pile, word)
				if where.intersects(place):
					_give_way(pile, where, place)
					clear = false
		if clear:
			break
	for word: Dictionary in pile["words"]:
		word["label"].visible = seen
		_put(word, pile)


## The whole column steps over it.
func _give_way(pile: Dictionary, word: Rect2, place: Rect2) -> void:
	pile["lift"] += (word.end.y - place.position.y) / _zoom(pile["at"])


## Finds the column again: its body may have moved. Whether it is seen at all.
func _stands(whose: Variant, pile: Dictionary) -> bool:
	if not (whose is int and _figures.has(whose)):
		return true
	pile["at"] = over(_figures[whose])
	return _figures[whose].visible


## What the words of this column may not cover, in the window.
func _taken(_whose: Variant) -> Array[Rect2]:
	return [Rect2(_camera.get_viewport().get_visible_rect().get_center(), Vector2.ZERO).grow(SIGHT)]


func _put(word: Dictionary, pile: Dictionary) -> void:
	var label: Label3D = word["label"]
	label.position = pile["at"]
	label.pixel_size = PIXEL * minf(1.0, _depth(pile["at"]) / NEAR)
	label.offset.y = word["up"] + pile["lift"]


func _depth(at: Vector3) -> float:
	return maxf(0.05, -(_camera.global_transform.affine_inverse() * at).z)


## Pixels of the window in one pixel of a letter there.
func _zoom(at: Vector3) -> float:
	var room := _camera.get_viewport().get_visible_rect().size.y
	return PIXEL * minf(1.0, _depth(at) / NEAR) * room / (2.0 * _depth(at) * tan(deg_to_rad(_camera.fov) / 2))


## Where the foot of the column is in the window, INF when it is behind the camera.
func _foot(pile: Dictionary) -> Vector2:
	return Vector2.INF if _camera.is_position_behind(pile["at"]) else _camera.unproject_position(pile["at"])


func _rect(pile: Dictionary, word: Dictionary) -> Rect2:
	var foot := _foot(pile)
	if not foot.is_finite():
		return Rect2()
	var zoom := _zoom(pile["at"])
	var middle := foot - Vector2(0, (word["up"] + pile["lift"]) * zoom)
	var size := Vector2(word["wide"], word["tall"]) * zoom
	return Rect2(middle - size / 2, size)


## Where the words are in the window now: [whose, text, rectangle].
func shown() -> Array:
	var out: Array = []
	for whose: Variant in _piles:
		for word: Dictionary in _piles[whose]["words"]:
			if word["label"].visible:
				out.append([whose, word["label"].text, _rect(_piles[whose], word)])
	return out
