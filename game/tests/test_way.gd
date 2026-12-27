extends "res://tests/test_grimoire.gd"
## Dice or hands, each hero for oneself: what the world is like does not change with it, the choice is fixed by the command, a word
## in the command is for that one alone, and it lasts over a loading, a new scene and another class.

const Combat := preload("res://core/combat.gd")
const Ways := preload("res://core/ways.gd")
const Way := preload("res://sim/way.gd")

const CLASSES := ["fighter", "barbarian", "rogue", "monk", "wizard", "priest", "bard", "druid", "paladin", "ranger", "sorcerer", "warlock"]


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	await _choosing()
	await _blows()
	await _once()
	await _lasts()


func _table() -> void:
	t.check(Ways.fresh().keys() == ["attack", "guard", "spell", "check"] and Ways.fresh().values().all(func(way: String) -> bool: return way == Ways.HANDS), "everybody begins with the hands")
	t.check(Ways.other("dice") == "hands" and Ways.other("hands") == "dice", "one and the other")
	t.check(Ways.cleaned({"attack": "dice", "guard": "feet", "legs": "dice", "spell": 3}) == {"attack": "dice", "guard": "hands", "spell": "hands", "check": "hands"}, "nothing unknown gets in")
	t.check(Ways.cleaned(null) == Ways.fresh() and Ways.cleaned([]) == Ways.fresh(), "nor nothing at all")
	t.groups_done += 1


func _choosing() -> void:
	var sim := await _with("fighter", [])
	sim.combat = Combat.NEW
	var hero: Actor = sim.actors[HERO]
	t.check(sim.command(HERO, "ways", {"sort": "guard", "way": "dice"}) == "" and hero.ways == {"attack": "hands", "guard": "dice", "spell": "hands", "check": "hands"}, "one sort")
	t.check(not Way.chosen(sim, hero, "guard") and Way.chosen(sim, hero, "check"), "and only that one")
	for wrong: Dictionary in [{}, {"sort": "guard"}, {"sort": "legs", "way": "dice"}, {"sort": "guard", "way": "feet"}, {"sort": "all", "way": ""}]:
		var was := hero.ways.duplicate()
		t.check(sim.command(HERO, "ways", wrong) != "" and hero.ways == was, "refused: %s" % [wrong])
	t.check(sim.command(HERO, "ways", {"sort": "all", "way": "dice"}) == "" and hero.ways.values().all(func(way: String) -> bool: return way == "dice"), "all of them")
	t.check(sim.snapshot(false, HERO)["actors"].any(func(row: Dictionary) -> bool: return row["id"] == HERO and row["ways"] == hero.ways), "the screen is told")
	t.check(sim.actors[FRIEND].ways == Ways.fresh(), "a friend chooses for oneself")
	var guard: Actor = sim.actors[GUARD]
	t.check(Way.by_hand(sim, guard) and Way.chosen(sim, guard, "attack"), "a foe of the new way never throws to hit")
	sim.combat = Combat.OLD
	t.check(not Way.by_hand(sim, guard) and not Way.chosen(sim, sim.actors[FRIEND], "attack"), "in the old way everybody does")
	_done(sim)
	t.groups_done += 1


## The left button of every class, both ways in one and the same match: by the dice a face is thrown, by hand never.
func _blows() -> void:
	for cls: String in CLASSES:
		var sim := await _with(cls, [], 1.4)
		sim.combat = Combat.NEW
		sim.brains.clear()
		var hero: Actor = sim.actors[HERO]
		var foe: Actor = sim.actors[GUARD]
		for way: String in ["dice", "hands"]:
			_again(sim, 1.4)
			t.rest(hero)
			hero.weapon = {"rogue": "sword", "ranger": "sword", "warlock": "blade"}.get(cls, hero.weapon)
			sim.command(HERO, "ways", {"sort": "attack", "way": way})
			sim.take_events()
			hero.face_towards(foe.position)
			t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": foe.eye(), "stroke": "thrust"}) == "", "%s strikes, %s" % [cls, way])
			var told := _of(sim.events, "attack")
			if cls in ["priest", "bard"]: # their left button is a save of the foe, not a blow
				continue
			t.check(not told.is_empty() and told[0]["data"].has("face") == (way == "dice") and told[0]["data"].has("clean") == (way == "hands"), "%s, %s: %s" % [cls, way, told.map(func(one: Dictionary) -> Array: return one["data"].keys())])
		_done(sim)
	t.groups_done += 1


## The way named in a command is for that command alone, and nothing begun turns to the other one.
func _once() -> void:
	var sim := await _with("fighter", [], 1.4)
	sim.combat = Combat.NEW
	sim.brains.clear()
	var hero: Actor = sim.actors[HERO]
	var foe: Actor = sim.actors[GUARD]
	var strikes := func(more: Dictionary) -> Dictionary:
		t.rest(hero)
		foe.hp = foe.max_hp
		sim.take_events()
		t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": foe.eye(), "stroke": "thrust"}.merged(more)) == "", "struck")
		return _of(sim.events, "attack")[0]["data"]
	t.check(strikes.call({"way": "dice"}).has("face"), "once by the dice")
	t.check(not strikes.call({}).has("face") and hero.ways["attack"] == "hands", "and by hand again")
	t.check(not strikes.call({"way": "feet"}).has("face"), "a word nobody knows is no word")
	sim.command(HERO, "ways", {"sort": "attack", "way": "dice"})
	t.check(not strikes.call({"way": "hands"}).has("face") and strikes.call({}).has("face"), "the other way round")
	# A swing asked for early keeps the way it was asked for.
	sim.take_events()
	hero.blows = 0
	t.rest(hero)
	hero.attack_ready_at = sim.tick + 3
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": foe.eye(), "stroke": "thrust", "way": "hands"}) == "", "asked for early")
	if not hero.buffered.is_empty():
		sim.command(HERO, "ways", {"sort": "attack", "way": "hands"})
		hero.buffered["way"] = "dice"
		_step(sim, C.ROUND + 5)
		t.check(_of(sim.events, "attack").any(func(one: Dictionary) -> bool: return one["data"]["actor"] == HERO and one["data"].has("face")), "the early swing goes in its own way")
	else:
		t.check(false, "it was to wait")
	_done(sim)
	t.groups_done += 1


func _lasts() -> void:
	var sim := await _with("fighter", [])
	sim.combat = Combat.NEW
	sim.command(HERO, "ways", {"sort": "spell", "way": "dice"})
	var saved: Variant = Save.capture(sim)
	sim.command(HERO, "ways", {"sort": "spell", "way": "hands"})
	sim.load_state(saved)
	t.check(sim.actors[HERO].ways["spell"] == "dice", "over a loading")
	sim.command(HERO, "ways", {"sort": "check", "way": "dice"})
	for cls: String in ["fighter", "bard"]:
		sim.remove_child(sim.actors[HERO])
		sim.actors.erase(HERO)
		var hero: Actor = sim.add_hero(HERO, cls, "Имя")
		t.check(hero.ways["check"] == "dice" and hero.ways["attack"] == "hands", "over a new scene, %s" % cls)
	_done(sim)
	t.groups_done += 1
