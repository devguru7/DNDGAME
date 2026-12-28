extends SceneTree
## Frames of the flat picture for people to look at: the real yard of a real server, everybody told where to stand and what to do.
##   SHOTS=dir xvfb-run -a -s "-screen 0 1366x768x24" godot --audio-driver Dummy --resolution 1366x768 \
##     --path game --script res://tests/photo2d.gd -- scenes=yard,blow,kin,sea
## Each scene gives <name>.png, the picture itself of 480 by 270 pixels, and <name>-window.png, all of the window.

const Settings := preload("res://view/settings.gd")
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


## The window as it is, whoever's it is.
func _page(shot: String) -> void:
	await _wait(0.5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS").path_join(shot + "-window.png"))


## The main menu, the maker of heroes and the settings over them.
func _scene_menu() -> void:
	load("res://view/menu.gd").last.merge({"name": "Ася", "cls": 1, "kin": "elf"}, true)
	main.show_menu("")
	var menu: Node = main._screen
	await _page("menu")
	for node: Node in menu.get_children():
		if node.has_method("open_page"):
			node.open({"cls": "ranger", "look": "", "kin": "orc", "line": "", "guise": {}, "name": "Мирон", "bio": "Вырос на маяке. Боится тишины."})
			await _page("creator")
			node.open_page("head")
			await _page("creator_head")
			node.cancel()
		elif node.has_method("flatten"):
			node.open()
			await _page("settings")
			node.close()


func _tap(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


## The dice of a blow: tumbling, a common hit with its damage, the best and the worst.
func _scene_die() -> void:
	await _yard("fighter")
	_put(main.client.seat, Vector3(-2, 0, 4.6), Vector3(9, 0, 4.6))
	_put(FOE, Vector3(-0.55, 0, 4.6), Vector3(-9, 0, 4.6))
	await _wait(1.0)
	for row: Array in [["die_roll", 14, true, false, 0.1], ["die", 14, true, false, 0.5], ["die_crit", 20, true, false, 0.5], ["die_fail", 1, false, false, 0.5], ["die_foe", 17, true, true, 0.5]]:
		view._throws(main.client.seat if not row[3] else FOE, {"face": row[1], "hit": row[2], "target": main.client.seat if row[3] else FOE, "faces": [7, 3] if row[2] else [], "sides": 8})
		view._float_text(FOE, "-14", Color(1.0, 0.35, 0.3))
		await _wait(0.1)
		view._die.passed = row[4]
		view._die.set_process(false)
		view._die.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		await _snap(row[0])
		view._die.set_process(true)
		await _wait(1.4)


## The windows of a hero in the game: the bag, the chat, the pause, the book on its two pages and as it is read.
func _scene_windows() -> void:
	await _yard("wizard", "gnome:forest")
	for row: Array in [["bag", "bag"], ["chat", "chat"], ["pause", ""], ["spread", "book"]]:
		_tap(KEY_ESCAPE if row[1] == "" else Settings.key(row[1]))
		await _page(row[0])
		_tap(KEY_ESCAPE)
		await _wait(0.3)
	view._living.bookmark(1)
	await _page("book")
	await _yard("fighter")
	_put(main.client.seat, Vector3(-2, 0, 4.6), Vector3(9, 0, 4.6))
	_put(FOE, Vector3(-0.55, 0, 4.6), Vector3(-9, 0, 4.6))
	await _wait(0.5)
	await _point(Vector2(1.3, 0))
	view._controls.strike()
	await _page("ring")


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


## The battle screen: who has spent what, with something befallen him and a button under the mouse.
func _scene_screen() -> void:
	for kind: String in ["fighter", "wizard"]:
		await _yard(kind)
		await _wait(0.6)
		Settings.put("schooled", true)
		var sim: Node = server.sim
		var me: Node = sim.actors[1]
		me.hp = int(me.max_hp * 0.7)
		me.temp_hp = 5
		if me.slots[2] > 0:
			me.slots[2] -= 1
		sim.command(1, "skill", {"n": 2 if kind != "wizard" else 3, "alt": false, "target": 1, "aim": me.position + Vector3(3, 0, 0), "yaw": me.yaw})
		await _wait(1.0)
		var deeds: Control = view._hud.screen.deeds
		if deeds.spots.size() > 2:
			await _over(deeds.position + (deeds.spots[2]["at"] as Rect2).get_center())
		await _snap("screen_" + kind)
		if kind == "fighter":
			view._hud.keys.toggle(view)
			await _wait(0.2)
			await _snap("keys")


## The mouse goes to this place of the window.
func _over(at: Vector2) -> void:
	for i in 10:
		var event := InputEventMouseMotion.new()
		event.position = at
		event.global_position = at
		root.push_input(event, true)
		await process_frame


## What the spells and the blows look like: the fireball on its place, a wave of thunder, a web with a fog beside it, a hit and its element.
func _scene_effects() -> void:
	await _yard("wizard")
	var me: int = main.client.seat
	_put(me, Vector3(-7, 0, 4.6), Vector3(9, 0, 4.6))
	_put(FOE, Vector3(0, 0, 3.6), Vector3(-9, 0, 4.6))
	await _wait(1.0)
	var at := Vector3(-0.6, 0, 3.6)
	for row: Array in [["fireball_flies", 0.1], ["fireball_opens", 0.0], ["fireball", 0.25], ["fireball_ends", 0.5]]:
		view.effects.playing.clear()
		view.flights.flying.clear()
		view._on_event({"kind": "fireball", "tick": server.sim.tick, "data": {"actor": me, "from": view.figures[me].position + Vector3(0, 1.4, 0), "at": at, "total": 28, "dc": 15, "element": "fire", "quiet": false}})
		view.flights._process(row[1] if row[0] == "fireball_flies" else 1.0)
		await _still(row[0], row[1])
	for spell: String in ["thunderwave", "lightning_bolt", "burning_hands", "shatter"]:
		view.effects.playing.clear()
		view._on_event({"kind": "grimoire", "tick": server.sim.tick, "data": {"actor": me, "spell": spell, "circle": 3, "from": view.figures[me].position + Vector3(0, 1.4, 0), "at": view.figures[me].position + Vector3(0, 1.4, 0) if spell != "shatter" else at, "dir": Vector3(1, 0, 0), "dc": 15, "targets": [], "rows": []}})
		await _still("fx_" + spell, 0.2)
	var place := 0
	for id: String in ["web", "fog_cloud", "grease", "silence", "sleet_storm"]:
		server.sim.Grimoire._hold(server.sim, server.sim.actors[me], id, 2, [], {"at": Vector3(-9 + 5 * place, 0, 0.5 + 4 * (place % 2)), "dir": Vector3(1, 0, 0)})
		server.sim.actors[me].conc = {}
		place += 1
	server.sim.Ailments.afflict(server.sim, server.sim.actors[FOE], "poisoned", me, 900)
	server.sim.Ailments.afflict(server.sim, server.sim.actors[me], "stunned", me, 900)
	await _wait(0.7)
	view.effects.playing = view.effects.playing.filter(func(one: Dictionary) -> bool: return one["stays"])
	view.effects.over(me, "shield")
	view.effects.over(FOE, "steel_hit")
	await _still("fx_floor", 0.12)


## The picture so many seconds after what has just begun.
func _still(shot: String, gone: float) -> void:
	view.effects.set_process(false)
	for one: Dictionary in view.effects.playing:
		one["gone"] = gone
	view.effects.queue_redraw()
	view.effects._low.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	await _snap(shot)
	view.effects.set_process(true)


## Not a picture but a measure: what a frame costs with five heroes, every foe there is twice and everything bursting, with the effects, with "fewer" and without
## them. Nothing else may run on the machine; without a card the picture is drawn by the processor, so only the difference says something.
func _scene_speed() -> void:
	await _yard("fighter")
	var number := 200
	for kind: String in ["wizard", "priest", "rogue"]:
		server.sim.add_hero(number, kind, "Проба")
		_put(number, Vector3(-6 + number % 5, 0, 5), Vector3(9, 0, 4.6))
		number += 1
	for kind: String in C.MONSTERS.keys() + C.MONSTERS.keys():
		server.sim._spawn_monster(number, kind, Vector3(-7 + number % 9 * 1.5, 0, 1 + number % 4), Vector3.ZERO)
		server.sim.actors[number].order = "hold"
		number += 1
	server.sim.brains.clear()
	for id: int in server.sim.actors:
		server.sim.Ailments.afflict(server.sim, server.sim.actors[id], "poisoned", 0, 9000)
	await _wait(1.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var many := 150 if DisplayServer.get_name() == "headless" else 40 # drawn without a card one takes a whole second
	for turn in 2 if many > 100 else 1:
		for way: String in ["effects", "fewer", "none"]:
			view.effects.playing.clear()
			load("res://view/settings.gd").put("fewer", way == "fewer")
			view.effects.set_process(way != "none")
			view.effects.queue_redraw()
			view.effects._low.queue_redraw()
			await _wait(0.5)
			var times := []
			for i in many:
				if way != "none" and i % 6 == 0:
					view._on_event({"kind": "fireball", "tick": server.sim.tick, "data": {"actor": main.client.seat, "from": Vector3(-7, 1.4, 4), "at": Vector3(-1 + i % 5, 0, 3), "total": 28, "dc": 15, "element": ["fire", "cold", "acid"][i % 3], "quiet": false}})
				var from := Time.get_ticks_usec()
				await process_frame
				times.append((Time.get_ticks_usec() - from) / 1000.0)
			times.sort()
			print("SPEED %s: middle %.1f ms, 95 of 100 under %.1f ms, %d strips, %d bodies" % [way, times[many / 2], times[many * 95 / 100], view.effects.playing.size(), view.figures.size()])
	load("res://view/settings.gd").put("fewer", false)
