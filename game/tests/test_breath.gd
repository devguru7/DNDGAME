extends "res://tests/test_roll.gd"
## The new way of fighting: a run takes breath, 5 m/s for as long as a round, then a walk; the dashes of a bonus action are shorter, take
## breath too and end the running of that turn; so nobody shoots and gets away for ever. It takes nothing while no foe is on
## the alert, and in the old way everything is as it was. The player's own picture runs out of breath in the same step.

const Breath := preload("res://sim/breath.gd")

const STEP := 5.0 / 30.0 # metres of a run in a tick
const WALK := 4.5 / 30.0
const HOME := Vector3(-9, 0, 4)
const FULL := C.ROUND # ticks of a run in the whole breath
const AGAIN := FULL / 4 # ticks of rest before one runs again
const SPAN := C.MINUTE
## Whoever has a dash for a bonus action, and how it is asked for.
const HURRIES := {"rogue": "cunning", "monk": "wind_step", "fighter": "rush", "wizard": "expeditious_retreat"}


func run(tree: SceneTree) -> void:
	t = tree
	_numbers()
	var sim := await _yard()
	_runs_out(sim)
	_only_for_a_foe(sim)
	_others(sim)
	_saved(sim)
	await _foreseen(sim)
	sim.get_parent().queue_free()
	for kind: String in HURRIES:
		await _hurries(kind)
	var all: Array = C.HEROES.keys()
	for i in range(0, all.size(), 4):
		await _a_minute(all.slice(i, i + 4))
	t.groups_done += 1


func _numbers() -> void:
	t.check(is_equal_approx(Hand.RUN * C.WALK_SPEED, 5.0) and Hand.RUN_AGAIN == AGAIN and Hand.DASHES == {"main": 2.0, "bonus": 1.5} and Hand.DASH_REST == HALF, "five metres a second, a quarter of the breath, one and a half walks")
	for case: Array in [ # fresh, tick, winded, the dash is over at -> winded, ticks until one runs
			[0, 1000, false, 0, false, 0.0], [999 + FULL, 1000, false, 0, false, 0.0], [1000 + FULL, 1000, false, 0, true, float(AGAIN)], [1001 + FULL - AGAIN, 1000, true, 0, true, 1.0], [1000 + FULL - AGAIN, 1000, true, 0, false, 0.0],
			[1001 + FULL - AGAIN, 1000, false, 0, false, 0.0], [0, 1000, false, 1000, false, float(HALF)], [0, 1000, false, 1001 - HALF, false, 1.0], [0, 1000, false, 1000 - HALF, false, 0.0], [1000 + FULL, 1000, true, 1050, true, 50.0 + HALF]]:
		t.check(Hand.winded(case[0], case[1], case[2]) == case[4] and Hand.run_left(case[0], case[1], case[2], case[3]) == case[5], "%s: %s, %.1f" % [case, Hand.winded(case[0], case[1], case[2]), Hand.run_left(case[0], case[1], case[2], case[3])])
	t.check(Hand.no_dash(1000 + HALF, 1000, 0) == "" and Hand.no_dash(1001 + HALF, 1000, 1000) == "Вы запыхались: ещё 0.1 с" and Hand.no_dash(0, 1000, 1001) == "Вы и так в рывке", "a dash needs a half of it")
	t.groups_done += 1


## The guard far away is after somebody, and cannot come.
func _alert(sim: Match, on := true) -> Actor:
	var hero := _fresh(sim)
	hero.winded = false
	hero.dash_short = false
	hero.bonus_ready_at = 0
	hero.hidden = 0
	var guard: Actor = sim.actors[sim.GUARD_ID]
	guard.position = Vector3(9, 0, 8)
	if not sim.brains.has(guard.id):
		sim.brains[guard.id] = sim.Brain.new()
	sim.brains[guard.id].search_until = sim.tick + 99999 if on else 0
	sim.brains[guard.id].target_id = 0
	guard.pinned_until = sim.tick + 99999
	guard.attack_ready_at = sim.tick + 99999
	return hero


## Steps from the same place, so that no wall is in the way. Returns the way of each.
func _stride(sim: Match, ticks: int, running := true, move := Vector2(0, 1)) -> Array:
	var hero: Actor = sim.actors[HERO]
	var out := []
	for i in ticks:
		hero.position = HOME
		sim.set_input(HERO, move, 0.0, running)
		sim.step()
		out.append(snappedf(hero.flat_distance(HOME), 0.0001))
	return out


func _all(steps: Array, long: float) -> bool:
	return not steps.is_empty() and steps.all(func(step: float) -> bool: return absf(step - long) < 0.001)


func _runs_out(sim: Match) -> void:
	var hero := _alert(sim)
	t.check(_all(_stride(sim, FULL), STEP), "a whole breath of a run, five metres in each")
	t.check(_all(_stride(sim, AGAIN), WALK) and hero.winded, "then a walk, however hard the key is pressed")
	t.check(_all(_stride(sim, AGAIN), STEP) and Hand.breath(hero.fresh_at, sim.tick) == 0.0, "a quarter of the breath is back: as long a run")
	t.check(_all(_stride(sim, 1), WALK), "and again")
	# It comes back at a walk and standing, whatever the key says, and not in a roll nor in a dash.
	for case: Array in [["a walk", false, Vector2(0, 1), -1], ["the key without a step", true, Vector2.ZERO, -1], ["a run", true, Vector2(0, 1), 1]]:
		_alert(sim)
		hero.fresh_at = sim.tick + 90
		var left := hero.fresh_at - sim.tick
		_stride(sim, 10, case[1], case[2])
		t.check(hero.fresh_at - sim.tick - left == 10 * case[3], "%s: %d in ten ticks" % [case[0], hero.fresh_at - sim.tick - left])
	_alert(sim)
	t.check(sim.command(HERO, "dodge", {"dir": Vector2(0, 1)}) == "", "a roll")
	_stride(sim, C.DODGE_TICKS)
	t.check(hero.fresh_at - sim.tick == HALF, "takes its half, and nothing comes back in it: %d" % (hero.fresh_at - sim.tick))
	t.check(sim.command(HERO, "dodge", {"dir": Vector2(0, 1)}) == "", "so there is still enough for the second")
	_stride(sim, C.DODGE_TICKS)
	t.check(hero.fresh_at - sim.tick == 2 * HALF and _all(_stride(sim, AGAIN), WALK) and _all(_stride(sim, 1), STEP), "and then one is out of breath like after a run")
	_alert(sim)
	_stride(sim, 1, false)
	t.check(sim.command(HERO, "dash", {}) == "" and _all(_stride(sim, HALF - 1), WALK * 2.0) and hero.fresh_at - sim.tick == HALF, "a dash of an action is as long as it was: %d" % (hero.fresh_at - sim.tick))
	t.check(_all(_stride(sim, HALF + 1), WALK) and _all(_stride(sim, 1), STEP), "after it a walk to the end of the turn, then a run")
	# The legs of others: the same part of their own walk.
	_alert(sim)
	hero.haste_until = sim.tick + 9999
	t.check(_all(_stride(sim, 5), STEP * 2.0), "haste doubles the run too")
	hero.haste_until = 0
	hero.slow_until = 0
	# A run is heard, a walk that was meant to be one is not.
	for winded: bool in [false, true]:
		_alert(sim)
		hero.winded = winded
		hero.fresh_at = sim.tick + (FULL - 30 if winded else 0)
		hero.hidden = 30
		_stride(sim, 2)
		t.check((hero.hidden == 0) == not winded, "winded %s: heard %s" % [winded, hero.hidden == 0])
	hero.hidden = 0
	t.groups_done += 1


## While nobody looks for the party a run takes nothing; in the old way it never does, and is as fast as it was.
func _only_for_a_foe(sim: Match) -> void:
	var hero := _alert(sim, false)
	t.check(_all(_stride(sim, 2 * FULL + 40), STEP) and hero.fresh_at <= sim.tick and hero.state()["gait"] == Breath.EASY, "for nothing, but no faster")
	hero.fresh_at = sim.tick + FULL
	hero.winded = true
	t.check(_all(_stride(sim, 5), STEP), "out of breath or not")
	sim.gm_body = sim.GUARD_ID
	_stride(sim, 1)
	t.check(hero.gait == Breath.HARD, "a foe in the master's hands is on the alert")
	sim.gm_body = 0
	_alert(sim)
	_stride(sim, 1)
	t.check(hero.gait == Breath.HARD and hero.fresh_at == sim.tick + 1, "somebody looks for them: it takes breath")
	_alert(sim, false)
	_stride(sim, 1)
	t.check(hero.gait == Breath.EASY, "not any more")
	_alert(sim)
	sim.combat = Combat.OLD
	t.check(_all(_stride(sim, 2 * FULL + 40), C.RUN_SPEED / C.TPS) and hero.fresh_at == 0 and not hero.winded and not hero.state().has("gait"), "the old way: 6.2 m/s for ever")
	sim.combat = Combat.NEW
	t.groups_done += 1


## A foe in the master's hands and a companion have the legs they had.
func _others(sim: Match) -> void:
	_alert(sim)
	var guard: Actor = sim.actors[sim.GUARD_ID]
	guard.pinned_until = 0
	sim.gm_body = guard.id
	guard.fresh_at = 0
	for i in 200:
		guard.position = Vector3(-5, 0, 4)
		sim.set_input(guard.id, Vector2(0, 1), 0.0, true)
		sim.step()
	t.check(absf(guard.position.z - 4.0 - C.RUN_SPEED / C.TPS) < 0.001 and guard.fresh_at == 0 and guard.gait == Breath.EVER, "it runs on and on: %.3f" % (guard.position.z - 4.0))
	sim.gm_body = 0
	t.groups_done += 1


func _saved(sim: Match) -> void:
	var hero := _alert(sim)
	_stride(sim, FULL)
	_stride(sim, 5)
	hero.dash_short = true
	var was := [hero.fresh_at, hero.winded]
	var data := Save.capture(sim)
	hero.winded = false
	hero.dash_short = false
	sim.load_state(data)
	hero = sim.actors[HERO]
	sim.game_master("pause", {})
	t.check(hero.winded and was == [hero.fresh_at, hero.winded] and hero.dash_short and _all(_stride(sim, 5), WALK), "saved out of breath, one is still out of it")
	t.groups_done += 1


## With a line between them the picture of the player runs, runs out of breath and runs again in the very steps the server does.
func _foreseen(sim: Match) -> void:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var arena := Arena.new()
	world.add_child(arena)
	arena.build()
	await t.physics_frame
	await t.physics_frame
	for line: int in [0, 2, 5]:
		for case: Array in [["a run to the end", {}, 0], ["with a roll", {20: "dodge"}, 0], ["two in a row", {1: "dodge", 11: "dodge"}, 0], ["a roll, a dash out of it", {30: "dodge", 40: "dash"}, 0], ["a dash alone", {30: "dash"}, 0], ["a dash with the last breath", {5: "dash"}, HALF - 5],
				["with little breath", {25: "dodge"}, 50]]:
			var hero := _alert(sim)
			hero.position = Vector3(-9, 0, 2)
			hero.wish = Vector3.ZERO
			hero.fresh_at = sim.tick + int(case[2])
			sim.step() # what a run costs is known
			var predictor := Predictor.new()
			world.add_child(predictor)
			var back: Array = [[hero.state(), sim.tick, 0]]
			var sent: Array = []
			var worst := 0.0
			var winded := [0, 0]
			for seq in range(1, FULL + 110):
				if seq - 1 >= line or seq == 1:
					var told: Array = back[clampi(seq - 1 - line, 0, back.size() - 1)]
					predictor._offset = Vector3.ZERO
					predictor.reconcile(told[0], told[1], told[2])
					worst = maxf(worst, predictor._offset.length())
				var move := Vector2(0, 1 if seq / 30 % 2 == 0 else -1)
				var press: String = case[1].get(seq, "")
				if press == "dodge":
					predictor.start_dodge(seq, Vector3(move.x, 0, move.y))
				elif press == "dash":
					predictor.start_dash(seq, case[1].has(seq - 10))
				sent.append([move, press])
				predictor.push(seq, move, 0.0, true)
				winded[0] += int(predictor.body.winded)
				if seq == FULL + 20:
					t.check(predictor.run_left() == Hand.run_left(predictor.body.fresh_at, predictor.comes_at(), predictor.body.winded, predictor.body.dash_until), "%s: what the strip says is what the body does" % case[0])
				if seq > line:
					var come: Array = sent[seq - line - 1]
					if come[1] != "":
						t.check(sim.command(HERO, come[1], {"dir": come[0]}) == "", "%s, %d ticks: %s goes" % [case[0], line, come[1]])
					sim.set_input(HERO, come[0], 0.0, true)
				sim.step()
				if seq > line:
					winded[1] += int(hero.winded)
				back.append([hero.state(), sim.tick, maxi(seq - line, 0)])
			t.check(worst < 0.02 and predictor.pending() == 0, "%s, %d ticks each way: put right by %.3f m" % [case[0], line, worst])
			t.check((winded[1] > 0 or "dash" in case[0]) and absi(winded[0] - winded[1]) <= line, "%s, %d ticks: out of breath for %d ticks there, %d here" % [case[0], line, winded[1], winded[0]])
			predictor.free()
	world.queue_free()
	t.groups_done += 1


# --- the dashes of a bonus action ----------------------------------------------------

func _with(kind: String, others := []) -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	_joins(sim, HERO, kind)
	for i in others.size():
		_joins(sim, HERO + 1 + i, others[i])
	await t.physics_frame
	await t.physics_frame
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	for id in range(HERO, HERO + 1 + others.size()):
		sim.actors[id].asks = false
	return sim


func _joins(sim: Match, id: int, kind: String) -> void:
	sim.add_hero(id, kind, "", "", "orc:" if kind == "fighter" else "")
	sim.actors[id].studied.append("expeditious_retreat")


func _hurry(sim: Match, again := false, id := HERO) -> String:
	match HURRIES.get(sim.actors[id].kind, ""):
		"cunning":
			return sim.command(id, "skill", {"n": 2, "alt": true, "aim": Vector3.ZERO, "target": 0})
		"wind_step":
			return sim.command(id, "skill", {"n": 2, "alt": false, "aim": Vector3.ZERO, "target": 0})
		"rush":
			return sim.command(id, "kin", {"id": "rush", "target": 0, "aim": Vector3.ZERO})
		"expeditious_retreat":
			if not again:
				sim.charms.clear()
				sim.actors[id].conc = {}
			return sim.command(id, "spell", {"id": "expeditious_retreat", "target": 0, "aim": Vector3.ZERO})
	return "Рывка нет"


func _hurries(kind: String) -> void:
	var sim := await _with(kind)
	var hero := _alert(sim)
	var own := hero.base_speed / C.WALK_SPEED
	var name: String = HURRIES[kind]
	var purse := func() -> Array: return [hero.bonus_ready_at, hero.kin_used.duplicate(), hero.slots.duplicate(), hero.poise, hero.fresh_at, hero.temp_hp, hero.dash_until]
	# In the new way: half as fast again, for a half of the breath, and then a walk until the turn is over.
	_stride(sim, 1)
	var fresh := hero.fresh_at
	t.check(_hurry(sim) == "" and hero.fresh_at == fresh + HALF and hero.dash_short, "%s: goes, for a half of the breath" % name)
	t.check(_all(_stride(sim, HALF - 1), WALK * 1.5 * own), "%s: one and a half walks" % name)
	t.check(_all(_stride(sim, HALF + 1), WALK * own) and _all(_stride(sim, 1), STEP * own), "%s: then a walk, and a run in the next turn" % name)
	# What it cannot be takes nothing, and a dash of an action is no reason for another.
	_alert(sim)
	hero.fresh_at = sim.tick + HALF + 1
	var before: Array = purse.call()
	t.check(_hurry(sim, true) == "Вы запыхались: ещё 0.1 с" and purse.call() == before, "%s: no breath for it, and nothing is spent" % name)
	_alert(sim)
	_stride(sim, 1, false)
	t.check(sim.command(HERO, "dash", {}) == "" and not hero.dash_short, "%s: a dash of an action" % name)
	before = purse.call()
	t.check(_hurry(sim, true) == "Вы и так в рывке" and purse.call() == before and _all(_stride(sim, 5), WALK * 2.0 * own), "%s: goes on as fast as it was" % name)
	if kind == "wizard":
		_alert(sim)
		hero.hands_at = 0
		hero.fresh_at = sim.tick + HALF + 1
		before = purse.call()
		t.check(_hurry(sim) == "Вы запыхались: ещё 0.1 с" and purse.call() == before, "the first casting asks for breath too, and takes no slot")
	# The old way: twice as fast, for nothing, as often as there is a bonus action.
	sim.combat = Combat.OLD
	_alert(sim)
	_stride(sim, 1)
	hero.fresh_at = sim.tick + 9999
	hero.kin_used.clear()
	t.check(_hurry(sim) == "" and not hero.dash_short and hero.fresh_at == sim.tick + 9999 and _all(_stride(sim, HALF - 1), WALK * 2.0 * own) and _all(_stride(sim, 1), C.RUN_SPEED / C.TPS * own), "%s: in the old way as ever" % name)
	sim.get_parent().queue_free()
	t.groups_done += 1


## Everything a player can press to get away in a minute while the action is kept for a bow: on open ground nobody with an ordinary
## walk makes more than 5.7 m/s with a dash for a bonus action and 5.0 without one; others as many times their own walk.
func _a_minute(kinds: Array) -> void:
	var sim := await _with(kinds[0], kinds.slice(1))
	for way: String in ["run", "roll", "hurry"]:
		_alert(sim)
		var gone := {}
		for id: int in range(HERO, HERO + kinds.size()):
			var hero: Actor = sim.actors[id]
			hero.fresh_at = 0
			hero.winded = false
			hero.dash_until = 0
			hero.dodge_until = 0
			hero.dash_short = false
			hero.bonus_ready_at = 0
			gone[id] = 0.0
		for i in SPAN:
			for id: int in gone:
				var hero: Actor = sim.actors[id]
				hero.position = HOME + Vector3(0, 0, -1.5 * (id - HERO))
				hero.kin_used.clear()
				sim.set_input(id, Vector2(0, 1), 0.0, true)
				if way == "hurry" and hero.bonus_ready_at <= sim.tick:
					_hurry(sim, true, id)
				if way == "roll" and hero.dodge_until < sim.tick:
					sim.command(id, "dodge", {"dir": Vector2(0, 1)})
			sim.step()
			for id: int in gone:
				gone[id] += sim.actors[id].flat_distance(HOME + Vector3(0, 0, -1.5 * (id - HERO)))
		for id: int in gone:
			var hero: Actor = sim.actors[id]
			var pace: float = gone[id] * C.TPS / SPAN / hero.base_speed * C.WALK_SPEED
			var limits := [5.4, 5.7] if way == "hurry" and hero.kind in HURRIES else [4.7, 5.0]
			t.check(pace > limits[0] and pace <= limits[1], "%s, %s: %.2f m/s in the mean of a minute" % [hero.kind, way, pace])
	sim.get_parent().queue_free()
	t.groups_done += 1
