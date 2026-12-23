extends RefCounted
## What a sorcerer's magic looks like. Every element has a colour and a shape of its own,
## so fire, frost, venom and thunder are told apart without reading: tongues, needles,
## drops, puffs, rings. The power gathers over the open palms, flies, bursts, is breathed
## out in a cone. Nothing here decides anything: the server has already said what happened.

const C := preload("res://core/config.gd")
const Wild := preload("res://view/wild.gd")
const Wind := preload("res://view/wind.gd")
const Trail := preload("res://view/trail.gd")

## tone, a lighter one, how the pieces are shaped, their size.
const LOOKS := {
	"fire": [Color(1.0, 0.45, 0.10), Color(1.0, 0.80, 0.30), "tongue", 1.0],
	"cold": [Color(0.50, 0.82, 1.0), Color(0.92, 0.98, 1.0), "needle", 1.0],
	"lightning": [Color(0.40, 0.55, 1.0), Color(0.85, 0.93, 1.0), "jag", 1.0],
	"acid": [Color(0.55, 0.90, 0.15), Color(0.88, 1.0, 0.45), "drop", 0.75],
	"poison": [Color(0.48, 0.62, 0.22), Color(0.62, 0.42, 0.66), "drop", 1.7],
	"thunder": [Color(0.62, 0.66, 0.78), Color(0.93, 0.95, 1.0), "ring", 1.0],
	"necrotic": [Color(0.38, 0.30, 0.46), Color(0.62, 0.95, 0.62), "splinter", 0.9],
	"psychic": [Color(0.95, 0.35, 0.80), Color(0.70, 0.55, 1.0), "splinter", 1.0],
}
const HALF := 0.4636 # of the cone: as wide as it is long
const CRAFT := Color(1.0, 0.84, 0.42) # a changed spell always shows gold

static var _meshes: Dictionary = {} # shape -> mesh


static func tone(element: String) -> Color:
	return LOOKS.get(element, LOOKS["fire"])[0]


static func _mesh(shape: String) -> Mesh:
	if _meshes.has(shape):
		return _meshes[shape]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	match shape:
		"tongue": # three bent blades, wide below and thin above
			for i in 3:
				var side := Vector3(cos(TAU * i / 3.0), 0, sin(TAU * i / 3.0))
				var a := side * 0.5 + Vector3(0, 0.15, 0)
				var b := side * 0.32 + Vector3(0.12, 0.6, 0)
				for corner: Vector3 in [Vector3.ZERO, a, b, Vector3.ZERO, b, Vector3(0.05, 1.25, 0)]:
					tool.add_vertex(corner)
		"needle": # a long crystal with four sides
			var waist := [Vector3(0.16, 0.3, 0), Vector3(0, 0.3, 0.16), Vector3(-0.16, 0.3, 0), Vector3(0, 0.3, -0.16)]
			for i in 4:
				for corner: Vector3 in [Vector3.ZERO, waist[(i + 1) % 4], waist[i], waist[i], waist[(i + 1) % 4], Vector3(0, 1.3, 0)]:
					tool.add_vertex(corner)
		"jag": # a flash broken twice
			var way := [Vector3.ZERO, Vector3(0.2, 0.4, 0.05), Vector3(-0.12, 0.62, -0.1), Vector3(0.1, 1.3, 0.05)]
			for i in 3:
				for thick: Vector3 in [Vector3(0.055, 0.03, 0), Vector3(0, 0.03, 0.055)]:
					for corner: Vector3 in [way[i] - thick, way[i] + thick, way[i + 1] + thick, way[i] - thick, way[i + 1] + thick, way[i + 1] - thick]:
						tool.add_vertex(corner)
		"splinter": # a shard of a mirror
			for corner: Vector3 in [Vector3(-0.32, 0, 0), Vector3(0.05, 0.85, 0.06), Vector3(0.3, 0.2, 0), Vector3(-0.32, 0, 0), Vector3(0.3, 0.2, 0), Vector3(0.08, -0.3, -0.06)]:
				tool.add_vertex(corner)
		"front": # a piece of a wall that runs outward: one metre from the origin, as wide as the cone
			for i in 26: # torn along the top like smoke in a gale
				var rim := func(k: int, high: float) -> Vector3:
					var turn := lerpf(-HALF, HALF, k / 26.0)
					return Vector3(sin(turn), high * (0.45 + 0.55 * absf(sin(k * 1.9) * sin(k * 0.7 + 0.6))), -cos(turn))
				for corner: Vector3 in [rim.call(i, 0.0), rim.call(i, 1.0), rim.call(i + 1, 1.0), rim.call(i, 0.0), rim.call(i + 1, 1.0), rim.call(i + 1, 0.0)]:
					tool.add_vertex(corner)
	var made: Mesh
	if shape == "ring":
		made = Wind._arc()
	elif shape == "drop":
		var ball := SphereMesh.new()
		ball.radius = 0.3
		ball.height = 0.72
		ball.radial_segments = 8
		ball.rings = 4
		made = ball
	else:
		made = tool.commit()
	_meshes[shape] = made
	return made


## Pieces of the element, each from its place outward; they share one paint, returned with them.
static func _swarm(element: String, places: Array[Transform3D], strength: float) -> MultiMeshInstance3D:
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	var swarm: MultiMeshInstance3D = Wild._many(_mesh(look[2]), places, [look[0], look[1], (look[0] as Color).lerp(look[1], 0.5)])
	var mat := Wind._paint(Color(1, 1, 1, strength))
	mat.vertex_color_use_as_albedo = true
	swarm.material_override = mat
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return swarm


static func _core(color: Color, radius: float) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 12
	ball.rings = 6
	return Wind._shape(ball, Wind._paint(color))


## Power over an open palm: a light and a few pieces that circle it. The figure turns the
## child "Motes" and sets the scale; the child "Craft" shows while a changed spell is ready.
static func palm(element: String) -> Node3D:
	var place := Node3D.new()
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	place.add_child(_core(Color(look[1], 0.9), 0.06))
	place.add_child(_core(Color(look[0], 0.35), 0.12))
	var places: Array[Transform3D] = []
	for i in 6:
		var turn := TAU * i / 6.0
		var out := Vector3(cos(turn), 0.45 * sin(turn * 2.0), sin(turn))
		places.append(Transform3D((Basis.from_euler(Vector3(0, -turn, 0)) * Basis(Vector3.BACK, -0.5)).scaled_local(Vector3.ONE * 0.11 * float(look[3])), out * 0.125))
	var motes := _swarm(element, places, 0.95)
	motes.name = "Motes"
	place.add_child(motes)
	var craft := Node3D.new()
	craft.name = "Craft"
	for i in 2:
		var arc := Wind._shape(Wind._arc(), Wind._paint(Color(CRAFT, 0.95)))
		arc.scale = Vector3(0.24, 1, 0.24)
		arc.rotation.y = PI * i
		craft.add_child(arc)
	place.add_child(craft)
	return place


## It flies in a streak of its own pieces and bursts where it lands.
static func bolt(from: Vector3, to: Vector3, element: String, size: float, speed: float, bright: bool, wait := 0.0) -> Node3D:
	var place := Node3D.new()
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	place.add_child(_core(Color(look[1], 0.95 if bright else 0.7), 0.1 * size))
	place.add_child(_core(Color(look[0], 0.4 if bright else 0.25), 0.19 * size))
	var places: Array[Transform3D] = []
	for i in 9: # they trail behind, thinner and thinner
		var k := i / 8.0
		var turn := i * 2.4
		places.append(Transform3D((Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.UP, turn)).scaled_local(Vector3.ONE * size * lerpf(0.34, 0.12, k) * float(look[3])),
			Vector3(cos(turn) * 0.13 * size, sin(turn) * 0.13 * size, 0.1 + k * 1.1 * size)))
	place.add_child(_swarm(element, places, 0.9))
	place.position = from
	if from.distance_to(to) > 0.05:
		var dir := (to - from).normalized()
		place.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	place.visible = wait <= 0.0
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		if wait > 0.0:
			tween.tween_interval(wait)
			tween.tween_callback(place.show)
		tween.tween_property(place, "position", to, clampf(from.distance_to(to) / speed, 0.05, 0.6))
		tween.tween_callback(func() -> void: place.get_parent().add_child(splash(to, element, size * 0.55, bright)))
		tween.tween_callback(place.queue_free))
	return place


## The pieces fly apart to this distance.
static func splash(at: Vector3, element: String, radius: float, bright: bool, count := 18) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	var glow := _core(Color(look[1], 0.5 if bright else 0.18), radius * 0.55)
	place.add_child(glow)
	var places: Array[Transform3D] = []
	for i in count:
		var high := 1.0 - 2.0 * (i + 0.5) / count
		var turn := i * 2.39996
		var out := Vector3(cos(turn) * sqrt(1.0 - high * high), high, sin(turn) * sqrt(1.0 - high * high))
		var aim := Quaternion(Vector3.UP, out) if out.y > -0.99 else Quaternion(Vector3.RIGHT, PI)
		places.append(Transform3D(Basis(aim).scaled_local(Vector3.ONE * radius * 0.42 * float(look[3])), out * radius * 0.55))
	var pieces := _swarm(element, places, 0.9)
	place.add_child(pieces)
	place.scale = Vector3.ONE * 0.25
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(glow.material_override, "albedo_color:a", 0.0, 0.35)
		tween.tween_property(pieces.material_override, "albedo_color:a", 0.0, 0.35).set_delay(0.2)
		tween.chain().tween_callback(place.queue_free))
	return place


static func _yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


## A dragon's breath: it pours from the mouth and fills the whole cone, or a straight line.
static func exhale(tip: Vector3, dir: Vector3, element: String, bright: bool, shape := "cone") -> Node3D:
	var place := Node3D.new()
	place.position = tip
	place.rotation.y = _yaw_of(dir)
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	var waves: Array[Node3D] = []
	var round_one: bool = look[2] == "drop" # drops hide more than blades do: thinner, or the breather sees nothing
	for wave in 3:
		var places: Array[Transform3D] = []
		for i in 22:
			var k := sqrt((i + 0.5) / 22.0)
			var turn := i * 2.39996 + wave
			var wide := tan(HALF) * k * C.BREATH_LENGTH * (0.35 + 0.6 * fposmod(i * 0.618, 1.0))
			var at := Vector3(cos(turn) * wide, sin(turn) * wide * 0.75, -k * C.BREATH_LENGTH)
			if shape == "line":
				k = (i + 0.5) / 22.0
				wide = C.KIN_LINE_HALF * fposmod(i * 0.618, 1.0)
				at = Vector3(cos(turn) * wide, sin(turn) * wide * 0.6, -k * C.KIN_LINE)
			var aim := Quaternion(Vector3.UP, at.normalized())
			places.append(Transform3D(Basis(aim).scaled_local(Vector3.ONE * (0.18 + 0.5 * k) * (minf(look[3], 0.9) if round_one else float(look[3]))), at))
		var pieces := _swarm(element, places, (0.85 if bright else 0.55) * (0.6 if round_one else 1.0))
		pieces.scale = Vector3.ONE * 0.06
		place.add_child(pieces)
		waves.append(pieces)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in waves.size():
			tween.tween_property(waves[i], "scale", Vector3.ONE, 0.32).set_delay(0.1 * i).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property((waves[i] as MultiMeshInstance3D).material_override, "albedo_color:a", 0.0, 0.35).set_delay(0.1 * i + 0.24)
		tween.chain().tween_callback(place.queue_free))
	return place


## Terror: dark walls run out over the cone and two slanted eyes open over the caster.
static func dread(at: Vector3, dir: Vector3, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.position = at
	place.rotation.y = _yaw_of(dir)
	var fronts: Array[MeshInstance3D] = []
	for i in 4:
		var front := Wind._shape(_mesh("front"), Wind._paint(Color(0.17, 0.07, 0.27, 0.0)))
		front.scale = Vector3(0.4, 0.3, 0.4)
		place.add_child(front)
		fronts.append(front)
	var eyes := Node3D.new()
	eyes.position = Vector3(0, 2.75, 0.35)
	for side: float in [-1.0, 1.0]:
		var eye := Wind._shape(_mesh("needle"), Wind._paint(Color(1.0, 0.25, 0.3, 0.95 if bright else 0.6)))
		eye.position = Vector3(side * 0.2, 0.0, 0)
		eye.rotation = Vector3(0, 0, side * -1.15)
		eye.scale = Vector3(1.0, 0.45, 0.6)
		eyes.add_child(eye)
		var slit := Wind._shape(_mesh("needle"), Wind._paint(Color(0.05, 0.0, 0.05, 0.95)))
		slit.position = Vector3(side * 0.46, 0.06, -0.12)
		slit.scale = Vector3(0.22, 0.13, 0.2)
		eyes.add_child(slit)
	eyes.scale = Vector3(1, 0.05, 1)
	place.add_child(eyes)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in fronts.size():
			var wait := 0.13 * i
			tween.tween_property(fronts[i], "scale", Vector3(C.DREAD_LENGTH, 2.1, C.DREAD_LENGTH), 0.75).set_delay(wait).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(fronts[i].material_override, "albedo_color:a", 0.62, 0.12).set_delay(wait)
			tween.tween_property(fronts[i].material_override, "albedo_color:a", 0.0, 0.4).set_delay(wait + 0.4)
		tween.tween_property(eyes, "scale:y", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(eyes, "scale:y", 0.0, 0.18).set_delay(1.0)
		tween.chain().tween_callback(place.queue_free))
	return place


## The blood wakes: the element rises from the floor around the caster.
static func unleash(at: Vector3, element: String, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	var places: Array[Transform3D] = []
	for i in 26:
		var k := i / 25.0
		var turn := TAU * 2.0 * k
		places.append(Transform3D((Basis.from_euler(Vector3(0, -turn, 0)) * Basis(Vector3.BACK, -0.35)).scaled_local(Vector3.ONE * lerpf(0.42, 0.2, k) * float(look[3])),
			Vector3(cos(turn), 0, sin(turn)) * lerpf(0.95, 0.45, k) + Vector3(0, 2.1 * k, 0)))
	var pieces := _swarm(element, places, 0.9 if bright else 0.55)
	place.add_child(pieces)
	var ring := Node3D.new()
	var paint := Wind._paint(Color(look[1], 0.9 if bright else 0.5))
	for i in 3:
		var arc := Wind._shape(Wind._arc(), paint)
		arc.rotation.y = TAU * i / 3.0
		ring.add_child(arc)
	ring.position.y = 0.1
	ring.scale = Vector3(0.3, 1, 0.3)
	place.add_child(ring)
	pieces.scale = Vector3(1, 0.05, 1)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(pieces, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(pieces, "rotation:y", 2.6, 0.95)
		tween.tween_property(ring, "scale", Vector3(1.9, 1, 1.9), 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(paint, "albedo_color:a", 0.0, 0.45).set_delay(0.3)
		tween.tween_property(pieces.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.6)
		tween.chain().tween_callback(place.queue_free))
	return place


## A golden shell around somebody the caster has spared.
static func spared(at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var paint := Wind._paint(Color(CRAFT, 0.9))
	for row in 4:
		for i in 3:
			var arc := Wind._shape(Wind._arc(), paint)
			var out: float = [0.6, 0.72, 0.62, 0.36][row]
			arc.position.y = 0.2 + 0.55 * row
			arc.rotation.y = TAU * i / 3.0 + row * 0.5
			arc.scale = Vector3(out, 1, out)
			place.add_child(arc)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "rotation:y", 1.6, 1.0)
		tween.tween_property(paint, "albedo_color:a", 0.0, 0.45).set_delay(0.55)
		tween.chain().tween_callback(place.queue_free))
	return place


## The first smoke of a breath that has not been let out yet: it hangs at the lips.
static func smoke(element: String) -> Node3D:
	var place := Node3D.new()
	var look: Array = LOOKS.get(element, LOOKS["fire"])
	for i in 3:
		var places: Array[Transform3D] = [Transform3D(Basis(Vector3.RIGHT, -0.7).scaled_local(Vector3.ONE * 0.11 * float(look[3])), Vector3.ZERO)]
		place.add_child(_swarm(element, places, 0.8))
	return place


## Puffs one after another drift forward from the lips; called every frame.
static func drift(place: Node3D, clock: float) -> void:
	for i in place.get_child_count():
		var puff: MultiMeshInstance3D = place.get_child(i)
		var k := fposmod(clock * 0.7 + i / 3.0, 1.0)
		puff.position = Vector3(0.04 * sin(clock * 3.0 + i * 2.0), 0.05 * k, -0.24 * k)
		puff.scale = Vector3.ONE * lerpf(0.5, 1.3, k)
		(puff.material_override as StandardMaterial3D).albedo_color.a = 0.85 * sin(PI * k)
