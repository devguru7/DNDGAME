extends RefCounted
## What the paladin's art looks like: light on steel. A gleam that runs from the hilt to
## the point when a smite is confirmed, a steady glow of a hallowed blade, rays over a
## struck foe, a ring of candle light where the aura ends. Nothing here decides anything:
## the server has already said what happened.

const Arena := preload("res://sim/arena.gd")

const LIGHT := Color(1.0, 0.86, 0.46)
const TONES := {"divine": Color(1.0, 0.86, 0.46), "searing": Color(1.0, 0.5, 0.18), "shining": Color(0.78, 0.95, 1.0)}
const HILT := 0.14 # the blade begins here, measured along it from the hand
const POINT := 0.98
const BLADE := Vector3(0.2, 0.03, -1.0) # where it points from the hand, as it was carved

static var _spike_mesh: ArrayMesh


static func paint(color: Color) -> StandardMaterial3D:
	var mat := Arena.material(color, 0.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## A long four-sided splinter from the origin to one metre along -Z.
static func _spike() -> ArrayMesh:
	if _spike_mesh == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		var waist := [Vector3(0.5, 0, -0.25), Vector3(0, 0.5, -0.25), Vector3(-0.5, 0, -0.25), Vector3(0, -0.5, -0.25)]
		for i in 4:
			for corner: Vector3 in [Vector3.ZERO, waist[i], waist[(i + 1) % 4], waist[i], Vector3(0, 0, -1), waist[(i + 1) % 4]]:
				tool.add_vertex(corner)
		_spike_mesh = tool.commit()
	return _spike_mesh


static func _shape(mat: Material, width: float, length: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _spike()
	node.material_override = mat
	node.scale = Vector3(width, width, length)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The glow that lies on a hallowed blade; it hangs on the hand that holds the sword.
static func glow() -> Node3D:
	var place := Node3D.new()
	place.basis = Basis.looking_at(BLADE.normalized())
	var sheath := _shape(paint(Color(LIGHT, 0.34)), 0.17, POINT - HILT + 0.07)
	sheath.position = Vector3(0, 0, -HILT)
	place.add_child(sheath)
	return place


## A confirmed smite: the light runs along the blade to its point and is gone. The node
## belongs to the hand, so it follows the blow; it needs `run()` once it is in the tree.
static func gleam(kind: String) -> Node3D:
	var place := Node3D.new()
	place.basis = Basis.looking_at(BLADE.normalized())
	var tone: Color = TONES.get(kind, LIGHT)
	for part: Array in [[Color(tone, 0.55), 0.22, 0.5], [Color(1, 1, 0.94, 0.95), 0.09, 0.42]]:
		var node := _shape(paint(part[0]), part[1], part[2])
		node.position = Vector3(0, 0, -HILT)
		place.add_child(node)
	return place


static func run(place: Node3D) -> void:
	var tween := place.create_tween().set_parallel()
	for node: MeshInstance3D in place.get_children():
		tween.tween_property(node, "position:z", -(POINT - 0.3), 0.2).set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "scale:z", 0.62, 0.2)
		tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.22).set_delay(0.16)
	tween.chain().tween_callback(place.queue_free)


## A star that opens where the blade came in, facing the one who struck, and a shaft of
## light from above; more rays for a critical one. from: where the blow came from.
static func burst(at: Vector3, from: Vector3, radius: float, kind: String, strong: bool) -> Node3D:
	var place := Node3D.new()
	var towards := Vector3(from.x - at.x, 0, from.z - at.z)
	towards = towards.normalized() if towards.length() > 0.05 else Vector3.BACK
	place.position = at + towards * (radius + 0.12)
	place.basis = Basis.looking_at(-towards)
	var tone: Color = TONES.get(kind, LIGHT)
	var many := 12 if strong else 8
	for i in many:
		var long := i % 2 == 0
		var turn := TAU * i / many + 0.2
		var ray := _shape(paint(Color(tone if long else tone.lerp(Color.WHITE, 0.6), 0.9)), 1, 1)
		ray.basis = Basis.looking_at(Vector3(cos(turn), sin(turn), 0.25), Vector3.BACK).scaled_local(Vector3(0.05, 0.05, 0.34 if long else 0.2))
		place.add_child(ray)
	var shaft := _shape(paint(Color(tone, 0.4)), 1, 1)
	shaft.basis = Basis.looking_at(Vector3.DOWN, Vector3.BACK).scaled_local(Vector3(0.24, 0.24, 1.9 if strong else 1.45))
	shaft.position = Vector3(0, 1.5 if strong else 1.1, -radius)
	place.add_child(shaft)
	return place


static func spread(place: Node3D, reach := 1.0) -> void:
	place.scale = Vector3.ONE * 0.5
	var tween := place.create_tween().set_parallel()
	tween.tween_property(place, "scale", Vector3.ONE * 2.1 * reach, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for node: MeshInstance3D in place.get_children():
		tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.16)
	tween.chain().tween_callback(place.queue_free)


## Warmth that passes from a hand into a body: small lights rising around it.
static func warmth(at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.position = at
	for i in 7:
		var mote := _shape(paint(Color(LIGHT, 0.85)), 0.035, 0.22)
		mote.basis = Basis.looking_at(Vector3.UP, Vector3.BACK).scaled_local(Vector3(0.035, 0.035, 0.22))
		mote.position = Vector3(0.42, 0.1 * (i % 3), 0).rotated(Vector3.UP, TAU * i / 7.0)
		place.add_child(mote)
	return place


static func rise(place: Node3D) -> void:
	var tween := place.create_tween().set_parallel()
	tween.tween_property(place, "position:y", place.position.y + 1.1, 0.8)
	tween.tween_property(place, "rotation:y", 1.2, 0.8)
	for node: MeshInstance3D in place.get_children():
		tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.45).set_delay(0.35)
	tween.chain().tween_callback(place.queue_free)


## Tongues of fire around a body that a searing smite has lit.
static func flames(radius: float) -> Node3D:
	var place := Node3D.new()
	for i in 6:
		var tongue := _shape(paint(Color(1.0, 0.5 + 0.06 * (i % 3), 0.15, 0.8)), 0.13, 0.5)
		tongue.basis = Basis.looking_at(Vector3.UP, Vector3.BACK).scaled_local(Vector3(0.13, 0.13, 0.5))
		tongue.position = Vector3(radius * 0.95, 0.2 + 0.42 * (i % 3), 0).rotated(Vector3.UP, TAU * i / 6.0)
		place.add_child(tongue)
	return place


static func flicker(place: Node3D) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for i in place.get_child_count():
		var tongue: Node3D = place.get_child(i)
		tongue.scale = Vector3(0.13, 0.13, 0.42 + 0.16 * sin(now * 11.0 + i * 1.9))


## The edge of the aura on the floor: short dashes, so that it never hides the ground.
static func ring(radius: float) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for i in 24:
		var from := TAU * i / 24.0
		var to := from + TAU / 24.0 * 0.45
		var a := Vector3(cos(from), 0, sin(from))
		var b := Vector3(cos(to), 0, sin(to))
		var middle := Vector3(cos((from + to) / 2), 0, sin((from + to) / 2))
		for corner: Vector3 in [a * radius, middle * (radius + 0.035), b * radius, a * radius, b * radius, middle * (radius - 0.035)]:
			tool.add_vertex(corner)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = paint(Color(LIGHT, 0.5))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
