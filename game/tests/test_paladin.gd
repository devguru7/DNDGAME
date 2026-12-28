extends "res://tests/test_heroes.gd"
## The paladin: smites that cost nothing until a blow lands, burning and shining ones, a
## hallowed blade, hands that heal, one word, a sense for the unholy, and the aura at its
## very edge, on entering, leaving, loading and when its source goes down.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const Ailments := preload("res://sim/ailments.gd")
const Paladin := preload("res://sim/paladin.gd")
const Skills := preload("res://core/skills.gd")
const HERO := 1
const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	await _sheet()
	await _smites()
	await _smite_costs()
	await _searing()
	await _shining()
	await _blade()
	await _hands()
	await _word()
	await _sensing()
	await _aura()
	await _aura_changes()
	await _together()
	await _paladin_kept()


func _pair(classes: Array = ["paladin"]) -> Match:
	var sim: Match = await _party(classes)
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
	guard.max_hp = 200
	guard.hp = 200
	hero.face_towards(guard.position)
	return sim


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
	var guard: Actor = sim.actors[GUARD]
	t.check(hero.hp == 44 and Powers.armor(sim, hero) == 19 and hero.slots == [4, 2, 0], "mail, a shield and the Defense style; slots of the first two circles")
	t.check(hero.lay == 25 and hero.sparks == 2 and hero.smite_free and hero.smite == "divine" and not hero.smiting, "a full pool, two channels, one free smite, nothing held")
	t.check(Skills.bonus(C.HEROES["paladin"], "persuasion") == 6 and Skills.bonus(C.HEROES["paladin"], "athletics") == 7, "strong and convincing")
	var blow := _hit(sim, [8, 3])
	t.check(blow["hit"] and blow["ac"] == 15 and blow["damage"] == 7 and not blow.has("smite"), "exactly the armour class hits, 1d8+4, and no smite nobody asked for: %s" % [blow])
	t.check(guard.sapped_until > sim.tick and hero.attack_ready_at == sim.tick + C.SWORD_INTERVAL, "a longsword saps, twice in a fighter's time")
	t.check(not _hit(sim, [7])["hit"], "one less misses")
	for kind: String in ["dodge", "stand", "mercy", "insp"]:
		sim.command(HERO, kind, {"value": true, "dir": Vector2.ZERO})
	t.check(_skill(sim, HERO, 7) != "" and sim.command(HERO, "smite", {"kind": "dark"}) != "", "nothing else answers")
	_done(sim)
	t.groups_done += 1


func _smites() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(_skill(sim, HERO, 1) == "" and hero.smiting and hero.slots == [4, 2, 0] and hero.smite_free and hero.bonus_ready_at == 0, "holding a smite ready costs nothing")
	t.check(_skill(sim, HERO, 1) == "" and not hero.smiting, "a second press lets it go")
	_skill(sim, HERO, 1)
	var miss := _hit(sim, [7])
	t.check(not miss["hit"] and hero.smiting and hero.smite_free and hero.slots == [4, 2, 0], "a miss keeps the smite and everything it would cost")
	_hit(sim, [1])
	t.check(hero.smiting and hero.smite_free, "so does the worst miss")
	guard.hp = 200
	var blow := _hit(sim, [8, 3, 5, 6])
	t.check(blow["damage"] == 7 + 11 and blow["smite"]["faces"] == [5, 6] and blow["smite"]["free"] and guard.hp == 200 - 18, "a hit: 1d8+4 and 2d8 of light, the first without a slot: %s" % [blow.get("smite")])
	t.check(not hero.smiting and not hero.smite_free and hero.slots == [4, 2, 0] and hero.bonus_ready_at == sim.tick + C.BONUS_TICKS, "it is over, and took the bonus action")
	# A critical hit doubles the dice of the smite too, but not the +4.
	_ready_again(hero)
	_skill(sim, HERO, 1)
	guard.hp = 200
	blow = _hit(sim, [20, 1, 2, 3, 4, 5, 6])
	t.check(blow["crit"] and blow["smite"]["faces"] == [3, 4, 5, 6] and blow["damage"] == 1 + 2 + 4 + 18 and hero.slots == [3, 2, 0], "a critical one: 2d8+4 and 4d8, one slot: %s" % [blow["smite"]])
	# The dead and the damned feel it more.
	guard.stats = guard.stats.duplicate()
	guard.stats["type"] = "undead"
	_ready_again(hero)
	_skill(sim, HERO, 1)
	t.check(_hit(sim, [10, 1, 2, 2, 2])["smite"]["faces"].size() == 3, "one die more against the undead")
	guard.stats["type"] = "humanoid"
	guard.stats["resist"] = ["radiant"]
	_ready_again(hero)
	_skill(sim, HERO, 1)
	blow = _hit(sim, [10, 1, 5, 6])
	t.check(blow["smite"]["damage"] == 5 and blow["damage"] == 5 + 5, "resistance halves the light and not the steel")
	guard.stats["resist"] = []
	# The highest slots go last.
	hero.slots = [0, 1, 0]
	_ready_again(hero)
	_skill(sim, HERO, 1)
	t.check(_hit(sim, [10, 1, 1, 1, 1])["smite"]["faces"].size() == 3 and hero.slots == [0, 0, 0], "a slot of the second circle: 3d8")
	t.check(_skill(sim, HERO, 1).contains("нет ячейки") and not hero.smiting, "and then there is nothing to hold")
	_done(sim)
	t.groups_done += 1


func _smite_costs() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.smite_free = false
	_skill(sim, HERO, 1)
	hero.bonus_ready_at = sim.tick + 1
	t.check(not _hit(sim, [10, 1]).has("smite") and hero.smiting and hero.slots[0] == 4, "no bonus action, no smite; it waits")
	hero.bonus_ready_at = sim.tick
	hero.slot_lock_until = sim.tick + 1
	t.check(not _hit(sim, [10, 1]).has("smite") and hero.smiting and hero.slots[0] == 4, "a slot was spent this round; it waits")
	hero.slot_lock_until = sim.tick
	t.check(_hit(sim, [10, 1, 1, 1]).has("smite") and hero.slots[0] == 3, "at the very tick both are back it lands")
	# A blow that fells the foe by itself keeps the slot.
	_ready_again(hero)
	_skill(sim, HERO, 1)
	guard.hp = 7
	t.check(not _hit(sim, [10, 3]).has("smite") and guard.dead and hero.slots[0] == 3 and hero.smiting, "a foe felled by steel is not worth a slot")
	guard.dead = false
	guard.prone = false # or the blow would roll a second die
	guard.hp = 8
	guard.collision_layer = C.LAYER_ACTOR
	hero.mercy = true
	var blow := _hit(sim, [10, 3, 1, 1])
	t.check(blow.has("smite") and guard.captured and hero.slots[0] == 2, "one hit point more and it is; mercy still spares")
	guard.captured = false
	guard.hp = 200
	hero.mercy = false
	# Not for ropes, not for the parting blow.
	_ready_again(hero)
	_skill(sim, HERO, 1)
	_put(sim, HERO, C.ROPE_POINT + Vector3(-1.0, 0, 0), C.ROPE_POINT)
	_dice(sim, [12, 1])
	hero.attack_ready_at = 0
	sim.command(HERO, "attack", {"rope": true})
	t.check(sim.cargo != "intact" and hero.smiting and hero.slots[0] == 2, "hemp is cut by the sword alone")
	_steps(sim, 60)
	_put(sim, HERO, FREE)
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE + Vector3(9, 0, 0))
	hero.face_towards(guard.position)
	_ready_again(hero)
	_dice(sim, [15, 4])
	sim.Reactions.strike_leaving(sim, hero, guard)
	var after: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(after["hit"] and not after.has("smite") and hero.smiting, "nor does a parting blow carry it: that is somebody else's turn")
	# Going down lets go of it.
	hero.temp_hp = 0
	sim.hurt(hero, 44, false)
	t.check(hero.dying and not hero.smiting, "the fallen hold nothing")
	_done(sim)
	t.groups_done += 1


func _searing() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(_skill(sim, HERO, 1, 0, Vector3.ZERO, true) == "" and hero.smite == "searing" and not hero.smiting, "Shift chooses, it does not hold")
	_skill(sim, HERO, 1)
	var blow := _hit(sim, [10, 1, 4])
	t.check(blow["smite"]["kind"] == "searing" and blow["damage"] == 9 and hero.slots == [3, 2, 0] and hero.smite_free, "1d6 of fire for a slot; the free smite is the divine one")
	t.check(guard.searing["source"] == HERO and hero.conc.is_empty(), "it goes on burning, and nobody has to concentrate")
	guard.hp = 100
	_dice(sim, [5, 2, 6, 20])
	var seen := _steps(sim, C.ROUND - 1)
	t.check(guard.hp == 100 and _of(seen, "searing").is_empty(), "nothing before the round is over")
	seen = _steps(sim, 1)
	t.check(guard.hp == 95 and _of(seen, "searing_save")[0]["data"]["dc"] == 14 and not guard.searing.is_empty(), "then 1d6 and a failed save")
	seen = _steps(sim, C.ROUND)
	t.check(guard.hp == 89 and _of(seen, "searing_save")[0]["data"]["saved"] and guard.searing.is_empty(), "and again, until a save puts it out")
	_steps(sim, C.ROUND)
	t.check(guard.hp == 89, "it does not come back")
	# The second circle burns twice as hot; the fire can kill, and it dies with its prey.
	hero.slots = [0, 1, 0]
	_ready_again(hero)
	_skill(sim, HERO, 1)
	_hit(sim, [10, 1, 1, 1])
	t.check(guard.searing["circle"] == 2, "two dice from a slot of the second circle")
	guard.hp = 5
	_dice(sim, [3, 2])
	seen = _steps(sim, C.ROUND)
	t.check(guard.dead and guard.searing.is_empty() and _of(seen, "searing_save").is_empty(), "the fire takes the last of it and asks for no more saves")
	_done(sim)
	t.groups_done += 1


func _shining() -> void:
	var sim: Match = await _pair(["paladin", "wizard"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, 2, FREE + Vector3(-4, 0, 0), guard.position)
	t.check(sim.command(HERO, "smite", {"kind": "shining"}) == "" and hero.smiting and hero.smite == "shining", "a spoken smite is chosen and held at once")
	sim.command(HERO, "smite", {"kind": "shining"})
	t.check(hero.smiting, "said twice it is still held")
	Ailments.afflict(sim, guard, "invisible", GUARD, 0)
	_dice(sim, [])
	var blow := _hit(sim, [10, 10, 1, 3, 4])
	t.check(blow["dis"] and blow["smite"]["faces"] == [3, 4] and hero.slots == [4, 1, 0] and hero.conc["kind"] == "shining", "2d6 for a slot of the second circle, held by concentration")
	_steps(sim, 1)
	t.check(not guard.has("invisible"), "light clings to it: no hiding in invisibility")
	_dice(sim, [3, 12, 5, 5])
	sim.actors[2].attack_ready_at = 0
	sim.take_events()
	sim.command(2, "attack", {"target": GUARD, "aim": guard.eye()})
	blow = _of(sim.take_events(), "attack")[0]["data"]
	t.check(blow["adv"] and blow["face"] == 12, "everybody strikes it with advantage")
	t.check(sim.snapshot(false)["actors"].filter(func(entry: Dictionary) -> bool: return entry["id"] == GUARD)[0]["shone"], "and everybody sees that")
	sim.command(HERO, "drop", {})
	t.check(not Paladin.shone(sim, guard), "letting go puts it out")
	_steps(sim, 3)
	t.check(guard.has("invisible"), "and the shadow closes again")
	Ailments.cure(sim, guard, "invisible")
	_ready_again(hero)
	sim.command(HERO, "smite", {"kind": "shining"})
	_hit(sim, [10, 1, 3, 4])
	t.check(hero.conc.get("kind", "") == "shining" and hero.slots == [4, 0, 0], "once more")
	sim.slay(guard)
	_steps(sim, 1)
	t.check(hero.conc.is_empty(), "nobody left to shine on: the concentration is free")
	_ready_again(hero)
	t.check(Paladin.ready_smite(sim, hero, "shining").contains("II"), "no slot high enough")
	t.check(sim.command(2, "smite", {"kind": "divine"}) != "", "a wizard smites nobody")
	_done(sim)
	t.groups_done += 1


func _blade() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.attack_ready_at = sim.tick + 30
	t.check(_skill(sim, HERO, 3) == "" and hero.sparks == 1 and hero.bonus_ready_at == 0 and hero.attack_ready_at == sim.tick + 30, "the oath lights the sword and takes no time")
	t.check(_skill(sim, HERO, 3) != "" and hero.sparks == 1, "a lit one is not lit again")
	var blow := _hit(sim, [5, 1])
	t.check(blow["hit"] and blow["bonus"] == 10, "+3 to hit: a five is enough")
	t.check(not _hit(sim, [4])["hit"], "a four is not")
	guard.stats = guard.stats.duplicate()
	guard.stats["resist"] = ["slashing"]
	blow = _hit(sim, [10, 6])
	t.check(blow["damage"] == 10 and not blow.has("resisted"), "what shrugs off steel does not shrug off light")
	guard.stats["resist"] = ["slashing", "radiant"]
	t.check(_hit(sim, [10, 6])["damage"] == 5, "unless it bears both")
	guard.stats["resist"] = []
	hero.blade_until = sim.tick + 2
	_steps(sim, 1)
	t.check(Paladin.hallowed(sim, hero), "to the last tick")
	t.check(_of(_steps(sim, 1), "hallowed_end").size() == 1 and _hit(sim, [5])["bonus"] == 7, "then plain steel again")
	_skill(sim, HERO, 3)
	t.check(hero.sparks == 0 and _skill(sim, HERO, 3) != "", "two uses")
	sim.hurt(hero, 44, false)
	_steps(sim, 1)
	t.check(hero.blade_until == 0, "the sword falls from an open hand")
	Powers.heal(sim, hero, 10)
	t.check(_skill(sim, HERO, 3) == Paladin.NO_CHANNEL, "and lighting it again costs a use there is not")
	hero.hp = hero.max_hp
	sim.Rest.gives(sim)
	t.check(hero.sparks == 1 and hero.lay == 25, "a short rest gives one back")
	_done(sim)
	t.groups_done += 1


func _hands() -> void:
	var sim: Match = await _pair(["paladin", "rogue"])
	var hero: Actor = sim.actors[HERO]
	var ally := _put(sim, 2, FREE + Vector3(0, 0, 1.5))
	t.check(_skill(sim, HERO, 2, 2).contains("цел") and hero.lay == 25, "the whole are not healed")
	ally.hp = 20
	t.check(_skill(sim, HERO, 2, 2) == "" and ally.hp == 30 and hero.lay == 15 and hero.bonus_ready_at > sim.tick, "ten at a touch, for the bonus action")
	t.check(_skill(sim, HERO, 2, 2) != "" and hero.lay == 15, "one touch a round")
	_ready_again(hero)
	ally.hp = 35
	t.check(_skill(sim, HERO, 2, 2) == "" and ally.hp == 38 and hero.lay == 12, "never more than is missing")
	_ready_again(hero)
	ally.hp = 20
	ally.position.z = FREE.z + 1.81
	t.check(_skill(sim, HERO, 2, 2).contains("касание") and hero.lay == 12, "an arm's length and no further")
	ally.position.z = FREE.z + 1.79
	t.check(_skill(sim, HERO, 2, 0, Vector3.ZERO, true) == "" and hero.portion == 25, "Shift: everything at once")
	t.check(_skill(sim, HERO, 2, 2) == "" and ally.hp == 32 and hero.lay == 0, "as much as is left")
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2, 2) == Paladin.EMPTY_HANDS, "then the hands are empty")
	# Poison goes first and takes five.
	hero.lay = 10
	hero.portion = 5
	Ailments.afflict(sim, ally, "poisoned", GUARD, 0)
	ally.hp = ally.max_hp
	t.check(_skill(sim, HERO, 2, 2) == "" and not ally.has("poisoned") and hero.lay == 5 and ally.hp == ally.max_hp, "poison leaves even the unhurt, for five points")
	Ailments.afflict(sim, ally, "poisoned", GUARD, 0)
	hero.lay = 4
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2, 2).contains("яда") and ally.has("poisoned") and hero.lay == 4, "four are not enough")
	ally.hp = 30
	t.check(_skill(sim, HERO, 2, 2) == "" and ally.hp == 34 and ally.has("poisoned") and hero.lay == 0, "but they still close a wound")
	# The dying get up; nobody aimed at means the paladin himself.
	hero.lay = 25
	hero.portion = 5
	_ready_again(hero)
	ally.hp = 0
	ally.dying = true
	ally.prone = true
	t.check(_skill(sim, HERO, 2, 2) == "" and ally.hp == 5 and not ally.dying and not ally.has("poisoned") and hero.lay == 15, "a touch brings back the dying, the poison out first")
	hero.hp = 40
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2) == "" and hero.hp == 44 and hero.lay == 11, "and works on himself")
	_done(sim)
	t.groups_done += 1


func _word() -> void:
	var sim: Match = await _pair()
	var hero: Actor = sim.actors[HERO]
	var guard := _put(sim, GUARD, FREE + Vector3(8, 0, 0), FREE)
	t.check(_skill(sim, HERO, 4) != "" and hero.slots[0] == 4, "somebody has to be told")
	_dice(sim, [13])
	t.check(_skill(sim, HERO, 4, GUARD) == "" and hero.slots[0] == 3 and not guard.prone, "13 + 1 is exactly the save: he stands")
	t.check(_skill(sim, HERO, 4, GUARD) != "", "one word an action")
	_ready_again(hero)
	_dice(sim, [12])
	t.check(_skill(sim, HERO, 4, GUARD) == "" and guard.prone and not guard.can_act() and guard.has("incapacitated"), "one less: down on his knees")
	_steps(sim, C.ROUND - 1)
	t.check(not guard.can_act(), "for the whole of his turn")
	_steps(sim, 1)
	t.check(guard.can_act() and guard.prone, "then he may get up")
	guard.prone = false
	_ready_again(hero)
	Ailments.afflict(sim, guard, "invisible", GUARD, 0)
	t.check(_skill(sim, HERO, 4, GUARD) == Powers.UNSEEN and hero.slots[0] == 2, "the unseen are not commanded")
	Ailments.cure(sim, guard, "invisible")
	guard.position = FREE + Vector3(18.1, 0, 0)
	t.check(_skill(sim, HERO, 4, GUARD).contains("далеко") and hero.slots[0] == 2, "nor the distant")
	# The other word of the oath: the shield of faith, held instead of a shining smite.
	_ready_again(hero)
	t.check(_skill(sim, HERO, 4, 0, Vector3.ZERO, true) == "" and Powers.armor(sim, hero) == 21 and hero.conc["kind"] == "faith" and hero.slots[0] == 1, "Shift: the shield of faith on himself")
	_done(sim)
	t.groups_done += 1


func _sensing() -> void:
	var sim: Match = await _pair(["paladin", "rogue"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	sim.take_events()
	t.check(_skill(sim, HERO, 3, 0, Vector3.ZERO, true) == "" and hero.sparks == 1, "the sense opens for a use of the channel")
	var told := _of(sim.take_events(), "sense")
	t.check(told.size() == 1 and told[0]["only"] == [1] and told[0]["data"]["found"] == [], "only he is told, and here there is nothing unholy")
	guard.stats = guard.stats.duplicate()
	guard.stats["type"] = "undead"
	t.check(Paladin.sensed(sim, hero) == [[GUARD, "undead"]], "the undead would be felt")
	guard.position = hero.position + Vector3(18.0, 0, 0)
	t.check(Paladin.sensed(sim, hero).size() == 1, "to eighteen metres")
	guard.position = hero.position + Vector3(18.05, 0, 0)
	t.check(Paladin.sensed(sim, hero).is_empty(), "and no further")
	guard.position = hero.position + Vector3(5, 0, 0)
	t.check(sim.snapshot(false, HERO).get("sensed") == [[GUARD, "undead"]], "it reaches the paladin's own screen")
	for seat in [2, -1]:
		t.check(not str(sim.snapshot(false, seat)).contains("undead"), "and nothing of it anybody else's")
	Ailments.afflict(sim, hero, "stunned", GUARD, 30)
	_steps(sim, 1)
	t.check(hero.sense_until == 0, "it closes with the mind")
	_done(sim)
	t.groups_done += 1


func _aura() -> void:
	var sim: Match = await _pair(["paladin", "wizard", "rogue"])
	var hero: Actor = sim.actors[HERO]
	var ally: Actor = sim.actors[2]
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	_put(sim, 3, FREE + Vector3(-8, 0, 2))
	# The edge.
	for case: Array in [[2.99, 3], [3.0, 3], [3.01, 0]]:
		ally.position = hero.position + Vector3(case[0], 0, 0)
		t.check(Paladin.aura(sim, ally) == case[1], "%.2f m from the paladin: +%d" % case)
	ally.position = hero.position + Vector3(2.0, 2.3, 0)
	t.check(Paladin.aura(sim, ally) == 0, "the storey above is further than it looks")
	ally.position = hero.position + Vector3(2.0, 0, 0)
	t.check(Paladin.aura(sim, hero) == 3 and Paladin.aura(sim, sim.actors[3]) == 0 and Paladin.aura(sim, sim.actors[GUARD]) == 0, "for himself and friends near him, never for foes")
	# What it does: every saving throw, with its own arithmetic at the edge.
	_dice(sim, [9])
	var roll: Dictionary = Powers.save(sim, ally, "dex", 15)
	t.check(roll["saved"] and roll["bonus"] == 6, "9 + 3 + 3 is just enough")
	_dice(sim, [8])
	t.check(not Powers.save(sim, ally, "dex", 15)["saved"], "8 is not")
	ally.position = hero.position + Vector3(4.0, 0, 0)
	_dice(sim, [9])
	t.check(not Powers.save(sim, ally, "dex", 15)["saved"], "and outside 9 is not either")
	# Attacks, checks and armour are none of its business.
	ally.position = hero.position + Vector3(2.0, 0, 0)
	_dice(sim, [10])
	t.check(Powers.check(sim, ally, "arcana", 30)["bonus"] == Skills.bonus(ally.stats, "arcana") and Powers.armor(sim, ally) == 13, "saves only")
	# A crate does not stop it, a wall does.
	hero.position = C.CRATE_CENTER * Vector3(1, 0, 1) + Vector3(-1.4, 0, 0)
	ally.position = C.CRATE_CENTER * Vector3(1, 0, 1) + Vector3(1.4, 0, 0)
	await t.physics_frame
	t.check(Paladin.aura(sim, ally) == 3, "over a crate they still see each other's eyes")
	hero.position = Vector3(-10.9, 0, 6) # the west wall of the yard, away from its gate
	ally.position = Vector3(-13.1, 0, 6)
	await t.physics_frame
	t.check(not sim.line_clear(hero.eye(), ally.eye()) and Paladin.aura(sim, ally) == 0, "a wall between them does")
	_done(sim)
	t.groups_done += 1


func _aura_changes() -> void:
	var sim: Match = await _pair(["paladin", "wizard", "paladin"])
	var hero: Actor = sim.actors[HERO]
	var ally := _put(sim, 2, FREE + Vector3(0, 0, -2))
	var second := _put(sim, 3, FREE + Vector3(-9, 0, 0))
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	var shown := func(world: Match, id: int) -> int:
		return world.snapshot(false)["actors"].filter(func(entry: Dictionary) -> bool: return entry["id"] == id)[0]["aura"]
	t.check(shown.call(sim, 2) == 3 and shown.call(sim, 3) == 3, "the players see who is steadied")
	# Leaving and coming back.
	_drive(sim, 2, Vector2(0, -1), 9)
	t.check(ally.flat_distance(hero.position) > 3.0 and shown.call(sim, 2) == 0, "a step out of it: %.2f m" % ally.flat_distance(hero.position))
	_drive(sim, 2, Vector2(0, 1), 9)
	t.check(shown.call(sim, 2) == 3, "a step back into it")
	# Two auras are still one.
	second.position = ally.position + Vector3(1.5, 0, 0)
	t.check(Paladin.aura(sim, ally) == 3, "two paladins do not add up")
	# The source goes down, is stunned, dies: at once.
	Ailments.afflict(sim, second, "stunned", GUARD, 60)
	t.check(Paladin.aura(sim, ally) == 3 and Paladin.aura(sim, second) == (3 if second.position.distance_to(hero.position) <= 3.0 else 0), "the other one still stands")
	second.position = FREE + Vector3(-9, 0, 0)
	t.check(Paladin.aura(sim, second) == 0, "a stunned paladin steadies nobody, not even himself")
	sim.hurt(hero, 44, false)
	t.check(hero.dying and Paladin.aura(sim, ally) == 0 and Paladin.aura(sim, hero) == 0 and shown.call(sim, 2) == 0, "down, and the aura is gone in the same tick")
	Powers.heal(sim, hero, 5)
	t.check(Paladin.aura(sim, ally) == 3, "up, and it is back")
	# Death saves are saving throws.
	ally.hp = 0
	ally.dying = true
	ally.tally = {"successes": 0, "failures": 0}
	_dice(sim, [7])
	sim._death_save(ally)
	t.check(ally.tally["successes"] == 1, "7 + 3 holds on to life beside a paladin")
	_dice(sim, [6])
	sim._death_save(ally)
	t.check(ally.tally["failures"] == 1, "6 + 3 does not")
	_dice(sim, [1])
	sim._death_save(ally)
	t.check(ally.tally["failures"] == 3 and ally.dead, "and a one is still a one")
	# From a file: nobody moves, and it is there.
	ally.dead = false
	ally.hp = 10
	ally.dying = false
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["paladin", "wizard", "paladin"])
	other.load_state(data)
	t.check(other.paused and shown.call(other, 2) == 3, "a loaded game shows it before the first tick")
	_dice(other, [9])
	t.check(Powers.save(other, other.actors[2], "dex", 15)["saved"], "and counts it")
	sim.remove_hero(1)
	t.check(Paladin.aura(sim, ally) == 0, "a paladin who left the game leaves no aura")
	_done(sim)
	_done(other)
	t.groups_done += 1


func _together() -> void:
	var sim: Match = await _pair(["paladin", "priest", "paladin", "bard"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var priest := _put(sim, 2, FREE + Vector3(-3, 0, 0), guard.position)
	var second := _put(sim, 3, FREE + Vector3(2.4, 0, 0), FREE)
	_put(sim, 4, FREE + Vector3(-3, 0, 2))
	# A blessing and an aura add up: they are different things.
	_dice(sim, [])
	t.check(_skill(sim, 2, 2, HERO) == "", "the priest blesses")
	_dice(sim, [5, 4])
	var roll: Dictionary = Powers.save(sim, hero, "wis", 15)
	t.check(roll["saved"] and roll["bonus"] == 6 and roll["bless"] == 4, "5 + 3 + 3 + a blessing of 4")
	# Two paladins: each with their own hands, choice and light.
	_skill(sim, HERO, 1)
	sim.command(3, "smite", {"kind": "searing"})
	_skill(sim, HERO, 3)
	t.check(hero.smite == "divine" and second.smite == "searing" and not Paladin.hallowed(sim, second) and second.sparks == 2, "nothing of one is the other's")
	guard.hp = 200
	var first := _hit(sim, [10, 1, 1, 1, 1])
	var other := _hit(sim, [10, 1, 1, 1], GUARD, 3)
	t.check(first["smite"]["kind"] == "divine" and other["smite"]["kind"] == "searing" and guard.searing["source"] == 3, "both smites land in the same round")
	# The same shield of faith twice is one, and letting go of one keeps the other.
	_ready_again(hero)
	_ready_again(second)
	_skill(sim, HERO, 4, 4, Vector3.ZERO, true)
	_skill(sim, 3, 4, 4, Vector3.ZERO, true)
	t.check(Powers.armor(sim, sim.actors[4]) == 16, "two shields of faith are one")
	sim.command(HERO, "drop", {})
	t.check(Powers.armor(sim, sim.actors[4]) == 16, "and the second stays when the first is dropped")
	# A party of nothing but paladins heals and lifts its own.
	priest.hp = 0
	priest.dying = true
	_put(sim, 2, FREE + Vector3(0, 0, 1.2))
	_ready_again(hero)
	t.check(_skill(sim, HERO, 2, 2) == "" and priest.hp == 10, "no other healer is needed")
	_done(sim)
	t.groups_done += 1


func _paladin_kept() -> void:
	var sim: Match = await _pair(["paladin", "paladin"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_put(sim, 2, FREE + Vector3(-5, 0, 0))
	sim.command(HERO, "smite", {"kind": "searing"})
	_hit(sim, [10, 1, 4])
	_ready_again(hero)
	sim.command(HERO, "smite", {"kind": "shining"})
	hero.lay = 7
	hero.portion = 25
	hero.sparks = 1
	hero.blade_until = sim.tick + 500
	hero.smite_free = false
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party(["paladin", "paladin"])
	other.load_state(data)
	other.paused = false
	other.brains.clear()
	var twin: Actor = other.actors[HERO]
	t.check([twin.smite, twin.smiting, twin.smite_free, twin.lay, twin.portion, twin.sparks, twin.slots] == ["shining", true, false, 7, 25, 1, [3, 2, 0]] and Paladin.hallowed(other, twin), "a saved paladin is the same paladin")
	t.check(other.actors[GUARD].searing["next"] == guard.searing["next"], "and the guard still burns")
	for key: String in ["smite", "smiting", "smite_free", "lay", "portion", "blade", "sense", "searing"]:
		t.check(twin.state().has(key), "the players see " + key)
	other.game_master("lobby", {})
	other.game_master("start", {"scene": "mission"})
	other.brains.clear()
	var again: Actor = other.actors[HERO]
	t.check(again.lay == 25 and again.smite_free and again.sparks == 2 and again.slots == [4, 2, 0] and not again.smiting, "a new game begins with everything")
	again.lay = 9
	again.smite_free = false
	again.smite = "searing"
	again.portion = 5
	other.game_master("countdown", {})
	again.lay = 0
	again.smite = "shining"
	t.check(other.game_master("checkpoint", {}) == "", "back to the checkpoint")
	again = other.actors[HERO]
	t.check([again.lay, again.smite_free, again.smite, again.portion] == [9, false, "searing", 5], "with the hands of that moment: %s" % [[again.lay, again.smite_free, again.smite, again.portion]])
	_done(sim)
	_done(other)
	t.groups_done += 1
