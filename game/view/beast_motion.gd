extends RefCounted
## Moves a figure on four legs: the same calls as motion.gd, so a figure does not care
## which one it has. The lengths of the legs are read from the model itself. Presentation
## only: the server knows a beast as a capsule.
##
## In the plane of a leg a point is Vector2(forward, up); a positive turn about X carries
## the end of a hanging limb forward and lifts the head.

const Map := preload("res://core/map.gd")

## reach: how far a planted paw travels from its place each way; stride: metres of one cycle
## at rest and more for every m/s; lift: height of a step; bound: at this speed it gallops;
## knees: the front legs bend forward, and the long hind foot hardly turns.
const GAIT := {
	"wolf": {"reach": 0.27, "stride": [0.75, 0.29, 2.6], "lift": 0.13, "bound": 5.0, "bob": 0.05},
	"bear": {"reach": 0.27, "stride": [0.85, 0.2, 1.9], "lift": 0.13, "bound": 7.0, "bob": 0.045},
	"hound": {"reach": 0.23, "stride": [0.65, 0.29, 2.3], "lift": 0.12, "bound": 4.6, "bob": 0.045},
	"cat": {"reach": 0.1, "stride": [0.3, 0.14, 1.15], "lift": 0.05, "bound": 4.6, "bob": 0.025},
	"rat": {"reach": 0.05, "stride": [0.16, 0.1, 0.6], "lift": 0.025, "bound": 3.4, "bob": 0.02},
	"steed": {"reach": 0.36, "stride": [1.3, 0.25, 4.0], "lift": 0.2, "bound": 7.4, "bob": 0.05, "knees": true},
}
## When each paw leaves the ground, as shares of a cycle: walking, trotting, galloping.
const ORDER := {"LeftLeg": [0.0, 0.0, 0.0], "RightLeg": [0.5, 0.5, 0.13], "LeftArm": [0.25, 0.5, 0.48], "RightArm": [0.75, 1.0, 0.62]}
const LEGS := {"LeftArm": ["LeftArm", "LeftForearm", "LeftHand"], "RightArm": ["RightArm", "RightForearm", "RightHand"],
	"LeftLeg": ["LeftLeg", "LeftShin", "LeftFoot"], "RightLeg": ["RightLeg", "RightShin", "RightFoot"]}

## [time, {joint: turn}] like in motion.gd. "At" moves the whole body (in its own heights:
## right, up, forward); a hand names where the paw goes from its place on the ground:
## forward, up and the turn of the paw itself.
const CLIPS := {
	"bite": [[0.0, {"At": Vector3(0, 0.03, 0.05), "Head": Vector3(0.35, 0.25, 0), "Jaw": Vector3(-0.8, 0, 0), "Torso": Vector3(0.12, 0, 0)}],
		[0.09, {"At": Vector3(0, -0.04, 0.42), "Head": Vector3(-0.2, -0.05, 0.25), "Jaw": Vector3(-0.75, 0, 0), "Torso": Vector3(-0.12, 0, 0)}],
		[0.15, {"At": Vector3(0, -0.06, 0.4), "Head": Vector3(-0.35, -0.3, 0.4), "Jaw": Vector3(-0.05, 0, 0), "Torso": Vector3(-0.12, 0, 0)}],
		[0.24, {"At": Vector3(0, -0.05, 0.28), "Head": Vector3(-0.3, 0.35, -0.35), "Jaw": Vector3(-0.05, 0, 0)}],
		[0.5, {}]],
	"claw": [[0.0, {"At": Vector3(0, 0.06, 0.05), "Hips": Vector3(0.35, -0.25, 0), "Torso": Vector3(0.1, -0.2, 0), "RightHand": Vector3(0.35, 1.05, 0.9), "Head": Vector3(-0.25, 0.3, 0), "Jaw": Vector3(-0.5, 0, 0)}],
		[0.1, {"At": Vector3(0, 0.05, 0.3), "Hips": Vector3(0.3, 0.2, 0), "Torso": Vector3(-0.05, 0.25, 0), "RightHand": Vector3(0.85, 0.55, 0.2), "Head": Vector3(-0.2, -0.2, 0), "Jaw": Vector3(-0.5, 0, 0)}],
		[0.2, {"At": Vector3(0, 0.0, 0.26), "Hips": Vector3(0.12, 0.3, 0), "RightHand": Vector3(0.55, 0.1, -0.2), "Head": Vector3(-0.15, -0.2, 0), "Jaw": Vector3(-0.2, 0, 0)}],
		[0.42, {}]],
	"claw_left": [[0.0, {"At": Vector3(0, 0.06, 0.15), "Hips": Vector3(0.35, 0.25, 0), "Torso": Vector3(0.1, 0.2, 0), "LeftHand": Vector3(0.35, 1.05, 0.9), "Head": Vector3(-0.25, -0.3, 0), "Jaw": Vector3(-0.5, 0, 0)}],
		[0.1, {"At": Vector3(0, 0.05, 0.34), "Hips": Vector3(0.3, -0.2, 0), "Torso": Vector3(-0.05, -0.25, 0), "LeftHand": Vector3(0.85, 0.55, 0.2), "Head": Vector3(-0.2, 0.2, 0), "Jaw": Vector3(-0.5, 0, 0)}],
		[0.2, {"At": Vector3(0, 0.0, 0.26), "Hips": Vector3(0.12, -0.3, 0), "LeftHand": Vector3(0.55, 0.1, -0.2), "Head": Vector3(-0.15, 0.2, 0), "Jaw": Vector3(-0.2, 0, 0)}],
		[0.48, {}]],
	"scratch": [[0.0, {"At": Vector3(0, 0.1, 0.0), "Hips": Vector3(0.5, 0, 0), "RightHand": Vector3(0.45, 1.3, 1.0), "Head": Vector3(-0.35, 0, 0)}],
		[0.08, {"At": Vector3(0, 0.1, 0.3), "Hips": Vector3(0.4, 0, 0), "RightHand": Vector3(1.0, 1.0, 0.4), "Head": Vector3(-0.3, 0, 0)}],
		[0.17, {"At": Vector3(0, 0.05, 0.2), "Hips": Vector3(0.25, 0, 0), "RightHand": Vector3(0.7, 0.4, 0.0), "Head": Vector3(-0.2, 0, 0)}],
		[0.4, {}]],
	"howl": [[0.0, {}], [0.16, {"Hips": Vector3(0.14, 0, 0), "Head": Vector3(0.75, 0, 0), "Jaw": Vector3(-0.4, 0, 0), "Tail": Vector3(-0.3, 0, 0)}],
		[0.65, {"Hips": Vector3(0.16, 0, 0), "Head": Vector3(0.85, 0, 0), "Jaw": Vector3(-0.45, 0, 0), "Tail": Vector3(-0.35, 0, 0)}],
		[1.0, {}]],
	"bark": [[0.0, {}], [0.07, {"At": Vector3(0, 0.05, 0.06), "Head": Vector3(0.35, 0, 0), "Jaw": Vector3(-0.6, 0, 0)}], [0.14, {"Head": Vector3(0.12, 0, 0), "Jaw": Vector3(-0.05, 0, 0)}],
		[0.26, {"At": Vector3(0, 0.05, 0.06), "Head": Vector3(0.38, 0, 0), "Jaw": Vector3(-0.65, 0, 0)}], [0.34, {"Head": Vector3(0.12, 0, 0), "Jaw": Vector3(-0.05, 0, 0)}], [0.55, {}]],
	"arrive": [[0.0, {"At": Vector3(0, -0.22, 0), "Head": Vector3(-0.6, 0, 0), "Torso": Vector3(-0.15, 0, 0)}],
		[0.14, {"At": Vector3(0, -0.02, 0), "Hips": Vector3(0, 0, 0.22), "Head": Vector3(-0.1, 0.35, -0.3), "Tail": Vector3(0.2, 0.7, 0)}],
		[0.24, {"Hips": Vector3(0, 0, -0.22), "Head": Vector3(-0.05, -0.35, 0.3), "Tail": Vector3(0.2, -0.7, 0)}],
		[0.34, {"Hips": Vector3(0, 0, 0.15), "Head": Vector3(0, 0.2, -0.2), "Tail": Vector3(0.1, 0.5, 0)}],
		[0.6, {}]],
	"nod": [[0.0, {}], [0.2, {"Head": Vector3(-0.35, 0.1, 0.12)}], [0.45, {"Head": Vector3(0.2, -0.1, -0.15), "Jaw": Vector3(-0.3, 0, 0)}], [0.7, {"Head": Vector3(-0.2, 0, 0)}], [1.0, {}]],
	"flinch": [[0.0, {"At": Vector3(0, -0.05, -0.12), "Hips": Vector3(0.1, 0.18, 0), "Head": Vector3(0.3, -0.25, 0.2), "Jaw": Vector3(-0.4, 0, 0)}], [0.12, {"At": Vector3(0, -0.04, -0.08), "Head": Vector3(0.2, -0.15, 0.1)}], [0.34, {}]],
}
const HOLD := {
	"work": {"Head": Vector3(-0.75, 0, 0), "Torso": Vector3(-0.12, 0, 0)},
	"down": {"Head": Vector3(-0.35, 0.2, 0), "Tail": Vector3(0.3, 0, 0), "Jaw": Vector3(-0.2, 0, 0)},
	"sneak": {"Head": Vector3(-0.3, 0, 0), "Tail": Vector3(0.25, 0, 0)},
}

var joints: Dictionary = {}
var kind := ""
var jointed := false
var on_map := true
var first_person := false
var dazed := false
var angry := false # no beast rages; the names are shared with motion.gd
var focus := false
var bowed := false # its rider looks over its head

var _clip := ""
var _clip_at := 0.0
var _flinch_at := 1.0
var _phase := 0.0
var _going := 0.0
var _speed := 0.0
var _heading := 0.0
var _last := Vector3.INF
var _last_yaw := 0.0
var _clock := randf() * 10.0
var _turns: Dictionary = {}
var _rest: Dictionary = {} # joint -> where it is when nothing is turned, from the root
var _tall := 0.6 # from the ground to the shoulder
var _back := 0.8 # between the shoulders and the hips
var _slope := 0.0
var _rise := 0.0
var _low := 0.0


func setup(figure_kind: String, parts: Dictionary, carved: bool) -> void:
	kind = figure_kind
	joints = parts
	jointed = carved
	for name: String in joints:
		_turns[name] = Vector3.ZERO
		if name == "root":
			continue
		var at := Vector3.ZERO
		var node: Node = joints[name]
		while node in joints.values() and node != joints.get("root"):
			at += (node as Node3D).position
			node = node.get_parent()
		_rest[name] = at
	_turns["At"] = Vector3.ZERO
	for paw: String in ["LeftHand", "RightHand"]:
		_turns[paw] = Vector3.ZERO
	_tall = _rest["LeftArm"].y
	_back = _rest["LeftLeg"].z - _rest["LeftArm"].z


func play(clip: String) -> void:
	_clip = clip
	_clip_at = 0.0


func hit() -> void:
	_flinch_at = 0.0


func playing() -> String:
	return _clip


func _lay(pose: Dictionary, clip: String, at: float) -> bool:
	var frames: Array = CLIPS[clip]
	for i in range(1, frames.size()):
		if at >= frames[i][0]:
			continue
		var k := smoothstep(0.0, 1.0, (at - frames[i - 1][0]) / (frames[i][0] - frames[i - 1][0]))
		for name: String in frames[i - 1][1].keys() + frames[i][1].keys():
			var base: Vector3 = pose.get(name, Vector3.ZERO)
			pose[name] = (frames[i - 1][1].get(name, base) as Vector3).lerp(frames[i][1].get(name, base), k)
		return true
	return false


func _add(pose: Dictionary, name: String, turn: Vector3) -> void:
	pose[name] = (pose.get(name, Vector3.ZERO) as Vector3) + turn


func step(delta: float, at: Vector3, yaw: float, hold: String, scale_up: float) -> void:
	var gait: Dictionary = GAIT[kind]
	_clock += delta
	if _last == Vector3.INF or _last.distance_to(at) > 1.5:
		_last = at
		_last_yaw = yaw
	var moved := Vector3(at.x - _last.x, 0, at.z - _last.z) / scale_up
	var turned := absf(angle_difference(_last_yaw, yaw))
	_last = at
	_last_yaw = yaw
	var lying := hold == "down"
	var pace := moved.length() / maxf(delta, 0.0001)
	_speed = lerpf(_speed, minf(pace, 12.0), 1.0 - exp(-delta * 12.0))
	_going = move_toward(_going, 1.0 if _speed > 0.3 and not lying else 0.0, delta * 6.0)
	if pace > 0.35:
		var local := moved.rotated(Vector3.UP, -yaw)
		_heading = lerp_angle(_heading, atan2(-local.x, -local.z), 1.0 - exp(-delta * 10.0))
	# A beast turns its whole length towards where it runs and keeps its eyes on the aim.
	var back := absf(_heading) > 1.9
	var aside := clampf(angle_difference(PI, _heading) if back else _heading, -1.25, 1.25) * _going
	var stride := clampf(gait["stride"][0] + _speed * float(gait["stride"][1]), gait["stride"][0], gait["stride"][2])
	_phase = fposmod(_phase + moved.length() / stride * (-1.0 if back else 1.0) + (turned * 0.3 if _going < 0.3 else 0.0), 1.0)
	var bound := smoothstep(float(gait["bound"]) - 0.8, float(gait["bound"]) + 0.3, _speed) * _going
	var beat := sin(_phase * TAU)

	var pose := {}
	var breath := sin(_clock * 2.1)
	_add(pose, "Hips", Vector3(0.11 * bound * beat, aside, 0.03 * _going * (1.0 - bound) * beat))
	_add(pose, "Torso", Vector3(0.008 * breath - 0.26 * bound * sin(_phase * TAU + 0.5), 0.07 * _going * (1.0 - bound) * beat, 0))
	_add(pose, "Head", Vector3(0.014 * breath + 0.1 * bound * beat - 0.12 * bound - (0.16 if kind == "bear" else 0.05) * _going, -aside * 0.75, 0))
	if _going < 0.1 and not lying:
		_add(pose, "Head", Vector3(0.05 * sin(_clock * 0.7), 0.3 * sin(_clock * 0.45) * maxf(0.0, sin(_clock * 0.21)), 0))
	_add(pose, "Tail", Vector3((-0.55 if kind == "wolf" else -0.2) * bound, 0.2 * sin(_clock * (1.7 if _going < 0.5 else 6.0)) if kind != "hound" else 0.5 * sin(_clock * 9.0) * (1.0 - bound), 0)) # a dog wags its tail
	_add(pose, "TailTip", Vector3(-0.25 * bound + 0.1 * breath, 0.3 * sin(_clock * (1.7 if _going < 0.5 else 6.0) - 0.8), 0))
	_add(pose, "At", Vector3(0, float(gait["bob"]) * _going * (absf(sin(_phase * TAU)) if bound < 0.5 else cos(_phase * TAU) + 0.4), 0))
	for name: String in HOLD.get(hold, {}):
		_add(pose, name, HOLD[hold][name])
	if hold == "work": # teeth at a rope
		_add(pose, "Head", Vector3(0.1 * sin(_clock * 9.0), 0.25 * sin(_clock * 13.0), 0.2 * sin(_clock * 7.0)))
		_add(pose, "Jaw", Vector3(-0.25 - 0.25 * sin(_clock * 11.0), 0, 0))
	if bowed: # out of the eyes of whoever sits behind the horns
		_add(pose, "Head", Vector3(-0.55, 0, 0))
	if dazed and not lying:
		_add(pose, "Head", Vector3(-0.5 + 0.1 * sin(_clock * 2.0), 0, 0.25 * sin(_clock * 1.3)))
		_add(pose, "Hips", Vector3(0, 0, 0.06 * sin(_clock * 1.3)))
	var fast := false
	if _clip != "":
		_clip_at += delta
		fast = true
		if not CLIPS.has(_clip) or not _lay(pose, _clip, _clip_at):
			_clip = ""
	if _flinch_at < 1.0:
		_flinch_at += delta
		_lay(pose, "flinch", _flinch_at)
		fast = true
	var ease := 1.0 - exp(-delta * (42.0 if fast else 16.0))
	for name: String in _turns:
		_turns[name] = (_turns[name] as Vector3).lerp(pose.get(name, Vector3.ZERO), ease)
	_stand(delta, at, yaw, stride, bound, turned / maxf(delta, 0.0001), lying, hold == "sneak", scale_up)


func _flat(at: Vector3) -> Vector2:
	return Vector2(-at.z, at.y)


## Places the body and bends every leg so that its paw is where the step wants it.
func _stand(delta: float, at: Vector3, yaw: float, stride: float, bound: float, spin: float, lying: bool, sneaking: bool, scale_up: float) -> void:
	var gait: Dictionary = GAIT[kind]
	var ease := 1.0 - exp(-delta * 14.0)
	var facing: float = yaw + _turns["Hips"].y
	var ground := {}
	for leg: String in LEGS:
		var place: Vector3 = _rest[LEGS[leg][2]]
		ground[leg] = 0.0
		if on_map and not lying:
			var spot := Vector3(place.x, 0, place.z).rotated(Vector3.UP, facing) * scale_up + at
			ground[leg] = clampf((Map.height_at(spot.x, spot.z) - at.y) / scale_up, -0.35, 0.35)
	var ahead := maxf(ground["LeftArm"], ground["RightArm"])
	var behind := maxf(ground["LeftLeg"], ground["RightLeg"])
	_slope = lerpf(_slope, atan2(ahead - behind, _back), ease)
	_rise = lerpf(_rise, (ahead + behind) / 2.0, ease)
	_low = lerpf(_low, 0.24 if sneaking else 0.0, ease)
	var shift: Vector3 = _turns["At"] * _tall
	var hips: Node3D = joints["Hips"]
	hips.position = _rest["Hips"] + Vector3(0, _rise + shift.y - _low * _tall, 0) + Vector3(shift.x, 0, -shift.z).rotated(Vector3.UP, _turns["Hips"].y)
	hips.rotation = _turns["Hips"] + Vector3(_slope, 0, 0)
	for name: String in ["Torso", "Head", "Jaw", "Tail", "TailTip"]:
		if joints.has(name):
			joints[name].rotation = _turns[name]
	var pitch := {"Leg": hips.rotation.x, "Arm": hips.rotation.x + float(_turns["Torso"].x)}
	var middle := _flat(_rest["Hips"]) + Vector2(shift.z, _rise + shift.y - _low * _tall)
	var reach: float = gait["reach"]
	var duty := clampf(2.0 * reach / stride, 0.2, 0.68)
	var gear := smoothstep(1.6, 2.8, _speed)
	for leg: String in LEGS:
		var names: Array = LEGS[leg]
		var front := leg.ends_with("Arm")
		var lean: float = pitch["Arm" if front else "Leg"]
		var pivot := middle + (_flat(_rest[names[0]]) - _flat(_rest["Hips"])).rotated(lean)
		var bone_1 := _flat(_rest[names[1]] - _rest[names[0]])
		var bone_2 := _flat(_rest[names[2]] - _rest[names[1]])
		var goal := _flat(_rest[names[2]])
		var tilt := 0.0
		if lying:
			goal = pivot + (goal - _flat(_rest[names[0]])) * 0.9 + Vector2(0.12 if front else -0.1, 0.05) * _tall
			tilt = -0.5
		else:
			var beats: Array = ORDER[leg]
			var p := fposmod(_phase + lerpf(lerpf(beats[0], beats[1], gear), beats[2], bound), 1.0)
			var along := 0.0
			var lift := 0.0
			if p < duty:
				along = lerpf(reach, -reach, p / duty)
				tilt = -0.5 * maxf(0.0, p / duty - 0.6) / 0.4
			else:
				var u := (p - duty) / (1.0 - duty)
				along = lerpf(-reach, reach, smoothstep(0.0, 1.0, u))
				lift = sin(u * PI) * float(gait["lift"]) * (1.0 + 0.6 * bound)
				tilt = lerpf(-1.1, 0.15, u)
			goal += Vector2(along * _going, lift * maxf(_going, clampf((spin - 1.0) * 0.4, 0.0, 0.7)) + float(ground[leg]))
			tilt *= _going
			var hand: Vector3 = _turns.get(names[2], Vector3.ZERO) if front else Vector3.ZERO
			goal += Vector2(hand.x, hand.y) * _tall
			tilt += hand.z
			if gait.has("knees") and not front:
				tilt *= 0.45
		var way := goal - pivot
		var long_1 := bone_1.length()
		var long_2 := bone_2.length()
		var far := clampf(way.length(), absf(long_1 - long_2) + 0.002, long_1 + long_2 - 0.0005)
		var open := acos(clampf((long_1 * long_1 + far * far - long_2 * long_2) / (2.0 * long_1 * far), -1.0, 1.0))
		# The elbow points back, the knee of the hind leg forward.
		var first := way.angle() + (-open if front and not gait.has("knees") else open)
		var knee := Vector2.from_angle(first) * long_1
		var second := (Vector2.from_angle(way.angle()) * far - knee).angle()
		var turn_1 := angle_difference(bone_1.angle(), first)
		var turn_2 := angle_difference(bone_2.angle(), second)
		joints[names[0]].rotation.x = turn_1 - lean
		joints[names[1]].rotation.x = angle_difference(turn_1, turn_2)
		if joints.has(names[2]):
			joints[names[2]].rotation.x = angle_difference(turn_2, tilt)
