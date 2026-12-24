extends "res://tests/test_view.gd"
## Whether a hand gets there: core/reach.gd on its borders, and in a real window, spot by spot,
## the words on the screen against what the server does with the same press.

const Reach := preload("res://core/reach.gd")
const Gear := preload("res://sim/gear.gd")
const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	_borders()
	_nobody_else()
	await _window()


func _borders() -> void:
	var here := Vector3(3, 0, 4)
	for case: Array in [[1.5, 0.0, true], [1.501, 0.0, false], [1.899, 0.4, true], [1.901, 0.4, false]]:
		t.check(Reach.near(here, here + Vector3(0, 0, case[0]), case[1]) == case[2] and Reach.within(here, here + Vector3(0, 9, case[0]), case[1]) == case[2], "%.3f m to a body %.1f wide" % [case[0], case[1]])
	for given: Array in [[Reach.SPARE, 1.7], [Reach.EASY, 1.8], [Reach.GRIP, 1.9]]:
		t.check(Reach.near(here, here + Vector3(0, 0, given[1] - 0.001), given[0]) and not Reach.near(here, here + Vector3(0, 0, given[1] + 0.001), given[0]), "with the allowance an arm is %.1f m" % given[1])
	t.check(Reach.near(here, here + Vector3(2.9, 0, 0), 0.0, 3.0) and not Reach.near(here, here + Vector3(3.1, 0, 0), 0.0, 3.0), "a longer arm is a number")
	for rise: float in [1.19, -1.19, 1.21, -1.21]:
		t.check(Reach.near(here, here + Vector3(1, rise, 0)) == (absf(rise) < 1.2) and Reach.level(rise, 0.0) == (absf(rise) < 1.2), "%.2f m higher" % rise)
	for turn: float in [0.0, 74.9, -74.9, 75.1, -75.1, 180.0]:
		t.check(Reach.ahead(here, Vector3(0, 0, -1), here + Vector3(0, 0.5, -1).rotated(Vector3.UP, deg_to_rad(turn))) == (absf(turn) < 75.0), "%.1f degrees aside" % turn)
	t.check(not Reach.ahead(here, Vector3(0, 0, -1), here + Vector3(1, 0, -1), 44.0) and Reach.ahead(here, Vector3(0, 0, -1), here + Vector3(1, 0, -1), 46.0), "a wider arc is a number")
	t.check(Reach.ahead(here, Vector3(0, 0, -1), here + Vector3(0, 1, 0.04)), "whoever stands on the same spot is always ahead")
	var hook := Vector3(5, 3.0, 5)
	for case: Array in [[Vector3(5, 2, 6.69), true], [Vector3(5, 2, 6.71), false], [Vector3(5, 0.85, 5), true], [Vector3(5, 0.75, 5), false]]:
		t.check(Reach.thing(case[0], hook) == case[1], "a thing on the wall from %s" % case[0])
	t.check(Reach.rope(Vector3(C.ROPE_POINT.x, 1.1, C.ROPE_POINT.z + 1.69)) and not Reach.rope(Vector3(C.ROPE_POINT.x, 1.3, C.ROPE_POINT.z)) and not Reach.rope(Vector3(C.ROPE_POINT.x + 1.71, 0, C.ROPE_POINT.z)), "the rope is cut from the floor of the yard")
	t.groups_done += 1


## Neither the server nor the screen measures a floor or an arc with a number of its own.
func _nobody_else() -> void:
	var own := RegEx.create_from_string("absf\\([^)]*\\.y[^)]*\\)\\s*[<>]=?\\s*1\\.2\\b|deg_to_rad\\(75|, 75\\.0\\)")
	var found := PackedStringArray()
	for folder: String in ["res://sim", "res://view"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and own.search(FileAccess.get_file_as_string(folder.path_join(file))) != null:
				found.append(file)
	t.check(own.search("absf(a.position.y - b.y) <= 1.2:") != null and found.is_empty(), "the reach is counted in one place: %s" % found)
	t.groups_done += 1


func _window() -> void:
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := 24000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	await _join("ranger", "herocode", port)
	_server.sim.game_master("start", {"scene": "mission"})
	_server.sim.brains.clear()
	_server.sim.minds.clear()
	_server.sim.actors[_client.seat].position = Vector3(-1, 0, 6)
	t.check(await _until(func() -> bool: return _server.sim.mission.stage == "yard"), "the hero is in the yard")
	await _frames(20)
	await _blades()
	await _by_itself()
	await _hands()
	await _leave()
	_server._seats.erase(1)
	_server.sim.remove_hero(1)
	await _join("fighter", "herocode", port)
	_server.sim.actors[GUARD].captured = false
	await _by_itself()
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## Both have to be on the screen where the server has them.
func _stand(id: int, at: Vector3) -> void:
	_server.sim.actors[id].position = at
	var there := await _until(func() -> bool: return _view.figures.has(id) and _view.figures[id].position.distance_to(at) < 0.01 and _view.figures[id].data["pos"].distance_to(at) < 0.01, 120)
	t.check(there, "%d stands at %s: %s" % [id, at, _view.figures[id].position])


## A ranger at arm's length: the line of keys names the blades or the bow, the server draws them.
func _blades() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var guard: Node = sim.actors[GUARD]
	var corner := -12.0 # the inner face of the wall beside the gate
	var gate: float = Map.GATE_HALF
	guard.max_hp = 9999 # lucky dice must not leave the ranger without a target
	guard.hp = guard.max_hp
	var tried := {"sword": 0, "bow": 0}
	for case: Array in [
			["in the open", Vector3(-1, 0, 6), Vector3(0.8, 0, 6), 0.0, "sword"],
			["a step too far", Vector3(-1, 0, 6), Vector3(0.95, 0, 6), 0.0, "bow"],
			["to the side", Vector3(-1, 0, 6), Vector3(0.5, 0, 6), 70.0, "sword"],
			["over the shoulder", Vector3(-1, 0, 6), Vector3(0.5, 0, 6), 80.0, "bow"],
			["behind the back", Vector3(-1, 0, 6), Vector3(0.5, 0, 6), 180.0, "bow"],
			["round the corner of the gate", Vector3(corner + 0.4, 0, gate + 0.5), Vector3(corner - 0.9, 0, gate - 0.3), 0.0, "bow"],
			["through the gate", Vector3(corner + 0.4, 0, gate - 0.6), Vector3(corner - 0.9, 0, gate - 0.6), 0.0, "sword"]]:
		await _stand(hero.id, case[1])
		await _stand(GUARD, case[2])
		var to: Vector3 = guard.position - hero.position
		_view._yaw = atan2(-to.x, -to.z) + deg_to_rad(case[3])
		await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
		var aim := {"target": GUARD, "ally": 0, "rope": false, "brace": "", "aim": guard.eye(), "blocked": false}
		_view._aim = aim
		var said: String = _view._abilities(_view._my_state(), 0.0)
		var blade: String = _view._aiming.blade_now(aim)
		hero.attack_ready_at = 0
		hero.arrows = 9
		var why: String = sim.command(hero.id, "attack", aim)
		t.check(why == "" and hero.weapon == case[4] and hero.arrows == (9 if case[4] == "sword" else 8), "%s: the server takes the %s (%s, %s)" % [case[0], case[4], hero.weapon, why])
		t.check(said.begins_with("ЛКМ " + ("Клинки" if hero.weapon == "sword" else "Лук")), "%s: and so says the screen: %s" % [case[0], said.left(20)])
		t.check((blade != "") == (hero.weapon == "sword"), "%s: and so moves the figure: '%s'" % [case[0], blade])
		tried[hero.weapon] += 1
	t.check(tried["sword"] > 2 and tried["bow"] > 2, "both were tried: %s" % tried)
	t.groups_done += 1


## The crosshair in the sky: a weapon finds for itself only whom its blow lands on, the closest of
## them. The shove is for the same one, and with nobody there it turns to whomever the hand touches.
func _by_itself() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var guard: Node = sim.actors[GUARD]
	const OTHER := 110
	if not sim.actors.has(OTHER):
		sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
	guard.max_hp = 9999
	guard.hp = guard.max_hp
	sim.actors[OTHER].hp = 1 # it is only stood beside
	_view._first = true
	var corner := Vector3(-12, 0, Map.GATE_HALF)
	var here := Vector3(-1, 0, 6)
	var away := Vector3(5, 0, 9)
	var found := {}
	for case: Array in [ # the hero, the guard, the other one, the look aside from the guard, whom the blow finds, whom the shove
			["before the hero", here, here + Vector3(1.5, 0, 0), away, 0.0, GUARD, GUARD],
			["a step too far", here, here + Vector3(2.1, 0, 0), away, 0.0, 0, 0],
			["to the side", here, here + Vector3(1.5, 0, 0), away, 70.0, GUARD, GUARD],
			["over the shoulder", here, here + Vector3(1.5, 0, 0), away, 80.0, 0, GUARD],
			["behind the back", here, here + Vector3(1.5, 0, 0), away, 180.0, 0, GUARD],
			["before the hero, with another closer behind", here, here + Vector3(1.5, 0, 0), here - Vector3(1.2, 0, 0), 0.0, GUARD, GUARD],
			["round the corner of the gate", corner + Vector3(0.4, 0, 0.5), corner + Vector3(-0.9, 0, -0.3), away, 0.0, 0, 0],
			["through the gate", corner + Vector3(0.4, 0, -0.6), corner + Vector3(-0.9, 0, -0.6), away, 0.0, GUARD, GUARD]]:
		var name := "%s, a foe %s" % [hero.kind, case[0]]
		await _stand(hero.id, case[1])
		await _stand(GUARD, case[2])
		await _stand(OTHER, case[3])
		var to: Vector3 = guard.position - hero.position
		_view._yaw = atan2(-to.x, -to.z) + deg_to_rad(case[4])
		_view._pitch = 1.3
		await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
		await _frames(1)
		var aim: Dictionary = _view._aim
		t.check(aim["target"] == case[5] and sim.can_strike(hero, guard) == (case[5] == GUARD), "%s: the weapon finds %d" % [name, aim["target"]])
		t.check(not aim["blocked"], "%s: and never through a wall" % name)
		hero.attack_ready_at = 0
		hero.arrows = 9
		sim.events.clear()
		sim.command(hero.id, "attack", aim)
		var struck: Array = sim.events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack").map(func(event: Dictionary) -> int: return event["data"]["target"])
		t.check(struck == ([] if case[5] == 0 else [case[5]]), "%s: the server strikes %s" % [name, struck])
		found[case[5]] = true
		if hero.kind == "fighter": # the shove turns by itself
			_view._controls.ability(1, false)
			t.check(_client._last_message["kind"] == "skill" and _client._last_message["data"]["target"] == case[6], "%s: the shove is for %s" % [name, _client._last_message["data"]])
			hero.attack_ready_at = 0
			t.check((sim.command(hero.id, "skill", _client._last_message["data"]) == "") == (case[6] != 0), "%s: and so says the server" % name)
	t.check(found.size() == 2, "somebody was found and nobody was: %s" % [found.keys()])
	_view._first = false
	t.groups_done += 1


## What the screen offers the hands beside a lock, keys, the fallen and a thing on the floor,
## against what the server finds there.
func _hands() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var guard: Node = sim.actors[GUARD]
	var words := func() -> String: return _view._hand_prompt(_view._my_state(), _client.snap["mission"])
	for case: Array in [
			["before the wicket", Vector3(5.5, 0, -8.4), "открыть замок", "pick:wicket"],
			["behind it", Vector3(5.5, 0, -10.3), "засов изнутри", "bolt:wicket"],
			["a step away from it", Vector3(5.5, 0, -6.9), "", ""]]:
		await _stand(hero.id, case[1])
		hero.channel_until = 0
		hero.channel_kind = ""
		var why: String = sim.mission.use(sim, hero)
		t.check((why == "") == (case[3] != "") and hero.channel_kind == case[3], "%s the server begins '%s'" % [case[0], hero.channel_kind])
		t.check(words.call().contains(case[2]) if case[2] != "" else words.call() == "", "%s the screen says '%s'" % [case[0], words.call()])
		hero.channel_until = 0
	guard.captured = true
	sim.add_hero(9, "rogue")
	var friend: Node = sim.actors[9]
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	await _until(func() -> bool: return _view.figures.has(9) and _view.figures[9].data["dying"] and _view.figures[GUARD].data["captured"], 60)
	var here := Vector3(2, 0, 6)
	await _stand(hero.id, here)
	for case: Array in [[Vector3(1.4, 0, 0), true], [Vector3(0, 1.1, 1.4), true], [Vector3(0, 1.3, 1.4), false], [Vector3(-2.0, 0, 0), false]]:
		await _stand(GUARD, here + case[0])
		friend.position = here + Vector3(0, 0, -4)
		t.check(sim.mission.key_beside(sim, hero) == case[1] and words.call().contains("ключи стража") == case[1], "the keys %s away: '%s'" % [case[0], words.call()])
		await _stand(GUARD, here + Vector3(0, 0, 5))
		await _stand(9, here + case[0])
		t.check((sim.Powers.dying_beside(sim, hero) == friend) == case[1] and _view._dying_near(_view._my_state()) == case[1] and (_view._aiming.lying() == 9) == case[1], "the dying %s away: %s" % [case[0], _view._dying_near(_view._my_state())])
	sim.remove_hero(9)
	sim.things.clear() # whatever the mission has laid by the gate
	var corner := Vector3(-12, 0, Map.GATE_HALF)
	for case: Array in [["round the corner of the gate", Vector3(0.4, 0, 0.5), Vector3(-0.9, 0, -0.3), false], ["through the gate", Vector3(0.4, 0, -0.6), Vector3(-0.9, 0, -0.6), true]]:
		await _stand(hero.id, corner + case[1])
		var stone: Dictionary = Gear.add(sim, "luckstone", 0, corner + case[2])
		await _until(func() -> bool: return _view._gear._lying.has(stone["id"]) and _view._gear._lying[stone["id"]].get_meta("what")[1].is_equal_approx(stone["at"]), 60)
		var offered: bool = await _until(func() -> bool: return _view._gear._near.get("id", 0) == stone["id"], 20)
		sim.command(hero.id, "item", {"do": "take", "id": stone["id"]})
		t.check((stone["owner"] == hero.id) == case[3] and offered == case[3], "a thing %s: offered %s, taken %s, at hand %s" % [case[0], offered, stone["owner"] == hero.id, _view._gear._near])
		sim.things.erase(stone["id"])
	t.groups_done += 1
