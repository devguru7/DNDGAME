extends "res://tests/test_heroes.gd"
## The bard: who gets a die and when it is thrown, the last die, words that spoil a blow,
## mockery, whispers that drive off, the pattern and everything that ends it, saving.

const Bard := preload("res://sim/bard.gd")
const Ailments := preload("res://sim/ailments.gd")
const Conditions := preload("res://core/conditions.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")
const Save := preload("res://sim/save.gd")

const BARD := 1
const ALLY := 2
const GUARD := 100
const MIDDLE := Vector3(3, 0, -4) # open floor all round


func run(tree: SceneTree) -> void:
	t = tree
	await _sheet()
	await _tools()
	await _songs()
	await _giving()
	await _using()
	await _cutting()
	await _mockery()
	await _whispers()
	await _pattern()
	await _waking()
	await _kept()


func _sheet() -> void:
	const SAVES := {"fighter": ["str", "con"], "wizard": ["int", "wis"], "rogue": ["dex", "int"], "priest": ["wis", "cha"], "barbarian": ["str", "con"], "bard": ["dex", "cha"], "druid": ["int", "wis"], "monk": ["str", "dex"], "paladin": ["wis", "cha"], "ranger": ["str", "dex"], "sorcerer": ["con", "cha"], "warlock": ["wis", "cha"]}
	for kind: String in C.HEROES:
		var sheet: Dictionary = C.HEROES[kind]
		for ability: String in ["str", "dex", "con", "int", "wis", "cha"]:
			var due := Skills.modifier(int(sheet["abilities"][ability])) + (3 if ability in SAVES[kind] else 0)
			t.check(int(sheet[ability + "_save"]) == due, "%s: the %s save is %d" % [kind, ability, due])
		var con := Skills.modifier(int(sheet["abilities"]["con"]))
		t.check(int(sheet["max_hp"]) == int(sheet["hit_die"]) + con + 4 * (int(sheet["hit_die"]) / 2 + 1 + con) + (5 if kind == "sorcerer" else 0), "%s: hit points of the fifth level" % kind) # a dragon's blood adds one a level
	var bard: Dictionary = C.HEROES["bard"]
	t.check([Skills.bonus(bard, "persuasion"), Skills.bonus(bard, "deception"), Skills.bonus(bard, "medicine"), Skills.bonus(bard, "athletics")] == [10, 7, 2, 0], "expertise, proficiency, and half of it for all the rest")
	for kind: String in C.MONSTERS:
		for ability: String in ["str", "dex", "con", "int", "wis", "cha"]:
			t.check(C.MONSTERS[kind].has(ability + "_save"), "%s can roll %s" % [kind, ability])
	await t.process_frame
	t.groups_done += 1


## Proficiency with the tool as well as the skill gives advantage: two dice are thrown.
func _tools() -> void:
	var sim: Match = await _party(["bard", "rogue", "fighter"], "mission")
	for case: Array in [[1, "performance", 2], [1, "persuasion", 1], [2, "performance", 1], [2, "sleight", 1]]:
		_dice(sim, [4, 17, 9])
		var roll: Dictionary = Powers.check(sim, sim.actors[case[0]], case[1], 30)
		t.check(sim.dice._queue.size() == 3 - int(case[2]) and roll["face"] == (17 if case[2] == 2 else 4), "%s rolls %s with %d dice" % [sim.actors[case[0]].kind, case[1], case[2]])
	# The lock pick belongs to the lock, not to every trick of the hands.
	sim.mission.stage = "yard"
	for case: Array in [[2, 2], [3, 1]]:
		var hero: Actor = sim.actors[case[0]]
		var point: Vector3 = Map.BRACES["wicket"]["point"]
		hero.position = Vector3(point.x, 0, point.z + 1.0)
		hero.position.y = Map.height_at(hero.position.x, hero.position.z)
		hero.channel_kind = "pick:wicket"
		_dice(sim, [2, 3, 9])
		sim.take_events()
		sim.mission.finish_channel(sim, hero)
		var rolls := _of(sim.take_events(), "check")
		t.check(rolls.size() == 1 and rolls[0]["data"]["face"] == (3 if case[1] == 2 else 2), "%s at the lock: %s" % [hero.kind, rolls.map(func(event: Dictionary) -> int: return event["data"]["face"])])
	_done(sim)
	t.groups_done += 1


func _songs() -> void:
	var sim: Match = await _party(["bard", "fighter"])
	var bard := _put(sim, BARD, Vector3(-6, 0, -4))
	var ally := _put(sim, ALLY, Vector3(-6, 0, -7))
	var guard := _put(sim, GUARD, MIDDLE)
	# The healing word raises whoever lies unconscious, and the next slot waits.
	sim.hurt(ally, ally.hp, false)
	t.check(ally.dying, "the ally is down")
	_dice(sim, [3, 2])
	t.check(_skill(sim, BARD, 4, ALLY) == "" and ally.hp == 9 and not ally.dying and bard.slots[0] == Stocks.SLOTS[0] - 1, "2d4+4 puts the ally on his feet: %d" % ally.hp)
	t.check(_skill(sim, BARD, 2, GUARD) != "" and bard.slots[0] == Stocks.SLOTS[0] - 1, "no second slot in the same turn")
	bard.slot_lock_until = 0
	bard.bonus_ready_at = 0
	bard.hp = 10
	_dice(sim, [1, 1, 1, 1])
	t.check(_skill(sim, BARD, 4, 0, Vector3.ZERO, true) == "" and bard.hp > 10 and bard.slots[2] == Stocks.SLOTS[2] - 1, "nobody aimed at: the bard himself, and the highest slot")
	# A guard without a mind of its own (the practice yard, a master who froze it) still runs.
	sim.brains.clear()
	bard.slot_lock_until = 0
	bard.attack_ready_at = 0
	bard.face_towards(guard.position)
	var far := guard.flat_distance(bard.position)
	_dice(sim, [2, 2, 2, 2])
	t.check(_skill(sim, BARD, 2, GUARD) == "" and guard.flee_until > sim.tick, "the whispers drive it off")
	for i in 120:
		_steps(sim, 1)
		await t.physics_frame
	t.check(guard.flat_distance(bard.position) > far + 4.0 and guard.flee_until <= sim.tick, "from %.1f m to %.1f m, and it stops" % [far, guard.flat_distance(bard.position)])
	# Everything a class spends comes back at once in the practice yard.
	for hero: Actor in [bard, ally]:
		hero.potions = 0
		hero.slots = [0, 0, 0]
		hero.verses = 0
		hero.winds = 0
		hero.refill()
	t.check(bard.verses == Stocks.full("bard", "verses") and bard.slots == Array(Stocks.SLOTS) and bard.potions == Stocks.EVERYBODY["potions"]["full"] and ally.winds == Stocks.full("fighter", "winds") and ally.slots == [0, 0, 0], "and only what the class has")
	_done(sim)
	t.groups_done += 1


func _giving() -> void:
	var sim: Match = await _party(["bard", "fighter", "wizard"])
	var bard := _put(sim, BARD, FREE)
	var ally := _put(sim, ALLY, FREE + Vector3(2, 0, 0))
	var other := _put(sim, 3, FREE + Vector3(0, 0, 2))
	_put(sim, GUARD, Vector3(8, 0, -8))
	t.check(bard.verses == 4 and bard.slots == Stocks.SLOTS and bard.react == "save", "four dice, slots, words at the ready")
	t.check(_skill(sim, BARD, 1) != "" and _skill(sim, BARD, 1, BARD) != "" and _skill(sim, BARD, 1, GUARD) != "" and bard.verses == 4, "nobody, oneself and a foe are refused for free")
	sim.take_events()
	t.check(_skill(sim, BARD, 1, ALLY) == "" and bard.verses == 3 and Bard.holds_die(sim, ally), "an ally takes a die")
	t.check(_skill(sim, BARD, 1, ALLY) != "" and bard.verses == 3, "the same press again gives nothing")
	_ready_again(bard)
	t.check(_skill(sim, BARD, 1, ALLY).contains("уже есть") and bard.verses == 3, "one die at a time")
	t.check(_of(sim.take_events(), "bardic").size() == 1, "announced once")
	bard.bonus_ready_at = sim.tick + 1
	t.check(_skill(sim, BARD, 1, 3) != "", "a tick before the bonus action is back")
	bard.bonus_ready_at = sim.tick
	t.check(_skill(sim, BARD, 1, 3) == "", "on that tick it works")
	# Distance, senses, state of the listener.
	ally.bardic_until = 0
	for entry: Array in [[17.99, true], [18.01, false]]:
		_ready_again(bard)
		ally.bardic_until = 0
		ally.position = bard.position + Vector3(entry[0], 0, 0)
		t.check((_skill(sim, BARD, 1, ALLY) == "") == entry[1], "%.2f m: %s" % entry)
	ally.position = FREE + Vector3(2, 0, 0)
	ally.bardic_until = 0
	_ready_again(bard)
	bard.verses = 4
	Ailments.afflict(sim, ally, "deafened", 0, 0)
	Ailments.afflict(sim, ally, "blinded", 0, 0)
	t.check(_skill(sim, BARD, 1, ALLY) != "", "neither sees nor hears")
	Ailments.cure(sim, ally, "blinded")
	t.check(_skill(sim, BARD, 1, ALLY) == "", "the deaf may still watch")
	other.hp = 0
	other.dying = true
	other.bardic_until = 0
	_ready_again(bard)
	t.check(_skill(sim, BARD, 1, 3) != "", "the fallen do not listen")
	# The last die and a slot for another.
	bard.verses = 1
	ally.bardic_until = 0
	t.check(_skill(sim, BARD, 1, ALLY) == "" and bard.verses == 0, "the last die")
	ally.bardic_until = 0
	_ready_again(bard)
	t.check(_skill(sim, BARD, 1, ALLY).contains("кончились") and not Bard.holds_die(sim, ally), "and no more")
	t.check(_skill(sim, BARD, 1, 0, Vector3.ZERO, true) == "" and bard.verses == 1 and bard.slots == [3, 3, 2], "a slot of the first circle buys one back")
	t.check(bard.slot_lock_until <= sim.tick and bard.bonus_ready_at <= sim.tick, "without an action")
	bard.verses = 4
	t.check(_skill(sim, BARD, 1, 0, Vector3.ZERO, true) != "" and bard.slots == [3, 3, 2], "never more than four")
	bard.verses = 0
	bard.slots = [0, 0, 0] as Array[int]
	t.check(_skill(sim, BARD, 1, 0, Vector3.ZERO, true) != "" and bard.verses == 0, "nor out of nothing")
	sim.Rest.gives(sim)
	t.check(bard.verses == 4, "a short rest gives all four back")
	_done(sim)
	t.groups_done += 1


func _using() -> void:
	var sim: Match = await _party(["bard", "fighter"])
	_put(sim, BARD, FREE + Vector3(0, 0, 3))
	var ally := _put(sim, ALLY, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	guard.hp = 4000
	var give := func() -> void: ally.bardic_until = sim.tick + 100
	var blow := func(faces: Array) -> Dictionary:
		_ready_again(ally)
		_dice(sim, faces)
		sim.take_events()
		ally.face_towards(guard.position)
		sim.command(ALLY, "attack", {"target": GUARD, "aim": guard.eye()})
		return _of(sim.take_events(), "attack")[0]["data"]
	# +7 against AC 15: an 8 hits. A 1 always misses; a die of eight reaches eight.
	give.call()
	var hit: Dictionary = blow.call([8, 5])
	t.check(hit["hit"] and Bard.holds_die(sim, ally), "a hit keeps the die")
	hit = blow.call([7, 1, 5])
	t.check(hit["hit"] and hit["bonus"] == 8 and not Bard.holds_die(sim, ally), "one short: a 1 is enough, the die is spent")
	give.call()
	hit = blow.call([2, 5, 5])
	t.check(not hit["hit"] and not Bard.holds_die(sim, ally), "six short: a 5 is not, the die is spent all the same")
	give.call()
	hit = blow.call([1, 8, 5])
	t.check(not hit["hit"] and Bard.holds_die(sim, ally), "a natural 1 is lost, the die is kept")
	ally.use_inspiration = false
	hit = blow.call([7, 8, 5])
	t.check(not hit["hit"] and Bard.holds_die(sim, ally), "H keeps it back")
	ally.use_inspiration = true
	# Seven and eight and nine short on a saving throw: Strength +7.
	for entry: Array in [[23, 8, true], [23, 7, false]]:
		give.call()
		_dice(sim, [8, entry[1]])
		t.check(Powers.save(sim, ally, "str", entry[0])["saved"] == entry[2] and not Bard.holds_die(sim, ally), "eight short, a %d: %s" % [entry[1], entry[2]])
	give.call()
	_dice(sim, [8, 8])
	t.check(not Powers.save(sim, ally, "str", 24)["saved"] and Bard.holds_die(sim, ally), "nine short: not even tried")
	# Both inspirations: the die first when it can reach, otherwise a new throw first.
	ally.inspiration = true
	_dice(sim, [8, 3])
	t.check(Powers.save(sim, ally, "str", 17)["saved"] and ally.inspiration and not Bard.holds_die(sim, ally), "two short: the die, inspiration stays")
	give.call()
	_dice(sim, [1, 15, 4])
	t.check(Powers.save(sim, ally, "str", 24)["saved"] and not ally.inspiration and not Bard.holds_die(sim, ally), "far short: a new throw, then the die")
	# A check and a death save.
	give.call()
	ally.winds = 0
	_dice(sim, [5, 6])
	t.check(Powers.check(sim, ally, "athletics", 18)["success"], "a check: 5+7 and a 6")
	give.call()
	ally.hp = 0
	ally.dying = true
	ally.tally = {"successes": 0, "failures": 0}
	_dice(sim, [6, 4])
	sim._death_save(ally)
	t.check(ally.tally["successes"] == 1 and ally.tally["failures"] == 0, "a death save: 6 and a 4")
	give.call()
	_dice(sim, [1, 8])
	sim._death_save(ally)
	t.check(ally.tally["failures"] == 2, "but a 1 stays a 1: %s" % ally.tally)
	# An hour, to the tick.
	ally.hp = 40
	ally.dying = false
	ally.bardic_until = sim.tick + 2
	sim.step()
	t.check(Bard.holds_die(sim, ally), "a tick before the hour is over")
	sim.step()
	t.check(not Bard.holds_die(sim, ally), "and on it")
	_done(sim)
	t.groups_done += 1


func _cutting() -> void:
	var sim: Match = await _party(["bard", "fighter", "bard"])
	var bard := _put(sim, BARD, FREE + Vector3(0, 0, 3))
	var ally := _put(sim, ALLY, FREE)
	var second := _put(sim, 3, FREE + Vector3(-1, 0, 3))
	second.react = "off"
	ally.react = "off"
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	var blow := func(faces: Array) -> Dictionary:
		ally.hp = 40
		bard.reaction_ready_at = 0
		sim.take_events()
		_dice(sim, faces)
		sim.Blows.strike(sim, guard, ally, "Удар стража", 1, 8, 3, false)
		return _of(sim.take_events(), "attack")[0]["data"]
	# +5 against AC 18.
	var hit: Dictionary = blow.call([13, 1, 4])
	t.check(not hit["hit"] and bard.verses == 3 and ally.hp == 40, "exactly 18: any die spoils it")
	hit = blow.call([16, 3, 4])
	t.check(hit["hit"] and bard.verses == 2, "21: a 3 is not enough, and the die is gone")
	hit = blow.call([16, 4, 4])
	t.check(not hit["hit"] and bard.verses == 1, "21: a 4 is")
	bard.verses = 4
	guard.stats = guard.stats.duplicate()
	guard.stats["attack"] = 7
	hit = blow.call([19, 4])
	t.check(hit["hit"] and bard.verses == 4 and bard.reaction_ready_at == 0, "26: beyond the best die, nothing is spent")
	hit = blow.call([20, 1, 1])
	t.check(hit["hit"] and hit["crit"] and bard.verses == 4, "a natural 20 cannot be talked away")
	hit = blow.call([2, 4])
	t.check(not hit["hit"] and bard.verses == 4, "a miss needs no words")
	guard.stats["attack"] = 5
	blow.call([13, 1, 4])
	_dice(sim, [13, 5, 1])
	sim.Blows.strike(sim, guard, ally, "Удар стража", 1, 8, 3, false)
	t.check(_of(sim.take_events(), "attack")[-1]["data"]["hit"] and bard.verses == 3, "one reaction, one answer")
	# Sight, reach and the last die.
	Ailments.afflict(sim, bard, "blinded", 0, 0)
	t.check(blow.call([13, 5, 1])["hit"] and bard.verses == 3, "the foe has to be seen")
	Ailments.cure(sim, bard, "blinded")
	bard.position = FREE + Vector3(1.2 - 18.1, 0, 0)
	t.check(blow.call([13, 5, 1])["hit"], "and be within 18 m")
	_put(sim, BARD, FREE + Vector3(0, 0, 3))
	bard.verses = 0
	t.check(blow.call([13, 5, 1])["hit"], "no dice, no words")
	bard.verses = 1
	second.react = "save"
	second.reaction_ready_at = 0
	t.check(not blow.call([13, 5, 1])["hit"] and bard.verses == 0 and second.verses == 4, "two bards: one answers")
	t.check(not blow.call([13, 5, 1])["hit"] and second.verses == 3, "then the other")
	second.react = "off"
	# Against the damage: 1d8+3.
	bard.verses = 4
	bard.react = "damage"
	hit = blow.call([15, 6, 5])
	t.check(hit["hit"] and hit["damage"] == 4 and ally.hp == 36, "9 less 5")
	hit = blow.call([15, 1, 8])
	t.check(hit["damage"] == 0 and ally.hp == 40, "never below nothing")
	# A foe that has just wrestled free.
	bard.react = "save"
	bard.reaction_ready_at = 0
	ally.grip = "two"
	ally.grappling = GUARD
	guard.grappled_by = ALLY
	guard.escape_at = 0
	_dice(sim, [13, 2])
	sim.take_events()
	Powers._held(sim, guard)
	t.check(guard.grappled_by == ALLY and _of(sim.take_events(), "escape")[0]["data"]["success"] == false, "words hold a foe that would have wrestled free")
	Powers.release(sim, ally)
	# The dagger instead of words.
	bard.react = "attack"
	bard.reaction_ready_at = 0
	t.check(sim.Reactions.guards_reach(sim, bard), "with the dagger out the bard watches who leaves")
	_done(sim)
	t.groups_done += 1


func _mockery() -> void:
	var sim: Match = await _party(["bard"])
	var bard := _put(sim, BARD, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(5, 0, 0), FREE)
	var mock := func(faces: Array) -> Dictionary:
		_ready_again(bard)
		sim.take_events()
		_dice(sim, faces)
		sim.command(BARD, "attack", {"target": GUARD, "aim": guard.eye()})
		return _of(sim.take_events(), "mock")[0]["data"]
	var stung: Dictionary = mock.call([13, 3, 4])
	t.check(not stung["saved"] and stung["damage"] == 7 and guard.hp == guard.max_hp - 7, "13+1 fails: 2d6")
	sim.take_events()
	_dice(sim, [18, 4, 18, 4])
	sim.Blows.strike(sim, guard, bard, "Удар стража", 1, 8, 3, false)
	sim.Blows.strike(sim, guard, bard, "Удар стража", 1, 8, 3, false)
	var blows := _of(sim.take_events(), "attack")
	t.check(blows[0]["data"]["dis"] and not blows[1]["data"]["dis"], "the next attack goes wrong, only that one")
	stung = mock.call([14, 3, 4])
	t.check(stung["saved"] and stung["damage"] == 0 and guard.sapped_until <= sim.tick, "14+1 stands: no harm at all")
	_ready_again(bard)
	Ailments.afflict(sim, guard, "invisible", 0, 0)
	t.check(sim.command(BARD, "attack", {"target": GUARD, "aim": guard.eye()}) == "", "a voice is enough to find the target")
	_ready_again(bard)
	Ailments.afflict(sim, bard, "deafened", 0, 0)
	t.check(sim.command(BARD, "attack", {"target": GUARD, "aim": guard.eye()}) != "", "but not for a deaf bard")
	Ailments.cure(sim, bard, "deafened")
	Ailments.cure(sim, guard, "invisible")
	guard.position = FREE + Vector3(18.2, 0, 0)
	t.check(sim.command(BARD, "attack", {"target": GUARD, "aim": guard.eye()}) != "" and sim.command(BARD, "attack", {"target": 0, "aim": FREE}) != "", "too far, and nobody")
	# The dagger is for locks.
	t.check(sim.command(BARD, "break", {}) != "", "a bard does not tear the rope by hand")
	_put(sim, BARD, C.ROPE_POINT + Vector3(-1, 0, 0), C.ROPE_POINT)
	t.check(sim.command(BARD, "use", {}) == "" and bard.channel_kind == "cut", "but cuts it with the dagger")
	_done(sim)
	t.groups_done += 1


func _whispers() -> void:
	var sim: Match = await _party(["bard", "fighter"])
	var bard := _put(sim, BARD, Vector3(-6, 0, 6))
	_put(sim, ALLY, Vector3(-9, 0, -7))
	var guard := _put(sim, GUARD, Vector3(-2, 0, 6), bard.position)
	sim.brains[GUARD] = preload("res://sim/brain.gd").new()
	guard.windup_until = sim.tick + 30
	bard.face_towards(guard.position)
	_dice(sim, [2, 3, 4, 13])
	t.check(_skill(sim, BARD, 2, GUARD, guard.eye()) == "" and bard.slots == [3, 3, 2], "a slot of the first circle")
	t.check(guard.hp == guard.max_hp - 9 and guard.flee_until > sim.tick and guard.windup_until == 0 and guard.reaction_ready_at > sim.tick, "9 damage, the raised hammer drops, the reaction is gone")
	var start := guard.position
	var began := guard.flat_distance(bard.position)
	var fled := _steps(sim, C.TPS * 2)
	t.check(guard.flat_distance(bard.position) > began + 6.0 and guard.flat_distance(start) <= C.FLEE_RANGE + 0.6, "it ran %.1f m to %s" % [guard.flat_distance(start), guard.flee_to])
	t.check(guard.flee_until == 0 or guard.flee_until <= sim.tick, "and is its own master again")
	t.check(_of(fled, "attack").is_empty(), "without a blow on the way")
	# Saved, then no reaction left, then held.
	_ready_again(bard)
	guard.hp = guard.max_hp
	_put(sim, GUARD, Vector3(-2, 0, 6))
	guard.reaction_ready_at = 0
	_dice(sim, [2, 3, 4, 14])
	_skill(sim, BARD, 2, GUARD, guard.eye())
	t.check(guard.hp == guard.max_hp - 4 and guard.flee_until <= sim.tick, "14+1 stands: half of 9, no flight")
	for case: String in ["reaction", "restrained", "prone"]:
		_ready_again(bard)
		bard.slots = Stocks.SLOTS.duplicate()
		guard.hp = guard.max_hp
		guard.reaction_ready_at = sim.tick + 50 if case == "reaction" else 0
		if case == "restrained":
			Ailments.afflict(sim, guard, "restrained", BARD, 60)
		guard.prone = case == "prone"
		_dice(sim, [1, 1, 1, 2])
		_skill(sim, BARD, 2, GUARD, guard.eye())
		t.check(guard.hp == guard.max_hp - 3 and guard.flee_until <= sim.tick, case + ": harm, but no flight")
	guard.prone = false
	Ailments.cure(sim, guard, "restrained")
	# The strongest slot, and a master who loses hold of the reins.
	_ready_again(bard)
	guard.reaction_ready_at = 0
	guard.hp = guard.max_hp
	_put(sim, GUARD, Vector3(-2, 0, 6))
	sim.game_master("take", {"id": GUARD})
	_dice(sim, [1, 1, 1, 1, 1, 2])
	t.check(_skill(sim, BARD, 2, GUARD, guard.eye(), true) == "" and guard.hp == guard.max_hp - 5 and bard.slots[2] == 1, "Shift: 5d6 from the third circle")
	var ran := guard.flat_distance(bard.position)
	for i in 30:
		sim.set_input(GUARD, Vector2(-1, 0), 0.0, false)
		sim.step()
	t.check(sim.gm_body == GUARD and guard.flat_distance(bard.position) > ran + 2.0, "the master's body runs too: %s %s %s" % [sim.gm_body, guard.position, guard.flee_until - sim.tick])
	t.check(sim.command(GUARD, "attack", {}) != "", "and cannot strike meanwhile")
	_steps(sim, 60)
	# Past a fighter, who may strike.
	sim._release()
	_ready_again(bard)
	var ally := _put(sim, ALLY, Vector3(-1.2, 0, 6.9))
	ally.react = "attack"
	_ready_again(ally)
	guard.reaction_ready_at = 0
	guard.hp = guard.max_hp
	_put(sim, GUARD, Vector3(-2, 0, 6))
	_dice(sim, [1, 1, 1, 2, 15, 5])
	_skill(sim, BARD, 2, GUARD, guard.eye())
	t.check(_of(_steps(sim, 60), "attack").size() == 1, "whoever flees past a blade meets it")
	_done(sim)
	t.groups_done += 1


func _pattern() -> void:
	var sim: Match = await _party(["bard", "fighter", "bard"])
	var bard := _put(sim, BARD, Vector3(-6, 0, -4))
	var ally := _put(sim, ALLY, Vector3(-6, 0, -7))
	var second := _put(sim, 3, Vector3(-6, 0, -5.5))
	var guard := _put(sim, GUARD, MIDDLE, bard.position)
	guard.max_hp = 400
	guard.hp = 400
	bard.face_towards(guard.position)
	var cast := func(who: int, at: Vector3, faces: Array) -> String:
		_ready_again(sim.actors[who])
		sim.actors[who].slots = Stocks.SLOTS.duplicate()
		sim.take_events()
		_dice(sim, faces)
		return _skill(sim, who, 3, 0, at)
	t.check(cast.call(BARD, bard.position + Vector3(3, 0, 0), [2]).contains("Вы сами") and bard.slots == Stocks.SLOTS and bard.conc.is_empty(), "not over one's own head, and nothing is lost")
	t.check(cast.call(BARD, guard.position, [13]) == "" and bard.slots == [4, 3, 1], "a slot of the third circle")
	t.check(Ailments.spellbound(guard, "hypnotic") and guard.has("charmed") and not guard.can_act() and guard.under("still") and guard.in_fight(), "13+1 fails: spellbound, still, helpless")
	t.check(bard.conc["targets"] == [GUARD] and Conditions.helpless(guard.state()) == "заворожён", "and named so")
	t.check(not sim.command(ALLY, "attack", {"target": GUARD}).contains("очарован"), "others may still strike")
	sim.hurt(guard, 1, false)
	t.check(guard.can_act() and not guard.has("charmed"), "one point of harm wakes it")
	sim.step()
	t.check(bard.conc.is_empty(), "nobody dreams: the concentration is free again")
	t.check(cast.call(BARD, guard.position, [14]) == "" and guard.can_act() and bard.conc.is_empty() and bard.slots == [4, 3, 1], "14+1 stands; the slot is spent")
	# The edge of the square, both ways.
	for entry: Array in [[Vector3(4.45, 0, 0), true], [Vector3(4.75, 0, 0), false], [Vector3(0, 0, 4.45), true], [Vector3(0, 0, -4.75), false]]:
		guard.ailments.clear()
		guard.position = MIDDLE + entry[0]
		cast.call(BARD, MIDDLE, [2])
		t.check(Ailments.spellbound(guard, "hypnotic") == entry[1], "%s from the middle: %s %s" % (entry + [sim.take_events()]))
		Powers.end_concentration(sim, bard, "choice")
	guard.position = MIDDLE
	Ailments.afflict(sim, guard, "blinded", 0, 0)
	cast.call(BARD, guard.position, [2])
	t.check(guard.can_act(), "the blind see no pattern")
	guard.ailments.clear()
	# Friends in it, by the table's own rule for blasts.
	_put(sim, ALLY, MIDDLE + Vector3(1, 0, 1))
	sim.friendly_fire = false
	cast.call(BARD, guard.position, [2, 2])
	t.check(ally.can_act() and not guard.can_act(), "friends are spared when the master says so")
	Powers.end_concentration(sim, bard, "choice")
	t.check(guard.can_act(), "letting go wakes everybody")
	sim.friendly_fire = true
	cast.call(BARD, guard.position, [2, 2])
	t.check(not ally.can_act() and sim.command(ALLY, "attack", {"target": GUARD}).contains("заворожён"), "otherwise they dream as well, and read why")
	Ailments.lift(sim, ally, "hypnotic")
	_put(sim, ALLY, Vector3(-6, 0, -7))
	# Two patterns on one guard: each ends on its own.
	second.face_towards(guard.position)
	var again: String = cast.call(3, guard.position, [2])
	t.check(again == "" and guard.ailments.size() == 2, "a second bard, a second spell: %s %s" % [again, sim.take_events()])
	Powers.end_concentration(sim, bard, "choice")
	t.check(not guard.can_act() and guard.ailments.size() == 1 and guard.ailments[0]["source"] == 3, "the end of the first leaves the second")
	second.conc["until"] = sim.tick + 2
	sim.step()
	t.check(not guard.can_act(), "a tick before the minute is over")
	sim.step()
	t.check(guard.can_act() and second.conc.is_empty(), "and on it")
	# The bard's own wits.
	cast.call(BARD, guard.position, [2])
	_dice(sim, [2])
	sim.hurt(bard, 5, false)
	t.check(guard.can_act() and bard.conc.is_empty(), "a blow that breaks concentration wakes the guard")
	_done(sim)
	t.groups_done += 1


func _waking() -> void:
	var sim: Match = await _party(["bard", "fighter"])
	var bard := _put(sim, BARD, Vector3(-9, 0, 0))
	var ally := _put(sim, ALLY, Vector3(-9, 0, 5))
	var guard := _put(sim, GUARD, MIDDLE)
	# Another hero's action.
	Ailments.afflict(sim, ally, "charmed", GUARD, 600, {"spell": "hypnotic"})
	_put(sim, BARD, Vector3(-9, 0, 4))
	t.check(sim.command(BARD, "use", {}) == "" and ally.can_act() and bard.attack_ready_at > sim.tick, "E beside a dreamer wakes him, for an action")
	# The foes help each other, unless a hero stands nearer.
	t.check(sim.game_master("spawn", {"what": "guard", "place": 0}) == "", "one more guard")
	var other: Actor = null
	for actor: Actor in sim.actors.values():
		if not actor.is_hero() and actor != guard:
			other = actor
	t.check(other != null, "a second guard")
	other.position = MIDDLE + Vector3(3.5, 0, 0)
	for brain: RefCounted in [sim.brains.get(other.id), sim.brains.get(GUARD)]:
		if brain != null:
			brain.search_until = 0
	Ailments.afflict(sim, guard, "charmed", BARD, 6000, {"spell": "hypnotic"})
	bard.conc = {"kind": "hypnotic", "until": sim.tick + 6000, "targets": [GUARD]}
	bard.hidden = 99
	ally.hidden = 99
	sim.take_events()
	var events: Array[Dictionary] = []
	for i in 150:
		events.append_array(_steps(sim, 1))
		await t.physics_frame
	t.check(_of(events, "shaken").size() == 1 and guard.can_act(), "a guard shakes the other awake")
	_done(sim)
	t.groups_done += 1


func _kept() -> void:
	var sim: Match = await _party(["bard", "fighter"])
	var bard: Actor = sim.actors[BARD]
	_put(sim, BARD, Vector3(-6, 0, -4))
	_put(sim, ALLY, Vector3(-6, 0, -6))
	var guard := _put(sim, GUARD, MIDDLE)
	t.check(_skill(sim, BARD, 1, ALLY) == "", "a die is given")
	bard.face_towards(guard.position)
	_dice(sim, [2])
	_skill(sim, BARD, 3, 0, guard.position)
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["bard", "fighter"])
	other.load_state(data)
	other.paused = false
	var twin: Actor = other.actors[BARD]
	t.check(twin.verses == 3 and Bard.holds_die(other, other.actors[ALLY]) and not other.actors[GUARD].can_act(), "dice, the given one and the dream are saved")
	Powers.end_concentration(other, twin, "choice")
	t.check(other.actors[GUARD].can_act(), "and the loaded spell ends like the old one")
	for key: String in ["verses", "bardic", "flees"]:
		t.check(twin.state().has(key), "the players see " + key)
	_done(sim)
	_done(other)
	t.groups_done += 1
