extends RefCounted
## A real client window over real sockets: both cameras aim at the same thing at the
## same cost, and every stage D action reaches the screen without a script error.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Map := preload("res://core/map.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const View := preload("res://view/game_view.gd")
const Main := preload("res://main.gd")
const Forms := preload("res://core/forms.gd")
const Stocks := preload("res://core/stocks.gd")
const Ranger := preload("res://sim/ranger.gd")
const SpellPage := preload("res://view/spell_page.gd")
const Crowd := preload("res://tests/crowd.gd")
const Ports := preload("res://tests/ports.gd")

## The left button of each class.
const LEFT := {
	"fighter": ["longsword"], "wizard": ["fire_bolt"], "rogue": ["shortbow", "shortsword"], "priest": ["sacred_flame"], "barbarian": ["greataxe"], "bard": ["vicious_mockery"],
	"druid": ["starry_wisp"], "monk": ["fist"], "paladin": ["longsword"], "ranger": ["longbow", "scimitar"], "sorcerer": ["sorcerous_burst"], "warlock": ["eldritch_blast"],
}

var t: SceneTree
var _server: Server
var _client: Client
var _view: View
var _shots := 0 # how many snapshots the client has had
var _linked := false
var _main: Node
var _port := 0


## Half of the classes are here, the other half in test_view_more.gd, the beasts and
## the lists of the casters in test_view_beast.gd and test_view_lists.gd: they run side by side.
func run(tree: SceneTree) -> void:
	t = tree
	_names()
	await _classes(C.HEROES.keys().slice(0, 6))


## The frames, and what the server has done by then on the screen: on a busy computer ten
## frames may pass in one gulp with no snapshot between them.
func _frames(count: int) -> void:
	var shots := _shots
	for i in count:
		await t.physics_frame
		await t.process_frame
	if count < 4 or not _linked or _client.seat < 0:
		return
	for i in 90:
		if _shots >= shots + 2:
			return
		await t.physics_frame
		await t.process_frame


func _until(done: Callable, limit := 240) -> bool:
	for i in limit:
		if done.call():
			return true
		await _frames(1)
	return done.call()


func _join(cls: String, token: String, port: int, origin := "") -> void:
	_client = Client.new()
	t.root.add_child(_client)
	_view = View.new()
	t.root.add_child(_view)
	_view.setup(_main, _client, {})
	_client.snapshot_received.connect(func(_snap: Dictionary) -> void: _shots += 1)
	_linked = true
	_client.failed.connect(func(reason: String) -> void: t.check(false, "%s %s is let in: %s" % [cls, origin, reason]))
	_client.start("127.0.0.1", port, token, cls, cls + origin.left(3), null, "", "", origin)
	for i in 200:
		await _frames(1)
		if _client.seat >= 0 and not _client.snap.is_empty():
			break


func _leave() -> void:
	_linked = false
	_client.leave()
	await _frames(10)
	_view.queue_free()
	_client.queue_free()
	await _frames(2)


func _put(id: int, at: Vector3, towards: Vector3) -> void:
	var actor: Node = _server.sim.actors[id]
	actor.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	actor.face_towards(towards)


func _press(code: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.shift_pressed = shift
	event.physical_keycode = code
	event.pressed = true
	_view._unhandled_input(event)
	event = event.duplicate()
	event.pressed = false
	_view._unhandled_input(event)


## The names of all the events the window has something to show for, by its text.
static func _events_shown() -> Dictionary:
	var text := ""
	for place: Array in [["res://view/game_view.gd", "\nfunc _on_event("], ["res://view/sorcerer_view.gd", "\nfunc on_event("], ["res://view/warlock_view.gd", "\nfunc on_event("], ["res://view/kin_view.gd", "\nfunc on_event("], ["res://view/situations_view.gd", "\nfunc on_event("], ["res://view/gear_view.gd", "\nfunc on_event("], ["res://view/grimoire_view.gd", "\nfunc on_event("], ["res://view/pets_view.gd", "\nfunc on_event("]]:
		var part := FileAccess.get_file_as_string(place[0])
		part = part.substr(part.find(place[1]))
		text += part.left(part.find("\nfunc ", 10))
	var shown := {}
	for found: RegExMatch in RegEx.create_from_string("(?m)^\\t\\t(\"\\w+\"(?:, \"\\w+\")*):").search_all(text):
		for word: String in found.get_string(1).split(", "):
			shown[word.trim_prefix("\"").trim_suffix("\"")] = true
	return shown


## Whatever the server reports reaches the player, and one name never means two things.
func _names() -> void:
	const QUIET := ["settled"] # for the bots only
	const SHARED := ["misty", "exhale", "rebuke", "afflicted", "found", "stage", "wall", "check", "blast", "heal", "shot", "tripped", "pet", "pet_lost", "death", "down", "stabilised", "surrender", "clue", "deed", "whiff", "cargo_hit"] # one story told from two files
	var sent := {}
	var call_of := RegEx.create_from_string("(?:\\bemit\\(|\"event\": |\\bShots\\.of\\(\"\\w+\", |\\bShot\\.new\\()\"(\\w+)\"") # directly, through a shared throw or as a shot, sim/shots.gd
	for folder: String in ["res://sim", "res://net"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for found: RegExMatch in call_of.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
					sent.get_or_add(found.get_string(1), {})[file] = true
	var shown := _events_shown()
	var silent := sent.keys().filter(func(event: String) -> bool: return not shown.has(event) and event not in QUIET)
	var doubled := sent.keys().filter(func(event: String) -> bool: return sent[event].size() > 1 and event not in SHARED)
	var invented := shown.keys().filter(func(event: String) -> bool: return not sent.has(event))
	t.check(sent.size() > 90 and silent.is_empty(), "every event of the server is shown: %s" % [silent])
	t.check(doubled.is_empty(), "one event name, one meaning: %s" % [doubled])
	t.check(invented.is_empty(), "the window waits for nothing that never comes: %s" % [invented])
	# Whatever takes time has words of its own: once a saddle was "a mirror is being turned".
	var works := {"mount": true, "dismount": true}
	var start := RegEx.create_from_string("(?m)(?:_channel\\(|channel_kind = )(.*)$")
	var word_of := RegEx.create_from_string("(?<!\\[)\"(\\w+):?\"|(?<!\\[)\"(\\w+):")
	for file: String in DirAccess.get_files_at("res://sim"):
		if file.ends_with(".gd"):
			for found: RegExMatch in start.search_all(FileAccess.get_file_as_string("res://sim".path_join(file))):
				for word: RegExMatch in word_of.search_all(found.get_string(1)):
					works[word.get_string(1) + word.get_string(2)] = true
	var known: Dictionary = (load("res://view/game_view.gd") as Script).get_script_constant_map()["WORKS"]
	t.check(works.size() >= 8 and works.keys().all(func(work: String) -> bool: return known.has(work)) and known.keys().all(func(work: String) -> bool: return works.has(work)), "every long action has words: %s" % [works.keys()])
	t.groups_done += 1


## Moves the mouse until the crosshair rests on the point, as a player would.
func _point_at(point: Vector3) -> void:
	for i in 4:
		var to := point - _view._camera.global_position
		_view._yaw = atan2(-to.x, -to.z)
		_view._pitch = asin(clampf(to.y / maxf(to.length(), 0.1), -1.0, 1.0))
		await _frames(3)


## However much is said at once, the crosshair stays free and no line lies on another, with
## the usual letters and with the largest.
func _clear_sight(cls: String) -> void:
	var hud: Node = _view._hud
	var window := t.root.size
	t.root.size = Vector2i(1366, 768) # without a screen it would be a square
	for scale: float in [1.0, 1.3]:
		t.root.content_scale_factor = scale
		await _frames(2)
		Crowd.fill(_view)
		for i in 3:
			await t.process_frame
		var room := Rect2(Vector2.ZERO, _view.get_viewport().get_visible_rect().size)
		t.check(room.size.distance_to(Vector2(1366, 768) / scale) < 2.0, "the smallest window: %s" % room.size)
		var said := Crowd.lines(hud)
		var sight: Rect2 = hud._crosshair.get_global_rect()
		t.check(hud._crosshair.visible and sight.grow(4.0).has_point(room.get_center()) and said.size() == 14, "%s x%.1f: the crosshair is in the middle and every line is there: %s" % [cls, scale, said.keys()])
		var over := said.keys().filter(func(name: String) -> bool: return (said[name] as Rect2).intersects(sight.grow(8.0)))
		t.check(over.is_empty(), "%s x%.1f: nothing covers the crosshair %s: %s" % [cls, scale, sight, over.map(func(name: String) -> String: return "%s %s" % [name, said[name]])])
		var clashes := PackedStringArray()
		for i in said.size():
			if not room.encloses(said.values()[i]):
				clashes.append("%s leaves the window" % said.keys()[i])
			for j in i:
				if (said.values()[i] as Rect2).intersects(said.values()[j]):
					clashes.append("%s on %s" % [said.keys()[i], said.keys()[j]])
		t.check(clashes.is_empty(), "%s x%.1f: the lines lie apart: %s" % [cls, scale, ", ".join(clashes)])
		t.check(hud._self.get_line_count() <= 8, "%s x%.1f: the hero's own column is short: %d lines" % [cls, scale, hud._self.get_line_count()])
		Crowd.leave(_view)
	t.root.size = window
	t.root.content_scale_factor = 1.0
	await _frames(2)


## Whom a touch would heal while nobody is under the crosshair.
func _healing_touch(actor: Node) -> void:
	var sim: Node = _server.sim
	for place: Array in [[7, "fighter", 1.2, 30], [8, "rogue", 1.3, 12], [9, "wizard", 3.5, 1]]:
		sim.add_hero(place[0], place[1])
		sim.actors[place[0]].position = actor.position + Vector3(place[2] * (1 if place[0] != 8 else -1), 0, 0)
		sim.actors[place[0]].hp = place[3]
	var nobody := {"ally": 0, "target": 0}
	var seen := func(id: int, hp: int) -> bool: return _view.figures.has(id) and _view.figures[id].data["hp"] == hp
	actor.hp = actor.max_hp
	await _until(func() -> bool: return seen.call(9, 1) and seen.call(8, 12) and seen.call(actor.id, actor.max_hp))
	t.check(_view._aiming.touched(nobody) == 8, "%s, whole: the touch goes to the worst wounded within reach (%d)" % [actor.kind, _view._aiming.touched(nobody)])
	t.check(_view._aiming.touched({"ally": 7, "target": 0}) == 7, "whoever is aimed at comes first")
	t.check(_view._aiming.meant("cure_wounds", nobody) == 8 and _view._aiming.meant("healing_word", nobody) == 0, "the key of a touch sends it there, a word finds nobody by itself")
	actor.hp -= 1
	await _until(func() -> bool: return seen.call(actor.id, actor.max_hp - 1))
	t.check(_view._aiming.touched(nobody) == actor.id, "a scratched healer without an aim still means himself")
	sim.actors[7].hp = 0
	sim.actors[7].dying = true
	sim.actors[7].next_death_save = sim.tick + 9999
	await _until(func() -> bool: return seen.call(7, 0))
	t.check(_view._aiming.touched(nobody) == 7, "but never before somebody who is dying")
	for id in [7, 8, 9]:
		sim.remove_hero(id)
	await _frames(6)


func _classes(half: Array) -> void:
	_main = Main.new() # only its helpers are used; it is never added to the tree
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "view test server starts")
	var started := false
	for cls: String in half:
		await _join(cls, "herocode", port)
		var seat: int = _client.seat
		t.check(seat > 0 and _server.sim.actors[seat].kind == cls, "%s joins over the network" % cls)
		if not started:
			_server.sim.game_master("start", {"scene": "yard"})
			started = true
		_server.sim.brains.clear()
		var guard: Node = _server.sim.actors[100]
		guard.max_hp = 9999 # lucky dice must not win the yard in the middle of the test
		guard.hp = guard.max_hp
		_put(seat, Vector3(-1, 0, 6), Vector3(5, 0, 6))
		_put(100, Vector3(1.0, 0, 6), Vector3(-1, 0, 6))
		await _frames(20)
		await _point_at(guard.position + Vector3(0, 1.1, 0))
		var shoulder: int = _view._aim["target"]
		_press(KEY_V)
		await _point_at(guard.position + Vector3(0, 1.1, 0))
		var eyes: int = _view._aim["target"]
		t.check(_view._first and shoulder == 100 and eyes == 100, "%s: both cameras aim at the same foe (%d, %d)" % [cls, shoulder, eyes])
		if cls == "monk": # at arm's length a flurry is paid for whatever the dice say, and nobody falls
			_put(100, Vector3(0.3, 0, 6), Vector3(-1, 0, 6))
			_server.sim.actors[seat].style = "addle"
			await _frames(8)
			await _point_at(guard.position + Vector3(0, 1.1, 0))
		# Every key of the class, through the real input path and back as events.
		for code: Key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_R, KEY_Z, KEY_H, KEY_TAB]:
			var actor: Node = _server.sim.actors[seat]
			actor.attack_ready_at = 0
			actor.bonus_ready_at = 0
			actor.slot_lock_until = 0
			actor.hp = actor.max_hp - 5
			_press(code)
			await _frames(8)
		_press(KEY_TAB)
		var actor: Node = _server.sim.actors[seat]
		actor.attack_ready_at = _server.sim.tick + 300
		actor.bonus_ready_at = _server.sim.tick + 300
		actor.dodge_ready_at = _server.sim.tick + 300
		var bar: Label = _view._hud._abilities
		await _until(func() -> bool: return bar.text.contains("("), 60)
		t.check(bar.text.contains("(") and bar.get_combined_minimum_size().x <= 1330, "%s: the ability line fits the smallest window (%d: %s)" % [cls, bar.get_combined_minimum_size().x, bar.text.get_slice("\n", 0)])
		for key: String in LEFT[cls]: # the page promises what the server throws
			var arm: Dictionary = Arms.ALL[key]
			t.check(Arms.text(key) in _view._sheet(), "%s: the sheet knows the dice of %s" % [cls, key])
			t.check(not arm.has("far") or key == "shortbow" or "до %d м" % arm.get("near", arm["far"]) in _view._sheet(), "%s: and how far it reaches" % key)
		var sheet_text: String = _view._sheet() + "\n" + "Улика, которую нашли в сарае, и рассказ о ней в полстроки. ".repeat(6)
		for scale: float in [1.0, 1.3]: # the largest letters of the settings leave the least room
			t.root.content_scale_factor = scale
			await _frames(2)
			_view._hud.toggle_sheet(sheet_text, "Партия\n" + ("Мирон Долгоимённый — волшебник, драконорождённый (бронзовый). " + "Помнит звон и боится его. ".repeat(10).left(240) + "\n").repeat(5))
			await _frames(2)
			var room: Vector2 = _view._hud._root.get_viewport_rect().size
			var paper: Rect2 = _view._hud._sheet.get_global_rect()
			t.check(room.x > 500 and Rect2(Vector2.ZERO, room).encloses(paper) and "Журнал" in _view._hud._sheet_log.text, "%s: the sheet at x%.1f lies inside the window: %s in %s, letters %d" % [cls, scale, paper, room, _view._hud._sheet_text.get_theme_font_size("font_size")])
			_view._hud.toggle_sheet("")
		t.root.content_scale_factor = 1.0
		await _clear_sight(cls)
		var widest := 0.0
		var worst := ""
		for style: Array in C.STYLES if cls == "monk" else [["", ""]]: # everything recharging, every choice of words
			for pick in 4:
				var state: Dictionary = actor.state()
				var late: int = _server.sim.tick + 176
				state.merge({"attack_ready": late, "bonus_ready": late, "dodge_ready": late, "style": style[0], "stunning": pick % 2 == 0, "renewed": pick > 1,
					"reckless": pick % 2 == 0, "smite": ["divine", "searing", "shining"][pick % 3], "smiting": pick > 1, "portion": 25, "grip": ["two", "shield"][pick % 2], "shape": ["wolf", "bear", "cat", "bear"][pick], "conc": "storm" if pick > 1 else "",
					"sorcery": actor.state()["sorcery"].merged({"craft": ["heightened", "transmuted"], "known": ["heightened", "transmuted"]}, true) if cls == "sorcerer" else {},
					"weapon": ["beam", "blade", "flame", "mock"][pick] if cls == "warlock" else ["bow", "sword"][pick % 2], "trick": C.TRICKS[pick % C.TRICKS.size()][0], "snaring": pick % 2 == 0}, true)
				var line: String = _view._abilities(state, _server.sim.tick)
				var wide := bar.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, bar.get_theme_font_size("font_size")).x
				if wide > widest:
					widest = wide
					worst = line
		t.check(widest <= 1330.0, "%s: so does the longest it can be (%d: %s)" % [cls, widest, worst])
		if cls == "fighter": # the same dice as the server throws, see test_moves
			for hands: Array in [["two", 0, "Меч 1d10"], ["two", 100, "Меч 1d8"], ["", 0, "Меч"]]:
				var said: String = _view._abilities(actor.state().merged({"grip": hands[0], "grappling": hands[1], "attack_ready": 0}, true), _server.sim.tick)
				t.check(said.begins_with("ЛКМ %s    " % hands[2]), "the sword in these hands: %s" % said.left(30))
		var spent: int = 9 - int(actor.slots[0]) - int(actor.slots[1]) - int(actor.slots[2])
		var used: bool = {"fighter": actor.winds < Stocks.full("fighter", "winds"), "rogue": actor.weapon == "sword", "barbarian": actor.rages < Stocks.full("barbarian", "rages") and actor.hatchets < Stocks.full("barbarian", "hatchets"), "druid": actor.shapes < Stocks.full("druid", "shapes") and actor.form == "wolf",
			"monk": actor.poise < Stocks.full("monk", "poise") and actor.daggers < Stocks.full("monk", "daggers"), "paladin": actor.smiting and actor.lay < Stocks.full("paladin", "lay") and actor.sparks < Stocks.full("paladin", "sparks") and actor.slots[0] < 4,
			"sorcerer": actor.element != "fire" or actor.slots[2] < 2 or actor.craft != [],
			"ranger": actor.marks < Stocks.full("ranger", "marks") and actor.snaring and _server.sim.actors[C.HOUND_ID + seat].order != "heel" and actor.slots[1] < 2}.get(cls, spent > 0)
		t.check(used and actor.react != C.REACTIONS[cls][0][0], "%s: the class keys change the hero on the server" % cls)
		actor.attack_ready_at = 0
		var arrows: int = actor.arrows
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_client.send_command("attack", {"target": 100, "rope": false, "brace": "", "aim": _view._aim["aim"]})
		await _frames(8)
		t.check(actor.attack_ready_at > 0, "%s: the attack is accepted from the eyes view" % cls)
		if cls in ["rogue", "ranger"] and actor.weapon == "bow":
			t.check(actor.arrows == arrows - 1, "one arrow per shot in either view")
		if cls in ["druid", "paladin", "ranger"]:
			await _healing_touch(actor)
		_server.sim.remove_hero(seat)
		await _leave()
		_server._seats.erase(seat)

	# The master sees the tools and can use them.
	await _join("fighter", "mastercode", port)
	_server.sim.paused = false
	_server.sim.add_hero(9, "rogue")
	await _frames(10)
	_press(KEY_N)
	await _frames(10)
	t.check(_client.seat == 0 and _view._hud._tools.visible, "the improvisation panel opens")
	_view._hud._tools.ruling.emit("inspire", {"seat": 9})
	_view._hud._tools.ruling.emit("spawn", {"what": "lookout", "place": 2})
	_view._hud._tools.ruling.emit("adjust", {"id": 9, "delta": -5, "reason": "проверка"})
	await _frames(12)
	t.check(_server.sim.actors[9].inspiration and _server.sim.actors.has(110) and _server.sim.actors[9].hp == 33, "its buttons reach the simulation")

	# Saving and loading from the master's own panel.
	_server.save_dir = OS.get_user_data_dir().path_join("view-saves-%d" % port)
	DirAccess.make_dir_recursive_absolute(_server.save_dir)
	_view._on_action("saves")
	await _frames(6)
	var panel: Node = _view._hud._saves
	t.check(panel.visible and not _view._hud._tools.visible, "the saves panel replaces the other panel")
	_view._on_action("pause")
	await _frames(12)
	panel.ruling.emit("save", {})
	await _frames(20)
	_server.sim.actors[9].hp = 3
	panel.ruling.emit("load", {"slot": "manual"})
	await _frames(20)
	t.check(_server.sim.actors[9].hp == 33 and _server.sim.paused and _client.snap["gm"]["saves"].has("manual"), "its buttons save and load")
	_press(KEY_F3)
	await _frames(40)
	t.check(_view._meter != null and _view._meter.text.contains("p95"), "F3 shows frame times")
	for file: String in DirAccess.get_files_at(_server.save_dir):
		DirAccess.remove_absolute(_server.save_dir.path_join(file))
	DirAccess.remove_absolute(_server.save_dir)
	_server.save_dir = ""
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## A druid in the window: the camera, the aim and the hints follow the body, and every
## place shown before a spell is the place the server will use.
func _beast() -> void:
	await _yard_of("druid")
	await _forms()
	await _hints("druid", [[2, false], [2, true], [3, false]], 75)
	await _next("sorcerer")
	await _surges()
	await _hints("sorcerer", [[3, false, []], [3, true, []], [2, false, []], [3, false, ["careful"]], [3, true, ["heightened"]], [3, false, ["distant"]], [3, true, ["careful"]], [3, false, ["transmuted"]]], 80)
	await _close()


func _lists() -> void:
	await _yard_of("warlock")
	await _pact()
	await _hints("warlock", [[2, false]], 40)
	for way: Array in [["wizard", 1], ["bard", 3], ["ranger", 3]]:
		await _next(way[0])
		await _hints(way[0], [[way[1], false]], 30)
	await _close()


## Another player in the place of the one who was here.
func _next(kind: String) -> void:
	var seat := _client.seat
	_server.sim.remove_hero(seat)
	await _leave()
	_server._seats.erase(seat)
	await _join(kind, "herocode", _port)


func _close() -> void:
	_server.sim.remove_hero(_client.seat)
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## The courtyard with two friends and two more foes, all of whom outlive anything done to them.
func _yard_of(kind: String) -> void:
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	_port = Ports.spare()
	t.check(_server.start(_port, {"gm": "mastercode", "hero": "herocode"}) == OK, "beast test server starts")
	await _join(kind, "herocode", _port)
	var sim: Node = _server.sim
	var seat: int = _client.seat
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.add_hero(7, "fighter", "Ася")
	sim.add_hero(8, "wizard", "Лев")
	for id: int in [110, 111]:
		sim.game_master("spawn", {"what": "lookout", "place": id - 110})
	sim.brains.clear()
	var hero: Node = sim.actors[seat]
	for actor: Node in sim.actors.values():
		if actor != hero:
			actor.max_hp = 9999
			actor.hp = 9000 if actor.is_hero() else 9999


func _forms() -> void:
	var sim: Node = _server.sim
	var seat: int = _client.seat
	var hero: Node = sim.actors[seat]
	var guard: Node = sim.actors[100]
	for form: String in Forms.ORDER:
		_put(seat, Vector3(-1, 0, 6), Vector3(5, 0, 6))
		_put(100, Vector3(0.6, 0, 6), Vector3(-1, 0, 6))
		await _frames(4)
		hero.refill()
		hero.shape = form
		hero.bonus_ready_at = 0
		_view._first = false
		_press(KEY_1)
		await _until(func() -> bool: return _view.figures[seat].form == form and _view._predictor.active() and _view._predictor.body.form == form, 90)
		await _frames(8)
		var figure: Node = _view.figures[seat]
		t.check(hero.form == form and figure.form == form and _view._predictor.body.form == form, "%s: the key changes the body, the figure and the predicted body" % form)
		await _point_at(guard.position + Vector3(0, 1.0, 0))
		var over: int = _view._aim["target"]
		var behind: float = _view._head
		_view._first = true
		await _point_at(guard.position + Vector3(0, 1.0, 0))
		await _frames(4)
		t.check(over == 100 and _view._aim["target"] == 100, "%s: both cameras still aim at the foe" % form)
		t.check(absf(_view._camera.global_position.y - hero.position.y - Forms.eyes(hero.state()) - 0.05) < 0.03, "%s: the eyes are at the beast's height" % form)
		t.check(behind < 1.75 and behind >= 1.0, "%s: the camera behind sinks with the body (%.2f)" % [form, behind])
		t.check(not _view._placed_ability("druid", 2, false) and not _view._placed_ability("druid", 3, false), "%s: no places for spells a beast cannot cast" % form)
		hero.attack_ready_at = 0
		var before: int = hero.attack_ready_at
		_view._controls.attack(_view._aim)
		await _frames(8)
		t.check(hero.attack_ready_at > before, "%s: the left button is its own weapon" % form)
		t.check(_view._abilities(_view._my_state(), 0.0).contains(Forms.ALL[form]["weapon"]), "%s: the line names it" % form)
		hero.bonus_ready_at = 0
		_press(KEY_1)
		await _until(func() -> bool: return _view.figures[seat].form == "", 90)
		t.check(hero.form == "" and _view.figures[seat].form == "", "%s: the same key brings the druid back" % form)
	_view._first = false
	hero.shapes = 0
	hero.slots = [0, 0, 0]
	for pair: Array in [["wild_shape", false], ["lands_aid", false], ["entangle", false], ["call_lightning", false], ["starry_wisp", true]]:
		t.check(SpellPage.can_pay(pair[0], hero.state()) == pair[1], "the page knows what is spent: %s" % pair[0])


## The sorcerer's list, the words about a readied option and a breath held by a friend.
func _surges() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var magic: Node = _view._magic
	sim.phase = "running"
	_put(hero.id, Vector3(-3, 0, 6), Vector3(5, 0, 6))
	_put(100, Vector3(0.4, 0, 6), Vector3(-1, 0, 6))
	hero.refill()
	hero.slots = [2, 3, 2]
	hero.crafted = false
	hero.known.assign(["careful", "quickened"])
	hero.craft.clear()
	hero.element = "cold"
	await _frames(12)
	var alt := func(code: Key) -> InputEventKey:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = true
		event.shift_pressed = true
		return event
	_view._unhandled_input(alt.call(KEY_4))
	await _frames(3)
	t.check(magic.open() and magic._box.visible and "очков 5 из 5" in magic._text.text, "Shift and the fourth key open the list of points")
	hero.bonus_ready_at = 0
	_press(KEY_1)
	await _until(func() -> bool: return hero.slots[0] == 3)
	t.check(hero.slots[0] == 3 and hero.points == 3, "a digit there makes a slot and is not a spell")
	_view._unhandled_input(alt.call(KEY_2))
	await _until(func() -> bool: return hero.points == 5)
	t.check(hero.slots[1] == 2 and hero.points == 5, "with Shift a slot turns into points")
	_press(KEY_4)
	await _frames(3)
	t.check("Приёмы метамагии" in magic._text.text and magic._text.text.count("»") == 2, "the fourth line leads to the nine options")
	_press(KEY_5)
	await _until(func() -> bool: return "heightened" in hero.known)
	t.check(hero.known == ["quickened", "heightened"], "a digit there learns an option in place of the older: %s" % [hero.known])
	t.check(magic._box.get_combined_minimum_size().x < 700, "the list leaves the middle of the screen free (%d)" % magic._box.get_combined_minimum_size().x)
	_press(KEY_ESCAPE)
	await _frames(3)
	t.check(not magic.open() and not magic._box.visible and not _view._hud.menu_open(), "Esc closes the list and nothing else")
	_press(KEY_4)
	await _until(func() -> bool: return hero.craft == ["quickened"])
	t.check(hero.craft == ["quickened"], "outside the list the fourth key readies an option")
	await _until(func() -> bool: return _view.hero()["sorcery"]["craft"] == ["quickened"])
	var ready: String = magic.ready_line(_view.hero())
	t.check("Ускоренное наготове" in ready and "ЛКМ" in ready, "and the screen says so and names the spells it fits: %s" % ready)
	hero.known.assign(["transmuted", "seeking"])
	hero.craft.assign(["seeking"])
	hero.element = "fire"
	await _until(func() -> bool: return _view.hero()["sorcery"]["craft"] == ["seeking"])
	var shown: Dictionary = _view._place(3, false, {"aim": Vector3(0.4, 0.05, 6), "target": 100, "ally": 0, "blocked": false}, 0.0)
	t.check("не подойдёт" in shown["note"], "an option that does not fit is named before the spell is wasted: %s" % shown["note"])
	hero.known.assign(["transmuted", "careful"])
	hero.craft.assign(["transmuted"])
	hero.element = "cold"
	await _until(func() -> bool: return _view.hero()["sorcery"]["element"] == "cold" and _view.hero()["sorcery"]["craft"] == ["transmuted"])
	shown = _view._place(3, false, {"aim": Vector3(0.4, 0.05, 6), "target": 100, "ally": 0, "blocked": false}, 0.0)
	t.check("холодом" in shown["note"] and "Превращённое (−1)" in shown["note"], "a ball of frost is announced as one: %s" % shown["note"])
	shown = _view._place(1, false, {"aim": Vector3(0.4, 1.2, 6), "target": 100, "ally": 0, "blocked": false}, 0.0)
	t.check(shown["ids"] == [100] and shown["reason"] == "", "the orb names its target: %s" % [shown])
	shown = _view._place(1, false, {"aim": Vector3(0.4, 1.2, 6), "target": 0, "ally": 0, "blocked": false}, 0.0)
	t.check(shown["reason"] != "", "and is not thrown at nothing")
	hero.craft.clear()
	for case: Array in [["dragon_breath", _view.figures[hero.id].position], ["innate_sorcery", null], ["sorcerous_burst", _view.figures[100].position]]:
		_view._marker.begin()
		_view._show_spoken(case[0], {"aim": Vector3(0.4, 1.2, 6), "target": 100, "ally": 0, "rope": false}, 0.0)
		var rings: Array = _view._marker._parts.slice(0, _view._marker._used)
		t.check(rings.is_empty() if case[1] == null else rings.size() == 1 and Vector2(rings[0].position.x - case[1].x, rings[0].position.z - case[1].z).length() < 0.01, "%s, said aloud: the ring is under whom it is for" % case[0])
	t.check(not _view._placed_ability("sorcerer", 2, false), "the breath is lent by a touch")
	hero.conc = {"kind": "breath", "until": sim.tick + 900, "targets": [hero.id], "circle": 2, "element": "fire"}
	await _until(func() -> bool: return magic.breathing(_view.hero()))
	t.check(_view._placed_ability("sorcerer", 2, false) and not _view._placed_ability("sorcerer", 2, true), "and its cone is shown before the hero breathes out")
	hero.conc = {}
	# The breath of another sorcerer, lent to this hero: E is offered and works.
	sim.add_hero(12, "sorcerer")
	sim.actors[12].conc = {"kind": "breath", "until": sim.tick + 900, "targets": [hero.id], "circle": 2, "element": "acid"}
	hero.kind = "fighter"
	await _until(func() -> bool: return _view.hero().get("breath", "") == "acid")
	_view._yaw = -PI / 2
	await _frames(4)
	var words: String = magic.breath_prompt(_view.hero())
	t.check("выдохнуть" in words and "Страж" in words and "кислота" in words, "whoever carries a lent breath is told the key and whom it reaches: %s" % words)
	hero.kind = "sorcerer"
	sim.remove_hero(12)
	await _frames(6)


## The warlock's list, beams that wait for another target, the curse over a head, darkness
## that hides figures and names, and the two whom one spell would hold.
func _pact() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var pact: Node = _view._abyss
	sim.phase = "running"
	hero.refill()
	hero.conc = {}
	hero.gifts.assign(["agonizing", "repelling", "sight", "blade", "tome"])
	hero.pledged = false
	_put(hero.id, Vector3(-4, 0, 5), Vector3(5, 0, 5))
	_put(100, Vector3(2, 0, 5), Vector3(-4, 0, 5))
	_put(110, Vector3(3.5, 0, 7.5), Vector3(-4, 0, 5))
	await _until(func() -> bool: return _view.figures[100].position.distance_to(sim.actors[100].position) < 0.1 and _view.hero()["pact"]["gifts"] == hero.gifts)
	var opener := InputEventKey.new()
	opener.physical_keycode = KEY_4
	opener.pressed = true
	opener.shift_pressed = true
	_view._unhandled_input(opener)
	await _frames(3)
	t.check(pact.open() and pact._box.visible and "2 из 2" in pact._text.text, "Shift and the fourth key open the pact: %s" % pact._text.text.left(60))
	t.check(pact._box.get_combined_minimum_size().x < 700, "its first page leaves the middle free (%d)" % pact._box.get_combined_minimum_size().x)
	_press(KEY_1)
	await _until(func() -> bool: return not hero.repel)
	t.check(not hero.repel, "a digit there holds the push back and is not a spell")
	_press(KEY_2)
	await _until(func() -> bool: return hero.wound == "psychic")
	t.check(hero.wound == "psychic" and hero.conc.is_empty(), "the second changes how the blade wounds")
	_press(KEY_9)
	await _frames(3)
	t.check("Воззвания" in pact._text.text and pact._text.text.count("»") == 5, "nine leads to the ten invocations with five marked")
	t.check(pact._box.get_combined_minimum_size().x < 700, "that page is no wider (%d)" % pact._box.get_combined_minimum_size().x)
	_press(KEY_0)
	await _until(func() -> bool: return "tome" not in hero.gifts)
	_press(KEY_5)
	await _until(func() -> bool: return "vigor" in hero.gifts)
	t.check(hero.gifts == ["agonizing", "repelling", "sight", "vigor", "blade"], "zero gives the book back and five takes vigour: %s" % [hero.gifts])
	_press(KEY_ESCAPE)
	await _frames(3)
	t.check(not pact.open() and not pact._box.visible and not _view._hud.menu_open(), "Esc closes the pact and nothing else")
	await _until(func() -> bool: return "tome" not in _view.hero()["pact"]["gifts"])
	t.check(not SpellPage.can_pay("tome_flame", _view.hero()) and SpellPage.can_pay("pact_blade", _view.hero()) and SpellPage.can_pay("hex", _view.hero()), "words for what the pact has not given are dimmed")

	# One press looses the first beam; the second waits, and another press sends it elsewhere.
	for foe: int in [100, 110]:
		sim.actors[foe].hp = sim.actors[foe].max_hp
	var struck: Array = []
	var listen := func(event: Dictionary) -> void:
		if event["kind"] == "attack" and event["data"]["actor"] == hero.id:
			struck.append(event["data"]["target"])
	_client.event_received.connect(listen)
	hero.attack_ready_at = 0
	sim.dice._queue.clear()
	sim.dice.script_faces([15, 5, 15, 5])
	_view._controls.attack({"target": 100, "rope": false, "brace": "", "aim": sim.actors[100].eye()})
	await _until(func() -> bool: return struck.size() == 1, 60)
	await _until(func() -> bool: return _view.hero()["pact"]["beams"] == 1, 20)
	var words: String = pact.beams_line(_view.hero())
	_view._controls.attack({"target": 110, "rope": false, "brace": "", "aim": sim.actors[110].eye()})
	await _until(func() -> bool: return struck.size() == 2, 90)
	t.check(struck == [100, 110], "two beams of one press find two foes: %s" % [struck])
	t.check("Ещё 1 луч" in words, "and while one waits the screen says so: %s" % words)
	_client.event_received.disconnect(listen)

	# The curse hangs over the one who bears it, and the line names whose it is.
	hero.bonus_ready_at = 0
	hero.slot_lock_until = 0
	hero.attack_ready_at = 0
	_view._controls.use(1, false, {"target": 100, "ally": 0, "aim": sim.actors[100].eye()})
	await _until(func() -> bool: return _view.figures[100].cursed != "")
	await _frames(3)
	t.check(_view.figures[100].cursed == _view.figures[hero.id].look and _view.figures[100].cursed_own and _view.figures[100]._curse != null and _view.figures[110].cursed == "", "the patron's sign hangs over the cursed one alone")
	t.check("ваш сглаз" in _view._condition(_view.figures[100].data, 0.0), "and the words under the crosshair say whose")
	sim.Powers.end_concentration(sim, hero, "")
	await _until(func() -> bool: return _view.figures[100]._curse == null)
	t.check(_view.figures[100]._curse == null, "the sign goes with the spell")

	# Darkness: seen through by its maker, a wall for the same eyes without Devil's Sight.
	hero.refill()
	hero.attack_ready_at = 0
	hero.slot_lock_until = 0
	_put(100, Vector3(3, 0, 5), Vector3(-4, 0, 5))
	_put(110, Vector3(-4, 0, 11), Vector3(-4, 0, 5))
	await _frames(12)
	var shown: Dictionary = _view._place(2, false, {"target": 100, "ally": 0, "aim": sim.actors[100].eye()}, 0.0)
	_view._controls.use_place(2, false, {"target": 100, "ally": 0, "aim": sim.actors[100].eye()}, shown)
	await _until(func() -> bool: return pact._glooms.size() == 1)
	await _frames(3)
	t.check(pact._glooms.size() == 1 and _view.figures[100].visible and not pact.blinds() and not _view._hud._dark.visible, "whoever has Devil's Sight sees the foe in the darkness")
	await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
	t.check(_view._aim["target"] == 100, "and may aim at them")
	hero.gifts.assign(["agonizing", "repelling", "blade"])
	await _until(func() -> bool: return not _view.figures[100].visible)
	t.check(not _view.figures[100].visible and _view.figures[110].visible, "other eyes lose the one inside and keep the one outside")
	t.check(not pact._glooms[hero.id]["clear"], "and the ball turns black")
	# The number of a blow in the dark is in the journal and not over the unseen body.
	var harm := {"actor": hero.id, "weapon": "Меч", "face": 18, "bonus": 7, "ac": 15, "hit": true, "crit": false, "damage": 37, "faces": [7], "sides": 8, "damage_bonus": 30}
	for foe: int in [100, 110]:
		_view._on_event({"kind": "attack", "tick": sim.tick, "data": harm.merged({"target": foe}, true)})
	var over: Array = _view._floats.shown().filter(func(word: Array) -> bool: return word[1] == "-37").map(func(word: Array) -> Variant: return word[0])
	t.check(over == [110] and _view._hud._lines[-2].contains("= 37"), "damage to a foe unseen in the dark does not show where they stand: over %s" % [over])
	# The keeper against one hero: 4 + 4 + 3 is not 7 without a word about it.
	_view._on_event({"kind": "attack", "tick": sim.tick, "data": harm.merged({"target": 110, "faces": [4, 4], "sides": 6, "damage_bonus": 3, "damage": 7, "might": 70}, true)})
	t.check(_view._hud._lines[-1].contains("2d6 выпало 4+4 + 3 = 7 · урон ×0,7"), "the journal says why the dice do not add up: %s" % _view._hud._lines[-1])
	await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
	t.check(_view._aim["target"] == 0, "nobody can be aimed at through it")
	_put(hero.id, Vector3(1.0, 0, 5), Vector3(5, 0, 5))
	await _until(func() -> bool: return _view._hud._dark.visible)
	t.check(pact.blinds() and _view._hud._dark.visible, "inside, the screen goes dark")
	await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
	t.check(_view._aim["target"] == 100 and not _view.figures[100].visible, "but a foe at arm's length is still heard")
	sim.Powers.end_concentration(sim, hero, "")
	await _until(func() -> bool: return pact._glooms.is_empty() and _view.figures[100].visible and not _view._hud._dark.visible)
	t.check(pact._glooms.is_empty() and _view.figures[100].visible and not _view._hud._dark.visible, "when the spell ends everything is seen again")

	# Hold Person: the hint names the same two whom the server takes, and refuses a construct.
	hero.gifts.assign(["agonizing", "repelling", "sight", "blade", "tome"])
	_put(hero.id, Vector3(-4, 0, 5), Vector3(5, 0, 5))
	_put(110, Vector3(3.5, 0, 7.5), Vector3(-4, 0, 5))
	hero.refill()
	hero.attack_ready_at = 0
	hero.slot_lock_until = 0
	await _frames(14)
	shown = _view._place(3, true, {"target": 100, "ally": 0, "aim": sim.actors[100].eye()}, 0.0)
	var held: Array = []
	var watch := func(event: Dictionary) -> void:
		if event["kind"] == "hold":
			held.assign((event["data"]["victims"] as Array).map(func(victim: Dictionary) -> int: return victim["actor"]))
	_client.event_received.connect(watch)
	_view._controls.use_place(3, true, {"target": 100, "ally": 0, "aim": sim.actors[100].eye()}, shown)
	await _until(func() -> bool: return not held.is_empty(), 60)
	_client.event_received.disconnect(watch)
	t.check(held == [100, 110] and shown["ids"] == held, "the two who will be held are shown first: %s, %s" % [shown["ids"], held])
	var stone: Dictionary = _view.figures[100].data
	_view.figures[100].data = stone.merged({"kind": "keeper", "name": "Смотритель"}, true)
	shown = _view._place(3, true, {"target": 100, "ally": 0, "aim": sim.actors[100].eye()}, 0.0)
	t.check("не человек" in shown["reason"], "a construct cannot be held, and the hint says so: %s" % shown["reason"])
	_view.figures[100].data = stone
	sim.Powers.end_concentration(sim, hero, "")

	# A dying friend nine metres away: the book offers its word, and only the book.
	sim.add_hero(12, "fighter")
	_put(12, Vector3(-4, 0, 11.5), Vector3(5, 0, 5))
	sim.actors[12].hp = 0
	sim.actors[12].dying = true
	sim.actors[12].next_death_save = sim.tick + 9999 # a lucky throw must not get him up first
	await _until(func() -> bool: return pact.fading(_view.hero()) != "")
	t.check(pact.fading(_view.hero()) != "", "the book sees a dying friend from afar: %s at %s, seen %s, gifts %s" % [_view.figures[12].data.get("dying"), _view.figures[12].position, _view.figures[12].visible, _view.hero()["pact"]["gifts"]])
	hero.attack_ready_at = 0
	_press(KEY_E)
	await _until(func() -> bool: return sim.actors[12].stable, 60)
	t.check(sim.actors[12].stable, "and E says the word")
	hero.gifts.assign(["agonizing", "repelling", "blade"])
	sim.actors[12].stable = false
	sim.actors[12].dying = true
	await _until(func() -> bool: return pact.fading(_view.hero()) == "")
	t.check(pact.fading(_view.hero()) == "", "without the book it does not")
	sim.remove_hero(12)
	hero.gifts.assign(["agonizing", "repelling", "sight", "blade", "tome"])
	await _frames(12)


## The hint and the server, point by point: who is touched, what is refused.
func _hints(kind: String, ways: Array, rounds: int) -> void:
	var sim: Node = _server.sim
	var seat: int = _client.seat
	var hero: Node = sim.actors[seat]
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var stands := {seat: Vector3(-4.5, 0, 5.5) if kind != "sorcerer" else Vector3(0.4, 0, 5.6), 100: Vector3(1.0, 0, 4.0), 110: Vector3(3.2, 0, 5.6), 111: Vector3(-1.4, 0, 3.0),
		7: Vector3(1.8, 0, 5.4), 8: Vector3(-2.2, 0, 6.2)}
	for id: int in stands:
		_put(id, stands[id], Vector3(5, 0, 6))
	var heard: Array = []
	_client.event_received.connect(func(event: Dictionary) -> void: heard.append(event))
	var agreed := 0
	var touched := 0
	var refused := 0
	var spared := 0
	for round_number in rounds:
		var way: Array = ways[round_number % ways.size()]
		for actor: Node in sim.actors.values():
			actor.ailments.clear()
			actor.hp = 9000 if actor.is_hero() and actor != hero else actor.max_hp
		for id: int in stands: # whoever fled from the last spell comes back; there are no brains here to stop the legs
			sim.actors[id].flee_until = 0
			sim.actors[id].wish = Vector3.ZERO
			_put(id, stands[id], Vector3(5, 0, 6))
		hero.dying = false # his own fireball may have felled him
		hero.dead = false
		hero.stable = false
		hero.hp = hero.max_hp - (dice.randi() % 2) * 20
		hero.conc = {}
		hero.refill()
		if way.size() > 2: # a sorcerer's spell, changed or not, or the breath already taken
			hero.known.assign(way[2] if not way[2].is_empty() else ["careful", "quickened"])
			hero.craft.assign(way[2])
			hero.element = ["fire", "cold", "thunder"][round_number % 3]
			if way[0] == 2:
				hero.conc = {"kind": "breath", "until": sim.tick + 999, "targets": [seat], "circle": 2, "element": hero.element}
			await _until(func() -> bool: return _view.hero().has("sorcery") and _view.hero()["sorcery"]["craft"] == way[2] and _view.hero()["sorcery"]["element"] == hero.element and (_view.hero()["conc"] == "breath") == (way[0] == 2))
		await _frames(5)
		var at := Vector3(dice.randf_range(-7, 7) if round_number % 5 else 60.0, dice.randf_range(0.0, 2.5) if round_number % 4 == 0 else 0.05, dice.randf_range(-3, 9))
		var yaw := dice.randf_range(-PI, PI)
		var shown: Dictionary = _view._place(way[0], way[1], {"aim": at, "target": 0, "ally": 0}, yaw)
		hero.yaw = dice.randf_range(-PI, PI) # the player has turned since
		hero.attack_ready_at = 0
		hero.slot_lock_until = 0
		heard.clear()
		var why: String = sim.command(seat, "skill", {"n": way[0], "alt": way[1], "target": 0, "aim": shown["aim"], "yaw": yaw})
		await _frames(4)
		var touched_now: Array = []
		var spared_now: Array = []
		for event: Dictionary in heard:
			if event["kind"] in ["entangle", "blast", "pattern", "dread"]:
				for victim: Dictionary in event["data"]["victims"]:
					touched_now.append(victim["actor"])
					if victim.get("spared", false):
						spared_now.append(victim["actor"])
			elif event["kind"] == "heal":
				touched_now.append(event["data"]["target"])
			elif event["kind"] == "darkness":
				for other: Node in sim.actors.values():
					if other.hp > 0 and other.eye().distance_to(event["data"]["at"]) < C.GLOOM_RADIUS:
						touched_now.append(other.id)
			elif event["kind"] == "spikes": # nobody is hurt yet: whoever stands in them is named
				for other: Node in sim.actors.values():
					if other.hp > 0 and Ranger.thorny(event["data"]["at"], other.position):
						touched_now.append(other.id)
		touched_now.sort()
		var ids: Array = shown["ids"].duplicate()
		ids.sort()
		var kept: Array = shown.get("spared", []).duplicate()
		kept.sort()
		spared_now.sort()
		spared += spared_now.size()
		if (why == "") == (shown["reason"] == "") and (why != "" or ids == touched_now and kept == spared_now):
			agreed += 1
		else:
			print("  hint and server differ: %s at %s: '%s' %s / '%s' %s" % ["%s %d" % [kind, way[0]], at, shown["reason"], ids, why, touched_now])
		touched += touched_now.size()
		refused += int(why != "")
	t.check(agreed == rounds, "%s: the place shown is the place used: %d of %d" % [kind, agreed, rounds])
	if kind == "sorcerer":
		t.check(spared > 4, "and whom a careful spell spares was shown before it was cast: %d" % spared)
	t.check(touched > rounds / 2 and refused > rounds / 15, "%s: and the points were worth trying: %d caught, %d refused" % [kind, touched, refused])
