extends "res://tests/test_heroes.gd"
## The new way of fighting: two short rests in a mission, each takes its time and goes on only in peace. Broken off a second before
## its end in every way there is, it has cost nothing; the pause, a file and the checkpoint keep the count. In the old way it is
## over at once and as often as the master likes.

const Combat := preload("res://core/combat.gd")
const Stocks := preload("res://core/stocks.gd")
const Rest := preload("res://sim/rest.gd")
const Save := preload("res://sim/save.gd")
const Gear := preload("res://sim/gear.gd")
const Quarter := preload("res://view/rest_bar.gd")
const GUARD := 100
const LOOKOUT := 101
const LONG := Stocks.REST_TICKS


func run(tree: SceneTree) -> void:
	t = tree
	await _two()
	await _broken()
	await _allowed()
	await _kept()
	await _returned()
	await _prayer()
	await _old()


## The party on the pier, spent and wounded, the foes behind the walls.
func _camp(classes: Array, combat := Combat.NEW) -> Match:
	var sim: Match = await _party(classes, "mission")
	sim.combat = combat
	_put(sim, GUARD, Vector3(9, 0, 7))
	_put(sim, LOOKOUT, Vector3(9, 0, -7))
	for hero: Actor in sim._heroes():
		hero.refill(combat)
		hero.hp = 5
	sim.take_events()
	return sim


func _names(sim: Match) -> Array:
	return sim.take_events().map(func(event: Dictionary) -> String: return event["kind"]).filter(func(kind: String) -> bool: return kind.begins_with("rest"))


func _go(sim: Match, ticks: int) -> void:
	for i in ticks:
		sim.step()


func _two() -> void:
	t.check(Stocks.RESTS == 2 and LONG == 900, "two of thirty seconds")
	var sim := await _camp(["fighter", "wizard"])
	var hero: Actor = sim.actors[1]
	sim.mission.tried = {"fear": [1]}
	for time in [1, 2]:
		hero.hp = 5
		hero.hit_dice = 5
		hero.surges = 0
		t.check(sim.game_master("rest", {}) == "" and _names(sim) == ["rest_begun"], "rest %d begins" % time)
		t.check(sim.game_master("rest", {}) != "" and _names(sim).is_empty(), "one at a time")
		t.check(sim.snapshot(false, 1)["mission"]["rest"] == [sim.tick + LONG, time - 1], "everybody sees until when")
		_go(sim, LONG - 1)
		t.check(hero.hp == 5 and hero.surges == 0 and _names(sim).is_empty(), "nothing before its end")
		sim.step()
		t.check(hero.hp > 5 and hero.surges == 1 and _names(sim) == ["rest"], "rest %d: %d HP" % [time, hero.hp])
		t.check(sim.mission.rests == time and sim.mission.rest_until == 0 and sim.mission.tried.is_empty(), "and is counted")
	hero.hp = 5
	t.check(sim.game_master("rest", {}) == Rest.OVER and sim.mission.rest_until == 0 and hero.hp == 5, "there is no third")
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	t.check(sim.mission.rests == 0, "another mission, another two")
	_done(sim)
	t.groups_done += 1


## A second before the end, each way in a rest of its own.
func _broken() -> void:
	var sim := await _camp(["ranger", "wizard", "sorcerer", "fighter"])
	var hero: Actor = sim.actors[1]
	var home := hero.position
	var away := func(id: int) -> Vector3: return (sim.actors[id] as Actor).position + Vector3(-3, 1.5, 0)
	var spikes: int = Gear.add(sim, "caltrops", 4)["id"]
	var ways := {
		"foe": func() -> String:
			_put(sim, GUARD, home + Vector3(5, 0, 0))
			return "",
		"blow": func() -> String: return sim.command(1, "attack", {"target": 0, "aim": away.call(1), "moment": sim.tick}),
		"blow, a bolt": func() -> String: return sim.command(2, "attack", {"target": 0, "aim": away.call(2), "moment": sim.tick}),
		"spell": func() -> String: return sim.command(2, "skill", {"n": 1, "alt": false, "aim": away.call(2) + Vector3(-6, 0, 0)}),
		"spell, for a friend": func() -> String: return sim.command(1, "skill", {"n": 4, "alt": true, "target": 1, "aim": hero.position}),
		"spell, of the book": func() -> String: return sim.command(2, "spell", {"id": sim.actors[2].studied[0], "aim": away.call(2)}),
		"deed": func() -> String: return sim.command(4, "item", {"do": "use", "id": spikes}),
		"wound": func() -> String: return sim.game_master("adjust", {"id": 4, "delta": -1, "reason": "камень"}),
		"wound, a dog": func() -> String:
			sim.hurt(sim.Pets.owned(sim, 1)[0], 1, false)
			return "",
		"bell": func() -> String: return sim.game_master("countdown", {}),
	}
	sim.actors[2].studied.assign(["mage_armor"] if sim.Grimoire.G.ALL.has("mage_armor") else sim.actors[2].studied)
	for way: String in ways:
		for id in [1, 2, 3, 4]:
			sim.actors[id].hp = 5
			sim.actors[id].refill(Combat.NEW)
			t.rest(sim.actors[id])
			sim.actors[id].bonus_ready_at = 0
		var dice: int = hero.hit_dice
		t.check(sim.game_master("rest", {}) == "", "%s: a rest begins" % way)
		_go(sim, LONG - 30)
		sim.take_events()
		var said: String = ways[way].call()
		t.check(said == "", "%s: is done: %s" % [way, said])
		sim.step()
		var told := _of(sim.take_events(), "rest_broken")
		t.check(told.size() == 1 and told[0]["data"]["why"] == way.get_slice(",", 0), "%s: said once: %s" % [way, told])
		if told.size() == 1:
			var text := Quarter.broken(told[0]["data"]["why"], "Лев")
			t.check("Он не потрачен" in text and "%s" not in text and (told[0]["data"]["actor"] == 0) == ("Лев" not in text), "%s: %s" % [way, text])
		_put(sim, GUARD, Vector3(9, 0, 7))
		if way != "bell":
			_go(sim, 60)
		t.check(sim.mission.rests == 0 and sim.mission.rest_until == 0 and hero.hit_dice == dice and _of(sim.take_events(), "rest").is_empty(), "%s: nothing is spent, nothing is given" % way)
	_done(sim)
	t.groups_done += 1


## Whatever is no fight: to walk, to run, to roll, to drink, to change the weapon, to choose.
func _allowed() -> void:
	var sim := await _camp(["rogue", "fighter"])
	var hero: Actor = sim.actors[1]
	sim.game_master("rest", {})
	hero.wish = Vector3(-1, 0, 0)
	hero.running = true
	hero.input_until = sim.tick + 20
	_go(sim, 20)
	for act: Array in [["skill", {"n": 1, "alt": false}], ["mercy", {"value": true}], ["dodge", {"dir": Vector2(0, 1)}], ["withdraw", {}]]:
		t.rest(hero)
		t.check(sim.command(1, act[0], act[1]) == "", "%s is done" % act[0])
		_go(sim, 40)
		t.check(sim.mission.rest_until > 0, "%s: the rest goes on" % act[0])
	sim.actors[2].bonus_ready_at = 0
	t.check(sim.command(2, "skill", {"n": 5, "alt": false}) == "" and sim.actors[2].potions == 1 and sim.mission.rest_until > 0, "a potion too")
	_go(sim, LONG)
	t.check(sim.mission.rests == 1 and _names(sim) == ["rest_begun", "rest"], "and comes to its end")
	_done(sim)
	t.groups_done += 1


## The pause stands still, a file in the middle of it goes on where it was.
func _kept() -> void:
	var sim := await _camp(["fighter"])
	sim.mission.rests = 1
	sim.game_master("rest", {})
	_go(sim, 300)
	sim.game_master("pause", {"value": true})
	_go(sim, LONG)
	t.check(sim.mission.rest_until - sim.tick == LONG - 300 and sim.actors[1].hp == 5, "no rest on the pause")
	var other := await _camp(["wizard"], Combat.OLD)
	other.load_state(bytes_to_var(var_to_bytes(Save.capture(sim))))
	_done(sim)
	t.check(other.mission.rests == 1 and other.mission.rest_until - other.tick == LONG - 300, "a file keeps the rest and the count")
	other.paused = false
	other.brains.clear()
	_go(other, LONG - 301)
	t.check(other.actors[1].hp == 5, "not yet")
	other.step()
	t.check(other.actors[1].hp > 5 and other.mission.rests == 2 and other.game_master("rest", {}) == Rest.OVER, "it was the second")
	var saved: Dictionary = bytes_to_var(var_to_bytes(Save.capture(other)))
	for field: String in ["rests", "rest_until"]:
		saved["mission"].erase(field)
	other.load_state(saved)
	t.check(other.mission.rests == 0 and other.mission.rest_until == 0, "a file from before has both")
	_done(other)
	t.groups_done += 1


## The checkpoint: the count of then, whatever was rested or begun since; what the player chose and how long the bard's die lasts.
func _returned() -> void:
	for combat: String in [Combat.OLD, Combat.NEW]:
		var sim := await _camp(["fighter", "bard"], combat)
		var fresh := combat == Combat.NEW
		sim.tick = 5000
		sim.mission.rests = 1 if fresh else 0
		if fresh:
			sim.game_master("rest", {})
			_go(sim, 100)
		sim.actors[1].bardic_until = sim.tick + 700
		sim.command(1, "mercy", {"value": true})
		var until: int = sim.actors[1].bardic_until
		t.check(sim.game_master("countdown", {}) == "" and sim.game_master("rest", {}) == "Во время отсчёта не отдохнуть", "%s: none under the bell" % combat)
		for time in 3:
			t.check(sim.game_master("checkpoint", {}) == "", "back")
			var hero: Actor = sim.actors[1]
			t.check(sim.mission.rests == int(fresh) and sim.mission.rest_until == 0, "%s, return %d: one is left, none goes on" % [combat, time])
			t.check(hero.mercy == fresh and hero.bardic_until == (700 if fresh else until), "%s, return %d: to take alive %s, the die %d" % [combat, time, hero.mercy, hero.bardic_until])
			sim.mission.rests = 2
			hero.mercy = false
			hero.bardic_until = 0
		_done(sim)
	t.groups_done += 1


## Prayer of Healing gives what a rest gives and is none of the two.
func _prayer() -> void:
	var sim := await _camp(["priest", "fighter"])
	sim.actors[2].surges = 0
	sim.Rest.gives(sim, [sim.actors[2]])
	t.check(sim.actors[2].surges == 1 and sim.actors[2].hp > 5 and sim.actors[1].hp == 5 and sim.mission.rests == 0, "whom it reaches, and not counted")
	_done(sim)
	t.groups_done += 1


func _old() -> void:
	var sim := await _camp(["fighter"], Combat.OLD)
	for time in 4:
		sim.actors[1].surges = 0
		t.check(sim.game_master("rest", {}) == "" and sim.actors[1].surges == 1 and _names(sim) == ["rest"], "at once, again and again")
	t.check(sim.mission.rests == 0 and not sim.snapshot(false, 1)["mission"].has("rest"), "and not counted")
	_done(sim)
	t.groups_done += 1
