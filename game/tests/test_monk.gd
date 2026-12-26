extends "res://tests/test_heroes.gd"
## The monk: fists and feet, a flurry paid for once with one effect a hit, a stunning blow,
## footwork, thrown daggers, a turned blow, soft landings, rest, checkpoints and saves.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const Ailments := preload("res://sim/ailments.gd")
const Items := preload("res://core/items.gd")
const Magic := preload("res://sim/grimoire.gd")
const Predictor := preload("res://view/predictor.gd")
const HERO := 1
const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	await _sheet()
	await _limbs()
	await _flurry()
	await _open_hand()
	await _pushing()
	await _stunning()
	await _footwork()
	await _daggers()
	await _deflecting()
	await _falls()
	await _together()
	await _monk_kept()


func _pair(classes: Array = ["monk"]) -> Match:
	var sim: Match = await _party(classes)
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
	guard.hp = 44
	hero.face_towards(guard.position)
	return sim


func _hit(sim: Match, faces: Array, target := GUARD) -> Dictionary:
	sim.take_events()
	(sim.actors[HERO] as Actor).attack_ready_at = 0
	_dice(sim, faces)
	sim.command(HERO, "attack", {"target": target, "aim": sim.actors[target].eye()})
	var found := _of(sim.take_events(), "attack")
	return {} if found.is_empty() else found[0]["data"]


## Presses the flurry with these faces and lets it end. The guard is whole and on its feet.
func _series(sim: Match, faces: Array, style := "topple", target := GUARD) -> Array[Dictionary]:
	var hero: Actor = sim.actors[HERO]
	hero.style = style
	_ready_again(hero)
	sim.take_events()
	_dice(sim, faces)
	t.check(_skill(sim, HERO, 1, target) == "", "the flurry begins (%s)" % style)
	var seen := sim.take_events()
	seen.append_array(_steps(sim, C.FLURRY_GAP + 2))
	return seen


## Fist, palm, foot, both blows of a flurry and the foot at the back are one unarmed strike:
## a giant's strength and Enlarge help each of them, Magic Weapon none.
func _limbs() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var own := hero.stats
	var threes := [3, 3, 3, 3, 3, 3] # whatever is thrown, it hits this guard
	var blows := func() -> Array:
		var seen: Array = []
		hero.combo = 0
		for i in 3:
			guard.hp = guard.max_hp
			seen.append(_hit(sim, threes))
		seen.append_array(_of(_series(sim, threes, "addle"), "attack").map(func(event: Dictionary) -> Dictionary: return event["data"]))
		sim.take_events()
		_dice(sim, threes)
		sim.Reactions.strike_leaving(sim, hero, guard)
		seen.append(_of(sim.take_events(), "attack")[0]["data"])
		return seen
	guard.max_hp = 400
	guard.stats["ac"] = 1
	var plain: Array = blows.call()
	t.check(plain.map(func(blow: Dictionary) -> String: return blow["weapon"]) == ["Кулак", "Ладонь", "Нога", "Шквал: кулак", "Шквал: ладонь", "Нога вдогонку"], "six blows, each by its own name: %s" % [plain.map(func(blow: Dictionary) -> String: return blow["weapon"])])
	hero.stats = Items.fitted(own, [], {"giant": true})
	for blow: Dictionary in blows.call():
		t.check(blow["bonus"] == plain[0]["bonus"] + 1 and blow["damage_bonus"] == plain[0]["damage_bonus"] + 1, "%s: a giant's strength is one better than the monk's own quickness" % blow["weapon"])
	hero.stats = own
	Magic._hold(sim, hero, "enlarge", 2, [HERO])
	for blow: Dictionary in blows.call():
		t.check(blow.get("charms", []).size() == 1 and blow["charms"][0][0] == "Рост", "%s: grows with the monk" % blow["weapon"])
	sim.charms.clear()
	Magic._hold(sim, hero, "magic_weapon", 2, [HERO], {"left": 1})
	for blow: Dictionary in blows.call():
		t.check(blow["bonus"] == plain[0]["bonus"] and blow["damage_bonus"] == plain[0]["damage_bonus"], "%s: a hand is no weapon to enchant" % blow["weapon"])
	_done(sim)
	t.groups_done += 1


func _sheet() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(hero.max_hp == 38 and Powers.armor(sim, hero) == 17 and hero.base_speed == 6.0, "38 HP, AC 10+4+3 without armour, 40 feet a round")
	t.check([hero.poise, hero.daggers, hero.renewed, hero.style] == [5, 5, false, "topple"], "five focus points, five daggers")
	const SAVES := {"str": 3, "dex": 7, "con": 2, "int": 0, "wis": 3, "cha": -1}
	for ability: String in SAVES:
		t.check(hero.stats[ability + "_save"] == SAVES[ability], "save " + ability)
	for skill: String in ["acrobatics", "stealth", "insight", "religion", "athletics"]:
		t.check(Powers.Skills.bonus(hero.stats, skill) == {"acrobatics": 7, "stealth": 7, "insight": 6, "religion": 3, "athletics": 0}[skill], "skill " + skill)
	var first := _hit(sim, [10, 6])
	t.check(first["hit"] and first["damage"] == 10 and first["bonus"] == 7 and first["weapon"] == "Кулак" and first["move"] == "punch", "1d8+4 with a fist: %s" % [first])
	t.check(hero.attack_ready_at == sim.tick + C.MONK_INTERVAL and sim.command(HERO, "attack", {"target": GUARD}) != "", "then a pause")
	guard.hp = 44
	t.check(_hit(sim, [20, 6, 2])["damage"] == 12, "a critical hit doubles the die, not the bonus")
	t.check(_hit(sim, [2])["move"] == "kick" and _hit(sim, [2])["move"] == "punch", "fist, palm, foot, fist: the same for everybody")
	guard.hp = 44
	# AC 15 against +7: exactly eight is a hit, seven is not.
	t.check(_hit(sim, [8, 1])["hit"] and not _hit(sim, [7])["hit"], "equal to the armour hits, one below misses")
	_put(sim, GUARD, FREE + Vector3(C.REACH + 0.4 + 0.05, 0, 0))
	t.check(_hit(sim, [10, 6]).is_empty(), "an arm is no longer than a sword")
	# Fists do not cut hemp, but the dagger does.
	_put(sim, HERO, Vector3(C.ROPE_POINT.x - 1.0, 0, C.ROPE_POINT.z))
	hero.face_towards(C.ROPE_POINT)
	hero.attack_ready_at = 0
	sim.command(HERO, "attack", {"rope": true})
	t.check(sim.rope_hp == C.ROPE_HP, "a fist does the rope nothing")
	t.check(sim.command(HERO, "use", {}) == "" and hero.channel_kind == "cut", "E cuts it with a dagger")
	_done(sim)
	t.groups_done += 1


func _flurry() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	# Both miss: one point, one bonus action, two blows and never a third.
	var seen := _series(sim, [2, 3])
	var blows := _of(seen, "attack")
	t.check(hero.poise == 4 and hero.bonus_ready_at > sim.tick and blows.size() == 2 and hero.flurry.is_empty(), "one point buys two blows, whatever becomes of them")
	t.check(blows[0]["data"]["move"] == "punch" and blows[1]["data"]["move"] == "palm" and blows[0]["data"]["weapon"] == "Шквал: кулак", "a different limb each time")
	t.check(int(blows[1]["tick"]) - int(blows[0]["tick"]) == C.FLURRY_GAP, "ten ticks apart: %s" % [int(blows[1]["tick"]) - int(blows[0]["tick"])])
	t.check(_of(_steps(sim, 60), "attack").is_empty(), "nothing follows")
	t.check(_skill(sim, HERO, 1, GUARD) != "" and hero.poise == 4, "a second press costs nothing")
	# The main attack goes on beside it.
	hero.attack_ready_at = 0
	_ready_again(hero)
	_dice(sim, [2, 2, 2])
	_skill(sim, HERO, 1, GUARD)
	t.check(sim.command(HERO, "attack", {"target": GUARD}) == "", "the action stays free for an ordinary blow")
	_steps(sim, 20)
	# Nobody in reach: refused and free.
	_put(sim, GUARD, FREE + Vector3(4, 0, 0))
	_ready_again(hero)
	var before := hero.poise
	t.check(_skill(sim, HERO, 1, GUARD) == "Нет врага рядом" and hero.poise == before and hero.bonus_ready_at <= sim.tick, "no foe at arm's length, no cost")
	# The first blow kills: the second finds the other foe, or the air.
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	sim.phase = "running"
	t.check(sim.game_master("spawn", {"what": "lookout", "place": 0}) == "", "a second foe")
	sim.brains.clear() # an archer would walk off
	var other: Actor = sim.actors[sim.actors.keys().max()]
	guard.hp = 5
	_put(sim, other.id, FREE + Vector3(0.6, 0, 1.1))
	seen = _series(sim, [15, 4, 15, 4])
	blows = _of(seen, "attack")
	t.check(guard.dead and blows.size() == 2 and blows[1]["data"]["target"] == other.id, "the rest of the flurry goes to the next one")
	# Without focus the bonus action gives one plain blow.
	hero.poise = 0
	other.hp = 26
	other.prone = false
	seen = _series(sim, [15, 4, 1], "topple", other.id)
	t.check(_of(seen, "attack").size() == 1 and _of(seen, "open_hand").is_empty() and hero.poise == 0, "no focus: one blow and no technique")
	# Interrupted between the blows: the point is gone, the second blow too.
	hero.poise = 5
	_ready_again(hero)
	_dice(sim, [2, 15, 4])
	_skill(sim, HERO, 1, other.id)
	Ailments.afflict(sim, hero, "stunned", other.id, 60)
	sim.take_events()
	t.check(_of(_steps(sim, 20), "attack").is_empty() and hero.poise == 4 and hero.flurry.is_empty(), "a stunned monk does not finish")
	Ailments.cure(sim, hero, "stunned")
	# A pause between the blows changes nothing.
	_ready_again(hero)
	_dice(sim, [2, 2])
	_skill(sim, HERO, 1, other.id)
	sim.take_events()
	sim.game_master("pause", {"value": true})
	t.check(_of(_steps(sim, 30), "attack").is_empty() and not hero.flurry.is_empty(), "the second blow waits for the end of a pause")
	sim.game_master("pause", {"value": false})
	t.check(_of(_steps(sim, 20), "attack").size() == 1, "and then lands")
	_done(sim)
	t.groups_done += 1


func _open_hand() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(C.MONK_DC == 8 + 3 + 3, "DC 14")
	for i in 3:
		_skill(sim, HERO, 1, 0, Vector3.ZERO, true)
	t.check(hero.style == "topple" and hero.bonus_ready_at <= sim.tick and hero.poise == 5, "Shift+1 goes round three techniques for nothing")
	# Topple: DEX +2 against 14: 12 stands, 11 falls.
	var seen := _series(sim, [15, 1, 12, 15, 1, 11])
	var tried := _of(seen, "open_hand")
	t.check(tried.size() == 2 and tried[0]["data"]["saved"] and not tried[1]["data"]["saved"] and guard.prone, "each blow that lands asks once: 14 saves, 13 falls")
	guard.prone = false
	guard.hp = 44
	hero.poise = 5
	seen = _series(sim, [15, 1, 2, 9, 9, 1, 1])
	t.check(_of(seen, "open_hand").size() == 1 and guard.prone and _of(seen, "attack")[1]["data"]["adv"], "already down: the second blow has advantage and asks nothing")
	guard.prone = false
	guard.hp = 44
	seen = _series(sim, [2, 15, 1, 5])
	t.check(_of(seen, "open_hand").size() == 1 and guard.prone, "a miss asks nothing")
	# Addle: no save, no blows after those who leave.
	guard.prone = false
	guard.hp = 44
	guard.reaction_ready_at = 0
	seen = _series(sim, [15, 1, 2], "addle")
	t.check(guard.reaction_ready_at > sim.tick + 100 and not sim.Reactions.guards_reach(sim, guard), "an addled guard strikes nobody who leaves")
	guard.reaction_ready_at = sim.tick
	sim.guard_attacks = true
	t.check(sim.Reactions.guards_reach(sim, guard), "until its next round")
	_done(sim)
	t.groups_done += 1


func _pushing() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	# STR +3 against 14: 10 falls, 11 stands. The push waits for the last blow.
	var seen := _series(sim, [15, 1, 15, 1, 11, 10], "push")
	var tried := _of(seen, "open_hand")
	t.check(_of(seen, "attack").size() == 2 and tried.size() == 2 and tried[0]["data"]["saved"] and not tried[1]["data"]["saved"], "two hits, two tries, after both blows")
	t.check(guard.position.x > FREE.x + 1.2 + C.HAND_PUSH - 0.1 and guard.position.x < FREE.x + 1.2 + C.HAND_PUSH + 0.1, "4.5 m straight away: %.2f" % (guard.position.x - FREE.x))
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	guard.hp = 44
	seen = _series(sim, [15, 1, 2, 10], "push")
	t.check(_of(seen, "open_hand").size() == 1 and guard.position.x > FREE.x + 5.0, "the first blow landed, the second did not: still pushed")
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	guard.hp = 44
	seen = _series(sim, [2, 2], "push")
	t.check(_of(seen, "open_hand").is_empty() and guard.flat_distance(FREE) < 1.3, "both missed: nobody moves")
	# Walls stop it, and a gap in the rail does not.
	_put(sim, HERO, Vector3(C.ARENA_HALF_X - 2.2, 0, 6))
	_put(sim, GUARD, Vector3(C.ARENA_HALF_X - 1.0, 0, 6))
	hero.face_towards(guard.position)
	hero.poise = 5
	await t.physics_frame
	await t.physics_frame
	seen = _series(sim, [15, 1, 2, 1], "push")
	t.check(absf(guard.position.x) <= C.ARENA_HALF_X, "nobody is pushed through a wall: %.2f" % guard.position.x)
	_done(sim)
	t.groups_done += 1


func _stunning() -> void:
	var sim: Match = await _pair(["monk", "fighter"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var mate := _put(sim, 2, FREE + Vector3(2.4, 0, 0), FREE)
	t.check(_skill(sim, HERO, 3) == "" and hero.stunning and hero.poise == 5, "aimed: nothing is spent yet")
	t.check(_skill(sim, HERO, 3) == "" and not hero.stunning and hero.poise == 5, "and taken back for nothing")
	_skill(sim, HERO, 3)
	_hit(sim, [2])
	t.check(hero.stunning and hero.poise == 5, "a miss keeps it ready")
	# CON +1 against 14: 12 is stunned, 13 is not.
	var data := _hit(sim, [15, 1, 12])
	t.check(data["hit"] and guard.has("stunned") and hero.poise == 4 and not hero.stunning, "12+1: stunned for a point")
	t.check(not guard.can_act() and Ailments.on_attack(sim, mate, guard)[0], "it does nothing, and everybody hits it better")
	var held := _steps(sim, C.ROUND - 1)
	t.check(guard.has("stunned") and _of(held, "condition_end").is_empty(), "a tick before the end it still is")
	_steps(sim, 1)
	t.check(not guard.has("stunned"), "six seconds, no more")
	# Saved: half the speed and one attack with advantage, whoever makes it.
	hero.stun_at = 0
	guard.hp = 44
	guard.prone = false
	_skill(sim, HERO, 3)
	_hit(sim, [15, 1, 13])
	t.check(not guard.has("stunned") and guard.slow_until == sim.tick + C.ROUND and guard.shaken_until > sim.tick and hero.poise == 3, "13+1 stands, slowed and shaken")
	mate.attack_ready_at = 0
	_dice(sim, [3, 14, 1])
	sim.take_events()
	sim.command(2, "attack", {"target": GUARD})
	var blow: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(blow["adv"] and blow["face"] == 14 and guard.shaken_until == 0, "the friend's blow takes the opening")
	mate.attack_ready_at = 0
	_dice(sim, [3])
	sim.command(2, "attack", {"target": GUARD})
	t.check(not _of(sim.take_events(), "attack")[0]["data"]["adv"], "only one blow does")
	# Once a round, though it may be aimed at once.
	_skill(sim, HERO, 3)
	_hit(sim, [15, 1])
	t.check(hero.stunning and hero.poise == 3, "not twice in a round: the point waits")
	hero.stun_at = sim.tick
	_hit(sim, [15, 1, 20])
	t.check(not hero.stunning and hero.poise == 2, "on the very tick it may again")
	hero.poise = 0
	t.check(_skill(sim, HERO, 3) != "" and not hero.stunning, "no focus, no stunning")
	# The blow that kills needs no stunning.
	hero.poise = 2
	hero.stun_at = 0
	_skill(sim, HERO, 3)
	guard.hp = 1
	_hit(sim, [15, 1])
	t.check(guard.dead and hero.poise == 2, "a dead foe costs no focus")
	_done(sim)
	t.groups_done += 1


func _footwork() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	sim.guard_attacks = true
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2) == "" and hero.poise == 4 and hero.dash_until > sim.tick and hero.disengage_until > sim.tick, "a foe at arm's length: a point buys a clean exit")
	guard.reaction_ready_at = 0
	var from := hero.position
	var left := _drive(sim, HERO, Vector2(-1, 0), 30)
	t.check(_of(left, "reaction").is_empty(), "nobody strikes after it")
	t.check(hero.flat_distance(from) > 11.0, "twelve metres a second: %.1f in one" % hero.flat_distance(from))
	t.check(_skill(sim, HERO, 2) != "", "the bonus action is spent")
	hero.position = FREE + Vector3(-5, 0, 0)
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2) == "" and hero.poise == 4 and hero.disengage_until <= sim.tick + C.CUNNING_TICKS - 30, "nobody near: a dash for nothing")
	# Patient Defense.
	_put(sim, HERO, FREE)
	_ready_again(hero)
	hero.disengage_until = 0
	t.check(_skill(sim, HERO, 2, 0, Vector3.ZERO, true) == "" and hero.poise == 3 and hero.patient_until == sim.tick + C.ROUND and hero.disengage_until > sim.tick, "patience costs a point")
	hero.react = "off"
	_dice(sim, [18, 3])
	t.check(_strike(sim, guard, hero)["dis"], "blows come with disadvantage")
	_dice(sim, [2, 15])
	t.check(Powers.save(sim, hero, "dex", 14)["face"] == 15, "Dexterity saves with advantage")
	_dice(sim, [2, 15])
	t.check(Powers.save(sim, hero, "wis", 14)["face"] == 2, "no other save")
	Ailments.afflict(sim, guard, "invisible", 0, 60)
	_dice(sim, [2, 18, 1])
	t.check(_strike(sim, guard, hero)["dis"] == false, "an unseen foe is not evaded")
	Ailments.cure(sim, guard, "invisible")
	Ailments.afflict(sim, hero, "restrained", GUARD, 60)
	_dice(sim, [2, 2])
	t.check(not _strike(sim, guard, hero)["dis"], "nor does one who is held evade")
	Ailments.cure(sim, hero, "restrained")
	hero.patient_until = sim.tick + 1
	t.check(sim.Monk.evades(sim, hero), "a tick before the end")
	_steps(sim, 1)
	t.check(not sim.Monk.evades(sim, hero), "and not at the end")
	hero.poise = 0
	hero.patient_until = 0
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2, 0, Vector3.ZERO, true) == "" and hero.patient_until == 0 and hero.disengage_until > sim.tick, "without focus only the clean exit is left")
	hero.prone = true
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2) != "" and _skill(sim, HERO, 2, 0, Vector3.ZERO, true) != "", "not lying down")
	hero.prone = false
	# Uncanny Metabolism.
	hero.poise = 5
	t.check(_skill(sim, HERO, 3, 0, Vector3.ZERO, true) != "" and not hero.renewed, "nothing to gather yet: not spent")
	hero.poise = 1
	hero.hp = 20
	_dice(sim, [6])
	t.check(_skill(sim, HERO, 3, 0, Vector3.ZERO, true) == "" and hero.poise == 5 and hero.hp == 31 and hero.renewed, "all focus and 1d8+5 HP")
	hero.poise = 0
	t.check(_skill(sim, HERO, 3, 0, Vector3.ZERO, true) != "" and hero.poise == 0, "once until a long rest")
	hero.hp = 38
	sim.Rest.gives(sim)
	t.check(hero.poise == 5 and hero.renewed, "a short rest gives the focus back, not the second breath")
	_done(sim)
	t.groups_done += 1


func _daggers() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, GUARD, FREE + Vector3(5.5, 0, 0))
	_dice(sim, [10, 6])
	t.check(_skill(sim, HERO, 4, GUARD, guard.eye()) == "" and hero.daggers == 4 and guard.hp == 34, "1d8+4 to six metres")
	t.check(_of(sim.take_events(), "dagger").size() == 1 and hero.vex_until == 0, "a dagger, not a hatchet")
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	_ready_again(hero)
	_dice(sim, [15, 3])
	_skill(sim, HERO, 4, GUARD, guard.eye())
	t.check(_of(sim.take_events(), "attack")[0]["data"]["dis"], "farther with disadvantage")
	_ready_again(hero)
	t.check(_skill(sim, HERO, 4, 0, hero.eye() + Vector3(-Arms.ALL["thrown_dagger"]["far"] - 0.1, 0, 0)) != "" and hero.daggers == 3, "past eighteen it stays in the hand")
	hero.daggers = 0
	t.check(_skill(sim, HERO, 4, GUARD, guard.eye()) != "", "no daggers left")
	_done(sim)
	t.groups_done += 1


func _deflecting() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	# 8+3 = 11 against 1d10+9: a one leaves one, a two nothing.
	_dice(sim, [15, 8, 1])
	var data := _strike(sim, guard, hero)
	t.check(data["damage"] == 1 and data["deflected"] == 10 and hero.hp == 37 and hero.poise == 5, "one short: a point of damage, no answer: %s" % [data])
	_dice(sim, [15, 8])
	t.check(_strike(sim, guard, hero)["damage"] == 11, "the reaction is spent")
	hero.hp = 38
	hero.reaction_ready_at = 0
	_dice(sim, [15, 8, 2, 11, 5, 6])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	var seen := sim.take_events()
	var back: Dictionary = _of(seen, "give_back")[0]["data"]
	t.check(hero.hp == 38 and hero.poise == 4 and not back["saved"] and back["damage"] == 15 and guard.hp == 29, "stopped and given back: DEX 13 against 14, 2d8+4: %s" % [back])
	hero.reaction_ready_at = 0
	_dice(sim, [15, 8, 2, 12])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	t.check(_of(sim.take_events(), "give_back")[0]["data"]["saved"] and guard.hp == 29 and hero.poise == 3, "14 saves; the point is gone")
	# Shots go back as far as eighteen metres, blows only to an arm's length.
	_put(sim, GUARD, FREE + Vector3(0, 0, -10))
	await t.physics_frame
	hero.reaction_ready_at = 0
	_dice(sim, [15, 4, 9, 2, 1, 1])
	sim.Blows.strike(sim, guard, hero, "Болт", 1, 6, 3, true, {"type": "piercing"})
	t.check(_of(sim.take_events(), "give_back").size() == 1 and guard.hp == 23, "a bolt flies back")
	hero.reaction_ready_at = 0
	_dice(sim, [15, 4, 9, 2, 1, 1])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	t.check(_of(sim.take_events(), "give_back").is_empty(), "a long arm's blow does not")
	# Fire and light are not caught, and the modes are kept.
	hero.reaction_ready_at = 0
	_dice(sim, [15, 5])
	sim.Blows.strike(sim, guard, hero, "Луч", 1, 8, 0, true, {"type": "radiant"})
	t.check(_of(sim.take_events(), "reaction").is_empty(), "light cannot be caught")
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	hero.react = "deflect"
	hero.reaction_ready_at = 0
	_dice(sim, [15, 8, 5])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	seen = sim.take_events()
	t.check(_of(seen, "reaction").size() == 1 and _of(seen, "give_back").is_empty() and hero.poise == 2, "to save focus: only turned aside")
	for mode: String in ["attack", "off"]:
		hero.react = mode
		hero.reaction_ready_at = 0
		hero.hp = 38
		_dice(sim, [15, 8])
		t.check(_strike(sim, guard, hero)["damage"] == 11 and sim.Reactions.guards_reach(sim, hero) == (mode == "attack"), "mode %s does not touch the blow" % mode)
	hero.react = "all"
	Ailments.afflict(sim, hero, "stunned", GUARD, 60)
	_dice(sim, [15, 8, 8])
	hero.hp = 38
	t.check(_strike(sim, guard, hero)["reactions"] == 0, "stunned hands catch nothing")
	Ailments.cure(sim, hero, "stunned")
	# Someone walks away from the monk.
	hero.react = "all"
	hero.reaction_ready_at = 0
	guard.hp = 44
	guard.prone = false
	_dice(sim, [15, 4])
	sim.gm_body = GUARD
	var left := _drive(sim, GUARD, Vector2(1, 0), 30)
	t.check(_of(left, "attack").size() == 1 and _of(left, "attack")[0]["data"]["move"] == "kick", "a foot after whoever leaves")
	_done(sim)
	t.groups_done += 1


func _falls() -> void:
	var sim: Match = await _party(["monk", "rogue"], "mission")
	var hero := _put(sim, HERO, Map.ring_point(170))
	hero.falling_until = 1
	hero.position.y = -1.2
	_dice(sim, [6])
	sim._land(hero)
	var seen := sim.take_events()
	t.check(hero.hp == 38 and _of(seen, "recover")[0]["data"]["damage"] == 0 and _of(seen, "reaction").size() == 1, "a fall of one die is nothing to a monk")
	_dice(sim, [6])
	sim._land(hero)
	t.check(hero.hp == 32, "but only with a reaction to spare")
	hero.hp = 38
	hero.react = "off"
	hero.reaction_ready_at = 0
	_dice(sim, [6])
	sim._land(hero)
	t.check(hero.hp == 32, "and if it is allowed")
	var other := _put(sim, 2, Map.ring_point(175))
	_dice(sim, [6])
	sim._land(other)
	t.check(other.hp == 32, "others fall as before")
	_done(sim)
	t.groups_done += 1


## The stun opens a rogue's sneak attack, a bard's die saves a flurry, two monks do not mix.
func _together() -> void:
	var sim: Match = await _pair(["monk", "rogue", "monk", "bard"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var rogue := _put(sim, 2, FREE + Vector3(1.2, 0, 8))
	var second := _put(sim, 3, FREE + Vector3(2.4, 0, 0), FREE)
	_put(sim, 4, FREE + Vector3(-3, 0, 0))
	_skill(sim, HERO, 3)
	_hit(sim, [15, 1, 2])
	second.position = FREE + Vector3(-8, 0, 0)
	hero.position = FREE + Vector3(-9, 0, 0)
	guard.hp = 44
	await t.physics_frame
	rogue.face_towards(guard.position)
	_dice(sim, [2, 15, 3, 2, 2, 2])
	sim.take_events()
	sim.command(2, "attack", {"target": GUARD, "aim": guard.eye()})
	var shot: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(shot["adv"] and shot.has("sneak"), "a stunned foe alone in the yard is open to a sneak attack")
	_put(sim, HERO, FREE)
	_put(sim, 3, FREE + Vector3(2.4, 0, 0), FREE)
	second.stunning = false
	hero.poise = 3
	t.check(second.poise == 5 and not second.stunning and second.style == "topple", "the other monk has a focus of their own")
	second.style = "push"
	_skill(sim, 3, 3)
	t.check(second.stunning and not hero.stunning, "and an aim of their own")
	hero.bardic_until = sim.tick + 1000
	Ailments.cure(sim, guard, "stunned")
	guard.prone = false
	hero.face_towards(guard.position)
	_dice(sim, [5, 4, 1])
	hero.attack_ready_at = 0
	sim.command(HERO, "attack", {"target": GUARD})
	t.check(_of(sim.take_events(), "attack")[0]["data"]["hit"] and hero.bardic_until == 0, "a bard's die turns a miss of a fist")
	_done(sim)
	t.groups_done += 1


func _monk_kept() -> void:
	var sim: Match = await _pair(["monk", "monk"])
	var hero: Actor = sim.actors[HERO]
	_put(sim, 2, FREE + Vector3(-5, 0, 0))
	hero.renewed = true
	hero.daggers = 2
	hero.style = "push"
	hero.stunning = true
	hero.patient_until = sim.tick + 50
	_ready_again(hero)
	_dice(sim, [2, 15, 3, 2])
	_skill(sim, HERO, 1, GUARD)
	t.check(not hero.flurry.is_empty(), "a flurry is under way")
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["monk", "monk"])
	other.load_state(data)
	other.paused = false
	var twin: Actor = other.actors[HERO]
	t.check([twin.poise, twin.daggers, twin.renewed, twin.style, twin.stunning] == [4, 2, true, "push", true] and twin.base_speed == 6.0, "a saved monk is the same monk")
	other.dice.script_faces([15, 3, 2])
	other.brains.clear()
	var seen := _steps(other, C.FLURRY_GAP + 2)
	t.check(_of(seen, "attack").size() == 1 and twin.flurry.is_empty() and twin.poise == 3, "and finishes the flurry already paid for (the stun costs its own point): %s" % [twin.poise])
	for key: String in ["poise", "renewed", "style", "stunning", "daggers", "patient", "shaken"]:
		t.check(twin.state().has(key), "the players see " + key)
	# The client's own body runs at the server's speed.
	var predictor := Predictor.new()
	t.root.add_child(predictor)
	predictor.reconcile(hero.state(), sim.tick, 0)
	t.check(predictor.body.base_speed == hero.base_speed, "prediction is as fast as the monk")
	predictor.queue_free()
	other.game_master("lobby", {})
	other.game_master("start", {"scene": "mission"})
	other.brains.clear()
	var again: Actor = other.actors[HERO]
	t.check(again.poise == 5 and not again.renewed, "a new game begins with everything")
	again.poise = 2
	again.renewed = true
	other.game_master("countdown", {})
	again.poise = 0
	t.check(other.game_master("checkpoint", {}) == "", "back to the checkpoint")
	again = other.actors[HERO]
	t.check(again.poise == 2 and again.renewed and again.flurry.is_empty(), "with the focus of that moment: %s %s" % [again.poise, again.renewed])
	_done(sim)
	_done(other)
	t.groups_done += 1
