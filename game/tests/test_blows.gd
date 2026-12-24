extends "res://tests/test_heroes.gd"
## The four steps of a blow stand apart: each does its own part and no other, and works with whatever
## the step before has written, no matter how that was found out.

const Blows := preload("res://sim/blows.gd")

const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	await _circumstances()
	await _deciding()
	await _damaging()
	await _after()


## A rogue beside the guard and a wizard out of the way. The faces in the queue are for every die there may be.
func _pair() -> Match:
	var sim: Match = await _party(["rogue", "wizard"])
	var rogue := _put(sim, 1, FREE)
	rogue.weapon = "sword"
	_put(sim, 2, FREE + Vector3(-6, 0, 0))
	rogue.face_towards(_put(sim, GUARD, FREE + Vector3(1.2, 0, 0), rogue.position).position)
	return sim


func _blow(sim: Match, more: Dictionary = {}) -> Blows.Blow:
	return Blows.Blow.new(sim.actors[1], sim.actors[GUARD], "Меч", 1, 6, 4, false, more)


## What a step has done to the world: [dice thrown, wounds of the guard, blows told].
func _done_by(sim: Match, faces: Array, step: Callable) -> Array:
	var guard: Actor = sim.actors[GUARD]
	guard.hp = guard.max_hp
	_dice(sim, faces)
	sim.take_events()
	step.call()
	return [faces.size() - sim.dice.queued(), guard.max_hp - guard.hp, _of(sim.take_events(), "attack").size()]


func _circumstances() -> void:
	var sim: Match = await _pair()
	var rogue: Actor = sim.actors[1]
	var blow := _blow(sim)
	t.check(_done_by(sim, [9, 9, 9], func() -> void: Blows.circumstances(sim, blow)) == [0, 0, 0], "circumstances: no die, no wound, nothing told")
	t.check([blow.advantage, blow.disadvantage, blow.cover] == [false, false, 0], "nothing to speak of in the open")
	rogue.vex_target = GUARD
	rogue.vex_until = sim.tick + 100
	rogue.sapped_until = sim.tick + 100
	blow = _blow(sim)
	Blows.circumstances(sim, blow)
	t.check(blow.advantage and blow.disadvantage and rogue.vex_until == 0 and rogue.sapped_until == 0, "both are noticed, and both are spent")
	t.check(blow.told["adv"] and blow.told["dis"] and blow.told["cover"] == 0 and not blow.told.has("face"), "and told, the roll is not there yet")
	_done(sim)
	t.groups_done += 1


func _deciding() -> void:
	var sim: Match = await _pair()
	var guard: Actor = sim.actors[GUARD]
	var plus := int(sim.actors[1].stats["attack"])
	var needed := Powers.armor(sim, guard) - plus
	# Circumstances written by hand: nobody has looked for them, the roll takes them as they are.
	var cases := [
		# advantage, disadvantage, cover, faces, dice thrown, lands, critical
		[false, false, 0, [needed, 1], 1, true, false],
		[false, false, 0, [needed - 1, 20], 1, false, false],
		[false, false, 2, [needed + 1, 20], 1, false, false],
		[false, false, 2, [needed + 2, 1], 1, true, false],
		[true, false, 0, [2, 20], 2, true, true],
		[false, true, 0, [20, 2], 2, false, false],
		[true, true, 0, [20, 2], 1, true, true],
	]
	for case: Array in cases:
		var blow := _blow(sim)
		blow.advantage = case[0]
		blow.disadvantage = case[1]
		blow.cover = case[2]
		var world := _done_by(sim, case[3] + [6, 6, 6], func() -> void: Blows.decide(sim, blow))
		t.check(world == [case[4], 0, 0], "the decision throws the d20 and nothing else: %s, %s" % [case, world])
		t.check([blow.hit, blow.critical] == [case[5], case[6]] and blow.total == 0, "lands or not: %s" % [case])
		t.check(blow.told["ac"] == needed + plus + case[2] and blow.told["hit"] == blow.hit and not blow.told.has("faces"), "told with the cover, without the damage: %s" % [case])
	Powers.Ailments.afflict(sim, guard, "unconscious", 1, 300)
	var helpless := _blow(sim)
	_dice(sim, [needed])
	Blows.decide(sim, helpless)
	t.check(helpless.critical, "a hit from beside on the unconscious is critical")
	helpless = _blow(sim, {"near": false})
	_dice(sim, [needed])
	Blows.decide(sim, helpless)
	t.check(helpless.hit and not helpless.critical, "from afar it is a hit like any other")
	# The Shield comes in the middle of the roll: the cover does not go away with the new armor.
	var wizard: Actor = sim.actors[2]
	wizard.react = "save"
	var bare := Powers.armor(sim, wizard)
	var blow := Blows.Blow.new(guard, wizard, "Алебарда", 1, 10, 0, false, {"to_hit": 0})
	blow.cover = 2
	_dice(sim, [bare + 2])
	Blows.decide(sim, blow)
	t.check(not blow.hit and blow.told["ac"] == bare + 2 + C.SHIELD_AC and wizard.shield_until > sim.tick, "turned aside by the Shield, behind cover: %s" % [blow.told])
	_done(sim)
	t.groups_done += 1


func _damaging() -> void:
	var sim: Match = await _pair()
	var rogue: Actor = sim.actors[1]
	# The hit is written by hand: whoever has decided it, with a d20 or without, the damage is the same.
	for case: Array in [
		# critical, advantage, disadvantage, sneak asked for, dice thrown, total
		[false, false, false, false, 1, 3 + 4],
		[true, false, false, false, 2, 3 + 3 + 4],
		[false, true, false, true, 4, 3 + 4 + 9],
		[true, true, false, true, 8, 3 + 3 + 4 + 18],
		[false, false, false, true, 1, 3 + 4],
		[false, true, true, true, 1, 3 + 4],
	]:
		rogue.sneak_ready_at = 0
		var more := {"sneak": case[3]}
		var blow := _blow(sim, more)
		blow.hit = true
		blow.critical = case[0]
		blow.advantage = case[1]
		blow.disadvantage = case[2]
		var world := _done_by(sim, [3, 3, 3, 3, 3, 3, 3, 3, 20], func() -> void: Blows.damage(sim, blow))
		t.check(world == [case[4], 0, 0], "damage throws its own dice and wounds nobody yet: %s, %s" % [case, world])
		t.check(blow.total == case[5] and blow.told["damage"] == case[5] and more["dealt"] == case[5], "how much: %s, %d" % [case, blow.total])
	_done(sim)
	t.groups_done += 1


func _after() -> void:
	var sim: Match = await _pair()
	var rogue: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	# Hit and wound are written by hand: the last step takes them as they are.
	for hit: bool in [true, false]:
		rogue.hidden = 15
		rogue.vex_until = 0
		var blow := _blow(sim, {"vex": true})
		blow.hit = hit
		blow.total = 5 if hit else 0
		var world := _done_by(sim, [20, 20, 20], func() -> void: Blows.aftermath(sim, blow))
		t.check(world == [0, 5 if hit else 0, 1], "the wound is dealt as it was counted, and told once: %s" % [world])
		t.check(rogue.hidden == 0 and (rogue.vex_until > sim.tick) == hit, "the striker is seen, hit or miss; only a hit opens the foe for the next one")
	rogue.mercy = true
	var last := _blow(sim)
	last.hit = true
	last.total = guard.max_hp
	guard.hp = guard.max_hp
	Blows.aftermath(sim, last)
	t.check(guard.captured and not guard.dead, "a blow in mercy takes alive")
	_done(sim)
	t.groups_done += 1
