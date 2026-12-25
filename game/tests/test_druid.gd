extends "res://tests/test_heroes.gd"
## The druid: what a beast's skin changes and what it leaves alone, the way back where
## there is no room to stand, teeth and claws, roots, lightning, the gifts of the land.

const Druid := preload("res://sim/druid.gd")
const Forms := preload("res://core/forms.gd")
const Ailments := preload("res://sim/ailments.gd")
const Landing := preload("res://core/landing.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")
const Save := preload("res://sim/save.gd")
const Predictor := preload("res://view/predictor.gd")

const DRUID := 1
const ALLY := 2
const GUARD := 100
const KEEPER := 102
const MIDDLE := Vector3(3, 0, -4) # open floor all round
const HATCH := Vector3(5.5, 0, -9.25)


func run(tree: SceneTree) -> void:
	t = tree
	await _table()
	await _shift()
	await _room()
	await _teeth()
	await _paws()
	await _wisp()
	await _roots()
	await _storm()
	await _gifts()
	await _stray()
	await _lost()
	await _kept()
	await _bolt()


func _become(sim: Match, form: String) -> Actor:
	var druid: Actor = sim.actors[DRUID]
	druid.shape = form
	_ready_again(druid)
	t.check(_skill(sim, DRUID, 1) == "" and druid.form == form, "the druid becomes a %s" % form)
	_ready_again(druid)
	return druid


func _table() -> void:
	t.check(Forms.faults().is_empty(), "the table of beasts is sound: %s" % [Forms.faults()])
	var own: Dictionary = C.HEROES["druid"]
	for form: String in Forms.ALL:
		var beast: Dictionary = Forms.ALL[form]
		var worn := Forms.worn(own, form)
		t.check([worn["ac"], worn["abilities"]["str"], worn["abilities"]["dex"], worn["abilities"]["con"]] == [beast["ac"], beast["abilities"]["str"], beast["abilities"]["dex"], beast["abilities"]["con"]], "%s: the body is the beast's" % form)
		t.check([worn["abilities"]["int"], worn["abilities"]["wis"], worn["abilities"]["cha"], worn["int_save"], worn["wis_save"], worn["max_hp"], worn["hit_die"]] == [12, 18, 8, 4, 7, 38, 8], "%s: mind and health stay the druid's" % form)
		for skill: String in Skills.LIST:
			var due := Skills.modifier(int(worn["abilities"][Skills.LIST[skill][0]])) + (3 if skill in own["skills"] else 0) + (4 if skill in ["arcana", "nature"] else 0)
			t.check(Skills.bonus(worn, skill) == maxi(due, int(beast["skills"].get(skill, -99))), "%s: %s is the better of the two" % [form, skill])
	t.check(own["abilities"]["str"] == 10 and not own.has("own"), "the shared table is not written to")
	t.check([Skills.bonus(own, "nature"), Skills.bonus(own, "arcana"), Skills.bonus(own, "perception"), Skills.bonus(own, "stealth")] == [8, 5, 7, 2], "Primal Order adds Wisdom to lore")
	var wolf := Forms.worn(own, "wolf")
	var cat := Forms.worn(own, "cat")
	t.check(Skills.bonus(wolf, "perception") == 7 and Skills.bonus(wolf, "stealth") == 4 and Skills.bonus(cat, "athletics") == -4 and cat["dex_save"] == 4, "7 beats the wolf's 5, the wolf's 4 beats 2")
	await t.process_frame
	t.groups_done += 1


func _shift() -> void:
	var sim: Match = await _party(["druid", "fighter"])
	var druid := _put(sim, DRUID, FREE)
	_put(sim, ALLY, FREE + Vector3(3, 0, 0))
	t.check(druid.shapes == 2 and druid.shape == "wolf" and druid.form == "" and druid.slots == Array(Stocks.SLOTS), "two shapes and the wolf first")
	for expected: String in ["bear", "cat", "wolf"]:
		t.check(_skill(sim, DRUID, 1, 0, Vector3.ZERO, true) == "" and druid.shape == expected and druid.shapes == 2, "the next shape is %s, for free" % expected)
	druid.hp = 20
	druid.temp_hp = 2
	sim.take_events()
	t.check(_skill(sim, DRUID, 1) == "" and druid.form == "wolf" and druid.shapes == 1 and druid.hp == 20 and druid.max_hp == 38 and druid.temp_hp == 5, "health stays, five temporary points replace two")
	t.check(_of(sim.take_events(), "wild_shape").size() == 1 and druid.bonus_ready_at == sim.tick + C.BONUS_TICKS, "announced once, for a bonus action")
	t.check(_skill(sim, DRUID, 1) != "" and druid.form == "wolf", "the same press again does not bring the druid back")
	druid.bonus_ready_at = sim.tick + 1
	t.check(_skill(sim, DRUID, 1) != "", "a tick too early")
	druid.bonus_ready_at = sim.tick
	t.check(_skill(sim, DRUID, 1) == "" and druid.form == "" and druid.shapes == 1 and druid.temp_hp == 5 and int(druid.stats["ac"]) == 15, "back for a bonus action; the return costs no use")
	_ready_again(druid)
	druid.temp_hp = 9
	t.check(_skill(sim, DRUID, 1) == "" and druid.shapes == 0 and druid.temp_hp == 9, "a larger cushion is not lost and not added to")
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	# Wild Resurgence: the third shape is paid with the lowest slot and locks nothing.
	_ready_again(druid)
	druid.slot_lock_until = sim.tick + 50
	druid.slots = [0, 1, 1]
	sim.take_events()
	t.check(_skill(sim, DRUID, 1) == "" and druid.form == "wolf" and druid.slots == [0, 0, 1] and druid.shapes == 0, "a slot buys a shape")
	t.check(_of(sim.take_events(), "wild_slot")[0]["data"]["circle"] == 2, "and the price is told")
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	_ready_again(druid)
	druid.slots = [0, 0, 0]
	t.check(_skill(sim, DRUID, 1) != "" and druid.form == "", "without uses and slots there is nothing to pay with")
	druid.hp = 38
	sim.Rest.gives(sim)
	t.check(druid.shapes == 1 and druid.slots == [0, 0, 0], "a short rest gives one use back")
	sim.Rest.gives(sim)
	sim.Rest.gives(sim)
	t.check(druid.shapes == 2, "never more than two")
	druid.refill()
	t.check(druid.shapes == 2 and druid.slots == Array(Stocks.SLOTS), "a long one gives everything")
	# Two hours, to the tick.
	_become(sim, "bear")
	druid.form_until = sim.tick + 2
	_steps(sim, 1)
	t.check(druid.form == "bear", "a tick before the end")
	_steps(sim, 1)
	t.check(druid.form == "", "and on it")
	_done(sim)
	t.groups_done += 1


## Size: what a body of each shape passes, and where nobody can stand up again.
func _room() -> void:
	var sim: Match = await _party(["druid", "fighter"], "mission")
	var druid := _put(sim, DRUID, Vector3(5.5, 0, -7.5))
	_put(sim, ALLY, Vector3(-3, 0, 6))
	for id: int in [100, 101]:
		_put(sim, id, Vector3(-9, 0, 7 - id % 100 * 2))
	var push := func(ticks: int, way: float) -> void:
		for i in ticks:
			sim.set_input(DRUID, Vector2(0, way), 0.0, false)
			await t.physics_frame
			_steps(sim, 1)
	for form: String in ["", "wolf", "bear"]:
		if form != "":
			_become(sim, form)
			druid.shapes = 2
		druid.position = Vector3(5.5, 0, -7.5)
		await push.call(40, -1.0)
		t.check(druid.position.z > -9.1 and absf(druid.position.y) < 0.01, "the wicket stops %s: %.2f" % [form if form != "" else "the druid", druid.position.z])
		if form != "":
			druid.position = Vector3(5.5, 0, -7.0)
			_ready_again(druid)
			t.check(_skill(sim, DRUID, 1) == "", "back from the %s" % form)
	_become(sim, "cat")
	druid.position = Vector3(5.5, 0, -8.2)
	t.check(absf(druid.eye().y - 0.3) < 0.01 and druid.radius < 0.25, "a cat sees the world from the floor")
	while druid.position.z > HATCH.z:
		await push.call(1, -1.0)
		if sim.tick > 4000:
			break
	druid.position.z = HATCH.z
	await t.physics_frame
	var shapes := druid.shapes
	t.check(_skill(sim, DRUID, 1).contains("не выпрямиться") and druid.form == "cat" and druid.bonus_ready_at <= sim.tick and druid.shapes == shapes, "under the boards nobody stands up, and it costs nothing")
	await push.call(60, -1.0)
	t.check(druid.position.z < Map.CORRIDOR_NEAR and Map.walkable(druid.position.x, druid.position.z), "the cat is behind the wicket: %s" % druid.position)
	t.check(_skill(sim, DRUID, 1) == "" and druid.form == "" and druid.tall == 1.8 and druid.radius == C.ACTOR_RADIUS, "there the druid stands up")
	# A cat that falls under the boards: the body lies beside the wicket, never inside it.
	druid.shapes = 2
	_become(sim, "cat")
	druid.position = HATCH
	await t.physics_frame
	sim.hurt(druid, druid.hp + druid.temp_hp, false)
	var space := sim.get_world_3d().direct_space_state
	t.check(druid.dying and druid.form == "" and Landing.room(space, druid.position, C.ACTOR_RADIUS, [druid.get_rid()], C.LAYER_WORLD), "fallen under the boards: the druid lies at %s, clear of the wall" % druid.position)
	# Next to a wall the larger body is moved aside instead of being refused.
	druid.hp = 38
	druid.dying = false
	druid.prone = false
	druid.shapes = 2
	druid.position = Vector3(-11.6, 0, 6)
	await t.physics_frame
	_become(sim, "bear")
	t.check(druid.position.x > -11.6 and Landing.room(space, druid.position, druid.radius, [druid.get_rid()], C.LAYER_WORLD, druid.tall), "a bear steps away from the wall: %.2f" % druid.position.x)
	# Speed, measured on open floor.
	for entry: Array in [["", 4.5], ["wolf", 6.0], ["bear", 4.5], ["cat", 6.0]]:
		druid.wear(entry[0])
		druid.position = Vector3(-9, 0, 4)
		await t.physics_frame
		await push.call(30, -1.0)
		t.check(absf(4.0 - druid.position.z - entry[1]) < 0.05, "%s walks %.2f m in a second" % [entry[0] if entry[0] != "" else "the druid", 4.0 - druid.position.z])
	_done(sim)
	t.groups_done += 1


func _teeth() -> void:
	var sim: Match = await _party(["druid", "fighter"])
	var druid := _put(sim, DRUID, FREE)
	var ally := _put(sim, ALLY, FREE + Vector3(-5, 0, 0))
	var guard := _put(sim, GUARD, FREE + Vector3(1.4, 0, 0))
	druid.face_towards(guard.position)
	_become(sim, "wolf")
	var bite := func() -> Dictionary:
		druid.attack_ready_at = sim.tick
		sim.take_events()
		t.check(sim.command(DRUID, "attack", {"target": GUARD}) == "", "the blow is taken")
		return _of(sim.take_events(), "attack")[0]["data"]
	_dice(sim, [11, 4])
	var blow: Dictionary = bite.call()
	t.check(blow["hit"] and blow["bonus"] == 4 and blow["damage"] == 6 and guard.hp == 38 and guard.prone, "11+4 meets 15: 1d6+2 and on the ground")
	t.check(druid.attack_ready_at == sim.tick + 45, "one bite for one action")
	guard.prone = false
	_dice(sim, [15, 1])
	blow = bite.call()
	t.check(blow["hit"] and not guard.prone, "a second bite in the same round fells nobody")
	druid.trip_at = sim.tick
	_dice(sim, [10])
	blow = bite.call()
	t.check(not blow["hit"] and not guard.prone, "10+4 misses 15")
	# Pack Tactics: a companion within a metre and a half of the target, on his feet.
	ally.position = guard.position + Vector3(0, 0, C.REACH + guard.radius - 0.01)
	druid.trip_at = sim.tick + 9999
	_dice(sim, [2, 16, 1])
	blow = bite.call()
	t.check(blow["adv"] and blow["face"] == 16, "with a companion beside the prey two dice are thrown")
	ally.position.z += 0.02
	_dice(sim, [16, 1])
	t.check(not bite.call()["adv"], "two centimetres farther he does not help")
	ally.position.z -= 0.02
	Ailments.afflict(sim, ally, "stunned", 0, 0)
	_dice(sim, [16, 1])
	t.check(not bite.call()["adv"], "nor does a stunned one")
	Ailments.cure(sim, ally, "stunned")
	ally.position = FREE + Vector3(-5, 0, 0)
	# The keeper is no prey for one wolf's jaws.
	guard.radius = 0.7
	druid.trip_at = 0
	_dice(sim, [17, 3])
	t.check(bite.call()["hit"] and not guard.prone, "a large one stays on his feet")
	guard.radius = 0.4
	# A foe that leaves is bitten once.
	_ready_again(druid)
	druid.reaction_ready_at = 0
	var before := {DRUID: druid.position, GUARD: guard.position}
	guard.position += Vector3(2, 0, 0)
	guard.moving = true
	_dice(sim, [18, 2])
	sim.take_events()
	sim.Reactions.step(sim, before)
	blow = _of(sim.take_events(), "attack")[0]["data"]
	t.check(blow["weapon"].begins_with("Укус") and blow["bonus"] == 4 and blow["damage"] == 4 and druid.reaction_ready_at > sim.tick, "teeth answer a retreat")
	# In the own shape a staff does: a plain blow without the magic of the spells.
	_skill(sim, DRUID, 1)
	druid.reaction_ready_at = 0
	guard.position = FREE + Vector3(1.4, 0, 0)
	before = {DRUID: druid.position, GUARD: guard.position}
	guard.position += Vector3(2, 0, 0)
	_dice(sim, [14, 5])
	sim.Reactions.step(sim, before)
	blow = _of(sim.take_events(), "attack")[0]["data"]
	t.check(blow["weapon"].begins_with("Посох") and blow["bonus"] == 3 and blow["damage"] == 5, "the staff strikes with +3, not with +7")
	# The bear: two blows, one action.
	guard.position = FREE + Vector3(1.4, 0, 0)
	guard.hp = 44
	druid.shapes = 2
	_become(sim, "bear")
	var start := sim.tick
	_dice(sim, [15, 6])
	t.check(bite.call()["damage"] == 8 and druid.attack_ready_at == start + C.CLAW_GAP, "the first claw")
	_steps(sim, C.CLAW_GAP - 5)
	t.check(sim.command(DRUID, "attack", {"target": GUARD}) != "", "five ticks early is too early")
	_steps(sim, 5)
	_dice(sim, [15, 6])
	sim.take_events()
	t.check(sim.command(DRUID, "attack", {"target": GUARD}) == "" and guard.hp == 28 and druid.attack_ready_at == start + 48, "the second one, and the action is spent")
	_steps(sim, 36)
	_dice(sim, [15, 6])
	sim.command(DRUID, "attack", {"target": GUARD})
	t.check(guard.hp == 20 and druid.attack_ready_at == sim.tick + C.CLAW_GAP, "then a new pair")
	_steps(sim, 60)
	_dice(sim, [15, 6])
	sim.command(DRUID, "attack", {"target": GUARD})
	t.check(druid.attack_ready_at == sim.tick + C.CLAW_GAP, "a second blow that came too late is a first one again")
	# The cat: a scratch.
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	druid.shapes = 2
	_become(sim, "cat")
	guard.hp = 44
	_dice(sim, [20])
	blow = bite.call()
	t.check(blow["crit"] and blow["damage"] == 1 and guard.hp == 43 and not guard.prone, "one point of damage, critical or not")
	t.check(sim.command(DRUID, "attack", {"target": GUARD}) != "", "and the same press again waits")
	_done(sim)
	t.groups_done += 1


## What a beast may do with the world, and what it has to leave to hands and words.
func _paws() -> void:
	var sim: Match = await _party(["druid", "fighter"], "mission")
	var druid := _put(sim, DRUID, FREE)
	var ally := _put(sim, ALLY, FREE + Vector3(1.2, 0, 0))
	var guard := _put(sim, GUARD, Vector3(9, 0, 6))
	_put(sim, 101, Vector3(9, 0, 7.5))
	sim.mission.stage = "yard"
	_become(sim, "wolf")
	druid.shapes = 2
	var slots := druid.slots.duplicate()
	for case: Array in [[2, true], [3, false], [3, true], [4, false], [4, true]]:
		t.check(_skill(sim, DRUID, case[0], ALLY, guard.position, case[1]) == Druid.NO_WORDS, "key %d is silent in a beast's throat" % case[0])
	druid.hp = 10
	t.check(_skill(sim, DRUID, 5) == Druid.PAWS and druid.potions == Stocks.EVERYBODY["potions"]["full"], "paws do not open a potion")
	t.check(sim.command(ALLY, "skill", {"n": 5, "target": DRUID}) == "" and druid.hp > 10, "but a companion can pour one in")
	t.check(druid.slots == slots and druid.shapes == 2, "nothing was spent")
	sim.hurt(ally, ally.hp, false)
	t.check(sim.command(DRUID, "use", {}) == Druid.PAWS and ally.dying, "nor do they bandage")
	Powers.heal(sim, ally, 20)
	ally.position = Vector3(-6, 0, 6)
	# Locks and mirrors want fingers; keys and marks do not.
	var point: Vector3 = Map.BRACES["wicket"]["point"]
	druid.position = Vector3(point.x, 0, point.z + 1.0)
	t.check(sim.command(DRUID, "use", {}) == Druid.PAWS and druid.channel_until == 0, "no picking of locks")
	guard.set_dead()
	guard.position = Vector3(0, 0, -6)
	druid.position = guard.position + Vector3(1, 0, 0)
	t.check(sim.command(DRUID, "use", {}) == "" and sim.mission.lock_key, "a wolf carries the keys away in its teeth")
	druid.position = Map.MECHANIC + Vector3(0, 0, 1.5)
	sim.dice.script_faces([20])
	t.check(sim.command(DRUID, "try", {"id": "crest"}) == "", "and studies the mark on the lens")
	for i in 61:
		sim.step()
	t.check(sim.mission.journal(sim, DRUID).size() == 1, "and sees it")
	druid.position = Map.MIRRORS["mirror_south"]["handle"] + Vector3(0, 0, -0.6)
	sim.mission.braces["mirror_south"] = 0
	t.check(sim.command(DRUID, "use", {}) == Druid.PAWS and sim.mission.turned.is_empty(), "a mirror needs hands")
	# The rope: teeth hold and gnaw, only claws cut it with one swipe.
	druid.position = Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 1.2)
	druid.face_towards(C.ROPE_POINT)
	await t.physics_frame
	_ready_again(druid)
	sim.take_events()
	sim.command(DRUID, "attack", {"rope": true})
	t.check(_of(sim.take_events(), "attack").is_empty() and sim.rope_hp == C.ROPE_HP, "a bite does not cut hemp")
	t.check(sim.command(DRUID, "use", {}) == "" and druid.channel_kind == "cut", "gnawing takes its time")
	_steps(sim, C.CUT_TICKS)
	t.check(sim.cargo != "intact", "and frees the load")
	sim.cargo = "intact"
	sim.rope_hp = C.ROPE_HP
	sim.cargo_hit_at = 0
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	_become(sim, "bear")
	_dice(sim, [12, 3])
	t.check(sim.command(DRUID, "attack", {"rope": true}) == "" and sim.cargo == "released", "a claw goes through at once")
	# Hiding is an action for any beast; the talk with the master goes on.
	druid.position = Vector3(-3, 0, 4)
	sim.actors[101].position = Vector3(-3, 0, -6)
	ally.position = Vector3(-9, 0, 6)
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	druid.shapes = 2
	_become(sim, "cat")
	druid.position = Vector3(-3, 0, 2.3)
	await t.physics_frame
	_dice(sim, [11])
	t.check(_skill(sim, DRUID, 2) == "" and druid.hidden == 15 and druid.attack_ready_at > sim.tick and druid.bonus_ready_at <= sim.tick, "a cat hides with its action: %d" % druid.hidden)
	t.check(sim.command(DRUID, "propose", {"about": "", "text": "Мурлычу у ног механика"}) == "", "the druid still speaks to the master")
	_done(sim)
	t.groups_done += 1


func _wisp() -> void:
	var sim: Match = await _party(["druid", "fighter"])
	var druid := _put(sim, DRUID, Vector3(-9, 0, -4))
	_put(sim, ALLY, Vector3(-9, 0, 6))
	var guard := _put(sim, GUARD, Vector3(0, 0, -4))
	druid.face_towards(guard.position)
	_dice(sim, [8, 5, 6])
	t.check(sim.command(DRUID, "attack", {"target": GUARD}) == "" and guard.hp == 33 and druid.attack_ready_at == sim.tick + 45, "8+7 meets 15 for 2d8")
	t.check(guard.lit_until == sim.tick + C.WISP_TICKS, "the light stays on it")
	# The lit cannot be unseen, until the light goes out.
	_steps(sim, 1)
	Ailments.afflict(sim, guard, "invisible", 0, 0)
	t.check(Ailments.sees(druid, guard), "a lit foe is seen, invisible or not")
	guard.lit_until = sim.tick + 1
	t.check(Ailments.sees(druid, guard), "a tick before the light is gone")
	_steps(sim, 1)
	t.check(not Ailments.sees(druid, guard), "and then it vanishes")
	Ailments.cure(sim, guard, "invisible")
	# Distance is counted between the eyes.
	for entry: Array in [[17.99, true], [18.01, false]]:
		_ready_again(druid)
		guard.position = druid.position + Vector3(entry[0], 0, 0)
		t.check((sim.command(DRUID, "attack", {"target": GUARD}) == "") == entry[1], "%.2f m: %s" % entry)
	_ready_again(druid)
	guard.position = Vector3(0, 0, -4)
	guard.lit_until = 0
	_dice(sim, [7])
	sim.command(DRUID, "attack", {"target": GUARD})
	t.check(guard.lit_until == 0, "a miss lights nothing")
	_ready_again(druid)
	guard.position = druid.position + Vector3(1.2, 0, 0)
	_dice(sim, [19, 2])
	sim.take_events()
	sim.command(DRUID, "attack", {"target": GUARD})
	t.check(_of(sim.take_events(), "attack")[0]["data"]["dis"], "a foe at arm's length spoils the aim")
	_ready_again(druid)
	guard.position = Vector3(9, 0, 6)
	druid.position = Vector3(-4, 0, -4)
	await t.physics_frame
	_dice(sim, [4, 1, 1])
	t.check(sim.command(DRUID, "attack", {"rope": true}) == "" and sim.cargo == "released", "the light burns through the rope")
	Ailments.afflict(sim, druid, "charmed", GUARD, 0)
	_ready_again(druid)
	t.check(sim.command(DRUID, "attack", {"target": GUARD}) == Powers.CHARMED, "not at the one who charmed the druid")
	_done(sim)
	t.groups_done += 1


func _roots() -> void:
	var sim: Match = await _party(["druid", "fighter", "druid"])
	var druid := _put(sim, DRUID, Vector3(-6, 0, -4))
	var ally := _put(sim, ALLY, MIDDLE + Vector3(-1, 0, 1))
	var other := _put(sim, 3, Vector3(-6, 0, -7))
	var guard := _put(sim, GUARD, MIDDLE)
	druid.face_towards(MIDDLE)
	other.face_towards(MIDDLE)
	_dice(sim, [15, 11]) # the ally's 15+7, the guard's 11+3
	sim.take_events()
	t.check(_skill(sim, DRUID, 2, 0, MIDDLE) == "" and druid.slots == [3, 3, 2] and druid.conc["kind"] == "entangle", "roots for a slot of the first circle")
	t.check(guard.has("restrained") and not ally.has("restrained"), "14 is held, 22 is not")
	t.check(_of(sim.take_events(), "entangle")[0]["data"]["victims"].size() == 2, "a companion is asked too")
	_steps(sim, 1)
	t.check(ally.slowed and guard.slowed and not druid.slowed, "the ground is difficult for all who stand on it")
	druid.position = MIDDLE + Vector3(-2, 0, -2)
	_steps(sim, 1)
	t.check(druid.slowed and not druid.has("restrained"), "for the druid as well, but the roots let go")
	druid.position = Vector3(-6, 0, -4)
	# Out of the square by a hand's breadth.
	for entry: Array in [[2.99, true], [3.01, false]]:
		t.check(Druid.rooted_ground(MIDDLE, Vector3.RIGHT, MIDDLE + Vector3(entry[0], 0, 0)) == entry[1], "%.2f m from the middle: %s" % entry)
	# Breaking free: 3 + 11 fails, 3 + 12 is enough, and not twice in a row.
	guard.escape_at = sim.tick
	guard.attack_ready_at = sim.tick
	_dice(sim, [11])
	t.check(Druid.struggle(sim, guard) == "" and guard.has("restrained") and guard.attack_ready_at > sim.tick, "an action spent in vain")
	guard.attack_ready_at = sim.tick
	t.check(Druid.struggle(sim, guard) != "", "the next try takes time")
	guard.escape_at = sim.tick
	_dice(sim, [12])
	t.check(Druid.struggle(sim, guard) == "" and not guard.has("restrained") and druid.conc["kind"] == "entangle", "15 breaks free, the thicket stays")
	t.check(Druid.struggle(sim, guard) != "", "nothing to break any more")
	# Two druids hold one guard: the end of one spell leaves the other.
	for id: int in [DRUID, 3]:
		_ready_again(sim.actors[id])
		_dice(sim, [20, 2])
		t.check(_skill(sim, id, 2, 0, MIDDLE) == "", "druid %d roots the guard" % id)
	t.check(guard.ailments.size() == 2, "held twice")
	Powers.end_concentration(sim, druid, "choice")
	t.check(guard.has("restrained"), "one lets go, the other holds")
	Powers.end_concentration(sim, other, "choice")
	t.check(not guard.has("restrained"), "both let go")
	# A hero caught by a friend uses the same action, with the E key.
	_ready_again(druid)
	_dice(sim, [2, 2])
	_skill(sim, DRUID, 2, 0, MIDDLE)
	_steps(sim, C.ESCAPE_TICKS / 2)
	t.check(ally.has("restrained") and sim.command(ALLY, "dodge", {}) != "", "caught: no way to jump off")
	_dice(sim, [8])
	ally.use_inspiration = false
	t.check(sim.command(ALLY, "use", {}) == "" and not ally.has("restrained"), "8+7 pulls the fighter out")
	# The monster does it by itself when nobody is in reach.
	sim.brains[GUARD] = Match.Brain.new()
	sim.brains[GUARD].home = MIDDLE + Vector3(4, 0, 0)
	guard.escape_at = sim.tick
	guard.attack_ready_at = sim.tick
	ally.position = Vector3(-9, 0, 7)
	_dice(sim, [20])
	for i in 8:
		await t.physics_frame
		_steps(sim, 1)
	t.check(not guard.has("restrained"), "a guard that wants to walk tears the roots")
	sim.brains.clear()
	# Nothing to grow from, too far, no friends to catch.
	_ready_again(druid)
	var slots := druid.slots.duplicate()
	t.check(_skill(sim, DRUID, 2, 0, Vector3(3, 6, -4)) != "" and _skill(sim, DRUID, 2, 0, druid.eye() + Vector3(0, -1.5, 0).normalized() + Vector3(27.1, 0, 0)) != "" and druid.slots == slots, "roots need ground within reach")
	sim.friendly_fire = false
	ally.position = MIDDLE + Vector3(1, 0, 0)
	_dice(sim, [2, 2])
	t.check(_skill(sim, DRUID, 2, 0, MIDDLE) == "" and not ally.has("restrained") and guard.has("restrained"), "companions are spared when the table says so")
	sim.hurt(druid, druid.hp, false)
	t.check(not guard.has("restrained") and druid.conc.is_empty(), "the roots wither with the druid")
	_done(sim)
	t.groups_done += 1


func _storm() -> void:
	var sim: Match = await _party(["druid", "fighter"])
	var druid := _put(sim, DRUID, Vector3(-9, 0, -4))
	var ally := _put(sim, ALLY, Vector3(-9, 0, 6))
	var guard := _put(sim, GUARD, MIDDLE)
	druid.face_towards(MIDDLE)
	_dice(sim, [10, 10, 5, 12, 20]) # 25; the guard's 12+2 fails
	sim.take_events()
	t.check(_skill(sim, DRUID, 3, 0, MIDDLE) == "" and guard.hp == 19 and druid.slots == [4, 3, 1] and druid.conc["kind"] == "storm", "3d10 for a slot of the third circle")
	t.check(_of(sim.take_events(), "lightning").size() == 1, "one bolt")
	t.check(_skill(sim, DRUID, 3, 0, MIDDLE) != "" and guard.hp == 19, "the next one is an action")
	druid.attack_ready_at = sim.tick
	_dice(sim, [10, 10, 5, 13])
	t.check(_skill(sim, DRUID, 3, 0, MIDDLE) == "" and guard.hp == 7 and druid.slots == [4, 3, 1], "13+2 saves half of 25, and no slot is asked")
	for entry: Array in [[1.89, true], [1.91, false]]:
		t.check(Druid.in_bolt(MIDDLE, MIDDLE + Vector3(entry[0], 0, 0), 0.4) == entry[1], "a body %.2f m from the strike: %s" % entry)
	# The lightning strikes friends and the druid too.
	ally.position = Vector3(-7, 0, -4)
	druid.position = Vector3(-8, 0, -4)
	druid.attack_ready_at = sim.tick
	_dice(sim, [1, 1, 1, 20, 20, 20, 20, 20])
	_skill(sim, DRUID, 3, 0, Vector3(-7.5, 0, -4))
	t.check(ally.hp == 48 and druid.hp == 37, "nobody under it is spared")
	# The cloud covers eighteen metres and stays where it was called.
	guard.hp = 44
	druid.attack_ready_at = sim.tick
	var cloud: Vector3 = druid.conc["zone"]["at"]
	druid.conc["zone"]["at"] = MIDDLE - Vector3(18.01, 0, 0)
	t.check(_skill(sim, DRUID, 3, 0, MIDDLE).contains("Shift") and guard.hp == 44, "out of the cloud's reach")
	druid.conc["zone"]["at"] = MIDDLE - Vector3(17.99, 0, 0)
	t.check(_skill(sim, DRUID, 3, 0, MIDDLE) == "", "just within it")
	druid.conc["zone"]["at"] = cloud
	# The beast keeps the cloud and may call on it.
	_become(sim, "bear")
	guard.hp = 44
	_dice(sim, [9, 9, 9, 2])
	t.check(druid.conc.get("kind", "") == "storm" and _skill(sim, DRUID, 3, 0, MIDDLE) == "" and guard.hp == 17, "a bear roars and the sky answers")
	druid.temp_hp = 0
	_dice(sim, [7])
	sim.hurt(druid, 3, false)
	t.check(druid.conc.is_empty(), "7+2 is not 10: a wounded bear loses the storm")
	druid.attack_ready_at = sim.tick
	t.check(_skill(sim, DRUID, 3, 0, MIDDLE) == Druid.NO_WORDS, "and cannot call a new one")
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	_ready_again(druid)
	t.check(_skill(sim, DRUID, 3, 0, druid.position + Vector3(36.2, 0, 0)) != "" and druid.slots[2] == 1, "too far for the first bolt")
	_skill(sim, DRUID, 3, 0, MIDDLE)
	_ready_again(druid)
	t.check(druid.slots[2] == 0 and _skill(sim, DRUID, 3, 0, MIDDLE, true) != "", "a new cloud wants a new slot")
	_done(sim)
	t.groups_done += 1


func _gifts() -> void:
	var sim: Match = await _party(["druid", "fighter", "rogue"])
	var druid := _put(sim, DRUID, Vector3(-6, 0, -4))
	var ally := _put(sim, ALLY, MIDDLE + Vector3(1, 0, 0))
	var second := _put(sim, 3, MIDDLE + Vector3(0, 0, 1))
	var guard := _put(sim, GUARD, MIDDLE)
	ally.hp = 30
	second.hp = 25
	_dice(sim, [6, 5, 13, 4, 4]) # 11, the guard's 13+1 fails, 8 back
	t.check(_skill(sim, DRUID, 2, 0, MIDDLE + Vector3(0, 0.5, 0), true) == "" and guard.hp == 33 and druid.shapes == 1 and druid.slots == Array(Stocks.SLOTS), "thorns for the guard, a use of Wild Shape")
	t.check(ally.hp == 38 and second.hp == 25, "and flowers for the one who misses the most health")
	t.check(_skill(sim, DRUID, 2, 0, MIDDLE, true) != "" and druid.shapes == 1, "one action at a time")
	_ready_again(druid)
	t.check(_skill(sim, DRUID, 2, 0, Vector3(-3, 0, 6), true) != "" and druid.shapes == 1, "nobody there: nothing is spent")
	guard.position = Vector3(9, 0, 6)
	second.hp = 38
	ally.hp = 0
	ally.dying = true
	_dice(sim, [1, 1, 3, 3])
	t.check(_skill(sim, DRUID, 2, 0, MIDDLE + Vector3(0, 0.5, 0), true) == "" and ally.hp == 6 and not ally.dying and druid.shapes == 0, "the dying are raised")
	_ready_again(druid)
	ally.hp = 10
	t.check(_skill(sim, DRUID, 2, 0, MIDDLE, true) != "" and druid.slots == Array(Stocks.SLOTS), "a slot does not replace the use here")
	for entry: Array in [[17.99, true], [18.01, false]]:
		druid.shapes = 1
		_ready_again(druid)
		druid.position = Vector3(MIDDLE.x - 12.0, 0, MIDDLE.z)
		var aim := druid.eye() + Vector3(entry[0], 0, 0) # counted from the eyes
		ally.position = Vector3(aim.x - 1.0, 0, aim.z)
		t.check((_skill(sim, DRUID, 2, 0, aim, true) == "Слишком далеко: до 18 м") != entry[1], "the gifts reach %.2f m: %s" % entry)
	# Cure Wounds: a touch.
	druid.position = FREE
	ally.position = FREE + Vector3(C.REACH + 0.39, 0, 0)
	ally.hp = 10
	_ready_again(druid)
	_dice(sim, [5, 6])
	t.check(_skill(sim, DRUID, 4, ALLY) == "" and ally.hp == 25 and druid.slots == [3, 3, 2] and druid.attack_ready_at > sim.tick, "2d8+4 and an action")
	t.check(_skill(sim, DRUID, 4, ALLY) != "", "the same press again waits")
	_ready_again(druid)
	ally.position.x += 0.02
	t.check(_skill(sim, DRUID, 4, ALLY) != "" and druid.slots == [3, 3, 2], "out of touch by a centimetre")
	ally.position.x -= 0.02
	_dice(sim, [1, 1, 1, 1, 1, 1])
	t.check(_skill(sim, DRUID, 4, ALLY, Vector3.ZERO, true) == "" and ally.hp == 35 and druid.slots == [3, 3, 1], "six dice for the third circle")
	_ready_again(druid)
	ally.hp = ally.max_hp
	t.check(_skill(sim, DRUID, 4, ALLY).contains("цел") and druid.slots == [3, 3, 1], "the healthy are left alone")
	druid.hp = 38
	t.check(_skill(sim, DRUID, 4).contains("цел"), "the druid too")
	_done(sim)
	t.groups_done += 1


## A cat nobody saw changing is a cat: the guard lets it pass until it shows itself.
func _stray() -> void:
	var sim: Match = await _party(["druid", "fighter"])
	var druid := _put(sim, DRUID, Vector3(-3, 0, 2.6), Vector3(-3, 0, 6))
	_put(sim, ALLY, Vector3(-11, 0, 8))
	var guard := _put(sim, GUARD, Vector3(-3, 0, -3), Vector3(-3, 0, 6))
	sim.brains[GUARD] = Match.Brain.new()
	sim.brains[GUARD].home = guard.position
	druid.position = Vector3(-3, 0, 2.4)
	await t.physics_frame
	var step := func(ticks: int) -> void:
		for i in ticks:
			await t.physics_frame
			_steps(sim, 1)
	# Seen while changing: no trick.
	druid.position = Vector3(1, 0, -3)
	guard.face_towards(druid.position)
	await step.call(1)
	_become(sim, "cat")
	t.check(not druid.stray, "changed before the guard's eyes")
	await step.call(12)
	t.check(sim.brains[GUARD].target_id == DRUID, "it hunts this cat")
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	# Unseen: behind the wall of the yard.
	druid.position = Map.PIER_SPAWN
	druid.shapes = 2
	guard.position = Vector3(6, 0, 1.5)
	guard.windup_until = 0
	sim.brains[GUARD].target_id = 0
	sim.brains[GUARD].search_until = 0
	sim.brains[GUARD].home = guard.position
	await t.physics_frame
	if Powers.seen_by_foe(sim, druid):
		druid.position = Vector3(-23, 0, 3.4)
		await t.physics_frame
	t.check(not Powers.seen_by_foe(sim, druid), "out of sight")
	_become(sim, "cat")
	t.check(druid.stray, "nobody saw it")
	druid.position = guard.position + Vector3(-1.6, 0, 0)
	await step.call(90)
	t.check(sim.brains[GUARD].target_id == 0 and guard.windup_until == 0 and druid.hp == druid.max_hp, "the guard minds its own business")
	var before := {DRUID: druid.position, GUARD: guard.position}
	druid.position += Vector3(-3, 0, 0)
	druid.moving = true
	guard.reaction_ready_at = 0
	sim.Reactions.step(sim, before)
	t.check(guard.reaction_ready_at == 0, "and does not strike at it")
	druid.position = guard.position + Vector3(-1.4, 0, 0)
	druid.face_towards(guard.position)
	sim.command(DRUID, "attack", {"target": GUARD})
	t.check(not druid.stray, "a scratch gives it away")
	await step.call(12)
	t.check(sim.brains[GUARD].target_id == DRUID, "now it is a foe")
	_done(sim)
	t.groups_done += 1


## Everything that takes the shape away, and what happens to the hurt.
func _lost() -> void:
	var sim: Match = await _party(["druid", "fighter"])
	var druid := _put(sim, DRUID, FREE)
	_put(sim, ALLY, FREE + Vector3(-4, 0, 0))
	var guard := _put(sim, GUARD, Vector3(9, 0, -7))
	for kind: String in ["stunned", "paralyzed", "incapacitated", "petrified", "unconscious"]:
		druid.shapes = 2
		_become(sim, "wolf")
		Ailments.afflict(sim, druid, kind, 0, 60)
		_steps(sim, 1)
		t.check(druid.form == "" and druid.shapes == 1 and druid.stats["ac"] == 15, "%s: the shape is lost" % kind)
		Ailments.cure(sim, druid, kind)
		druid.prone = false
	druid.shapes = 2
	_become(sim, "wolf")
	for kind: String in ["poisoned", "blinded", "restrained", "frightened"]:
		Ailments.afflict(sim, druid, kind, GUARD, 60)
	_steps(sim, 1)
	t.check(druid.form == "wolf" and druid.has("poisoned"), "a sick wolf is still a wolf")
	for kind: String in ["poisoned", "blinded", "restrained", "frightened"]:
		Ailments.cure(sim, druid, kind)
	# Damage: the cushion first, then the druid's own health; nothing is kept back.
	druid.hp = 10
	druid.temp_hp = 5
	sim.hurt(druid, 9, false)
	t.check(druid.hp == 6 and druid.temp_hp == 0 and druid.form == "wolf", "nine: five from the cushion, four from the druid")
	sim.take_events()
	sim.hurt(druid, 6, false)
	var kinds: Array = sim.take_events().map(func(event: Dictionary) -> String: return event["kind"])
	t.check(druid.dying and druid.form == "" and kinds.find("down") < kinds.find("wild_end") and kinds.count("wild_end") == 1, "at zero the druid lies there in person")
	_steps(sim, 2)
	t.check(_of(sim.take_events(), "wild_end").is_empty(), "and returns only once")
	sim.hurt(druid, 100, false)
	t.check(druid.dead and druid.form == "", "dead in the own body")
	# Concentration goes through the change, the return and a death in between.
	_done(sim)
	sim = await _party(["druid"])
	druid = _put(sim, DRUID, Vector3(-6, 0, -4))
	guard = _put(sim, GUARD, MIDDLE)
	druid.face_towards(MIDDLE)
	_dice(sim, [2])
	_skill(sim, DRUID, 2, 0, MIDDLE)
	_become(sim, "cat")
	t.check(guard.has("restrained") and druid.conc["kind"] == "entangle", "the roots hold for a cat")
	_ready_again(druid)
	_skill(sim, DRUID, 1)
	t.check(guard.has("restrained"), "and after the return")
	_become(sim, "wolf")
	sim.hurt(druid, 60, false)
	t.check(not guard.has("restrained"), "until the druid falls")
	_done(sim)
	t.groups_done += 1


func _kept() -> void:
	var sim: Match = await _party(["druid", "druid"])
	var druid := _put(sim, DRUID, Vector3(-6, 0, -4))
	var second := _put(sim, 2, Vector3(-6, 0, 5))
	var guard := _put(sim, GUARD, MIDDLE)
	druid.face_towards(MIDDLE)
	_dice(sim, [2])
	_skill(sim, DRUID, 2, 0, MIDDLE)
	_become(sim, "cat")
	druid.hp = 21
	t.check(second.form == "" and second.stats["ac"] == 15 and second.shapes == 2, "the other druid is untouched")
	# The client's own body has the server's size and speed after one snapshot.
	var predictor := Predictor.new()
	t.root.add_child(predictor)
	predictor.reconcile(druid.state(), sim.tick, 0)
	t.check([predictor.body.radius, predictor.body.tall, predictor.body.base_speed] == [druid.radius, druid.tall, druid.base_speed] and predictor.body.eye().is_equal_approx(druid.eye()), "prediction moves a cat, not a person")
	druid.wear("bear")
	predictor.reconcile(druid.state(), sim.tick, 0)
	t.check(predictor.body.radius == 0.5 and is_equal_approx(predictor.body.base_speed, C.WALK_SPEED), "and follows the next change")
	druid.wear("cat")
	predictor.queue_free()
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["druid", "druid"])
	other.load_state(data)
	other.paused = false
	var twin: Actor = other.actors[DRUID]
	t.check(twin.form == "cat" and twin.radius == druid.radius and twin.stats == druid.stats and twin.hp == 21 and twin.temp_hp == 5 and twin.shapes == 1, "a saved cat is loaded as a cat")
	t.check(other.actors[GUARD].has("restrained") and twin.conc["zone"] == druid.conc["zone"], "with its roots")
	other.rename_hero(DRUID, "Верба")
	_ready_again(twin)
	t.check(_skill(other, DRUID, 1) == "" and twin.stats["name"] == "Верба" and twin.stats["ac"] == 15, "and comes back as whoever plays it now")
	# An unknown shape in a file is no shape at all.
	data["bodies"][0]["fields"]["form"] = "dragon"
	other.load_state(data)
	t.check(other.actors[DRUID].form == "" and other.actors[DRUID].radius == C.ACTOR_RADIUS, "a strange shape is dropped")
	for key: String in ["form", "shape", "shapes", "stray", "lit"]:
		t.check(twin.state().has(key), "the players see " + key)
	# The checkpoint gives back the uses, not the skin.
	other.game_master("lobby", {})
	other.game_master("start", {"scene": "mission"})
	other.brains.clear()
	var hero: Actor = other.actors[DRUID]
	hero.position = Map.ring_point(170)
	_become(other, "wolf")
	hero.shapes = 1
	other.game_master("countdown", {})
	hero.shapes = 0
	t.check(other.game_master("checkpoint", {}) == "", "back to the checkpoint")
	hero = other.actors[DRUID]
	t.check(hero.shapes == 1 and hero.form == "" and hero.tall == 1.8 and hero.shape == "wolf", "with the uses of that moment, on two feet")
	_done(sim)
	_done(other)
	t.groups_done += 1


## From the inside the wicket has a plain bolt, and anybody with hands may draw it.
func _bolt() -> void:
	var sim: Match = await _party(["fighter", "druid"], "mission")
	var fighter := _put(sim, 1, Vector3(5.5, 0, -10.2))
	_put(sim, 2, Vector3(-6, 0, 5))
	sim.mission.stage = "yard"
	fighter.face_towards(Map.WICKET_BACK)
	await t.physics_frame
	t.check(sim.command(1, "use", {}) == "" and fighter.channel_kind == "bolt:wicket", "the bolt is in reach from behind")
	_steps(sim, C.KEY_TICKS - 1)
	t.check(not sim.mission.gate_open, "it takes a second")
	_steps(sim, 1)
	t.check(sim.mission.gate_open and sim.mission.braces["wicket"] == 0, "and the wicket opens without a key or a roll")
	t.check(sim.command(1, "use", {}) != "", "once")
	sim.game_master("replay", {})
	sim.brains.clear()
	fighter = _put(sim, 1, Vector3(5.5, 0, -7.6))
	fighter.face_towards(Map.WICKET_BACK)
	await t.physics_frame
	sim.command(1, "use", {})
	t.check(fighter.channel_kind != "bolt:wicket", "from the yard nobody reaches through the boards")
	_done(sim)
	t.groups_done += 1
