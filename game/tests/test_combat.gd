extends "res://tests/test_save.gd"
## Which way of fighting a room plays: who may choose it and when, what a save says about it,
## and that no client can talk the server into another one. The master's window is in test_window.

const Combat := preload("res://core/combat.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_dir = OS.get_user_data_dir().path_join("combat-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir)
	await _choice()
	await _room()
	_clean()


## What a build before the switch wrote: the same file without the field.
func _older(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	t.check(out["match"].has("combat"), "a new file names the way of fighting")
	out["match"].erase("combat")
	return out


func _choice() -> void:
	var sim: Match = await _new_match()
	sim.guard_attacks = false
	sim.add_hero(1, "fighter", "Боря")
	sim.take_events()
	t.check(sim.combat == Combat.OLD and sim.snapshot(false, 1)["combat"] == Combat.OLD, "a room begins with the old way")
	t.check(sim.game_master("combat", {"value": "best"}) == "Неизвестный вид боя" and sim.game_master("combat", {}) != "" and sim.combat == Combat.OLD, "only the ways of the table exist")
	t.check(sim.game_master("combat", {"value": Combat.NEW}) == "" and sim.combat == Combat.NEW, "the master picks the new one in the room")
	var told := sim.take_events().filter(func(event: Dictionary) -> bool: return event["kind"] == "combat")
	t.check(told.size() == 1 and told[0]["data"]["value"] == Combat.NEW and not told[0].has("only"), "and the whole table hears it once: %s" % [told])
	sim.game_master("combat", {"value": Combat.NEW})
	t.check(sim.take_events().is_empty(), "the same choice again is no news")
	for scene: String in ["mission", "yard"]:
		sim.game_master("lobby", {})
		t.check(sim.combat == Combat.NEW, "the way back to the room keeps the choice")
		sim.game_master("start", {"scene": scene})
		for during: String in ["", "pause"]:
			if during != "":
				sim.game_master(during, {})
			t.check(sim.game_master("combat", {"value": Combat.OLD}) == "Вид боя выбирают в комнате, до начала сцены" and sim.combat == Combat.NEW,
				"%s: no change once the scene has begun, %s" % [scene, "on pause either" if during != "" else "in the middle"])
	sim.game_master("pause", {})
	sim.finish("victory")
	t.check(sim.phase == "ended" and sim.game_master("combat", {"value": Combat.OLD}) != "" and sim.combat == Combat.NEW, "nor over the result")
	sim.game_master("replay", {})
	t.check(sim.phase == "running" and sim.combat == Combat.NEW, "a replay is fought the same way")

	# Files: the new one says which way, the older one means the old way whatever the room had chosen.
	var path := _dir.path_join("new.tbsave")
	Save.write(path, Save.capture(sim))
	t.check(Save.describe(path)["combat"] == Combat.NEW, "the master sees the way before loading")
	var data: Dictionary = Save.read(path)["data"]
	var other: Match = await _new_match()
	other.load_state(data)
	t.check(other.combat == Combat.NEW and other.snapshot(false, 1)["combat"] == Combat.NEW, "a game of the new way comes back as one")
	other.load_state(_older(data))
	t.check(other.phase == "running" and other.combat == Combat.OLD and other.actors[1].stats["name"] == "Боря", "an older file opens as the old way, even over a game of the new one")
	Save.write(path, _older(data))
	t.check(Save.describe(path)["combat"] == Combat.OLD, "and the master is told so")
	data["match"]["combat"] = "gone"
	other.load_state(data)
	t.check(other.combat == Combat.OLD, "a way this build does not know is the old one")

	# The finale tried again from its checkpoint.
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	sim.mission.stage = "gallery"
	sim.game_master("countdown", {})
	t.check(sim.game_master("checkpoint", {}) == "" and sim.combat == Combat.NEW, "so is the finale from its checkpoint")
	for one: Match in [sim, other]:
		one.get_parent().queue_free()
	t.groups_done += 1


## Over real sockets, as on a dedicated server: the master is a client like the others.
func _room() -> void:
	var port := 20000 + randi() % 20000
	var server := _server(port)
	var boris: Client = await _join(port, "hero-code", "fighter", "Боря")
	t.check(boris.snap["combat"] == Combat.OLD, "a server without a master waits with the old way")
	var gm: Client = await _join(port, "master-code")
	t.check(await _send(boris, "combat", {"value": Combat.NEW}) == "Это решает мастер", "a hero does not choose")
	for wrong: Dictionary in [{"value": 1}, {"value": Combat.NEW, "seat": 0}]:
		t.check(await _send(gm, "combat", wrong) == "Неверные данные команды", "a malformed choice is refused: %s" % wrong)
	t.check(await _send(gm, "start", {"scene": "yard", "combat": Combat.NEW}) == "Неверные данные команды" and server.sim.phase == "lobby" and server.sim.combat == Combat.OLD, "nor does it come in with another command")
	t.check(await _send(gm, "combat", {"value": Combat.NEW}) == "", "the master does")
	t.check(await _until(func() -> bool: return boris.snap["combat"] == Combat.NEW and gm.snap["combat"] == Combat.NEW), "everybody sees which")
	var anna: Client = await _join(port, "hero-code", "wizard", "Аня")
	t.check(anna.snap["combat"] == Combat.NEW, "a latecomer too")
	await _send(gm, "start", {"scene": "yard"})
	t.check(await _send(gm, "combat", {"value": Combat.OLD}) != "" and server.sim.combat == Combat.NEW, "after the start nobody changes it")
	await _send(gm, "pause")
	t.check(await _send(gm, "save") == "", "the game is saved")
	await _close(server)

	# Restarted, the server is a fresh room; the file brings its own way.
	server = _server(port)
	gm = await _join(port, "master-code")
	boris = await _join(port, "hero-code", "fighter", "Боря")
	t.check(gm.snap["combat"] == Combat.OLD and gm.snap["gm"]["saves"]["manual"]["combat"] == Combat.NEW, "a restarted room is of the old way, its save of the new one")
	t.check(await _send(gm, "load", {"slot": "manual"}) == "", "the master loads it")
	t.check(await _until(func() -> bool: return boris.snap["phase"] == "running" and boris.snap["combat"] == Combat.NEW), "and the players see the way of the save")

	# The file of an older build, over a room that had chosen the new way.
	var path: String = server.save_path("manual")
	Save.write(path, _older(Save.read(path)["data"]))
	t.check(await _send(gm, "load", {"slot": "manual"}) == "", "a file of an older build loads")
	t.check(await _until(func() -> bool: return boris.snap["combat"] == Combat.OLD and boris.snap["phase"] == "running"), "and is played the old way")
	await _close(server)
	t.groups_done += 1
