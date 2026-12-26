extends "res://tests/test_view.gd"
## What a player changes and sees: settings and keys, the place of a spell before it is
## cast, the closer look, chat, markers, and enemies the master places before a fight.

const Settings := preload("res://view/settings.gd")
const SettingsPanel := preload("res://view/settings_panel.gd")
const Landing := preload("res://core/landing.gd")
const Combat := preload("res://core/combat.gd")
const Conditions := preload("res://core/conditions.gd")
const Kin := preload("res://core/kin.gd")
const Menu := preload("res://view/menu.gd")


## Stands where main.gd stands and writes down what the menu asks for.
class Listener extends Node:
	var asked: Array = []

	func practice(cls: String, look: String, origin := "", guise := "") -> void:
		asked.append(["practice", cls, look, origin, guise])

	func join(target: Dictionary) -> void:
		asked.append(["join", target])


func run(tree: SceneTree) -> void:
	t = tree
	Settings.path = "user://settings-test-%d.cfg" % OS.get_process_id()
	_letters("res://")
	await _settings()
	await _menu()
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "window test server starts")
	await _hero_window(port)
	await _master_window(port)
	await _condition_buttons(port)
	await _way_of_fighting(port)
	_server.queue_free()
	_main.free()
	Settings.values = Settings.DEFAULTS.duplicate()
	Settings.reset_keys()
	Settings.apply(t)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	await _frames(3)


## Windows has no fallback fonts here: a sign the built-in font lacks is an empty box.
func _letters(folder: String) -> void:
	var font := ThemeDB.fallback_font
	var strings := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"")
	for sub: String in ["core", "net", "sim", "view", "view2d", "voice", ""]:
		var files := DirAccess.get_files_at(folder.path_join(sub))
		var missing := {}
		for file: String in files:
			if not file.ends_with(".gd"):
				continue
			for line: String in FileAccess.get_file_as_string(folder.path_join(sub).path_join(file)).split("\n"):
				if line.strip_edges().begins_with("#"):
					continue
				for found: RegExMatch in strings.search_all(line):
					for sign: String in found.get_string():
						if sign.unicode_at(0) > 127 and not font.has_char(sign.unicode_at(0)):
							missing[sign] = file
		t.check(files.size() > 0 and missing.is_empty(), "the font has every sign used in %s: %s" % [sub if sub != "" else "main", missing])


func _settings() -> void:
	var used := {}
	for action: String in Settings.ACTIONS:
		used[Settings.key(action)] = true
	var pairs := 2 # on one key: one of a hero and one of the master, one of the old way of fighting and one of the new
	t.check(used.size() == Settings.ACTIONS.size() - pairs and Settings.key("withdraw") == Settings.key("release") and Settings.key("quick") == Settings.key("shoulder"), "no two other actions share a default key")
	t.check(Settings.bind("use", KEY_R) and Settings.key("use") == KEY_R and Settings.key("react") == KEY_E, "taking a used key swaps the two")
	t.check(not Settings.bind("use", KEY_ESCAPE) and not Settings.bind("nothing", KEY_P) and Settings.key("use") == KEY_R, "fixed keys stay fixed")
	Settings.put("fov", 400.0)
	Settings.put("shake", false)
	Settings.profile["name"] = "Мирон"
	Settings.store()
	var text := FileAccess.get_file_as_string(Settings.path)
	t.check(not text.contains("code") and not text.contains("invite") and not text.contains("TB1:"), "no invitation in the settings file")
	Settings.values = Settings.DEFAULTS.duplicate()
	Settings.reset_keys()
	Settings.profile["name"] = ""
	Settings.restore()
	t.check(Settings.read("fov") == 100.0 and not Settings.read("shake") and Settings.key("react") == KEY_E and Settings.profile["name"] == "Мирон", "everything returns after a restart, within limits")
	var broken := FileAccess.open(Settings.path, FileAccess.WRITE)
	broken.store_string("[view]\nfov=\"wide\"\nquality=77\n[keys]\nuse=82\nreact=82\n")
	broken.close()
	Settings.restore()
	used.clear()
	for action: String in Settings.ACTIONS:
		used[Settings.key(action)] = true
	t.check(Settings.read("fov") == 70.0 and Settings.read("quality") == 2 and used.size() == Settings.ACTIONS.size() - pairs, "a damaged file does no harm")
	# Files of older builds: the key of the gifts used to tear the rope.
	for case: Array in [[{"force": KEY_G}, KEY_G, KEY_U, "the usual key moves aside"], [{"force": KEY_H, "mercy": KEY_G}, -1, KEY_H, "a chosen key stays, the newcomer looks for a free one"],
			[{"use": KEY_U, "force": KEY_G}, KEY_G, -1, "a taken new key is replaced by a free one"]]:
		var old := ConfigFile.new()
		for action: String in Settings.ACTIONS:
			if action != "gift":
				old.set_value("keys", action, KEY_G if action == "force" else Settings.ACTIONS[action][1])
		for action: String in case[0]:
			old.set_value("keys", action, case[0][action])
		if case[0].get("force") == KEY_H: # H had another owner
			for action: String in Settings.ACTIONS:
				if Settings.ACTIONS[action][1] == KEY_H:
					old.set_value("keys", action, Settings.ACTIONS["mercy"][1])
		old.save(Settings.path)
		Settings.reset_keys()
		Settings.restore()
		used.clear()
		for action: String in Settings.ACTIONS:
			used[Settings.key(action)] = true
		t.check(used.size() == Settings.ACTIONS.size() - pairs and (case[1] == -1 or Settings.key("gift") == case[1]) and (case[2] == -1 or Settings.key("force") == case[2]),
			"%s: gift %s, rope %s, %d keys" % [case[3], OS.get_keycode_string(Settings.key("gift")), OS.get_keycode_string(Settings.key("force")), used.size()])
	# A file of before the way out: it comes to its key beside the master's own, or to a free one when the player has something there.
	for case: Array in [[{}, KEY_X, KEY_X], [{"release": KEY_F9}, KEY_X, KEY_F9], [{"release": KEY_5, "potion": KEY_X}, KEY_Y, KEY_5]]:
		var old := ConfigFile.new()
		for action: String in Settings.ACTIONS:
			if action != "withdraw":
				old.set_value("keys", action, case[0].get(action, Settings.ACTIONS[action][1]))
		old.save(Settings.path)
		Settings.reset_keys()
		Settings.restore()
		t.check(Settings.key("withdraw") == case[1] and Settings.key("elude") == case[1] and Settings.key("release") == case[2], "%s: the way out on %s, the master's on %s" % [case[0], Settings.key_name("withdraw"), Settings.key_name("release")])
	Settings.values = Settings.DEFAULTS.duplicate()
	Settings.reset_keys()

	var panel := SettingsPanel.new()
	t.root.add_child(panel)
	panel.open()
	panel._buttons["use"].pressed.emit()
	var event := InputEventKey.new()
	event.physical_keycode = KEY_U
	event.pressed = true
	panel._input(event)
	t.check(Settings.key("use") == KEY_U and panel._buttons["use"].text.ends_with("U"), "a new key is set in the window: %s" % panel._buttons["use"].text)
	t.check(panel._buttons["swap"].text == "Другое плечо — держать V", "what is held is there too: " + panel._buttons["swap"].text)
	panel._buttons["swap"].pressed.emit()
	event.physical_keycode = KEY_W
	panel._input(event)
	t.check(Settings.key("swap") == KEY_V and "занята" in panel._buttons["swap"].text, "not on the key of walking, and it says so: " + panel._buttons["swap"].text)
	event.physical_keycode = KEY_J
	panel._input(event)
	t.check(Settings.key("swap") == KEY_J and panel._buttons["swap"].text.ends_with("держать J") and panel._buttons["eyes"].text.ends_with("— V"), "on a free one it is: " + panel._buttons["swap"].text)
	event.physical_keycode = KEY_ESCAPE
	panel._input(event)
	t.check(not panel.visible, "Esc closes it")
	panel.queue_free()
	Settings.reset_keys()
	Settings.put("volume", 0.0)
	Settings.put("shadows", false)
	Settings.apply(t)
	t.check(AudioServer.is_bus_mute(0), "volume zero is silence")
	Settings.values = Settings.DEFAULTS.duplicate()
	Settings.apply(t)
	await _frames(1)
	t.groups_done += 1


func _pick(list: OptionButton, index: int) -> void:
	list.select(index)
	list.item_selected.emit(index)


## The choice of a class, a species and its branch reaches the game and is still there when
## the menu comes back, with a name typed or without.
func _menu() -> void:
	var listener := Listener.new()
	t.root.add_child(listener)
	Menu.last = {"name": "", "invite": "", "address": "127.0.0.1", "port": C.PORT, "code": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
	Menu._known = true
	for round_number in 2:
		var menu := Menu.new()
		t.root.add_child(menu)
		menu.setup(listener, "")
		var lists := menu.find_children("*", "OptionButton", true, false).filter(func(list: OptionButton) -> bool: return not menu.find_children("*", "", true, false).any(func(node: Node) -> bool: return node is SettingsPanel and node.is_ancestor_of(list)))
		t.check(lists.size() == 3, "class, species and branch: %d lists" % lists.size())
		if round_number == 0:
			_pick(lists[0], C.HEROES.keys().find("bard"))
			_pick(lists[1], Kin.ALL.keys().find("halfling"))
			t.check(not lists[2].visible, "a species without branches shows no second list")
			_pick(lists[1], Kin.ALL.keys().find("tiefling"))
			_pick(lists[2], 2)
			t.check(lists[2].visible and lists[2].item_count == 3, "three legacies of a tiefling")
		var press := func(starts: String) -> void:
			for button: Node in menu.find_children("*", "Button", true, false):
				if (button as Button).text.begins_with(starts):
					(button as Button).pressed.emit()
		press.call("Тренировка")
		await _frames(2)
		var asked: Array = listener.asked.back()
		t.check(asked[0] == "practice" and asked[1] == "bard" and asked[3] == "tiefling:chthonic" and C.has_look("bard", asked[2]), "time %d: the yard for one gets the same hero: %s" % [round_number + 1, asked])
		press.call("Подключиться")
		await _frames(2)
		asked = listener.asked.back()
		t.check(asked[0] == "join" and asked[1]["cls"] == "bard" and asked[1]["origin"] == "tiefling:chthonic", "and so does a server: %s" % [asked[1].get("origin", "")])
		menu.queue_free()
		await _frames(2)
	Settings.profile = {"name": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
	Settings.restore()
	t.check(Settings.profile["kin"] == "tiefling" and Settings.profile["lines"]["tiefling"] == "chthonic", "the next launch remembers it: %s" % Settings.profile)
	Settings.profile = {"name": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
	listener.queue_free()
	t.groups_done += 1


func _down(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	_view._unhandled_input(event)


func _mouse(button: MouseButton, pressed := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	_view._unhandled_input(event)


func _events(kind: String) -> Array:
	return _heard.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


var _heard: Array = []


func _hero_window(port: int) -> void:
	await _join("wizard", "herocode", port)
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	var seat: int = _client.seat
	_server.sim.game_master("start", {"scene": "yard"})
	_server.sim.brains.clear()
	_server.sim.add_hero(4, "fighter", "Ася")
	var wizard: Node = _server.sim.actors[seat]
	_put(100, Vector3(9, 0, 7), Vector3.ZERO)
	_put(seat, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(4, Vector3(4, 0, 6), Vector3(5, 0, 6))
	_view._distance = 2.0
	await _frames(20)
	# A step right into a friend: another place is taken, and shown before the slot goes.
	await _point_at(Vector3(4, 0, 6))
	var slots: Array = wizard.slots.duplicate()
	_down(KEY_2)
	await _frames(12)
	var shown: Dictionary = _view._shown.duplicate()
	t.check(wizard.slots == slots and shown.get("reason", "?") == "", "holding the key spends nothing: %s" % [shown])
	t.check(shown["aim"].distance_to(_server.sim.actors[4].position) >= 0.75, "the marker stands beside the friend, not in them")
	_down(KEY_2, false)
	await _frames(10)
	t.check(wizard.slots[1] == slots[1] - 1 and wizard.position.distance_to(shown["aim"]) < 0.02, "the wizard lands on the marker: %.3f m off" % wizard.position.distance_to(shown["aim"]))
	# The right button takes it back.
	wizard.bonus_ready_at = 0
	wizard.slot_lock_until = 0
	slots = wizard.slots.duplicate()
	_down(KEY_2)
	await _frames(6)
	_mouse(MOUSE_BUTTON_RIGHT)
	_down(KEY_2, false)
	await _frames(8)
	t.check(wizard.slots == slots and _view._controls.held == 0, "the right button cancels")
	# The fireball names a friend it would burn.
	_put(seat, Vector3(-6, 0, 6), Vector3(5, 0, 6))
	await _frames(16)
	await _point_at(_server.sim.actors[4].position + Vector3(0, 0.2, 0))
	_down(KEY_1)
	await _frames(8)
	t.check(str(_view._shown.get("note", "")).contains("Ася (СВОЙ)"), "the preview warns about a friend: %s" % _view._shown.get("note", ""))
	_down(KEY_ESCAPE)
	t.check(_view._controls.held == 0 and not _view._hud.menu_open(), "Esc puts it away without opening the menu")
	_down(KEY_1, false)
	await _frames(6)
	t.check(wizard.slots == slots, "and nothing was cast")

	# A closer look changes what is seen, not what is allowed.
	var wide: float = _view._camera.fov
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_view._controls.precise = true
	await _frames(20)
	t.check(_view._camera.fov < wide * 0.65, "the right button brings the view closer")
	_view._controls.precise = false
	await _frames(20)
	t.check(_view._camera.fov > wide * 0.95, "and back")

	_heard.clear()
	_down(KEY_T)
	t.check(_view._hud.asking(), "T opens the chat")
	_view._hud._ask_text.text_submitted.emit("Жду у ворот\u0007")
	await _frames(10)
	var said := _events("chat")
	t.check(said.size() == 1 and said[0]["data"]["text"] == "Жду у ворот" and _view._hud._chat.text.contains("Жду у ворот"), "the message comes back to the screen, cleaned: %s" % [said])
	_mouse(MOUSE_BUTTON_MIDDLE)
	_mouse(MOUSE_BUTTON_MIDDLE)
	await _frames(12)
	t.check(_events("ping").size() <= 1, "markers cannot be spammed")
	await t.create_timer(0.6).timeout
	_mouse(MOUSE_BUTTON_MIDDLE)
	await _frames(12)
	t.check(_events("ping").size() >= 1 and _events("ping")[-1]["data"]["who"] == wizard.stats["name"], "a marker reaches the table")

	# Rebound keys work in the game itself.
	Settings.bind("eyes", KEY_K)
	_down(KEY_V)
	t.check(not _view._first, "the old key is free")
	_down(KEY_K)
	t.check(_view._first, "the new one switches the camera")
	Settings.reset_keys()
	# Losing the window lets go of everything.
	_down(KEY_1)
	_view._controls.precise = true
	_view._notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check(_view._controls.held == 0 and not _view._controls.precise, "nothing stays pressed after Alt+Tab")
	await _words()
	# Each outcome has its own word.
	var words := {}
	for roll: Array in [[18, true, false, 0, 15], [20, true, true, 0, 15], [2, false, false, 0, 15], [6, false, false, 0, 15], [9, false, false, 2, 17]]:
		words[_view._verdict({"face": roll[0], "bonus": 7, "hit": roll[1], "crit": roll[2], "cover": roll[3], "ac": roll[4], "damage": 9})[0]] = true
	t.check(words.keys() == ["-9", "КРИТ -9", "мимо", "броня", "укрытие"], "hit, crit, miss, armour and cover read differently: %s" % [words.keys()])
	_server.sim.remove_hero(4)
	await _leave()
	_server.sim.remove_hero(seat)
	_server._seats.erase(seat)
	t.groups_done += 1


## Words over one body stand in a column, over the crosshair and not on it, and a friend at
## the camera's elbow does not get letters across the whole window.
func _words() -> void:
	_put(100, Vector3(-3, 0, 6), Vector3(-6, 0, 6))
	_view._first = false
	await _frames(12)
	var floats: Node = _view._floats
	var sight: Rect2 = _view._hud._crosshair.get_global_rect()
	for target: float in [1.1, 2.3]: # at the chest, then above the head, where the words begin
		await _point_at(_server.sim.actors[100].position + Vector3(0, target, 0))
		var most := 0
		var clash := ""
		var covered := ""
		var told := 0
		var begun := Time.get_ticks_msec()
		while Time.get_ticks_msec() - begun < 1500:
			if told < 4 and Time.get_ticks_msec() - begun > told * 200:
				_view._float_text(100, ["-9", "КРИТ -24", "метка", "сбит с ног"][told], Color.WHITE, Vector3.ZERO, [72, 104, 72, 60][told])
				told += 1
			await t.process_frame
			var words: Array = floats.shown().filter(func(word: Array) -> bool: return word[0] is int and word[0] == 100)
			most = maxi(most, words.size())
			for i in words.size():
				if (words[i][2] as Rect2).intersects(sight):
					covered = "%s %s" % [words[i][1], words[i][2]]
				for j in i:
					if (words[i][2] as Rect2).intersects(words[j][2]):
						clash = "%s on %s" % [words[i][1], words[j][1]]
		t.check(told == 4 and most >= 3 and clash == "", "%d words over one foe never lie on each other: %s" % [most, clash])
		t.check(covered == "", "nor on the crosshair at %s: %s" % [sight, covered])
	await t.create_timer(1.2).timeout
	t.check(floats._piles.is_empty() and floats.get_child_count() == 0, "and they go away")
	var camera: Camera3D = _view._camera
	var tall: Array = []
	for away: float in [1.2, 5.0]:
		floats.say(0, "ошеломлён", Color.WHITE, camera.global_position - camera.global_basis.z * away + camera.global_basis.x * 0.4)
		tall.append((floats.shown().back()[2] as Rect2).size.y)
	t.check(tall[0] <= tall[1] * 1.05, "a word by the camera is no larger than one five metres away: %s" % [tall])


func _master_window(port: int) -> void:
	_server.sim.paused = false
	_server.sim.game_master("lobby", {})
	await _join("fighter", "mastercode", port)
	_press(KEY_N)
	_view._gm_focus = Vector3(5, 0, -3)
	await _frames(6)
	var tools: Node = _view._hud._tools
	t.check(tools.visible and not tools._add.disabled and not tools._clear.disabled, "before the start the master may place foes")
	tools._place.select(tools._place.item_count - 1)
	tools._add.pressed.emit()
	await _frames(12)
	t.check(_server.sim.actors.has(110) and _server.sim.actors[110].position.distance_to(Vector3(5, 0, -3)) < 0.05, "a foe appears under the camera")
	tools._clear.pressed.emit()
	await _frames(12)
	t.check(not _server.sim.actors.has(110), "and is taken away")
	# The invitation is at hand whenever somebody has to be let in: a save loaded in the
	# middle of a fight hid it, and the friends had no way back.
	var hud: Node = _view._hud
	hud.show_invite("TB1:line", "code", PackedStringArray(["127.0.0.1"]), port)
	await _frames(6)
	t.check(hud._invite.visible, "the room shows the invitation")
	var guest := Client.new()
	t.root.add_child(guest)
	guest.start("127.0.0.1", port, "herocode", "wizard", "Гость")
	await _until(func() -> bool: return guest.seat > 0)
	_server.sim.game_master("start", {"scene": "yard"})
	await _until(func() -> bool: return _client.snap["phase"] == "running")
	await _frames(4)
	t.check(not hud._invite.visible, "a running fight does not")
	_server.sim.paused = true
	t.check(await _until(func() -> bool: return hud._invite.visible), "a pause brings it back, so does a loaded save")
	_server.sim.paused = false
	t.check(await _until(func() -> bool: return not hud._invite.visible), "and it leaves with the pause")
	guest.leave()
	t.check(await _until(func() -> bool: return hud._invite.visible), "a lost friend can be sent a new one")
	t.check(hud._menu.get_child(0).get_children().any(func(one: Node) -> bool: return one is Button and one.text == "Скопировать приглашение"), "and the personal menu always has it")
	guest.queue_free()
	await _leave()
	t.groups_done += 1


## The two buttons of the master's window work for every condition of the list, all the way
## through the server: once it refused both, and only the simulation had been tested.
func _condition_buttons(port: int) -> void:
	await _join("fighter", "mastercode", port)
	var sim: Node = _server.sim
	sim.paused = false
	sim.add_hero(9, "rogue", "Лев")
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	var hero: Node = sim.actors[9]
	sim.actors[100].wish = Vector3.ZERO # nobody drives it now
	sim.actors[100].position = hero.position + Vector3(1.2, 0, 0)
	var tools: Node = _view._hud._tools
	if not tools.visible:
		_press(KEY_N)
	# The first snapshot may be older than the hero: until then the list has the guest of the window before in it.
	t.check(await _until(func() -> bool: return tools._anyone.get_item_index(9) >= 0 and tools._source.get_item_index(100) >= 0 and not tools._condition_buttons[0].disabled), "the window lists the hero and the guard")
	var refused: Array = []
	_client.command_answered.connect(func(ok: bool, reason: String) -> void:
		if not ok:
			refused.append(reason))
	tools._anyone.select(tools._anyone.get_item_index(9))
	tools._source.select(tools._source.get_item_index(100))
	t.check(tools._condition.item_count == Conditions.ALL.size(), "the list has all fifteen: %d" % tools._condition.item_count)
	for i in tools._condition.item_count:
		var kind: String = tools._condition.get_item_metadata(i)
		tools._condition.select(i)
		tools._condition.item_selected.emit(i)
		t.check(tools._source.disabled != (kind in ["charmed", "frightened", "grappled"]) and tools._span.disabled == (kind in ["exhaustion", "grappled", "prone"]), "%s: only the fields that matter are open" % kind)
		tools._condition_buttons[0].pressed.emit()
		t.check(await _until(func() -> bool: return hero.has(kind)), "the button lays %s: %s" % [kind, refused])
		tools._condition_buttons[1].pressed.emit()
		t.check(await _until(func() -> bool: return not hero.has(kind)), "the button lifts %s: %s" % [kind, refused])
		hero.prone = false
	t.check(refused.is_empty(), "nothing is refused: %s" % [refused])
	sim.game_master("lobby", {})
	sim.remove_hero(9)
	await _leave()
	t.groups_done += 1


## The master's list of the two ways of fighting, and the words every player reads.
func _way_of_fighting(port: int) -> void:
	var warning := Settings.spelled(Combat.ALL[Combat.NEW]["note"])
	var whole := Settings.spelled(Combat.title(Combat.NEW))
	t.check(warning != "" and not warning.contains("{") and whole.contains(warning), "the unfinished way says so itself, with the keys of the player: " + warning)
	await _join("fighter", "mastercode", port)
	var hud: Node = _view._hud
	var list: OptionButton = hud._combat
	await _frames(6)
	t.check(list.is_visible_in_tree() and list.item_count == 2 and list.get_selected_metadata() == Combat.OLD, "the room offers both ways, the old one is chosen")
	t.check(hud._goal.contains(Combat.title(Combat.OLD)), "the room says which: %s" % hud._goal)
	_pick(list, 1)
	t.check(await _until(func() -> bool: return _server.sim.combat == Combat.NEW and hud._goal.contains(whole)), "the list changes it on the server, the warning is on the screen: %s" % hud._goal)
	hud._arrange()
	var lines: int = hud._objective.get_line_count() - 1 # the first says who begins
	t.check(lines <= 4 and hud._objective.get_theme_font_size("font_size") == 16, "four lines are enough for it in the room, the rest is in docs/WINDOWS.txt: %d at %s" % [lines, hud._root.size])
	t.check("\n".join(hud._lines).contains(warning), "and in the journal")
	_server.sim.game_master("start", {"scene": "yard"})
	t.check(await _until(func() -> bool: return not list.is_visible_in_tree()), "after the start the list is gone")
	t.check(hud._heading.contains((Combat.ALL[Combat.NEW]["name"] as String).to_lower()), "the heading names the unfinished way: %s" % hud._heading)
	await _leave()

	# A hero has no list, but reads the same.
	await _join("fighter", "herocode", port)
	t.check(await _until(func() -> bool: return _view._hud._heading.contains((Combat.ALL[Combat.NEW]["name"] as String).to_lower())), "a hero reads it in a fight: %s" % _view._hud._heading)
	_server.sim.game_master("lobby", {})
	t.check(await _until(func() -> bool: return _view._hud._goal.contains(warning)), "and in the room: %s" % _view._hud._goal)
	t.check(not _view._hud._combat.is_visible_in_tree(), "and cannot choose")
	_server.sim.game_master("combat", {"value": Combat.OLD})
	_server.sim.game_master("start", {"scene": "yard"})
	t.check(await _until(func() -> bool: return _view.client.snap["phase"] == "running") and not _view._hud._heading.contains("бой ("), "the old way is not announced in a fight: %s" % _view._hud._heading)
	await _leave()
	t.groups_done += 1
