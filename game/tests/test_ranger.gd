extends "res://tests/test_heroes.gd"
## The ranger: a mark that goes from prey to prey, a bow and two blades chosen by distance,
## the hunter's own tricks, vines, thorns, silence, tracks, and a hound that knows three words.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const Ailments := preload("res://sim/ailments.gd")
const Ranger := preload("res://sim/ranger.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")
const HERO := 1
const GUARD := 100
const LOOKOUT := 101
const HOUND := 51


func run(tree: SceneTree) -> void:
	t = tree
	await _sheet()
	await _bow()
	await _blades()
	await _mark()
	await _mark_moves()
	await _prey()
	await _vines()
	await _thorns()
	await _march()
	await _tracks()
	await _hound_words()
	await _hound_hunts()
	await _hound_way()
	await _hound_hurt()
	await _together()
	await _ranger_kept()


## The hound is told to stay far away unless a test is about it.
func _pair(classes: Array = ["ranger"], away := 1.2) -> Match:
	var sim: Match = await _party(classes)
	sim.minds.clear()
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(away, 0, 0), FREE)
	guard.max_hp = 200
	guard.hp = 200
	if sim.actors.has(HOUND):
		_put(sim, HOUND, FREE + Vector3(-9, 0, 1))
	hero.face_towards(guard.position)
	return sim


## A second foe in the courtyard.
func _second(sim: Match, at: Vector3, kind := "lookout") -> Actor:
	var foe: Actor = sim._spawn_monster(LOOKOUT, kind, at, FREE)
	sim.brains.erase(LOOKOUT)
	foe.position = at
	foe.max_hp = 200
	foe.hp = 200
	return foe


func _hit(sim: Match, faces: Array, target := GUARD, who := HERO) -> Dictionary:
	sim.take_events()
	(sim.actors[who] as Actor).attack_ready_at = 0
	sim.actors[target].sapped_until = 0
	_dice(sim, faces)
	sim.command(who, "attack", {"target": target, "aim": sim.actors[target].eye()})
	var found := _of(sim.take_events(), "attack")
	return {} if found.is_empty() else found[0]["data"]


func _sheet() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	t.check(hero.hp == 44 and Powers.armor(sim, hero) == 16 and hero.slots == [4, 2, 0], "studded leather and quick feet; slots of the first two circles")
	t.check(hero.marks == 2 and hero.arrows == Stocks.full("ranger", "arrows") and hero.weapon == "bow" and hero.prey == "colossus" and not hero.snaring, "two free marks, a full quiver, the bow in hand")
	t.check(Skills.bonus(C.HEROES["ranger"], "survival") == 9 and Skills.bonus(C.HEROES["ranger"], "stealth") == 7 and Skills.bonus(C.HEROES["ranger"], "perception") == 6, "an expert of the wild")
	var hound: Actor = sim.actors[HOUND]
	t.check(hound.kind == "hound" and hound.owner_id == HERO and hound.hp == 5 and hound.stats["ac"] == 12 and not hound.is_hero() and not hound.is_foe(), "a mastiff from the book comes along")
	t.check(hound.collision_layer == 0 and hound.order == "heel" and hound.stats["name"] == "Искра", "it blocks nobody's way and has a name")
	t.check(_skill(sim, HERO, 5) != "" and _skill(sim, HERO, 0) != "", "nothing else answers")
	_done(sim)
	t.groups_done += 1


func _bow() -> void:
	var sim: Match = await _pair(["ranger"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var shot := _hit(sim, [6, 5])
	t.check(shot["hit"] and shot["weapon"] == "Длинный лук" and shot["bonus"] == 9 and shot["damage"] == 9, "6 + 9 is exactly the armour class, 1d8+4: %s" % [shot])
	t.check(hero.arrows == Stocks.full("ranger", "arrows") - 1 and hero.weapon == "bow" and hero.attack_ready_at == sim.tick + C.RANGER_INTERVAL, "one arrow, twice in a round and more")
	# The mastery: slower for a round, and only by one step.
	t.check(guard.lamed_until == sim.tick + C.ROUND, "an arrow in the leg")
	guard.lamed_until = 0
	t.check(not _hit(sim, [5])["hit"] and guard.lamed_until == 0, "one less misses, and slows nobody")
	# Range: normal, long, too far.
	for case: Array in [[8.0, false], [11.0, false]]:
		t.check(_hit(sim, [10, 1])["dis"] == case[1], "no disadvantage at this distance")
	hero.position = FREE + Vector3(0, 60, 0)
	t.check(sim.command(HERO, "attack", {"target": 0, "aim": FREE + Vector3(0, 60, 200)}) != "", "two hundred metres are too far")
	hero.attack_ready_at = 0
	var arrows := hero.arrows
	sim.take_events()
	sim.command(HERO, "attack", {"target": 0, "aim": FREE + Vector3(0, 60, 30)})
	t.check(hero.arrows == arrows - 1 and _of(sim.take_events(), "attack").is_empty(), "an arrow into the sky is an arrow gone")
	_put(sim, HERO, FREE)
	# A foe at the elbow spoils the shot.
	var near := _second(sim, FREE + Vector3(0, 0, 1.0))
	hero.face_towards(guard.position)
	t.check(_hit(sim, [15, 6, 1])["face"] == 6, "with a foe beside the archer the worse die counts")
	near.capture()
	# The last arrow.
	hero.arrows = 1
	_hit(sim, [10, 1])
	t.check(hero.arrows == 0, "the last one")
	hero.attack_ready_at = 0
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()}).contains("Стрелы"), "and then only blades are left")
	hero.arrows = 5
	t.check(sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": C.ROPE_POINT}) != "" and hero.arrows == 5, "the rope is not cut with an arrow")
	_done(sim)
	t.groups_done += 1


func _blades() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.prey_at = 99999
	var first := _hit(sim, [8, 3])
	t.check(first["weapon"] == "Короткий меч" and first["bonus"] == 7 and first["damage"] == 7 and hero.weapon == "sword", "at arm's length the blades come out: 1d6+4")
	t.check(hero.vex_target == GUARD and hero.vex_until > sim.tick and hero.arrows == Stocks.full("ranger", "arrows"), "the short sword vexes, no arrow is spent")
	# The second blade follows, once a round, without strength.
	_dice(sim, [10, 10, 4])
	var seen := _of(_steps(sim, C.NICK_GAP + 1), "attack")
	t.check(seen.size() == 1 and seen[0]["data"]["weapon"] == "Скимитар" and seen[0]["data"]["damage"] == 4 and hero.offhand.is_empty(), "the other hand cuts for 1d6: %s" % [seen])
	var second := _hit(sim, [10, 2])
	t.check(second["weapon"] == "Скимитар" and second["damage"] == 6, "the hands take turns")
	t.check(hero.offhand.is_empty(), "but the light blow comes once a round")
	hero.nick_at = sim.tick
	_hit(sim, [10, 1])
	t.check(not hero.offhand.is_empty(), "and again at the very tick the round is over")
	# It does not chase whoever has gone.
	_put(sim, GUARD, FREE + Vector3(6, 0, 0))
	t.check(_of(_steps(sim, C.NICK_GAP + 1), "attack").is_empty() and hero.offhand.is_empty(), "the other blade finds nobody")
	# The edge of the reach.
	for case: Array in [[C.REACH + guard.radius - 0.01, "sword"], [C.REACH + guard.radius + 0.02, "bow"]]:
		_put(sim, GUARD, FREE + Vector3(case[0], 0, 0))
		hero.face_towards(guard.position)
		_hit(sim, [10, 10, 1])
		t.check(hero.weapon == case[1], "at %.2f m: %s" % case)
	hero.offhand = {}
	# Behind a wall there is no blow and no arrow gets through.
	_put(sim, HERO, Vector3(-11.0, 0, 6))
	_put(sim, GUARD, Vector3(-13.2, 0, 6))
	hero.face_towards(guard.position)
	await t.physics_frame
	var hp := guard.hp
	_hit(sim, [20, 6, 6])
	t.check(guard.hp == hp, "a wall stops both")
	# Leaving reach: only while the blades are out.
	_put(sim, HERO, FREE)
	for weapon: String in ["bow", "sword"]:
		hero.weapon = weapon
		hero.reaction_ready_at = 0
		_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
		_dice(sim, [2, 2, 2])
		var blows: Array[Dictionary] = []
		sim.gm_body = GUARD
		for i in 40:
			guard.wish = Vector3(1, 0, 0)
			guard.input_until = sim.tick + 10
			blows.append_array(_of(_steps(sim, 1), "attack"))
		sim.gm_body = 0
		t.check(blows.size() == (1 if weapon == "sword" else 0), "a bow threatens nobody who walks away, a blade does: %s" % weapon)
	hero.react = "off"
	t.check(not sim.Reactions.guards_reach(sim, hero), "and the reaction can be put away")
	# The rope.
	_put(sim, HERO, C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-0.8, 0, 0))
	hero.face_towards(C.ROPE_POINT)
	hero.attack_ready_at = 0
	_dice(sim, [15, 6, 6])
	var rope: int = sim.rope_hp
	t.check(sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": C.ROPE_POINT}) == "" and sim.rope_hp < rope, "the scimitar cuts hemp: %d of %d" % [sim.rope_hp, rope])
	_done(sim)
	t.groups_done += 1


func _mark() -> void:
	var sim: Match = await _pair(["ranger", "wizard"], 9.0)
	_put(sim, 2, FREE + Vector3(-9, 0, -2))
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(_skill(sim, HERO, 1) != "" and _skill(sim, HERO, 1, 2) != "" and hero.marks == 2, "nobody and a friend are not prey")
	hero.hidden = 20
	t.check(_skill(sim, HERO, 1, GUARD) == "" and hero.marks == 1 and hero.slots == [4, 2, 0], "the first is free")
	t.check(hero.bonus_ready_at == sim.tick + C.BONUS_TICKS and hero.attack_ready_at <= sim.tick and hero.hidden == 0, "a bonus action, and the words are heard")
	t.check(Ranger.marked(hero) == GUARD and sim.snapshot(false)["actors"].filter(func(one: Dictionary) -> bool: return one["id"] == GUARD)[0]["marked"] == [HERO], "everybody sees who is marked")
	t.check(Ranger.lore(C.MONSTERS["guard"]) == "ни стойкости, ни слабых мест" and Ranger.lore(C.MONSTERS["keeper"]) == "стойкость (холод); неуязвимость (яд)" \
		and Ranger.lore({"resist": ["slashing", "cold"], "vulnerable": ["fire"]}) == "стойкость (рубящий, холод); уязвимость (огонь)", "the mark tells what the prey is made of")
	var shot := _hit(sim, [10, 5, 4])
	t.check(shot["mark"] == [4] and shot["damage"] == 13, "1d8 + 4 + 1d6: %s" % [shot])
	t.check(not _hit(sim, [2]).has("mark"), "a miss brings nothing")
	guard.hp = 200
	shot = _hit(sim, [20, 5, 5, 3, 2])
	t.check(shot["mark"] == [3, 2] and shot["damage"] == 19, "doubled with the rest on a critical: %s" % [shot])
	# Pressed again: not yet; then: it is already there.
	t.check(_skill(sim, HERO, 1, GUARD) != "", "the bonus action is spent")
	_ready_again(hero)
	t.check(_skill(sim, HERO, 1, GUARD).contains("уже") and hero.marks == 1, "the same prey twice costs nothing")
	# Range and walls.
	var far := _second(sim, FREE + Vector3(0, 0, -14))
	hero.position = far.position + Vector3(0, 0, C.MARK_RANGE + 0.05)
	t.check(_skill(sim, HERO, 1, LOOKOUT).contains("далеко"), "27.05 m is too far")
	hero.position = Vector3(-13.2, 0, 6)
	far.position = Vector3(-10.5, 0, 6)
	await t.physics_frame
	t.check(_skill(sim, HERO, 1, LOOKOUT).contains("реграда"), "and a wall hides it")
	_put(sim, HERO, FREE)
	far.position = FREE + Vector3(0, 0, -6)
	# A living prey is left behind for the price of a new mark.
	t.check(_skill(sim, HERO, 1, LOOKOUT) == "" and hero.marks == 0 and Ranger.marked(hero) == LOOKOUT, "another prey while the first one lives: the second free mark")
	_ready_again(hero)
	t.check(_skill(sim, HERO, 1, GUARD) == "" and hero.slots == [3, 2, 0], "after that a slot of the first circle")
	_ready_again(hero)
	hero.slots = [0, 1, 0]
	t.check(_skill(sim, HERO, 1, LOOKOUT) == "" and hero.slots == [0, 0, 0], "or of the second")
	_ready_again(hero)
	t.check(_skill(sim, HERO, 1, GUARD) != "" and Ranger.marked(hero) == LOOKOUT, "with nothing left the old mark stays")
	# Concentration: broken by a blow, let go by hand, over with the hour.
	_dice(sim, [2])
	sim.hurt(hero, 4, false)
	t.check(hero.conc.is_empty() and Ranger.marked(hero) == 0, "a blow breaks it")
	hero.marks = 1
	_ready_again(hero)
	_skill(sim, HERO, 1, GUARD)
	hero.conc["until"] = sim.tick + 1
	_steps(sim, 2)
	t.check(Ranger.marked(hero) == 0, "an hour is an hour")
	hero.marks = 1
	_ready_again(hero)
	guard.dead = true
	guard.hp = 0
	t.check(_skill(sim, HERO, 1, GUARD) != "" and hero.marks == 1, "the dead are not hunted")
	_done(sim)
	t.groups_done += 1


func _mark_moves() -> void:
	var sim: Match = await _pair(["ranger"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var next := _second(sim, FREE + Vector3(6, 0, -4))
	_skill(sim, HERO, 1, GUARD)
	var until: int = hero.conc["until"]
	guard.hp = 3
	_hit(sim, [10, 5, 4])
	t.check(guard.dead and hero.conc.get("kind", "") == "mark", "the prey is down, the hunt goes on")
	_steps(sim, 5)
	t.check(hero.conc.get("kind", "") == "mark", "the mark waits for a new prey")
	t.check(_skill(sim, HERO, 1, LOOKOUT) != "" and Ranger.marked(hero) == GUARD, "it takes the bonus action too")
	hero.bonus_ready_at = sim.tick
	sim.take_events()
	t.check(_skill(sim, HERO, 1, LOOKOUT) == "" and hero.marks == 1 and hero.slots == [4, 2, 0], "and nothing else")
	var moved := _of(sim.take_events(), "mark")
	t.check(moved.size() == 1 and moved[0]["data"]["moved"] and hero.conc["until"] == until, "the same hour goes on")
	t.check(_hit(sim, [10, 1, 6], LOOKOUT).get("mark", []) == [6], "and the next one feels it")
	# Taken alive is out of the hunt as well.
	next.capture()
	hero.bonus_ready_at = 0
	guard.dead = false
	guard.hp = 200
	t.check(_skill(sim, HERO, 1, GUARD) == "" and hero.marks == 1, "a captive frees the mark too")
	# Another spell that needs the mind ends it.
	_ready_again(hero)
	t.check(_skill(sim, HERO, 3, 0, Vector3.ZERO, true) == "" and Ranger.marked(hero) == 0, "silence and the mark do not go together")
	_done(sim)
	t.groups_done += 1


func _prey() -> void:
	var sim: Match = await _pair(["ranger"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(not _hit(sim, [10, 5]).has("colossus") and not hero.prey_used, "an unhurt foe gives no opening")
	var blow := _hit(sim, [10, 5, 7])
	t.check(blow["colossus"] == [7] and blow["damage"] == 16 and hero.prey_used, "a wounded one does: %s" % [blow])
	t.check(not _hit(sim, [10, 5]).has("colossus"), "once a round")
	hero.prey_at = sim.tick
	t.check(_hit(sim, [20, 5, 5, 7, 8]).get("colossus", []) == [7, 8], "again on the edge of the next, doubled by a critical")
	t.check(_skill(sim, HERO, 1, 0, Vector3.ZERO, true) != "" and hero.prey == "colossus", "the trick has served and stays until a rest")
	sim.Rest.gives(sim)
	t.check(not hero.prey_used and _skill(sim, HERO, 1, 0, Vector3.ZERO, true) == "" and hero.prey == "horde", "after a rest it may be another")
	# Horde Breaker: the same weapon, a neighbour of the first.
	_ready_again(hero)
	_put(sim, HERO, FREE)
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	hero.face_towards(guard.position)
	var other := _second(sim, guard.position + Vector3(0, 0, 1.4))
	sim.take_events()
	hero.prey_at = 0
	_dice(sim, [10, 1, 11, 2])
	var arrows := hero.arrows
	sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()})
	var both := _of(sim.take_events(), "attack")
	t.check(both.size() == 2 and both[1]["data"]["target"] == LOOKOUT and hero.arrows == arrows - 2 and hero.prey_used, "two foes side by side, two arrows")
	hero.attack_ready_at = 0
	_dice(sim, [10, 1])
	sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()})
	t.check(_of(sim.take_events(), "attack").size() == 1, "once a round as well")
	var edge := C.PREY_NEAR + other.radius + guard.radius
	for case: Array in [[edge - 0.01, 2], [edge + 0.02, 1]]:
		other.position = guard.position + Vector3(0, 0, case[0])
		hero.prey_at = 0
		hero.attack_ready_at = 0
		_dice(sim, [10, 1, 10, 1])
		sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()})
		t.check(_of(sim.take_events(), "attack").size() == case[1], "%.2f m apart: %d" % case)
	# With blades both must be at hand; the first may be missed.
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	other.position = FREE + Vector3(1.0, 0, 1.0)
	hero.face_towards(guard.position)
	hero.prey_at = 0
	hero.attack_ready_at = 0
	hero.nick_at = sim.tick + 500
	_dice(sim, [2, 15, 1])
	sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()})
	both = _of(sim.take_events(), "attack")
	t.check(both.size() == 2 and not both[0]["data"]["hit"] and both[1]["data"]["hit"] and both[1]["data"]["weapon"] == both[0]["data"]["weapon"], "a miss does not take the second blow away")
	_done(sim)
	t.groups_done += 1


func _vines() -> void:
	var sim: Match = await _pair(["ranger"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.prey_at = 99999 # the other die has its own check
	t.check(_skill(sim, HERO, 2) == "" and hero.snaring and hero.slots == [4, 2, 0] and hero.bonus_ready_at <= sim.tick, "held ready for nothing")
	t.check(_skill(sim, HERO, 2) == "" and not hero.snaring, "and let go for nothing")
	_skill(sim, HERO, 2)
	_hit(sim, [2])
	t.check(hero.snaring and hero.slots[0] == 4, "a miss costs nothing")
	_hit(sim, [10, 1, 11])
	t.check(not hero.snaring and hero.slots[0] == 3 and hero.conc.is_empty() and not guard.has("restrained"), "11 + 3 is just enough to get away; the slot is gone")
	_ready_again(hero)
	_skill(sim, HERO, 2)
	_hit(sim, [10, 1, 10])
	t.check(guard.has("restrained") and Ailments.spellbound(guard, "ensnare") and hero.conc.get("kind", "") == "ensnare" and hero.slots[0] == 2, "10 is not")
	t.check(hero.bonus_ready_at == sim.tick + C.BONUS_TICKS, "paid with the bonus action")
	# 1d6 a round for as long as it holds.
	var hp := guard.hp
	guard.escape_at = sim.tick + 5000
	_dice(sim, [5])
	var pricks := _of(_steps(sim, C.ROUND + 1), "pricked")
	t.check(pricks.size() == 1 and pricks[0]["data"]["damage"] == 5 and guard.hp == hp - 5, "thorns: 1d6 a round")
	# Tearing free: the difficulty of the ranger, not of a full caster.
	guard.attack_ready_at = 0
	guard.escape_at = 0
	_dice(sim, [10])
	Powers.Druid.struggle(sim, guard)
	t.check(guard.has("restrained"), "10 + 3 does not tear them")
	guard.attack_ready_at = 0
	guard.escape_at = 0
	_dice(sim, [11])
	Powers.Druid.struggle(sim, guard)
	_steps(sim, 1)
	t.check(not guard.has("restrained") and hero.conc.is_empty(), "11 + 3 does, and nothing is left to think of")
	# A killing blow keeps the vines for the next one.
	_ready_again(hero)
	_skill(sim, HERO, 2)
	guard.hp = 2
	_hit(sim, [10, 1])
	t.check(guard.dead and hero.snaring and hero.slots[0] == 2, "the dead are not bound")
	guard.dead = false
	guard.prone = false
	guard.hp = 200
	# The bonus action must be free: otherwise the arrow is just an arrow.
	hero.bonus_ready_at = sim.tick + 1
	_hit(sim, [10, 1, 1, 1])
	t.check(hero.snaring and not guard.has("restrained"), "without a bonus action they wait")
	hero.bonus_ready_at = sim.tick
	_hit(sim, [10, 1, 1, 1])
	t.check(guard.has("restrained"), "and come with it")
	sim.command(HERO, "drop", {})
	t.check(not guard.has("restrained"), "let go by hand")
	# The large tear free more easily.
	var keeper := _second(sim, FREE + Vector3(0, 0, -6), "keeper")
	_ready_again(hero)
	hero.face_towards(keeper.position)
	_skill(sim, HERO, 2)
	sim.take_events()
	hero.attack_ready_at = 0
	_dice(sim, [15, 1, 1, 19, 1, 1])
	sim.command(HERO, "attack", {"target": LOOKOUT, "aim": keeper.eye()})
	var saves := _of(sim.take_events(), "snare")
	t.check(saves.size() == 1 and saves[0]["data"]["saved"] and saves[0]["data"]["face"] == 19, "the keeper rolls twice: %s" % [saves])
	hero.slots = [0, 0, 0]
	hero.snaring = false
	t.check(_skill(sim, HERO, 2) != "", "without a slot there is nothing to hold")
	_done(sim)
	t.groups_done += 1


func _thorns() -> void:
	var sim: Match = await _pair(["ranger", "fighter"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, 2, FREE + Vector3(-9, 0, 0))
	var at := Vector3(4, 0, 0)
	t.check(_skill(sim, HERO, 3, 0, Vector3(0, 30, 80)) != "" and hero.slots[1] == 2, "not into the sky")
	t.check(_skill(sim, HERO, 3, 0, at) == "" and hero.slots == [4, 1, 0] and hero.conc["kind"] == "spikes", "a slot of the second circle, held in mind")
	var center: Vector3 = hero.conc["zone"]["at"]
	t.check(center.distance_to(at) < 0.3, "where the ranger looked")
	# On the way: difficult ground and 2d4 for every step.
	guard.position = center + Vector3(-5, 0, 0)
	guard.hp = 200
	var before := guard.position
	_dice(sim, [2, 3, 1, 1, 4, 4])
	var seen: Array[Dictionary] = []
	for i in 200:
		guard.wish = Vector3(1, 0, 0)
		guard.input_until = sim.tick + 10
		sim.gm_body = GUARD
		seen.append_array(_of(_steps(sim, 1), "pricked"))
		if guard.flat_distance(before) >= 4.6:
			break
	t.check(seen.size() == 3 and seen[0]["data"]["damage"] == 5 and seen[1]["data"]["damage"] == 2 and seen[2]["data"]["damage"] == 8, "4.6 m are three steps of 2d4: %s" % [seen.map(func(one: Dictionary) -> int: return one["data"]["damage"])])
	sim.gm_body = 0
	t.check(guard.slowed, "and heavy going")
	guard.wish = Vector3.ZERO
	seen = _of(_steps(sim, 60), "pricked")
	t.check(seen.is_empty(), "standing among thorns hurts nobody")
	# The edge.
	t.check(Ranger.in_thorns(sim, center + Vector3(C.SPIKE_RADIUS - 0.01, 0, 0)) and not Ranger.in_thorns(sim, center + Vector3(C.SPIKE_RADIUS + 0.01, 0, 0)) and not Ranger.in_thorns(sim, center + Vector3(0, 1.3, 0)), "six metres, on this floor")
	# Friends bleed too, unless the master forbids it.
	var friend := _put(sim, 2, center + Vector3(-3, 0, 1))
	friend.hp = 44
	seen = _of(_drive(sim, 2, Vector2(1, 0), 40), "pricked")
	t.check(seen.size() >= 1 and friend.hp < 44, "thorns do not choose")
	sim.friendly_fire = false
	seen = _of(_drive(sim, 2, Vector2(-1, 0), 40), "pricked")
	t.check(seen.is_empty(), "with friendly fire off they do")
	sim.friendly_fire = true
	# A jump over them by magic does not count as steps.
	guard.trodden = 0.0
	guard.position = center + Vector3(-7, 0, 0)
	_steps(sim, 1)
	guard.position = center + Vector3(2, 0, 0)
	t.check(_of(_steps(sim, 1), "pricked").is_empty(), "a teleport treads on nothing")
	sim.command(HERO, "drop", {})
	t.check(not Ranger.in_thorns(sim, center), "gone when let go")
	hero.slots = [4, 0, 0]
	_ready_again(hero)
	t.check(_skill(sim, HERO, 3, 0, at) != "", "the first circle is not enough")
	_done(sim)
	t.groups_done += 1


func _march() -> void:
	var sim: Match = await _pair(["ranger", "fighter", "wizard"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var friend := _put(sim, 2, FREE + Vector3(-1.0, 0, 0))
	_put(sim, 3, FREE + Vector3(-9.5, 0, 0))
	# Longstrider.
	var pace := func(actor: Actor) -> float:
		var was := actor.position
		_drive(sim, actor.id, Vector2(0, -1), 20)
		var gone := actor.position.distance_to(was)
		actor.position = was
		return gone
	var plain: float = pace.call(friend)
	t.check(_skill(sim, HERO, 2, 2, Vector3.ZERO, true) == "" and friend.stride_until == sim.tick + C.STRIDE_TICKS and hero.slots[0] == 3, "a touch and a slot")
	var quick: float = pace.call(friend)
	t.check(absf(quick / plain - 4.0 / 3.0) < 0.05, "a third faster: %.2f against %.2f" % [quick, plain])
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2, 2, Vector3.ZERO, true) != "" and hero.slots[0] == 3, "twice is once")
	t.check(_skill(sim, HERO, 2, 3, Vector3.ZERO, true) != "", "and a touch is a touch")
	t.check(_skill(sim, HERO, 2, 0, Vector3.ZERO, true) == "" and hero.stride_until > sim.tick, "nobody named: the ranger walks faster")
	friend.lamed_until = sim.tick + C.ROUND
	var both: float = pace.call(friend)
	t.check(absf(both - plain) < 0.05, "a lame leg takes it back")
	friend.lamed_until = 0
	friend.stride_until = 0
	friend.lamed_until = sim.tick + C.ROUND
	t.check(absf(float(pace.call(friend)) / plain - 2.0 / 3.0) < 0.05, "and alone slows by ten feet")
	friend.lamed_until = 0
	# Pass without Trace: everybody near, only Stealth, and only while it is held.
	_ready_again(hero)
	t.check(_skill(sim, HERO, 3, 0, Vector3.ZERO, true) == "" and hero.slots[1] == 1 and hero.conc["kind"] == "trackless", "silence for the party")
	t.check(Ranger.hush(sim, hero) == 10 and Ranger.hush(sim, friend) == 10 and Ranger.hush(sim, sim.actors[GUARD]) == 0, "for friends and not for foes")
	for case: Array in [[8.99, 10], [9.01, 0]]:
		sim.actors[3].position = hero.position - Vector3(case[0], 0, 0)
		t.check(Ranger.hush(sim, sim.actors[3]) == case[1], "%.2f m: +%d" % case)
	_dice(sim, [4])
	var roll: Dictionary = Powers.check(sim, friend, "stealth", 15)
	t.check(roll["bonus"] == Skills.bonus(friend.stats, "stealth") + 10, "a fighter in mail goes quietly")
	_dice(sim, [4])
	friend.winds = 0 # Tactical Mind has its own check
	roll = Powers.check(sim, friend, "athletics", 15)
	t.check(roll["bonus"] == Skills.bonus(friend.stats, "athletics"), "nothing but quietly: %s" % [roll])
	# The same key while it holds: hide, out of sight.
	_ready_again(hero)
	_put(sim, HERO, C.CRATE_CENTER * Vector3(1, 0, 1) + Vector3(-1.4, 0, 0))
	_put(sim, GUARD, C.CRATE_CENTER * Vector3(1, 0, 1) + Vector3(6, 0, 0))
	await t.physics_frame
	var conc := hero.conc.duplicate()
	var slots := hero.slots.duplicate()
	_dice(sim, [5])
	var word := _skill(sim, HERO, 3, 0, Vector3.ZERO, true)
	t.check(hero.conc == conc and hero.slots == slots, "the second press never pays again: %s" % word)
	# Cure Wounds.
	_put(sim, HERO, FREE)
	_put(sim, 2, FREE + Vector3(-1, 0, 0))
	friend.hp = 10
	_ready_again(hero)
	_dice(sim, [3, 5])
	t.check(_skill(sim, HERO, 4, 2, Vector3.ZERO, true) == "" and friend.hp == 21, "2d8 + 3: %d" % friend.hp)
	_done(sim)
	t.groups_done += 1


func _tracks() -> void:
	var sim: Match = await _pair(["ranger", "wizard"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, 2, FREE + Vector3(-9, 0, -4))
	# The guard walks across the yard.
	guard.position = Vector3(6, 0, 2)
	for i in 60:
		guard.wish = Vector3(-1, 0, 0)
		guard.input_until = sim.tick + 10
		sim.gm_body = GUARD
		_steps(sim, 1)
	sim.gm_body = 0
	guard.wish = Vector3.ZERO
	t.check(sim.trails[GUARD].size() >= 8 and not sim.trails.has(HERO) and not sim.trails.has(HOUND), "the ground remembers foes: %d prints" % sim.trails[GUARD].size())
	_put(sim, HERO, Vector3(2, 0, 4))
	_dice(sim, [1])
	t.check(sim.command(HERO, "use", {}) == "", "E, where there is nothing else to use")
	var found: Dictionary = _of(sim.take_events(), "tracks")[0]["data"]
	t.check(found["success"] and found["bonus"] == 9 and found["dc"] == C.TRACK_DC and found["found"].size() == 1 and found["found"][0]["id"] == GUARD and found["found"][0]["what"].contains("страж"), "1 + 9 reaches ten: an expert always finds this trail")
	t.check(hero.attack_ready_at == sim.tick + C.ROUND, "it takes the action")
	t.check(sim.command(HERO, "use", {}) != "", "which has to come back")
	# A worse reader fails, and is told nothing.
	hero.stats = hero.stats.duplicate()
	hero.stats["expertise"] = []
	_ready_again(hero)
	_dice(sim, [6])
	sim.command(HERO, "use", {})
	found = _of(sim.take_events(), "tracks")[0]["data"]
	t.check(not found["success"] and found["found"].is_empty(), "a failed check shows nothing at all: %s" % [found])
	# A marked prey: two dice.
	hero.marks = 1
	_ready_again(hero)
	_skill(sim, HERO, 1, GUARD)
	_ready_again(hero)
	sim.take_events()
	_dice(sim, [2, 14])
	sim.command(HERO, "use", {})
	t.check(_of(sim.take_events(), "tracks")[0]["data"]["face"] == 14, "a marked prey is followed with advantage")
	# Nobody has passed here.
	_put(sim, HERO, Vector3(-18, 0, 0))
	sim.trails.clear()
	guard.position = Vector3(8, 0, 0)
	_ready_again(hero)
	sim.take_events()
	sim.command(HERO, "use", {})
	found = _of(sim.take_events(), "tracks")[0]["data"]
	t.check(found["found"].is_empty() and found["dc"] == 0, "nothing to read on the pier")
	# Another class has no such eye, and the blind read nothing.
	t.check(sim.command(2, "use", {}) == "Здесь нечего использовать", "a wizard sees planks")
	Ailments.afflict(sim, hero, "blinded", GUARD, 60)
	_ready_again(hero)
	t.check(sim.command(HERO, "use", {}).contains("не видите"), "the blind read nothing")
	# The trail is never longer than the ground can hold.
	for i in 400:
		guard.position += Vector3(1.0 if (i / 10) % 2 == 0 else -1.0, 0, 0)
		guard.moving = true
		Ranger.leave_tracks(sim)
	t.check(sim.trails[GUARD].size() == C.TRACK_KEEP, "ninety prints at most")
	_done(sim)
	t.groups_done += 1


## The hound with its own mind back.
func _kennel(classes: Array = ["ranger"], away := 9.0) -> Match:
	var sim: Match = await _pair(classes, away)
	sim.minds[HOUND] = sim.Hound.new()
	_put(sim, HOUND, FREE + Vector3(-1, 0, 0))
	sim.take_events()
	return sim


func _hound_words() -> void:
	var sim: Match = await _kennel()
	var hero: Actor = sim.actors[HERO]
	var hound: Actor = sim.actors[HOUND]
	# Heel.
	_put(sim, HERO, FREE + Vector3(-9, 0, -8))
	_steps(sim, 90)
	t.check(hound.position.distance_to(hero.position) < 2.4, "it follows: %.1f m" % hound.position.distance_to(hero.position))
	# Stay.
	t.check(_skill(sim, HERO, 4) == "" and hound.order == "stay" and hero.bonus_ready_at <= sim.tick, "stay costs nothing")
	var spot := hound.position
	_put(sim, HERO, FREE)
	_steps(sim, 60)
	t.check(hound.position.distance_to(spot) < 0.05, "and it stays")
	t.check(_skill(sim, HERO, 4) == "" and hound.order == "heel", "the same key calls it back")
	# The same three words said aloud: each means one thing, whatever the hound is doing.
	for word: String in ["stay", "stay", "heel", "heel"]:
		t.check(sim.command(HERO, "pet", {"spell": "hound", "order": word}) == "" and hound.order == word and hero.bonus_ready_at <= sim.tick, "said twice, meant once: %s" % word)
	for case: Array in [["attack", 0], ["attack", HERO], ["attack", 999], ["dance", GUARD], ["", 0]]:
		t.check(sim.command(HERO, "pet", {"spell": "hound", "order": case[0], "target": case[1]}) != "" and hound.order == "heel", "no such prey or no such word: %s" % [case])
	t.check(sim.command(HERO, "pet", {"spell": "hound", "order": "attack", "target": GUARD}) == "" and hound.quarry == GUARD and hero.bonus_ready_at == sim.tick + C.BONUS_TICKS, "take him, aloud")
	t.check(sim.command(HERO, "pet", {"spell": "hound", "order": "attack", "target": GUARD}) != "", "not twice in one breath")
	t.check(sim.command(HERO, "pet", {"spell": "hound", "order": "heel", "target": GUARD}) == "" and hound.quarry == 0, "back, and no prey is remembered")
	hero.bonus_ready_at = 0
	_steps(sim, 90)
	t.check(hound.position.distance_to(hero.position) < 2.4, "and it comes")
	# It steps off what is about to be struck.
	hound.order = "stay"
	_put(sim, HOUND, FREE + Vector3(-1, 0, -4))
	_put(sim, GUARD, hound.position + Vector3(3, 0, 0))
	sim.actors[GUARD].stats["moves"] = C.MONSTERS["keeper"]["moves"] # the guard with a borrowed wave
	sim.Threats.start_wave(sim, sim.actors[GUARD], Vector3(-1, 0, 0), 0)
	spot = hound.position
	_steps(sim, 30)
	t.check(absf(hound.position.z - spot.z) >= 1.0, "off the line of a wave: %.2f m" % absf(hound.position.z - spot.z))
	_done(sim)
	t.groups_done += 1


func _hound_hunts() -> void:
	var sim: Match = await _kennel()
	var hero: Actor = sim.actors[HERO]
	var hound: Actor = sim.actors[HOUND]
	var guard: Actor = sim.actors[GUARD]
	var next := _second(sim, guard.position + Vector3(-1, 0, -4))
	t.check(_skill(sim, HERO, 4, GUARD) == "" and hound.order == "attack" and hound.quarry == GUARD and hero.bonus_ready_at == sim.tick + C.BONUS_TICKS, "take him: a bonus action")
	_dice(sim, [18, 4] + _many(1, 40))
	var bites := _of(_steps(sim, 90), "attack")
	t.check(bites.size() >= 1 and bites[0]["data"]["weapon"] == "Укус" and bites[0]["data"]["bonus"] == 3 and bites[0]["data"]["damage"] == 5, "1d6+1 at +3: %s" % [bites.map(func(one: Dictionary) -> Array: return [one["data"]["weapon"], one["data"]["damage"]])])
	guard.prone = true
	# The mark of the owner is none of the hound's.
	t.check(not bites[0]["data"].has("mark"), "the mark is the ranger's own")
	# The prey falls: first the owner's mark, then whoever is near, then back.
	hero.bonus_ready_at = 0
	hero.marks = 2
	_skill(sim, HERO, 1, LOOKOUT)
	sim.take_events()
	guard.dead = true
	guard.hp = 0
	var words := _of(_steps(sim, 2), "pet")
	t.check(words.size() == 1 and words[0]["data"]["target"] == LOOKOUT and words[0]["data"]["alone"] and hound.quarry == LOOKOUT and hound.order == "attack", "the prey is down, the marked one is next")
	guard.dead = false # somebody is still up, but too far to be scented
	guard.hp = 200
	guard.prone = false
	_put(sim, HOUND, FREE + Vector3(-6, 0, 0))
	_put(sim, GUARD, FREE + Vector3(9, 0, -12))
	next.dead = true
	next.hp = 0
	words = _of(_steps(sim, 2), "pet")
	t.check(words.size() == 1 and words[0]["data"]["order"] == "heel" and hound.order == "heel" and hound.quarry == 0, "nobody left: back to the owner")
	_steps(sim, 120)
	t.check(hound.position.distance_to(hero.position) < 2.4, "and there it is")
	# Without a mark: the nearest in its own sight.
	next.dead = false
	next.hp = 200
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	hero.conc = {}
	hero.bonus_ready_at = 0
	_put(sim, HOUND, FREE + Vector3(3, 0, 0))
	_skill(sim, HERO, 4, GUARD)
	_steps(sim, 10)
	guard.capture()
	_dice(sim, _many(1, 40))
	_steps(sim, 2)
	t.check(hound.quarry == LOOKOUT, "a captive is left alone, the nearest one is not")
	# Called off.
	t.check(_skill(sim, HERO, 4) == "" and hound.order == "heel" and hound.quarry == 0, "to heel at any moment")
	# The bite and the fall.
	next.prone = false
	_dice(sim, [15, 1])
	sim.Hound.bite(sim, hound, next)
	t.check(next.prone, "a hit throws a man down")
	_done(sim)
	t.groups_done += 1


func _many(face: int, count: int) -> Array:
	var out: Array = []
	out.resize(count)
	out.fill(face)
	return out


func _hound_way() -> void:
	var sim: Match = await _kennel()
	var hero: Actor = sim.actors[HERO]
	var hound: Actor = sim.actors[HOUND]
	var guard: Actor = sim.actors[GUARD]
	# Up the stairs behind its owner.
	_put(sim, HERO, Map.ring_point(Map.SAFE_DEGREES))
	hound.position = Vector3(10, 0, 0)
	var came := _steps(sim, 400)
	if not came.any(func(event: Dictionary) -> bool: return event["kind"] == "pet_lost"):
		t.check(hound.position.distance_to(hero.position) < 2.6 and hound.position.y > 3.0, "up the stairs: %s" % hound.position)
	else:
		t.check(false, "it knows the stairs: %s" % hound.position)
	# A goal nobody can walk to.
	_put(sim, HERO, FREE)
	_put(sim, HOUND, FREE + Vector3(1, 0, 0))
	_put(sim, GUARD, FREE + Vector3(4, 0, 0))
	hero.bonus_ready_at = 0
	_skill(sim, HERO, 4, GUARD)
	guard.position = Vector3(8, 0, 30) # out in the water
	var lost := _of(_steps(sim, 400), "pet_lost")
	t.check(lost.size() == 1 and lost[0]["data"]["target"] == GUARD and hound.order == "heel", "no way: it says so once and gives up: %s" % [lost])
	_steps(sim, 200)
	t.check(hound.position.distance_to(hero.position) < 2.4, "and comes back by itself")
	# The owner is where it cannot come.
	hero.position = Vector3(-8, 0, 30)
	lost = _of(_steps(sim, 400), "pet_lost")
	t.check(lost.size() == 1 and lost[0]["data"]["target"] == 0, "it waits at the edge and says so once")
	_put(sim, HERO, FREE + Vector3(3, 0, -4))
	_steps(sim, 200)
	t.check(hound.position.distance_to(hero.position) < 2.4, "and runs up as soon as there is a way")
	# It does not run through thorns.
	_ready_again(hero)
	hero.slots = [4, 2, 0]
	_put(sim, HERO, FREE + Vector3(-8, 0, 0))
	_put(sim, HOUND, FREE + Vector3(-9, 0, 0))
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	_skill(sim, HERO, 3, 0, FREE + Vector3(1, 0, 0))
	t.check(sim.actors[HERO].conc["zone"]["at"].distance_to(FREE + Vector3(1, 0, 0)) < 0.3, "thorns across the way")
	hero.bonus_ready_at = 0
	_skill(sim, HERO, 4, GUARD)
	var seen := _steps(sim, 300)
	t.check(_of(seen, "pricked").is_empty() and hound.hp == 5, "no dog walks into thorns: %s" % hound.position)
	_put(sim, HOUND, FREE + Vector3(1, 0, 0))
	seen = _steps(sim, 60)
	t.check(_of(seen, "pricked").is_empty() and hound.hp == 5, "or out of them on its own feet")
	# Held in place, it struggles instead of losing its way.
	sim.command(HERO, "drop", {})
	hound.order = "heel"
	_put(sim, HERO, FREE)
	_put(sim, HOUND, FREE + Vector3(5, 0, 0))
	Ailments.afflict(sim, hound, "restrained", HERO, 1800, {"spell": "entangle"})
	_dice(sim, _many(20, 6))
	seen = _steps(sim, 120)
	t.check(not _of(seen, "struggle").is_empty() and not hound.has("restrained"), "it tears itself out")
	_done(sim)
	t.groups_done += 1


func _hound_hurt() -> void:
	var sim: Match = await _kennel(["ranger", "fighter"])
	var hero: Actor = sim.actors[HERO]
	var hound: Actor = sim.actors[HOUND]
	var friend := _put(sim, 2, FREE + Vector3(-5, 0, 0))
	_put(sim, HOUND, FREE + Vector3(-1, 0, 0))
	sim.hurt(hound, 50, true)
	t.check(hound.hp == 0 and not hound.dead and hound.stable and not hound.dying and not hound.can_act(), "it lies hurt and does not die")
	_steps(sim, 400)
	t.check(not hound.dead and hound.hp == 0, "however long it takes")
	sim.hurt(hound, 50, false)
	t.check(not hound.dead, "nobody finishes off a dog here")
	t.check(sim.phase == "running", "and the party has not lost")
	t.check(_skill(sim, HERO, 4).contains("лежит без сил"), "it cannot be sent")
	_ready_again(hero)
	t.check(sim.command(HERO, "use", {}) == "" and hound.hp == 1 and hound.can_act(), "E beside it: up again")
	sim.hurt(hound, 1, false)
	_put(sim, 2, hound.position + Vector3(-1, 0, 0))
	friend.attack_ready_at = 0
	t.check(sim.command(2, "use", {}) == "" and hound.hp == 1, "anybody can do it")
	sim.hurt(hound, 1, false)
	_ready_again(hero)
	_dice(sim, [8, 8])
	t.check(_skill(sim, HERO, 4, HOUND, Vector3.ZERO, true) == "" and hound.hp == 5, "and a spell heals it whole, never above its five")
	sim.hurt(hound, 3, false)
	sim.Rest.gives(sim)
	t.check(hound.hp == 5, "a rest too")
	# Foes prefer the hero, but they do see the dog.
	_put(sim, 2, Vector3(-18, 0, 0))
	_put(sim, HERO, Vector3(-17, 0, 0))
	_put(sim, HOUND, sim.actors[GUARD].position + Vector3(-2, 0, 0))
	sim.actors[GUARD].face_towards(hound.position)
	sim.brains[GUARD] = load("res://sim/brain.gd").new()
	hound.order = "stay"
	_dice(sim, _many(10, 60))
	_steps(sim, 200)
	t.check(hound.hp == 0, "left alone with a guard it is bitten back")
	_steps(sim, 200)
	t.check(sim.brains[GUARD].target_id != HOUND, "and then left alone")
	# The owner leaves the game: the hound goes too, and comes back with him.
	sim.remove_hero(HERO)
	t.check(not sim.actors.has(HOUND) and not sim.minds.has(HOUND), "it leaves with its owner")
	sim.add_hero(HERO, "ranger", "", "ice")
	t.check(sim.actors[HOUND].stats["name"] == "Буран" and sim.minds.has(HOUND), "every look has its own")
	_done(sim)
	t.groups_done += 1


func _together() -> void:
	# Two rangers, two marks on one prey, two hounds: nothing of one is the other's.
	var sim: Match = await _pair(["ranger", "ranger", "priest"], 6.0)
	var hero: Actor = sim.actors[HERO]
	var twin := _put(sim, 2, FREE + Vector3(0, 0, -2), sim.actors[GUARD].position)
	_put(sim, 3, FREE + Vector3(-2, 0, 0), FREE)
	_put(sim, 52, FREE + Vector3(-9, 0, -2))
	var guard: Actor = sim.actors[GUARD]
	_skill(sim, HERO, 1, GUARD)
	_skill(sim, 2, 1, GUARD)
	t.check(Ranger.hunters(sim, guard) == [1, 2], "two hunters, one prey")
	hero.prey_at = 99999
	twin.prey_at = 99999
	t.check(_hit(sim, [10, 1, 5]).get("mark", []) == [5] and _hit(sim, [10, 1, 6], GUARD, 2).get("mark", []) == [6], "each counts only its own mark")
	sim.command(HERO, "drop", {})
	t.check(Ranger.hunters(sim, guard) == [2], "one lets go, the other hunts on")
	sim.actors[51].order = "stay"
	for dog: int in [51, 52]: # both awake again
		sim.minds[dog] = sim.Hound.new()
	var heard := _skill(sim, 2, 4)
	t.check(heard == "" and sim.actors[51].order == "stay" and sim.actors[52].order == "stay", "each hound hears its own master: %s %s %s" % [heard, sim.actors[51].order, sim.actors[52].order])
	# A priest's blessing adds to the arrow, a shield of faith covers the dog.
	_dice(sim, [])
	_skill(sim, 3, 2, HERO)
	var shot := _hit(sim, [5, 3, 1])
	t.check(shot["hit"] and shot["bonus"] == 12, "5 + 9 + a blessing of 3")
	_done(sim)
	# With a rogue and a wizard: the ally beside the foe may be a dog.
	sim = await _pair(["ranger", "rogue"], 9.0)
	guard = sim.actors[GUARD]
	var rogue := _put(sim, 2, guard.position + Vector3(-1.2, 0, 0), guard.position)
	rogue.weapon = "sword"
	t.check(not sim.Blows.ally_beside(sim, rogue, guard), "alone")
	_put(sim, HOUND, guard.position + Vector3(0, 0, 1))
	t.check(sim.Blows.ally_beside(sim, rogue, guard) and _hit(sim, [10, 1, 1, 1, 1, 1, 1], GUARD, 2).has("sneak"), "a hound at the heels opens the guard for a rogue")
	sim.actors[HOUND].hp = 0
	t.check(not sim.Blows.ally_beside(sim, rogue, guard), "a hurt one does not")
	_done(sim)
	t.groups_done += 1


func _ranger_kept() -> void:
	var sim: Match = await _kennel(["ranger", "ranger"])
	var hero: Actor = sim.actors[HERO]
	_put(sim, 2, FREE + Vector3(-5, 0, 0))
	_skill(sim, HERO, 1, GUARD)
	_skill(sim, HERO, 2)
	_skill(sim, HERO, 1, 0, Vector3.ZERO, true)
	hero.arrows = 41
	hero.stride_until = sim.tick + 700
	sim.actors[HOUND].hp = 3
	sim.actors[HOUND].order = "attack"
	sim.actors[HOUND].quarry = GUARD
	sim.actors[GUARD].lamed_until = sim.tick + 90
	sim.trails[GUARD] = [Vector3(1, 0, 1), Vector3(2, 0, 1)]
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["ranger", "ranger"])
	other.load_state(data)
	var twin: Actor = other.actors[HERO]
	t.check([twin.marks, twin.prey, twin.snaring, twin.arrows, twin.stride_until, Ranger.marked(twin)] == [1, "horde", true, 41, hero.stride_until, GUARD], "a saved ranger is the same ranger")
	var hound: Actor = other.actors[HOUND]
	t.check([hound.hp, hound.order, hound.quarry, hound.owner_id] == [3, "attack", GUARD, HERO] and other.minds.has(HOUND) and not other.brains.has(HOUND), "with the same hound on the same trail")
	t.check(other.trails[GUARD].size() == 2 and other.actors[GUARD].lamed_until > other.tick, "and the same prints on the ground")
	other.paused = false
	_steps(other, 30)
	t.check(hound.position.distance_to(sim.actors[HOUND].position) > 0.5, "it runs on")
	for key: String in ["marks", "prey", "prey_used", "snaring", "stride", "lamed", "owner", "order"]:
		t.check(twin.state().has(key), "the players see " + key)
	other.game_master("lobby", {})
	other.game_master("start", {"scene": "mission"})
	other.brains.clear()
	var again: Actor = other.actors[HERO]
	t.check(again.marks == 2 and again.arrows == Stocks.full("ranger", "arrows") and not again.snaring and not again.prey_used and other.actors[HOUND].hp == 5 and other.actors[HOUND].order == "heel", "a new game begins with everything")
	t.check(other.trails.is_empty() and other.actors[HOUND].position.distance_to(again.position) < 2.0, "no old prints, the hound beside its owner")
	again.marks = 1
	again.prey = "horde"
	again.prey_used = true
	other.game_master("countdown", {})
	again.marks = 0
	again.prey_used = false
	t.check(other.game_master("checkpoint", {}) == "", "back to the checkpoint")
	again = other.actors[HERO]
	t.check([again.marks, again.prey, again.prey_used] == [1, "horde", true] and other.actors[HOUND].position.distance_to(again.position) < 2.0, "with what was left at that moment, and the hound")
	_done(sim)
	_done(other)
	t.groups_done += 1
