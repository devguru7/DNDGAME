extends "res://tests/photo.gd"
## Frames of companions in the real game: a bird on the shoulder and at work, the picture
## from its eyes, a rider from behind and from the saddle, the dead getting up.
##   SHOTS=dir xvfb-run … --script res://tests/photo_pets.gd -- do=bird,eyes,ride,saddle,rise,page

const Table := preload("res://core/pets.gd")

var _side := Camera3D.new()


func _cast(id: String, target := 0, aim := Vector3.INF, alt := false, pick := "") -> void:
	var hero: Node = server.sim.actors[1]
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.slots.assign([4, 3, 2])
	var said: String = server.sim.command(1, "spell", {"id": id, "alt": alt, "target": target, "aim": hero.position if aim == Vector3.INF else aim, "yaw": hero.yaw, "pick": pick, "rope": false, "brace": ""})
	if said != "":
		print("%s: %s" % [id, said])


func _aside(from: Vector3, to: Vector3) -> void:
	if not _side.is_inside_tree():
		root.add_child(_side)
	_side.look_at_from_position(from, to)
	_side.current = true
	main._screen._hud.visible = false


func _back() -> void:
	main._screen._camera.current = true
	main._screen._hud.visible = true


func _enter(cls: String, look: String) -> void:
	server = Server.new()
	root.add_child(server)
	var port := 20000 + randi() % 20000
	server.start(port, {"gm": "gm", "hero": "hero"})
	server.sim.guard_attacks = false
	main.join({"address": "127.0.0.1", "port": port, "code": "hero", "cls": cls, "look": look, "origin": options["kin"], "guise": "", "name": "Мирон", "certificate": ""})
	await _wait(0.9)
	server.sim.add_hero(5, "fighter", "Ася", str(C.LOOKS["fighter"][0][0]))
	await _wait(0.4)
	server.sim.game_master("start", {"scene": "yard"})
	server.sim.brains.clear()
	await _wait(0.4)
	_put(1, Vector3(-3, 0, 5.5), Vector3(4, 0, 4.5))
	_put(5, Vector3(-4.6, 0, 8.6), Vector3(4, 0, 4))
	_put(100, Vector3(1.6, 0, 4.2), Vector3(-3, 0, 5))
	main._screen._distance = 4.2


func _run() -> void:
	await process_frame
	main = (load("res://main.gd") as Script).new()
	root.add_child(main)
	await _wait(0.3)
	var shots: PackedStringArray = str(options.get("do", "bird")).split(",")
	var form: String = options.get("form", "owl")
	var cls: String = options["cls"] if options["cls"] != "fighter" else "paladin" if "ride" in shots or "saddle" in shots or "gallop" in shots else "wizard"
	await _enter(cls, options["look"])
	var view: Node = main._screen
	var sim: Node = server.sim
	var hero: Node = sim.actors[1]
	if cls == "wizard":
		hero.studied.assign(["find_familiar", "animate_dead", "web", "sleep"])
		_cast("find_familiar", 0, Vector3.INF, false, form)
	elif cls == "paladin":
		_cast("find_steed", 0, Vector3(-1.2, 0, 7.2), false, options.get("form", "celestial"))
	view._tome.laid.clear() if "laid" in view._tome else null
	await _wait(1.2)
	await _look_at(Vector3(1.6, 1.2, 4.2))
	for shot: String in shots:
		match shot:
			"bird":
				await _wait(0.8)
				await _snap("bird")
				_aside(Vector3(-0.4, 1.9, 6.6), Vector3(-3.0, 1.3, 5.5))
				await _wait(0.3)
				await _snap("bird-side")
				_back()
			"help":
				_cast("find_familiar", 100)
				await _wait(1.6)
				await _snap("help")
				_aside(Vector3(-0.6, 2.2, 7.4), Vector3(1.4, 1.4, 4.2))
				await _wait(0.2)
				await _snap("help-side")
				_back()
			"eyes":
				_cast("find_familiar", 0, Vector3(4.0, 0, 6.0))
				await _wait(2.0)
				_cast("find_familiar", 0, Vector3.INF, true)
				await _wait(0.8)
				await _snap("eyes")
			"ride", "saddle", "gallop":
				var steed: Node = sim.actors[71]
				hero.position = steed.position + Vector3(0, 0, 1.2)
				if hero.mount == 0:
					var said: String = sim.command(1, "use", {})
					if said != "":
						print("use: %s" % said)
				await _wait(1.0)
				view._first = shot == "saddle"
				await _look_at(Vector3(1.6, 1.2, 4.2))
				await _wait(0.4)
				await _snap(shot)
				if shot == "ride":
					_aside(Vector3(1.6, 1.9, 9.6), Vector3(-1.3, 1.2, 6.8))
					await _wait(0.2)
					await _snap("ride-side")
					_aside(Vector3(1.9, 1.7, 5.4), Vector3(-1.3, 1.3, 6.8))
					await _wait(0.2)
					await _snap("ride-front")
					_back()
				view._first = false
			"rise":
				var other: String = sim.game_master("spawn", {"what": "lookout", "place": 0}) # the yard is not won yet
				if other != "":
					print("spawn: %s" % other)
				sim.brains.clear()
				sim.actors[100].hp = 0
				sim.actors[100].dead = true
				_put(100, Vector3(-0.6, 0, 4.9), Vector3(-3, 0, 5))
				await _wait(0.8)
				_cast("animate_dead", 0, Vector3(-0.6, 0, 4.9))
				for i in 4:
					await _wait([0.35, 0.45, 0.5, 1.2][i])
					await _snap("rise%d" % i)
			"dead":
				hero.position = Table.BONES[0] + Vector3(0, 0, 1.6)
				hero.face_towards(Table.BONES[0])
				await _look_at(Table.BONES[0] + Vector3(0, 0.2, 0))
				await _wait(0.3)
				await _snap("bones")
				_cast("animate_dead", 0, Table.BONES[0])
				await _wait(2.4)
				await _snap("bones-up")
			"page":
				view._tome.toggle()
				await _wait(0.3)
				view._tome.panel._choose("find_steed" if cls == "paladin" else "find_familiar")
				await _wait(0.3)
				await _snap("page")
				view._tome.close()
	_side.free()
	quit()
