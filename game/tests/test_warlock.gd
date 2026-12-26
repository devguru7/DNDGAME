extends "res://tests/test_heroes.gd"
## The warlock: beams that choose their targets one by one, a curse that moves on, darkness
## only its maker sees through, two slots of a pact, invocations and what each of them changes.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const Ailments := preload("res://sim/ailments.gd")
const Pact := preload("res://core/pact.gd")
const Warlock := preload("res://sim/warlock.gd")
const Brain := preload("res://sim/brain.gd")
const Skills := preload("res://core/skills.gd")
const HERO := 1
const FRIEND := 2
const GUARD := 100
const LOOKOUT := 101


func run(tree: SceneTree) -> void:
	t = tree
	await _sheet()
	_table()
	await _volley()
	await _two_targets()
	await _waiting_beam()
	await _things()
	await _repel()
	await _hex()
	await _hamper()
	await _darkness()
	await _hunted_in_the_dark()
	await _suggestion()
	await _hold()
	await _rays()
	await _rebuke()
	await _blade()
	await _doom()
	await _tome()
	await _gifts()
	await _rite_and_rest()
	await _warlock_kept()


func _pair(classes: Array = ["warlock"], away := 6.0) -> Match:
	var sim: Match = await _party(classes)
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(away, 0, 0), FREE)
	guard.max_hp = 300
	guard.hp = 300
	hero.face_towards(guard.position)
	if classes.size() > 1:
		_put(sim, FRIEND, FREE + Vector3(-3, 0, 0))
	await t.physics_frame
	return sim


func _second(sim: Match, at: Vector3, kind := "lookout", id := LOOKOUT) -> Actor:
	var foe: Actor = sim._spawn_monster(id, kind, at, FREE)
	sim.brains.erase(id)
	foe.position = at
	foe.max_hp = 300
	foe.hp = 300
	return foe


## Everything ready again, as if a round had passed.
func _fresh(sim: Match, who := HERO) -> void:
	var hero: Actor = sim.actors[who]
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.reaction_ready_at = 0
	hero.slot_lock_until = 0
	hero.beams = {}
	sim.dice._queue.clear()
	sim.take_events()


func _cast(sim: Match, number: int, alt: bool, faces: Array, target := 0, aim := Vector3.ZERO) -> String:
	_fresh(sim)
	_dice(sim, faces)
	return sim.command(HERO, "skill", {"n": number, "alt": alt, "target": target, "aim": aim})


## One press of the left button and everything that follows from it.
func _shots(sim: Match, faces: Array, target := GUARD, steps := 20) -> Array:
	_fresh(sim)
	_dice(sim, faces)
	sim.command(HERO, "attack", {"target": target, "aim": Vector3.ZERO})
	var events := sim.take_events()
	events.append_array(_steps(sim, steps))
	return _of(events, "attack").map(func(event: Dictionary) -> Dictionary: return event["data"])


func _sheet() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	t.check(hero.hp == 38 and Powers.armor(sim, hero) == 14 and hero.slots == [0, 0, 2], "38 hit points, studded leather, two slots of circle III: %s" % [hero.slots])
	t.check(int(hero.stats["wis_save"]) == 4 and int(hero.stats["cha_save"]) == 7 and int(hero.stats["con_save"]) == 2, "trained in Wisdom and Charisma")
	t.check(hero.gifts == Pact.FIRST and hero.weapon == "beam" and hero.repel and not hero.pledged, "five invocations and the beams at hand: %s" % [hero.gifts])
	t.check(Skills.bonus(C.HEROES["warlock"], "deception") == 7 and Skills.bonus(C.HEROES["warlock"], "investigation") == 3, "a liar with an eye for traces")
	var state := hero.state()
	t.check(state["pact"]["gifts"].size() == 5 and not sim.actors[GUARD].state().has("pact"), "the snapshot carries the pact for warlocks only")
	t.check(sim.command(HERO, "skill", {"n": 4, "alt": true, "target": 0, "aim": Vector3.ZERO}) != "", "the panel is the client's own")
	_done(sim)
	t.groups_done += 1


func _table() -> void:
	t.check(Pact.faults().is_empty(), "the table is sound: %s" % [Pact.faults()])
	t.check(Pact.ways(["blade"]) == ["beam", "blade"] and Pact.ways(["tome"]) == ["beam", "flame", "mock"] and Pact.ways([]) == ["beam"], "every pact opens its own ways")
	# Five, and nothing that hangs in the air.
	t.check(Pact.chosen(Pact.FIRST, "mind").has("reason"), "a sixth is refused")
	t.check(Pact.chosen(["agonizing"], "thirsting").has("reason") and Pact.chosen(["agonizing"], "smite").has("reason"), "the blade comes before what is done with it")
	t.check(Pact.chosen(Pact.FIRST, "blade")["gifts"] == ["agonizing", "repelling", "sight"], "without the blade its follower goes too")
	t.check(Pact.chosen(["sight", "blade"], "agonizing")["gifts"] == ["agonizing", "sight", "blade"], "the list keeps its order")
	t.check(Pact.chosen([], "wings").has("reason"), "an unknown one is refused")
	# A look through a ball of darkness: in, out, across, past.
	var ball := [[Vector3.ZERO, 4.5]]
	for case: Array in [[Vector3(-10, 0, 0), Vector3(0, 0, 0), true], [Vector3(0, 0, 0), Vector3(10, 0, 0), true], [Vector3(-10, 0, 0), Vector3(10, 0, 0), true],
			[Vector3(-10, 0, 4.49), Vector3(10, 0, 4.49), true], [Vector3(-10, 0, 4.51), Vector3(10, 0, 4.51), false], [Vector3(-10, 0, 0), Vector3(-4.51, 0, 0), false],
			[Vector3(-10, 0, 0), Vector3(-4.49, 0, 0), true], [Vector3(1, 0, 0), Vector3(2, 0, 0), true]]:
		t.check(Pact.veiled(case[0], case[1], ball) == case[2], "from %s to %s: %s" % case)
	t.check(not Pact.veiled(Vector3.ZERO, Vector3.ONE, []), "no darkness, nothing hidden")
	t.groups_done += 1


func _volley() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.repel = false
	# Two beams, two rolls: 8 + 7 = 15 is just enough, 7 + 7 is one short.
	_fresh(sim)
	_dice(sim, [8, 6, 7])
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO}) == "", "the volley starts")
	var first := _of(sim.take_events(), "attack")
	t.check(first.size() == 1 and first[0]["data"]["hit"] and first[0]["data"]["damage"] == 10, "the first beam: 6 + 4 for Agonizing Blast: %s" % [first])
	t.check(hero.beams["left"] == 1 and hero.state()["pact"]["beams"] == 1, "one is still to come")
	t.check(_of(_steps(sim, C.BEAM_GAP - 1), "attack").is_empty(), "it waits for a word")
	var next := _of(_steps(sim, 1), "attack")
	t.check(next.size() == 1 and not next[0]["data"]["hit"] and guard.hp == 290, "and leaves by itself for the same foe, with a roll of its own")
	t.check(hero.beams.is_empty() and hero.attack_ready_at - sim.tick == C.WARLOCK_INTERVAL - C.BEAM_GAP, "one action for both")
	t.check(hero.slots == [0, 0, 2] and hero.pledged, "no slot, and the invocations are sealed")
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO}) != "" and _of(sim.take_events(), "ray").is_empty(), "no third beam before the next action")
	# A crit doubles only its own beam.
	var hits := _shots(sim, [20, 3, 4, 10, 5])
	t.check(hits.size() == 2 and hits[0]["crit"] and hits[0]["damage"] == 11 and not hits[1]["crit"] and hits[1]["damage"] == 9, "3 + 4 + 4 and 5 + 4: %s" % [hits])
	hero.gifts.assign(["repelling", "sight"])
	hits = _shots(sim, [10, 3, 10, 5])
	t.check(hits[0]["damage"] == 3 and hits[1]["damage"] == 5, "without Agonizing Blast the dice are all")
	# Range: 36 m and not a hand further.
	_put(sim, HERO, Vector3(-16, 0, 6))
	var eye := hero.eye()
	_fresh(sim)
	t.check(sim.command(HERO, "attack", {"target": 0, "aim": eye + Vector3(36.01, 0, 0)}) == "Слишком далеко" and hero.beams.is_empty() and hero.attack_ready_at == 0, "36.01 m is too far and costs nothing")
	t.check(sim.command(HERO, "attack", {"target": 0, "aim": eye + Vector3(35.99, 0, 0)}) == "", "35.99 m is not")
	# Next to a foe a beam is as clumsy as any shot.
	_put(sim, HERO, FREE)
	_put(sim, GUARD, FREE + Vector3(1.4, 0, 0), FREE)
	hits = _shots(sim, [15, 8, 5, 12, 11, 5])
	t.check(hits[0]["dis"] and hits[0]["face"] == 8, "a foe at arm's length spoils the aim")
	# Struck down between the beams: the second never leaves.
	_put(sim, GUARD, FREE + Vector3(6, 0, 0), FREE)
	_fresh(sim)
	_dice(sim, [2])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	Ailments.afflict(sim, hero, "stunned", GUARD, 30)
	sim.take_events()
	t.check(_of(_steps(sim, 40), "ray").is_empty() and hero.beams.is_empty(), "the stunned finish nothing")
	_done(sim)
	t.groups_done += 1


func _two_targets() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var archer := _second(sim, FREE + Vector3(5, 0, 4))
	await t.physics_frame
	hero.repel = false
	_fresh(sim)
	_dice(sim, [10, 1, 10, 2])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	t.check(sim.command(HERO, "attack", {"target": LOOKOUT, "aim": Vector3.ZERO}) == "", "a press while a beam waits is not a new action")
	t.check(_of(sim.take_events(), "ray").size() == 1, "beams never leave together")
	var events := _steps(sim, C.BEAM_LEAST - 1)
	t.check(_of(events, "ray").is_empty(), "a moment lies between them")
	events = _steps(sim, 1)
	t.check(_of(events, "attack").size() == 1 and _of(events, "attack")[0]["data"]["target"] == LOOKOUT and archer.hp == 294 and sim.actors[GUARD].hp == 295, "the second went to the archer")
	t.check(_of(_steps(sim, 60), "ray").is_empty(), "and there is no third")
	# Changing one's mind twice sends one beam, to the last choice.
	_fresh(sim)
	_dice(sim, [2, 2])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	sim.command(HERO, "attack", {"target": LOOKOUT, "aim": Vector3.ZERO})
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	sim.take_events()
	events = _steps(sim, 60)
	t.check(_of(events, "ray").size() == 1 and _of(events, "attack")[0]["data"]["target"] == GUARD, "the last word counts")
	# Later presses are obeyed at once.
	_fresh(sim)
	_dice(sim, [2, 2])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	_steps(sim, 10)
	sim.command(HERO, "attack", {"target": LOOKOUT, "aim": Vector3.ZERO})
	t.check(_of(sim.take_events(), "attack")[0]["data"]["target"] == LOOKOUT, "ten ticks later it leaves on the spot")
	_done(sim)
	t.groups_done += 1


func _waiting_beam() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var archer := _second(sim, FREE + Vector3(5, 0, 4))
	await t.physics_frame
	guard.hp = 5
	_fresh(sim)
	_dice(sim, [10, 5])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	t.check(guard.dead, "the first beam was enough")
	sim.take_events()
	t.check(_of(_steps(sim, 60), "ray").is_empty() and hero.beams["left"] == 1, "the second does not choose for its master")
	_dice(sim, [10, 5])
	sim.command(HERO, "attack", {"target": LOOKOUT, "aim": Vector3.ZERO})
	t.check(archer.hp == 291 and hero.beams.is_empty(), "shown a target, it goes: %d" % archer.hp)
	# Three seconds, no more.
	_second(sim, FREE + Vector3(9, 0, -4), "lookout", 102)
	_fresh(sim)
	archer.hp = 3
	_dice(sim, [10, 5])
	sim.command(HERO, "attack", {"target": LOOKOUT, "aim": Vector3.ZERO})
	_steps(sim, C.BEAM_HOLD - 1)
	t.check(not hero.beams.is_empty(), "still held at the last tick")
	_steps(sim, 1)
	t.check(hero.beams.is_empty(), "then it fades")
	_done(sim)
	t.groups_done += 1


func _things() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	_put(sim, HERO, C.ROPE_POINT + Vector3(-5, 0, 4))
	hero.face_towards(C.ROPE_POINT)
	await t.physics_frame
	_fresh(sim)
	_dice(sim, [4, 1, 4, 1])
	sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": Vector3.ZERO})
	t.check(sim.cargo != "intact", "a beam breaks hemp: 4 + 7 against 11")
	sim.take_events()
	t.check(_of(_steps(sim, 60), "ray").is_empty(), "the other one does not chase a rope that is gone")
	# A wall takes the beam that was meant for whoever hides behind it.
	_put(sim, HERO, FREE)
	_fresh(sim)
	sim.command(HERO, "attack", {"target": 0, "aim": FREE + Vector3(0, -3, -1)})
	var events := sim.take_events()
	t.check(_of(events, "wall").size() == 1 and _of(events, "attack").is_empty(), "the deck stops it")
	_done(sim)
	t.groups_done += 1


func _repel() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, GUARD, FREE + Vector3(3, 0, 0), FREE)
	await t.physics_frame
	_fresh(sim)
	_dice(sim, [10, 1, 2])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	t.check(absf(guard.position.x - (FREE.x + 6.0)) < 0.05 and absf(guard.position.z - FREE.z) < 0.05, "thrown straight back by 3 m: %s" % guard.position)
	t.check(_of(sim.take_events(), "repel").size() == 1, "and everybody hears of it")
	_steps(sim, C.BEAM_GAP)
	t.check(absf(guard.position.x - (FREE.x + 6.0)) < 0.05, "a miss moves nobody")
	# It can be held back.
	t.check(sim.command(HERO, "gift", {"id": "repelling"}) == "" and not hero.repel, "the push is the warlock's to give")
	var at := guard.position
	_shots(sim, [10, 1, 10, 1])
	t.check(guard.position.distance_to(at) < 0.01, "held back, it stays")
	hero.repel = true
	hero.gifts.assign(["agonizing"])
	_shots(sim, [10, 1, 10, 1])
	t.check(guard.position.distance_to(at) < 0.01, "and without the invocation there is none")
	# Over a broken edge of the gallery.
	hero.gifts.assign(["repelling"])
	var degrees := 360.0 * (Map.RAIL_GAPS[0] + 1) / 48.0
	var edge := Map.ring_point(degrees, Map.GALLERY_OUTER - 0.6)
	var inner := Map.ring_point(degrees, Map.GALLERY_INNER + 0.6)
	_put(sim, GUARD, edge)
	_put(sim, HERO, inner)
	await t.physics_frame
	_fresh(sim)
	_dice(sim, [15, 10, 1, 1])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	t.check(guard.falling_until > 0 and _of(sim.take_events(), "fall").size() == 1, "off the gallery where the rail is gone")
	_done(sim)
	t.groups_done += 1


func _hex() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.repel = false
	t.check(_cast(sim, 1, false, [], GUARD) == "", "the curse falls")
	t.check(hero.slots == [0, 0, 1] and hero.conc["kind"] == "hex" and hero.attack_ready_at == 0 and hero.bonus_ready_at > sim.tick, "a slot of the pact and a bonus action")
	t.check(int(hero.conc["until"]) - sim.tick == 8 * C.HOUR, "eight hours with a slot of circle III")
	var hits := _shots(sim, [10, 1, 6, 10, 2, 3])
	t.check(hits[0]["hex"] == [6] and hits[0]["damage"] == 11 and hits[1]["damage"] == 9, "every beam that hits brings its own d6: %s" % [hits])
	hits = _shots(sim, [20, 1, 1, 4, 5, 2])
	t.check(hits[0]["hex"] == [4, 5] and hits[0]["damage"] == 15 and not hits[1].has("hex"), "doubled on a crit, absent on a miss")
	var archer := _second(sim, FREE + Vector3(5, 0, 4))
	await t.physics_frame
	hits = _shots(sim, [10, 1, 10, 1], LOOKOUT)
	t.check(not hits[0].has("hex"), "nobody else is cursed")
	t.check(Warlock.cursed_by(sim, guard) == [HERO] and Warlock.cursed_by(sim, archer).is_empty(), "the snapshot says who")
	t.check(_cast(sim, 1, false, [], GUARD) != "" and hero.slots == [0, 0, 1], "the same curse twice is refused")
	# The bearer falls: the curse goes on without a slot.
	guard.hp = 1
	_shots(sim, [10, 1, 1])
	t.check(guard.dead and hero.conc["kind"] == "hex", "it outlives its bearer")
	t.check(_cast(sim, 1, false, [], LOOKOUT) == "" and hero.slots == [0, 0, 1] and hero.conc["targets"] == [LOOKOUT] and hero.bonus_ready_at > sim.tick, "and moves on for a bonus action")
	# Range and sight.
	_put(sim, HERO, FREE + Vector3(-12, 0, 0))
	var eye := hero.eye()
	archer.position = Vector3(eye.x + 27.05, 0, eye.z)
	Powers.end_concentration(sim, hero, "choice")
	t.check(_cast(sim, 1, false, [], LOOKOUT).contains("27") and hero.slots == [0, 0, 1], "27.05 m is too far")
	_put(sim, HERO, FREE)
	archer.position = FREE + Vector3(5, 0, 4)
	Ailments.afflict(sim, archer, "invisible", 0, 0)
	t.check(_cast(sim, 1, false, [], LOOKOUT) == Powers.UNSEEN, "one cannot curse what one does not see")
	Ailments.cure(sim, archer, "invisible")
	t.check(_cast(sim, 1, false, [], LOOKOUT) == "" and hero.slots == [0, 0, 0], "the last slot")
	t.check(_cast(sim, 2, false, [], 0, FREE + Vector3(3, 0, 0)).contains("короткий отдых") and hero.conc["kind"] == "hex", "then the pact is silent, and says when it will speak again")
	_done(sim)
	t.groups_done += 1


func _hamper() -> void:
	var sim: Match = await _pair(["warlock", "fighter"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(hero.hexing == "str", "Strength to begin with")
	var seen: Array = []
	for i in 6:
		seen.append(hero.hexing)
		sim.command(HERO, "skill", {"n": 1, "alt": true, "target": 0, "aim": Vector3.ZERO})
	seen.sort()
	t.check(seen == ["cha", "con", "dex", "int", "str", "wis"] and hero.hexing == "str", "all six and round again")
	_cast(sim, 1, false, [], GUARD)
	t.check(Ailments.weak(sim, guard, "str") and not Ailments.weak(sim, guard, "wis") and not Ailments.weak(sim, hero, "str"), "only that ability of only that foe")
	# In the game: the guard in the fighter's grip wrestles with disadvantage.
	var fighter: Actor = sim.actors[FRIEND]
	_put(sim, FRIEND, guard.position + Vector3(-1.2, 0, 0), guard.position)
	fighter.grip = "two"
	fighter.grappling = GUARD
	guard.grappled_by = FRIEND
	guard.escape_at = sim.tick + 1
	_dice(sim, [18, 3])
	sim.take_events()
	var tries := _of(_steps(sim, 2), "escape")
	t.check(tries.size() == 1 and tries[0]["data"]["face"] == 3, "the worse of 18 and 3: %s" % [tries])
	# Another ability does not weigh on it. A new curse, for a slot.
	hero.hexing = "wis"
	t.check(_cast(sim, 1, false, [], GUARD) == "" and hero.conc["ability"] == "wis" and hero.slots == [0, 0, 0], "a different curse on the same foe costs a slot")
	guard.escape_at = sim.tick + 1
	_dice(sim, [18, 3])
	sim.take_events()
	tries = _of(_steps(sim, 2), "escape")
	t.check(tries.size() == 1 and tries[0]["data"]["face"] == 18, "with Wisdom cursed the arms are free")
	_done(sim)
	t.groups_done += 1


func _darkness() -> void:
	var sim: Match = await _pair(["warlock", "wizard"], 5.0)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	hero.repel = false
	t.check(_cast(sim, 2, false, [], 0, hero.eye() + Vector3(0, 0, -18.05)).contains("18"), "18.05 m is too far")
	t.check(hero.slots == [0, 0, 2], "and free")
	t.check(_cast(sim, 2, false, [], 0, guard.position + Vector3(0, 0.1, 0)) == "", "darkness on the guard")
	t.check(hero.slots == [0, 0, 1] and hero.conc["kind"] == "darkness" and int(hero.conc["until"]) - sim.tick == 10 * C.MINUTE and sim.glooms.size() == 1, "ten minutes of it")
	var center: Vector3 = hero.conc["zone"]["at"]
	t.check(guard.position.distance_to(center) < 1.0, "where it was pointed at")
	_put(sim, HERO, FREE + Vector3(-3, 0, 0))
	_put(sim, FRIEND, FREE + Vector3(-3, 0, 2))
	t.check(Ailments.sees(hero, guard) and not Ailments.sees(guard, hero), "the warlock looks in, the guard cannot look out")
	t.check(not Ailments.sees(friend, guard) and not Ailments.sees(guard, friend) and Ailments.sees(friend, hero), "for a friend it is a wall")
	t.check(Ailments.sees(guard, guard), "and one always knows where one stands")
	var hits := _shots(sim, [3, 15, 1, 3, 15, 1])
	t.check(hits[0]["adv"] and not hits[0]["dis"] and hits[0]["face"] == 15, "whoever is not seen strikes with advantage")
	_fresh(sim, FRIEND)
	_dice(sim, [15, 1, 1])
	sim.command(FRIEND, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	var shot: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(shot["adv"] and shot["dis"], "two who do not see each other: the one makes up for the other")
	# Without Devil's Sight the maker is as blind as anybody.
	hero.gifts.erase("sight")
	t.check(not Ailments.sees(hero, guard), "the sight is the invocation's, not the spell's")
	hero.gifts.append("sight")
	# In the dark together: no opportunity attack at whoever slips away.
	_put(sim, HERO, guard.position + Vector3(-1.2, 0, 0), guard.position)
	sim.guard_attacks = true
	guard.reaction_ready_at = 0
	sim.take_events()
	hero.moving = true
	var struck := 0
	for i in 40:
		sim.set_input(HERO, Vector2(-1, 0), 0.0, true)
		struck += _of(_steps(sim, 1), "reaction").size()
	t.check(struck == 0 and hero.position.distance_to(guard.position) > 3.0, "nobody strikes at a rustle: %.1f m" % hero.position.distance_to(guard.position))
	# It goes with its thread.
	sim.command(HERO, "drop", {})
	_steps(sim, 1)
	t.check(sim.glooms.is_empty() and Ailments.sees(guard, hero), "let go, it is day again")
	# Placed against a wall it stops there.
	t.check(_cast(sim, 2, false, [], 0, hero.eye() + Vector3(0, -5, 0.5)) == "" and hero.conc["zone"]["at"].y > -0.05, "the deck stops the word: %s" % [hero.conc["zone"]["at"]])
	_done(sim)
	t.groups_done += 1


## The brain of a guard: a hero in the dark is lost to its eyes, not to its ears.
func _hunted_in_the_dark() -> void:
	var sim: Match = await _pair(["warlock"], 8.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var brain := Brain.new()
	brain.home = guard.position
	sim.brains[GUARD] = brain
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == HERO, "seen in the open")
	hero.gloom.clear()
	_cast(sim, 2, false, [], 0, hero.position + Vector3(0, 0.1, -0.5))
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == 0, "lost in the dark at 8 m")
	_put(sim, HERO, guard.position + Vector3(-3.9, 0, 0))
	hero.conc["zone"]["at"] = hero.position
	Warlock.shade(sim)
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == HERO, "heard at 3.9 m")
	_put(sim, HERO, guard.position + Vector3(-4.1, 0, 0))
	brain.target_id = 0
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == 0, "not at 4.1 m")
	_done(sim)
	t.groups_done += 1


func _suggestion() -> void:
	var sim: Match = await _pair(["warlock", "fighter"], 5.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var brain := Brain.new()
	brain.home = guard.position
	sim.brains[GUARD] = brain
	t.check(_cast(sim, 2, true, [14], GUARD) == "" and not guard.has("charmed") and hero.slots == [0, 0, 1] and hero.conc.is_empty(), "14 + 1 = 15 saves; the slot is gone, nothing is held")
	guard.position = FREE + Vector3(9.3, 0, 0)
	t.check(_cast(sim, 2, true, [1], GUARD).contains("9") and hero.slots == [0, 0, 1], "beyond 9 m it is not heard")
	guard.position = FREE + Vector3(5, 0, 0)
	Ailments.afflict(sim, guard, "deafened", 0, 0)
	t.check(_cast(sim, 2, true, [1], GUARD).contains("не слышит"), "nor by the deaf")
	Ailments.cure(sim, guard, "deafened")
	t.check(_cast(sim, 2, true, [13], GUARD) == "" and guard.has("charmed") and hero.conc["kind"] == "suggestion", "13 + 1 fails")
	var from := guard.position
	_steps(sim, 90)
	t.check(guard.position.distance_to(from) > 4.0 and brain.intent.contains("внушили") and brain.target_id == 0, "it walks away: %.1f m, %s" % [guard.position.distance_to(from), brain.intent])
	sim.gm_body = GUARD
	t.check(sim.command(GUARD, "attack", {}).contains("внушили"), "even the master cannot make it strike")
	sim.gm_body = 0
	sim.hurt(guard, 1, false)
	_steps(sim, 1)
	t.check(not guard.has("charmed") and hero.conc.is_empty(), "a scratch from a friend breaks the word")
	hero.refill()
	guard.position = FREE + Vector3(5, 0, 0)
	_cast(sim, 2, true, [1], GUARD)
	_shots(sim, [15, 1, 2])
	t.check(not guard.has("charmed") and hero.conc.is_empty(), "and so does the warlock's own beam")
	_done(sim)
	t.groups_done += 1


func _hold() -> void:
	var sim: Match = await _pair(["warlock", "fighter"], 5.0)
	var hero: Actor = sim.actors[HERO]
	var fighter: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	var keeper := _second(sim, FREE + Vector3(5, 0, -4), "keeper", 150)
	await t.physics_frame
	t.check(_cast(sim, 3, true, [1], 150).contains("не человек") and hero.slots == [0, 0, 2], "the keeper is no man")
	keeper.position = Vector3(60, 0, 0)
	var archer := _second(sim, FREE + Vector3(5, 0, 4))
	await t.physics_frame
	t.check(_cast(sim, 3, true, [13, 13], GUARD) == "", "the word is said")
	t.check(guard.has("paralyzed") and not archer.has("paralyzed") and hero.conc["targets"] == [GUARD], "14 fails, 15 saves: each for itself")
	t.check(guard.under("felled") and not guard.can_act(), "the held one does nothing")
	_put(sim, FRIEND, guard.position + Vector3(-1.2, 0, 0), guard.position)
	_fresh(sim, FRIEND)
	_dice(sim, [2, 9, 3, 4])
	sim.command(FRIEND, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	var blow: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(blow["hit"] and blow["crit"] and blow["adv"] and blow["damage"] == 11, "a friend beside it cannot miss much: every hit is a crit: %s" % [blow])
	t.check(guard.has("paralyzed"), "and wounds do not wake it")
	# A save every round.
	sim.take_events()
	_dice(sim, [13, 14])
	_steps(sim, C.ESCAPE_TICKS)
	t.check(guard.has("paralyzed"), "13 + 1 at the end of the first round")
	_steps(sim, C.ESCAPE_TICKS + 1)
	t.check(not guard.has("paralyzed") and hero.conc.is_empty(), "14 + 1 at the end of the next: free, and the thread is dropped")
	# Two at once; one is let go, the other stays.
	hero.refill()
	_cast(sim, 3, true, [1, 1], GUARD)
	t.check(guard.has("paralyzed") and archer.has("paralyzed") and hero.conc["targets"].size() == 2, "a slot of circle III holds two")
	Ailments.cure(sim, guard, "paralyzed")
	_steps(sim, 1)
	t.check(hero.conc["targets"] == [LOOKOUT] and archer.has("paralyzed"), "one free, one held")
	# Damage to the warlock shakes the thread for both.
	_dice(sim, [7])
	sim.hurt(hero, 4, false)
	t.check(hero.conc.is_empty() and not archer.has("paralyzed"), "7 + 2 against 10 lets go")
	_done(sim)
	t.groups_done += 1


func _rays() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var archer := _second(sim, FREE + Vector3(5, 0, 4))
	await t.physics_frame
	t.check(_cast(sim, 3, false, [], 0) != "" and hero.slots == [0, 0, 2], "no foe, no slot")
	t.check(_cast(sim, 3, false, [10, 1, 2, 10, 3, 4, 10, 5, 6, 2], GUARD) == "" and hero.slots == [0, 0, 1], "one slot")
	t.check(hero.beams["left"] == 3, "four rays with a slot of circle III")
	sim.take_events()
	sim.command(HERO, "attack", {"target": LOOKOUT, "aim": Vector3.ZERO})
	var hits := _of(_steps(sim, 60), "attack").map(func(event: Dictionary) -> Dictionary: return event["data"])
	t.check(hits.size() == 3 and hits[0]["target"] == LOOKOUT and hits[1]["target"] == LOOKOUT and hits[0]["damage"] == 7 and hits[1]["damage"] == 11 and not hits[2]["hit"], "7, then 11, then a miss, after the archer: %s" % [hits.map(func(d: Dictionary) -> Array: return [d["target"], d.get("damage", 0)])])
	t.check(guard.hp == 297 and guard.position.distance_to(FREE + Vector3(6, 0, 0)) < 0.01, "no Charisma in the rays and no push")
	t.check(hero.beams.is_empty(), "four, not five")
	# The key itself also points the next one.
	_cast(sim, 3, false, [2, 2, 2, 2], GUARD)
	sim.take_events()
	_steps(sim, 8)
	t.check(sim.command(HERO, "skill", {"n": 3, "alt": false, "target": LOOKOUT, "aim": Vector3.ZERO}) == "" and hero.slots == [0, 0, 0], "the key points, it does not spend")
	t.check(_cast(sim, 3, false, [], GUARD).contains("короткий отдых"), "no third slot")
	# Fire is what it is.
	guard.stats["immune"] = ["fire"]
	hero.slots = [0, 0, 1]
	_cast(sim, 3, false, [10, 6, 6], GUARD)
	t.check(_of(sim.take_events(), "attack")[0]["data"]["damage"] == 0, "whoever does not burn does not mind")
	t.check(archer.hp < 300, "the archer did")
	_done(sim)
	t.groups_done += 1


func _rebuke() -> void:
	var sim: Match = await _pair(["warlock"], 1.4)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var blow := func(hp: int, faces: Array) -> Array:
		_fresh(sim)
		hero.hp = hp
		hero.temp_hp = 0
		sim.dice.script_faces(faces)
		sim.Blows.strike(sim, guard, hero, "Молот", 1, 8, 3, false, {"type": "bludgeoning"})
		return _of(sim.take_events(), "rebuke")
	t.check(hero.react == "low", "below half health to begin with")
	t.check(blow.call(38, [15, 1]).is_empty() and hero.slots == [0, 0, 2], "34 of 38: not yet")
	t.check(blow.call(24, [15, 1]).is_empty() and hero.hp == 20, "20 of 38 is more than half")
	var before := guard.hp
	t.check(blow.call(23, [15, 1, 1, 2, 3, 5, 1]).size() == 1 and hero.hp == 19, "19 of 38 is exactly half")
	t.check(guard.hp == before - 11 and hero.slots == [0, 0, 1] and hero.reaction_ready_at > sim.tick, "4d10 fire for a slot and the reaction: %d" % (before - guard.hp))
	hero.react = "first"
	before = guard.hp
	t.check(blow.call(38, [15, 1, 1, 2, 3, 5, 13]).size() == 1 and guard.hp == before - 5, "at the first wound; a save of 13 + 2 halves 11 to 5")
	t.check(blow.call(38, [15, 1]).is_empty() and hero.hp == 34, "no slots, no answer")
	hero.refill()
	t.check(blow.call(38, [5]).is_empty() and hero.slots == [0, 0, 2], "a miss does not hurt")
	hero.react = "off"
	t.check(blow.call(38, [15, 1]).is_empty(), "told to hold it, it holds")
	hero.react = "first"
	t.check(blow.call(4, [15, 1]).is_empty() and hero.dying, "whoever has fallen answers nothing")
	Powers.heal(sim, hero, 38)
	hero.prone = false
	Ailments.afflict(sim, hero, "blinded", 0, 0)
	t.check(blow.call(38, [15, 15, 1]).is_empty() and hero.slots == [0, 0, 2], "one has to see who it was")
	Ailments.cure(sim, hero, "blinded")
	# From afar: 18 m and not a hand more.
	for case: Array in [[17.95, 1], [18.05, 0]]:
		_put(sim, HERO, FREE + Vector3(-10, 0, 0))
		guard.position = Vector3(hero.position.x + case[0], 0, FREE.z)
		hero.refill()
		await t.physics_frame
		_fresh(sim)
		hero.hp = 38
		sim.dice.script_faces([15, 1, 1, 1, 1, 1, 1])
		sim.Blows.strike(sim, guard, hero, "Лук", 1, 6, 3, true, {"type": "piercing"})
		t.check(_of(sim.take_events(), "rebuke").size() == case[1], "at %.2f m" % case[0])
	_done(sim)
	t.groups_done += 1


func _blade() -> void:
	var sim: Match = await _pair(["warlock"], 1.4)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(_cast(sim, 4, false, []) == "" and hero.weapon == "blade" and hero.forged and hero.bonus_ready_at > sim.tick, "called from nowhere for a bonus action")
	hero.bonus_ready_at = sim.tick + 100
	t.check(sim.command(HERO, "skill", {"n": 4, "alt": false, "target": 0, "aim": Vector3.ZERO}) == "" and hero.weapon == "beam" and sim.command(HERO, "way", {"id": "blade"}) == "" and hero.weapon == "blade", "once called it is always at hand")
	t.check(sim.command(HERO, "way", {"id": "flame"}).contains("договор"), "the book is another pact")
	var hits := _shots(sim, [8, 6], GUARD, 0)
	t.check(hits.size() == 1 and hits[0]["hit"] and hits[0]["damage"] == 10 and not hits[0]["dis"], "8 + 7 by Charisma, 1d8 + 4, and no trouble with a foe at arm's length")
	t.check(hero.attack_ready_at - sim.tick == C.SWORD_INTERVAL, "Thirsting Blade: as quick as a fighter")
	hero.gifts.erase("thirsting")
	_shots(sim, [2], GUARD, 0)
	t.check(hero.attack_ready_at - sim.tick == C.SWORD_INTERVAL * 2, "without it half as quick")
	hero.gifts.append("thirsting")
	guard.stats["immune"] = ["necrotic"]
	hits = _shots(sim, [15, 6], GUARD, 0)
	t.check(hits[0]["damage"] == 0 and hero.wound == "necrotic", "what is dead already does not mind")
	sim.command(HERO, "gift", {"id": "blade"})
	hits = _shots(sim, [15, 6], GUARD, 0)
	t.check(hits[0]["damage"] == 10 and hero.wound == "psychic", "another kind of edge does")
	# The answer to whoever walks away.
	hero.react = "attack"
	_fresh(sim)
	sim.guard_attacks = false
	_dice(sim, [15, 3])
	guard.wish = Vector3(1, 0, 0)
	var found: Array = []
	for i in 40:
		guard.wish = Vector3(1, 0, 0)
		found.append_array(_of(_steps(sim, 1), "reaction"))
	t.check(found.size() == 1, "the blade strikes at the leaving: %s" % [found])
	hero.weapon = "beam"
	t.check(not sim.Reactions.guards_reach(sim, hero), "beams do not")
	# The rope is cut by hand too.
	hero.weapon = "blade"
	_put(sim, HERO, Vector3(C.ROPE_POINT.x - 1.0, 0, C.ROPE_POINT.z), C.ROPE_POINT)
	await t.physics_frame
	_fresh(sim)
	_dice(sim, [4, 1])
	sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": Vector3.ZERO})
	t.check(sim.cargo != "intact", "the edge goes through hemp")
	_done(sim)
	t.groups_done += 1


func _doom() -> void:
	var sim: Match = await _pair(["warlock"], 1.4)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.gifts.assign(["agonizing", "sight", "blade", "thirsting", "smite"])
	hero.weapon = "blade"
	hero.forged = true
	t.check(_cast(sim, 3, false, []) == "" and hero.dooming and hero.slots == [0, 0, 2], "readying costs nothing")
	var hits := _shots(sim, [5], GUARD, 0)
	t.check(not hits[0]["hit"] and hero.dooming and hero.slots == [0, 0, 2], "a miss keeps it")
	hits = _shots(sim, [10, 1, 1, 2, 3, 4], GUARD, 0)
	t.check(hits[0]["doom"] == [1, 2, 3, 4] and hits[0]["damage"] == 15 and hero.slots == [0, 0, 1] and guard.prone, "1 + 4 and 4d8, and the guard is down: %s" % [hits])
	t.check(not hero.dooming, "one blow, one slot")
	_cast(sim, 3, false, [])
	hits = _shots(sim, [15, 15, 1], GUARD, 0)
	t.check(not hits[0].has("doom") and hero.dooming and hero.slots == [0, 0, 1], "not twice in a round")
	_steps(sim, C.ROUND)
	hits = _shots(sim, [20, 20, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1], GUARD, 0)
	t.check(hits[0]["crit"] and hits[0]["doom"].size() == 8 and hero.slots == [0, 0, 0], "a crit doubles it")
	t.check(_cast(sim, 3, false, []).contains("короткий отдых") and not hero.dooming, "nothing left to promise")
	hero.weapon = "beam"
	hero.slots = [0, 0, 1]
	_put(sim, GUARD, FREE + Vector3(5, 0, 0))
	guard.prone = false
	t.check(_cast(sim, 3, false, [2, 2, 2, 2], GUARD) == "" and hero.beams["kind"] == "rays", "with the hands free the same key sends the rays")
	_done(sim)
	t.groups_done += 1


func _tome() -> void:
	var sim: Match = await _pair(["warlock", "fighter"], 5.0)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	hero.gifts.assign(["agonizing", "repelling", "sight", "mind", "tome"])
	t.check(sim.command(HERO, "way", {"id": "blade"}) != "", "no blade in this pact")
	_cast(sim, 4, false, [])
	t.check(hero.weapon == "flame" and hero.bonus_ready_at == 0, "the book opens by itself")
	_fresh(sim)
	_dice(sim, [12, 5, 6])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	t.check(guard.hp == 300 - 11 and hero.beams.is_empty(), "Sacred Flame from the book: 12 + 2 against 15, 2d8")
	sim.command(HERO, "way", {"id": "mock"})
	_fresh(sim)
	_dice(sim, [13, 2, 3])
	sim.command(HERO, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	t.check(guard.hp == 300 - 16 and guard.sapped_until > sim.tick, "and Vicious Mockery: 13 + 1, 2d6 and a spoiled blow")
	# A word for the dying at 9 m.
	friend.position = hero.position + Vector3(-9.1, 0, 0)
	sim.hurt(friend, 49, false)
	t.check(friend.dying, "a friend is down")
	_fresh(sim)
	t.check(sim.command(HERO, "use", {}) != "" and friend.dying, "9.1 m is too far")
	friend.position = hero.position + Vector3(-8.9, 0, 0)
	_fresh(sim)
	t.check(sim.command(HERO, "use", {}) == "" and friend.stable and not friend.dying and friend.hp == 0, "8.9 m is not, and nobody rolls")
	hero.gifts.assign(Pact.FIRST)
	friend.stable = false
	friend.dying = true
	_fresh(sim)
	t.check(sim.command(HERO, "use", {}) != "" and friend.dying, "without the book one has to walk there")
	_done(sim)
	t.groups_done += 1


func _gifts() -> void:
	var sim: Match = await _pair(["warlock", "fighter"], 5.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	# The choice is open until the first blow, on pause too.
	sim.paused = true
	t.check(sim.command(HERO, "learn", {"craft": "mind"}).contains("пять") and sim.command(HERO, "learn", {"craft": "blade"}) == "" and hero.gifts == ["agonizing", "repelling", "sight"], "one out")
	t.check(sim.command(HERO, "learn", {"craft": "mind"}) == "" and sim.command(HERO, "learn", {"craft": "vigor"}) == "" and hero.gifts.size() == 5, "two in: %s" % [hero.gifts])
	sim.paused = false
	t.check(sim.command(HERO, "gift", {"id": "shadows"}) != "" and sim.command(HERO, "gift", {"id": "sight"}) != "", "what is not owned or works by itself does not answer")
	# Fiendish Vigor.
	_fresh(sim)
	t.check(sim.command(HERO, "gift", {"id": "vigor"}) == "" and hero.temp_hp == 12 and hero.attack_ready_at > sim.tick, "12 for an action")
	_fresh(sim)
	t.check(sim.command(HERO, "gift", {"id": "vigor"}) != "", "they do not add up")
	t.check(sim.command(HERO, "learn", {"craft": "vigor"}) != "" and hero.pledged, "and the choice is sealed")
	# Eldritch Mind.
	_cast(sim, 1, false, [], GUARD)
	_dice(sim, [3, 9])
	sim.take_events()
	sim.hurt(hero, 2, false)
	var kept := _of(sim.take_events(), "concentration")
	t.check(kept.size() == 1 and kept[0]["data"]["face"] == 9 and kept[0]["data"]["kept"], "the better of two for the thread: %s" % [kept])
	hero.gifts.erase("mind")
	_dice(sim, [3, 9])
	sim.hurt(hero, 2, false)
	t.check(hero.conc.is_empty(), "without it the first is the last")
	hero.gifts.append("shadows")
	t.check(Powers.armor(sim, hero) == 15, "Armor of Shadows: 13 + 2")
	# Dark One's Blessing: one's own kill anywhere, another's beside.
	hero.temp_hp = 0
	guard.hp = 2
	hero.repel = false
	_shots(sim, [15, 5])
	t.check(guard.dead and hero.temp_hp == 9, "a kill at 5 m: Charisma and the level")
	hero.temp_hp = 0
	var archer := _second(sim, hero.position + Vector3(0, 0, 3.0 + 0.35))
	archer.hp = 1
	sim.hurt(archer, 5, false)
	t.check(hero.temp_hp == 9, "a friend's kill beside the warlock")
	hero.temp_hp = 0
	archer = _second(sim, hero.position + Vector3(0, 0, 3.6), "lookout", 102)
	archer.hp = 1
	sim.hurt(archer, 5, false)
	t.check(hero.temp_hp == 0, "not one further off")
	archer = _second(sim, hero.position + Vector3(0, 0, 2.0), "lookout", 103)
	archer.hp = 1
	hero.temp_hp = 11
	sim.hurt(archer, 5, false)
	t.check(hero.temp_hp == 11, "and never less than there was")
	_done(sim)
	t.groups_done += 1


func _rite_and_rest() -> void:
	var sim: Match = await _pair(["warlock"], 12.0)
	var hero: Actor = sim.actors[HERO]
	sim.guard_attacks = false
	t.check(sim.command(HERO, "gift", {"id": "rite"}).contains("целы"), "nothing to bring back")
	hero.slots = [0, 0, 0]
	t.check(sim.command(HERO, "gift", {"id": "rite"}) == "" and hero.state()["pact"]["rite"] == sim.tick + C.MINUTE, "a minute")
	_steps(sim, 100)
	sim.command(HERO, "attack", {"target": 0, "aim": FREE + Vector3(3, 1, 0)})
	var events := _steps(sim, 1)
	t.check(hero.rite.is_empty() and _of(events, "rite").size() == 1 and _of(events, "rite")[0]["data"]["state"] == "broken" and not hero.cunning, "a shot breaks it, and it is not used up")
	_fresh(sim)
	sim.command(HERO, "gift", {"id": "rite"})
	for i in 60: # a walk does not
		sim.set_input(HERO, Vector2(0, -1), 0.0, false)
		sim.step()
	t.check(not hero.rite.is_empty(), "one may pace about")
	_steps(sim, C.MINUTE - 61)
	t.check(hero.slots == [0, 0, 0], "a tick before the end there is nothing")
	_steps(sim, 1)
	t.check(hero.slots == [0, 0, 1] and hero.cunning, "half of two, rounded up")
	t.check(sim.command(HERO, "gift", {"id": "rite"}).contains("долгий отдых"), "once")
	hero.hp = 20
	sim.dice._queue.clear()
	sim.Rest.gives(sim)
	t.check(hero.slots == [0, 0, 2] and hero.hp > 20 and hero.cunning, "a short rest brings both back, not the rite")
	hero.refill()
	t.check(not hero.cunning, "a long one does")
	_done(sim)
	t.groups_done += 1


func _warlock_kept() -> void:
	var sim: Match = await _pair(["warlock", "warlock"], 5.0)
	var hero: Actor = sim.actors[HERO]
	hero.gifts.assign(["agonizing", "sight", "blade", "thirsting", "smite"])
	hero.weapon = "blade"
	hero.forged = true
	hero.wound = "radiant"
	hero.hexing = "dex"
	hero.dooming = true
	_cast(sim, 2, false, [], 0, FREE + Vector3(3, 0.1, 0))
	_fresh(sim, FRIEND)
	sim.command(FRIEND, "skill", {"n": 1, "alt": false, "target": GUARD, "aim": Vector3.ZERO})
	_dice(sim, [2])
	sim.command(FRIEND, "attack", {"target": GUARD, "aim": Vector3.ZERO})
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["warlock", "warlock"])
	other.load_state(data)
	var again: Actor = other.actors[HERO]
	var second: Actor = other.actors[FRIEND]
	t.check(again.gifts == hero.gifts and again.weapon == "blade" and again.forged and again.wound == "radiant" and again.hexing == "dex" and again.dooming and again.pledged, "the pact is kept: %s" % [again.gifts])
	t.check(second.conc["kind"] == "hex" and Warlock.cursed_by(other, other.actors[GUARD]) == [FRIEND] and second.beams.get("left", 0) == 1, "and so are the curse and the beam on its way")
	other.paused = false
	other.take_events()
	other.dice.script_faces([2])
	_steps(other, 16)
	t.check(second.beams.is_empty() and other.glooms.size() == 1 and other.actors[GUARD].gloom.size() == 1, "which leaves after the pause; the darkness is back")
	t.check(Ailments.sees(again, other.actors[GUARD]) and not Ailments.sees(other.actors[GUARD], again), "for everybody but the warlocks")
	_done(sim)
	_done(other)
	t.groups_done += 1
