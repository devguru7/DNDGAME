extends "res://tests/test_pointer2d.gd"
## The rest of the keys in the flat picture: the mark on the floor, the action key, the pages and whose the mouse is under them, and
## every key the settings know. Real presses in a real window; for the marks two heroes in windows of their own and the master.

const Hand := preload("res://core/hand.gd")
const Pings := preload("res://view2d/pings2d.gd")

const WINDOW := Vector2i(1366, 768)
const SIDE := Vector3(4, 0, 6) # an empty floor


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	t.root.size = WINDOW
	await _open()
	_view.practice.set_physics_process(false)
	await _as("wizard")
	await _pages()
	await _free_window()
	await _each_key()
	await _hands_on()
	await _marks()
	await _close()
	t.root.size = size


func _key(code: int, shift := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code as Key
		event.shift_pressed = shift
		event.pressed = down
		t.root.push_input(event, true)


func _said() -> String:
	return _client._last_message.get("kind", "")


## Four ways a page is opened, and shut. While it is open the hero does not turn and does not strike, on the page and beside it; once it
## is shut he looks at the pointer before the mouse moves, and the first press is his.
func _pages() -> void:
	await _place(YARD, YARD + Vector3(4, 0, 0))
	var hud: Node = _view._hud
	for page: Array in [["bag", Settings.key("bag"), Settings.key("bag"), func() -> bool: return _view._gear.panel.visible], ["book", Settings.key("book"), KEY_ESCAPE, _view._tome.open],
			["journal", Settings.key("sheet"), Settings.key("sheet"), hud.reading], ["journal and Esc", Settings.key("sheet"), KEY_ESCAPE, hud.reading],
			["chat", Settings.key("chat"), KEY_ESCAPE, hud.asking], ["own deed", Settings.key("propose"), KEY_ESCAPE, hud.asking], ["menu", KEY_ESCAPE, KEY_ESCAPE, hud.menu_open]]:
		await _on_body(FOE)
		var yaw: float = _view._yaw
		_key(page[1])
		await _frames(2)
		t.check(page[3].call() and not _view._has_mouse() and _view._hud._prompt.text.find("Щёлкните") < 0, "%s: it is open and has the mouse" % page[0])
		_client._last_message = {}
		var room := Vector2(WINDOW)
		for at: Vector2 in [room / 2 if page[0] != "menu" else _middle_of(hud._menu.get_child(0).get_child(0)), room * Vector2(0.03, 0.5), room * Vector2(0.5, 0.97), room * Vector2(0.97, 0.3)]:
			_move(at)
			for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				_button(at, button)
			await _frames(1)
		t.check(_said() not in ["attack", "block"] and absf(angle_difference(_view._yaw, yaw)) < 0.01 and page[3].call(), "%s: under it the hero does nothing: %s, %.2f and %.2f" % [page[0], _said(), _view._yaw, yaw])
		# Where the page was, to the left of the hero.
		var there: Vector2 = _of(_view.figures[_client.seat].token.middle() + Vector2(-60, 0))
		_move(there)
		_key(page[2])
		await _frames(2)
		t.check(not page[3].call() and _view._has_mouse(), "%s: it is shut, the mouse is the hero's" % page[0])
		var way: Vector2 = _view.world2d.on_ground(there) - _view.figures[_client.seat].token.middle()
		t.check(absf(angle_difference(_view._yaw, atan2(-way.x, -way.y))) < 0.05, "%s: he looks at the pointer, which has not moved: %.2f" % [page[0], _view._yaw])
		_client._last_message = {}
		_button(there)
		t.check(_said() == "attack", "%s: and the first press is a blow: %s" % [page[0], _said()])
	# One over the other: the chat over the bag is shut, the bag is not.
	_key(Settings.key("bag"))
	_key(Settings.key("chat"))
	await _frames(2)
	_key(KEY_ESCAPE)
	await _frames(2)
	t.check(_view._gear.panel.visible and not hud.asking() and not _view._has_mouse(), "the bag still has the mouse")
	_key(Settings.key("bag"))
	# Out of the menu by its button, and through the settings.
	_key(KEY_ESCAPE)
	await _frames(2)
	hud.open_settings()
	await _frames(2)
	_move(hud._settings.get_global_rect().position + Vector2(4, 4))
	_client._last_message = {}
	_button(_was)
	var named: Dictionary = hud._settings._buttons
	t.check(named["eyes"].text.contains("только в 3D") and not named["use"].text.contains("3D") and not _view._has_mouse(), "the settings say which keys do nothing here: %s" % named["eyes"].text)
	_key(KEY_ESCAPE)
	await _frames(2)
	t.check(hud.menu_open() and not hud._settings.visible, "out of the settings into the menu")
	var go: Button = hud._menu.find_children("*", "Button", true, false).filter(func(one: Button) -> bool: return one.text == "Продолжить")[0]
	_move(_middle_of(go))
	_button(_was)
	await _frames(1)
	t.check(not hud.menu_open() and _view._has_mouse() and _said() == "", "the button gives the mouse back, and its press is nobody's blow: %s" % _said())
	_button(_was)
	t.check(_said() == "attack", "the next one is: %s" % _said())
	t.groups_done += 1


func _middle_of(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


## In a fight no word and no strip of the interface keeps a press from the hero.
func _free_window() -> void:
	await _place(YARD, YARD + Vector3(4, 0, 0))
	await _frames(2)
	var kept := {}
	for x in range(8, WINDOW.x, 40):
		for y in range(4, WINDOW.y, 12):
			_move(Vector2(x, y))
			if not _view.pointer.leads():
				var control := t.root.gui_get_hovered_control()
				kept[str(control)] = Vector2(x, y)
	t.check(kept.is_empty(), "nothing lies over the fight: %s" % [kept])
	t.groups_done += 1


## Whatever the settings let a player bind, short and held, with Shift and without, in both ways of fighting; the look from the eyes and
## the other shoulder are nothing here.
func _each_key() -> void:
	var codes := {}
	for action: String in Settings.ACTIONS.keys() + Settings.HOLDS.keys():
		codes[Settings.key(action)] = true
	for code: int in Settings.FIXED:
		codes[code] = true
	for cls: String in ["wizard", "fighter"]:
		await _as(cls)
		for way: String in [Combat.NEW, Combat.OLD]:
			_server.sim.combat = way
			await _until(func() -> bool: return _view._aiming.new_way() == (way == Combat.NEW))
			for code: int in codes:
				for shift: bool in [false, true]:
					var first: bool = _view._first
					var shoulder: float = _view._shoulder
					_key(code, shift)
					await t.process_frame
					_shut()
					t.check(is_instance_valid(_view) and _view._first == first and _view._shoulder == shoulder and _client.seat > 0, "%s, %s: the game goes on" % [cls, OS.get_keycode_string(code)])
			var seen: int = _client.snap["tick"]
			t.check(await _until(func() -> bool: return _client.snap["tick"] > seen + 3), "%s, %s: and the server with it" % [cls, way])
	_view._hud._toast_text = ""
	var before := [_view._first, _view._shoulder, _view._yaw]
	for seconds: float in [0.05, Hand.HOLD_AFTER + 0.1]:
		_keys([KEY_V], true)
		await t.create_timer(seconds).timeout
		_keys([KEY_V], false)
	await _frames(1)
	t.check([_view._first, _view._shoulder, _view._yaw] == before and _view._hud._toast_text == "", "V does nothing and says nothing")
	var words: String = _view._hud._abilities.text + _view._hud._prompt.text + _view._hud._self.text + _view._sheet()
	t.check(words.length() > 100 and not words.contains("из глаз") and not words.contains("плеч"), "and nothing on the screen speaks of it")
	t.groups_done += 1


## Everything a press may have opened.
func _shut() -> void:
	var hud: Node = _view._hud
	if hud.asking():
		_key(KEY_ESCAPE)
	if hud.reading():
		_key(Settings.key("sheet"))
	_view._gear.close()
	_view._tome.close()
	if hud.menu_open():
		_key(KEY_ESCAPE)
	t.check(not _view._page_open(), "everything is shut again")


## The action key: the hint is there and can be read wherever the pointer is, the server agrees, and what takes time goes on while the
## mouse moves.
func _hands_on() -> void:
	var sim: Node = _server.sim
	var id: int = _client.seat
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	sim.game_master("countdown", {}) # everybody of the scene is there
	sim.brains.clear()
	sim.minds.clear()
	t.check(await _until(func() -> bool: return _client.snap.get("mission", {}).get("scene", "") == "mission" and _client.snap["phase"] == "running" and _view.figures.has(id)), "the mission is on")
	var hero := func() -> Node: return sim.actors[id]
	for other: int in sim.actors:
		sim.actors[other].order = "hold"
	var mirror: Vector3 = Map.MIRRORS["mirror_south"]["handle"]
	var lock: Vector3 = Map.BRACES["wicket"]["point"]
	# A talk, a thing on the floor, the keys of the guard and a friend on the ground.
	_put(id, Map.MECHANIC + Vector3(0, 0, 1.4), Map.MECHANIC)
	await _until(func() -> bool: return _view._hud._prompt.text.contains("Shift+"))
	_move(_of(_view.figures[id].token.middle() + Vector2(0, 60)))
	await _frames(2)
	_legible("the mechanic", "Shift+")
	var first: String = _view._deeds.chosen()
	_key(Settings.key("use"), true)
	await _frames(1)
	t.check(_view._deeds.chosen() != first, "Shift turns to the next deed: %s" % _view._deeds.chosen())
	_key(Settings.key("use"))
	t.check(await _until(func() -> bool: return (hero.call().channel_kind as String).begins_with("sit:")), "and the key begins it: %s" % hero.call().channel_kind)
	hero.call().channel_until = 0
	_put(id, lock + Vector3(0, 0, 1.0), lock)
	await _until(func() -> bool: return _view._hud._prompt.text.contains("замок"))
	_legible("the lock", "открыть замок")
	_key(Settings.key("use"))
	t.check(await _until(func() -> bool: return hero.call().channel_kind == "pick:wicket"), "the lock is tried")
	hero.call().channel_until = 0
	var spot := Vector3(-3, 0, 3)
	_put(id, spot, spot + Vector3(1, 0, 0))
	var thing: Dictionary = sim.Gear.add(sim, "ring_protection", 0, spot + Vector3(0.6, 0, 0))
	t.check(await _until(func() -> bool: return _view._hud._prompt.text.contains("поднять")), "a thing at hand: %s" % _view._hud._prompt.text)
	_legible("a thing", "поднять")
	_key(Settings.key("use"))
	t.check(await _until(func() -> bool: return thing["owner"] == id), "it is taken")
	sim.add_hero(FRIEND, "fighter", "Ася")
	sim.actors[FRIEND].hp = 0
	sim.actors[FRIEND].dying = true
	sim.actors[FRIEND].next_death_save = sim.tick + 9999
	_put(FRIEND, spot + Vector3(0, 0, 0.9), spot)
	await _until(func() -> bool: return _view._hud._prompt.text.contains("первая помощь"))
	await _on_body(FRIEND)
	_legible("a friend", "первая помощь")
	t.rest(hero.call())
	sim.dice.script_faces([20, 20])
	_key(Settings.key("use"))
	t.check(await _until(func() -> bool: return sim.actors[FRIEND].stable), "and is helped")
	sim.mission.lock_key = true
	for case: Array in [["the lock", lock + Vector3(0, 0, 1.0), "открыть ключом", "key:wicket"], ["the bolt", Map.WICKET_BACK + Vector3(0, 0, -0.8), "отодвинуть засов", "bolt:wicket"], ["the mirror", mirror + Vector3(0, 0, -1.1), "развернуть зеркало", "turn:mirror_south"]]:
		if case[0] == "the mirror":
			sim.mission.braces["mirror_south"] = 0
		_put(id, case[1], case[1] + Vector3(1, 0, 0))
		await _until(func() -> bool: return _view.figures[id].position.distance_to(hero.call().position) < 0.05)
		for off: Vector2 in [Vector2(70, 0), Vector2(0, 50), Vector2(-70, 0), Vector2(0, -50)]:
			_move(_of(_view.figures[id].token.middle() + off))
			await _frames(1)
			_legible(case[0], case[2])
		_key(Settings.key("use"))
		t.check(await _until(func() -> bool: return hero.call().channel_kind == case[3] and hero.call().channel_until > sim.tick), "%s: the key begins it: %s" % [case[0], hero.call().channel_kind])
		hero.call().channel_until = mini(hero.call().channel_until, sim.tick + 24)
		var done := func() -> bool: return hero.call().channel_until <= sim.tick
		for i in 60:
			_move(_of(_view.figures[id].token.middle() + Vector2(60, 0).rotated(i * 0.4)))
			await _frames(1)
			if done.call():
				break
		t.check(await _until(func() -> bool: return "mirror_south" in sim.mission.turned if case[0] == "the mirror" else sim.mission.braces["wicket"] == 0), "%s: and it is done, with the mouse going round" % case[0])
		if case[0] == "the lock":
			sim.mission.braces["wicket"] = 2
	_put(id, lock + Vector3(0, 0, 4), lock)
	await _until(func() -> bool: return _view.figures[id].position.distance_to(hero.call().position) < 0.05)
	await _frames(2)
	t.check(not _view._hud._prompt.text.contains("замок") and not _view._hud._prompt.text.contains("ключом"), "too far, and nothing is promised: %s" % _view._hud._prompt.text)
	_put(id, spot, spot + Vector3(1, 0, 0))
	sim.mission.lock_key = false
	sim.actors[FOE].hp = 0
	sim.actors[FOE].set_dead()
	_put(FOE, spot + Vector3(0.9, 0, 0), spot)
	t.check(await _until(func() -> bool:
		for left: Dictionary in sim.Gear.of(sim, 0): # what he had on him is taken up first
			sim.things.erase(left["id"])
		return _view._hud._prompt.text.contains("ключи")), "the keys are at hand")
	_legible("the keys", "забрать ключи")
	_key(Settings.key("use"))
	t.check(await _until(func() -> bool: return sim.mission.lock_key), "the keys are taken")
	t.groups_done += 1


## The hint of the action key: the key itself, whole in the window, at the bottom, not under the hero.
func _legible(what: String, words: String) -> void:
	var prompt: Label = _view._hud._prompt
	var room := Rect2(Vector2.ZERO, t.root.get_visible_rect().size)
	t.check(prompt.visible and prompt.text.contains(words) and prompt.text.contains(Settings.key_name("use")), "%s: the hint says «%s»: %s; %s, %s" % [what, words, prompt.text, _client.snap["phase"], _view._hud._result_title.text])
	t.check(room.encloses(prompt.get_global_rect()) and prompt.position.y > room.size.y * 0.6 and prompt.get_theme_font_size("font_size") >= 14, "%s: and can be read: %s" % [what, prompt.get_global_rect()])


# --- the marks -----------------------------------------------------------------------------------

## A window of another hero beside this one: its own world, the same server.
func _guest(cls: String, code: String, port: int) -> View:
	var window := SubViewport.new()
	window.own_world_3d = true
	window.size = WINDOW
	window.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(window)
	var client := Client.new()
	window.add_child(client)
	var view := View.new()
	view.in_2d = true
	window.add_child(view)
	view.setup(_main, client, {})
	client.start("127.0.0.1", port, code, cls, cls)
	t.check(await _until(func() -> bool: return client.seat > 0 and not client.snap.is_empty() and view._welcomed), cls + " is in the room")
	return view


## The middle button at this place of the window of this view.
func _mark(view: Node, at: Vector2) -> void:
	await t.create_timer(0.55).timeout # the server takes two a second
	var move := InputEventMouseMotion.new()
	move.position = at
	view.get_viewport().push_input(move, true)
	for down: bool in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_MIDDLE
		press.position = at
		press.pressed = down
		view.get_viewport().push_input(press, true)


## The mark a hero or the master leaves is where the pointer was, in the windows of all, and an arrow in the one it is outside of.
func _marks() -> void:
	var port := Ports.spare()
	_main.host(port)
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.seat >= 0 and not _client.snap.is_empty() and _view._welcomed)
	var one: View = await _guest("fighter", _view._host_info["code"], port)
	var two: View = await _guest("wizard", _view._host_info["code"], port)
	_client.send_command("start", {"scene": "yard"})
	var views: Array = [_view, one, two]
	await _until(func() -> bool: return views.all(func(view: Node) -> bool: return view.client.snap.get("phase", "") == "running" and view.figures.has(FOE)))
	_server.sim.brains.clear()
	for actor: Node in _server.sim.actors.values(): # nobody goes on with what a brain has begun
		actor.order = "hold"
		actor.wish = Vector3.ZERO
	_put(one.client.seat, SIDE, SIDE + Vector3(1, 0, 0))
	_put(two.client.seat, SIDE + Vector3(2, 0, 1), SIDE)
	_put(FOE, SIDE + Vector3(5, 0, -2), SIDE)
	_view._gm_focus = SIDE
	await _until(func() -> bool: return views.all(func(view: Node) -> bool: return [one.client.seat, two.client.seat, FOE].all(func(id: int) -> bool: return view.figures.has(id) and view.figures[id].position.distance_to(_server.sim.actors[id].position) < 0.05)))
	await _frames(2)
	var heard: Array = []
	_client.event_received.connect(func(event: Dictionary) -> void:
		if event["kind"] == "ping":
			heard.append(event["data"]))
	# On the floor, on a foe, and by the master, who has no hero.
	var goal := SIDE + Vector3(-4, 0, 3)
	for case: Array in [["the floor", one, func() -> Vector2: return one.to_screen(goal), goal], ["a foe", two, func() -> Vector2: return two.to_screen(two.figures[FOE].position), SIDE + Vector3(5, 0, -2)], ["the master", _view, func() -> Vector2: return _view.to_screen(goal + Vector3(1, 0, 0)), goal + Vector3(1, 0, 0)]]:
		for view: Node in views:
			view.pings.marks.clear()
		await _mark(case[1], case[2].call())
		t.check(await _until(func() -> bool: return views.all(func(view: Node) -> bool: return view.pings.marks.size() == 1)), case[0] + ": everybody has the mark")
		if heard.is_empty():
			continue
		var name: String = heard[-1]["who"]
		t.check(name == ("Мастер" if case[1] == _view else str(_server.sim.actors[case[1].client.seat].stats["name"])), case[0] + ": and knows whose it is: " + name)
		for view: Node in views:
			if view.pings.marks.is_empty():
				continue
			var mark: Dictionary = view.pings.marks[0]
			var shown: Dictionary = view.pings.shown(mark)
			t.check(Vector2(mark["at"].x - case[3].x, mark["at"].z - case[3].z).length() < 0.1 and shown["way"] == Vector2.ZERO and shown["text"] == name and shown["at"].distance_to(view.to_screen(case[3])) < 6.0, "%s, %s: the ring is where the pointer was: %s" % [case[0], view.client.hero_class if not view.master else "master", shown])
	# Two far from one another: each has the other's mark at the edge, on the side it is, with the way to it.
	_put(two.client.seat, Vector3(-24, 0, 0.6), SIDE)
	await _until(func() -> bool: return views.all(func(view: Node) -> bool: return view.figures[two.client.seat].position.distance_to(_server.sim.actors[two.client.seat].position) < 0.05))
	await _frames(2)
	for view: Node in views:
		view.pings.marks.clear()
	await _mark(two, two.to_screen(Vector3(-23, 0, 2.6)))
	t.check(await _until(func() -> bool: return views.all(func(view: Node) -> bool: return view.pings.marks.size() == 1)), "far away: everybody has the mark")
	for view: Node in [_view, one]:
		if view.pings.marks.is_empty():
			continue
		var shown: Dictionary = view.pings.shown(view.pings.marks[0])
		var room := Rect2(Vector2.ZERO, Vector2(WINDOW) - Vector2(Pings.PANEL if view.master else 0.0, 0))
		t.check(shown["way"].x < -0.9 and room.has_point(shown["at"]) and shown["at"].x < room.size.x / 3 and shown["text"].ends_with(" · 27 м"), "past the edge there is an arrow to it: %s" % shown)
	t.check(two.pings.shown(two.pings.marks[0])["way"] == Vector2.ZERO, "and he himself sees the ring")
	# The arrow at a far foe is that foe, and its two arrows do not cover each other.
	_put(FOE, Vector3(11, 0, 0.6), SIDE)
	t.check(await _until(func() -> bool: return two.far.marks.has(FOE)), "a foe past the edge has an arrow")
	await _frames(2)
	two.pings.marks.clear()
	for i in 30: # it moves with the camera, which goes to the mouse
		var move := InputEventMouseMotion.new()
		move.position = two.far.marks[FOE][0]
		two.get_viewport().push_input(move, true)
		await t.process_frame
	await _mark(two, two.far.marks[FOE][0])
	t.check(await _until(func() -> bool: return two.pings.marks.size() == 1 and two.pings.marks[0]["at"].distance_to(_server.sim.actors[FOE].position) < 0.1), "a mark on the arrow is on the foe: %s" % [two.pings.marks])
	if two.pings.marks.size() == 1:
		t.check(two.pings.shown(two.pings.marks[0])["at"].distance_to(two.far.marks[FOE][0]) > 50.0, "and is told from it")
		two.pings.marks[0]["left"] = 0.01
		await _frames(2)
		t.check(two.pings.marks.is_empty(), "a mark does not stay")
	await _his_pages()
	for view: Node in [one, two]:
		view.client.leave()
		view.get_viewport().queue_free()
	await _frames(2)
	t.groups_done += 1


## The master in a body: his panels take the mouse as the pages of a hero do.
func _his_pages() -> void:
	_client.send_command("take", {"id": FOE})
	t.check(await _until(func() -> bool: return _view._body_id == FOE and _view._predictor.active() and _view._has_mouse()), "the master is in a body")
	_move(_of(_view.figures[FOE].token.middle() + Vector2(-50, 0)))
	await _frames(2)
	for action: String in ["director", "tools", "sheet"]:
		var yaw: float = _view._yaw
		_key(Settings.key(action))
		await _frames(2)
		t.check(_view._page_open() and not _view._has_mouse(), action + ": it is open and has the mouse")
		_client._last_message = {}
		_move(Vector2(200, 700))
		_button(_was)
		await _frames(1)
		t.check(_said() != "attack" and absf(angle_difference(_view._yaw, yaw)) < 0.01, action + ": his body does nothing")
		_move(_of(_view.figures[FOE].token.middle() + Vector2(-50, 0)))
		_key(Settings.key(action))
		await _frames(2)
		_button(_was)
		t.check(_view._has_mouse() and _said() == "attack", "%s: shut, and he strikes: %s" % [action, _said()])
	t.check(not _view._sheet().contains("поворот"), "and is not told of a camera there is not")
	# Every key of his, too.
	for action: String in Settings.ACTIONS.keys() + Settings.HOLDS.keys():
		_key(Settings.key(action))
		await t.process_frame
		if _view._hud.asking() or _view._hud.menu_open():
			_key(KEY_ESCAPE)
	t.check(is_instance_valid(_view) and _client.seat == 0, "whatever he presses, the game goes on")
