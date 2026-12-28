extends "res://tests/test_view2d.gd"
## The painted map against the real walls of the same window: a ray from the sky at every fourth pixel tells what is there. With tiles the colours no longer
## say what a place is, so the plain painting is looked at, and then that the tiles lie on it pixel by pixel: walls and ways are the same. And the things
## of the place (view2d/props2d.gd) stand where the game has them.

const Ground := preload("res://view2d/ground2d.gd")
const Shore := preload("res://view2d/shore2d.gd")
const Blocks := preload("res://core/blocks.gd")
const Torches := preload("res://view2d/torches2d.gd")

const Props := preload("res://view2d/props2d.gd")
const Art := preload("res://view2d/art2d.gd")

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
	if Art.picture("tiles/stone") != null:
		var plain := Ground.new(true)
		_painted = plain.land
		plain.free()
	_colors()
	await _still()
	await t.physics_frame
	_shape()
	_openings()
	_tiles()
	_edges()
	await _things()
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
	t.check(_ground.get_child_count() == (3 if Art.picture("tiles/stone_edge") == null else 4) and _ground.get_child(-1) is Props and not _ground.is_processing() and _ground.get_script().get_script_method_list().all(func(one: Dictionary) -> bool: return one["name"] not in ["_draw", "_process", "_physics_process"]), "two pictures and what lies on the water, and nobody draws them again")
	t.check(_land.texture == land and _view.world2d.ground.get_children() == [_ground, _view.world2d.ground.get_child(1) as Torches, _view.impacts, _view.dangers, _view.blow._floor, _view.aimed._floor, _view.places, _view.flights._floor, _view.effects._low, _view.world2d.bodies, _view.flights, _view.effects], "the same picture five frames later; above it only the light of the lamps, the dust, what is about to strike, the arc of a blow, the way of a shot, the place of a spell, what lies there and the steps, then the bodies, what flies and what it bursts into")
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


# --- tiles ----------------------------------------------------------------------------------------

func _tiles() -> void:
	var seen: Image = _land.texture.get_image()
	t.check(seen.get_size() == _painted.get_size(), "of the same size")
	if Art.picture("tiles/stone") == null:
		t.check(seen.get_data() == _painted.get_data(), "without tiles it is the plain one")
		t.groups_done += 1
		return
	var colors := func(name: String, height: float) -> Dictionary:
		var out := {}
		for tile in Art.tiles(name):
			for x in tile.get_width():
				for y in tile.get_height():
					out[Ground.paler(tile.get_pixel(x, y), height).to_html()] = true
		return out
	var may := {} # a plain colour -> the colours there may be instead
	for tile: Array in [["stone", 0.0], ["stone_high", Map.GALLERY.y]]:
		for color: Color in Ground.stone(tile[1]):
			may[color.to_html()] = colors.call(tile[0], tile[1])
	for i in Blocks.TREADS:
		var height := Map.GALLERY.y * (i + 0.5) / Blocks.TREADS
		for color: Color in Ground.step(height):
			may[color.to_html()] = colors.call("stairs", height).merged(may.get(color.to_html(), {}))
	for color: Color in Ground.PLANKS:
		may[color.to_html()] = colors.call("planks", 0.0).merged({Ground.PLANKS[0].to_html(): true, Ground.PLANKS[1].to_html(): true}) # the sill of the wicket is plain
	may[Ground.TOPS[Blocks.WALL].to_html()] = colors.call("wall_top", 0.0)
	may[Ground.FACES[Blocks.WALL].to_html()] = colors.call("wall_side", 0.0)
	may[Ground.SLOPE.to_html()] = colors.call("ledge", 0.0).merged(colors.call("tower", 0.0))
	var wrong: Array = []
	var looked := {}
	for x in range(0, seen.get_width()):
		for y in range(0, seen.get_height(), 6):
			var plain := _painted.get_pixel(x, y)
			var now := seen.get_pixel(x, y)
			var key := plain.to_html()
			if plain.a == 0.0 or now.a == 0.0:
				if plain.a != now.a:
					wrong.append([x, y])
			elif may.has(key):
				looked[key] = looked.get(key, 0) + 1
				if not may[key].keys().any(func(one: String) -> bool: return _near(Color(one), now)):
					wrong.append([x, y, key, now.to_html()])
			elif plain != now:
				wrong.append([x, y, key, now.to_html()])
	t.check(wrong.is_empty(), "every pixel is of the tile of its place, and what stands in the way is as it was; %d are not: %s" % [wrong.size(), wrong.slice(0, 5)])
	t.check(looked.size() >= may.size() - 2, "all kinds of floors have been looked at: %d of %d" % [looked.size(), may.size()])
	# The higher the brighter, as without tiles.
	var bright := func(name: String, height: float) -> float:
		var sum := 0.0
		for color: String in colors.call(name, height):
			sum += Color(color).get_luminance()
		return sum / colors.call(name, height).size()
	t.check(bright.call("stone_high", Map.GALLERY.y) > bright.call("stone", 0.0) + 0.08 and bright.call("stairs", 3.0) > bright.call("stairs", 1.0) + 0.03, "the gallery is told from the yard: %.2f and %.2f" % [bright.call("stone_high", Map.GALLERY.y), bright.call("stone", 0.0)])
	# The variants lie in no order one sees, and the same for everybody.
	var counts := [0, 0, 0]
	var rows := {}
	for y in range(-20, 20):
		var row := ""
		for x in range(-30, 50):
			var one := Ground.variant(Vector2i(x, y), 3)
			counts[one] += 1
			row += str(one)
		rows[row] = true
	t.check(counts.min() > 3200 / 8 and counts[0] > counts[1] and counts[0] > counts[2] and rows.size() == 40, "all the variants lie about: %s, %d rows" % [counts, rows.size()])
	var again := Ground.new()
	t.check(again.land.get_data() == seen.get_data(), "another player has the same floor")
	again.free()
	var sea := _ground.get_child(0) as Sprite2D
	t.check(sea.material != null and sea.texture.get_size() == Vector2(32, 16), "the water has its two frames")
	t.groups_done += 1


## What lies over the map: it hides nothing of what stops a body or warns of a fall, it is the same for everybody, and without its tiles there is none of it.
func _edges() -> void:
	var shore: Sprite2D = _ground.get_node_or_null("Shore")
	if Art.picture("tiles/stone_edge") == null:
		t.check(shore == null, "nothing over the map without the tiles")
		t.groups_done += 1
		return
	var over: Image = shore.texture.get_image()
	t.check(over.get_size() == _painted.get_size() and shore.position == _land.position and shore.get_index() == _land.get_index() + 1, "it lies right over the map")
	var kept := [Ground.WARNING.to_html(), Ground.INK.to_html(), Ground.TOPS[Blocks.TIMBER].to_html(), Ground.FACES[Blocks.TIMBER].to_html(), Ground.TOPS[Ground.RAIL].to_html()]
	var wrong: Array = []
	var seen := {"water": 0, "side": 0, "wall": 0, "floor": 0}
	var floors := 0
	for x in over.get_width():
		for y in over.get_height():
			var plain := _painted.get_pixel(x, y)
			var is_floor: bool = _floors.has(plain.to_html())
			floors += int(is_floor)
			if over.get_pixel(x, y).a == 0.0:
				continue
			seen["water" if plain.a == 0.0 else "side" if plain.to_html() == Ground.SLOPE.to_html() else "floor" if is_floor else "wall"] += 1
			if plain.to_html() in kept:
				wrong.append([x, y])
	t.check(wrong.is_empty(), "no edge, fence or hole in the rail is covered: %s" % [wrong.slice(0, 5)])
	t.check(seen["water"] > 1000 and seen["side"] > 1000 and seen["wall"] > 200, "foam, edges, corners: %s" % seen)
	t.check(seen["floor"] > 1000 and seen["floor"] < floors * 0.12, "a little of the floor: %d of %d" % [seen["floor"], floors])
	Shore._done.clear()
	var again := Ground.new()
	t.check(again.get_node("Shore").texture.get_image().get_data() == over.get_data(), "the same for another player")
	again.free()
	t.groups_done += 1


static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02


# --- things ---------------------------------------------------------------------------------------

func _of(name: String) -> Array:
	return _view.world2d.bodies.get_children().filter(func(one: Node) -> bool: return one is Sprite2D and one.visible and one.texture == Art.picture("decor/" + name))


## The part of the ground a sprite covers, in metres.
func _covers(one: Sprite2D) -> Rect2:
	var used := Rect2(Art.used(one.texture))
	return Rect2((one.position + one.offset + used.position) * PIXEL, used.size * PIXEL)


func _things() -> void:
	var props: Props = _ground.get_child(-1)
	if Art.off:
		t.check(props._wet.is_empty() == false and props.torches.is_empty() and _view.world2d.bodies.get_children().all(func(one: Node) -> bool: return one.get("body") != null), "without pictures nobody but the bodies stands there")
		t.groups_done += 1
		return
	var crates := [props.stack]
	t.check(props.stack != null and props.stack.position.y == Flat.spot(C.CRATE_CENTER - C.CRATE_SIZE / 2.0).round().y, "a stack to hide behind, and whoever is beside it is seen whole")
	var place := _covers(crates[0])
	for crate: Sprite2D in crates:
		place = place.merge(_covers(crate))
	var solid := Rect2(C.CRATE_CENTER.x - C.CRATE_SIZE.x / 2, C.CRATE_CENTER.z - C.CRATE_SIZE.z / 2, C.CRATE_SIZE.x, C.CRATE_SIZE.z)
	t.check(solid.grow(PIXEL).encloses(place) and place.grow(3 * PIXEL).encloses(solid), "the crates are as large as what one hides behind: %s, %s" % [place, solid])
	var columns := _of("column")
	t.check(columns.size() == 4 and Map.COLUMN_ANGLES.all(func(degrees: float) -> bool:
		var at := Map.ring_point(degrees)
		return columns.any(func(one: Sprite2D) -> bool: return _covers(one).get_center().distance_to(Vector2(at.x, at.z)) < 0.3)), "a column where a column is")
	t.check(props.torches.size() == 4 and _of("lantern").size() == props.view.find_children("*", "OmniLight3D", true, false).filter(func(lamp: Node3D) -> bool: return lamp.global_position.x < -C.ARENA_HALF_X).size() and _of("banner").size() == 3 and _of("mirror").size() == 2, "torches, lanterns, banners, mirrors: as many as there are")
	for thing: Array in props._wet:
		t.check(not Map.walkable(thing[1].x * PIXEL, thing[1].y * PIXEL), "%s lies in the water: %s" % thing)
	t.check(props._wet.size() > 60 and props._wet.filter(func(thing: Array) -> bool: return thing[0] == "boat").size() == 1, "rocks around, and a boat: %d" % props._wet.size())
	# What changes: the wicket, the rope, the cargo.
	var door := Vector2(Map.WICKET_X, (Blocks.DOOR[2] + Blocks.DOOR[3]) / 2)
	t.check(props._gate.texture == props._shut and props._shut.get_width() == 32 and _covers(props._gate).grow(PIXEL).has_point(door) and _of("rope").size() == 1, "the wicket is shut, the rope is whole")
	_main.server.sim.mission.gate_open = true
	t.check(await _until(func() -> bool: return _view._arena._door_open, 60), "somebody opens it")
	await _frames(2)
	t.check(props._gate.texture != props._shut and _of("gate_open").size() == 1, "and it is seen to be open")
	_main.server.sim.cargo = "landed"
	await _until(func() -> bool: return not _view._weak_rope.visible, 60)
	await _frames(2)
	t.check(_of("rope").is_empty() and _view._cargo.position.y < Props.LOW, "the cargo is down, there is no rope")
	t.groups_done += 1
