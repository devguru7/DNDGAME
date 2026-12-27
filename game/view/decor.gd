extends Node3D
## What makes the lighthouse a place: battlements, lamps, rocks, boats. All of it stands
## where nobody can walk or lies flat on a wall, so it never hides or blocks anything the
## server knows about. One mesh per light setting keeps the cost of a frame small.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Arena := preload("res://sim/arena.gd")

const ROCK := Color(0.27, 0.29, 0.31)
const FLAME := Color(1.0, 0.72, 0.36)
const CLOTH := Color(0.16, 0.34, 0.52)

var lamps: Array[OmniLight3D] = [] # that shine: the flat picture has its light where these are, see view2d/torches2d.gd

var things: Array[Array] = [] # [a picture of decor/ in docs/2d/ART.md, where it is]: what the flat picture shows of all this, see view2d/props2d.gd

var _plain := SurfaceTool.new()
var _glowing := SurfaceTool.new()
var _random := RandomNumberGenerator.new()
var _boat := Node3D.new()
var _clock := 0.0


func build() -> void:
	_random.seed = 3 # the same stones for everyone
	for tool: SurfaceTool in [_plain, _glowing]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
	_yard()
	_pier()
	_tower()
	_shore()
	_commit(_plain, 0.0)
	_commit(_glowing, 1.6)


func _commit(tool: SurfaceTool, glow: float) -> void:
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	if glow > 0.0:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = mat
	add_child(node)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	for point: Vector3 in [a, b, c, a, c, d]:
		tool.set_color(color)
		tool.add_vertex(point)


func _box(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, glow := false) -> void:
	var tool := _glowing if glow else _plain
	var basis := Basis.from_euler(turn)
	var p: Array[Vector3] = []
	for i in 8:
		p.append(at + basis * (size / 2.0 * Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)))
	for face: Array in [[2, 6, 7, 3], [0, 1, 5, 4], [4, 5, 7, 6], [1, 0, 2, 3], [5, 1, 3, 7], [0, 4, 6, 2]]:
		_quad(tool, p[face[3]], p[face[2]], p[face[1]], p[face[0]], color)


## A ring of flat faces between two circles; radius 0 closes it to a point.
func _ring(center: Vector3, low: float, high: float, height: float, color: Color, sides := 12, glow := false) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var from := Vector3(cos(a), 0, sin(a))
		var to := Vector3(cos(b), 0, sin(b))
		var up := Vector3(0, height, 0)
		_quad(_glowing if glow else _plain, center + to * low, center + to * high + up, center + from * high + up, center + from * low, color)


func _rock(at: Vector3, size: float, color := ROCK) -> void:
	things.append(["rock", at])
	var rows: Array = []
	for row in 4:
		var ring: Array[Vector3] = []
		for i in 7:
			var angle := TAU * i / 7.0 + row * 0.3
			var wide: float = size * [1.0, 0.92, 0.62, 0.12][row] * _random.randf_range(0.8, 1.15)
			ring.append(at + Vector3(cos(angle) * wide, size * [-0.5, 0.15, 0.6, 0.85][row] * _random.randf_range(0.9, 1.1), sin(angle) * wide))
		rows.append(ring)
	for row in 3:
		for i in 7:
			var j := (i + 1) % 7
			_quad(_plain, rows[row][j], rows[row + 1][j], rows[row + 1][i], rows[row][i], color.lightened(_random.randf_range(0.0, 0.1)))


func _lamp(at: Vector3, color := FLAME, reach := 7.0, energy := 1.1) -> void:
	_box(Vector3(0.22, 0.05, 0.22), at + Vector3(0, -0.17, 0), Arena.BRASS.darkened(0.3))
	_box(Vector3(0.15, 0.26, 0.15), at, color.lightened(0.35), Vector3.ZERO, true)
	_ring(at + Vector3(0, 0.14, 0), 0.17, 0.0, 0.14, Arena.BRASS.darkened(0.2), 6)
	if energy > 0.0:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = energy
		light.omni_range = reach
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.position = at
		add_child(light)
		lamps.append(light)


func _yard() -> void:
	var hx := C.ARENA_HALF_X
	var hz := C.ARENA_HALF_Z
	var cap := Arena.SLATE_LIGHT.lightened(0.12)
	# Battlements above the height anybody shoots at, and a coping under them.
	for i in 18:
		var x := -hx + 0.4 + i * 1.4
		if absf(x - Map.WICKET_X) > Map.WICKET_HALF + 0.3:
			_box(Vector3(0.75, 0.5, 0.5), Vector3(x, 2.68, -hz - 0.25), cap)
	for x: float in [-hx - 0.25, hx + 0.25]:
		var open := Map.GATE_HALF if x < 0 else Map.STAIRS_HALF + 0.6
		for i in 13:
			var z := -hz + 0.4 + i * 1.4
			if absf(z) > open + 0.3:
				_box(Vector3(0.5, 0.5, 0.75), Vector3(x, 2.68, z), cap)
	_box(Vector3(hx * 2 + 1.2, 0.1, 0.66), Vector3(0, 0.95, hz + 0.25), cap)
	# Gate: a lintel over the passage and two lamps on the wall.
	_box(Vector3(0.7, 0.55, Map.GATE_HALF * 2 + 1.2), Vector3(-hx - 0.25, 3.15, 0), cap)
	_box(Vector3(0.62, 0.3, Map.GATE_HALF * 2 + 0.6), Vector3(-hx - 0.25, 2.75, 0), Arena.WOOD)
	for side: float in [-1.0, 1.0]:
		_lamp(Vector3(-hx + 0.16, 2.0, side * (Map.GATE_HALF + 0.7)))
		_lamp(Vector3(hx - 0.16, 2.0, side * (Map.STAIRS_HALF + 0.9)), FLAME, 6.0, 0.9)
	# Cloth and gear hanging flat on the north wall.
	for x: float in [-9.0, -3.2, 9.4]:
		things.append(["banner", Vector3(x, 0, -hz + 0.4)])
		_box(Vector3(1.1, 1.5, 0.03), Vector3(x, 1.5, -hz + 0.03), CLOTH)
		_box(Vector3(1.1, 0.1, 0.05), Vector3(x, 2.25, -hz + 0.04), Arena.BRASS)
		_box(Vector3(0.42, 0.42, 0.04), Vector3(x, 1.75, -hz + 0.05), Color(0.90, 0.78, 0.45), Vector3(0, 0, PI / 4)) # a light over three waves
		for i in 3:
			_box(Vector3(0.8, 0.07, 0.04), Vector3(x, 1.3 - i * 0.17, -hz + 0.05), Color(0.70, 0.84, 0.90))
	for i in 3:
		_box(Vector3(0.7 - i * 0.16, 0.08, 0.06), Vector3(0.8, 1.1 + i * 0.18, -hz + 0.04), Color(0.62, 0.52, 0.36))


func _pier() -> void:
	var half := Map.PIER_HALF
	for i in 5:
		var x := Map.PIER_WEST + 0.6 + i * 3.1
		for side: float in [-1.0, 1.0]:
			var at := Vector3(x, 0, side * (half + 0.62))
			_box(Vector3(0.34, 4.0, 0.34), at + Vector3(0, -0.5, 0), Arena.WOOD.darkened(0.35))
			_box(Vector3(0.42, 0.08, 0.42), at + Vector3(0, 1.52, 0), Arena.WOOD)
			if i % 2 == 0:
				_box(Vector3(0.08, 0.7, 0.08), at + Vector3(0, 1.85, 0), Arena.WOOD.darkened(0.2))
				_lamp(at + Vector3(0, 2.35, 0), FLAME, 8.0, 1.2 if side < 0 or i == 2 else 0.0)
	# Barrels and crates on rafts outside the rail.
	for entry: Array in [[-24.0, 5.8], [-15.4, 5.9], [-20.5, -5.9]]:
		things.append_array([["raft", Vector3(entry[0], 0, entry[1])], ["crate", Vector3(entry[0] - 0.5, 0, entry[1])], ["barrel", Vector3(entry[0] + 0.6, 0, entry[1])]])
		_box(Vector3(2.4, 0.3, 1.6), Vector3(entry[0], -0.9, entry[1]), Arena.WOOD.darkened(0.25))
		_box(Vector3(0.8, 0.8, 0.8), Vector3(entry[0] - 0.5, -0.35, entry[1]), Arena.WOOD, Vector3(0, 0.3, 0))
		_ring(Vector3(entry[0] + 0.6, -0.75, entry[1]), 0.3, 0.38, 0.45, Arena.WOOD.lightened(0.06), 9)
		_ring(Vector3(entry[0] + 0.6, -0.3, entry[1]), 0.38, 0.3, 0.45, Arena.WOOD.lightened(0.06), 9)
		_ring(Vector3(entry[0] + 0.6, 0.15, entry[1]), 0.3, 0.0, 0.0, Arena.WOOD.darkened(0.2), 9)
	# The boat the party came in, rocking at the end of the pier.
	add_child(_boat)
	_boat.position = Vector3(Map.PIER_WEST - 2.6, -1.1, 0.8)
	things.append(["boat", _boat.position])
	var hull := Arena.WOOD.darkened(0.12)
	for side: float in [-1.0, 1.0]:
		var plank := Arena.box_mesh(Vector3(0.12, 0.75, 3.4), hull, Vector3(side * 0.75, 0.25, 0))
		plank.rotation.z = -side * 0.25
		_boat.add_child(plank)
		var bow := Arena.box_mesh(Vector3(0.12, 0.75, 1.35), hull, Vector3(side * 0.4, 0.28, -2.2))
		bow.rotation.y = -side * 0.62
		_boat.add_child(bow)
	_boat.add_child(Arena.box_mesh(Vector3(1.4, 0.08, 4.2), hull.darkened(0.3), Vector3(0, -0.02, -0.2)))
	_boat.add_child(Arena.box_mesh(Vector3(1.6, 0.7, 0.12), hull, Vector3(0, 0.25, 1.7)))
	for z: float in [-0.8, 0.6]:
		_boat.add_child(Arena.box_mesh(Vector3(1.5, 0.08, 0.35), Arena.WOOD.lightened(0.1), Vector3(0, 0.35, z)))


func _tower() -> void:
	var c := Map.GALLERY
	var stone := Color(0.62, 0.58, 0.51)
	for y: float in [5.2, 9.4, 13.4]: # courses that follow the taper of the shaft
		var radius := lerpf(6.5, 5.0, y / 14.0) + 0.16
		_ring(Vector3(c.x, y, c.z), radius, radius, 0.4, stone.lightened(0.12), 32)
		_ring(Vector3(c.x, y + 0.4, c.z), radius, radius - 0.35, 0.05, stone.lightened(0.2), 32)
	for i in 6: # lit windows
		var angle := TAU * i / 6.0 + 0.5
		var out := Vector3(cos(angle), 0, sin(angle))
		var y := 7.4 if i % 2 == 0 else 11.4
		var at := Vector3(c.x, y, c.z) + out * (lerpf(6.5, 5.0, y / 14.0) + 0.02)
		_box(Vector3(0.14, 1.5, 0.95), at, stone.darkened(0.45), Vector3(0, -angle, 0))
		_box(Vector3(0.16, 1.2, 0.65), at, Color(1.0, 0.80, 0.45), Vector3(0, -angle, 0), true)
		_box(Vector3(0.2, 1.2, 0.07), at, stone.darkened(0.5), Vector3(0, -angle, 0))
	# The lamp room: a balcony, eight posts and a copper roof.
	_ring(Vector3(c.x, 13.8, c.z), 5.0, 5.9, 0.35, stone.darkened(0.2), 24)
	_ring(Vector3(c.x, 14.15, c.z), 5.9, 0.0, 0.0, stone, 24)
	for i in 8:
		var angle := TAU * i / 8.0
		_box(Vector3(0.22, 3.0, 0.22), Vector3(c.x + cos(angle) * 3.4, 15.6, c.z + sin(angle) * 3.4), Arena.BRASS.darkened(0.3), Vector3(0, -angle, 0))
	for i in 16:
		var angle := TAU * i / 16.0
		_box(Vector3(0.08, 0.9, 0.08), Vector3(c.x + cos(angle) * 5.6, 14.6, c.z + sin(angle) * 5.6), Color(0.2, 0.22, 0.25))
	_ring(Vector3(c.x, 15.0, c.z), 5.65, 5.65, 0.08, Color(0.2, 0.22, 0.25), 24)
	_ring(Vector3(c.x, 17.0, c.z), 4.1, 0.0, 2.3, Color(0.24, 0.42, 0.40), 12)
	_ring(Vector3(c.x, 17.0, c.z), 0.0, 4.1, 0.0, Color(0.16, 0.28, 0.28), 12)
	_box(Vector3(0.12, 1.4, 0.12), Vector3(c.x, 19.8, c.z), Arena.BRASS)
	# Legs carry the gallery; cold lamps mark its outer edge.
	for i in 12:
		var angle := TAU * i / 12.0 + 0.13
		var out := Vector3(cos(angle), 0, sin(angle))
		_box(Vector3(0.7, 6.0, 0.7), Vector3(c.x, 0.4, c.z) + out * 11.6, Arena.SLATE, Vector3(0, -angle, 0))
	for degrees: float in Map.COLUMN_ANGLES:
		var at := Map.ring_point(degrees)
		_ring(at + Vector3(0, 3.0, 0), 0.66, 0.66, 0.18, Arena.SLATE_LIGHT.lightened(0.1), 10)
		_ring(at + Vector3(0, 3.18, 0), 0.66, 0.0, 0.0, Arena.SLATE_LIGHT.lightened(0.1), 10)
		_lamp(at + Vector3(0, 3.4, 0), Color(0.60, 0.86, 1.0), 9.0, 1.3)


func _shore() -> void:
	# The island under the walls, all below the floor or beyond the railings.
	for i in 30:
		var x := -11.0 + i * 0.85
		_rock(Vector3(x, -1.5, 10.9 + _random.randf_range(0.0, 1.8)), _random.randf_range(0.9, 1.6))
	for i in 34:
		var angle := TAU * i / 34.0
		_rock(Vector3(31.0 + cos(angle) * 14.6, -1.6, sin(angle) * 14.6), _random.randf_range(1.1, 2.1))
	for i in 16:
		_rock(Vector3(-13.5 + i * 1.1, -1.4, -10.7 - _random.randf_range(0.2, 2.2)), _random.randf_range(1.0, 1.8))
	for i in 24:
		_rock(Vector3(5.0 + i, -1.4, -15.6 - _random.randf_range(0.0, 1.6)), _random.randf_range(1.0, 1.9))
	for entry: Vector3 in [Vector3(52, -1.4, 22), Vector3(55, -1.4, 25), Vector3(49, -1.4, 27), Vector3(57, -1.4, 21), Vector3(53, -1.5, 28)]:
		_rock(entry, _random.randf_range(2.2, 3.6), ROCK.darkened(0.25)) # what the ship is heading for
	for i in 26: # a far coast closes the horizon to the west and the north
		var angle := PI * 0.75 + PI * 0.85 * i / 26.0
		_rock(Vector3(cos(angle) * 125.0, -4.0, sin(angle) * 125.0), _random.randf_range(8.0, 17.0), Color(0.33, 0.40, 0.46))


func _process(delta: float) -> void:
	_clock += delta
	_boat.position.y = -1.1 + sin(_clock * 0.9) * 0.08
	_boat.rotation = Vector3(sin(_clock * 0.7) * 0.03, 0.1, sin(_clock * 0.9 + 1.0) * 0.05)
