extends RefCounted
## A real client window over real sockets: both cameras aim at the same thing at the
## same cost, and every stage D action reaches the screen without a script error.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const View := preload("res://view/game_view.gd")
const Main := preload("res://main.gd")

var t: SceneTree
var _server: Server
var _client: Client
var _view: View
var _main: Node


func run(tree: SceneTree) -> void:
	t = tree
	_names()
	await _classes()


func _frames(count: int) -> void:
	for i in count:
		await t.physics_frame
		await t.process_frame


func _until(done: Callable, limit := 240) -> bool:
	for i in limit:
		if done.call():
			return true
		await _frames(1)
	return done.call()


func _join(cls: String, token: String, port: int) -> void:
	_client = Client.new()
	t.root.add_child(_client)
	_view = View.new()
	t.root.add_child(_view)
	_view.setup(_main, _client, {})
	_client.start("127.0.0.1", port, token, cls, cls)
	for i in 200:
		await _frames(1)
		if _client.seat >= 0 and not _client.snap.is_empty():
			break


func _leave() -> void:
	_client.leave()
	await _frames(10)
	_view.queue_free()
	_client.queue_free()
	await _frames(2)


func _put(id: int, at: Vector3, towards: Vector3) -> void:
	var actor: Node = _server.sim.actors[id]
	actor.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	actor.face_towards(towards)


func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	_view._unhandled_input(event)
	event = event.duplicate()
	event.pressed = false
	_view._unhandled_input(event)


## Whatever the server reports reaches the player, and one name never means two things.
func _names() -> void:
	const QUIET := ["settled"] # for the bots only
	const SHARED := ["afflicted", "found", "stage", "wall", "check"] # one story told from two files
	var sent := {}
	var call_of := RegEx.create_from_string("\\bemit\\(\"(\\w+)\"")
	for folder: String in ["res://sim", "res://net"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for found: RegExMatch in call_of.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
					sent.get_or_add(found.get_string(1), {})[file] = true
	var text := FileAccess.get_file_as_string("res://view/game_view.gd")
	text = text.substr(text.find("\nfunc _on_event("))
	text = text.left(text.find("\nfunc ", 10))
	var shown := {}
	for found: RegExMatch in RegEx.create_from_string("(?m)^\\t\\t(\"\\w+\"(?:, \"\\w+\")*):").search_all(text):
		for word: String in found.get_string(1).split(", "):
			shown[word.trim_prefix("\"").trim_suffix("\"")] = true
	var silent := sent.keys().filter(func(event: String) -> bool: return not shown.has(event) and event not in QUIET)
	var doubled := sent.keys().filter(func(event: String) -> bool: return sent[event].size() > 1 and event not in SHARED)
	var invented := shown.keys().filter(func(event: String) -> bool: return not sent.has(event))
	t.check(sent.size() > 90 and silent.is_empty(), "every event of the server is shown: %s" % [silent])
	t.check(doubled.is_empty(), "one event name, one meaning: %s" % [doubled])
	t.check(invented.is_empty(), "the window waits for nothing that never comes: %s" % [invented])
	t.groups_done += 1


## Moves the mouse until the crosshair rests on the point, as a player would.
func _point_at(point: Vector3) -> void:
	for i in 4:
		var to := point - _view._camera.global_position
		_view._yaw = atan2(-to.x, -to.z)
		_view._pitch = asin(clampf(to.y / maxf(to.length(), 0.1), -1.0, 1.0))
		await _frames(3)


func _classes() -> void:
	_main = Main.new() # only its helpers are used; it is never added to the tree
	_server = Server.new()
	t.root.add_child(_server)
	var port := 24000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "view test server starts")
	var started := false
	for cls: String in C.HEROES:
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
		var spent: int = 9 - int(actor.slots[0]) - int(actor.slots[1]) - int(actor.slots[2])
		var used: bool = {"fighter": actor.winds < C.SECOND_WINDS, "rogue": actor.weapon == "sword", "barbarian": actor.rages < C.RAGES and actor.hatchets < C.HATCHETS}.get(cls, spent > 0)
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
		if cls == "rogue" and actor.weapon == "bow":
			t.check(actor.arrows == arrows - 1, "one arrow per shot in either view")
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
