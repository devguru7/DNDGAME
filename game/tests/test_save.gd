extends RefCounted
## Stage E: saving and restoring. Nothing is forgotten, a damaged file is survived,
## the loaded game continues the same way, and the party gets its bodies back.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Brain := preload("res://sim/brain.gd")
const Mission := preload("res://sim/mission.gd")
const Proposals := preload("res://sim/proposals.gd")
const Save := preload("res://sim/save.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Ports := preload("res://tests/ports.gd")

var t: SceneTree
var _dir := ""
var _clients: Array = []
var _answers: Dictionary = {}


func run(tree: SceneTree) -> void:
	t = tree
	_dir = OS.get_user_data_dir().path_join("saves-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir)
	_fields()
	_files()
	await _continues()
	await _over_sockets()
	_clean()


func _clean() -> void:
	for file: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	DirAccess.remove_absolute(_dir)


## A field added to the simulation has to be listed as saved or as deliberately not.
func _fields() -> void:
	for entry: Array in [["match", Match, Save.MATCH_FIELDS, Save.MATCH_SKIPPED], ["actor", Actor, Save.ACTOR_FIELDS, Save.ACTOR_SKIPPED],
			["brain", Brain, Save.BRAIN_FIELDS, Save.BRAIN_SKIPPED], ["mission", Mission, Save.MISSION_FIELDS, []],
			["proposals", Proposals, Save.PROPOSAL_FIELDS, []]]:
		var declared: Array = []
		for property: Dictionary in (entry[1] as Script).get_script_property_list():
			if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				declared.append(property["name"])
		var listed: Array = entry[2] + entry[3]
		var forgotten := declared.filter(func(name: String) -> bool: return name not in listed)
		var stale := listed.filter(func(name: String) -> bool: return name not in declared)
		t.check(forgotten.is_empty() and stale.is_empty(), "%s: not saved and not skipped %s, listed but gone %s" % [entry[0], forgotten, stale])
	t.groups_done += 1


func _files() -> void:
	var path := _dir.path_join("file.tbsave")
	var data := {"point": Vector3(1.5, 0, -2), "list": [1, 2], "text": "Боря"}
	t.check(Save.read(path).get("error", "") == "Сохранения нет", "no file, a plain answer")
	t.check(Save.write(path, data) == OK and Save.read(path)["data"] == data, "written and read back with types")
	t.check(not FileAccess.file_exists(path + ".tmp"), "no leftover temporary file")
	Save.write(path, {"second": true})
	t.check(Save.read(path + ".bak")["data"] == data, "the previous save stays as a backup")

	var bytes := FileAccess.get_file_as_bytes(path)
	bytes[bytes.size() - 3] ^= 0xFF
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	var found := Save.read(path)
	t.check(found.get("data", {}) == data and found["backup"], "a damaged save falls back to the backup")
	Save.write(path, {"third": true})
	t.check(Save.read(path + ".bak")["data"] == data, "a damaged file never replaces the good backup")
	DirAccess.remove_absolute(path + ".bak")

	for wrong: Array in [["not a save at all\n", "не сохранение"], ["THIRDBELL-SAVE 99 0.9 abc\nxxxx", "другой версии"],
			["THIRDBELL-SAVE 1 0.4 abc\nxxxx", "повреждён"], ["", "повреждён"]]:
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(wrong[0])
		file.close()
		t.check(str(Save.read(path).get("error", "")).contains(wrong[1]), "refused: %s" % wrong[1])
	t.groups_done += 1


func _new_match() -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	var map := sim.get_world_3d().navigation_map
	for i in 200:
		await t.physics_frame
		if not NavigationServer3D.map_get_path(map, C.SPAWN_GUARD, C.SPAWN_FIGHTER, true).is_empty():
			break
	return sim


func _steps(sim: Match, count: int) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for i in count:
		sim.step()
		seen.append_array(sim.take_events())
	return seen


## The finale in full swing: hazards, concentration, a dying hero, an open proposal.
func _busy_match() -> Match:
	var sim: Match = await _new_match()
	var classes := ["fighter", "wizard", "rogue", "priest", "bard"]
	for i in classes.size():
		sim.add_hero(i + 1, classes[i], "Игрок%d" % (i + 1))
	sim.guard_attacks = false # the fight goes on, but the scene stays as arranged
	sim.game_master("start", {"scene": "mission"})
	sim.mission.stage = "gallery"
	for i in classes.size():
		sim.actors[i + 1].position = Map.ring_point(120.0 + i * 25.0)
	sim.game_master("countdown", {})
	_steps(sim, C.BELL_TICKS - C.BEAM_WARNING - C.MINUTE / 2) # a blessing is shorter than the wait for a bell
	sim.command(4, "skill", {"n": 2, "alt": false, "target": 1, "aim": Vector3.ZERO}) # bless
	sim.command(5, "skill", {"n": 1, "alt": false, "target": 4, "aim": Vector3.ZERO}) # a die for the priest
	sim.command(2, "skill", {"n": 3, "alt": false, "target": 0, "aim": Map.ring_point(160.0)}) # ice
	_steps(sim, C.MINUTE / 2 + 10) # the first beam is warned
	sim.command(3, "propose", {"about": "mirror", "text": "Подопру зеркало"})
	sim.hurt(sim.actors[1], 60, false) # dying, with death saves ahead
	sim.actors[3].inspiration = true
	sim.actors[3].hidden = 17
	sim.take_events()
	return sim


func _state_of(sim: Match) -> Dictionary:
	var data := Save.capture(sim)
	for body: Dictionary in data["bodies"]:
		body.erase("brain") # compared below through behaviour
	return data


func _continues() -> void:
	var first: Match = await _busy_match()
	var second: Match = await _new_match()
	second.guard_attacks = false
	t.check(first.actors[1].dying and not first.hazards.is_empty() and first.actors[4].conc.get("kind", "") == "bless",
		"the snapshot is taken in the middle of things")
	var path := _dir.path_join("busy.tbsave")
	Save.write(path, Save.capture(first))
	var epoch := second.epoch
	second.load_state(Save.read(path)["data"])
	var events := second.take_events()
	t.check(second.paused and second.phase == "running" and second.epoch > epoch, "a loaded game waits on pause in a new epoch")
	t.check(events.filter(func(event: Dictionary) -> bool: return event["kind"] in ["finale", "wave", "bell", "phase2"]).is_empty(),
		"loading replays nothing that already happened")
	var a := _state_of(first)
	var b := _state_of(second)
	for part: String in a:
		t.check(a[part] == b[part], "the %s comes back as it was" % part)
	var keeper: Actor = second.actors[second.KEEPER_ID]
	t.check(keeper.max_hp == first.actors[first.KEEPER_ID].max_hp and second.mission.time_left(second.tick) == first.mission.time_left(first.tick),
		"the keeper's health and the clock are kept: %d HP" % keeper.max_hp)
	t.check(second.actors[1].stats["name"] == "Игрок1" and second.actors[4].conc["targets"] == first.actors[4].conc["targets"],
		"names and effect sources are kept")
	t.check(second.brains.size() == first.brains.size() and second.brains[second.KEEPER_ID].wave_at == first.brains[first.KEEPER_ID].wave_at,
		"the monsters remember their timers")

	# The same future: identical dice, deadlines and hazards with the AI held still.
	first.brains.clear()
	second.brains.clear()
	second.game_master("pause", {})
	var outcomes: Array = []
	for sim: Match in [first, second]:
		var rolls: Array = []
		for event: Dictionary in _steps(sim, C.DEATH_SAVE_TICKS * 3):
			if event["kind"] in ["death_save", "beam", "bell", "conc_end", "concentration"]:
				rolls.append([event["kind"], event["tick"], event["data"].get("face", event["data"].get("total", 0))])
		outcomes.append([rolls, sim.actors[1].hp, sim.actors[1].tally, sim.actors[1].dead])
	t.check(outcomes[0] == outcomes[1] and outcomes[0][0].size() >= 3, "the loaded game rolls the same dice at the same ticks: %s / %s" % outcomes)
	first.get_parent().queue_free()
	second.get_parent().queue_free()
	t.groups_done += 1


func _until(condition: Callable, seconds: float = 6.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await t.process_frame
	return condition.call()


func _server(port: int) -> Server:
	var server := Server.new()
	server.save_dir = _dir.path_join("server")
	t.root.add_child(server)
	t.check(server.start(port, {"gm": "master-code", "hero": "hero-code"}) == OK, "save test server starts")
	server.sim.guard_attacks = false
	return server


func _join(port: int, code: String, cls: String = "fighter", hero_name: String = "") -> Client:
	var client := Client.new()
	t.root.add_child(client)
	var answers: Array = []
	_answers[client] = answers
	client.command_answered.connect(func(ok: bool, reason: String) -> void:
		answers.append("" if ok else reason))
	client.start("127.0.0.1", port, code, cls, hero_name)
	_clients.append(client)
	await _until(func() -> bool: return client.seat != -1 and not client.snap.is_empty())
	return client


## Waits until a client has seen the latest pause, load or restart.
func _caught_up(server: Server, client: Client) -> void:
	await _until(func() -> bool:
		return client.snap.get("epoch", 0) == server.sim.epoch and client.snap.get("paused") == server.sim.paused \
			and client.snap.get("ctl", 0) == server.sim.ctl_for(client.seat == 0))


## Sends a command and returns the server's answer: "" means accepted.
func _send(client: Client, kind: String, data: Dictionary = {}) -> String:
	var had: int = _answers[client].size()
	client.send_command(kind, data)
	await _until(func() -> bool: return _answers[client].size() > had)
	return _answers[client][-1] if _answers[client].size() > had else "no answer"


func _close(server: Server) -> void:
	for client: Client in _clients:
		client.queue_free()
	_clients.clear()
	_answers.clear()
	server.queue_free()
	await t.create_timer(0.2).timeout


func _over_sockets() -> void:
	var port := Ports.spare()
	var server := _server(port)
	var gm: Client = await _join(port, "master-code")
	var boris: Client = await _join(port, "hero-code", "fighter", "Боря")
	var anna: Client = await _join(port, "hero-code", "wizard", "Аня")
	t.check(await _send(gm, "save") != "", "a lobby has nothing to save")
	await _send(gm, "start", {"scene": "mission"})
	await _send(gm, "skip")
	server.sim.hurt(server.sim.actors[1], 11, false)
	server.sim.hurt(server.sim.actors[2], 7, false)
	var spot: Vector3 = server.sim.actors[1].position
	t.check(await _send(gm, "save") == "Сначала поставьте паузу", "a manual save is taken on pause")
	await _send(gm, "pause")
	t.check(await _send(boris, "save") == "Это решает мастер" and await _send(boris, "load", {"slot": "manual"}) == "Это решает мастер",
		"heroes neither save nor load")
	t.check(await _send(gm, "save") == "", "the master saves")
	await _until(func() -> bool: return gm.snap["gm"]["saves"].has("manual"))
	var info: Dictionary = gm.snap["gm"]["saves"].get("manual", {})
	t.check(info.get("heroes", "") == "Боря, Аня" and info.get("stage", "") == "yard", "the master sees what was saved: %s" % info)
	t.check(not boris.snap.has("gm"), "heroes never see the saves")
	var stored := FileAccess.get_file_as_bytes(server.save_path("manual")).get_string_from_ascii()
	for secret: String in ["master-code", "hero-code", boris.resume_key, anna.resume_key]:
		t.check(not stored.contains(secret), "no invitation or return key in the file")

	# Play on, then go back: the loaded game replaces what happened since.
	await _send(gm, "pause")
	server.sim.hurt(server.sim.actors[1], 20, false)
	await _send(gm, "pause")
	var epoch: int = server.sim.epoch
	t.check(await _send(gm, "load", {"slot": "manual"}) == "", "the master loads")
	await _caught_up(server, boris)
	await _caught_up(server, gm)
	t.check(server.sim.paused and server.sim.actors[1].hp == 38 and server.sim.actors[2].hp == 25, "health as it was saved")
	t.check(boris.seat == 1 and anna.seat == 2 and boris.snap["epoch"] > epoch, "the connected players keep their heroes")
	t.check(await _send(gm, "load", {"slot": "nothing"}) == "Сохранения нет", "unknown slot")

	# The server is restarted. Players come back in another order, one under another name.
	await _close(server)
	t.check(FileAccess.file_exists(_dir.path_join("server/auto.tbsave")), "closing the game keeps it automatically")
	server = _server(port)
	gm = await _join(port, "master-code")
	await _until(func() -> bool: return gm.snap.get("gm", {}).get("saves", {}).size() == 2)
	t.check(gm.snap["phase"] == "lobby" and gm.snap["gm"]["saves"].size() == 2, "a restarted server offers both saves")
	var guest: Client = await _join(port, "hero-code", "rogue", "Гость")
	anna = await _join(port, "hero-code", "wizard", "Аня")
	t.check(guest.seat == 1 and anna.seat == 2, "they are seated in order of arrival")
	t.check(await _send(gm, "load", {"slot": "manual"}) == "", "loading in the lobby")
	await _until(func() -> bool: return anna.seat == 2 and guest.seat == 3 and guest.snap["phase"] == "running")
	t.check(anna.seat == 2 and server.sim.actors[2].hp == 25 and server.sim.actors[2].stats["name"] == "Аня", "Аня is back in her own body")
	t.check(guest.seat == 3 and server.sim.actors[3].kind == "rogue", "someone new to the game gets a new hero")
	t.check(server.sim.actors[1].hp == 38 and server.sim.actors[1].position.distance_to(spot) < 0.01, "the absent hero waits where they were")
	var stranger: Client = await _join(port, "hero-code", "fighter", "Чужой")
	t.check(stranger.seat == 4 and server.sim.actors[1].stats["name"] == "Боря", "a newcomer of the same class does not take an absent player's body")
	boris = await _join(port, "hero-code", "fighter", "Боря")
	t.check(boris.seat == 1, "a late player claims the waiting body by name")
	await _caught_up(server, gm)
	await _send(gm, "pause")
	await _caught_up(server, boris)
	t.check(await _send(boris, "stand") == "Вы и так на ногах", "commands work after loading")
	var at: Vector3 = server.sim.actors[1].position
	for i in 20:
		boris.send_input(Vector2(0, -1), 0.0, false) # away from the others
		await t.physics_frame
	await t.create_timer(0.2).timeout
	t.check(server.sim.actors[1].position.z < at.z - 0.3, "and so does walking: %.2f -> %.2f" % [at.z, server.sim.actors[1].position.z])

	# Losing the master during the fight keeps the game too.
	server.sim.hurt(server.sim.actors[2], 5, false)
	gm.leave()
	await _until(func() -> bool: return server.sim.paused)
	await t.create_timer(0.2).timeout
	var kept: Dictionary = Save.read(server.save_path("auto"))["data"]
	t.check(int(kept["bodies"][1]["fields"]["hp"]) == 20, "the master's disconnect is saved automatically")

	# And so does the moment before the finale.
	gm = await _join(port, "master-code")
	await _caught_up(server, gm)
	await _send(gm, "pause")
	server.sim.mission.stage = "gallery"
	await _send(gm, "countdown")
	kept = Save.read(server.save_path("auto"))["data"]
	t.check(server.sim.mission.stage == "finale" and kept["mission"]["stage"] == "gallery" and kept["bodies"].size() == 6,
		"the save before the finale holds no keeper yet")
	await _close(server)

	# With every seat spoken for, a newcomer takes over an unclaimed body of their class.
	server = _server(port)
	gm = await _join(port, "master-code")
	await _send(gm, "load", {"slot": "manual"})
	for i in 3:
		await _join(port, "hero-code", "rogue", "Плут%d" % i)
	var heir: Client = await _join(port, "hero-code", "fighter", "Наследник")
	t.check(heir.seat == 1 and server.sim.actors[1].stats["name"] == "Наследник" and server.sim.actors[1].hp == 38,
		"a full party hands the waiting body to the newcomer: seat %d" % heir.seat)
	await _close(server)
	t.groups_done += 1
