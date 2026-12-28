extends "res://tests/test_targets.gd"
## The keeper throws a harpoon at whoever stays out of the reach of its anchor, in the new way. A narrow strip shows where it will fly
## and leaves time to step aside; the first in it is wounded, hauled three metres and free again. It costs the action, not again for
## a while, and never comes together with a wave. In the old way there is nothing of it.

const Harpoon := preload("res://sim/harpoon.gd")
const HarpoonView := preload("res://view/harpoon_view.gd")

const HERE := Vector3(-8, 0, 6) # with twenty metres of open deck to the east
const KEEPER := GUARD + 5


func run(tree: SceneTree) -> void:
	t = tree
	await _when()
	await _in_vain()
	await _sides()
	await _out_of_it()
	await _hauled()
	await _on_its_way()
	await _answered()
	await _rider()
	await _edge()
	await _and_waves()
	await _by_key()
	await _kept()
	await _guards()


## The keeper, and a hero so many metres east of it who answers nothing by himself.
func _pair(far := 6.0, kind := "fighter", combat := Combat.NEW) -> Match:
	var sim := await _yard([kind, "rogue"], combat)
	var foe := _one(sim, "keeper", HERE)
	foe.face_towards(HERE + Vector3(5, 0, 0))
	foe.attack_ready_at = 0
	_put(sim, 1, HERE + Vector3(far, 0, 0), HERE)
	for hero: Actor in sim._heroes():
		hero.asks = false
		hero.react = "off"
	return sim


func _row() -> Dictionary:
	return C.MONSTERS["keeper"]["moves"]["harpoon"]


func _until_begun(sim: Match, ticks := 8) -> bool:
	for i in ticks:
		_steps(sim, 1)
		if sim.Threats.hazard_of(sim, KEEPER, "harpoon"):
			return true
	return false


## All that comes until it has flown.
func _flown(sim: Match, way := Vector2.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	while not sim.hazards.is_empty():
		out.append_array(_steps(sim, 1) if way == Vector2.ZERO else _drive(sim, 1, way, 1))
	return out


func _hits(events: Array, id := 1) -> int:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack" and event["data"]["weapon"] == _row()["name"] and event["data"]["target"] == id).size()


## Whoever stays nine metres away is in danger, at twelve he is not, and beside the keeper there is the anchor.
func _when() -> void:
	for row: Array in [["", 6.0, true], ["near", 2.95, false], ["from here", 3.1, true], ["to here", 8.9, true], ["far", 9.4, false], ["farther", 12.0, false],
			["old", 6.0, false], ["again", 6.0, false], ["busy", 6.0, false], ["blind", 3.5, false], ["beam", 6.0, false], ["wave", 6.0, false], ["later wave", 6.0, true], ["hold", 6.0, true]]:
		var sim := await _pair(row[1], "fighter", Combat.OLD if row[0] == "old" else Combat.NEW)
		var foe: Actor = sim.actors[KEEPER]
		var brain: Brain = sim.brains[KEEPER]
		foe.base_speed = 0.0 # it does not come nearer meanwhile
		var ready := sim.tick + int(_row()["windup"]) + int(_row()["apart"])
		match row[0]:
			"again":
				brain.harpoon_at = sim.tick + 99
			"busy":
				foe.attack_ready_at = sim.tick + 99
			"blind":
				Ailments.afflict(sim, foe, "blinded", 1, 99)
			"beam":
				sim.Threats.start_beam(sim, 0)
			"wave":
				brain.wave_at = ready - 5
			"later wave":
				brain.wave_at = ready + 20
			"hold":
				foe.order = "hold"
		t.check(_until_begun(sim) == row[2], "%s, %.2f m: %s" % [row[0], row[1], brain.intent])
		if row[2]:
			t.check(foe.windup_until == sim.tick + int(_row()["windup"]) and foe.attack_ready_at == sim.tick + int(foe.stats["interval"]) and brain.harpoon_at == sim.tick + int(_row()["every"]), "%s: what it takes and costs" % row[0])
		_done(sim)
	t.groups_done += 1


## Somebody it cannot see is not thrown at, whatever the brain is after; and nobody is hurt or hauled where monsters do nothing.
func _in_vain() -> void:
	var sim := await _pair()
	var foe: Actor = sim.actors[KEEPER]
	var hero: Actor = sim.actors[1]
	Ailments.afflict(sim, hero, "invisible", 1, 99)
	t.check(not Harpoon.begins(sim, foe, hero), "not at the unseen")
	Ailments.cure(sim, hero, "invisible")
	sim.guard_attacks = false
	t.check(Harpoon.begins(sim, foe, hero), "seen again")
	var events := _flown(sim)
	t.check(hero.hp == 200 and _count(events, "harpoon") == 1 and _count(events, "hauled") == 0, "it flies and does nothing: %d" % hero.hp)
	_done(sim)
	t.groups_done += 1


## Both edges and both ends of the strip, near and far: struck is whoever the floor says is struck.
func _sides() -> void:
	var half: float = _row()["width"] / 2
	var sim := await _pair()
	var foe: Actor = sim.actors[KEEPER]
	var hero: Actor = sim.actors[1]
	_until_begun(sim)
	var hazard: Dictionary = sim.hazards[0]
	t.check(is_equal_approx(hazard["length"], _row()["length"]) and hazard["width"] == _row()["width"] and hazard["dir"].distance_to(Vector3(1, 0, 0)) < 0.01, "drawn as it flies: %s" % hazard)
	var shown: Dictionary = sim.snapshot(false, 1)["mission"]["hazards"][0]
	for along: float in [3.0, 9.0]:
		for off: float in [half - 0.03, half + 0.03]:
			for side: float in [-1.0, 1.0]:
				hero.position = HERE + Vector3(along, 0, off * side)
				var inside := off < half
				t.check((hero in sim.Threats.found(sim, foe, hazard)) == inside and (HarpoonView.alarm(shown, hero.state()) != "") == inside, "%.0f m along, %.2f m aside" % [along, off * side])
	for along: float in [9.45, 9.55]:
		hero.position = HERE + Vector3(along, 0, 0)
		t.check((hero in sim.Threats.found(sim, foe, hazard)) == (along < 9.5) and (HarpoonView.alarm(shown, hero.state()) != "") == (along < 9.5), "the end: %.2f m" % along)
	_done(sim)
	t.groups_done += 1


## It follows until thirteen ticks before; whoever sees it stop has a quarter of a second to think and steps aside.
func _out_of_it() -> void:
	for far: float in [3.5, 8.5]:
		for late: int in [8, 10]:
			for side: float in [-1.0, 1.0]:
				var sim := await _pair(far)
				var hero: Actor = sim.actors[1]
				t.check(_until_begun(sim), "it begins")
				var hazard: Dictionary = sim.hazards[0]
				_drive(sim, 1, Vector2(0, side), hazard["lock_at"] - sim.tick - 6)
				_drive(sim, 1, Vector2.ZERO, 6)
				var to := (hero.position - HERE).normalized()
				t.check(hazard["dir"].distance_to(to) < 0.02, "it has followed him: %s, %s" % [hazard["dir"], to])
				_drive(sim, 1, Vector2.ZERO, late)
				var spot := hero.position
				var events := _flown(sim, Vector2(0, -side)) # back, where there is room
				t.check(hazard["dir"].distance_to(to) < 0.02 and _hits(events) == int(late == 10) and (hero.hp == 200) == (late == 8), "%.1f m away, %d ticks to think: %d" % [far, late, hero.hp])
				t.check((hero.flat_distance(spot) < 1.5) == (late == 8) and _count(events, "whiff") == int(late == 8), "%.1f m away, %d ticks: hauled or not: %.2f" % [far, late, hero.flat_distance(spot)])
				_done(sim)
	t.groups_done += 1


## Three metres straight towards the keeper, never into it, and he is free at once.
func _hauled() -> void:
	for far: float in [8.8, 5.0, 3.2]:
		var sim := await _pair(far)
		var foe: Actor = sim.actors[KEEPER]
		var hero: Actor = sim.actors[1]
		hero.channel_kind = "turn:west"
		hero.channel_until = sim.tick + 600
		_until_begun(sim)
		var events := _flown(sim)
		var left := maxf(far - float(_row()["pull"]), foe.radius + hero.radius + Harpoon.GAP)
		t.check(_hits(events) == 1 and events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack").size() == 1 and hero.hp < 200 and hero.hp >= 200 - 11, "%.1f m: one blow, that of the harpoon: %d" % [far, hero.hp])
		t.check(absf(foe.flat_distance(hero.position) - left) < 0.06 and absf(hero.position.z - HERE.z) < 0.05 and foe.position.distance_to(HERE) < 0.05, "%.1f m: hauled to %.2f m, asked %.2f" % [far, foe.flat_distance(hero.position), left])
		var told: Array = events.filter(func(event: Dictionary) -> bool: return event["kind"] == "hauled")
		t.check(told.size() == 1 and absf(told[0]["data"]["far"] - (far - left)) < 0.06 and hero.channel_until == 0 and foe.windup_until == 0, "%.1f m: and it is told: %s" % [far, told])
		var at := hero.position
		_drive(sim, 1, Vector2(1, 0), 10)
		t.check(hero.position.x > at.x + 1.0, "%.1f m: nothing holds him" % far)
		_done(sim)
	# And its strip begins at its hands: a keeper that is pushed meanwhile throws from where it stands.
	var sim := await _pair(8.0)
	var foe: Actor = sim.actors[KEEPER]
	_until_begun(sim)
	_steps(sim, 25)
	foe.position.z -= 2.0
	_steps(sim, 1)
	t.check(sim.hazards[0]["from"] == foe.position and _hits(_flown(sim)) == 0, "it flies past him with the strip")
	_done(sim)
	t.groups_done += 1


## A wall stops it, the wind does not; the first one in its way takes it, and past whoever it does not find it flies on.
func _on_its_way() -> void:
	for how: String in ["wind", "friend", "roll", "charm", "disc"]:
		var sim := await _pair(8.0, "wizard" if how == "disc" else "fighter")
		var foe: Actor = sim.actors[KEEPER]
		var other: Actor = sim.actors[2]
		if how == "wind":
			_blow_wind(sim, HERE + Vector3(4, 0, 0), Vector3(0, 0, 1))
		t.check(_until_begun(sim), "%s: it begins" % how)
		var hazard: Dictionary = sim.hazards[0]
		_steps(sim, hazard["until"] - sim.tick - 2)
		if how == "wind":
			t.check(is_equal_approx(hazard["length"], _row()["length"]), "the strip goes through the wind")
		if how in ["friend", "roll", "charm"]:
			_put(sim, 2, HERE + Vector3(5, 0, 0.3))
		if how == "roll":
			t.check(sim.command(2, "dodge", {"dir": Vector2(1, 0), "moment": float(sim.tick)}) == "", "a roll under it")
		if how == "charm":
			Ailments.afflict(sim, foe, "charmed", 2, 99)
		var events := _flown(sim)
		t.check(_hits(events, 1) == int(how != "friend") and _hits(events, 2) == int(how == "friend") and _count(events, "hauled") == 1, "%s: who takes it" % how)
		t.check(_count(events, "slipped") == int(how == "roll"), "%s: told of the roll" % how)
		_done(sim)
	# The wall of the yard, with the pier behind it.
	var sim := await _pair()
	var foe: Actor = sim.actors[KEEPER]
	sim.gm_body = foe.id
	_put(sim, foe.id, Vector3(-9, 0, 6), Vector3(-20, 0, 6))
	t.check(sim.command(foe.id, "harpoon", {}) == "", "at the wall")
	t.check(sim.hazards[0]["length"] < 3.5, "the strip ends at the wall: %.2f m" % sim.hazards[0]["length"])
	t.check(_count(_flown(sim), "whiff") == 1, "and nobody is struck")
	_done(sim)
	t.groups_done += 1


## A block of any hand, the whole deflection of a monk and a roll save from the wound and the chain; a Shield from a part of the wound.
func _answered() -> void:
	for how: String in ["block", "back", "roll", "deflect", "shield"]:
		var sim := await _pair(7.0, {"deflect": "monk", "shield": "sorcerer"}.get(how, "wizard"))
		var foe: Actor = sim.actors[KEEPER]
		var hero: Actor = sim.actors[1]
		hero.asks = how in ["deflect", "shield"]
		_until_begun(sim)
		var hazard: Dictionary = sim.hazards[0]
		if how == "shield": # somebody at its elbow makes the throw worse, as with every shot
			_put(sim, 2, HERE + Vector3(-1.0, 0, 0), HERE)
		var events := _steps(sim, hazard["until"] - sim.tick - 1)
		var told: Dictionary = sim.Block.foretells(sim, hero)
		t.check(told["blows"].size() == 1 and told["blows"][0].slice(0, 2) == [foe.id, hazard["until"]], "%s: the strip says when: %s" % [how, told])
		match how:
			"block", "back":
				hero.face_towards(foe.position if how == "block" else hero.position * 2 - foe.position)
				t.check(sim.command(1, "block", {}) == "", "the hand is up")
				events.append_array(_steps(sim, 1))
			"roll":
				t.check(sim.command(1, "dodge", {"dir": Vector2(1, 0), "moment": float(sim.tick)}) == "", "a roll")
				events.append_array(_steps(sim, 2))
			_:
				events.append_array(_steps(sim, 1))
				var asked: Dictionary = sim.Answers.foretells(sim, hero)
				t.check(asked.get("what", "") == how and foe.windup_until > sim.tick and hero.hp == 200, "%s is asked for: %s" % [how, asked])
				if how == "shield":
					var worth := roundi(sim.Unaimed.foreseen(sim, foe, hero, true) * 100.0)
					t.check(asked["now"] == worth and worth < roundi(sim.Unaimed.foreseen(sim, foe, hero, false) * 100.0), "the question knows it for a throw: %s" % asked)
				t.check(sim.command(1, "answer", {"id": asked["id"]}) == "", "pressed")
				if how == "deflect":
					sim.dice._queue.clear()
					sim.dice.script_faces([2, 10]) # five of the harpoon, and more than that turned aside
				events.append_array(_steps(sim, 2))
				sim.dice._queue.clear()
		var safe: bool = how in ["block", "roll", "deflect"]
		t.check((hero.hp == 200) == safe and _count(events, "hauled") == int(not safe) and foe.windup_until == 0, "%s: %d, %.2f m away" % [how, hero.hp, foe.flat_distance(hero.position)])
		_done(sim)
	t.groups_done += 1


## Whoever is in the saddle is struck once, for himself and the steed, and comes with it or falls out of the saddle.
func _rider() -> void:
	for holds: bool in [true, false]: # more than a half of the blow throws out of it
		var sim := await _pair(7.0, "paladin")
		var hero: Actor = sim.actors[1]
		hero.stats["ac"] = 30 if holds else 5
		var steed: Actor = Following.make(sim, hero, "steed", "")
		sim.brains[KEEPER].harpoon_at = sim.tick + 99
		sim.command(1, "use", {})
		_steps(sim, 40)
		t.check(hero.mount == steed.id, "in the saddle")
		sim.brains[KEEPER].harpoon_at = 0
		sim.brains[KEEPER].wave_at = 0
		sim.hazards.clear()
		var foe := _put(sim, KEEPER, HERE)
		foe.windup_until = 0
		foe.attack_ready_at = 0
		foe.base_speed = 0.0
		_put(sim, 1, HERE + Vector3(7, 0, 0), HERE)
		t.check(_until_begun(sim), "it begins")
		_steps(sim, sim.hazards[0]["until"] - sim.tick - 1)
		var hp := steed.hp
		var before := foe.flat_distance(hero.position)
		sim.dice.script_faces([5, 20 if not holds else 1])
		var events := _flown(sim)
		sim.dice._queue.clear()
		t.check(_hits(events) == 1 and _hits(events, steed.id) == 0 and steed.hp == hp, "the rider, once")
		t.check((hero.mount == steed.id) == holds and _count(events, "hauled") == int(holds), "%s in the saddle: %s" % [holds, events.map(func(event: Dictionary) -> String: return event["kind"])])
		if holds:
			_steps(sim, 1)
			t.check(absf(before - foe.flat_distance(hero.position) - 3.0) < 0.05 and hero.flat_distance(steed.position) < 0.1, "both of them: from %.2f to %.2f m" % [before, foe.flat_distance(hero.position)])
		_done(sim)
	t.groups_done += 1


## On the gallery it hauls along the ring: from the broken rail inwards, and nobody goes over it.
func _edge() -> void:
	for degrees: Array in [[110.0, 128.0, 12.7], [150.0, 128.0, 12.7], [290.0, 308.0, 12.7], [180.0, 215.0, 8.9]]:
		var sim := await _pair()
		var foe := _put(sim, KEEPER, Map.ring_point(degrees[0]))
		var hero := _put(sim, 1, Map.ring_point(degrees[1], degrees[2]), foe.position)
		foe.face_towards(hero.position)
		sim.gm_body = KEEPER
		await t.physics_frame
		var before := foe.flat_distance(hero.position)
		t.check(before < 9.0 and sim.command(KEEPER, "harpoon", {}) == "" and sim.hazards[0]["target"] == 1, "%s: thrown at %.1f m" % [degrees, before])
		var events := _flown(sim)
		events.append_array(_steps(sim, 3))
		t.check(_hits(events) == 1 and _count(events, "fall") == 0 and Map.walkable(hero.position.x, hero.position.z) and is_equal_approx(hero.position.y, 4.0) and foe.flat_distance(hero.position) < before - 0.4, "%s: from %.1f to %.1f m, on the floor: %s" % [degrees, before, foe.flat_distance(hero.position), hero.position])
		_done(sim)
	t.groups_done += 1


## No wave while the chain flies, nor sooner than two seconds after it, whoever leads the keeper.
func _and_waves() -> void:
	for combat: String in MODES:
		var sim := await _pair(6.0, "fighter", combat)
		sim.mission.stage = "finale"
		sim.mission.finale_start = sim.tick
		sim.mission.phase2 = true # no second lookout, no words
		sim.mission.reinforced = true
		var foe: Actor = sim.actors[KEEPER]
		var brain: Brain = sim.brains[KEEPER]
		brain.wave_at = sim.tick + 100
		foe.base_speed = 0.0
		var free := 0
		var waves := 0
		var throws := 0
		var apart := true
		for i in C.TPS * 26: # before the first bell
			sim.actors[1].hp = 200
			sim.actors[1].position = HERE + Vector3(6, 0, 0)
			for event: Dictionary in _steps(sim, 1):
				if event["kind"] == "harpoon_warning":
					throws += 1
					apart = apart and not sim.Threats.hazard_of(sim, KEEPER, "wave")
				elif event["kind"] == "harpoon":
					free = sim.tick + int(_row()["apart"])
				elif event["kind"] == "wave_warning":
					waves += 1
					apart = apart and sim.tick >= free and not sim.Threats.hazard_of(sim, KEEPER, "harpoon")
		t.check(waves >= 2 and apart and throws == (0 if combat == Combat.OLD else 3), "%s: %d waves and %d harpoons in 26 s, apart: %s" % [combat, waves, throws, apart])
		_done(sim)
	t.groups_done += 1


## The key of the master; a refusal says why and costs nothing.
func _by_key() -> void:
	var sim := await _pair(6.0)
	var foe: Actor = sim.actors[KEEPER]
	var brain: Brain = sim.brains[KEEPER]
	sim.gm_body = KEEPER
	foe.attack_ready_at = sim.tick + 5
	t.check(sim.command(KEEPER, "harpoon", {}) == "Действие ещё не восстановилось" and brain.harpoon_at == 0, "no action")
	foe.attack_ready_at = 0
	foe.prone = true
	t.check(sim.command(KEEPER, "harpoon", {}) == "Лёжа гарпун не бросить", "lying")
	foe.prone = false
	t.check(sim.command(KEEPER, "harpoon", {}) == "" and sim.hazards[0]["target"] == 1, "at whoever is ahead")
	t.check(sim.command(KEEPER, "harpoon", {}) == "Он уже замахнулся" and sim.command(KEEPER, "wave", {}) == "Волна ещё не готова" and sim.command(KEEPER, "attack", {}) != "", "one thing at a time")
	t.check(_hits(_flown(sim)) == 1 and sim.command(KEEPER, "wave", {}) == "Волна ещё не готова", "and strikes, and the wave waits")
	_steps(sim, 90)
	t.check(sim.command(KEEPER, "harpoon", {}).begins_with("Гарпун снова будет готов через ") and sim.command(KEEPER, "wave", {}) == "", "not again yet: " + sim.command(KEEPER, "harpoon", {}))
	_steps(sim, 60)
	brain.harpoon_at = 0
	foe.attack_ready_at = 0
	_put(sim, 1, Vector3(-8, 0, -8))
	_put(sim, KEEPER, HERE, HERE + Vector3(5, 0, 0))
	t.check(sim.command(KEEPER, "harpoon", {}) == "" and sim.hazards[0]["target"] == 0 and absf(sim.hazards[0]["length"] - 9.0) < 0.01, "nobody there: straight on")
	_flown(sim)
	brain.harpoon_at = 0
	foe.attack_ready_at = 0
	Ailments.afflict(sim, foe, "charmed", 2, 600, {"spell": "suggestion"})
	t.check(sim.command(KEEPER, "harpoon", {}) == "Ему внушили уйти: он ни на кого не нападает", "a suggestion")
	foe.ailments.clear()
	foe.stats = C.MONSTERS["lookout"].duplicate()
	t.check(sim.command(KEEPER, "harpoon", {}) == "Это умение стража и смотрителя", "not a lookout")
	foe.stats = C.MONSTERS["keeper"].duplicate()
	sim.combat = Combat.OLD
	t.check(sim.command(KEEPER, "harpoon", {}) == "Такое есть только в новом бою" and sim.command(1, "harpoon", {}) != "", "nor in the old way, nor a hero")
	_done(sim)
	t.groups_done += 1


## Stunned it does not throw; loaded meanwhile it does, and does not begin again too soon.
func _kept() -> void:
	var sim := await _pair(7.0)
	_until_begun(sim)
	_steps(sim, 20)
	Ailments.afflict(sim, sim.actors[KEEPER], "stunned", 1, 30)
	var events := _steps(sim, 30)
	t.check(sim.actors[1].hp == 200 and _count(events, "harpoon") == 0 and sim.hazards.is_empty(), "stunned")
	_done(sim)
	sim = await _pair(7.0)
	_until_begun(sim)
	var until: int = sim.hazards[0]["until"]
	_steps(sim, 25)
	sim.load_state(bytes_to_var(var_to_bytes(Save.capture(sim))))
	sim.paused = false
	var again: int = sim.brains[KEEPER].harpoon_at
	events = _flown(sim)
	t.check(sim.tick == until and _hits(events) == 1 and _count(events, "hauled") == 1 and again > sim.tick, "after loading")
	_done(sim)
	t.groups_done += 1


## A guard does the same with the end of its chain, nearer and for less: at whoever keeps just out of its reach, and never twice in ten seconds.
func _guards() -> void:
	var row: Dictionary = C.MONSTERS["guard"]["moves"]["harpoon"]
	for case: Array in [[1.5, false], [2.6, true], [3.5, true], [4.4, true], [5.2, false]]:
		var sim := await _yard(["fighter", "rogue"], Combat.NEW)
		var foe := _one(sim, "guard", HERE)
		foe.face_towards(HERE + Vector3(5, 0, 0))
		foe.attack_ready_at = 0
		var hero := _put(sim, 1, HERE + Vector3(case[0], 0, 0), HERE)
		hero.asks = false
		hero.react = "off"
		var brain: RefCounted = sim.brains[foe.id]
		brain.leap_at = sim.tick + 9999
		brain.target_id = 1
		var began := false
		for i in 6:
			_drive(sim, 1, Vector2.ZERO, 1)
			began = began or sim.Threats.hazard_of(sim, foe.id, "harpoon")
			if began or not sim.hazards.is_empty():
				break
		if case[0] < 5.0: # whoever stands further off is walked up to first
			t.check(began == case[1], "%.1f m: the chain %s" % [case[0], began])
		if not began:
			_done(sim)
			continue
		t.check(foe.windup_until - sim.tick >= roundi(0.8 * C.TPS) - 1 and brain.harpoon_at - sim.tick >= row["every"] - 6, "it is seen for %d ticks" % (foe.windup_until - sim.tick))
		sim.dice._queue.clear()
		sim.dice.script_faces([15, 15, 4, 4])
		var from := hero.flat_distance(foe.position)
		var hp := hero.hp
		var events := _flown(sim)
		var to := hero.flat_distance(foe.position)
		t.check(hero.hp < hp and _count(events, "hauled") == 1 and from - to > minf(row["pull"], from - 0.9 - Harpoon.GAP) - 0.5, "%.1f m: hauled from %.1f to %.1f" % [case[0], from, to])
		t.check(_count(events, "leap") == 0, "and it has not leapt")
		_done(sim)
	t.check(HarpoonView.word("guard") == "цепь" and HarpoonView.word("keeper") == "гарпун", "each has a word of its own")
	t.groups_done += 1
