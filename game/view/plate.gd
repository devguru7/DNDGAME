extends Control
## One plate of the battle screen: a frame at the edge of the window with things to press on it. The mouse goes through it to the world
## everywhere but over those things, and what they are and do is written over them while it is there.

const Frames := preload("res://view/frames.gd")

var spots: Array = [] # {"at": Rect2 on the plate, "name", "about": what is written over it, "run": Callable, invalid when it only tells}
var over := -1 # the spot under the mouse
var down := -1 # the one pressed just now


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST


## Which spot is at this place of the window, -1 for none.
func spot(at: Vector2) -> int:
	if is_visible_in_tree() and at.is_finite():
		for i in spots.size():
			if (spots[i]["at"] as Rect2).has_point(at - position):
				return i
	return -1


func hover(at: Vector2) -> void:
	over = spot(at)
	if over != down:
		down = -1


## Whether the left button has found something here.
func press(at: Vector2) -> bool:
	var found := spot(at)
	down = found
	if found == -1:
		return false
	if (spots[found]["run"] as Callable).is_valid():
		(spots[found]["run"] as Callable).call()
	return true


## The picture of a thing in the middle of this place, else the first letter of its name.
func mark(icon: String, name: String, place: Rect2, color := Color.WHITE) -> void:
	var sheet := Frames.big(icon) if icon != "" else null
	if sheet != null:
		draw_texture(sheet, (place.get_center() - sheet.get_size() / 2).round(), color)
	else:
		var font := get_theme_default_font()
		draw_string(font, Vector2(place.position.x, place.get_center().y + 8), name.left(1), HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 22, Color(Frames.GOLD, color.a))
