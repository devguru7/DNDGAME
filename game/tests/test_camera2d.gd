extends "res://tests/test_view.gd"
## The camera of the flat picture: it goes with the hero, looks aside to where the mouse points, and no pixel trembles meanwhile. Real
## walks in a real window of both sizes, with the server answering; every frame of them is looked at.

const Flat := preload("res://view2d/world2d.gd")
const Camera := preload("res://view2d/camera2d.gd")
const Settings := preload("res://view/settings.gd")

const SIZES := [Vector2i(1366, 768), Vector2i(1920, 1080)]
const KEYS := {Vector2(0, -1): [KEY_W], Vector2(0, 1): [KEY_S], Vector2(-1, 0): [KEY_A], Vector2(1, 0): [KEY_D],
	Vector2(1, -1): [KEY_W, KEY_D], Vector2(-1, 1): [KEY_S, KEY_A], Vector2(1, 1): [KEY_S, KEY_D], Vector2(-1, -1): [KEY_W, KEY_A]}
const YARD := Vector3(-6.47, 0, -3.01) # nothing to run into for some metres around; and not a whole pixel, the two ways differently
const WALK := 0.4 # seconds

var _data := ""
var _probe: Probe


## What the picture is like at the end of every frame, once everybody has moved.
class Probe extends Node:
	var view: Node
	var frames: Array = [] # [the pixel of the window's hero in the picture, where the ground is, the sheet in pixels of the window]

	func _init(game_view: Node) -> void:
		view = game_view
		process_priority = 2

	func _process(_delta: float) -> void:
		var me: Node3D = view.figures.get(view._my_id())
		if me != null:
			# As the engine draws a node that stands there.
			var pixel: Vector2 = (view.world2d.ground.position + Flat.spot(me.position) + Vector2(0.5, 0.5)).floor()
			frames.append([pixel, view.world2d.ground.position, get_viewport().get_final_transform() * view.world2d._sheet.get_global_rect()])


func run(tree: SceneTree) -> void:
	t = tree
	Settings.path = "user://settings-test-camera-%d.cfg" % OS.get_process_id()
	_data = "user://saves-test-camera-%d" % OS.get_process_id()
	var was := t.root.size
	_aside()
	_main = Main.new()
	t.root.add_child(_main)
	_main._options["data"] = ProjectSettings.globalize_path(_data)
	_main._options["2d"] = ""
	await _frames(2)
	for size: Vector2i in SIZES:
		t.root.size = size
		await _enter("fighter")
		await _walks(size)
		await _looks(size)
	await _hands() # in the last window
	await _fate()
	await _master()
	_main.queue_free()
	await _frames(3)
	t.root.size = was
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	if DirAccess.dir_exists_absolute(_data):
		for file in DirAccess.get_files_at(_data):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_data.path_join(file)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_data))


## How far the mouse opens the world, and that the hero never leaves the window for it.
func _aside() -> void:
	t.check(Camera.aside(Vector2.ZERO, Vector2(Flat.PICTURE) / 2) == Vector2.ZERO and Camera.aside(Vector2(30, 30), Vector2(Flat.PICTURE) / 2) == Vector2.ZERO, "the mouse beside the hero moves nothing")
	for size: Vector2i in SIZES:
		var half := Vector2(size) / 2 / Flat.times(size)
		if Camera.rise() != Vector2.ZERO:
			_aside_of_plates(half)
			continue
		for i in 72:
			var way := Vector2.from_angle(TAU * i / 72)
			var edge := way * minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
			var aside := Camera.aside(edge, half)
			var hero := half - aside.abs() # to the edge he is pushed to
			t.check(minf(hero.x, hero.y) >= Flat.METRE * 2.5, "%s: with the mouse at the edge, way %d, the hero is still %s pixels inside" % [size, i, hero])
			t.check(aside.length() > (edge.length() - Flat.METRE * Camera.CALM) * 0.7 and aside.normalized().is_equal_approx(way), "%s: and the world is open further that way" % size)
			t.check((half + aside.abs()).x < Flat.PICTURE.x and (half + aside.abs()).y < Flat.PICTURE.y, "%s: from the very edge of the map the water still goes on, way %d" % [size, i])
		var right := half + Camera.aside(half * Vector2.RIGHT, half)
		var down := half + Camera.aside(half * Vector2.DOWN, half)
		t.check(right.x / Flat.METRE > 22.0 and down.y / Flat.METRE > 11.5, "%s: the player can aim %.1f m to the side and %.1f m up or down" % [size, right.x / Flat.METRE, down.y / Flat.METRE])
	t.groups_done += 1


## The same over the plates of the battle: whatever way the mouse goes to the end of what they leave free, the world is open as far as it was.
func _aside_of_plates(half: Vector2) -> void:
	var room := Camera.room(half)
	t.check(absf(room.get_center().y) < 16.0 and room.get_center().x == 0.0 and room.end.y < half.y, "he stands in the middle of what is free: %s" % room)
	for i in 72:
		var way := Vector2.from_angle(TAU * i / 72)
		var edge := way * Camera._to_edge(room, way)
		var aside := Camera.aside(edge, half)
		var hero := -room.position - aside # from the corner of the window
		t.check(minf(hero.x, hero.y) >= 28.0 and hero.x <= half.x * 2 - 28.0 and hero.y <= half.y * 2 - 48.0, "with the mouse at the edge, way %d, the hero is still seen at %s" % [i, hero])
		t.check(aside.normalized().is_equal_approx(way) and Camera.aside(edge * 3.0, half).is_equal_approx(aside), "and the world is open further that way, and no further beyond the edge")
		t.check(Camera.aside(edge * 0.8, half).length() < aside.length(), "the nearer the edge, the further: way %d" % i)
	var reach := func(way: Vector2) -> float: return (Camera.aside(way * Camera._to_edge(room, way), half).length() + Camera._to_edge(room, way)) / Flat.METRE
	t.check(reach.call(Vector2.RIGHT) > 22.0 and reach.call(Vector2.LEFT) > 22.0 and reach.call(Vector2.UP) > 11.5 and reach.call(Vector2.DOWN) > 10.0,
		"the player can aim %.1f m to the side, %.1f m up and %.1f m down" % [reach.call(Vector2.RIGHT), reach.call(Vector2.UP), reach.call(Vector2.DOWN)])


func _enter(cls: String) -> void:
	_main.practice(cls, "")
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view._predictor.active())
	_view.practice.set_process(false) # the lessons would move the hero and the foes to places of their own
	_probe = Probe.new(_view)
	_view.add_child(_probe)
	for actor: Node in _server.sim.actors.values(): # nobody comes near and pushes him
		actor.order = "hold"
	_mouse(t.root.get_visible_rect().size / 2)


func _mouse(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	t.root.push_input(event, true)


## A place of the window, from -1 to 1 both ways.
func _point(share: Vector2) -> void:
	_mouse(t.root.get_visible_rect().size * (share + Vector2.ONE) / 2)


func _steer(codes: Array, down: bool) -> void:
	for code: Key in codes:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _seconds(time: float) -> void:
	await t.create_timer(time).timeout


## The camera has gone as far aside as it means to.
func _rest() -> void:
	await _frames(2) # right after a timer one of them may end before the camera has looked at the mouse
	var camera: Camera = _view.get_children().filter(func(one: Node) -> bool: return one is Camera)[0]
	camera._aside = camera._goal
	await _frames(1)


func _stand(at: Vector3) -> void:
	var id: int = _client.seat
	_put(id, at, at + Vector3(0, 0, -1))
	_view._yaw = 0.0
	await _until(func() -> bool: return _view.figures[id].position.distance_to(at) < 0.001 and _view._predictor.body.position.distance_to(at) < 0.001)
	await _seconds(0.1)


## Every frame that the probe has seen: whole pixels everywhere. way: the hero went there evenly, and nothing went back.
func _is_steady(name: String, way := Vector2.ZERO, still := true) -> void:
	var frames := _probe.frames
	t.check(frames.size() > 5, "%s: frames were seen: %d" % [name, frames.size()])
	var whole := true
	var times := Flat.times(t.root.size)
	var hero := {}
	var back := 0
	for i in frames.size():
		var ground: Vector2 = frames[i][1]
		var sheet: Rect2 = frames[i][2]
		whole = whole and ground == ground.round() and sheet.position.distance_to(sheet.position.round()) < 0.01 and sheet.size.is_equal_approx(Vector2(Flat.PICTURE * times))
		hero[frames[i][0]] = true
		if i > 0:
			var step: Vector2 = frames[i - 1][1] - ground # of the camera
			for axis in 2:
				if step[axis] != 0.0 and signf(step[axis]) != signf(way[axis]):
					back += 1
	t.check(whole, name + ": the world and the picture lie on whole pixels in every frame")
	if still:
		t.check(hero.size() == 1, "%s: the hero stays at one pixel of the picture: %s" % [name, hero.keys()])
	t.check(back == 0, "%s: the world goes one way only: %d steps back of %d" % [name, back, frames.size()])


func _walks(size: Vector2i) -> void:
	for way: Vector2 in KEYS:
		var share := Vector2.ZERO if way in [Vector2(0, -1), Vector2(1, 1), Vector2(-1, 0)] else Vector2(0.9, -0.6)
		var name := "%s, a walk to %s with the mouse at %s" % [size, way, share]
		await _stand(YARD)
		_point(share)
		await _rest()
		var from: Vector3 = _view.figures[_client.seat].position
		_steer(KEYS[way], true)
		_probe.frames.clear()
		await _seconds(WALK)
		var gone: Vector3 = _view.figures[_client.seat].position - from
		_steer(KEYS[way], false)
		await _seconds(0.1)
		_is_steady(name, way)
		t.check(Vector2(gone.x, gone.z).length() > 1.0 and Vector2(gone.x, gone.z).normalized().distance_to(way.normalized()) < 0.02, "%s: he went there: %s" % [name, gone])
		var last: Vector2 = _probe.frames[-1][1]
		_probe.frames.clear()
		await _seconds(0.1)
		t.check(_probe.frames.all(func(frame: Array) -> bool: return frame[1] == last), name + ": and it all stops with him")
	t.groups_done += 1


## The mouse goes to the edge and stays: the camera goes there without turning back and stays too.
func _looks(size: Vector2i) -> void:
	for share: Vector2 in [Vector2(-1, 1), Vector2(0, -1), Vector2(5, 0)]: # the last one: the pointer has left the window
		var name := "%s, a look to %s" % [size, share]
		await _stand(YARD)
		_point(Vector2.ZERO)
		await _rest()
		var hero: Vector3 = _view.figures[_client.seat].position
		var centre: Vector2 = _probe.frames[-1][0]
		t.check(centre == Vector2(Flat.PICTURE / 2) - Camera.rise(), "%s: he is in the middle, as much above it as the plates ask: %s" % [name, centre])
		_probe.frames.clear()
		_point(share)
		await _seconds(1.3)
		var goal := Camera.aside(Vector2(size) / 2 * share.clamp(-Vector2.ONE, Vector2.ONE) / Flat.times(size) + Camera.rise(), Vector2(size) / 2 / Flat.times(size))
		_is_steady(name, goal, false)
		var moved: Vector2 = centre - _probe.frames[-1][0]
		t.check(moved.distance_to(goal) < 1.5, "%s: the camera is aside by %s pixels, it had to be %s" % [name, moved, goal])
		var last: Vector2 = _probe.frames[-1][1]
		_probe.frames.clear()
		await _seconds(0.1)
		t.check(_probe.frames.all(func(frame: Array) -> bool: return frame[1] == last), name + ": and rests")
		var under: Vector3 = _view.world2d.to_world(t.root.get_visible_rect().size * (share.clamp(-Vector2.ONE, Vector2.ONE) + Vector2.ONE) / 2)
		var far := Vector2(under.x - hero.x, under.z - hero.z).length()
		t.check(far > (11.5 if share.x == 0.0 else 22.0), "%s: what is under the pointer is %.1f m away" % [name, far])
		# Both at once: he walks while the camera still goes aside. The hero then goes over the picture one way and never trembles.
		await _stand(YARD)
		_point(-share)
		await _rest()
		_probe.frames.clear()
		_steer([KEY_D], true)
		_point(share)
		await _seconds(WALK)
		_steer([KEY_D], false)
		await _seconds(0.1)
		var wrong := 0
		for i in range(1, _probe.frames.size()):
			var step: Vector2 = _probe.frames[i][0] - _probe.frames[i - 1][0]
			wrong += int(step.x * share.x > 0.0 or step.y * share.y > 0.0)
		t.check(wrong == 0, "%s on the walk: the hero never goes back in the picture: %d times of %d" % [name, wrong, _probe.frames.size()])
	_point(Vector2.ZERO)
	await _rest()
	t.groups_done += 1


func _strike_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		t.root.push_input(event, true)


## Whose the mouse is: the hero's in the fight, the panels' while one of them is open, and the camera does not follow it there.
func _hands() -> void:
	for panel: String in ["the bag", "the menu", "the chat"]:
		var name := panel
		await _stand(YARD)
		_point(Vector2(0.9, 0))
		await _rest()
		t.check(_view._has_mouse() and _view._controls._captured(), name + ": the mouse is the hero's before")
		var before: Vector2 = _probe.frames[-1][1]
		match panel:
			"the bag":
				_strike_key(Settings.key("bag"))
			"the menu":
				_strike_key(KEY_ESCAPE)
			"the chat":
				_strike_key(Settings.key("chat"))
		await _frames(2)
		t.check(not _view._has_mouse() and (_view._gear.panel.visible or _view._hud.menu_open() or _view._hud.asking()), name + ": it is open and has the mouse")
		_point(Vector2(-0.9, 0.5))
		_probe.frames.clear()
		await _seconds(0.2)
		t.check(_probe.frames.all(func(frame: Array) -> bool: return frame[1] == before), name + ": the picture stays while the mouse is over the panel")
		_strike_key(KEY_ESCAPE)
		await _rest()
		t.check(_view._has_mouse() and _probe.frames[-1][1].x > before.x + 100, name + ": closed, and the camera is where the mouse is")
	# The window lost the keyboard: the first click takes the mouse back and strikes nobody.
	_view.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check(not _view._has_mouse(), "another window has the mouse")
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = t.root.get_visible_rect().size / 2
		t.root.push_input(event, true)
	t.check(_view._has_mouse(), "a click takes it back")
	t.groups_done += 1


## A long way in one step, and a body that the keys do not lead: the picture is with it in the same frame.
func _fate() -> void:
	var id: int = _client.seat
	await _stand(YARD)
	_point(Vector2.ZERO)
	await _rest()
	_probe.frames.clear()
	var there := Map.ring_point(105.0)
	_put(id, there, there + Vector3(0, 0, -1))
	await _until(func() -> bool: return _view.figures[id].position.distance_to(there) < 0.01)
	await _frames(2)
	var places := {}
	for frame: Array in _probe.frames:
		places[frame[1]] = true
	t.check(places.size() == 2 and _probe.frames.all(func(frame: Array) -> bool: return frame[0] == Vector2(Flat.PICTURE / 2) - Camera.rise()), "carried to the gallery, he is in the middle at once: %d places" % places.size())
	await _stand(YARD)
	var hero: Node = _server.sim.actors[id]
	hero.hp = 0
	hero.dead = true
	await _until(func() -> bool: return not _view._predictor.active() and _view.figures[id].data["dead"])
	_probe.frames.clear()
	for i in 10: # dragged: the figure trails after the snapshots
		hero.position.x += 0.3
		await _seconds(0.05)
	await _seconds(0.5)
	_is_steady("a dead hero dragged away", Vector2.RIGHT)
	t.check(_probe.frames[0][1].x - _probe.frames[-1][1].x > 40.0, "the picture went with the dead")
	_probe.frames.clear()
	_point(Vector2(0, -1))
	await _rest()
	t.check(_probe.frames[-1][0].y > Flat.PICTURE.y / 2 + 50, "and the dead may look around")
	t.groups_done += 1


## The keys lead the look of a master, always along the sides of the picture; the mouse is for the panels. In a body he plays as a hero.
func _master() -> void:
	_main.host(Ports.spare())
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.seat >= 0 and not _client.snap.is_empty() and _view._welcomed)
	await _frames(2)
	var middle := func() -> Vector2: return (Vector2(Flat.PICTURE / 2) - _view.world2d.ground.position) / Flat.METRE
	t.check(_view.master and not _view._has_mouse() and middle.call().distance_to(Vector2(_view._gm_focus.x, _view._gm_focus.z)) < 0.1, "the picture is where the master looks: %s" % middle.call())
	_point(Vector2(1, 1))
	await _seconds(0.3)
	t.check(middle.call().distance_to(Vector2(_view._gm_focus.x, _view._gm_focus.z)) < 0.1, "his mouse does not move it")
	var turn := InputEventMouseMotion.new()
	turn.button_mask = MOUSE_BUTTON_MASK_RIGHT
	turn.relative = Vector2(200, 0)
	t.root.push_input(turn, true)
	var from: Vector2 = middle.call()
	_steer([KEY_W], true)
	await _seconds(0.4)
	_steer([KEY_W], false)
	await _frames(1)
	var way: Vector2 = middle.call() - from
	t.check(way.y < -1.5 and way.x == 0.0, "up is up for him: %s" % way)
	_client.send_command("start", {"scene": "yard"})
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view.figures.values().any(_view._is_foe))
	var foe: int = _view.figures.keys().filter(func(id: int) -> bool: return _view._is_foe(_view.figures[id]))[0]
	_client.send_command("take", {"id": foe})
	t.check(await _until(func() -> bool: return _view._body_id == foe and _view.figures.has(foe)), "the master is in a body")
	_point(Vector2.ZERO)
	await _rest()
	var body: Vector3 = _view.figures[foe].position
	t.check(_view._has_mouse() and middle.call().distance_to(Vector2(body.x, body.z) + Camera.rise() / Flat.METRE) < 0.1, "and the picture is with it: %s and %s" % [middle.call(), body])
	_view._controls.release()
	t.check(await _until(func() -> bool: return _view._body_id == 0), "out of the body")
	await _frames(2)
	t.check(not _view._has_mouse() and middle.call().distance_to(Vector2(_view._gm_focus.x, _view._gm_focus.z)) < 0.1, "and back where he looked")
	t.groups_done += 1
