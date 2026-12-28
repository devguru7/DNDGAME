extends "res://tests/test_actor2d.gd"
## The pointer of the flat picture: the hero looks at it, and what lies under it is what a press is for. Real movements and presses of
## the mouse in a real window of both sizes: which `target` and `aim` go to the server, and whom the server finds struck.

const Combat := preload("res://core/combat.gd")
const Pointer := preload("res://view2d/pointer2d.gd")

const SIZES := [Vector2i(1366, 768), Vector2i(1920, 1080)]
const YARD := Vector3(-6.5, 0, -2.5)
const NEAR := Vector3(-5.1, 0, -2.5) # at arm's length from there
const AWAY := Vector3(-8, 0, 8) # where nobody is in the way

var _was := Vector2.ZERO # the mouse
var _told: Array = [] # the events of the server


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	_view.practice.set_physics_process(false)
	_server.sim.combat = Combat.NEW
	_server.sim.actors[FOE].max_hp = 9999
	_client.event_received.connect(func(event: Dictionary) -> void: _told.append(event))
	_server.sim.add_hero(FRIEND, "wizard", "Ася")
	_put(FRIEND, AWAY, Vector3.ZERO)
	await _until(func() -> bool: return _view.figures.has(FRIEND) and _view._aiming.new_way())
	for window: Vector2i in SIZES:
		t.root.size = window
		await _frames(2)
		await _turns(window)
		await _blows(window)
	await _strokes()
	await _bodies()
	await _unseen()
	await _hud_free()
	await _as("rogue")
	for window: Vector2i in SIZES:
		t.root.size = window
		await _frames(2)
		await _flights(window)
	await _arrows()
	await _places()
	await _master_too()
	await _close()
	t.root.size = size


# --- the mouse -----------------------------------------------------------------------------------

func _move(to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = to - _was
	_was = to
	t.root.push_input(event, true)


func _button(to: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = to
		event.global_position = to
		event.button_index = button
		event.pressed = down
		t.root.push_input(event, true)


## Where a pixel of the ground is in the window.
func _of(ground: Vector2) -> Vector2:
	var world: Flat = _view.world2d
	return world._sheet.position + (world.ground.position + ground) * world._zoom()


## The mouse goes to this pixel of the ground and stays with it until the camera has come to rest. where: () -> Vector2.
func _follow(where: Callable) -> void:
	for i in 60:
		_move(_of(where.call()))
		await t.process_frame
		var camera: Node = _view._follower
		if camera._aside.distance_to(camera._goal) < 0.02 and _was.distance_to(_of(where.call())) < 0.01:
			break
		camera._aside = camera._aside.lerp(camera._goal, 0.55) # sooner than in the game
	_move(_of(where.call()))
	await t.process_frame
	_view._follower._aside = _view._follower._goal # what is left of its way may still be a whole pixel, and whoever aims now would shoot past his own line
	await t.process_frame


func _on_body(id: int, part := Vector2.ZERO) -> void:
	await _follow(func() -> Vector2: return _view.figures[id].token.middle() + part * _view.figures[id].token.half())


func _on_floor(at: Vector3) -> void:
	await _follow(func() -> Vector2: return Flat.spot(at))


## At the height of the chest over this place, where a blow and a shot go: with discs that is the place itself.
func _over_floor(at: Vector3) -> void:
	await _follow(func() -> Vector2: return Flat.spot(at) - Vector2(0, Token.chest()))


func _hero() -> Node:
	return _server.sim.actors[_client.seat]


func _place(hero: Vector3, foe: Vector3) -> void:
	_put(_client.seat, hero, foe)
	_put(FOE, foe, hero)
	_server.sim.actors[FOE].hp = _server.sim.actors[FOE].max_hp
	t.rest(_hero())
	t.check(await _until(func() -> bool: return _still(FOE) and _view.figures[_client.seat].position.distance_to(_hero().position) < 0.01 and _view._predictor.active()), "they stand there")
	await _frames(2)


## A press of the left button where the mouse is, until the server has told of it: {"sent": what went to the server, "hint": what
## the window promised, "clean": how it landed, "" for a miss and for a hit of the old way, "who": whom it hurt, 0 for nobody}.
func _strike() -> Dictionary:
	t.rest(_hero())
	_hero().vex_until = 0
	_hero().arrows = 20
	t.check(await _until(func() -> bool: return absf(angle_difference(_hero().yaw, _view._yaw)) < 0.001 and _view._my_state()["attack_ready"] <= _client.snap["tick"], 60), "the server knows where he looks")
	await t.process_frame
	var hint: Dictionary = _view._aim.get("shot", _view._aim)
	_told.clear()
	_client._last_message = {}
	_button(_was)
	var sent: Dictionary = _client._last_message.duplicate(true)
	t.check(sent.get("kind", "") == "attack", "the press is a blow: %s" % [sent])
	var over := func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] in ["attack", "whiff", "arrow_lies", "wall"] and event["data"].get("actor", _client.seat) == _client.seat)
	await _until(over, 25)
	await _frames(1)
	var out := {"sent": sent.get("data", {}), "hint": hint.get("clean", ""), "clean": "", "who": 0}
	for event: Dictionary in _told:
		if event["kind"] == "attack" and event["data"]["actor"] == _client.seat and event["data"]["hit"]:
			out.merge({"clean": event["data"].get("clean", ""), "who": event["data"]["target"]}, true)
	return out


func _is_sent(name: String, struck: Dictionary, target: int, at: Vector3, slack := 0.05) -> void:
	var sent: Dictionary = struck["sent"]
	t.check(sent.get("target", -1) == target and Vector2(sent["aim"].x - at.x, sent["aim"].z - at.z).length() < slack, "%s: sent for %d at %s: %s" % [name, target, at, sent])


# --- the look ------------------------------------------------------------------------------------

## From where the hero is drawn to the mouse.
func _yaw_to_mouse() -> float:
	var way: Vector2 = _view.world2d.on_ground(_was) - _view.figures[_view._my_id()].token.middle()
	return atan2(-way.x, -way.y)


## The hero looks at the pointer, wherever the camera has gone after it, as he stands and as he walks with a still mouse.
func _turns(window: Vector2i) -> void:
	await _place(YARD, Vector3(9, 0, 7))
	var room: Vector2 = t.root.get_visible_rect().size
	for share: Vector2 in [Vector2(0.0, -0.3) - (Vector2(0, 0.25) if load("res://view2d/camera2d.gd").rise() != Vector2.ZERO else Vector2.ZERO), Vector2(0.25, 0.1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1), Vector2(0, -1)]:
		_move((room / 2 * (Vector2.ONE + share)).clamp(Vector2.ONE, room - Vector2.ONE))
		for i in 6:
			await t.process_frame
			_view._follower._aside = _view._follower._aside.lerp(_view._follower._goal, 0.6)
		await t.process_frame
		var at: Vector3 = _view.world2d.to_world(_was)
		var name := "%s, the mouse at %s, the camera aside by %s" % [window, share, _view._follower._aside.round()]
		t.check(absf(angle_difference(_view._yaw, _yaw_to_mouse())) < 0.04 and absf(angle_difference(_view.figures[_client.seat].rotation.y, _view._yaw)) < 0.001, "%s: the hero looks there: %.3f, not %.3f" % [name, _view._yaw, _yaw_to_mouse()])
		t.check(Vector2(_view._aim["aim"].x - at.x, _view._aim["aim"].z - at.z).length() < 0.07 and absf(_view._aim["aim"].y - _view._aim["floor"].y - Pointer.CHEST) < 0.001 and _view._aim["target"] == 0, "%s: at the floor there: %s" % [name, _view._aim])
		t.check(await _until(func() -> bool: return absf(angle_difference(_hero().yaw, _view._yaw)) < 0.001, 30), name + ": and so does the one on the server")
	if window != SIZES[0]:
		t.groups_done += 1
		return
	# A walk with a still mouse close by: not a hair of a turn. Far away the turn is that of the way there.
	_move(t.root.get_visible_rect().size / 2)
	_view._follower._aside = Vector2.ZERO # it would take a second to come back
	await _frames(1)
	_move(_of(_view.figures[_client.seat].token.middle() + Vector2(24, 10)))
	await _frames(1)
	var held: float = _view._yaw
	var worst := 0.0
	_keys([KEY_D], true)
	for i in 14:
		await _frames(1)
		worst = maxf(worst, absf(angle_difference(held, _view._yaw)))
	_keys([KEY_D], false)
	t.check(worst < 0.0001 and _hero().position.x > YARD.x + 0.5, "the hero does not tremble as he walks beside a still mouse: %.5f" % worst)
	# On himself, over a panel and in the menu the mouse turns nobody.
	await _frames(3)
	held = _view._yaw
	var me: Vector2 = _view.figures[_client.seat].token.middle()
	for off: Vector2 in [Vector2(6, 6), Vector2(-7, 0), Vector2(0, -8)]:
		_move(_of(me + off))
		await _frames(1)
		t.check(_view._yaw == held, "the mouse on the hero himself turns him no way: %s" % off)
	t.check(Vector2(_view._aim["led"].x - _hero().position.x, _view._aim["led"].z - _hero().position.z).normalized().distance_to(Vector2(-sin(held), -cos(held))) < 0.01, "and a shot goes where he looks: %s" % _view._aim["led"])
	var panel := Panel.new()
	panel.position = _of(me) + Vector2(100, -200)
	panel.size = Vector2(300, 400)
	_view._hud.add_child(panel)
	await _frames(1)
	_move(_of(me) + Vector2(200, 60))
	await _frames(2)
	_client._last_message = {}
	_button(_was)
	t.check(_view._yaw == held and _client._last_message.get("kind", "") != "attack", "over a panel the mouse is the panel's: %.3f, %.3f, %s" % [held, _view._yaw, _client._last_message.get("kind", "")])
	panel.free()
	_move(_was + Vector2(1, 0))
	await _frames(1)
	t.check(absf(angle_difference(_view._yaw, held)) > 0.1, "and past it the hero's again")
	held = _view._yaw
	_view._controls.escape()
	_move(_of(me) + Vector2(-200, 60))
	await _frames(2)
	t.check(_view._hud.menu_open() and _view._yaw == held, "in the menu nobody turns")
	_view._controls.escape()
	_move(_was + Vector2(1, 0))
	await _frames(2)
	t.check(not _view._hud.menu_open() and _view._has_mouse() and absf(angle_difference(_view._yaw, held)) > 0.1, "and after it he does")
	t.groups_done += 1


func _keys(codes: Array, down: bool) -> void:
	for code: Key in codes:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()


# --- blows and shots -----------------------------------------------------------------------------

## A blade at arm's length: whoever is pointed at is struck, and as well as he is pointed at.
func _blows(window: Vector2i) -> void:
	var seen := {}
	for way: Vector2 in ([Vector2(1, 0), Vector2(0, 1), Vector2(-1, -1)] if window == SIZES[0] else [Vector2(0, -1), Vector2(-1, 0)]):
		var step := way.normalized() * 1.4
		await _place(YARD, YARD + Vector3(step.x, 0, step.y))
		var foe: Vector3 = _server.sim.actors[FOE].position
		var aside := way.normalized().orthogonal()
		for part: float in [0.0, 0.7, -0.9, 1.15, 2.6]:
			var off := aside * part
			if not _view.figures[FOE].token._upright():
				off /= maxf(absf(aside.x), absf(aside.y)) # the disc of a foe is square
			await _on_body(FOE, off)
			var name := "%s, a blow to %s, %.2f of the body aside" % [window, way, part]
			var struck := await _strike()
			var on: bool = part < 2.0
			t.check(_view.pointer.found["target"] == (FOE if on else 0), "%s: under the pointer is %d" % [name, _view.pointer.found["target"]])
			if on:
				var to: Vector3 = struck["sent"]["aim"]
				var from: Vector3 = _hero().position
				t.check(struck["sent"]["target"] == FOE and absf(rad_to_deg(Vector2(to.x - from.x, to.z - from.z).angle_to(Vector2(step.x, step.y)))) < 20.0 * absf(part) + 1.0, "%s: sent for the foe: %s" % [name, struck["sent"]])
			t.check(struck["who"] == (FOE if struck["clean"] != "" else 0) and struck["clean"] == struck["hint"], "%s: '%s' was promised, '%s' is what came" % [name, struck["hint"], struck["clean"]])
			t.check(struck["clean"] == ("perfect" if part == 0.0 else "clean" if absf(part) < 1.0 else "poor" if on else ""), "%s: %s" % [name, struck["clean"]])
			seen[struck["clean"]] = true
		t.check(foe == _server.sim.actors[FOE].position, "the foe has stood still")
	t.check(seen.size() == 4, "every kind of a blow was made: %s" % [seen.keys()])
	t.groups_done += 1


## A shot goes where the pointer is, however far the camera has gone after it and however high the foe stands.
func _flights(window: Vector2i) -> void:
	var cases: Array = [["near", Vector3(-8, 0, -1.8), Vector3(-2, 0, -1.8)], ["across the yard", Vector3(-10, 0, 4), Vector3(10, 0, 5)], ["down the picture", Vector3(8, 0, -6), Vector3(7, 0, 6)],
		["up the stairs", Vector3(4, 0, 0), Vector3(16, 0, 0.5)], ["down from the gallery", Vector3(20.2, 0, 0.6), Vector3(12.5, 0, 0)], ["along the gallery", Map.ring_point(90.0), Map.ring_point(118.0)], ["up the ramp", Vector3(8, 0, -12), Vector3(19, 0, -12)]]
	for case: Array in (cases if window == SIZES[0] else cases.slice(1, 4)):
		await _place(case[1], case[2])
		var foe: Vector3 = _server.sim.actors[FOE].position
		var name := "%s, %s" % [window, case[0]]
		var way := Vector2(foe.x - _hero().position.x, foe.z - _hero().position.z).normalized()
		await _on_body(FOE)
		var struck := await _strike()
		_is_sent(name, struck, FOE, foe)
		t.check(struck["sent"]["aim"].y > foe.y + 0.3 and struck["sent"]["aim"].y < foe.y + 2.2 and Vector2(_view._aim["floor"].x - foe.x, _view._aim["floor"].z - foe.z + Token.chest() / Flat.METRE).length() < 0.1 and absf(_view._aim["floor"].y - Map.height_at(_view._aim["floor"].x, _view._aim["floor"].z)) < 0.01, "%s: at the height of his body: %s over %s" % [name, struck["sent"]["aim"], foe])
		t.check(struck["who"] == FOE and struck["clean"] == struck["hint"] and struck["clean"] in ["perfect", "clean"], "%s: the server finds him struck: %s" % [name, struck])
		await _follow(func() -> Vector2: return _view.figures[FOE].token.middle() + way.orthogonal() * 26.0)
		struck = await _strike()
		_is_sent(name + ", beside", struck, 0, foe + Vector3(way.orthogonal().x, 0, way.orthogonal().y) * 26.0 / Flat.METRE, 0.15)
		t.check(struck["who"] == 0 and struck["hint"] == "", "%s: beside him it goes past: %s" % [name, struck])
	t.groups_done += 1


## Another class in the same yard.
func _as(kind: String) -> void:
	_main.practice(kind, "")
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view._predictor.active())
	_view.practice.set_process(false)
	_view.practice.set_physics_process(false)
	_server.sim.brains.clear()
	_server.sim.combat = Combat.NEW
	_client.event_received.connect(func(event: Dictionary) -> void: _told.append(event))
	for id: int in _server.sim.actors:
		var actor: Node = _server.sim.actors[id]
		actor.order = "hold"
		if id not in [_client.seat, FOE]:
			_put(id, AWAY + Vector3(id % 7, 0, 0), Vector3.ZERO)
	_server.sim.actors[FOE].max_hp = 9999
	await _until(func() -> bool: return _view._aiming.new_way())


# --- what is under the pointer -------------------------------------------------------------------

## The side of a blow is that of the hero and not of the window; at the edge of the window too.
func _strokes() -> void:
	await _place(YARD, NEAR)
	for look: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
		var right := look.orthogonal() * -1.0 # x to the right, y down
		var me: Vector2 = _view.figures[_client.seat].token.middle()
		for case: Array in [[right, "left"], [-right, "right"], [-look, "over"], [look, "thrust"], [Vector2.ZERO, "thrust"]]:
			_move(_of(me + look * 30.0 - case[0] * 10.0))
			await t.process_frame
			_view._aiming._sway.clear()
			for i in 4:
				_move(_was + case[0] * 5.0 * _view.world2d._zoom())
			t.check(_view._aiming.swept() == case[1], "looking to %s, the mouse goes to %s: %s" % [look, case[0], _view._aiming.swept()])
	# At the right edge the mouse cannot go on to the right, along the edge it can.
	var room: Vector2 = t.root.get_visible_rect().size
	for case: Array in [[Vector2(0, 1), "left"], [Vector2(0, -1), "right"], [Vector2(-1, 0), "over"], [Vector2(1, 0), "thrust"]]:
		_move(Vector2(room.x - 1, room.y / 2))
		await _frames(1)
		_view._aiming._sway.clear()
		for i in 4:
			_move((_was + case[0] * 20.0).clamp(Vector2.ZERO, room - Vector2.ONE))
		t.check(_view._aiming.swept() == case[1], "at the edge of the window the mouse goes to %s: %s" % [case[0], _view._aiming.swept()])
	await _on_body(FOE)
	_view._aiming._sway.clear()
	_move(_was + Vector2(0, 8) * _view.world2d._zoom())
	_move(_was - Vector2(0, 1) * _view.world2d._zoom())
	var struck := await _strike()
	t.check(struck["sent"].get("stroke", "") in ["left", "thrust"], "a blow says its side: %s" % [struck["sent"]])
	# The right button is the block and nothing else: no closer look, no walk instead of a run.
	_client._last_message = {}
	var event := InputEventMouseButton.new()
	event.position = _was
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	t.root.push_input(event, true)
	t.check(_client._last_message.get("kind", "") == "block", "the right button is a block: %s" % [_client._last_message.get("kind", "")])
	_view._controls.look_closer(1.0)
	_keys([KEY_SHIFT], true)
	t.check(not _view._controls.precise and _view._controls.running(), "held down it slows nobody")
	_keys([KEY_SHIFT], false)
	event = event.duplicate()
	event.pressed = false
	t.root.push_input(event, true)
	t.groups_done += 1


## Two bodies one over the other, a friend and a foe, one in the air, and one's own hero.
func _bodies() -> void:
	var sim: Node = _server.sim
	await _place(YARD, NEAR + Vector3(1, 0, 0))
	var others: Array = sim.actors.keys()
	sim.game_master("spawn", {"what": "guard", "place": 1})
	var second: int = sim.actors.keys().filter(func(id: int) -> bool: return id not in others)[0]
	sim.brains.clear()
	sim.actors[second].order = "hold"
	await _until(func() -> bool: return _view.figures.has(second))
	_put(second, NEAR + Vector3(1.1, 0, 0.45), YARD)
	await _until(func() -> bool: return _still(second))
	await _frames(1)
	for case: Array in [[second, Vector2(-0.1, -0.47)], [FOE, Vector2(0, -0.8)], [second, Vector2(0, 0.66)]]: # the first of them lies on both
		await _on_body(case[0], case[1])
		t.check(_view._aim["target"] == case[0], "of two the one drawn over the other: %d at %s" % [_view._aim["target"], case])
	t.check(_view.figures[FOE].token.covers(_view.figures[second].token.middle() + Vector2(-0.1, -0.47) * _view.figures[second].token.half()), "there was one to choose from")
	_put(second, Vector3(9, 0, 7), YARD)
	_put(FRIEND, NEAR + Vector3(1.1, 0, 0.3), YARD)
	await _until(func() -> bool: return _still(second) and _still(FRIEND))
	await _on_body(FOE, Vector2(0.1, 0.19))
	t.check(_view._aim["target"] == FOE and _view._aim["ally"] == FRIEND, "a friend before a foe: a blow is for one, help for the other: %s" % _view._aim)
	_put(FOE, Vector3(9, 0, 6), YARD)
	sim.charms.append({"id": "fly", "by": FRIEND, "n": 1, "until": sim.tick + 9999, "targets": [FRIEND], "keep": false, "next": 0, "at": Vector3.INF, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0, "felt": {}})
	var friend: Actor2d = _view.figures[FRIEND]
	t.check(await _until(func() -> bool: return roundf(friend.above() * Token.RAISE) >= 3.0), "the friend is in the air: %.2f" % friend.above())
	await _frames(20)
	var up := roundf(friend.above() * Token.RAISE)
	await _follow(func() -> Vector2: return Flat.spot(friend.position) - Vector2(0, up + friend.token.lift() + friend.token.half().y - 1))
	t.check(_view._aim["ally"] == FRIEND, "whoever flies is where he is drawn")
	await _follow(func() -> Vector2: return Flat.spot(friend.position) + Vector2(0, friend.token._radius() + Token.RING))
	t.check(_view._aim["ally"] == 0, "and not where his shadow is")
	sim.charms.clear()
	_put(FRIEND, AWAY, Vector3.ZERO)
	await _until(func() -> bool: return _still(FRIEND))
	t.groups_done += 1


## What the crosshair would not tell the pointer does not either.
func _unseen() -> void:
	var sim: Node = _server.sim
	await _place(Vector3(2, 0, -8), Vector3(8, 0, -12)) # the corridor behind the wall
	await _on_body(FOE)
	var struck := await _strike()
	t.check(_view._aim["target"] == 0 and _view._aim["blocked"] and struck["sent"]["target"] == 0 and struck["who"] == 0, "nobody is aimed at through a wall: %s" % [struck])
	for far: float in [8.0, 3.0]: # beyond earshot, and within it
		await _place(Vector3(-6, 0, 3), Vector3(-6 + far, 0, 3))
		sim.charms.append({"id": "fog_cloud", "by": FRIEND, "n": 1, "until": sim.tick + 9999, "targets": [], "keep": false, "next": 0, "at": _server.sim.actors[FOE].position + Vector3(1, 0, 0), "dir": Vector3.ZERO, "radius": 1.8, "pick": "", "left": 0, "felt": {}})
		t.check(await _until(func() -> bool: return not _view.figures[FOE].visible), "the fog hides him")
		await _on_body(FOE)
		t.check(_view._aim["target"] == (0 if far > C.EARSHOT else FOE) and not _view._aim["blocked"], "%.0f m, in the fog: %s" % [far, _view._aim])
		sim.charms.clear()
		await _until(func() -> bool: return _view.figures[FOE].visible)
	t.groups_done += 1


## The middle of the window is for those who fight there: no crosshair, and what is said stands at the bottom.
func _hud_free() -> void:
	await _place(YARD, NEAR + Vector3(1, 0, 0))
	await _on_body(FOE)
	await _frames(2)
	var hud: Node = _view._hud
	var room: Vector2 = t.root.get_visible_rect().size
	t.check(not hud._crosshair.visible and not hud.zone.visible and not hud.shot_zone.visible, "nothing is drawn around a crosshair there is not")
	t.check(hud._prompt.visible and "Страж" in hud._prompt.text and hud._prompt.position.y > room.y * 0.6, "the foe is told of, at the bottom: %s at %s" % [hud._prompt.text, hud._prompt.position])
	_move(Vector2(room.x - 1, 1))
	for i in 12:
		await _frames(1)
	var me: Vector2 = _view.to_screen(_view.figures[_client.seat].position)
	t.check(me.distance_to(room / 2) > 100.0 and (hud.breath_bar.position + room / 2).distance_to(me + Vector2(0, hud.OFF_BODY)) < 3.0, "the breath is by the hero, not in the middle: %s and %s" % [me, hud.breath_bar.position + room / 2])
	t.groups_done += 1


## A shot flies further than the window shows: an arrow at the edge stands for whoever is there and is seen.
func _arrows() -> void:
	await _place(Vector3(-24, 0, 0.6), Vector3(11, 0, 0.6))
	await _on_floor(Vector3(-23, 0, 0.6))
	await _frames(2)
	var room: Vector2 = t.root.get_visible_rect().size
	t.check(_view.far.marks.has(FOE) and Rect2(Vector2.ZERO, room).has_point(_view.far.marks[FOE][0]) and absf(_view.far.marks[FOE][2] - 35.0) < 0.1 and _view.far.marks[FOE][1].x > 0.99, "an arrow to the right, 35 m: %s" % [_view.far.marks])
	for i in 40: # to the arrow, which moves with the camera
		_move(_view.far.marks[FOE][0])
		await t.process_frame
		_view._follower._aside = _view._follower._aside.lerp(_view._follower._goal, 0.55)
	_move(_view.far.marks[FOE][0])
	await _frames(1)
	t.check(_view._aim["target"] == FOE and _view.to_screen(_view.figures[FOE].position).x > room.x, "the arrow is pointed at, he himself is past the edge: %s" % _view._aim)
	var struck := await _strike()
	_is_sent("at an arrow", struck, FOE, _server.sim.actors[FOE].position, 0.2)
	t.check(struck["who"] == FOE and struck["clean"] == struck["hint"], "and the shot gets there: %s" % [struck])
	await _place(Vector3(-24, 0, 0.6), Vector3(9, 0, -8))
	await _on_floor(Vector3(-23, 0, 0.6))
	await _frames(2)
	t.check(not _view.far.marks.has(FOE), "none for whoever is behind a wall")
	t.groups_done += 1


## What acts at a place gets the place of the floor.
func _places() -> void:
	await _as("wizard")
	for at: Vector3 in [Vector3(2, 0, 3), Vector3(15, 0, 0), Vector3(20, 0, 0)]:
		await _place(Vector3(8, 0, 0), Vector3(-9, 0, -7))
		await _on_floor(at)
		var shown: Dictionary = _view._place(1, false, _view._aim, _view._yaw)
		var there: Vector3 = shown["aim"]
		# Beside it by a pixel or so: a mouse that goes after a place and a camera that goes after the mouse need not come to rest. The height is that of the very spot.
		t.check(shown["reason"] == "" and Vector2(there.x - at.x, there.z - at.z).length() < 0.1 and absf(there.y - Map.height_at(there.x, there.z) - Pointer.CHEST) < 0.001, "a fireball over %s: %s" % [at, shown])
		shown = _view._place(2, false, _view._aim, _view._yaw)
		var end := at if at.x < 16 else Vector3(8 + C.MISTY_RANGE - 0.3, 0, 0) # no further than such a step goes
		t.check(shown["reason"] == "" and Vector2(shown["aim"].x - end.x, shown["aim"].z - end.z).length() < 0.5, "a step through the air to %s: %s" % [at, shown])
	# The weak places: the rope and the lock of the wicket, each at a height of its own.
	var sim: Node = _server.sim
	for thing: String in ["rope", "wicket"]:
		var point: Vector3 = C.ROPE_POINT if thing == "rope" else Map.BRACES[thing]["point"]
		await _place(Vector3(point.x - 5, 0, point.z + 3), Vector3(-9, 0, -7))
		await _over_floor(point)
		var before: int = sim.rope_hp if thing == "rope" else sim.mission.braces[thing]
		var hint: Dictionary = _view._aim.get("shot", {})
		var struck := await _strike()
		t.check(struck["sent"]["target"] == 0 and struck["sent"]["rope"] == (thing == "rope") and struck["sent"]["brace"] == ("" if thing == "rope" else thing) and absf(struck["sent"]["aim"].y - point.y) < 0.05, "%s: is sent for: %s" % [thing, struck["sent"]])
		t.check(hint.get("by") is String and hint["by"] == thing and hint["clean"] in ["perfect", "clean"] and (sim.rope_hp if thing == "rope" else sim.mission.braces[thing]) < before, "%s: the shot is promised and hurts it: %s" % [thing, hint])
	# In the old way the d20 decides, and the pointer only says whom it is thrown for.
	sim.combat = Combat.OLD
	await _until(func() -> bool: return not _view._aiming.new_way())
	await _place(YARD, YARD + Vector3(7, 0, 1))
	for case: Array in [[Vector2.ZERO, 20], [Vector2(-0.8, 0.8), 20], [Vector2.ZERO, 1]]:
		await _on_body(FOE, case[0])
		sim.dice._queue.clear()
		sim.dice.script_faces([case[1], case[1]])
		var thrown := await _strike()
		_is_sent("the old way", thrown, FOE, sim.actors[FOE].position, 0.55)
		t.check(thrown["who"] == (FOE if case[1] == 20 else 0), "the old way, %s: a %d decides, not the hand: %s" % [case[0], case[1], thrown])
	sim.dice._queue.clear()
	t.groups_done += 1


## A master in a body turns it and strikes with it the same way.
func _master_too() -> void:
	_main.host(Ports.spare())
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.seat >= 0 and not _client.snap.is_empty() and _view._welcomed)
	_client.send_command("start", {"scene": "yard"})
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view.figures.has(FOE))
	_client.send_command("take", {"id": FOE})
	t.check(await _until(func() -> bool: return _view._body_id == FOE and _view._predictor.active()), "the master is in a body")
	for off: Vector2 in [Vector2(60, 0), Vector2(-30, 40)]:
		_move(_of(_view.figures[FOE].token.middle() + off))
		var looks := func() -> bool: # the camera goes aside with the mouse, so the way from the body to the pointer is not quite `off` for long
			var way: Vector2 = _view.world2d.on_ground(_was) - _view.figures[FOE].token.middle()
			return absf(angle_difference(_server.sim.actors[FOE].yaw, atan2(-way.x, -way.y))) < 0.01
		t.check(await _until(looks, 40), "it looks at the pointer: %.2f" % _server.sim.actors[FOE].yaw)
	_client._last_message = {}
	_button(_was)
	t.check(_client._last_message.get("kind", "") == "attack", "and strikes: %s" % [_client._last_message.get("kind", "")])
	t.groups_done += 1
