extends RefCounted
## The lighthouse mission, section 9 of the design: routes, locks, mirrors, the keeper,
## every ending and the last tick before the third bell.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Mission := preload("res://sim/mission.gd")

const FIGHTER := 1
const WIZARD := 2
const SOUTH := "mirror_south"
const NORTH := "mirror_north"

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	await _routes()
	await _skipping()
	await _talk_and_locks()
	await _mirrors()
	await _keeper()
	await _lookout()
	await _endings()
	await _last_tick()
	await _checkpoint_and_replays()


func _new_match(scene: String = "mission") -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	sim.add_hero(FIGHTER, "fighter")
	sim.add_hero(WIZARD, "wizard")
	await _navigation(sim, C.SPAWN_GUARD, C.SPAWN_FIGHTER)
	if scene != "":
		sim.game_master("start", {"scene": scene})
	sim.take_events()
	return sim


## The navigation map is synchronised asynchronously.
func _navigation(sim: Match, from: Vector3, to: Vector3) -> PackedVector3Array:
	var map := sim.get_world_3d().navigation_map
	var path := PackedVector3Array()
	for i in 200:
		await t.physics_frame
		path = NavigationServer3D.map_get_path(map, from, to, true)
		if not path.is_empty() and path[-1].distance_to(to) < 1.0:
			break
	return path


func _done(sim: Match) -> void:
	sim.get_parent().queue_free()


func _steps(sim: Match, count: int) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for i in count:
		sim.step()
		seen.append_array(sim.take_events())
	return seen


func _of(list: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return list.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


## Monsters stop thinking, so a test controls exactly what happens.
func _still(sim: Match) -> void:
	sim.brains.clear()


func _at(sim: Match, id: int, point: Vector3, towards: Variant = null) -> Actor:
	var actor: Actor = sim.actors[id]
	actor.position = Vector3(point.x, Map.height_at(point.x, point.z), point.z)
	if towards != null:
		actor.face_towards(towards)
	return actor


## Steers a hero through waypoints with ordinary input, as a player would.
func _walk(sim: Match, id: int, points: Array) -> bool:
	var actor: Actor = sim.actors[id]
	for point: Vector3 in points:
		for i in 900:
			var to := Vector2(point.x - actor.position.x, point.z - actor.position.z)
			if to.length() < 0.35:
				break
			sim.set_input(id, to.normalized(), atan2(-to.x, -to.y), true)
			sim.step()
			if not Map.walkable(actor.position.x, actor.position.z):
				return false
		if actor.flat_distance(point) >= 0.35:
			return false
	sim.set_input(id, Vector2.ZERO, actor.yaw, false)
	return true


func _finale(sim: Match) -> Actor:
	_still(sim)
	sim.game_master("countdown", {})
	_still(sim)
	sim.take_events()
	return sim.actors[sim.KEEPER_ID]


func _break(sim: Match, id: String) -> void:
	sim.mission.break_brace(sim, id, "тест")
	sim.take_events()


## Hero at a mirror handle with the brace gone, ready to press E.
func _at_mirror(sim: Match, id: int, mirror: String) -> Actor:
	var handle: Vector3 = Map.MIRRORS[mirror]["handle"]
	return _at(sim, id, handle + Vector3(0, 0, -1.0 if handle.z > 0 else 1.0), handle)


func _routes() -> void:
	var sim: Match = await _new_match()
	_still(sim)
	var fighter: Actor = sim.actors[FIGHTER]
	t.check(sim.mission.stage == "pier" and fighter.position.x < -20, "the mission begins on the pier")
	t.check(sim.actors.size() == 4 and sim.actors.has(101), "guard and lookout wait in the courtyard")
	# Pier, past the crate, up the wide stairs, onto the gallery.
	var arrived := _walk(sim, FIGHTER, [Vector3(-13, 0, 0), Vector3(-9, 0, 0), Vector3(-5, 0, 3), Vector3(5, 0, 2.5), Vector3(11, 0, 0), Vector3(19.5, 4, 0)])
	t.check(arrived and is_equal_approx(fighter.position.y, 4.0), "a hero walks from the pier to the gallery: %s" % fighter.position)
	t.check(sim.mission.stage == "yard", "entering the courtyard moves the story on")
	t.check(_walk(sim, FIGHTER, [Vector3(12.5, 0, 0)]) and fighter.position.y < 0.6, "and walks back down")
	# The wicket is shut until its brace is gone.
	var wizard := _at(sim, WIZARD, Vector3(5.5, 0, -7.5))
	for i in 60:
		sim.set_input(WIZARD, Vector2(0, -1), 0.0, false)
		sim.step()
	t.check(wizard.position.z > -9.2, "the shut wicket holds: z=%.2f" % wizard.position.z)
	_break(sim, "wicket")
	arrived = _walk(sim, WIZARD, [Vector3(5.5, 0, -12), Vector3(10, 0, -12), Vector3(22, 4, -12), Vector3(26, 4, -11.5), Vector3(27, 4, -9)])
	t.check(arrived and is_equal_approx(wizard.position.y, 4.0), "the side ramp leads to the gallery too: %s" % wizard.position)
	var guard_path := await _navigation(sim, Map.LOOKOUT_SPAWN, Map.ring_point(0.0))
	t.check(not guard_path.is_empty() and guard_path[-1].distance_to(Map.ring_point(0.0)) < 1.0, "pursuers can reach the gallery")
	# Rails keep bodies on the deck.
	_at(sim, FIGHTER, Map.ring_point(90.0))
	for i in 90:
		sim.set_input(FIGHTER, Vector2(0, 1), PI, true)
		sim.step()
	t.check(Map.walkable(fighter.position.x, fighter.position.z), "the rail stops a runner: %s" % fighter.position)
	_done(sim)
	sim = await _new_match()
	var path := await _navigation(sim, Vector3(0, 0, -7), Vector3(24, 4, -12))
	var by_stairs := path.size() > 0 and Array(path).all(func(point: Vector3) -> bool: return point.z > -10.0 or point.x > 20.0)
	t.check(by_stairs, "with the wicket shut the way up is by the stairs")
	sim.open_door()
	for i in 20:
		await t.physics_frame
	path = await _navigation(sim, Vector3(5.5, 0, -7), Vector3(9, 0, -12))
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	t.check(length > 0.0 and length < 9.0, "the opened wicket is part of the navigation: %.1f m" % length)
	_done(sim)
	t.groups_done += 1


func _skipping() -> void:
	var sim: Match = await _new_match()
	_still(sim)
	var ctl := sim.ctl_for(false)
	t.check(sim.game_master("skip", {}) == "" and sim.mission.stage == "yard", "the master may skip the pier")
	t.check(sim.actors[FIGHTER].position.x > Map.YARD_LINE and sim.ctl_for(false) != ctl, "heroes are moved and stale input dropped")
	t.check(sim.game_master("skip", {}) != "", "only once")
	_done(sim)
	t.groups_done += 1


func _talk_and_locks() -> void:
	var sim: Match = await _new_match()
	_still(sim)
	_at(sim, FIGHTER, Map.MECHANIC + Vector3(0, 0, 1.2))
	sim.dice.script_faces([20])
	t.check(sim.command(FIGHTER, "try", {"id": "crest"}) == "" and _steps(sim, 61).size() > 0 and sim.mission.journal(sim, FIGHTER) == [Mission.MARK], "examining the frame finds the second mark")
	t.check(sim.command(FIGHTER, "try", {"id": "crest"}) != "", "one mark, found once")
	t.check(sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": 0}) != "", "no roll unless he doubts")
	sim.game_master("stance", {"value": "doubt"})
	sim.take_events()
	sim.dice.script_faces([10])
	sim.game_master("persuade", {"seat": WIZARD, "skill": "persuasion", "mode": 0})
	var check: Dictionary = _of(sim.take_events(), "check")[0]["data"]
	t.check(check["dc"] == 15 and not check["success"] and sim.mission.talk == "failed", "10 + 0 misses DC 15")
	t.check(sim.game_master("persuade", {"seat": WIZARD, "skill": "persuasion", "mode": 0}) != "" and sim.dice.queued() == 0, "no rerolls on his own")
	sim.game_master("retry_talk", {})
	sim.dice.script_faces([4, 18])
	sim.game_master("persuade", {"seat": FIGHTER, "skill": "intimidation", "mode": 1})
	t.check(sim.mission.talk == "told" and sim.mission.clues.has(Mission.HINT), "a friendly second try gives the mirror hint")
	_done(sim)

	# Lockpicking: four seconds, Sleight of Hand DC 15; failing alerts the patrol.
	sim = await _new_match()
	sim.guard_attacks = false
	var guard: Actor = _at(sim, sim.GUARD_ID, Vector3(-4, 0, 6))
	sim.actors[101].position = Vector3(-4, 0, -7)
	sim.brains[sim.GUARD_ID].home = guard.position
	sim.brains[101].home = sim.actors[101].position
	_at(sim, WIZARD, Vector3(-11, 0, 8))
	var fighter := _at(sim, FIGHTER, Vector3(5.5, 0, -8.0), Map.BRACES["wicket"]["point"])
	sim.dice.script_faces([2])
	t.check(sim.command(FIGHTER, "use", {}) == "" and fighter.channel_kind == "pick:wicket", "picking starts at the lock")
	var log := _steps(sim, C.LOCK_TICKS - 1)
	t.check(_of(log, "check").is_empty(), "nothing is rolled before four seconds")
	log = _steps(sim, 2)
	t.check(not _of(log, "check")[0]["data"]["success"] and _of(log, "alert").size() == 1, "failure alerts the patrol")
	t.check(sim.mission.braces["wicket"] == C.BRACE_HP and not sim.mission.gate_open, "the lock survives a failure")
	t.check(sim.brains[101].search_until > sim.tick, "the lookout comes to look")
	_still(sim)
	_at(sim, FIGHTER, Vector3(5.5, 0, -8.0), Map.BRACES["wicket"]["point"])
	sim.command(FIGHTER, "use", {})
	sim.set_input(FIGHTER, Vector2(0, 1), 0.0, false)
	log = _steps(sim, C.LOCK_TICKS + 2)
	t.check(_of(log, "check").is_empty(), "walking away interrupts the work")
	_at(sim, FIGHTER, Vector3(5.5, 0, -8.0), Map.BRACES["wicket"]["point"])
	sim.command(FIGHTER, "use", {})
	sim.dice.script_faces([20])
	log = _steps(sim, C.LOCK_TICKS)
	t.check(sim.mission.gate_open and _of(log, "brace").size() == 1, "a good roll opens the wicket")
	_done(sim)

	# The brace breaks under ordinary attacks, AC 19 and 5 HP, or under the guard's blow.
	sim = await _new_match()
	_still(sim)
	_at(sim, FIGHTER, Vector3(5.5, 0, -8.0), Map.BRACES["wicket"]["point"])
	sim.dice.script_faces([11])
	sim.command(FIGHTER, "attack", {"brace": "wicket"})
	t.check(sim.mission.braces["wicket"] == 5, "11+7 does not beat AC 19")
	_steps(sim, C.SWORD_INTERVAL)
	sim.dice.script_faces([12, 3])
	sim.command(FIGHTER, "attack", {"brace": "wicket"})
	t.check(sim.mission.gate_open, "one solid hit breaks 5 HP")
	_done(sim)
	sim = await _new_match()
	_still(sim)
	var striker := _at(sim, sim.GUARD_ID, Vector3(5.5, 0, -7.9), Map.BRACES["wicket"]["point"])
	var bait := _at(sim, FIGHTER, Vector3(5.5, 0, -6.6))
	striker.face_towards(Map.BRACES["wicket"]["point"])
	sim.Threats.start_swing(sim, striker, null)
	log = _steps(sim, C.GUARD_WINDUP + 1)
	t.check(sim.mission.gate_open and bait.hp == 49, "the guard's missed blow knocks out the bolt")
	_done(sim)
	t.groups_done += 1


func _mirrors() -> void:
	var sim: Match = await _new_match()
	var keeper := _finale(sim)
	t.check(keeper.max_hp == 260 and keeper.hp == keeper.max_hp, "130 HP for each of two heroes")
	t.check(sim.mission.time_left(sim.tick) == C.FINALE_TICKS and sim.mission.stage == "finale", "the whole countdown from the master's word")
	var fighter := _at_mirror(sim, FIGHTER, SOUTH)
	t.check(sim.command(FIGHTER, "use", {}) == "", "the handle can be tried")
	t.check(fighter.channel_kind == "pick:mirror_south", "first the brace has to go")
	_break(sim, SOUTH)
	fighter.channel_until = 0
	sim.command(FIGHTER, "use", {})
	_steps(sim, C.TURN_TICKS - 5)
	sim.hurt(fighter, 3, false)
	var log := _steps(sim, 10)
	t.check(_of(log, "mirror").is_empty() and sim.mission.turned.is_empty(), "damage interrupts the turn")
	t.check(not sim.mission.phase2, "nothing turned yet")
	sim.command(FIGHTER, "use", {})
	log = _steps(sim, C.TURN_TICKS)
	t.check(_of(log, "mirror").size() == 1 and sim.mission.turned.has(SOUTH), "two seconds turn the mirror")
	log.append_array(_steps(sim, 2))
	t.check(_of(log, "phase2").size() == 1, "the first mirror makes the keeper change tactics")
	t.check(_of(log, "reinforcement").size() == 1 and sim.actors.has(sim.EXTRA_ID), "one lookout answers the call")
	_still(sim)
	t.check(sim.command(FIGHTER, "use", {}) != "" or fighter.channel_until <= sim.tick, "a turned mirror stays turned")
	# The anchor tears a brace off.
	var at := Map.BRACES[NORTH]["point"] as Vector3
	keeper.position = Vector3(at.x - 1.6, 4, -11.0)
	keeper.face_towards(at)
	keeper.attack_ready_at = 0
	sim.Threats.start_swing(sim, keeper, null)
	t.check(sim.snapshot(false, FIGHTER)["mission"]["hazards"].any(func(hazard: Dictionary) -> bool: return hazard["kind"] == "sector"), "the anchor's sector is shown to everyone")
	_steps(sim, int(C.MONSTERS["keeper"]["moves"]["attack"]["windup"]) + 1)
	t.check(sim.mission.braces[NORTH] == 0, "a strike into the sector breaks the brace")
	_at_mirror(sim, WIZARD, NORTH)
	sim.command(WIZARD, "use", {})
	log = _steps(sim, C.TURN_TICKS)
	t.check(sim.phase == "ended" and sim.result == "mirrors", "both mirrors end it: %s" % sim.result)
	t.check(sim.mission.clues.has(Mission.MARK), "the employer's name stays in the journal")
	t.check(_of(log, "result").size() == 1, "one outcome")
	_done(sim)
	t.groups_done += 1


func _keeper() -> void:
	var sim: Match = await _new_match()
	var keeper := _finale(sim)
	var fighter := _at(sim, FIGHTER, Map.ring_point(20.0))
	var wizard := _at(sim, WIZARD, Map.ring_point(100.0))
	keeper.position = Map.ring_point(0.0)
	# Wave: a warned strip, direction fixed 0.8 s before, save halves and holds ground.
	sim.Threats.start_wave(sim, keeper, fighter.position - keeper.position, FIGHTER)
	var warning: Dictionary = sim.snapshot(false, FIGHTER)["mission"]["hazards"][0]
	t.check(warning["kind"] == "wave" and warning["until"] - sim.tick == C.WAVE_WARNING, "the wave is warned 1.5 s ahead")
	_steps(sim, C.WAVE_WARNING - C.WAVE_LOCK - 2)
	_at(sim, FIGHTER, Map.ring_point(24.0))
	_steps(sim, 1)
	var aimed: Vector3 = sim.hazards[0]["dir"]
	t.check(aimed.angle_to((fighter.position - keeper.position).normalized()) < 0.05, "it follows before the lock")
	_steps(sim, 2)
	_at(sim, FIGHTER, Map.ring_point(30.0))
	_steps(sim, 3)
	t.check((sim.hazards[0]["dir"] as Vector3).is_equal_approx(aimed), "and holds its direction after")
	_at(sim, FIGHTER, Map.ring_point(22.0))
	var before := fighter.position
	sim.dice.script_faces([4, 4, 4, 1])
	var log := _steps(sim, C.WAVE_LOCK)
	var wave := _of(log, "wave")
	t.check(wave.size() == 1 and fighter.hp == 49 - 12 and wizard.hp == 32, "3d6 on a failed save, only in the strip: %d/%d" % [fighter.hp, wizard.hp])
	t.check(fighter.position.distance_to(before) > 2.0 and Map.walkable(fighter.position.x, fighter.position.z), "and a push along the deck: %.1f m" % fighter.position.distance_to(before))
	# Behind a column the wave does not reach.
	var column := Map.ring_point(45.0)
	keeper.position = Map.ring_point(20.0)
	var hidden := column + (column - keeper.position).normalized() * 1.3
	_at(sim, FIGHTER, hidden)
	sim.Threats.start_wave(sim, keeper, fighter.position - keeper.position, 0)
	var hp := fighter.hp
	sim.dice.script_faces([4, 4, 4])
	log = _steps(sim, C.WAVE_WARNING)
	t.check(fighter.hp == hp and _of(log, "wave").size() == 1, "a column shields: %d" % fighter.hp)
	# Anchor: everyone in the 100 degree sector gets their own attack roll.
	keeper.position = Map.ring_point(0.0)
	_at(sim, FIGHTER, Map.ring_point(9.0))
	_at(sim, WIZARD, Map.ring_point(-9.0))
	keeper.face_towards(Map.ring_point(0.0) + Vector3(0, 0, 1))
	keeper.face_towards(fighter.position)
	keeper.attack_ready_at = 0
	sim.Threats.start_swing(sim, keeper, fighter)
	sim.dice.script_faces([2])
	log = _steps(sim, int(C.MONSTERS["keeper"]["moves"]["attack"]["windup"]) + 1)
	t.check(_of(log, "attack").size() == 1, "behind the sector is safe")
	# Phase two also starts at half health, once.
	sim.hurt(keeper, keeper.max_hp / 2, false)
	log = _steps(sim, 3)
	log.append_array(_steps(sim, 3))
	t.check(_of(log, "phase2").size() == 1 and _of(log, "reinforcement").size() == 1, "half health changes its tactics once")
	_done(sim)
	# Left to itself it warns, waves and swings, and interrupts whoever works a mirror.
	sim = await _new_match()
	sim.game_master("countdown", {})
	sim.guard_attacks = false
	keeper = sim.actors[sim.KEEPER_ID]
	_at(sim, FIGHTER, Map.ring_point(150.0))
	_at(sim, WIZARD, Map.ring_point(200.0))
	var seen := {}
	Engine.physics_ticks_per_second = C.TPS * 4 # until the first bell, with the clock four times faster: the ticks are the same
	Engine.time_scale = 4
	for i in C.BELL_TICKS - 70:
		await t.physics_frame
		for event in _steps(sim, 1):
			seen[event["kind"]] = seen.get(event["kind"], 0) + 1
	Engine.physics_ticks_per_second = C.TPS
	Engine.time_scale = 1
	t.check(seen.get("wave_warning", 0) >= 1 and seen.get("wave", 0) >= 1, "the keeper raises waves on its own")
	t.check(seen.get("windup", 0) >= 1, "and swings the anchor when close")
	sim.mission.phase2 = true
	sim.mission.reinforced = true
	_break(sim, SOUTH)
	_break(sim, NORTH)
	sim.actors[FIGHTER].hp = 49
	sim.actors[WIZARD].hp = 32
	_at_mirror(sim, WIZARD, SOUTH)
	_at(sim, FIGHTER, Map.ring_point(10.0))
	keeper.position = Map.ring_point(62.0)
	sim.brains[keeper.id].target_id = 0
	sim.brains[keeper.id].choose_target(sim, keeper, sim.tick)
	t.check(sim.brains[keeper.id].target_id == WIZARD, "in phase two it goes for the mirror worker")
	_done(sim)
	t.groups_done += 1


func _lookout() -> void:
	var sim: Match = await _new_match("yard")
	sim._spawn_monster(101, "lookout", Vector3(8, 0, -6), Vector3.ZERO)
	var lookout: Actor = sim.actors[101]
	sim.brains.erase(sim.GUARD_ID)
	sim.actors[sim.GUARD_ID].position = Vector3(11, 0, 8)
	var fighter := _at(sim, FIGHTER, Vector3(-2, 0, -6))
	_at(sim, WIZARD, Vector3(-11, 0, 8))
	var log := _steps(sim, 12)
	t.check(_of(log, "aim").size() == 1, "the lookout shows where it will shoot")
	t.check(sim.snapshot(false, FIGHTER)["mission"]["hazards"][0]["kind"] == "aim", "the line is visible to heroes")
	sim.dice.script_faces([15, 4])
	log = _steps(sim, int(C.MONSTERS["lookout"]["moves"]["attack"]["windup"]))
	t.check(_of(log, "arrow").size() == 1 and fighter.hp == 49 - 7, "+5 to hit, 1d6+3: %d" % fighter.hp)
	# Stepping out of the locked line avoids the arrow altogether.
	for tick in 200:
		if not _of(_steps(sim, 1), "aim").is_empty():
			break
	_steps(sim, int(C.MONSTERS["lookout"]["moves"]["attack"]["windup"]) - 10)
	_at(sim, FIGHTER, Vector3(-2, 0, -2))
	log = _steps(sim, 12)
	t.check(_of(log, "arrow").size() == 1 and _of(log, "attack").is_empty() and fighter.hp == 42, "a sidestep beats the arrow")
	# Behind the crate the hero is lost; the lookout does not shoot into the wall.
	_at(sim, FIGHTER, Vector3(-5, 0, 0.7))
	lookout.position = Vector3(3, 0, 0.7)
	sim.hazards.clear()
	lookout.windup_until = 0
	sim.brains[101].target_id = 0
	sim.brains[101].search_until = 0
	log = _steps(sim, 120)
	t.check(sim.brains[101].target_id == 0 or sim.line_clear(lookout.eye(), fighter.eye()), "no aiming at someone it cannot see")
	t.check(sim.game_master("take", {"id": 101}) == "", "the master may take the lookout")
	_at(sim, FIGHTER, lookout.position + Vector3(-9, 0, 0))
	log = _steps(sim, 120)
	t.check(_of(log, "aim").is_empty(), "while controlled it waits for the master")
	sim.game_master("release", {})
	log = _steps(sim, 120)
	t.check(not _of(log, "aim").is_empty(), "and acts again after release")
	_done(sim)
	t.groups_done += 1


func _endings() -> void:
	# The keeper dies; or is taken alive by a melee blow chosen in advance.
	var sim: Match = await _new_match()
	var keeper := _finale(sim)
	keeper.hp = 5
	keeper.position = Map.ring_point(0.0)
	_at(sim, FIGHTER, Map.ring_point(8.0), keeper.position)
	sim.dice.script_faces([15, 8])
	sim.command(FIGHTER, "attack", {"target": sim.KEEPER_ID})
	_steps(sim, 1)
	t.check(sim.result == "slain" and keeper.dead, "a slain keeper ends the finale: %s" % sim.result)
	sim.game_master("replay", {})
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	keeper = _finale(sim)
	keeper.hp = 5
	keeper.position = Map.ring_point(0.0)
	_at(sim, WIZARD, Map.ring_point(30.0), keeper.position)
	t.check(sim.command(WIZARD, "mercy", {"value": true}) == "", "sparing is chosen in advance")
	_at(sim, FIGHTER, Map.ring_point(8.0), keeper.position)
	sim.command(FIGHTER, "mercy", {"value": true})
	sim.dice.script_faces([15, 8])
	sim.command(FIGHTER, "attack", {"target": sim.KEEPER_ID})
	_steps(sim, 1)
	t.check(sim.result == "captured" and not keeper.dead and keeper.hp == 1, "a sword takes it alive with 1 HP")
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	keeper = _finale(sim)
	keeper.hp = 5
	keeper.position = Map.ring_point(0.0)
	_at(sim, WIZARD, Map.ring_point(30.0), keeper.position)
	sim.command(WIZARD, "mercy", {"value": true})
	sim.dice.script_faces([18, 6, 6])
	sim.command(WIZARD, "attack", {"target": sim.KEEPER_ID})
	_steps(sim, 1)
	t.check(sim.result == "slain", "a fire bolt cannot spare: %s" % sim.result)
	# The master accepts the lens, even on pause.
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	_finale(sim)
	sim.game_master("pause", {})
	sim.game_master("lens", {})
	t.check(sim.phase == "ended" and sim.result == "lens", "the lens ends the episode by the master's word")
	# The whole countdown: a bell at one third and at two, each with a beam that warns first.
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	_finale(sim)
	sim.guard_attacks = false
	var start := sim.tick
	var log := _steps(sim, C.FINALE_TICKS - 1)
	var bells := _of(log, "bell")
	t.check(bells.size() == 2 and bells[0]["tick"] - start == C.BELL_TICKS and bells[1]["tick"] - start == 2 * C.BELL_TICKS, "two bells before the last one, evenly apart")
	t.check(_of(log, "beam_warning").size() == 2 and _of(log, "beam").size() == 2 and _of(log, "beam")[0]["tick"] - start == C.BELL_TICKS, "the beam lands with the bell")
	t.check(sim.phase == "running" and sim.mission.time_left(sim.tick) == 1, "one tick left")
	log = _steps(sim, 1)
	t.check(sim.result == "wreck" and _of(log, "result").size() == 1, "the third bell wrecks the ship")
	log = _steps(sim, 60)
	t.check(log.is_empty(), "nothing happens after the result")
	# The beam burns: 2d6, a DEX 13 save avoids it.
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	_finale(sim)
	sim.guard_attacks = true
	var fighter := _at(sim, FIGHTER, Map.ring_point(100.0))
	var wizard := _at(sim, WIZARD, Map.ring_point(250.0))
	sim.Threats.start_beam(sim, 0)
	sim.dice.script_faces([5, 5, 2])
	_steps(sim, C.BEAM_WARNING)
	t.check(fighter.hp == 49 - 10 and wizard.hp == 32, "2d6 radiant on the lit strip: %d/%d" % [fighter.hp, wizard.hp])
	# Everyone down: defeat.
	sim.hurt(fighter, 500, false)
	sim.hurt(wizard, 500, false)
	_steps(sim, 1)
	t.check(sim.result == "defeat", "no hero left to act")
	t.check(sim.game_master("checkpoint", {}) == "" and sim.phase == "running", "the master may return to the checkpoint")
	_done(sim)
	t.groups_done += 1


## Section 11: pause one tick before the third bell, with the last mirror half turned.
func _last_tick() -> void:
	for wounded: bool in [true, false]:
		var sim: Match = await _new_match()
		var keeper := _finale(sim)
		sim.guard_attacks = false
		keeper.position = Map.ring_point(0.0)
		_break(sim, SOUTH)
		_break(sim, NORTH)
		sim.mission.turned[SOUTH] = true
		sim.mission.phase2 = true
		sim.mission.reinforced = true
		_at(sim, WIZARD, Map.ring_point(180.0))
		_steps(sim, C.FINALE_TICKS - C.TURN_TICKS)
		sim.actors[FIGHTER].hp = 49
		_at_mirror(sim, FIGHTER, NORTH)
		sim.command(FIGHTER, "use", {})
		_steps(sim, C.TURN_TICKS - 1)
		t.check(sim.phase == "running" and sim.mission.time_left(sim.tick) == 1, "a tick before the third bell")
		sim.game_master("pause", {})
		var tick := sim.tick
		_steps(sim, 90)
		t.check(sim.tick == tick and sim.mission.time_left(sim.tick) == 1, "only the server pause stops the countdown")
		if wounded:
			# The wound and the clock land on the same tick.
			sim.queue_effect({"effect": "damage_hero", "seat": FIGHTER, "by": "тест"})
			sim.dice.script_faces([4])
		sim.game_master("pause", {})
		var log := _steps(sim, 1)
		t.check(sim.result == ("wreck" if wounded else "mirrors"), "wounded=%s gives %s" % [wounded, sim.result])
		t.check(_of(log, "result").size() == 1, "one result after the pause")
		_done(sim)
	t.groups_done += 1


func _checkpoint_and_replays() -> void:
	var sim: Match = await _new_match()
	_still(sim)
	_at(sim, FIGHTER, Map.MECHANIC + Vector3(0, 0, 1.2))
	sim.dice.script_faces([20])
	sim.command(FIGHTER, "try", {"id": "crest"})
	_steps(sim, 61)
	_break(sim, "wicket")
	sim.hurt(sim.actors[FIGHTER], 20, false)
	sim.hurt(sim.actors[sim.GUARD_ID], 100, false)
	sim.actors[FIGHTER].asks = false
	var keeper := _finale(sim)
	sim.actors[FIGHTER].asks = true
	_break(sim, SOUTH)
	sim.mission.turned[SOUTH] = true
	sim.hurt(sim.actors[WIZARD], 500, false)
	_steps(sim, C.FINALE_TICKS)
	t.check(sim.result == "wreck", "the first attempt fails")
	t.check(sim.game_master("checkpoint", {}) == "", "checkpoint is loaded")
	_still(sim)
	t.check(sim.phase == "running" and sim.mission.stage == "gallery" and sim.result == "", "back before the countdown")
	t.check(sim.actors[FIGHTER].hp == 29 and sim.actors[WIZARD].hp == 32 and sim.actors[sim.GUARD_ID].dead, "wounds as they were then")
	t.check(not sim.actors[FIGHTER].asks and sim.actors[WIZARD].asks, "and who answers with a reaction, the player or the rule")
	t.check(sim.mission.gate_open and sim.mission.journal(sim, FIGHTER) == [Mission.MARK] and sim.mission.turned.is_empty() and sim.mission.braces[SOUTH] == C.BRACE_HP, "progress as it was then")
	t.check(not sim.actors.has(sim.KEEPER_ID) and sim.actors[FIGHTER].position.y > 3.9 and sim.hazards.is_empty(), "no keeper yet, heroes upstairs")
	sim.game_master("countdown", {})
	t.check(sim.actors[sim.KEEPER_ID].hp == sim.actors[sim.KEEPER_ID].max_hp and sim.mission.time_left(sim.tick) == C.FINALE_TICKS, "a full new countdown")
	for i in 3:
		sim.game_master("replay", {})
		await t.physics_frame
	var bodies := 0
	for child in sim.get_children():
		bodies += 1 if child is Actor else 0
	t.check(bodies == 4 and sim.actors.size() == 4, "three replays add no bodies: %d" % bodies)
	t.check(sim.mission.stage == "pier" and sim.mission.clues.is_empty() and not sim.mission.gate_open and sim.hazards.is_empty(), "and leave nothing behind")
	t.check(sim.game_master("checkpoint", {}) != "", "a new run has no checkpoint")
	sim.game_master("lobby", {})
	sim.game_master("start", {})
	t.check(sim.actors.size() == 3 and sim.mission.stage == "" and sim.game_master("countdown", {}) != "", "the free fight has no countdown")
	_done(sim)
	t.groups_done += 1
