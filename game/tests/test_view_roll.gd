extends "res://tests/test_view_block.gd"
## A roll in a real window: it goes the moment the key goes down, saves when the strip says so, and the player's own picture
## goes where the server puts the hero; held, it turns into a dash; and how much breath is left is said before the press.

const BreathBar := preload("res://view/breath_bar.gd")

const OPEN := Vector3(-1, 0, 6)


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	await _join("fighter", "herocode", port)
	var sim: Node = _server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	_view._controls = Held.new()
	_view._controls.setup(_view)
	var hero: Node = sim.actors[_client.seat]
	await _saves(hero)
	await _sweeps(hero)
	await _breath(hero)
	await _foretold(hero)
	await _held_down(hero)
	await _runs_out(hero)
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _breath_bar() -> BreathBar:
	return _view._hud.breath_bar


func _space(down: bool) -> void:
	_steer(KEY_SPACE, down)


## Both ways a key is heard: as an event and as one that is held.
func _steer(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## The hero on the open floor of the yard, whole and with all the breath, and the window knows it.
func _rested(hero: Node, at := OPEN) -> void:
	_put(hero.id, at, at + Vector3(5, 0, 0))
	_view._yaw = hero.yaw
	hero.max_hp = 200
	hero.hp = 200
	hero.prone = false
	hero.react = "off"
	hero.fresh_at = 0
	hero.dodge_ready_at = 0
	hero.dodge_until = 0
	t.rest(hero)
	hero.dash_until = 0
	var since: int = _server.sim.tick
	await _until(func() -> bool: return _client.snap["tick"] > since and _client.snap["you"]["seq"] > 0, 60)
	await _frames(4)
	_heard.clear()


## The guard strikes, the key goes down in the last fifth of a second: the hero is whole, and it is said.
func _saves(hero: Node) -> void:
	for first: bool in [false, true]:
		_view._first = first
		await _rested(hero)
		_put(GUARD, Vector3(0.6, 0, 6), OPEN)
		hero.springy = false
		await _attacked(hero)
		hero.pinned_until = _server.sim.tick + 9999 # the feet stay, so only the moment saves; a roll goes through it
		t.check(await _until(func() -> bool: return _bar().visible and _bar().rolls, 60), "first %s: the strip knows there is breath for a roll: %s" % [first, [_bar().visible, _bar().rolls, _bar().word, _client.snap.get("block"), _client.snap["tick"], hero.position, _view._first, _server.sim.actors[GUARD].windup_until]])
		t.check(not _breath_bar().visible, "nothing is shown of a whole breath")
		await _until(func() -> bool: return Hand.meets(_view._estimated_tick(), _bar().left * C.TPS + _view._estimated_tick(), Hand.ROLL_SAFE - 0.04), 60)
		_client._last_message = {}
		_space(true)
		var sent: Dictionary = _client._last_message
		t.check(sent.get("kind", "") == "dodge" and absf(sent["data"]["moment"] - _view._blow_tick()) < 0.01, "it is sent as the key goes down, with the tick of the strip: %s" % sent) # a busy machine measures a slow line even here
		_space(false)
		await t.process_frame
		await t.process_frame
		t.check(_breath_bar().visible and _breath_bar().color == BreathBar.SAFE and (_bar().word == "увернулись" or not _bar().visible), "both strips say so: '%s'" % _bar().word)
		await _until(func() -> bool: return _server.sim.actors[GUARD].windup_until == 0, 60)
		await _frames(4)
		t.check(hero.hp == 200 and _told("attack").is_empty(), "nothing has touched the hero")
		hero.pinned_until = 0
		if not _told("slipped").is_empty(): # else the step itself has led out of it
			t.check("УВОРОТ" in _over_head(hero.id) and "перекат: мимо" in "\n".join(_view._hud._lines), "it is said over the hero and in the journal: %s" % [_over_head(hero.id)])
	_view._first = false
	t.groups_done += 1


## A wave and the light: no block is promised, only the roll, in its moment.
func _sweeps(hero: Node) -> void:
	await _rested(hero)
	var sim: Node = _server.sim
	_put(GUARD, Vector3(9, 0, -6), OPEN)
	for safe: bool in [true, false]:
		await _rested(hero)
		var until: int = sim.tick + 40
		sim.hazards.append({"id": sim._next_hazard, "kind": "beam", "owner": 0, "from": OPEN + Vector3(0, 0, -4), "dir": Vector3(0, 0, 1), "length": 8.0, "width": C.BEAM_WIDTH, "until": until})
		sim._next_hazard += 1
		hero.fresh_at = 0 if safe else sim.tick + 9999
		_view._hud.clear_log() # the light before it has left a line there: the strip may go a moment before this one comes
		t.check(await _until(func() -> bool: return _bar().visible, 60) and _bar().word == Hand.LEAVE["beam"] % sim.snapshot(false, hero.id)["roll"][0][3] and _bar().wide == 0.0, "no block helps against it: '%s'" % _bar().word)
		var part: int = sim.snapshot(false, hero.id)["roll"][0][3]
		if safe:
			t.check(await _until(func() -> bool: return _bar().word == "Пробел!", 60) and _bar().left <= Hand.ROLL_SAFE + 0.01, "then the key of the roll: %.2f s left" % _bar().left)
		else:
			var called := false
			while _bar().visible:
				called = called or _bar().word == "Пробел!" or _bar().rolls
				await t.process_frame
			t.check(not called, "not to whoever has no breath for it")
			var said := func() -> bool: return ("дошло %d%%" % part) in "\n".join(_view._hud._lines) and _over_head(hero.id).any(func(word: String) -> bool: return word.begins_with("-"))
			t.check(await _until(said, 60), "the journal says the same part, %d%%: %s, %s" % [part, "\n".join(_view._hud._lines).right(200), _over_head(hero.id)])
		await _until(func() -> bool: return sim.hazards.is_empty(), 60)
	t.groups_done += 1


## Two, and the third is refused as the screen has said before the press.
func _breath(hero: Node) -> void:
	await _rested(hero)
	for i in 2:
		_steer(KEY_W if i == 0 else KEY_S, true)
		_space(true)
		_space(false)
		var from := hero.position as Vector3
		var before: int = hero.rolls
		await _until(func() -> bool: return hero.dodge_until < _server.sim.tick and hero.rolls > before, 60)
		_steer(KEY_W if i == 0 else KEY_S, false)
		t.check(hero.position.distance_to(from) > 1.5, "%d: off: %.2f m" % [i, hero.position.distance_to(from)])
		await _frames(3)
	t.check(_breath_bar().visible and _breath_bar().color == BreathBar.SHORT and _breath_bar().word != "" and _breath_bar().part < 0.5, "red, with the time: '%s'" % _breath_bar().word)
	t.check("Перекат (" in _view._abilities(_view._my_state(), _view._estimated_tick()), "in the line of the keys too")
	var line: Label = _view._hud._abilities
	t.check(line.size.x >= line.get_minimum_size().x and line.size.y <= line.get_minimum_size().y + 1.0, "and its backdrop is as large as the line: %s, %s" % [line.size, line.get_minimum_size()])
	var rolls: int = hero.rolls
	var body: Vector3 = _view._predictor.body.position
	_space(true)
	_space(false)
	t.check(_view._predictor.pending() == 0, "the own picture does not try")
	await _frames(6)
	t.check(hero.rolls == rolls and hero.position.distance_to(body) < 0.05 and _view._hud._toast.text.begins_with("Вы запыхались: ещё "), "the server says why: " + _view._hud._toast.text)
	hero.fresh_at = _server.sim.tick + 45
	await _until(func() -> bool: return _view._my_state()["fresh"] == hero.fresh_at, 60)
	t.check(await _until(func() -> bool: return _breath_bar().color == BreathBar.FULL and _breath_bar().word == "", 60), "enough for one again")
	t.groups_done += 1


## The hero is drawn where the server has them, all the way: two rolls in a row the second of which turns, a leap, and rolls after a hitch.
func _foretold(hero: Node) -> void:
	for case: Array in [["one", [KEY_D]], ["two", [KEY_W, KEY_D]], ["back again", [KEY_W, KEY_S]], ["a leap", [KEY_D]], ["after a hitch", [KEY_W, KEY_D]]]:
		await _rested(hero, Vector3(-9, 0, 5))
		_steer(KEY_W, true)
		if case[0] == "a leap":
			_server.sim.charms.append({"id": "jump", "by": hero.id, "n": 1, "until": _server.sim.tick + 9999, "targets": [hero.id], "keep": false, "next": 0, "at": Vector3.INF, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0, "felt": {}})
			t.check(await _until(func() -> bool: return _view._my_state()["springy"], 60), "the window knows of the springs")
		if case[0] == "after a hitch": # some steps are left waiting on the server, and the picture still agrees with it
			_server.set_physics_process(false)
			await _frames(8)
			_server.set_physics_process(true)
			hero.position = Vector3(-9, 0, 5)
		await _frames(6)
		t.check(case[0] != "after a hitch" or _server._seats[hero.id]["inputs"].size() >= 2, "%s: they wait: %d" % [case[0], _server._seats[hero.id]["inputs"].size()])
		var start: int = hero.rolls
		var worst := 0.0
		for i in case[1].size():
			_steer(KEY_W, false)
			_steer(case[1][i], true)
			_space(true)
			_space(false)
			t.check(_view._predictor.pending() >= 1, "%s: seen at once" % case[0])
			for frame in 7 if i < case[1].size() - 1 else 24: # the second presses as soon as it may
				await _frames(1)
				worst = maxf(worst, _view._predictor._offset.length())
			_steer(case[1][i], false)
		await _frames(6)
		t.check(hero.rolls == start + case[1].size() and _view._predictor.pending() == 0, "%s: the server has made as many: %d" % [case[0], hero.rolls - start])
		t.check(worst < 0.75 and _view._predictor.body.position.distance_to(hero.position) < 0.05, "%s: it never had to be put right by more than a step: %.2f m, now %.3f" % [case[0], worst, _view._predictor.body.position.distance_to(hero.position)])
		_server.sim.charms.clear()
	t.groups_done += 1


## The run key held until there is no breath: the strip goes down with it and says why the hero walks and for how long, and the own
## picture walks with the server. The dashes of a bonus action say it beside their names.
func _runs_out(hero: Node) -> void:
	var sim: Node = _server.sim
	_put(GUARD, Vector3(9, 0, -6), OPEN)
	sim.gm_body = GUARD # somebody is after them, so it takes breath
	await _rested(hero, Vector3(-9, 0, 5))
	_view._yaw = PI
	hero.winded = false
	hero.fresh_at = sim.tick + C.ROUND - 30
	await _until(func() -> bool: return _view._my_state().get("gait", "") == "hard" and _view._my_state()["fresh"] == hero.fresh_at, 60)
	var state: Dictionary = _view._my_state()
	for kind: String in ["rogue", "monk"]:
		var line: String = _view._abilities(state.merged({"kind": kind}, true), _view._estimated_tick())
		t.check(("рывок" if kind == "rogue" else "Шаг ветра") + " (вы запыхались: ещё " in line, "%s: the line of the keys says a dash will not come: %s" % [kind, line])
	t.check("Прилив сил (вы запыхались" in _view._blood.key_line(state.merged({"kin": "orc", "line": "", "form": ""}, true), _view._estimated_tick()), "so does the gift of an orc: " + _view._blood.key_line(state.merged({"kin": "orc", "line": "", "form": ""}, true), _view._estimated_tick()))
	var part := _breath_bar().part
	_steer(KEY_SHIFT, true)
	_steer(KEY_D, true)
	await _until(func() -> bool: return hero.ran, 60)
	await _frames(8)
	t.check(_breath_bar().part < part + 0.04 and _breath_bar().walk == "", "it goes down, not up: %.2f, then %.2f" % [part, _breath_bar().part])
	var worst := 0.0
	var said := false
	for i in 90:
		await _frames(1)
		worst = maxf(worst, _view._predictor._offset.length())
		said = said or hero.winded and _breath_bar().walk.begins_with("шагом: ") and _breath_bar().visible
		if said and hero.ran:
			break
	t.check(said and worst < 0.05, "out of breath, and told so; put right by no more than %.3f m" % worst)
	t.check(await _until(func() -> bool: return hero.ran and _breath_bar().walk == "", 90), "and on again")
	_steer(KEY_D, false)
	_steer(KEY_SHIFT, false)
	sim.gm_body = 0
	t.groups_done += 1


## Held down on the run it goes over into a dash: the action goes, the breath of the one roll and no more.
func _held_down(hero: Node) -> void:
	for able: bool in [true, false]:
		await _rested(hero, Vector3(-9, 0, 5))
		hero.yaw = PI
		_view._yaw = PI
		t.rest(hero)
		if not able:
			hero.attack_ready_at = _server.sim.tick + 9999
		await _frames(6)
		_steer(KEY_D, true)
		_view._hud._toast_text = ""
		_space(true)
		t.check(await _until(func() -> bool: return hero.rolled_at > 0.0 and hero.dodge_until >= _server.sim.tick, 30) and hero.dash_until <= _server.sim.tick, "first the roll")
		var full: int = hero.fresh_at
		var seen := false
		for i in 28:
			await _frames(1)
			seen = seen or _view._predictor._dash_from > 0
		t.check(seen == able, "able %s: the own picture does not wait for the answer, nor tries what will be refused" % able)
		t.check((hero.dash_until > _server.sim.tick) == able and hero.fresh_at == full, "able %s: then the dash, for the same breath" % able)
		if able:
			t.check(hero.attack_ready_at > _server.sim.tick + C.ROUND - 40, "and for the action")
			t.check("Рывок" in _view._resources(_view._my_state(), _view._estimated_tick()), "the screen says so")
		else:
			t.check(_view._hud._toast_text.begins_with("Действие этого хода уже потрачено: ещё "), "refused, and told: " + _view._hud._toast_text)
		_space(false)
		_steer(KEY_D, false)
		await _frames(6)
		t.check(_view._predictor.body.position.distance_to(hero.position) < 0.05, "able %s: the own picture is where the hero is: %.3f" % [able, _view._predictor.body.position.distance_to(hero.position)])
	t.groups_done += 1
