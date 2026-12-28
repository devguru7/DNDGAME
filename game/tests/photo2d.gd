extends SceneTree
## Frames of the flat picture for people to look at: the real yard of a real server, everybody told where to stand and what to do.
##   SHOTS=dir xvfb-run -a -s "-screen 0 1366x768x24" godot --audio-driver Dummy --resolution 1366x768 \
##     --path game --script res://tests/photo2d.gd -- scenes=yard,blow,kin,sea
## Each scene gives <name>.png, the picture itself of 480 by 270 pixels, and <name>-window.png, all of the window.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Pets := preload("res://sim/pets.gd")

const FOE := 100

var main: Node
var view: Node
var server: Node


func _initialize() -> void:
	_run()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _snap(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("SHOTS")
	view.world2d._picture.get_texture().get_image().save_png(folder.path_join(shot + ".png"))
	root.get_texture().get_image().save_png(folder.path_join(shot + "-window.png"))


func _put(id: int, at: Vector3, towards: Vector3) -> void:
	var actor: Node = server.sim.actors[id]
	actor.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	actor.face_towards(towards)


## The mouse goes to this place of the picture around the hero, in metres.
func _point(at: Vector2) -> void:
	for i in 40: # the camera goes after it
		var event := InputEventMouseMotion.new()
		event.position = view.world2d._sheet.position + (view.world2d.ground.position + view.figures[view._my_id()].token.middle() + at * 16.0) * view.world2d._zoom()
		event.global_position = event.position
		root.push_input(event, true)
		await process_frame


func _yard(kind: String, blood := "") -> void:
	main.practice(kind, "", blood)
	view = main._screen
	server = main.server
	while main.client.snap.get("phase", "") != "running" or not view._predictor.active():
		await process_frame
	view.practice.set_process(false)
	view.practice.set_physics_process(false)
	server.sim.brains.clear()
	server.sim.combat = "new"
	for actor: Node in server.sim.actors.values():
		actor.order = "hold"
		if actor.is_foe() and actor.position.x < 100.0:
			actor.max_hp = 99
			actor.hp = 99


func _run() -> void:
	await process_frame
	main = (load("res://main.gd") as Script).new()
	root.add_child(main)
	main._options["data"] = ProjectSettings.globalize_path("user://photo2d")
	main._options["2d"] = ""
	await _wait(0.3)
	var scenes := "yard,blow,kin"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("scenes="):
			scenes = argument.trim_prefix("scenes=")
	for scene in scenes.split(","):
		await call("_scene_" + scene)
	quit(0)


## All the classes and the foes at once.
func _scene_yard() -> void:
	await _yard("fighter")
	var number := 20
	for kind: String in C.HEROES:
		if kind != "fighter":
			server.sim.add_hero(number, kind, "")
			_put(number, Vector3(-9.0 + (number - 20) % 6 * 2.4, 0, -5.8 + (number - 20) / 6 * 2.8), Vector3(9, 0, 1))
			number += 1
	server.sim._spawn_monster(101, "lookout", Vector3(6.5, 0, -5.2), Vector3.ZERO)
	server.sim._spawn_monster(102, "keeper", Vector3(6.5, 0, -1.2), Vector3.ZERO)
	server.sim.brains.clear()
	_put(main.client.seat, Vector3(0.6, 0, -0.2), Vector3(9, 0, -0.2))
	_put(FOE, Vector3(3.4, 0, -0.2), Vector3(-9, 0, -0.2))
	for id: int in [101, 102]:
		server.sim.actors[id].face_towards(Vector3(-9, 0, 2))
	await _wait(1.0)
	await _point(Vector2(2.5, -0.5))
	await _wait(0.6)
	await _snap("yard")


## A sword that has just met a guard.
func _scene_blow() -> void:
	await _yard("fighter")
	_put(main.client.seat, Vector3(-2, 0, 4.6), Vector3(9, 0, 4.6))
	_put(FOE, Vector3(-0.55, 0, 4.6), Vector3(-9, 0, 4.6))
	await _wait(1.0)
	await _point(Vector2(1.3, 0))
	var struck := [false]
	main.client.event_received.connect(func(event: Dictionary) -> void: struck[0] = struck[0] or event["kind"] == "attack")
	view.client.send_command("attack", {"target": FOE, "aim": server.sim.actors[FOE].position + Vector3(0, 1, 0), "stroke": "left"})
	view.figures[main.client.seat].swing("", "left")
	while not struck[0]:
		await process_frame
	for i in 9:
		await _snap("blow%d" % i)
		await process_frame


## The nine kinds of people side by side, in four classes.
func _scene_kin() -> void:
	await _yard("fighter")
	_put(FOE, Vector3(20, 0, -12), Vector3.ZERO)
	var number := 20
	for kind: String in ["fighter", "barbarian", "monk", "wizard"]:
		var column := 0
		for blood: String in ["", "elf:wood", "dwarf", "gnome:forest", "goliath:hill", "halfling", "orc", "tiefling:infernal", "dragonborn:red"]:
			server.sim.add_hero(number, kind, "", "", blood)
			_put(number, Vector3(-9.4 + column * 1.9, 0, [-7.0, -4.6, -2.2, 3.6][(number - 20) / 9]), Vector3(20, 0, 0)) # the crates are between
			column += 1
			number += 1
	_put(main.client.seat, Vector3(4.4, 0, -0.1), Vector3(-9, 0, -0.1))
	await _wait(1.0)
	await _point(Vector2(-7, -4))
	await _wait(0.6)
	await _snap("kin")


## Those who follow a hero, the beasts of a druid, the foes with what they strike with.
func _scene_beasts() -> void:
	await _yard("druid")
	var sim: Node = server.sim
	var at := Vector3(-9.4, 0, -7)
	for pet: Array in [["hound", ""], ["zombie", ""], ["skeleton", ""], ["familiar", "owl"], ["familiar", "raven"], ["familiar", "hawk"], ["familiar", "cat"], ["familiar", "rat"], ["steed", "celestial"], ["steed", "fey"], ["steed", "fiend"]]:
		_put(Pets.make(sim, sim.actors[main.client.seat], pet[0], pet[1], 2, 400 + int(at.x * 10)).id, at, Vector3(20, 0, at.z))
		at = Vector3(at.x + 1.6, 0, at.z) if at.x < -2 else Vector3(-9.4, 0, at.z + 2.2)
	for beast: String in ["wolf", "bear", "cat"]:
		sim.add_hero(20 + at.x as int, "druid", "")
		sim.actors[20 + at.x as int].wear(beast)
		sim.actors[20 + at.x as int].form_until = sim.tick + 99999
		_put(20 + at.x as int, at, Vector3(20, 0, at.z))
		at.x += 1.6
	for foe: Array in [["guard", 100], ["keeper", 102], ["lookout", 101]]:
		if sim.actors.has(foe[1]):
			_put(foe[1], Vector3(2 + 2 * (foe[1] - 100), 0, -6), Vector3(-9, 0, -6))
	_put(main.client.seat, Vector3(4.4, 0, -0.1), Vector3(-9, 0, -0.1))
	await _wait(1.0)
	await _point(Vector2(-7, -4))
	await _wait(0.6)
	await _snap("beasts")


## In the saddle, and the keeper with his anchor.
func _scene_rider() -> void:
	await _yard("paladin")
	var sim: Node = server.sim
	var hero: Node = sim.actors[main.client.seat]
	_put(hero.id, Vector3(-6, 0, 0), Vector3(9, 0, 0))
	var steed: Node = Pets.make(sim, hero, "steed", "celestial")
	_put(steed.id, Vector3(-5, 0, 0), Vector3(9, 0, 0))
	await _wait(0.5)
	steed.rider = hero.id
	hero.mount = steed.id
	hero.position = steed.position
	hero.measure()
	sim._spawn_monster(sim.KEEPER_ID, "keeper", Vector3(-1, 0, 0), Vector3(-9, 0, 0))
	sim._spawn_monster(105, "keeper", Vector3(3, 0, 0), Vector3(9, 0, 0))
	for id: int in [sim.KEEPER_ID, 105]:
		sim.minds.erase(id)
	sim.brains.clear()
	await _point(Vector2(5, 0))
	sim.Threats.start_swing(sim, sim.actors[105], hero)
	await _wait(0.6)
	await _snap("rider")


## The pier and the water.
func _scene_sea() -> void:
	await _yard("rogue")
	_put(main.client.seat, Vector3(-18, 0, 1), Vector3(9, 0, 1))
	await _wait(1.0)
	await _point(Vector2(3, 0))
	await _wait(0.6)
	await _snap("sea")
