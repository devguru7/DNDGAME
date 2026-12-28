extends "res://tests/test_their_arrows.gd"
## The new way of fighting: a block. A blow of an arm, begun by a real foe and come true in its own tick, is turned
## aside whole by a press inside the window; the window for every bonus, what a block needs, what it leaves alone.

const Block := preload("res://sim/block.gd")
const Items := preload("res://core/items.gd")
const HandView := preload("res://view/hand_view.gd")

## The bonus to hit -> seconds. The four of the design and what lies between and beyond them.
const WINDOWS := {-3: 0.25, 0: 0.25, 1: 0.26, 2: 0.27, 3: 0.28, 4: 0.29, 5: 0.30, 6: 0.315, 7: 0.33, 8: 0.345, 9: 0.36, 10: 0.375, 11: 0.39}
## The class, the weapon drawn, what it meets a blow with by its own strength and skill.
const HANDS := [["fighter", "", 7], ["paladin", "", 7], ["barbarian", "", 7], ["monk", "", 7], ["rogue", "sword", 7], ["rogue", "bow", 7], ["ranger", "bow", 7], ["ranger", "sword", 7],
	["warlock", "blade", 7], ["warlock", "beam", 5], ["bard", "", 5], ["sorcerer", "", 5], ["priest", "", 3], ["druid", "", 3], ["wizard", "", 2]]


func run(tree: SceneTree) -> void:
	t = tree
	_reckoning()
	await _every_bonus()
	await _every_class()
	await _needs()
	await _sides()
	await _arrows()
	await _many()
	await _two_foes()
	await _wild_clients()
	await _nothing_left()
	await _foretold()
	await _without()


func _reckoning() -> void:
	for bonus: int in WINDOWS:
		t.check(is_equal_approx(Hand.block_window(bonus), WINDOWS[bonus]), "%+d: %.4f s" % [bonus, Hand.block_window(bonus)])
		var wide: float = WINDOWS[bonus] * C.TPS
		t.check(Hand.meets(100.0, 100.0, WINDOWS[bonus]) and Hand.meets(100.0 - wide, 100.0, WINDOWS[bonus]) and not Hand.meets(100.0 - wide - 0.02, 100.0, WINDOWS[bonus]) and not Hand.meets(100.01, 100.0, WINDOWS[bonus]), "%+d: both ends of it" % bonus)
		# The first moment the screen says "now", whatever part of a tick its clock is in, with the server a whole tick behind it.
		for part in 10:
			var now := 80.0 + part * 0.1
			while not Hand.promised(now, 100.0, WINDOWS[bonus]):
				now += 0.1
			t.check(now <= 100.0 and Hand.meets(Hand.believed(now, floori(now) - 1, 0.0), 100.0, WINDOWS[bonus]), "%+d: the server agrees with the strip at %.1f" % [bonus, now])
	t.check(is_equal_approx(Hand.block_window(7.5), 0.3375), "a blessing is not a whole number")
	for case: Array in [[{"kept": true}, "удар отбит"], [{"kept": false, "why": "", "early": 0.234}, "Блок не помог: рано на 0,23 с"], [{"kept": false, "why": "turn", "early": 0.0}, "Блок не помог: повернитесь к врагу"]]:
		t.check(HandView.blocked(case[0]) == case[1], HandView.blocked(case[0]))
	t.groups_done += 1


## The guard before the hero, both fresh, its arm raised: the tick the blow comes at.
func _raised(sim: Match, turn := 0.0) -> int:
	_face(sim, turn)
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.hp = hero.max_hp
	hero.prone = false
	hero.block_at = 0.0
	hero.block_ready_at = 0
	guard.windup_until = 0
	guard.attack_ready_at = 0
	sim.hazards.clear()
	Threats.start_swing(sim, guard, hero)
	return guard.windup_until


## A press so many ticks before the blow, by the server's clock then: [why it was refused, the events of the blow].
func _pressed(sim: Match, comes: int, before: float, id := 1) -> Array:
	var moment := comes - before
	sim.tick = ceili(moment)
	var why := sim.command(id, "block", {"moment": moment})
	return [why, _comes(sim, comes)]


func _comes(sim: Match, at: int) -> Array[Dictionary]:
	sim.tick = at
	_dice(sim, [4, 4, 4, 4, 4, 4])
	sim.take_events()
	Threats.step(sim, sim.actors.keys())
	return sim.take_events()


func _kept(events: Array[Dictionary]) -> bool:
	return _of(events, "blocked").any(func(event: Dictionary) -> bool: return event["data"]["kept"])


## The window on the server for every bonus, both sides of each of its ends, in hundredths of a tick.
func _every_bonus() -> void:
	var sim: Match = await _duel("fighter")
	var hero: Actor = sim.actors[1]
	hero.stats = hero.stats.duplicate(true)
	for bonus: int in WINDOWS:
		hero.stats["attack"] = bonus
		var wide: float = WINDOWS[bonus] * C.TPS
		t.check(is_equal_approx(Block.window(sim, hero), WINDOWS[bonus]), "%+d: the hero's is %.3f s" % [bonus, Block.window(sim, hero)])
		for case: Array in [[0.0, true], [wide / 2, true], [wide - 0.01, true], [wide + 0.02, false], [wide + 3.0, false], [C.GUARD_WINDUP, false]]:
			var out := _pressed(sim, _raised(sim), case[0])
			var name := "%+d, pressed %.2f ticks before" % [bonus, case[0]]
			t.check(out[0] == "" and _kept(out[1]) == case[1], "%s: %s %s" % [name, out[0], out[1]])
			t.check((hero.hp == hero.max_hp) == case[1] and _of(out[1], "attack").is_empty() == case[1], "%s: the whole blow or none of it" % name)
			if not case[1]:
				var said: Dictionary = _of(out[1], "blocked")[0]
				t.check(said["data"]["why"] == "" and absf(said["data"]["early"] * C.TPS - case[0] + wide) < 0.001 and said["only"] == [hero.seat], "%s: told how early, and only to whoever pressed: %s" % [name, said])
	# After the blow it is too late, whatever moment the client names.
	var comes := _raised(sim)
	t.check(_of(_comes(sim, comes), "attack").size() == 1 and hero.hp < hero.max_hp, "nobody waits for a press that has not come")
	var after := hero.hp
	t.check(sim.command(1, "block", {"moment": comes - 1.0}) == "" and hero.hp == after, "and it is not taken back")
	_done(sim)
	t.groups_done += 1


func _every_class() -> void:
	for case: Array in HANDS:
		var sim: Match = await _duel(case[0])
		var hero: Actor = sim.actors[1]
		if case[1] != "":
			hero.weapon = case[1]
		var name := "%s %s" % [case[0], case[1]]
		t.check(is_equal_approx(Block.window(sim, hero), WINDOWS[case[2]]), "%s: %.3f s" % [name, Block.window(sim, hero)])
		var wide: float = WINDOWS[case[2]] * C.TPS
		t.check(_kept(_pressed(sim, _raised(sim), wide - 0.01)[1]) and not _kept(_pressed(sim, _raised(sim), wide + 0.02)[1]), "%s: and so it goes" % name)
		if case[0] == "fighter":
			for more: Array in [["bless", 9.5], ["bane", 4.5], ["poisoned", 0.0], ["frightened", 0.0]]:
				var was := [hero.ailments.duplicate(true), hero.conc]
				match more[0]:
					"bless":
						hero.conc = {"kind": "bless", "targets": [1], "until": sim.tick + 9999}
					"bane":
						sim.charms.append({"id": "bane", "by": GUARD, "n": 1, "until": sim.tick + 9999, "targets": [1], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0})
					_:
						Ailments.afflict(sim, hero, more[0], GUARD, 9999)
				t.check(is_equal_approx(Block.window(sim, hero), Hand.block_window(more[1])), "%s: %.3f s" % [more[0], Block.window(sim, hero)])
				hero.ailments = was[0]
				hero.conc = was[1]
				sim.charms.clear()
			hero.stats = hero.stats.merged({"gear": {"edges": {"longsword": 1}, "aim": 0, "shots": 0}, "bare": hero.stats})
			t.check(is_equal_approx(Block.window(sim, hero), WINDOWS[8]), "a sword +1: %.3f s" % Block.window(sim, hero))
		if case[0] == "priest":
			hero.stats = Items.fitted(hero.stats, ["gauntlets_ogre"])
			t.check(is_equal_approx(Block.window(sim, hero), WINDOWS[7]), "ogre hands, counted once: %.3f s" % Block.window(sim, hero))
		if case[0] == "druid":
			hero.wear("wolf")
			t.check(is_equal_approx(Block.window(sim, hero), WINDOWS[4]), "teeth: %.3f s" % Block.window(sim, hero))
		_done(sim)
	for kind: String in C.HEROES:
		var key: String = Arms.GUARD.get(kind, Arms.left(kind, "sword"))
		t.check(Arms.wields(key), "%s has something to meet a blow with: %s" % [kind, key])
	t.groups_done += 1


## What stands in the way of a block, and that it is said beforehand in the same word.
func _needs() -> void:
	var sim: Match = await _duel("fighter")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	for case: Array in [["straight", 0.0, ""], ["to the left", 59.0, ""], ["to the right", -59.0, ""], ["too far to the left", 61.0, "turn"], ["the back", 180.0, "turn"], ["lying", 0.0, "prone"], ["blind", 0.0, "unseen"], ["two hands", 0.0, ""]]:
		var comes := _raised(sim, case[1])
		sim.tick = comes - 4
		t.check(sim.command(1, "block", {"moment": float(sim.tick)}) == "", "%s: it goes up" % case[0])
		hero.prone = case[0] == "lying"
		hero.grip = "two" if case[0] == "two hands" else "one"
		if case[0] == "blind":
			Ailments.afflict(sim, hero, "blinded", GUARD, 9999)
		var told := Block.foretells(sim, hero)
		t.check(told["blows"] == ([[GUARD, comes, case[2]]] if case[0] != "blind" else []), "%s: said beforehand: %s" % [case[0], told])
		var events := _comes(sim, comes)
		t.check(_kept(events) == (case[2] == "") and (hero.hp == hero.max_hp) == (case[2] == ""), "%s: %s" % [case[0], events])
		t.check(case[2] == "" or _of(events, "blocked")[0]["data"]["why"] == case[2], "%s: and afterwards" % case[0])
		hero.ailments.clear()
	hero.grip = "one"
	# Refused at once.
	hero.prone = true
	t.check(sim.command(1, "block", {}) == "Лёжа не закрыться", "lying down")
	hero.prone = false
	hero.block_ready_at = 0
	Ailments.afflict(sim, hero, "stunned", GUARD, 9999)
	var comes := _raised(sim)
	sim.tick = comes - 4
	t.check(sim.command(1, "block", {}) != "" and hero.block_at == 0.0 and Block.foretells(sim, hero).is_empty(), "stunned")
	hero.ailments.clear()
	comes = _raised(sim)
	sim.tick = comes - 4
	sim.command(1, "block", {})
	Ailments.afflict(sim, hero, "stunned", GUARD, 9999)
	t.check(not _kept(_comes(sim, comes)) and hero.hp < hero.max_hp, "stunned with the block up")
	hero.ailments.clear()
	sim.gm_body = GUARD
	t.check(sim.command(GUARD, "block", {}) == "Это могут герои" and guard.block_at == 0.0, "a foe in the master's hands has no block")
	sim.gm_body = 0
	# One press, then a pause, unless it has met something.
	comes = _raised(sim)
	sim.tick = comes - 20
	t.check(sim.command(1, "block", {}) == "", "the first press, too early")
	for early: int in [12, 5, 1]:
		sim.tick = comes - early
		t.check(sim.command(1, "block", {}) == "Рука ещё не вернулась", "pressing again and again, %d before" % early)
	t.check(not _kept(_comes(sim, comes)), "does not help")
	sim.tick = comes + 10
	t.check(sim.command(1, "block", {}) == "", "a second after the first it is ready")
	t.check(_kept(_pressed(sim, _raised(sim), 3.0)[1]) and hero.block_ready_at == sim.tick and sim.command(1, "block", {}) == "", "after one that has met a blow, at once")
	_done(sim)
	t.groups_done += 1


## A fighter's block to the side the blow comes from opens the foe and makes the next blow perfect; to another side, a still one, and by the
## hands of anybody else it is a block like any other.
func _sides() -> void:
	var seen := {}
	for kind: String in ["fighter", "paladin"]:
		var sim: Match = await _duel(kind)
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		for side: String in ["left", "right", "over", "", "wrong"]:
			var comes := _raised(sim)
			seen[guard.stroke] = true
			var at: String = Hand.SIDES.keys()[(Hand.SIDES.keys().find(guard.stroke) + 1) % 3] if side == "wrong" else side
			if side in Hand.SIDES:
				guard.stroke = side
			t.check(guard.state()["side"] == guard.stroke, "the arm says where it comes from")
			sim.tick = comes - 3
			hero.riposte = 0
			guard.open_until = 0
			t.check(sim.command(1, "block", {"moment": comes - 3.0, "side": at}) == "", "it goes up")
			var events := _comes(sim, comes)
			var right: bool = side in Hand.SIDES and kind == "fighter"
			t.check(_kept(events) and _of(events, "blocked")[0]["data"].has("counter") == right and (hero.riposte == GUARD) == right, "%s, %s: %s" % [kind, side, events])
			t.check(guard.open_until == comes + (Hand.COUNTERED if right else Hand.OPEN_TICKS), "%s, %s: open for %d" % [kind, side, guard.open_until - comes])
		t.check(sim.command(1, "block", {"side": "below"}) == "Такой стороны нет", "there is no such side")
		if kind == "fighter":
			for late: bool in [false, true]:
				hero.riposte = GUARD
				hero.riposte_until = sim.tick + Hand.RIPOSTE
				if late:
					sim.tick += Hand.RIPOSTE
				t.check(sim.Hand.ripostes(sim, hero, guard) != late and not sim.Hand.ripostes(sim, hero, hero), "only this foe, and not for ever")
				sim.Powers.upkeep(sim, hero)
				t.check((hero.riposte == 0) == late and hero.state().has("riposte") != late, "and it is told")
		_done(sim)
	t.check(seen.size() == 3, "a guard strikes from all the three sides: %s" % [seen.keys()])
	for case: Array in [[Vector2(20, 5), "left"], [Vector2(-20, 5), "right"], [Vector2(5, -20), "over"], [Vector2(5, 20), ""], [Vector2(2, 0), ""], [Vector2(INF, 0), ""]]:
		t.check(Hand.side(case[0]) == case[1], "the mouse goes %s: %s" % [case[0], Hand.side(case[0])])
	t.groups_done += 1


## An arrow is held by a shield and by nothing else.
func _arrows() -> void:
	var sim := await _post()
	var hero: Actor = sim.actors[1]
	for case: Array in [["fighter", "one", true], ["fighter", "two", false], ["paladin", "one", true], ["priest", "one", true], ["druid", "one", true], ["druid", "wolf", false], ["wizard", "one", false], ["monk", "one", false], ["ranger", "one", false]]:
		for pressed: bool in [true, false]:
			var body := _again(sim, Vector3(0, 0, -10))
			hero.kind = case[0]
			hero.grip = "two" if case[1] == "two" else "one"
			hero.wear("wolf" if case[1] == "wolf" else "")
			hero.react = "off"
			hero.face_towards(body.position)
			hero.block_ready_at = 0
			hero.block_at = 0.0
			Threats.start_aim(sim, body, hero)
			sim.tick = body.windup_until - 5
			t.check(Block.foretells(sim, hero)["blows"] == [[OTHER, body.windup_until, "" if case[2] else "arrow"]], "%s: said beforehand: %s" % [case[0], Block.foretells(sim, hero)])
			if pressed:
				sim.command(1, "block", {"moment": float(sim.tick)})
			var out := _fired(sim)
			t.check((out[0] == []) == (case[2] and pressed) and _of(out[1], "arrow").size() == 1, "%s, %s, pressed %s: %s" % [case[0], case[1], pressed, out[0]])
			t.check(_of(out[1], "arrow")[0]["data"]["to"].distance_to(hero.position) < 2.5, "%s: it ends at the hero either way" % case[0])
	_done(sim)
	t.groups_done += 1


## The keeper's anchor sweeps over everybody: each answers for themselves, whoever leads the keeper.
func _many() -> void:
	var sim := await _post()
	sim.actors[OTHER].position = SKY + FAR
	sim.spawn_keeper()
	sim.brains.clear()
	var keeper: Actor = sim.actors.values().filter(func(body: Actor) -> bool: return body.kind == "keeper")[0]
	for led: bool in [false, true]:
		for who: Array in [[], [1], [2], [1, 2]]:
			keeper.position = SKY
			keeper.yaw = 0.0
			keeper.windup_until = 0
			keeper.attack_ready_at = 0
			for id: int in [1, 2]:
				var hero: Actor = sim.actors[id]
				hero.position = SKY + Vector3(0.8 if id == 1 else -0.8, 0, -1.8)
				hero.face_towards(keeper.position)
				hero.max_hp = 200
				hero.hp = 200
				hero.react = "off"
				hero.block_at = 0.0
				hero.block_ready_at = 0
			if led:
				sim.gm_body = keeper.id
				t.check(sim.command(keeper.id, "attack", {}) == "", "the master strikes with the keeper")
			else:
				Threats.start_swing(sim, keeper, sim.actors[1])
			var comes := keeper.windup_until
			sim.tick = comes - 3
			for id: int in who:
				t.check(sim.command(id, "block", {"moment": float(sim.tick)}) == "", "up")
			var events := _comes(sim, comes)
			t.check([1, 2].filter(func(id: int) -> bool: return sim.actors[id].hp == 200) == who, "led %s, %s: only they stay whole" % [led, who])
			t.check(_of(events, "whiff").size() == int(who.size() == 2) and (who.size() < 2 or _of(events, "whiff")[0]["data"].get("met", false)), "led %s, %s: the arm goes past only if nobody was struck" % [led, who])
			t.check(keeper.windup_until == 0 and keeper.open_until > sim.tick and not Threats.hazard_of(sim, keeper.id, "sector"), "led %s, %s: and the blow is over" % [led, who])
			sim.gm_body = 0
	# A brace behind the shield is torn off all the same.
	var at: Vector3 = Map.BRACES["mirror_north"]["point"]
	keeper.position = Vector3(at.x - 1.6, 4, -11.0)
	keeper.face_towards(at)
	sim.actors[2].position = SKY + FAR
	sim.actors[1].position = keeper.position + keeper.forward() * 1.5
	sim.actors[1].face_towards(keeper.position)
	sim.actors[1].hp = 200
	keeper.attack_ready_at = 0
	Threats.start_swing(sim, keeper, sim.actors[1])
	sim.tick = keeper.windup_until - 3
	sim.command(1, "block", {})
	t.check(_kept(_comes(sim, keeper.windup_until)) and sim.actors[1].hp == 200 and sim.mission.braces["mirror_north"] == 0, "the hero is whole, the brace is not: %s" % [sim.mission.braces])
	keeper.position = SKY
	sim.actors[1].position = SKY + Vector3(0.8, 0, -1.8)
	# A wave of water is not a blow of an arm.
	var hero: Actor = sim.actors[1]
	hero.hp = 200
	keeper.windup_until = 0
	Threats.start_wave(sim, keeper, keeper.forward(), 1)
	sim.tick = keeper.windup_until - 3
	hero.block_ready_at = 0
	sim.command(1, "block", {"moment": float(sim.tick)})
	t.check(Block.foretells(sim, hero)["blows"] == [] and _of(_comes(sim, keeper.windup_until), "blocked").is_empty() and hero.hp < 200, "a wave is left, not blocked")
	_done(sim)
	t.groups_done += 1


## Two at once and one after the other: a press meets all that comes while it stands, and after one that has met something
## the next may be raised at once.
func _two_foes() -> void:
	var sim: Match = await _duel("fighter")
	sim.spawn_reinforcement()
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	var second: Actor = sim.actors[sim.EXTRA_ID]
	second.kind = "guard"
	second.stats = sim.actors[GUARD].stats
	for case: Array in [[5, false, true], [30, false, false], [30, true, true]]: # ticks between the blows, a second press, whether the second is met
		var comes := _raised(sim)
		second.position = hero.position + Vector3(NEAR, 0, 0.6)
		second.face_towards(hero.position)
		second.windup_until = 0
		second.attack_ready_at = 0
		Threats.start_swing(sim, second, hero)
		second.windup_until = comes + case[0]
		sim.tick = comes - 1
		sim.command(1, "block", {})
		t.check(_kept(_comes(sim, comes)), "%s: the first is met" % [case])
		if case[1]:
			sim.tick = comes + case[0] - 4
			t.check(sim.command(1, "block", {}) == "", "%s: up again" % [case])
		t.check(_kept(_comes(sim, comes + case[0])) == case[2] and (hero.hp == hero.max_hp) == case[2], "%s: the second: %d of %d" % [case, hero.hp, hero.max_hp])
	_done(sim)
	t.groups_done += 1


## What a client may say of the moment.
func _wild_clients() -> void:
	var sim: Match = await _duel("fighter")
	var hero: Actor = sim.actors[1]
	sim.tick = 1000
	for case: Array in [[{}, 1000.0], [{"moment": 997.25}, 997.25], [{"moment": 1000.9}, 1000.9], [{"moment": 0.0}, 994.0], [{"moment": 9999.0}, 1001.0], [{"moment": NAN}, 1000.0], [{"moment": INF}, 1000.0], [{"moment": "now"}, 1000.0]]:
		hero.block_ready_at = 0
		t.check(sim.command(1, "block", case[0]) == "" and is_equal_approx(hero.block_at, case[1]), "%s: %s" % [case[0], hero.block_at])
	t.check(Server.SCHEMA["block"] == {"moment": TYPE_FLOAT, "side": TYPE_STRING}, "the server lets nothing else through")
	_done(sim)
	t.groups_done += 1


## A blow that was met leaves nothing behind, and costs nothing but the press.
func _nothing_left() -> void:
	var sim: Match = await _duel("wizard")
	var hero: Actor = sim.actors[1]
	hero.react = "first"
	hero.conc = {"kind": "faith", "targets": [], "until": sim.tick + 99999}
	for pressed: bool in [true, false]:
		var comes := _raised(sim)
		sim.tick = comes - 2
		if pressed:
			sim.command(1, "block", {})
		var before := [hero.slots.duplicate(), hero.reaction_ready_at, hero.attack_ready_at, hero.bonus_ready_at]
		var events := _comes(sim, comes)
		t.check((_of(events, "concentration").is_empty() and _of(events, "reaction").is_empty() and before == [hero.slots, hero.reaction_ready_at, hero.attack_ready_at, hero.bonus_ready_at]) == pressed, "pressed %s: %s" % [pressed, events.map(func(event: Dictionary) -> String: return event["kind"])])
	_done(sim)
	t.groups_done += 1


## The strip shows a blow exactly when it would find this hero, and the tick it comes at.
func _foretold() -> void:
	var sim: Match = await _duel("fighter")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	for away: float in [0.0, 0.2, 0.4, 0.8, 2.0, 6.0]:
		for aside: float in [0.0, 1.5, -3.0]:
			var comes := _raised(sim)
			hero.position += Vector3(-away, 0, aside)
			sim.tick = comes - 5
			var told: Array = Block.foretells(sim, hero)["blows"]
			t.check(told.is_empty() or told[0][1] == comes, "it says when")
			sim.command(1, "block", {})
			var events := _comes(sim, comes)
			t.check(told.is_empty() == _of(events, "blocked").is_empty() and _kept(events) == (not told.is_empty() and told[0][2] == ""), "%.1f away, %.1f aside: %s, then %s" % [away, aside, told, events])
	var comes := _raised(sim)
	Ailments.afflict(sim, guard, "invisible", 0, 9999)
	t.check(Block.foretells(sim, hero)["blows"] == [], "nothing is told of a foe nobody sees")
	guard.ailments.clear()
	t.check(Block.foretells(sim, hero)["blows"] == [[GUARD, comes, ""]] and is_equal_approx(sim.snapshot(false, 1)["block"]["wide"], 0.33), "it is in the hero's snapshot")
	guard.windup_until = 0
	t.check(Block.foretells(sim, hero)["blows"] == [], "an arm that is down")
	_done(sim)
	t.groups_done += 1


## In the old way there is no block and nothing is said of it.
func _without() -> void:
	var sim: Match = await _duel("fighter", Combat.OLD)
	var hero: Actor = sim.actors[1]
	var comes := _raised(sim)
	sim.tick = comes - 3
	t.check(sim.command(1, "block", {}) == "Блок есть только в новом бою" and hero.block_at == 0.0 and not sim.snapshot(false, 1).has("block"), "refused")
	hero.block_at = comes - 3.0 # from a game that was in the new way a moment ago
	_dice(sim, [15, 4])
	sim.tick = comes
	sim.take_events()
	Threats.step(sim, [GUARD])
	var events := sim.take_events()
	t.check(_of(events, "blocked").is_empty() and _of(events, "attack")[0]["data"].has("face"), "the d20 decides: %s" % [events])
	_done(sim)
	t.groups_done += 1
