extends Node3D
## The lighthouse: pier, courtyard, stairs, side ramp and ring gallery. The server and
## every client build it from the same numbers.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Blocks := preload("res://core/blocks.gd")

const SLATE := Color(0.40, 0.41, 0.42)
const SLATE_LIGHT := Color(0.52, 0.52, 0.51)
const WOOD := Color(0.45, 0.29, 0.17)
const BRASS := Color(0.80, 0.62, 0.30)
const WATER := Color(0.08, 0.20, 0.27)

const MASONRY := preload("res://assets/shaders/masonry.gdshader")
const SEA := preload("res://assets/shaders/sea.gdshader")
enum {WALL, FLOOR, PLANKS, ROUND}

var _door: StaticBody3D
var _door_open := false
var _region: NavigationRegion3D


static func material(color: Color, emission := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = emission
	return mat


static var _surfaces: Dictionary = {}


## Stone and wood of the building. One material per colour and kind is shared by all boxes.
static func surface(color: Color, style: int) -> ShaderMaterial:
	var key := [color, style]
	if not _surfaces.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = MASONRY
		mat.set_shader_parameter("base", color)
		mat.set_shader_parameter("style", style)
		mat.set_shader_parameter("center", Vector2(Map.GALLERY.x, Map.GALLERY.z))
		_surfaces[key] = mat
	return _surfaces[key]


static func box_mesh(size: Vector3, color: Color, at: Vector3, emission := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color, emission)
	node.position = at
	return node


func _body(shape_resource: Shape3D, at: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	shape.shape = shape_resource
	body.add_child(shape)
	add_child(body)
	return body


func _solid(size: Vector3, at: Vector3, color: Color, layer: int = C.LAYER_WORLD) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = size
	var body := _body(box, at, layer)
	var mesh := box_mesh(size, color, Vector3.ZERO)
	var wooden := color.r > color.b * 1.3
	mesh.material_override = surface(color, PLANKS if wooden else (FLOOR if layer == C.LAYER_FLOOR else WALL))
	body.add_child(mesh)
	return body


## A box given by its footprint and its bottom and top.
func _span(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, color: Color, layer: int = C.LAYER_WORLD) -> StaticBody3D:
	return _solid(Vector3(x1 - x0, y1 - y0, z1 - z0), Vector3((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, layer)


func _decor(size: Vector3, at: Vector3, color: Color, emission := 0.0) -> MeshInstance3D:
	var node := box_mesh(size, color, at, emission)
	add_child(node)
	return node


## A slab from height y0 at x0 to y1 at x1: one convex piece, so bodies and rays agree.
func _slope(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, color: Color) -> void:
	var points := PackedVector3Array()
	for z: float in [z0, z1]:
		points.append_array(PackedVector3Array([Vector3(x0, y0 - 0.6, z), Vector3(x0, y0, z), Vector3(x1, y1, z), Vector3(x1, y1 - 0.6, z)]))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_body(shape, Vector3.ZERO, C.LAYER_FLOOR)
	var length := Vector2(x1 - x0, y1 - y0).length()
	var mesh := _decor(Vector3(length, 0.1, z1 - z0), Vector3((x0 + x1) / 2, (y0 + y1) / 2 - 0.05, (z0 + z1) / 2), color)
	mesh.rotation.z = atan2(y1 - y0, x1 - x0)
	mesh.material_override = surface(color, FLOOR)
	for i in Blocks.TREADS: # step edges, so the slope reads as stairs
		var k := (i + 0.5) / Blocks.TREADS
		_decor(Vector3(0.12, 0.04, z1 - z0), Vector3(lerpf(x0, x1, k), lerpf(y0, y1, k) + 0.02, (z0 + z1) / 2), SLATE_LIGHT)


func build() -> void:
	for block: Array in Blocks.ALL:
		_lay(block)
	_yard_things()
	_gallery()
	_scenery()


func _lay(b: Array) -> void:
	match b[6]:
		Blocks.STONE:
			_span(b[0], b[1], b[2], b[3], b[4], b[5], SLATE, C.LAYER_FLOOR)
		Blocks.PLANKS:
			_span(b[0], b[1], b[2], b[3], b[4], b[5], WOOD.darkened(0.3), C.LAYER_FLOOR)
		Blocks.STEPS:
			_slope(b[0], b[1], b[2], b[3], b[4], b[5], SLATE)
		Blocks.WALL:
			_span(b[0], b[1], b[2], b[3], b[4], b[5], SLATE_LIGHT)
		Blocks.TIMBER:
			_span(b[0], b[1], b[2], b[3], b[4], b[5], WOOD)


func _yard_things() -> void:
	_decor(Vector3(1.64, 0.1, 2.64), C.CRATE_CENTER + Vector3(0, 0.25, 0), BRASS)
	# The beam of the winch reaches over the drop zone.
	var post := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z - 0.8)
	var beam_length := C.CARGO_CENTER.z - post.z + 0.4
	_decor(Vector3(0.3, 0.3, beam_length), Vector3(post.x, C.CARGO_HEIGHT + 1.2, post.z + beam_length / 2), WOOD)
	_decor(Vector3(0.7, 0.7, 0.25), post + Vector3(0, 0.9, 0.3), BRASS)
	_door = _wicket(Blocks.DOOR)


## The wicket with a hole at its foot: a cat gets through, a person does not.
func _wicket(b: Array) -> StaticBody3D:
	var left: float = b[0]
	var right: float = b[1]
	var top: float = b[5]
	var middle := Vector3(Map.WICKET_X, top / 2, (b[2] + b[3]) / 2)
	var body := StaticBody3D.new()
	body.collision_layer = C.LAYER_WORLD
	body.collision_mask = 0
	body.position = middle
	add_child(body)
	for part: Array in [[left, right, Map.HATCH_TOP, top], [left, Map.WICKET_X - Map.HATCH_HALF, 0.0, Map.HATCH_TOP], [Map.WICKET_X + Map.HATCH_HALF, right, 0.0, Map.HATCH_TOP]]:
		var size := Vector3(part[1] - part[0], part[3] - part[2], b[3] - b[2])
		var at := Vector3((part[0] + part[1]) / 2, (part[2] + part[3]) / 2, middle.z) - middle
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = size
		shape.position = at
		body.add_child(shape)
		var mesh := box_mesh(size, WOOD, at)
		mesh.material_override = surface(WOOD.darkened(0.25), PLANKS)
		body.add_child(mesh)
	for side: float in [-1.0, 1.0]: # worn boards around the hole
		body.add_child(box_mesh(Vector3(0.06, Map.HATCH_TOP, 0.34), WOOD.darkened(0.5), Vector3(side * Map.HATCH_HALF, Map.HATCH_TOP / 2 - middle.y, 0)))
	body.add_child(box_mesh(Vector3(Map.HATCH_HALF * 2 + 0.06, 0.06, 0.34), WOOD.darkened(0.5), Vector3(0, Map.HATCH_TOP - middle.y, 0)))
	return body


func _gallery() -> void:
	var center := Map.GALLERY
	for i in Blocks.PIECES:
		var points := PackedVector3Array()
		for y: float in [center.y - 0.6, center.y]:
			for corner in Blocks.deck(i):
				points.append(Vector3(corner.x, y, corner.y))
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		_body(shape, Vector3.ZERO, C.LAYER_FLOOR)
		var mid := TAU * (i + 0.5) / Blocks.PIECES
		var length := TAU * Map.GALLERY_OUTER / Blocks.PIECES
		var middle := Map.ring_point(rad_to_deg(mid), (Map.GALLERY_INNER + Map.GALLERY_OUTER) / 2)
		var plank := _decor(Vector3(Map.GALLERY_OUTER - Map.GALLERY_INNER, 0.3, length), middle - Vector3(0, 0.15 + 0.001 * (i % 2), 0), SLATE if i % 2 == 0 else SLATE.lightened(0.04))
		plank.rotation.y = -mid
		plank.material_override = surface(SLATE if i % 2 == 0 else SLATE.lightened(0.04), FLOOR)
		for rail: Dictionary in Blocks.rails(i):
			if rail["broken"]:
				# A warning edge and the stumps of the broken posts.
				var edge := _decor(Vector3(0.35, 0.02, length), Map.ring_point(rad_to_deg(mid), Map.GALLERY_OUTER - 0.25) + Vector3(0, 0.01, 0), Color(0.9, 0.45, 0.15), 0.8)
				edge.rotation.y = -mid
				_decor(Vector3(0.12, 0.3, 0.12), Map.ring_point(360.0 * (i + i % 2) / Blocks.PIECES, Map.GALLERY_OUTER + Blocks.RAIL_HALF) + Vector3(0, 0.15, 0), BRASS.darkened(0.35))
				continue
			var piece := _span(-Blocks.RAIL_HALF, Blocks.RAIL_HALF, -rail["half"], rail["half"], 0.0, Blocks.RAIL_HEIGHT, BRASS.darkened(0.35))
			piece.position = rail["at"] + Vector3(0, Blocks.RAIL_HEIGHT / 2, 0)
			piece.rotation.y = rail["turn"]
	for degrees: float in Map.COLUMN_ANGLES:
		var column := CylinderShape3D.new()
		column.radius = Map.COLUMN_RADIUS
		column.height = Map.COLUMN_HEIGHT
		var body := _body(column, Map.ring_point(degrees) + Vector3(0, Map.COLUMN_HEIGHT / 2, 0), C.LAYER_WORLD)
		var mesh := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = Map.COLUMN_RADIUS
		cylinder.bottom_radius = Map.COLUMN_RADIUS
		cylinder.height = Map.COLUMN_HEIGHT
		mesh.mesh = cylinder
		mesh.material_override = material(SLATE_LIGHT)
		body.add_child(mesh)
	var tower := MeshInstance3D.new()
	var shaft := CylinderMesh.new()
	shaft.top_radius = Map.TOWER_TOP
	shaft.bottom_radius = Map.TOWER_FOOT
	shaft.height = 14.0
	tower.mesh = shaft
	tower.material_override = surface(Color(0.62, 0.58, 0.51), ROUND)
	tower.position = Vector3(center.x, 7.0, center.z)
	add_child(tower)
	_decor(Vector3(4.0, 2.0, 4.0), Vector3(center.x, 15.0, center.z), BRASS, 0.6)


func _scenery() -> void:
	var sea := _decor(Vector3(420, 0.1, 420), Vector3(10, -1.6, 0), WATER)
	sea.material_override = ShaderMaterial.new()
	(sea.material_override as ShaderMaterial).shader = SEA


func set_door(open: bool) -> void:
	if open == _door_open:
		return
	_door_open = open
	_door.visible = not open
	_door.collision_layer = 0 if open else C.LAYER_WORLD
	if _region != null:
		_bake()


## Walkable polygons are baked from the colliders, so navigation matches collision. The walls are the same in every match, so
## what has been baked once, for the open door and for the closed one, serves them all.
static var _baked := {}


func build_navigation() -> NavigationRegion3D:
	_region = NavigationRegion3D.new()
	add_child(_region)
	_bake()
	return _region


func _bake() -> void:
	if _baked.has(_door_open):
		_region.navigation_mesh = _baked[_door_open]
		return
	var mesh := NavigationMesh.new()
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.5
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = C.SOLID
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	_region.navigation_mesh = mesh
	_baked[_door_open] = mesh
