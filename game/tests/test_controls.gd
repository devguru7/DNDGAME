extends RefCounted
## view/controls.gd: the keys as a table, and a real press of each of them in a window -> the
## command that leaves it, or what changes on the screen. No server here: the client only
## writes down what it is told to send.

const C := preload("res://core/config.gd")
const Match := preload("res://sim/match.gd")
const View := preload("res://view/game_view.gd")
const Controls := preload("res://view/controls.gd")
const Settings := preload("res://view/settings.gd")
const Main := preload("res://main.gd")

const GUARD := 100
const KEEPER := 102
const BOOK := ["find_familiar", "mirror_image", "web", "lightning_bolt"] # none of them needs somebody in the right place
const PLACED := 0.2 # seconds: a tap acts once its place was seen
## Who presses, with Shift or without -> [command, the part of it that tells the keys apart], or
## the name of what changes on the screen, see _screen. Every action the player can bind is here.
const PRESSES := [
	["fighter", "skill1", false, ["skill", {"n": 1, "alt": false, "target": GUARD}]], ["fighter", "skill2", true, ["skill", {"n": 2, "alt": true}]],
	["fighter", "skill3", false, ["skill", {"n": 3, "alt": false}]], ["fighter", "skill4", true, ["skill", {"n": 4, "alt": true}]],
	["fighter", "potion", false, ["skill", {"n": 5}]], ["fighter", "grip", false, ["skill", {"n": 6}]],
	["fighter", "gift", false, ["kin", {}]], ["fighter", "item", false, ["item", {"do": "use"}]],
	["fighter", "dodge", false, ["dodge", {"dir": Vector2.ZERO}]], ["fighter", "use", false, ["use", {}]], ["fighter", "force", false, ["break", {}]],
	["fighter", "mercy", false, ["mercy", {"value": true}]], ["fighter", "react", false, ["react", {}]], ["fighter", "reserve", false, ["insp", {"value": false}]],
	["fighter", "bag", false, "bag"], ["fighter", "eyes", false, "eyes"], ["fighter", "shoulder", false, "shoulder"], ["fighter", "sheet", false, "sheet"],
	["fighter", "chat", false, "ask"], ["fighter", "propose", false, "ask"], ["wizard", "magic", false, "note"], ["fighter", "outfit", false, "outfit"],
	["wizard", "skill1", false, ["skill", {"n": 1, "alt": false}]], ["wizard", "skill4", true, ["skill", {"n": 4, "alt": true}]],
	["wizard", "book1", false, ["spell", {"id": BOOK[0]}]], ["wizard", "book2", false, ["spell", {"id": BOOK[1]}]], ["wizard", "book3", false, ["spell", {"id": BOOK[2]}]], ["wizard", "book4", false, ["spell", {"id": BOOK[3]}]],
	["wizard", "book", false, "book"], ["wizard", "drop", false, ["drop", {}]],
	["master", "release", false, ["release", {}]], ["master", "skill1", false, ["wave", {}]], ["master", "director", false, "director"], ["master", "tools", false, "tools"],
]
## What waits until the menu is closed, and what waits for the start.
const UNDER_MENU_NOT := ["skill1", "skill2", "skill3", "skill4", "book1", "book2", "book3", "book4", "gift", "item", "potion", "grip", "dodge", "use", "force", "mercy", "react", "reserve", "drop",
	"propose", "chat", "magic", "bag", "book", "outfit"]
const IN_LOBBY_NOT := ["book1", "book2", "book3", "book4", "gift", "item", "propose", "bag", "wizard skill1"] # a place is shown only in a fight


class Quiet extends "res://net/client.gd":
	var said: Array = []

	func _process(_delta: float) -> void:
		pass

	func leave() -> void:
		pass

	func send_command(kind: String, data: Dictionary = {}) -> void:
		if kind != "focus": # follows the state by itself, no key sends it
			said.append([kind, data])


var t: SceneTree
var _sim: Match
var _client: Quiet
var _view: View
var _main: Node
var _world: SubViewport


func run(tree: SceneTree) -> void:
	t = tree
	Settings.reset_keys()
	Settings.pages["wizard"] = {"keys": BOOK, "picks": {}}
	_table()
	for who: String in ["fighter", "wizard", "master"]:
		await _open(who)
		_presses(who)
		if who == "wizard":
			_places()
		elif who == "fighter":
			_walk()
		await _close()
	Settings.reset_keys()
	Settings.pages.clear()


func _table() -> void:
	var asked := Controls.DEEDS.keys() + Controls.STEERING
	asked.sort()
	var bound := Settings.ACTIONS.keys()
	bound.sort()
	t.check(asked == bound, "every key of the settings does something, and everything a key does can be bound: %s and %s" % [bound, asked])
	var fixed := Controls.FIXED.keys()
	t.check(fixed.size() == Settings.FIXED.size() and fixed.all(func(code: int) -> bool: return code in Settings.FIXED), "the keys nobody can change are the same in both files")
	var takes := {}
	for method: Dictionary in Controls.new().get_method_list():
		takes[method["name"]] = method["args"].size()
	for code: int in Controls.FIXED:
		t.check(takes.get(Controls.FIXED[code], -1) == 0, "%s does something" % OS.get_keycode_string(code))
	var numbers := {}
	for action: String in Controls.DEEDS:
		var deed: Dictionary = Controls.DEEDS[action]
		var n := int(deed.has("n"))
		t.check(takes.get(deed["down"], -1) == n + int(deed.has("shift")) and (not deed.has("up") or takes.get(deed["up"], -1) == n), "%s: its functions are there and take what the table gives" % action)
		t.check(deed["when"] in ["any", "free", "play", "hero", "fight", "master"], "%s: when it may" % action)
		t.check(n == 0 or not numbers.has(deed["n"]), "%s: a number of its own" % action)
		numbers[deed.get("n", action)] = true
		t.check(PRESSES.any(func(row: Array) -> bool: return row[1] == action), "%s: is pressed below" % action)
	t.groups_done += 1


func _open(who: String) -> void:
	_world = SubViewport.new()
	_world.own_world_3d = true
	_world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(_world)
	_sim = Match.new()
	_world.add_child(_sim)
	_sim.process_mode = Node.PROCESS_MODE_DISABLED
	_sim.add_hero(1, "wizard" if who == "wizard" else "fighter")
	_sim.game_master("start", {"scene": "mission" if who == "master" else "yard"})
	_sim.game_master("countdown", {}) # everybody of the scene is there
	_sim.brains.clear()
	_sim.minds.clear()
	var hero: Node = _sim.actors[1]
	hero.kin = "orc"
	hero.position = Vector3(0, 0, 6)
	hero.yaw = 0.0
	_sim.actors[GUARD].position = Vector3(0, 0, 4.6)
	_sim.Gear.add(_sim, "potion_heroism", 1, Vector3.ZERO, 1)
	if who == "wizard":
		hero.studied.assign(BOOK)
		hero.conc = {"kind": "haste", "target": 1, "until": _sim.tick + 900}
	if who == "master":
		_sim.gm_body = KEEPER
	_main = Main.new()
	_client = Quiet.new()
	_client.seat = 0 if who == "master" else 1
	_client.hero_class = who
	t.root.add_child(_client)
	_view = View.new()
	t.root.add_child(_view)
	_view.setup(_main, _client, {})
	_view.set_process(false)
	_view.set_physics_process(false)
	_client.welcomed.emit(_client.seat)
	_show()
	await t.physics_frame
	await t.physics_frame
	_frame()


func _close() -> void:
	_view.queue_free()
	_client.queue_free()
	_world.queue_free()
	_main.free()
	await t.process_frame


func _show() -> void:
	_client.snap = _sim.snapshot(_client.seat == 0, _client.seat).duplicate(true)
	_client.snap["roster"] = [{"seat": _client.seat, "name": "Ада", "cls": "fighter", "ready": false, "connected": true, "ping": 0, "expired": false, "left": 0}]
	_client.snap["you"] = {"seq": 0}
	_client.snapshot_received.emit(_client.snap)


func _frame() -> void:
	_view._process(PLACED)


func _key(code: int, down: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = down
	event.shift_pressed = shift
	_view._unhandled_input(event)


## A tap of the key, and what has left for the server by the end of it.
func _tap(code: int, shift := false) -> Array:
	_client.said = []
	_key(code, true, shift)
	_frame()
	_key(code, false, shift)
	_frame()
	return _client.said


func _screen() -> Dictionary:
	return {"bag": _view._gear.panel.visible, "book": _view._tome.panel.visible, "eyes": _view._first, "shoulder": _view._shoulder, "sheet": _view._hud._sheet.visible,
		"ask": _view._hud.asking(), "outfit": _view._hud.dressing(), "note": _view._spoken.note, "director": _view._hud._director.visible, "tools": _view._hud._tools.visible}


## Everything a press may have opened is shut again.
func _tidy() -> void:
	_view._hud.close_ask()
	if _view._hud.dressing():
		_view._hud.close_wardrobe()
	if _view._hud._sheet.visible:
		_view._hud._sheet.visible = false
	_view._gear.close()
	_view._tome.close()
	_view._spoken.cancel()
	_view._spoken.note = ""
	_view._spoken._told = false
	_view._hud._director.visible = false
	_view._hud._tools.visible = false


## The usual key does it, another key does it after the player has moved it there, and the old
## one no longer does. Under the menu and before the start it is as the lists above say.
func _presses(who: String) -> void:
	for row: Array in PRESSES.filter(func(one: Array) -> bool: return one[0] == who):
		var action: String = row[1]
		_sim.phase = "lobby" if action == "outfit" else "running"
		_show()
		for own: bool in [false, true]:
			if own:
				Settings.bind(action, KEY_F9)
				var old := _screen()
				t.check(_tap(Settings.ACTIONS[action][1], row[2]).is_empty() and _screen() == old, "%s, %s: the old key is free" % [who, action])
			var before := _screen()
			var said := _tap(Settings.key(action), row[2])
			var after := _screen()
			var changed := after.keys().filter(func(what: String) -> bool: return after[what] != before[what])
			if row[3] is String:
				t.check(said.is_empty() and changed == [row[3]], "%s, %s, own key %s: %s changes, not %s, nothing is sent: %s" % [who, action, own, row[3], changed, said])
			else:
				t.check(said.size() == 1 and said[0][0] == row[3][0] and said[0][1].merged(row[3][1], true) == said[0][1] and changed.is_empty(), "%s, %s, own key %s: %s, sent %s, changed %s %s" % [who, action, own, row[3], said, changed, _view._hud._toast_text])
			_tidy()
		for shut: String in ["menu", "lobby"]:
			_view._hud.set_menu(shut == "menu")
			if shut == "lobby":
				_sim.phase = "lobby"
				_show()
			var before := _screen()
			var works := not _tap(Settings.key(action), row[2]).is_empty() or _screen() != before
			var not_now: Array = UNDER_MENU_NOT if shut == "menu" else IN_LOBBY_NOT
			t.check(works == (action not in not_now and "%s %s" % [who, action] not in not_now), "%s, %s: %s in the %s" % [who, action, "works" if works else "nothing", shut])
			_tidy()
		Settings.reset_keys()
	_sim.phase = "running"
	_show()
	t.groups_done += 1


## Down shows the place, up acts, and neither the key of another ability nor a blink does.
func _places() -> void:
	var controls: Controls = _view._controls
	_client.said = []
	_key(KEY_1, true)
	_view._process(1.0)
	_key(KEY_2, false)
	_view._process(1.0)
	t.check(controls.held == 1 and not _view._shown.is_empty() and _client.said.is_empty(), "the place is shown as long as the key is down")
	_key(KEY_1, false)
	_frame()
	t.check(controls.held == 0 and _client.said.size() == 1, "and it acts when the key is let go: %s" % [_client.said])
	_client.said = []
	_key(KEY_1, true)
	_key(KEY_1, false)
	_view._process(0.05)
	t.check(controls.held == 1 and _client.said.is_empty(), "a tap waits until the place was seen")
	_view._process(Controls.SHOWN_FIRST)
	t.check(controls.held == 0 and _client.said.size() == 1, "and then acts")
	_client.said = []
	_key(KEY_1, true)
	_key(KEY_ESCAPE, true)
	_key(KEY_1, false)
	_frame()
	t.check(controls.held == 0 and _client.said.is_empty() and not _view._hud.menu_open(), "Esc takes it back")
	t.groups_done += 1


## The keys that are asked every frame, and where they lead when the look turns.
func _walk() -> void:
	var controls: Controls = _view._controls
	for row: Array in [["forward", Vector2(0, -1)], ["back", Vector2(0, 1)], ["left", Vector2(-1, 0)], ["right", Vector2(1, 0)], ["run", Vector2.ZERO]]:
		Settings.bind(row[0], KEY_F9)
		for turn: float in [0.0, PI / 2]:
			_view._yaw = turn
			_steer(true)
			t.check(controls.move_vector().is_equal_approx(row[1].rotated(-turn)) and controls.running() == (row[0] == "run"), "%s, turned by %.1f: %s" % [row[0], turn, controls.move_vector()])
			controls.precise = true
			t.check(not controls.running(), "nobody runs with the closer look")
			controls.precise = false
			_steer(false)
		t.check(controls.move_vector() == Vector2.ZERO and not controls.running(), "%s: let go" % row[0])
		Settings.reset_keys()
	t.groups_done += 1


func _steer(down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F9
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
