extends "res://tests/test_view2d.gd"
## The painted map against the real walls of the same window: a ray from the sky at every fourth pixel tells what is there.

const Ground := preload("res://view2d/ground2d.gd")
const Blocks := preload("res://core/blocks.gd")
const Torches := preload("res://view2d/torches2d.gd")

const EVERY := 4 # pixels between the rays
const PIXEL := 1.0 / Flat.METRE

var _ground: Ground
var _land: Sprite2D
var _painted: Image
var _floors := {} # colour -> the height it stands for
var _obstacles := {}
var _tower := {}


func run(tree: SceneTree) -> void:
	t = tree
	Settings.path = "user://settings-test-ground-%d.cfg" % OS.get_process_id()
	_main = Main.new()
	t.root.add_child(_main)
	_main._options["data"] = ProjectSettings.globalize_path("user://saves-test-ground-%d" % OS.get_process_id())
	_main._options["2d"] = ""
	await _frames(2)
	_main.practice("fighter", "")
	await _is_flat("the map")
	_ground = _view.world2d.ground.get_child(0)
	_land = _ground.get_node("Land")
	_painted = _land.texture.get_image()
	_colors()
	await _still()
	await t.physics_frame
	_shape()
	_openings()
	_main.queue_free()
	await _frames(3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))


## What is walked on, what stands in the way and what is water never share a colour, and higher is brighter.
func _colors() -> void:
	var last := -1.0
	var heights := [0.0]
	for i in Blocks.TREADS:
		heights.append(Map.GALLERY.y * (i + 0.5) / Blocks.TREADS)
	heights.append(Map.GALLERY.y)
	for height: float in heights:
		var stone: Array = Ground.stone(height)
		t.check((stone[0] as Color).get_luminance() > last + 0.01, "stone at %.2f m is brighter than what is below it" % height)
		last = (stone[0] as Color).get_luminance()
		for color: Color in stone + Ground.step(height):
			_floors[color.to_html()] = height
	t.check(last - (Ground.stone(0.0)[0] as Color).get_luminance() > 0.2, "the gallery is told from the yard at a glance")
	for color: Color in Ground.PLANKS:
		_floors[color.to_html()] = 0.0
	_floors[Ground.WARNING.to_html()] = Map.GALLERY.y
	for color: Color in [Ground.INK] + Ground.TOPS.values() + Ground.FACES.values():
		_obstacles[color.to_html()] = true
	for ring: Array in Ground.TOWER:
		_tower[(ring[1] as Color).to_html()] = true
	for color: String in _floors:
		t.check(not _obstacles.has(color) and not _tower.has(color) and color != Ground.SLOPE.to_html(), "%s is a floor and nothing else" % color)
	for kind: int in Ground.TOPS:
		t.check((Ground.TOPS[kind] as Color).get_luminance() > last, "the top of a wall is brighter than any floor")
	t.groups_done += 1


## One still picture on the water, wide enough for the camera at any end of the map.
func _still() -> void:
	var land := _land.texture
	await _frames(5)
	t.check(_ground.get_child_count() == 2 and not _ground.is_processing() and _ground.get_script().get_script_method_list().all(func(one: Dictionary) -> bool: return one["name"] not in ["_draw", "_process", "_physics_process"]), "two pictures, and nobody draws them again")
	t.check(_land.texture == land and _view.world2d.ground.get_children() == [_ground, _view.world2d.ground.get_child(1) as Torches, _view.impacts, _view.dangers, _view.blow._floor, _view.aimed._floor, _view.flights._floor, _view.world2d.bodies, _view.flights], "the same picture five frames later; above it only the light of the lamps, the dust, what is about to strike, the arc of a blow, the way of a shot and what lies there, then the bodies and what flies")
	var sea := _ground.get_child(0) as Sprite2D
	var covers := Rect2(sea.position, sea.region_rect.size)
	for x: float in [Map.BOUNDS_MIN.x, Map.BOUNDS_MAX.x]:
		for z: float in [Map.BOUNDS_MIN.z, Map.BOUNDS_MAX.z]:
			t.check(covers.encloses(Rect2(Flat.spot(Vector3(x, 0, z)) - Vector2(Flat.PICTURE) / 2, Flat.PICTURE)), "water to every edge of the picture at %s, %s" % [x, z])
	t.check(sea.texture.get_image().get_pixel(0, 0).is_equal_approx(Ground.WATER[0]) and _ground.get_index() == 0, "it is water, and all that comes later is above the map")
	t.groups_done += 1


## The colour of the picture at a place of the world, through everything it stands on.
func _color(at: Vector3) -> String:
	var pixel := Vector2i((_land.get_global_transform().affine_inverse() * (_view.world2d.ground.get_global_transform() * Flat.spot(at))).floor())
	if not Rect2i(Vector2i.ZERO, _painted.get_size()).has_point(pixel) or _painted.get_pixelv(pixel).a == 0.0:
		return ""
	return _painted.get_pixelv(pixel).to_html()


## What is met first on the way down from the sky; the wicket may stand open, so it does not count.
func _below(at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 20, at.z), Vector3(at.x, -1.0, at.z), C.SOLID)
	ray.exclude = [_view._arena._door.get_rid()]
	return _view.get_world_3d().direct_space_state.intersect_ray(ray)


func _agree(at: Vector3) -> bool:
	var color := _color(at)
	var hit := _below(at)
	if hit.is_empty():
		if Vector2(at.x - Map.GALLERY.x, at.z - Map.GALLERY.z).length() < Map.GALLERY_INNER:
			return _tower.has(color)
		if color == "":
			return true
		# The side of the rock is seen only right under something that stands there.
		return color == Ground.SLOPE.to_html() and range(1, 18).any(func(up: int) -> bool: return not _below(at - Vector3(0, 0, up * PIXEL)).is_empty())
	if hit["collider"].collision_layer & C.LAYER_WORLD:
		return _obstacles.has(color)
	if not _floors.has(color) or absf(_floors[color] - hit["position"].y) > 0.5 * Map.GALLERY.y / Blocks.TREADS + 0.03:
		return false
	var wooden: bool = color in Ground.PLANKS.map(func(one: Color) -> String: return one.to_html())
	var sill: bool = at.x > Blocks.DOOR[0] and at.x < Blocks.DOOR[1] and at.z > Blocks.DOOR[2] - PIXEL and at.z < Blocks.DOOR[3] + PIXEL
	return wooden == (at.x < -C.ARENA_HALF_X or sill)


func _shape() -> void:
	var seen := {"floor": 0, "high": 0, "obstacle": 0, "water": 0, "border": 0}
	var wrong: Array = []
	var from := Vector2i(Flat.spot(Map.BOUNDS_MIN)) - Vector2i(28, 28)
	var to := Vector2i(Flat.spot(Map.BOUNDS_MAX)) + Vector2i(28, 28)
	for x in range(from.x, to.x, EVERY):
		for y in range(from.y, to.y, EVERY):
			var at := Vector3(x + 0.5, 0, y + 0.5) * PIXEL
			if _agree(at):
				var hit := _below(at)
				if hit.is_empty():
					seen["water"] += 1
				elif hit["collider"].collision_layer & C.LAYER_WORLD:
					seen["obstacle"] += 1
				else:
					seen["high" if hit["position"].y > 3.99 else "floor"] += 1
			# A pixel cut by an edge may go to either side.
			elif [Vector3(PIXEL, 0, 0), Vector3(-PIXEL, 0, 0), Vector3(0, 0, PIXEL), Vector3(0, 0, -PIXEL)].any(func(aside: Vector3) -> bool: return _agree(at + aside)) and _edge(at):
				seen["border"] += 1
			else:
				wrong.append("%s is %s, there is %s" % [at, _color(at), _below(at)])
	t.check(wrong.is_empty(), "the picture has the shape of the world; %d places differ: %s" % [wrong.size(), wrong.slice(0, 5)])
	t.check(seen["floor"] > 5000 and seen["high"] > 3000 and seen["obstacle"] > 500 and seen["water"] > 5000 and seen["border"] < 60, "and all of it has been looked at: %s" % seen)
	# Where the rules say a body may stand, there is a floor, unless a thing stands on it.
	for x in range(int(Map.BOUNDS_MIN.x) * 2, int(Map.BOUNDS_MAX.x) * 2 + 1):
		for z in range(int(Map.BOUNDS_MIN.z) * 2, int(Map.BOUNDS_MAX.z) * 2 + 1):
			var at := Vector3(x + 0.27, 0, z + 0.27) / 2
			if Map.walkable(at.x, at.z) and not _edge(at) and not _below(at).get("collider", _view._arena._door).collision_layer & C.LAYER_WORLD:
				t.check(_floors.has(_color(at)), "%s is walkable and is painted as a floor: %s" % [at, _color(at)])
	t.groups_done += 1


## Whether something begins or ends within a pixel of here.
func _edge(at: Vector3) -> bool:
	var here := _what(at)
	for x: float in [-PIXEL, 0.0, PIXEL]:
		for z: float in [-PIXEL, 0.0, PIXEL]:
			if _what(at + Vector3(x, 0, z)) != here:
				return true
	return false


func _what(at: Vector3) -> String:
	var hit := _below(at)
	return "" if hit.is_empty() else "%d %d %s" % [hit["collider"].collision_layer, floori(hit["position"].y / Map.GALLERY.y * Blocks.TREADS + 0.001), at.x < -C.ARENA_HALF_X]


## All around the gallery: the body of the hero goes out where the rail is not painted, and nowhere else.
func _openings() -> void:
	var body: CharacterBody3D = _view._predictor.body
	var free := []
	var bare := []
	for degree in 360:
		var out := Map.ring_point(degree, 1.0) - Map.GALLERY
		out.y = 0.0
		free.append(not body.test_move(Transform3D(Basis.IDENTITY, Map.ring_point(degree, 12.2)), out * 1.6))
		bare.append(not _obstacles.has(_color(Map.ring_point(degree, Map.GALLERY_OUTER + Blocks.RAIL_HALF))))
	var ways := 0
	for degree in 360:
		t.check(bare[degree] or not free[degree], "%d°: no way through a painted rail" % degree)
		if bare[degree] and not bare[degree - 1]:
			ways += 1
		# The body needs room for its shoulders on both sides.
		if range(-4, 5).all(func(aside: int) -> bool: return bare[(degree + aside) % 360]):
			t.check(free[degree], "%d°: nothing painted, and nothing holds" % degree)
	t.check(ways == 4 and free.count(true) > 40, "two holes in the rail, the stairs and the corridor: %d, %d° of them" % [ways, free.count(true)])
	for i: int in Map.RAIL_GAPS:
		var degree := 360.0 * (i + 0.5) / Blocks.PIECES
		t.check(bare[int(degree)] and _color(Map.ring_point(degree, Map.GALLERY_OUTER - 0.1)) == Ground.WARNING.to_html(), "the hole at %d° is open and has a warning edge" % degree)
	t.groups_done += 1
