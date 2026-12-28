extends "res://tests/test_panels2d.gd"
## The battle screen of the flat picture (view/battle_screen.gd): the plates tell what the server would say, their buttons do what the keys
## do, and nothing of theirs lies over anything else, whatever the class, the window and the size of the text.

const Abilities := preload("res://core/abilities.gd")
const Cursor := preload("res://view2d/cursor2d.gd")
const DeedBar := preload("res://view/deed_bar.gd")
const Frames := preload("res://view/frames.gd")
const HeroPlate := preload("res://view/hero_plate.gd")
const Turns := preload("res://core/turns.gd")
const Ring := preload("res://core/games/ring.gd")
const Ways := preload("res://core/ways.gd")
const MATE := 2
const DECK := Vector3(-1, 0, 6) # open deck in the courtyard
## They ask for more than a place and a foe beside, or change nothing on such a day; what they take is in their own files.
const ELSEWHERE := ["hide", "lands_aid"]


func run(tree: SceneTree) -> void:
	t = tree
	await _costs()
	_icons()
	_even()
	var size := t.root.size
	t.root.size = WINDOW
	await _open()
	var schooled: bool = Settings.read("schooled")
	Settings.put("schooled", true)
	_view.practice.set_physics_process(false)
	await _plates()
	await _presses()
	await _spent()
	await _switches()
	await _list()
	await _low()
	await _cursors()
	Settings.put("schooled", schooled)
	await _close()
	t.root.size = size


## The table of the screen against the server: what of the turn and which stock is gone after each deed.
func _costs() -> void:
	var tried := 0
	for cls: String in C.HEROES:
		var world := SubViewport.new()
		world.own_world_3d = true
		world.render_target_update_mode = SubViewport.UPDATE_DISABLED
		t.root.add_child(world)
		var sim: Node = load("res://sim/match.gd").new()
		world.add_child(sim)
		sim.set_physics_process(false)
		sim.add_hero(1, cls)
		sim.add_hero(MATE, "fighter")
		await t.physics_frame
		await t.physics_frame
		sim.game_master("start", {"scene": "yard"})
		sim.brains.clear()
		sim.combat = Combat.NEW
		var hero: Node = sim.actors[1]
		hero.position = DECK
		hero.grip = "two"
		sim.actors[MATE].position = DECK + Vector3(-1.1, 0, 0)
		sim.actors[100].position = DECK + Vector3(1.4, 0, 0)
		hero.face_towards(sim.actors[100].position)
		await t.physics_frame
		await t.physics_frame
		for id: String in Abilities.of(cls):
			var line: Dictionary = Abilities.ALL[id]
			if line["key"] < 1 or id in ["pact_panel", "font_of_magic"] + ELSEWHERE:
				continue
			var takes := Abilities.takes(id)
			var stock: String = Abilities.SPENDS.get(id, "slots" if line.has("circle") and takes != "" and id != "hunters_mark" else "")
			var done := false
			for target: int in [100, MATE]:
				sim.tick += C.ROUND * 40 # everything is back, and what lasted is over
				for field: String in Stocks.of(cls):
					if hero.get(field) != null:
						hero.set(field, Stocks.full(cls, field, Combat.NEW))
				hero.hp = 9
				sim.actors[MATE].hp = 9
				sim.actors[100].hp = sim.actors[100].max_hp
				var before: Variant = hero.get(stock).duplicate() if stock == "slots" else hero.get(stock) if stock != "" else null
				var why: String = sim.command(1, "skill", {"n": line["key"], "alt": line.has("alt"), "target": target, "aim": DECK + Vector3(3, 0.05, -6), "yaw": hero.yaw})
				if why != "" or done:
					continue
				done = true
				tried += 1
				var clocks: Dictionary = hero.clocks()
				var spent := Turns.BONUS if clocks["bonus_ready"] > sim.tick else Turns.BLOW if Turns.blows(clocks, sim.tick) > 0 else Turns.MAGIC if clocks["attack_ready"] > sim.tick else ""
				t.check(spent == takes or spent == Turns.MAGIC and takes == Turns.BLOW and Turns.of_action(cls, hero.weapon, "", []) < 2, "%s takes «%s», the table says «%s»" % [id, spent, takes])
				t.check(stock == "" or hero.get(stock) != before, "%s is paid for out of %s" % [id, stock])
		world.queue_free()
		await t.process_frame
	t.check(tried > 50, "nearly every deed was done: %d" % tried)
	t.groups_done += 1


func _icons() -> void:
	for icon: String in DeedBar.ICONS.values() + HeroPlate.ICONS.values().map(func(name: String) -> String: return "interface/icons/" + name):
		t.check(Frames.Art.picture(icon) != null, "there is a picture %s" % icon)
	for cls: String in C.HEROES:
		t.check(Frames.piece("portraits/" + cls) != null, "%s has a face" % cls)
		var hit := DeedBar.strike({"kind": cls, "form": "", "weapon": {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(cls, "")})
		t.check(hit[0] != "" and Frames.big(hit[1]) != null, "%s: the left button has a name and an icon: %s" % [cls, hit])
	t.check(Frames.box("title").texture_margin_left == 42.0 and Frames.box("title").texture_margin_right == 42.0 and Frames.piece("panel").get_size() == Vector2(96, 96), "twice as large, the runes of a title keep whole")
	t.groups_done += 1


## The pictures of the interface at the usual size of the text: every pixel of them a whole number of pixels of the screen.
func _even() -> void:
	var was: float = Settings.read("text")
	for room: Vector2 in [Vector2(1366, 768), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3840, 2160), Vector2(1600, 900), Vector2(1280, 720)]:
		Settings.values["text"] = 1.0
		var one := Settings.scale_for(room) * minf(room.x / 1366.0, room.y / 768.0) * Frames.PX
		t.check(absf(one - roundf(one)) < 0.001 and one >= 2.0, "%s: %.3f pixels of the screen in one of a picture" % [room, one])
		for text: float in [Settings.LIMITS["text"][0], 1.0, Settings.LIMITS["text"][1]]:
			Settings.values["text"] = text
			var units := room / (Settings.scale_for(room) * minf(room.x / 1366.0, room.y / 768.0))
			t.check(units.x >= 1049.9 and units.y >= 589.9, "%s, text %.1f: there is room for the pages: %s" % [room, text, units])
	Settings.values["text"] = was
	t.groups_done += 1


func _screen() -> Control:
	return _view._hud.screen


func _rects() -> Array:
	return [_screen().hero, _screen().deeds, _screen().side].map(func(plate: Control) -> Rect2: return plate.get_global_rect())


## Every class: the lines of the keys are gone, the plates are there, inside the window and apart; so they are in other windows.
func _plates() -> void:
	for cls: String in C.HEROES:
		await _as(cls)
		await _frames(3)
		_apart(cls)
		var ids: Array = _screen().deeds.spots.map(func(spot: Dictionary) -> String: return spot["row"]["what"])
		t.check("strike" in ids and "react" in ids and "dodge" in ids and "potion" in ids, "%s: what everybody has: %s" % [cls, ids])
		for row: Dictionary in _view.ring.entries():
			if row["n"] > 0 and not row["alt"] and row["what"] != "leaf":
				t.check(row["what"] in ids, "%s: «%s» has a button" % [cls, row["name"]])
		t.check(not _view._hud._abilities.visible and not _view._hud.turn_bar.visible and not _view._hud._health.visible, "%s: the old lines are not there" % cls)
	for room: Vector2i in [Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(1280, 720)]:
		t.root.size = room
		await _frames(3)
		_apart("%s" % room)
	t.root.size = WINDOW
	t.root.content_scale_factor = Settings.LIMITS["text"][1]
	await _frames(3)
	_apart("the largest text")
	t.root.content_scale_factor = 1.0
	await _frames(3)
	t.groups_done += 1


func _apart(where: String) -> void:
	var window := Rect2(Vector2.ZERO, _screen().get_viewport_rect().size)
	var all := _rects()
	t.check(_screen().visible and all.all(func(one: Rect2) -> bool: return window.encloses(one)), "%s: the plates are inside the window %s: %s" % [where, window.size, all])
	for i in all.size():
		for j in i:
			t.check(not (all[i] as Rect2).intersects(all[j]), "%s: the plates %d and %d are apart: %s" % [where, i, j, all])
	var middle := Rect2(window.size * Vector2(0.36, 0.0), window.size * Vector2(0.28, 0.6))
	t.check(all.all(func(one: Rect2) -> bool: return not one.intersects(middle)), "%s: the middle of the window is free: %s" % [where, all])


func _spot(what: String) -> Vector2:
	for spot: Dictionary in _screen().deeds.spots:
		if spot["row"]["what"] == what:
			return _screen().deeds.position + (spot["at"] as Rect2).get_center()
	return Vector2.INF


## A button does what its key does; the frame beside it lets the blow through; the right button blocks over all of it.
func _presses() -> void:
	await _as("fighter")
	await _place(YARD, YARD + Vector3(4, 0, 0))
	for row: Array in [["second_wind", "skill"], ["dodge", "dodge"], ["withdraw", "withdraw"], ["potion", "skill"]]:
		var at := _spot(row[0])
		_move(at)
		await _frames(2)
		t.check(_screen().over() and _screen()._said[0] != "", "%s: its name is over it: %s" % [row[0], _screen()._said])
		_client._last_message = {}
		_button(at)
		await _frames(1)
		t.check(_said() == row[1], "%s: a press sends the same as the key: %s" % [row[0], _said()])
	_client._last_message = {}
	_button(_spot("strike"), MOUSE_BUTTON_RIGHT)
	t.check(_said() == "block", "the right button is a block over a button too: %s" % _said())
	var frame: Vector2 = _screen().deeds.position + Vector2(3, _screen().deeds.size.y - 3)
	_move(frame)
	await _ready_to_strike()
	_client._last_message = {}
	_button(frame)
	t.check(_said() == "attack", "the frame between is no wall for a blow: %s" % _said())
	t.groups_done += 1


func _ready_to_strike() -> void:
	for i in 400:
		if _view._controls._hand_free():
			return
		await _frames(1)


## What is spent goes out and says for how long; a slot spent flies apart.
func _spent() -> void:
	await _as("priest")
	await _frames(3)
	var me: Node = _server.sim.actors[_client.seat]
	var row := func(what: String) -> Dictionary: return _screen().deeds.spots.filter(func(spot: Dictionary) -> bool: return spot["row"]["what"] == what)[0]
	me.sparks = 0
	me.hp = 5
	_server.sim.Tempo.spend_bonus(_server.sim, me)
	me.slots[0] -= 1
	for i in 30:
		await _frames(1)
		if not row.call("divine_spark")["row"]["able"]:
			break
	t.check(not row.call("divine_spark")["row"]["able"] and "не на что" in row.call("divine_spark")["about"], "no sparks: %s" % row.call("divine_spark")["about"])
	t.check(row.call("healing_word")["row"]["left"] > 0.0 and "ещё" in row.call("healing_word")["about"], "the bonus action is spent: %s" % row.call("healing_word")["about"])
	t.check(row.call("bless")["row"]["left"] == 0.0 and row.call("bless")["row"]["able"], "the action is not")
	t.check(_screen().hero._gone.size() == 1 and _screen().hero._gone[0].slice(0, 2) == [0, 3], "the fourth slot of the first circle is flying apart: %s" % [_screen().hero._gone])
	t.groups_done += 1


func _switches() -> void:
	var spots: Array = _screen().side.spots
	var die: Dictionary = spots.filter(func(spot: Dictionary) -> bool: return spot.get("piece", "").begins_with("switch_die"))[0]
	var at: Vector2 = _screen().side.position + (die["at"] as Rect2).get_center()
	_move(at)
	await _frames(2)
	_button(at)
	var mine := func() -> String: return _view._my_state()["ways"]["attack"]
	for i in 60:
		await _frames(1)
		if mine.call() == Ways.DICE:
			break
	t.check(mine.call() == Ways.DICE and Settings.read("ways")["attack"] == Ways.DICE, "a press on the die: attacks are by the dice")
	_view._hud.ways.pick("attack", Ways.HANDS)
	for door: Array in [["bag", func() -> bool: return _view._gear.panel.visible, "bag"], ["chat", _view._hud.asking, ""]]:
		var spot: Dictionary = _screen().side.spots.filter(func(one: Dictionary) -> bool: return one.get("icon", "") == door[0])[0]
		at = _screen().side.position + (spot["at"] as Rect2).get_center()
		_move(at)
		await _frames(2)
		_button(at)
		await _frames(2)
		t.check(door[1].call(), "%s: its button opens it" % door[0])
		_key(KEY_ESCAPE)
		await _frames(2)
	t.groups_done += 1


## F1: every key the settings know that a hero has, in a window that holds it; it takes no key and no press from him.
func _list() -> void:
	_key(KEY_F1)
	await _frames(2)
	var keys: Control = _view._hud.keys
	var text: String = keys._own.text + keys._all.text + keys._more.text
	t.check(keys.visible and Rect2(Vector2.ZERO, Vector2(WINDOW)).encloses(keys.get_global_rect()), "the list is there and fits: %s" % keys.get_global_rect())
	for action: String in Settings.ACTIONS.keys() + Settings.HOLDS.keys():
		if action in Settings.MASTERS + Settings.OLD_ONLY + ["swap", "outfit", "grip"] or action.begins_with("skill") or action.begins_with("book") and action != "book":
			continue
		t.check(Settings.key_name(action) + " — " in text, "%s is in it" % action)
	t.check(_view._has_mouse(), "the mouse is the hero's as before")
	_key(KEY_ESCAPE)
	await _frames(1)
	t.check(not keys.visible and not _view._hud.menu_open(), "Esc shuts it and nothing else")
	t.groups_done += 1


## A small game and the open book leave the plates free.
func _low() -> void:
	var panel: Control = load("res://view/games/ring_panel.gd").new()
	_view._games.add_child(panel)
	for at: Vector2 in [Vector2(683, 760), Vector2(100, 700), Vector2(1300, 600)]:
		panel.open(Ring.challenge({"id": "x", "params": {"zones": 1, "speed": 1.0}}, {}, 1, 1.0), {"at": at, "floor": _screen().low()})
		t.check(_rects().all(func(one: Rect2) -> bool: return not one.intersects(panel.get_global_rect())), "a game at %s: %s" % [at, panel.get_global_rect()])
	panel.queue_free()
	await _as("wizard")
	await _frames(3)
	_view._living.bookmark(1)
	await _frames(3)
	t.check(_view._living.shown(), "the book is open")
	for one: Control in _view._living.get_children().filter(func(node: Node) -> bool: return node is Control and node.visible) + [_view._living.get("page")].filter(func(node: Variant) -> bool: return node is Control):
		t.check(_rects().all(func(rect: Rect2) -> bool: return not rect.intersects(one.get_global_rect())), "the book is beside the plates: %s and %s" % [one.get_global_rect(), _rects()])
	_view._living.close()
	t.groups_done += 1


func _cursors() -> void:
	await _as("fighter")
	await _place(YARD, YARD + Vector3(4, 0, 0))
	await _on_body(FOE)
	await _frames(2)
	t.check(Cursor.choose(_view) == "cursor_attack", "a sword over a foe: %s" % Cursor.choose(_view))
	_move(_of(_view.figures[_client.seat].token.middle() + Vector2(-60, 30)))
	await _frames(2)
	t.check(Cursor.choose(_view) == "cursor", "and the arrow over the floor: %s" % Cursor.choose(_view))
	_view._shown = {"reason": "Далеко"}
	t.check(Cursor.choose(_view) == "cursor_no", "a barred circle where it would be refused")
	_view._shown = {}
	t.groups_done += 1
