extends RefCounted
## What a warlock's magic looks like: not fire and not light, but space that gives way.
## The air bends round a beam and closes again; where it struck, the patron leaves a sign.
## Every patron has a sign and a tone of its own: a cracked bell, an open eye, an anchor.
## Nothing here decides anything: the server has already said what happened.

const C := preload("res://core/config.gd")
const Wind := preload("res://view/wind.gd")
const Surge := preload("res://view/surge.gd")
const FOLD := preload("res://view/fold.gdshader")
const GLOOM := preload("res://view/gloom.gdshader")

const TONES := {"bell": Color(0.35, 0.95, 0.78), "eye": Color(0.66, 0.42, 1.0), "anchor": Color(1.0, 0.56, 0.30)}
const DARK := Color(0.03, 0.02, 0.06)

static var _signs: Dictionary = {} # look -> mesh
static var _smoked: Shader # the darkness for eyes it does not stop: names stay readable inside


static func tone(look: String) -> Color:
	return TONES.get(look, TONES["bell"])


static func _circle(at: Vector2, radius: float, steps := 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		out.append(at + Vector2(sin(TAU * i / steps), cos(TAU * i / steps)) * radius)
	return out


static func _lines(look: String) -> Array[PackedVector2Array]:
	match look:
		"eye":
			var above := PackedVector2Array()
			var below := PackedVector2Array()
			for i in 11:
				above.append(Vector2(-0.5 + 0.1 * i, 0.3 * sin(PI * i / 10.0)))
				below.append(Vector2(-0.5 + 0.1 * i, -0.3 * sin(PI * i / 10.0)))
			return [above, below, _circle(Vector2.ZERO, 0.17), PackedVector2Array([Vector2(0, 0.13), Vector2(0, -0.13)]),
				PackedVector2Array([Vector2(-0.3, 0.34), Vector2(-0.38, 0.5)]), PackedVector2Array([Vector2(0, 0.38), Vector2(0, 0.56)]), PackedVector2Array([Vector2(0.3, 0.34), Vector2(0.38, 0.5)])]
		"anchor":
			var arms := PackedVector2Array()
			for i in 9:
				arms.append(Vector2(-0.42 * cos(PI * i / 8.0), -0.12 - 0.36 * sin(PI * i / 8.0)))
			return [_circle(Vector2(0, 0.43), 0.09, 8), PackedVector2Array([Vector2(0, 0.34), Vector2(0, -0.48)]), PackedVector2Array([Vector2(-0.24, 0.2), Vector2(0.24, 0.2)]), arms,
				PackedVector2Array([Vector2(-0.54, -0.16), Vector2(-0.42, 0.02), Vector2(-0.3, -0.18)]), PackedVector2Array([Vector2(0.54, -0.16), Vector2(0.42, 0.02), Vector2(0.3, -0.18)])]
	return [PackedVector2Array([Vector2(-0.48, -0.32), Vector2(-0.34, -0.2), Vector2(-0.28, 0.1), Vector2(-0.18, 0.33), Vector2(0, 0.4), Vector2(0.18, 0.33), Vector2(0.28, 0.1), Vector2(0.34, -0.2), Vector2(0.48, -0.32), Vector2(-0.48, -0.32)]),
		_circle(Vector2(0, 0.49), 0.08, 8), PackedVector2Array([Vector2(-0.1, -0.36), Vector2(0, -0.5), Vector2(0.1, -0.36)]), PackedVector2Array([Vector2(0.05, 0.36), Vector2(-0.04, 0.14), Vector2(0.08, -0.02), Vector2(0.0, -0.18)])]


## The patron's sign as flat strokes about a metre across, facing +Z.
static func _sign_mesh(look: String) -> Mesh:
	if not _signs.has(look):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.BACK)
		for line in _lines(look):
			for i in line.size() - 1:
				var along := (line[i + 1] - line[i]).normalized() * 0.03
				var wide := Vector2(-along.y, along.x)
				var a := line[i] - along
				var b := line[i + 1] + along
				for corner: Vector2 in [a - wide, a + wide, b + wide, a - wide, b + wide, b - wide]:
					tool.add_vertex(Vector3(corner.x, corner.y, 0))
		_signs[look] = tool.commit()
	return _signs[look]


static func emblem(look: String, size: float, strength := 0.95) -> MeshInstance3D:
	var node := Wind._shape(_sign_mesh(look), Wind._paint(Color(tone(look).lightened(0.25), strength)))
	node.scale = Vector3.ONE * size
	return node


## A ball in which the picture behind is bent. "strength" is a shader parameter to fade.
static func fold(radius: float, look: String, power := 0.09) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 20
	ball.rings = 10
	return Wind._shape(ball, _bent(look, power))


static func _bent(look: String, power: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLD
	mat.set_shader_parameter("tint", tone(look))
	mat.set_shader_parameter("power", power)
	mat.set_shader_parameter("strength", 1.0)
	return mat


static func _aimed(from: Vector3, to: Vector3) -> Transform3D:
	var dir := (to - from).normalized() if from.distance_to(to) > 0.05 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT), from)


## It opens from the hand: seen from the eyes of the caster it must not fill the screen.
static func _rod(length: float, radius: float, mat: Material) -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.top_radius = radius * 0.12 # after the turn this end is at the hand
	tube.bottom_radius = radius
	tube.height = length
	tube.radial_segments = 10
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	var node := Wind._shape(tube, mat)
	node.rotation.x = PI / 2
	node.position.z = -length / 2.0
	return node


## The air is torn along the whole way at once and closes from the hand outward; the signs
## of the patron run ahead. shot tells one beam of a volley from the next: they part a little.
static func beam(from: Vector3, to: Vector3, look: String, shot: int, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.transform = _aimed(from, to)
	var length := maxf(0.1, from.distance_to(to))
	var bent := _bent(look, 0.05)
	place.add_child(_rod(length, 0.17, bent))
	var core := Wind._paint(Color(DARK, 0.95))
	place.add_child(_rod(length, 0.035, core))
	var skin := Wind._paint(Color(tone(look), 0.55 if bright else 0.32))
	place.add_child(_rod(length, 0.062, skin))
	var runners: Array[MeshInstance3D] = []
	for i in 3:
		var mark := emblem(look, 0.34 - 0.07 * i)
		mark.rotation.z = 0.5 * i + 0.8 * shot
		place.add_child(mark)
		runners.append(mark)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in runners.size():
			tween.tween_property(runners[i], "position:z", -length, clampf(length / 46.0, 0.08, 0.5)).from(0.0).set_delay(0.03 * i)
			tween.tween_property(runners[i].material_override, "albedo_color:a", 0.0, 0.16).set_delay(clampf(length / 46.0, 0.08, 0.5))
		tween.tween_property(core, "albedo_color:a", 0.0, 0.3).set_delay(0.1)
		tween.tween_property(skin, "albedo_color:a", 0.0, 0.34).set_delay(0.06)
		tween.tween_method(func(k: float) -> void: bent.set_shader_parameter("strength", k), 1.0, 0.0, 0.42)
		tween.chain().tween_callback(place.queue_free))
	return place


## Where a beam lands the space caves in, springs back and shows whose it was.
static func strike(at: Vector3, from: Vector3, look: String, bright: bool, size := 1.0) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var hole := fold(0.62 * size, look, 0.16)
	place.add_child(hole)
	var mark := emblem(look, 0.72 * size, 0.95 if bright else 0.6)
	var flat := Vector3(from.x - at.x, 0, from.z - at.z)
	if flat.length() > 0.05:
		mark.rotation.y = atan2(flat.x, flat.z)
	place.add_child(mark)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(hole, "scale", Vector3.ONE, 0.16).from(Vector3.ONE * 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_method(func(k: float) -> void: (hole.material_override as ShaderMaterial).set_shader_parameter("strength", k), 1.0, 0.0, 0.32).set_delay(0.1)
		tween.tween_property(mark, "scale", Vector3.ONE * 1.05 * size, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.26).set_delay(0.18)
		tween.chain().tween_callback(place.queue_free))
	return place


## A ray of fire: thin, straight, and it burns out behind itself.
static func ray(from: Vector3, to: Vector3, look: String, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.transform = _aimed(from, to)
	var length := maxf(0.1, from.distance_to(to))
	var hot := Wind._paint(Color(1.0, 0.86, 0.5, 0.95 if bright else 0.6))
	var glow := Wind._paint(Color(1.0, 0.36, 0.08, 0.42 if bright else 0.24))
	place.add_child(_rod(length, 0.03, hot))
	place.add_child(_rod(length, 0.085, glow))
	var mark := emblem(look, 0.3)
	(mark.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.7, 0.3, 0.9)
	place.add_child(mark)
	place.ready.connect(func() -> void:
		place.get_parent().add_child(Surge.splash(to, "fire", 0.42, bright, 12))
		var tween := place.create_tween().set_parallel()
		tween.tween_property(mark, "position:z", -length, 0.14)
		tween.tween_property(hot, "albedo_color:a", 0.0, 0.26).set_delay(0.06)
		tween.tween_property(glow, "albedo_color:a", 0.0, 0.34).set_delay(0.06)
		tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.12).set_delay(0.14)
		tween.chain().tween_callback(place.queue_free))
	return place


## Repelling Blast: the space in front of the victim unfolds and pushes.
static func ripple(at: Vector3, from: Vector3, look: String) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var flat := Vector3(from.x - at.x, 0, from.z - at.z)
	place.rotation.y = atan2(-flat.x, -flat.z) # -Z looks where it is thrown from
	var paint := Wind._paint(Color(tone(look), 0.8))
	for i in 3:
		var arc := Wind._shape(Wind._arc(), paint)
		arc.position = Vector3(0, 0.35 + 0.5 * i, 0)
		arc.scale = Vector3(0.6, 1, 0.6)
		place.add_child(arc)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for arc in place.get_children():
			tween.tween_property(arc, "scale", Vector3(1.5, 1, 1.5), 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(paint, "albedo_color:a", 0.0, 0.3).set_delay(0.12)
		tween.chain().tween_callback(place.queue_free))
	return place


## The curse hangs over whoever bears it: the sign, and its shadow behind.
static func curse(look: String, own: bool) -> Node3D:
	var place := Node3D.new()
	var size := 0.62 if own else 0.42
	place.add_child(emblem(look, size))
	var shadow := Wind._shape(_sign_mesh(look), Wind._paint(Color(DARK, 0.8)))
	shadow.scale = Vector3.ONE * size * 1.12
	shadow.position.z = -0.03
	place.add_child(shadow)
	return place


## A ball of darkness, solid for everybody but the one whose eyes it does not stop.
static func gloom(center: Vector3, look: String, clear: bool) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = C.GLOOM_RADIUS
	ball.height = C.GLOOM_RADIUS * 2.0
	ball.radial_segments = 40
	ball.rings = 20
	var mat := ShaderMaterial.new()
	if clear and _smoked == null:
		_smoked = Shader.new()
		_smoked.code = GLOOM.code.replace("depth_draw_always", "depth_draw_never")
	mat.shader = _smoked if clear else GLOOM
	mat.set_shader_parameter("tint", tone(look))
	mat.set_shader_parameter("clear", 1.0 if clear else 0.0)
	var node := Wind._shape(ball, mat)
	node.position = center
	node.scale = Vector3.ONE * 0.1
	node.ready.connect(func() -> void: node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))
	return node


## A voice nobody else hears: rings go from the lips to the ears, then the sign lies on the brow.
static func whisper(from: Vector3, to: Vector3, look: String, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.transform = _aimed(from, to)
	var length := maxf(0.1, from.distance_to(to))
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in 5:
			var ball := fold(0.16 + 0.05 * i, look, 0.08)
			place.add_child(ball)
			ball.visible = false
			tween.tween_callback(ball.show).set_delay(0.09 * i)
			tween.tween_property(ball, "position:z", -length, 0.38).set_delay(0.09 * i).set_trans(Tween.TRANS_SINE)
			tween.tween_method(func(k: float) -> void: (ball.material_override as ShaderMaterial).set_shader_parameter("strength", k), 1.0, 0.0, 0.14).set_delay(0.09 * i + 0.3)
		var mark := emblem(look, 0.1, 0.95 if bright else 0.6)
		mark.position.z = -length + 0.35
		place.add_child(mark)
		tween.tween_property(mark, "scale", Vector3.ONE * 0.8, 0.3).set_delay(0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.85)
		tween.chain().tween_callback(place.queue_free))
	return place


## Hold Person: signs close in from all sides and the air stands still around the body.
static func grasp(at: Vector3, radius: float, tall: float, look: String) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var ring := Node3D.new()
	place.add_child(ring)
	var still := fold(tall * 0.62, look, 0.07)
	still.position.y = tall * 0.5
	place.add_child(still)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in 6:
			var turn := TAU * i / 6.0
			var out := Vector3(sin(turn), 0, cos(turn))
			var mark := emblem(look, 0.5)
			mark.position = out * (radius + 1.9) + Vector3(0, tall * (0.3 if i % 2 == 0 else 0.7), 0)
			mark.rotation.y = turn
			ring.add_child(mark)
			tween.tween_property(mark, "position", out * (radius + 0.12) + Vector3(0, mark.position.y, 0), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.5).set_delay(0.55)
		tween.tween_property(ring, "rotation:y", 0.9, 1.0)
		tween.tween_property(still, "scale", Vector3.ONE, 0.34).from(Vector3.ONE * 1.5)
		tween.tween_method(func(k: float) -> void: (still.material_override as ShaderMaterial).set_shader_parameter("strength", k), 1.0, 0.0, 0.5).set_delay(0.4)
		tween.chain().tween_callback(place.queue_free))
	return place


## The blade steps out of a fold in the air at the hand.
static func forge(at: Vector3, look: String) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var hole := fold(0.36, look, 0.14)
	place.add_child(hole)
	for i in 2:
		var mark := emblem(look, 0.42)
		mark.rotation.y = PI / 2 * i
		place.add_child(mark)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "rotation:y", 3.0, 0.6)
		tween.tween_property(hole, "scale", Vector3.ONE * 0.1, 0.5).from(Vector3.ONE * 1.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		for mark: MeshInstance3D in place.get_children().slice(1):
			tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.3)
		tween.chain().tween_callback(place.queue_free))
	return place


## The patron pays: its sign rises through the warlock from the floor.
static func boon(at: Vector3, look: String, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.position = at
	var paint := Wind._paint(Color(tone(look), 0.9 if bright else 0.5))
	for i in 3:
		var arc := Wind._shape(Wind._arc(), paint)
		arc.scale = Vector3(0.7, 1, 0.7)
		arc.rotation.y = TAU * i / 3.0
		place.add_child(arc)
	var mark := emblem(look, 0.9, 0.8 if bright else 0.5)
	mark.rotation.x = -PI / 2
	place.add_child(mark)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "position:y", at.y + 1.9, 0.8).from(at.y + 0.08).set_trans(Tween.TRANS_SINE)
		tween.tween_property(place, "rotation:y", 1.6, 0.8)
		tween.tween_property(paint, "albedo_color:a", 0.0, 0.35).set_delay(0.45)
		tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.35).set_delay(0.45)
		tween.chain().tween_callback(place.queue_free))
	return place


## The circle of the rite on the floor, for as long as the minute lasts.
static func circle(look: String) -> Node3D:
	var place := Node3D.new()
	var paint := Wind._paint(Color(tone(look), 0.75))
	for i in 3:
		var arc := Wind._shape(Wind._arc(), paint)
		arc.scale = Vector3(1.25, 1, 1.25)
		arc.rotation.y = TAU * i / 3.0
		place.add_child(arc)
	for i in 5:
		var turn := TAU * i / 5.0
		var mark := emblem(look, 0.34, 0.85)
		mark.position = Vector3(sin(turn), 0, cos(turn)) * 0.95
		mark.rotation = Vector3(-PI / 2, turn, 0)
		place.add_child(mark)
	return place
