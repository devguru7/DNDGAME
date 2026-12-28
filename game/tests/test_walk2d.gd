extends "res://tests/test_actor2d.gd"
## The hero of the flat picture goes where the keys say, wherever he looks: W is up the picture, D is to the right. The whole way of
## a step in a real window: the key, the player's own picture, the line, the server, the snapshot; and nothing of it is taken back.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Breath := preload("res://sim/breath.gd")
const Pets := preload("res://sim/pets.gd")
const Inputs := preload("res://net/inputs.gd")

## To the right and down the picture -> the keys.
const KEYS := {Vector2(0, -1): [KEY_W], Vector2(1, -1): [KEY_W, KEY_D], Vector2(1, 0): [KEY_D], Vector2(1, 1): [KEY_S, KEY_D],
	Vector2(0, 1): [KEY_S], Vector2(-1, 1): [KEY_S, KEY_A], Vector2(-1, 0): [KEY_A], Vector2(-1, -1): [KEY_W, KEY_A]}
const YARD := Vector3(-6.5, 0, -2.5) # nothing to run into for four metres around
const STEPS := 9 # of a walk
const BACK := 0.0005 # metres that are no step back

var _probe: Probe
var _mouse := Vector2.ZERO


## Where the player sees his hero at the end of every frame.
class Probe extends Node:
	var view: Node
	var seen: Array[Vector3] = []
	var worst := 0.0 # the largest correction of the own picture

	func _init(game_view: Node) -> void:
		view = game_view
		process_priority = 2

	func _process(_delta: float) -> void:
		if view.figures.has(view._my_id()):
			seen.append(view.figures[view._my_id()].position)
			worst = maxf(worst, view._predictor._offset.length())

	func begin() -> void:
		seen.clear()
		worst = 0.0


func run(tree: SceneTree) -> void:
	t = tree
	await _open()
	_ready_yard()
	await _ways()
	await _breath()
	await _rolls()
	await _wherever()
	await _late_steps()
	await _master()
	await _close()


func _ready_yard() -> void:
	_view.practice.set_physics_process(false) # it gives the breath back every tick
	_put(FOE, Vector3(8, 0, 8), Vector3(-6, 0, 0))
	_watch()


func _watch() -> void:
	_probe = Probe.new(_view)
	_view.add_child(_probe)


func _hero() -> Node:
	return _server.sim.actors[_view._my_id()]


func _keys(codes: Array, down: bool) -> void:
	for code: Key in codes:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()


## The mouse goes round the hero, so near him that the camera stays: he looks that way.
func _turn(yaw: float) -> void:
	var world: Flat = _view.world2d
	var event := InputEventMouseMotion.new()
	event.position = world._sheet.position + (Vector2(Flat.PICTURE) / 2 - load("res://view2d/camera2d.gd").rise() + Token.MIDDLE - Vector2(0, Token.chest()) + Vector2(-sin(yaw), -cos(yaw)) * 2.4 * Flat.METRE) * world._zoom()
	event.relative = event.position - _mouse
	_mouse = event.position
	t.root.push_input(event, true)


## The hero stands there and looks that way; the server, the own picture and the figure agree.
func _stand(at := YARD, yaw := 0.0) -> void:
	var hero := _hero()
	hero.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	hero.yaw = yaw
	hero.dodge_ready_at = 0
	hero.dodge_until = 0
	hero.dash_until = 0
	hero.fresh_at = 0
	hero.winded = false
	hero.hp = hero.max_hp
	t.rest(hero)
	_turn(yaw)
	await _until(func() -> bool: return _view._predictor.active() and _view._predictor.body.position.distance_to(hero.position) < 0.001)
	_view._predictor._offset = Vector3.ZERO # a short way is shown smoothly, which takes most of a second: not what is looked at here
	await _settled("before the start")
	_probe.begin()


func _settled(name: String) -> void:
	var same := func() -> bool: return _view._predictor.active() and _view._predictor.pending() == 0 and _drawn().distance_to(_hero().position) < 0.001 and _view._predictor.body.position.distance_to(_hero().position) < 0.001
	t.check(await _until(same), "%s: the picture and the server come to one place: %s and %s" % [name, _drawn(), _hero().position])


func _drawn() -> Vector3:
	return _view.figures[_view._my_id()].position


## way: over the floor. Every frame went there, none to the side and none back.
func _is_even(name: String, way: Vector2) -> void:
	var ahead := Vector3(way.x, 0, way.y).normalized()
	var back := 0.0
	var aside := 0.0
	for i in range(1, _probe.seen.size()):
		var step: Vector3 = _probe.seen[i] - _probe.seen[i - 1]
		step.y = 0.0
		back = maxf(back, -step.dot(ahead))
		aside = maxf(aside, (step - ahead * step.dot(ahead)).length())
	t.check(_probe.seen.size() > 5 and back < BACK and aside < BACK, "%s: seen going one way in all %d frames: %.4f m back, %.4f m aside" % [name, _probe.seen.size(), back, aside])


## Walks and runs to all the eight sides, each with another look, and the mouse turns the hero on the way.
func _ways() -> void:
	var yaw := 0.4
	for fast: bool in [false, true]:
		for way: Vector2 in KEYS:
			yaw = wrapf(yaw + 2.3, -PI, PI)
			var name := "%s to %s, looking to %d degrees" % ["a run" if fast else "a walk", way, rad_to_deg(yaw)]
			await _stand(YARD, yaw)
			var from: Vector3 = _hero().position
			var token: Vector2 = _view.figures[_client.seat].token.position
			_keys(KEYS[way] + ([KEY_SHIFT] if fast else []), true)
			t.check(_view._controls.move_vector().is_equal_approx(way.normalized()) and _view._controls.running() == fast, "%s: the keys say so: %s" % [name, _view._controls.move_vector()])
			var before: int = _client.next_input()
			for i in STEPS:
				await _frames(1)
				if i == STEPS / 2:
					_turn(yaw + 0.5)
					await t.process_frame
					t.check(absf(angle_difference(_view._yaw, yaw)) > 0.1 and _view._controls.move_vector().is_equal_approx(way.normalized()), name + ": the mouse turns the look and not the walk")
			t.check(Vector2(_hero().wish.x, _hero().wish.z).is_equal_approx(way.normalized()) and _hero().running == fast, "%s: the server knows the way: %s" % [name, _hero().wish])
			_keys(KEYS[way] + [KEY_SHIFT], false)
			var sent: int = _client.next_input() - before
			await _frames(2)
			await _settled(name)
			_is_even(name, way)
			var gone: Vector3 = _hero().position - from
			var step := C.WALK_SPEED / C.TPS * (Breath.run_pace(_hero()) if fast else 1.0)
			t.check(Vector2(gone.x, gone.z).normalized().distance_to(way.normalized()) < 0.01 and absf(Vector2(gone.x, gone.z).length() - sent * step) < step * 2.5, "%s: %.2f m that way for %d steps of %.2f" % [name, gone.length(), sent, step])
			var moved: Vector2 = _view.figures[_client.seat].token.position - token
			t.check(moved.sign() == way, "%s: and so it goes in the picture: %s" % [name, moved])
			t.check(absf(angle_difference(_hero().yaw, _view._yaw)) < 0.01 and absf(angle_difference(_hero().yaw, yaw)) > 0.1, name + ": and looks where the mouse has turned him")
	t.groups_done += 1


## In the new way a run takes breath, and when it is out the hero walks: the own picture slows down in the same step.
func _breath() -> void:
	var sim: Node = _server.sim
	sim.combat = Combat.NEW
	sim.gm_body = FOE # somebody is after them
	await _stand(YARD + Vector3(-2, 0, 2), 1.0)
	_hero().fresh_at = sim.tick + C.ROUND - 14
	t.check(await _until(func() -> bool: return _view._predictor.body.gait == Breath.HARD and _view._my_state()["fresh"] == _hero().fresh_at), "a run costs breath now")
	_probe.begin()
	_keys([KEY_W, KEY_D, KEY_SHIFT], true)
	t.check(await _until(func() -> bool: return _hero().ran, 30), "he runs")
	t.check(await _until(func() -> bool: return _hero().winded and not _hero().ran and _view._predictor.body.winded, 40), "and is out of breath, here and there")
	await _frames(6)
	t.check(_view._controls.run_left() > 0.0, "the screen knows how long he only walks")
	_keys([KEY_W, KEY_D, KEY_SHIFT], false)
	await _frames(2)
	await _settled("out of breath")
	_is_even("a run until the breath is out", Vector2(1, -1))
	t.check(absi(_view._predictor.body.fresh_at - _hero().fresh_at) <= 1, "and the breath is reckoned the same: %d and %d" % [_view._predictor.body.fresh_at, _hero().fresh_at])
	sim.gm_body = 0
	t.groups_done += 1


## A roll goes where the walk does; with no key it is a step back from what the hero looks at, as in 3D. Held on, it becomes a dash there.
func _rolls() -> void:
	var yaw := 0.9
	for mode: String in Combat.ALL:
		_server.sim.combat = mode
		for way: Vector2 in KEYS.keys() + [Vector2.ZERO]:
			yaw = wrapf(yaw + 2.3, -PI, PI)
			var name := "%s, a roll to %s, looking to %d degrees" % [mode, way, rad_to_deg(yaw)]
			var goal := way.normalized() if way != Vector2.ZERO else Vector2(sin(yaw), cos(yaw))
			await _stand(YARD, yaw)
			var from: Vector3 = _hero().position
			var rolls: int = _hero().rolls
			_keys(KEYS.get(way, []) + [KEY_SPACE], true)
			_keys(KEYS.get(way, []) + [KEY_SPACE], false)
			t.check(_view._predictor.pending() == 1 and Vector2(_view._predictor._rolls[0]["dir"].x, _view._predictor._rolls[0]["dir"].z).is_equal_approx(goal), "%s: seen at once" % name)
			t.check(await _until(func() -> bool: return _hero().rolls > rolls, 20) and Vector2(_hero().dodge_dir.x, _hero().dodge_dir.z).distance_to(goal) < 0.01, "%s: the server rolls him the same way: %s" % [name, _hero().dodge_dir])
			await _frames(C.DODGE_TICKS + 2)
			await _settled(name)
			_is_even(name, goal)
			t.check(absf(_hero().position.distance_to(from) - C.DODGE_DISTANCE) < 0.1, "%s: all of it: %.2f m" % [name, _hero().position.distance_to(from)])
	# A blow under way holds the look on the server: the mouse has gone on, and the step back is still the one the server makes.
	_server.sim.combat = Combat.NEW
	await _stand(YARD, 0.5)
	_hero().windup_until = _server.sim.tick + 60
	await _until(func() -> bool: return _view._predictor.body.windup_until > 0)
	_turn(1.6)
	await _frames(2)
	_keys([KEY_SPACE], true)
	_keys([KEY_SPACE], false)
	t.check(absf(angle_difference(_view._yaw, 0.5)) > 0.8 and _view._predictor._rolls[0]["dir"].distance_to(Vector3(sin(0.5), 0, cos(0.5))) < 0.01, "in the middle of a blow: %s" % _view._predictor._rolls[0]["dir"])
	await _frames(C.DODGE_TICKS + 2)
	_hero().windup_until = 0
	await _settled("a roll in the middle of a blow")
	_is_even("a roll in the middle of a blow", Vector2(sin(0.5), cos(0.5)))
	# The dash: the key of the roll is still down when the roll is over.
	await _stand(YARD, 2.0)
	_keys([KEY_D, KEY_SPACE], true)
	t.check(await _until(func() -> bool: return _hero().dash_until > _server.sim.tick, 40), "held on, it is a dash")
	await _frames(4)
	_keys([KEY_D, KEY_SPACE], false)
	await _frames(2)
	await _settled("a dash")
	_is_even("a roll and a dash", Vector2.RIGHT)
	t.check(_hero().position.x - YARD.x > C.DODGE_DISTANCE + 0.8, "far to the right: %.2f m" % (_hero().position.x - YARD.x))
	t.groups_done += 1


func _charm(id: String) -> void:
	_server.sim.charms.append({"id": id, "by": _hero().id, "n": 1, "until": _server.sim.tick + 9999, "targets": [_hero().id], "keep": false, "next": 0, "at": Vector3.INF, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0, "felt": {}})


## In the air, in a leap, in the saddle, on the stairs and out of a fight the keys mean the same.
func _wherever() -> void:
	var sim: Node = _server.sim
	for case: String in ["flight", "leap", "saddle", "withdrawing"]:
		await _stand(YARD, 1.1)
		var steed: Node = null
		var known: Callable
		match case:
			"flight":
				_charm("fly")
				known = func() -> bool: return _view._predictor.body.flying
			"leap":
				_charm("jump")
				known = func() -> bool: return _view._predictor.body.springy
			"saddle":
				steed = Pets.make(sim, _hero(), "steed", "celestial")
				_hero().mount = steed.id
				steed.rider = _hero().id
				_hero().measure()
				steed.position = _hero().position
				known = func() -> bool: return _view._predictor.body.mount == steed.id
			"withdrawing":
				t.check(_view._controls.has_method("withdraw"), "the key is there")
				_hero().disengage_until = sim.tick + 9999
				known = func() -> bool: return _view._my_state()["disengage"] > sim.tick
		t.check(await _until(known), case + ": the window knows")
		await _settled(case)
		_probe.begin()
		var from: Vector3 = _hero().position
		_keys([KEY_W] + ([KEY_SPACE] if case == "leap" else []), true)
		await _frames(1)
		_keys([KEY_SPACE], false)
		await _frames(C.LEAP_TICKS if case == "leap" else STEPS)
		_keys([KEY_W], false)
		await _frames(2)
		await _settled(case)
		_is_even(case, Vector2.UP)
		var gone: Vector3 = _hero().position - from
		t.check(gone.z < -1.0 and absf(gone.x) < 0.01, "%s: up the picture: %s" % [case, gone])
		if steed != null:
			t.check(steed.position.distance_to(_hero().position) < 0.2, "the steed is under him: %s" % steed.position)
			_hero().mount = 0
			steed.rider = 0
			_hero().measure()
			steed.position = Vector3(8, 0, -6)
		sim.charms.clear()
		_hero().disengage_until = 0
	await _stand(Vector3(Map.STAIRS_FROM - 0.6, 0, 0), 2.7)
	var foot: Vector3 = _hero().position
	_keys([KEY_D], true)
	await _frames(24)
	var top: Vector3 = _hero().position
	t.check(top.x > foot.x + 2.5 and absf(top.z - foot.z) < 0.02 and top.y > foot.y + 0.6 and absf(top.y - Map.height_at(top.x, top.z)) < 0.1, "to the right up the stairs: %s" % top)
	_keys([KEY_D], false)
	await _frames(2)
	await _settled("up the stairs")
	_is_even("up the stairs", Vector2.RIGHT)
	_probe.begin()
	_keys([KEY_A], true)
	await _frames(12)
	_keys([KEY_A], false)
	await _frames(2)
	await _settled("down the stairs")
	_is_even("down the stairs", Vector2.LEFT)
	t.check(_hero().position.y < top.y - 0.3, "to the left down the stairs: %s" % _hero().position)
	t.groups_done += 1


## The computer has stumbled and some steps are left waiting on the server. They are thrown away while the hero stands, not in the walk
## that comes after: just before he stops, the player would see him slide back.
func _late_steps() -> void:
	for steps: int in [2, 3, 4, 5, 6]:
		await _stand(YARD, 0.3)
		_server.set_physics_process(false)
		await _frames_only(Inputs.LIMIT * 2)
		_server.set_physics_process(true)
		await _frames_only(2)
		var waited: int = _waiting()
		t.check(waited >= 2, "%d: some wait: %d" % [steps, waited])
		await _frames_only(Inputs.STANDING[3] + Inputs.STANDING[2])
		t.check(_waiting() <= 1, "%d: whoever stands has none of them soon: %d" % [steps, _waiting()])
		_probe.begin()
		_keys([KEY_D], true)
		await _frames_only(steps)
		_keys([KEY_D], false)
		await _frames_only(14)
		_is_even("a walk of %d steps after a hitch" % steps, Vector2.RIGHT)
		await _settled("after a hitch")
	# Pressed while they still wait: none goes before the roll is over, for the picture has made it with all of them.
	await _stand(YARD, 0.3)
	_server.set_physics_process(false)
	await _frames_only(Inputs.LIMIT * 2)
	_server.set_physics_process(true)
	await _frames_only(1)
	var left: int = _waiting()
	var rolls: int = _hero().rolls
	_probe.begin()
	_keys([KEY_D, KEY_SPACE], true)
	_keys([KEY_D, KEY_SPACE], false)
	await _until(func() -> bool: return _hero().rolls > rolls, 20)
	await _frames_only(C.DODGE_TICKS - 5)
	var still := 0
	for i in 3: # one that is late itself comes with the next
		await _frames_only(1)
		still = maxi(still, _waiting())
	t.check(left >= 2 and still >= left, "in the roll they wait: %d, then %d" % [left, still])
	await _frames_only(Inputs.STANDING[2] + 5)
	t.check(_waiting() <= 1, "and after it they go: %d" % _waiting())
	await _settled("a roll after a hitch")
	_is_even("a roll after a hitch", Vector2.RIGHT)
	t.groups_done += 1


func _waiting() -> int:
	return _server._seats[_client.seat]["inputs"].size()


## So many ticks and not a snapshot more: _frames would wait for the server, which stands still.
func _frames_only(count: int) -> void:
	for i in count:
		await t.physics_frame
		await t.process_frame


## A master in a body goes by the picture as well.
func _master() -> void:
	_main.host(Ports.spare())
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.seat >= 0 and not _client.snap.is_empty() and _view._welcomed)
	_client.send_command("start", {"scene": "yard"})
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view.figures.has(FOE))
	_client.send_command("take", {"id": FOE})
	t.check(await _until(func() -> bool: return _view._body_id == FOE and _view._predictor.active()), "the master is in a body")
	_watch()
	for way: Vector2 in [Vector2(0, -1), Vector2(1, 0)]:
		await _stand(YARD, 2.0)
		var from: Vector3 = _hero().position
		_keys(KEYS[way], true)
		await _frames(STEPS)
		_keys(KEYS[way], false)
		await _frames(2)
		await _settled("the master's body")
		_is_even("the master's body to %s" % way, way)
		var gone: Vector3 = _hero().position - from
		t.check(gone.length() > 0.8 and Vector2(gone.x, gone.z).normalized().distance_to(way) < 0.01, "it went to %s: %s" % [way, gone])
	t.groups_done += 1
