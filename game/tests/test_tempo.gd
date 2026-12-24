extends "res://tests/test_heroes.gd"
## The pace of a fight: what a deed costs, when it may be done again, what others do to somebody's
## time, and that all of it goes through sim/tempo.gd.

const Tempo := preload("res://sim/tempo.gd")
const Gear := preload("res://sim/gear.gd")
const CLOCKS := ["attack_ready_at", "bonus_ready_at", "reaction_ready_at"]
const GUARD := 100
## [class, command, its data, the clock that pays, for how long]
const DEEDS := [
	["fighter", "attack", {"target": GUARD}, "attack_ready_at", C.SWORD_INTERVAL],
	["fighter", "shove", {"target": GUARD}, "attack_ready_at", C.SWORD_INTERVAL],
	["fighter", "skill", {"n": 2}, "bonus_ready_at", C.BONUS_TICKS],
	["fighter", "skill", {"n": 6}, "attack_ready_at", C.SWORD_INTERVAL],
	["wizard", "attack", {"target": GUARD}, "attack_ready_at", C.FIREBOLT_INTERVAL],
	["wizard", "skill", {"n": 4, "target": GUARD}, "attack_ready_at", C.FIREBOLT_INTERVAL],
	["wizard", "skill", {"n": 2, "aim": Vector3(-2, 0, 0)}, "bonus_ready_at", C.BONUS_TICKS],
	["priest", "skill", {"n": 1}, "bonus_ready_at", C.BONUS_TICKS],
	["priest", "skill", {"n": 2}, "attack_ready_at", C.PRIEST_INTERVAL],
	["barbarian", "skill", {"n": 2}, "bonus_ready_at", C.BONUS_TICKS],
	["paladin", "skill", {"n": 5}, "bonus_ready_at", C.BONUS_TICKS],
	["paladin", "attack", {"target": GUARD}, "attack_ready_at", C.SWORD_INTERVAL],
]


func run(tree: SceneTree) -> void:
	t = tree
	await _clocks()
	await _deeds()
	await _others()
	_one_place()


## The tick before, the tick itself, and nothing that lengthens what it should shorten.
func _clocks() -> void:
	var sim := await _party(["fighter"])
	for id: int in [1, GUARD]: # a monster lives by the same clocks
		var body: Actor = sim.actors[id]
		Tempo.spend_main(sim, body, 40)
		Tempo.spend_bonus(sim, body)
		Tempo.spend_reaction(sim, body)
		t.check(_waits(sim, body) == [40, C.BONUS_TICKS, C.REACTION_TICKS], "%d: spent" % id)
		var began := sim.tick
		for wait: Array in [[40, "main"], [C.BONUS_TICKS, "bonus"], [C.REACTION_TICKS, "reaction"]]:
			for short: int in [1, 0]:
				sim.tick = began + wait[0] - short
				var ready: bool = {"main": Tempo.main_ready, "bonus": Tempo.bonus_ready, "reaction": Tempo.reaction_ready}[wait[1]].call(sim, body)
				t.check(ready == (short == 0), "%d, %s: %d ticks before" % [id, wait[1], short])
				if wait[1] != "reaction":
					var why: String = {"main": Tempo.main_refusal, "bonus": Tempo.bonus_refusal}[wait[1]].call(sim, body)
					t.check((why == "") == ready, "%d, %s: a refusal while it waits: %s" % [id, wait[1], why])
				if wait[1] == "main":
					t.check(Tempo.main_left(sim, body) == short, "%d: how long is left" % id)
		sim.tick = began
		Tempo.delay_main(sim, body, 39)
		Tempo.delay_bonus(sim, body, C.BONUS_TICKS - 1)
		Tempo.delay_reaction(sim, body, 2)
		Tempo.hurry_main(sim, body, 41)
		t.check(_waits(sim, body) == [40, C.BONUS_TICKS, C.REACTION_TICKS], "%d: a delay gives nothing back and a hurry takes nothing" % id)
		var kept := Tempo.stamp(body)
		t.check(Tempo.idle_since(body, kept), "%d: nothing was done" % id)
		Tempo.delay_main(sim, body, 41)
		Tempo.delay_reaction(sim, body, C.REACTION_TICKS + 5)
		t.check(_waits(sim, body) == [41, C.BONUS_TICKS, C.REACTION_TICKS + 5] and not Tempo.idle_since(body, kept), "%d: a delay" % id)
		Tempo.hurry_main(sim, body, 14)
		t.check(Tempo.main_left(sim, body) == 14, "%d: sooner, but not at once" % id)
		Tempo.hurry_main(sim, body)
		kept = Tempo.stamp(body)
		Tempo.delay_bonus(sim, body, C.BONUS_TICKS + 1)
		t.check(Tempo.main_ready(sim, body) and Tempo.main_left(sim, body) == 0 and not Tempo.idle_since(body, kept), "%d: at once" % id)
	_done(sim)
	t.groups_done += 1


func _waits(sim: Match, body: Actor) -> Array:
	return CLOCKS.map(func(clock: String) -> int: return maxi(int(body.get(clock)) - sim.tick, 0))


## One deed moves one clock, and while that clock runs the deed is refused and costs nothing.
func _deeds() -> void:
	var classes := ["fighter", "wizard", "priest", "barbarian", "paladin"]
	var sim := await _party(classes)
	sim.tick = 1000
	var guard: Actor = sim.actors[GUARD]
	for deed: Array in DEEDS:
		var hero: Actor = sim.actors[classes.find(deed[0]) + 1]
		var name := "%s, %s %s" % [deed[0], deed[1], deed[2]]
		for early: bool in [true, false]:
			sim.tick += 100
			for other: Actor in sim.actors.values():
				other.position = Vector3(-4, 0, 4 + other.id % 10)
				for clock: String in CLOCKS:
					other.set(clock, 0)
			hero.position = Vector3(0, 0, 6)
			guard.position = Vector3(1.2, 0, 6)
			guard.hp = guard.max_hp
			hero.hp = hero.max_hp / 2
			hero.slot_lock_until = 0
			hero.face_towards(guard.position)
			_dice(sim, [2, 2, 2, 2, 2, 2, 2, 2])
			if early:
				hero.set(deed[3], sim.tick + C.INPUT_BUFFER_TICKS + 1)
			var before := [hero.slots.duplicate(), hero.winds, hero.rages, hero.potions, hero.grip, guard.hp]
			var reason := sim.command(hero.id, deed[1], deed[2])
			var after := [hero.slots, hero.winds, hero.rages, hero.potions, hero.grip, guard.hp]
			var due := {"attack_ready_at": 0, "bonus_ready_at": 0, "reaction_ready_at": 0}
			due[deed[3]] = C.INPUT_BUFFER_TICKS + 1 if early else deed[4]
			t.check((reason == "") == not early and (not early or before == after), "%s, %s: %s" % [name, "too early" if early else "in time", reason])
			t.check(_waits(sim, hero) == due.values(), "%s, %s: the clocks %s" % [name, "too early" if early else "in time", _waits(sim, hero)])
	_done(sim)
	t.groups_done += 1


## Time given back, time taken away, and the reactions that say nothing about themselves.
func _others() -> void:
	var sim := await _party(["fighter", "bard", "monk"])
	sim.tick = 1000
	var fighter: Actor = sim.actors[1]
	var bard: Actor = sim.actors[2]
	var guard: Actor = sim.actors[GUARD]
	guard.max_hp = 200
	guard.hp = 200
	fighter.position = Vector3(0, 0, 6)
	guard.position = Vector3(1.2, 0, 6)
	bard.position = Vector3(-3, 0, 6)
	sim.actors[3].position = Vector3(-3, 0, 2)
	t.check(sim.command(1, "attack", {"target": GUARD}) == "" and sim.command(1, "skill", {"n": 3}) == "" and Tempo.main_left(sim, fighter) == 0, "a surge gives the action back at once")
	sim.actors[1].surge_swings = 0
	sim.Scrolls.quicken(sim, fighter, 1)
	fighter.haste_next = 0
	for gap: int in [C.HASTE_GAP, C.SWORD_INTERVAL]: # the second one within a round is a plain one
		sim.tick += 100
		t.check(sim.command(1, "attack", {"target": GUARD}) == "" and Tempo.main_left(sim, fighter) == gap, "haste, once a round: %d" % Tempo.main_left(sim, fighter))
	# Held by the fighter, it wrestles instead of striking, and a longer wait stays as it was.
	for wait: int in [0, C.GUARD_INTERVAL + 20]:
		sim.Powers._seize(sim, fighter, guard)
		guard.escape_at = 0
		guard.attack_ready_at = sim.tick + wait
		sim.Powers._held(sim, guard)
		t.check(Tempo.main_left(sim, guard) == maxi(wait, C.GUARD_INTERVAL), "wrestling is its action: %d" % Tempo.main_left(sim, guard))
	sim.Powers.release(sim, fighter)
	# Whispers drive it off by its reaction: once in a round.
	sim.take_events()
	for ready: bool in [true, false]:
		guard.flee_until = 0
		guard.reaction_ready_at = 0 if ready else sim.tick + 1
		bard.attack_ready_at = 0
		bard.slot_lock_until = 0
		_dice(sim, [1, 1, 1, 1, 1, 1, 1])
		t.check(sim.command(2, "skill", {"n": 2, "target": GUARD}) == "" and (guard.flee_until > sim.tick) == ready and _waits(sim, guard)[2] == (C.REACTION_TICKS if ready else 1), "whispers, the reaction is %s" % ("there" if ready else "spent"))
	# The ring too, and it tells of itself in its own words.
	var ring := Gear.add(sim, "ring_evasion", 1)
	ring["worn"] = true
	Gear.refit(sim, fighter)
	fighter.reaction_ready_at = 0
	sim.take_events()
	var left: int = ring["left"]
	t.check(Gear.evades(sim, fighter) and not Gear.evades(sim, fighter) and ring["left"] == left - 1 and _waits(sim, fighter)[2] == C.REACTION_TICKS, "the ring of evasion is a reaction")
	t.check(_of(sim.take_events(), "reaction").is_empty(), "and it is not announced twice")
	_done(sim)
	t.groups_done += 1


## Another pace is to be a change of one file: nobody else reads or moves the clocks.
func _one_place() -> void:
	var clock := RegEx.create_from_string("\\b(attack|bonus|reaction)_ready_at\\b")
	var known := {"res://sim/actor.gd": 6, "res://sim/save.gd": 3} # the body keeps and shows them, the save writes them
	var seen := 0
	for folder: String in ["res://core", "res://sim", "res://net", "res://view", "res://voice"]:
		for file in DirAccess.get_files_at(folder):
			var path := folder.path_join(file)
			if file.get_extension() != "gd" or path == "res://sim/tempo.gd":
				continue
			seen += 1
			var found := clock.search_all(FileAccess.get_file_as_string(path)).size()
			t.check(found == known.get(path, 0), "%s leaves the clocks to sim/tempo.gd: %d" % [path, found])
	t.check(seen > 60 and clock.search_all(FileAccess.get_file_as_string("res://sim/tempo.gd")).size() > 10, "all the files are looked through: %d" % seen)
	t.groups_done += 1
