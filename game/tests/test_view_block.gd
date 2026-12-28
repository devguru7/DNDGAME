extends "res://tests/test_view_hand.gd"
## A block in a real window: the strip fills while a foe raises its arm, the right button pressed when it says so turns
## the blow aside on the server, too early it does not, and the button held is still the closer look.

const BlockBar := preload("res://view/block_bar.gd")

var _heard: Array = []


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
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(0.6, 0, 6), Vector3(-1, 0, 6))
	await _frames(8)
	await _point(hero, sim.actors[GUARD], 0.0)
	await _in_time(hero)
	await _too_early(hero)
	await _in_vain(hero)
	await _closer(hero)
	await _late(hero)
	await _old_way(hero)
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _bar() -> BlockBar:
	return _view._hud.block_bar


## The guard raises its arm at the hero, who is fresh.
func _attacked(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	guard.attack_ready_at = 0
	guard.windup_until = 0
	hero.max_hp = 200
	hero.hp = 200
	hero.prone = false
	hero.react = "off"
	hero.block_ready_at = 0
	await _until(func() -> bool: return _client.snap.get("block", {}).get("ready", 1) == 0, 60)
	_view._floats._piles.clear()
	_heard.clear()
	sim.Threats.start_swing(sim, guard, hero)


func _told(kind: String) -> Array:
	return _heard.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _over_head(id: int) -> Array:
	return _view._floats._piles.get(id, {"words": []})["words"].map(func(word: Dictionary) -> String: return word["label"].text)


func _over() -> bool:
	return await _until(func() -> bool: return not _told("blocked").is_empty() or not _told("attack").is_empty(), 90)


func _in_time(hero: Node) -> void:
	for first: bool in [false, true]:
		_view._first = first
		await _attacked(hero)
		t.check(await _until(func() -> bool: return _bar().visible, 60) and _bar().word == "ПКМ в конце полосы" and _bar().left > _bar().wide, "the strip comes with the arm: '%s', %.2f s left" % [_bar().word, _bar().left])
		t.check(is_equal_approx(_bar().wide, Hand.block_window(7)), "and knows the window of this hero: %.2f" % _bar().wide)
		t.check(await _until(func() -> bool: return _bar().word == "ПКМ %s!" % Hand.SIDES[_view.figures[GUARD].data.get("side", "over")], 60), "then says when")
		t.check(_bar().left <= _bar().wide - Hand.SCREEN_AHEAD / C.TPS + 0.001, "at %.2f s of %.2f" % [_bar().left, _bar().wide])
		_click(MOUSE_BUTTON_RIGHT)
		t.check(_view.figures[hero.id]._motion.playing() == "guard", "the shield is up on the press")
		_click(MOUSE_BUTTON_RIGHT, false)
		await t.process_frame
		await t.process_frame
		t.check(_bar().word == "закрылись" or not _bar().visible, "and the strip says so: " + _bar().word)
		await _over()
		await _frames(4)
		t.check(hero.hp == 200 and _told("attack").is_empty() and _told("blocked").size() == 1 and _told("blocked")[0]["data"]["kept"], "the blow is turned aside: %s" % [_told("blocked")])
		t.check("БЛОК" in _over_head(hero.id) and not "мимо" in _over_head(GUARD), "it is said over the hero, and the foe has not missed: %s, %s" % [_over_head(hero.id), _over_head(GUARD)])
		t.check("удар отбит" in "\n".join(_view._hud._lines), "and in the journal")
	_view._first = false
	t.groups_done += 1


func _too_early(hero: Node) -> void:
	await _attacked(hero)
	await _until(func() -> bool: return _bar().visible, 60)
	_click(MOUSE_BUTTON_RIGHT)
	_click(MOUSE_BUTTON_RIGHT, false)
	await _frames(3)
	t.check(_bar().word == "рано: рука ещё не вернулась", "at once: '%s'" % _bar().word)
	_client._last_message = {}
	_click(MOUSE_BUTTON_RIGHT)
	_click(MOUSE_BUTTON_RIGHT, false)
	t.check(_client._last_message.is_empty(), "pressing again sends nothing until the arm is back")
	await _over()
	await _frames(4)
	t.check(hero.hp < 200 and _told("blocked").size() == 1 and not _told("blocked")[0]["data"]["kept"], "the hero is struck")
	t.check(_view._hud._toast.text.begins_with("Блок не помог: рано на 0,"), "and told why: " + _view._hud._toast.text)
	t.groups_done += 1


## Turned away: the strip says it does not help before the player tries.
func _in_vain(hero: Node) -> void:
	var yaw: float = _view._yaw
	_view._yaw = wrapf(yaw + PI, -PI, PI)
	await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
	await _attacked(hero)
	t.check(await _until(func() -> bool: return _bar().visible, 60) and _bar().word == "повернитесь к врагу", "with the back to it: " + _bar().word)
	await _over()
	_view._yaw = yaw
	await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
	t.groups_done += 1


## A tap does not touch the look, the button held brings it closer until it is let go.
func _closer(hero: Node) -> void:
	hero.block_ready_at = 0
	await _frames(6)
	_click(MOUSE_BUTTON_RIGHT)
	await t.process_frame
	t.check(not _view._controls.precise, "not at once")
	_click(MOUSE_BUTTON_RIGHT, false)
	for i in 20:
		await t.process_frame
	t.check(not _view._controls.precise, "a tap brings nothing closer")
	_click(MOUSE_BUTTON_RIGHT)
	t.check(await _until(func() -> bool: return _view._controls.precise, 60), "held, it does, while the arm is not back too")
	_click(MOUSE_BUTTON_RIGHT, false)
	t.check(not _view._controls.precise, "let go")
	t.check(not _bar().visible, "with nobody striking there is no strip")
	t.groups_done += 1


func _late(hero: Node) -> void:
	await _attacked(hero)
	await _until(func() -> bool: return _bar().visible, 60)
	t.check(await _until(func() -> bool: return not _bar().visible, 60), "the strip goes with the blow")
	_click(MOUSE_BUTTON_RIGHT)
	_click(MOUSE_BUTTON_RIGHT, false)
	await _frames(4)
	t.check(_view._hud._toast.text == "Блок не помог: поздно", "pressed after it: " + _view._hud._toast.text)
	t.check(hero.hp < 200, "a late press takes nothing back")
	t.groups_done += 1


func _old_way(hero: Node) -> void:
	_server.sim.combat = Combat.OLD
	await _until(func() -> bool: return _client.snap["combat"] == Combat.OLD, 60)
	await _until(func() -> bool: return not _client.snap.has("block"), 60)
	_client._last_message = {}
	_server.sim.actors[GUARD].attack_ready_at = 0
	_server.sim.Threats.start_swing(_server.sim, _server.sim.actors[GUARD], hero)
	await _frames(4)
	_click(MOUSE_BUTTON_RIGHT)
	t.check(_view._controls.precise and _client._last_message.is_empty() and not _bar().visible, "the right button is only a closer look, at once")
	_click(MOUSE_BUTTON_RIGHT, false)
	t.check(not _view._controls.precise, "until it is let go")
	t.groups_done += 1
