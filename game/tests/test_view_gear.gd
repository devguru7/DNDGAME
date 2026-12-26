extends "res://tests/test_view.gd"
## Things in a real window over real sockets: the hint, the bag by keys and by mouse, the
## thing at hand, the master's gifts and every event.

const Items := preload("res://core/items.gd")
const Gear := preload("res://sim/gear.gd")
const Ailments := preload("res://sim/ailments.gd")
const Wares := preload("res://view/wares.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "things view server starts")
	await _hero(port)
	await _step_of_paper(port)
	await _master(port)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _text() -> String:
	return _view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"])


func _panel() -> Node:
	return _view._gear.panel


func _buttons() -> Array:
	return _panel()._actions.get_children().map(func(button: Button) -> String: return button.text)


func _click(start: String) -> bool:
	for button: Button in _panel()._actions.get_children():
		if button.text.begins_with(start):
			button.pressed.emit()
			return true
	return false


func _hero(port: int) -> void:
	await _join("fighter", "herocode", port)
	var sim: Node = _server.sim
	var seat: int = _client.seat
	var hero: Node = sim.actors[seat]
	sim.add_hero(9, "rogue", "Лев")
	sim.game_master("start", {"scene": "yard"})
	t.check(Gear.of(sim, 0).size() == 7 and Gear.of(sim, 0).all(func(thing: Dictionary) -> bool: return preload("res://core/map.gd").walkable(thing["at"].x, thing["at"].z)), "the free fight has a row of things to try: %d" % Gear.of(sim, 0).size())
	sim.things.clear()
	sim.brains.clear()
	sim.guard_attacks = false
	_view._capture(true)
	_put(seat, Vector3(-8, 0, 0), Vector3(0, 0, 0))
	sim.actors[9].position = Vector3(-8, 0, 1.2)
	sim.actors[100].position = Vector3(-4.5, 0, 0)
	hero.use_inspiration = false
	t.check(await _until(func() -> bool: return _view._gear.key_line(_view._my_state()).contains("I Сумка")), "the bag has its key on the screen: %s" % _view._gear.key_line(_view._my_state()))
	var ring := Gear.add(sim, "ring_protection", 0, Vector3(-8, 0, -0.8))
	t.check(await _until(func() -> bool: return _text().begins_with("E — поднять: Кольцо защиты")) and _text().contains("+1 к КД"), "the hint names the thing and what it does: %s" % _text())
	t.check(_view._gear._lying.has(ring["id"]), "it lies on the ground")
	_press(KEY_E)
	t.check(await _until(func() -> bool: return ring["owner"] == seat and _view._gear._lying.is_empty() and _view._gear.bag().size() == 1), "the key takes it, the ground is empty")
	# The bag with the keyboard.
	_press(KEY_I)
	t.check(await _until(func() -> bool: return _panel().visible and _panel()._name.text == "Кольцо защиты"), "the bag opens on it: " + _panel()._name.text)
	t.check(_panel()._change.text == "КД 18 » 19\nВсе спасброски +1", "what it would change: " + _panel()._change.text)
	t.check(_buttons().size() == 3 and _buttons()[0] == "Надеть: 10 с покоя (Enter)" and _buttons()[1] == "Отдать: Лев (1)", "what can be done: %s" % [_buttons()])
	await _until(func() -> bool: return hero.attack_ready_at <= sim.tick)
	_press(KEY_ENTER)
	t.check(await _until(func() -> bool: return hero.channel_kind == "don:%d" % ring["id"] and hero.channel_until > sim.tick), "Enter starts the bond")
	sim.tick += C.BOND_TICKS - 5
	t.check(await _until(func() -> bool: return ring["worn"] and _view._my_state().get("ac", 0) == 19), "and it works: %d" % _view._my_state()["ac"])
	t.check(await _until(func() -> bool: return _buttons()[0] == "Снять (Enter)") and _panel()._change.text.begins_with("КД 19 » 18"), "now it can be taken off")
	t.check(_view._sheet().contains("На вас: Кольцо защиты"), "the page of the hero knows it")
	var acid := Gear.add(sim, "acid", seat, Vector3.ZERO, 3)
	var fire := Gear.add(sim, "alchemist_fire", seat, Vector3.ZERO, 2)
	await _until(func() -> bool: return _view._gear.bag().size() == 3)
	for i in 5:
		if _panel()._name.text.begins_with("Алхимический"):
			break
		_press(KEY_DOWN)
		await _frames(2)
	t.check(_panel()._name.text == "Алхимический огонь ×2", "the arrows walk through the things: " + _panel()._name.text)
	_press(KEY_Q)
	_press(KEY_1)
	t.check(await _until(func() -> bool: return fire["n"] == 1 and Gear.of(sim, 9).size() == 1) and _view._gear.quick == "alchemist_fire", "one flask to a friend, the other at hand")
	_press(KEY_ESCAPE)
	await _frames(2)
	t.check(not _panel().visible and not _view._hud.menu_open(), "Escape closes the bag and not the game")
	# Thrown at whom the crosshair rests on.
	hero.attack_ready_at = 0
	await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
	t.check(await _until(func() -> bool: return _view._aim["target"] == 100), "the guard is in the crosshair")
	t.check(_view._gear.key_line(_view._my_state()).begins_with("6 Алхимический огонь ×1"), "the line shows it: " + _view._gear.key_line(_view._my_state()))
	sim.dice.script_faces([1, 3])
	_press(KEY_6)
	t.check(await _until(func() -> bool: return sim.actors[100].ablaze > 0 and _view.figures[100].data.get("ablaze", false)), "it flies and the guard burns")
	await _frames(3)
	t.check(is_instance_valid(_view._gear._flames.get(100)), "with a flame to be seen")
	sim.actors[100].ablaze = 0
	t.check(await _until(func() -> bool: return not is_instance_valid(_view._gear._flames.get(100))), "which goes out with the fire")
	_press(KEY_6, true)
	t.check(_view._gear.at_hand()["kind"] == "acid" and acid["n"] == 3, "the next one comes to hand, nothing is thrown")
	# On fire the key means only one thing.
	Gear.kindle(sim, hero)
	hero.attack_ready_at = 0
	t.check(await _until(func() -> bool: return _view._my_state().get("ablaze", false)), "the player learns of the fire")
	_press(KEY_E)
	t.check(await _until(func() -> bool: return hero.ablaze == 0 and hero.prone), "and the key does it")
	hero.prone = false
	# A dying friend comes before any thing on the ground.
	var lure := Gear.add(sim, "luckstone", 0, hero.position + Vector3(0, 0, 0.5))
	var friend: Node = sim.actors[9]
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	hero.attack_ready_at = 0
	t.check(await _until(func() -> bool: return _view._dying_near(_view._my_state()) and not _view._gear._near.is_empty() and not _view._gear._asked), "the hint is about the friend, the thing waits")
	sim.dice.script_faces([19])
	_press(KEY_E)
	t.check(await _until(func() -> bool: return friend.stable) and lure["owner"] == 0, "and so is the key")
	friend.hp = 38
	friend.dying = false
	friend.stable = false
	friend.prone = false
	sim.things.erase(lure["id"])
	# A full bag, the mouse, and the numbers of somebody it does not suit.
	for i in Items.BAG:
		if Gear.of(sim, seat, false).size() < Items.BAG:
			Gear.add(sim, "caltrops" if i == 0 else "war_wand", seat)
	Gear.add(sim, "luckstone", 0, hero.position)
	t.check(await _until(func() -> bool: return _text().contains("сумка полна")), "a full bag is said, the key stays free: " + _text())
	_press(KEY_I)
	await _until(func() -> bool: return _panel().visible)
	_panel()._choose(Gear.of(sim, seat, false)[-1]["id"])
	t.check(_panel()._name.text == "Жезл боевого мага +1" and _panel()._change.text.contains("не подходит"), "a wand is not for a fighter: " + _panel()._change.text)
	var before := Gear.of(sim, seat).size()
	t.check(_click("Положить на землю"), "a button for the mouse")
	t.check(await _until(func() -> bool: return Gear.of(sim, seat).size() == before - 1), "puts it down")
	t.check(_panel().size.y <= t.root.get_visible_rect().size.y and _panel().size.x <= t.root.get_visible_rect().size.x, "the bag fits the window: %s" % _panel().size)
	hero.hp = 0
	hero.dying = true
	hero.next_death_save = sim.tick + 9999
	t.check(await _until(func() -> bool: return not _panel().visible), "the bag falls shut with the hero")
	hero.hp = 40
	hero.dying = false
	# Every shape and every event, whoever it is about.
	for kind: String in Items.ALL:
		var ware := Wares.build(kind)
		t.check(ware.get_child_count() > 0 and Wares.LOOKS.has(kind), "it has a look: " + kind)
		ware.free()
	await _tell(sim, seat)
	await _tell(sim, 9)
	sim.game_master("lobby", {})
	sim.remove_hero(seat)
	sim.remove_hero(9)
	await _leave()
	_server._seats.erase(seat)


## The scroll of the misty step: while the key is down the marker stands where the server
## will put the reader, and until it is let go nothing is spent.
func _step_of_paper(port: int) -> void:
	for cls: String in ["wizard", "sorcerer", "warlock"]:
		await _join(cls, "herocode", port)
		var sim: Node = _server.sim
		var hero: Node = sim.actors[_client.seat]
		sim.add_hero(9, "fighter", "Лев")
		sim.game_master("start", {"scene": "yard"})
		sim.things.clear()
		sim.brains.clear()
		sim.guard_attacks = false
		_view._capture(true)
		_view._gear.quick = ""
		var slots: Array = hero.slots.duplicate()
		var mist := Gear.add(sim, "scroll_misty", hero.id, Vector3.ZERO, 5)
		_put(100, Vector3(12, 0, 9), Vector3.ZERO)
		_put(9, Vector3(12, 0, 7), Vector3.ZERO)
		await _until(func() -> bool: return _view._gear.at_hand().get("kind", "") == "scroll_misty")
		var chance := RandomNumberGenerator.new()
		chance.seed = 104
		var landed := 0
		for i in (40 if cls == "wizard" else 1):
			if landed == 5:
				break
			var from := Vector3(chance.randf_range(-10, 10), 0, chance.randf_range(-6, 8))
			var to := from + Vector3(chance.randf_range(2.0, 12.0), 0, 0).rotated(Vector3.UP, chance.randf() * TAU)
			if cls != "wizard":
				from = Vector3(-6, 0, 6)
				to = Vector3(-1, 0, 6)
			if not Map.walkable(from.x, from.z) or not Map.walkable(to.x, to.z) or not sim.room_at(hero, from):
				continue
			var shown := await _hold_paper(hero, from, to)
			if shown.get("reason", "?") != "": # a wall may be in the way: then the key does nothing
				continue
			landed += 1
			t.check(await _paper_agrees(hero, mist, shown), "%s, from %s to %s: %s, landed at %s" % [cls, from, to, shown, hero.position])
			mist["n"] = 5
		t.check(landed == (5 if cls == "wizard" else 1) and hero.slots == slots, "%s: %d steps without a slot" % [cls, landed])
		if cls == "wizard":
			await _paper_edges(hero, mist)
		sim.game_master("lobby", {})
		sim.remove_hero(9)
		var seat: int = _client.seat
		sim.remove_hero(seat)
		await _leave()
		_server._seats.erase(seat)
	t.groups_done += 1


func _key_6(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_6
	event.pressed = down
	_view._unhandled_input(event)


## The reader stands there, aims and holds the key down. Returns what the screen promises.
func _hold_paper(hero: Node, from: Vector3, to: Vector3) -> Dictionary:
	hero.bonus_ready_at = 0
	_put(hero.id, from, to)
	await _until(func() -> bool: return _view.figures[hero.id].position.distance_to(hero.position) < 0.05)
	await _point_at(Vector3(to.x, Map.height_at(to.x, to.z), to.z))
	_key_6(true)
	await _frames(8)
	return _view._shown.duplicate()


## Held, the scroll is whole and the marker is seen; let go, the hero is on the marker.
func _paper_agrees(hero: Node, mist: Dictionary, shown: Dictionary) -> bool:
	var before: Vector3 = hero.position
	var had: int = mist["n"]
	var ring: Node3D = _view._marker._parts[0]
	var honest: bool = _view._controls.held != 0 and ring.is_visible_in_tree() and ring.position.distance_to(shown["aim"]) < 0.1 and before.distance_to(shown["aim"]) <= C.MISTY_RANGE
	_key_6(false)
	await _until(func() -> bool: return mist["n"] < had, 60)
	return honest and mist["n"] == had - 1 and hero.position.distance_to(shown["aim"]) < 0.02 and _view._controls.held == 0


func _paper_edges(hero: Node, mist: Dictionary) -> void:
	var sim: Node = _server.sim
	# Taken back with Escape and with the right button.
	for way: String in ["Escape", "the right button"]:
		var shown := await _hold_paper(hero, Vector3(-6, 0, 6), Vector3(-1, 0, 6))
		t.check(shown.get("reason", "?") == "" and shown["note"] == "Свиток туманного шага ×5", "the hint names what will be read: %s" % [shown])
		if way == "Escape":
			_press(KEY_ESCAPE)
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_RIGHT
			click.pressed = true
			_view._unhandled_input(click)
		_key_6(false)
		await _frames(12)
		t.check(mist["n"] == 5 and hero.position.distance_to(Vector3(-6, 0, 6)) < 0.1 and _view._controls.held == 0 and not _view._hud.menu_open(), "%s takes it back, the scroll is whole" % way)
	# A quick tap is shown first and then does the same.
	await _hold_paper(hero, Vector3(-6, 0, 6), Vector3(-1, 0, 6))
	_view._controls.drop_held()
	_press(KEY_6)
	t.check(mist["n"] == 5 and _view._controls.held != 0, "a tap does not act before it is seen")
	t.check(await _until(func() -> bool: return mist["n"] == 4 and hero.position.distance_to(Vector3(-1, 0, 6)) < 0.5), "and then it acts: %s" % hero.position)
	mist["n"] = 5
	# Farther than nine metres, onto a friend, up a slope.
	var far := await _hold_paper(hero, Vector3(-6, 0, 6), Vector3(5, 0, 6))
	t.check(await _paper_agrees(hero, mist, far) and hero.position.distance_to(Vector3(-6, 0, 6)) > 8.0, "too far: as far as it reaches, %s" % [far])
	mist["n"] = 5
	_put(9, Vector3(-1, 0, 6), Vector3.ZERO)
	await _frames(12)
	var beside := await _hold_paper(hero, Vector3(-6, 0, 6), Vector3(-1, 0, 6))
	t.check(await _paper_agrees(hero, mist, beside) and hero.position.distance_to(sim.actors[9].position) >= 0.75, "a taken place: beside the friend, %s" % [beside])
	mist["n"] = 5
	_put(9, Vector3(12, 0, 7), Vector3.ZERO)
	var slope := await _hold_paper(hero, Vector3(10.5, 0, -12), Vector3(17, 0, -12))
	t.check(await _paper_agrees(hero, mist, slope) and hero.position.y > 0.2, "up a slope: %s" % [slope])
	mist["n"] = 5
	# What forbids the step is said while the key is down, and the server says no to the same.
	for kind: String in ["frightened", "blinded"]:
		_put(100, Vector3(2, 0, 6), Vector3.ZERO)
		Ailments.afflict(sim, hero, kind, 100, 9000)
		await _frames(8)
		var no := await _hold_paper(hero, Vector3(-6, 0, 6), Vector3(-2, 0, 6))
		t.check(no.get("reason", "") == {"frightened": "Страх не пускает ближе", "blinded": "Нужно видеть, куда шагнуть"}[kind], "%s: the hint says no: %s" % [kind, no])
		_key_6(false)
		await _frames(12)
		t.check(mist["n"] == 5 and hero.position.distance_to(Vector3(-6, 0, 6)) < 0.1, "nothing is spent")
		t.check(sim.command(hero.id, "item", {"do": "use", "id": mist["id"], "target": 0, "rope": false, "aim": Vector3(-2, 0, 6), "alt": true}) != "" and mist["n"] == 5, "the server would refuse too")
		Ailments.cure(sim, hero, kind)
	# The scroll is gone while the key is down: nothing is left to show or to send.
	await _hold_paper(hero, Vector3(-6, 0, 6), Vector3(-1, 0, 6))
	sim.things.erase(mist["id"])
	t.check(await _until(func() -> bool: return _view._controls.held == 0 and _view._shown.is_empty()), "no scroll, no marker")
	_key_6(false)


func _tell(sim: Node, who: int) -> void:
	var at: Vector3 = sim.actors[who].position
	for kind: String in ["took", "dropped"]:
		sim.emit(kind, {"actor": who, "kind": "arrows", "n": 3, "at": at})
	sim.emit("gave", {"actor": who, "to": 9 if who != 9 else 1, "kind": "acid", "n": 1})
	sim.emit("spilled", {"actor": who, "count": 4})
	sim.emit("granted", {"actor": who, "kind": "luckstone"})
	sim.emit("granted", {"actor": 0, "kind": "luckstone"})
	for kind: String in ["donned", "doffed"]:
		sim.emit(kind, {"actor": who, "kind": "luckstone"})
	for kind: String in Items.ALL:
		if Items.ALL[kind].get("use", "") == "drink":
			sim.emit("drank", {"actor": who, "target": who, "kind": kind, "amount": 7})
	sim.emit("flask", {"actor": who, "kind": "acid", "from": at, "to": at + Vector3(2, 0, 0), "target": 0})
	sim.emit("flask", {"actor": who, "kind": "acid", "from": at, "to": at + Vector3(2, 0, 0), "target": 100, "face": 3, "bonus": 2, "dc": 12, "saved": false, "faces": [1, 2], "damage": 3})
	for kind: String in ["kindled", "scattered"]:
		sim.emit(kind, {"actor": who, "at": at})
	sim.emit("scorched", {"actor": who, "damage": 2})
	for by: String in ["", "wave", "sleet_storm"]:
		sim.emit("doused", {"actor": who, "by": by})
	sim.emit("rope_doused", {"by": "sleet_storm"})
	for water in [true, false]:
		sim.emit("snagged", {"actor": who, "face": 3, "bonus": 1, "dc": 15, "saved": water, "damage": 1})
	sim.emit("pearl", {"actor": who, "circle": 3})
	sim.emit("crumbled", {"actor": who, "kind": "wand_missiles"})
	sim.emit("evaded", {"actor": who, "left": 1})
	for by: int in [0, who, 9]:
		sim.emit("hasted", {"actor": who, "by": by})
	for yes in [true, false]:
		sim.emit("slowed_down", {"actor": who, "tired": yes})
		sim.emit("heels", {"actor": who, "on": yes, "left": 9})
		sim.emit("scroll_read", {"actor": who, "kind": "scroll_misty", "left": int(yes)})
		sim.emit("deciphered", {"actor": who, "kind": "scroll_haste", "face": 9, "bonus": 3, "dc": 13, "success": yes})
	sim.emit("revived", {"actor": who, "by": 9})
	await _frames(25)


func _master(port: int) -> void:
	await _join("fighter", "mastercode", port)
	var sim: Node = _server.sim
	sim.add_hero(9, "rogue", "Лев")
	sim.game_master("start", {"scene": "mission"})
	sim.brains.clear()
	t.check(await _until(func() -> bool: return _view._gear._lying.size() == 4), "the master sees what lies by the way: %d" % _view._gear._lying.size())
	t.check(_view._gear._lying.values().all(func(node: Node3D) -> bool: return (node.get_meta("label") as Label3D).visible), "with its names")
	_view._hud.toggle_tools()
	var tools: Node = _view._hud._tools
	await _until(func() -> bool: return tools._hero.item_count == 1)
	for i in tools._thing.item_count:
		if tools._thing.get_item_metadata(i) == "cloak_elvenkind":
			tools._thing.select(i)
	(tools._hero_buttons[2] as Button).pressed.emit()
	t.check(await _until(func() -> bool: return Gear.of(sim, 9).size() == 1) and Gear.of(sim, 9)[0]["kind"] == "cloak_elvenkind", "a gift from the panel")
	_view._gm_focus = Vector3(2, 0, 3)
	(tools._hero_buttons[3] as Button).pressed.emit()
	t.check(await _until(func() -> bool: return Gear.of(sim, 0).size() == 5) and Gear.of(sim, 0)[-1]["at"] == Vector3(2, 0, 3), "and one under the camera")
	# The server has it already; the window learns of it with the next snapshot.
	t.check(await _until(func() -> bool: return _client.snap["gm"]["bags"][0][1].size() == 1), "whose bag holds what is known to the master")
	_view._hud.toggle_tools()
	sim.game_master("lobby", {})
	await _until(func() -> bool: return _view._gear._lying.is_empty())
	t.check(_view._gear._lying.is_empty(), "nothing is left lying in the lobby")
	sim.remove_hero(9)
	await _leave()
