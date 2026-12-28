extends Control
## The hero as the flat game shows him, standing by himself in a window: the class in its clothes with the head of its people. He plays a
## movement when he is asked to.

const Art := preload("res://view2d/art2d.gd")
const Kin := preload("res://core/kin.gd")

const SHADE := Color(0.07, 0.05, 0.08, 0.45)
## What he shows one after the other.
const SHOW := ["walk", "left", "over", "thrust", "shoot", "cast", "guard"]

var kind := ""
var kin := ""
var _playing := PackedStringArray()
var _seconds := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func wear(hero_class: String, origin: String) -> void:
	kind = hero_class
	kin = Kin.split(origin)[0]
	_playing.clear()
	_seconds = 0.0
	queue_redraw()


## Those of these movements that are drawn for him.
func play(names: Array) -> void:
	_playing = PackedStringArray(names.filter(func(name: String) -> bool: return not _strip(name)[0].is_empty()))
	_seconds = 0.0


func _strip(name: String) -> Array:
	return Art.deed("heroes/" + kind, name, Art.height(kin))


func _process(delta: float) -> void:
	if not is_visible_in_tree() or kind == "":
		return
	_seconds += delta
	if not _playing.is_empty():
		var length: float = _strip(_playing[0])[0]["begins"][-1]
		if _seconds >= length * (2.0 if _playing[0] == "walk" else 1.0):
			_playing.remove_at(0)
			_seconds = 0.0
	queue_redraw()


func _draw() -> void:
	if kind == "":
		return
	var tall := Art.height(kin)
	var found := _strip(_playing[0] if not _playing.is_empty() else "idle")
	var strip: Dictionary = found[0]
	var name: String = found[1]
	var sheet: Texture2D
	var one := Vector2(48, 48)
	var number := 0
	var spots: Array
	if strip.is_empty():
		name = "heroes/" + kind + tall if Art.picture("heroes/" + kind + tall) != null else "heroes/" + kind
		sheet = Art.picture(name)
		if sheet == null:
			return
		spots = Art.anchors(kind, tall if name.ends_with(tall) else "")
	else:
		sheet = strip["picture"]
		one = strip["frame"]
		spots = strip["head"]
		number = Art.frame_at(strip, fmod(_seconds, strip["begins"][-1]))
	var times := maxf(1.0, floorf(minf(size.x / one.x, size.y / one.y))) # whole pixels only
	var place := Rect2(((size - one * times) / 2.0).floor(), one * times)
	var part := Rect2(Vector2(one.x * number, 0), one)
	draw_set_transform(place.position + Vector2(place.size.x / 2.0, place.size.y - times * 2.0), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, times * 13.0, SHADE)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(sheet, place, part)
	var skin := Art.skin(name, kin)
	if skin != null:
		draw_texture_rect_region(skin, place, part)
	var head := Art.picture("heads/%s_%s" % [kind, kin])
	if head != null and number < spots.size() and spots[number] != null:
		draw_texture_rect(head, Rect2(place.position + (spots[number] - Art.HEAD) * times, head.get_size() * times), false)
