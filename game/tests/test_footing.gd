extends "res://tests/test_heroes.gd"
## The new way of fighting: nobody is held on the ground, or with every attack spoiled, by blows that always land. Who has
## got up stands firm for six seconds against every blow that throws down, and a sword spoils the attack of one body once
## in six seconds. A boss is thrown down only by whoever has run up to it. The old way is as it was.

const Combat := preload("res://core/combat.gd")
const Footing := preload("res://core/footing.gd")
const HandRules := preload("res://core/hand.gd")
const Save := preload("res://sim/save.gd")
const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	await _held()
	await _each()
	await _sap()
	_answers()
	await _run_up()
	await _boss()
	await _tumble()


func _fight(classes: Array, combat := Combat.NEW) -> Match:
	var sim: Match = await _party(classes)
	sim.combat = combat
	sim.tick = 1000
	for id: int in sim.actors:
		if id > GUARD:
			sim.actors[id].position = Vector3(-10, 0, -8)
	var guard := _put(sim, GUARD, FREE)
	guard.max_hp = 99999
	guard.hp = 99999
	guard.reaction_ready_at = 99999999
	return sim


func _hit(sim: Match, id: int) -> String:
	var guard: Actor = sim.actors[GUARD]
	return sim.command(id, "attack", {"target": GUARD, "aim": guard.position + Vector3(0, 0.3 if guard.prone else 1.0, 0), "moment": sim.tick})


## Two fighters and a rogue who trips beat the guard for five rounds, and it strikes back.
func _held() -> void:
	var sim := await _fight(["fighter", "fighter", "rogue"])
	var guard: Actor = sim.actors[GUARD]
	var rogue: Actor = sim.actors[3]
	rogue.weapon = "sword"
	rogue.trick = "trip"
	var falls: Array = []
	var saps: Array = []
	var rises: Array = []
	var struck := 0
	for i in 5 * C.ROUND:
		var lay := guard.prone
		var sapped := guard.sap_at
		sim.dice._queue.clear()
		sim.dice.script_faces([1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]) # it never saves itself
		for id: int in [1, 2, 3]:
			var hero := _put(sim, id, guard.position + Vector3(1.2, 0, 0).rotated(Vector3.UP, id * TAU / 3.0), guard.position)
			hero.hp = hero.max_hp
			hero.react = "off"
			hero.asks = false
			_hit(sim, id)
		if guard.prone and guard.stands_at == 0:
			sim.stand_up(guard)
		if not guard.prone and guard.windup_until <= sim.tick and sim.Tempo.main_ready(sim, guard):
			sim.Threats.start_swing(sim, guard, sim.actors[1])
		sim.step() # a blow asked for a little early is made in here
		if guard.prone and not lay:
			falls.append(sim.tick)
		elif lay and not guard.prone:
			rises.append(sim.tick)
		if guard.sap_at > sapped:
			saps.append(guard.sap_at)
		struck += _of(sim.take_events(), "attack").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == GUARD and event["data"]["dis"]).size()
	t.check(falls.size() >= 3 and rises.size() >= 3 and saps.size() in [5, 6] and struck >= 4, "it falls, rises, and its attacks are spoiled: %s, %s, %s, %d" % [falls, rises, saps, struck])
	for i in range(1, falls.size()):
		t.check(falls[i] - rises[i - 1] >= C.STEADY_TICKS and rises[i - 1] - falls[i - 1] <= C.STAND_UP_TICKS + 2, "fall %d: up in time, and a round on its feet" % i)
	for i in range(1, saps.size()):
		t.check(saps[i] - saps[i - 1] >= HandRules.SAP_AGAIN, "spoiled again after six seconds: %s" % [saps])
	_done(sim)
	t.groups_done += 1


## Every blow that throws down, against one who stands, stands firm, lies, and is getting up: [class, how, the die].
func _each() -> void:
	for kind: String in ["rogue", "monk", "druid", "warlock"]:
		for combat: String in [Combat.OLD, Combat.NEW]:
			var sim := await _fight([kind], combat)
			var guard: Actor = sim.actors[GUARD]
			var hero: Actor = sim.actors[1]
			for state: String in ["stands", "firm", "firm no more", "lies"]:
				var name := "%s, %s, %s" % [kind, combat, state]
				_ready_again(hero)
				sim.tick += C.ROUND * 2
				sim.take_events()
				guard.prone = state == "lies"
				guard.stands_at = sim.tick + 5 if state == "lies" else 0
				guard.steady_until = sim.tick + 1 if state == "firm" else sim.tick
				_put(sim, 1, FREE - Vector3(1.0, 0, 0), FREE)
				_put(sim, GUARD, FREE)
				var firm := Footing.holds(guard.prone, guard.steady_until, sim.tick) != ""
				sim.dice._queue.clear()
				sim.dice.script_faces([15, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
				if combat == Combat.OLD and state == "lies":
					sim.dice._queue.clear()
					sim.dice.script_faces([15, 15, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]) # advantage takes two
				var held := combat == Combat.NEW and firm
				match kind:
					"rogue":
						hero.trick = "trip"
						sim.Blows.strike(sim, hero, guard, "Короткий меч", 1, 6, 4, false, {"sneak": true, "adv": true, "type": "piercing"})
						var told: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
						t.check(not told["hit"] or told["sneak"].size() == (3 if held else 2), "%s: the die of the trick: %s" % [name, told.get("sneak")])
						if not told["hit"]:
							continue
					"monk":
						hero.style = "topple"
						sim.dice._queue.clear()
						sim.dice.script_faces([1])
						sim.Monk._impose(sim, hero, guard)
						t.check(_of(sim.take_events(), "open_hand").is_empty() == (held or state == "lies"), "%s: a save only when it matters" % name)
					"druid":
						hero.form = "wolf"
						hero.trip_at = 0
						hero.hand_at = guard.position + Vector3(0, 0.3 if guard.prone else 1.0, 0)
						sim.Druid.maul(sim, hero, guard, false, "")
						if state != "lies":
							t.check((hero.trip_at > sim.tick) == not held or not _of(sim.take_events(), "attack")[0]["data"]["hit"], "%s: the bite of the round is kept" % name)
					"warlock":
						hero.weapon = "blade"
						hero.dooming = true
						hero.doom_at = 0
						hero.slots.assign([0, 0, 2])
						sim.Blows.strike(sim, hero, guard, "Клинок", 1, 8, 4, false, {"type": "slashing", "blade": true})
						var told: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
						t.check(told.has("doom") == told["hit"], "%s: the smite wounds all the same" % name)
				t.check(guard.prone == (not held or state == "lies"), "%s: down %s" % [name, guard.prone])
				if state == "lies" and kind in ["rogue", "warlock"]:
					t.check((guard.stands_at == 0) == (combat == Combat.OLD), "%s: the rise begun is not put back" % name)
			_done(sim)
	t.groups_done += 1


## The sword of a fighter and a paladin: one attack spoiled in six seconds, whoever strikes. Mockery has no such limit.
func _sap() -> void:
	for combat: String in [Combat.OLD, Combat.NEW]:
		var sim := await _fight(["fighter", "paladin"], combat)
		var guard: Actor = sim.actors[GUARD]
		var strike := func(id: int) -> bool:
			_ready_again(sim.actors[id])
			_put(sim, id, FREE + Vector3(-1.2 if id == 1 else 1.2, 0, 0), FREE)
			sim.dice._queue.clear()
			sim.dice.script_faces([15, 4, 4, 4, 4])
			guard.sapped_until = 0
			t.check(_hit(sim, id) == "", "a blow")
			return guard.sapped_until == sim.tick + C.SAP_TICKS
		var from := sim.tick
		t.check(strike.call(1), "%s: the first blow spoils an attack" % combat)
		for wait: int in [0, 1, HandRules.SAP_AGAIN - 1]:
			sim.tick = from + wait
			var said := HandRules.unsapped(guard.sap_at, sim.tick)
			t.check(strike.call(2) == (combat == Combat.OLD) and (said == "") == (combat == Combat.OLD), "%s: another sword after %d ticks: %s" % [combat, wait, said])
		t.check(guard.state().has("sap_at") == (combat == Combat.NEW), "%s: the screen knows" % combat)
		if combat == Combat.NEW:
			var kept := Save._take(guard, Save.ACTOR_FIELDS)
			guard.sap_at = 0
			Save._give(guard, Save.ACTOR_FIELDS, kept)
			t.check(guard.sap_at == from + HandRules.SAP_AGAIN, "saved and given back")
			sim.tick = from + HandRules.SAP_AGAIN - 4 * C.TPS
			t.check(HandRules.unsapped(guard.sap_at, sim.tick) == "Помеха ему от меча: снова через 4 с", "the words: %s" % HandRules.unsapped(guard.sap_at, sim.tick))
			# Whoever leaves is struck by the same sword.
			guard.sapped_until = 0
			sim.Reactions._chase(sim, sim.actors[1], guard)
			t.check(guard.sapped_until == 0, "a blow at whoever leaves counts too")
		sim.tick = from + HandRules.SAP_AGAIN
		t.check(strike.call(2), "%s: after a round" % combat)
		_done(sim)
	t.groups_done += 1


# --- a boss --------------------------------------------------------------------

const KEEPER := 100 # the boss stands in the place of the guard
const RUN := [Vector3(-6, 0, 6), Vector3(-2.9, 0, 6), 1000] # 3.1 metres to the east


func _keeper(classes: Array, combat := Combat.NEW) -> Match:
	var sim := await _fight(classes, combat)
	sim._spawn_monster(KEEPER, "keeper", FREE, FREE - Vector3(1, 0, 0))
	sim.brains.clear()
	var boss := _put(sim, KEEPER, FREE)
	boss.max_hp = 99999
	boss.hp = 99999
	sim.take_events()
	return sim


## Every answer there is, by the numbers: [kind, way, prone, steady, the run, tick] -> what is said.
func _answers() -> void:
	var lies := "Враг уже лежит"
	var firm := "Враг крепко стоит: сбить можно через 6 с"
	var needs := "Босса валит только разбег: 3 м бегом прямо на него"
	for case: Array in [
			["guard", Combat.NEW, false, 0, [], ""], ["guard", Combat.NEW, true, 0, [], lies], ["guard", Combat.NEW, false, 1180, [], firm],
			["keeper", Combat.OLD, false, 0, [], ""], ["keeper", Combat.OLD, true, 0, [], lies], ["keeper", Combat.OLD, false, 1180, [], firm],
			["keeper", Combat.NEW, false, 0, [], needs], ["keeper", Combat.NEW, true, 0, RUN, lies], ["keeper", Combat.NEW, false, 1180, RUN, firm],
			["keeper", Combat.NEW, false, 0, RUN, ""], ["keeper", Combat.NEW, false, 0, [RUN[0], RUN[1], 985], ""], ["keeper", Combat.NEW, false, 0, [RUN[0], RUN[1], 984], needs],
			["keeper", Combat.NEW, false, 0, [RUN[0], Vector3(-3.1, 0, 6), 1000], needs], # 2.9 m
			["keeper", Combat.NEW, false, 0, [Vector3(-6, 0, 9.3), Vector3(-2.9, 0, 9.3), 1000], ""], ["keeper", Combat.NEW, false, 0, [Vector3(-6, 0, 9.6), Vector3(-2.9, 0, 9.6), 1000], needs], # 29 and 31 degrees
			["keeper", Combat.NEW, false, 0, [RUN[1], RUN[0], 1000], needs]]: # away from it
		var root := Footing.rooted(case[1], case[0], FREE, case[4], 1000)
		t.check(Footing.holds(case[2], case[3], 1000, root) == case[5], "%s: %s" % [case, Footing.holds(case[2], case[3], 1000, root)])
		t.check(Footing.falls(case[1], case[2], case[3], 1000, root) == (case[1] == Combat.OLD or case[5] == ""), "%s: a blow" % [case])
	t.groups_done += 1


## A real run in the yard: what counts as one.
func _run_up() -> void:
	var sim := await _keeper(["fighter"])
	var hero: Actor = sim.actors[1]
	var boss: Actor = sim.actors[KEEPER]
	var east := Vector2(1, 0)
	var from := FREE - Vector3(6, 0, 0)
	var good := func() -> bool: return not Footing.rooted(sim.combat, "keeper", boss.position, hero.run_up, sim.tick)
	var begin := func(at := from) -> void:
		_put(sim, 1, at, FREE)
		hero.run_up = []
		hero.fresh_at = 0
		hero.winded = false
		hero.dash_until = 0
		hero.dodge_ready_at = 0
		hero.prone = false
		_ready_again(hero)
	begin.call()
	_drive(sim, 1, east, 17, true)
	t.check(not good.call(), "2.8 metres are not enough: %s" % [hero.run_up])
	_drive(sim, 1, east, 2, true)
	t.check(good.call() and hero.state().has("run_up"), "3.2 metres are, and the screen knows: %s" % [hero.run_up])
	_drive(sim, 1, Vector2.ZERO, 15)
	t.check(good.call(), "half a second after the last step")
	_drive(sim, 1, Vector2.ZERO, 1)
	t.check(not good.call() and not hero.state().has("run_up"), "and not later")
	begin.call()
	_drive(sim, 1, east, 25)
	t.check(not good.call(), "a walk is no run")
	begin.call(FREE - Vector3(2.5, 0, 0))
	_drive(sim, 1, east, 40, true)
	t.check(not good.call() and hero.moving, "nor is pressing against it: %s" % [hero.run_up])
	begin.call()
	_drive(sim, 1, east, 25, true)
	_drive(sim, 1, east, 20, true)
	t.check(not good.call(), "whoever has come and goes on pressing has half a second too: %s, %d" % [hero.run_up, sim.tick])
	begin.call(from - Vector3(0, 0, 3))
	_drive(sim, 1, Vector2(0, 1), 18, true)
	_drive(sim, 1, east, 9, true)
	t.check(not good.call(), "round a corner it begins anew: %s" % [hero.run_up])
	_drive(sim, 1, east, 10, true)
	t.check(good.call(), "and is a run-up when it is long enough: %s" % [hero.run_up])
	begin.call()
	sim.command(1, "dodge", {"dir": east, "moment": sim.tick})
	_drive(sim, 1, east, C.DODGE_TICKS + 8, true)
	t.check(hero.flat_distance(from) > 3.2 and not good.call(), "a roll is no run: %s" % [hero.run_up])
	begin.call()
	sim.command(1, "dodge", {"dir": east, "moment": sim.tick})
	_drive(sim, 1, east, 5)
	hero.position = from
	hero.dodge_until = 0
	hero.dash_until = sim.tick + 60
	_drive(sim, 1, east, 11)
	t.check(good.call(), "a dash is one, without the run key: %s" % [hero.run_up])
	begin.call()
	_drive(sim, 1, east, 5, true)
	hero.position = FREE - Vector3(2.6, 0, 0)
	_drive(sim, 1, Vector2(0.99, 0.05), 1, true)
	t.check(not good.call(), "a leap through the air adds nothing: %s" % [hero.run_up])
	begin.call()
	_drive(sim, 1, east, 20, true)
	hero.fall_out()
	_drive(sim, 1, Vector2.ZERO, 1)
	t.check(not good.call(), "whoever has fallen begins anew")
	begin.call()
	sim.combat = Combat.OLD
	_drive(sim, 1, east, 25, true)
	t.check(hero.run_up.is_empty() and good.call(), "in the old way nobody asks")
	_done(sim)
	t.groups_done += 1


## Everything that throws down, against the boss: without a run-up it stands, with one it falls, and then stands firm.
func _boss() -> void:
	for kind: String in ["fighter", "barbarian", "rogue", "monk", "warlock"]:
		var sim := await _keeper([kind])
		var boss: Actor = sim.actors[KEEPER]
		var hero: Actor = sim.actors[1]
		boss.will_used = HandRules.BOSS_WILL # else it would turn the saves, see tests/test_will.gd
		for state: String in ["at rest", "run", "firm", "firm no more"]:
			var name := "%s, %s" % [kind, state]
			_ready_again(hero)
			hero.blows = 0
			hero.shoved = false
			hero.fresh_at = 0
			hero.sneak_ready_at = 0
			hero.doom_at = 0
			hero.run_up = []
			_put(sim, KEEPER, FREE, FREE - Vector3(1, 0, 0))
			_put(sim, 1, FREE - Vector3(5.5 if state != "at rest" else 2, 0, 0), FREE)
			if state == "firm no more":
				sim.tick = boss.steady_until
			_drive(sim, 1, Vector2(1, 0) if state != "at rest" else Vector2.ZERO, 22, true)
			sim.take_events()
			var falls := state in ["run", "firm no more"]
			sim.dice._queue.clear()
			sim.dice.script_faces(([15, 15] if kind in ["rogue", "warlock"] else []) + [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
			match kind:
				"fighter", "barbarian":
					var paid := hero.attack_ready_at
					var said := _skill(sim, 1, 1, KEEPER, Vector3.ZERO, true)
					t.check((said == "") == falls and (hero.attack_ready_at != paid) == falls, "%s: the shove: %s" % [name, said])
					t.check(said == "" or said.begins_with("Босса валит только разбег" if state == "at rest" else "Враг крепко стоит"), "%s: the words: %s" % [name, said])
				"rogue":
					hero.trick = "trip"
					sim.Blows.strike(sim, hero, boss, "Короткий меч", 1, 6, 4, false, {"sneak": true, "adv": true, "type": "piercing"})
					t.check(_told(sim)["sneak"].size() == (2 if falls else 3), "%s: the die of the trick" % name)
				"monk":
					hero.style = "topple"
					sim.Monk._impose(sim, hero, boss)
					t.check(_of(sim.take_events(), "open_hand").is_empty() != falls, "%s: a save only when it matters" % name)
				"warlock":
					hero.weapon = "blade"
					hero.dooming = true
					hero.slots.assign([0, 0, 2])
					sim.Blows.strike(sim, hero, boss, "Клинок", 1, 8, 4, false, {"type": "slashing", "blade": true})
					t.check(_told(sim).has("doom"), "%s: the smite wounds all the same" % name)
			t.check(boss.prone == falls, "%s: down %s" % [name, boss.prone])
			if kind in ["fighter", "barbarian"] and state == "at rest":
				var stood := boss.position
				t.check(_skill(sim, 1, 1, KEEPER) == "" and boss.position.distance_to(stood) > 1.0, "%s: it is pushed away as ever" % name)
			if boss.prone:
				boss.get_up(sim.tick)
		_done(sim)
	t.groups_done += 1


func _told(sim: Match) -> Dictionary:
	return _of(sim.take_events(), "attack")[0]["data"]


## The tumble of a hill goliath, three times a day: not on one who lies or has just got up, nor on a boss without a run-up.
func _tumble() -> void:
	for combat: String in [Combat.OLD, Combat.NEW]:
		var sim := await _keeper([], combat)
		sim.phase = "lobby"
		sim.add_hero(1, "fighter", "", "", "goliath:hill")
		sim.phase = "running"
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim._spawn_monster(103, "guard", FREE + Vector3(0, 0, 2), FREE)
		sim.brains.clear()
		guard.hp = 9999
		for case: Array in [[guard, "stands", true], [guard, "firm", false], [guard, "lies", false], [sim.actors[KEEPER], "stands", false], [sim.actors[KEEPER], "run", true]]:
			var foe: Actor = case[0]
			var name := "%s, %s %s" % [combat, foe.kind, case[1]]
			var spent: bool = case[2] or combat == Combat.OLD
			hero.kin_used.clear()
			hero.kin_ready = true
			_put(sim, 1, foe.position - Vector3(1.5, 0, 0), foe.position)
			hero.run_up = [hero.position - Vector3(4, 0, 0), hero.position, sim.tick] if case[1] == "run" else []
			foe.prone = case[1] == "lies"
			foe.stands_at = sim.tick + 5 if foe.prone else 0
			foe.steady_until = sim.tick + 30 if case[1] == "firm" else 0
			sim.dice._queue.clear()
			sim.dice.script_faces([15, 15, 4, 4, 4, 4])
			sim.take_events()
			sim.Blows.strike(sim, hero, foe, "Удар мечом", 1, 8, 4, false, {"type": "slashing"})
			t.check(_told(sim).has("giant") == spent and sim.Kindred.left(hero, "tumble") == (2 if spent else 3) and hero.kin_ready, "%s: spent %s" % [name, spent])
			t.check(foe.prone == (spent or case[1] == "lies") and (case[1] != "lies" or (foe.stands_at == 0) == spent), "%s: down %s, rises at %d" % [name, foe.prone, foe.stands_at])
		_done(sim)
	t.groups_done += 1
