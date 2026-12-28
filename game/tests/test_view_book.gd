extends "res://tests/test_pointer2d.gd"
## The living book on the screen (view/living_book.gd, view/games/book_panel.gd, view2d/places2d.gd): real keys and presses of the mouse open the
## leaf, choose the card, lay the runes and throw the spell, and the server says what it was worth. Nothing is spent before the last press.

const Book := preload("res://core/games/book.gd")
const Phrases := preload("res://voice/phrases.gd")
const Grimoire := preload("res://core/grimoire.gd")

var _ms := 100000 # the clock of the book


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	await _as("wizard")
	_view._living.clock = func() -> int: return _ms
	_phrases()
	await _leaves()
	await _thrown()
	await _refused()
	await _said()
	await _places_of_all()
	await _read_aloud()
	await _halt()
	await _close()
	t.root.size = size


func _living() -> Node:
	return _view._living


func _key(code: Key, down := true, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	event.shift_pressed = shift
	t.root.push_input(event)


func _tap(code: Key, shift := false) -> void:
	_key(code, true, shift)
	_key(code, false, shift)


func _on_card(id: String) -> Vector2:
	var panel: Control = _living().panel
	panel.follow()
	return panel.position + panel.card(_living().here().find(id)).get_center()


func _fresh_hands() -> void:
	var hero: Node = _server.sim.actors[_client.seat]
	hero.max_hp = 999 # he may stand in his own fire
	hero.hp = 999
	hero.slots.assign([4, 3, 2])
	_living().close()
	t.rest(hero)
	hero.slot_lock_until = 0
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	for charm: Dictionary in _server.sim.charms.duplicate():
		_server.sim.Grimoire._end(_server.sim, charm, "test")
	hero.conc = {}
	await _until(func() -> bool: return _view._my_state()["hp"] > 0 and _view._my_state()["conc"] == "" and _view._my_state()["slots"] == [4, 3, 2] and _view._my_state()["attack_ready"] <= _client.snap["tick"], 90)
	_told.clear()


## The leaf of this spell is opened by the keys, its card pressed and its runes laid, so many ms each, so many of them wrong.
func _lay(id: String, every := 200, wrong := 0) -> void:
	_tap(KEY_1)
	_ms += 1000
	var there := Book.leaf_of(_living().leaves(), id)
	if there != 0:
		_tap((KEY_1 + there) as Key)
	_ms += 1000
	_button(_on_card(id))
	for i in Book.RUNES if _living().stage == "runes" else 0:
		_ms += every
		_tap((KEY_0 + (Book.runes(id)[i] if i >= wrong else Book.runes(id)[i] % 4 + 1)) as Key)


func _heard(kind: String) -> Array:
	return _told.filter(func(event: Dictionary) -> bool: return event["kind"] == kind).map(func(event: Dictionary) -> Dictionary: return event["data"])


func _phrases() -> void:
	for id: String in Book.OWN.keys() + Book.FREE.keys() + Grimoire.ALL.keys().filter(func(one: String) -> bool: return Book.has(one)):
		var entry := Phrases.entry(id)
		if entry.get("voice", []).size() < 2:
			continue
		t.check(Phrases.said(id, Phrases.Abilities.normal(entry["voice"][0])) == "name" and Phrases.said(id, Phrases.Abilities.normal(entry["voice"][1])) == "formula", "%s: the two phrases are told apart" % id)
	for heard: String in Phrases.entry("fireball")["heard"]:
		t.check(Phrases.said("fireball", Phrases.Abilities.normal(heard)) == "formula", "«%s» is the formula misheard" % heard)
	t.groups_done += 1


## Keys, wheel, tabs and marks; and it takes no more than its share of the window.
func _leaves() -> void:
	var book := _living()
	t.check(book.reads() and not book.shown(), "the wizard has a book and it is shut")
	for window: Vector2i in SIZES:
		t.root.size = window
		await _frames(2)
		_tap(KEY_3)
		await _frames(2)
		var all := Rect2(Vector2.ZERO, _view._hud.get_viewport().get_visible_rect().size) if _view._hud.has_method("get_viewport") else Rect2(Vector2.ZERO, window)
		var panel: Control = book.panel
		t.check(book.stage == "leaf" and book.leaf == 2 and panel.visible and panel.size.x <= all.size.x * 0.55 and all.encloses(panel.get_rect()) and panel.position.x > all.size.x * 0.4, "%s: at the right side: %s" % [window, panel.get_rect()])
		t.check(range(book.here().size()).all(func(i: int) -> bool: return Rect2(Vector2.ZERO, panel.size).encloses(panel.card(i))) and panel.card(3).end.y < panel.size.y - 44, "%s: with room for four cards" % window)
		_tap(KEY_3)
		t.check(not book.shown(), "the same key shuts it")
	t.root.size = SIZES[0]
	await _frames(2)
	_tap(KEY_1)
	_tap(KEY_5)
	t.check(book.leaf == 4 and book.turning() > 0.0, "a digit turns to a leaf")
	_button(_on_card("web"))
	t.check(book.stage == "leaf", "and nothing is chosen while it turns")
	_tap(KEY_9)
	t.check(book.leaf == 4, "there is no ninth")
	_ms += 300
	_button(book.panel.get_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
	t.check(book.leaf == 3, "the wheel: one leaf")
	_button(book.panel.get_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
	t.check(book.leaf == 3, "and no faster than they turn")
	_button(book.panel.position + book.panel.tab(1).get_center())
	t.check(book.leaf == 1, "a tab")
	_tap(KEY_5)
	_tap(KEY_2, true)
	_tap(KEY_ESCAPE)
	_tap(KEY_2)
	t.check(not _view._hud.menu_open() and book.leaf == 4 and book.marks()[1] == 4, "a key that opens another leaf from now on")
	_view._tome._remember("wizard", "marks", book.MARKS)
	_key(KEY_CTRL)
	t.check(book.stage == "leaf" and book.leaf == 4, "the key of magic: the last leaf")
	t.check(_view._controls.running() == false, "nobody runs with his eyes in it")
	_key(KEY_CTRL, false)
	t.check(not book.shown(), "let go, and it is shut")
	_tap(KEY_1)
	_view._controls.dodge()
	t.check(not book.shown(), "a roll shuts it")
	t.groups_done += 1


## The whole way of a fireball: by hands of three kinds and by the dice.
func _thrown() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	for case: Array in [["hands", 200, 0, "perfect"], ["hands", 700, 0, "clean"], ["hands", 200, 1, "poor"], ["dice", 0, 0, ""]]:
		hero.ways["spell"] = case[0]
		await _fresh_hands()
		await _place(YARD, YARD + Vector3(7, 0, 0))
		await _until(func() -> bool: return _client.snap["book"]["hands"] == (case[0] == "hands"), 60)
		_lay("fireball", case[1], case[2])
		t.check(_living().stage == "aim" and _living().grade == case[3] and hero.slots[2] == 2, "%s: ready, %s and nothing spent" % [case, _living().grade])
		await _on_body(FOE)
		await _frames(2)
		t.check(not _view._shown.is_empty() and _view._shown["reason"] == "" and not _view._marker.marks.is_empty(), "%s: the place is shown" % [case])
		sim.dice._queue.clear()
		sim.dice.script_faces([4, 4, 4, 4, 4, 4, 4, 4, 1, 1])
		var hp: int = sim.actors[FOE].hp
		_button(_was)
		t.check(await _until(func() -> bool: return sim.actors[FOE].hp < hp, 60), "%s: it is thrown" % [case])
		var want: int = {"perfect": 42, "clean": 32, "poor": 22, "": 32}[case[3]]
		t.check(hp - sim.actors[FOE].hp == want and not _living().shown(), "%s: %d of %d" % [case, hp - sim.actors[FOE].hp, want])
		sim.dice._queue.clear()
	# The right button takes it back.
	hero.ways["spell"] = "hands"
	await _fresh_hands()
	await _until(func() -> bool: return _client.snap["book"]["hands"], 60)
	_lay("magic_missile")
	t.check(_living().stage == "aim", "a missile, ready")
	await _on_floor(YARD + Vector3(0, 0, 2))
	_button(_was)
	t.check(_living().stage == "aim", "with nobody under it, it stays in the hand")
	_button(_was, MOUSE_BUTTON_RIGHT)
	t.check(not _living().shown() and hero.slots[0] == 4, "taken back")
	# What needs no place goes at once.
	hero.studied.assign(["mage_armor", "sleep", "web", "blur"])
	await _until(func() -> bool: return "blur" in _client.snap["book"]["studied"], 60)
	_lay("blur")
	t.check(await _until(func() -> bool: return hero.conc.has("kind") or hero.slots[1] == 2, 60) and not _living().shown(), "a blur about oneself")
	hero.studied.assign(Grimoire.FIRST["wizard"])
	t.groups_done += 1


func _refused() -> void:
	var hero: Node = _server.sim.actors[_client.seat]
	await _fresh_hands()
	_tap(KEY_3)
	_button(_on_card("burning_hands"))
	t.check(_living().stage == "leaf" and _view._hud._toast_text == _living().SHUT, "what is not prepared: %s" % _view._hud._toast_text)
	hero.slots.assign([4, 3, 0])
	await _until(func() -> bool: return _view._my_state()["slots"][2] == 0, 60)
	_button(_on_card("fireball"))
	t.check(_living().stage == "leaf" and "ячеек" in _view._hud._toast_text, "no slots: %s" % _view._hud._toast_text)
	await _fresh_hands()
	# The hands are busy: it waits in the hand.
	_lay("lightning_bolt")
	hero.attack_ready_at = _server.sim.tick + 200
	await _until(func() -> bool: return _view._my_state()["attack_ready"] > _client.snap["tick"], 60)
	await _on_body(FOE)
	_button(_was)
	t.check(_living().stage == "aim" and hero.slots[2] == 2, "not before the turn")
	# The highest slot with the right button.
	await _fresh_hands()
	_tap(KEY_2)
	_button(_on_card("sleep"), MOUSE_BUTTON_RIGHT)
	t.check(_living().chosen == "sleep" and _living().circle("sleep") == 3, "the right button: the highest slot")
	_button(_on_card("sleep"), MOUSE_BUTTON_RIGHT)
	t.check(_living().circle("sleep") == 1, "and back")
	# The old keys lead to the card.
	_living().close()
	_view._controls.quick(false)
	t.check(_living().chosen == "misty_step" and _living().stage == "runes", "the key of the quick step")
	_living().close()
	t.groups_done += 1


## By word of mouth, as view/spoken.gd tells of it.
func _said() -> void:
	var sim: Node = _server.sim
	for case: Array in [["formula", 42], ["name", 32]]:
		await _fresh_hands()
		await _place(YARD, YARD + Vector3(7, 0, 0))
		_tap(KEY_3)
		t.check(_living().hears("fireball", case[0]) and _living().stage == "aim", "said, %s" % case[0])
		await _on_body(FOE)
		await _frames(2)
		sim.dice._queue.clear()
		sim.dice.script_faces([4, 4, 4, 4, 4, 4, 4, 4, 1, 1])
		var hp: int = sim.actors[FOE].hp
		_button(_was)
		await _until(func() -> bool: return sim.actors[FOE].hp < hp, 60)
		t.check(hp - sim.actors[FOE].hp == case[1], "%s: %d" % [case, hp - sim.actors[FOE].hp])
		sim.dice._queue.clear()
	await _fresh_hands()
	_tap(KEY_3)
	t.check(_living().hears("web", "name") and _living().stage == "leaf" and "не на этом листе" in _view._hud._toast_text, "not on this leaf: %s" % _view._hud._toast_text)
	t.check(not _living().hears("fire_bolt", "name") and not _living().hears("shield", "name"), "what the book does not hold goes its own way")
	t.check(_view.quick_spells().has("burning_hands") and not _view.quick_spells().has("web"), "only the open leaf is listened for")
	_living().close()
	t.groups_done += 1


## Every shape is seen on the floor of the picture, and a friend in it has a yellow circle.
func _places_of_all() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var layer: Node = _view.places
	var friend: int = sim.actors.keys().filter(func(id: int) -> bool: return id != _client.seat and sim.actors[id].is_hero())[0] if sim.actors.keys().any(func(id: int) -> bool: return id != _client.seat and sim.actors[id].is_hero()) else 0
	if friend == 0:
		friend = FRIEND
		sim.add_hero(FRIEND, "fighter", "Ася")
		await _until(func() -> bool: return _view.figures.has(FRIEND), 90)
	for id: String in ["fireball", "ice", "sleep", "web", "burning_hands", "lightning_bolt", "acid_splash", "thunderwave", "flaming_sphere", "gust_of_wind", "misty_step", "mage_armor", "ray_of_frost", "shocking_grasp", "find_familiar", "slow", "stinking_cloud"]:
		hero.studied.assign([id] if Grimoire.ALL.has(id) else [])
		hero.leaves = []
		await _fresh_hands()
		_put(friend, YARD + Vector3(1.0 if id == "mage_armor" else 2.2, 0, 0.4), Vector3.ZERO)
		await _place(YARD, YARD + Vector3(1.4, 0, 0) if id in ["shocking_grasp", "burning_hands"] else YARD + Vector3(4, 0, 0))
		await _until(func() -> bool: return Book.leaf_of(_living().leaves(), id) != -1 and (not Grimoire.ALL.has(id) or id in _client.snap["book"]["studied"]), 60)
		_lay(id)
		t.check(_living().stage == "aim", "%s: ready" % id)
		await _on_body(FOE if id not in ["mage_armor"] else friend)
		await _frames(3)
		var drawn: Array = _view._marker.marks.map(func(mark: Dictionary) -> int: return layer.outline(mark).size())
		t.check(not drawn.is_empty() and drawn.all(func(corners: int) -> bool: return corners >= 3) or _view._shots.told(id) != {} or _view._shown["reason"] != "", "%s: seen on the floor: %s %s" % [id, drawn, _view._shown])
		if id in ["fireball", "ice", "lightning_bolt"]:
			t.check(layer.friends.has(friend) or id == "ice", "%s: a friend stands in it: %s" % [id, _view._shown])
		_button(_was, MOUSE_BUTTON_RIGHT)
	hero.studied.assign(Grimoire.FIRST["wizard"])
	_put(friend, AWAY, Vector3.ZERO)
	t.groups_done += 1


## A ritual: the button held down on its card for three seconds, prepared or not.
func _read_aloud() -> void:
	var hero: Node = _server.sim.actors[_client.seat]
	hero.studied.assign(["mage_armor", "sleep", "web", "lightning_bolt"])
	hero.leaves = []
	await _fresh_hands()
	await _until(func() -> bool: return "find_familiar" not in _client.snap["book"]["studied"], 60)
	_tap(KEY_2)
	if _client.snap["book"]["calm"]:
		var at := _on_card("find_familiar")
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		t.root.push_input(event, true)
		_ms += 2000
		await _frames(2)
		t.check(_living().stage == "leaf" and _living().ritual == "find_familiar", "it is being read")
		_ms += 1100
		await _frames(2)
		t.check(_living().stage == "aim" and _living().chosen == "find_familiar", "and it is read")
		await _on_floor(YARD + Vector3(0, 0, 1.5))
		_button(_was)
		t.check(await _until(func() -> bool: return not _server.sim.Pets.owned(_server.sim, _client.seat).is_empty(), 90) and hero.slots[0] == 4, "it comes for nothing")
	else:
		t.check(false, "the yard is calm")
	t.groups_done += 1


## The halt: a click prepares, a spell dragged onto a leaf lies there, and after a short rest one is changed for another.
func _halt() -> void:
	var hero: Node = _server.sim.actors[_client.seat]
	hero.studied.assign(Grimoire.FIRST["wizard"])
	hero.shut.clear()
	hero.leaves = []
	hero.sealed = false
	await _fresh_hands()
	var panel: Control = _living().halt
	for window: Vector2i in SIZES:
		t.root.size = window
		await _frames(2)
		_tap(Settings.key("book"))
		await _frames(2)
		t.check(panel.visible and _view._tome.open() and Rect2(Vector2.ZERO, panel.get_viewport_rect().size).encloses(Rect2(panel.position, panel.size * panel.scale)), "%s: the halt, in the window" % window)
		_tap(KEY_ESCAPE)
		t.check(not panel.visible and not _view._hud.menu_open(), "and shut")
	t.root.size = SIZES[0]
	await _frames(2)
	var all: Array = panel.columns()
	t.check(all[0].size() == 4 and range(4).all(func(c: int) -> bool: return panel.row(c, all[c].size() - 1).end.y < panel.LARGE.y - panel.FOOT + 8) and panel.leaf(8).end.y < panel.LARGE.y - panel.FOOT + 12, "everything has room: %s" % [all.map(func(c: Array) -> int: return c.size())])
	_tap(Settings.key("book"))
	await _frames(2)
	var where := func(id: String) -> Vector2:
		for c: int in all.size():
			if id in all[c]:
				return panel.position + panel.row(c, all[c].find(id)).get_center() * panel.scale
		return Vector2.ZERO
	_button(where.call("fly"))
	t.check(await _until(func() -> bool: return "fly" in hero.studied, 60), "a ninth is prepared")
	await _until(func() -> bool: return "fly" in _client.snap["book"]["studied"], 60)
	_button(where.call("blur"))
	t.check("Мест" in _view._hud._toast_text, "a tenth is not: %s" % _view._hud._toast_text)
	_button(where.call("shield"))
	t.check(await _until(func() -> bool: return "shield" in _client.snap["book"]["shut"], 60), "the shield is put away")
	_button(where.call("ice"))
	t.check(hero.shut == ["shield"], "and the ice never")
	# Dragged onto the first leaf, and from a full one the last goes back.
	for id: String in ["web", "fireball"]:
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = where.call(id)
		down.global_position = down.position
		t.root.push_input(down, true)
		var up := down.duplicate()
		up.pressed = false
		up.position = panel.position + panel.leaf(0).get_center() * panel.scale
		up.global_position = up.position
		_move(up.position)
		t.root.push_input(up, true)
		t.check(await _until(func() -> bool: return id in _living().leaves()[0], 60), "%s lies on the first leaf: %s" % [id, _living().leaves()])
	t.check(Book.unfit(_living().leaves()) == "" and _living().leaves()[0].size() == 4, "and no leaf holds more than four")
	# A short rest: one for one.
	hero.sealed = true
	hero.recall = true
	await _until(func() -> bool: return _client.snap["book"]["recall"], 60)
	_button(where.call("fly"))
	_button(where.call("blur"))
	t.check(await _until(func() -> bool: return "blur" in hero.studied and "fly" not in hero.studied, 60) and not hero.recall, "one is changed for another: %s" % [hero.studied])
	_tap(Settings.key("book"))
	t.check(not panel.visible, "the same key shuts the halt")
	t.groups_done += 1
