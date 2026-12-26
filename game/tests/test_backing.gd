extends "res://tests/test_targets.gd"
## A foe that would leave a hero's reach may pay for it as a hero does: it backs away at a walk with its face to him, and no blow
## follows it. The lookout does it when somebody has come too near, any foe when it is bidden to fall back, and the master with a
## key. Fear, a false word and whoever may not do it again yet still risk the blow. In the old way nobody does.

const Stance := preload("res://sim/stance.gd")

const AT := Vector3(1, 0, 0) # with room and other posts on every side


func run(tree: SceneTree) -> void:
	t = tree
	await _lookout()
	await _bidden()
	await _not_worth_it()
	await _never_twice()
	await _master()
	await _kept()


## The foe and a fighter at arm's length of it, west of it, who strikes at whoever leaves by himself: no question holds this up.
func _pair(kind: String, combat := Combat.NEW) -> Match:
	var sim := await _yard(["fighter", "rogue"], combat)
	var foe := _one(sim, kind, AT)
	var hero := _put(sim, 1, AT + Vector3(-1.3, 0, 0), AT)
	hero.asks = false
	hero.react = "attack"
	foe.attack_ready_at = 0
	return sim


func _follows(events: Array) -> int:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == "reaction" and event["data"]["what"] == "бьёт уходящего").size()


## It goes whole, never faster than a walk nor with its back to him, and does not shoot until the action it has paid is back.
func _lookout() -> void:
	for combat: String in MODES:
		var new := combat == Combat.NEW
		var sim := await _pair("lookout", combat)
		var foe: Actor = sim.actors[GUARD + 5]
		var hero: Actor = sim.actors[1]
		var from := foe.position
		var begun := -1
		var fast := 0.0
		var backwards := true
		var follows := 0
		var shot := -1
		for i in C.ROUND + 40:
			var was := foe.position
			if not new:
				_dice(sim, [15]) # the blow after it hits: it is the d20 that decides there
			var events := _steps(sim, 1)
			follows += _follows(events)
			if _count(events, "withdraw") > 0:
				begun = sim.tick
			if _count(events, "aim") > 0 and shot < 0:
				shot = sim.tick
			fast = maxf(fast, foe.flat_distance(was) * C.TPS)
			if new and begun > 0 and sim.tick < begun + 60 and foe.moving:
				backwards = backwards and foe.forward().dot((hero.position - foe.position).normalized()) > 0.95
		t.check((begun > 0) == new and follows == (0 if new else 1) and (foe.hp == 500) == new, "%s: it leaves %s, struck %d times" % [combat, "whole" if new else "with a wound", follows])
		t.check(foe.flat_distance(from) > 3.0 and fast < float(foe.stats["speed"]) + 0.1 and backwards, "%s: %.1f m away, %.1f m/s, face to him %s" % [combat, foe.flat_distance(from), fast, backwards])
		t.check(shot > 0 and (not new or shot >= begun + C.ROUND), "%s: it shoots again %d ticks after" % [combat, shot - begun])
		_done(sim)
	t.groups_done += 1


## "Fall back" from the master is obeyed so by all of them, but whoever runs of fear or for a word that is not his is struck.
func _bidden() -> void:
	for kind: String in C.MONSTERS:
		for why: String in ["order", "tired", "fear", "suggestion"]:
			var sim := await _pair(kind)
			var foe: Actor = sim.actors[GUARD + 5]
			var brain: Brain = sim.brains[foe.id]
			brain.wave_at = sim.tick + 9999
			match why:
				"order", "tired":
					if why == "tired":
						foe.attack_ready_at = sim.tick + 90
					t.check(sim.game_master("order", {"id": foe.id, "order": "retreat"}) == "", "bidden")
				"fear":
					foe.flee_to = Vector3(9, 0, 6)
					foe.flee_until = sim.tick + 60
				"suggestion":
					brain.retreat_to = Vector3(9, 0, 6)
					Ailments.afflict(sim, foe, "charmed", 2, 600, {"spell": "suggestion"})
			var events := _steps(sim, 45)
			var whole := why == "order"
			t.check(_count(events, "withdraw") == int(whole) and _follows(events) == int(not whole) and (foe.flat_distance(AT) > 1.0 or why == "suggestion"), "%s, %s: struck after %d times, %s" % [kind, why, _follows(events), brain.intent])
			if whole:
				t.check(foe.forward().dot((sim.actors[1].position - foe.position).normalized()) > 0.9 and foe.attack_ready_at > sim.tick + 60, "%s: with its face to him, for its whole action" % kind)
			_done(sim)
	t.groups_done += 1


## Nothing is paid where no blow would come: nobody near, nobody able, or it stays where it is. A suggestion ends with the blow.
func _not_worth_it() -> void:
	for why: String in ["", "far", "spent", "lying", "helpless", "empty", "hold", "held", "round"]:
		var sim := await _pair("lookout")
		var foe: Actor = sim.actors[GUARD + 5]
		var hero: Actor = sim.actors[1]
		match why:
			"far":
				hero.position.x -= 1.2
			"spent":
				hero.reaction_ready_at = sim.tick + 99
			"lying":
				hero.prone = true
			"helpless":
				Ailments.afflict(sim, hero, "stunned", foe.id, 99)
			"empty": # an archer strikes at nobody with the bow
				sim.actors[1].position = Vector3(-10, 0, 7)
				_put(sim, 2, AT + Vector3(-1.3, 0, 0), AT).weapon = "bow"
			"hold":
				foe.order = "hold"
			"held":
				Ailments.afflict(sim, foe, "restrained", 1, 99)
			"round": # nor is it asked in a blow that is on its way
				foe.windup_until = sim.tick + 99
		var events := _steps(sim, 12)
		t.check((_count(events, "withdraw") == 1) == (why == ""), "%s: %d" % [why, _count(events, "withdraw")])
		_done(sim)
	var sim := await _pair("lookout")
	t.check(Stance.presses(sim, sim.actors[GUARD + 5]) == sim.actors[1], "it knows who is there")
	sim.actors[1].hidden = 99
	t.check(Stance.presses(sim, sim.actors[GUARD + 5]) == null, "but not of somebody hidden")
	_done(sim)
	t.groups_done += 1


## Two guards bidden back with a hero after each of them: once in two rounds each, and in between they are struck.
func _never_twice() -> void:
	var sim := await _yard(["fighter", "rogue"])
	var first := _one(sim, "guard", Vector3(6, 0, -3))
	sim._spawn_monster(GUARD + 6, "guard", Vector3(6, 0, 3), WEST)
	var second := _foe(sim, GUARD + 6, Vector3(6, 0, 3), WEST)
	var begun := {first.id: [], second.id: []}
	for id: int in [1, 2]:
		sim.actors[id].asks = false
		sim.actors[id].weapon = "sword"
		sim.actors[id].react = "attack"
	var again := 0
	const CATCH := 45 # ticks from one time they are caught up with to the next
	for i in 2 * (HandRules.WITHDRAW_AGAIN + CATCH):
		for id: int in [1, 2]:
			var foe: Actor = [first, second][id - 1]
			if i % CATCH == 0: # caught up with
				_put(sim, id, foe.position + Vector3(0, 0, 1.3 if foe.position.z < 0.0 else -1.3), foe.position)
				sim.actors[id].reaction_ready_at = 0
				foe.hp = 500
				foe.order = "retreat"
				sim.brains[foe.id].retreat_to = Vector3(-8.0 if foe.position.x > 0.0 else 8.0, 0, foe.position.z)
		var events := _steps(sim, 1)
		again += _follows(events)
		for event: Dictionary in events:
			if event["kind"] == "withdraw":
				begun[event["data"]["actor"]].append(sim.tick)
	for id: int in begun:
		var ticks: Array = begun[id]
		t.check(ticks.size() == 3 and ticks[1] - ticks[0] >= HandRules.WITHDRAW_AGAIN and ticks[2] - ticks[1] >= HandRules.WITHDRAW_AGAIN, "%d backs away at %s" % [id, ticks])
	t.check(again > 0, "and is struck in between: %d" % again)
	_done(sim)
	t.groups_done += 1


## The key of the master: the same, on the same terms, and each refusal says why and costs nothing.
func _master() -> void:
	var sim := await _pair("guard")
	var foe: Actor = sim.actors[GUARD + 5]
	sim.gm_body = foe.id
	t.check(sim.command(foe.id, "elude", {}) == "Это могут герои" and foe.attack_ready_at == 0, "it does not elude")
	foe.attack_ready_at = sim.tick + 5
	t.check(sim.command(foe.id, "withdraw", {}) == "Действие ещё не восстановилось" and sim.brains[foe.id].withdraw_at == 0, "no action: refused for nothing")
	foe.attack_ready_at = 0
	t.check(sim.command(foe.id, "withdraw", {}) == "" and foe.attack_ready_at == sim.tick + C.ROUND and foe.disengage_until == sim.tick + C.CUNNING_TICKS, "for the action, half a turn")
	var from := foe.position
	var events := _drive(sim, foe.id, Vector2(1, 0), 30, true)
	t.check(_follows(events) == 0 and foe.hp == 500 and is_equal_approx(snappedf(foe.flat_distance(from), 0.1), snappedf(float(foe.stats["speed"]), 0.1)) and not foe.ran, "a second with the run key down: a walk, %.2f m" % foe.flat_distance(from))
	_steps(sim, C.ROUND - 30)
	t.check(sim.command(foe.id, "withdraw", {}) == "Отойти этот враг сможет через %.1f с" % C.ROUND_SECONDS and foe.attack_ready_at <= sim.tick, "too soon: " + sim.command(foe.id, "withdraw", {}))
	from = foe.position
	_drive(sim, foe.id, Vector2(-1, 0), 15, true)
	t.check(foe.ran, "and it runs once more")
	_steps(sim, C.ROUND - 15)
	t.check(sim.command(foe.id, "withdraw", {}) == "", "two rounds after")
	sim.combat = Combat.OLD
	foe.disengage_until = 0
	foe.attack_ready_at = 0
	t.check(sim.command(foe.id, "withdraw", {}) == "Такое есть только в новом бою" and foe.attack_ready_at == 0, "not in the old way")
	_done(sim)
	t.groups_done += 1


## Loaded in the middle it goes on, and does not forget when it may again.
func _kept() -> void:
	var sim := await _pair("lookout")
	_steps(sim, 12)
	var foe: Actor = sim.actors[GUARD + 5]
	var kept := [foe.disengage_until, sim.brains[foe.id].withdraw_at, sim.brains[foe.id].backs_from]
	t.check(kept[0] > sim.tick and kept[1] > sim.tick and kept[2] == 1, "on its way: %s" % [kept])
	sim.load_state(bytes_to_var(var_to_bytes(Save.capture(sim))))
	foe = sim.actors[GUARD + 5]
	sim.paused = false
	t.check([foe.disengage_until, sim.brains[foe.id].withdraw_at, sim.brains[foe.id].backs_from] == kept, "after loading")
	t.check(_follows(_steps(sim, 45)) == 0 and foe.hp == 500, "away whole")
	_done(sim)
	t.groups_done += 1
