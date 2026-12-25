extends RefCounted
## The situations of the lighthouse: every one of them with a success, a failure, the exact
## number, a second try, the master's say, and what a save, a checkpoint and a rest keep.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const S := preload("res://core/situations.gd")
const Skills := preload("res://core/skills.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Situations := preload("res://sim/situations.gd")
const Mission := preload("res://sim/mission.gd")
const Save := preload("res://sim/save.gd")
const Landing := preload("res://core/landing.gd")
const Stocks := preload("res://core/stocks.gd")

const HERO := 1
const FRIEND := 2
const OTHER := 3
const MINDED := ["call", "order", "aside", "yield", "vow", "boast"] # these need living enemies

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	await _table()
	await _each()
	await _knowledge()
	await _thread()
	await _changes()
	await _cards()
	await _kept()
	await _laid_down()


func _new_match(scene := "mission") -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	sim.add_hero(HERO, "priest", "Ася")
	sim.add_hero(FRIEND, "rogue", "Лев")
	sim.add_hero(OTHER, "wizard", "Мира")
	for i in 200:
		await t.physics_frame
		var path := NavigationServer3D.map_get_path(sim.get_world_3d().navigation_map, C.SPAWN_GUARD, C.SPAWN_FIGHTER, true)
		if not path.is_empty() and path[-1].distance_to(C.SPAWN_FIGHTER) < 1.0:
			break
	sim.game_master("start", {"scene": scene})
	for hero: Actor in sim._heroes():
		hero.use_inspiration = false
	sim.guard_attacks = false
	sim.take_events()
	return sim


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


func _table() -> void:
	var sim: Match = await _new_match()
	var numbers := {}
	var skills := {}
	for id: String in S.ALL:
		var entry: Dictionary = S.ALL[id]
		numbers[entry["n"]] = true
		skills[entry["skill"]] = true
		var number: String = entry["n"]
		var whole: bool = Skills.LIST.has(entry["skill"]) and entry["dc"] >= 10 and entry["dc"] <= 20 and entry["goal"] != "" and entry["other"] != "" and entry["title"] != ""
		if not entry.has("built"):
			whole = whole and entry["win"] != "" and entry["lose"] != "" and (entry.has("at") or entry["who"] in ["mechanic", "guard", "lookout", "keeper", "foe"]) and (not entry.has("personal") or entry.has("note")) \
				and (entry.has("ticks") == entry.has("doing")) and (entry.has("ticks") or entry.has("action"))
		t.check(whole and number.get_slice(".", 1).to_int() in [1, 2, 3] and number.get_slice(".", 0).to_int() == Skills.LIST.keys().find(entry["skill"]) + 1, "%s %s is described in full" % [number, id])
		for point: Vector3 in entry.get("at", []):
			t.check(absf(Map.height_at(point.x, point.z) - point.y) < 0.01 and Map.walkable(point.x, point.z), "%s: %s is on the ground" % [id, point])
			var stand := false # the crate itself is no place to stand on, but its side is
			for i in 12:
				var side := point + Vector3(sin(i), 0, cos(i)) * (S.reach(id) - 0.4) * (i % 3) / 2.0
				stand = stand or Map.walkable(side.x, side.z) and Landing.room(sim.get_world_3d().direct_space_state, side, C.ACTOR_RADIUS, [], C.LAYER_WORLD)
			t.check(stand, "%s: there is room for a hero" % id)
	t.check(numbers.size() == S.ALL.size() and skills.size() == 18, "25 different situations and all 18 skills: %d, %d" % [numbers.size(), skills.size()])
	_done(sim)
	t.groups_done += 1


func _put(sim: Match, id: int, at: Vector3) -> Actor:
	var actor: Actor = sim.actors[id]
	actor.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	return actor


## The stage, the place and the people one situation needs. HERO is ready to try it.
func _stage(sim: Match, id: String) -> Actor:
	var entry: Dictionary = S.ALL[id]
	var guard: Actor = _put(sim, sim.GUARD_ID, Vector3(9, 0, 7.5))
	var lookout: Actor = _put(sim, sim.LOOKOUT_ID, Vector3(10.5, 0, 7.5))
	guard.order = "hold"
	lookout.order = "hold"
	_put(sim, FRIEND, Vector3(-24, 0, 3)) # too far from anything to see or help
	_put(sim, OTHER, Vector3(-22, 0, -3))
	sim.mission.stage = "gallery" if id in ["mirage", "bells", "bird", "figure"] else "yard"
	if id not in MINDED:
		sim.brains.clear()
	var hero: Actor
	match id:
		"crates":
			guard.position = Vector3(9, 0, 0.5)
			lookout.position = Vector3(8, 0, -1)
			return _put(sim, HERO, Vector3(-4.6, 0, 0.5)) # the crate stands between them and the guard
		"order":
			guard.position = Vector3(-2, 0, 0)
			return _put(sim, HERO, Vector3(-13.5, 0, 0))
		"aside", "boast":
			lookout.position = Vector3(6, 0, -5)
			return _put(sim, HERO, Vector3(-3, 0, -5))
		"yield":
			guard.position = Vector3(-6, 0, 3)
			guard.hp = guard.max_hp / 2
			_put(sim, FRIEND, Vector3(-6, 0, 5))
			return _put(sim, HERO, Vector3(-8, 0, 3))
		"vow":
			sim.mission.stage = "gallery"
			sim.game_master("countdown", {})
			sim.brains[sim.KEEPER_ID].last_seen = Vector3.ZERO
			hero = _put(sim, HERO, Map.ring_point(20.0))
			return hero
	var at: Vector3 = entry["at"][0] if entry.has("at") else Map.MECHANIC + Vector3(0, 0, 1.4)
	return _put(sim, HERO, at)


## Rolls exactly this total and lets the hands do their work.
func _try(sim: Match, id: String, total: int, seat := HERO) -> Array[Dictionary]:
	var hero: Actor = sim.actors[seat]
	sim.dice._queue.clear()
	sim.dice.script_faces([total - Skills.bonus(hero.stats, S.ALL[id]["skill"])])
	var reason := sim.command(seat, "try", {"id": id})
	var out: Array[Dictionary] = [{"kind": "answer", "data": {"reason": reason}}]
	out.append_array(sim.take_events())
	out.append_array(_steps(sim, int(S.ALL[id].get("ticks", 0)) + 1))
	return out


## What the world looks like after a success or a failure.
func _after(sim: Match, id: String, success: bool, hero: Actor, before: Dictionary, log: Array[Dictionary]) -> bool:
	var guard: Actor = sim.actors[sim.GUARD_ID]
	var lookout: Actor = sim.actors[sim.LOOKOUT_ID]
	var alarm := not _of(log, "alert").is_empty()
	var noted := Situations.knows(sim, id, HERO)
	match id:
		"sailor":
			return hero.potions == before["potions"] + 1 and noted if success else hero.hp < before["hp"] and hero.slow_until > sim.tick
		"crane":
			return hero.position.x > -12.0 and absf(hero.position.z) < 9.0 and hero.position.z < -Map.GATE_HALF and not alarm if success else hero.position.x < -12.5 and hero.prone and hero.hp < before["hp"] and alarm
		"thread":
			return not alarm if success else alarm and Situations.state(sim, "thread") == "lost"
		"patrol":
			return hero.hidden >= 15 and not alarm if success else hero.hidden == 0 and alarm
		"crates":
			return hero.hidden >= 15 if success else hero.hidden == 0
		"mirage":
			return sim.mission.turn_ticks() * 2 == C.TURN_TICKS if success else hero.has("blinded")
		"signal", "crest", "tracks":
			return noted if success else not noted
		"foam":
			return sim.mission.wave_warning() == C.WAVE_WARNING + C.FOREWARNED if success else hero.hp < before["hp"] and hero.slow_until > sim.tick
		"bells":
			return Situations.won(sim, "bells") if success else hero.has("deafened")
		"vow":
			var brain: RefCounted = sim.brains[sim.KEEPER_ID]
			return brain.listens_until > sim.tick + C.VOW_TICKS - 5 if success else brain.listens_until == 0 and brain.wave_at <= sim.tick + C.WAVE_EVERY
		"bird":
			return Situations.won(sim, "bird") if success else hero.hp == before["hp"] - 1
		"fear":
			return sim.mission.leaning("talk", HERO) == 1 and sim.mission.leaning("talk", FRIEND) == 0 if success else sim.mission.leaning("talk", HERO) == -1
		"boast":
			return sim.mission.leaning("aside", HERO) == 1 if success else sim.mission.leaning("aside", HERO) == -1
		"chain":
			return sim.mission.rope_dc() == C.WEAK_ROPE_DC if success else alarm and sim.mission.rope_dc() == C.ROPE_BREAK_DC
		"figure":
			return Situations.won(sim, "figure") and not sim.actors.has(sim.EXTRA_ID) if success else sim.actors.has(sim.EXTRA_ID)
		"order":
			return sim.brains[guard.id].errand_until > sim.tick if success else sim.brains[guard.id].target_id == HERO and sim.brains[guard.id].errand_until == 0
		"aside":
			return lookout.flee_until > sim.tick if success else lookout.flee_until == 0 and sim.brains[lookout.id].target_id == HERO
		"yield":
			return guard.captured if success else not guard.captured
		"call":
			return sim.brains[guard.id].lulled_until > sim.tick if success else alarm and sim.brains[guard.id].lulled_until == 0
		"talk":
			return sim.mission.talk == "told" and sim.mission.clues.has(Mission.HINT) if success else sim.mission.talk == "failed"
	return false


func _each() -> void:
	var played := 0
	for id: String in S.ALL:
		if S.ALL[id].has("built"):
			continue
		var dc: int = S.ALL[id]["dc"]
		for success: bool in [true, false]:
			var sim: Match = await _new_match()
			var hero := _stage(sim, id)
			t.check(id in Situations.options(sim, hero), "%s is offered here: %s, %s" % [id, Situations.options(sim, hero), Situations.refusal(sim, hero, id)])
			var here := hero.position
			hero.position = Vector3(1, 0, 7) if id not in ["order", "boast"] else Vector3(-20, 0, 3)
			t.check(id not in Situations.options(sim, hero) and sim.command(HERO, "try", {"id": id}) != "" and hero.channel_until == 0, "%s is not done from afar" % id)
			hero.position = here
			sim.take_events()
			var before := {"hp": hero.hp, "potions": hero.potions}
			var log := _try(sim, id, dc if success else dc - 1)
			var checks := _of(log, "check")
			t.check(checks.size() == 1 and checks[0]["data"]["success"] == success and checks[0]["data"]["dc"] == dc and checks[0]["data"]["face"] + checks[0]["data"]["bonus"] == (dc if success else dc - 1),
				"%s: %d against %d is a %s: %s" % [id, dc if success else dc - 1, dc, "success" if success else "failure", log.map(func(event: Dictionary) -> String: return "%s %s" % [event["kind"], event["data"].get("reason", "")])])
			var deeds := _of(log, "deed")
			t.check(deeds.size() == 1 and deeds[0]["data"]["text"] == S.ALL[id]["win" if success else "lose"] and deeds[0].has("only") == S.ALL[id].has("personal"), "%s tells what came of it" % id)
			t.check(_after(sim, id, success, hero, before, log), "%s: the world %s" % [id, "changes" if success else "answers a failure"])
			t.check(not hero.dead and hero.hp > 0, "%s kills nobody" % id)
			if not S.ALL[id].has("again"):
				# The same hero has had a turn; another may try unless it is settled.
				hero.fall_out()
				hero.prone = false
				hero.ailments.clear()
				hero.hidden = 0
				hero.position = here
				var reason := Situations.refusal(sim, hero, id)
				t.check(reason != "" and sim.command(HERO, "try", {"id": id}) != "", "%s: not twice for one hero: %s" % [id, reason])
				if S.ALL[id].has("personal"):
					sim.actors[OTHER].position = here
					t.check(Situations.refusal(sim, sim.actors[OTHER], id) == "" or id == "boast", "%s: another hero may still learn it: %s" % [id, Situations.refusal(sim, sim.actors[OTHER], id)])
				elif success:
					t.check(Situations.settled(sim, id, OTHER), "%s is settled for everybody" % id)
			played += 1
			_done(sim)
			await t.process_frame
	t.check(played == 44, "22 situations with both outcomes: %d" % played)
	t.groups_done += 1


## Who was there knows; who was not does not, and nothing is written down twice.
func _knowledge() -> void:
	var sim: Match = await _new_match()
	_stage(sim, "crest")
	_put(sim, FRIEND, Map.MECHANIC + Vector3(1.4, 0, 1.4))
	_try(sim, "crest", 12)
	var note: String = S.ALL["crest"]["note"]
	t.check(sim.mission.journal(sim, HERO) == [note] and sim.mission.journal(sim, FRIEND) == [note] and sim.mission.journal(sim, OTHER).is_empty(), "those who looked know the mark, the third does not")
	t.check(sim.mission.journal(sim, 0) == [note + " (Ася, Лев)"], "the master sees who knows: %s" % [sim.mission.journal(sim, 0)])
	t.check(sim.snapshot(false, OTHER)["mission"]["clues"].is_empty() and not sim.snapshot(false, OTHER)["mission"]["deeds"].has("crest") and sim.snapshot(false, HERO)["mission"]["deeds"] == {"crest": "won"} \
		and note not in str(sim.snapshot(false, OTHER)), "nor does his computer")
	# He looks for himself: no second line in anybody's journal.
	_put(sim, OTHER, Map.MECHANIC + Vector3(-1.0, 0, 1.4))
	sim.command(HERO, "try", {"id": "crest"})
	var log := _try(sim, "crest", 12, OTHER)
	var clues := _of(log, "clue")
	t.check(clues.size() == 1 and clues[0]["only"] == [OTHER] and sim.mission.notes.size() == 1 and sim.mission.journal(sim, HERO) == [note] and sim.mission.journal(sim, OTHER) == [note], "one note, one new reader")
	# The keeper names the same person at the end: still one line.
	sim.mission.learn(sim, note)
	t.check(sim.mission.journal(sim, HERO) == [note] and sim.mission.journal(sim, 0) == [note], "told to all, it stays one line")
	_done(sim)

	# A trained friend helps; one who is busy, hidden or untrained does not count.
	sim = await _new_match()
	_stage(sim, "crest")
	t.check(Situations.odds(sim, sim.actors[HERO], "crest") == 0, "alone it is a plain roll")
	_put(sim, OTHER, Map.MECHANIC + Vector3(1.0, 0, 1.4))
	t.check(Situations.helper(sim, sim.actors[HERO], "crest") == sim.actors[OTHER] and Situations.odds(sim, sim.actors[HERO], "crest") == 1, "a scholar at the elbow is an advantage")
	sim.dice.script_faces([3, 12])
	sim.command(HERO, "try", {"id": "crest"})
	log = _steps(sim, 61)
	t.check(_of(log, "check")[0]["data"]["face"] == 12 and _of(log, "check")[0]["data"]["helper"] == OTHER, "the better of two dice, and the helper is named")
	sim.actors[OTHER].hp = 0
	sim.actors[OTHER].dying = true
	sim.actors[OTHER].next_death_save = sim.tick + 9999
	t.check(Situations.helper(sim, sim.actors[HERO], "crest") == null, "the fallen help nobody")
	# Reading him well or badly tells in the talk.
	sim.mission.tried["fear"] = [HERO]
	t.check(Situations.odds(sim, sim.actors[HERO], "talk") == -1, "a caught stare is a disadvantage")
	Situations.learn(sim, "fear", "…", [HERO])
	t.check(Situations.odds(sim, sim.actors[HERO], "talk") == 1, "knowing his fear is an advantage")
	_done(sim)
	t.groups_done += 1


func _thread() -> void:
	for case: Array in [["a careless hero", 1], ["a hidden one", 0], ["after the bell is off", 0], ["a cat", 0], ["above it, on the stairs", 0]]:
		var sim: Match = await _new_match()
		sim.brains.clear()
		sim.mission.stage = "yard"
		var hero := _put(sim, HERO, Vector3(6.6, 0, -12.0))
		match case[0]:
			"a hidden one":
				hero.hidden = 18
			"after the bell is off":
				sim.mission.deeds["thread"] = {"state": "won", "by": FRIEND}
			"a cat":
				hero.wear("cat")
				hero.form_until = sim.tick + 9999
			"above it, on the stairs":
				hero.position = Vector3(13.0, Map.height_at(13.0, 0), 0)
		var bells := 0
		for i in 60:
			sim.set_input(HERO, Vector2(1, 0), -PI / 2, false)
			bells += _of(_steps(sim, 1), "thread").size()
		t.check(bells == case[1] and (hero.position.x > 9.5), "%s: %d rings, x=%.1f" % [case[0], bells, hero.position.x])
		if case[1] == 1:
			for i in 60:
				sim.set_input(HERO, Vector2(-1, 0), PI / 2, false)
				bells += _of(_steps(sim, 1), "thread").size()
			t.check(bells == 1, "a torn thread rings once")
		_done(sim)
	t.groups_done += 1


## What was understood on the pier is felt in the finale.
func _changes() -> void:
	for wise: bool in [false, true]:
		var sim: Match = await _new_match()
		sim.brains.clear()
		if wise:
			for id: String in ["foam", "bells", "figure", "mirage", "sailor"]:
				sim.mission.deeds[id] = {"state": "won", "by": HERO}
		for seat: int in [HERO, FRIEND, OTHER]:
			_put(sim, seat, Map.ring_point(150.0 + seat * 12.0))
		sim.mission.stage = "gallery"
		sim.game_master("countdown", {})
		sim.brains.clear()
		var start: int = sim.tick
		t.check(_of(sim.take_events(), "deed").size() == (0 if wise else 1) and Situations.state(sim, "sailor") == ("won" if wise else "lost"), "the sea takes the sailor nobody has pulled out")
		var warned: Array = []
		var flashes: Array = []
		for i in 2 * C.BELL_TICKS + 20:
			for event: Dictionary in _steps(sim, 1):
				if event["kind"] == "beam_warning":
					warned.append(sim.tick - start)
				elif event["kind"] == "beam":
					flashes.append(sim.tick - start)
		var lead := C.BEAM_WARNING + (C.FOREWARNED if wise else 0)
		t.check(flashes == [C.BELL_TICKS, 2 * C.BELL_TICKS] and warned == [C.BELL_TICKS - lead, 2 * C.BELL_TICKS - lead], "beams on the bell, warned %d ticks ahead: %s, %s" % [lead, warned, flashes])
		var keeper: Actor = sim.actors[sim.KEEPER_ID]
		sim.Threats.start_wave(sim, keeper, Vector3(-1, 0, 0), HERO)
		t.check(keeper.windup_until - sim.tick == C.WAVE_WARNING + (C.FOREWARNED if wise else 0), "the wave too")
		keeper.windup_until = 0
		sim.hazards.clear()
		keeper.hp = keeper.max_hp / 2
		var waited := 0
		while not sim.actors.has(sim.EXTRA_ID) and waited < 900:
			_steps(sim, 1)
			waited += 1
		t.check(waited <= 2 if not wise else absi(waited - C.JAM_TICKS) <= 2, "the second lookout comes %s: %d" % ["at once" if not wise else "20 s late", waited])
		sim.mission.braces["mirror_south"] = 0
		_put(sim, HERO, Map.MIRRORS["mirror_south"]["handle"])
		sim.command(HERO, "use", {})
		t.check(sim.actors[HERO].channel_until - sim.tick == (C.TURN_TICKS / 2 if wise else C.TURN_TICKS), "and the mirror turns %s" % ["as ever", "twice as fast"][int(wise)])
		_done(sim)
	# Understanding the bells in the middle of a warning neither skips a beam nor doubles it.
	var sim: Match = await _new_match()
	sim.mission.stage = "gallery"
	sim.game_master("countdown", {})
	sim.brains.clear()
	var beams := 0
	for i in 2 * C.BELL_TICKS + 5:
		if i == C.BELL_TICKS - C.BEAM_WARNING - 10:
			sim.mission.deeds["bells"] = {"state": "won", "by": HERO}
		beams += _of(_steps(sim, 1), "beam").size()
	t.check(beams == 2, "two bells, two beams: %d" % beams)
	_done(sim)

	# The enemy who was told a tale: gone on an errand, back at the first scratch.
	sim = await _new_match()
	var guard: Actor = sim.actors[sim.GUARD_ID]
	sim._remove(sim.LOOKOUT_ID)
	_put(sim, FRIEND, Vector3(-25, 0, -3))
	_put(sim, OTHER, Vector3(-25, 0, 3))
	guard.position = Vector3(-3, 0, -5)
	var hero := _put(sim, HERO, Vector3(-9.5, 0, -7.5))
	_try(sim, "order", 14)
	sim.mission.stage = "yard"
	for i in 240:
		_steps(sim, 1)
		if guard.position.x < -13.0:
			break
	t.check(guard.position.x < -13.0 and sim.brains[guard.id].target_id == 0, "the guard walks past the hero to the pier: %s, %s" % [guard.position, sim.brains[guard.id].intent])
	hero.position = guard.position + Vector3(6, 0, 0)
	sim.hurt(guard, 3, false)
	_steps(sim, 8)
	t.check(sim.brains[guard.id].target_id == HERO and sim.brains[guard.id].errand_until == 0, "pain ends the tale")
	_done(sim)

	sim = await _new_match()
	guard = sim.actors[sim.GUARD_ID]
	_put(sim, FRIEND, Vector3(-25, 0, -3))
	_put(sim, OTHER, Vector3(-25, 0, 3))
	guard.position = Vector3(4, 0, 6)
	sim.actors[sim.LOOKOUT_ID].position = Vector3(8, 0, -6)
	hero = _put(sim, HERO, Vector3(-13, 0, 3.0))
	for foe_id: int in sim.brains:
		sim.brains[foe_id].lulled_until = sim.tick + C.LULL_TICKS
	hero.position = Vector3(-6, 0, 5)
	_steps(sim, 30)
	t.check(sim.brains.values().all(func(brain: RefCounted) -> bool: return brain.target_id == 0), "an answered roll call: nobody looks at the hero in the yard")
	hero.position = guard.position + Vector3(-3, 0, 0)
	_steps(sim, 8)
	t.check(sim.brains[guard.id].target_id == HERO, "but at arm's length a stranger is a stranger")
	_done(sim)
	t.groups_done += 1


## The card of the master: as planned, changed, given for free, refused, late.
func _cards() -> void:
	var sim: Match = await _new_match()
	var hero := _stage(sim, "crest")
	sim.attended = true
	sim.brains.clear()
	sim.command(HERO, "try", {"id": "crest"})
	t.check(sim.proposals.pending().is_empty(), "first the hands, then the card")
	var log := _steps(sim, 61)
	var card: Dictionary = sim.snapshot(true)["proposals"][0]
	t.check(card["sit"] == "crest" and card["about"] == "deed" and card["answer_by"] == sim.tick - 1 + C.ASK_TICKS and _of(log, "proposal").size() == 1 and _of(log, "check").is_empty(), "the master is asked: %s" % card)
	t.check(sim.snapshot(false, HERO)["can"].is_empty() and sim.snapshot(false, HERO)["mine"]["state"] == "open" and sim.command(HERO, "try", {"id": "fear"}) != "", "one question at a time")
	hero.position += Vector3(5, 0, 0)
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "investigation", "dc": 12, "mode": 0, "win": "plan", "lose": "plan"}) != "" and sim.proposals.pending().size() == 1, "nobody examines from afar, but the card waits")
	hero.position -= Vector3(5, 0, 0)
	sim.dice.script_faces([11]) # and one point less for a priest
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "history", "dc": 10, "mode": 0, "hidden": true, "win": "plan", "lose": "plan", "note": "Рука мастера Иды."}) == "", "another skill and another number")
	log = sim.take_events()
	t.check(_of(log, "check")[0]["only"] == [] and _of(log, "check")[0]["data"]["dc"] == 10 and _of(log, "deed")[0]["data"]["text"].ends_with("Рука мастера Иды.") and Situations.knows(sim, "crest", HERO), "one press: rolled out of sight and settled")
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "history", "dc": 10, "mode": 0, "win": "plan", "lose": "plan"}) != "" and sim.mission.notes.size() == 1, "a double press does nothing more")
	# Given for free, and refused.
	sim.command(HERO, "try", {"id": "fear"})
	_steps(sim, 31)
	var queued: int = sim.dice.queued()
	t.check(sim.game_master("allow", {"pid": sim.proposals.pending()[0]["id"], "win": "plan", "note": ""}) == "" and Situations.knows(sim, "fear", HERO) and sim.dice.queued() == queued, "the obvious needs no dice")
	sim.command(HERO, "try", {"id": "talk"})
	_steps(sim, 31)
	t.check(sim.game_master("reject", {"pid": sim.proposals.pending()[0]["id"], "note": "Он отворачивается"}) == "" and sim.mission.stance == "refuse" and "talk" not in Situations.options(sim, hero), "a refusal closes the talk")
	_done(sim)

	# A consequence of the master's own, and the usual two steps for it.
	sim = await _new_match()
	hero = _stage(sim, "sailor")
	sim.attended = true
	sim.brains.clear()
	sim.command(HERO, "try", {"id": "sailor"})
	_steps(sim, 76)
	card = sim.proposals.pending()[0]
	sim.dice.script_faces([1])
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "athletics", "dc": 13, "mode": 0, "win": "plan", "lose": "prone_hero", "note": ""}) == "" and card["state"] == "rolled" and Situations.state(sim, "sailor") == "", "a changed outcome waits to be applied")
	t.check(sim.game_master("apply", {"pid": card["id"]}) == "" and card["state"] == "done", "and is")
	_steps(sim, 1)
	t.check(hero.prone and Situations.state(sim, "sailor") == "", "the hero lies, the sailor holds on")
	hero.prone = false
	t.check(sim.proposals.add(sim, HERO, "deed", "x") != "" and sim.proposals.add(sim, HERO, "", "Кидаю конец") == "", "the word itself is not for free speech")
	card = sim.proposals.pending()[0]
	t.check(sim.game_master("allow", {"pid": card["id"], "win": "plan", "note": ""}) != "" and card["state"] == "open", "and a free idea has no plan to follow")
	sim.game_master("reject", {"pid": card["id"], "note": ""})
	# Two heroes at one rail: the first success closes the other card.
	_put(sim, FRIEND, hero.position + Vector3(1.0, 0, 0))
	_put(sim, OTHER, hero.position + Vector3(-1.0, 0, 0))
	sim.command(FRIEND, "try", {"id": "sailor"})
	sim.command(OTHER, "try", {"id": "sailor"})
	_steps(sim, 76)
	t.check(sim.proposals.pending().size() == 2, "two cards")
	sim.game_master("allow", {"pid": sim.proposals.pending()[0]["id"], "win": "plan", "note": ""})
	log = _steps(sim, 1)
	t.check(sim.proposals.pending().is_empty() and _of(log, "proposal_done")[-1]["data"]["verdict"] == "closed" and sim.actors[FRIEND].potions + sim.actors[OTHER].potions == 2 * Stocks.EVERYBODY["potions"]["full"] + 1, "one sailor, one flask")
	_done(sim)

	# Nobody waits for ever: the plan is followed when time is out, or when the master leaves.
	for case: Array in [["silence", C.ASK_TICKS], ["a fight", C.ASK_FIGHT_TICKS], ["an empty chair", 1], ["a free hand", 1]]:
		sim = await _new_match()
		hero = _stage(sim, "chain")
		sim.attended = true
		if case[0] == "a fight":
			sim._spawn_monster(sim.SPAWNED_ID, "guard", Vector3(9, 0, -7), C.SPAWN_FIGHTER, {})
			sim.actors[sim.SPAWNED_ID].order = "hold"
			sim.brains[sim.SPAWNED_ID].target_id = HERO
			_steps(sim, 7)
		sim.command(HERO, "try", {"id": "chain"})
		_steps(sim, 45)
		t.check(sim.proposals.pending().size() == 1, "%s: the card is there" % case[0])
		if case[0] == "an empty chair":
			sim.attended = false
		elif case[0] == "a free hand":
			sim.game_master("hands_off", {"value": true})
		sim.dice._queue.clear()
		sim.dice.script_faces([20])
		var waited := 0
		while not Situations.won(sim, "chain") and waited < 900:
			_steps(sim, 1)
			waited += 1
		t.check(absi(waited - int(case[1])) <= 1, "%s: decided after %d ticks" % [case[0], waited])
		_done(sim)
	# Whoever has left by then is told so.
	sim = await _new_match()
	hero = _stage(sim, "foam")
	sim.attended = true
	sim.command(HERO, "try", {"id": "foam"})
	_steps(sim, 61)
	hero.position = Vector3(-15, 0, 0)
	log = _steps(sim, C.ASK_TICKS + 1)
	t.check(sim.proposals.pending().is_empty() and _of(log, "proposal_done").size() == 1 and Situations.state(sim, "foam") == "" and not sim.mission.tried.has("foam"), "a card without its hero is closed, and nothing is lost")
	# The enemy the master plays speaks for himself.
	_done(sim)
	sim = await _new_match()
	hero = _stage(sim, "order")
	t.check("order" in Situations.options(sim, hero), "a mind of its own can be fooled")
	sim.game_master("take", {"id": sim.GUARD_ID})
	t.check("order" not in Situations.options(sim, hero), "the master cannot")
	_done(sim)
	t.groups_done += 1


func _kept() -> void:
	var sim: Match = await _new_match()
	_stage(sim, "crest")
	_try(sim, "crest", 12)
	_stage(sim, "sailor")
	_try(sim, "sailor", 12)
	sim.game_master("hands_off", {"value": true})
	var saved: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var later: Match = await _new_match()
	later.load_state(saved)
	t.check(later.mission.deeds == {"crest": {"state": "won", "by": HERO}} and later.mission.tried == {"sailor": [HERO]} and later.mission.journal(later, HERO).size() == 1 and later.mission.journal(later, OTHER).is_empty() and later.hands_off, "a save keeps deeds, tries and secrets")
	later.paused = false
	_put(later, HERO, S.ALL["sailor"]["at"][0])
	t.check(later.command(HERO, "try", {"id": "sailor"}) != "", "loading is no second try")
	t.check(later.game_master("rest", {}) == "" and later.command(HERO, "try", {"id": "sailor"}) == "", "a rest is")
	_done(later)
	# A save made before there were situations.
	for field: String in ["deeds", "tried", "notes", "beam_lead", "jammed_until"]:
		saved["mission"].erase(field)
	saved["match"].erase("hands_off")
	later = await _new_match()
	later.load_state(saved)
	t.check(later.mission.deeds.is_empty() and later.mission.beam_lead == C.BEAM_WARNING and not later.hands_off, "an older save opens with everything still to do")
	_done(later)
	# The checkpoint before the finale.
	sim.mission.stage = "gallery"
	sim.game_master("countdown", {})
	t.check(Situations.state(sim, "sailor") == "lost", "too late for the sailor")
	sim.mission.deeds["bells"] = {"state": "won", "by": HERO}
	t.check(sim.game_master("checkpoint", {}) == "" and Situations.state(sim, "sailor") == "" and Situations.state(sim, "bells") == "" and Situations.won(sim, "crest") and sim.mission.journal(sim, HERO).size() == 1, "the checkpoint gives back what was true then")
	sim.game_master("replay", {})
	t.check(sim.mission.deeds.is_empty() and sim.mission.notes.is_empty() and sim.mission.tried.is_empty(), "a replay forgets it all")
	_done(sim)
	t.groups_done += 1


## The free fight with these foes besides the guard; each of them is badly hurt and stands still.
func _yard(others: Array) -> Match:
	var sim: Match = await _new_match("yard")
	for kind: String in others:
		sim.game_master("spawn", {"what": kind, "place": -2, "at": Vector3(9, 0, 7.5)})
	for foe: Actor in sim.actors.values():
		if foe.is_foe():
			foe.order = "hold"
			foe.hp = foe.max_hp / 4
	_put(sim, sim.GUARD_ID, Vector3(-6, 0, 3))
	_put(sim, FRIEND, Vector3(-6, 0, 5))
	_put(sim, HERO, Vector3(-8, 0, 3))
	_put(sim, OTHER, Vector3(-12, 0, 5))
	sim.take_events()
	return sim


## A hero talks the nearest one into it, the way a player does.
func _demand(sim: Match) -> Array[Dictionary]:
	sim.actors[HERO].attack_ready_at = 0
	return _try(sim, "yield", S.ALL["yield"]["dc"])


## The master's card says "the nearest enemy gives up".
func _grant(sim: Match) -> Array[Dictionary]:
	sim.queue_effect({"effect": "surrender", "seat": HERO, "by": "Ася", "note": "", "about": "guard", "target": 0})
	return _steps(sim, 1)


## The hero asks, and the master at the table follows the plan with one press.
func _allow(sim: Match) -> Array[Dictionary]:
	sim.attended = true
	sim.actors[HERO].attack_ready_at = 0
	sim.command(HERO, "try", {"id": "yield"})
	for card: Dictionary in sim.proposals.pending():
		sim.game_master("allow", {"pid": card["id"], "win": "plan", "note": ""})
	return _steps(sim, 1)


## Giving up ends the free fight only when nobody is left to fight, whoever has asked for it.
func _laid_down() -> void:
	for way: Array in [["a demand", _demand], ["a consequence", _grant], ["a plan", _allow]]:
		var ask: Callable = way[1]
		# The only one.
		var sim: Match = await _yard([])
		var log: Array[Dictionary] = ask.call(sim)
		log.append_array(_steps(sim, 60))
		t.check(sim.phase == "ended" and sim.result == "surrender" and _of(log, "result").size() == 1 and _of(log, "surrender").size() == 1,
			"%s: the last one gives up, and there is one result: %s %s" % [way[0], sim.result, _of(log, "result").size()])
		t.check(sim.actors[sim.GUARD_ID].captured and not sim.actors[sim.GUARD_ID].dead, "%s: he is taken alive" % way[0])
		t.check(sim.game_master("replay", {}) == "" and sim.result == "" and sim.actors[sim.GUARD_ID].in_fight(), "%s: it can be played again" % way[0])
		_done(sim)
		# One of two, then a third comes to help, and the fight lasts as long as they do.
		sim = await _yard(["lookout"])
		var others: Array[Actor] = [sim.actors[sim.SPAWNED_ID]]
		log = ask.call(sim)
		log.append_array(_steps(sim, 60))
		t.check(sim.actors[sim.GUARD_ID].captured and others[0].in_fight(), "%s: one of two gives up" % way[0])
		t.check(sim.phase == "running" and sim.result == "" and _of(log, "result").is_empty(), "%s: the other fights on: %s" % [way[0], sim.result])
		t.check(sim.game_master("spawn", {"what": "guard", "place": -2, "at": Vector3(9, 0, -7)}) == "", "%s: help comes" % way[0])
		others.append(sim.actors[sim.SPAWNED_ID + 1])
		others[1].hp = others[1].max_hp / 4
		others[1].order = "hold"
		for i in 2:
			others[i].position = Vector3(-10, 0, 3)
			_put(sim, HERO, Vector3(-8, 0, 3))
			log = ask.call(sim)
			log.append_array(_steps(sim, 60))
			t.check(others[i].captured and sim.phase == ["running", "ended"][i] and _of(log, "result").size() == i, "%s: %d of the last two has given up: %s" % [way[0], i + 1, sim.phase])
			others[i].position = Vector3(9, 0, 7.5)
		_done(sim)
	# Killed or taken alive, the others count as well; what is falling comes down first.
	var sim: Match = await _yard(["lookout"])
	sim.hurt(sim.actors[sim.SPAWNED_ID], 500, false)
	sim.break_rope("мастер")
	var log := _demand(sim)
	t.check(sim.phase == "running" and _of(log, "result").is_empty(), "the crate is still in the air")
	log = _steps(sim, C.CARGO_FALL_TICKS + 30)
	t.check(sim.phase == "ended" and _of(log, "result").size() == 1, "it lands, and there is one result")
	_done(sim)
	# On the mission a sentry who gives up ends nothing.
	sim = await _new_match()
	_stage(sim, "yield")
	log = _demand(sim)
	sim.actors[sim.LOOKOUT_ID].capture()
	log.append_array(_steps(sim, 60))
	t.check(sim.actors[sim.GUARD_ID].captured and sim.phase == "running" and _of(log, "result").is_empty(), "the mission goes on without its sentries")
	_done(sim)
	t.groups_done += 1
