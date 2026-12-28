extends "res://tests/test_mission.gd"
## Checks and saving throws by hand: the server asks the player alone and waits, four grades come to three outcomes, silence and a game called
## off throw the die, and what nobody may know of or what no player does is never asked. How wide the zones are: core/games/ease.gd.

const Combat := preload("res://core/combat.gd")
const Conditions := preload("res://core/conditions.gd")
const Deck := preload("res://core/games/deck.gd")
const Ease := preload("res://core/games/ease.gd")
const Lag := preload("res://sim/lag.gd")
const Ailments := preload("res://sim/ailments.gd")
const GUARD := 100
const Trials := preload("res://sim/trials.gd")
const Games := preload("res://sim/games.gd")


func run(tree: SceneTree) -> void:
	t = tree
	Deck.on = true
	_widths()
	await _outcomes()
	await _death()
	await _saves()
	await _never()
	await _thread()
	await _pushes()
	Deck.on = false


func _widths() -> void:
	# the table of docs/2d/DIFFICULTY.md: the chance of the die -> the zone; and a middling hand does a tenth better
	for row: Array in [[0.2, 27], [0.35, 42], [0.5, 59], [0.65, 81], [0.8, 115]]:
		t.check(absf(Ease.of_chance(row[0]) * Ease.GOOD - row[1]) < 4.5, "%s: %.1f ms, not %s" % [row[0], Ease.of_chance(row[0]) * Ease.GOOD, row[1]])
	t.check(is_equal_approx(Ease.chance(5, 15), 0.55) and Ease.chance(20, 5) == 0.95 and Ease.chance(-5, 30) == 0.05, "the chance of the die")
	t.check(is_equal_approx(Ease.whole(1.0, true, true), 0.7) and is_equal_approx(Ease.whole(1.0, false, false), 1.5) and is_equal_approx(Ease.whole(5.0, false, true), 1.8) and is_equal_approx(Ease.whole(0.1, true, true), 0.35), "disadvantage, the first time and the limits")
	var luck := RandomNumberGenerator.new()
	luck.seed = 3
	for p: float in [0.25, 0.4, 0.6, 0.75, 0.85]:
		var through := 0
		for i in 4000:
			var game := Deck.challenge("wheel_of_favour", {}, i, Ease.of_chance(p))
			var pressed: float = game["steps"][0]["at"] + luck.randfn(0.0, Ease.ERROR)
			through += int(Deck.engine("ring").grade(game, [["press", 0, maxi(0, roundi(pressed))]]) in Trials.WON)
		t.check(absf(through / 4000.0 - clampf(p + 0.1, 0.3, 0.95)) < 0.03, "%s by the die, %.3f by hand" % [p, through / 4000.0])
	t.groups_done += 1


func _doubt() -> Match:
	var sim := await _new_match()
	sim.combat = Combat.NEW
	sim.brains.clear()
	sim.mission.stance = "doubt"
	sim.take_events()
	return sim


func _asked(sim: Match, id := FIGHTER) -> Dictionary:
	return sim.snapshot(false, id)["trial"]


## What the player of the asked one sends when he plays it so.
func _played(one: Dictionary, wants: Array) -> Dictionary:
	var game := {}
	for i in wants.size():
		var rules := Deck.challenge(one["card"], {}, one["deal"] + i, one["ease"])
		game[["inputs", "second"][i]] = Deck.engine(rules["engine"]).sample(rules, wants[i])
	return {"id": one["id"], "game": game}


func _outcomes() -> void:
	for want: String in ["perfect", "clean", "poor", "fumble"]:
		var sim := await _doubt()
		sim.actors[FIGHTER].winds = 0 # nothing to press on with, see _pushes
		sim.dice.script_faces([1])
		t.check(sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": 0}) == "" and sim.mission.talk == "" and sim.dice.queued() == 1, "nothing is thrown yet")
		var one := _asked(sim)
		t.check(one["slot"] == "check.persuasion" and one["dc"] == 15 and one["tries"] == 1 and not one.has("again") and sim.snapshot(false, WIZARD)["trial"].is_empty(), "he alone is asked: %s" % [one])
		t.check(sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": 0}) == "" and sim.trials.size() == 1, "once")
		t.check(sim.command(FIGHTER, "trial", _played(one, [want])) == Games.CHEAT, "sooner than it can be played")
		_steps(sim, 120)
		t.check(sim.command(WIZARD, "trial", _played(one, [want])) != "" and sim.command(FIGHTER, "trial", {"id": one["id"] + 1, "game": {}}) != "", "somebody else's, or another one")
		sim.take_events()
		t.check(sim.command(FIGHTER, "trial", _played(one, [want])) == "" and sim.dice.queued() == 1, "played, and no die")
		var told: Dictionary = _of(sim.take_events(), "check")[0]["data"]
		t.check(told["grade"] == want and told["success"] == (want in ["perfect", "clean"]) and (sim.mission.talk != "failed") == told["success"], "%s: %s" % [want, told])
		t.check(_asked(sim).is_empty() and sim.verdict.is_empty() and sim.actors[FIGHTER].met.has(one["card"]) and sim.command(FIGHTER, "trial", _played(one, [want])) != "", "and it is over")
		_done(sim)
	for silent: bool in [true, false]: # nobody answers, and it is called off: the die
		for face: int in [20, 1]:
			var sim := await _doubt()
			sim.dice.script_faces([face])
			sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": 0})
			var seen: Array[Dictionary] = []
			if silent:
				_steps(sim, Trials.WAITS["check"] - 2)
				t.check(sim.trials.size() == 1 and sim.dice.queued() == 1, "it waits its six seconds")
				seen = _steps(sim, 4 + Lag.hold(sim, sim.actors[FIGHTER]))
			else:
				sim.command(FIGHTER, "trial", {"id": _asked(sim)["id"], "game": {}})
				seen = sim.take_events()
			var told: Dictionary = _of(seen, "check")[0]["data"]
			t.check(told["face"] == face and not told.has("grade") and told["success"] == (face == 20) and sim.trials.is_empty(), "the die: %s" % told)
			_done(sim)
	# an advantage is a second try, and the better one counts; a disadvantage makes it narrower
	var sim := await _doubt()
	sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": 1})
	var one := _asked(sim)
	_steps(sim, 170)
	t.check(one["tries"] == 2 and sim.command(FIGHTER, "trial", _played(one, ["fumble", "clean"])) == "" and _of(sim.take_events(), "check")[0]["data"]["grade"] == "clean", "the second try")
	_done(sim)
	sim = await _doubt()
	sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": -1})
	t.check(_asked(sim)["ease"] < one["ease"] and _asked(sim)["tries"] == 1, "against him")
	_done(sim)
	t.groups_done += 1


func _death() -> void:
	for row: Array in [["perfect", 1, 0], ["clean", 1, 0], ["poor", 0, 1], ["fumble", 0, 1]]:
		var sim := await _doubt()
		var hero: Actor = sim.actors[FIGHTER]
		hero.hp = 0
		hero.dying = true
		hero.next_death_save = sim.tick + 1
		_steps(sim, 2)
		var one := _asked(sim)
		t.check(one["slot"] == "death" and one["dc"] == 10 and hero.tally == {"successes": 0, "failures": 0}, "asked: %s" % [one])
		_steps(sim, 60)
		var why := sim.command(FIGHTER, "trial", _played(one, [row[0]]))
		t.check(why == "" and hero.tally == {"successes": row[1], "failures": row[2]}, "%s: %s %s" % [row[0], hero.tally, why])
		t.check(_of(sim.take_events(), "death_save")[0]["data"]["grade"] == row[0] and hero.next_death_save > sim.tick and hero.dying, "one of three, and the next later")
		_done(sim)
	var sim := await _doubt()
	var hero: Actor = sim.actors[FIGHTER]
	hero.hp = 0
	hero.dying = true
	hero.next_death_save = sim.tick + 1
	sim.dice.script_faces([12])
	var seen := _steps(sim, 10 + Trials.WAITS["death"] + Lag.hold(sim, hero))
	t.check(hero.tally == {"successes": 1, "failures": 0} and _of(seen, "death_save")[0]["data"]["face"] == 12, "silence: the die")
	hero.next_death_save = sim.tick + 1
	_steps(sim, 2)
	t.check(not _asked(sim).is_empty(), "asked again")
	hero.dying = false
	hero.stable = true
	_steps(sim, 2)
	t.check(sim.trials.is_empty() and hero.tally["successes"] == 1, "a friend was quicker, nothing is thrown")
	_done(sim)
	t.groups_done += 1


func _saves() -> void:
	for want: String in ["clean", "poor"]:
		var sim := await _doubt()
		var hero: Actor = sim.actors[FIGHTER]
		Ailments.afflict(sim, hero, "poisoned", 0, C.MINUTE, {"save": "con", "dc": 13})
		hero.ailments[-1]["next"] = sim.tick + 1
		_steps(sim, 3)
		var one := _asked(sim)
		t.check(one.get("slot") == "save.con" and one["dc"] == 13 and hero.has("poisoned"), "asked for the saving throw: %s" % [one])
		_steps(sim, 60)
		t.check(sim.command(FIGHTER, "trial", _played(one, [want])) == "" and hero.has("poisoned") == (want == "poor"), want)
		_done(sim)
	t.groups_done += 1


func _never() -> void:
	var sim := await _doubt()
	var hero: Actor = sim.actors[FIGHTER]
	var ask := func() -> bool:
		sim.trials.clear()
		return Trials.asks(sim, hero, "check.persuasion", 15, {"bonus": 0, "better": false, "worse": false}, "", func() -> void: pass)
	t.check(ask.call(), "by hand")
	hero.ways["check"] = "dice"
	t.check(not ask.call(), "by the dice")
	hero.ways["check"] = "hands"
	sim.away.append(hero.seat)
	t.check(not ask.call(), "nobody is at the table")
	sim.away.erase(hero.seat)
	sim.table = "dice"
	t.check(not ask.call(), "the rule of the table")
	sim.table = "each"
	sim.combat = Combat.OLD
	t.check(not ask.call(), "the old way")
	sim.combat = Combat.NEW
	t.check(not Trials.asks(sim, hero, "check.nobody", 15, {"bonus": 0, "better": false, "worse": false}, "", func() -> void: pass), "without a card")
	t.check(not Trials.asks(sim, sim.actors[GUARD], "check.persuasion", 15, {"bonus": 0, "better": false, "worse": false}, "", func() -> void: pass), "a foe")
	for hidden: bool in [true, false]: # what the master hides is thrown behind the screen
		sim.trials.clear()
		sim.game_master("roll", {"seat": FIGHTER})
		var pid: int = sim.proposals.pending()[-1]["id"]
		var data := {"pid": pid, "skill": "animals", "dc": 12, "mode": 0, "hidden": hidden, "win": "none", "lose": "none", "note": ""}
		t.check(sim.game_master("check", data) == "" and (_asked(sim).is_empty()) == hidden, "hidden: %s" % hidden)
		if not hidden:
			t.check(sim.game_master("check", data) != "", "the player is at it")
			_steps(sim, 170)
			sim.command(FIGHTER, "trial", _played(_asked(sim), ["clean"]))
		t.check(sim.proposals.pending().any(func(item: Dictionary) -> bool: return item["id"] == pid and item["state"] == "rolled" and (hidden or item["success"])), "and it is known")
		sim.game_master("cancel", {"pid": pid})
	_done(sim)
	t.groups_done += 1


func _mage() -> Match:
	var sim := await _doubt()
	var mage: Actor = sim.actors[WIZARD]
	sim.Powers._concentrate(sim, mage, {"kind": "bless", "until": sim.tick + C.MINUTE, "targets": []})
	sim.take_events()
	return sim


## The thread of a concentration: every blow pulls it by itself, one after another, and the spell goes on until it is let go.
func _thread() -> void:
	var sim := await _mage()
	var mage: Actor = sim.actors[WIZARD]
	sim.hurt(mage, 4, false)
	sim.hurt(mage, 24, false)
	var one := _asked(sim, WIZARD)
	t.check(sim.trials.size() == 2 and one["slot"] == "conc" and one["dc"] == 10 and one["tries"] == 1 and sim.trials[1]["dc"] == 12, "two blows are two checks: %s" % [sim.trials])
	t.check(sim.command(WIZARD, "trial", _played(sim.trials[1], ["clean"])) != "", "the second waits for the first")
	_steps(sim, 70)
	t.check(sim.command(WIZARD, "trial", _played(one, ["clean"])) == "" and not mage.conc.is_empty(), "held")
	one = _asked(sim, WIZARD)
	t.check(one["dc"] == 12 and one["until"] - sim.tick > 100, "and now the second has all its time: %s" % [one])
	_steps(sim, 70)
	sim.take_events()
	t.check(sim.command(WIZARD, "trial", _played(one, ["poor"])) == "" and mage.conc.is_empty(), "let go")
	var told := sim.take_events()
	t.check(_of(told, "concentration")[0]["data"]["grade"] == "poor" and _of(told, "conc_end")[0]["data"]["reason"] == "damage", "and told")
	_done(sim)
	for face: int in [20, 1]: # silence, and by the dice: the same throw
		for silent: bool in [true, false]:
			sim = await _mage()
			mage = sim.actors[WIZARD]
			if not silent:
				mage.ways["check"] = "dice"
			sim.dice.script_faces([face])
			sim.hurt(mage, 4, false)
			t.check(silent == (not mage.conc.is_empty() and sim.dice.queued() == 1), "the die at once, or it waits")
			if silent:
				_steps(sim, 10 + Trials.WAITS["conc"] + Lag.hold(sim, mage))
			t.check(mage.conc.is_empty() == (face == 1) and sim.dice.queued() == 0, "a %d" % face)
			_done(sim)
	sim = await _mage()
	mage = sim.actors[WIZARD]
	mage.conc["firm"] = true
	sim.hurt(mage, 4, false)
	t.check(_asked(sim, WIZARD)["tries"] == 2, "an extended spell holds firmer")
	sim.Powers._concentrate(sim, mage, {"kind": "ice", "until": sim.tick + C.MINUTE, "zone": {}})
	t.check(sim.trials.is_empty() and mage.conc["kind"] == "ice", "another spell: there is nothing to hold any more")
	sim.Powers._concentrate(sim, mage, {"kind": "bless", "until": sim.tick + C.MINUTE, "targets": []})
	sim.hurt(mage, 4, false)
	sim.hurt(mage, 999, false)
	t.check(sim.trials.is_empty() and mage.conc.is_empty(), "nought hit points end it without a game")
	_done(sim)
	t.groups_done += 1


## A fighter presses on with a check that has failed: one more game, and the breath goes only where it has helped.
func _pushes() -> void:
	for want: String in ["perfect", "poor", "nothing", "silence", "kept back"]:
		var sim := await _doubt()
		var hero: Actor = sim.actors[FIGHTER]
		var winds := hero.winds
		hero.use_inspiration = want != "kept back"
		sim.dice.script_faces([20])
		sim.game_master("persuade", {"seat": FIGHTER, "skill": "persuasion", "mode": 0})
		var one := _asked(sim)
		_steps(sim, 80)
		t.check(sim.command(FIGHTER, "trial", _played(one, ["poor"])) == "", "played badly")
		var more := _asked(sim)
		if want == "kept back":
			t.check(more.is_empty() and hero.winds == winds, "the breath is kept back")
			_done(sim)
			continue
		t.check(more.get("push", "") == "poor" and more["id"] != one["id"] and more["deal"] != one["deal"] and more["tries"] == 1 and hero.winds == winds, "one more: %s" % [more])
		sim.take_events()
		if want == "silence":
			_steps(sim, 10 + Trials.PUSH + Lag.hold(sim, hero))
		else:
			_steps(sim, 80)
			t.check(sim.command(FIGHTER, "trial", {"id": more["id"], "game": {}} if want == "nothing" else _played(more, [want])) == "", want)
		var told := _of(sim.take_events(), "presses_on")
		t.check(_asked(sim).is_empty() and hero.winds == winds - int(want == "perfect") and sim.dice.queued() == 1, "%s: %d breaths, and no die" % [want, hero.winds])
		t.check(told.is_empty() if want == "silence" else told[0]["data"]["success"] == (want == "perfect"), "%s: told" % want)
		_done(sim)
	t.groups_done += 1
