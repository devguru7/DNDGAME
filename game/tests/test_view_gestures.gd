extends "res://tests/test_view_book.gd"
## The gestures of the spells on the screen (view/games/sling_panel.gd, assign_panel.gd, view/living_book.gd): the real mouse is held, pulled back and let go,
## and the server says what came of it.

const Deck := preload("res://core/games/deck.gd")
const Gestures := preload("res://core/games/gestures.gd")


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	Deck.on = true
	await _open()
	t.root.size = SIZES[0]
	await _as("wizard")
	_view._living.clock = func() -> int: return _ms
	_hero().ways["spell"] = "hands"
	await _spark()
	await _bead()
	await _lights()
	await _runes_still()
	await _close()
	Deck.on = false
	t.root.size = size


func _left(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = _was
	event.global_position = _was
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	t.root.push_input(event, true)


func _panel() -> Control:
	return _view._games.panel


## Until the panel's clock is at this ms.
func _at(ms: float) -> void:
	while _view._games.busy() and _panel().now() < ms:
		await t.process_frame


func _stand(foe := 7.0) -> void:
	await _fresh_hands()
	await _place(YARD, YARD + Vector3(foe, 0, 0))
	await _until(func() -> bool: return _client.snap.get("next", {}).has("cast.fireball") and _client.snap["next"].has("strike.spell") and _client.snap["book"]["hands"], 90)
	await _on_body(FOE)
	_told.clear()


## The left button of the wizard: held and let go in the light moment; a click is no throw.
func _spark() -> void:
	await _stand()
	_left(true)
	t.check(_view._games.busy() and _panel().game["engine"] == "sling" and _panel().now() < 60, "the press itself begins it")
	_left(false)
	await _frames(20)
	t.check(not _view._games.busy() and _heard("attack").is_empty() and "Держите ЛКМ" in _view._hud._toast_text and _hero().hands_at <= _server.sim.tick, "a mere click is no throw and costs nothing: " + _view._hud._toast_text)
	await _until(func() -> bool: return _panel() == null, 60)
	_left(true)
	await _at(_panel().game["steps"][0]["at"])
	_left(false)
	t.check(await _until(func() -> bool: return not _heard("attack").is_empty(), 60) and _heard("attack")[0]["hit"] and _heard("attack")[0]["clean"] in ["perfect", "clean"], "it flies: %s" % [_heard("attack")])
	# Said aloud there is no button to hold: it goes at once.
	await _stand()
	_view.perform("fire_bolt", false, _view._aim, _view._yaw)
	t.check(not _view._games.busy() and await _until(func() -> bool: return not _heard("attack").is_empty(), 60), "by the voice it needs no gesture")
	t.groups_done += 1


func _card(id: String) -> void:
	_tap(KEY_1)
	_ms += 1000
	var there := Book.leaf_of(_living().leaves(), id)
	if there != 0:
		_tap((KEY_1 + there) as Key)
	_ms += 1000
	_button(_on_card(id))


## The ball: no runes, and it bursts where the bead was pulled to.
func _bead() -> void:
	await _stand(9.0)
	_card("fireball")
	t.check(_living().stage == "aim" and _living().laid.is_empty(), "the gesture stands for the runes: " + _living().stage)
	await _on_floor(YARD + Vector3(5, 0, 0))
	await _frames(2)
	var near: Vector3 = _view._shown["aim"]
	_left(true)
	t.check(_view._games.busy() and _panel().game["aims"], "the button is down and the bead is on the string")
	_move(_was + Vector2(-40, 0))
	await _frames(3)
	t.check(_view._shown["aim"].x > near.x + 0.8, "pulled back, it goes further: %s after %s" % [_view._shown["aim"], near])
	await _at(_panel().game["steps"][0]["at"])
	var there: Vector3 = _view._shown["aim"]
	_left(false)
	t.check(await _until(func() -> bool: return not _heard("fireball").is_empty(), 60), "it is thrown: " + _view._hud._toast_text)
	var burst: Vector3 = _heard("fireball")[0]["at"] if not _heard("fireball").is_empty() else Vector3.INF
	t.check(Vector2(burst.x - there.x, burst.z - there.z).length() < 0.6 and _hero().slots[2] == 1 and not _living().shown() and not _view.pointer.bent.is_valid(), "where it was shown: %s, %s" % [burst, there])
	# Called off, and let slip.
	for how: String in ["right button", "too long"]:
		await _stand(9.0)
		_card("fireball")
		await _on_floor(YARD + Vector3(5, 0, 0))
		_left(true)
		if how == "right button":
			await _at(300)
			_button(_was, MOUSE_BUTTON_RIGHT)
		else:
			await _until(func() -> bool: return not _view._games.busy(), 300)
		await _frames(10)
		t.check(not _view._games.busy() and _heard("fireball").is_empty() and _hero().slots[2] == 2 and not _view.pointer.bent.is_valid(), "%s: nothing is spent" % how)
		_living().close()
	# Gone wrong: the turn is spent, the slot is whole.
	await _stand(9.0)
	_card("fireball")
	await _on_floor(YARD + Vector3(5, 0, 0))
	_left(true)
	await _at(200)
	_left(false)
	t.check(await _until(func() -> bool: return not _heard("fizzle").is_empty(), 60) and _hero().slots[2] == 2 and not _server.sim.Tempo.main_ready(_server.sim, _hero()), "it fizzles")
	await _frames(3)
	t.groups_done += 1


## The sparks: a press for each at the foe under the pointer.
func _lights() -> void:
	await _stand()
	_card("magic_missile")
	t.check(_living().stage == "aim", "no runes for the arrows either")
	await _on_body(FOE)
	_left(true)
	_left(false)
	t.check(_view._games.busy() and _panel().game["steps"].size() == 3, "three sparks")
	for i in 3:
		await _at(_panel().game["steps"][i]["at"])
		_left(true)
		_left(false)
	t.check(await _until(func() -> bool: return not _heard("missiles").is_empty(), 60) and _heard("missiles")[0]["target"] == FOE and _heard("missiles")[0]["faces"].size() == 3 and _hero().slots[0] == 3, "all of them at him: %s, %s" % [_heard("missiles"), _view._hud._toast_text])
	t.groups_done += 1


## The setting: the runes as they were, and the button as it was.
func _runes_still() -> void:
	Settings.put("gestures", false)
	await _stand()
	_card("fireball")
	t.check(_living().stage == "runes", "without gestures the runes are laid")
	for digit: int in Book.runes("fireball"):
		_ms += 200
		_tap((KEY_0 + digit) as Key)
	await _on_floor(YARD + Vector3(9, 0, 1.5))
	await _frames(3)
	var there: Vector3 = _view._shown["aim"]
	_button(_was)
	t.check(await _until(func() -> bool: return not _heard("fireball").is_empty(), 60) and _heard("fireball")[0]["at"].distance_to(there) < 0.6, "and the ball bursts under the pointer: %s, %s" % [_heard("fireball"), there])
	await _stand()
	await _on_body(FOE)
	_left(true)
	_left(false)
	t.check(not _view._games.busy() and await _until(func() -> bool: return not _heard("attack").is_empty(), 60), "and the left button strikes at once")
	Settings.put("gestures", true)
	t.groups_done += 1
