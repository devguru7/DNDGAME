extends Node2D
## Things of the place that have a picture in decor/ of docs/2d/ART.md, where the game has them already: torches and lanterns at the lamps, columns, crates,
## banners, the wicket, the cargo and its rope, the mirrors; on the water barrels, the boat, rocks. Where they are is said by view/decor.gd, core/map.gd and
## core/config.gd. Nothing here stops a body: what does is painted by ground2d.gd as before. A thing without a picture is not shown, or is as it was.
##
## This node is what lies on the water, drawn once. Whoever may be walked around stands among the bodies, so one is drawn before or behind it.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Blocks := preload("res://core/blocks.gd")
const Art := preload("res://view2d/art2d.gd")
const Settings := preload("res://view/settings.gd")
const Token := preload("res://view2d/token2d.gd")
const Torches := preload("res://view2d/torches2d.gd")
const World := preload("res://view2d/world2d.gd")

const WET := ["raft", "barrel", "crate", "boat", "rock"] # of view/decor.gd: outside every rail
const RAFT := Vector2i(38, 26) # pixels
const LAMP := 8.0 # from the place of a lamp on a wall down to the lower end of its torch
const HANGS := 0.55 # how much is seen of the cargo in the air: whoever stands behind it is not hidden
const LOW := 1.0 # metres: here it has come down
const ROPE := 14.0 # pixels of the rope above it
const HEMP := Color("e8c08a")
const STACK_SIDE := 14 # pixels of the crates seen from the front, the rest is their top
const CARGO := [22, [["crate_top", 11], ["crate_side", 13]]] # as wide, and what of it is seen
const SHUTTER := 18 # pixels of the wicket when it is shut
const TURNED := Color(1.35, 1.15, 0.7) # a mirror that has caught the light

var view: Node
var torches: Array[Sprite2D] = []

var _flame: Dictionary = {}
var _clock := 0.0
var stack: Sprite2D # the crates to hide behind, when their tiles are there

var _gate: Sprite2D
var _shut: Texture2D
var _hangs: Texture2D # the cargo
var _rope: Sprite2D
var _cargo: Node2D
var _mirrors := {} # a key of Map.MIRRORS -> its sprite
var _wet: Array[Array] = [] # [name, the pixel under the middle of it]


## things, lamps: of view/decor.gd; land: what is painted of the floor.
func _init(game_view: Node, things: Array[Array], lamps: Array[OmniLight3D], land: Image, corner: Vector2i, lights: Torches) -> void:
	view = game_view
	for thing in things:
		if thing[0] not in WET:
			_stand(thing[0], World.spot(thing[1]))
			continue
		var at := World.whole(World.spot(thing[1]))
		var around := Rect2i(Vector2i(at) - corner - Vector2i(10, 14), Vector2i(20, 18)).intersection(Rect2i(Vector2i.ZERO, land.get_size()))
		if thing[0] != "rock" or around.size == Vector2i.ZERO or land.get_region(around).is_invisible(): # some of the rocks are under the stairs
			_wet.append([thing[0], at])
	for i in lamps.size():
		lights.marked[i] = _lamp(lamps[i])
	for degrees: float in Map.COLUMN_ANGLES:
		_stand("column", World.spot(Map.ring_point(degrees)) + Vector2(0, Map.COLUMN_RADIUS * World.METRE))
	_crates()
	_gate = _stand("gate", World.spot(Vector3(Map.WICKET_X, 0, Blocks.DOOR[3])))
	_shut = Art.built(int(Map.WICKET_HALF * 2 * World.METRE), [["shutter", SHUTTER]])
	if _shut == null:
		_shut = Art.picture("decor/gate")
	_rope = _stand("rope", World.spot(C.ROPE_POINT), Token.chest())
	if _rope != null:
		_rope.position.y += 1 # before its post
	for id: String in Map.MIRRORS:
		var handle: Vector3 = Map.MIRRORS[id]["handle"]
		_mirrors[id] = _stand("mirror", World.spot(handle + Vector3(0, 0, signf(handle.z))))
	_hangs = Art.built(CARGO[0], CARGO[1])
	if _hangs == null:
		_hangs = Art.picture("decor/crate")
	if _hangs != null:
		_cargo = Node2D.new()
		_cargo.position = World.whole(World.spot(C.CARGO_CENTER))
		_cargo.draw.connect(_draw_cargo)
		view.world2d.bodies.add_child(_cargo)


## The lower edge of what is drawn comes to this pixel, or so many above it. Null when there is no picture.
func _stand(name: String, foot: Vector2, up := 0.0) -> Sprite2D:
	var picture := Art.picture("decor/" + name)
	if picture == null:
		return null
	var out := Sprite2D.new()
	out.texture = picture
	out.centered = false
	out.position = World.whole(foot)
	var used := Art.used(picture)
	out.offset = -Vector2(used.get_center().x, used.end.y if up == 0.0 else used.get_center().y + int(up))
	view.world2d.bodies.add_child(out)
	return out


## Whether there is a picture for this lamp: a torch on the walls of the yard, a lantern on a post of the pier, and on a column the same small light as before, up there.
func _lamp(lamp: OmniLight3D) -> bool:
	var at := World.whole(World.spot(lamp.position))
	if lamp.position.y > Map.GALLERY.y:
		if Art.picture("decor/column") == null:
			return false
		var light := Sprite2D.new()
		light.texture = Torches.mark(lamp.light_color)
		light.position = at + Vector2(0, Map.COLUMN_RADIUS * World.METRE + 1)
		light.offset = Vector2(0, -Art.used(Art.picture("decor/column")).size.y - 2)
		view.world2d.bodies.add_child(light)
		return true
	if lamp.position.x < -C.ARENA_HALF_X:
		return _stand("lantern", at + Vector2(0, 6)) != null
	_flame = Art.strip("decor/torch")
	if _flame.is_empty():
		return false
	var torch := Sprite2D.new()
	var one: Vector2 = _flame["frame"]
	torch.texture = _flame["picture"]
	torch.region_enabled = true
	torch.region_rect = Rect2(Vector2.ZERO, one)
	torch.flip_h = at.x > 0.0 # its hook is in the wall
	torch.position = Vector2(signf(at.x) * (C.ARENA_HALF_X * World.METRE - one.x / 2.0), at.y + LAMP)
	torch.offset = Vector2(0, -one.y / 2.0)
	view.world2d.bodies.add_child(torch)
	torches.append(torch)
	return true


## The one to hide behind is as large as it is for the bodies: a stack that fills its place, or as many crates as there is room for.
func _crates() -> void:
	var from := (World.spot(C.CRATE_CENTER - C.CRATE_SIZE / 2.0)).round()
	var size := (World.spot(C.CRATE_CENTER + C.CRATE_SIZE / 2.0)).round() - from
	var built := Art.built(int(size.x), [["crate_top", int(size.y) - STACK_SIDE], ["crate_side", STACK_SIDE]])
	if built != null:
		stack = Sprite2D.new()
		stack.texture = built
		stack.centered = false
		stack.position = from # behind whoever is beside it: all of it is within the place nobody can stand on
		view.world2d.bodies.add_child(stack)
		return
	var picture := Art.picture("decor/crate")
	if picture == null:
		return
	var one := Vector2(Art.used(picture).size)
	var many := (size / one).floor()
	var gap := (size - many * one) / 2.0
	for y in int(many.y):
		for x in int(many.x):
			_stand("crate", from + (gap + Vector2(x + 0.5, y + 1) * one).floor())


func _process(delta: float) -> void:
	_clock += delta
	if not torches.is_empty():
		var lively: bool = Settings.read("flashes")
		for i in torches.size():
			torches[i].region_rect.position.x = _flame["frame"].x * Art.frame_at(_flame, fmod(_clock + i * 0.13, _flame["begins"][-1])) if lively else 0.0
	if _gate != null:
		var open := Art.picture("decor/gate_open")
		_gate.texture = open if view._arena._door_open and open != null else _shut
		var used := Art.used(_gate.texture)
		_gate.offset = -Vector2(used.get_center().x, used.end.y)
	if _rope != null:
		_rope.visible = view._weak_rope.visible
	for id: String in _mirrors:
		if _mirrors[id] != null:
			_mirrors[id].self_modulate = TURNED if id in view._scenery._turned else Color.WHITE
	if _cargo != null:
		_cargo.queue_redraw()


func _draw_cargo() -> void:
	var high: float = view._cargo.position.y
	var in_air := high > LOW
	var used := Rect2(Art.used(_hangs))
	_cargo.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 0.6))
	_cargo.draw_circle(Vector2.ZERO, CARGO[0] / 2.0 + 1, Color(Token.INK, 0.4))
	_cargo.draw_set_transform(Vector2(0, -roundf(high * Token.RAISE) if in_air else 0.0))
	var seen := Color(1, 1, 1, HANGS if in_air else 1.0)
	if in_air:
		_cargo.draw_rect(Rect2(-1, -used.size.y * 0.75 - ROPE, 2, ROPE), Color(HEMP, HANGS))
	_cargo.draw_texture_rect_region(_hangs, Rect2(-used.size * Vector2(0.5, 0.75), used.size), used, seen)


func _draw() -> void:
	for thing in _wet:
		if thing[0] == "raft":
			var tile := Art.picture("tiles/planks")
			if tile != null:
				var place := Rect2(thing[1] - Vector2(RAFT / 2), RAFT)
				draw_rect(place.grow(1), Token.INK)
				draw_texture_rect(tile, place, true)
			continue
		var picture := Art.picture("decor/" + thing[0])
		if picture != null:
			var used := Art.used(picture)
			draw_texture(picture, thing[1] - Vector2(used.get_center()))
