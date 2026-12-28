extends "res://tests/test_pointer2d.gd"
## The practice yard in the flat picture (view/practice.gd, view/school.gd): the new way, the basics first and only their keys on the screen, a dummy
## that strikes when the lesson is about it, a lesson for the games of the class; nothing runs out; after three games it tells the usual error.

const School := preload("res://view/school.gd")
const Ease := preload("res://core/games/ease.gd")
const Ring := preload("res://core/games/ring.gd")
const Deck := preload("res://core/games/deck.gd")


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	Deck.on = true
	_error()
	await _open()
	t.root.size = SIZES[0]
	for kind: String in ["fighter", "wizard", "priest"]:
		Settings.put("schooled", false)
		await _into(kind)
		await _basics(kind)
		await _of_class(kind)
	await _again()
	await _close()
	Deck.on = false
	t.root.size = size
	t.groups_done += 1


func _yard() -> Node:
	return _view.practice


func _into(kind: String) -> void:
	_main.practice(kind, "")
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view._predictor.active() and _view._aiming.new_way() and _view.figures.has(FOE) and _view.figures.has(4))
	_client.event_received.connect(func(event: Dictionary) -> void: _told.append(event))
	_told.clear()
	await _frames(5)


func _moves(to: Vector3) -> void:
	_put(_client.seat, to, _server.sim.actors[FOE].position)
	await _until(func() -> bool: return _still(_client.seat), 60)


func _lesson() -> String:
	return _yard().lessons()[_yard().step][2]


## The usual error out of what was pressed, and what is advised for it.
func _error() -> void:
	var school := School.new()
	var card: Dictionary = Deck.all().filter(func(one: Dictionary) -> bool: return one["engine"] == "ring" and one["params"]["zones"] == 1)[0]
	for row: Array in [[-40.0, "рано на 40 мс", "hard", false], [70.0, "поздно на 70 мс", "plain", true], [-110.0, "рано на 110 мс", "soft", true], [0.0, "вовремя", "hard", false]]:
		school.offs = []
		t.check(school.advice() == "", "nothing is said of nothing")
		for i in School.GAMES:
			var game := Deck.challenge(card["id"], {}, i, 1.0)
			school.saw("ring", game, [[Ring.PRESS, 0, int(game["steps"][0]["at"] + row[0])]])
		var said := school.advice()
		t.check(row[1] in said and "«%s»" % Ease.FEEL_NAMES[row[2]] in said and ("проверка задержки" in said) == row[3], "%d ms: %s" % [row[0], said])
	t.check(Ease.advised(57.0) == "hard" and Ease.advised(58.0) == "plain" and Ease.advised(91.0) == "soft", "the borders")


func _basics(kind: String) -> void:
	var sim: Node = _server.sim
	var guard: Vector3 = sim.actors[FOE].position
	t.check(sim.combat == Combat.NEW and _yard().step == 0 and _lesson() == "walked" and "W A S D" in _view._hud._objective.text, "%s: the new way, from the beginning: %s" % [kind, _view._hud._objective.text])
	var line: String = _view._hud._abilities.text
	t.check("ПКМ блок" in line and "Tab" in line and not "Чат" in line and not "Сумка" in line and not Settings.key_name("skill3") + " " in line, "%s: only the first keys: %s" % [kind, line])
	_keys([KEY_S], true)
	t.check(await _until(func() -> bool: return _yard().step == 1, 240), "%s: he walks" % kind)
	_keys([KEY_S], false)
	await _moves(guard + Vector3(-1.3 if kind == "fighter" else -4.0, 0, 0))
	await _on_body(FOE)
	t.check(sim.actors[FOE].windup_until == 0, "%s: the dummy does not strike yet" % kind)
	await _strikes()
	t.check(_yard().step == 2, "%s: he strikes: lesson %s" % [kind, _lesson()])
	# The dummy strikes whoever stands by it.
	await _moves(guard + Vector3(-1.3, 0, 0))
	await _on_body(FOE)
	t.check(await _until(func() -> bool: return sim.actors[FOE].windup_until > 0, 150), "%s: the dummy strikes" % kind)
	for i in 3:
		await _until(func() -> bool: return sim.actors[FOE].windup_until > 0 and sim.actors[FOE].windup_until - _view._blow_tick() <= 4.0, 200)
		_button(_was, MOUSE_BUTTON_RIGHT)
		if await _until(func() -> bool: return _yard().step == 3, 30):
			break
	t.check(_yard().step == 3, "%s: he blocks" % kind)
	for i in 3:
		await _moves(guard + Vector3(-1.3, 0, 0))
		await _until(func() -> bool: return sim.actors[FOE].windup_until > 0 and sim.actors[FOE].windup_until - _view._blow_tick() <= 4.0, 200)
		_keys([KEY_A, KEY_SPACE], true)
		await _frames(3)
		_keys([KEY_A, KEY_SPACE], false)
		if await _until(func() -> bool: return _yard().step == 4, 40):
			break
	t.check(_yard().step == 4 and _hero().hp > 0, "%s: he rolls away" % kind)
	await _until(func() -> bool: return sim.actors[FOE].windup_until == 0, 90)
	await _moves(guard + Vector3(-4.0, 0, 0))
	await _on_body(4 if kind == "priest" else FOE)
	_keys([KEY_Q], true)
	await _frames(16)
	_keys([KEY_Q], false)
	if kind == "wizard": # the main bonus action is a card of the book
		_enter()
		_view._living.close()
	t.check(await _until(func() -> bool: return _yard().step == 5, 60), "%s: the bonus action: %s" % [kind, _view._hud._toast_text])
	await _moves(sim.actors[4].position + Vector3(-1.2, 0, 0))
	await _on_body(4)
	await _until(func() -> bool: return _hero().attack_ready_at <= sim.tick, 200) # the blow and the help are the same action
	_keys([KEY_E], true)
	_keys([KEY_E], false)
	t.check(await _until(func() -> bool: return _yard().step == 6, 60), "%s: he helps: %s" % [kind, _view._hud._toast_text])
	await _frames(3)
	t.check(Settings.read("schooled") and "Чат" in _view._hud._abilities.text, "%s: and now all the keys" % kind)


func _enter() -> void:
	_keys([KEY_ENTER], true)
	_keys([KEY_ENTER], false)


func _left(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = _was
	event.global_position = _was
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	t.root.push_input(event, true)


## The left button, and the game it opens is played to the middle of every zone.
func _strikes(off := 0.0) -> void:
	var sim: Node = _server.sim
	_told.clear()
	await _until(func() -> bool: return _hero().attack_ready_at <= sim.tick and _hero().hands_at <= sim.tick and _view._controls._hand_free(), 400)
	await _until(func() -> bool: return not _client.snap.get("next", {}).is_empty(), 20) # no card for a class without a game
	_left(true)
	var games: Control = _view._games
	await _frames(2)
	if not games.busy() or games.panel.game["engine"] != "sling": # a spark is thrown by letting go
		_left(false)
	while games.busy():
		var panel: Control = games.panel
		var game: Dictionary = panel.game
		var next: int = panel.inputs.size()
		if game["engine"] == "ring" and next < game["steps"].size() and panel.now() - int(panel.ctx.get("late", 0)) >= game["steps"][next]["at"] + off:
			_button(_was)
		if game["engine"] == "sling" and panel.now() >= game["steps"][0]["at"] + off and not panel.ended:
			_left(false)
		await t.process_frame
	await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] in School.STRIKES), 40)


func _of_class(kind: String) -> void:
	var sim: Node = _server.sim
	var guard: Vector3 = sim.actors[FOE].position
	match kind:
		"fighter":
			await _moves(guard + Vector3(-1.3, 0, 0))
			await _on_body(FOE)
			t.check(_lesson() == "graded", "his game")
			for i in School.GAMES:
				await _strikes()
			t.check(_lesson() == "blocked" and "Обычно вы жмёте" in _view.practice.text(), "three games and the usual error: " + _view.practice.text())
			for i in 4:
				await _until(func() -> bool: return sim.actors[FOE].windup_until > 0 and sim.actors[FOE].windup_until - _view._blow_tick() <= 4.0, 200)
				_view._controls._mouse(InputEventMouseMotion.new())
				var way: String = sim.actors[FOE].stroke
				sim.command(_client.seat, "block", {"moment": float(sim.tick), "side": way})
				if await _until(func() -> bool: return _lesson() == "open", 30):
					break
			t.check(_lesson() == "open", "a counter block")
			await _strikes()
			t.check(_lesson() == "attack", "and the blow at whoever is open: %s" % _lesson())
		"wizard":
			t.check(_lesson() == "graded", "his game")
			_enter()
			t.check(_lesson() == "leaf", "Enter goes on")
			_keys([KEY_1], true)
			_keys([KEY_1], false)
			t.check(await _until(func() -> bool: return _lesson() == "laid", 30), "the leaf")
			_view._living.close()
		"priest":
			t.check(_yard().lessons()[6][0] == _yard().LESSONS["priest"][0][0], "no game on the left button, no lesson of it")
	# Nothing runs out.
	var full: Array = _hero().slots.duplicate()
	_hero().slots.fill(0)
	await _frames(4)
	t.check(_hero().slots == full and (kind == "fighter" or full[0] > 0), "%s: the slots are back" % kind)
	while _yard().step < _yard().lessons().size():
		_enter()
	await _frames(3)
	t.check("Готово" in _view._hud._objective.text and "бьёт в ответ" in _view._hud._objective.text, "%s: the end: %s" % [kind, _view._hud._objective.text])


## Who has been through the basics begins with his class.
func _again() -> void:
	await _into("fighter")
	t.check(_yard().step == 0 and _lesson() == "graded" and "Чат" in _view._hud._abilities.text, "the second time it begins with the class: " + _yard().text())
