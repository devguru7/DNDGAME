extends "res://tests/test_heroes.gd"
## The barbarian: rage, resistance, reckless blows and Frenzy, the second foe under the
## axe, thrown hatchets, saves, checks, rest, checkpoints and saves to disk.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const HERO := 1


func run(tree: SceneTree) -> void:
	t = tree
	await _rage()
	await _reckless()
	await _cleave_and_hatchets()
	await _saves_and_checks()
	await _kept()
	await _shoulders()


func _blow(sim: Match, faces: Array, target := 100) -> Dictionary:
	sim.take_events()
	(sim.actors[HERO] as Actor).attack_ready_at = 0
	_dice(sim, faces)
	sim.command(HERO, "attack", {"target": target, "aim": sim.actors[target].eye()})
	var found := _of(sim.take_events(), "attack")
	return {} if found.is_empty() else found[0]["data"]


func _rage() -> void:
	var sim: Match = await _party(["barbarian", "fighter"])
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, 100, FREE + Vector3(1.2, 0, 0), FREE)
	_put(sim, 2, Vector3(-9, 0, -7))
	hero.face_towards(guard.position)
	t.check(hero.max_hp == 55 and Powers.armor(sim, hero) == 15 and hero.base_speed == 6.0, "55 HP, AC 15 without armour, 40 feet a round")
	var calm := _blow(sim, [10, 7])
	t.check(calm["hit"] and calm["damage"] == 11 and not calm.has("frenzy"), "1d12+4 when calm: %s" % [calm])
	t.check(sim.tick + C.AXE_INTERVAL == hero.attack_ready_at, "the axe is slower than a sword")
	t.check(_skill(sim, HERO, 2) == "" and hero.rages == 2 and hero.rage_until == sim.tick + C.RAGE_TICKS, "rage costs one use and a bonus action")
	t.check(_skill(sim, HERO, 2) != "" and hero.rages == 2, "the bonus action is spent: a second press costs nothing")
	guard.hp = guard.max_hp
	t.check(_blow(sim, [10, 7])["damage"] == 13, "+2 to damage with Strength")
	t.check(_blow(sim, [20, 7, 3])["damage"] == 16, "a critical hit doubles the die, not the bonuses")

	# Resistance: weapons, falls and cargo, not light or fire. It comes after everything else.
	hero.hp = hero.max_hp
	_dice(sim, [15, 8])
	var hurt := _strike(sim, guard, hero)
	t.check(hurt["damage"] == 5 and hurt["resisted"] and hero.hp == 50, "8+3 from a hammer becomes 5: %s" % [hurt])
	hero.hp = hero.max_hp
	_dice(sim, [1, 1])
	sim.Threats.area(sim, [hero], 27, 15, true, {}, "bludgeoning")
	t.check(hero.hp == 55 - 13, "a failed save against a wave: 27 becomes 13 (%d)" % hero.hp)
	hero.hp = hero.max_hp
	_dice(sim, [20, 20])
	sim.Threats.area(sim, [hero], 27, 15, true, {}, "bludgeoning")
	t.check(hero.hp == 55 - 6, "saved first, resisted after: 27, 13, 6 (%d)" % hero.hp)
	hero.hp = hero.max_hp
	_dice(sim, [1, 1])
	sim.Threats.area(sim, [hero], 27, 15, false)
	t.check(hero.hp == 55 - 27, "light and fire burn in full")

	# It ends on the tick, and an attack or the bonus action carries it on.
	hero.rage_until = sim.tick + 2
	t.check(Powers.raging(sim, hero) and _of(_steps(sim, 1), "rage_end").is_empty(), "raging a tick before the end")
	t.check(_of(_steps(sim, 1), "rage_end").size() == 1 and not Powers.raging(sim, hero), "and calm at the end")
	_ready_again(hero)
	_skill(sim, HERO, 2)
	_steps(sim, 100)
	guard.hp = guard.max_hp
	_blow(sim, [2])
	t.check(hero.rage_until == sim.tick + C.RAGE_TICKS, "even a miss keeps the rage burning")
	_ready_again(hero)
	_steps(sim, 50)
	t.check(_skill(sim, HERO, 2) == "" and hero.rages == 1 and hero.rage_until == sim.tick + C.RAGE_TICKS, "so does the bonus action, without a new use")
	hero.rage_ends = sim.tick + 40
	_blow(sim, [2])
	t.check(hero.rage_until == sim.tick + 40, "never beyond ten minutes")
	hero.hp = 3
	_dice(sim, [15, 8])
	hero.rage_until = 0
	_strike(sim, guard, hero)
	t.check(hero.hp == 0 and hero.rage_until == 0, "a fallen barbarian rages no more")
	_done(sim)
	t.groups_done += 1


func _reckless() -> void:
	var sim: Match = await _party(["barbarian"])
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, 100, FREE + Vector3(1.2, 0, 0), FREE)
	hero.face_towards(guard.position)
	t.check(_skill(sim, HERO, 3) == "" and hero.reckless and hero.reckless_until == 0, "a choice alone opens nobody")
	_dice(sim, [5])
	t.check(not _strike(sim, guard, hero)["adv"], "no advantage against the barbarian before the blow")
	var blow := _blow(sim, [3, 12, 7])
	t.check(blow["adv"] and blow["face"] == 12 and not blow.has("frenzy"), "two dice, the better one; Frenzy needs a rage")
	_dice(sim, [2, 14, 4])
	t.check(_strike(sim, guard, hero)["adv"], "now the guard has advantage too")
	_skill(sim, HERO, 3)
	t.check(not hero.reckless and hero.reckless_until > sim.tick, "changing one's mind closes nothing until the round is over")
	_steps(sim, C.RECKLESS_TICKS)
	sim.actors[100].windup_until = 0
	_dice(sim, [5])
	t.check(not _strike(sim, guard, hero)["adv"], "a round later it is over")
	# Frenzy: raging and reckless, the first foe hit in a round.
	_skill(sim, HERO, 3)
	_skill(sim, HERO, 2)
	guard.hp = guard.max_hp
	var wild := _blow(sim, [12, 3, 7, 5, 6])
	t.check(wild.get("frenzy", []).size() == 2 and wild["damage"] == 7 + 4 + 2 + 11, "Frenzy adds 2d6: %s" % [wild])
	guard.hp = guard.max_hp
	t.check(not _blow(sim, [12, 3, 7]).has("frenzy"), "once a round")
	hero.frenzy_at = 0
	guard.hp = guard.max_hp
	t.check(_blow(sim, [20, 3, 7, 7, 1, 1, 1, 1]).get("frenzy", []).size() == 4, "a critical hit doubles its dice")
	# Shot from afar with advantage and disadvantage: they cancel out.
	hero.reaction_ready_at = 0
	_put(sim, 100, FREE + Vector3(8, 0, 0), FREE)
	hero.attack_ready_at = 0
	_dice(sim, [4, 19])
	sim.take_events()
	t.check(_skill(sim, HERO, 4, 100, guard.eye()) == "", "a hatchet flies past its normal range")
	var throw: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(throw["adv"] and throw["dis"] and throw["face"] == 4, "one die: %s" % [throw])
	_done(sim)
	t.groups_done += 1


func _cleave_and_hatchets() -> void:
	var sim: Match = await _party(["barbarian"], "mission")
	sim.game_master("courtyard", {})
	sim.brains.clear()
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, 100, FREE + Vector3(1.2, 0, 0.3), FREE)
	var second := _put(sim, 101, FREE + Vector3(1.2, 0, -0.7), FREE)
	hero.face_towards(guard.position)
	_dice(sim, [10, 7, 11, 9])
	hero.attack_ready_at = 0
	sim.take_events()
	sim.command(HERO, "attack", {"target": 100, "aim": guard.eye()})
	var blows := _of(sim.take_events(), "attack")
	t.check(blows.size() == 2 and blows[1]["data"]["target"] == 101 and blows[1]["data"]["damage"] == 9 and second.hp == 26 - 9, "the axe goes on into a second foe, without the arm's +4: %s" % [blows.size()])
	_dice(sim, [10, 7])
	hero.attack_ready_at = 0
	sim.command(HERO, "attack", {"target": 100, "aim": guard.eye()})
	t.check(_of(sim.take_events(), "attack").size() == 1, "once a round")
	hero.cleave_at = 0
	_dice(sim, [2])
	hero.attack_ready_at = 0
	sim.command(HERO, "attack", {"target": 100, "aim": guard.eye()})
	t.check(_of(sim.take_events(), "attack").size() == 1, "never after a miss")
	_put(sim, 101, FREE + Vector3(-1.2, 0, 0), FREE)
	guard.hp = guard.max_hp
	_dice(sim, [10, 7])
	hero.attack_ready_at = 0
	sim.command(HERO, "attack", {"target": 100, "aim": guard.eye()})
	t.check(_of(sim.take_events(), "attack").size() == 1, "a foe on the other side is not beside the first")

	# Hatchets: four of them, the first to fly near a foe is thrown badly.
	_put(sim, 101, Vector3(8, 0, -8))
	_put(sim, 100, FREE + Vector3(4, 0, 0), FREE)
	guard.hp = guard.max_hp
	hero.attack_ready_at = 0
	_dice(sim, [9, 3])
	t.check(_skill(sim, HERO, 4, 100, guard.eye()) == "" and hero.hatchets == 3 and guard.hp == guard.max_hp - 7, "1d6+4 from four metres (%d)" % guard.hp)
	t.check(_skill(sim, HERO, 4, 100, guard.eye()) != "" and hero.hatchets == 3, "a hatchet needs the main action")
	hero.attack_ready_at = 0
	t.check(_skill(sim, HERO, 4, 0, hero.position + Vector3(19, 1, 0)) != "" and hero.hatchets == 3, "19 m is too far and costs nothing")
	hero.hatchets = 0
	t.check(_skill(sim, HERO, 4, 100, guard.eye()) != "", "none left")
	# The rope: the axe is a slashing blade.
	_put(sim, HERO, C.ROPE_POINT + Vector3(-1.0, 0, 0), C.ROPE_POINT)
	hero.attack_ready_at = 0
	_dice(sim, [10, 7])
	sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": C.ROPE_POINT})
	t.check(sim.cargo == "released", "the axe cuts the rope")
	_done(sim)
	t.groups_done += 1


func _saves_and_checks() -> void:
	var sim: Match = await _party(["barbarian", "fighter"])
	var hero := _put(sim, HERO, FREE)
	_dice(sim, [3, 15])
	var roll := Powers.save(sim, hero, "dex", 15)
	t.check(roll["saved"] and roll["face"] == 15, "Danger Sense: the better of two dice")
	_dice(sim, [3, 15])
	t.check(not Powers.save(sim, hero, "str", 15)["saved"], "one die for Strength when calm")
	_dice(sim, [3, 15])
	t.check(not Powers.save(sim, hero, "con", 15)["saved"], "and for Constitution always")
	hero.rage_until = sim.tick + 100
	_dice(sim, [3, 15])
	t.check(Powers.save(sim, hero, "str", 15)["saved"], "rage helps Strength")
	_dice(sim, [3, 15])
	var strong := Powers.check(sim, hero, "athletics", 15)
	t.check(strong["success"] and strong["bonus"] == 7, "and Strength checks")
	_dice(sim, [3, 11])
	var primal := Powers.check(sim, hero, "stealth", 15)
	t.check(primal["success"] and primal["bonus"] == 4, "Primal Knowledge: Stealth with Strength: %s" % [primal])
	hero.rage_until = 0
	_dice(sim, [11, 19])
	t.check(Powers.check(sim, hero, "stealth", 15)["bonus"] == 2, "Dexterity again when calm")
	_dice(sim, [3, 15])
	t.check(not Powers.save(sim, sim.actors[2], "dex", 15)["saved"], "a fighter has no Danger Sense")
	# A foe that walks away is struck with the axe, once.
	var guard := _put(sim, 100, FREE + Vector3(1.2, 0, 0))
	_put(sim, 2, Vector3(-9, 0, -7))
	sim.gm_body = 100
	hero.face_towards(guard.position)
	hero.reckless = true
	_dice(sim, [12, 7])
	sim.set_input(100, Vector2(1, 0), -PI / 2, false)
	var strikes := _of(_steps(sim, 8), "attack")
	t.check(strikes.size() == 1 and strikes[0]["data"]["actor"] == HERO and hero.reckless_until == 0, "a strike after a leaving foe does not open the barbarian")
	hero.react = "off"
	hero.reaction_ready_at = 0
	_put(sim, 100, FREE + Vector3(1.2, 0, 0))
	sim.set_input(100, Vector2(1, 0), -PI / 2, false)
	t.check(_of(_steps(sim, 8), "attack").is_empty(), "nothing when the reaction is off")
	_done(sim)
	t.groups_done += 1


func _kept() -> void:
	var sim: Match = await _party(["barbarian"])
	var hero: Actor = sim.actors[HERO]
	_skill(sim, HERO, 2)
	hero.hatchets = 1
	hero.reckless = true
	hero.reckless_until = sim.tick + 50
	hero.frenzy_at = sim.tick + 70
	var left := hero.rage_until - sim.tick
	var saved: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["barbarian"])
	other.load_state(saved)
	var twin: Actor = other.actors[HERO]
	t.check(twin.rages == 2 and twin.rage_until - other.tick == left and twin.hatchets == 1 and twin.reckless and twin.frenzy_at - other.tick == 70, "a save keeps the rage, its time and the hatchets")
	hero.hp = 20
	_dice(sim, [12, 12, 12, 12, 12])
	sim.Rest.gives(sim)
	t.check(hero.rages == 3 and hero.hatchets == 4 and hero.hp > 20, "a short rest gives one rage back")
	for key: String in ["rages", "rage", "reckless", "reckless_until", "hatchets"]:
		t.check(hero.state().has(key), "the players see " + key)
	_done(sim)
	_done(other)
	t.groups_done += 1


## Two of the fastest heroes caught inside one another, as it happened in a mission, are
## parted without a jump: never further in a tick than the run itself.
func _shoulders() -> void:
	var sim: Match = await _party(["barbarian", "barbarian"])
	var first: Actor = sim.actors[1]
	var second: Actor = sim.actors[2]
	var limit := first.base_speed * C.RUN_SPEED / C.WALK_SPEED / C.TPS + 0.011
	var longest := 0.0
	var parted := true
	for i in 24: # one beside the other at every angle
		var side := Vector3(0.648, 0, 0).rotated(Vector3.UP, TAU * i / 24.0)
		_put(sim, 1, FREE)
		_put(sim, 2, FREE + side)
		await t.physics_frame
		await t.physics_frame
		for j in 6:
			var was := [first.position, second.position]
			sim.set_input(1, Vector2(0.4156, 0.9095), 0.0, true)
			sim.set_input(2, Vector2(-0.016, 0.9999), 0.0, true)
			sim.step()
			longest = maxf(longest, maxf(first.flat_distance(was[0]), second.flat_distance(was[1])))
			await t.physics_frame
		parted = parted and first.flat_distance(second.position) >= 0.7
	t.check(longest > 0.2 and longest <= limit, "no step longer than a run: %.3f of %.3f" % [longest, limit])
	t.check(parted, "and they do come apart")
	_done(sim)
	t.groups_done += 1
