extends CanvasLayer
## The flat picture of the world, under every panel of the interface: while it is on the screen, the window draws no 3D.
## Whatever lies in the world is a child of `ground`, whoever stands there one of `bodies`, both placed by spot(); whatever asks where a thing is in the window, or
## what is under the pointer, asks to_screen() and to_world(). All of them go by the two numbers below and by nothing else.

const Map := preload("res://core/map.gd")

const METRE := 16.0 # pixels of the picture in one metre
const PICTURE := Vector2i(480, 270) # the whole picture: 30 by 17 metres
const LAYER := -1 # the interface is on layer 1
const EMPTY := Color(0.07, 0.13, 0.19) # where there is nothing

var ground := Node2D.new() # the world itself: its zero is the zero of the map
var bodies := Node2D.new() # on it, above everything on the floor: who is lower in the picture is drawn over who is higher
var words := Node2D.new() # above the picture, in the units of the window: letters too fine for its pixels, placed by in_window()

var _picture := SubViewport.new()
var _sheet := TextureRect.new() # the picture in the window


func _init() -> void:
	layer = LAYER
	_picture.size = PICTURE
	_picture.disable_3d = true
	_picture.gui_disable_input = true
	_picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_picture.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_picture.snap_2d_transforms_to_pixel = true
	add_child(_picture)
	var empty := ColorRect.new()
	empty.color = EMPTY
	empty.position = -PICTURE # and beside the picture too: it shakes
	empty.size = PICTURE * 3
	_picture.add_child(empty)
	_picture.add_child(ground)
	bodies.y_sort_enabled = true
	bodies.z_index = 2 # those who lie down are at 1, under everybody's feet
	ground.add_child(bodies)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE # the mouse is for the panels above and for the game itself
	_sheet.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sheet.texture = _picture.get_texture()
	add_child(_sheet)
	add_child(words)
	centre_on((Map.BOUNDS_MIN + Map.BOUNDS_MAX) / 2)


## The physics of the world does not notice; the menu and the pictures of the heroes are 3D, so it comes back with the way out.
func _enter_tree() -> void:
	get_viewport().disable_3d = true
	get_viewport().size_changed.connect(_fit)
	_fit()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_fit)
	get_viewport().disable_3d = false


## How many pixels of the window one pixel of the picture takes: a whole number, the least that leaves no bare edges.
static func times(window: Vector2) -> int:
	return maxi(1, ceili(maxf(window.x / PICTURE.x, window.y / PICTURE.y)))


## The window measures its panels in units of its own, which are not its pixels: the picture goes by the pixels.
func _fit() -> void:
	var pixels := get_viewport().get_final_transform()
	var window := (pixels * get_viewport().get_visible_rect()).size.round()
	var size := Vector2(PICTURE * times(window))
	var back := pixels.affine_inverse()
	_sheet.position = back * ((window - size) / 2).floor()
	_sheet.size = back.basis_xform(size)
	_place_words()


## Puts this place into the middle of the picture, or so many pixels aside of it. Each of the two is a whole number of pixels by
## itself: while the camera goes aside, whoever stands in that place does not tremble in the picture.
func centre_on(at: Vector3, aside := Vector2.ZERO) -> void:
	ground.position = Vector2(PICTURE / 2) - whole(spot(at)) - whole(aside)
	_place_words()


## Moves the picture aside by these whole pixels, and nothing else: the names, and where a thing is and what is under the pointer, stay with
## the place in the world.
func shake(by: Vector2) -> void:
	_picture.canvas_transform = Transform2D(0.0, by)


func _place_words() -> void:
	words.position = _sheet.position + ground.position * _zoom()


## Where on `words` a point of `ground` is.
func in_window(at: Vector2) -> Vector2:
	return at * _zoom()


## The pixel a place on `ground` is drawn at: the same one the engine takes for a node that stands there.
static func whole(at: Vector2) -> Vector2:
	return (at + Vector2(0.5, 0.5)).floor()


## A place of the world on `ground`. The height does not move it: the floor is flat in the picture.
static func spot(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z) * METRE


## Where a place of the world is in the window, in the same units as the position of the mouse in an event.
func to_screen(at: Vector3) -> Vector2:
	return _sheet.position + (ground.position + spot(at)) * _zoom()


## The place on `ground` under a point of the window.
func on_ground(at_screen: Vector2) -> Vector2:
	return (at_screen - _sheet.position) / _zoom() - ground.position


## The place of the floor under a point of the window.
func to_world(at_screen: Vector2) -> Vector3:
	var at := on_ground(at_screen) / METRE
	return Vector3(at.x, Map.height_at(at.x, at.y), at.y)


## How far a point of the window is from the middle of it, in pixels of the picture; a point past the edge is at the edge.
func off_centre(at_screen: Vector2) -> Vector2:
	var window := get_viewport().get_visible_rect().size
	return (at_screen.clamp(Vector2.ZERO, window) - window / 2) / _zoom()


## A movement of the mouse over the window, in metres of the floor.
func over_floor(moved: Vector2) -> Vector2:
	return moved / _zoom() / METRE


## The units of the window in one pixel of the picture: not quite the same across and down, for the window rounds its own height.
func _zoom() -> Vector2:
	return _sheet.size / Vector2(PICTURE)
