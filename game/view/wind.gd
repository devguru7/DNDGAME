extends RefCounted
## What the monk's art looks like: air. Streaks behind a wind step, a flat ring where a
## blow lands, two arcs around a patient guard, a breath rising from the floor. Everything
## removes itself; the arcs belong to the figure and are hidden with it.

const Arena := preload("res://sim/arena.gd")

const AIR := Color(0.78, 0.92, 0.95)

static var _arc_mesh: ArrayMesh
static var _streak_mesh: ArrayMesh


## A thin crescent lying flat, one metre across, tapering to both ends.
static func _arc() -> ArrayMesh:
	if _arc_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		var rim := func(i: int, out: float) -> Vector3:
			var k := i / 16.0
			var turn := lerpf(-1.15, 1.15, k)
			return Vector3(sin(turn), 0, -cos(turn)) * (1.0 + out * 0.075 * sin(PI * k))
		for i in 16:
			for corner: Vector3 in [rim.call(i, -1.0), rim.call(i, 1.0), rim.call(i + 1, 1.0), rim.call(i, -1.0), rim.call(i + 1, 1.0), rim.call(i + 1, -1.0)]:
				tool.add_vertex(corner)
		_arc_mesh = tool.commit()
	return _arc_mesh


## A long needle along Z.
static func _streak() -> ArrayMesh:
	if _streak_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for side: Vector3 in [Vector3(0.5, 0, 0), Vector3(0, 0.5, 0)]:
			for corner: Vector3 in [Vector3(0, 0, -0.5), side, Vector3(0, 0, 0.5), Vector3(0, 0, -0.5), Vector3(0, 0, 0.5), -side]:
				tool.add_vertex(corner)
		_streak_mesh = tool.commit()
	return _streak_mesh


static func _paint(color: Color) -> StandardMaterial3D:
	var mat := Arena.material(color, 0.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func _shape(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Two arcs at the height of the hands; whoever owns the figure turns them.
static func guard_arcs() -> Node3D:
	var ring := Node3D.new()
	for i in 2:
		var arc := _shape(_arc(), _paint(Color(AIR, 0.5)))
		arc.scale = Vector3(0.72, 1, 0.72)
		arc.position.y = 0.95 + 0.4 * i
		arc.rotation = Vector3(0.14 * (1 - 2 * i), PI * i, 0)
		ring.add_child(arc)
	return ring


## The mark of a blow: a crescent that opens across the way it went.
static func hit(at: Vector3, from: Vector3, color := AIR, size := 0.55) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var mat := _paint(Color(color, 0.85))
	for i in 2:
		var arc := _shape(_arc(), mat)
		arc.rotation = Vector3(PI / 2, 0, PI * i + 0.5)
		place.add_child(arc)
	place.scale = Vector3.ONE * size * 0.25
	place.ready.connect(func() -> void:
		var to := Vector3(at.x - from.x, 0, at.z - from.z)
		if to.length() > 0.05:
			place.look_at(place.global_position + to)
		var tween := place.create_tween()
		tween.tween_property(place, "scale", Vector3.ONE * size, 0.16).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.26)
		tween.tween_callback(place.queue_free))
	return place


## Streaks left hanging where somebody was gone from.
static func gust(at: Vector3, yaw: float) -> Node3D:
	var place := Node3D.new()
	place.position = at
	place.rotation.y = yaw
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var mat := _paint(Color(AIR, 0.7))
	for i in 14:
		var line := _shape(_streak(), mat)
		line.position = Vector3(dice.randf_range(-0.55, 0.55), dice.randf_range(0.1, 1.6), dice.randf_range(-0.2, 1.1))
		line.scale = Vector3(0.035, 0.035, dice.randf_range(0.7, 1.7))
		place.add_child(line)
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		for line: Node3D in place.get_children():
			tween.parallel().tween_property(line, "position:z", line.position.z + 1.5, 0.5).set_ease(Tween.EASE_OUT)
			tween.parallel().tween_property(line, "scale:x", 0.004, 0.5)
		tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.5)
		tween.tween_callback(place.queue_free))
	return place


## A breath: rings that rise around the body one after another.
static func breath(at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.position = at
	for i in 3:
		var mat := _paint(Color(AIR, 0.0))
		var ring := Node3D.new()
		for half in 2:
			var arc := _shape(_arc(), mat)
			arc.rotation.y = PI * half + i
			ring.add_child(arc)
		ring.scale = Vector3(0.95, 1, 0.95)
		place.add_child(ring)
		place.ready.connect(func() -> void:
			var tween := ring.create_tween()
			tween.tween_interval(0.16 * i)
			tween.tween_property(mat, "albedo_color:a", 0.8, 0.1)
			tween.parallel().tween_property(ring, "position:y", 1.9, 0.8)
			tween.parallel().tween_property(ring, "scale", Vector3(0.35, 1, 0.35), 0.8)
			tween.parallel().tween_property(ring, "rotation:y", 2.5, 0.8)
			tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.7).set_delay(0.1)
			if i == 2:
				tween.tween_callback(place.queue_free))
	return place
