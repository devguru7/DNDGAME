extends RefCounted
## What the ranger's art looks like: a hunter's sign over the marked prey, vines around the
## one they hold, a field of thorns, footprints that stand out of the floor for a minute,
## a hush that runs over the ground. Nothing here decides anything: the server has already
## said what happened.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")
const Arena := preload("res://sim/arena.gd")
const Wild := preload("res://view/wild.gd")
const Wind := preload("res://view/wind.gd")

const SIGN := Color(1.0, 0.62, 0.16) # the player's own mark
const THEIRS := Color(0.62, 0.8, 0.5) # somebody else's
const VINE := Color(0.30, 0.46, 0.16)
const THORN := Color(0.36, 0.20, 0.16)
const PRINTS := {"guard": Color(1.0, 0.55, 0.12), "lookout": Color(0.62, 1.0, 0.25), "keeper": Color(0.3, 0.8, 1.0)}
const PRINTS_LAST := 60.0 # seconds
const PRINTS_MOST := 90 # of one trail: the freshest

static var _spine_mesh: ArrayMesh
static var _print_mesh: ArrayMesh


## An arrowhead pointing down at the prey inside a broken ring that turns to face everyone.
static func sign(own: bool) -> Node3D:
	var place := Node3D.new()
	var tone := SIGN if own else THEIRS
	var mat := Wind._paint(Color(tone, 0.95))
	var size := 1.7 if own else 1.0
	for side: float in [-1.0, 1.0]:
		for row: float in [0.0, 0.11]: # two chevrons, one over the other
			var bar := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.17, 0.036, 0.036) * size
			bar.mesh = box
			bar.material_override = mat
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bar.position = Vector3(side * 0.055, row, 0) * size
			bar.rotation.z = side * 0.85
			place.add_child(bar)
	for i in 3:
		var arc := Wind._shape(Wind._arc(), mat)
		arc.scale = Vector3(0.24, 1.0, 0.24) * size
		arc.rotation.y = TAU * i / 3.0
		arc.position.y = -0.1 * size
		place.add_child(arc)
	return place


## A thorn: a thin four-sided spine one metre tall.
static func _spine() -> ArrayMesh:
	if _spine_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var foot := [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]
		for i in 4:
			for corner: Vector3 in [foot[(i + 1) % 4], foot[i], Vector3(0.6, 1.0, 0.0)]:
				tool.add_vertex(corner)
		tool.generate_normals()
		_spine_mesh = tool.commit()
	return _spine_mesh


## The circle the spell fills: knots of spines on every free piece of floor, and a braid
## along the edge, so nobody has to guess where it ends.
static func thorns(center: Vector3) -> Node3D:
	var zone := Node3D.new()
	zone.position = center
	var dice := RandomNumberGenerator.new()
	dice.seed = 17
	var spines: Array[Transform3D] = []
	var stems: Array[Transform3D] = []
	var floor_at := func(spot: Vector3) -> float: # INF where the spell does not reach
		var ground := Map.height_at(spot.x, spot.z)
		return ground if Map.walkable(spot.x, spot.z) and Reach.level(ground, center.y) else INF
	for i in 130:
		var turn := i * 2.39996
		var away := sqrt((i + 0.5) / 130.0) * (C.SPIKE_RADIUS - 0.25)
		var at := center + Vector3(cos(turn) * away, 0, sin(turn) * away) + Vector3(dice.randf_range(-0.2, 0.2), 0, dice.randf_range(-0.2, 0.2))
		var ground: float = floor_at.call(at)
		if ground == INF:
			continue
		var foot := Vector3(at.x, ground, at.z) - center
		for k in 4: # they lean apart
			var lean := Basis.from_euler(Vector3(0, TAU * k / 4.0 + turn, 0)) * Basis(Vector3.BACK, -dice.randf_range(0.25, 0.75))
			spines.append(Transform3D(lean.scaled_local(Vector3(0.028, dice.randf_range(0.26, 0.5), 0.028)), foot))
		if i % 2 == 0:
			stems.append(Transform3D(Basis.from_euler(Vector3(0, turn, 0)).scaled_local(Vector3(0.9, 0.42, 1.0)), foot))
	for i in 40:
		var turn := TAU * i / 40.0
		var at := center + Vector3(cos(turn), 0, sin(turn)) * C.SPIKE_RADIUS
		var ground: float = floor_at.call(at)
		if ground != INF:
			stems.append(Transform3D(Basis.from_euler(Vector3(0, -turn + PI / 2, 0)).scaled_local(Vector3(1.15, 0.5, 1.5)), Vector3(at.x, ground, at.z) - center))
	var grown := Node3D.new()
	zone.add_child(grown)
	grown.add_child(Wild._many(_spine(), spines, [THORN, THORN.lightened(0.25), Color(0.52, 0.42, 0.24)]))
	grown.add_child(Wild._many(Wild._root(), stems, [VINE.darkened(0.35), THORN.darkened(0.2), VINE.darkened(0.15)]))
	grown.scale = Vector3(1, 0.02, 1)
	zone.ready.connect(func() -> void: grown.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(grown, "scale:y", 1.0, 0.4))
	return zone


## Vines that climb a body from the shins to the chest; the figure keeps the node while they hold.
static func bonds(radius: float, tall: float) -> Node3D:
	var hoops: Array[Transform3D] = []
	var spines: Array[Transform3D] = []
	for strand in 3:
		for i in 9:
			var k := i / 9.0
			var turn := TAU * (strand / 3.0 + k * 1.15)
			var out := radius * lerpf(1.05, 0.72, k)
			var at := Vector3(cos(turn) * out, tall * 0.68 * k, sin(turn) * out)
			hoops.append(Transform3D((Basis.from_euler(Vector3(0, -turn + PI / 2, 0)) * Basis(Vector3.BACK, 0.45)).scaled_local(Vector3(0.62, 0.35, 1.0) * maxf(radius / 0.35, 0.7)), at))
			if i % 2 == strand % 2:
				spines.append(Transform3D((Basis.from_euler(Vector3(0, -turn, 0)) * Basis(Vector3.BACK, -1.2)).scaled_local(Vector3(0.018, 0.16, 0.018)), at + Vector3(0, 0.06, 0)))
	var held := Node3D.new()
	held.add_child(Wild._many(Wild._root(), hoops, [VINE, VINE.darkened(0.25), VINE.lightened(0.1)]))
	held.add_child(Wild._many(_spine(), spines, [THORN.lightened(0.15)]))
	return held


## The sole of a boot, flat, one unit long, toes along -Z.
static func _print() -> ArrayMesh:
	if _print_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for part: Array in [[Vector3(0, 0, -0.18), 0.2, 0.3], [Vector3(0, 0, 0.33), 0.15, 0.15]]:
			for i in 10:
				var a := TAU * i / 10.0
				var b := TAU * (i + 1) / 10.0
				for corner: Vector3 in [Vector3.ZERO, Vector3(sin(b) * part[1], 0, cos(b) * part[2]), Vector3(sin(a) * part[1], 0, cos(a) * part[2])]:
					tool.add_vertex(part[0] + corner)
		_print_mesh = tool.commit()
	return _print_mesh


## Footprints from the oldest to the newest: the fresher the brighter. They light up one
## after another the way the walker went, and fade after a minute.
static func prints(points: PackedVector3Array, kind: String) -> Node3D:
	var way := points.slice(maxi(0, points.size() - PRINTS_MOST))
	var tone: Color = PRINTS.get(kind, Color(0.95, 0.9, 0.7))
	var long := 0.95 if kind == "keeper" else 0.6 # larger than life: they are to be seen from ten metres
	var places: Array[Transform3D] = []
	var colors: Array[Color] = []
	var bounds := AABB(way[0], Vector3.ZERO) # known before the first print shows: the engine measures only the visible ones
	for i in way.size():
		bounds = bounds.expand(way[i])
		var ahead: Vector3 = way[mini(i + 1, way.size() - 1)] - way[maxi(i - 1, 0)]
		var turn := atan2(-ahead.x, -ahead.z)
		var side := Vector3(cos(turn), 0, -sin(turn)) * (0.15 if i % 2 == 0 else -0.15) * long / 0.6
		var spot := way[i] + side
		var toe := Vector3(-sin(turn), 0, -cos(turn)) * long / 2 # on the stairs the sole lies along the slope
		var rise := Map.height_at(spot.x + toe.x, spot.z + toe.z) - Map.height_at(spot.x - toe.x, spot.z - toe.z)
		var tilt := atan2(rise, long) if absf(rise) < long else 0.0
		places.append(Transform3D(Basis.from_euler(Vector3(tilt, turn, 0)).scaled_local(Vector3(long, 1, long)), Vector3(spot.x, Map.height_at(spot.x, spot.z) + 0.06, spot.z)))
		colors.append(tone.darkened(0.45 * (1.0 - float(i) / maxi(1, way.size() - 1))))
	var trail := Wild._many(_print(), places, colors)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := Wind._paint(Color(1, 1, 1, 0.9))
	mat.vertex_color_use_as_albedo = true
	trail.material_override = mat
	trail.custom_aabb = bounds.grow(1.0)
	trail.multimesh.visible_instance_count = 0
	trail.ready.connect(func() -> void:
		var tween := trail.create_tween()
		tween.tween_property(trail.multimesh, "visible_instance_count", places.size(), clampf(places.size() * 0.02, 0.3, 1.0))
		tween.tween_interval(PRINTS_LAST - 5.0)
		tween.tween_property(mat, "albedo_color:a", 0.0, 3.0)
		tween.tween_callback(trail.queue_free))
	return trail


## Pass without Trace: a low ring of dust runs out to the edge of the hush and lies down.
static func hush(at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 0.12, 0)
	var mat := Wind._paint(Color(0.75, 0.86, 0.84, 0.8))
	for i in 7:
		var arc := Wind._shape(Wind._arc(), mat)
		arc.rotation.y = TAU * i / 7.0
		arc.scale = Vector3(1.0, 1.0, 1.0)
		place.add_child(arc)
	place.scale = Vector3(0.4, 1.0, 0.4)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3(C.TRACKLESS_RADIUS, 1.0, C.TRACKLESS_RADIUS), 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(place, "rotation:y", 0.7, 1.4)
		tween.tween_property(mat, "albedo_color:a", 0.0, 0.7).set_delay(0.7)
		tween.chain().tween_callback(place.queue_free))
	return place


## An arrow in the air: a shaft with a bright head, longer and quicker than a thrown knife.
static func arrow(from: Vector3, to: Vector3) -> Node3D:
	var place := Node3D.new()
	place.add_child(Arena.box_mesh(Vector3(0.028, 0.028, 0.85), Color(0.72, 0.6, 0.42), Vector3.ZERO))
	place.add_child(Arena.box_mesh(Vector3(0.05, 0.05, 0.12), Color(0.85, 0.9, 0.95), Vector3(0, 0, -0.46), 0.8))
	for turn: float in [0.0, PI / 2]:
		var fletch := Arena.box_mesh(Vector3(0.13, 0.006, 0.16), Color(0.93, 0.9, 0.82), Vector3(0, 0, 0.36))
		fletch.rotation.z = turn
		place.add_child(fletch)
	var streak := Wind._shape(Wind._streak(), Wind._paint(Color(1.0, 0.95, 0.8, 0.35)))
	streak.scale = Vector3(0.05, 0.05, 2.0)
	streak.position.z = 1.2
	place.add_child(streak)
	place.position = from
	if from.distance_to(to) > 0.1:
		place.basis = Basis.looking_at((to - from).normalized(), Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		tween.tween_property(place, "position", to, clampf(from.distance_to(to) / 65.0, 0.06, 0.4))
		tween.tween_callback(place.queue_free))
	return place
