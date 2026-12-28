extends "res://view/floats.gd"
## The short words over the bodies of the flat picture. When there is one, over whom, and how a column grows and passes is all of
## view/floats.gd; here is where a column stands in the window: over the name of the body, never on the words of another one, and inside what
## the interface leaves. Of whoever is past the edge there are words only beside his arrow (far2d.gd): over somebody the hero does not see from
## where he stands there would be nothing in the 3D window either, unless one turned to him.

const Far := preload("res://view2d/far2d.gd")
const Digits := preload("res://view/digits.gd")
const Token := preload("res://view2d/token2d.gd")

const LETTER := 0.3 # units of the window in one pixel of a letter of floats.gd: 72 of them are as tall as 22
const BORDER := 5
const OVER_ARROW := 20.0

var view: Node

var _sheet := Node2D.new()
var _coming: Array[Array] = [] # words of a blow that is not seen to land yet: [seconds, what say() was told]


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 4 # after the names and the arrows have found their places
	view.world2d.add_child(_sheet)


## A word over somebody who is about to be struck waits for the blow, and so does every word after it.
func say(id: int, text: String, color: Color, at := Vector3.ZERO, size := 72) -> void:
	var wait: float = _figures[id].due() if _figures.has(id) else 0.0
	if wait > 0.0:
		_coming.append([wait, [id, text, color, at, size]])
	else:
		super(id, text, color, at, size)


func _process(delta: float) -> void:
	for one in _coming:
		one[0] -= delta
	while not _coming.is_empty() and _coming[0][0] <= 0.0:
		var told: Array = _coming.pop_front()[1]
		super.say(told[0], told[1], told[2], told[3], told[4])
	super(delta)


func _letters(text: String, color: Color, size: int) -> Node:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ThemeDB.fallback_font)
	label.add_theme_font_size_override("font_size", roundi(size * LETTER))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", BORDER)
	if Digits.can(text): # the label keeps the words and the place, the figures are drawn over it
		label.add_theme_color_override("font_color", Color.TRANSPARENT)
		label.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
		label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		label.draw.connect(func() -> void: Digits.write(label, text, label.size / 2.0, _times(size), color))
	_sheet.add_child(label)
	return label


## Pixels of the window in one of a figure: a whole number, the larger for the larger letters.
func _times(size: int) -> float:
	return maxf(2.0, roundf(size * LETTER / 11.0))


func _width(text: String, size: int) -> float:
	return Digits.wide(text, _times(size)) / LETTER if Digits.can(text) else super(text, size)


func _stands(whose: Variant, pile: Dictionary) -> bool:
	var window := _sheet.get_viewport_rect()
	var room := Far.room(window)
	var foot := Vector2.INF
	if whose is int and _figures.has(whose):
		var figure: Node3D = _figures[whose]
		pile["at"] = figure.position
		if window.has_point(view.to_screen(figure.position)):
			var name: Rect2 = figure.plate.box()
			foot = view.world2d.words.position + Vector2(figure.plate.position.x, name.position.y)
		elif view.far.marks.has(whose):
			foot = view.far.marks[whose][0] - Vector2(0, OVER_ARROW)
		elif pile.has("foot"): # he has fallen, and his arrow is gone
			foot = pile["foot"]
		if not figure.visible:
			foot = Vector2.INF
	elif window.has_point(view.to_screen(pile["at"])):
		foot = view.to_screen(pile["at"])
	pile.erase("foot")
	if not foot.is_finite():
		return false
	foot.x += pile.get("aside", 0.0)
	var wide := _wide(pile)
	var tall := 0.0 # what stands over the foot: under the upper edge the column grows down
	for word: Dictionary in pile["words"]:
		tall = maxf(tall, (word["up"] + pile["lift"] + word["tall"] / 2.0) * LETTER)
	pile["foot"] = Vector2(clampf(foot.x, room.position.x + wide, room.end.x - wide), maxf(minf(foot.y, room.end.y), room.position.y + tall))
	return true


## Under the upper edge there is nowhere to step up: then to the side.
func _give_way(pile: Dictionary, word: Rect2, place: Rect2) -> void:
	var room := Far.room(_sheet.get_viewport_rect())
	var up := word.end.y - place.position.y
	var top := INF
	for one: Dictionary in pile["words"]:
		top = minf(top, _rect(pile, one).position.y)
	if top - up >= room.position.y:
		super(pile, word, place)
		return
	var side := signf(pile.get("aside", 0.0)) # it goes on the way it has begun
	if side == 0.0:
		side = 1.0 if word.get_center().x > place.get_center().x else -1.0
	var step := func(way: float) -> float: return (place.end.x - word.position.x if way > 0.0 else place.position.x - word.end.x) + way
	var to: float = pile["foot"].x + step.call(side) + side * _wide(pile)
	if to < room.position.x or to > room.end.x:
		side = -side
	pile["aside"] = pile.get("aside", 0.0) + step.call(side)
	pile["foot"].x += step.call(side)


## From the middle of a column to its side.
func _wide(pile: Dictionary) -> float:
	var out := 0.0
	for word: Dictionary in pile["words"]:
		out = maxf(out, word["wide"] * LETTER / 2.0)
	return out


func _foot(pile: Dictionary) -> Vector2:
	return pile.get("foot", Vector2.INF)


func _zoom(_at: Vector3) -> float:
	return LETTER


## The words of whoever had them first.
func _taken(whose: Variant) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for other: Variant in _piles:
		if is_same(other, whose):
			break
		for word: Dictionary in _piles[other]["words"]:
			if word["label"].visible:
				out.append(_rect(_piles[other], word))
	return out


func _put(word: Dictionary, pile: Dictionary) -> void:
	var label: Label = word["label"]
	var where := _rect(pile, word)
	label.size = where.size
	label.position = (where.get_center() - label.size / 2.0).round()
