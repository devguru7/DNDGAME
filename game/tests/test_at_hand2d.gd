extends "res://tests/test_pointer2d.gd"
## The key of deeds and the wheel over whoever stands at arm's length (view/at_hand.gd): what is written over him is what the press sends,
## and what is sent the server does. The former deeds of the key come first; out of reach the wheel is the camera's.

const Abilities := preload("res://core/abilities.gd")

const HERE := Vector3(-8, 0, 5)
const Offer := preload("res://view2d/offer2d.gd")
const MATE := 21


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	for kind: String in ["wizard", "fighter", "barbarian", "paladin"]:
		await _as(kind)
		_hero().react = "off"
		_hero().asks = false
		await _foe_at_hand(kind)
		if kind == "wizard":
			await _mate()
			await _former()
			await _old()
	await _close()
	t.root.size = size
	t.groups_done += 1


func _tap(code: int, shift := false) -> Dictionary:
	_client._last_message = {}
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.shift_pressed = shift
		event.pressed = down
		t.root.push_input(event, true)
		if down:
			_client.set_meta("sent", _said())
	return _client.get_meta("sent")


## The last command: its kind and what is in it, {} for none.
func _said() -> Dictionary:
	return {} if _client._last_message.is_empty() else {"kind": _client._last_message["kind"], "data": _client._last_message["data"].duplicate(true)}


func _notch(down: bool) -> Dictionary:
	_client._last_message = {}
	_view.at_hand._turned = -9999
	_button(_was, MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP)
	return _said()


func _written() -> String:
	return "\n".join(_view.at_hand.words())


func _join_mate(at: Vector3) -> void:
	_server.sim.add_hero(MATE, "rogue", "Ася")
	_put(MATE, at, HERE)
	await _until(func() -> bool: return _view.figures.has(MATE) and _still(MATE))


## The partner of the training yard lies or stands; far away either way.
func _others(hp: int) -> Array:
	var out: Array = _server.sim._heroes().filter(func(one: Node) -> bool: return one != _hero() and one.id != MATE)
	for one: Node in out:
		one.hp = hp
	return out


func _rests() -> void:
	t.rest(_hero())
	_hero().shoved = false
	for id: int in [FOE, MATE, _client.seat]:
		if _server.sim.actors.has(id):
			_server.sim.actors[id].aided_until = 0
	await _until(func() -> bool: return _view._my_state()["attack_ready"] <= _client.snap["tick"] and _view.figures[FOE].data.get("aided", 0) <= _client.snap["tick"], 60)
	await _frames(2)


func _foe_at_hand(kind: String) -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	await _rests()
	var foe: Node = _server.sim.actors[FOE]
	var shoves: bool = kind in ["fighter", "barbarian"]
	var partner := _others(0)
	await _until(func() -> bool: return not "преимуществом" in _written(), 60)
	t.check(_view.at_hand.whom() == FOE and not partner.is_empty() and not "преимуществом" in _written() and _tap(KEY_E).get("kind", "") != "help", "%s: alone there is nobody to help: %s" % [kind, _written()])
	_others(20)
	await _join_mate(HERE + Vector3(3.4, 0, 0))
	await _rests()
	# E
	t.check("E — отвлечь" in _written() and _view.world2d.find_children("*", "Node2D", true, false).any(func(one: Node) -> bool: return one is Offer and one.visible and one.rows == _view.at_hand.words()), "%s: it is written over him: %s" % [kind, _written()])
	var sent := _tap(KEY_E)
	t.check(sent.get("kind", "") == "help" and sent["data"]["target"] == FOE, "%s: and sent: %s" % [kind, sent])
	t.check(await _until(func() -> bool: return foe.aided_until > _server.sim.tick, 30) and await _until(func() -> bool: return "уже отвлечён" in _written(), 30), "%s: and done" % kind)
	# the wheel
	await _rests()
	var far: float = _view._distance
	if not shoves:
		t.check(not "Колесо" in _written() and _notch(false).is_empty() and _view._distance != far, "%s: the wheel is the camera's" % kind)
	else:
		for down: bool in [false, true]:
			await _place(HERE, HERE + Vector3(1.4, 0, 0))
			await _on_body(FOE)
			await _rests()
			foe.prone = false
			foe.steady_until = 0
			_told.clear()
			t.check("Колесо: от себя — толкнуть, к себе — сбить" in _written(), "%s: %s" % [kind, _written()])
			sent = _notch(down)
			var key := _keyed(down)
			t.check(sent == key and not sent.is_empty() and _view._distance == far, "%s: the same as Shift %s and 1: %s, %s" % [kind, down, sent, key])
			t.check(await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] == "shove" and event["data"]["knock"] == down), 30), "%s: the server does it" % kind)
		foe.prone = false
	if kind == "fighter":
		await _seizes(foe)
	# Out of reach the wheel is the camera's again, and nothing is written.
	await _place(HERE, HERE + Vector3(4.0, 0, 0))
	await _on_body(FOE)
	far = _view._distance
	t.check(_view.at_hand.whom() == 0 and _written() == "" and _notch(false).is_empty() and _view._distance != far, "%s: four metres away" % kind)


## What the key 1 sends, with the command itself held back.
func _keyed(alt: bool) -> Dictionary:
	_client._last_message = {}
	_view._controls.use(1, alt, _view._aim)
	return _said()


func _seizes(foe: Node) -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	_hero().grip = "two"
	await _rests()
	await _until(func() -> bool: return "схватить" in _written(), 30)
	t.check("E — схватить" in _written() and "Shift+E — отвлечь" in _written(), "a free hand: " + _written())
	var sent := _tap(KEY_E, true)
	t.check(sent.get("kind", "") == "help", "with Shift it is help: %s" % sent)
	await _until(func() -> bool: return foe.aided_until > _server.sim.tick, 30)
	await _rests()
	_server.sim.dice.script_faces([1, 1])
	_tap(KEY_E)
	t.check(await _until(func() -> bool: return _hero().grappling == FOE, 30) and await _until(func() -> bool: return "E — отпустить" in _written(), 30), "seized: " + _written())
	_tap(KEY_E)
	t.check(await _until(func() -> bool: return _hero().grappling == 0, 30), "and let go")
	_hero().grip = ""


func _mate() -> void:
	_put(MATE, HERE + Vector3(-1.2, 0, 0), HERE)
	_put(FOE, HERE + Vector3(5, 0, 0), HERE)
	await _until(func() -> bool: return _still(MATE) and _still(FOE))
	await _on_body(MATE)
	await _rests()
	t.check("E — помочь" in _written(), "a friend: " + _written())
	var sent := _tap(KEY_E)
	t.check(sent.get("kind", "") == "help" and await _until(func() -> bool: return _server.sim.actors[MATE].aided_until > _server.sim.tick, 30), "he is helped: %s" % sent)


## Somebody lies dying by the hero: E is for him, whoever is under the pointer.
func _former() -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	await _rests()
	var mate: Node = _server.sim.actors[MATE]
	mate.hp = 0
	mate.dying = true
	mate.prone = true
	_put(MATE, HERE + Vector3(-1.0, 0, 0), HERE)
	await _until(func() -> bool: return _view.former_deed(), 60)
	t.check(not "E —" in _written() and _tap(KEY_E).get("kind", "") == "use", "the dying come first: " + _written())
	mate.dying = false
	mate.hp = 10
	mate.prone = false


func _old() -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	_server.sim.combat = Combat.OLD
	await _until(func() -> bool: return not _view._aiming.new_way(), 30)
	t.check(_written() == "" and _tap(KEY_E).get("kind", "") == "use", "the old way is as it was")
	_server.sim.combat = Combat.NEW
