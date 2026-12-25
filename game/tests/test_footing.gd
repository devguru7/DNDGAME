extends "res://tests/test_heroes.gd"
## The new way of fighting: nobody is held on the ground, or with every attack spoiled, by blows that always land. Who has
## got up stands firm for six seconds against every blow that throws down, and a sword spoils the attack of one body once
## in six seconds. The old way is as it was.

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


## Two fighters and a rogue who trips beat the guard for half a minute, and it strikes back.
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
	for i in C.TPS * 30:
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
		t.check(falls[i] - rises[i - 1] >= C.STEADY_TICKS and rises[i - 1] - falls[i - 1] <= C.STAND_UP_TICKS + 2, "fall %d: up in time, and six seconds on its feet" % i)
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
			sim.tick = from + 60
			t.check(HandRules.unsapped(guard.sap_at, sim.tick) == "Помеха ему от меча: снова через 4 с", "the words: %s" % HandRules.unsapped(guard.sap_at, sim.tick))
			# Whoever leaves is struck by the same sword.
			guard.sapped_until = 0
			sim.Reactions._chase(sim, sim.actors[1], guard)
			t.check(guard.sapped_until == 0, "a blow at whoever leaves counts too")
		sim.tick = from + HandRules.SAP_AGAIN
		t.check(strike.call(2), "%s: after six seconds" % combat)
		_done(sim)
	t.groups_done += 1
