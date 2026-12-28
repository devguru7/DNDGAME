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
	await _by_key()
	await _settings()
	await _asked()
	await _harder()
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


func _way_now() -> String:
	return _view._hud.ways_bar.cells[0][1]


## V turns the next blow the other way: the mark by the word is golden, and the blow after it is as ever.
func _by_key() -> void:
	t.check(_way_now() == "dice" and not _view._hud.ways_bar.cells[0][2] and (_view._hud.ways_bar.visible or _view._hud.screen.side.is_visible_in_tree() and _view._hud.screen.side.cells == _view._hud.ways_bar.cells), "the mark says dice")
	_keys([KEY_V], true)
	_keys([KEY_V], false)
	t.check(await _until(func() -> bool: return _view._hud.ways_bar.cells[0] == ["attack", "hands", true] and not _client.snap["next"].is_empty(), 60), "V: the next one by hand")
	t.check(_view._aiming.by_hand() and _view._hud.ways_bar.cells[1][1] == "hands" and not _view._hud.ways_bar.cells[1][2], "the defence is not touched")
	await _on_body(FOE)
	await _frames(1)
	await _ready_to()
	_button(_was)
	t.check(_view._games.busy(), "a click opens the game now")
	_view._games.drop()
	_keys([KEY_V], true)
	_keys([KEY_V], false)
	t.check(await _until(func() -> bool: return _way_now() == "dice", 60), "V again: as ever")
	_keys([KEY_V], true)
	_keys([KEY_V], false)
	await _until(func() -> bool: return _way_now() == "hands", 60)
	t.rest(_hero())
	_client.send_command("attack", {"target": FOE, "aim": _server.sim.actors[FOE].eye(), "stroke": "thrust"})
	t.check(await _until(func() -> bool: return _way_now() == "dice", 60), "one blow, and it is spent")
	t.groups_done += 1


## The page of the settings: a button for each sort, two for all, kept on this computer and told to the server; the rule of the master.
func _settings() -> void:
	var kept: Dictionary = [Settings.read("ways"), Settings.read("ways_told")].reduce(func(out: Dictionary, one: Variant) -> Dictionary: return out.merged({out.size(): one}), {})
	Settings.put("ways_told", false)
	var page: Control = _view._hud.ways
	page.pick("all", "hands")
	t.check(await _until(func() -> bool: return _hero().ways == {"attack": "hands", "guard": "hands", "spell": "hands", "check": "hands"}, 60) and Settings.read("ways_told") and "V" in _view._hud._toast_text, "all by hand, and told the first time: %s" % _view._hud._toast_text)
	page.buttons["guard"].pressed.emit()
	t.check(await _until(func() -> bool: return _hero().ways["guard"] == "dice", 60) and "кубик" in page.buttons["guard"].text and Settings.read("ways")["guard"] == "dice", page.buttons["guard"].text)
	_server.sim.table = "dice"
	await _until(func() -> bool: return _way_now() == "dice", 60)
	_view._hud.open_settings(_client.snap["table"])
	t.check("всё кубиком" in page._rule.text and not _view._aiming.by_hand(), "the rule of the master is told: %s" % page._rule.text)
	_view._hud._settings.close()
	_server.sim.table = "each"
	# Whoever comes in with a choice kept on his computer has it at once.
	page.pick("all", "hands")
	await _until(func() -> bool: return _hero().ways["guard"] == "hands", 60)
	Settings.put("ways", {"attack": "dice"})
	_view._ways._met = false
	t.check(await _until(func() -> bool: return _hero().ways["attack"] == "dice", 60) and _hero().ways["spell"] == "hands", "it comes with him")
	Settings.put("ways", kept[0])
	Settings.put("ways_told", kept[1])
	Settings.store()
	t.groups_done += 1


## The server asks: the game opens by itself, twice where there is an advantage; nothing pressed or a right button throws the die.
func _asked() -> void:
	var sim: Node = _server.sim
	var got := []
	var ask := func(slot: String, better: bool) -> void:
		sim.Trials.asks(sim, _hero(), slot, 12, {"bonus": 3, "better": better, "worse": false}, "Проба", func() -> void: got.append(sim.verdict["grade"]))
	_hero().ways["check"] = "hands"
	for row: Array in [["check.persuasion", false, ["perfect"]], ["check.persuasion", true, ["fumble", "perfect"]], ["check.persuasion", false, [""]], ["save.con", false, ["perfect"]]]:
		got.clear()
		ask.call(row[0], row[1])
		t.check(await _until(func() -> bool: return _view._games.busy(), 60), "%s: it opens by itself" % row[0])
		for want: String in row[2]:
			var panel: Control = _view._games.panel
			t.check("Проба" in panel.ctx["about"] and "60 из 100" in panel.ctx["about"], "what it is for, and the chance of the die: %s" % panel.ctx["about"])
			if want == "":
				_button(_was, MOUSE_BUTTON_RIGHT)
				continue
			var engine := Deck.engine(panel.game["engine"])
			panel.clock = func() -> int: return _now
			for record: Array in engine.sample(panel.game, want):
				_now = panel._opened + record[2]
				if record[0] == "press":
					_button(_was)
				else:
					panel.at = record[1]
					panel._moved = true
					panel.follow()
			_now = panel._opened + maxi(panel.game["ms"], 0) + 1
			if not panel.ended:
				panel.follow()
			t.check(panel.over == want, "%s: played %s, wanted %s" % [row[0], panel.over, want])
			for i in 45: # the server has its own clock for what can have been played
				sim.step()
		var last: String = row[2][-1]
		t.check(await _until(func() -> bool: return got == [last], 90), "%s: the server says the same: %s" % [row, got])
		t.check(await _until(func() -> bool: return _client.snap["trial"].is_empty() and _view._games._trial.is_empty(), 60), "and it is over")
		_view._games.drop()
	t.groups_done += 1


## What happens in the middle of a game: a blow shrinks the zones at once, an advantage gives a second try, and the words say how it is and was.
func _harder() -> void:
	_hero().ways["attack"] = "hands"
	await _until(func() -> bool: return _way_now() == "hands", 60)
	await _on_body(FOE)
	await _frames(1)
	await _ready_to()
	_button(_was)
	var panel: Control = _view._games.panel
	t.check(_view._games.busy(), "open")
	panel.clock = func() -> int: return panel._opened + 1
	var wide: float = panel.game["steps"][0]["good"]
	_server.sim.hurt(_hero(), 1, false)
	t.check(await _until(func() -> bool: return panel.game["steps"][0]["good"] < wide * 0.95, 60), "a blow: the zones shrink in the middle of it")
	_view._games.drop()
	_hero().jolted_until = 0
	var foe: Node = _server.sim.actors[FOE]
	foe.prone = true
	await _ready_to()
	t.check(await _until(func() -> bool: return _view._games.row(_view._games.offer("strike.melee"), FOE)[1] == 2, 60), "two tries are told")
	t.check("преимущество" in _view._games.coming(false, FOE) and _view._games.coming(false, FOE).count("«") == 1, _view._games.coming(false, FOE))
	await _on_body(FOE)
	await _frames(1)
	_button(_was)
	for want: String in ["fumble", "perfect"]:
		panel = _view._games.panel
		_now = panel._opened - 100
		panel.clock = func() -> int: return _now
		t.check("попытка" in panel.ctx["about"], panel.ctx["about"])
		await _frames(45)
		for record: Array in Deck.engine(panel.game["engine"]).sample(panel.game, want):
			_press_at(record[2])
		t.check(panel.said != "" and panel.over == want, "how it was missed: %s" % panel.said)
	var sent: Dictionary = _client._last_message
	t.check(sent.get("kind", "") == "attack" and sent["data"]["game"].has("second"), "both go together")
	await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack"), 40)
	t.check(_told.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")[0]["data"]["clean"] == "perfect", "the better one counts")
	foe.prone = false
	t.groups_done += 1
