extends "res://tests/test_heroes.gd"
## The rules added after stage E: partial cover, grips and holds, Tactical Mind, Cunning
## Strike, Channel Divinity, Magic Missile, potions, rest, the guard's keys, foes placed
## before a free fight.

const Cover := preload("res://core/cover.gd")
const Save := preload("res://sim/save.gd")


func run(tree: SceneTree) -> void:
	t = tree
	await _cover()
	await _grip_and_hold()
	await _tactical_mind()
	await _tricks()
	await _spells()
	await _rest_and_keys()
	await _placing()


func _attack(sim: Match, source: int, target: int) -> Dictionary:
	sim.take_events()
	(sim.actors[source] as Actor).attack_ready_at = 0
	(sim.actors[source] as Actor).vex_until = 0 # no advantage left from the last hit
	var reason := sim.command(source, "attack", {"target": target, "aim": sim.actors[target].eye()})
	var found := _of(sim.take_events(), "attack")
	return {"reason": reason} if found.is_empty() else found[0]["data"]


func _cover() -> void:
	var sim := await _party(["rogue", "fighter", "wizard"])
	var guard: Actor = _put(sim, 100, Vector3(-5.0, 0, 0.5))
	_put(sim, 2, Vector3(8, 0, 6))
	_put(sim, 3, Vector3(8, 0, 8))
	_put(sim, 1, Vector3(-5.0, 0, 8.0), guard.position)
	_dice(sim, [9])
	var open := _attack(sim, 1, 100)
	t.check(open.get("cover", -1) == 0 and open["ac"] == 15 and open["hit"], "no cover in the open: %s" % [open])
	# The crate between them hides everything below the shoulders.
	_put(sim, 1, Vector3(1.0, 0, 0.5), guard.position)
	_dice(sim, [9])
	var behind := _attack(sim, 1, 100)
	t.check(behind.get("cover", -1) == 5 and behind["ac"] == 20 and not behind["hit"], "a crate is three quarters cover: 9+7 misses 20: %s" % [behind])
	_dice(sim, [13, 3])
	t.check(_attack(sim, 1, 100)["hit"], "13+7 hits 20")
	# Someone in the line of a shot counts as half cover; a blade does not care.
	guard.hp = guard.max_hp
	_put(sim, 100, Vector3(6, 0, 6), Vector3(0, 0, 6))
	_put(sim, 1, Vector3(-2, 0, 6), Vector3(6, 0, 6))
	_put(sim, 2, Vector3(2, 0, 6), Vector3(6, 0, 6))
	_dice(sim, [9])
	var past := _attack(sim, 1, 100)
	t.check(past.get("cover", -1) == 2 and not past["hit"], "a friend in the way: 9+7 misses 17: %s" % [past])
	sim.actors[2].prone = true
	_dice(sim, [9, 4])
	t.check(_attack(sim, 1, 100).get("cover", -1) == 0, "a friend lying down is not in the way")
	sim.actors[2].prone = false
	# Behind the crate the blast is easier to dodge.
	var space := sim.get_world_3d().direct_space_state
	var center := Vector3(-1.6, 0.4, 0.5)
	var hidden := Cover.behind(space, center, Vector3(-5.0, 0, 2.2))
	guard.hp = guard.max_hp
	_put(sim, 100, Vector3(-5.0, 0, 2.2))
	_put(sim, 3, Vector3(4, 0, 0.5), center)
	_dice(sim, [1, 1, 1, 1, 1, 1, 1, 1, 10])
	sim.take_events()
	_skill(sim, 3, 1, 0, center + Vector3(-0.1, 0, 0))
	var blasts := _of(sim.take_events(), "blast")
	t.check(not blasts.is_empty(), "the fireball bursts by the crate")
	if not blasts.is_empty() and not blasts[0]["data"]["victims"].is_empty():
		var victim: Dictionary = blasts[0]["data"]["victims"][0]
		t.check(victim["bonus"] >= 2 and victim["bonus"] - 2 in [0, 2, 5], "cover adds to the save: +%d (seen %d)" % [victim["bonus"], hidden])
	_done(sim)
	t.groups_done += 1


func _grip_and_hold() -> void:
	var sim := await _party(["fighter", "wizard"])
	var fighter: Actor = _put(sim, 1, FREE, Vector3(5, 0, 6))
	var guard: Actor = _put(sim, 100, FREE + Vector3(1.2, 0, 0), FREE)
	_put(sim, 2, Vector3(-8, 0, 6))
	t.check(_skill(sim, 1, 4, 100) != "", "a shield leaves no hand to grab with")
	t.check(_skill(sim, 1, 6) == "" and Powers.armor(sim, fighter) == 16, "both hands on the sword: AC 16")
	t.check(fighter.attack_ready_at == sim.tick + C.SWORD_INTERVAL, "stowing the shield takes an action")
	_dice(sim, [15, 10])
	var heavy := _attack(sim, 1, 100)
	t.check(heavy["sides"] == 10 and heavy["damage"] == 14, "the sword rolls 1d10")
	sim.guard_attacks = true
	guard.hp = guard.max_hp
	_ready_again(fighter)
	_dice(sim, [12])
	t.check(_skill(sim, 1, 4, 100) == "" and fighter.grappling == 0, "12+3 slips out of DC 15")
	_ready_again(fighter)
	_dice(sim, [11])
	t.check(_skill(sim, 1, 4, 100) == "" and fighter.grappling == 100 and guard.grappled_by == 1, "11+3 is held")
	_dice(sim, [15, 5])
	t.check(_attack(sim, 1, 100)["sides"] == 8, "one hand holds, the other strikes: 1d8")
	for hands: Array in [["two", 100, 8], ["two", 0, 10], ["", 0, 8]]: # a blow at whoever leaves is the same blow
		guard.hp = guard.max_hp
		fighter.grip = hands[0]
		fighter.grappling = hands[1]
		_dice(sim, [15, 5])
		sim.take_events()
		sim.Reactions.strike_leaving(sim, fighter, guard)
		t.check(_of(sim.take_events(), "attack")[0]["data"]["sides"] == hands[2], "at the back, grip \"%s\", holding %d: 1d%d" % hands)
	fighter.grip = "two"
	fighter.grappling = 100
	fighter.reaction_ready_at = 0
	guard.sapped_until = 0
	guard.hp = guard.max_hp
	var gm := guard.position
	sim.gm_body = 100
	_drive(sim, 100, Vector2(1, 0), 20)
	t.check(guard.position.distance_to(gm) < 0.05, "the held one does not walk away")
	var start := fighter.position
	guard.escape_at = sim.tick + 1000
	var events := _drive(sim, 1, Vector2(-1, 0), 30)
	t.check(absf(start.distance_to(fighter.position) - C.WALK_SPEED * 0.5) < 0.15, "dragging is slow: %.2f m in a second" % start.distance_to(fighter.position))
	t.check(fighter.grappling == 100 and guard.flat_distance(fighter.position) < 1.5 and _of(events, "attack").is_empty(), "the foe comes along and nobody strikes in passing")
	# Attacks on anyone else suffer.
	_put(sim, 2, guard.position + Vector3(0, 0, 1.2))
	guard.sapped_until = 0
	sim.take_events()
	_dice(sim, [19, 2])
	sim.Blows.strike(sim, guard, sim.actors[2], "Удар стража", 1, 8, 3, false)
	t.check(_of(sim.take_events(), "attack")[0]["data"]["dis"], "a held foe strikes others with disadvantage")
	guard.escape_at = sim.tick + 1
	_dice(sim, [11])
	var tries := _of(_steps(sim, 2), "escape")
	t.check(tries.size() == 1 and not tries[0]["data"]["success"] and guard.attack_ready_at >= sim.tick + 60, "a failed escape costs its action")
	guard.escape_at = sim.tick + 1
	_dice(sim, [12])
	_steps(sim, 2)
	t.check(fighter.grappling == 0 and guard.grappled_by == 0, "12+3 breaks free")
	# The hold ends by itself when the hero falls, and by the hero's will.
	for how: String in ["down", "choice", "dodge"]:
		guard.hp = guard.max_hp
		_put(sim, 100, fighter.position + Vector3(1.2, 0, 0))
		_ready_again(fighter)
		_dice(sim, [2])
		_skill(sim, 1, 4, 100)
		t.check(guard.grappled_by == 1, "held again")
		guard.escape_at = sim.tick + 1000
		match how:
			"down":
				fighter.fall_out()
			"choice":
				_skill(sim, 1, 4, 0)
			"dodge":
				fighter.dodge_ready_at = 0
				sim.command(1, "dodge", {"dir": Vector2(-1, 0)})
		_steps(sim, 2)
		t.check(fighter.grappling == 0 and guard.grappled_by == 0, "let go: " + how)
		_steps(sim, 12)
		fighter.prone = false
		fighter.grip = "two"
	# No shield, no protection.
	fighter.reaction_ready_at = 0
	_put(sim, 2, fighter.position + Vector3(0, 0, 1.0))
	t.check(not sim.Reactions.protect(sim, guard, sim.actors[2]), "protecting needs the shield")
	_ready_again(fighter)
	_skill(sim, 1, 6)
	t.check(fighter.grip == "" and sim.Reactions.protect(sim, guard, sim.actors[2]), "with the shield back it works")
	_done(sim)
	t.groups_done += 1


func _tactical_mind() -> void:
	var sim := await _party(["fighter"])
	var fighter: Actor = _put(sim, 1, C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-1.0, 0, 0.4))
	_put(sim, 100, Vector3(9, 0, 6))
	_dice(sim, [8, 4])
	sim.command(1, "break", {})
	t.check(sim.cargo == "intact" and fighter.winds == 3, "8+7+4 still fails and costs nothing")
	_ready_again(fighter)
	_dice(sim, [2])
	sim.command(1, "break", {})
	t.check(sim.dice._queue.is_empty() and fighter.winds == 3, "a hopeless failure rolls nothing")
	_ready_again(fighter)
	_dice(sim, [8, 5])
	sim.command(1, "break", {})
	t.check(sim.cargo == "released" and fighter.winds == 2, "8+7+5 makes 20 and spends a breath")
	_done(sim)
	t.groups_done += 1


func _tricks() -> void:
	var sim := await _party(["rogue", "fighter"])
	var rogue: Actor = _put(sim, 1, Vector3(-4, 0, 6), Vector3(5, 0, 6))
	var guard: Actor = _put(sim, 100, Vector3(3, 0, 6))
	_put(sim, 2, Vector3(4.2, 0, 6), Vector3(3, 0, 6))
	var seen: Array = []
	for i in 4:
		_skill(sim, 1, 4)
		seen.append(rogue.trick)
	t.check(seen == ["trip", "withdraw", "poison", ""], "the key goes round: %s" % [seen])
	for trick: Array in [["", 3], ["trip", 2], ["withdraw", 2], ["poison", 2]]:
		guard.hp = 200
		guard.max_hp = 200
		guard.prone = false
		rogue.trick = trick[0]
		rogue.sneak_ready_at = 0
		rogue.vex_until = 0
		_dice(sim, [12, 3] + [4, 4, 4].slice(0, trick[1]) + [5])
		var hit := _attack(sim, 1, 100)
		t.check(hit["sneak"].size() == trick[1] and hit["damage"] == 7 + 4 * int(trick[1]), "%s: %d sneak dice" % trick)
		match str(trick[0]):
			"trip":
				t.check(guard.prone, "5+2 falls")
				guard.prone = false
			"withdraw":
				t.check(rogue.disengage_until > sim.tick, "the rogue slips away unpunished")
			"poison":
				t.check(guard.has("poisoned"), "5+1 is poisoned")
				sim.take_events()
				sim.Blows.strike(sim, guard, sim.actors[2], "Удар стража", 1, 8, 3, false)
				t.check(_of(sim.take_events(), "attack")[0]["data"]["dis"], "poison spoils its blows")
				guard.ailments[0]["next"] = sim.tick + 1
				_dice(sim, [14])
				_steps(sim, 1)
				t.check(not guard.has("poisoned"), "14+1 shakes it off")
	rogue.trick = "trip"
	rogue.sneak_ready_at = 0
	_dice(sim, [20, 3, 3, 1, 1, 1, 1, 19])
	t.check(_attack(sim, 1, 100)["sneak"].size() == 4, "a critical hit doubles the dice that are left")
	_done(sim)
	t.groups_done += 1


func _spells() -> void:
	var sim := await _party(["wizard", "priest", "fighter"])
	var wizard: Actor = _put(sim, 1, Vector3(-4, 0, 6), Vector3(5, 0, 6))
	var priest: Actor = _put(sim, 2, Vector3(-3, 0, 7), Vector3(5, 0, 6))
	var fighter: Actor = _put(sim, 3, Vector3(-3, 0, 5))
	var guard: Actor = _put(sim, 100, Vector3(3, 0, 6))
	_dice(sim, [1, 2, 4])
	t.check(_skill(sim, 1, 4, 100) == "" and guard.hp == 44 - 10 and wizard.slots == [3, 3, 2], "three darts: 1+2+4+3 = 10")
	t.check(_skill(sim, 1, 4, 100) != "", "not twice in a row")
	_ready_again(wizard)
	_dice(sim, [1, 1, 1, 1, 1])
	t.check(_skill(sim, 1, 4, 100, Vector3.ZERO, true) == "" and guard.hp == 34 - 10 and wizard.slots == [3, 3, 1], "a third circle slot throws five")
	_put(sim, 100, Vector3(-5.0, 0, -2.0))
	_put(sim, 1, Vector3(9, 0, 8.5))
	_ready_again(wizard)
	t.check(_skill(sim, 1, 4, 0) != "" and wizard.slots == [3, 3, 1], "no target, no slot")

	guard.hp = 44
	_put(sim, 100, Vector3(3, 0, 6))
	_dice(sim, [5, 13])
	t.check(_skill(sim, 2, 4, 100) == "" and guard.hp == 35 and priest.sparks == 1, "the spark burns for 5+4 on a failed save")
	_ready_again(priest)
	_dice(sim, [5, 14])
	t.check(_skill(sim, 2, 4, 100) == "" and guard.hp == 31, "14+1 halves it: 4")
	_ready_again(priest)
	t.check(_skill(sim, 2, 4, 100) != "" and guard.hp == 31, "two charges, no more")
	priest.sparks = 1
	fighter.hp = 10
	_dice(sim, [8])
	t.check(_skill(sim, 2, 4, 3) == "" and fighter.hp == 22, "or mends a friend: 8+4")

	# Potions: a bonus action, also poured into someone on the floor.
	wizard.hp = 5
	_ready_again(wizard)
	_dice(sim, [2, 3])
	t.check(_skill(sim, 1, 5) == "" and wizard.hp == 12 and wizard.potions == 1 and wizard.bonus_ready_at > sim.tick, "2d4+2 for a bonus action")
	fighter.hp = 0
	fighter.dying = true
	fighter.fall_out()
	_put(sim, 2, fighter.position + Vector3(1, 0, 0))
	_ready_again(priest)
	_dice(sim, [1, 1])
	t.check(_skill(sim, 2, 5, 3) == "" and fighter.hp == 4 and not fighter.dying, "a potion brings a friend back")
	priest.potions = 0
	_ready_again(priest)
	priest.hp = 3
	t.check(_skill(sim, 2, 5) != "" and priest.hp == 3, "no potion left")
	_done(sim)
	t.groups_done += 1


func _rest_and_keys() -> void:
	var sim := await _party(["fighter", "wizard", "priest"], "mission")
	var fighter: Actor = sim.actors[1]
	var wizard: Actor = sim.actors[2]
	_put(sim, 100, Vector3(-9, 0, 0), Vector3(-20, 0, 0))
	fighter.hp = 20
	fighter.winds = 0
	fighter.surges = 0
	wizard.slots = [0, 2, 0]
	sim.actors[3].sparks = 0
	t.check(sim.game_master("rest", {}) != "" and fighter.hp == 20, "no rest in sight of a foe")
	_put(sim, 100, Vector3(9, 0, 7))
	_put(sim, 101, Vector3(9, 0, -7))
	_dice(sim, [10, 10, 10])
	t.check(sim.game_master("rest", {}) == "" and fighter.hp == 49 and fighter.hit_dice == 2, "13 a die, three dice: %d, left %d" % [fighter.hp, fighter.hit_dice])
	t.check(fighter.winds == 1 and fighter.surges == 1 and sim.actors[3].sparks == 1, "breath, surge and one prayer come back")
	t.check(wizard.slots == [0, 2, 1] and wizard.recovered, "Arcane Recovery returns three circles: %s" % [wizard.slots])
	wizard.slots = [0, 2, 0]
	sim.game_master("rest", {})
	t.check(wizard.slots == [0, 2, 0], "only once")

	var guard: Actor = sim.actors[100]
	_put(sim, 1, guard.position + Vector3(-1.2, 0, 0))
	t.check(sim.command(1, "use", {}) != "" and not sim.mission.lock_key, "a living guard keeps his keys")
	guard.set_dead()
	t.check(sim.command(1, "use", {}) == "" and sim.mission.lock_key, "a fallen one does not")
	_put(sim, 1, Map.BRACES["wicket"]["point"] + Vector3(0, 0, 1.0))
	sim.dice._queue.clear()
	sim.command(1, "use", {})
	var opened := _steps(sim, C.KEY_TICKS + 1)
	t.check(sim.mission.gate_open and _of(opened, "check").is_empty(), "the key opens the wicket in a second, no roll")
	var file := Save.capture(sim)
	sim.mission.lock_key = false
	fighter.potions = 0
	sim.load_state(file)
	t.check(sim.mission.lock_key and sim.actors[1].potions == 2 and sim.actors[1].hit_dice == 2 and sim.actors[2].recovered, "a save remembers it all")
	sim.paused = false
	sim.actors[1].grip = "two"
	sim.actors[1].potions = 1
	sim.game_master("countdown", {})
	t.check(sim.game_master("rest", {}) != "", "no rest under the bell")
	sim.actors[1].potions = 0
	sim.mission.lock_key = false
	sim.game_master("checkpoint", {})
	t.check(sim.mission.lock_key and sim.actors[1].grip == "two" and sim.actors[1].potions == 1, "so does the checkpoint")
	_done(sim)
	t.groups_done += 1


func _placing() -> void:
	var sim := await _party(["fighter"])
	sim.game_master("lobby", {})
	t.check(sim.game_master("spawn", {"what": "guard", "place": 1}) == "" and sim.actors.has(110), "a guard waits before the start")
	t.check(sim.game_master("spawn", {"what": "lookout", "place": -2, "at": Vector3(8, 3, -2)}) == "" and sim.actors[111].position == Vector3(8, 0, -2), "or stands where the master points")
	for bad: Vector3 in [Vector3(-3, 0, 0.5), Vector3(0, 0, 12), Vector3(-20, 0, 0), Vector3.INF, C.SPAWN_FIGHTER + Vector3(1, 0, 0), Vector3(8, 0, -2)]:
		t.check(sim.game_master("spawn", {"what": "guard", "place": -2, "at": bad}) != "" and sim.actors.size() == 4, "not at %s" % [bad])
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.actors[100].set_dead()
	_steps(sim, 2)
	t.check(sim.phase == "running", "the fight lasts while the others stand")
	var file := Save.capture(sim)
	sim.game_master("replay", {})
	t.check(sim.actors.has(110) and sim.actors.has(111) and not sim.actors[110].dead, "a replay brings them back")
	sim.load_state(file)
	sim.paused = false
	sim.brains.clear()
	t.check(sim.placed.size() == 2, "a save keeps the arrangement")
	sim.actors[110].set_dead()
	sim.actors[111].capture()
	_steps(sim, 2)
	t.check(sim.phase == "ended" and sim.result == "victory", "all of them out: victory")
	# Help the master sends in the middle of a fight is a foe like any other.
	sim.game_master("replay", {})
	sim.brains.clear()
	t.check(sim.game_master("spawn", {"what": "lookout", "place": 0}) == "" and sim.actors.has(112), "help arrives during the fight")
	for id: int in [100, 110, 111]:
		sim.actors[id].set_dead()
	_steps(sim, 2)
	t.check(sim.phase == "running", "and the fight is not won over its head")
	sim.actors[112].set_dead()
	_steps(sim, 2)
	t.check(sim.phase == "ended" and sim.result == "victory", "it is won with the last of them")
	sim.game_master("lobby", {})
	t.check(sim.game_master("clear", {}) == "" and sim.actors.size() == 2 and sim.placed.is_empty(), "the master clears the yard")
	sim.game_master("spawn", {"what": "guard", "place": 1})
	sim.game_master("start", {"scene": "mission"})
	t.check(not sim.actors.has(110), "the mission has its own cast")
	_done(sim)
	t.groups_done += 1
