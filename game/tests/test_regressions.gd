extends "res://tests/test_heroes.gd"
## Defects found by the review of build 0.5-e. Each group fails on that build.

const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Ports := preload("res://tests/ports.gd")

var _kinds: Array = C.HEROES.keys()


func run(tree: SceneTree) -> void:
	t = tree
	await _starts()
	await _seats_refilled()
	await _sneak_table()
	await _misty_limit()
	await _numbers()
	await _ninety_seconds()
	await _replays_leave_nothing()
	_manuals()
	_rules_without_looks()


## A match without the wait for navigation: only positions matter here.
func _quick(classes: Array, scene: String) -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	for i in classes.size():
		sim.add_hero(i + 1, classes[i])
	if scene != "":
		sim.game_master("start", {"scene": scene})
	sim.brains.clear()
	return sim


## Every living body has its own place on the floor.
func _apart(sim: Match) -> bool:
	var bodies: Array = sim.actors.values().filter(func(one: Actor) -> bool: return not one.dead)
	for i in bodies.size():
		var one: Actor = bodies[i]
		if not Map.walkable(one.position.x, one.position.z) or absf(one.position.y - Map.height_at(one.position.x, one.position.z)) > 0.001:
			return false
		for j in i:
			if one.position.distance_to(bodies[j].position) < one.radius + bodies[j].radius - 0.0001:
				return false
	return true


## Every party of one to five heroes there can be, in both scenes, each time seated in
## another order. One match is enough: the room is emptied and filled again, as real rooms are.
func _starts() -> void:
	var bad := {"yard": 0, "mission": 0}
	var parties := _parties(_kinds.size())
	var sim := _quick([], "")
	for index in parties.size():
		var party: Array = parties[index]
		for scene: String in bad:
			for seat in range(1, 6): # before the room: it would first seat the last party once more
				sim.remove_hero(seat)
			sim.game_master("lobby", {})
			for j in party.size():
				sim.add_hero(j + 1, _kinds[party[(j + index) % party.size()]])
			var reason := sim.game_master("start", {"scene": scene})
			if reason != "" or sim.phase != "running" or not _apart(sim):
				bad[scene] += 1
		if index % 40 == 0:
			await t.process_frame
	sim.get_parent().free()
	var expected := 1 # (n + 5)! / (n! 5!) - 1 different parties of n classes
	for i in range(1, 6):
		expected = expected * (_kinds.size() + i) / i
	t.check(parties.size() == expected - 1 and bad["yard"] == 0, "every party starts apart in the courtyard: %d bad of %d" % [bad["yard"], parties.size()])
	t.check(bad["mission"] == 0, "and on the pier: %d bad" % bad["mission"])
	t.groups_done += 1


func _parties(kinds: int) -> Array:
	var out: Array = []
	var last: Array = [[]]
	for size in range(1, 6):
		var next: Array = []
		for party: Array in last:
			for kind in range(party[-1] if not party.is_empty() else 0, kinds):
				next.append(party + [kind])
		out.append_array(next)
		last = next
	return out


## Leaving from the middle, coming back, places already taken — nobody else is moved.
func _seats_refilled() -> void:
	for kind: String in _kinds:
		for scene: String in ["", "yard", "mission"]:
			var sim := _quick([kind, kind, kind, kind, kind], scene)
			t.check(_apart(sim), "five of %s start apart %s" % [kind, scene])
			var good := true
			for seat in range(1, 6):
				var before := {}
				for id: int in sim.actors:
					before[id] = sim.actors[id].position
				sim.remove_hero(seat)
				sim.add_hero(seat, _kinds[(_kinds.find(kind) + seat) % _kinds.size()])
				good = good and _apart(sim)
				for id: int in before:
					good = good and (id in [seat, C.HOUND_ID + seat] or sim.actors[id].position == before[id])
			t.check(good, "seats of %s refilled one by one %s" % [kind, scene])
			sim.get_parent().free()
		await t.process_frame

	# A hero and an enemy already stand on the usual places.
	for scene: String in ["yard", "mission"]:
		var sim := _quick(["fighter", "rogue"], scene)
		var spot: Vector3 = sim.actors[2].position
		sim.remove_hero(2)
		sim.actors[1].position = spot
		sim.actors[100].position = spot + Vector3(0, 0, 1.2)
		sim.add_hero(2, "rogue")
		t.check(_apart(sim) and sim.actors[1].position == spot, "a taken place is left to whoever stands there: " + scene)
		sim.get_parent().free()

	# The gallery, where a player may join before the countdown.
	var late := _quick(["fighter"], "mission")
	late.mission.stage = "gallery"
	late.actors[1].position = Vector3(19.8, Map.GALLERY.y, 0)
	for seat in range(2, 6):
		late.add_hero(seat, "priest")
	t.check(_apart(late), "latecomers on the gallery stand apart")
	late.get_parent().free()
	t.groups_done += 1


## Advantage and disadvantage cancel out: the d20 is one and an ally still opens the target.
func _sneak_table() -> void:
	var sim: Match = await _party(["rogue", "fighter"])
	var rogue := _put(sim, 1, FREE)
	rogue.weapon = "sword"
	var guard := _put(sim, 100, FREE + Vector3(1, 0, 0))
	for i in 8:
		var advantage := bool(i & 4)
		var disadvantage := bool(i & 2)
		var ally := bool(i & 1)
		_ready_again(rogue)
		rogue.sneak_ready_at = 0
		rogue.face_towards(guard.position)
		guard.hp = 44
		guard.prone = false
		_put(sim, 2, guard.position + Vector3(0, 0, -1.0 if ally else -4.0))
		rogue.vex_target = guard.id if advantage else 0
		rogue.vex_until = sim.tick + 100
		rogue.sapped_until = sim.tick + 100 if disadvantage else 0
		_dice(sim, [15, 2, 3, 4, 5] if advantage == disadvantage else [15, 16, 2, 3, 4, 5])
		sim.take_events()
		sim.command(1, "attack", {"target": 100})
		var data: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
		var expected := (advantage and not disadvantage) or (ally and advantage == disadvantage)
		var label := "advantage %s, disadvantage %s, ally %s" % [advantage, disadvantage, ally]
		t.check(data["hit"] and data.has("sneak") == expected, "sneak attack with " + label)
		t.check(data["damage"] == (18 if expected else 6), "15 to hit, then 2+4%s: %d" % [" and 3+4+5" if expected else "", data["damage"]])

	# The strike at someone leaving is a reaction: it carries sneak attack and leaves the main window alone.
	sim.gm_body = 100 # so that the test can walk the guard
	for hit: bool in [true, false]:
		_ready_again(rogue)
		_put(sim, 1, FREE)
		_put(sim, 2, FREE + Vector3(1.0, 0, 1.0))
		_put(sim, 100, FREE + Vector3(1.4, 0, 0))
		guard.hp = 44
		sim.tick = 100
		rogue.sneak_ready_at = 180
		rogue.vex_target = 0
		rogue.sapped_until = 0
		rogue.react = "attack"
		_dice(sim, [15, 1, 1, 1, 1] if hit else [2])
		sim.take_events()
		var struck: Array[Dictionary] = []
		while struck.is_empty() and sim.tick < 130:
			sim.set_input(100, Vector2(1, 0), -PI / 2, false)
			sim.step()
			struck = _of(sim.take_events(), "attack")
		t.check(struck.size() == 1 and struck[0]["data"]["actor"] == 1 and struck[0]["data"].has("sneak") == hit, "crossing the edge of reach draws one strike, hit: %s" % hit)
		t.check(rogue.sneak_ready_at == 180, "the main sneak attack window stays at 180: %d" % rogue.sneak_ready_at)
		t.check(rogue.reaction_ready_at == struck[0]["tick"] + C.REACTION_TICKS, "the reaction is spent either way")
		_ready_again(rogue)
		rogue.reaction_ready_at = 1000
		_dice(sim, [15, 1, 1, 1, 1])
		_put(sim, 100, FREE + Vector3(1.4, 0, 0))
		var again: Array[Dictionary] = []
		for i in 25:
			sim.set_input(100, Vector2(1, 0), -PI / 2, false)
			again.append_array(_steps(sim, 1))
		t.check(_of(again, "attack").all(func(event: Dictionary) -> bool: return event["data"]["actor"] != 1), "no strike while the reaction recovers")
	_done(sim)
	t.groups_done += 1


func _misty_limit() -> void:
	var sim: Match = await _party(["wizard", "fighter"])
	var wizard := _put(sim, 1, FREE)
	_put(sim, 2, Vector3(-9, 0, -7))
	for wanted: float in [9.0, 9.01, 9.25, 9.26]:
		var from := Vector3(-6, 0, 6)
		_put(sim, 1, from)
		_ready_again(wizard)
		wizard.slots = [4, 3, 2]
		await t.physics_frame
		var answer := _skill(sim, 1, 2, 0, from + Vector3.RIGHT * wanted)
		var went := from.distance_to(wizard.position)
		if wanted == 9.0:
			t.check(answer == "" and absf(went - 9.0) < 0.001 and wizard.slots[1] == 2, "Misty Step of exactly 9 m: %.4f" % went)
		else:
			t.check(answer != "" and went == 0.0 and wizard.slots[1] == 3 and wizard.bonus_ready_at == 0, "%.2f m is refused and costs nothing" % wanted)

	# Up the corridor ramp the flat 9 m are longer than 9 m.
	var foot := _put(sim, 1, Vector3(10.5, 0, -12)).position
	_ready_again(wizard)
	await t.physics_frame
	var aim := Vector3(19.45, Map.height_at(19.45, -12), -12)
	t.check(foot.distance_to(aim) > 9.0 and Vector2(aim.x - foot.x, 0).length() < 9.0, "the slope adds length: %.2f" % foot.distance_to(aim))
	var answer := _skill(sim, 1, 2, 0, aim)
	var went := foot.distance_to(wizard.position)
	t.check((answer == "" and went <= 9.0001 and went > 7.5) or (answer != "" and went == 0.0), "never farther than 9 m up a slope: %.3f %s" % [went, answer])

	# Refusals: a taken spot falls back, a spot behind a wall and one off the map do not work.
	_put(sim, 1, FREE)
	_put(sim, 2, FREE + Vector3(-5, 0, 0))
	_ready_again(wizard)
	await t.physics_frame
	var space := sim.get_world_3d().direct_space_state
	var shown := preload("res://core/landing.gd").find(space, wizard.position, wizard.radius, [wizard.get_rid()], FREE + Vector3(-5, 0, 0))
	answer = _skill(sim, 1, 2, 0, FREE + Vector3(-5, 0, 0))
	t.check(answer == "" and shown.has("goal") and wizard.position.is_equal_approx(shown["goal"]), "an occupied spot: the step ends exactly where it was shown")
	t.check(wizard.position.distance_to(sim.actors[2].position) >= 0.75, "and not inside anyone")
	_put(sim, 1, Vector3(-10, 0, 6))
	_ready_again(wizard)
	var slots: int = wizard.slots[1]
	await t.physics_frame
	t.check(_skill(sim, 1, 2, 0, Vector3(-14, 0, 2)) != "" and wizard.slots[1] == slots, "no step through a wall")
	t.check(_skill(sim, 1, 2, 0, Vector3(-10, 0, 11.5)) != "" and wizard.slots[1] == slots, "no step off the map")
	_done(sim)
	t.groups_done += 1


## The control examples of the acceptance list: one step before, on and past the limit.
func _numbers() -> void:
	for amount: int in [37, 38]:
		var sim := _quick(["wizard"], "yard")
		var wizard: Actor = sim.actors[1]
		wizard.hp = 6
		sim.hurt(wizard, amount, false)
		t.check(wizard.dead == (amount == 38) and wizard.dying == (amount == 37), "6 of 32 HP, %d damage: %s" % [amount, "dead" if amount == 38 else "dying"])
		_done(sim)
	var drop := _quick(["fighter", "wizard", "rogue", "priest"], "yard")
	var spots := {1: 1.99, 2: 2.0, 3: 2.01, 4: 0.5}
	for id: int in spots:
		_put(drop, id, C.CARGO_CENTER + Vector3(0, 0, spots[id]))
	(drop.actors[4] as Actor).position.y = 4.0 # another floor right above
	_put(drop, 100, Vector3(-9, 0, 7))
	drop.game_master("release_cargo", {})
	var early := _of(_steps(drop, C.CARGO_FALL_TICKS - 1), "cargo_hit")
	for id: int in spots: # nobody drifts while the crate is in the air
		_put(drop, id, C.CARGO_CENTER + Vector3(0, 0, spots[id]))
	(drop.actors[4] as Actor).position.y = 4.0
	var hits := _of(_steps(drop, 1), "cargo_hit")
	t.check(early.is_empty() and hits.size() == 1, "the crate lands on tick 30, not on 29")
	var struck: Array = hits[0]["data"]["victims"].map(func(victim: Dictionary) -> int: return victim["actor"]) if not hits.is_empty() else []
	t.check(struck == [1, 2], "1.99 and 2.00 m are under it, 2.01 m and the floor above are not: %s" % [struck])
	_done(drop)
	t.groups_done += 1


## Both manuals travel inside the packages: friends compare their first line with the menu.
func _manuals() -> void:
	for file: String in ["WINDOWS.txt", "LINUX-SERVER.txt"]:
		var text := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../docs").path_join(file))
		t.check(text.get_slice("\n", 0).contains("сборка " + C.VERSION), "%s names the build %s: %s" % [file, C.VERSION, text.get_slice("\n", 0)])
	t.groups_done += 1


## The whole picture can be replaced without touching the rules: nothing in core/ and sim/, nor
## whatever they load in their turn, asks for a file of view/. Names of files glued together from
## pieces are beyond this check, except when a piece says "view/" itself.
func _rules_without_looks() -> void:
	var seen := {}
	var wrong: Array[String] = []
	var waiting: Array[String] = _scripts("res://core") + _scripts("res://sim")
	while not waiting.is_empty():
		var path: String = waiting.pop_back()
		if seen.has(path):
			continue
		seen[path] = true
		for link in _links(path, FileAccess.get_file_as_string(path)) + _held(path):
			if _is_look(link):
				wrong.append("%s -> %s" % [path, link])
			elif link.get_extension() in ["gd", "tscn", "tres"] and FileAccess.file_exists(link):
				waiting.append(link)
	t.check(wrong.is_empty(), "the rules load nothing of the looks: %s" % [wrong])
	t.check(seen.has("res://core/reach.gd") and seen.has("res://sim/blows.gd") and seen.has("res://sim/match.gd") and seen.size() >= 46, "all the rules are looked through: %d files" % seen.size())
	# The check itself can tell: the window does load the looks, and every way of asking is seen.
	t.check(_links("res://main.gd", FileAccess.get_file_as_string("res://main.gd")).any(_is_look) and _held("res://main.gd").any(_is_look), "the window is known to load them")
	var uid := ResourceUID.id_to_text(ResourceLoader.get_resource_uid("res://view/hud.gd"))
	for code: String in ['const A := preload("res://view/hud.gd")', 'var a := load("../view/hud.gd")', "var a = load('res://view/hud.gd')", 'extends "res://view/hud.gd"', 'var a := load("res://" + "view/hud.gd")',
			'var red := "#ff0000" if load("res://view/hud.gd") else ""', 'const A := preload("%s")' % uid]:
		t.check(_links("res://sim/any.gd", code).any(_is_look), "seen as a link to the looks: %s" % code)
	for code: String in ['# drawn by "res://view/hud.gd"', 'var a := "a view of the yard"', 'const A := preload("res://core/cover.gd")', 'const A := preload("arena.gd")']:
		t.check(not _links("res://sim/any.gd", code).any(_is_look), "no link to the looks: %s" % code)
	t.groups_done += 1


func _is_look(link: String) -> bool:
	return link.begins_with("res://view") or link.contains("view/")


func _scripts(folder: String) -> Array[String]:
	var out: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(sub)))
	return out


## The files named by the strings and the global classes of this text, comments aside.
func _links(path: String, text: String) -> Array[String]:
	var out: Array[String] = []
	var code := ""
	for piece: RegExMatch in RegEx.create_from_string("\"((?:\\\\.|[^\"\\\\])*)\"|'((?:\\\\.|[^'\\\\])*)'|#.*|[^\"'#]+").search_all(text):
		var said := piece.get_string(1) + piece.get_string(2)
		if said == "":
			code += piece.get_string().get_slice("#", 0)
		elif said.begins_with("uid://"):
			out.append(ResourceUID.get_id_path(ResourceUID.text_to_id(said)))
		elif said.begins_with("res://"):
			out.append(said)
		elif said.contains("/") or said.ends_with(".gd"):
			out.append(path.get_base_dir().path_join(said).simplify_path())
	for one: Dictionary in ProjectSettings.get_global_class_list():
		if RegEx.create_from_string("\\b%s\\b" % one["class"]).search(code) != null:
			out.append(one["path"])
	return out


## The files the engine itself has loaded into the constants of a script.
func _held(path: String) -> Array[String]:
	var out: Array[String] = []
	if path.ends_with(".gd"):
		for value: Variant in (load(path) as Script).get_script_constant_map().values():
			if value is Resource and value.resource_path != "":
				out.append(value.resource_path)
	return out


func _ninety_seconds() -> void:
	var server := Server.new()
	t.root.add_child(server)
	var port := Ports.spare()
	server.start(port, {"gm": "gm-code", "hero": "hero-code"})
	server.sim.game_master("start", {"scene": "yard"}) # the room frees a seat at once, a battle holds it
	server.sim.brains.clear()
	for case: Array in [[89000, true], [90000, false], [91000, false]]:
		var owner := await _enter(port, "Глеб", "")
		var seat: int = owner.seat
		var body: Actor = server.sim.actors[seat]
		body.hp = 17
		var key: String = owner.resume_key
		owner.leave()
		for i in 60:
			await t.process_frame
			if server._seats[seat]["peer"] == null:
				break
		server._seats[seat]["lost"] = Time.get_ticks_msec() - int(case[0])
		for i in 8:
			await t.physics_frame
		t.check(server._seats[seat]["expired"] != case[1], "a seat lost for %.0f s is %s" % [case[0] / 1000.0, "held" if case[1] else "open to a newcomer"])
		var back := await _enter(port, "Глеб", key)
		t.check(back.seat == seat and server.sim.actors[seat] == body and body.hp == 17, "the owner returns to the same wounds after %.0f s while nobody took the body" % (case[0] / 1000.0))
		back.leave()
		for i in 20:
			await t.process_frame
		server.sim.remove_hero(seat)
		server._seats.erase(seat)
		owner.queue_free()
		back.queue_free()
	server.queue_free()
	await t.process_frame
	t.groups_done += 1


func _enter(port: int, hero_name: String, key: String) -> Client:
	var client := Client.new()
	t.root.add_child(client)
	client.start("127.0.0.1", port, "" if key != "" else "hero-code", "fighter", hero_name, null, key)
	for i in 200:
		await t.process_frame
		if client.seat != -1 and not client.snap.is_empty():
			break
	return client


## Ten rounds of finale, checkpoint, replay and lobby.
func _replays_leave_nothing() -> void:
	var sim := _quick(["fighter", "wizard", "rogue", "priest"], "mission")
	var counts: Array = []
	for round_index in 12:
		sim.mission.stage = "gallery"
		sim.game_master("countdown", {})
		for i in 5:
			sim.game_master("spawn", {"what": "lookout", "place": i})
		_steps(sim, 60)
		sim.game_master("checkpoint", {})
		_steps(sim, 5)
		sim.game_master("replay", {})
		sim.game_master("lobby", {})
		sim.game_master("start", {"scene": "mission"})
		sim.take_events()
		await t.process_frame
		await t.process_frame
		counts.append([sim.get_child_count(), sim.brains.size(), sim.hazards.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	t.check(counts[1] == counts[-1], "ten more rounds leave no nodes, brains or warnings behind: %s → %s" % [counts[1], counts[-1]])
	_done(sim)
	t.groups_done += 1
