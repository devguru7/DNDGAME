extends RefCounted
## What the druid's magic looks like: roots out of the floor, a storm cloud over the yard,
## lightning, the gifts of the land, a whirl of leaves around a change of shape. Everything
## is drawn from a few multimeshes and removes itself, except the two zones, which last as
## long as the server lists them.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Arena := preload("res://sim/arena.gd")

const BARK := Color(0.27, 0.19, 0.11)
const MOSS := Color(0.33, 0.47, 0.18)
const PETALS := [Color(1.0, 0.95, 0.85), Color(1.0, 0.72, 0.8), Color(1.0, 0.85, 0.4)]
const CLOUD_UP := 13.0

static var _root_mesh: ArrayMesh
static var _leaf_mesh: ArrayMesh


## A bent root that leaves the floor, arches and goes back into it; the tip is thin.
static func _root() -> ArrayMesh:
	if _root_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: Array = []
		for i in 8:
			var k := i / 7.0
			var middle := Vector3(-0.42 + 0.84 * k, sin(PI * (k * 1.05)) * 0.34 - 0.03, sin(k * 5.0) * 0.07)
			var thick := lerpf(0.06, 0.018, k)
			var ring: Array[Vector3] = []
			for side in 5:
				var turn := TAU * side / 5.0
				ring.append(middle + Vector3(0, cos(turn), sin(turn)) * thick)
			rings.append(ring)
		for i in 7:
			for side in 5:
				var next := (side + 1) % 5
				for corner: Vector3 in [rings[i][side], rings[i][next], rings[i + 1][side], rings[i + 1][side], rings[i][next], rings[i + 1][next]]:
					tool.add_vertex(corner)
		tool.generate_normals()
		_root_mesh = tool.commit()
	return _root_mesh


static func _leaf() -> ArrayMesh:
	if _leaf_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for corner: Vector3 in [Vector3(-0.5, 0, 0), Vector3(0, 0.08, 0.24), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0, 0.08, -0.24)]:
			tool.add_vertex(corner)
		_leaf_mesh = tool.commit()
	return _leaf_mesh


static func _many(mesh: Mesh, places: Array[Transform3D], colors: Array[Color], glow := 0.0) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		many.set_instance_color(i, colors[i % colors.size()])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	var mat := Arena.material(Color.WHITE, glow)
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = mat
	return node


## The whole square of Entangle: roots everywhere and a clear edge, on stairs as well.
static func roots(center: Vector3, dir: Vector3) -> Node3D:
	var zone := Node3D.new()
	zone.position = center
	var side := dir.cross(Vector3.UP)
	var half := C.ENTANGLE_SIZE / 2
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var places: Array[Transform3D] = []
	var stand := func(u: float, v: float, scale: Vector3, turn: float) -> void:
		var at := center + dir * u + side * v
		var floor_at := Map.height_at(at.x, at.z)
		if Map.walkable(at.x, at.z) and absf(floor_at - center.y) < 2.2:
			places.append(Transform3D(Basis.from_euler(Vector3(0, turn, 0)).scaled_local(scale), Vector3(at.x, floor_at, at.z) - center))
	for row in 9:
		for column in 9: # an even spread with some disorder in it
			stand.call(-half + (row + dice.randf_range(0.2, 0.8)) * C.ENTANGLE_SIZE / 9, -half + (column + dice.randf_range(0.2, 0.8)) * C.ENTANGLE_SIZE / 9,
				Vector3.ONE * dice.randf_range(0.7, 1.35), dice.randf() * TAU)
	var facing := atan2(-dir.z, dir.x)
	for i in 8: # the edge is one low braid, so nobody has to guess where it ends
		var along := -half + (i + 0.5) * C.ENTANGLE_SIZE / 8
		for edge: float in [-half, half]:
			stand.call(along, edge, Vector3(1.0, 0.45, 1.3), facing)
			stand.call(edge, along, Vector3(1.0, 0.45, 1.3), facing + PI / 2)
	var grown := _many(_root(), places, [BARK, BARK.lightened(0.12), MOSS.darkened(0.25), BARK.darkened(0.2)])
	zone.add_child(grown)
	grown.scale = Vector3(1, 0.02, 1)
	zone.ready.connect(func() -> void: grown.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(grown, "scale:y", 1.0, 0.45))
	return zone


## A dark cloud high above the point the storm was called to. It hangs over the roofs, so
## it never stands between a camera and the fight.
static func cloud(center: Vector3) -> Node3D:
	var sky := Node3D.new()
	sky.position = center + Vector3(0, CLOUD_UP, 0)
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 12
	puff.rings = 6
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var places: Array[Transform3D] = []
	for i in 34:
		var turn := i * 2.4
		var away := sqrt(i / 34.0) * 8.5
		var size := lerpf(3.4, 1.5, away / 8.5) * dice.randf_range(0.85, 1.2)
		places.append(Transform3D(Basis.from_scale(Vector3(size, size * 0.42, size)), Vector3(cos(turn) * away, dice.randf_range(-0.4, 0.6), sin(turn) * away)))
	var body := _many(puff, places, [Color(0.17, 0.19, 0.23), Color(0.22, 0.24, 0.29), Color(0.13, 0.14, 0.18)])
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.add_child(body)
	body.scale = Vector3.ONE * 0.05
	sky.ready.connect(func() -> void:
		var tween := body.create_tween()
		tween.tween_property(body, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_SINE)
		tween.tween_property(body, "rotation:y", TAU, 240.0))
	return sky


## The jagged way of a bolt, for the eye only: the server has already said where it struck.
static func _jagged(from: Vector3, to: Vector3, steps: int, spread: float, dice: RandomNumberGenerator) -> Array[Vector3]:
	var way: Array[Vector3] = [from]
	for i in range(1, steps):
		var k := float(i) / steps
		way.append(from.lerp(to, k) + Vector3(dice.randf_range(-1, 1), 0, dice.randf_range(-1, 1)) * spread * sin(PI * k))
	way.append(to)
	return way


static func _ribbon(tool: SurfaceTool, way: Array[Vector3], thick: float) -> void:
	for i in way.size() - 1:
		for turn: Vector3 in [Vector3(1, 0, 0), Vector3(-0.5, 0, 0.87), Vector3(-0.5, 0, -0.87)]: # seen from every side
			var wide := turn * thick * lerpf(1.0, 0.45, float(i) / way.size())
			for corner: Vector3 in [way[i] - wide, way[i] + wide, way[i + 1] - wide, way[i + 1] - wide, way[i] + wide, way[i + 1] + wide]:
				tool.add_vertex(corner)


static func lightning(parent: Node3D, at: Vector3, bright: bool) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(at) + Time.get_ticks_msec()
	var strike := Node3D.new()
	parent.add_child(strike)
	var way := _jagged(at + Vector3(dice.randf_range(-2, 2), CLOUD_UP - 0.5, dice.randf_range(-2, 2)), at, 14, 1.1, dice)
	for layer: Array in [[0.05, Color(1, 1, 1, 1.0 if bright else 0.7)], [0.17, Color(0.55, 0.7, 1.0, 0.35 if bright else 0.15)]]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ribbon(tool, way, layer[0])
		for i in 3:
			var from: Vector3 = way[3 + i * 3]
			_ribbon(tool, _jagged(from, from + Vector3(dice.randf_range(-2.4, 2.4), dice.randf_range(-2.6, -1.2), dice.randf_range(-2.4, 2.4)), 5, 0.35, dice), float(layer[0]) * 0.6)
		var node := MeshInstance3D.new()
		node.mesh = tool.commit()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := Arena.material(layer[1], 0.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.material_override = mat
		strike.add_child(node)
		var fade := node.create_tween()
		if bright: # the second flash of the same bolt
			fade.tween_property(mat, "albedo_color:a", 0.15, 0.09)
			fade.tween_property(mat, "albedo_color:a", (layer[1] as Color).a, 0.04)
		fade.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	if bright:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(0.7, 0.8, 1.0)
		lamp.omni_range = 9.0
		lamp.light_energy = 5.0
		lamp.position = at + Vector3(0, 1.6, 0)
		strike.add_child(lamp)
		lamp.create_tween().tween_property(lamp, "light_energy", 0.0, 0.4)
	var burnt := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.55
	disc.height = 0.02
	burnt.mesh = disc
	burnt.position = at + Vector3(0, 0.03, 0)
	burnt.material_override = Arena.material(Color(0.05, 0.04, 0.05, 0.75))
	strike.add_child(burnt)
	var rest := strike.create_tween()
	rest.tween_interval(3.0)
	rest.tween_property(burnt.material_override, "albedo_color:a", 0.0, 1.5)
	rest.tween_callback(strike.queue_free)


## Flowers and thorns break out of the floor inside three metres and are gone.
static func gifts(parent: Node3D, at: Vector3) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 21
	var ground := Map.height_at(at.x, at.z)
	if absf(ground - at.y) > 3.0:
		ground = at.y
	var bed := Node3D.new()
	bed.position = Vector3(at.x, ground, at.z)
	parent.add_child(bed)
	var stems: Array[Transform3D] = []
	var petals: Array[Transform3D] = []
	var thorns: Array[Transform3D] = []
	for i in 46:
		var spot := Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt((i + 0.5) / 46.0) * C.LAND_RADIUS
		var tall := dice.randf_range(0.25, 0.6)
		if i % 3 == 0:
			thorns.append(Transform3D(Basis.from_euler(Vector3(0, dice.randf() * TAU, 0)).scaled_local(Vector3(0.6, 1.5, 0.8)), spot))
			continue
		stems.append(Transform3D(Basis.from_scale(Vector3(0.02, tall, 0.02)), spot + Vector3(0, tall / 2, 0)))
		for turn in 3:
			petals.append(Transform3D(Basis.from_euler(Vector3(0.25, PI * turn / 3.0, 0)).scaled_local(Vector3(0.26, 0.6, 0.2)), spot + Vector3(0, tall, 0)))
	var stalk := BoxMesh.new()
	bed.add_child(_many(stalk, stems, [MOSS]))
	bed.add_child(_many(_leaf(), petals, [PETALS[0], PETALS[0], PETALS[0], PETALS[1], PETALS[1], PETALS[1], PETALS[2], PETALS[2], PETALS[2]], 0.25))
	bed.add_child(_many(_root(), thorns, [BARK, Color(0.3, 0.12, 0.2)]))
	bed.scale = Vector3(1, 0.02, 1)
	var tween := bed.create_tween()
	tween.tween_property(bed, "scale:y", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(1.4)
	tween.tween_property(bed, "scale:y", 0.02, 0.5)
	tween.tween_callback(bed.queue_free)


## Leaves run around the body once while it changes; tall is the height of the new one.
static func whirl(parent: Node3D, at: Vector3, tall: float) -> void:
	var places: Array[Transform3D] = []
	for i in 30:
		var turn := i * 2.4
		places.append(Transform3D(Basis.from_euler(Vector3(turn, turn * 1.7, turn * 0.6)).scaled_local(Vector3.ONE * 0.2),
			Vector3(cos(turn) * (0.45 + 0.02 * i), tall * i / 30.0, sin(turn) * (0.45 + 0.02 * i))))
	var leaves := _many(_leaf(), places, [MOSS, MOSS.lightened(0.2), Color(0.72, 0.5, 0.15)])
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaves.position = at
	parent.add_child(leaves)
	var tween := leaves.create_tween()
	tween.tween_property(leaves, "rotation:y", 7.0, 0.75)
	tween.parallel().tween_property(leaves, "scale", Vector3(1.7, 1.15, 1.7), 0.75)
	tween.parallel().tween_property(leaves, "position:y", at.y + 0.3, 0.75)
	tween.tween_property(leaves, "scale", Vector3.ONE * 0.01, 0.2)
	tween.tween_callback(leaves.queue_free)


## Roots around the shins of someone they hold; the figure keeps the node while they do.
static func fetters(radius: float) -> Node3D:
	var places: Array[Transform3D] = []
	for i in 9:
		var turn := TAU * i / 9.0
		places.append(Transform3D(Basis.from_euler(Vector3(0, -turn + 0.9, 0)).scaled_local(Vector3(0.75, 0.9 + 0.35 * (i % 3), 1.0)),
			Vector3(cos(turn), 0, sin(turn)) * radius * 0.9))
	return _many(_root(), places, [BARK, BARK.lightened(0.12), MOSS.darkened(0.25)])
