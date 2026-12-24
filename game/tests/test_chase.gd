extends "res://tests/test_answers.gd"
## The new way of fighting: a blow at whoever leaves. No hero strikes by themselves or throws a d20: whoever goes out of reach
## is asked about for 0.6 s, and R strikes where the player points. A setting that strikes by itself is weaker than the hand.

const Forms := preload("res://core/forms.gd")

## The class, what is in hand or on: [the bonus to hit, the die, what is added]. A spell in hand strikes at nobody.
const HANDS := [["fighter", "", 7, 8, 4], ["paladin", "", 7, 8, 4], ["barbarian", "", 7, 12, 4], ["monk", "", 7, 8, 4], ["rogue", "sword", 7, 6, 4], ["ranger", "sword", 7, 6, 4], ["warlock", "blade", 7, 8, 4],
	["bard", "", 5, 4, 2], ["priest", "", 3, 6, 0], ["druid", "", 3, 6, 0], ["druid", "shillelagh", 7, 10, 4], ["druid", "bear", -1, 0, 0]]
const SILENT := [["wizard", ""], ["sorcerer", ""], ["rogue", "bow"], ["ranger", "bow"], ["warlock", "beam"]]
const AT := Vector3(0, 0, -1.6) # at arm's length, and half a metre further not any more


func run(tree: SceneTree) -> void:
	t = tree
	t.check(Hand.FOLLOW == 4.0 and Hand.FOLLOW > C.RUN_SPEED * MOMENT / C.TPS, "further than anybody runs in the moment")
	await _by_hand()
	await _pointed()
	await _by_itself()
	await _gone()
	await _one_question()
	await _wild_presses()
	await _kept()
	await _clock()
	await _old_way()


## A hero of this class with that in hand, the guard before them and nobody else near.
func _hero(cls: String, holds: String, mode := Combat.NEW) -> Match:
	var sim: Match = await _party([cls, "priest"])
	sim.combat = mode
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	if holds == "bear":
		hero.form = holds
	elif holds == "shillelagh":
		sim.charms.append({"id": holds, "by": 1, "n": 1, "until": sim.tick + 99999, "targets": [1], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0})
	elif holds != "":
		hero.weapon = holds
	sim.actors[FRIEND].asks = false
	sim.actors[FRIEND].react = "off"
	_ready_all(sim)
	return sim


func _ready_all(sim: Match, turn := 0.0) -> void:
	var hero: Actor = sim.actors[1]
	hero.position = SKY
	hero.yaw = deg_to_rad(turn)
	hero.reaction_ready_at = 0
	hero.attack_ready_at = 0
	hero.vex_until = 0
	hero.sneak_ready_at = 9999999
	hero.prone = false
	hero.ailments.clear()
	sim.replies.clear()
	sim.actors[FRIEND].position = SKY + FAR
	for id: int in [GUARD, OTHER]:
		var foe: Actor = sim.actors[id]
		foe.position = SKY + (AT if id == GUARD else FAR * 2)
		foe.stats = foe.stats.duplicate()
		foe.stats["ac"] = 13
		foe.max_hp = 9999
		foe.hp = 9999
		foe.hidden = 0
		foe.sapped_until = 0
		foe.reaction_ready_at = sim.tick + 9999
		foe.ailments.clear()


## One tick in which these walk so far on.
func _walks(sim: Match, by := Vector3(0, 0, -0.5), ids: Array = [GUARD]) -> Array[Dictionary]:
	var before := {}
	for id: int in sim.actors:
		before[id] = sim.actors[id].position
	for id: int in ids:
		sim.actors[id].position += by
		sim.actors[id].moving = true
	sim.take_events()
	Reactions.step(sim, before)
	for id: int in ids:
		sim.actors[id].moving = false
	return sim.take_events()


func _ask(sim: Match) -> Dictionary:
	return sim.snapshot(false, 1)["ask"]


## R, pointed so many degrees aside from the middle of the guard: [why not, the events].
func _reply(sim: Match, ask: Dictionary, aside := 0.0, more := {}) -> Array:
	var hero: Actor = sim.actors[1]
	var to: Vector3 = (sim.actors[GUARD].position - hero.position).rotated(Vector3.UP, deg_to_rad(aside))
	_dice(sim, [4, 4, 4, 4, 4, 4])
	sim.take_events()
	return [sim.command(1, "answer", {"id": ask["id"], "aim": hero.position + to * 4}.merged(more, true)), sim.take_events()]


## Everything a hero may hold: asked, and struck only on the press, in its moment, by the numbers of that weapon.
func _by_hand() -> void:
	for case: Array in HANDS:
		var sim := await _hero(case[0], case[1])
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		var bonus: int = case[2] if case[2] != -1 else int(hero.stats["attack"])
		var dice: Array = [1, case[3], case[4]] if case[1] != "bear" else Forms.ALL["bear"]["dice"]
		for press: int in [-1, 0, MOMENT - 1, MOMENT]:
			var name := "%s %s, pressed %d" % [case[0], case[1], press]
			_ready_all(sim)
			t.check(_ask(sim).is_empty(), "%s: nobody has left yet" % name)
			var seen := _walks(sim)
			var ask := _ask(sim)
			t.check(seen.is_empty() and guard.hp == 9999 and hero.reaction_ready_at == 0 and hero.yaw == 0.0, "%s: the hero does nothing by themselves: %s" % [name, seen])
			t.check(ask.get("what", "") == "leaving" and ask["source"] == GUARD and ask["until"] == sim.tick + MOMENT and ask["after"], "%s: but the player is asked: %s" % [name, ask])
			t.check(ask["hand"] == [Hand.grace(bonus, false, false), 0], "%s: %+d to hit: %s" % [name, bonus, ask["hand"]])
			t.check(sim.held.is_empty() and guard.position == SKY + AT + Vector3(0, 0, -0.5), "%s: nobody waits, whoever leaves is off" % name)
			if press == -1:
				seen = _tick(sim, MOMENT + 2)
				t.check(seen.is_empty() and _ask(sim).is_empty() and hero.reaction_ready_at == 0, "%s: gone, nothing spent: %s" % [name, seen])
				continue
			_tick(sim, press)
			guard.position += Vector3(0, 0, -1.8) # a foe walks on while the player makes up their mind
			var said := _reply(sim, ask, 0.0, {"stroke": "right"})
			var told := _of(said[1], "attack")
			if press == MOMENT:
				t.check(said[0] != "" and told.is_empty() and hero.reaction_ready_at == 0, "%s: too late: %s" % [name, said])
				continue
			t.check(said[0] == "" and told.size() == 1 and _of(said[1], "reaction").size() == 1 and hero.reaction_ready_at == sim.tick + C.REACTION_TICKS, "%s: one blow for one reaction: %s" % [name, said])
			var blow: Dictionary = told[0]["data"]
			t.check(not blow.has("face") and not blow.has("chance") and blow["clean"] == "perfect" and blow["stroke"] == "right" and blow["weapon"].ends_with("вдогонку"), "%s: by the hand, not by the d20: %s" % [name, blow])
			t.check(blow["sides"] == dice[1] and blow["faces"].size() == dice[0] and blow["damage_bonus"] == dice[2] and 9999 - guard.hp == blow["damage"] and blow["damage"] > 0, "%s: %s of the weapon in hand: %s" % [name, dice, blow])
			t.check(hero.attack_ready_at == 0, "%s: the left button has not been used" % name)
			t.check(_ask(sim).is_empty() and _reply(sim, ask)[0] != "", "%s: once" % name)
		_done(sim)
	for case: Array in SILENT:
		var sim := await _hero(case[0], case[1])
		t.check(_walks(sim).is_empty() and _ask(sim).is_empty(), "%s: nothing to strike with" % [case])
		_done(sim)
	t.groups_done += 1


## What the question promises is what comes of it, on both sides of every border; past the last one it is a miss, and paid for.
func _pointed() -> void:
	var sim := await _hero("priest", "")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	for tilt: int in [0, 1, -1]:
		for further: float in [0.0, 1.5]:
			var border := 0
			while border < 3:
				for over: float in [-0.3, 0.3]:
					_ready_all(sim)
					guard.shaken_until = sim.tick + 99 if tilt == 1 else 0
					hero.sapped_until = sim.tick + 99 if tilt == -1 else 0
					_walks(sim, Vector3(0, 0, -0.5 - further))
					var ask := _ask(sim)
					var zone := Hand.zone(Hand.half(hero.position, guard.position, guard.radius), ask["hand"][0], "priest", int(guard.stats["dex_save"]))
					var aside: float = zone[border] + over
					var promised := Hand.judge(aside, Hand.half(hero.position, guard.position, guard.radius), ask["hand"][0], "priest", int(guard.stats["dex_save"]))
					var said := _reply(sim, ask, aside)
					var blow: Dictionary = _of(said[1], "attack")[0]["data"]
					var name := "tilt %d, %.1f m on, %.1f degrees" % [tilt, further, aside]
					t.check(ask["hand"][1] == tilt and blow["clean"] == promised and blow["hit"] == (promised != ""), "%s: '%s' and '%s'" % [name, promised, blow["clean"]])
					t.check((guard.hp < 9999) == blow["hit"] and hero.reaction_ready_at > sim.tick, "%s: a miss costs the reaction too" % name)
				border += 1
	# Behind the back the look has to turn first: the blow does not go further than so many degrees from it.
	_ready_all(sim, 180.0)
	guard.shaken_until = 0
	hero.sapped_until = 0
	_walks(sim)
	var back := _reply(sim, _ask(sim))
	t.check(back[0] == "" and not _of(back[1], "attack")[0]["data"]["hit"] and absf(angle_difference(hero.yaw, PI)) < 0.01, "a blow with the back to the foe goes past, and nobody turns the hero: %s" % [back])
	# An open foe, pointed at well: critical, as with the left button.
	_ready_all(sim)
	guard.open_until = sim.tick + 9
	_walks(sim)
	t.check(_of(_reply(sim, _ask(sim))[1], "attack")[0]["data"]["crit"], "an open foe is open to this too")
	guard.open_until = 0
	# One who crawls away is near enough for the advantage a fallen one gives, though out of reach by then.
	_ready_all(sim)
	guard.prone = true
	_walks(sim)
	var low := _ask(sim)
	t.check(low["hand"] == [Hand.grace(3, true, false), 1] and _of(_reply(sim, low)[1], "attack")[0]["data"]["adv"], "crawling away: %s" % low)
	_done(sim)
	t.groups_done += 1


## Held R has chosen a setting, or the player is away: it strikes at once, by the chance and not by a d20; "off" does nothing.
func _by_itself() -> void:
	for cls: String in C.REACTIONS:
		var bonus: int = {"bard": 5, "priest": 3, "druid": 3}.get(cls, 7)
		var sim := await _hero(cls, {"rogue": "sword", "ranger": "sword", "warlock": "blade"}.get(cls, ""))
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		for way: Array in C.REACTIONS[cls]:
			_ready_all(sim, 180.0)
			sim.command(1, "react", {"mode": way[0]})
			_dice(sim, [4, 4, 4, 4])
			var told := _of(_walks(sim), "attack")
			t.check(_ask(sim).is_empty() and told.size() == int("leaving" in way[2]), "%s, %s: %s" % [cls, way[0], told])
			if not told.is_empty():
				var blow: Dictionary = told[0]["data"]
				t.check(not blow.has("face") and not blow.has("clean") and not blow.has("stroke") and blow["hit"] and blow["chance"] == roundi(Hand.chance(bonus, 13, false, false) * 100.0), "%s, %s: weighed: %s" % [cls, way[0], blow])
				t.check(hero.reaction_ready_at > sim.tick and guard.position == SKY + AT + Vector3(0, 0, -0.5), "%s: paid for, and the guard walks on" % cls)
		_done(sim)
	var sim := await _hero("druid", "bear")
	sim.command(1, "react", {"mode": "all"})
	var bite := _of(_walks(sim), "attack")
	t.check(bite.size() == 1 and bite[0]["data"].has("chance"), "a beast as well: %s" % [bite])
	_done(sim)
	sim = await _hero("fighter", "")
	sim.away = [1]
	t.check(_of(_walks(sim), "attack").size() == 1 and _ask(sim).is_empty(), "whoever is away is stood in for by the first setting")
	sim.away = []
	_ready_all(sim)
	_walks(sim)
	sim.away = [1]
	t.check(_ask(sim).is_empty() and _tick(sim, MOMENT).is_empty(), "lost in the middle of it: the foe is gone")
	_done(sim)
	t.groups_done += 1


## What takes the question away: nothing is spent, and a press says so.
func _gone() -> void:
	var sim := await _hero("rogue", "sword")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	for how: String in ["far", "floor", "hidden", "invisible", "dead", "captured", "stunned", "prone", "bow", "spent", "charmed", "removed"]:
		_ready_all(sim)
		hero.weapon = "sword"
		_walks(sim)
		var ask := _ask(sim)
		t.check(not ask.is_empty(), "%s: asked" % how)
		match how:
			"far":
				guard.position = SKY + Vector3(0, 0, -C.REACH - guard.radius - Hand.FOLLOW - 0.05)
			"floor":
				guard.position.y -= 1.3
			"hidden":
				guard.hidden = 20
			"invisible":
				Ailments.afflict(sim, guard, "invisible", 0, 9999)
			"dead":
				guard.hp = 0
			"captured":
				guard.captured = true
			"stunned":
				Ailments.afflict(sim, hero, "stunned", GUARD, 60)
			"prone":
				hero.prone = true
			"bow":
				hero.weapon = "bow"
			"spent":
				hero.reaction_ready_at = sim.tick + 50
			"charmed":
				Ailments.afflict(sim, hero, "charmed", GUARD, 9999)
			"removed":
				sim._remove(GUARD)
		var spent := hero.reaction_ready_at
		t.check(_ask(sim).is_empty(), "%s: not asked any more" % how)
		if how != "removed":
			var said := _reply(sim, ask)
			t.check(said[0] != "" and said[1].is_empty() and hero.reaction_ready_at == spent, "%s: refused for nothing: %s" % [how, said])
		guard.captured = false
	_done(sim)
	# In the yard: a wall between the two.
	sim = await _hero("fighter", "")
	hero = sim.actors[1]
	guard = sim.actors[GUARD]
	_walks(sim)
	hero.position = Vector3(0, 0, 6)
	guard.position = Vector3(0, 0, 6)
	var free: bool = sim.line_clear(hero.eye(), guard.eye())
	var walled := Vector3.INF
	for i in 72: # wherever the nearest one stands
		for far: float in [2.0, 3.0, 4.0]:
			for from: Vector3 in [Vector3(0, 0, 6), Vector3(8, 0, 0), Vector3(-8, 0, 0), Vector3(0, 0, -6)]:
				var spot := from + Vector3(0, 0, -far).rotated(Vector3.UP, deg_to_rad(i * 5.0))
				if walled == Vector3.INF and not sim.line_clear(from + Vector3(0, 1.6, 0), spot + Vector3(0, 1.6, 0)):
					walled = spot
					hero.position = from
	t.check(free and walled != Vector3.INF, "there is a wall somewhere")
	guard.position = walled
	t.check(_ask(sim).is_empty(), "behind it nobody is struck: %s, %s" % [hero.position, walled])
	# Who is not asked about at all.
	for how: String in ["disengaged", "carried", "within", ""]:
		_ready_all(sim)
		guard.disengage_until = sim.tick + 9 if how == "disengaged" else 0
		guard.stray = how == "carried"
		var seen := _walks(sim, Vector3(0, 0, -0.2) if how == "within" else Vector3(0, 0, -0.5))
		t.check(seen.is_empty() and _ask(sim).is_empty() == (how != ""), "'%s': %s" % [how, _ask(sim)])
	_done(sim)
	t.groups_done += 1


## One hero is asked about one foe at a time, and a blow that has come goes before one that may be dealt.
func _one_question() -> void:
	var sim := await _hero("fighter", "")
	var other: Actor = sim.actors[OTHER]
	_walks(sim)
	var first := _ask(sim)
	other.position = SKY + Vector3(1.6, 0, 0)
	_tick(sim, 3)
	_walks(sim, Vector3(0.5, 0, 0), [OTHER])
	t.check(_ask(sim) == first and sim.replies.size() == 1, "whoever leaves second does not take the aim away")
	_tick(sim, MOMENT)
	other.position = SKY + Vector3(1.6, 0, 0)
	_walks(sim, Vector3(0.5, 0, 0), [OTHER])
	t.check(_ask(sim)["source"] == OTHER and _ask(sim)["id"] != first["id"], "later it is asked about")
	sim.actors[OTHER].hp = 0
	_walks(sim, -Vector3(0, 0, -0.5))
	_walks(sim)
	t.check(_ask(sim).get("source", 0) == GUARD, "and whoever is no more does not stand in the way: %s" % _ask(sim))
	_done(sim)
	# The rogue is struck while another one leaves: first the blow, and after the answer nothing is left to strike with.
	for press: bool in [false, true]:
		sim = await _scene("rogue")
		var hero: Actor = sim.actors[1]
		hero.weapon = "sword"
		var begun := _begin(sim, "")
		sim.actors[OTHER].kind = "guard"
		sim.actors[OTHER].stats = sim.actors[GUARD].stats
		sim.actors[OTHER].position = SKY + AT
		_walks(sim, Vector3(0, 0, -0.5), [OTHER])
		t.check(_ask(sim)["what"] == "leaving", "one leaves")
		_comes(sim, [begun[0], sim.tick + 1], "")
		sim.actors[GUARD].windup_until = sim.tick
		Threats.step(sim, sim.actors.keys())
		t.check(_ask(sim).get("what", "") == "dodge" and sim.held.size() == 1, "the blow of the other goes first: %s" % _ask(sim))
		if press:
			sim.command(1, "answer", {"id": _ask(sim)["id"]})
			_tick(sim)
			t.check(_ask(sim).is_empty() and hero.reaction_ready_at > sim.tick, "one reaction in a round")
		_done(sim)
	t.groups_done += 1


## The client says where it points and nothing else; what is no direction is the look of the hero.
func _wild_presses() -> void:
	var sim := await _hero("fighter", "")
	var hero: Actor = sim.actors[1]
	for aim: Variant in [Vector3(NAN, 0, 0), Vector3(INF, 0, 0), "there", null, 5, SKY]:
		_ready_all(sim)
		_walks(sim)
		var said := _reply(sim, _ask(sim), 0.0, {"aim": aim})
		t.check(said[0] == "" and _of(said[1], "attack")[0]["data"]["clean"] == "perfect" and hero.hand_at.is_finite(), "%s: straight on: %s" % [aim, said])
	_ready_all(sim)
	_walks(sim)
	var ask := _ask(sim)
	for wrong: Variant in ["", "up", 1, null]:
		var said := _reply(sim, ask, 0.0, {"stroke": wrong})
		t.check(said[0] == "Такого взмаха нет" and said[1].is_empty() and _ask(sim) == ask and hero.reaction_ready_at == 0, "%s: no such stroke, and the question stands: %s" % [wrong, said])
	t.check(_reply(sim, ask, 0.0, {"target": OTHER, "damage": 500})[0] == "" and sim.actors[OTHER].hp == 9999 and sim.actors[GUARD].hp > 9900, "nobody else is struck by it")
	var server: Node = Server.new()
	t.check(server._valid("answer", {"id": 1}) and server._valid("answer", {"id": 1, "aim": Vector3.ZERO, "stroke": "left"}), "the wire knows the words")
	for wrong: Dictionary in [{"id": 1, "aim": "there"}, {"id": 1, "stroke": 2}, {"id": 1, "target": GUARD}, {"id": "1"}]:
		t.check(not server._valid("answer", wrong), "and no others: %s" % wrong)
	server.free()
	# A friend at the same table is told nothing of it, nor is the master.
	_ready_all(sim)
	_walks(sim)
	t.check(not _ask(sim).is_empty() and sim.snapshot(false, FRIEND)["ask"].is_empty() and not sim.snapshot(true, 0).has("ask"), "only whoever is asked")
	_done(sim)
	t.groups_done += 1


## The pause keeps the moment, and so does a saved game.
func _kept() -> void:
	var sim := await _hero("barbarian", "")
	_walks(sim)
	_tick(sim, 4)
	var ask := _ask(sim)
	sim.game_master("pause", {})
	for i in 60:
		sim.step()
	t.check(_ask(sim) == ask and _reply(sim, ask)[0] == "Пауза", "nothing runs out")
	sim.game_master("pause", {})
	var path := OS.get_user_data_dir().path_join("chase-%d.tbsave" % OS.get_process_id())
	t.check(Save.write(path, Save.capture(sim)) == OK, "written")
	var other := await _party(["fighter"])
	other.load_state(Save.read(path)["data"])
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	other.paused = false
	for one: Match in [sim, other]:
		t.check(_ask(one) == ask, "the same question: %s" % _ask(one))
		t.check(_of(_reply(one, ask)[1], "attack").size() == 1, "and it may be answered")
		_done(one)
	t.groups_done += 1


## The clock of the match itself, a guard who walks and runs away: still there to be struck at the last tick of the moment.
func _clock() -> void:
	for runs: bool in [false, true]:
		var sim := await _hero("paladin", "")
		var hero: Actor = _put(sim, 1, FREE, FREE + Vector3(1, 0, 0))
		var guard: Actor = _put(sim, GUARD, FREE + Vector3(1.4, 0, 0))
		sim.gm_body = GUARD
		var asked := 0
		for i in 40:
			sim.set_input(GUARD, Vector2(1, 0), 0.0, runs)
			t.check(_of(_steps(sim, 1), "attack").is_empty(), "nobody strikes")
			asked += int(not _ask(sim).is_empty())
			if asked == MOMENT:
				break
		t.check(asked == MOMENT, "asked for the whole moment, running %s: %d ticks, %.1f m" % [runs, asked, hero.flat_distance(guard.position)])
		var said := _reply(sim, _ask(sim))
		t.check(said[0] == "" and _of(said[1], "attack")[0]["data"]["clean"] == "perfect", "and struck at its end: %s" % [said])
		_done(sim)
	t.groups_done += 1


## In the old way the hero still turns and throws the d20, whatever is left of the new one.
func _old_way() -> void:
	for case: Array in HANDS:
		var sim := await _hero(case[0], case[1], Combat.OLD)
		var hero: Actor = sim.actors[1]
		_ready_all(sim, 180.0)
		hero.react = C.REACTIONS[case[0]].filter(func(way: Array) -> bool: return "leaving" in way[2])[0][0]
		_dice(sim, [15, 4, 4, 4])
		var told := _of(_walks(sim), "attack")
		t.check(hero.asks and told.size() == 1 and sim.replies.is_empty() and not sim.snapshot(false, 1).has("ask"), "%s: at once: %s" % [case, told])
		var blow: Dictionary = told[0]["data"]
		t.check(blow["face"] == 15 and not blow.has("clean") and not blow.has("chance") and absf(angle_difference(hero.yaw, 0.0)) < 0.01, "%s: with the d20, turned to the guard: %s" % [case, blow])
		var bonus: int = {"bear": int(hero.stats["attack"]), "shillelagh": 3}.get(case[1], case[2]) # there the spell on the staff is forgotten
		t.check(blow["bonus"] == bonus, "%s: %+d" % [case, blow["bonus"]])
		_done(sim)
	t.groups_done += 1
