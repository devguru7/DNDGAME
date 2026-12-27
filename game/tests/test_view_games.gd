extends "res://tests/test_pointer2d.gd"
## The small games on the screen (view/games/): a real click opens the card the server has dealt, a real press plays it, and the blow
## is graded by the server as the panel has said. Every engine's panel opens, plays and shuts. Nothing is sent when it is called off.

const Deck := preload("res://core/games/deck.gd")

var _now := 0


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	Deck.on = true
	t.root.size = SIZES[0]
	await _panels()
	await _open()
	t.root.size = SIZES[0]
	await _as("fighter")
	await _played()
	await _called_off()
	await _goes_on()
	await _by_dice()
	await _close()
	Deck.on = false
	t.root.size = size


## Every card in its panel, by the clock of the test: open, played by the pointer, shut.
func _panels() -> void:
	for card: Dictionary in Deck.all():
		var panel: Control = load("res://view/games/%s_panel.gd" % card["engine"]).new()
		t.root.add_child(panel)
		_now = 5000
		panel.clock = func() -> int: return _now
		var got := {"done": 0, "off": 0}
		panel.done.connect(func(_inputs: Array) -> void: got["done"] += 1)
		panel.cancelled.connect(func() -> void: got["off"] += 1)
		var game := Deck.challenge(card["id"], {}, 3, 1.0)
		panel.open(game, {"at": Vector2(300, 200), "name": card["name"], "verb": card["verb"], "words": {}})
		await t.process_frame
		t.check(panel.now() < 0 and not panel.gone() and Rect2(Vector2.ZERO, t.root.size).encloses(Rect2(panel.position, panel.size)), "%s: the word first, in the window" % card["id"])
		_now += panel.WORD + game["ms"] + 1
		await t.process_frame
		await t.process_frame
		t.check(got == {"done": 0, "off": 1}, "%s: nothing done is a game called off: %s" % [card["id"], got])
		_now += panel.AFTER
		t.check(panel.gone(), "%s: and it is gone" % card["id"])
		panel.queue_free()
	t.groups_done += 1


func _ready_to() -> void:
	t.rest(_hero())
	t.check(await _until(func() -> bool: return absf(angle_difference(_hero().yaw, _view._yaw)) < 0.001 and _view._my_state()["attack_ready"] <= _client.snap["tick"] and not _client.snap.get("next", {}).is_empty(), 90), "ready, and a card is dealt")
	_told.clear()
	_client._last_message = {}


func _press_at(ms: int) -> void:
	_now = _view._games.panel._opened + ms
	_button(_was)


## A click opens the game and sends nothing; a press in the zone sends the blow, and the server says what the panel did.
func _played() -> void:
	await _place(YARD, YARD + Vector3(1.4, 0, 0))
	for want: String in ["perfect", "poor", "fumble"]:
		await _on_body(FOE)
		await _frames(1)
		await _ready_to()
		_button(_was)
		t.check(_view._games.busy() and _client._last_message.get("kind", "") != "attack", "%s: the click opens the game, and no blow is sent" % want)
		var panel: Control = _view._games.panel
		panel.clock = func() -> int: return _now
		_now = panel._opened - 100
		_button(_was)
		t.check(panel.inputs.is_empty(), "a press under the word is no press")
		await _frames(40)
		for record: Array in Deck.engine(panel.game["engine"]).sample(panel.game, want):
			_press_at(record[2])
		var sent: Dictionary = _client._last_message
		t.check(sent.get("kind", "") == "attack" and sent["data"].has("game") and panel.over == want, "%s: then the blow goes: %s, %s" % [want, sent, panel.over])
		await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack"), 40)
		var blow: Dictionary = _told.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")[0]["data"]
		t.check(blow["hit"] and blow["clean"] == want, "%s: the server says the same: %s" % [want, blow])
		_now += 5000
		await _frames(2)
		t.check(_view._games.panel == null, "the panel is gone")
	t.groups_done += 1


func _called_off() -> void:
	for how: String in ["right button", "escape", "the foe is dead", "time is over"]:
		await _on_body(FOE)
		await _frames(1)
		await _ready_to()
		_button(_was)
		var panel: Control = _view._games.panel
		match how:
			"right button":
				_button(_was, MOUSE_BUTTON_RIGHT)
			"escape":
				await _keys([KEY_ESCAPE], true)
				await _keys([KEY_ESCAPE], false)
			"the foe is dead":
				_server.sim.actors[FOE].hp = 0
				await _until(func() -> bool: return _view._games.panel == null, 60)
				_server.sim.actors[FOE].hp = 500
				await _until(func() -> bool: return _view.figures[FOE].data["hp"] == 500, 60)
			"time is over":
				panel.clock = func() -> int: return _now
				_now = panel._opened + panel.game["ms"] + 1
		await _frames(2)
		t.check(not _view._games.busy() and _client._last_message.get("kind", "") != "attack" and not _view._hud.menu_open(), "%s: nothing is sent, and no menu comes up" % how)
	_view._games.drop()
	t.groups_done += 1


## The foe walks on while it is played: the hero looks after him, and the blow lands where it was pointed.
func _goes_on() -> void:
	await _place(YARD, YARD + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	await _frames(1)
	await _ready_to()
	_button(_was)
	var panel: Control = _view._games.panel
	panel.clock = func() -> int: return _now
	_put(FOE, YARD + Vector3(0.6, 0, 1.2), Vector3.ZERO)
	await _until(func() -> bool: return _view.figures[FOE].position.distance_to(YARD + Vector3(0.6, 0, 1.2)) < 0.02, 60)
	await _frames(40)
	for record: Array in Deck.engine(panel.game["engine"]).sample(panel.game, "clean"):
		_press_at(record[2])
	await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack"), 40)
	t.check(_told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack" and event["data"]["hit"] and event["data"]["clean"] == "clean"), "he has not got away by a step: %s" % [_client._last_message])
	t.groups_done += 1


## By the dice the click is the blow, as it was.
func _by_dice() -> void:
	_view._games.drop()
	await _place(YARD, YARD + Vector3(1.4, 0, 0))
	_client.send_command("ways", {"sort": "attack", "way": "dice"})
	await _until(func() -> bool: return _client.snap.get("next", {"x": 1}).is_empty(), 60)
	await _on_body(FOE)
	await _frames(1)
	t.rest(_hero())
	await _until(func() -> bool: return _view._my_state()["attack_ready"] <= _client.snap["tick"], 60)
	_client._last_message = {}
	_button(_was)
	t.check(not _view._games.busy() and _client._last_message.get("kind", "") == "attack", "by the dice the click is the blow")
	t.check("d20: нужно" in _view._about_foe(_view._my_state(), _view._estimated_tick()), "the player is told what the die has to show: %s" % _view._about_foe(_view._my_state(), _view._estimated_tick()))
	_told.clear()
	await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack"), 40)
	var blow: Dictionary = _told.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")[0]["data"]
	t.check(blow.has("face") and _view._die.visible and _view._die.face == blow["face"] and _view._die.good == blow["hit"], "and the die is thrown: %s" % blow)
	_view._die._process(_view._die.LASTS + 0.01)
	t.check(not _view._die.visible and _view._die.LASTS <= 0.6, "it stays no longer than 0.6 s")
	t.groups_done += 1
