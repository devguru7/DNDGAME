extends RefCounted
## view/controls.gd: the keys as a table, and a real press of each of them in a window -> the
## command that leaves it, or what changes on the screen. No server here: the client only
## writes down what it is told to send.

const Grimoire := preload("res://core/grimoire.gd")
const C := preload("res://core/config.gd")
const Match := preload("res://sim/match.gd")
const View := preload("res://view/game_view.gd")
const Controls := preload("res://view/controls.gd")
const Settings := preload("res://view/settings.gd")
const Main := preload("res://main.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")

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
	["fighter", "withdraw", false, ["withdraw", {}]], ["fighter", "quick", false, ["skill", {"n": 2, "alt": false}]], ["wizard", "quick", false, ["skill", {"n": 2}]],
	["master", "release", false, ["release", {}]], ["master", "skill1", false, ["wave", {}]], ["master", "director", false, "director"], ["master", "tools", false, "tools"],
]
## What is held down in the new way of fighting: [the action, as above, the key it is on, how long it takes,
## what the short press of that key has sent by then, without waiting, what it sends when it is let go sooner].
const HOLDS := [["rule", ["react", {}], KEY_R, Hand.RULE_AFTER, [], []], ["swap", "shoulder", KEY_V, Hand.HOLD_AFTER, [], []], ["dash", ["dash", {}], KEY_SPACE, Hand.DASH_AFTER, ["dodge"], []], ["elude", ["elude", {}], KEY_X, Hand.HOLD_AFTER, [], ["withdraw"]], ["ring", "ring", KEY_TAB, Hand.HOLD_AFTER, [], []]]
## The same of the master with a foe in his hands.
const HIS_HOLDS := [["fall_back", ["withdraw", {}], KEY_X, Hand.HOLD_AFTER, [], ["release"]]]
## What waits until the menu is closed, and what waits for the start.
const UNDER_MENU_NOT := ["quick", "skill1", "skill2", "skill3", "skill4", "book1", "book2", "book3", "book4", "gift", "item", "potion", "grip", "dodge", "use", "force", "mercy", "react", "reserve", "drop", "withdraw",
	"propose", "chat", "magic", "bag", "book", "outfit"]
const IN_LOBBY_NOT := ["book1", "book2", "book3", "book4", "gift", "item", "propose", "bag", "withdraw", "wizard skill1", "wizard quick"] # a place is shown only in a fight


class Quiet extends "res://net/client.gd":
	var said: Array = []

	func _process(_delta: float) -> void:
		pass

	func leave() -> void:
		pass

	func send_command(kind: String, data: Dictionary = {}) -> void:
		if kind != "focus": # follows the state by itself, no key sends it
			said.append([kind, data])


## A recogniser that takes every request; the test says what it has heard.
class Mute extends Node:
	var state := "ready"
	var auto := false
	var reserved := true

	func listen(_between: Array) -> int:
		return 1

	func finish() -> void:
		pass

	func drop() -> void:
		pass


var t: SceneTree
var _sim: Match
var _client: Quiet
var _view: View
var _main: Node
var _world: SubViewport


func run(tree: SceneTree) -> void:
	t = tree
	var usual := Settings.path
	Settings.path = "user://keys-test-%d.cfg" % OS.get_process_id()
	Settings.reset_keys()
	Settings.pages["wizard"] = {"keys": BOOK, "picks": {}}
	_table()
	_letters()
	_layouts()
	for who: String in ["fighter", "wizard", "master"]:
		await _open(who)
		_presses(who)
		_sim.combat = Combat.NEW
		_presses(who)
		if who == "fighter":
			_holds()
			_roll()
		_sim.combat = Combat.OLD
		_show()
		if who == "fighter":
			_at_once()
		if who == "wizard":
			_places()
			_consent()
			_taken_off()
		elif who == "fighter":
			_walk()
		elif who == "master":
			_his_own()
		await _close()
	Settings.reset_keys()
	Settings.pages.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = usual


func _table() -> void:
	var asked := Controls.DEEDS.keys() + Controls.STEERING
	asked.sort()
	var bound := Settings.ACTIONS.keys() + Settings.HOLDS.keys()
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
		t.check(not deed.has("first") or takes.get(deed["first"], -1) == 0, "%s: what is asked first is there" % action)
		t.check(PRESSES.any(func(row: Array) -> bool: return row[1] == action) or (HOLDS + HIS_HOLDS).any(func(row: Array) -> bool: return row[0] == action), "%s: is pressed below" % action)
	for action: String in Settings.ACTIONS:
		t.check((action in Settings.WHOLE) == (action in Controls.STEERING or Controls.DEEDS[action].has("up")), "%s: whether its key is needed whole" % action)
	for action: String in Settings.HOLDS:
		t.check(Settings.ACTIONS.has(Settings.HOLDS[action][1]) and not Settings.HOLDS[action][1] in Settings.WHOLE and not Controls.DEEDS[action].has("up"), "%s: may be held on that key" % action)
	t.groups_done += 1


## No line names a key by its letter: the player may have moved it. The server writes the action in braces.
func _letters() -> void:
	var letter := RegEx.create_from_string("\\(([A-HJ-Z]|Tab)\\)|Shift\\+[0-9A-Z]|[Пп]робел(ом)?[^\"]")
	var braces := RegEx.create_from_string("\\{([a-z]+[0-9]?)\\}")
	var quoted := RegEx.create_from_string("\"[^\"]*\"")
	var named := 0
	var wrong: Array[String] = []
	for sub: String in ["core/", "sim/", "view/"]:
		for file in DirAccess.get_files_at("res://" + sub):
			if not file.ends_with(".gd"):
				continue
			for line: String in FileAccess.get_file_as_string("res://" + sub + file).split("\n"):
				if line.strip_edges().begins_with("#"):
					continue
				for found: RegExMatch in quoted.search_all(line):
					var text := found.get_string()
					if letter.search(text) != null and text != "\"Держать под рукой (Q)\"": # the bag's own key
						wrong.append("%s%s: %s" % [sub, file, text])
					var said := braces.search(text)
					if said != null and sub != "view/":
						named += 1
						if not Settings.ACTIONS.has(said.get_string(1)):
							wrong.append("%s%s, no such action: %s" % [sub, file, text])
	t.check(wrong.is_empty() and named >= 5, "no key is named by its letter, the server names %d actions: %s" % [named, wrong])
	Settings.bind("use", KEY_F9)
	t.check(Settings.spelled("режьте ({use}), Shift+{skill4}, {what}, 100%") == "режьте (F9), Shift+4, {what}, 100%", "its own key is put in: %s" % Settings.spelled("режьте ({use}), Shift+{skill4}, {what}, 100%"))
	Settings.reset_keys()
	t.groups_done += 1


## In both ways of fighting, for a player and for the master: no key with two things on one gesture, nothing without a key, and
## what is held down is not on a key that is needed whole. In the old way the master's keys are apart from all the others too: that
## one key does two things is only in the new one. "" when it is so.
func _clash() -> String:
	for case: Array in [[false, false], [true, false], [true, true]]:
		var new_way: bool = case[0]
		var master: bool = case[1]
		var others: Array = [] if not new_way else Settings.HEROS if master else Settings.MASTERS # of somebody else
		var taken := {}
		for action: String in Settings.ACTIONS:
			if action in (Settings.OLD_ONLY if new_way else Settings.NEW_ONLY) or action in others:
				continue
			var code := Settings.key(action)
			if code == 0 or code in Settings.FIXED or taken.has(code) or Settings.action_of(code, new_way, master) != action:
				return "%s: %s is on %s, new %s, master %s" % [action, taken.get(code, ""), Settings.key_name(action), new_way, master]
			taken[code] = action
		if new_way:
			var under := {}
			for action: String in Settings.HOLDS:
				if action in others:
					continue
				var code := Settings.key(action)
				if code == 0 or code in Settings.FIXED or under.has(code) or taken.get(code, "") in Settings.WHOLE or Settings.hold_of(code, master) != action:
					return "%s held on %s, with %s and %s, master %s" % [action, Settings.key_name(action), under.get(code, ""), taken.get(code, ""), master]
				under[code] = action
	return ""


func _keys() -> Dictionary:
	var out := {}
	for action: String in Settings.ACTIONS.keys() + Settings.HOLDS.keys():
		out[action] = Settings.key(action)
	return out


## However the player moves the keys about, and after a restart too.
func _layouts() -> void:
	t.check(_clash() == "", "the usual keys: " + _clash())
	Settings.bind("eyes", KEY_1)
	t.check(Settings.key("swap") == KEY_1 and Settings.key("skill1") == KEY_V and _clash() == "", "what is held goes with its key when a key that is needed whole comes: %s" % _clash())
	var before := _keys()
	t.check(not Settings.bind("swap", KEY_W) and not Settings.bind("swap", KEY_ESCAPE) and _keys() == before, "nothing is held on the key of walking")
	t.check(Settings.bind("swap", KEY_R) and Settings.key("rule") == KEY_1 and Settings.key("react") == KEY_R and _clash() == "", "two that are held change places: %s" % _clash())
	t.check(Settings.bind("swap", KEY_F9) and Settings.hold_of(KEY_R) == "" and _clash() == "", "or one lies on a free key: %s" % _clash())
	Settings.bind("use", KEY_F9)
	t.check(Settings.key("swap") == KEY_E and Settings.action_of(KEY_Q) == "shoulder" and Settings.action_of(KEY_Q, true) == "quick", "and gives it up like any other; Q is two things in the two ways")
	Settings.reset_keys()
	# One key for two ways of fighting, never both at once: each moves without the other, and what is held is not in the old way.
	for case: Array in [[["quick", KEY_F9], KEY_F9, KEY_Q, KEY_V, KEY_V], [["shoulder", KEY_F9], KEY_Q, KEY_F9, KEY_V, KEY_V], [["shoulder", KEY_X], KEY_X, KEY_X, KEY_V, KEY_V], [["quick", KEY_V], KEY_V, KEY_V, KEY_Q, KEY_Q],
			[["quick", KEY_F9, "swap", KEY_Q], KEY_F9, KEY_Q, KEY_V, KEY_Q], [["quick", KEY_F9, "swap", KEY_Q, "shoulder", KEY_F10], KEY_F9, KEY_F10, KEY_V, KEY_Q], [["quick", KEY_F9, "swap", KEY_Q, "quick", KEY_Q], KEY_Q, KEY_F9, KEY_V, KEY_F9]]:
		for i in range(0, case[0].size(), 2):
			Settings.bind(case[0][i], case[0][i + 1])
		Settings.store()
		Settings.restore()
		var now := ["quick", "shoulder", "eyes", "swap"].map(Settings.key)
		t.check(_clash() == "" and now == case.slice(1), "%s: %s, not %s; %s" % [case[0], now.map(OS.get_keycode_string), case.slice(1).map(OS.get_keycode_string), _clash()])
		Settings.reset_keys()
	t.check(not Settings.bind("swap", KEY_Q) and _clash() == "", "nothing is held on the key of the bonus action: its place is shown while it is down")
	# A file of a build without that key: it takes Q beside the shoulder, or a free one when the player keeps something else there.
	for busy: String in ["", "potion"]:
		Settings.reset_keys()
		if busy != "":
			Settings.bind(busy, KEY_Q)
		Settings.store()
		var old := ConfigFile.new()
		old.load(Settings.path)
		old.erase_section_key("keys", "quick")
		old.save(Settings.path)
		Settings.restore()
		t.check(_clash() == "" and (Settings.key("quick") == KEY_Q) == (busy == "") and (busy == "" or Settings.key(busy) == KEY_Q), "an older file, %s on Q: %s; %s" % [busy, Settings.key_name("quick"), _clash()])
	Settings.reset_keys()
	# One key for a hero and for the master, who are never one person; each moves without the other.
	for case: Array in [["withdraw", KEY_F9, KEY_F9, KEY_F9, KEY_X], ["release", KEY_F9, KEY_X, KEY_X, KEY_F9], ["withdraw", KEY_M, KEY_M, KEY_M, KEY_X], ["elude", KEY_M, KEY_X, KEY_M, KEY_X], ["elude", KEY_F9, KEY_X, KEY_F9, KEY_X]]:
		Settings.bind(case[0], case[1])
		t.check([Settings.key("withdraw"), Settings.key("elude"), Settings.key("release")] == case.slice(2) and Settings.key("director") == KEY_M and _clash() == "", "%s to %s: %s, %s, %s; %s" % [case[0], OS.get_keycode_string(case[1]), Settings.key_name("withdraw"), Settings.key_name("elude"), Settings.key_name("release"), _clash()])
		Settings.reset_keys()
	t.check(Settings.action_of(KEY_X) == "release" and Settings.action_of(KEY_X, true) == "withdraw" and Settings.action_of(KEY_X, true, true) == "release" and Settings.hold_of(KEY_X) == "elude" and Settings.hold_of(KEY_X, true) == "fall_back", "X: the way out for a hero, the reins for the master, who holds it for the way out of a foe")
	Settings.bind("potion", KEY_X)
	t.check(Settings.key("potion") == KEY_X and Settings.key("withdraw") == KEY_5 and Settings.key("release") == KEY_5 and _clash() == "", "a third thing takes the key of both: %s" % _clash())
	Settings.reset_keys()

	var dice := RandomNumberGenerator.new()
	dice.seed = 25
	var actions := _keys().keys()
	var codes := range(KEY_0, KEY_9 + 1) + range(KEY_A, KEY_Z + 1) + [KEY_F6, KEY_F9, KEY_SPACE, KEY_SHIFT, KEY_CTRL, KEY_TAB, KEY_ENTER]
	var wrong := ""
	for i in 400:
		var action: String = actions[dice.randi() % actions.size()]
		var code: int = codes[dice.randi() % codes.size()]
		if Settings.bind(action, code) and Settings.key(action) != code:
			wrong = "%s is not on %s" % [action, OS.get_keycode_string(code)]
		if wrong == "":
			wrong = _clash()
		if wrong == "" and i % 20 == 0:
			var made := _keys()
			Settings.store()
			Settings.restore()
			if _keys() != made:
				wrong = "after a restart %s, not %s" % [_keys(), made]
		if wrong != "":
			wrong = "%d, %s to %s: %s" % [i, action, OS.get_keycode_string(code), wrong]
			break
	t.check(wrong == "", "four hundred changes at random: " + wrong)

	# A file of an older build knows nothing of the held ones; a damaged one says nonsense.
	for case: Array in [[{}, KEY_K, KEY_R], [{"swap": KEY_W}, KEY_K, KEY_R], [{"swap": KEY_R}, KEY_K, KEY_R], [{"swap": KEY_Q}, KEY_K, KEY_R], [{"swap": "V", "rule": KEY_ESCAPE}, KEY_K, KEY_R], [{"swap": KEY_F9}, KEY_F9, KEY_R]]:
		Settings.reset_keys()
		Settings.bind("eyes", KEY_K)
		Settings.store()
		var file := ConfigFile.new()
		file.load(Settings.path)
		if file.has_section("holds"):
			file.erase_section("holds")
		for action: String in case[0]:
			file.set_value("holds", action, case[0][action])
		file.save(Settings.path)
		Settings.restore()
		t.check(Settings.key("eyes") == KEY_K and Settings.key("swap") == case[1] and Settings.key("rule") == case[2] and _clash() == "", "held in the file %s: %s and %s, %s" % [case[0], Settings.key_name("swap"), Settings.key_name("rule"), _clash()])
	Settings.reset_keys()
	Settings.store()
	t.groups_done += 1


func _open(who: String) -> void:
	_world = SubViewport.new()
	_world.own_world_3d = true
	_world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(_world)
	_sim = Match.new()
	_world.add_child(_sim)
	_sim.process_mode = Node.PROCESS_MODE_DISABLED
	_sim.add_hero(1, "fighter" if who == "master" else who)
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


## The key held down for so long, and what has left by the end of it.
func _hold(code: int, seconds: float) -> Array:
	_client.said = []
	_key(code, true)
	_view._process(seconds)
	_key(code, false)
	_view._process(0.01)
	return _client.said


## A tap of the key, and what has left for the server by the end of it.
func _tap(code: int, shift := false) -> Array:
	_client.said = []
	_key(code, true, shift)
	_frame()
	_key(code, false, shift)
	_frame()
	return _client.said


func _screen() -> Dictionary:
	return {"ring": not _view.ring.rows.is_empty(), "bag": _view._gear.panel.visible, "book": _view._tome.panel.visible, "eyes": _view._first, "shoulder": _view._shoulder, "sheet": _view._hud._sheet.visible,
		"ask": _view._hud.asking(), "outfit": _view._hud.dressing(), "note": _view._spoken.note, "director": _view._hud._director.visible, "tools": _view._hud._tools.visible}


## Everything a press may have opened is shut again.
func _tidy() -> void:
	_view._hud.close_ask()
	if _view._hud.dressing():
		_view._hud.close_wardrobe()
	_view.ring.close()
	_view.ring.rows = []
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
	var new_way: bool = _sim.combat == Combat.NEW
	for row: Array in PRESSES.filter(func(one: Array) -> bool: return one[0] == who):
		var action: String = row[1]
		if new_way and action in ["react", "shoulder"]: # see _holds
			continue
		if not new_way and action in Settings.NEW_ONLY:
			t.check(_tap(Settings.key(action)).is_empty() and _hold(Settings.key(action), 1.0).is_empty(), "%s: nothing in the old way" % action)
			continue
		_sim.phase = "lobby" if action == "outfit" else "running"
		_show()
		for own: bool in [false, true]:
			if own:
				Settings.bind(action, KEY_F9)
				var old := _screen()
				t.check(_tap(Settings.ACTIONS[action][1], row[2]).is_empty() and _screen() == old, "%s, %s: the old key is free" % [who, action])
			if new_way and row[3] is Array and Grimoire.ALL.get(row[3][1].get("id", ""), {}).get("keep", false): # he holds another one
				t.check(_tap(Settings.key(action), row[2]).is_empty() and "оборвётся" in _view._hud._toast_text, "%s, %s: asked first" % [who, action])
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


## Rows of HOLDS: on the usual key and on the player's own, let go too early and not.
func _held(rows: Array) -> void:
	for row: Array in rows:
		for own: bool in [false, true]:
			if own:
				Settings.bind(row[0], KEY_F9)
				var old := _screen()
				t.check(_names(_hold(row[2], 1.0)) == row[4] + row[5] and (_screen() == old) == (row[0] not in ["swap", "ring"]) and _view._shoulder == old["shoulder"], "%s: nothing is held on the old key, it acts at once: %s" % [row[0], _screen()])
				_tidy()
			var code := Settings.key(row[0])
			for enough: bool in [false, true]:
				var before := _screen()
				var said := _hold(code, row[3] + (0.02 if enough else -0.02))
				var after := _screen()
				var changed := after.keys().filter(func(what: String) -> bool: return after[what] != before[what])
				var what := "%s, own key %s, %s: sent %s, changed %s" % [row[0], own, "held" if enough else "let go early", said, changed]
				var at_once: Array = [] if own else row[4]
				if not enough: # its short neighbour, if there is one
					t.check(_names(said) == at_once + ([] if own else row[5]) and changed == ({"swap": ["eyes"], "ring": ["sheet"]}.get(row[0], []) if not own else []), what)
				elif row[1] is String:
					t.check(said.is_empty() and changed == [row[1]], what)
				else:
					t.check(_names(said) == at_once + [row[1][0]] and changed.is_empty(), what)
				_tidy()
		Settings.reset_keys()


## In the new way a key does one thing let go at once and another held down, on the usual key and on the player's own.
func _holds() -> void:
	_sim.phase = "running"
	_show()
	var side := _view._shoulder
	t.check(_names(_tap(KEY_Q)) == ["skill"] and _names(_hold(KEY_Q, 1.0)) == ["skill"] and _view._shoulder == side, "the other shoulder is not on Q, nothing is held there")
	_held(HOLDS)
	# How it goes on, and what stops it.
	var eyes := _view._first
	side = _view._shoulder
	_client.said = []
	_key(KEY_V, true)
	_key(KEY_R, true)
	for seconds: float in [Hand.HOLD_AFTER, Hand.HOLD_AFTER, Hand.HOLD_AFTER, Hand.HOLD_AFTER]:
		_view._process(seconds + 0.01)
	_key(KEY_V, false)
	_key(KEY_R, false)
	t.check(_view._shoulder == -side and _view._first == eyes and _client.said.size() == 2, "two keys at once: the shoulder once, the settings on and on: %s" % [_client.said])
	for stop: String in ["ask", "focus"]:
		_client.said = []
		_view._hud._toast_text = ""
		_key(KEY_V, true)
		_key(KEY_R, true)
		if stop == "ask":
			_view._hud.open_ask("?", "?")
		else:
			_view._notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
		_view._process(1.0)
		_view._hud.close_ask()
		_key(KEY_V, false)
		_key(KEY_R, false)
		t.check(_view._shoulder == -side and _view._first == eyes and _client.said.is_empty() and _view._hud._toast_text == "", "%s lets go of the keys: %s" % [stop, _client.said])
	_view._shoulder = side
	# Alone on its key the short press answers as it goes down; what the server says of a key names the player's own.
	Settings.bind("rule", KEY_F9)
	_key(KEY_R, true)
	t.check(_view._hud._toast_text.contains("Держите F9"), "said at once, with the key it is on: " + _view._hud._toast_text)
	_key(KEY_R, false)
	Settings.reset_keys()
	Settings.bind("use", KEY_F9)
	_client.command_answered.emit(false, "подойдите и режьте ({use})")
	t.check(_view._hud._toast_text == "подойдите и режьте (F9)", "a refusal: " + _view._hud._toast_text)
	Settings.reset_keys()
	t.groups_done += 1


func _names(said: Array) -> Array:
	return said.map(func(one: Array) -> String: return one[0])


## A roll does not wait for the key to be let go, and only one held longer than the roll goes on asks for a dash.
func _roll() -> void:
	_sim.phase = "running"
	var hero: Node = _sim.actors[1]
	_show()
	_client.said = []
	_key(KEY_SPACE, true)
	t.check(_names(_client.said) == ["dodge"] and _client.said[0][1].keys() == ["dir", "moment"], "it leaves as the key goes down, with its moment: %s" % [_client.said])
	for i in 5:
		_view._process(Hand.DASH_AFTER - 0.01 if i == 0 else 0.5)
		t.check(_names(_client.said) == (["dodge"] if i == 0 else ["dodge", "dash"]), "held on and on, one dash: %s" % [_client.said])
	_key(KEY_SPACE, false)
	t.check(_client.said.size() == 2, "and nothing when it is let go")
	for stop: String in ["ask", "focus", "menu"]:
		_client.said = []
		_key(KEY_SPACE, true)
		match stop:
			"ask":
				_view._hud.open_ask("?", "?")
			"focus":
				_view._notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"menu":
				_view._hud.set_menu(true)
		_view._process(1.0)
		_view._hud.close_ask()
		_view._hud.set_menu(false)
		_key(KEY_SPACE, false)
		t.check(_names(_client.said) == ["dodge"], "%s: no dash comes of it: %s" % [stop, _client.said])
	hero.prone = true
	_show()
	t.check(_names(_hold(KEY_SPACE, 1.0)) == ["stand"], "lying it is the key to get up, and no more")
	hero.prone = false
	_view._predictor.clear() # nobody here answers what it has begun
	# The line of the keys says how many there is breath for, or how long to wait, and where the dash is.
	for case: Array in [[0, "×2"], [C.ROUND / 2, "×1"], [C.ROUND / 2 + 1, "(0.1 с)"], [C.ROUND, "(%.1f с)" % (C.ROUND_SECONDS / 2.0)]]:
		hero.fresh_at = _sim.tick + case[0]
		_show()
		var line: String = _view._roll_line()
		t.check(line == "Пробел Перекат %s, держать — рывок" % case[1], "%d ticks short of the whole: %s" % [case[0], line])
	hero.fresh_at = 0
	_show()
	Settings.bind("dash", KEY_F9)
	t.check(_view._roll_line() == "Пробел Перекат ×2    F9 — рывок", "on a key of its own")
	Settings.reset_keys()
	_show()
	# Whoever plays a foe steps aside as in the old way, and there is no dash.
	_view.master = true
	_view._body_id = GUARD
	var sent := _hold(KEY_SPACE, 1.0)
	t.check(_names(sent) == ["dodge"] and sent[0][1].keys() == ["dir"], "a foe in the master's hands: %s" % [sent])
	_view.master = false
	_view._body_id = 0
	t.groups_done += 1


## The key of the master is a hero's too. Let go at once it gives the foe back, held down the foe backs away; what a hero holds on it is not
## asked here, wherever it lies. The key of a panel does not wait for a second gesture nobody has here.
func _his_own() -> void:
	_sim.combat = Combat.NEW
	_show()
	for own: bool in [false, true]:
		if own:
			Settings.bind("elude", KEY_M)
		_client.said = []
		_key(KEY_X, true)
		t.check(_client.said.is_empty(), "not yet known which: %s" % [_client.said])
		_key(KEY_X, false)
		t.check(_names(_client.said) == ["release"], "the reins, as the key is let go: %s" % [_client.said])
		_view._process(1.0)
		t.check(_client.said.size() == 1, "and nothing more: %s" % [_client.said])
		_key(KEY_M, true)
		t.check(_view._hud._director.visible, "the panel too")
		_key(KEY_M, false)
		_tidy()
		t.check(_tap(KEY_Q).is_empty(), "a foe has no bonus action of a class")
	Settings.reset_keys()
	_held(HIS_HOLDS)
	_show()
	_frame()
	t.check("держать X отход" in _view._hud._abilities.text and "прыжок" not in _view._hud._abilities.text and "2 гарпун" in _view._hud._abilities.text, "the line of the keys: %s" % _view._hud._abilities.text)
	t.check(_tap(KEY_1) == [["wave", {}]] and _tap(KEY_2) == [["harpoon", {}]], "the keeper throws: %s" % [_client.said])
	# A guard leaps with the key that is the wave of the keeper, and in the old way with nothing.
	_sim.gm_body = GUARD
	_show()
	_frame()
	t.check(_tap(KEY_1) == [["leap", {}]] and "1 прыжок" in _view._hud._abilities.text, "the guard leaps: %s, %s" % [_client.said, _view._hud._abilities.text])
	_sim.combat = Combat.OLD
	_show()
	_frame()
	t.check(_tap(KEY_1).is_empty() and "прыжок" not in _view._hud._abilities.text, "not in the old way")
	_sim.gm_body = KEEPER
	_show()
	_frame()
	t.check(_tap(KEY_2).is_empty() and "гарпун" not in _view._hud._abilities.text and "волна" in _view._hud._abilities.text, "nor the keeper its harpoon")
	_sim.combat = Combat.NEW
	_sim.gm_body = KEEPER
	_show()
	_frame()
	# The two of one key change places with a third thing held together.
	t.check(Settings.bind("elude", KEY_V) and [Settings.key("elude"), Settings.key("fall_back"), Settings.key("swap")] == [KEY_V, KEY_V, KEY_X] and _clash() == "", "to the key of the shoulder: %s" % _clash())
	Settings.reset_keys()
	t.check(Settings.bind("fall_back", KEY_F9) and Settings.key("elude") == KEY_X and Settings.hold_of(KEY_X, true) == "" and _clash() == "", "alone: %s" % _clash())
	Settings.store()
	Settings.restore()
	t.check(Settings.key("fall_back") == KEY_F9 and Settings.key("elude") == KEY_X and _clash() == "", "and after a restart: %s" % _clash())
	Settings.reset_keys()
	_sim.combat = Combat.OLD
	_show()
	t.groups_done += 1


## In the old way a key acts as it goes down, however long it is held.
func _at_once() -> void:
	_sim.phase = "running"
	_show()
	var eyes := _view._first
	var side := _view._shoulder
	_client.said = []
	_key(KEY_V, true)
	_key(KEY_R, true)
	t.check(_view._first != eyes and _client.said.size() == 1 and _client.said[0][0] == "react", "at once: %s" % [_client.said])
	_view._process(2.0)
	_key(KEY_V, false)
	_key(KEY_R, false)
	t.check(_view._first != eyes and _view._shoulder == side and _client.said.size() == 1, "and nothing more: %s" % [_client.said])
	_view._first = eyes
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


## A snapshot that comes between two frames takes the hero away, stops the time or begins another scene; the button, the magic
## key and a digit then answer a question that is no more, and nothing may leave the window. In time they do answer it.
func _consent() -> void:
	var spoken: Node = _view._spoken
	var mute := Mute.new()
	spoken.voice = mute
	_sim.add_hero(2, "fighter", "Ася")
	_sim.actors[2].position = _view._aim["aim"] # in the fire, so it asks for a second word
	var changes := {"nothing": func() -> void: pass, "scene": func() -> void: _client.snap["epoch"] += 1, "pause": func() -> void: _client.snap["paused"] = true,
		"hero": func() -> void: _client.snap["actors"] = _client.snap["actors"].filter(func(body: Dictionary) -> bool: return body["id"] != 1),
		"class": func() -> void: _client.snap["actors"].filter(func(body: Dictionary) -> bool: return body["id"] == 1)[0]["kind"] = "druid"}
	for mode: String in [Combat.OLD, Combat.NEW]:
		_sim.combat = mode
		for change: String in changes:
			for answer: String in ["button", "magic key", "digit"]:
				_show()
				_client.said = []
				spoken.press()
				spoken.release()
				spoken._on_decided(1, {"verdict": "choose", "ids": ["fire_bolt", "fireball"], "text": "огненный"} if answer == "digit" else {"verdict": "cast", "id": "fireball"})
				var asked: String = spoken.stage
				changes[change].call()
				_client.snapshot_received.emit(_client.snap)
				match answer:
					"button":
						_view._controls.strike()
					"magic key":
						spoken.press()
					"digit":
						spoken.pick(1)
				var right: Array = [] if change != "nothing" else ["attack"] if answer == "digit" else ["skill"]
				t.check(asked == ("choose" if answer == "digit" else "confirm") and _names(_client.said) == right and spoken.stage == "" and (spoken.note.contains("забыта") == (change != "nothing")),
					"%s fight, %s, then the %s: asked «%s», sent %s, «%s» %s" % [mode, change, answer, asked, _client.said, spoken.note, spoken.stage])
				_tidy()
	_sim.combat = Combat.OLD
	_show()
	spoken.voice = null
	mute.free()
	t.groups_done += 1


## The book stays open to the player while the game waits for an answer: the spell may be taken off its key meanwhile. What
## then lies on the first key is not what was asked about, and nobody casts it.
func _taken_off() -> void:
	var spoken: Node = _view._spoken
	var tome: Node = _view._tome
	var mute := Mute.new()
	spoken.voice = mute
	_sim.actors[1].studied.append("sleep") # a fifth one, to lay in its place
	for mode: String in [Combat.OLD, Combat.NEW]:
		_sim.combat = mode
		for change: String in ["nothing", "off the key", "to another key"]:
			for answer: String in ["button", "magic key", "digit", "a frame, button", "the word"]:
				_show()
				_client.said = []
				_sim.actors[2].position = _view._aim["aim"] # in the web
				_show()
				spoken.press()
				spoken.release()
				if answer != "the word":
					spoken._on_decided(1, {"verdict": "choose", "ids": ["fire_bolt", "web"], "text": "паутина"} if answer == "digit" else {"verdict": "cast", "id": "web"})
				var asked: String = spoken.stage
				tome._order("key", "sleep" if change == "off the key" else "web", {"nothing": "2", "off the key": "2", "to another key": "0"}[change])
				match answer:
					"button":
						_view._controls.strike()
					"magic key":
						spoken.press()
					"digit":
						spoken.pick(2)
						spoken.confirm()
					"a frame, button":
						_view._spoken._process(0.01)
						_view._controls.strike()
					"the word":
						spoken._on_decided(1, {"verdict": "cast", "id": "web"})
						spoken.confirm()
				var sent: Array = _client.said.filter(func(said: Array) -> bool: return said[0] == "spell").map(func(said: Array) -> String: return said[1]["id"])
				t.check(asked == ("choose" if answer == "digit" else "wait" if answer == "the word" else "confirm") and sent == ([] if change == "off the key" else ["web"]) and spoken.stage == "",
					"%s fight, %s, then %s: asked «%s», sent %s, «%s» %s" % [mode, change, answer, asked, _client.said, spoken.note, spoken.stage])
				t.check((change == "off the key") == spoken.note.contains("больше не лежит"), "%s, %s: and it is said: «%s»" % [change, answer, spoken.note])
				_tidy()
				Settings.pages["wizard"] = {"keys": BOOK.duplicate(), "picks": {}}
	_sim.combat = Combat.OLD
	_sim.actors[1].studied.assign(BOOK)
	_show()
	spoken.voice = null
	mute.free()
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
