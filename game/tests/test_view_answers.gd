extends "res://tests/test_view_block.gd"
## The answer by hand in a real window: the question comes with the blow and says what the server then does, R pressed while it
## is there answers, later it does not, and R held down goes through the settings.

const Answers := preload("res://sim/answers.gd")
const AnswerBar := preload("res://view/answer_bar.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_asked()
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	_view._controls = Held.new()
	_view._controls.setup(_view)
	var hero: Node = sim.actors[_client.seat]
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(0.6, 0, 6), Vector3(-1, 0, 6))
	await _frames(8)
	await _answers(hero)
	await _too_late(hero)
	await _zone(hero)
	await _settings(hero)
	await _without(hero)
	await _gone(hero)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## The words of every question there is.
func _asked() -> void:
	var who := func(id: int) -> String: return {2: "Ива", 100: "Страж"}[id]
	var me := {"id": 1, "line": "storm"}
	for case: Array in [
			[{"what": "shield", "for": 1, "source": 100, "after": false, "now": 70, "then": 45}, "Щит", "бьёт Страж · сила удара 45% вместо 70%"],
			[{"what": "shield", "for": 1, "source": 0, "after": false}, "Щит", ""],
			[{"what": "protect", "for": 2, "source": 100, "after": false, "now": 70, "then": 49}, "%s: Ива" % Hand.ASKED["protect"], "бьёт Страж · сила удара 49% вместо 70%"],
			[{"what": "rebuke", "for": 1, "source": 100, "after": true}, Hand.ASKED_AFTER["rebuke"], "вас ранил: Страж"],
			[{"what": "evade", "for": 1, "source": 100, "after": false, "now": 80, "then": 50, "kind": "wave"}, Hand.ASKED["evade"], "бьёт Страж · волна: половина урона вместо 80% · тратит заряд"],
			[{"what": "evade", "for": 1, "source": 0, "after": false, "now": 55, "then": 0, "kind": "beam"}, Hand.ASKED["evade"], "луч: урона не будет вместо 55% · тратит заряд"],
			[{"what": "inspire", "for": 1, "source": 0, "after": false, "now": 55, "then": 30, "kind": "beam"}, Hand.ASKED["inspire"], "луч: 30% урона вместо 55% · тратит вдохновение"],
			[{"what": "bardic", "for": 1, "source": 0, "after": false, "now": 80, "then": 69, "kind": "cargo"}, Hand.ASKED["bardic"], "груз: 69% урона вместо 80% · тратит кость"]]:
		var said := HandView.asked(case[0], me, who)
		t.check(said[0] == case[1] and (said[1].begins_with(case[2]) if case[2] != "" else not "Страж" in said[1] and not "%" in said[1]), "%s" % [said])
	for line: String in ["storm", "infernal"]:
		t.check(HandView.asked({"what": "kin_answer", "for": 1, "source": 100, "after": true}, {"id": 1, "line": line}, who)[0] == HandView.Kin.GIFTS[HandView.KIN_ANSWERS[line]]["name"], "%s: its own gift" % line)
	for what: String in Hand.ASKED.keys() + Hand.ASKED_AFTER.keys():
		t.check(HandView.asked({"what": what, "for": 1, "source": 100, "after": false}, me, who)[0] != "", "%s has a name" % what)
	t.groups_done += 1


func _question() -> AnswerBar:
	return _view._hud.answer_bar


func _tap_r(down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.pressed = down
	_view._unhandled_input(event)


## The guard strikes, and the question is on the screen.
func _struck_at(hero: Node) -> bool:
	hero.reaction_ready_at = 0
	hero.shield_until = 0
	hero.slots = [4, 3, 2]
	await _attacked(hero)
	return await _until(func() -> bool: return _question().visible, 90)


func _answers(hero: Node) -> void:
	for first: bool in [false, true]:
		_view._first = first
		t.check(not _question().visible, "nothing is asked before")
		t.check(await _struck_at(hero), "the question comes with the blow")
		var ask: Dictionary = _client.snap["ask"]
		t.check(_question().title == "R — Щит" and "вместо %d%%" % ask["now"] in _question().line and _question().left > 0.3, "%s, %s, %.2f left" % [_question().title, _question().line, _question().left])
		t.check(not _bar().visible, "there is nothing left to block")
		await _until(func() -> bool: return _question().left < 0.45, 60)
		t.check(_question().visible and _view.figures[GUARD]._windup > 0.0, "the arm of the guard is still up: %.2f, %.2f left" % [_view.figures[GUARD]._windup, _question().left])
		_client._last_message = {}
		_tap_r()
		t.check(not _client._last_message.is_empty(), "answered as the key goes down, not as it is let go")
		_tap_r(false)
		_client._last_message = {}
		_tap_r()
		_tap_r(false)
		t.check(_client._last_message.is_empty() and _view._controls.waiting.is_empty(), "a second press on the same question sends nothing")
		await _over()
		await _frames(4)
		t.check(hero.reaction_ready_at > 0 and hero.slots[0] == 3 and _told("attack")[0]["data"]["chance"] == ask["then"], "the Shield is up, and as much comes through as was said: %s" % [_told("attack")])
		t.check(not _question().visible, "and the question is gone")
	_view._first = false
	t.groups_done += 1


func _too_late(hero: Node) -> void:
	t.check(await _struck_at(hero), "asked")
	t.check(await _until(func() -> bool: return not _question().visible, 90), "it goes by itself")
	_tap_r()
	_tap_r(false)
	t.check(_view._hud._toast.text.begins_with("Сейчас отвечать не на что"), "pressed after it: " + _view._hud._toast.text)
	await _over()
	await _frames(4)
	t.check(hero.slots[0] == 4 and _told("attack").size() == 1 and hero.asks, "nothing is spent, and the setting is as it was")
	t.groups_done += 1


## The crate comes down on the hero: what each help would leave is on the screen, and that much comes.
func _zone(hero: Node) -> void:
	var sim: Node = _server.sim
	for what: String in Hand.NO_REACTION:
		hero.hp = hero.max_hp
		hero.reaction_ready_at = sim.tick + 9999 # it takes none
		hero.bardic_until = sim.tick + 9999 if what == "bardic" else 0
		hero.inspiration = what == "inspire"
		_put(hero.id, C.CARGO_CENTER, C.CARGO_CENTER + Vector3(5, 0, 0))
		sim.cargo = "intact"
		sim.settle_at = 0
		_heard.clear()
		sim.break_rope("рука")
		t.check(await _until(func() -> bool: return _question().visible, 200), "%s: asked under the crate" % what)
		var ask: Dictionary = _client.snap.get("ask", {})
		t.check(_question().title == "R — " + Hand.ASKED[what] and "груз: %d%% урона вместо %d%%" % [ask["then"], ask["now"]] in _question().line, "%s, %s" % [_question().title, _question().line])
		_tap_r()
		_tap_r(false)
		t.check(await _until(func() -> bool: return not _told("cargo_hit").is_empty(), 90), "%s: it has come" % what)
		await _frames(4)
		t.check(_told("cargo_hit")[0]["data"]["victims"][0]["part"] == ask["then"] and _told("helped").size() == 1 and hero.bardic_until == 0 and not hero.inspiration, "%s: as much as was said: %s" % [what, _told("cargo_hit")])
		t.check(_view._hud._log.text.contains("урон %d%% вместо %d%%" % [ask["then"], ask["now"]]), "%s: and it is written down" % what)
	hero.hp = hero.max_hp
	hero.reaction_ready_at = 0
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(0.6, 0, 6), Vector3(-1, 0, 6))
	await _frames(8)
	t.groups_done += 1


## Held: on to the next setting, and round again.
func _settings(hero: Node) -> void:
	t.check("по подсказке" in _view._reaction_name(_view._my_state()), _view._reaction_name(_view._my_state()))
	for row: Array in C.REACTIONS["wizard"] + [Hand.ASK_WAY]:
		_tap_r()
		_view._controls.hold_on(Hand.RULE_AFTER / 2)
		t.check(_view._controls.waiting[KEY_R]["tap"] == "react", "not yet")
		_view._controls.hold_on(Hand.RULE_AFTER / 2 + 0.01)
		_tap_r(false)
		t.check(await _until(func() -> bool: return HandView.chosen(_view._my_state(), true) == row[0], 60) and hero.asks == (row[0] == Hand.ASK), "%s: on the server too" % row[0])
		t.check(HandView.answer(row, true) in _view._hud._toast.text, "it is said which: " + _view._hud._toast.text)
	_tap_r()
	t.check(_view._controls.waiting.has(KEY_R), "pressed before anybody asks")
	_tap_r(false)
	await _frames(2)
	t.check(hero.asks and _view._hud._toast.text.begins_with("Сейчас отвечать не на что"), "a tap after it is only a tap: " + _view._hud._toast.text)
	t.groups_done += 1


## The player is gone in the middle of it: the server strikes in the next tick.
func _gone(hero: Node) -> void:
	t.check(await _struck_at(hero), "asked")
	var sim: Node = _server.sim
	t.check(sim.held.size() == 1, "it waits")
	t.check(sim.away.is_empty(), "everybody is at the table")
	sim.held[0]["until"] += 6000
	await _leave()
	t.check(await _until(func() -> bool: return sim.held.is_empty(), 200) and hero.hp < 200 and sim.away == [hero.seat], "it does not wait for whoever is gone: %s" % [sim.away])
	t.groups_done += 1


## In the old way R goes through the settings on the press, and nothing is asked.
func _without(hero: Node) -> void:
	_server.sim.combat = Combat.OLD
	t.check(await _until(func() -> bool: return _client.snap["combat"] == Combat.OLD and not _client.snap.has("ask"), 60), "the old way")
	t.check(not "подсказке" in _view._reaction_name(_view._my_state()), _view._reaction_name(_view._my_state()))
	hero.react = "save"
	await _frames(6)
	_tap_r()
	t.check(await _until(func() -> bool: return hero.react == "first", 60) and _view._controls.waiting.is_empty(), "at once: " + hero.react)
	_tap_r(false)
	hero.reaction_ready_at = 0
	_server.sim.actors[GUARD].attack_ready_at = 0
	_heard.clear()
	_server.sim.Threats.start_swing(_server.sim, _server.sim.actors[GUARD], hero)
	t.check(await _until(func() -> bool: return _question().visible or not _told("attack").is_empty(), 120) and not _question().visible, "no question")
	_server.sim.combat = Combat.NEW
	hero.asks = true
	await _until(func() -> bool: return _client.snap["combat"] == Combat.NEW, 60)
	t.groups_done += 1
