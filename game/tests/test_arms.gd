extends RefCounted
## The table of what heroes strike with: sound in itself, in step with the names other tables
## use, and obeyed by the server to the last die, tick and metre.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Items := preload("res://core/items.gd")
const Abilities := preload("res://core/abilities.gd")
const Map := preload("res://core/map.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Magic := preload("res://sim/grimoire.gd")

const HERO := 1
const GUARD := 100
const FREE := Vector3(0, 0, 6) # open deck in the courtyard
const HIGH := Vector3(0, 40, 6) # above every wall
## class, its state, the line of the table, metres to the foe
const BLOWS := [
	["fighter", {}, "longsword", 1.2], ["fighter", {"grip": "two"}, "longsword", 1.2], ["paladin", {}, "longsword", 1.2], ["barbarian", {}, "greataxe", 1.2],
	["rogue", {"weapon": "sword"}, "shortsword", 1.2], ["rogue", {"weapon": "bow"}, "shortbow", 9.0], ["ranger", {"combo": 0}, "shortsword", 1.2],
	["ranger", {"combo": 1}, "scimitar", 1.2], ["ranger", {}, "longbow", 9.0], ["monk", {}, "fist", 1.2], ["warlock", {"weapon": "blade"}, "pact", 1.2],
	["warlock", {"weapon": "beam", "repel": false}, "eldritch_blast", 9.0], ["wizard", {}, "fire_bolt", 9.0], ["druid", {}, "starry_wisp", 9.0], ["sorcerer", {}, "sorcerous_burst", 9.0],
	["priest", {"react": "off"}, "sacred_flame", 9.0], ["bard", {}, "vicious_mockery", 9.0],
]
const MASTERED := {"sap": "sapped_until", "slow": "lamed_until"}

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	await _blows()
	await _behind()
	await _known()


func _party(cls: String) -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	sim.add_hero(HERO, cls)
	await t.physics_frame
	await t.physics_frame
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.take_events()
	return sim


## The foe stands unhurt this far from the hero, and nothing of an earlier blow is left.
func _stand(sim: Match, metres: float) -> void:
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.position = FREE if metres < 2.0 else HIGH
	guard.position = hero.position + Vector3(metres, 0, 0)
	hero.face_towards(guard.position)
	guard.hp = guard.max_hp
	for actor: Actor in [hero, guard]:
		for field: String in ["attack_ready_at", "reaction_ready_at", "sapped_until", "lamed_until", "vex_until", "vex_target", "prey_at", "nick_at"]:
			actor.set(field, 0)
	hero.beams = {}
	hero.offhand = {}
	sim.dice._queue.clear()
	sim.take_events()


func _told(sim: Match, kind: String) -> Dictionary:
	var found := sim.take_events().filter(func(event: Dictionary) -> bool: return event["kind"] == kind)
	return {} if found.is_empty() else found[0]["data"]


func _table() -> void:
	t.check(Arms.faults().is_empty(), "the table is sound: %s" % "; ".join(Arms.faults()))
	for broken: Array in [["longsword", {"name": ""}, "названия"], ["longsword", {"dice": [1, 8]}, "кости"], ["longsword", {"two": 6}, "сильнее"], ["handaxe", {"near": 18.0}, "дальность"], ["mace", {"far": 6.0}, "ближнего"], ["pact", {"every": 0}, "перерыва"], ["staff", {"mastery": "boom"}, "свойства"],
			["mace", {"by": ["luck"]}, "характеристики"], ["sacred_flame", {"save": "luck"}, "характеристики"], ["shillelagh", {"as": "fire_bolt"}, "похоже"], ["mace", {"arrow": true}, "дальности"]]:
		var table := Arms.ALL.duplicate(true)
		(table[broken[0]] as Dictionary).merge(broken[1], true)
		var said := Arms.faults(table)
		t.check(said.size() == 1 and broken[2] in said[0], "a broken line is noticed: %s" % [said])
	var lost := Arms.ALL.duplicate(true)
	lost.erase("mace")
	t.check(Arms.faults(lost).size() == 1, "and a class left without its weapon")
	lost.erase("fire_bolt")
	t.check(Arms.faults(lost).size() == 2, "or without its left button")
	t.check(Arms.text("longsword") == "1d8+4" and Arms.text("fire_bolt") == "2d10" and Arms.sides("longsword") == 8 and Arms.sides("longsword", "two") == 10 and Arms.sides("longsword", "two", GUARD) == 8 and Arms.sides("mace", "two") == 6, "dice as the screen writes them")
	for key: String in Arms.ALL:
		var spell: bool = Abilities.ALL.get(key, {}).has("circle")
		t.check(spell != Arms.wields(key) and (not spell or Abilities.ALL[key]["name"] == Arms.ALL[key]["name"]), "%s: either a weapon or a spell under its own name" % key)
	for kind: String in Items.ALL:
		if Items.ALL[kind].has("arm"):
			var arm: String = Items.ALL[kind]["arm"]
			t.check(Arms.thing(arm) == arm and Items.edge(Items.fitted(C.HEROES["fighter"], [kind]), arm, false) == [1, 1], "%s: is good for something" % kind)
	t.check(Arms.thing("thrown_dagger") == "dagger" and Arms.thing("shillelagh") == "staff", "a thrown dagger is still a dagger, a charmed staff a staff")
	t.check(C.HEROES.keys().all(func(cls: String) -> bool: return Arms.CHASE.has(cls) == C.REACTIONS[cls].any(func(way: Array) -> bool: return way[0] in ["attack", "on"] or cls in ["barbarian", "druid", "paladin", "ranger"])), "who may strike at the leaving has something to do it with")
	t.groups_done += 1


## Every class through the same command a player sends: name, dice, bonus, pause and reach.
func _blows() -> void:
	var sim: Match = null
	var was := ""
	for case: Array in BLOWS:
		var arm: Dictionary = Arms.ALL[case[2]]
		var label := "%s %s %s" % [case[0], case[2], case[1]]
		if case[0] != was:
			if sim != null:
				sim.get_parent().queue_free()
			sim = await _party(case[0])
			was = case[0]
		var hero: Actor = sim.actors[HERO]
		for field: String in case[1]:
			hero.set(field, case[1][field])
		_stand(sim, case[3])
		var spoken: bool = case[2] in ["sacred_flame", "vicious_mockery"]
		sim.dice.script_faces(([1] if spoken else [19]) + [3, 3])
		t.check(sim.command(HERO, "attack", {"target": GUARD}) == "", "%s: it strikes" % label)
		var guard: Actor = sim.actors[GUARD]
		if spoken:
			t.check(guard.max_hp - guard.hp == 3 * int(arm["dice"][0]), "%s: %s" % [label, Arms.text(case[2])])
		else:
			var data := _told(sim, "attack")
			var bonus: int = arm["dice"][2] + (C.WARLOCK_CHARISMA if case[2] == "eldritch_blast" else 0) # an invocation, not the spell
			t.check(data["hit"] and data["weapon"].to_lower() in [str(arm["name"]).to_lower(), "кулак", "ладонь", "нога"] and data["faces"].size() == arm["dice"][0]
				and data["sides"] == Arms.sides(case[2], case[1].get("grip", "")) and data["damage_bonus"] == bonus, "%s: %s as in the table: %s" % [label, Arms.text(case[2]), data])
			t.check(guard.struck_by == (arm["harm"] if arm["harm"] != "" else hero.wound if case[2] == "pact" else hero.element), "%s: the harm is %s" % [label, guard.struck_by])
			t.check((hero.vex_target == GUARD) == Arms.masters(case[2], "vex"), "%s: vexed only by its mastery" % label)
			for mastery: String in MASTERED:
				t.check((int(guard.get(MASTERED[mastery])) > 0) == Arms.masters(case[2], mastery), "%s: %s only by its mastery" % [label, mastery])
			t.check(hero.offhand.is_empty() == (case[0] != "ranger" or case[3] > 2.0), "%s: the other hand" % label)
		t.check(hero.attack_ready_at - sim.tick == int(Arms.ALL["scimitar" if case[0] == "ranger" and case[3] < 2.0 else case[2]]["every"]), "%s: again in %d ticks" % [label, hero.attack_ready_at - sim.tick])
		if not arm.has("far"):
			continue
		_stand(sim, float(arm["far"]) + 0.1)
		t.check(sim.command(HERO, "attack", {"target": GUARD}) != "" and hero.attack_ready_at == 0, "%s: not beyond %d m" % [label, arm["far"]])
		_stand(sim, float(arm["far"]) - 0.1)
		var said := sim.command(HERO, "attack", {"target": GUARD})
		t.check(said == "", "%s: up to %d m: %s" % [label, arm["far"], said])
		if arm.has("near"):
			t.check(_told(sim, "attack")["dis"], "%s: with disadvantage so far away" % label)
			_stand(sim, float(arm["near"]) - 0.1)
			sim.command(HERO, "attack", {"target": GUARD})
			t.check(not _told(sim, "attack")["dis"], "%s: without it up to %d m" % [label, arm["near"]])
	sim.get_parent().queue_free()
	t.groups_done += 1


## The strike at whoever walks away, the thrown things and the shove.
func _behind() -> void:
	for cls: String in Arms.CHASE:
		var sim := await _party(cls)
		var hero: Actor = sim.actors[HERO]
		var guard: Actor = sim.actors[GUARD]
		var arm: Dictionary = Arms.ALL[Arms.CHASE[cls]]
		_stand(sim, 1.2)
		sim.dice.script_faces([19, 3])
		sim.Reactions.strike_leaving(sim, hero, guard)
		var data := _told(sim, "attack")
		t.check(data["weapon"] == ("Нога" if cls == "monk" else arm["name"]) + " вдогонку" and data["sides"] == arm["dice"][1] and data["damage_bonus"] == arm["dice"][2] and data["bonus"] == arm.get("to_hit", hero.stats["attack"]),
			"%s: %s at the back: %s" % [cls, Arms.text(Arms.CHASE[cls]), data])
		t.check((guard.sapped_until > 0) == Arms.masters(Arms.CHASE[cls], "sap") and hero.attack_ready_at == 0, "%s: with the mastery, without the pause" % cls)
		if cls in ["barbarian", "monk"]:
			var thrown := "handaxe" if cls == "barbarian" else "thrown_dagger"
			arm = Arms.ALL[thrown]
			for metres: float in [arm["near"] - 0.1, arm["near"] + 0.1, arm["far"] + 0.1]:
				_stand(sim, metres)
				sim.dice.script_faces([19, 19, 3])
				var said := sim.command(HERO, "skill", {"n": 4, "alt": false, "target": GUARD, "aim": guard.eye()})
				data = _told(sim, "attack")
				t.check((said != "") == (metres > arm["far"]), "%s at %.1f m: %s" % [thrown, metres, said])
				if said == "":
					t.check(data["weapon"] == arm["name"] and data["dis"] == (metres > arm["near"]) and data["sides"] == arm["dice"][1] and data["damage_bonus"] == arm["dice"][2]
						and hero.attack_ready_at - sim.tick == arm["every"] and guard.struck_by == arm["harm"], "%s: as in the table: %s" % [thrown, data])
		if cls == "fighter":
			_stand(sim, 1.2)
			sim.command(HERO, "skill", {"n": 1, "alt": false, "target": GUARD})
			t.check(_told(sim, "shove")["dc"] == C.FIST_DC, "a shove is as hard to withstand as a hold")
		sim.get_parent().queue_free()
	t.groups_done += 1


## Who wears it, what it is for, and what the server adds to the roll and to the damage.
func _gain(sim: Match, act: Callable, kinds: Array) -> Array:
	var hero: Actor = sim.actors[HERO]
	var own := hero.stats
	var found: Array = []
	for worn: Array in [[], kinds]:
		_stand(sim, sim.actors[GUARD].flat_distance(hero.position))
		hero.stats = Items.fitted(own, worn)
		sim.dice.script_faces([10, 10, 1, 1, 1, 1])
		act.call()
		var data := _told(sim, "attack")
		found.append([data["bonus"], int(data.get("damage_bonus", 0))])
	hero.stats = own
	return [found[1][0] - found[0][0], found[1][1] - found[0][1]]


## Everything that asks which weapon it is gets the answer by the key, whatever the weapon is
## called: magic things, charms, the wind, silence and the rope.
func _known() -> void:
	const FINE := {"longsword": "longsword_1", "greataxe": "greataxe_1", "mace": "mace_1", "shortsword": "shortsword_1", "dagger": "dagger_1", "shortbow": "shortbow_1", "longbow": "longbow_1"}
	const ALOUD := ["wizard", "priest", "bard", "druid", "sorcerer", "warlock"]
	const HEMP := ["longsword", "greataxe", "scimitar", "pact", "eldritch_blast", "fire_bolt", "starry_wisp", "sorcerous_burst"] # what the left button can part a rope with
	for case: Array in BLOWS:
		var sim := await _party(case[0])
		var hero: Actor = sim.actors[HERO]
		var guard: Actor = sim.actors[GUARD]
		guard.stats["ac"] = 1
		for field: String in case[1]:
			hero.set(field, case[1][field])
		var key: String = case[2]
		var spell: bool = not Arms.wields(key)
		var close: bool = case[3] < 2.0
		if case[0] != "ranger" or not close:
			t.check(Arms.left(case[0], hero.weapon) == key, "%s: the left button is %s" % [case[0], key])
		t.check(sim._speaks(hero, "attack", {}) == (case[0] in ALOUD and hero.weapon != "blade"), "%s %s: said aloud or not" % [case[0], key])
		var strike := func() -> void:
			hero.combo = case[1].get("combo", 0)
			sim.command(HERO, "attack", {"target": GUARD})
		_stand(sim, case[3])
		if not Arms.ALL[key].has("save") and key != "fist":
			var things: Array = [FINE.get(key, "mace_1"), "war_wand", "bracers_archery"]
			var plus := 1 if FINE.has(key) else 0
			t.check(_gain(sim, strike, things) == ([1, 0] if spell else [plus, plus + (2 if key in ["shortbow", "longbow"] else 0)]), "%s: its own magic thing and no other" % key)
			# A charm on the weapon in the hand; a wall of wind across the way.
			_stand(sim, case[3])
			sim.dice.script_faces([10, 1, 1])
			strike.call()
			var before: int = _told(sim, "attack")["bonus"]
			Magic._hold(sim, hero, "magic_weapon", 2, [HERO], {"left": 1})
			_stand(sim, case[3])
			sim.dice.script_faces([10, 1, 1])
			strike.call()
			t.check(_told(sim, "attack")["bonus"] == before + (0 if spell else 1), "%s: Magic Weapon wakes steel, not a spell" % key)
			sim.charms.clear()
			_stand(sim, case[3])
			Magic._hold(sim, hero, "wind_wall", 3, [], {"at": hero.position + Vector3(0.6, 0, 0), "dir": Vector3(0, 0, 1)})
			strike.call()
			t.check(_told(sim, "attack").is_empty() == (key in ["shortbow", "longbow"]), "%s: the wind carries only arrows away" % key)
			sim.charms.clear()
		hero.position = Vector3(C.ROPE_POINT.x + 1.0, 0, C.ROPE_POINT.z)
		hero.face_towards(C.ROPE_POINT)
		hero.attack_ready_at = 0
		hero.combo = 0
		hero.beams = {}
		sim.take_events()
		sim.command(HERO, "attack", {"rope": true, "aim": C.ROPE_POINT})
		var cut := sim.take_events().filter(func(event: Dictionary) -> bool: return event["kind"] == "attack" and str(event["data"]["target"]) == "rope")
		if case[0] != "ranger": # it takes the curved blade to a rope by itself
			t.check(cut.is_empty() == (key not in HEMP), "%s: does the rope feel it" % key)
		else:
			t.check(cut.size() == 1 and cut[0]["data"]["weapon"] == Arms.ALL["scimitar"]["name"], "the curved blade is for the rope")
		sim.get_parent().queue_free()
	for case: Array in [["fighter", "longsword", "mace_1"], ["priest", "mace", "longsword_1"], ["rogue", "shortsword", "shortbow_1"], ["bard", "dagger", "mace_1"], ["ranger", "scimitar", "shortsword_1"]]:
		var sim := await _party(case[0])
		_stand(sim, 1.2)
		var behind := func() -> void: sim.Reactions.strike_leaving(sim, sim.actors[HERO], sim.actors[GUARD])
		sim.actors[GUARD].stats["ac"] = 1
		t.check(_gain(sim, behind, [FINE.get(case[1], case[2])]) == ([1, 1] if FINE.has(case[1]) else [0, 0]) and _gain(sim, behind, [case[2]]) == [0, 0], "%s: the same weapon at the back" % case[1])
		sim.get_parent().queue_free()
	var sim := await _party("monk")
	_stand(sim, 1.2)
	sim.actors[GUARD].stats["ac"] = 1
	var throw := func() -> void: sim.command(HERO, "skill", {"n": 4, "alt": false, "target": GUARD, "aim": sim.actors[GUARD].eye()})
	t.check(_gain(sim, throw, ["dagger_1", "bracers_archery"]) == [1, 1], "a fine dagger is fine in the air, and is no arrow")
	Magic._hold(sim, sim.actors[HERO], "wind_wall", 3, [], {"at": sim.actors[HERO].position + Vector3(0.6, 0, 0), "dir": Vector3(0, 0, 1)})
	sim.take_events()
	sim.actors[GUARD].stats["moves"] = C.MONSTERS["lookout"]["moves"] # the guard with a borrowed bow
	sim.Threats.come_true(sim, sim.actors[GUARD], {"kind": "aim", "dir": Vector3(-1, 0, 0)})
	t.check(_told(sim, "grim_guard").get("spell", "") == "wind_wall", "the arrow of a lookout is an arrow too")
	sim.get_parent().queue_free()
	t.groups_done += 1
