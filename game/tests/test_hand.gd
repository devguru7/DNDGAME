extends "res://tests/test_heroes.gd"
## The new way of fighting, a blow at arm's length: the player's hand instead of the d20. Every
## number of core/hand.gd, first in the reckoning alone, then in blows on the server.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Server := preload("res://net/server.gd")

const GUARD := 100
const NEAR := 1.6 # the guard shows 14.5 degrees to each side from here


func run(tree: SceneTree) -> void:
	t = tree
	_numbers()
	_angles()
	_sway()
	await _strokes()
	await _swings()
	await _bonuses()
	await _damage()
	await _critical()
	await _by_itself()
	await _everybody()
	await _foretold()
	await _untold()
	await _things()
	await _things_apart()
	await _onward()
	await _old_way()


func _numbers() -> void:
	for case: Array in [[0, 0.0], [5, 10.0], [7, 14.0], [9, 18.0], [1, 2.0], [-2, 0.0]]:
		t.check(is_equal_approx(Hand.grace(case[0], false, false), case[1]), "%+d forgives %.0f degrees" % case)
		t.check(is_equal_approx(Hand.grace(case[0], true, true), case[1]), "%+d: advantage and disadvantage cancel out" % case[0])
		t.check(Hand.grace(case[0], false, true) == 0.0, "%+d: disadvantage forgives nothing" % case[0])
	for case: Array in [[0, 10.0], [2, 10.0], [3, 12.0], [5, 20.0], [7, 28.0], [9, 36.0], [-2, 10.0]]:
		t.check(is_equal_approx(Hand.grace(case[0], true, false), case[1]), "%+d with advantage forgives %.0f degrees" % case)
	for case: Array in [[8, 100], [13, 100], [14, 80], [16, 80], [17, 65], [25, 65]]:
		t.check(Hand.hide(case[0]) == case[1], "AC %d lets %d%% through" % case)
		t.check(Hand.hide_word(case[0]) == {100: "лёгкая", 80: "средняя", 65: "тяжёлая"}[case[1]], "AC %d is called %s" % [case[0], Hand.hide_word(case[0])])
	t.check(Hand.SHARES == {"perfect": 130, "clean": 100, "poor": 70}, "how clean a blow is: %s" % Hand.SHARES)
	for case: Array in [[10, 130, 100, 13], [10, 70, 100, 7], [10, 100, 80, 8], [10, 130, 65, 8], [10, 70, 65, 4], [1, 70, 65, 1], [0, 130, 100, 0], [37, 100, 100, 37]]:
		t.check(Hand.dealt(case[0], case[1], case[2]) == case[3], "%d at %d%% and %d%% is %d" % case)
	t.check(Hand.times(130) == "×1,3" and Hand.times(65) == "×0,65", "on the screen: %s, %s" % [Hand.times(130), Hand.times(65)])
	t.groups_done += 1


func _angles() -> void:
	var here := Vector3(2, 0, 3)
	t.check(is_equal_approx(Hand.half(here, here + Vector3(0, 0.7, -0.8), 0.4), 30.0), "a body half its distance wide shows 30 degrees to each side")
	t.check(is_equal_approx(Hand.half(here, here + Vector3(0.1, 0, 0), 0.4), 90.0) and is_equal_approx(Hand.half(here, here, 0.4), 90.0), "nobody misses whom they stand in")
	# half of the body 20 degrees, 14 are forgiven: the borders of every class of a blow
	for case: Array in [["rogue", 2, 7.0, 20.0, 34.0], ["fighter", 2, 10.0, 20.0, 34.0], ["rogue", 3, 5.25, 15.0, 25.5], ["fighter", 5, 7.5, 15.0, 25.5]]:
		for i in 3:
			var name: String = ["perfect", "clean", "poor"][i]
			var next: String = ["clean", "poor", ""][i]
			var border: float = case[2 + i]
			t.check(Hand.judge(border - 0.01, 20.0, 14.0, case[0], case[1]) == name and Hand.judge(border + 0.01, 20.0, 14.0, case[0], case[1]) == next,
				"%s against Dexterity %+d: %s up to %.2f degrees" % [case[0], case[1], name, border])
	t.check(Hand.judge(20.01, 20.0, 0.0, "rogue", 0) == "", "with nothing forgiven the edge of the body is the end")
	var look := Vector3(0, 0, -1)
	for case: Array in [[0.0, 0.0], [25.0, 25.0], [-39.0, -39.0], [60.0, 40.0], [-170.0, -40.0]]:
		var way := Hand.line(here, look, here + look.rotated(Vector3.UP, deg_to_rad(case[0])) * 3 + Vector3(0, 2, 0))
		t.check(absf(rad_to_deg(look.signed_angle_to(way, Vector3.UP)) - case[1]) < 0.01, "a point %.0f degrees aside from the look turns the blow by %.0f" % case)
	t.check(Hand.line(here, look, here + Vector3(0, 1, 0)) == look and Hand.line(here, look, Vector3(NAN, 0, 0)) == look, "a point that says nothing leaves the look")
	t.groups_done += 1


func _sway() -> void:
	var far := Hand.SWAY_LEAST + 0.1
	for case: Array in [
		[Vector2.ZERO, "thrust"], [Vector2(Hand.SWAY_LEAST - 0.1, 0), "thrust"], [Vector2(0, Hand.SWAY_LEAST - 0.1), "thrust"], [Vector2(-2.0, 2.0), "thrust"],
		[Vector2(far, 0), "left"], [Vector2(-far, 0), "right"], [Vector2(0, far), "over"], [Vector2(0, -far), "thrust"],
		[Vector2(10, 9), "left"], [Vector2(-10, 9), "right"], [Vector2(9, 10), "over"], [Vector2(-9, 10), "over"], [Vector2(10, -9), "left"], [Vector2(9, -10), "thrust"],
		[Vector2(1e9, 5), "left"], [Vector2(NAN, 40), "thrust"], [Vector2(INF, 0), "thrust"]]:
		t.check(Hand.stroke(case[0]) == case[1], "the mouse goes %s: %s, not %s" % (case + [Hand.stroke(case[0])]))
	t.check(Hand.STROKES.keys() == ["left", "right", "over", "thrust"], "there are four strokes")
	t.groups_done += 1


## One press of the left button that says where the blow comes from: [the answer, the events].
func _from(sim: Match, more: Dictionary, faces: Array = [4, 4, 4, 4]) -> Array:
	_face(sim, 0.0)
	_ready_again(sim.actors[1])
	sim.actors[1].combo = 0
	sim.actors[1].vex_until = 0
	_dice(sim, faces)
	sim.take_events()
	var data := {"target": GUARD, "rope": false, "brace": "", "aim": sim.actors[GUARD].position}
	data.merge(more, true)
	return [sim.command(1, "attack", data), sim.take_events()]


## The server takes the four strokes and nothing else; the numbers of the blow stay what they are.
func _strokes() -> void:
	var sim: Match = await _duel("rogue")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.weapon = "sword"
	hero.sneak_ready_at = 9999999
	t.check(hero.stroke == "thrust", "before the first press")
	var first := {}
	for stroke: String in Hand.STROKES:
		var said := _from(sim, {"stroke": stroke})
		var told: Dictionary = _of(said[1], "attack")[0]["data"]
		t.check(said[0] == "" and told["stroke"] == stroke and hero.stroke == stroke, "%s: taken and told: %s" % [stroke, said])
		told.erase("stroke")
		if first.is_empty():
			first = told
		t.check(told == first and 9999 - guard.hp == first["damage"], "%s: changes nothing of the blow: %s" % [stroke, told])
	var silent := _from(sim, {})
	t.check(silent[0] == "" and _of(silent[1], "attack")[0]["data"]["stroke"] == "thrust", "whoever says nothing thrusts")
	_from(sim, {"stroke": "over"})
	for wrong: Variant in ["", "Left", "up", "left ", "слева", 1, Vector2(1, 0), null, ["left"]]:
		var said := _from(sim, {"stroke": wrong})
		t.check(said[0] == "Такого взмаха нет" and said[1].is_empty() and guard.hp == 9999 and hero.attack_ready_at == 0 and hero.stroke == "over" and sim.dice.queued() == 4, "%s is refused and costs nothing: %s" % [wrong, said])
		hero.attack_ready_at = sim.tick + 2
		t.check(sim.command(1, "attack", {"target": GUARD, "stroke": wrong}) == "Такого взмаха нет" and hero.buffered.is_empty(), "%s is not kept for later either" % wrong)
	# A press a moment too early is remembered with its stroke.
	hero.attack_ready_at = sim.tick + 3
	t.check(sim.command(1, "attack", {"target": GUARD, "aim": guard.position, "stroke": "right"}) == "" and hero.stroke == "over", "an early press waits")
	var later := _of(_steps(sim, 5), "attack")
	t.check(later.size() == 1 and later[0]["data"]["stroke"] == "right", "and comes from where it was led: %s" % [later])
	# What a counter block has opened is struck perfectly, once.
	for wants: String in ["clean", "perfect", "clean"]:
		if wants == "perfect":
			hero.riposte = GUARD
			hero.riposte_until = sim.tick + Hand.RIPOSTE
		var said := _from(sim, {"aim": hero.position + (guard.position - hero.position).rotated(Vector3.UP, 0.17)})
		t.check(_of(said[1], "attack")[0]["data"].get("clean") == wants and hero.riposte == 0, "a blow a little aside is %s: %s" % [wants, said])
	# The wire: one word more, and only a word.
	var server: Node = Server.new()
	t.check(server._valid("attack", {"target": GUARD, "rope": false, "brace": "", "aim": Vector3.ZERO, "stroke": "left"}) and server._valid("attack", {"target": GUARD}), "the wire knows the word")
	for wrong: Variant in [1, Vector2(1, 0), null, ["left"], "l".repeat(5000)]:
		t.check(not server._valid("attack", {"target": GUARD, "stroke": wrong}), "and nothing in its place: %s" % str(wrong).left(20))
	server.free()
	_done(sim)
	# The old way neither tells of it nor stumbles over it.
	sim = await _duel("rogue", Combat.OLD)
	sim.actors[1].weapon = "sword"
	for word: String in ["left", "nonsense"]:
		var said := _from(sim, {"stroke": word}, [15, 4, 4, 4, 4])
		t.check(said[0] == "" and not _of(said[1], "attack")[0]["data"].has("stroke") and sim.actors[1].stroke == "thrust", "the old way does not look at '%s': %s" % [word, said])
	sim.actors[GUARD].position += Vector3(3, 0, 0)
	t.rest(sim.actors[1])
	sim.take_events()
	sim.command(1, "attack", {"target": GUARD, "stroke": "left"})
	var air := _of(sim.take_events(), "whiff")
	t.check(air.size() == 1 and not air[0]["data"].has("stroke"), "nor in a blow at the air: %s" % [air])
	_done(sim)
	t.groups_done += 1


## Everything one swing does comes from the same side; what turns to its foe by itself has none.
func _swings() -> void:
	for case: Array in [["barbarian", ""], ["ranger", ""], ["monk", ""], ["warlock", "blade"], ["druid", "bear"]]:
		var sim: Match = await _duel(case[0])
		var hero: Actor = sim.actors[1]
		if case[1] == "bear":
			hero.form = "bear"
			hero.form_until = sim.tick + 9999
		elif case[1] != "":
			hero.weapon = case[1]
		hero.prey = "horde"
		sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
		_put(sim, 110, FREE + Vector3(0.9, 0, 0.9), FREE)
		sim.actors[110].hp = 999
		var told := _of(_from(sim, {"stroke": "right"}, [4, 4, 4, 4, 15, 4, 4, 4])[1], "attack")
		told.append_array(_of(_steps(sim, C.NICK_GAP + 1), "attack"))
		t.check(told.size() == {"barbarian": 2, "ranger": 3}.get(case[0], 1) and told.all(func(event: Dictionary) -> bool: return event["data"].get("stroke", "") == "right"), "%s: every blow of the swing: %s" % [case[0], told])
		sim.actors[110].position += Vector3(9, 0, 0)
		sim.actors[GUARD].position += Vector3(9, 0, 0)
		t.rest(hero)
		hero.combo = 0
		sim.take_events()
		sim.command(1, "attack", {"target": GUARD if case[0] != "ranger" else 0, "stroke": "over"})
		var air := _of(sim.take_events(), "whiff")
		t.check(case[0] == "ranger" and air.is_empty() or air.size() == 1 and air[0]["data"]["stroke"] == "over", "%s: into the air as well: %s" % [case[0], air])
		if case[0] == "monk":
			_face(sim, 0.0)
			hero.poise = 0
			_ready_again(hero)
			_skill(sim, 1, 1, GUARD)
			t.check(not _of(sim.take_events(), "attack")[0]["data"].has("stroke"), "the flurry was not led by the mouse")
			sim.Reactions.strike_leaving(sim, hero, sim.actors[GUARD])
			t.check(not _of(sim.take_events(), "attack")[0]["data"].has("stroke"), "nor the blow at whoever leaves")
		_done(sim)
	t.groups_done += 1


## One hero of this class, the guard before them, the new way of fighting.
func _duel(kind: String, mode := Combat.NEW) -> Match:
	var sim: Match = await _party([kind])
	sim.combat = mode
	sim.actors[1].asks = false # the settings answer, not the player: that has a suite of its own, test_answers
	_face(sim, 0.0)
	return sim


## The guard stands before the hero, who looks and points so many degrees aside.
func _face(sim: Match, aside: float) -> void:
	var hero: Actor = _put(sim, 1, FREE)
	var guard: Actor = _put(sim, GUARD, FREE + Vector3(NEAR, 0, 0), FREE)
	guard.max_hp = 9999
	guard.hp = 9999
	hero.face_towards(guard.position)
	hero.yaw = wrapf(hero.yaw + deg_to_rad(aside), -PI, PI)


## The left button, so many degrees aside: what is told of the blow, and {} for none.
func _hit(sim: Match, aside: float, faces: Array = [4, 4, 4, 4], turn_look := true) -> Dictionary:
	var hero: Actor = sim.actors[1]
	_face(sim, aside if turn_look else 0.0)
	_ready_again(hero)
	hero.combo = 0
	hero.vex_until = 0 # what the last blow has left behind
	_dice(sim, faces)
	sim.take_events()
	var to: Vector3 = (sim.actors[GUARD].position - hero.position).rotated(Vector3.UP, deg_to_rad(aside))
	var why := sim.command(1, "attack", {"target": GUARD, "rope": false, "brace": "", "aim": hero.position + to * 5})
	var told := _of(sim.take_events(), "attack")
	t.check(why == "" and told.size() == 1, "one blow, one line: '%s', %d" % [why, told.size()])
	return told[0]["data"] if told.size() == 1 else {}


## How far aside the blow still lands, to a quarter of a degree, beyond the body itself.
func _spare(sim: Match, set_up := Callable()) -> float:
	var wide := Hand.half(FREE, FREE + Vector3(NEAR, 0, 0), 0.4)
	var low := 0.0
	var high := 74.0
	while high - low > 0.1:
		var middle := (low + high) / 2
		if set_up.is_valid():
			set_up.call()
		if _hit(sim, middle).get("hit", false):
			low = middle
		else:
			high = middle
	return low - wide


func _bonuses() -> void:
	var sim: Match = await _duel("rogue")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.weapon = "sword"
	for case: Array in [[0, 0.0], [5, 10.0], [7, 14.0], [9, 18.0]]:
		hero.stats["attack"] = case[0]
		var spare := _spare(sim)
		t.check(absf(spare - case[1]) < 0.2, "%+d: %.1f degrees beyond the body" % [case[0], spare])
	hero.stats["attack"] = 7
	var up := func() -> void: guard.shaken_until = sim.tick + 99
	var down := func() -> void: hero.sapped_until = sim.tick + 99
	var both := func() -> void:
		up.call()
		down.call()
	for case: Array in [["advantage", up, 28.0], ["disadvantage", down, 0.0], ["both", both, 14.0]]:
		var spare := _spare(sim, case[1])
		t.check(absf(spare - case[2]) < 0.2, "%s: %.1f degrees" % [case[0], spare])
	hero.stats["attack"] = 2
	t.check(absf(_spare(sim, up) - 10.0) < 0.2, "a poor hand with advantage has the grace of +5")
	hero.stats["attack"] = 7
	hero.exhaustion = 2
	t.check(absf(_spare(sim) - 6.0) < 0.2, "exhaustion takes its -4 here too")
	hero.exhaustion = 0
	var wide := Hand.half(FREE, FREE + Vector3(NEAR, 0, 0), 0.4)
	guard.stats = guard.stats.duplicate()
	guard.stats["dex_save"] = 3
	t.check(absf(_spare(sim) + wide - (wide + 14.0) * 0.75) < 0.2, "the whole mark of a quick foe is a quarter narrower")
	# Where the hero looks and where the crosshair points are not the same, over the shoulder.
	guard.stats["dex_save"] = 2
	t.check(_hit(sim, 10.0, [4, 4], false)["clean"] == "clean" and _hit(sim, 39.0, [4, 4], false)["off"] == 39, "the point decides, not the look")
	t.check(_hit(sim, 74.0, [4, 4], false)["off"] == 40, "but no further than %d degrees from the look" % Hand.TURN)
	_done(sim)
	t.groups_done += 1


func _damage() -> void:
	var sim: Match = await _duel("rogue")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.weapon = "sword"
	hero.sneak_ready_at = 9999999
	guard.stats = guard.stats.duplicate()
	# 1d6 shows 6, +4: ten. The body is 14.5 degrees wide to each side, its middle 5.
	for case: Array in [
		# AC, degrees aside, how clean, damage
		[13, 0.0, "perfect", 13], [13, 5.0, "perfect", 13], [13, 5.3, "clean", 10], [13, 14.3, "clean", 10], [13, 14.7, "poor", 7], [13, 28.3, "poor", 7],
		[14, 0.0, "perfect", 10], [14, -10.0, "clean", 8], [16, -20.0, "poor", 5],
		[17, 0.0, "perfect", 8], [17, 10.0, "clean", 6], [17, 20.0, "poor", 4]]:
		guard.stats["ac"] = case[0]
		var told := _hit(sim, case[1], [6, 1, 1, 1])
		t.check(told["clean"] == case[2] and told["hit"] and not told["crit"] and told["damage"] == case[3] and 9999 - guard.hp == case[3], "AC %d, %.1f degrees: %s for %d (%s, %s)" % (case + [told["clean"], told.get("damage")]))
		t.check(sim.dice.queued() == 3 and not told.has("face") and told["ac"] == case[0], "only the die of the weapon is thrown: %s" % told)
	var air := _hit(sim, 29.5, [20, 20, 20, 20])
	t.check(not air["hit"] and air["clean"] == "" and air["off"] == 30 and guard.hp == 9999 and sim.dice.queued() == 4, "past everything: %s" % air)
	hero.sneak_ready_at = 0
	guard.shaken_until = sim.tick + 99
	guard.stats["ac"] = 13
	var sneak := _hit(sim, 0.0, [6, 5, 5, 5])
	t.check(sneak["sneak"].size() == 3 and sneak["damage"] == 32, "the sneak attack is a part of the blow: 25 x 1.3, %s" % sneak["damage"])
	# A low wall between the two: whoever is seen over it is struck as in the open.
	guard.stats["ac"] = 16
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(0.1, 2.6, 3)
	wall.add_child(box)
	wall.collision_layer = C.SOLID
	sim.add_child(wall)
	wall.global_position = FREE + Vector3(0.7, 0, 0)
	await t.physics_frame
	await t.physics_frame
	var behind := _hit(sim, 0.0, [6, 1, 1])
	t.check(sim.Blows.cover_of(sim, hero, guard, false) > 0 and behind["cover"] == 0 and behind["ac"] == 16 and behind["damage"] == 10, "no cover from a blade: %s" % behind)
	_done(sim)
	# A smite is kept when the blow kills by itself: by what is left of it, not by the bare dice.
	sim = await _duel("paladin")
	hero = sim.actors[1]
	guard = sim.actors[GUARD]
	hero.smiting = true
	_ready_again(hero)
	guard.hp = 8
	_dice(sim, [8, 8, 8, 8])
	hero.yaw = wrapf(hero.yaw + deg_to_rad(20), -PI, PI)
	sim.take_events()
	sim.command(1, "attack", {"target": GUARD, "rope": false, "brace": "", "aim": Vector3.INF})
	var struck: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(struck["clean"] == "poor" and struck.has("smite"), "twelve on the dice are six in the wound, and the smite is spent: %s" % struck)
	_done(sim)
	t.groups_done += 1


func _critical() -> void:
	var sim: Match = await _duel("rogue")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.weapon = "sword"
	guard.stats = guard.stats.duplicate()
	guard.stats["ac"] = 13
	for case: Array in [[0.0, true, 18], [10.0, false, 7], [20.0, false, 4]]: # (5 + 5 + 4) x 1.3; 3 + 4; (3 + 4) x 0.7
		hero.sneak_ready_at = 9999999
		guard.open_until = sim.tick + 1
		var told := _hit(sim, case[0], [5, 5] if case[1] else [3, 3])
		t.check(told["crit"] == case[1] and told["damage"] == case[2], "an open foe, %.0f degrees aside: critical %s, %d (%s)" % (case + [told["damage"]]))
	guard.open_until = sim.tick
	t.check(not _hit(sim, 0.0)["crit"], "closed again, a perfect blow is only perfect")
	for aside: float in [0.0, 10.0, 20.0]:
		Powers.Ailments.afflict(sim, guard, "unconscious", 1, 300)
		t.check(_hit(sim, aside)["crit"], "from beside on the helpless any blow is critical, %.0f degrees" % aside)
	_done(sim)
	# The champion's middle is wider; the guard opens by its own blow, on whomever.
	sim = await _duel("fighter")
	guard = sim.actors[GUARD]
	t.check(_hit(sim, 7.0)["clean"] == "perfect" and _hit(sim, 7.5)["clean"] == "clean", "the middle of a champion is half of the body")
	guard.open_until = 0
	sim.Threats.come_true(sim, guard, {"kind": "swing"})
	t.check(guard.open_until == sim.tick + 24 and guard.state()["open"] == guard.open_until, "a blow leaves whoever dealt it open for 24 ticks")
	sim.combat = Combat.OLD
	guard.open_until = 0
	sim.Threats.come_true(sim, guard, {"kind": "swing"})
	t.check(guard.open_until == 0 and not guard.state().has("open"), "nobody is open in the old way")
	_done(sim)
	t.groups_done += 1


## Bless and Bane without their dice, and the hero's blows no hand has pointed: they keep the d20.
func _by_itself() -> void:
	var sim: Match = await _duel("monk")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	guard.stats = guard.stats.duplicate()
	guard.stats["ac"] = 13
	sim.add_hero(2, "priest")
	_put(sim, 2, FREE + Vector3(-5, 0, 0))
	sim.actors[2].conc = {"kind": "bless", "targets": [1], "until": sim.tick + 99999}
	t.check(absf(_spare(sim) - 19.0) < 0.2, "a blessing is worth five degrees")
	sim.actors[2].conc = {}
	t.check(not _hit(sim, 0.0).has("face"), "the fist is the hand's")
	_dice(sim, [15, 4, 15, 4])
	hero.poise = 0
	sim.take_events()
	t.check(_skill(sim, 1, 1, GUARD) == "", "the flurry")
	var told := _of(sim.take_events(), "attack")
	t.check(told.size() == 1 and told[0]["data"].get("face", 0) == 15 and not told[0]["data"].has("clean"), "turns to the foe by itself and throws the d20: %s" % [told])
	_dice(sim, [15, 4])
	sim.Reactions.strike_leaving(sim, hero, guard)
	told = _of(sim.take_events(), "attack")
	t.check(told.size() == 1 and not told[0]["data"].has("face") and told[0]["data"].has("chance"), "the blow at whoever leaves does not, when a setting deals it: see test_chase")
	_dice(sim, [4])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	told = _of(sim.take_events(), "attack")
	t.check(told[0]["data"]["hit"] and not told[0]["data"].has("face") and not told[0]["data"].has("clean"), "but not the guard, see test_unaimed")
	_done(sim)
	# The Horde Breaker goes on into a second foe the player has not pointed at.
	sim = await _duel("ranger")
	hero = sim.actors[1]
	hero.prey = "horde"
	hero.nick_at = sim.tick + 999
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	var other: Actor = sim.actors[110]
	_face(sim, 0.0)
	_ready_again(hero)
	_put(sim, 110, FREE + Vector3(0.8, 0, 1.1), FREE)
	_dice(sim, [4, 15, 4])
	sim.take_events()
	sim.command(1, "attack", {"target": GUARD, "rope": false, "brace": "", "aim": sim.actors[GUARD].position})
	told = _of(sim.take_events(), "attack")
	t.check(told.size() == 2 and told[0]["data"].get("clean", "") == "perfect" and told[1]["data"]["target"] == other.id and told[1]["data"].get("clean", "") == "perfect" and not told[1]["data"].has("face"), "but strikes them with the same swing, without a throw: %s" % [told])
	_done(sim)
	t.groups_done += 1


## Whoever strikes at arm's length with the left button strikes by hand, and says so once.
func _everybody() -> void:
	for case: Array in [["fighter", ""], ["barbarian", ""], ["paladin", ""], ["rogue", "sword"], ["monk", ""], ["ranger", ""], ["warlock", "blade"], ["druid", "wolf"], ["druid", "staff"]]:
		var sim: Match = await _duel(case[0])
		var hero: Actor = sim.actors[1]
		match case[1]:
			"wolf":
				hero.form = "wolf"
			"staff":
				sim.charms.append({"id": "shillelagh", "by": 1, "n": 1, "until": sim.tick + 9999, "targets": [1], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0})
			"":
				pass
			_:
				hero.weapon = case[1]
		var struck := _hit(sim, 0.0)
		t.check(struck.get("clean", "") == "perfect" and not struck.has("face"), "%s %s: by hand: %s" % (case + [struck]))
		t.check(_hit(sim, 60.0).get("hit", true) == false, "%s %s: and may miss" % case)
		if case[0] == "ranger": # the second blade goes to the same point
			_hit(sim, 0.0)
			hero.nick_at = 0
			_hit(sim, 0.0)
			var second := _of(_steps(sim, C.NICK_GAP + 1), "attack")
			t.check(second.size() == 1 and second[0]["data"]["clean"] == "perfect", "the second blade too: %s" % [second])
		_done(sim)
	t.groups_done += 1


## What the player is shown before the blow is what the blow then does: every hand, on both sides of
## every border of the zone, whatever speaks for the blow and against it. Asking spends nothing.
func _foretold() -> void:
	for case: Array in [["fighter", ""], ["barbarian", ""], ["paladin", ""], ["rogue", "sword"], ["monk", ""], ["ranger", ""], ["warlock", "blade"], ["druid", "wolf"], ["druid", "staff"]]:
		var sim: Match = await _duel(case[0])
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		if case[1] == "wolf":
			hero.form = "wolf"
		elif case[1] == "staff":
			_charm(sim, "shillelagh", 0)
		elif case[1] != "":
			hero.weapon = case[1]
		var better := func() -> void: guard.shaken_until = sim.tick + 99
		var worse := func() -> void: hero.sapped_until = sim.tick + 99
		for state: Array in [["as it is", [], 0], ["advantage", [better], 1], ["disadvantage", [worse], -1], ["both", [better, worse], 0], ["tired, in both hands of magic", [], 0]]:
			var name := "%s %s, %s" % (case + [state[0]])
			if state[0].begins_with("tired"):
				hero.exhaustion = 1
				hero.blade_until = sim.tick + 9999 if case[0] == "paladin" else 0
				_charm(sim, "magic_weapon", 2)
			var ready := func() -> void:
				guard.prone = false # a wolf trips
				hero.shaken_until = 0
				for set_up: Callable in state[1]:
					set_up.call()
			_face(sim, 0.0)
			hero.vex_until = 0
			hero.combo = 0
			ready.call()
			sim.take_events()
			var before := [hero.state(), guard.state(), sim.dice.queued()]
			var told: Array = sim.snapshot(false, 1)["hand"].get(GUARD, [])
			t.check([hero.state(), guard.state(), sim.dice.queued()] == before and sim.take_events().is_empty(), "%s: to look costs nothing" % name)
			t.check(told.size() == 2 and told[1] == state[2], "%s: %s is told" % [name, told])
			if told.size() != 2:
				continue
			var wide := Hand.half(FREE, FREE + Vector3(NEAR, 0, 0), guard.radius)
			for border: float in Hand.zone(wide, told[0], hero.kind, int(guard.stats["dex_save"])):
				for beside: float in [-0.1, 0.1]:
					ready.call()
					var struck := _hit(sim, border + beside)
					t.check(struck.get("clean", "?") == Hand.judge(border + beside, wide, told[0], hero.kind, int(guard.stats["dex_save"])) \
						and int(struck["adv"]) - int(struck["dis"]) == state[2], "%s: %.1f degrees aside: %s" % [name, border + beside, struck])
		_done(sim)
	# The blade whose turn it is, and the blow without care before it is dealt.
	var sim: Match = await _duel("ranger")
	var hero: Actor = sim.actors[1]
	hero.stats = hero.stats.duplicate(true)
	hero.stats["bare"] = hero.stats.duplicate(true)
	hero.stats["gear"] = {"edges": {"scimitar": 2}, "worn": [], "aim": 0, "shots": 0}
	for turn: Array in [[0, 14.0], [1, 18.0]]:
		hero.combo = turn[0]
		_face(sim, 0.0)
		t.check(is_equal_approx(sim.snapshot(false, 1)["hand"][GUARD][0], turn[1]), "the magic of the curved blade is only in its own turn: %s" % sim.snapshot(false, 1)["hand"])
		for what: String in SPOTS: # the rope is always for the curved one
			_before(sim, what, 0.0)
			t.check(is_equal_approx(sim.snapshot(false, 1)["hand"][what][0], 18.0 if what == "rope" else turn[1]), "%s, blade %d: %s" % [what, turn[0], sim.snapshot(false, 1)["hand"]])
	_done(sim)
	sim = await _duel("barbarian")
	sim.actors[1].reckless = true
	t.check(sim.snapshot(false, 1)["hand"][GUARD][1] == 1 and sim.actors[1].reckless_until == 0 and _hit(sim, 0.0)["adv"], "without care: told before the first blow")
	_done(sim)
	t.groups_done += 1


func _charm(sim: Match, id: String, left: int) -> void:
	sim.charms.append({"id": id, "by": 1, "n": sim.charms.size() + 1, "until": sim.tick + 99999, "targets": [1], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": left})


## Whom the server says nothing of: the unseen, the far, the fallen; and to whom it says nothing.
func _untold() -> void:
	var sim: Match = await _duel("fighter")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	var told := func() -> bool: return sim.snapshot(false, 1)["hand"].has(GUARD)
	t.check(told.call(), "the one before the hero")
	guard.hidden = 5
	t.check(not told.call(), "not who hides")
	guard.hidden = 0
	for case: Array in [[guard, "invisible"], [hero, "blinded"], [hero, "stunned"]]:
		Powers.Ailments.afflict(sim, case[0], case[1], 0, 0)
		t.check(not told.call(), "nothing while somebody is %s" % case[1])
		Powers.Ailments.cure(sim, case[0], case[1])
	sim.glooms.append([guard.eye(), 0.5])
	t.check(not told.call(), "nor who stands in magical darkness")
	sim.glooms.clear()
	for case: Array in [[Vector3(C.REACH + 0.4 + 2.9, 0, 0), true], [Vector3(C.REACH + 0.4 + 3.1, 0, 0), false], [Vector3(NEAR, 3.5, 0), false]]:
		guard.position = FREE + case[0]
		t.check(told.call() == case[1], "%s away: %s" % case)
	guard.position = FREE + Vector3(C.REACH + 2.0, 0, 0)
	guard.prone = true
	t.check(sim.snapshot(false, 1)["hand"][GUARD][1] == 1, "who lies a step away is told as they will be struck: from beside")
	guard.prone = false
	guard.position = FREE + Vector3(NEAR, 0, 0)
	t.check(told.call(), "and again")
	t.check(not sim.snapshot(true).has("hand"), "the master aims at nobody")
	sim.combat = Combat.OLD
	t.check(not sim.snapshot(false, 1).has("hand"), "nor does the old way know of it")
	sim.combat = Combat.NEW
	guard.hp = 0
	t.check(not told.call(), "nothing of the fallen")
	_done(sim)
	for kind: String in ["wizard", "priest", "bard", "druid", "sorcerer", "rogue", "warlock"]:
		sim = await _duel(kind)
		t.check(sim.snapshot(false, 1)["hand"].is_empty(), "%s: nothing to strike with at arm's length" % kind)
		_done(sim)
	t.groups_done += 1


const SPOTS := {"rope": C.ROPE_POINT, "wicket": Map.BRACES["wicket"]["point"]} # both are struck from the south


## The hero before the rope or the lock of the wicket, looking and pointing so many degrees aside.
func _before(sim: Match, what: String, aside: float, far := 1.2) -> void:
	var spot: Vector3 = SPOTS[what] * Vector3(1, 0, 1)
	var hero: Actor = _put(sim, 1, spot + Vector3(0, 0, far), spot)
	hero.yaw = wrapf(hero.yaw + deg_to_rad(aside), -PI, PI)
	sim.rope_hp = 99
	sim.mission.braces["wicket"] = 99


## The left button at the rope or the lock: what is told, the kind of the event with it.
func _at(sim: Match, what: String, aside: float, faces: Array = [4, 4, 4, 4], far := 1.2) -> Dictionary:
	var hero: Actor = sim.actors[1]
	_before(sim, what, aside, far)
	_ready_again(hero)
	hero.combo = 0
	_dice(sim, faces)
	sim.take_events()
	var why := sim.command(1, "attack", {"target": 0, "rope": what == "rope", "brace": "" if what == "rope" else what, "aim": hero.eye() + hero.forward() * 5, "stroke": "right"})
	var told := sim.take_events().filter(func(event: Dictionary) -> bool: return event["kind"] in ["attack", "whiff"])
	t.check(why == "" and told.size() == 1, "%s: one blow, one line: '%s', %s" % [what, why, told])
	return told[0]["data"].merged({"event": told[0]["kind"]}) if told.size() == 1 else {}


## A rope and a lock are struck where the player points, by everybody who can, exactly as foretold.
func _things() -> void:
	for case: Array in [["fighter", "", true], ["barbarian", "", true], ["paladin", "", true], ["rogue", "sword", false], ["monk", "", false], ["ranger", "", true], ["ranger", "bow", true], ["warlock", "blade", true],
			["bard", "", false], ["druid", "wolf", false], ["druid", "bear", true]]:
		var sim: Match = await _duel(case[0])
		var hero: Actor = sim.actors[1]
		_put(sim, GUARD, FREE)
		if case[0] == "druid":
			hero.form = case[1]
		elif case[1] != "":
			hero.weapon = case[1]
		for what: String in SPOTS:
			var name := "%s %s, %s" % [case[0], case[1], what]
			_before(sim, what, 0.0)
			var told: Array = sim.snapshot(false, 1)["hand"].get(what, [])
			if what == "rope" and not case[2]:
				t.check(told.is_empty(), "%s: not with that: %s" % [name, told])
				if case[0] != "bard": # who says something rude instead
					t.check(_at(sim, what, 0.0)["event"] == "whiff" and sim.rope_hp == 99, "%s: nor is it hurt" % name)
				continue
			t.check(told.size() == 2 and told[1] == 0 and told[0] >= 10.0, "%s: %s is told" % [name, told])
			var wide := Hand.half(hero.position, SPOTS[what], Hand.THING)
			for border: float in Hand.zone(wide, told[0], hero.kind, 0):
				for beside: float in [-0.1, 0.1]:
					var struck := _at(sim, what, border + beside)
					var clean := Hand.judge(border + beside, wide, told[0], hero.kind, 0)
					t.check(struck["event"] == "attack" and struck.get("clean", "?") == clean and struck["hit"] == (clean != "") and not struck["crit"] and not struck.has("face") and struck["stroke"] == "right",
						"%s: %.1f degrees aside: %s" % [name, border + beside, struck])
					t.check(98 - sim.rope_hp - sim.mission.braces["wicket"] + 100 == struck.get("damage", 0) and struck.has("damage") == struck["hit"] and struck["target"] == ("rope" if what == "rope" else "brace"), "%s: and is hurt by as much" % name)
		_done(sim)
	t.groups_done += 1


## What a blow at a thing is worth, what speaks for it and against it, and what is not by hand.
func _things_apart() -> void:
	t.check(Hand.THING == 0.2, "half the width of a thing")
	var sim: Match = await _duel("fighter")
	var hero: Actor = sim.actors[1]
	_put(sim, GUARD, FREE)
	# A sword, 1d8 shows 6, +4. The thing is 9.6 degrees wide to each side, the middle of a champion half of it.
	for case: Array in [["rope", 0.0, "perfect", 13], ["rope", 7.0, "clean", 10], ["rope", -15.0, "poor", 7], ["wicket", 0.0, "perfect", 8], ["wicket", -7.0, "clean", 6], ["wicket", 15.0, "poor", 4]]:
		var told := _at(sim, case[0], case[1], [6, 6, 6])
		t.check(told["clean"] == case[2] and told["damage"] == case[3] and sim.dice.queued() == 2 and told["ac"] == (C.ROPE_AC if case[0] == "rope" else C.BRACE_AC), "%s, %.0f degrees: %s for %d: %s" % (case + [told]))
	var spare := func() -> Array: return sim.snapshot(false, 1)["hand"]["rope"]
	_before(sim, "rope", 0.0)
	t.check(spare.call() == [14.0, 0], "as it is: %s" % [spare.call()])
	# Magic on the blade is for iron and hemp too, but in the old way it stays forgotten.
	_charm(sim, "magic_weapon", 2)
	t.check(spare.call() == [18.0, 0] and _at(sim, "rope", 0.0, [4])["damage"] == 13 and _at(sim, "wicket", 27.0, [4])["damage"] == 4, "the enchanted sword")
	sim.combat = Combat.OLD
	var old := _at(sim, "rope", 0.0, [10, 4])
	t.check([old["face"], old["bonus"], old["damage"]] == [10, 7, 8] and not old.has("clean") and not old.has("stroke") and not old.has("share"), "and the old way is as it was: %s" % old)
	t.check(_at(sim, "rope", 60.0, [10, 4])["hit"] and _at(sim, "rope", 0.0, [20, 4, 4])["crit"], "wherever the player looks, and critical on a twenty")
	sim.combat = Combat.NEW
	sim.charms.clear()
	Powers.Ailments.afflict(sim, hero, "poisoned", 0, 0)
	_before(sim, "rope", 0.0)
	t.check(spare.call() == [0.0, -1] and _at(sim, "rope", 9.0)["clean"] == "clean" and _at(sim, "rope", 10.0)["clean"] == "", "the poisoned are forgiven nothing")
	Powers.Ailments.afflict(sim, hero, "invisible", 0, 0)
	_before(sim, "rope", 0.0)
	t.check(spare.call() == [14.0, 0], "unseen as well: both cancel out")
	Powers.Ailments.cure(sim, hero, "poisoned")
	Powers.Ailments.cure(sim, hero, "invisible")
	# Out of reach it is the air; who is far away or behind the wall is told nothing sure.
	t.check(_at(sim, "rope", 0.0, [4], 1.75)["event"] == "whiff" and _at(sim, "rope", 0.0, [4], 1.65)["event"] == "attack", "an arm's length and no more")
	_before(sim, "rope", 0.0, 4.4)
	var near: bool = sim.snapshot(false, 1)["hand"].has("rope")
	_before(sim, "rope", 0.0, 4.6)
	t.check(near and not sim.snapshot(false, 1)["hand"].has("rope"), "told from three metres beyond the arm")
	_before(sim, "wicket", 0.0, 4.4)
	near = sim.snapshot(false, 1)["hand"].has("wicket")
	_before(sim, "wicket", 0.0, 4.6)
	t.check(near and not sim.snapshot(false, 1)["hand"].has("wicket"), "so is the lock")
	# A command for a rope far away and a foe at hand is a blow at the foe, a cut rope is no rope.
	_face(sim, 0.0)
	_ready_again(hero)
	sim.take_events()
	sim.command(1, "attack", {"target": GUARD, "rope": true, "brace": "wicket", "aim": sim.actors[GUARD].position})
	var told := _of(sim.take_events(), "attack")
	t.check(told.size() == 1 and told[0]["data"]["target"] is int and told[0]["data"]["target"] == GUARD, "the one at hand: %s" % [told])
	_put(sim, GUARD, FREE)
	_before(sim, "rope", 0.0)
	sim.rope_hp = C.ROPE_HP
	_ready_again(hero)
	sim.command(1, "attack", {"target": 0, "rope": true, "aim": C.ROPE_POINT})
	t.check(sim.cargo == "released" and not sim.snapshot(false, 1)["hand"].has("rope"), "the rope is cut: %s" % sim.cargo)
	_before(sim, "wicket", 0.0)
	sim.mission.braces["wicket"] = 0
	t.check(not sim.snapshot(false, 1)["hand"].has("wicket"), "nor is a broken lock told of")
	_done(sim)
	# In a rage, without care: both count before the first blow and in it.
	sim = await _duel("barbarian")
	hero = sim.actors[1]
	_put(sim, GUARD, FREE)
	hero.reckless = true
	hero.rage_until = sim.tick + 9999
	_before(sim, "wicket", 0.0)
	t.check(sim.snapshot(false, 1)["hand"]["wicket"] == [28.0, 1] and hero.reckless_until == 0, "without care: %s" % sim.snapshot(false, 1)["hand"])
	var axe := _at(sim, "wicket", 30.0, [6])
	t.check(axe["clean"] == "poor" and axe["damage"] == 5 and hero.reckless_until > sim.tick, "(6 + 4 + 2) x 0.7 x 0.65: %s" % axe)
	_done(sim)
	# What flies there still throws the d20.
	sim = await _duel("wizard")
	_put(sim, GUARD, FREE)
	_before(sim, "wicket", 0.0)
	t.check(sim.snapshot(false, 1)["hand"].is_empty(), "nothing is told to who does not strike")
	_ready_again(sim.actors[1])
	_dice(sim, [15, 4, 4])
	sim.take_events()
	sim.command(1, "attack", {"target": 0, "rope": false, "brace": "wicket", "aim": SPOTS["wicket"]})
	told = _of(sim.take_events(), "attack")
	t.check(told.size() == 1 and told[0]["data"].get("clean", "") == "perfect" and told[0]["data"].has("gap") and not told[0]["data"].has("face") and not told[0]["data"].has("stroke"), "a bolt at the lock is no blow, see test_flight: %s" % [told])
	_done(sim)
	t.groups_done += 1


## The second foe under one swing, the great axe's and the hunter's: as cleanly as the first, by its own armor.
func _onward() -> void:
	for kind: String in ["barbarian", "ranger"]:
		var sim: Match = await _duel(kind)
		var hero: Actor = sim.actors[1]
		hero.prey = "horde"
		sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
		var other: Actor = sim.actors[110]
		other.max_hp = 999
		var swing := func(aside: float, second: Vector3, face := 6) -> Array:
			hero.cleave_at = 0
			hero.prey_at = 0
			hero.combo = 0
			hero.vex_until = 0
			hero.nick_at = sim.tick + 9999
			other.hp = 999
			_face(sim, aside)
			_put(sim, 110, FREE + second, FREE)
			_ready_again(hero)
			_dice(sim, [face, 6, 6, 6])
			sim.take_events()
			sim.command(1, "attack", {"target": GUARD, "aim": hero.position + hero.forward() * 5})
			return _of(sim.take_events(), "attack").map(func(event: Dictionary) -> Dictionary: return event["data"])
		var beside := Vector3(0.9, 0, 0.9)
		var bare := 6 if kind == "barbarian" else 10 # only the hunter keeps the arm's strength in it
		for case: Array in [[0.0, "perfect"], [10.0, "clean"], [-20.0, "poor"]]:
			for armor: Array in [[13, 100], [15, 80], [18, 65]]:
				other.stats = other.stats.duplicate()
				other.stats["ac"] = armor[0]
				var told: Array = swing.call(case[0], beside)
				t.check(told.size() == 2 and told[0]["clean"] == case[1] and told[1]["target"] == 110 and told[1]["clean"] == case[1] and told[1]["hit"] and not told[1]["crit"] and not told[1].has("face") and told[1]["ac"] == armor[0], "%s, %s: the second as the first: %s" % [kind, case[1], told])
				t.check(told[1]["damage"] == Hand.dealt(bare, Hand.SHARES[case[1]], armor[1]) and 999 - other.hp == told[1]["damage"] and sim.dice.queued() == 2, "%s, %s, AC %d: its own armor: %s" % [kind, case[1], armor[0], told[1]])
		other.open_until = sim.tick + 9999
		t.check(swing.call(0.0, beside)[1]["crit"] and not swing.call(10.0, beside)[1]["crit"], "%s: an open second is struck critically by a perfect swing" % kind)
		other.open_until = 0
		for aside: float in [50.0, -50.0]:
			var air: Array = swing.call(aside, beside)
			t.check(air.size() == 1 and not air[0]["hit"] and other.hp == 999 and hero.cleave_at == 0 and hero.prey_at == 0, "%s: past the first is past both, and the second blow is not spent: %s" % [kind, air])
		# Beside the first, but behind the back of whoever swings.
		hero.reckless = false
		t.check(swing.call(0.0, Vector3(-0.3, 0, 0.6)).size() == 1 and hero.cleave_at == 0 and hero.prey_at == 0, "%s: a swing does not reach behind the back" % kind)
		sim.combat = Combat.OLD
		var olden: Array = swing.call(0.0, Vector3(-0.3, 0, 0.6), 15)
		t.check(olden.size() == (2 if kind == "barbarian" else 1) and olden.all(func(blow: Dictionary) -> bool: return blow.has("face") and not blow.has("clean")), "%s: in the old way as before: %s" % [kind, olden])
		if kind == "ranger": # there the second throws for itself, whatever the first has done
			hero.prey_at = 0
			hero.vex_until = 0
			_put(sim, 110, FREE + beside, FREE)
			_ready_again(hero)
			_dice(sim, [2, 15, 4])
			sim.command(1, "attack", {"target": GUARD, "aim": sim.actors[GUARD].position})
			olden = _of(sim.take_events(), "attack").map(func(event: Dictionary) -> Array: return [event["data"]["face"], event["data"]["hit"]])
			t.check(olden == [[2, false], [15, true]], "the hunter of the old way: %s" % [olden])
		_done(sim)
	t.groups_done += 1


## The same press in the old way: the d20, the armor, the whole damage, wherever the crosshair is.
func _old_way() -> void:
	var sim: Match = await _duel("rogue", Combat.OLD)
	sim.actors[1].weapon = "sword"
	sim.actors[1].sneak_ready_at = 9999999
	for aside: float in [0.0, 60.0]:
		var told := _hit(sim, aside, [8, 6, 1])
		t.check(told["face"] == 8 and told["hit"] and told["damage"] == 10 and not told.has("clean") and not told.has("share"), "%.0f degrees aside: %s" % [aside, told])
		t.check(not _hit(sim, aside, [7, 6, 1])["hit"], "one short of the armor")
	_done(sim)
	t.groups_done += 1
