extends "res://tests/test_grimoire.gd"
## Getting free by one's own strength in the new way: a grip, roots, a web and terror, for every class. The time the server tells
## beforehand is the time it takes, no d20 is thrown, the action goes only when the hold gives; let go, down or carried off, nothing is
## spent. A fighter may put the second wind into it. In the old way the dice are as they were.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Wrest := preload("res://sim/wrest.gd")
const Tempo := preload("res://sim/tempo.gd")

const CLASSES := ["fighter", "barbarian", "rogue", "monk", "wizard", "priest", "bard", "druid", "paladin", "ranger", "sorcerer", "warlock"]
const HOLDS := ["grip", "entangle", "web", "ensnare"]


func run(tree: SceneTree) -> void:
	t = tree
	_reckoning()
	await _classes()
	await _breaks()
	await _spurt()
	await _terror()
	await _old()


func _reckoning() -> void:
	for row: Array in [[15, 15, 0, 1.5], [20, 15, 0, 1.5], [5, 15, 0, 3.0], [-2, 15, 0, 4.0], [5, 15, 1, 1.5], [15, 15, 1, 1.0], [15, 15, -1, 3.0], [5, 15, -1, 4.0]]:
		t.check(HandRules.wrest(row[0], row[1], row[2] > 0, row[2] < 0) == roundi(row[3] * C.TPS), "%s: %d" % [row, HandRules.wrest(row[0], row[1], row[2] > 0, row[2] < 0)])
		t.check(HandRules.wrest(row[0], row[1], true, true) == HandRules.wrest(row[0], row[1], false, false), "one against the other is neither")
	t.groups_done += 1


func _scene_of(cls: String) -> Match:
	var sim := await _with(cls, [], 1.4)
	sim.combat = Combat.NEW
	sim.brains.clear()
	_loose(sim)
	return sim


func _loose(sim: Match) -> void:
	_again(sim, 1.4)
	for actor: Actor in sim.actors.values():
		t.rest(actor)
		actor.stats["interval"] = actor.stats.get("interval", C.SWORD_INTERVAL)
		actor.channel_until = 0
		actor.grappled_by = 0
		actor.grappling = 0


func _hold(sim: Match, what: String) -> void:
	var hero: Actor = sim.actors[HERO]
	if what == "grip":
		t.check(Powers.hold(sim, sim.actors[GUARD], hero) == "", "held")
	else:
		Ailments.afflict(sim, hero, "restrained", FRIEND, 9000, {"spell": what})
	sim.take_events()


func _promised(sim: Match) -> int:
	return sim.snapshot(false, HERO).get("wrest", 0)


## Every hold for every class: the snapshot promises, the server keeps it, to the tick.
func _classes() -> void:
	for cls: String in CLASSES:
		var sim := await _scene_of(cls)
		var hero: Actor = sim.actors[HERO]
		t.check(_promised(sim) == 0 and Wrest.begin(sim, hero) != "", "%s: nothing holds, nothing to tear" % cls)
		for what: String in HOLDS:
			_loose(sim)
			_hold(sim, what)
			var needs := _promised(sim)
			t.check(needs >= HandRules.WREST_LEAST * C.TPS and needs <= HandRules.WREST_MOST * C.TPS, "%s, %s: %d ticks" % [cls, what, needs])
			_step(sim, C.ROUND + 5)
			t.check(Wrest.held(hero) == what, "%s, %s: nobody gets free without pulling" % [cls, what])
			t.rest(hero)
			sim.take_events()
			needs = _promised(sim)
			t.check(sim.command(HERO, "use", {}) == "", "%s pulls at %s" % [cls, what])
			_step(sim, needs - 1)
			t.check(Wrest.held(hero) == what and Tempo.main_refusal(sim, hero) == "", "%s, %s: a tick before the end it holds and nothing is spent" % [cls, what])
			_step(sim, 1)
			t.check(Wrest.held(hero) == "" and not hero.has("restrained") and Tempo.main_refusal(sim, hero) != "", "%s, %s: then it gives, for the action" % [cls, what])
			t.check(_of(sim.events, "wrested").size() == 1 and _of(sim.events, "struggle").is_empty() and _of(sim.events, "escape").is_empty(), "%s, %s: told, without dice" % [cls, what])
		_done(sim)
	t.groups_done += 1


## Everything that ends it costs nothing, and a wound does not end it.
func _breaks() -> void:
	var sim := await _scene_of("rogue")
	var hero: Actor = sim.actors[HERO]
	for how: String in ["let go", "down", "carried off", "freed", "wound", "walks", "bandage", "blow", "loaded"]:
		_loose(sim)
		_hold(sim, "grip")
		sim.command(HERO, "use", {})
		_step(sim, 10)
		match how:
			"let go":
				sim.command(HERO, "use", {"off": true})
			"down":
				sim.hurt(hero, hero.hp, false)
			"carried off":
				hero.position += Vector3(9, 0, 0)
			"freed":
				Powers.release(sim, sim.actors[GUARD])
			"wound":
				sim.hurt(hero, 3, false)
			"walks":
				sim.set_input(HERO, Vector2(0, 1), hero.yaw, false)
			"blow":
				sim.command(HERO, "attack", {"target": GUARD, "aim": sim.actors[GUARD].at_height(1.0)})
			"loaded":
				var kept := Save.capture(sim)
				sim.load_state(kept)
				sim.paused = false
				sim.brains.clear()
				hero = sim.actors[HERO]
		var spent: int = hero.attack_ready_at
		_step(sim, 2)
		var goes_on := how in ["wound", "walks", "bandage"]
		t.check(Wrest.working(sim, hero) == goes_on, "%s: goes on %s" % [how, goes_on])
		if how in ["let go", "loaded"]:
			t.check(Wrest.held(hero) == "grip" and spent == 0, "%s: held still, and nothing is spent" % how)
			sim.command(HERO, "use", {})
			t.check(hero.channel_until == sim.tick + _promised(sim), "%s: from the beginning" % how)
	# The other deeds of this key wait: whoever is held only pulls.
	_loose(sim)
	_hold(sim, "web")
	(sim.actors[FRIEND] as Actor).dying = true
	(sim.actors[FRIEND] as Actor).hp = 0
	sim.command(HERO, "use", {})
	t.check(Wrest.working(sim, hero) and (sim.actors[FRIEND] as Actor).dying, "first free, then the fallen")
	# Not without an action.
	_loose(sim)
	_hold(sim, "web")
	Tempo.spend_main(sim, hero, C.SWORD_INTERVAL)
	t.check(sim.command(HERO, "use", {}) != "" and not Wrest.working(sim, hero), "no action, no pull")
	_done(sim)
	# A rage tears twice as fast, a foe still throws dice.
	sim = await _scene_of("barbarian")
	hero = sim.actors[HERO]
	_hold(sim, "entangle")
	var calm := _promised(sim)
	hero.rage_until = sim.tick + 900
	t.check(absi(_promised(sim) * 2 - calm) <= 1 or _promised(sim) == C.TPS, "a rage: %d after %d" % [_promised(sim), calm])
	_loose(sim)
	Ailments.afflict(sim, sim.actors[GUARD], "restrained", HERO, 900, {"spell": "entangle"})
	sim.take_events()
	Druid.struggle(sim, sim.actors[GUARD])
	t.check(_of(sim.events, "struggle").size() == 1, "a foe throws")
	_done(sim)
	t.groups_done += 1


func _spurt() -> void:
	var sim := await _scene_of("fighter")
	var hero: Actor = sim.actors[HERO]
	for how: String in ["again", "late", "kept back", "no wind"]:
		_loose(sim)
		_hold(sim, "web")
		hero.use_inspiration = how != "kept back"
		hero.winds = 0 if how == "no wind" else 2
		sim.command(HERO, "use", {})
		_step(sim, 10)
		var left := hero.channel_until - sim.tick
		sim.command(HERO, "use", {"off": true})
		_step(sim, HandRules.WREST_AGAIN + 1 if how == "late" else 4)
		var going := Wrest.working(sim, hero)
		sim.command(HERO, "use", {})
		if how == "again":
			t.check(going and hero.winds == 1 and hero.channel_until - sim.tick == ceili((left - 4) / 2.0), "a half of what is left: %d of %d" % [hero.channel_until - sim.tick, left])
			sim.command(HERO, "use", {"off": true})
			t.check(not Wrest.working(sim, hero) and hero.winds == 1, "once")
		else:
			t.check(not going and hero.winds == (0 if how == "no wind" else 2), "%s: nothing is spent" % how)
	_done(sim)
	t.groups_done += 1


## Out of sight for three seconds, by a turn of the head too, or a word of a bard.
func _terror() -> void:
	for how: String in ["looks", "turns away", "glances", "bard", "old"]:
		var sim := await _new_match(["sorcerer", "fighter", "bard"])
		sim.combat = Combat.OLD if how == "old" else Combat.NEW
		sim.brains.clear()
		var caster: Actor = sim.actors[1]
		var hero: Actor = sim.actors[2]
		_ready(sim)
		sim.actors[GUARD].position = Vector3(-9, 0, -3)
		caster.position = Vector3(-6, 0, 6)
		hero.position = Vector3(0, 0, 6)
		sim.actors[3].position = Vector3(0, 0, 7.5)
		Powers._concentrate(sim, caster, {"kind": "dread", "until": sim.tick + 9000, "targets": [2], "turns": {2: sim.tick + 9000}, "firm": true})
		Ailments.afflict(sim, hero, "frightened", 1, 9000, {"spell": "dread"})
		hero.stats["wis_save"] = 40
		var away := HERE_AWAY if how != "looks" else -HERE_AWAY
		var free_at := -1
		for i in HandRules.TERROR_TICKS * 2:
			hero.yaw = atan2(-(away.x if how != "glances" or i % 60 != 0 else -away.x), 0.0)
			if how == "bard" and i == 5:
				Wrest.heartened(sim, hero)
			sim.step()
			if free_at == -1 and not hero.has("frightened"):
				free_at = i
		t.check(free_at == {"looks": -1, "turns away": HandRules.TERROR_TICKS, "glances": -1, "bard": 5, "old": -1}[how], "%s: free at %d" % [how, free_at])
		t.check(_of(sim.events, "dread_save").is_empty() and (how != "turns away" or _of(sim.events, "came_to").size() == 1), "%s: no dice" % how)
		_done(sim)
	t.groups_done += 1


const HERE_AWAY := Vector3(1, 0, 0) # from the caster


## In the old way whoever is held throws by itself, and the key throws against roots at once.
func _old() -> void:
	var sim := await _scene_of("fighter")
	var hero: Actor = sim.actors[HERO]
	sim.combat = Combat.OLD
	_hold(sim, "grip")
	_step(sim, C.ESCAPE_TICKS + 2)
	t.check(_of(sim.events, "escape").size() == 1 and _promised(sim) == 0, "the dice every round")
	_loose(sim)
	_hold(sim, "entangle")
	hero.escape_at = 0
	sim.command(HERO, "use", {})
	t.check(_of(sim.events, "struggle").size() == 1, "and against the roots")
	_done(sim)
	t.groups_done += 1
