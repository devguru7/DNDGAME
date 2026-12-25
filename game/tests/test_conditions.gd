extends "res://tests/test_heroes.gd"
## The fifteen conditions: what each one does, where it comes from, how it ends, every pair
## and every triple of them together, saving, and the arithmetic of damage around them.

const Conditions := preload("res://core/conditions.gd")
const Ailments := preload("res://sim/ailments.gd")
const Rules := preload("res://core/rules.gd")
const Dice := preload("res://core/dice.gd")
const Stocks := preload("res://core/stocks.gd")
const Save := preload("res://sim/save.gd")
const Proposals := preload("res://sim/proposals.gd")

const HERO := 1
const FRIEND := 2
const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	_arithmetic()
	await _each()
	await _movement()
	await _minds()
	await _sources()
	await _together()
	await _buffer()
	await _by_the_master()
	await _master_hold()
	await _saved()


func _arithmetic() -> void:
	t.check(Conditions.ALL.size() == 15 and Conditions.faults().is_empty(), "fifteen sound entries: %s" % [Conditions.faults()])
	t.check(Rules.half(27) == 13 and Rules.soak(13, true, false, false) == 6 and Rules.soak(13, true, true, false) == 12, "27, saved 13, resisted 6, vulnerable 12")
	t.check(Rules.soak(28 - 5, true, true, false) == 22, "the example of the SRD, page 17: 28 − 5, 11, 22")
	t.check(Rules.soak(27, true, true, true) == 0 and Rules.soak(1, true, false, false) == 0, "immunity leaves nothing; half of one is nothing")
	t.check(Rules.hero_damage_outcome(6, 32, 37) == "dying" and Rules.hero_damage_outcome(6, 32, 38) == "dead", "6 of 32: 37 fells, 38 kills")
	# Every ordered pair of faces for +7 against AC 15.
	var dice := Dice.new()
	var hits := [0, 0, 0, 0]
	for first in range(1, 21):
		for second in range(1, 21):
			for mode in 4:
				dice._queue.clear()
				dice.script_faces([first, second])
				hits[mode] += int(Rules.attack_hits(Rules.d20(dice, mode in [1, 3], mode in [2, 3]), 7, 15))
	t.check(hits == [260, 351, 169, 260], "400 pairs: plain, advantage, disadvantage, both: %s" % [hits])
	t.groups_done += 1


## One attack with two known faces: tells advantage from disadvantage by the die kept.
func _swing(sim: Match, source: int, target: int, faces: Array = [5, 15]) -> Dictionary:
	sim.take_events()
	(sim.actors[target] as Actor).hp = maxi(1, (sim.actors[target] as Actor).hp)
	_dice(sim, faces + [1, 1, 1, 1])
	sim.Blows.strike(sim, sim.actors[source], sim.actors[target], "Проба", 1, 4, 0, false)
	return _of(sim.take_events(), "attack")[0]["data"]


func _fresh(sim: Match) -> void:
	for actor: Actor in sim.actors.values():
		actor.ailments.clear()
		actor.exhaustion = 0
		actor.prone = false
		actor.stands_at = 0
		actor.hp = actor.max_hp
		actor.react = "off"
		actor.sapped_until = 0
		actor.reaction_ready_at = sim.tick + 100000
	sim.take_events()


func _each() -> void:
	var sim: Match = await _party(["fighter", "rogue"])
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
	_put(sim, FRIEND, Vector3(-9, 0, -7))
	hero.face_towards(guard.position)
	# kind: [attacks against it, its own attacks, no action, fails Dexterity, critical from beside]
	var expected := {
		"blinded": ["adv", "dis", false, false, false], "charmed": ["", "", false, false, false], "deafened": ["", "", false, false, false],
		"frightened": ["", "dis", false, false, false], "incapacitated": ["", "", true, false, false], "invisible": ["dis", "adv", false, false, false],
		"paralyzed": ["adv", "", true, true, true], "petrified": ["adv", "", true, true, false], "poisoned": ["", "dis", false, false, false],
		"restrained": ["adv", "dis", false, false, false], "stunned": ["adv", "", true, true, false], "unconscious": ["adv", "dis", true, true, true],
	}
	for kind: String in expected:
		_fresh(sim)
		var want: Array = expected[kind]
		t.check(Ailments.afflict(sim, guard, kind, HERO, 60) == "" and guard.has(kind), kind + " is laid on the guard")
		var told := _of(sim.take_events(), "afflicted")
		t.check(told.size() == 1 and told[0]["data"]["kind"] == kind, kind + " is announced once")
		var against := _swing(sim, HERO, GUARD)
		t.check([against["adv"], against["dis"]] == [want[0] == "adv", want[0] == "dis"], "%s: attacks against it %s" % [kind, [against["adv"], against["dis"]]])
		t.check(against["crit"] == want[4] and against["hit"] == (want[0] != "dis" and against["face"] == 15), "%s: critical from beside %s" % [kind, against["crit"]])
		var own := _swing(sim, GUARD, HERO)
		t.check([own["adv"], own["dis"]] == [want[1] == "adv", want[1] == "dis"], "%s: its own attacks %s" % [kind, [own["adv"], own["dis"]]])
		t.check(guard.can_act() != want[2] and guard.in_fight(), kind + ": acts or not, but is still in the fight")
		_dice(sim, [19, 19])
		t.check(Powers.save(sim, guard, "dex", 10)["saved"] != want[3], kind + ": Dexterity")
		t.check(Powers.save(sim, guard, "wis", 5).has("saved") if guard.stats.has("wis_save") else true, kind + ": other saves are rolled")
	_fresh(sim)
	# The two that follow from the state of the body itself.
	guard.prone = true
	var low := _swing(sim, HERO, GUARD)
	t.check(low["adv"] and _swing(sim, GUARD, HERO)["dis"], "prone: easier to hit from beside, worse at hitting")
	_put(sim, HERO, FREE + Vector3(-4, 0, 0), guard.position)
	t.check(_swing(sim, HERO, GUARD)["dis"], "and harder from afar")
	_put(sim, HERO, FREE, guard.position)
	guard.prone = false
	guard.grappled_by = HERO
	hero.grappling = GUARD
	t.check(guard.has("grappled") and guard.under("still") and not _swing(sim, GUARD, HERO)["dis"] and _swing(sim, GUARD, FRIEND)["dis"], "held: only others are hard to hit")
	Powers.release(sim, hero)
	# Restrained: disadvantage on Dexterity, not a failure.
	Ailments.afflict(sim, guard, "restrained", HERO, 60)
	_dice(sim, [19, 2])
	t.check(Powers.save(sim, guard, "dex", 10)["face"] == 2, "restrained: the worse of two for Dexterity")
	_dice(sim, [19, 2])
	t.check(Powers.save(sim, guard, "str", 10)["face"] == 19, "and one die for Strength")
	# Poison weighs on checks, a hero's too.
	_fresh(sim)
	Ailments.afflict(sim, hero, "poisoned", GUARD, 60)
	_dice(sim, [18, 3])
	hero.use_inspiration = false
	t.check(Powers.check(sim, hero, "athletics", 15)["face"] == 3, "poisoned: the worse of two on a check")
	_dice(sim, [18, 3])
	t.check(Powers.check(sim, hero, "athletics", 15, 1)["face"] == 18, "advantage of the situation cancels it")
	# A thing is no easier to hit than a foe.
	_put(sim, HERO, C.ROPE_POINT + Vector3(-1.0, 0, 0), C.ROPE_POINT)
	hero.attack_ready_at = 0
	_dice(sim, [15, 2])
	sim.take_events()
	sim.command(HERO, "attack", {"rope": true, "aim": C.ROPE_POINT})
	t.check(_of(sim.take_events(), "attack")[0]["data"]["face"] == 2 and sim.cargo == "intact", "poisoned at the rope: the worse of two as well")
	_done(sim)
	t.groups_done += 1


func _movement() -> void:
	var sim: Match = await _party(["rogue", "fighter"])
	var hero := _put(sim, HERO, FREE)
	_put(sim, FRIEND, Vector3(-9, 0, -7))
	_put(sim, GUARD, Vector3(6, 0, 6))
	var walked := func(move: Vector2, ticks: int) -> float:
		_put(sim, HERO, FREE)
		var from := hero.position
		_drive(sim, HERO, move, ticks)
		return hero.flat_distance(from)
	var free: float = walked.call(Vector2(-1, 0), 15)
	for kind: String in ["paralyzed", "petrified", "restrained", "unconscious"]:
		_fresh(sim)
		Ailments.afflict(sim, hero, kind, GUARD, 600)
		t.check(walked.call(Vector2(-1, 0), 15) == 0.0, kind + ": speed 0")
	_fresh(sim)
	Ailments.afflict(sim, hero, "restrained", GUARD, 600)
	t.check(sim.command(HERO, "dodge", {"dir": Vector2(1, 0)}) != "", "nor is there a roll away")
	hero.prone = true
	t.check(sim.command(HERO, "stand", {}) != "" and hero.stands_at == 0, "speed 0: one cannot get up")
	Ailments.cure(sim, hero, "restrained")
	t.check(sim.command(HERO, "stand", {}) == "" and hero.stands_at > 0, "free again, one can")
	_fresh(sim)
	hero.dodge_ready_at = 0
	_put(sim, HERO, FREE)
	sim.command(HERO, "dodge", {"dir": Vector2(-1, 0)})
	_steps(sim, 3)
	var there := hero.position
	Ailments.afflict(sim, hero, "paralyzed", GUARD, 600)
	_steps(sim, 5)
	t.check(hero.position.is_equal_approx(there), "a roll stops halfway")
	for level in range(1, 6):
		_fresh(sim)
		hero.exhaustion = level
		var now: float = walked.call(Vector2(-1, 0), 15)
		t.check(absf(now - free * (6 - level) / 6.0) < 0.01, "exhaustion %d: %.2f of %.2f m" % [level, now, free])
	# Fear: away and around, never nearer; not even by a roll or a misty step.
	_fresh(sim)
	var guard: Actor = sim.actors[GUARD]
	Ailments.afflict(sim, hero, "frightened", GUARD, 900)
	_steps(sim, 1)
	var start := FREE.distance_to(guard.position)
	walked.call(Vector2(1, 0), 20)
	t.check(hero.flat_distance(guard.position) >= start - 0.02, "nobody walks up to what they fear")
	walked.call(Vector2(0.7, -0.7), 20)
	t.check(hero.flat_distance(guard.position) >= start - 0.02 and hero.flat_distance(FREE) > 1.0, "one may go round it: %s, %.2f of %.2f m" % [hero.position, hero.flat_distance(guard.position), start])
	walked.call(Vector2(-1, 0), 15)
	t.check(hero.flat_distance(guard.position) > start + 1.0, "and away")
	hero.dodge_ready_at = 0
	_put(sim, HERO, FREE)
	sim.command(HERO, "dodge", {"dir": Vector2(1, 0)})
	_steps(sim, C.DODGE_TICKS + 1)
	t.check(hero.flat_distance(guard.position) >= start - 0.02, "a roll goes no nearer either")
	_done(sim)
	t.groups_done += 1


func _minds() -> void:
	var sim: Match = await _party(["wizard", "fighter", "priest"])
	var wizard := _put(sim, 1, FREE)
	var fighter := _put(sim, 2, FREE + Vector3(-1, 0, 1))
	var priest := _put(sim, 3, FREE + Vector3(-2, 0, 0))
	var guard := _put(sim, GUARD, FREE + Vector3(5, 0, 0), FREE)
	wizard.face_towards(guard.position)
	# Charmed: no blow and no spell at the charmer; everything else stays.
	_fresh(sim)
	Ailments.afflict(sim, wizard, "charmed", GUARD, 600)
	for actor: Actor in [wizard, fighter, priest]:
		_ready_again(actor)
	t.check(sim.command(1, "attack", {"target": GUARD, "aim": guard.eye()}) == Powers.CHARMED, "a charmed wizard throws no fire at the charmer")
	t.check(_skill(sim, 1, 4, GUARD, guard.eye()) == Powers.CHARMED and wizard.slots == Stocks.SLOTS, "nor missiles, and no slot is lost")
	t.check(sim.command(2, "attack", {"target": GUARD, "aim": guard.eye()}) == "", "the others may")
	var brain: RefCounted = preload("res://sim/brain.gd").new()
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id != 0, "the guard has somebody to fight")
	for id in 3:
		Ailments.afflict(sim, guard, "charmed", id + 1, 600)
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == 0, "charmed by all three it fights nobody")
	# Fear: the source in sight matters, behind a wall it does not.
	_fresh(sim)
	Ailments.afflict(sim, guard, "frightened", 1, 600)
	t.check(Ailments.scared(sim, guard), "the wizard in sight frightens")
	Ailments.afflict(sim, guard, "blinded", 0, 600)
	t.check(not Ailments.scared(sim, guard), "the blind do not see what they fear")
	Ailments.cure(sim, guard, "blinded")
	wizard.hp = 0
	_steps(sim, 1)
	t.check(not guard.has("frightened"), "nobody fears the fallen")
	# Sight: spells that need it, reactions, opportunity.
	_fresh(sim)
	Ailments.afflict(sim, guard, "invisible", 0, 600)
	_ready_again(wizard)
	_ready_again(priest)
	t.check(_skill(sim, 1, 4, GUARD, guard.eye()) == Powers.UNSEEN and sim.command(3, "attack", {"target": GUARD}) == Powers.UNSEEN, "what is not seen cannot be a target")
	t.check(sim.command(1, "attack", {"target": GUARD, "aim": guard.eye()}) == "", "a plain attack may still try")
	_fresh(sim)
	Ailments.afflict(sim, wizard, "blinded", 0, 600)
	_ready_again(wizard)
	t.check(_skill(sim, 1, 2, 0, FREE + Vector3(-2, 0, -2)) != "" and wizard.slots == Stocks.SLOTS, "no misty step into the unseen")
	# Losing one's wits breaks concentration, a rage and a hold, and stops a blow.
	_fresh(sim)
	_ready_again(priest)
	t.check(_skill(sim, 3, 2) == "" and not priest.conc.is_empty(), "the priest blesses")
	Ailments.afflict(sim, priest, "stunned", GUARD, 30)
	t.check(priest.conc.is_empty() and sim.command(3, "attack", {"target": GUARD}).contains("ошеломлён"), "stunned: no concentration, and the reason is named")
	guard.position = fighter.position + Vector3(1.2, 0, 0)
	sim.guard_attacks = true
	guard.attack_ready_at = 0
	sim.Threats.start_swing(sim, guard, fighter)
	Ailments.afflict(sim, guard, "incapacitated", 2, 90)
	t.check(guard.windup_until == 0 and _of(_steps(sim, 60), "attack").is_empty(), "a raised hammer never falls")
	Ailments.afflict(sim, guard, "petrified", 0, 600)
	t.check(Powers.soak(sim, guard, 27, "fire") == 13, "stone takes half of any damage")
	t.check(Ailments.afflict(sim, guard, "poisoned", 2, 60) != "" and not guard.has("poisoned"), "and no poison")
	_fresh(sim)
	for i in 5:
		Ailments.afflict(sim, fighter, "exhaustion", 0, 0)
	t.check(fighter.in_fight() and _swing(sim, 2, GUARD, [15, 15])["bonus"] == 7 - 10, "five levels: −10 to the roll")
	Ailments.afflict(sim, fighter, "exhaustion", 0, 0)
	t.check(fighter.dead, "the sixth kills")
	_done(sim)
	t.groups_done += 1


## Two sources of one condition: the end of either leaves the other in force.
func _sources() -> void:
	var sim: Match = await _party(["rogue", "fighter"])
	_put(sim, 1, FREE)
	_put(sim, 2, FREE + Vector3(-1, 0, 0))
	var guard := _put(sim, GUARD, FREE + Vector3(5, 0, 0))
	for kind: String in ["blinded", "frightened", "paralyzed", "poisoned", "charmed"]:
		_fresh(sim)
		Ailments.afflict(sim, guard, kind, 1, 30)
		Ailments.afflict(sim, guard, kind, 2, 60)
		var start := sim.tick
		var ends: Array = []
		for i in 62:
			for event: Dictionary in _of(_steps(sim, 1), "condition_end"):
				ends.append([sim.tick - start, event["data"]["still"]])
			if i == 28:
				t.check(guard.has(kind) and guard.ailments.size() == 2, kind + ": both at 29 ticks")
			elif i == 29:
				t.check(guard.has(kind) and guard.ailments.size() == 1, kind + ": the first is over at 30, the second goes on")
		t.check(ends == [[30, true], [60, false]] and not guard.has(kind), "%s: over at 30 and 60: %s" % [kind, ends])
	_fresh(sim)
	Ailments.afflict(sim, guard, "blinded", 1, 60)
	Ailments.afflict(sim, guard, "blinded", 1, 20)
	t.check(guard.ailments.size() == 1 and guard.ailments[0]["until"] == sim.tick + 60, "the same source renews, never shortens or piles up")
	Ailments.afflict(sim, guard, "blinded", 0, 0)
	_steps(sim, 200)
	t.check(guard.has("blinded"), "what the master laid stays until lifted")
	sim.actors[1].position = Vector3(5, 0, 0)
	Ailments.afflict(sim, guard, "poisoned", 1, 600, {"save": "con", "dc": 30})
	Ailments.afflict(sim, guard, "poisoned", 2, 600, {"save": "con", "dc": 1})
	_steps(sim, C.ESCAPE_TICKS + 1)
	t.check(guard.has("poisoned") and guard.ailments.filter(func(entry: Dictionary) -> bool: return entry["kind"] == "poisoned").size() == 1, "each poison has its own saving throw")
	# Invisible until the first blow.
	_fresh(sim)
	Ailments.afflict(sim, sim.actors[2], "invisible", 1, 600, {"breaks": "attack"})
	_put(sim, 2, FREE, guard.position)
	t.check(_swing(sim, 2, GUARD)["adv"] and not sim.actors[2].has("invisible"), "a blow from nowhere, and seen again")
	_done(sim)
	t.groups_done += 1


## 105 pairs and 455 triples: the rules add up, and lifting one leaves the rest untouched.
func _together() -> void:
	var sim: Match = await _party(["fighter"])
	_put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(3, 0, 0))
	var kinds: Array = Conditions.ALL.keys()
	var rules := ["no_act", "still", "limp", "open", "clumsy", "weak", "felled"]
	var lay := func(kind: String) -> void:
		match kind:
			"prone":
				guard.prone = true
			"grappled":
				guard.grappled_by = HERO
			"exhaustion":
				guard.exhaustion = 1
			_:
				guard.ailments.append({"kind": kind, "source": HERO, "until": 0}) # the order must not matter
	var lift := func(kind: String) -> void:
		match kind:
			"prone":
				guard.prone = false
			"grappled":
				guard.grappled_by = 0
			_:
				Ailments.cure(sim, guard, kind)
	var wrong: Array = []
	var tried := [0, 0]
	for a in kinds.size():
		for b in range(a + 1, kinds.size()):
			for c in range(b, kinds.size()):
				var set_of: Array = [kinds[a], kinds[b]] if c == b else [kinds[a], kinds[b], kinds[c]]
				tried[set_of.size() - 2] += 1
				guard.ailments.clear()
				guard.prone = false
				guard.grappled_by = 0
				guard.exhaustion = 0
				for kind: String in set_of:
					lay.call(kind)
				for step in set_of.size():
					var left := set_of.slice(step)
					if step > 0:
						lift.call(set_of[step - 1])
					for rule: String in rules:
						var due := left.any(func(kind: String) -> bool:
							return Conditions.brings(kind, rule) and not (kind == "poisoned" and "petrified" in left))
						if guard.under(rule) != due:
							wrong.append([left, rule])
					for kind: String in kinds:
						if guard.has(kind) != (kind in left and not (kind == "poisoned" and "petrified" in left)):
							wrong.append([left, kind])
	t.check(tried == [105, 455], "every pair and triple: %s" % [tried])
	t.check(wrong.is_empty(), "the rules of each add up and end apart: %s" % [wrong.slice(0, 5)])
	_done(sim)
	t.groups_done += 1


func _buffer() -> void:
	var sim: Match = await _party(["priest", "fighter"])
	var priest := _put(sim, 1, FREE)
	var guard: Actor = sim.actors[GUARD]
	_put(sim, GUARD, Vector3(8, 0, -8))
	priest.temp_hp = 10
	sim.hurt(priest, 4, false)
	t.check(priest.temp_hp == 6 and priest.hp == priest.max_hp, "temporary hit points go first")
	sim.hurt(priest, 9, false)
	t.check(priest.temp_hp == 0 and priest.hp == priest.max_hp - 3, "and only the rest hurts")
	_ready_again(priest)
	priest.temp_hp = 40
	_skill(sim, 1, 2)
	_dice(sim, [1])
	sim.take_events()
	sim.hurt(priest, 30, false)
	var shaken := _of(sim.take_events(), "concentration")
	t.check(shaken.size() == 1 and shaken[0]["data"]["dc"] == 15 and priest.conc.is_empty(), "a blow the buffer takes still shakes concentration: DC 15")
	priest.temp_hp = 0
	priest.hp = 5
	sim.hurt(priest, 5, false)
	priest.temp_hp = 12
	t.check(priest.dying and not priest.can_act(), "temporary hit points wake nobody")
	Powers.heal(sim, priest, 3)
	t.check(priest.hp == 3 and priest.temp_hp == 12 and not priest.dying, "healing does, and does not add to them")
	priest.temp_hp = 5
	priest.hp = 6
	sim.hurt(priest, 5 + 6 + priest.max_hp - 1, false)
	t.check(priest.dying and not priest.dead, "what the buffer took does not count towards instant death")
	guard.temp_hp = 8
	sim.hurt(guard, 10, false)
	t.check(guard.hp == guard.max_hp - 2, "a monster's too")
	_done(sim)
	t.groups_done += 1


func _by_the_master() -> void:
	var sim: Match = await _party(["fighter", "wizard"])
	_put(sim, 1, FREE)
	_put(sim, GUARD, FREE + Vector3(4, 0, 0))
	for kind: String in Conditions.ALL:
		_fresh(sim)
		var source := GUARD if Conditions.ALL[kind].has("needs_source") else 0
		var reason := sim.game_master("afflict", {"id": 1, "kind": kind, "source": source, "seconds": 6})
		if kind == "grappled":
			t.check(reason != "", "a hold needs hands, not a wish")
			continue
		t.check(reason == "" and sim.actors[1].has(kind), "the master lays %s: %s" % [kind, reason])
		t.check(sim.snapshot(false)["actors"].filter(func(a: Dictionary) -> bool: return a["id"] == 1)[0].has("ailments"), "players see it")
		t.check(kind in Conditions.present(sim.actors[1].state()), "%s is shown" % kind)
		t.check(sim.game_master("cure", {"id": 1, "kind": kind}) == "" and not sim.actors[1].has(kind), "and lifts it")
		t.check(sim.game_master("cure", {"id": 1, "kind": kind}) != "", "once")
	t.check(sim.game_master("afflict", {"id": 1, "kind": "frightened", "seconds": 6}) != "", "fear needs somebody to be afraid of")
	t.check(sim.game_master("afflict", {"id": 1, "kind": "sleepy"}) != "" and sim.game_master("afflict", {"id": 77, "kind": "blinded"}) != "", "nonsense is refused")
	# The guard who likes the hero listens better, but only to words.
	_fresh(sim)
	Ailments.afflict(sim, sim.actors[GUARD], "charmed", 1, 600)
	for entry: Array in [["persuasion", 18], ["athletics", 3]]:
		sim.proposals.clear()
		sim.command(1, "propose", {"about": "guard", "text": "уговариваю"})
		_dice(sim, [3, 18])
		sim.game_master("check", {"pid": sim.proposals.items.keys()[0], "skill": entry[0], "dc": 12, "win": "none", "lose": "none"})
		t.check(sim.proposals.items.values()[0].get("face", 0) == entry[1], "charmed: %s keeps %d: %s" % [entry[0], entry[1], sim.proposals.items.values()[0]])
	# A player's idea with a condition as its outcome.
	for entry: Array in [["blind_foe", "blinded"], ["scare_foe", "frightened"], ["bind_foe", "restrained"], ["charm_foe", "charmed"]]:
		_fresh(sim)
		sim.proposals.clear()
		t.check(sim.command(1, "propose", {"about": "guard", "text": "бросаю песок"}) == "", "a proposal")
		var pid: int = sim.proposals.items.keys()[0]
		t.check(sim.game_master("allow", {"pid": pid, "win": entry[0]}) == "", "is allowed")
		_steps(sim, 1)
		t.check(sim.actors[GUARD].has(entry[1]), "%s: %s" % entry)
	_done(sim)
	t.groups_done += 1


## A hold on the master's word: somebody beside has to do it, and then it is a hold like any
## other. It works on a hero as well as on a foe.
func _master_hold() -> void:
	var sim: Match = await _party(["fighter", "wizard"])
	for pair: Array in [[HERO, GUARD], [GUARD, HERO], [FRIEND, HERO]]:
		var held := _put(sim, pair[0], FREE)
		var holder := _put(sim, pair[1], FREE + Vector3(1.2, 0, 0), FREE)
		var other := _put(sim, HERO + FRIEND + GUARD - pair[0] - pair[1], FREE + Vector3(0, 0, 1.2))
		var who := "%s holds %s: " % [holder.kind, held.kind]
		var lay := func(source: int) -> String: return sim.game_master("afflict", {"id": held.id, "kind": "grappled", "source": source, "seconds": 6})
		_fresh(sim)
		t.check(lay.call(0) != "" and lay.call(held.id) != "" and lay.call(77) != "" and not held.has("grappled"), who + "not by nobody, nor by itself")
		holder.position.x += 3.0
		t.check(lay.call(holder.id) != "" and not held.has("grappled"), who + "not from afar")
		holder.position.x -= 3.0
		holder.prone = true
		t.check(lay.call(holder.id) != "" and holder.grappling == 0, who + "not lying down")
		holder.prone = false
		t.check(lay.call(holder.id) == "" and held.has("grappled") and holder.grappling == held.id, who + "side by side")
		t.check(lay.call(other.id) == "Его уже держат" and sim.game_master("afflict", {"id": other.id, "kind": "grappled", "source": holder.id}) != "" and not other.has("grappled"), who + "one holds one")
		held.escape_at = sim.tick + 400
		_steps(sim, C.ESCAPE_TICKS + 30)
		t.check(held.has("grappled"), who + "a hold does not run out by the clock")
		var at := held.position
		held.dodge_ready_at = 0
		held.stands_at = 0
		t.check(sim._dodge(held, Vector2(-1, 0)) != "", who + "no leap out of it")
		held.wish = Vector3(-1, 0, 0)
		held.input_until = sim.tick + 100
		_steps(sim, 5)
		t.check(held.position.distance_to(at) < 0.05, who + "nor a step")
		held.wish = Vector3.ZERO
		held.escape_at = sim.tick + 1
		_dice(sim, [1, 1, 1])
		var tries := _of(_steps(sim, 2), "escape")
		t.check(tries.size() == 1 and not tries[0]["data"]["success"] and held.has("grappled"), who + "a bad try")
		held.escape_at = sim.tick + 1
		_dice(sim, [19, 19, 19])
		tries = _of(_steps(sim, 2), "escape")
		t.check(tries.size() == 1 and tries[0]["data"]["success"] and not held.has("grappled") and holder.grappling == 0, who + "a good one")
		t.check(lay.call(holder.id) == "" and sim.game_master("cure", {"id": held.id, "kind": "grappled"}) == "" and not held.has("grappled") and holder.grappling == 0, who + "the master parts them")
		lay.call(holder.id)
		sim.interrupt(holder)
		t.check(not held.has("grappled"), who + "a stunned hand opens")
	# Whoever fell from wounds is raised by healing, not by a word.
	_fresh(sim)
	sim.actors[HERO].hp = 0
	t.check(sim.game_master("cure", {"id": HERO, "kind": "unconscious"}).begins_with("Цель без сил") and sim.actors[HERO].hp == 0, "0 hit points are no condition to lift")
	_done(sim)
	t.groups_done += 1


func _saved() -> void:
	var sim: Match = await _party(["fighter", "wizard"])
	var hero: Actor = sim.actors[1]
	Ailments.afflict(sim, hero, "blinded", 0, 0)
	Ailments.afflict(sim, hero, "frightened", GUARD, 300)
	Ailments.afflict(sim, hero, "poisoned", GUARD, 600, {"save": "con", "dc": 12})
	Ailments.afflict(sim, hero, "exhaustion", 0, 0)
	hero.temp_hp = 7
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["fighter", "wizard"])
	other.load_state(data)
	var twin: Actor = other.actors[1]
	t.check(twin.ailments == hero.ailments and twin.exhaustion == 1 and twin.temp_hp == 7, "sources, deadlines and levels are saved")
	other.paused = false
	_steps(other, 301)
	t.check(twin.has("blinded") and not twin.has("frightened"), "and run out on time after loading")
	var state := twin.state()
	t.check(Conditions.words(state, other.tick, C.TPS).size() >= 2, "words for the screen: %s" % [Conditions.words(state, other.tick, C.TPS)])
	_done(sim)
	_done(other)
	t.groups_done += 1
