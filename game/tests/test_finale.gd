extends RefCounted
## The keeper against one, two, three, four and five heroes: health, how often it strikes and
## how hard, the way back to the old numbers, and what happens to all that when somebody
## leaves, comes late or loads a save in the middle.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Finale := preload("res://core/finale.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Save := preload("res://sim/save.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Ports := preload("res://tests/ports.gd")

const PARTY := ["fighter", "wizard", "rogue", "priest", "bard"]
## Its blows go by the clock of a body and not by rounds (docs/RULES.md): they are counted in six seconds, however long a round is.
const WHILE := 6 * C.TPS
## Heroes -> health, blows in that time, 11 rolled for the anchor, 12 rolled for the wave.
const WANTED := {1: [100, 2, 7, 8], 2: [260, 2, 11, 12], 3: [390, 3, 11, 12], 4: [520, 3, 13, 14], 5: [650, 3, 13, 14]}

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	await _parties()
	await _way_back()
	await _loading()
	await _coming_and_going()


func _new_match(heroes: int) -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	for i in heroes:
		sim.add_hero(i + 1, PARTY[i])
	for i in 200:
		await t.physics_frame
		if not NavigationServer3D.map_get_path(sim.get_world_3d().navigation_map, C.SPAWN_GUARD, C.SPAWN_FIGHTER, true).is_empty():
			break
	sim.game_master("start", {"scene": "mission"})
	return sim


## The keeper of a finale just begun, with only the first hero in reach of its anchor.
func _keeper(sim: Match) -> Actor:
	for id: int in [sim.GUARD_ID, sim.LOOKOUT_ID]:
		sim.brains.erase(id)
	sim.game_master("countdown", {})
	return _arrange(sim)


func _arrange(sim: Match) -> Actor:
	var keeper: Actor = sim.actors[sim.KEEPER_ID]
	for hero: Actor in sim._heroes():
		hero.position = Map.ring_point(9.0 if hero.id == 1 else 150.0 + hero.id * 15.0)
	keeper.position = Map.ring_point(0.0)
	keeper.face_towards(sim.actors[1].position)
	sim.brains[keeper.id].wave_at = sim.tick + 9999 # the waves have a clock of their own
	sim.take_events()
	return keeper


func _done(sim: Match) -> void:
	sim.get_parent().queue_free()


func _steps(sim: Match, count: int) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for i in count:
		sim.actors[1].hp = sim.actors[1].max_hp
		sim.step()
		seen.append_array(sim.take_events())
	return seen


## The keeper left to itself: the ticks at which it raises the anchor and at which the anchor lands.
func _rhythm(sim: Match, ticks: int) -> Array:
	var raised: Array = []
	var landed: Array = []
	for event: Dictionary in _steps(sim, ticks):
		if event["data"].get("actor", 0) == sim.KEEPER_ID:
			if event["kind"] == "windup":
				raised.append(event["tick"])
			elif event["kind"] in ["attack", "whiff"]:
				landed.append(event["tick"])
	return [raised, landed]


func _table() -> void:
	var windup: int = C.MONSTERS["keeper"]["moves"]["attack"]["windup"]
	t.check(windup == 33 and Finale.used == "party", "a wind-up of 1.1 s, and the finale of the size of the party is the one in use")
	for heroes: int in WANTED:
		var odds := Finale.odds(heroes)
		var wanted: Array = WANTED[heroes]
		t.check(odds["max_hp"] == wanted[0] and WHILE / int(odds["interval"]) == wanted[1], "%d heroes: %s" % [heroes, odds])
		t.check(int(odds["interval"]) - windup >= C.TPS / 2, "%d heroes: the wind-up fits between two blows with half a second to spare" % heroes)
		t.check([Finale.blow(odds, 11), Finale.blow(odds, 12)] == [wanted[2], wanted[3]], "%d heroes: the might, rounded down" % heroes)
	for heroes: int in range(1, 6): # the new way, where nothing hinges on the d20, has a line of its own, never harder than the old one
		var fresh := Finale.odds(heroes, "new")
		t.check(fresh["max_hp"] < Finale.odds(heroes)["max_hp"] and fresh["might"] < Finale.odds(heroes)["might"] and (heroes == 1 or fresh["max_hp"] > Finale.odds(heroes - 1, "new")["max_hp"]), "%d heroes in the new way: %s" % [heroes, fresh])
	t.check(Finale.odds(0) == Finale.odds(1) and Finale.odds(9) == Finale.odds(5), "nobody left and too many are still a party")
	t.check(Finale.blow({}, 11) == 11, "everybody else strikes as the dice say")
	t.groups_done += 1


func _parties() -> void:
	for heroes: int in WANTED:
		var wanted: Array = WANTED[heroes]
		var sim: Match = await _new_match(heroes)
		var keeper := _keeper(sim)
		t.check(keeper.hp == wanted[0] and keeper.max_hp == wanted[0], "%d heroes: %d HP" % [heroes, keeper.max_hp])
		var beats: Array = _rhythm(sim, WHILE)
		t.check(beats[0].size() == wanted[1] and beats[1].size() == wanted[1], "%d heroes: raised at %s, landed at %s" % [heroes, beats[0], beats[1]])
		for i in beats[1].size():
			t.check(beats[1][i] - beats[0][i] == 33 and (i + 1 >= beats[0].size() or beats[0][i + 1] > beats[1][i]), "%d heroes: every blow is shown for 1.1 s, blow %d" % [heroes, i])
		# The same two rolls against every party.
		sim.brains.clear()
		sim.hazards.clear()
		keeper = _still(sim, keeper)
		sim.Threats.start_swing(sim, keeper, sim.actors[1])
		sim.dice.script_faces([19, 4, 4])
		var blow: Dictionary = _steps(sim, 34).filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")[0]["data"]
		t.check(blow["damage"] == wanted[2] and blow.get("might", 100) == Finale.odds(heroes)["might"], "%d heroes: 4+4+3 from the anchor is %d" % [heroes, blow["damage"]])
		keeper = _still(sim, keeper)
		sim.Threats.start_wave(sim, keeper, sim.actors[1].position - keeper.position, 1)
		sim.dice.script_faces([4, 4, 4, 1])
		var wave: Dictionary = _steps(sim, C.WAVE_WARNING).filter(func(event: Dictionary) -> bool: return event["kind"] == "wave")[0]["data"]
		t.check(wave["total"] == wanted[3] and wave["victims"][0]["damage"] == wanted[3], "%d heroes: 4+4+4 from the wave is %d" % [heroes, wave["total"]])
		_done(sim)
	t.groups_done += 1


func _still(sim: Match, keeper: Actor) -> Actor:
	keeper.windup_until = 0
	keeper.attack_ready_at = 0
	sim.actors[1].position = Map.ring_point(9.0)
	keeper.face_towards(sim.actors[1].position)
	return keeper


## One word in the table brings the whole old finale back.
func _way_back() -> void:
	Finale.used = "before"
	for heroes in range(1, 6):
		t.check(Finale.odds(heroes) == {"max_hp": 130 * heroes, "interval": 90, "might": 100}, "the old numbers for %d" % heroes)
	var sim: Match = await _new_match(5)
	var keeper := _keeper(sim)
	var beats: Array = _rhythm(sim, WHILE)
	t.check(keeper.max_hp == 650 and beats[0].size() == 2, "the old finale: 650 HP and two blows in six seconds: %s" % [beats[0]])
	Finale.used = "party"
	_done(sim)
	t.groups_done += 1


## A save in the middle of the fight brings back the same keeper, whoever sits down to it.
func _loading() -> void:
	var sim: Match = await _new_match(4)
	var keeper := _keeper(sim)
	_steps(sim, 20)
	sim.hurt(keeper, 100, false)
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _new_match(1)
	other.load_state(data)
	other.game_master("pause", {})
	keeper = other.actors[other.KEEPER_ID]
	t.check(keeper.max_hp == 520 and keeper.hp == 420 and keeper.stats["interval"] == 60 and keeper.stats["might"] == 120, "loaded with four: %d of %d, %s" % [keeper.hp, keeper.max_hp, other.mission.odds])
	other.remove_hero(3)
	other.remove_hero(4)
	_steps(other, 60) # whatever was in the air
	_arrange(other)
	keeper.attack_ready_at = 0
	t.check(_rhythm(other, WHILE)[0].size() == 3, "it goes on striking three times in six seconds, though two have not come back")
	# A file written before there were odds: the attempt ends with the numbers it began with.
	(data["mission"] as Dictionary).erase("odds")
	other.load_state(data)
	other.game_master("pause", {})
	keeper = _arrange(other)
	keeper.attack_ready_at = 0
	keeper.windup_until = 0
	t.check(keeper.max_hp == 520 and keeper.hp == 420 and other.mission.odds.is_empty() and not keeper.stats.has("might"), "an old file keeps its keeper")
	t.check(_rhythm(other, WHILE)[0].size() == 2, "and its two blows in six seconds")
	_done(sim)
	_done(other)
	t.groups_done += 1


func _until(condition: Callable, seconds: float = 6.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await t.process_frame
	return condition.call()


func _join(port: int, code: String, cls: String = "", hero_name: String = "") -> Client:
	var client := Client.new()
	t.root.add_child(client)
	client.start("127.0.0.1", port, code, cls, hero_name)
	await _until(func() -> bool: return client.seat != -1 and not client.snap.is_empty())
	return client


## Over sockets: a player leaves in the middle of the finale and another one comes.
func _coming_and_going() -> void:
	var port := Ports.spare()
	var server := Server.new()
	t.root.add_child(server)
	t.check(server.start(port, {"gm": "master-code", "hero": "hero-code"}) == OK, "the server starts")
	var sim: Match = server.sim
	sim.guard_attacks = false
	var gm := await _join(port, "master-code")
	var fighter := await _join(port, "hero-code", "fighter", "Боря")
	var wizard := await _join(port, "hero-code", "wizard", "Аня")
	sim.game_master("start", {"scene": "mission"})
	sim.brains.clear()
	sim.game_master("countdown", {})
	var keeper: Actor = sim.actors[sim.KEEPER_ID]
	sim.hurt(keeper, 60, false)
	var same := func() -> bool:
		var now: Actor = sim.actors[sim.KEEPER_ID]
		return now == keeper and now.max_hp == 260 and now.hp == 200 and now.stats["interval"] == 90 and now.stats["might"] == 100
	t.check(same.call(), "two heroes began it")
	wizard.leave()
	t.check(await _until(func() -> bool: return server._seats[2]["peer"] == null) and sim.actors.has(2) and same.call(), "a player leaves: the body stays for them and the keeper is the same")
	var rogue := await _join(port, "hero-code", "rogue", "Гость")
	t.check(rogue.seat == 3 and sim.actors.has(3) and same.call(), "a third hero comes late: the keeper does not grow")
	server.reserve_seconds = 0.0
	var priest := await _join(port, "hero-code", "priest", "Новый")
	t.check(await _until(func() -> bool: return server._seats[2]["expired"]) and priest.seat == 4 and same.call(), "nor when the place of the one who left is no longer kept")
	# The next attempt counts whoever is there: the fighter, the rogue and the priest.
	t.check(server._perform(Server.GM_SEAT, "checkpoint", {}, -1) == "" and not sim.actors.has(2) and sim.mission.odds.is_empty(), "back to the checkpoint without the one who left")
	sim.actors[4].hp = 0
	sim.actors[4].dying = true
	sim.game_master("countdown", {})
	keeper = sim.actors[sim.KEEPER_ID]
	t.check(keeper.max_hp == 390 and keeper.hp == 390 and keeper.stats["interval"] == 60 and keeper.stats["might"] == 100, "the new attempt is against three, the dying one too: %s" % [sim.mission.odds])
	server._perform(Server.GM_SEAT, "checkpoint", {}, -1)
	sim.actors[4].set_dead()
	sim.game_master("countdown", {})
	t.check(sim.actors[sim.KEEPER_ID].max_hp == 260, "the dead are not counted")
	for node: Node in [gm, fighter, wizard, rogue, priest, server]:
		node.queue_free()
	await t.create_timer(0.2).timeout
	t.groups_done += 1
