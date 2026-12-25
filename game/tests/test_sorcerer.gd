extends "res://tests/test_heroes.gd"
## The sorcerer: raw magic of any element, an orb that leaps, a dragon's breath lent to a
## friend, terror, points turned into slots and back, and Metamagic with its limits.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const Ailments := preload("res://sim/ailments.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")
const HERO := 1
const FRIEND := 2
const GUARD := 100
const LOOKOUT := 101


func run(tree: SceneTree) -> void:
	t = tree
	await _sheet()
	_table()
	await _burst()
	await _orb()
	await _element()
	await _font()
	await _innate()
	await _choice()
	await _careful()
	await _far_and_strange()
	await _strong()
	await _quick()
	await _silent()
	await _shield()
	await _breath()
	await _dread()
	await _friends_flee()
	await _sorcerer_kept()


func _pair(classes: Array = ["sorcerer"], away := 6.0) -> Match:
	var sim: Match = await _party(classes)
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(away, 0, 0), FREE)
	guard.max_hp = 300
	guard.hp = 300
	hero.face_towards(guard.position)
	if classes.size() > 1:
		_put(sim, FRIEND, FREE + Vector3(-3, 0, 0))
	return sim


func _second(sim: Match, at: Vector3, kind := "lookout", id := LOOKOUT) -> Actor:
	var foe: Actor = sim._spawn_monster(id, kind, at, FREE)
	sim.brains.erase(id)
	foe.position = at
	foe.max_hp = 300
	foe.hp = 300
	return foe


## Everything ready again, as if a round had passed.
func _fresh(sim: Match, who := HERO) -> void:
	var hero: Actor = sim.actors[who]
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.slot_lock_until = 0
	sim.dice._queue.clear()
	sim.take_events()


func _cast(sim: Match, number: int, alt: bool, faces: Array, target := 0, aim := Vector3.ZERO) -> String:
	_fresh(sim)
	_dice(sim, faces)
	return sim.command(HERO, "skill", {"n": number, "alt": alt, "target": target, "aim": aim})


func _shot(sim: Match, faces: Array, target := GUARD) -> Dictionary:
	_fresh(sim)
	sim.actors[target].sapped_until = 0
	_dice(sim, faces)
	var reason := sim.command(HERO, "attack", {"target": target, "aim": sim.actors[target].eye()})
	var found := _of(sim.take_events(), "attack")
	return {"reason": reason} if found.is_empty() else found[0]["data"]


## Makes these two options known and holds the first ready.
func _know(sim: Match, crafts: Array, ready: Array = []) -> void:
	var hero: Actor = sim.actors[HERO]
	hero.known.assign(crafts)
	hero.craft.assign(ready)
	hero.points = Stocks.full("sorcerer", "points")


func _sheet() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	t.check(hero.hp == 37 and Powers.armor(sim, hero) == 16 and hero.slots == [4, 3, 2], "Draconic Resilience: five more hit points, 10 + Dexterity + Charisma")
	t.check(hero.points == 5 and hero.innates == 2 and hero.element == "fire" and hero.known.size() == 2 and hero.craft.is_empty(), "five points, two surges, two options, nothing ready")
	t.check(int(hero.stats["con_save"]) == 5 and int(hero.stats["cha_save"]) == 7 and int(hero.stats["dex_save"]) == 2, "trained in Constitution and Charisma")
	t.check(Skills.bonus(C.HEROES["sorcerer"], "intimidation") == 7 and Skills.bonus(C.HEROES["sorcerer"], "arcana") == 4 and Skills.bonus(C.HEROES["sorcerer"], "stealth") == 2, "the blood speaks louder than books")
	t.check(sim.command(HERO, "skill", {"n": 0, "alt": false, "target": 0, "aim": Vector3.ZERO}) != "" and sim.command(HERO, "skill", {"n": 4, "alt": true, "target": 0, "aim": Vector3.ZERO}) != "", "nothing else answers")
	var state := hero.state()
	t.check(state["sorcery"]["points"] == 5 and not sim.actors[GUARD].state().has("sorcery"), "the snapshot carries it for sorcerers only")
	_done(sim)
	t.groups_done += 1


func _table() -> void:
	t.check(Sorcery.faults().is_empty(), "the table is sound: %s" % [Sorcery.faults()])
	# Which option changes which spell: every pair, as the book has it.
	var fits := {
		"careful": ["sorcerer_fireball", "dread"], "heightened": ["sorcerer_fireball", "dread"],
		"distant": ["sorcerous_burst", "chromatic_orb", "dragon_breath", "sorcerer_fireball"],
		"empowered": ["sorcerous_burst", "chromatic_orb", "sorcerer_fireball"], "extended": ["dragon_breath", "dread"],
		"quickened": ["sorcerous_burst", "chromatic_orb", "sorcerer_fireball", "dread"], "seeking": ["sorcerous_burst", "chromatic_orb"],
		"subtle": ["sorcerous_burst", "chromatic_orb", "dragon_breath", "sorcerer_fireball", "dread"], "transmuted": ["sorcerer_fireball"]}
	for craft: String in Sorcery.CRAFTS:
		for spell: String in Sorcery.SPELLS:
			t.check((Sorcery.misfit(craft, spell, "cold") == "") == (spell in fits[craft]), "%s on %s: %s" % [craft, spell, Sorcery.misfit(craft, spell, "cold")])
	t.check(Sorcery.misfit("transmuted", "sorcerer_fireball", "fire") != "" and Sorcery.misfit("transmuted", "sorcerer_fireball", "psychic") != "", "fire into fire is no change, and thought is not an element")
	# Pairs: one to a spell unless an option itself says otherwise.
	var pairs := 0
	for a: String in Sorcery.CRAFTS:
		for b: String in Sorcery.CRAFTS:
			if a < b:
				pairs += 1
				t.check(Sorcery.together(a, b) == (a in ["empowered", "seeking"] or b in ["empowered", "seeking"]), "%s with %s" % [a, b])
	t.check(pairs == 36, "every pair was asked")
	# The key turns through them.
	var turns: Array = []
	var now: Array = []
	for i in 4:
		now = Sorcery.next_ready(["careful", "empowered"], now)
		turns.append(now)
	t.check(turns == [["careful"], ["empowered"], ["careful", "empowered"], []], "first, second, both, none: %s" % [turns])
	t.check(Sorcery.next_ready(["careful", "quickened"], ["quickened"]) == [], "two that exclude each other are never ready together")
	# A cone is as wide as it is far.
	for case: Array in [[4.49, 0.0, true], [4.51, 0.0, false], [4.0, 1.99, true], [4.0, 2.01, false], [-0.5, 0.0, false], [0.0, 0.0, false]]:
		t.check(Sorcery.in_cone(Vector3.ZERO, Vector3.FORWARD, 4.5, Vector3(case[1], 0, -case[0]), 0.0) == case[2], "cone at %s" % [case])
	t.check(Sorcery.spared(1, [[2, 30, true], [51, 5, false], [1, 37, true], [3, 4, true], [4, 12, true]]) == [1, 3, 4, 2], "the caster, then whoever has least; a dog last")
	t.check(Sorcery.weak_dice([8, 8], 8) == [] and Sorcery.weak_dice([4, 8], 8) == [] and Sorcery.weak_dice([2, 8], 8) == [0] and Sorcery.weak_dice([1, 1, 1, 1, 1, 6], 6).size() == 4, "a point is spent only on dice worth it, four at most")
	t.groups_done += 1


func _burst() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var hit := _shot(sim, [8, 3, 4])
	t.check(hit["hit"] and hit["bonus"] == 7 and hit["damage"] == 7 and hit["weapon"] == "Вспышка силы", "8 + 7 is exactly the armour class; 2d8 and nothing more: %s" % [hit])
	t.check(hero.attack_ready_at == sim.tick + C.SORCERER_INTERVAL and hero.slots == [4, 3, 2] and hero.points == 5, "a cantrip costs only the action")
	t.check(not _shot(sim, [7])["hit"], "one less misses")
	# Eights burst, and the new dice may burst as well, four times at most.
	hit = _shot(sim, [10, 8, 3, 5])
	t.check(hit["faces"] == [8, 3, 5] and hit["damage"] == 16 and hit["first"] == 2, "an eight adds a die: %s" % [hit])
	hit = _shot(sim, [10, 8, 8, 8, 8, 8, 8, 8])
	t.check(hit["faces"].size() == 6 and hit["damage"] == 48, "no more than Charisma allows: %s" % [hit["faces"]])
	hit = _shot(sim, [20, 1, 1, 8, 1, 2])
	t.check(hit["crit"] and hit["faces"] == [1, 1, 8, 1, 2], "a critical hit doubles the first dice, not the added ones")
	# The first moment after recovery, and one tick before.
	_shot(sim, [10, 1, 1])
	hero.attack_ready_at = sim.tick + C.INPUT_BUFFER_TICKS + 1
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()}) != "", "too early")
	# Range.
	hero.position = FREE + Vector3(0, 60, 0)
	for case: Array in [[Arms.ALL["sorcerous_burst"]["far"] - 0.05, ""], [Arms.ALL["sorcerous_burst"]["far"] + 0.05, "Слишком далеко"]]:
		_fresh(sim)
		t.check(sim.command(HERO, "attack", {"target": 0, "aim": hero.eye() + Vector3(0, 0, case[0])}) == case[1], "at %.2f m" % case[0])
	_put(sim, HERO, FREE)
	# A foe at the elbow spoils it, a wall stops it.
	var near := _second(sim, FREE + Vector3(0, 0, 1.0))
	t.check(_shot(sim, [15, 3, 1])["face"] == 3, "with a foe beside the caster the worse die counts")
	near.capture()
	_put(sim, HERO, Vector3(-11.0, 0, 6))
	_put(sim, GUARD, Vector3(-13.2, 0, 6))
	await t.physics_frame
	_fresh(sim)
	sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()})
	var seen := sim.take_events()
	t.check(_of(seen, "attack").is_empty() and _of(seen, "wall").size() == 1, "a wall takes it")
	# The rope: fire cuts it, thought does not.
	_put(sim, HERO, C.ROPE_POINT + Vector3(-3, -1.2, -1))
	hero.element = "psychic"
	_fresh(sim)
	t.check(sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": C.ROPE_POINT}).contains("стихию") and hero.attack_ready_at == 0, "hemp has no mind, and nothing is spent")
	hero.element = "acid"
	_dice(sim, [15, 4, 4])
	t.check(sim.command(HERO, "attack", {"target": 0, "rope": true, "aim": C.ROPE_POINT}) == "" and sim.cargo != "intact", "acid eats through it")
	_done(sim)
	t.groups_done += 1


func _orb() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var other := _second(sim, FREE + Vector3(6, 0, 3))
	t.check(_cast(sim, 1, false, [10, 1, 2, 3], GUARD) == "" and hero.slots == [3, 3, 2], "a slot of the first circle")
	var seen := sim.take_events()
	t.check(_of(seen, "attack").size() == 1 and _of(seen, "attack")[0]["data"]["damage"] == 6 and other.hp == 300, "three different dice: it stays where it struck")
	# Two alike.
	_cast(sim, 1, false, [10, 4, 2, 4, 9, 5, 5, 5], GUARD)
	seen = sim.take_events()
	var hits := _of(seen, "attack")
	t.check(hits.size() == 2 and hits[1]["data"]["target"] == LOOKOUT and hits[1]["data"]["damage"] == 15, "two dice alike send it on with new dice: %s" % [hits])
	t.check(_of(seen, "orb").size() == 2 and _of(seen, "orb")[1]["data"]["from"] == guard.eye(), "and it flies from the one it left")
	# From the first circle it leaps once, whatever the dice show.
	var third := _second(sim, FREE + Vector3(6, 0, -3), "guard", 103)
	_cast(sim, 1, false, [10, 4, 4, 4, 10, 5, 5, 5, 10, 6, 6, 6], GUARD)
	t.check(_of(sim.take_events(), "attack").size() == 2, "the first circle leaps once")
	hero.slots = [0, 1, 0]
	_cast(sim, 1, false, [10, 4, 4, 4, 1, 10, 5, 5, 5, 1, 10, 6, 6, 6, 6], GUARD)
	seen = _of(sim.take_events(), "attack")
	t.check(seen.size() == 3 and seen[0]["data"]["faces"].size() == 4 and hero.slots == [0, 0, 0], "from the second circle: a die more, a leap more: %d" % seen.size())
	var struck := seen.map(func(entry: Dictionary) -> int: return entry["data"]["target"])
	t.check(struck.size() == 3 and struck[0] != struck[1] and struck[1] != struck[2] and struck[0] != struck[2], "nobody is struck twice")
	# A miss ends it; a miss never leaps.
	hero.slots = [4, 3, 2]
	_cast(sim, 1, false, [2], GUARD)
	t.check(_of(sim.take_events(), "attack").size() == 1 and hero.slots == [3, 3, 2], "a miss costs the slot and goes nowhere")
	# Nobody within nine metres.
	_put(sim, LOOKOUT, FREE + Vector3(6, 0, 3) + Vector3(0, 0, 60))
	third.capture()
	other.position = guard.position + Vector3(0, 0, C.ORB_LEAP + 0.05)
	_cast(sim, 1, false, [10, 4, 4, 4], GUARD)
	t.check(_of(sim.take_events(), "attack").size() == 1, "5 cm beyond the leap")
	other.position = guard.position + Vector3(0, 0, C.ORB_LEAP - 0.05)
	_cast(sim, 1, false, [10, 4, 4, 4, 10, 1, 2, 3], GUARD)
	seen = sim.take_events()
	t.check(_of(seen, "orb").size() == (2 if sim.line_clear(guard.eye(), other.eye()) else 1), "5 cm within it")
	# Refusals cost nothing.
	hero.slots = [4, 3, 2]
	hero.element = "psychic"
	t.check(_cast(sim, 1, false, [], GUARD).contains("разума") and hero.slots == [4, 3, 2], "an orb is not made of thought")
	hero.element = "fire"
	t.check(_cast(sim, 1, false, [], 0) != "" and _cast(sim, 1, false, [], HERO) != "" and hero.slots == [4, 3, 2], "it needs a foe")
	hero.slots = [0, 0, 0]
	t.check(_cast(sim, 1, false, [], GUARD).contains("ячеек") and hero.attack_ready_at == 0, "and a slot")
	_done(sim)
	t.groups_done += 1


func _element() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var seen: Array = []
	for i in Sorcery.ELEMENTS.size():
		seen.append(hero.element)
		t.check(_cast(sim, 1, true, []) == "" and hero.attack_ready_at == 0 and hero.bonus_ready_at == 0, "changing it costs nothing")
	t.check(seen == Sorcery.ELEMENTS.keys() and hero.element == "fire", "seven kinds and round again: %s" % [seen])
	# What the target is made of matters.
	guard.stats = guard.stats.duplicate()
	guard.stats["resist"] = ["cold"]
	guard.stats["vulnerable"] = ["lightning"]
	guard.stats["immune"] = ["poison"]
	for case: Array in [["cold", 4], ["lightning", 18], ["poison", 0], ["acid", 9]]:
		hero.element = case[0]
		t.check(_shot(sim, [10, 5, 4])["damage"] == case[1], "9 of %s is %d" % case)
	_done(sim)
	t.groups_done += 1


func _font() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var make := func(circle: int, undo := false) -> String:
		_fresh(sim)
		return sim.command(HERO, "font", {"circle": circle, "undo": undo})
	hero.slots = [0, 0, 0]
	for case: Array in [[1, 2], [2, 3], [3, 5]]:
		hero.points = case[1] - 1
		t.check(make.call(case[0]) != "" and hero.points == case[1] - 1 and hero.slots == [0, 0, 0], "circle %d is not to be had for %d" % [case[0], case[1] - 1])
		hero.points = case[1]
		t.check(make.call(case[0]) == "" and hero.points == 0 and hero.slots[case[0] - 1] == 1, "circle %d costs %d" % case)
		t.check(hero.bonus_ready_at == sim.tick + C.BONUS_TICKS and hero.attack_ready_at == 0, "with a bonus action")
		hero.slots = [0, 0, 0]
	hero.points = 5
	hero.bonus_ready_at = sim.tick + 1
	t.check(sim.command(HERO, "font", {"circle": 1, "undo": false}) != "" and hero.points == 5, "one tick too early")
	# And back, with no action at all.
	hero.slots = [1, 1, 1]
	t.check(make.call(1, true).contains("полный") and hero.slots == [1, 1, 1], "a full pool takes nothing")
	hero.points = 0
	t.check(make.call(2, true) == "" and hero.points == 2 and hero.slots == [1, 0, 1] and hero.bonus_ready_at == 0, "a slot of the second circle is two points")
	t.check(make.call(2, true) != "" and hero.points == 2, "the same slot is not undone twice")
	hero.points = 4
	t.check(make.call(3, true) == "" and hero.points == 5, "never more than five")
	for wrong: int in [0, 4, -1, 99]:
		t.check(make.call(wrong) != "" and make.call(wrong, true) != "", "no circle %d" % wrong)
	t.check(sim.command(GUARD, "font", {"circle": 1, "undo": false}) != "", "a foe has no such spring")
	# More slots than the table gives is allowed until the next long rest.
	hero.refill()
	hero.points = 2
	make.call(1)
	t.check(hero.slots == [5, 3, 2], "a slot beyond the usual four")
	hero.refill()
	t.check(hero.slots == [4, 3, 2] and hero.points == 5, "gone after a long rest")
	# A short rest gives back two, once.
	hero.points = 1
	sim.Rest.gives(sim)
	t.check(hero.points == 3 and hero.restored, "Sorcerous Restoration")
	sim.Rest.gives(sim)
	t.check(hero.points == 3, "once until a long rest")
	hero.refill()
	sim.Rest.gives(sim)
	t.check(not hero.restored, "a full pool does not use it up")
	_done(sim)
	t.groups_done += 1


func _innate() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	t.check(_cast(sim, 2, true, []) == "" and hero.innates == 1 and hero.innate_until == sim.tick + C.INNATE_TICKS and hero.attack_ready_at == 0, "a bonus action and one use")
	t.check(_cast(sim, 2, true, []) != "" and hero.innates == 1, "not twice at once")
	t.check(_shot(sim, [3, 12, 1, 2])["face"] == 12, "advantage on the attacks of spells")
	t.check(_cast(sim, 1, false, [3, 12, 1, 2, 3], GUARD) == "" and _of(sim.take_events(), "attack")[0]["data"]["face"] == 12, "the orb as well")
	t.check(Sorcerer.dc(sim, hero) == 16, "harder to resist")
	hero.innate_until = sim.tick + 1
	_steps(sim, 1)
	t.check(hero.innate_until == 0 and Sorcerer.dc(sim, hero) == 15 and _shot(sim, [3, 12, 1, 2])["face"] == 3, "gone at the very tick")
	hero.innates = 0
	t.check(_cast(sim, 2, true, []).contains("отдых"), "and then it needs a rest")
	_done(sim)
	t.groups_done += 1


func _choice() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var learn := func(craft: String) -> String: return sim.command(HERO, "learn", {"craft": craft})
	t.check(learn.call("subtle") == "" and hero.known == ["quickened", "subtle"], "the oldest of the two gives way: %s" % [hero.known])
	t.check(learn.call("subtle") != "" and learn.call("nonsense") != "" and hero.known.size() == 2, "not the same one twice, nor one that is not")
	hero.craft.assign(["subtle"])
	learn.call("seeking")
	t.check(hero.craft.is_empty(), "nothing stays ready that is no longer known")
	# Readying costs nothing; what cannot be paid for is passed over.
	hero.points = 1
	hero.known.assign(["heightened", "careful"])
	t.check(_cast(sim, 4, false, []) == "" and hero.craft == ["careful"], "two points short of the first, straight to the second")
	t.check(_cast(sim, 4, false, []) == "" and hero.craft.is_empty(), "and off again")
	hero.points = 0
	t.check(_cast(sim, 4, false, []) != "" and hero.craft.is_empty(), "with nothing left nothing is offered")
	# Used once, the choice is made.
	_know(sim, ["seeking", "careful"], ["seeking"])
	_shot(sim, [2, 15, 1, 2])
	t.check(hero.crafted and learn.call("subtle").contains("до первого"), "after the first use it is settled")
	hero.refill()
	t.check(hero.crafted, "a rest does not reopen it")
	# On pause one may still choose.
	hero.crafted = false
	sim.set_paused(true) if sim.has_method("set_paused") else sim.set("paused", true)
	t.check(learn.call("distant") == "", "a choice, not an action")
	_done(sim)
	t.groups_done += 1


func _careful() -> void:
	var sim: Match = await _pair(["sorcerer", "fighter"], 8.0) # the caster stands outside the fire
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, FRIEND, guard.position + Vector3(0, 0, 1.5))
	_know(sim, ["careful", "distant"], ["careful"])
	var dice := [6, 6, 6, 6, 6, 6, 6, 6]
	t.check(_cast(sim, 3, false, dice + [1, 1, 1], GUARD, guard.at_height(0.9)) == "", "a fireball over a friend")
	var blast: Dictionary = _of(sim.take_events(), "blast")[0]["data"]
	t.check(friend.hp == friend.max_hp and guard.hp == 300 - 48, "the friend is untouched, the foe takes it all")
	t.check(blast["victims"].any(func(entry: Dictionary) -> bool: return entry["actor"] == FRIEND and entry.get("spared", false)), "and everybody is told")
	t.check(hero.points == 4 and hero.craft.is_empty() and hero.slots == [4, 3, 1], "one point; the next spell is plain again")
	# Without it the friend burns.
	_cast(sim, 3, false, dice + [1, 1, 1], GUARD, guard.at_height(0.9))
	t.check(friend.hp < friend.max_hp or friend.dying, "a plain one spares nobody")
	# It cannot be applied to what allows no save, and then costs nothing.
	hero.craft.assign(["careful"])
	hero.slots = [4, 3, 2]
	_shot(sim, [10, 1, 2])
	t.check(hero.points == 4 and hero.craft == ["careful"], "a burst has nothing to be careful about")
	# Not enough points: refused before the slot is gone.
	hero.points = 0
	t.check(_cast(sim, 3, false, [], GUARD, guard.at_height(0.9)).contains("снят") and hero.slots == [4, 3, 2] and hero.craft.is_empty(), "no points, no careless fire either")
	_done(sim)
	t.groups_done += 1


func _far_and_strange() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	# Distant.
	_put(sim, GUARD, FREE + Vector3(0, 0, 0))
	hero.position = FREE + Vector3(0, 27.05, 0)
	hero.stats["ac"] = 16
	_know(sim, ["distant", "transmuted"])
	hero.position.y = 0
	var far := FREE + Vector3(0, 40, 0)
	hero.position = far
	guard.position = far + Vector3(0, 0, C.ORB_RANGE + 0.05)
	t.check(_cast(sim, 1, false, [], GUARD).contains("далеко") and hero.slots == [4, 3, 2], "5 cm too far")
	hero.craft.assign(["distant"])
	t.check(_cast(sim, 1, false, [10, 1, 2, 3], GUARD) == "" and hero.points == 4, "twice as far for a point")
	guard.position = far + Vector3(0, 0, C.ORB_RANGE * 2 + 0.05)
	hero.craft.assign(["distant"])
	t.check(_cast(sim, 1, false, [], GUARD).contains("54") and hero.points == 4 and hero.craft == ["distant"], "and no farther; a refusal keeps it ready")
	# Transmuted: the ball is made of the chosen element, and does not light a rope.
	_put(sim, HERO, FREE)
	_put(sim, GUARD, FREE + Vector3(8, 0, 0), FREE)
	guard.stats = guard.stats.duplicate()
	guard.stats["resist"] = ["cold"]
	guard.hp = 300
	hero.element = "cold"
	hero.craft.assign(["transmuted"])
	_cast(sim, 3, false, [3, 3, 3, 3, 3, 3, 3, 3, 1], GUARD, guard.at_height(0.9))
	t.check(guard.hp == 300 - 12 and hero.points == 3, "24 of cold against resistance is 12: %d" % guard.hp)
	hero.element = "fire"
	hero.craft.assign(["transmuted"])
	_cast(sim, 3, false, [3, 3, 3, 3, 3, 3, 3, 3, 1], GUARD, guard.at_height(0.9))
	t.check(guard.hp == 300 - 36 and hero.points == 3 and hero.craft == ["transmuted"], "fire into fire is not paid for")
	hero.slots = [4, 3, 2]
	for case: Array in [["cold", 0], ["fire", 1]]:
		sim.burn_at = 0
		sim.cargo = "intact"
		_put(sim, HERO, C.ROPE_POINT + Vector3(-9, -1.2, -1))
		hero.element = case[0]
		hero.craft.assign(["transmuted"])
		hero.points = 5
		_cast(sim, 3, false, [], 0, C.ROPE_POINT + Vector3(-1, -0.4, 0))
		t.check((sim.burn_at > 0) == (case[1] == 1), "%s and the rope" % case[0])
	_done(sim)
	t.groups_done += 1


func _strong() -> void:
	var sim: Match = await _pair(["sorcerer"], 8.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var other := _second(sim, FREE + Vector3(9.5, 0, 0))
	# Heightened: the one nearest the middle saves with disadvantage, only that one.
	_know(sim, ["heightened", "empowered"], ["heightened"])
	guard.stats = guard.stats.duplicate()
	guard.stats["dex_save"] = 0
	other.stats = other.stats.duplicate()
	other.stats["dex_save"] = 0
	_cast(sim, 3, false, [1, 1, 1, 1, 1, 1, 1, 1, 20, 2, 20], GUARD, guard.at_height(0.9))
	var victims: Array = _of(sim.take_events(), "blast")[0]["data"]["victims"]
	t.check(victims.size() == 2 and victims[0]["actor"] == GUARD and victims[0]["face"] == 2 and victims[1]["face"] == 20 and hero.points == 3, "two dice for the first, one for the other: %s" % [victims])
	# Empowered: the weak dice are thrown again, four at most, and only when it pays.
	hero.craft.assign(["empowered"])
	var hit := _shot(sim, [10, 1, 7, 6])
	t.check(hit["faces"] == [6, 7] and hero.points == 2 and hero.craft.is_empty(), "one die again, one point: %s" % [hit])
	hero.craft.assign(["empowered"])
	hit = _shot(sim, [10, 7, 7])
	t.check(hit["faces"] == [7, 7] and hero.points == 2 and hero.craft == ["empowered"], "good dice are left alone, and it stays ready")
	hit = _shot(sim, [2])
	t.check(not hit["hit"] and hero.points == 2, "a miss rolls no damage")
	hit = _shot(sim, [10, 1, 1, 8, 1, 3])
	t.check(hit["faces"] == [8, 1, 3] and hit["first"] == 2, "a new eight bursts too: %s" % [hit])
	# Together: careful and empowered on one ball are two points.
	_know(sim, ["heightened", "empowered"], ["heightened", "empowered"])
	hero.slots = [4, 3, 2]
	_cast(sim, 3, false, [1, 1, 1, 1, 1, 1, 1, 1, 6, 6, 6, 6], GUARD, guard.at_height(0.9))
	t.check(hero.points == 2 and _of(sim.take_events(), "fireball")[0]["data"]["total"] == 28 and hero.craft.is_empty(), "both were paid for: %d left" % hero.points)
	# Seeking: a miss once more; the new die stands even when it is worse.
	_know(sim, ["seeking", "distant"], ["seeking"])
	hit = _shot(sim, [2, 12, 3, 4])
	t.check(hit["hit"] and hit["face"] == 12 and hero.points == 4, "a miss thrown again")
	hero.craft.assign(["seeking"])
	t.check(_shot(sim, [12, 3, 4])["hit"] and hero.points == 4 and hero.craft == ["seeking"], "a hit does not need it")
	hero.inspiration = true
	hit = _shot(sim, [2, 3, 15, 3, 4])
	t.check(hit["face"] == 15 and hero.points == 3 and not hero.inspiration, "points first, inspiration after")
	_done(sim)
	t.groups_done += 1


func _quick() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_know(sim, ["quickened", "careful"], ["quickened"])
	_fresh(sim)
	hero.attack_ready_at = sim.tick + 40
	_dice(sim, [10, 3, 4])
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()}) == "" and hero.points == 3 and hero.attack_ready_at == sim.tick + 40, "a burst while the action is still on its way")
	t.check(hero.bonus_ready_at == sim.tick + C.BONUS_TICKS and hero.slot_lock_until == sim.tick + C.SLOT_LOCK_TICKS, "the bonus action, and no slot for a round")
	# So no spell of a circle may follow it.
	hero.attack_ready_at = 0
	t.check(sim.command(HERO, "skill", {"n": 1, "alt": false, "target": GUARD, "aim": Vector3.ZERO}).contains("чейку") and hero.slots == [4, 3, 2], "a slot after a quickened cantrip is refused")
	_dice(sim, [10, 3, 4])
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()}) == "", "a plain cantrip is not")
	# Nor may it follow a spell of a circle.
	_know(sim, ["quickened", "careful"])
	_cast(sim, 1, false, [10, 1, 2, 3], GUARD)
	hero.craft.assign(["quickened"])
	hero.attack_ready_at = 0
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()}).contains("ускорить") and hero.points == 5, "after a slot nothing is quickened")
	# A quickened fireball leaves the action free.
	hero.craft.assign(["quickened"])
	_cast(sim, 3, false, [], GUARD, guard.at_height(0.9))
	t.check(hero.points == 3 and hero.slots[2] == 1 and hero.attack_ready_at == 0, "a fireball with a bonus action")
	hero.craft.assign(["quickened"])
	hero.slot_lock_until = 0
	hero.bonus_ready_at = sim.tick + 1
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye()}) != "" and hero.points == 3, "the bonus action must be back")
	_done(sim)
	t.groups_done += 1


func _silent() -> void:
	var sim: Match = await _pair(["sorcerer"], 8.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_know(sim, ["subtle", "careful"], ["subtle"])
	hero.hidden = 18
	_cast(sim, 3, false, [], GUARD, guard.at_height(0.9))
	t.check(hero.hidden == 18 and hero.points == 4 and _of(sim.take_events(), "fireball")[0]["data"]["quiet"], "nobody saw where it came from")
	_cast(sim, 3, false, [], GUARD, guard.at_height(0.9))
	t.check(hero.hidden == 0, "a spoken one gives the caster away")
	hero.hidden = 18
	hero.craft.assign(["subtle"])
	_shot(sim, [10, 1, 1])
	t.check(hero.hidden == 0, "an attack gives it away however quiet")
	_done(sim)
	t.groups_done += 1


## The same Shield as the wizard's: only when it saves, with a slot, once a round.
func _shield() -> void:
	var sim: Match = await _pair(["sorcerer"], 1.2)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var blow := func(face: int) -> Dictionary:
		hero.hp = hero.max_hp
		hero.shield_until = 0
		hero.reaction_ready_at = 0
		sim.dice._queue.clear()
		sim.dice.script_faces([face, 4])
		sim.take_events()
		sim.Blows.strike(sim, guard, hero, "Молот", 1, 8, 3, false, {"type": "bludgeoning"})
		return _of(sim.take_events(), "attack")[0]["data"]
	var struck: Dictionary = blow.call(11) # 11 + 5 = 16, the very armour class
	t.check(not struck["hit"] and hero.slots[0] == 3 and hero.shield_until > sim.tick and hero.hp == hero.max_hp, "a blow that just reaches is stopped for a slot: %s" % [struck])
	struck = blow.call(15) # 20 against 21
	t.check(not struck["hit"] and hero.slots[0] == 2, "so is one a point short of the raised armour")
	struck = blow.call(16) # 21 against 21
	t.check(struck["hit"] and hero.slots[0] == 2 and hero.shield_until <= sim.tick, "no slot goes where it would not help")
	struck = blow.call(10)
	t.check(not struck["hit"] and hero.slots[0] == 2, "nor on a miss")
	hero.slots = [0, 0, 0]
	struck = blow.call(12)
	t.check(struck["hit"], "without slots there is no shield")
	hero.refill()
	hero.react = "off"
	struck = blow.call(12)
	t.check(struck["hit"] and hero.slots[0] == 4, "nor when it was told to wait")
	_done(sim)
	t.groups_done += 1


func _breath() -> void:
	var sim: Match = await _pair(["sorcerer", "fighter"], 3.0)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	hero.element = "cold"
	t.check(_cast(sim, 2, false, []) == "" and hero.slots == [4, 2, 2] and hero.bonus_ready_at > sim.tick and hero.attack_ready_at == 0, "on oneself, with a bonus action")
	t.check(Sorcerer.breath_of(sim, hero) == hero and hero.conc["element"] == "cold", "and it needs concentration")
	# The same key breathes out: an action, no slot.
	_dice(sim, [6, 6, 6, 1])
	t.check(sim.command(HERO, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO}) == "" and guard.hp == 300 - 18 and hero.slots == [4, 2, 2], "3d6 in a cone")
	t.check(hero.attack_ready_at == sim.tick + C.SORCERER_INTERVAL and friend.hp == friend.max_hp, "an action; who stands behind is safe")
	t.check(sim.command(HERO, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO}) != "", "not again before the action is back")
	_fresh(sim)
	_dice(sim, [6, 6, 6, 20])
	sim.command(HERO, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO})
	t.check(guard.hp == 300 - 18 - 9, "half on a save")
	hero.element = "acid"
	t.check(hero.conc["element"] == "cold", "the breath keeps what it was made of")
	# Lent to a friend: by touch.
	_put(sim, FRIEND, FREE + Vector3(0, 0, C.REACH + friend.radius + 0.05))
	hero.conc = {}
	hero.slots = [4, 3, 2]
	t.check(_cast(sim, 2, false, [], FRIEND).contains("касание") and hero.slots == [4, 3, 2], "5 cm out of reach")
	_put(sim, FRIEND, FREE + Vector3(0, 0, C.REACH + friend.radius - 0.05))
	t.check(_cast(sim, 2, false, [], FRIEND) == "" and Sorcerer.breath_of(sim, friend) == hero and Sorcerer.breath_of(sim, hero) == null, "within it")
	t.check(sim.snapshot(false, FRIEND)["actors"].filter(func(entry: Dictionary) -> bool: return entry["id"] == FRIEND)[0]["breath"] == "acid", "and everybody sees whose mouth smokes")
	_put(sim, FRIEND, guard.position + Vector3(-2.0, 0, 0), guard.position)
	_fresh(sim, FRIEND)
	var hp := guard.hp
	_dice(sim, [4, 4, 4, 1])
	t.check(sim.command(FRIEND, "use", {}) == "" and guard.hp == hp - 12 and friend.attack_ready_at == sim.tick + C.SORCERER_INTERVAL, "the fighter breathes acid with E")
	# Distant: nine metres. Not a dog, not a foe.
	hero.conc = {}
	_know(sim, ["distant", "extended"], ["distant"])
	_put(sim, FRIEND, FREE + Vector3(0, 0, 8.9 + friend.radius))
	t.check(_cast(sim, 2, false, [], FRIEND) == "" and hero.points == 4, "from nine metres away")
	hero.craft.assign(["extended"])
	_cast(sim, 2, false, [], 0)
	t.check(int(hero.conc["until"]) == sim.tick + C.BREATH_TICKS * 2 and hero.conc["firm"], "two minutes, and held more firmly")
	sim.dice._queue.clear()
	_dice(sim, [2, 15])
	Powers.concentration_damage(sim, hero, 10)
	t.check(not hero.conc.is_empty(), "advantage on keeping it")
	# Elements a dragon has not.
	for element: String in ["thunder", "psychic"]:
		hero.conc = {}
		hero.element = element
		hero.slots = [4, 3, 2]
		t.check(_cast(sim, 2, false, [], 0).contains("не дышит") and hero.slots == [4, 3, 2], "no %s" % element)
	# It ends with the one who bears it, and with the caster's concentration.
	hero.element = "fire"
	_put(sim, FRIEND, FREE + Vector3(0, 0, 1.2))
	_cast(sim, 2, false, [], FRIEND)
	friend.hp = 0
	friend.dying = true
	friend.fall_out()
	_steps(sim, 1)
	t.check(hero.conc.is_empty(), "nobody left to breathe it")
	# The words ignite a rope only when the breath is fire.
	_put(sim, HERO, C.ROPE_POINT + Vector3(-2.5, -1.2, 0), C.ROPE_POINT)
	hero.slots = [4, 3, 2]
	_cast(sim, 2, false, [], 0)
	_fresh(sim)
	var said := sim.command(HERO, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO})
	t.check(said == "" and sim.burn_at > 0, "fire takes the rope")
	_done(sim)
	t.groups_done += 1


func _dread() -> void:
	var sim: Match = await _pair(["sorcerer"], 4.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var other := _second(sim, FREE + Vector3(7, 0, 1))
	await t.physics_frame
	var from := guard.position
	t.check(_cast(sim, 3, true, [1, 20]) == "" and hero.slots == [4, 3, 1], "a slot of the third circle")
	t.check(Ailments.spellbound(guard, "dread", HERO) and not other.has("frightened"), "one fails, one stands")
	t.check(guard.flee_until > sim.tick and guard.attack_ready_at == sim.tick + C.ROUND, "and spends the round running")
	_steps(sim, 100)
	t.check(guard.position.distance_to(hero.position) > from.distance_to(hero.position) + 3.0, "far away: %.1f m" % guard.position.distance_to(hero.position))
	t.check(sim.command(HERO, "drop", {}) == "" and not guard.has("frightened"), "let go, it ends")
	# Out of sight at the end of a turn: a save.
	_put(sim, GUARD, FREE + Vector3(4, 0, 0), FREE)
	other.capture()
	hero.slots = [4, 3, 2]
	_cast(sim, 3, true, [1])
	guard.flee_until = 0
	guard.position = Vector3(-13.2, 0, 6)
	_put(sim, HERO, Vector3(-11.0, 0, 6))
	await t.physics_frame
	hero.conc["turns"][GUARD] = sim.tick + 1
	sim.dice._queue.clear()
	_dice(sim, [20])
	_steps(sim, 1)
	t.check(not guard.has("frightened") and hero.conc.is_empty(), "behind a wall it comes to, and the spell is over")
	# In sight there is no save, only another run.
	_put(sim, HERO, FREE)
	_put(sim, GUARD, FREE + Vector3(4, 0, 0), FREE)
	hero.slots = [4, 3, 2]
	_cast(sim, 3, true, [1])
	guard.flee_until = 0
	hero.conc["turns"][GUARD] = sim.tick + 1
	sim.dice._queue.clear()
	_dice(sim, [20])
	_steps(sim, 1)
	t.check(guard.has("frightened") and guard.flee_until > sim.tick and sim.dice.queued() == 1, "in plain sight it runs again without a roll")
	# Whom Metamagic changes.
	Powers.end_concentration(sim, hero, "choice")
	_put(sim, GUARD, FREE + Vector3(4, 0, 0), FREE)
	_know(sim, ["heightened", "extended"], ["heightened"])
	hero.slots = [4, 3, 2]
	_cast(sim, 3, true, [20, 2])
	t.check(guard.has("frightened") and hero.points == 3, "with disadvantage the lower die counts")
	Powers.end_concentration(sim, hero, "choice")
	_put(sim, GUARD, FREE + Vector3(4, 0, 0), FREE)
	hero.craft.assign(["extended"])
	_cast(sim, 3, true, [1])
	t.check(int(hero.conc["until"]) == sim.tick + C.DREAD_TICKS * 2 and guard.ailments[0]["until"] == sim.tick + C.DREAD_TICKS * 2, "two minutes of it")
	# Nobody in the cone: the slot is gone, no thread is held.
	Powers.end_concentration(sim, hero, "choice")
	hero.slots = [4, 3, 1]
	_put(sim, GUARD, FREE + Vector3(-4, 0, 0), FREE)
	hero.face_towards(FREE + Vector3(5, 0, 0))
	t.check(_cast(sim, 3, true, []) == "" and hero.conc.is_empty() and hero.slots == [4, 3, 0], "into empty air")
	_done(sim)
	t.groups_done += 1


## A friend in the cone runs as well and does not obey until the run is over.
func _friends_flee() -> void:
	var sim: Match = await _pair(["sorcerer", "fighter"], 4.0)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	_put(sim, FRIEND, FREE + Vector3(3, 0, 1), FREE)
	await t.physics_frame
	sim.friendly_fire = false
	_cast(sim, 3, true, [1, 1, 1])
	t.check(not friend.has("frightened"), "where friends are safe they are safe from this too")
	Powers.end_concentration(sim, hero, "choice")
	sim.friendly_fire = true
	hero.slots = [4, 3, 2]
	_know(sim, ["careful", "distant"], ["careful"])
	_put(sim, GUARD, FREE + Vector3(4, 0, 0), FREE)
	_cast(sim, 3, true, [1, 1, 1])
	t.check(not friend.has("frightened") and sim.actors[GUARD].has("frightened"), "a careful one leaves them be")
	Powers.end_concentration(sim, hero, "choice")
	hero.craft.clear()
	_cast(sim, 3, true, [1, 1, 1])
	t.check(friend.has("frightened") and friend.flee_until > sim.tick, "a plain one does not")
	var from := friend.position
	t.check(sim.command(FRIEND, "attack", {"target": GUARD, "aim": Vector3.ZERO}).contains("Страх"), "no orders reach the runner")
	for i in 60:
		sim.set_input(FRIEND, Vector2(-1, 0), 0.0, true) # tries to run back
		_steps(sim, 1)
	t.check(friend.position.distance_to(hero.position) > from.distance_to(hero.position) + 2.0, "it runs away on its own: %.1f m" % friend.position.distance_to(hero.position))
	Powers.end_concentration(sim, hero, "choice")
	friend.flee_until = 0
	t.check(not friend.has("frightened"), "and comes to when the spell ends")
	_done(sim)
	t.groups_done += 1


func _sorcerer_kept() -> void:
	var sim: Match = await _pair(["sorcerer", "sorcerer"], 4.0)
	var hero: Actor = sim.actors[HERO]
	_know(sim, ["subtle", "extended"], ["extended"])
	hero.element = "acid"
	hero.crafted = true
	hero.innates = 1
	_cast(sim, 2, true, [])
	_cast(sim, 2, false, [], FRIEND)
	_put(sim, FRIEND, FREE + Vector3(0, 0, 1.0))
	_cast(sim, 2, false, [], FRIEND)
	hero.craft.assign(["subtle"])
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["sorcerer", "sorcerer"])
	other.load_state(data)
	var again: Actor = other.actors[HERO]
	t.check(again.known == ["subtle", "extended"] and again.craft == ["subtle"] and again.element == "acid" and again.crafted and again.innates == 0, "the choice and the readiness are kept: %s %s" % [again.known, again.craft])
	t.check(again.points == hero.points and again.innate_until == hero.innate_until and Sorcerer.breath_of(other, other.actors[FRIEND]) == again, "and so are the points, the surge and the lent breath")
	# Two sorcerers do not share a thread.
	var second: Actor = sim.actors[FRIEND]
	second.attack_ready_at = 0
	second.bonus_ready_at = 0
	sim.command(FRIEND, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO})
	t.check(Sorcerer.breath_of(sim, second) != null, "each may hold a breath")
	_done(sim)
	_done(other)
	t.groups_done += 1
