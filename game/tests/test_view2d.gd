extends "res://tests/test_view.gd"
## The game with --2d: a flat picture of the world under the same panels, whichever way the player comes in. The window draws no 3D
## then, and draws it again in the menu; the bodies walk as before, the mouse and the keys reach the game and its panels.

const Flat := preload("res://view2d/world2d.gd")
const Settings := preload("res://view/settings.gd")

const FROM := Vector3(-3, 0, -6.5) # the north wall is three metres away
const STEPS := 60 # enough to get there

var _data := ""


func run(tree: SceneTree) -> void:
	t = tree
	Settings.path = "user://settings-test-2d-%d.cfg" % OS.get_process_id()
	_data = "user://saves-test-2d-%d" % OS.get_process_id()
	await _numbers()
	_main = Main.new()
	t.root.add_child(_main)
	_main._options["data"] = ProjectSettings.globalize_path(_data)
	await _frames(2)
	await _ways_in()
	await _walk()
	await _hands()
	_main.queue_free()
	await _frames(3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	if DirAccess.dir_exists_absolute(_data):
		for file in DirAccess.get_files_at(_data):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_data.path_join(file)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_data))


## Where a thing is in the window and what is under a point of it: one is the other backwards, for every size of the window and of the text.
func _numbers() -> void:
	t.check(Flat.METRE == 16.0 and Flat.PICTURE == Vector2i(480, 270), "16 pixels to a metre, 480 by 270 of them")
	t.check(Flat.times(Vector2(1366, 768)) == 3 and Flat.times(Vector2(1920, 1080)) == 4 and Flat.times(Vector2(480, 270)) == 1 and Flat.times(Vector2(100, 90)) == 1, "a whole number of times")
	var was := [t.root.size, t.root.content_scale_factor]
	var world := Flat.new()
	t.root.add_child(world)
	for case: Array in [[Vector2i(1366, 768), 1.0], [Vector2i(1920, 1080), 1.0], [Vector2i(1920, 1080), 1.3], [Vector2i(1280, 1024), 0.8]]:
		t.root.size = case[0]
		t.root.content_scale_factor = case[1]
		await _frames(2)
		var name := "%s, text %s" % case
		var pixels := t.root.get_final_transform()
		var sheet: Rect2 = pixels * world._sheet.get_global_rect()
		var times := Flat.times(case[0])
		t.check(t.root.size == case[0] and sheet.size.is_equal_approx(Vector2(Flat.PICTURE * times)) and sheet.position.distance_to(sheet.position.round()) < 0.01, "%s: every pixel of the picture is %d of the window: %s" % [name, times, sheet])
		t.check(sheet.grow(0.01).encloses(Rect2(Vector2.ZERO, case[0])), "%s: no bare edges" % name)
		for middle: Vector3 in [Vector3.ZERO, Vector3(30.98, 4, -2.51)]:
			world.centre_on(middle)
			var centre := pixels * world.to_screen(middle)
			t.check(centre.distance_to(Vector2(case[0]) / 2) <= times * 1.5, "%s: %s is in the middle of the window: %s" % [name, middle, centre])
			for at: Vector3 in [Vector3(0, 0, 0), Vector3(-23, 0, 3.3), Vector3(31, 4, 10.75), Vector3(15, 7, 0.4)]:
				var back := world.to_world(world.to_screen(at))
				t.check(Vector2(back.x - at.x, back.z - at.z).length() < 0.001 and back.y == Map.height_at(back.x, back.z), "%s: %s comes back as %s, on the floor" % [name, at, back])
			for point: Vector2 in [Vector2.ZERO, Vector2(400.5, 77), t.root.get_visible_rect().size]:
				t.check(world.to_screen(world.to_world(point)).distance_to(point) < 0.01, "%s: a point of the window comes back" % name)
		var step := pixels.basis_xform(world.to_screen(Vector3(3, 5, 1)) - world.to_screen(Vector3(2, 0, 1)))
		t.check(step.is_equal_approx(Vector2(16 * times, 0)), "%s: a metre to the east is 16 pixels to the right, and the height does not move it: %s" % [name, step])
		# What stands on the ground is drawn where to_screen() tells.
		var mark := Node2D.new()
		world.ground.add_child(mark)
		mark.position = Flat.spot(Vector3(5, 0, 2))
		var drawn: Vector2 = world._sheet.position + mark.get_global_transform().origin / Vector2(Flat.PICTURE) * world._sheet.size
		t.check(drawn.distance_to(world.to_screen(Vector3(5, 0, 2))) < 0.01, "%s: a thing is drawn where it is looked for: %s and %s" % [name, drawn, world.to_screen(Vector3(5, 0, 2))])
		mark.queue_free()
	t.root.size = was[0]
	t.root.content_scale_factor = was[1]
	world.queue_free()
	await _frames(2)
	t.check(not t.root.disable_3d, "with the picture gone the window draws 3D again")
	t.groups_done += 1


func _is_flat(name: String) -> void:
	_view = _main._screen
	_client = _main.client
	t.check(await _until(func() -> bool: return _client.seat >= 0 and not _client.snap.is_empty() and _view._welcomed), name + ": the player is in")
	t.check(t.root.disable_3d and _view.world2d != null and _view.world2d.visible and _view.world2d._sheet.texture.get_size() == Vector2(480, 270), name + ": the world is a flat picture")
	t.check(_view._hud.visible and _view._hud.layer > _view.world2d.layer and _view._hud._top.is_visible_in_tree() and _view._hud._top.text != "", name + ": the interface is above it")
	await _frames(4)


func _is_menu(name: String) -> void:
	await _frames(3)
	t.check(_main.client == null and not t.root.disable_3d and t.root.find_children("*", "SubViewport", true, false).all(func(one: SubViewport) -> bool: return not one.disable_3d), name + ": the menu draws 3D again, there is a hero in it")


func _out(name: String) -> void:
	_main.show_menu("")
	await _is_menu(name)


## The host, a player who joins and the yard for one; out and in again, and the ways out that nobody chose.
func _ways_in() -> void:
	t.check(not t.root.disable_3d, "the first menu is 3D")
	_main.practice("fighter", "")
	_view = _main._screen
	t.check(not t.root.disable_3d and _view.world2d == null, "without the flag all is as before")
	await _until(func() -> bool: return _view._welcomed)
	t.check(_view._welcomed and not t.root.disable_3d, "and stays so once the player is in")
	await _out("without the flag")
	_main._options["2d"] = ""
	for time in 2:
		_main.practice("fighter", "")
		await _is_flat("the yard for one, time %d" % (time + 1))
		await _out("the yard")
	var port := Ports.spare()
	_main.host(port)
	await _is_flat("the host")
	t.check(_view.master, "it is the master")
	_main.practice("wizard", "") # straight from one game to another
	await _is_flat("from game to game")
	await _out("the host")

	_server = Server.new()
	t.root.add_child(_server)
	port = Ports.spare()
	_server.start(port, {"gm": "mastercode", "hero": "herocode"})
	var ticket := {"address": "127.0.0.1", "port": port, "code": "herocode", "cls": "rogue", "certificate": "", "alone": true}
	_main.join(ticket)
	await _is_flat("a player who joins")
	# The heroes are dressed in the waiting room: a 3D picture of its own in a flat game.
	_view._dress()
	await _frames(3)
	t.check(_view._hud.dressing() and not _view._hud._wardrobe._viewport.disable_3d and t.root.disable_3d, "the wardrobe still shows the hero")
	_view._dress()
	_client.failed.emit("Связь потеряна")
	await _is_menu("a lost connection")
	_server.queue_free()
	await _frames(2)
	t.groups_done += 1


func _steer(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## The way of the hero in the window while the server is silent: only the window's own physics can move it. North, into the wall.
func _way(flat: bool) -> PackedVector3Array:
	if flat:
		_main._options["2d"] = ""
	else:
		_main._options.erase("2d")
	_main.practice("fighter", "")
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view._predictor.active())
	t.check(t.root.disable_3d == flat, "the window is %s" % ("flat" if flat else "as before"))
	var id: int = _client.seat
	_put(id, FROM, FROM + Vector3(0, 0, -1))
	_view._yaw = 0.0
	await _until(func() -> bool: return _view.figures[id].position.distance_to(FROM) < 0.01 and _view._predictor.body.position.distance_to(FROM) < 0.01)
	await _frames(6)
	_server.set_physics_process(false)
	await _frames(3) # what it has said by now has come
	var steps: int = _view._predictor._seq
	var body: Node3D = _view._predictor.body
	var way := PackedVector3Array()
	_steer(KEY_W, true)
	while way.size() < STEPS:
		await t.physics_frame
		way.append(body.position)
	await t.process_frame
	t.check(_view._predictor._seq >= steps + STEPS - 2 and _view.figures[id].position.distance_to(body.position) < 0.3, "the figure in the window goes with it: %s" % _view.figures[id].position)
	var space: PhysicsDirectSpaceState3D = _view.get_world_3d().direct_space_state
	var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(FROM + Vector3.UP, FROM + Vector3(0, 1, -9), C.SOLID))
	t.check(not ray.is_empty() and absf(ray["position"].z - body.position.z) < 1.0, "a ray finds the wall that stopped it")
	_steer(KEY_W, false)
	_server.set_physics_process(true)
	# And with the server back, both are at the same place.
	t.check(await _until(func() -> bool: return _server.sim.actors[id].position.distance_to(body.position) < 0.05), "the server and the window agree: %s and %s" % [_server.sim.actors[id].position, body.position])
	await _out("after the walk")
	return way


func _walk() -> void:
	var before: PackedVector3Array = await _way(false)
	var now: PackedVector3Array = await _way(true)
	var apart := 0.0
	for i in STEPS - 1: # the key may be heard a step earlier or later
		apart = maxf(apart, minf(before[i].distance_to(now[i]), minf(before[i + 1].distance_to(now[i]), before[i].distance_to(now[i + 1]))))
	t.check(FROM.z - before[-1].z > 2.0 and before[-1].is_equal_approx(before[-6]), "the walk ends at the wall: %s" % before[-1])
	t.check(apart < 0.001 and before[-1].is_equal_approx(now[-1]), "a flat window walks the same way, step by step: %.4f apart, %s and %s" % [apart, before[-1], now[-1]])
	t.groups_done += 1


func _push(event: InputEvent) -> void:
	t.root.push_input(event, true)


func _click(button: MouseButton, at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.position = at
		event.global_position = at
		_push(event)


func _strike_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		_push(event)


## As the window gets them from the system: past the picture, to the panels first and then to the game.
func _hands() -> void:
	_main._options["2d"] = ""
	_main.practice("fighter", "")
	await _is_flat("the hands")
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running")
	var pings: Array = []
	_client.event_received.connect(func(event: Dictionary) -> void:
		if event["kind"] == "ping":
			pings.append(event))
	var centre := t.root.get_visible_rect().size / 2
	var far: float = _view._distance
	_click(MOUSE_BUTTON_WHEEL_UP, centre)
	t.check(_view._distance < far, "the wheel reaches the game")
	_click(MOUSE_BUTTON_MIDDLE, centre)
	t.check(await _until(func() -> bool: return not pings.is_empty()), "a click on the world reaches the server")
	_strike_key(Settings.key("sheet"))
	await _frames(2)
	t.check(_view._hud._sheet.visible, "a key opens a panel")
	_strike_key(Settings.key("sheet"))
	_strike_key(KEY_ESCAPE)
	await _frames(3)
	t.check(_view._hud.menu_open(), "Esc opens the menu of the game")
	var leave: Button
	for button: Button in _view._hud._menu.find_children("*", "Button", true, false):
		if button.text == "Выйти в главное меню":
			leave = button
	_click(MOUSE_BUTTON_LEFT, leave.get_global_rect().get_center())
	await _is_menu("a click on a button of a panel leaves the game")
	t.groups_done += 1
