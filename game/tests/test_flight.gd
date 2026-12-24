extends "res://tests/test_hand.gd"
## The new way of fighting from afar: an arrow, a bolt or a ray of the left button goes where the player
## looks. Every number of core/hand.gd for it, the path of core/flight.gd, and shots on the server
## against what it has told the screen beforehand.

const Flight := preload("res://core/flight.gd")
const Warlock := preload("res://sim/warlock.gd")

const SKY := Vector3(0, 50, 0) # nothing there to stop a shot; nobody falls while no tick passes
const SHOOTERS := {"wizard": "bolt", "druid": "wisp", "rogue": "shot", "ranger": "shot", "sorcerer": "burst", "warlock": "ray"}


func run(tree: SceneTree) -> void:
	t = tree
	_figures()
	_ways()
	await _paths()
	await _all_who_shoot()
	await _afar()
	await _shaking()
	await _at_things()
	await _worth()
	await _beams()
	await _second_arrow()
	await _seeking()
	await _refused()
	await _not_told()
	await _as_before()


func _figures() -> void:
	for case: Array in [[0, 0.0], [5, 0.15], [7, 0.21], [9, 0.27], [1, 0.03], [-2, 0.0]]:
		t.check(is_equal_approx(Hand.drift(case[0], false, false), case[1]) and is_equal_approx(Hand.drift(case[0], true, true), case[1]), "%+d forgives %.2f m, also when both cancel out" % case)
		t.check(Hand.drift(case[0], false, true) == 0.0, "%+d: disadvantage forgives nothing" % case[0])
	for case: Array in [[0, 0.15], [2, 0.15], [5, 0.3], [7, 0.42]]:
		t.check(is_equal_approx(Hand.drift(case[0], true, false), case[1]), "%+d with advantage forgives %.2f m" % case)
	for case: Array in [[6.0, 6.0, 0.0], [9.0, 6.0, 0.125], [12.0, 6.0, 0.5], [18.0, 6.0, 2.0], [24.0, 24.0, 0.0], [48.0, 24.0, 0.5], [96.0, 24.0, 4.5], [90.0, 45.0, 0.5], [180.0, 45.0, 4.5], [36.0, INF, 0.0]]:
		t.check(is_equal_approx(Flight.drop(case[0], case[1]), case[2]), "%.0f m, near range %.0f: falls by %.3f, not %.3f" % (case + [Flight.drop(case[0], case[1])]))
	t.check(Hand.LATE == 30, "a second at most between the press and the server's own time")
	var far := Vector2.ZERO
	var least := INF
	for tick in 660:
		var off := Flight.tremble(tick)
		far = far.max(off.abs())
		least = minf(least, off.length())
		if off.distance_to(Flight.tremble(tick + 1)) > 0.8 or off.distance_to(Flight.tremble(tick + 660)) > 0.001:
			t.check(false, "the hand jumps at tick %d" % tick)
	t.check(absf(far.x - 4.0) < 0.1 and absf(far.y - 2.5) < 0.1 and least < 0.1, "the hand trembles by %s degrees and comes through the middle: %.2f" % [far, least])
	t.groups_done += 1


func _ways() -> void:
	var eye := Vector3(2, 1.5, 3)
	var look := Vector3(0, 0, -1)
	for point: Vector3 in [Vector3(2, 1.5, -9), Vector3(3, 5, -4), Vector3(0, 0, 0), Vector3(2.5, 0, 2)]:
		t.check(Flight.way(eye, look, point).is_equal_approx((point - eye).normalized()), "straight at %s" % point)
	for case: Array in [[90.0, 40.0], [-170.0, -40.0], [39.0, 39.0]]:
		var out := Flight.way(eye, look, eye + look.rotated(Vector3.UP, deg_to_rad(case[0])) * 4)
		t.check(absf(rad_to_deg(look.signed_angle_to(out, Vector3.UP)) - case[1]) < 0.01, "%.0f degrees aside from the look: only by %.0f" % case)
	t.check(Flight.way(eye, look, Vector3(NAN, 0, 0)).is_equal_approx(look) and Flight.way(eye, look, eye + Vector3(0, 9, 0)).y > 0.99 and Flight.way(eye, look, eye).is_equal_approx(look), "a point that says nothing leaves the look, and straight up is up")
	for tick: int in [0, 11, 33, 8, 1000003]:
		var off := Flight.tremble(tick)
		var out := Flight.way(eye, look, eye + look * 7, tick)
		t.check(out.is_normalized() and absf(rad_to_deg(atan2(out.x, -out.z)) - off.x) < 0.01 and absf(rad_to_deg(asin(out.y)) - off.y) < 0.01, "tick %d: by %s to the right and up" % [tick, off])
	t.groups_done += 1


func _mark(id: Variant, foot: Vector3, odds: Array = [0, false, false], kind := "guard", prone := false) -> Dictionary:
	return Flight.body(id, kind, foot, prone).merged({"odds": odds})


## The path alone, from the sky and before a real wall.
func _paths() -> void:
	var sim: Match = await _duel("rogue")
	await t.physics_frame
	var space := sim.get_world_3d().direct_space_state
	var eye := SKY + Vector3(0, 1, 0)
	var ahead := Vector3(0, 0, -1)
	var fly := func(marks: Array, dir := ahead, near := INF, far := 60.0, seeks := false) -> Dictionary: return Flight.course(space, eye, dir, near, far, marks, "rogue", seeks)
	# Whom it meets: the first in its way, whoever is grazed before; the bonus only when it passes everybody.
	var out: Dictionary = fly.call([_mark(1, SKY + Vector3(0, 0, -20)), _mark(2, SKY + Vector3(0.1, 0, -10)), _mark(3, SKY + Vector3(0.45, 0, -5), [9, false, false])])
	t.check(out["by"] == 2 and out["clean"] == "perfect" and is_equal_approx(out["gone"], 10.0) and out["to"] == out["at"] and not out["wall"], "the first in the way, not the one it grazes: %s" % out)
	out = fly.call([_mark(1, SKY + Vector3(0.6, 0, -20), [9, false, false]), _mark(3, SKY + Vector3(-0.65, 0, -5), [9, false, false])])
	t.check(out["by"] == 1 and out["clean"] == "poor", "nobody in the way: the closest of the forgiven: %s" % out)
	out = fly.call([_mark(1, SKY + Vector3(0.75, 0, -20)), _mark(3, SKY + Vector3(-0.7, 0, -5))])
	t.check(out["by"] == 3 and out["clean"] == "" and absf(out["gap"] - 0.7) < 0.001 and is_equal_approx(eye.distance_to(out["to"]), 60.0), "a miss is told of the closest: %s" % out)
	for case: Array in [[1.39, 1], [1.41, null]]:
		t.check(fly.call([_mark(1, SKY + Vector3(case[0], 0, -20))])["by"] == case[1], "%.2f m aside" % case[0])
	t.check(fly.call([_mark(1, SKY + Vector3(0, 0, 0.5), [9, true, false])])["by"] == null and fly.call([_mark(1, SKY + Vector3(0, 0, -62))])["by"] == null, "nobody is met behind the back or past the range")
	# Height counts: a shot is not a blow. The keeper is a giant, a body on the floor is low.
	for case: Array in [[1.9, "guard", false, ""], [1.75, "guard", false, "clean"], [1.75, "keeper", false, "perfect"], [2.9, "keeper", false, "clean"], [3.1, "keeper", false, ""], [1.0, "guard", true, ""], [0.5, "guard", true, "clean"], [0.3, "guard", true, "perfect"], [0.01, "guard", false, "clean"], [-0.1, "guard", false, ""]]:
		out = fly.call([_mark(1, SKY + Vector3(0, 1.0 - case[0], -10), [0, false, false], case[1], case[2])])
		t.check(out["clean"] == case[3], "%s, lies %s, %.2f m up the body: %s" % [case[1], case[2], case[0], out])
	for case: Array in [["guard", 0.13, 0.14], ["lookout", 0.10, 0.105]]: # Dexterity +3 is a quarter narrower
		for edge: float in [case[1], case[2] + 0.005]:
			out = fly.call([_mark(1, SKY + Vector3(edge, 0, -10), [0, false, false], case[0])])
			t.check(out["clean"] == ("perfect" if edge == case[1] else "clean"), "the middle of a %s, %.3f m aside: %s" % [case[0], edge, out["clean"]])
	# It falls past its near range, and there nothing is forgiven but by advantage.
	for case: Array in [[10.0, 0.0, "perfect"], [20.0, 0.0, "perfect"], [40.0, 0.0, "perfect"], [40.0, 1.0, "perfect"], [40.0, 1.2, "clean"], [55.0, 0.0, ""], [55.0, 1.53, "perfect"], [30.0, 0.9, "clean"]]:
		var up: Vector3 = (ahead * case[0] + Vector3(0, case[1], 0)).normalized()
		out = fly.call([_mark(1, SKY + Vector3(0, 0, -case[0]))], up, 20.0)
		t.check(out["clean"] == case[2] and out["long"] == (case[0] > 20.0), "%.0f m, led %.1f m above: %s" % (case.slice(0, 2) + [out]))
	for case: Array in [[[9, false, false], 30.0, ""], [[9, true, false], 30.0, "poor"], [[9, false, false], 15.0, "poor"], [[9, true, true], 15.0, "poor"], [[9, false, true], 15.0, ""]]:
		out = fly.call([_mark(1, SKY + Vector3(0.6, -0.1, -case[1]), case[0])], ahead, 20.0)
		t.check(out["clean"] == case[2], "%s at %.0f m of 20: %s" % (case.slice(0, 2) + [out]))
	# One the hero does not see stops a shot all the same, but is forgiven nothing and is never named in a miss.
	t.check(fly.call([_mark(1, SKY + Vector3(0.1, 0, -9), [])])["by"] == 1 and fly.call([_mark(1, SKY + Vector3(0.5, 0, -9), [])])["by"] == null, "the unseen")
	# Seeking Spell turns a close miss, not a hit and not a wide one.
	for case: Array in [[0.0, "perfect", false], [0.9, "poor", true], [1.5, "", false]]:
		out = fly.call([_mark(1, SKY + Vector3(case[0], 0, -9))], ahead, INF, 60.0, true)
		t.check(out["clean"] == case[1] and out["sought"] == case[2], "seeking, %.1f m aside: %s" % [case[0], out])
	out = Flight.course(space, eye, ahead, INF, 60.0, [Flight.thing("rope", eye + Vector3(0.5, 0, -9)).merged({"odds": [5, false, false]})], "rogue", true)
	t.check(out["by"] == "rope" and out["clean"] == "" and not out["sought"], "but never to a thing: %s" % out)
	# The shut gate: whoever stands right behind it is not met, however close the end of the path is.
	var gate := Vector3(5.5, 0, -10.7)
	for behind: float in [-8.2, -7.0]:
		var foot := Vector3(5.5, 0, behind)
		out = Flight.course(space, gate + Vector3(0, 1.5, 0), Vector3(0, 0, 1), INF, 60.0, [_mark(1, foot, [9, true, false])], "rogue")
		t.check(out["by"] == null and out["wall"] and out["to"].z < -8.4, "the wall is in between, %.1f: %s" % [behind, out])
	_done(sim)
	t.groups_done += 1


## The hero in the sky with a guard so many metres ahead, and everything of the last shot forgotten.
func _aloft(sim: Match, metres: float) -> void:
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.position = SKY
	hero.yaw = 0.0
	guard.position = SKY + Vector3(0, 0, -metres)
	guard.yaw = PI
	guard.max_hp = 9999
	guard.hp = 9999
	guard.prone = false
	guard.lit_until = 0
	guard.lamed_until = 0
	hero.vex_until = 0
	hero.arrows = 99
	hero.beams = {}
	hero.sneak_ready_at = 9999999


## The point to look at so that a straight path passes this far to the side of the middle of the guard, at this height.
func _past(sim: Match, metres: float, side: float, height := 1.0) -> Vector3:
	return sim.actors[GUARD].position + Vector3(side * metres / sqrt(metres * metres - side * side), height, 0)


## One press: [the answer, the events]. more: what else the command says.
func _press(sim: Match, aim: Vector3, more := {}, faces: Array = [4, 4, 4, 4]) -> Array:
	_ready_again(sim.actors[1])
	_dice(sim, faces)
	sim.take_events()
	return [sim.command(1, "attack", {"target": 0, "rope": false, "brace": "", "aim": aim}.merged(more, true)), sim.take_events()]


## The same, and only what is told of the hit or the miss, {} for neither.
func _loosed(sim: Match, aim: Vector3, more := {}) -> Dictionary:
	var told := _of(_press(sim, aim, more)[1], "attack")
	return told[0]["data"] if not told.is_empty() else {}


func _shown(sim: Match) -> Dictionary:
	return sim.snapshot(false, 1).get("shot", {})


## Every class that shoots, with advantage, disadvantage and both: on each side of every border the shot
## is what the numbers told beforehand say; the command names nobody, and to be told costs nothing.
func _all_who_shoot() -> void:
	for kind: String in SHOOTERS:
		var sim: Match = await _duel(kind)
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		hero.weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(kind, hero.weapon)
		hero.repel = false # there is no floor to be pushed along
		for state: Array in [["as it is", 0], ["advantage", 1], ["disadvantage", -1], ["both", 0], ["tired and blessed", 0]]:
			var name := "%s, %s" % [kind, state[0]]
			var ready := func() -> void:
				_aloft(sim, 9.0)
				guard.shaken_until = sim.tick + 99 if state[0] in ["advantage", "both"] else 0
				hero.sapped_until = sim.tick + 99 if state[0] in ["disadvantage", "both"] else 0
			if state[0].begins_with("tired"):
				hero.exhaustion = 1
				_charm(sim, "magic_weapon", 2)
				hero.conc = {"kind": "bless", "until": sim.tick + 9999, "targets": [1]}
			ready.call()
			sim.take_events()
			var before := [hero.state(), guard.state(), sim.dice.queued()]
			var told := _shown(sim)
			t.check([hero.state(), guard.state(), sim.dice.queued()] == before and sim.take_events().is_empty(), "%s: to look costs nothing" % name)
			var odds: Array = told.get("odds", {}).get(GUARD, [])
			t.check(odds.size() == 3 and int(odds[1]) - int(odds[2]) == state[1] and not told["shakes"], "%s: %s is told" % [name, told])
			if odds.size() != 3:
				continue
			for border: float in Hand.zone(guard.radius, Hand.drift(odds[0], odds[1], odds[2]), kind, 2):
				for beside: float in [-0.005, 0.005]:
					ready.call()
					var said := _press(sim, _past(sim, 9.0, border + beside))
					var clean := Hand.judge(border + beside, guard.radius, Hand.drift(odds[0], odds[1], odds[2]), kind, 2)
					var struck: Dictionary = {} if _of(said[1], "attack").is_empty() else _of(said[1], "attack")[0]["data"]
					var flown := _of(said[1], SHOOTERS[kind])
					t.check(said[0] == "" and flown.size() == 1 and struck.get("clean", "?") == clean and struck["hit"] == (clean != "") and struck["target"] == GUARD and not struck.has("face") and not struck.has("stroke") \
						and absf(struck["gap"] - (border + beside) * 100) <= 0.501 and int(struck["adv"]) - int(struck["dis"]) == state[1], "%s: %.3f m aside is '%s': %s" % [name, border + beside, clean, said])
					t.check((9999 - guard.hp > 0) == struck["hit"] and _of(said[1], "wall").is_empty(), "%s: and only that hurts" % name)
		_done(sim)
	t.groups_done += 1


## The far range of both bows, and the spells, which know none.
func _afar() -> void:
	for case: Array in [["rogue", 24.0, 96.0], ["ranger", 45.0, 180.0]]:
		var sim: Match = await _duel(case[0])
		sim.actors[1].weapon = "bow"
		for metres: float in [case[1] - 1.0, case[1] * 1.5, case[1] * 2.0, case[2] - 1.0]:
			_aloft(sim, metres)
			var low := Flight.drop(metres, case[1])
			var told := _shown(sim)
			t.check(told["near"] == case[1] and told["far"] == case[2] and not told["odds"][GUARD][2], "%s: the ranges are told, not the distance: %s" % [case[0], told])
			var straight := _loosed(sim, _past(sim, metres, 0.0))
			_aloft(sim, metres)
			var led := _loosed(sim, _past(sim, metres, 0.0, 1.0 + low))
			t.check(led.get("clean", "") == "perfect" and led["dis"] == (metres > case[1]), "%s, %.0f m: led %.2f m above it hits: %s" % [case[0], metres, low, led])
			t.check((straight.get("clean", "") == "perfect") == (low < 0.61), "%s, %.0f m: not led it falls low: %s" % [case[0], metres, straight])
			_aloft(sim, metres)
			t.check((_loosed(sim, _past(sim, metres, 0.5, 1.0 + low))["clean"] == "poor") == (metres < case[1]), "%s, %.0f m: past the near range the bonus forgives nothing" % [case[0], metres])
		# No lie about the point brings the near range closer: the path counts.
		_aloft(sim, case[1] * 1.5)
		var eye: Vector3 = sim.actors[1].eye()
		var lie := _loosed(sim, eye + (_past(sim, case[1] * 1.5, 0.0, 1.0 + Flight.drop(case[1] * 1.5, case[1])) - eye).normalized() * 5.0)
		t.check(lie.get("dis", false) and lie["clean"] == "perfect", "%s: a point named closer changes nothing: %s" % [case[0], lie])
		# Nor does a point named past them push them out of it: only where the body is counts.
		_aloft(sim, case[1] - 4.0)
		var past := _loosed(sim, eye + (_past(sim, case[1] - 4.0, 0.5) - eye).normalized() * (case[1] + 6.0))
		t.check(not past.get("dis", true) and past["clean"] == "poor", "%s: a point named farther changes nothing: %s" % [case[0], past])
		_aloft(sim, case[2] + 5.0)
		var refused := _press(sim, _past(sim, case[2] + 5.0, 0.0))
		t.check(refused[0] == "Слишком далеко" and refused[1].is_empty() and sim.actors[1].arrows == 99, "%s: out of range nothing is spent: %s" % [case[0], refused])
		_done(sim)
	var sim: Match = await _duel("wizard")
	_aloft(sim, 35.0)
	t.check(_loosed(sim, _past(sim, 35.0, 0.0))["clean"] == "perfect" and not _loosed(sim, _past(sim, 35.0, 0.0))["dis"] and _loosed(sim, _past(sim, 35.0, 0.5))["clean"] == "poor", "a bolt of fire flies straight to the end of its range")
	_done(sim)
	t.groups_done += 1


## A foe at arm's length: nothing is forgiven, and the hand trembles as it did for the player when they pressed.
func _shaking() -> void:
	var sim: Match = await _duel("wizard")
	var hero: Actor = sim.actors[1]
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	sim.tick = 5000
	var ready := func() -> void:
		_aloft(sim, 9.0)
		sim.actors[110].position = SKY + Vector3(1.2, 0, 0.6)
	ready.call()
	var told := _shown(sim)
	t.check(told["shakes"] and told["odds"][GUARD][2], "the screen is told so: %s" % told)
	var seen := {}
	for tick in range(5000 - Hand.LATE, 5000 + Hand.LATE + 1, 4):
		ready.call()
		var aim := _past(sim, 9.0, 0.0)
		var struck := _loosed(sim, aim, {"moment": tick})
		var eye := hero.eye()
		var course := Flight.course(sim.get_world_3d().direct_space_state, eye, Flight.way(eye, hero.forward(), aim, tick), INF, 36.0, [_mark(GUARD, sim.actors[GUARD].position, [7, false, true])], "wizard")
		seen[course["clean"]] = true
		t.check(struck.get("clean", "") == course["clean"] and (course["by"] == null or struck["gap"] == roundi(course["gap"] * 100)), "the moment of %d: '%s' as reckoned, %s" % [tick, course["clean"], struck])
	t.check(seen.has("perfect") and seen.has("clean") and seen.has(""), "the same press hits or misses by its moment: %s" % [seen.keys()])
	# A moment out of time, and none at all, is the server's own.
	ready.call()
	var now := _loosed(sim, _past(sim, 9.0, 0.0), {"moment": 5000})
	for moment: Variant in [0, -5, 5000 - Hand.LATE - 1, 5000 + Hand.LATE + 1, 9223372036854775807, null, "5010", 5010.0]:
		ready.call()
		var other := _loosed(sim, _past(sim, 9.0, 0.0), {"moment": moment})
		t.check(other == now, "a moment of %s is not believed: %s" % [moment, other])
	var silent := {"target": 0, "aim": _past(sim, 9.0, 0.0)}
	ready.call()
	_ready_again(hero)
	_dice(sim, [4, 4])
	sim.take_events()
	sim.command(1, "attack", silent)
	var quiet := _of(sim.take_events(), "attack")
	t.check((quiet[0]["data"] if not quiet.is_empty() else {}) == now, "nor is one needed")
	# Without a foe beside the hero the hand is steady, whatever the moment.
	for beside: Vector3 in [Vector3(1.2, 0, 2.0), Vector3(1.2, 3.0, 0.0)]:
		for tick: int in [4975, 5011, 5020]:
			ready.call()
			sim.actors[110].position = SKY + beside
			t.check(_loosed(sim, _past(sim, 9.0, 0.0), {"moment": tick})["gap"] == 0 and not _shown(sim)["shakes"], "nobody at hand, %s" % beside)
	_done(sim)
	t.groups_done += 1


## The rope and the braces: hit by the same path, and only by what can harm them.
func _at_things() -> void:
	for kind: String in SHOOTERS:
		var sim: Match = await _duel(kind)
		var hero: Actor = sim.actors[1]
		_put(sim, GUARD, FREE + Vector3(-9, 0, 0))
		hero.weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(kind, hero.weapon)
		for what: String in SPOTS:
			var spot: Vector3 = SPOTS[what]
			var name := "%s, %s" % [kind, what]
			var ready := func() -> void:
				_put(sim, 1, Vector3(spot.x, 0, spot.z + 5.0))
				hero.yaw = 0.0
				hero.arrows = 99
				hero.beams = {}
				hero.element = "fire"
				sim.rope_hp = 99
				sim.mission.braces["wicket"] = 99
			ready.call()
			var odds: Array = _shown(sim)["odds"].get(what, [])
			if what == "rope" and kind in ["rogue", "ranger"]:
				t.check(odds.is_empty(), "%s: nothing is promised" % name)
				var refused := _press(sim, spot, {"rope": true})
				t.check(refused[0].begins_with("Стрелой верёвку не перебить") and hero.arrows == 99, "%s: refused: %s" % [name, refused])
				var through := _press(sim, spot)
				t.check(through[0] == "" and sim.rope_hp == 99 and _of(through[1], "attack").is_empty(), "%s: an arrow loosed all the same goes through" % name)
				continue
			t.check(odds.size() == 3, "%s: told: %s" % [name, odds])
			for border: float in Hand.zone(Hand.THING, Hand.drift(odds[0], false, false), kind, 0):
				for beside: float in [-0.005, 0.005]:
					ready.call()
					# Over the floor it passes so far aside; the eyes are higher, so the thing is met a little nearer to them.
					var far := Vector2(5.0, spot.y - hero.eye().y).length()
					var off := border + beside
					var struck := _loosed(sim, spot + Vector3(off * far / sqrt(far * far - off * off), 0, 0), {"rope": what == "rope", "brace": "" if what == "rope" else what})
					var clean := Hand.judge(off, Hand.THING, Hand.drift(odds[0], false, false), kind, 0)
					t.check(struck.get("clean", "?") == clean and struck["hit"] == (clean != "") and not struck["crit"] and not struck.has("face") and struck["target"] == ("rope" if what == "rope" else "brace"), "%s, %.3f m aside is '%s': %s" % [name, off, clean, struck])
					t.check(198 - sim.rope_hp - sim.mission.braces["wicket"] == struck.get("damage", 0), "%s: and is hurt by as much" % name)
		if kind == "sorcerer":
			hero.element = "poison"
			t.check(not _shown(sim)["odds"].has("wicket") and not _shown(sim)["odds"].has("rope"), "poison harms neither")
			var harmless := _press(sim, SPOTS["wicket"])
			t.check(sim.mission.braces["wicket"] == 99 and _of(harmless[1], "attack").is_empty(), "and strikes neither: %s" % [harmless])
		_done(sim)
	# What is broken already is in nobody's way; a wall is told of, the empty sky is not.
	var archer: Match = await _duel("rogue")
	archer.actors[1].weapon = "bow"
	_put(archer, GUARD, FREE + Vector3(-9, 0, 0))
	_put(archer, 1, Vector3(SPOTS["wicket"].x, 0, SPOTS["wicket"].z + 5.0)).yaw = 0.0
	archer.mission.braces["wicket"] = 0
	var gone := _press(archer, SPOTS["wicket"])
	t.check(not _shown(archer)["odds"].has("wicket") and _of(gone[1], "attack").is_empty() and _of(gone[1], "wall").size() == 1, "a broken lock: %s" % [gone])
	_aloft(archer, 9.0)
	gone = _press(archer, SKY + Vector3(0, 1.5, 9.0 - 30.0) + Vector3(5, 5, 0))
	t.check(gone[0] == "" and gone[1].size() == 1 and gone[1][0]["kind"] == "shot", "into the sky: %s" % [gone])
	_done(archer)
	# Whoever stands before the rope stops the bolt; whoever stands behind a wall is not struck, whatever a forged command names (PROGRESS.md, 19).
	var sim: Match = await _duel("wizard")
	var before := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 5.0)
	_put(sim, 1, before).yaw = 0.0
	_put(sim, GUARD, before + Vector3(0.1, 0, -2.0))
	t.check(_loosed(sim, C.ROPE_POINT, {"rope": true})["target"] == GUARD and sim.rope_hp == C.ROPE_HP, "the guard is in the way")
	sim.cargo = "released"
	_put(sim, GUARD, Vector3(5.5, 0, -10.7))
	var whole: int = sim.actors[GUARD].hp
	var forged := _press(sim, C.ROPE_POINT, {"rope": true, "target": GUARD})
	t.check(forged[0] == "" and _of(forged[1], "attack").is_empty() and sim.actors[GUARD].hp == whole, "the rope has parted, the foe behind the wall is safe: %s" % [forged])
	_done(sim)
	t.groups_done += 1


## What a shot is worth: the shares, the armor, the open foe, what each of them adds.
func _worth() -> void:
	var sim: Match = await _duel("wizard")
	var guard: Actor = sim.actors[GUARD]
	guard.stats = guard.stats.duplicate()
	for case: Array in [[13, 0.0, 14], [13, 0.3, 11], [13, 0.5, 7], [15, 0.0, 11], [15, 0.3, 8], [15, 0.5, 6], [18, 0.0, 9], [18, 0.3, 7], [18, 0.5, 5]]: # 2d10: 5 and 6
		_aloft(sim, 9.0)
		guard.stats["ac"] = case[0]
		_press(sim, _past(sim, 9.0, case[1]), {}, [5, 6])
		t.check(9999 - guard.hp == case[2], "AC %d, %.1f m aside: %d, not %d" % (case + [9999 - guard.hp]))
	guard.stats["ac"] = 13
	for case: Array in [[0.0, true, true], [0.3, true, false], [0.0, false, false]]:
		_aloft(sim, 9.0)
		guard.open_until = sim.tick + 9 if case[1] else 0
		var struck := _loosed(sim, _past(sim, 9.0, case[0]))
		t.check(struck["crit"] == case[2] and struck["faces"].size() == (4 if case[2] else 2), "%.1f m aside, open: %s: %s" % [case[0], case[1], struck])
	guard.open_until = 0
	_done(sim)
	# The light that sticks, the arrow that lames, the arrow from the dark and from hiding.
	for case: Array in [["druid", "lit_until"], ["ranger", "lamed_until"]]:
		sim = await _duel(case[0])
		sim.actors[1].weapon = "bow"
		for side: float in [0.0, 0.9]:
			_aloft(sim, 9.0)
			_loosed(sim, _past(sim, 9.0, side))
			t.check((sim.actors[GUARD].get(case[1]) > sim.tick) == (side == 0.0), "%s, %.1f m aside: %s" % [case[0], side, case[1]])
		_done(sim)
	sim = await _duel("rogue")
	var hero: Actor = sim.actors[1]
	hero.weapon = "bow"
	for case: Array in [[9.0, 0.0, true], [9.0, 0.9, false], [30.0, 0.0, false]]:
		_aloft(sim, case[0])
		hero.hidden = 12
		hero.sneak_ready_at = 0
		var struck := _loosed(sim, _past(sim, case[0], case[1], 1.0 + Flight.drop(case[0], 24.0)))
		t.check(struck.has("sneak") == case[2] and hero.hidden == 0, "from hiding, %.0f m, %.1f m aside: %s" % [case[0], case[1], struck])
	_done(sim)
	t.groups_done += 1


## Two beams, each pointed apart; one that nobody points goes after the first foe, and only if the first has met it.
func _beams() -> void:
	var sim: Match = await _duel("warlock")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.weapon = "beam"
	hero.repel = false
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	var other: Actor = sim.actors[110]
	var ready := func() -> void:
		_aloft(sim, 9.0)
		other.position = SKY + Vector3(3, 0, -9)
		other.hp = 999
		sim.take_events()
	for side: float in [0.0, 0.3]:
		ready.call()
		_press(sim, _past(sim, 9.0, side), {}, [4, 4, 4, 4])
		t.check(hero.beams.get("left", 0) == 1 and hero.beams["goal"]["target"] == GUARD, "the first has met him: %s" % hero.beams)
		guard.position += Vector3(-1.5, 0, -0.5)
		sim.take_events()
		sim.tick = int(hero.beams["at"])
		Warlock.upkeep(sim, hero)
		var told := _of(sim.take_events(), "attack")
		t.check(told.size() == 1 and told[0]["data"]["target"] == GUARD and told[0]["data"]["clean"] == ("perfect" if side == 0.0 else "clean") and hero.beams.is_empty(), "the second follows him where he went, %.1f m aside: %s" % [side, told])
	ready.call()
	_press(sim, _past(sim, 9.0, 0.0))
	sim.tick = int(hero.beams["soon"])
	sim.take_events()
	t.check(sim.command(1, "attack", {"target": 110, "aim": other.position + Vector3(0, 1, 0)}) == "" and _of(sim.take_events(), "attack")[0]["data"]["target"] == 110, "or goes where it is pointed")
	# Past everybody: the next one is not thrown after it, but waits.
	ready.call()
	_press(sim, _past(sim, 9.0, 1.6))
	t.check(hero.beams["left"] == 1 and hero.beams["goal"]["target"] == 0, "the first has met nobody")
	sim.tick = int(hero.beams["at"]) + 5
	Warlock.upkeep(sim, hero)
	t.check(hero.beams.get("left", 0) == 1, "the second waits to be pointed")
	_dice(sim, [4, 4])
	sim.take_events()
	sim.command(1, "attack", {"target": 0, "aim": _past(sim, 9.0, 0.0)})
	t.check(_of(sim.take_events(), "attack")[0]["data"]["clean"] == "perfect" and hero.beams.is_empty(), "and is")
	# A pointed one trembles by the moment of its own press.
	ready.call()
	sim.tick = 6000
	_press(sim, _past(sim, 9.0, 0.0))
	other.position = SKY + Vector3(1.2, 0, 0.6)
	var clean := {}
	for moment: int in [5989, 6000, 6005]:
		hero.beams = {"kind": "blast", "left": 1, "shot": 1, "goal": hero.beams.get("goal", {}), "aimed": false, "at": 6099, "soon": 6000, "until": 6099}
		guard.position = SKY + Vector3(0, 0, -9)
		sim.take_events()
		_dice(sim, [4, 4])
		sim.command(1, "attack", {"target": 0, "aim": _past(sim, 9.0, 0.0), "moment": moment})
		var eye := hero.eye()
		var course := Flight.course(sim.get_world_3d().direct_space_state, eye, Flight.way(eye, hero.forward(), _past(sim, 9.0, 0.0), moment), INF, 36.0, [_mark(GUARD, guard.position, [7, false, true])], "warlock")
		var told := _of(sim.take_events(), "attack")
		clean[moment] = course["clean"]
		t.check((told[0]["data"]["clean"] if not told.is_empty() else "") == course["clean"], "a ray pressed at %d: %s: %s" % [moment, course["clean"], told])
	t.check(clean.values().has("") and clean.values().any(func(how: String) -> bool: return how != ""), "and the moments differ: %s" % clean)
	other.position = SKY + Vector3(3, 0, -9)
	# The rays of a spell go by the same button, and their path is told as well; more of them in test_keyed.gd.
	ready.call()
	hero.beams = {"kind": "rays", "left": 2, "shot": 1, "goal": {"target": GUARD, "rope": false, "brace": "", "aim": SKY, "flies": true}, "aimed": false, "at": sim.tick + 9, "soon": sim.tick, "until": sim.tick + 99}
	t.check(_shown(sim)["odds"].has(GUARD) and sim.command(1, "attack", {"target": GUARD, "aim": _past(sim, 9.0, 0.0)}) == "" and _of(sim.take_events(), "attack")[0]["data"]["clean"] == "perfect", "the rays")
	_done(sim)
	t.groups_done += 1


## Horde Breaker with the bow: the second arrow is as clean as the first; when the first misses there is none.
func _second_arrow() -> void:
	var sim: Match = await _duel("ranger")
	var hero: Actor = sim.actors[1]
	hero.weapon = "bow"
	hero.prey = "horde"
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	var other: Actor = sim.actors[110]
	for case: Array in [[0.0, "perfect"], [0.3, "clean"], [0.5, "poor"], [0.9, ""]]:
		_aloft(sim, 9.0)
		other.position = SKY + Vector3(-1.5, 0, -9.5)
		other.max_hp = 999
		other.hp = 999
		other.lamed_until = 0
		hero.prey_at = 0
		var said := _press(sim, _past(sim, 9.0, case[0]))
		var told: Array = _of(said[1], "attack").map(func(event: Dictionary) -> Array: return [event["data"]["target"], event["data"]["clean"]])
		if case[1] == "":
			t.check(told == [[GUARD, ""]] and hero.prey_at == 0 and hero.arrows == 98 and other.hp == 999, "a miss: no second arrow and nothing spent: %s" % [told])
		else:
			t.check(told == [[GUARD, case[1]], [110, case[1]]] and hero.prey_at > sim.tick and hero.arrows == 97 and other.hp < 999 and other.lamed_until > sim.tick and _of(said[1], "shot").size() == 2, "%s twice: %s" % [case[1], told])
			t.check(_of(said[1], "attack").all(func(event: Dictionary) -> bool: return not event["data"].has("face") and not event["data"].has("stroke")), "neither throws a d20")
	# A lock was meant, a foe was in the way: it is that foe who counts. And with the last arrow there is no second.
	for last: bool in [false, true]:
		_aloft(sim, 9.0)
		other.position = SKY + Vector3(-1.5, 0, -9.5)
		hero.prey_at = 0
		hero.arrows = 1 if last else 9
		t.check(_of(_press(sim, _past(sim, 9.0, 0.0), {"brace": "wicket"})[1], "attack").size() == (1 if last else 2) and hero.arrows == (0 if last else 7), "a lock behind the foe, the last arrow: %s" % last)
	# Past the near range the first is at a disadvantage; the second by its own distance.
	_aloft(sim, 45.2)
	other.position = SKY + Vector3(-1.5, 0, -44.0)
	hero.prey_at = 0
	var far := _of(_press(sim, _past(sim, 45.2, 0.0))[1], "attack")
	t.check(far.size() == 2 and far[0]["data"]["dis"] and not far[1]["data"]["dis"], "each by its distance: %s" % [far])
	_aloft(sim, 44.5)
	other.position = SKY + Vector3(-1.0, 0, -45.6)
	hero.prey_at = 0
	far = _of(_press(sim, _past(sim, 44.5, 0.0))[1], "attack")
	t.check(far.size() == 2 and not far[0]["data"]["dis"] and far[1]["data"]["dis"], "and the other way round: %s" % [far])
	# A wall of wind takes the first arrow though it was led well: nothing follows it.
	_aloft(sim, 9.0)
	other.position = SKY + Vector3(-1.5, 0, -9.5)
	hero.prey_at = 0
	Powers.Grimoire._hold(sim, hero, "wind_wall", 3, [], {"at": SKY + Vector3(0, 0, -3), "dir": Vector3(1, 0, 0)})
	var swept := _press(sim, _past(sim, 9.0, 0.0))
	t.check(_of(swept[1], "grim_guard").size() == 1 and _of(swept[1], "attack").is_empty() and _of(swept[1], "shot").size() == 1 and hero.prey_at == 0 and hero.arrows == 98, "swept away by the wind: %s" % [swept])
	sim.charms.clear()
	_done(sim)
	t.groups_done += 1


## Seeking Spell: told, paid for only when it has turned a miss.
func _seeking() -> void:
	var sim: Match = await _duel("sorcerer")
	var hero: Actor = sim.actors[1]
	for case: Array in [[0.0, "perfect", 0], [0.5, "poor", 0], [0.9, "poor", 1], [1.6, "?", 0]]:
		_aloft(sim, 9.0)
		hero.points = 5
		hero.known.assign(["seeking"])
		hero.craft.assign(["seeking"])
		t.check(_shown(sim)["seeks"], "it is told")
		var said := _press(sim, _past(sim, 9.0, case[0]))
		var told := _of(said[1], "attack")
		t.check((told[0]["data"]["clean"] if not told.is_empty() else "?") == case[1] and 5 - hero.points == case[2] and _of(said[1], "craft").size() == case[2] and ("seeking" in hero.craft) == (case[2] == 0), "%.1f m aside: %s for %d: %s" % [case[0], case[1], case[2], said])
	hero.points = 0
	t.check(not _shown(sim)["seeks"], "nothing to pay with")
	_done(sim)
	t.groups_done += 1


## What the command cannot do, and the wire.
func _refused() -> void:
	var sim: Match = await _duel("wizard")
	var hero: Actor = sim.actors[1]
	_aloft(sim, 9.0)
	var named := _loosed(sim, _past(sim, 9.0, 3.0), {"target": GUARD})
	t.check(named.is_empty() and sim.actors[GUARD].hp == 9999, "naming a foe does not turn the bolt: %s" % named)
	var behind := _press(sim, SKY + Vector3(0, 1, 9), {"target": GUARD})
	t.check(behind[0] == "" and _of(behind[1], "bolt")[0]["data"]["to"].z < 0.0, "nor is anybody shot behind the back: %s" % [behind])
	for wild: Variant in [Vector3(NAN, 0, 0), Vector3(0, INF, 0), "there", null]:
		_aloft(sim, 9.0)
		_ready_again(hero)
		_dice(sim, [4, 4, 4])
		sim.take_events()
		t.check(sim.command(1, "attack", {"target": GUARD, "aim": wild}) == "" and _of(sim.take_events(), "bolt")[0]["data"]["to"].is_finite(), "%s for a point: straight ahead" % wild)
	Powers.Ailments.afflict(sim, hero, "charmed", GUARD, 0)
	_aloft(sim, 9.0)
	t.check(_press(sim, _past(sim, 9.0, 0.0), {"target": GUARD})[0] == Powers.CHARMED, "the charmed are told so")
	var slyly := _press(sim, _past(sim, 9.0, 0.0))
	t.check(slyly[0] == "" and _of(slyly[1], "attack").is_empty() and sim.actors[GUARD].hp == 9999, "and cannot get round it by saying nothing: %s" % [slyly])
	Powers.Ailments.cure(sim, hero, "charmed")
	# A press a moment too early keeps its point and its moment.
	_aloft(sim, 9.0)
	t.rest(hero)
	hero.attack_ready_at = sim.tick + 3
	sim.command(1, "attack", {"target": 0, "aim": _past(sim, 9.0, 0.3), "moment": 77})
	t.check(hero.buffered.get("moment", 0) == 77 and hero.moment != 77, "it waits: %s" % hero.buffered)
	hero.buffered = {}
	var server: Node = Server.new()
	t.check(server._valid("attack", {"target": 0, "rope": false, "brace": "", "aim": Vector3.ZERO, "moment": 5}), "the wire knows the word")
	for wrong: Variant in [1.5, "5", null, [5]]:
		t.check(not server._valid("attack", {"target": 0, "moment": wrong}), "and nothing in its place: %s" % [wrong])
	server.free()
	_done(sim)
	t.groups_done += 1


## Whom the server says nothing of, and to whom.
func _not_told() -> void:
	var sim: Match = await _duel("wizard")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	var told := func() -> bool: return _shown(sim).get("odds", {}).has(GUARD)
	_aloft(sim, 9.0)
	t.check(told.call(), "the one before the hero")
	guard.hidden = 5
	t.check(not told.call(), "not the hidden")
	t.check(_loosed(sim, _past(sim, 9.0, 0.9)).is_empty() and _loosed(sim, _past(sim, 9.0, 0.5)).is_empty(), "a miss does not give them away")
	_aloft(sim, 9.0)
	guard.hidden = 5
	t.check(_loosed(sim, _past(sim, 9.0, 0.3)).get("clean", "") == "clean", "but a shot that meets them meets them")
	guard.hidden = 0
	Powers.Ailments.afflict(sim, hero, "blinded", 0, 0)
	t.check(not told.call(), "nothing to the blind")
	Powers.Ailments.cure(sim, hero, "blinded")
	guard.captured = true
	t.check(not told.call() and _loosed(sim, _past(sim, 9.0, 0.0)).is_empty(), "who has laid down arms is neither told nor shot")
	guard.captured = false
	hero.hp = 0
	t.check(_shown(sim).is_empty(), "nothing to the fallen")
	hero.hp = hero.max_hp
	t.check(not sim.snapshot(true).has("shot"), "the master shoots at nobody")
	sim.combat = Combat.OLD
	t.check(not sim.snapshot(false, 1).has("shot"), "nor does the old way know of it")
	_done(sim)
	for case: Array in [["fighter", ""], ["rogue", "sword"], ["monk", ""], ["priest", ""], ["bard", ""], ["warlock", "blade"], ["warlock", "flame"]]:
		sim = await _duel(case[0])
		sim.actors[1].weapon = case[1] if case[1] != "" else sim.actors[1].weapon
		t.check(_shown(sim).is_empty(), "%s %s looses nothing" % case)
		_done(sim)
	sim = await _duel("druid")
	sim.actors[1].form = "wolf"
	t.check(_shown(sim).is_empty(), "nor does a wolf")
	_done(sim)
	t.groups_done += 1


## The old way: the d20, whoever is named, wherever the player looks.
func _as_before() -> void:
	for kind: String in SHOOTERS:
		var sim: Match = await _duel(kind, Combat.OLD)
		sim.actors[1].weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(kind, sim.actors[1].weapon)
		_aloft(sim, 9.0)
		var said := _press(sim, SKY + Vector3(5, 1, 5), {"target": GUARD, "moment": 3}, [15, 4, 4, 4, 4])
		var told := _of(said[1], "attack")
		t.check(said[0] == "" and told.size() == 1 and told[0]["data"]["face"] == 15 and told[0]["data"]["hit"] and not told[0]["data"].has("clean") and not told[0]["data"].has("gap") and sim.actors[1].moment == 0, "%s: %s" % [kind, said])
		t.check(_of(said[1], SHOOTERS[kind])[0]["data"]["to"] == sim.actors[GUARD].eye() or kind == "warlock", "%s: from the eyes to the eyes" % kind)
		_done(sim)
	t.groups_done += 1
