extends "res://tests/test_footing.gd"
## The new way of fighting: the will of a boss. Three times in a scene a failed save that would take its action or throw it
## down turns into a good one, and everybody is told; the fourth takes it like anybody. No wound and no lesser nuisance costs
## it. A monk stuns it for two seconds, and not again for six more. A guard and the old way are as they were.

const Boss := preload("res://core/boss.gd")
const Will := preload("res://sim/will.gd")
const Wonders := preload("res://sim/wonders.gd")

const HOPELESS := -40 # to every save
const SURE := 40
## Everything that takes an action or throws down by a save: [the class, the name of it, the word of the will].
const GRAVE := [["fighter", "shove", "fall"], ["rogue", "trip", "fall"], ["monk", "topple", "fall"], ["monk", "stun", "act"], ["paladin", "command", "act"],
	["bard", "pattern", "act"], ["bard", "whispers", "act"], ["warlock", "suggestion", "act"], ["warlock", "hold", "act"], ["sorcerer", "dread", "act"],
	["wizard", "grease", "fall"], ["wizard", "sleet_storm", "fall"], ["wizard", "stinking_cloud", "act"], ["wizard", "sleep", "act"],
	["wizard", "hideous_laughter", "act"], ["wizard", "phantasmal_force", "act"], ["priest", "bestow_curse", "act"], ["wizard", "card prone_foe", "fall"], ["wizard", "card surrender", "act"]]
## And what does not: it hurts, holds in place, blinds, pushes or spoils an attack.
const LIGHT := [["fighter", "push"], ["rogue", "poison"], ["monk", "push away"], ["bard", "mock"], ["bard", "whispers without a reaction"], ["druid", "entangle"], ["ranger", "ensnare"], ["wizard", "web"],
	["wizard", "moonbeam"], ["wizard", "color_spray"], ["wizard", "blindness"], ["wizard", "shatter"], ["wizard", "slow"], ["priest", "spark"], ["wizard", "card damage_foe"], ["fighter", "grease on one who lies"]]


func run(tree: SceneTree) -> void:
	t = tree
	await _grave()
	await _light()
	await _daze()
	await _kept()
	await _numbers_of_will()


func _numbers_of_will() -> void:
	for case: Array in [[Combat.NEW, "keeper", 0, 3, "воля 3 из 3"], [Combat.NEW, "keeper", 2, 1, "воля 1 из 3"], [Combat.NEW, "keeper", 5, 0, "воля 0 из 3"], [Combat.OLD, "keeper", 0, 0, ""], [Combat.NEW, "guard", 0, 0, ""], [Combat.NEW, "fighter", 0, 0, ""]]:
		t.check(Boss.will(case[0], case[1], case[2]) == case[3] and Boss.will_words(case[0], case[1], case[2]) == case[4], "%s: %s" % [case, Boss.will_words(case[0], case[1], case[2])])
	t.check(C.MONSTERS.keys().filter(func(kind: String) -> bool: return Boss.is_one(Combat.NEW, kind)) == ["keeper"], "one boss so far")
	t.groups_done += 1


## foe: "guard" or "keeper", whole and with hopeless saves, before one hero of this class.
func _scene_of(cls: String, foe: String, combat := Combat.NEW) -> Match:
	var sim := await _keeper([cls], combat) if foe == "keeper" else await _fight([cls], combat)
	var body: Actor = sim.actors[GUARD]
	body.stats = body.stats.duplicate(true)
	body.stats["type"] = "humanoid" # so that a spell for men takes it too
	_saves(body, HOPELESS)
	return sim


func _saves(body: Actor, bonus: int) -> void:
	for ability: String in ["str", "dex", "con", "int", "wis", "cha"]:
		body.stats[ability + "_save"] = bonus


## Both fresh again, the hero having just run up.
func _again(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	var foe: Actor = sim.actors[GUARD]
	sim.tick += 2 * C.ROUND
	for body: Actor in [hero, foe]:
		body.ailments.clear()
		body.fears.clear()
		_ready_again(body)
	foe.prone = false
	foe.stands_at = 0
	foe.steady_until = 0
	foe.daze_at = 0
	foe.flee_until = 0
	foe.windup_until = 0
	foe.hp = foe.max_hp
	_put(sim, GUARD, FREE, FREE - Vector3(1, 0, 0))
	_put(sim, 1, FREE - Vector3(1.7, 0, 0), FREE)
	hero.run_up = [hero.position - Vector3(4, 0, 0), hero.position, sim.tick]
	hero.conc = {}
	hero.blows = 0
	hero.shoved = false
	hero.stun_at = 0
	hero.sneak_ready_at = 0
	hero.doom_at = 0
	hero.poise = 5
	hero.slots.assign([4, 3, 2])
	hero.points = 5
	hero.sparks = 2
	sim.charms.clear()
	sim.take_events()


## One attempt; it has to be let through by the server. Returns whether it has taken the foe.
func _try(sim: Match, what: String) -> bool:
	var hero: Actor = sim.actors[1]
	var foe: Actor = sim.actors[GUARD]
	var said := ""
	match what:
		"shove", "push":
			said = _skill(sim, 1, 1, GUARD, Vector3.ZERO, what == "shove")
		"trip", "poison":
			hero.trick = what
			sim.Powers.cunning_strike(sim, hero, foe, what)
		"topple", "push away":
			hero.style = "topple" if what == "topple" else "push"
			sim.Monk._impose(sim, hero, foe)
		"stun":
			hero.stunning = true
			sim.Monk.landed(sim, hero, foe)
		"command":
			said = sim.Paladin._command(sim, hero, foe)
		"pattern":
			_put(sim, 1, FREE - Vector3(9, 0, 0), FREE)
			said = sim.Bard.pattern(sim, hero, foe.position + Vector3(0, 0.3, 0))
		"whispers", "whispers without a reaction":
			foe.reaction_ready_at = 0 if what == "whispers" else sim.tick + 100
			said = sim.Bard.whispers(sim, hero, foe, false)
			return foe.flee_until > sim.tick
		"mock":
			said = sim.Bard.mock(sim, hero, foe)
		"suggestion":
			said = sim.Warlock._suggest(sim, hero, foe)
		"hold":
			said = sim.Warlock._hold(sim, hero, foe)
		"dread":
			said = sim.Sorcerer._dread(sim, hero)
		"entangle":
			_put(sim, 1, FREE - Vector3(9, 0, 0), FREE)
			said = sim.Druid._entangle(sim, hero, foe.position)
		"ensnare":
			hero.snaring = true
			sim.Ranger.bind(sim, hero, foe)
		"spark":
			said = sim.Powers._divine_spark(sim, hero, foe)
		"grease on one who lies":
			foe.prone = true
			_ground(sim, "grease")
		"grease", "sleet_storm", "stinking_cloud", "web", "moonbeam":
			_ground(sim, what)
			if what == "stinking_cloud":
				return not sim.Tempo.main_ready(sim, foe)
		"sleep", "color_spray", "shatter":
			sim.Grimoire._blast(sim, hero, what, 3, {"targets": [foe], "at": foe.position + Vector3(0, 0.9, 0), "dir": hero.forward(), "rope": false, "braces": []})
		"hideous_laughter", "blindness", "phantasmal_force", "slow":
			sim.Grimoire._mind(sim, hero, what, 3, {"targets": [foe], "at": foe.position, "dir": hero.forward()}, "blinded" if what == "blindness" else "")
			if what == "phantasmal_force":
				return sim.charms.any(func(charm: Dictionary) -> bool: return charm["id"] == what)
		"bestow_curse":
			sim.Grimoire._mind(sim, hero, what, 3, {"targets": [foe], "at": foe.position, "dir": hero.forward()}, "waste")
			for charm: Dictionary in sim.charms:
				sim.Grimoire._beat(sim, charm, hero, foe)
			return not sim.Tempo.main_ready(sim, foe)
		_:
			return _card(sim, what.get_slice(" ", 1))
	t.check(said == "", "%s goes through: %s" % [what, said])
	return foe.prone or not foe.can_act() or foe.has("charmed") or foe.has("frightened")


## The foe stands in it.
func _ground(sim: Match, id: String) -> void:
	sim.Grimoire._touch(sim, {"id": id, "by": 1, "at": FREE, "dir": Vector3.RIGHT, "until": sim.tick + 600, "circle": 3, "targets": [], "felt": {}, "radius": 3.0, "pick": ""}, sim.actors[GUARD])


## A spell in the player's own words: the master names what comes of a failed save.
func _card(sim: Match, win: String) -> bool:
	var pid: int = sim.proposals._next
	sim.attended = true
	var asked := sim.command(1, "propose", {"about": "", "text": "Ляг", "spell": "suggestion", "target": GUARD})
	t.check(asked == "", "a card: " + asked)
	for step: Array in [["check", {"pid": pid, "skill": "save", "dc": 15, "win": win, "lose": "none"}], ["apply", {"pid": pid}]]:
		var why := sim.game_master(step[0], step[1])
		t.check(why == "", "%s: %s" % [step[0], why])
	return sim.proposals.items[pid]["success"]


## Three times the boss does not yield, the fourth time it does; a guard and a boss of the old way do at once.
func _grave() -> void:
	var scenes := {}
	for case: Array in GRAVE:
		for who: Array in [["guard", Combat.NEW], ["keeper", Combat.OLD], ["keeper", Combat.NEW]]:
			if who[1] == Combat.OLD and "card" in case[1]:
				continue # the same words of the same master
			var place := "%s %s" % [case[0], who]
			if not scenes.has(place):
				scenes[place] = await _scene_of(case[0], who[0], who[1])
			var sim: Match = scenes[place]
			var foe: Actor = sim.actors[GUARD]
			var name := "%s, %s, %s" % [case[1], who[0], who[1]]
			foe.will_used = 0
			var boss: bool = who == ["keeper", Combat.NEW]
			_again(sim)
			_saves(foe, SURE)
			t.check(not _try(sim, case[1]) and foe.will_used == 0, "%s: a good save costs no will" % name)
			_saves(foe, HOPELESS)
			for time in 4 if boss else 1:
				_again(sim)
				var taken := _try(sim, case[1])
				t.check(taken == (not boss or time == 3), "%s, time %d: taken %s" % [name, time + 1, taken])
				var told := _of(sim.take_events(), "will")
				t.check(told.size() == int(boss and time < 3) and foe.will_used == (mini(time + 1, 3) if boss else 0), "%s, time %d: the will: %s" % [name, time + 1, told])
				if not told.is_empty():
					t.check([told[0]["data"]["actor"], told[0]["data"]["what"], told[0]["data"]["left"]] == [GUARD, case[2], 2 - time] and not told[0].has("to"), "%s: everybody is told: %s" % [name, told[0]])
			t.check(foe.state().get("will_used", 0) == (3 if boss else 0), "%s: and the screen knows" % name)
	scenes.values().map(_done)
	t.groups_done += 1


## A failed save is a failed save where nothing worse comes of it.
func _light() -> void:
	var scenes := {}
	for case: Array in LIGHT:
		if not scenes.has(case[0]):
			scenes[case[0]] = await _scene_of(case[0], "keeper")
		var sim: Match = scenes[case[0]]
		_again(sim)
		_try(sim, case[1])
		t.check(sim.actors[GUARD].will_used == 0 and _of(sim.take_events(), "will").is_empty(), "%s costs no will" % case[1])
	scenes.values().map(_done)
	t.groups_done += 1


## A stunned boss is back in two seconds, and for six more nothing is spent on it.
func _daze() -> void:
	for foe_kind: String in ["guard", "keeper"]:
		var sim := await _scene_of("monk", foe_kind)
		var hero: Actor = sim.actors[1]
		var foe: Actor = sim.actors[GUARD]
		foe.will_used = 3
		_again(sim)
		t.check(_try(sim, "stun") and foe.has("stunned"), "%s: stunned" % foe_kind)
		var from := sim.tick
		while not foe.can_act() and sim.tick < from + 1000:
			sim.step()
		var lasts := 2 * C.TPS if foe_kind == "keeper" else C.ROUND
		t.check(sim.tick - from == lasts, "%s: for %d ticks" % [foe_kind, sim.tick - from])
		for wait: int in [lasts, lasts + C.ROUND - 1, lasts + C.ROUND]:
			sim.tick = from + wait
			foe.ailments.clear()
			hero.stun_at = 0
			hero.poise = 5
			var said := Boss.undazed(foe.state().get("daze_at", 0), sim.tick)
			var may := foe_kind == "guard" or wait == lasts + C.ROUND
			t.check(_try(sim, "stun") == may and hero.poise == (4 if may else 5) and hero.stunning != may, "%s, after %d: stunned again %s, focus %d" % [foe_kind, wait, may, hero.poise])
			t.check((said == "") == may, "%s, after %d: the screen: %s" % [foe_kind, wait, said])
			hero.stunning = false
		if foe_kind == "keeper":
			t.check(Boss.undazed(from + 240, from + 60) == "Босса ошеломить снова можно через 6 с", "the words")
		_done(sim)
	t.groups_done += 1


## A file keeps what is spent; the next attempt at the finale begins with all three.
func _kept() -> void:
	var sim: Match = await _party(["fighter"], "mission")
	sim.phase = "lobby"
	sim.combat = Combat.NEW
	sim.phase = "running"
	t.check(sim.game_master("countdown", {}) == "", "the finale begins")
	sim.brains.clear()
	var boss: Actor = sim.actors[sim.KEEPER_ID]
	t.check(boss.will_used == 0, "whole")
	boss.will_used = 2
	boss.daze_at = 777
	var saved := Save._take(boss, Save.ACTOR_FIELDS)
	boss.will_used = 0
	boss.daze_at = 0
	Save._give(boss, Save.ACTOR_FIELDS, saved)
	t.check(boss.will_used == 2 and boss.daze_at == 777, "saved and given back")
	t.check(sim.game_master("checkpoint", {}) == "" and sim.game_master("countdown", {}) == "", "back, and once more")
	boss = sim.actors[sim.KEEPER_ID]
	t.check(boss.will_used == 0 and boss.daze_at == 0, "all three are there again")
	_done(sim)
	t.groups_done += 1
