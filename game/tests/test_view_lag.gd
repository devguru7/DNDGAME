extends "res://tests/test_view_answers.gd"
## A real window 150 ms away from the server each way, through tests/udp_proxy.gd: what is pressed by the strips on the
## screen in the middle of their time is in time on the server. In one room the strips are where they were.

var _asked_in := {} # question -> the first snapshot with it


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	var relay := Ports.away()
	var ready := OS.get_user_data_dir().path_join("lag-%d" % port)
	var proxy := OS.create_process(OS.get_executable_path(), ["--headless", "--no-header", "--log-file", ready + ".log", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/udp_proxy.gd", "--", "--listen=%d" % relay, "--target=%d" % port, "--delay=150", "--loss=0", "--ready-file=" + ready])
	t.check(await _until(func() -> bool: return FileAccess.file_exists(ready), 900), "the line is there")
	await _join("wizard", "herocode", relay)
	var sim: Node = _server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	_view._controls = Held.new()
	_view._controls.setup(_view)
	var hero: Node = sim.actors[_client.seat]
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	# So near that after two or three ticks of a roll he is still in reach when the blow comes: past it, it is a "whiff" and nothing has slipped.
	_put(GUARD, Vector3(0.1, 0, 6), Vector3(-1, 0, 6))
	await _frames(20)
	await _point(hero, sim.actors[GUARD], 0.0)
	await _in_the_middle(hero)
	await _leave()
	OS.kill(proxy)
	for path: String in [ready, ready + ".log"]:
		DirAccess.remove_absolute(path)
	_server.queue_free()
	_main.free()
	await _frames(5)
	await _two_players()
	t.groups_done += 1


## A short part of the trial of slow_line.gd (inspiration under the light only in the whole of it: it takes long): the network loses packets, and each of the two players is a process. Of three presses
## one may be lost with both of its packets; without the wait and the strip that runs ahead more than half of them would be.
func _two_players() -> void:
	var log_file := OS.get_user_data_dir().path_join("trial-%d.log" % OS.get_process_id())
	var trial := OS.create_process(OS.get_executable_path(), ["--headless", "--no-header", "--log-file", log_file, "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/slow_line.gd", "--", "presses=3", "least=60", "what=block,roll,answer"])
	for i in 900:
		if not OS.is_process_running(trial):
			break
		await t.create_timer(0.1).timeout
	if OS.is_process_running(trial):
		OS.kill(trial)
	var said := FileAccess.get_file_as_string(log_file)
	t.check(said.count(" of 3 in time") == 6 and said.contains("PASS slow line"), "two players 150 ms away, a block, a roll and R: %s" % said)
	DirAccess.remove_absolute(log_file)
	t.groups_done += 1


func _in_the_middle(hero: Node) -> void:
	var sim: Node = _server.sim
	t.check(sim.lags.get(hero.seat, 0.0) > 9.0 and Hand.hold(sim.lags[hero.seat]) == Hand.HOLD_MOST, "it is measured, by nobody's word: %s" % [sim.lags])
	_client.snapshot_received.connect(func(snap: Dictionary) -> void:
		if not snap.get("ask", {}).is_empty() and not _asked_in.has(snap["ask"]["id"]):
			_asked_in[snap["ask"]["id"]] = snap)
	for what: String in ["block", "roll", "answer", "block", "roll", "answer"]:
		_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
		await _frames(12)
		await _attacked(hero)
		hero.asks = true
		hero.fresh_at = 0
		hero.shield_until = 0
		hero.reaction_ready_at = 0
		hero.slots = [4, 3, 2]
		sim.actors[GUARD].reaction_ready_at = sim.tick + 9999 if what == "roll" else 0 # or it strikes after him once the roll is over: that is test_roll.gd
		var comes: int = sim.actors[GUARD].windup_until
		if what != "answer":
			t.check(await _until(func() -> bool: return _bar().visible, 90), "%s: the strip is there" % what)
			t.check(is_equal_approx(_view._blow_tick(), _view._estimated_tick() + Hand.lead(_view._lag())) and absf(comes - _bar().left * C.TPS - _view._blow_tick()) < 1.0 and _view._lag() > 9.0, "%s: and runs ahead of the arm by %.1f ticks" % [what, _view._blow_tick() - _view._estimated_tick()])
			var middle: float = (_bar().wide if what == "block" else Hand.ROLL_SAFE) * 0.6
			await _until(func() -> bool: return _bar().left <= middle, 90)
			if what == "block":
				_click(MOUSE_BUTTON_RIGHT)
				_click(MOUSE_BUTTON_RIGHT, false)
			else:
				hero.pinned_until = sim.tick + 9999 # only the moment saves; a roll goes through it
				_view._controls.dodge()
		else:
			await _time_to_answer(comes)
			await _until(func() -> bool: return _question().left < 0.25, 60)
			_tap_r()
			_tap_r(false)
		var flashed := false
		for i in 40:
			flashed = flashed or _question().visible
			await _frames(1)
		hero.pinned_until = 0
		if what == "block":
			_not_flashed()
		if what == "answer":
			t.check(hero.reaction_ready_at > 0 and hero.slots[0] == 3 and _told("attack").size() == 1, "R by the strip of the question: the Shield is up")
		else:
			t.check(hero.hp == 200 and _told("attack").is_empty() and _told("blocked" if what == "block" else "slipped").size() >= 1, "%s by the strip: %d, %s" % [what, hero.hp, _heard.map(func(event: Dictionary) -> String: return event["kind"])])
			t.check(not flashed and hero.slots[0] == 4, "%s: and nothing is asked" % what)
	t.groups_done += 1


## How long the question is on the screen, reckoned in the ticks of the server: a machine that is busy with something else draws late,
## and measures a slower line than there is. On this one, 300 ms there and back, more than 0.45 of the 0.6 s are left when the first
## snapshot with the question gets here, and what is shown goes down to the end of the strip by the line as it was measured.
func _time_to_answer(comes: int) -> void:
	t.check(await _until(func() -> bool: return _question().visible, 120), "the question is there")
	var ask: Dictionary = _client.snap["ask"]
	var first: Dictionary = _asked_in[ask["id"]]
	t.check(ask["came"] == comes and ask["until"] - ask["came"] == Hand.ASK_TICKS + Hand.HOLD_MOST, "the server waits for the answer and for its way: %d to %d" % [ask["came"], ask["until"]])
	t.check(first["ask"]["id"] == ask["id"] and first["tick"] - ask["came"] < C.SNAPSHOT_EVERY, "and asks at once: %d ticks later" % (first["tick"] - ask["came"]))
	var there := float(ask["until"] - first["tick"]) - Hand.unseen(Hand.lag(300))
	t.check(there / Hand.ASK_TICKS > 0.45, "there is time to answer: %.2f" % (there / Hand.ASK_TICKS))
	_question().follow(_view)
	t.check(is_equal_approx(_question().left, clampf((ask["until"] - _view._estimated_tick() - Hand.unseen(_view._lag())) / Hand.ASK_TICKS, 0.0, 1.0)), "and the strip says how much: %.2f" % _question().left)


## A question that has come while the block or the roll against that very blow is on its way is not shown; any other is.
func _not_flashed() -> void:
	var snap: Dictionary = _client.snap
	var was: Dictionary = snap.get("ask", {})
	var came := int(_view._estimated_tick())
	snap["ask"] = {"id": 999, "what": "shield", "until": came + Hand.ASK_TICKS + Hand.HOLD_MOST, "came": came, "for": _client.seat, "source": GUARD, "after": false}
	var bar := _bar()
	var breath: Node = _view._hud.breath_bar
	var old := [bar._raised, bar._last, breath._rolled]
	for pressed: String in ["", "block", "roll", "another"]:
		bar._last = came
		bar._raised = came - 1.0 if pressed == "block" else -INF
		breath._rolled = came - 1.0 if pressed == "roll" else came - 60.0 if pressed == "another" else -INF
		_question().follow(_view)
		t.check(_question().visible == (pressed in ["", "another"]), "pressed '%s': the question is there %s" % [pressed, _question().visible])
	bar._raised = old[0]
	bar._last = old[1]
	breath._rolled = old[2]
	if was.is_empty():
		snap.erase("ask")
	else:
		snap["ask"] = was
	_question().follow(_view)
