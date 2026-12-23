extends RefCounted
## Moves a bird: folded wings and a turning head while it sits, slow strokes and long glides
## in the air. The same calls as motion.gd, so a figure does not care which one it has.
## Presentation only: the server knows a bird as a point at the height of a man's shoulder.
##
## The bird is carved upright with its wings spread to the sides. In the air the whole body
## leans forward, so a stroke is a turn about the length of the body.

## flap: strokes a second; deep: how far a stroke goes; lean: how level it flies.
const KINDS := {
	"owl": {"flap": 2.4, "deep": 0.75, "lean": 1.05, "glide": 0.55},
	"raven": {"flap": 3.4, "deep": 0.85, "lean": 1.2, "glide": 0.3},
	"hawk": {"flap": 3.8, "deep": 0.7, "lean": 1.3, "glide": 0.7},
}
## [time, {joint: turn}] like in motion.gd.
const CLIPS := {
	"bark": [[0.0, {}], [0.1, {"Head": Vector3(0.45, 0, 0), "Torso": Vector3(0.15, 0, 0)}], [0.3, {"Head": Vector3(0.5, 0, 0.1), "Torso": Vector3(0.15, 0, 0)}], [0.55, {}]],
	"arrive": [[0.0, {"Torso": Vector3(0.3, 0, 0), "Head": Vector3(-0.4, 0, 0)}], [0.18, {"Torso": Vector3(0, 0, 0.25), "Head": Vector3(0, 0.6, 0)}], [0.32, {"Torso": Vector3(0, 0, -0.25), "Head": Vector3(0, -0.6, 0)}], [0.6, {}]],
	"nod": [[0.0, {}], [0.15, {"Head": Vector3(-0.5, 0, 0.3)}], [0.4, {"Head": Vector3(-0.1, 0, 0.45)}], [0.7, {}]],
	"flinch": [[0.0, {"Torso": Vector3(0.5, 0.3, 0), "Head": Vector3(-0.3, 0, 0.3)}], [0.34, {}]],
}

var joints: Dictionary = {}
var kind := ""
var jointed := false
var on_map := true
var first_person := false
var dazed := false
var angry := false
var focus := false
var aloft := false # the figure is in the air: set by whoever places it

var _air := 0.0 # 0 sitting … 1 flying
var _clock := randf() * 10.0
var _beat := 0.0
var _speed := 0.0
var _bank := 0.0
var _clip := ""
var _clip_at := 0.0
var _flinch_at := 1.0
var _last := Vector3.INF
var _last_yaw := 0.0
var _look := 0.0 # where the head is turned while it sits
var _look_next := 0.0


func setup(figure_kind: String, parts: Dictionary, carved: bool) -> void:
	kind = figure_kind
	joints = parts
	jointed = carved
	_wings(false)


func play(clip: String) -> void:
	_clip = clip if CLIPS.has(clip) else "bark"
	_clip_at = 0.0


func hit() -> void:
	_flinch_at = 0.0


func playing() -> String:
	return _clip


func _wings(spread: bool) -> void:
	for name: String in ["LeftWing", "RightWing"]:
		if joints.has(name):
			joints[name].visible = spread
	if joints.has("Folded"):
		joints["Folded"].visible = not spread


func _lay(pose: Dictionary, clip: String, at: float) -> bool:
	var frames: Array = CLIPS[clip]
	for i in range(1, frames.size()):
		if at < frames[i][0]:
			var k := smoothstep(0.0, 1.0, (at - frames[i - 1][0]) / (frames[i][0] - frames[i - 1][0]))
			for name: String in frames[i - 1][1].keys() + frames[i][1].keys():
				pose[name] = (pose.get(name, Vector3.ZERO) as Vector3) + (frames[i - 1][1].get(name, Vector3.ZERO) as Vector3).lerp(frames[i][1].get(name, Vector3.ZERO), k)
			return true
	return false


func step(delta: float, at: Vector3, yaw: float, hold: String, scale_up: float) -> void:
	var facts: Dictionary = KINDS[kind]
	_clock += delta
	if _last == Vector3.INF or _last.distance_to(at) > 3.0:
		_last = at
		_last_yaw = yaw
	var pace := Vector2(at.x - _last.x, at.z - _last.z).length() / maxf(delta, 0.0001) / scale_up
	var spin := angle_difference(_last_yaw, yaw) / maxf(delta, 0.0001)
	_last = at
	_last_yaw = yaw
	_speed = lerpf(_speed, minf(pace, 12.0), 1.0 - exp(-delta * 8.0))
	_bank = lerpf(_bank, clampf(spin * 0.25, -0.7, 0.7), 1.0 - exp(-delta * 6.0))
	_air = move_toward(_air, 1.0 if aloft and hold != "down" else 0.0, delta * 4.0)
	_wings(_air > 0.05)
	var fast := smoothstep(1.0, 5.0, _speed)
	# Strokes come in series; between them it glides, the faster the longer.
	var rest := clampf(smoothstep(0.55, 0.85, sin(_clock * 0.9)) * float(facts["glide"]) * 2.0, 0.0, 1.0) * fast
	_beat += delta * float(facts["flap"]) * TAU * lerpf(1.25, 0.8, fast)
	var stroke := sin(_beat) * float(facts["deep"]) * (1.0 - rest) * _air
	var lean := float(facts["lean"]) * lerpf(0.45, 1.0, fast) * _air
	var pose := {
		"Hips": Vector3(-lean, 0, _bank * _air),
		"Head": Vector3(lean * 0.85, 0, 0),
		"Tail": Vector3(-0.35 * (1.0 - fast) * _air - 0.05 * sin(_clock * 2.3), 0, 0.2 * _bank * _air),
		"LeftWing": Vector3(0, stroke + 0.1, 0.12 * rest), "RightWing": Vector3(0, -stroke - 0.1, -0.12 * rest),
		"LeftTip": Vector3(0, 0.55 * sin(_beat - 0.9) * float(facts["deep"]) * (1.0 - rest) * _air, 0), "RightTip": Vector3(0, -0.55 * sin(_beat - 0.9) * float(facts["deep"]) * (1.0 - rest) * _air, 0),
		"LeftFoot": Vector3(1.1 * _air, 0, 0), "RightFoot": Vector3(1.1 * _air, 0, 0),
		"Torso": Vector3(0.02 * sin(_clock * 2.4), 0, 0),
	}
	if _air < 0.3 and hold != "down": # a bird does not turn its eyes, it turns its head, in jerks
		if _clock > _look_next:
			_look_next = _clock + randf_range(0.7, 2.8)
			_look = randf_range(-1.5, 1.5) if kind == "owl" else randf_range(-0.9, 0.9)
		pose["Head"] += Vector3(0, _look, 0.2 * sin(_clock * 0.4))
	if dazed:
		pose["Head"] += Vector3(-0.4, 0, 0.4 * sin(_clock * 1.6))
	if _clip != "":
		_clip_at += delta
		if not _lay(pose, _clip, _clip_at):
			_clip = ""
	if _flinch_at < 1.0:
		_flinch_at += delta
		_lay(pose, "flinch", _flinch_at)
	var ease := 1.0 - exp(-delta * 18.0)
	for name: String in pose:
		if joints.has(name):
			var goal: Vector3 = pose[name]
			joints[name].rotation = goal if name.ends_with("Wing") or name.ends_with("Tip") else (joints[name].rotation as Vector3).lerp(goal, ease)
