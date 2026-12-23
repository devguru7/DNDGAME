extends RefCounted
## In-process checks of the real rules and the real simulation.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Dice := preload("res://core/dice.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_rules()
	await _cargo()
	await _actions()
	await _footing()
	await _control_and_pause()
	await _autonomy()
	await _zero_hp()


func _rules() -> void:
	t.check(not Rules.attack_hits(1, 40, 10), "natural 1 misses")
	t.check(Rules.attack_hits(20, -10, 30), "natural 20 hits")
	t.check(Rules.attack_hits(4, 7, 11) and not Rules.attack_hits(3, 7, 11), "AC equality hits")
	var dice := Dice.new()
	dice.script_faces([5, 17])
	t.check(Rules.d20(dice, true, false) == 17, "advantage takes the higher die")
	dice.script_faces([5, 17])
	t.check(Rules.d20(dice, false, true) == 5, "disadvantage takes the lower die")
	dice.script_faces([9])
	t.check(Rules.d20(dice, true, true) == 9 and dice.queued() == 0, "advantage and disadvantage cancel")
	dice.script_faces([3, 4])
	t.check(Rules.damage(dice, 1, 8, 4, true)["total"] == 11, "critical doubles dice only")
	t.check(Rules.hero_damage_outcome(6, 32, 37) == "dying", "37 damage at 6/32 leaves the hero dying")
	t.check(Rules.hero_damage_outcome(6, 32, 38) == "dead", "38 damage at 6/32 kills")
	var tally := {"successes": 0, "failures": 0}
	t.check(Rules.death_save(tally, 1) == "dying" and tally["failures"] == 2, "natural 1 is two failures")
	t.check(Rules.death_save(tally, 9) == "dead", "third failure kills")
	t.check(Rules.death_save({"successes": 2, "failures": 0}, 10) == "stable", "three successes stabilise")
	t.check(Rules.half(13) == 6, "halving rounds down")
	t.groups_done += 1


func _new_match(scripted: bool = false) -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	if scripted:
		(load("res://tests/scenario.gd") as Script).new().configure(sim)
	world.add_child(sim)
	sim.add_hero(1, "fighter")
	sim.add_hero(2, "wizard")
	# The navigation map is synchronised asynchronously.
	var map := sim.get_world_3d().navigation_map
	for i in 200:
		await t.physics_frame
		if not NavigationServer3D.map_get_path(map, C.SPAWN_GUARD, C.SPAWN_FIGHTER, true).is_empty():
			break
	sim.take_events()
	return sim


func _done(sim: Match) -> void:
	sim.get_parent().queue_free()


func _steps(sim: Match, count: int) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for i in count:
		sim.step()
		seen.append_array(sim.take_events())
	return seen


func _of(list: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return list.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _cargo() -> void:
	for escape in [false, true]:
		var sim: Match = await _new_match(true)
		var guard: Actor = sim.actors[100]
		sim.game_master("order", {"order": "hold"})
		t.check(sim.command(2, "attack", {"rope": true}) != "", "no combat before the master starts")
		sim.game_master("start", {})
		sim.game_master("take", {})
		if escape:
			for i in 40:
				sim.set_input(100, Vector2(1, 0), -PI / 2, false)
				sim.step()
			t.check(guard.flat_distance(C.CARGO_CENTER) > C.CARGO_RADIUS, "master walks the guard out")
		_steps(sim, 3)
		sim.game_master("release", {})
		sim.take_events()
		t.check(sim.command(2, "attack", {"rope": true}) == "", "fire bolt at the rope")
		var cut_tick := sim.tick
		var log := sim.take_events()
		t.check(_of(log, "rope_cut").size() == 1 and sim.cargo == "released", "4+7 against AC 11 breaks 2 HP")
		t.check(not sim.break_rope("again") and sim.game_master("release_cargo", {}) != "", "cargo cannot be released twice")
		log = _steps(sim, C.CARGO_FALL_TICKS - 1)
		t.check(_of(log, "cargo_hit").is_empty() and sim.cargo == "falling", "nothing before tick 30")
		log = _steps(sim, 40)
		var hits := _of(log, "cargo_hit")
		t.check(hits.size() == 1 and hits[0]["tick"] == cut_tick + 30, "one impact exactly 30 ticks later")
		t.check(guard.hp == (44 if escape else 32), "guard HP %d, escape=%s" % [guard.hp, escape])
		t.check(sim.cargo == "landed" and _of(log, "settled").size() == 1, "cargo lies still")
		var old_epoch := sim.epoch
		for i in 3:
			sim.game_master("replay", {})
			await t.physics_frame
		var guards := 0
		for child in sim.get_children():
			guards += 1 if child is Actor and child.kind == "guard" else 0
		t.check(sim.epoch == old_epoch + 3 and sim.actors.size() == 3 and guards == 1, "replay adds no bodies")
		t.check(sim.cargo == "intact" and sim.actors[100].hp == 44 and sim.rope_hp == 2, "replay restores the rope")
		_done(sim)
	# A successful save halves 3d6; an ally in the circle is in danger too.
	var sim: Match = await _new_match()
	sim.game_master("start", {})
	sim.actors[1].position = C.CARGO_CENTER + Vector3(-1, 0, 0)
	sim.actors[100].position = C.CARGO_CENTER + Vector3(1, 0, 0)
	sim.guard_attacks = false
	sim.dice.script_faces([6, 6, 5, 20, 1])
	sim.break_rope("тест")
	_steps(sim, 30)
	t.check(sim.actors[1].hp == 49 - 8 and sim.actors[100].hp == 44 - 17, "shared roll, separate saves")
	_done(sim)
	t.groups_done += 1


func _actions() -> void:
	var sim: Match = await _new_match()
	sim.guard_attacks = false
	sim.game_master("order", {"order": "hold"})
	sim.game_master("start", {})
	var fighter: Actor = sim.actors[1]
	var guard: Actor = sim.actors[100]
	guard.position = C.CARGO_CENTER + Vector3(2.6, 0, 0)
	fighter.position = guard.position + Vector3(1.5, 0, 0)
	fighter.face_towards(guard.position)
	sim.dice.script_faces([5])
	t.check(sim.command(1, "shove", {"target": 100}) == "", "shove accepted")
	t.check(guard.flat_distance(C.CARGO_CENTER) < C.CARGO_RADIUS, "failed save pushes 1.5 m under the cargo")
	t.check(sim.command(1, "attack", {"target": 100}) != "", "shove uses the attack window")
	_steps(sim, C.SWORD_INTERVAL)
	fighter.position = guard.position + Vector3(1.5, 0, 0)
	fighter.face_towards(guard.position)
	sim.dice.script_faces([14, 6])
	sim.command(1, "attack", {"target": 100})
	t.check(guard.hp == 34, "sword hits for 1d8+4")
	_steps(sim, C.SWORD_INTERVAL - 2)
	t.check(sim.command(1, "attack", {"target": 100}) == "" and guard.hp == 34, "late press is buffered")
	sim.dice.script_faces([2])
	var log := _steps(sim, 4)
	t.check(_of(log, "attack").size() == 1, "buffered swing happens once")
	_steps(sim, C.SWORD_INTERVAL)
	var start := fighter.position
	sim.command(1, "dodge", {"dir": Vector2(0, 1)})
	_steps(sim, C.DODGE_TICKS + 5)
	t.check(absf(fighter.position.distance_to(start) - C.DODGE_DISTANCE) < 0.05, "dodge covers 2.4 m")
	# Rope by blade: one second of work, interrupted by moving.
	fighter.position = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-1.0, 0, 0.4)
	t.check(sim.command(1, "cut", {}) == "", "cut starts in reach")
	sim.set_input(1, Vector2(0, 1), 0.0, false)
	_steps(sim, C.CUT_TICKS + 2)
	t.check(sim.cargo == "intact", "moving interrupts the cut")
	_steps(sim, 10)
	fighter.position = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-1.0, 0, 0.4)
	fighter.use_inspiration = false # Tactical Mind is held back; test_moves.gd covers it
	sim.dice.script_faces([12])
	sim.command(1, "break", {})
	t.check(sim.cargo == "intact", "12+7 fails DC 20")
	fighter.use_inspiration = true
	_steps(sim, C.SWORD_INTERVAL)
	sim.command(1, "cut", {})
	_steps(sim, C.CUT_TICKS)
	t.check(sim.cargo != "intact", "one second of cutting breaks the rope")
	t.check(sim.command(2, "cut", {}) != "", "the wizard has no blade")
	_done(sim)
	t.groups_done += 1


## A shove throws a foe down once: whoever got up keeps their feet for six seconds.
func _footing() -> void:
	var sim: Match = await _new_match()
	sim.guard_attacks = false
	sim.game_master("order", {"order": "hold"})
	sim.game_master("start", {})
	var fighter: Actor = sim.actors[1]
	var guard: Actor = sim.actors[100]
	var shove := func(knock: bool) -> String:
		sim.dice._queue.clear()
		sim.dice.script_faces([2]) # the save fails whenever it is rolled
		fighter.attack_ready_at = 0
		fighter.position = guard.position + Vector3(1.5, 0, 0)
		sim.take_events()
		return sim.command(1, "skill", {"n": 1, "alt": knock, "target": 100})
	t.check(shove.call(true) == "" and guard.prone, "a failed save throws the guard down")
	_steps(sim, 5)
	var rises := guard.stands_at
	t.check(rises > sim.tick, "the guard is getting up")
	t.check(shove.call(true) == "Враг уже лежит" and guard.stands_at == rises and fighter.attack_ready_at == 0, "one who lies is not thrown down again, the rise goes on and the shove is not spent")
	while sim.tick < rises:
		_steps(sim, 1)
	t.check(not guard.prone, "the guard is up in time")
	for wait: int in [0, C.STEADY_TICKS - 1]: # at once and in the last tick of the six seconds
		while sim.tick < rises + wait:
			_steps(sim, 1)
		var reason: String = shove.call(true)
		t.check(reason.contains("крепко") and reason.contains("%d с" % ceili((C.STEADY_TICKS - wait) / float(C.TPS))), "after %d ticks the guard cannot be thrown down: %s" % [wait, reason])
		t.check(not guard.prone and sim.dice.queued() == 1 and _of(sim.take_events(), "shove").is_empty() and fighter.attack_ready_at == 0, "no roll is made and the shove is not spent")
	var stood := guard.position
	t.check(shove.call(false) == "" and guard.position.distance_to(stood) > 1.0, "but can be pushed away all the same")
	var other: Match = await _new_match()
	other.load_state(bytes_to_var(var_to_bytes(preload("res://sim/save.gd").capture(sim))))
	t.check(other.actors[100].steady_until - other.tick == 1, "a saved game remembers it")
	_done(other)
	_steps(sim, 1)
	t.check(sim.tick == rises + C.STEADY_TICKS and shove.call(true) == "" and guard.prone, "after six seconds the shove throws down again")
	# Lifted by the master's word, the guard stands as firmly.
	t.check(sim.game_master("cure", {"id": 100, "kind": "prone"}) == "" and not guard.prone and shove.call(true).contains("крепко"), "the master's help counts as getting up")
	t.check(sim.game_master("afflict", {"id": 100, "kind": "prone"}) == "" and guard.prone, "the master throws down whenever they like")
	_done(sim)
	t.groups_done += 1


func _control_and_pause() -> void:
	var sim: Match = await _new_match()
	sim.game_master("start", {})
	var guard: Actor = sim.actors[100]
	var fighter: Actor = sim.actors[1]
	fighter.position = guard.position + Vector3(-1.5, 0, 0)
	var log := _steps(sim, 7)
	t.check(_of(log, "windup").size() == 1, "guard swings on its own")
	var hero_ctl := sim.ctl_for(false)
	var until := guard.windup_until
	var ready := guard.attack_ready_at
	sim.game_master("take", {})
	t.check(guard.windup_until == until and guard.attack_ready_at == ready and guard.hp == 44, "takeover keeps timers")
	t.check(sim.command(100, "attack", {}) != "", "no second swing during windup")
	t.check(sim.ctl_for(false) == hero_ctl, "takeover does not void the heroes' input")
	sim.dice.script_faces([2])
	log = _steps(sim, C.GUARD_WINDUP)
	t.check(_of(log, "attack").size() == 1, "accepted swing finishes exactly once")
	log = _steps(sim, C.GUARD_INTERVAL)
	t.check(_of(log, "windup").is_empty(), "the AI is silent while the master controls")
	sim.game_master("release", {})
	fighter.position = guard.position + Vector3(-1.5, 0, 0)
	log = _steps(sim, 7)
	t.check(_of(log, "windup").size() == 1, "the AI acts again after release")
	sim.break_rope("тест")
	_steps(sim, 10)
	sim.game_master("pause", {})
	sim.take_events()
	var frozen := sim.tick
	log = _steps(sim, 60)
	t.check(sim.tick == frozen and log.is_empty(), "pause freezes the warning timer")
	t.check(sim.command(1, "dodge", {}) == "Пауза", "no actions on pause")
	sim.game_master("pause", {})
	log = _steps(sim, 20)
	t.check(_of(log, "cargo_hit").size() == 1, "cargo lands after the remaining time")
	_done(sim)
	t.groups_done += 1


func _autonomy() -> void:
	var sim: Match = await _new_match()
	sim.guard_attacks = false
	sim.game_master("start", {})
	var guard: Actor = sim.actors[100]
	var fighter: Actor = sim.actors[1]
	sim.actors[2].position = Vector3(-11, 0, 8)
	guard.position = Vector3(4, 0, 0.5)
	for i in 150: # navigation agents advance once per physics frame
		await t.physics_frame
		sim.step()
	t.check(guard.flat_distance(fighter.position) <= C.REACH + 0.5, "guard walks around the crate: %.1f m left" % guard.flat_distance(fighter.position))
	_done(sim)
	sim = await _new_match()
	sim.game_master("start", {})
	sim.actors[1].position = Vector3(-11, 0, 8)
	sim.actors[2].position = Vector3(-11, 0, -8)
	sim.actors[100].position = Vector3(10, 0, 0)
	_steps(sim, 30)
	t.check(sim.brains[100].target_id == 0, "heroes beyond sight are not tracked")
	_done(sim)
	t.groups_done += 1


func _zero_hp() -> void:
	var sim: Match = await _new_match()
	sim.guard_attacks = false
	sim.game_master("order", {"order": "hold"})
	sim.game_master("start", {})
	var wizard: Actor = sim.actors[2]
	sim.hurt(wizard, 32, false)
	t.check(wizard.dying and wizard.prone and sim.command(2, "attack", {}) != "", "at 0 HP the hero is down")
	sim.dice.script_faces([20])
	_steps(sim, C.DEATH_SAVE_TICKS)
	t.check(wizard.hp == 1 and wizard.prone and not wizard.dying, "natural 20 restores 1 HP, still lying")
	t.check(sim.command(2, "stand", {}) == "", "standing up is accepted")
	_steps(sim, C.STAND_UP_TICKS)
	t.check(not wizard.prone, "standing takes 0.75 s")
	sim.hurt(sim.actors[1], 200, false)
	sim.hurt(wizard, 200, false)
	_steps(sim, 1)
	t.check(sim.phase == "ended" and sim.result == "defeat", "no hero can return: defeat")
	sim.game_master("lobby", {})
	t.check(sim.phase == "lobby" and sim.actors[1].hp == 49, "lobby starts clean")
	_done(sim)
	t.groups_done += 1
