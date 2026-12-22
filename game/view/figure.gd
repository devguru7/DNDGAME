extends Node3D
## A jointed figurine of painted wood. Presentation only: it follows the server state.

const C := preload("res://core/config.gd")
const Arena := preload("res://sim/arena.gd")

const PAINT := {"fighter": Color(0.62, 0.20, 0.16), "wizard": Color(0.17, 0.30, 0.62), "guard": Color(0.33, 0.36, 0.34),
	"rogue": Color(0.28, 0.20, 0.34), "priest": Color(0.82, 0.76, 0.60),
	"lookout": Color(0.24, 0.36, 0.22), "keeper": Color(0.10, 0.27, 0.30), "mechanic": Color(0.45, 0.33, 0.22)}
const SIZE := {"guard": 1.12, "keeper": 1.75}
const SKIN := Color(0.78, 0.60, 0.43)
const STEEL := Color(0.62, 0.66, 0.70)

var kind := ""
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var data: Dictionary = {}
var own := false
var predicted := false # the local predictor places this figure instead
var solid := true # the server has a body here

var _collider: CollisionShape3D

var _body := Node3D.new()
var _arm_left := Node3D.new()
var _arm_right := Node3D.new()
var _leg_left := Node3D.new()
var _leg_right := Node3D.new()
var _label := Label3D.new()
var _walk := 0.0
var _swing := 0.0
var _flinch := 0.0
var _windup := 0.0
var _lens: MeshInstance3D
var _cast := 0.0
var _guard := 0.0
var _bow: Node3D
var _blade: Node3D
var _mace: Node3D
var _first_person := false
var _hidden_shown := false


func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color, emission := 0.0) -> MeshInstance3D:
	var node := Arena.box_mesh(size, color, at, emission)
	parent.add_child(node)
	return node


func _joint(node: Node3D, at: Vector3) -> Node3D:
	node.position = at
	_body.add_child(node)
	return node


func build(actor_kind: String) -> void:
	kind = actor_kind
	if not own and solid:
		# Others block the predicted body here the way they do on the server.
		var body := StaticBody3D.new()
		body.collision_layer = C.LAYER_ACTOR
		body.collision_mask = 0
		_collider = CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(C.MONSTERS.get(kind, {}).get("radius", C.ACTOR_RADIUS))
		capsule.height = 1.8
		_collider.shape = capsule
		_collider.position = Vector3(0, 0.9, 0)
		body.add_child(_collider)
		add_child(body)
	var paint: Color = PAINT[kind]
	var scale_up: float = SIZE.get(kind, 1.0)
	add_child(_body)
	_body.scale = Vector3.ONE * scale_up
	for pair: Array in [[_leg_left, -0.14], [_leg_right, 0.14]]:
		var leg := _joint(pair[0], Vector3(pair[1], 0.75, 0))
		_part(leg, Vector3(0.2, 0.75, 0.22), Vector3(0, -0.375, 0), paint.darkened(0.45))
	_part(_body, Vector3(0.54, 0.68, 0.34), Vector3(0, 1.09, 0), paint)
	_part(_body, Vector3(0.3, 0.3, 0.3), Vector3(0, 1.6, 0), SKIN)
	_part(_body, Vector3(0.56, 0.08, 0.36), Vector3(0, 0.82, 0), Arena.BRASS)
	for pair: Array in [[_arm_left, -0.36], [_arm_right, 0.36]]:
		var arm := _joint(pair[0], Vector3(pair[1], 1.38, 0))
		_part(arm, Vector3(0.15, 0.62, 0.17), Vector3(0, -0.28, 0), paint.lightened(0.12))
	match kind:
		"fighter":
			_part(_arm_left, Vector3(0.1, 0.78, 0.62), Vector3(-0.13, -0.42, -0.12), Arena.BRASS)
			_part(_arm_right, Vector3(0.07, 0.07, 0.95), Vector3(0, -0.56, -0.45), STEEL)
			_part(_body, Vector3(0.34, 0.14, 0.34), Vector3(0, 1.78, 0), STEEL)
		"wizard":
			_part(_body, Vector3(0.62, 0.5, 0.44), Vector3(0, 0.62, 0), paint.darkened(0.15))
			_part(_body, Vector3(0.56, 0.05, 0.56), Vector3(0, 1.77, 0), paint.darkened(0.3))
			_part(_body, Vector3(0.24, 0.34, 0.24), Vector3(0, 1.95, 0), paint.darkened(0.3))
			_part(_arm_right, Vector3(0.06, 1.55, 0.06), Vector3(0.1, -0.35, -0.18), Arena.WOOD)
			_part(_arm_right, Vector3(0.16, 0.16, 0.16), Vector3(0.1, 0.48, -0.18), Color(0.55, 0.85, 1.0), 2.5)
		"guard":
			_part(_body, Vector3(0.64, 0.16, 0.42), Vector3(0, 1.42, 0), STEEL.darkened(0.35))
			_part(_body, Vector3(0.34, 0.2, 0.34), Vector3(0, 1.78, 0), Color(0.18, 0.2, 0.22))
			_part(_body, Vector3(0.18, 0.04, 0.02), Vector3(0, 1.62, -0.16), Color(1.0, 0.55, 0.2), 2.0)
			_part(_arm_right, Vector3(0.08, 0.08, 1.15), Vector3(0, -0.56, -0.5), Arena.WOOD)
			_part(_arm_right, Vector3(0.28, 0.28, 0.28), Vector3(0, -0.56, -1.08), STEEL.darkened(0.2))
		"lookout":
			_part(_body, Vector3(0.38, 0.22, 0.4), Vector3(0, 1.78, 0.03), paint.darkened(0.35))
			_part(_body, Vector3(0.14, 0.55, 0.12), Vector3(0.16, 1.3, 0.24), Arena.WOOD.darkened(0.3))
			for limb: Array in [[0.32, 0.35], [-0.32, -0.35]]:
				var piece := _part(_arm_left, Vector3(0.05, 0.62, 0.05), Vector3(0, -0.56 + limb[0] * 0.9, -0.2), Arena.WOOD)
				piece.rotation.x = limb[1]
		"keeper":
			_part(_body, Vector3(0.72, 0.2, 0.48), Vector3(0, 1.4, 0), Arena.BRASS.darkened(0.3))
			_part(_body, Vector3(0.36, 0.36, 0.36), Vector3(0, 1.66, 0), STEEL.darkened(0.45))
			_lens = _part(_body, Vector3(0.24, 0.24, 0.06), Vector3(0, 1.66, -0.2), Color(0.75, 0.95, 1.0), 2.5)
			_part(_body, Vector3(0.2, 0.24, 0.1), Vector3(0, 1.1, -0.22), Color(1.0, 0.8, 0.4), 1.5)
			_part(_arm_right, Vector3(0.1, 0.1, 1.2), Vector3(0, -0.56, -0.55), STEEL.darkened(0.3))
			_part(_arm_right, Vector3(0.75, 0.12, 0.12), Vector3(0, -0.56, -1.12), STEEL.darkened(0.3))
			for side: float in [-0.33, 0.33]:
				_part(_arm_right, Vector3(0.12, 0.12, 0.3), Vector3(side, -0.56, -0.98), STEEL.darkened(0.3))
		"rogue":
			_part(_body, Vector3(0.36, 0.2, 0.38), Vector3(0, 1.76, 0.03), paint.darkened(0.3))
			# The quiver across the back is how a rogue is told apart.
			var quiver := _part(_body, Vector3(0.14, 0.66, 0.14), Vector3(0.04, 1.18, 0.25), Arena.WOOD.darkened(0.25))
			quiver.rotation.z = -0.6
			for shaft: float in [-0.04, 0.04]:
				_part(quiver, Vector3(0.02, 0.2, 0.02), Vector3(shaft, 0.4, 0), Color(0.9, 0.85, 0.7))
			_bow = Node3D.new()
			_arm_left.add_child(_bow)
			_part(_bow, Vector3(0.05, 0.05, 0.3), Vector3(0, -0.56, -0.14), Arena.WOOD)
			for limb: Array in [[0.3, 0.3], [-0.3, -0.3]]:
				var piece := _part(_bow, Vector3(0.05, 0.56, 0.05), Vector3(0, -0.56 + limb[0], -0.24), Arena.WOOD)
				piece.rotation.x = limb[1]
			_part(_bow, Vector3(0.012, 1.1, 0.012), Vector3(0, -0.56, -0.16), Color(0.85, 0.85, 0.8))
			_blade = Node3D.new()
			_arm_right.add_child(_blade)
			_part(_blade, Vector3(0.06, 0.05, 0.55), Vector3(0, -0.56, -0.3), STEEL)
			_part(_blade, Vector3(0.2, 0.06, 0.05), Vector3(0, -0.56, -0.05), Arena.BRASS)
		"priest":
			_part(_body, Vector3(0.6, 0.46, 0.42), Vector3(0, 0.62, 0), paint.darkened(0.12))
			_part(_body, Vector3(0.34, 0.12, 0.34), Vector3(0, 1.79, 0), paint.darkened(0.25))
			# A lantern at the hip and a shield with the emblem.
			_part(_body, Vector3(0.14, 0.2, 0.14), Vector3(0.34, 0.74, -0.1), Color(1.0, 0.82, 0.4), 2.0)
			_part(_body, Vector3(0.18, 0.03, 0.18), Vector3(0.34, 0.86, -0.1), Arena.BRASS)
			_part(_arm_left, Vector3(0.08, 0.6, 0.5), Vector3(-0.11, -0.45, -0.1), STEEL)
			_part(_arm_left, Vector3(0.02, 0.22, 0.22), Vector3(-0.16, -0.45, -0.1), Color(1.0, 0.82, 0.4), 1.0)
			_mace = Node3D.new()
			_arm_right.add_child(_mace)
			_part(_mace, Vector3(0.06, 0.06, 0.6), Vector3(0, -0.56, -0.28), Arena.WOOD)
			_part(_mace, Vector3(0.18, 0.18, 0.18), Vector3(0, -0.56, -0.62), STEEL.darkened(0.2))
			_mace.visible = false
		"mechanic":
			_part(_body, Vector3(0.44, 0.7, 0.05), Vector3(0, 0.95, -0.2), Arena.WOOD.darkened(0.4))
			_part(_body, Vector3(0.36, 0.12, 0.36), Vector3(0, 1.78, 0), paint.darkened(0.4))
			_part(_arm_right, Vector3(0.22, 0.22, 0.06), Vector3(0, -0.56, -0.12), Arena.BRASS)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.4 * scale_up, 0)
	_label.font_size = 28
	_label.outline_size = 10
	_label.fixed_size = true # readable at any distance
	_label.pixel_size = 0.0009
	add_child(_label)


func apply(state: Dictionary) -> void:
	data = state
	target_pos = state["pos"]
	target_yaw = state["yaw"]
	if _collider != null:
		_collider.disabled = state["dead"] or state.get("captured", false) or predicted or state.get("falling", false)
	if _bow != null:
		_bow.visible = state.get("weapon", "bow") == "bow"
		_blade.visible = not _bow.visible
	if _mace != null:
		_mace.visible = state.get("react", "") == "on"
	_fade(state.get("hidden", false))
	var status := ""
	if state.get("captured", false):
		status = " · взят живым"
	elif state["dead"]:
		status = " · пал"
	elif state["dying"]:
		status = " · умирает"
	elif state["stable"]:
		status = " · без сознания"
	elif state["prone"]:
		status = " · лежит"
	elif state.get("hidden", false):
		status = " · скрыт"
	_label.text = "" if own else "%s\n%d/%d HP%s" % [state["name"], state["hp"], state["max_hp"], status]
	_label.modulate = Color(1.0, 0.72, 0.5) if C.MONSTERS.has(kind) else Color(0.85, 0.95, 1.0)


## A hidden hero is drawn faintly: the team sees them, the monsters do not.
func _fade(hidden: bool) -> void:
	if hidden == _hidden_shown:
		return
	_hidden_shown = hidden
	for mesh: Node in _body.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).transparency = 0.65 if hidden else 0.0


## Seen from the eyes: only the arms and what they hold stay.
func set_first_person(on: bool) -> void:
	if on == _first_person:
		return
	_first_person = on
	for child: Node in _body.get_children():
		if child != _arm_left and child != _arm_right:
			(child as Node3D).visible = not on
	_label.visible = not on
	# Smaller and farther from the eyes: hands at the edges, the view in the middle.
	_arm_left.position = Vector3(-0.5, 1.38, -0.55) if on else Vector3(-0.36, 1.38, 0)
	_arm_right.position = Vector3(0.5, 1.38, -0.55) if on else Vector3(0.36, 1.38, 0)
	_arm_left.scale = Vector3.ONE * (0.6 if on else 1.0)
	_arm_right.scale = _arm_left.scale


## Both hands come forward to shape a spell.
func cast() -> void:
	_cast = 0.45


## The shield or the empty hand comes up: a reaction.
func defend() -> void:
	_guard = 0.5


func swing() -> void:
	_swing = 0.35


func flinch() -> void:
	_flinch = 0.25


## The keeper's second phase is read off its cracked lens.
func set_cracked(cracked: bool) -> void:
	if _lens != null:
		_lens.material_override = Arena.material(Color(1.0, 0.35, 0.15) if cracked else Color(0.75, 0.95, 1.0), 2.5)
		_lens.rotation.z = 0.6 if cracked else 0.0


func windup(seconds: float) -> void:
	_windup = seconds


func _process(delta: float) -> void:
	if data.is_empty():
		return
	var falling: bool = data.get("falling", false)
	if not predicted:
		if falling:
			position = position.lerp(target_pos, 1.0 - exp(-delta * 2.5)) # seen dropping away
		elif position.distance_to(target_pos) > 3.0:
			position = target_pos # teleports and new epochs are not interpolated
		position = position.lerp(target_pos, 1.0 - exp(-delta * 20.0) if not falling else 0.0)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-delta * 20.0))
	var down: bool = data["dead"] or data["prone"] or data.get("captured", false)
	_body.rotation.x = lerp_angle(_body.rotation.x, -PI / 2 if down and not _first_person else 0.0, 1.0 - exp(-delta * 12.0))
	_body.rotation.z = _body.rotation.z + delta * 6.0 if falling and not _first_person else 0.0
	_body.position.y = lerpf(_body.position.y, 0.2 if down else 0.0, 1.0 - exp(-delta * 12.0))
	_walk = _walk + delta * 10.0 if data["moving"] else 0.0
	var stride := sin(_walk) * 0.65 if data["moving"] else 0.0
	_leg_left.rotation.x = stride
	_leg_right.rotation.x = -stride
	_arm_left.rotation.x = -stride * 0.6
	_swing = maxf(0.0, _swing - delta)
	_flinch = maxf(0.0, _flinch - delta)
	_windup = maxf(0.0, _windup - delta)
	var arm := stride * 0.6 + sin(Time.get_ticks_msec() * 0.002) * 0.04
	var other := -stride * 0.6
	if _first_person:
		arm += 0.45
		other += 0.45
	_cast = maxf(0.0, _cast - delta)
	_guard = maxf(0.0, _guard - delta)
	if _windup > 0.0:
		arm = 2.7 # raised weapon: the readable warning before a hit
	elif _swing > 0.0:
		var k := 1.0 - _swing / 0.35
		if kind == "rogue" and data.get("weapon", "") == "bow":
			other = 1.55 # the bow arm points, the other draws and lets go
			arm = lerpf(1.5, 0.5, minf(1.0, k * 3.0))
		elif k < 0.3:
			arm = lerpf(2.4, 0.9, k / 0.3) # the blow lands as the hit is reported
		else:
			arm = lerpf(0.9, 0.2, (k - 0.3) / 0.7)
	if _cast > 0.0:
		arm = 1.7
		other = 1.7
	if _guard > 0.0:
		other = 1.5
	_arm_left.rotation.x = other
	_arm_right.rotation.x = arm
	_body.position.z = 0.18 * (_flinch / 0.25)
