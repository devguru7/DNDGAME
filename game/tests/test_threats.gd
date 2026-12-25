extends "res://tests/test_foes.gd"
## An attack of a monster or of the lantern comes true in two steps: whom it finds, then what it does.
## The first throws no dice and touches nobody; the second does what it is told to those it is given,
## so a blow may be held between the two. The master's keys and the clock go the same way.

const Threats := preload("res://sim/threats.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")

const FACES := [19, 3, 3, 3, 3, 3]


func run(tree: SceneTree) -> void:
	t = tree
	var sim := await _finale()
	_two_steps(sim)
	_by_hand(sim)
	_on_its_way(sim)
	_long_enough(sim)
	sim.get_parent().queue_free()


## Begins one of the four with the hero in its way: [the body or null, what will come true].
func _begin(sim: Match, kind: String) -> Array:
	var foe := _body(sim, {"swing": "guard", "sector": "keeper", "aim": "lookout", "wave": "keeper", "beam": "keeper"}[kind])
	_clean(sim, foe)
	var hero: Actor = sim.actors[HERO]
	hero.position = HIGH + Vector3(1.5, 0, 0)
	match kind:
		"swing", "sector":
			Threats.start_swing(sim, foe, hero)
			return [foe, Threats.SWING]
		"aim":
			Threats.start_aim(sim, foe, hero)
		"wave":
			Threats.start_wave(sim, foe, Vector3.RIGHT, HERO)
		"beam":
			hero.position = Map.ring_point(37.0)
			Threats.start_beam(sim, 0)
			foe = null
	return [foe, sim.hazards[0]]


func _state(sim: Match) -> String:
	var out := "%s %s %d %d" % [sim.hazards, sim.mission.braces, sim._next_event, sim.dice.queued()]
	for actor: Actor in sim.actors.values():
		for field: Dictionary in actor.get_script().get_script_property_list():
			if field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and field["type"] != TYPE_OBJECT:
				out += "|%s" % [actor.get(field["name"])]
	return out


func _two_steps(sim: Match) -> void:
	var hero: Actor = sim.actors[HERO]
	for kind: String in ["swing", "sector", "aim", "wave", "beam"]:
		var said: String = {"swing": "whiff", "sector": "whiff", "aim": "arrow"}.get(kind, kind)
		var begun := _begin(sim, kind)
		var spot := hero.position
		sim.dice.script_faces(FACES)
		var before := _state(sim)
		var found := Threats.found(sim, begun[0], begun[1])
		t.check(found == [hero] and _state(sim) == before, "%s: finds the hero, throws nothing and changes nothing" % kind)
		hero.position += Vector3(0, 9, 9)
		t.check(Threats.found(sim, begun[0], begun[1]).is_empty(), "%s: and nobody once he is gone" % kind)
		# Whoever is not among the found is not struck, wherever he stands.
		hero.position = spot
		sim.take_events()
		Threats.land(sim, begun[0], begun[1], [] as Array[Actor])
		var events := sim.take_events()
		t.check(hero.hp == hero.max_hp and _hit(events).is_empty() and events.any(func(event: Dictionary) -> bool: return event["kind"] == said), "%s: nobody is hurt, and it is told: %s" % [kind, events.map(func(event: Dictionary) -> String: return event["kind"])])
		t.check(begun[0] == null or begun[0].windup_until == 0, "%s: the arm is down again" % kind)
		# And whoever was found is struck even if he has stepped aside since.
		begun = _begin(sim, kind)
		found = Threats.found(sim, begun[0], begun[1])
		sim.dice.script_faces(FACES)
		hero.position += Vector3(0, 9, 9)
		Threats.land(sim, begun[0], begun[1], found)
		t.check(hero.hp < hero.max_hp, "%s: the found one is hurt" % kind)
	t.check(_begin(sim, "sector")[0].windup_until > 0 and sim.hazards.size() == 1, "the anchor is shown")
	Threats.come_true(sim, _body(sim, "keeper"), Threats.SWING)
	t.check(sim.hazards.is_empty(), "and its sector goes with the blow")
	# A plain blow is for one, a marked sector for everybody in it.
	sim.add_hero(2, "fighter")
	for kind: String in ["swing", "sector"]:
		var begun := _begin(sim, kind)
		sim.actors[2].position = HIGH + Vector3(1.4, 0, 0.8)
		t.check(Threats.found(sim, begun[0], begun[1]).size() == (1 if kind == "swing" else 2), "%s: how many it finds" % kind)
	var line := _begin(sim, "aim")
	sim.actors[2].position = HIGH + Vector3(1.0, 0, 0.1)
	t.check(Threats.found(sim, line[0], line[1]) == [sim.actors[2]], "the arrow finds the nearest on the line")
	sim.remove_hero(2)
	t.groups_done += 1


func _by_hand(sim: Match) -> void:
	for kind: String in KNOWN:
		var foe := _body(sim, kind)
		_clean(sim, foe)
		t.check(Threats.shoots(foe) == (kind == "lookout"), "%s: shoots or strikes" % kind)
		sim.gm_body = foe.id
		t.check(sim.command(foe.id, "attack", {}) == "" and sim.command(foe.id, "attack", {}) == "Атака ещё не восстановилась" and sim.hazards.size() == int(kind != "guard"), "%s: once, and not again at once" % kind)
		_clean(sim, foe)
		sim.brains[foe.id] = Brain.new()
		var said := sim.command(foe.id, "wave", {})
		t.check(said == ("" if kind == "keeper" else "Это умение смотрителя") and Threats.hazard_of(sim, foe.id, "wave") == (kind == "keeper"), "%s: the wave: %s" % [kind, said])
		if kind == "keeper":
			t.check(sim.command(foe.id, "wave", {}) == "Волна ещё не готова", "one wave at a time")
	sim.gm_body = 0
	# A place is taken by a shooter only, whoever it is by name.
	var lookout := _body(sim, "lookout")
	var guard := _body(sim, "guard")
	_clean(sim, lookout)
	for foe: Actor in [lookout, guard]:
		sim.brains[foe.id] = Brain.new()
		sim.brains[foe.id].post = HIGH
	t.check(Threats.post_taken(sim, guard.id, HIGH) and not Threats.post_taken(sim, lookout.id, HIGH) and not Threats.post_taken(sim, guard.id, HIGH + Vector3(1.1, 0, 0)), "a post is taken by the lookout")
	t.groups_done += 1


## The clock: everything in its turn, and an attack that was broken off does not come.
func _on_its_way(sim: Match) -> void:
	var hero: Actor = sim.actors[HERO]
	for kind: String in ["swing", "sector", "aim", "wave", "beam"]:
		for how: String in ["comes", "dropped", "stunned"]:
			if kind == "beam" and how != "comes":
				continue
			var begun := _begin(sim, kind)
			var foe: Actor = begun[0]
			var due: int = foe.windup_until if foe != null else sim.hazards[0]["until"]
			sim.take_events()
			sim.dice.script_faces(FACES)
			sim.tick = due - 1
			Threats.step(sim, sim.actors.keys())
			t.check(sim.take_events().is_empty() and hero.hp == hero.max_hp, "%s: not a tick too early" % kind)
			if how == "dropped":
				foe.windup_until = 0
			elif how == "stunned":
				sim.Ailments.afflict(sim, foe, "stunned", HERO, 60)
			sim.tick = due
			sim.take_events()
			Threats.step(sim, sim.actors.keys())
			t.check((hero.hp < hero.max_hp) == (how == "comes"), "%s, %s" % [kind, how])
			if kind != "sector" or how == "comes":
				t.check(sim.hazards.is_empty(), "%s, %s: nothing is left on the floor" % [kind, how])
			sim.dice._queue.clear()
			if foe != null:
				sim.Ailments.cure(sim, foe, "stunned")
	# The sector is only a picture: the arm itself strikes, and once.
	_begin(sim, "sector")
	sim.tick = sim.hazards[0]["until"]
	sim.take_events()
	Threats.advance(sim)
	t.check(sim.hazards.size() == 1 and sim.take_events().is_empty(), "the sector waits for the arm")
	# A raised wave is not a swing of the anchor.
	_begin(sim, "wave")
	sim.tick = sim.hazards[0]["until"]
	sim.dice.script_faces(FACES)
	sim.take_events()
	Threats.step(sim, sim.actors.keys())
	var events := sim.take_events()
	t.check(_hit(events).is_empty() and events.any(func(event: Dictionary) -> bool: return event["kind"] == "wave"), "only the wave comes")
	sim.dice._queue.clear()
	t.groups_done += 1


## The new way of fighting makes a short wind-up longer, and only that: the next blow comes no later. The old one goes by the table.
func _long_enough(sim: Match) -> void:
	for kind: String in ["swing", "sector", "aim", "wave", "beam"]:
		var heavy := kind in ["sector", "wave"]
		for combat: String in [Combat.OLD, Combat.NEW]:
			sim.combat = combat
			var least := 0 if combat == Combat.OLD else 33 if heavy else 24 # 1.1 s and 0.8 s
			for written: int in [0, 10, 33, 60]: # 0: what the game itself has
				if written > 0 and kind in ["wave", "beam"]:
					continue
				var foe := _body(sim, {"swing": "guard", "sector": "keeper", "aim": "lookout"}.get(kind, "keeper"))
				var moves: Dictionary = foe.stats["moves"]
				if written > 0:
					foe.stats["moves"] = moves.duplicate(true)
					foe.stats["moves"]["attack"]["windup"] = written
				sim.take_events()
				var begun := _begin(sim, kind)
				var up: int = (begun[0].windup_until if begun[0] != null else sim.hazards[0]["until"]) - sim.tick
				var own: int = written if written > 0 else {"swing": 23, "sector": 33, "aim": 27, "wave": 45, "beam": 60}[kind]
				t.check(up == maxi(own, least), "%s, %s, %d in the table: up for %d ticks" % [combat, kind, own, up])
				for hazard: Dictionary in sim.hazards:
					t.check(hazard["until"] == sim.tick + up, "and the floor says the same")
				for event: Dictionary in sim.take_events():
					t.check(not event["data"].has("until") or event["data"]["until"] == sim.tick + up, "and so does the screen: %s" % event)
				if kind in ["swing", "sector", "aim"]:
					t.check(foe.attack_ready_at == sim.tick + int(foe.stats["interval"]) and up < int(foe.stats["interval"]), "%s, %s: the next blow no later than before" % [combat, kind])
				foe.stats["moves"] = moves
	sim.combat = Combat.OLD
	t.groups_done += 1
