extends "res://tests/test_view_flight.gd"
## A real window in one room with the server, and one 75 ms away each way through tests/udp_proxy.gd: a shot at a running guard
## that the screen has promised is a hit on the server too, and whoever has walked out of a blow by the end of the strip is out.

const TRACK := -1.8 # along the yard, nothing stands there
const FROM := -16.0
const SHOTS := 4
## A machine too busy to draw is no line: its frames come late and the measured way is longer than the real one. A shot from such a
## moment is taken again, but no more than so many of them: the rest count as they are.
const AGAIN := 12
const LATE_FRAME := 40 # msec for the two frames of a step here, 33 of them on a machine that keeps up
const LONG_WAY := 6.0 # ticks, for the 4.5 of 150 ms and what the ticks add

## Whoever walks where they are told to.
class Walks extends "res://view/controls.gd":
	var way := Vector2.ZERO

	func move_vector() -> Vector2:
		return way

	func running() -> bool:
		return true


func run(tree: SceneTree) -> void:
	t = tree
	for delay: int in [0, 75]:
		await _table(delay)


func _table(delay: int) -> void:
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	var ready := OS.get_user_data_dir().path_join("past-%d" % port)
	var proxy := 0
	var relay := Ports.away()
	if delay > 0:
		proxy = OS.create_process(OS.get_executable_path(), ["--headless", "--no-header", "--log-file", ready + ".log", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/udp_proxy.gd", "--", "--listen=%d" % relay, "--target=%d" % port, "--delay=%d" % delay, "--loss=0", "--ready-file=" + ready])
		t.check(await _until(func() -> bool: return FileAccess.file_exists(ready), 900), "the line is there")
	await _join("wizard", "herocode", relay if delay > 0 else port)
	var sim: Node = _server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.minds.clear()
	await _as_promised(delay)
	if delay > 0:
		await _walks_out()
	await _leave()
	if proxy > 0:
		OS.kill(proxy)
		for path: String in [ready, ready + ".log"]:
			DirAccess.remove_absolute(path)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## The camera follows the figure on the screen, a hand to this side of it.
func _follow(aside: float) -> void:
	var camera: Camera3D = _view._camera
	var to: Vector3 = _view.figures[GUARD].position + Vector3(aside, 1.0, 0) - camera.global_position
	_view._yaw = wrapf(_view._yaw + angle_difference(atan2(camera.global_basis.z.x, camera.global_basis.z.z), atan2(-to.x, -to.z)), -PI, PI)
	_view._pitch = clampf(_view._pitch + atan2(to.y, Vector2(to.x, to.z).length()) - asin(-camera.global_basis.z.y), -1.1, 0.7)


func _as_promised(delay: int) -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var guard: Node = sim.actors[GUARD]
	guard.max_hp = 99999
	guard.hp = 99999
	var heard: Array = []
	_server.event_published.connect(func(event: Dictionary) -> void:
		if event["kind"] in ["attack", "whiff"] and event["data"]["actor"] == hero.id:
			heard.append(event["data"]))
	_put(hero.id, Vector3(FROM, 0, 3), Vector3(FROM, 0, TRACK))
	_put(GUARD, Vector3(FROM - 4.5, 0, TRACK), Vector3(FROM, 0, TRACK))
	await _frames(70 if delay > 0 else 30)
	var measured := func() -> bool: return sim.lags[hero.seat] == 0.0 and _view._lag() == 0.0 if delay == 0 else sim.lags[hero.seat] > 3.0 and absf(sim.lags[hero.seat] - _view._lag()) < 1.5
	await _until(measured, 600) # a busy machine starts with a slow line, and its smoothed measure takes seconds to come down
	guard.running = true
	var slow: float = sim.lags[hero.seat]
	t.check(slow == 0.0 if delay == 0 else slow > 3.0 and absf(slow - _view._lag()) < 1.5, "%d ms: %.1f ticks on the server, %.1f here" % [delay, slow, _view._lag()])
	var figure: Node = _view.figures[GUARD]
	var way := 1.0
	var n := 0
	var again := 0
	while n < SHOTS:
		guard.wish = Vector3.ZERO
		_put(GUARD, Vector3(FROM - 4.5 * way, 0, TRACK), Vector3(FROM, 0, TRACK))
		await _frames(24)
		t.rest(hero)
		guard.wish = Vector3(way, 0, 0)
		var waits: Array[int] = []
		while (figure.position.x - FROM) * way < 0.0:
			_follow([0.0, 0.1, -0.1][n % 3])
			var since := Time.get_ticks_msec()
			await _frames(1)
			waits.append(Time.get_ticks_msec() - since)
		var led: float = (figure.target_pos.x - figure.data["pos"].x) * way
		t.check(is_equal_approx(led, 0.0) if delay == 0 else led <= Hand.AHEAD_MOST * C.RUN_SPEED / C.TPS + 0.01 and led >= 0.0, "%d ms: led by %.2f m" % [delay, led])
		var shot: Dictionary = _view._aim.get("shot", {})
		heard.clear()
		_view._controls.attack(_view._aim)
		await _until(func() -> bool: return not heard.is_empty(), 60)
		var told: Dictionary = heard[0] if not heard.is_empty() else {}
		if again < AGAIN and (waits.slice(-6).any(func(wait: int) -> bool: return wait > LATE_FRAME) or sim.lags[hero.seat] > LONG_WAY):
			again += 1
			way = -way
			continue
		t.check(shot.get("clean", "") != "" and told.get("clean", "") != "" and absf(told.get("gap", 999) / 100.0 - shot["gap"]) < 0.25, "%d ms: a runner is struck as promised: %s, but %s" % [delay, shot, told])
		n += 1
		way = -way
	guard.wish = Vector3.ZERO
	# Whoever runs at a wall is not shown in it.
	if delay > 0:
		var gate := _view.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(5.5, 0.9, -12), Vector3(5.5, 0.9, -5), C.SOLID))
		t.check(not gate.is_empty(), "the gate is shut")
		for behind: bool in [false, true]:
			var at := Vector3(5.5, 0, gate["position"].z - 0.05 if behind else -12.0)
			figure.data = figure.data.merged({"moving": true, "falling": false, "pos": at}, true)
			figure.target_pos = at
			_view._lead(figure, at - Vector3(0, 0, C.RUN_SPEED / C.TPS * 2), 2)
			t.check((figure.target_pos == at) == behind and Hand.ahead(_view._lag()) > 0.2, "before a wall %s, %.1f ticks: %s" % [behind, Hand.ahead(_view._lag()), figure.target_pos - at])


func _walks_out() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var guard: Node = sim.actors[GUARD]
	var struck: Array = []
	_server.event_published.connect(func(event: Dictionary) -> void:
		if event["kind"] == "attack" and event["data"]["target"] == hero.id:
			struck.append(event))
	_view._controls = Walks.new()
	_view._controls.setup(_view)
	hero.asks = false
	hero.react = "off"
	guard.reaction_ready_at = 1 << 40 # and no blow after whoever leaves
	var arm: float = guard.move("attack")["length"]
	var tries := 0
	for start: float in [7.5, 8.0, 7.5]: # so long a run out of the reach takes, and a little more
		_put(GUARD, Vector3(0.6, 0, 6), Vector3(-1, 0, 6))
		_put(hero.id, Vector3(-0.6, 0, 6), Vector3(5, 0, 6))
		await _frames(30)
		_view._yaw = -PI / 2
		await _frames(4)
		hero.hp = hero.max_hp
		guard.attack_ready_at = 0
		struck.clear()
		sim.Threats.start_swing(sim, guard, hero)
		var comes: int = guard.windup_until
		await _until(func() -> bool: return comes - _view._blow_tick() <= start, 200)
		_view._controls.way = Vector2(-1, 0)
		await _until(func() -> bool: return not Reach.near(guard.position, _view.figures[hero.id].position, hero.radius, arm), 60)
		var left: float = comes - _view._blow_tick()
		_view._controls.way = Vector2.ZERO
		await _until(func() -> bool: return sim.tick > comes + 12, 200)
		if left > 0.2:
			tries += 1
			t.check(struck.is_empty(), "out %.1f ticks before the end of the strip: whole" % left)
	t.check(tries > 0, "out in time by the strip: %d" % tries)
