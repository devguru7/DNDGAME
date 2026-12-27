extends "res://tests/test_view_roll.gd"
## The way out and eluding in a real window, on one real key: let go early the hero walks away from the guard untouched, held down
## the guard strikes with disadvantage; the screen says which of the two it is, how long, and why it ended.

const Clock := preload("res://core/clock.gd")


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
	await _away(hero)
	await _elusive(hero)
	await _no_action(hero)
	await _held_fast(hero)
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _beside(hero: Node) -> void:
	hero.disengage_until = 0
	hero.eluding_until = 0
	var guard: Node = _server.sim.actors[GUARD]
	guard.reaction_ready_at = 0
	guard.attack_ready_at = 0
	_put(GUARD, OPEN + Vector3(1.4, 0, 0), OPEN)
	await _rested(hero)


func _said() -> String:
	return _view._resources(_view._my_state(), _view._estimated_tick())


func _away(hero: Node) -> void:
	for out: bool in [false, true]:
		await _beside(hero)
		if out:
			_steer(KEY_X, true)
			await _frames(3)
			t.check(hero.disengage_until == 0, "it waits to be let go")
			_steer(KEY_X, false)
			t.check(await _until(func() -> bool: return "Отход: вслед не ударят, " + Clock.HALF_ROUND in _said(), 60) and hero.eluding_until == 0, "the screen says so: " + _said())
			t.check(hero.attack_ready_at > _server.sim.tick + C.ROUND - 40, "it has cost the action")
		_steer(KEY_S, true) # the look is at the guard: straight back
		await _until(func() -> bool: return hero.position.distance_to(OPEN) > 1.6, 90)
		_steer(KEY_S, false)
		await _until(func() -> bool: return _server.sim.held.is_empty(), 60)
		await _frames(6)
		t.check(_told("attack").is_empty() == out and (hero.hp == 200) == out, "out %s: %d of 200, %s" % [out, hero.hp, _told("attack")])
		if out:
			t.check("отходит: %s вслед не ударят" % Clock.HALF_ROUND in "\n".join(_view._hud._lines), "and the journal")
	t.groups_done += 1


func _elusive(hero: Node) -> void:
	await _beside(hero)
	t.check("X Отход, держать — уклонение" in _view._abilities(_view._my_state(), _view._estimated_tick()), "the line of the keys")
	t.check(not _view.figures[hero.id].calm, "nothing is seen before it")
	_steer(KEY_X, true)
	t.check(await _until(func() -> bool: return hero.eluding_until > _server.sim.tick, 90) and hero.disengage_until == 0, "held, it is the other one")
	_steer(KEY_X, false)
	t.check(await _until(func() -> bool: return "Уклонение, пока не бьёте сами: " in _said(), 60) and _view.figures[hero.id].calm, "said and seen: " + _said())
	await _frames(6)
	t.check(hero.disengage_until == 0, "letting go adds nothing")
	var sim: Node = _server.sim
	var one: float = Hand.chance(sim.actors[GUARD].stats["attack"], _view._my_state()["ac"], false, false)
	sim.Threats.start_swing(sim, sim.actors[GUARD], hero)
	t.check(await _until(func() -> bool: return not _told("attack").is_empty(), 120), "the guard strikes")
	var blow: Dictionary = _told("attack")[0]["data"]
	t.check(blow["dis"] and blow["chance"] == roundi(one * one * 100.0) and "помеха" in "\n".join(_view._hud._lines), "with disadvantage: %s" % blow)
	hero.hp = 100
	hero.bonus_ready_at = 0
	_steer(KEY_2, true)
	await _frames(2)
	_steer(KEY_2, false)
	t.check(await _until(func() -> bool: return not _told("elude_over").is_empty(), 60) and _view._hud._toast_text.begins_with("Уклонение кончилось: "), "an ability ends it: " + _view._hud._toast_text)
	t.check(await _until(func() -> bool: return not _view.figures[hero.id].calm and "Уклонение" not in _said(), 60), "and nothing is promised any more")
	t.groups_done += 1


func _no_action(hero: Node) -> void:
	for held: bool in [false, true]:
		await _beside(hero)
		hero.bonus_ready_at = 0
		hero.reaction_ready_at = 0
		hero.attack_ready_at = _server.sim.tick + 9999
		_view._hud._toast_text = ""
		_steer(KEY_X, true)
		await _frames(24 if held else 2)
		_steer(KEY_X, false)
		t.check(await _until(func() -> bool: return _view._hud._toast_text.begins_with("Действие этого хода уже потрачено: ещё "), 60) and hero.disengage_until == 0 and hero.eluding_until == 0, "held %s: refused, and told: %s" % [held, _view._hud._toast_text])
		var bar: Control = _view._hud.turn_bar
		t.check(bar.visible and not bar.plates[0][1] and bar.plates[1][1] and bar.plates[2][1], "held %s: the plates say what is spent: %s" % [held, bar.plates])
		t.check(not bar.get_rect().intersects(_view._hud._abilities.get_rect()) and not bar.get_rect().intersects(_view._hud._prompt.get_rect()), "held %s: and lie on no words" % held)
	_server.sim.combat = Combat.OLD
	t.check(await _until(func() -> bool: return not _view._hud.turn_bar.visible, 60), "the old way has no turns to show")
	_server.sim.combat = Combat.NEW
	t.groups_done += 1


## A grip: the prompt promises how long to hold E, the strip fills, let go it is gone for nothing, held to the end the hero is free.
func _held_fast(hero: Node) -> void:
	await _beside(hero)
	var guard: Node = _server.sim.actors[GUARD]
	t.check(_server.sim.Powers.hold(_server.sim, guard, hero) == "", "held")
	var bar: Control = _view._hud.wrest_bar
	t.check(await _until(func() -> bool: return int(_view.client.snap.get("wrest", 0)) > 0, 90) and not bar.visible, "the server says that something holds")
	var needs: int = _server.sim.Wrest.needs(_server.sim, hero)
	var said: String = _view._held_fast(_view._my_state(), _view._estimated_tick())
	t.check(said == "E — держать %s: вырваться из хватки" % _view.Hand.seconds(needs), "the prompt: " + said)
	_steer(KEY_E, true)
	t.check(await _until(func() -> bool: return bar.visible and bar.part > 0.2, 90), "the strip fills")
	var part: float = bar.part
	await _frames(6)
	t.check(bar.part > part and bar.word != "", "and goes on")
	_steer(KEY_E, false)
	t.check(await _until(func() -> bool: return not bar.visible, 60) and hero.grappled_by == GUARD and hero.attack_ready_at == 0, "let go: held still, nothing is spent")
	_steer(KEY_E, true)
	var began: int = _server.sim.tick
	t.check(await _until(func() -> bool: return hero.grappled_by == 0, 400) and absi(_server.sim.tick - began - needs) < 12, "free in the time that was promised: %d of %d" % [_server.sim.tick - began, needs])
	_steer(KEY_E, false)
	t.check(await _until(func() -> bool: return "вырывается: из хватки" in "\n".join(_view._hud._lines), 60), "and the journal")
	t.groups_done += 1
