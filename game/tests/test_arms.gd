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
	for broken: Array in [["longsword", {"name": ""}, "названия"], ["longsword", {"dice": [1, 8]}, "кости"], ["longsword", {"two": 6}, "сильнее"], ["handaxe", {"near": 18.0}, "дальность"], ["mace", {"far": 6.0}, "ближнего"], ["pact", {"every": 0}, "перерыва"], ["staff", {"mastery": "boom"}, "свойства"]]:
		var table := Arms.ALL.duplicate(true)
		(table[broken[0]] as Dictionary).merge(broken[1], true)
		var said := Arms.faults(table)
		t.check(said.size() == 1 and broken[2] in said[0], "a broken line is noticed: %s" % [said])
	var lost := Arms.ALL.duplicate(true)
	lost.erase("mace")
	t.check(Arms.faults(lost).size() == 1, "and a class left without its weapon")
	t.check(Arms.text("longsword") == "1d8+4" and Arms.text("fire_bolt") == "2d10" and Arms.sides("longsword") == 8 and Arms.sides("longsword", true) == 10, "dice as the screen writes them")
	# Until every table goes by the key, the names have to be the same ones.
	for key: String in Arms.ALL:
		var name: String = Arms.ALL[key]["name"]
		if Abilities.ALL.get(key, {}).has("circle"):
			t.check(Abilities.ALL[key]["name"] == name, "%s: one name for the spell and its line" % key)
		else:
			t.check(Items.ARMS.has(name) and Items.ARMS[name][0] == {"shillelagh": "staff", "thrown_dagger": "dagger"}.get(key, key), "%s: magic things know this weapon" % key)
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
				and data["sides"] == Arms.sides(case[2], case[1].get("grip", "") == "two") and data["damage_bonus"] == bonus, "%s: %s as in the table: %s" % [label, Arms.text(case[2]), data])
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
		sim._strike_leaving(hero, guard)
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
