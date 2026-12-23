extends SceneTree
## A whole session played through ordinary client connections against a running server:
## godot --headless --path game --script res://tests/party.gd -- --part=1 --data=DIR
## Part 1: lobby, pier, courtyard fight, gallery, manual save. Part 2 (after the server
## was restarted): rejoin, load, finale to the mirror ending, replay and back to the lobby.
## Invitations are read from the server's data folder; nothing secret is printed.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Client := preload("res://net/client.gd")
const Invite := preload("res://net/invite.gd")

const PARTY := [["Боря", "fighter"], ["Аня", "wizard"], ["Вера", "priest"], ["Глеб", "rogue"], ["Даша", "fighter"]]
const TO_GALLERY := [Vector3(-13, 0, 0), Vector3(-9, 0, 0), Vector3(-5, 0, 3), Vector3(5, 0, 2.5), Vector3(11, 0, 0), Vector3(19.5, 4, 0)]

var options := {}
var gm: Client
var heroes: Dictionary = {} # name -> Client
var routes: Dictionary = {} # name -> remaining waypoints
var progress: Dictionary = {} # name -> [best distance, since msec, detour until]
var events: Array = []
var answers: Array = []
var steps := 0
var failed := false
var healed := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() > 1 else ""
	_run()


func _fail(message: String) -> void:
	failed = true
	print("PARTY FAIL ", message)
	quit(1)


func step(name: String, ok: bool) -> bool:
	steps += 1
	print("PARTY %s %s" % ["ok  " if ok else "FAIL", name])
	if not ok:
		_fail(name)
	return ok


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Steers everyone with a route while waiting, one input per physics frame.
func _until(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		_drive()
		await physics_frame
		await process_frame
	return condition.call()


func _me(name: String) -> Dictionary:
	var client: Client = heroes[name]
	for actor: Dictionary in client.snap.get("actors", []):
		if actor["id"] == client.seat:
			return actor
	return {}


func _actors() -> Array:
	return gm.snap.get("actors", [])


func _foes() -> Array:
	return _actors().filter(func(a: Dictionary) -> bool: return C.MONSTERS.has(a["kind"]) and not a["dead"] and not a["captured"])


func _drive() -> void:
	var now := Time.get_ticks_msec()
	for name: String in routes.keys():
		var me := _me(name)
		var route: Array = routes[name]
		if me.is_empty() or route.is_empty():
			var stops: int = progress.get("stop " + name, 0)
			heroes[name].send_input(Vector2.ZERO, 0.0, false)
			progress["stop " + name] = stops + 1
			if stops >= 5: # said several times, as a real client does: one packet may be lost
				progress.erase("stop " + name)
				routes.erase(name)
			continue
		if me["prone"] and not me["dead"] and me["hp"] > 0:
			heroes[name].send_command("stand")
		var to := Vector2(route[0].x - me["pos"].x, route[0].z - me["pos"].z)
		if to.length() < 0.45:
			route.pop_front()
			progress.erase(name)
			continue
		var track: Array = progress.get_or_add(name, [to.length(), now, 0, 1.0])
		if to.length() < float(track[0]) - 0.3:
			track[0] = to.length()
			track[1] = now
		elif now - int(track[1]) > 900: # someone is in the way: step around
			track[1] = now
			track[2] = now + 450
			track[3] = -float(track[3])
		var direction := to.normalized()
		if now < int(track[2]):
			direction = direction.rotated(PI / 2 * float(track[3]))
		# What the script sees is a fifth of a second old on a bad network, and it has no
		# prediction: running up to the last point would carry the hero past it.
		heroes[name].send_input(direction, atan2(-direction.x, -direction.y), route.size() > 1 or to.length() > 2.5)


func _walk(name: String, points: Array, seconds: float = 40.0) -> bool:
	routes[name] = points.duplicate()
	progress.erase(name)
	return await _until(func() -> bool: return not routes.has(name), seconds)


func _invite(file: String) -> Dictionary:
	return Invite.decode(FileAccess.get_file_as_string(str(options["data"]).path_join(file)).strip_edges())


func _connect(file: String, hero_name: String, cls: String) -> Client:
	var target := _invite(file)
	if options.has("port"): # through the bad-network relay
		target["p"] = int(options["port"])
		target["port"] = int(options["port"])
	var client := Client.new()
	root.add_child(client)
	client.failed.connect(func(reason: String) -> void: print("PARTY connection: ", reason))
	client.start(str(target["address"]), int(target["port"]), str(target["code"]), cls, hero_name,
		Invite.client_options(target["certificate"], C.TLS_NAME))
	await _until(func() -> bool: return client._done or (client.seat != -1 and not client.snap.is_empty()), 25.0)
	return client


func _join_all(order: Array) -> bool:
	gm = await _connect("invite-master.txt", "", "fighter")
	gm.event_received.connect(func(event: Dictionary) -> void: events.append(event))
	gm.command_answered.connect(func(ok: bool, reason: String) -> void: answers.append("" if ok else reason))
	for index: int in order:
		heroes[PARTY[index][0]] = await _connect("invite-heroes.txt", PARTY[index][0], PARTY[index][1])
	return gm.seat == 0 and heroes.values().all(func(c: Client) -> bool: return c.seat > 0)


## The master's command and the server's answer: "" means accepted.
func _gm(kind: String, data: Dictionary = {}) -> String:
	var had := answers.size()
	gm.send_command(kind, data)
	await _until(func() -> bool: return answers.size() > had, 5.0)
	return answers[-1] if answers.size() > had else "no answer"


func _seen(kind: String) -> Array:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


## This checks connections and saves, not balance: the dead cannot be brought back, so the
## master heals anyone below half before the dice can kill them.
func _keep_alive() -> void:
	for actor: Dictionary in _actors():
		if not C.MONSTERS.has(actor["kind"]) and not actor["dead"] and actor["hp"] * 2 < actor["max_hp"]:
			healed += 1
			await _gm("adjust", {"id": actor["id"], "delta": actor["max_hp"] - actor["hp"], "reason": "проверка партии"})


## Everyone who can act swings, shoots or casts at the nearest foe.
func _fight() -> void:
	for name: String in heroes:
		var me := _me(name)
		if me.is_empty() or me["dead"] or me["hp"] <= 0:
			continue
		var best: Dictionary = {}
		for foe: Dictionary in _foes():
			if best.is_empty() or me["pos"].distance_to(foe["pos"]) < me["pos"].distance_to(best["pos"]):
				best = foe
		if best.is_empty():
			return
		var reach: float = 1.4 if me["kind"] == "fighter" else 9.0
		if me["pos"].distance_to(best["pos"]) > reach:
			routes[name] = [best["pos"]]
		else:
			routes.erase(name)
			var to: Vector3 = best["pos"] - me["pos"]
			heroes[name].send_input(Vector2.ZERO, atan2(-to.x, -to.z), false)
		heroes[name].send_command("attack", {"target": best["id"], "rope": false, "brace": "", "aim": best["pos"] + Vector3(0, 1, 0)})


func _table() -> Dictionary:
	var table := {}
	for actor: Dictionary in _actors():
		var at: Vector3 = actor["pos"]
		table[str(actor["id"])] = [actor["name"], actor["kind"], actor["hp"], actor["dead"], snappedf(at.x, 0.01), snappedf(at.z, 0.01)]
	return table


func _run() -> void:
	await process_frame
	if str(options.get("part", "1")) == "1":
		await _first_part()
	else:
		await _second_part()
	for client: Client in heroes.values() + [gm]:
		client.leave()
	if failed: # an early return must never look like a success
		quit(1)
		return
	print("PARTY PASS part=%s steps=%d" % [options.get("part", "1"), steps])
	quit(0)


func _first_part() -> void:
	if not step("master and five heroes connect over DTLS", await _join_all([0, 1, 2, 3, 4])):
		return
	for client: Client in heroes.values():
		client.send_command("ready", {"value": true})
	await _until(func() -> bool: return gm.snap["roster"].filter(func(p: Dictionary) -> bool: return p["ready"]).size() == 5, 6.0)
	step("five are ready in the lobby", gm.snap["roster"].filter(func(p: Dictionary) -> bool: return p["ready"]).size() == 5)
	step("the mission starts", await _gm("start", {"scene": "mission"}) == "")

	await _walk("Глеб", [Vector3(-17.0, 0, -1.6)])
	heroes["Глеб"].send_command("try", {"id": "crest"})
	step("the master is asked about the lens", await _until(func() -> bool: return not gm.snap["proposals"].is_empty() and gm.snap["proposals"][0].get("sit", "") == "crest", 8.0))
	step("and lets it be found", await _gm("allow", {"pid": gm.snap["proposals"][0]["id"], "win": "plan", "note": ""}) == "")
	step("the note is in the journal of the one who looked", await _until(func() -> bool: return not gm.snap["mission"]["clues"].is_empty() and not heroes["Глеб"].snap["mission"]["clues"].is_empty(), 5.0))

	for name: String in heroes:
		routes[name] = [Vector3(-13, 0, 0), Vector3(-9, 0, 0)]
	await _until(func() -> bool: return routes.is_empty(), 30.0)
	step("the party enters the courtyard", gm.snap["mission"]["stage"] == "yard")
	var started := Time.get_ticks_msec()
	var next := 0
	while not _foes().is_empty() and Time.get_ticks_msec() - started < 90000:
		if Time.get_ticks_msec() > next:
			next = Time.get_ticks_msec() + 700
			await _keep_alive()
			_fight()
		await _until(func() -> bool: return false, 0.1)
	routes.clear()
	var helped := 0
	for foe: Dictionary in _foes(): # if the dice were against them
		helped += 1
		await _gm("adjust", {"id": foe["id"], "delta": -100, "reason": "проверка партии"})
	step("the courtyard is cleared (%d foes removed and %d heals by the master)" % [helped, healed], _foes().is_empty())

	await _keep_alive()
	await _wait(0.5)
	for name: String in heroes:
		if _me(name)["prone"]:
			heroes[name].send_command("stand")
	await _wait(1.0)
	var place := 0
	for name: String in heroes:
		var arrived := await _walk(name, TO_GALLERY.slice(2) + [Map.ring_point(150.0 + place * 15.0, 9.6)], 60.0)
		if not (arrived and _me(name)["pos"].y > 3.5):
			var me := _me(name)
			print("PARTY note %s: pos %s hp %d dead %s dying %s prone %s, left %s, others %s" % [name, me["pos"], me["hp"], me["dead"], me.get("dying"),
				me["prone"], routes.get(name, []), _actors().map(func(a: Dictionary) -> Array: return [a["name"], a["pos"], a["hp"], a["dead"]])])
		step("%s climbs to the gallery" % name, arrived and _me(name)["pos"].y > 3.5)
		place += 1

	heroes["Вера"].send_command("skill", {"n": 2, "alt": false, "target": heroes["Боря"].seat, "aim": Vector3.ZERO})
	await _wait(0.5)
	step("the priest holds a blessing", _me("Вера")["conc"] == "bless")
	step("the master pauses", await _gm("pause") == "")
	step("the master saves", await _gm("save") == "")
	await _wait(0.5)
	var file := FileAccess.open(str(options["data"]).path_join("party-state.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_table()))


func _second_part() -> void:
	if not step("everyone rejoins the restarted server in another order", await _join_all([4, 2, 0, 3, 1])):
		return
	await _until(func() -> bool: return gm.snap.get("gm", {}).get("saves", {}).has("manual"), 6.0)
	step("the master is offered the save", gm.snap["gm"]["saves"].has("manual"))
	step("the save loads", await _gm("load", {"slot": "manual"}) == "")
	await _until(func() -> bool: return gm.snap["phase"] == "running" and gm.snap["paused"] and heroes.values().all(
		func(c: Client) -> bool: return c.snap["epoch"] == gm.snap["epoch"]), 8.0)
	await _wait(0.5)
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(options["data"]).path_join("party-state.json")))
	var now: Dictionary = JSON.parse_string(JSON.stringify(_table()))
	if now != before:
		print("saved:  ", before, "\nloaded: ", now)
	step("health and places are as saved (%d creatures), on pause" % now.size(), now == before)
	step("everyone is back in their own hero", PARTY.all(func(entry: Array) -> bool: return _me(entry[0])["name"] == entry[0] and _me(entry[0])["kind"] == entry[1]))
	step("the blessing survived", _me("Вера")["conc"] == "bless")
	step("play resumes", await _gm("pause") == "")

	await _gm("countdown")
	step("the countdown starts", await _until(func() -> bool: return gm.snap["mission"]["stage"] == "finale", 4.0))
	# The master plays the keeper and holds still, so the route to the mirrors is what is tested.
	step("the master takes the keeper", await _gm("take", {"id": 102}) == "")
	routes["Боря"] = [Map.ring_point(140.0, 9.6), Map.ring_point(110.0, 9.6), Map.ring_point(96.0, 10.4), Vector3(31, 4, 10.6)]
	routes["Даша"] = [Map.ring_point(220.0, 9.6), Map.ring_point(250.0, 9.6), Map.ring_point(264.0, 10.4), Vector3(31, 4, -10.6)]
	step("two heroes reach the mirrors", await _until(func() -> bool: return not routes.has("Боря") and not routes.has("Даша"), 30.0))
	var next := 0
	var returned := 0
	var mirrors := [["Боря", "mirror_south"], ["Даша", "mirror_north"]]
	var deadline := Time.get_ticks_msec() + 60000
	while gm.snap["phase"] == "running" and Time.get_ticks_msec() < deadline:
		if Time.get_ticks_msec() > next:
			next = Time.get_ticks_msec() + 1400
			await _keep_alive()
			for entry: Array in mirrors:
				var name: String = entry[0]
				var id: String = entry[1]
				var me := _me(name)
				if gm.snap["mission"]["turned"].has(id) or me["channel_kind"] != "":
					continue
				var place: Vector3 = Map.BRACES[id]["point"]
				if me["prone"]:
					heroes[name].send_command("stand")
				elif Vector2(place.x - me["pos"].x, place.z - me["pos"].z).length() > 1.3: # drifted or pushed away
					if not routes.has(name):
						returned += 1
						routes[name] = [Vector3(place.x, 4, place.z - signf(place.z) * 1.0)]
						progress.erase(name)
				elif int(gm.snap["mission"]["braces"][id]) > 0:
					var point: Vector3 = Map.BRACES[id]["point"]
					var to: Vector3 = point - me["pos"]
					heroes[name].send_input(Vector2.ZERO, atan2(-to.x, -to.z), false)
					heroes[name].send_command("attack", {"target": 0, "rope": false, "brace": id, "aim": point})
				else:
					heroes[name].send_command("use")
		await _until(func() -> bool: return false, 0.2)
	if gm.snap["result"] != "mirrors": # enough to tell the rules from a defect
		print("PARTY note result '%s', phase %s, time left %s, braces %s, turned %s, heals %d" % [gm.snap["result"], gm.snap["phase"],
			gm.snap["mission"]["time_left"], gm.snap["mission"]["braces"], gm.snap["mission"]["turned"], healed])
		for actor: Dictionary in _actors():
			print("PARTY note   ", actor["name"], " ", actor["kind"], " ", actor["pos"], " hp ", actor["hp"], " dead ", actor["dead"], " prone ", actor["prone"], " channel ", actor["channel_kind"])
		var kinds := {}
		for event: Dictionary in events:
			kinds[event["kind"]] = kinds.get(event["kind"], 0) + 1
		print("PARTY note events ", kinds, " · last ", events.slice(-12).map(func(e: Dictionary) -> Array: return [e["kind"], e["data"]]))
	print("PARTY note walked back to a mirror %d times" % returned)
	step("both mirrors are turned: the ship is saved", gm.snap["result"] == "mirrors")
	await _wait(1.0)
	step("exactly one result is announced", _seen("result").size() == 1)
	step("replay gives a clean scene", await _gm("replay") == "" and await _until(func() -> bool: return gm.snap["phase"] == "running" and gm.snap["mission"]["turned"].is_empty(), 5.0))
	step("and back to the lobby", await _gm("lobby") == "" and await _until(func() -> bool: return gm.snap["phase"] == "lobby", 5.0))
