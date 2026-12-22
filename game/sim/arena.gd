extends Node3D
## The courtyard. The server and every client build it from the same numbers.

const C := preload("res://core/config.gd")

const SLATE := Color(0.27, 0.31, 0.35)
const SLATE_LIGHT := Color(0.38, 0.42, 0.45)
const WOOD := Color(0.45, 0.29, 0.17)
const BRASS := Color(0.80, 0.62, 0.30)
const WATER := Color(0.08, 0.20, 0.27)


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


static func box_mesh(size: Vector3, color: Color, at: Vector3, emission := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color, emission)
	node.position = at
	return node


func _solid(size: Vector3, at: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = C.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.add_child(box_mesh(size, color, Vector3.ZERO))
	add_child(body)


func _decor(size: Vector3, at: Vector3, color: Color, emission := 0.0) -> void:
	add_child(box_mesh(size, color, at, emission))


func build() -> void:
	var hx := C.ARENA_HALF_X
	var hz := C.ARENA_HALF_Z
	_solid(Vector3(hx * 2, 1.0, hz * 2), Vector3(0, -0.5, 0), SLATE)
	for i in range(-5, 6):
		_decor(Vector3(0.04, 0.01, hz * 2), Vector3(i * 2.0, 0.005, 0), SLATE_LIGHT)
	_solid(Vector3(hx * 2 + 1, 2.4, 0.5), Vector3(0, 1.2, -hz - 0.25), SLATE_LIGHT)
	_solid(Vector3(hx * 2 + 1, 0.9, 0.5), Vector3(0, 0.45, hz + 0.25), SLATE_LIGHT)
	_solid(Vector3(0.5, 2.4, hz * 2), Vector3(-hx - 0.25, 1.2, 0), SLATE_LIGHT)
	_solid(Vector3(0.5, 2.4, hz * 2), Vector3(hx + 0.25, 1.2, 0), SLATE_LIGHT)
	_solid(C.CRATE_SIZE, C.CRATE_CENTER, WOOD)
	_decor(Vector3(1.64, 0.1, 2.64), C.CRATE_CENTER + Vector3(0, 0.25, 0), BRASS)
	# Winch post behind the weak rope, beam reaching over the drop zone.
	var post := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z - 0.8)
	_solid(Vector3(0.4, C.CARGO_HEIGHT + 1.2, 0.4), post + Vector3(0, (C.CARGO_HEIGHT + 1.2) / 2, 0), WOOD)
	var beam_length := C.CARGO_CENTER.z - post.z + 0.4
	_decor(Vector3(0.3, 0.3, beam_length), Vector3(post.x, C.CARGO_HEIGHT + 1.2, post.z + beam_length / 2), WOOD)
	_decor(Vector3(0.7, 0.7, 0.25), post + Vector3(0, 0.9, 0.3), BRASS)
	# Marked spot for the wizard and water beyond the low wall.
	_decor(Vector3(1.4, 0.02, 1.4), C.SPAWN_WIZARD + Vector3(0, 0.01, 0), BRASS)
	_decor(Vector3(80, 0.1, 60), Vector3(0, -1.4, hz + 30), WATER)


## Walkable polygons are baked from the colliders, so navigation matches collision.
func build_navigation() -> NavigationRegion3D:
	var region := NavigationRegion3D.new()
	var mesh := NavigationMesh.new()
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.25
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = C.LAYER_WORLD
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	region.navigation_mesh = mesh
	add_child(region)
	return region
