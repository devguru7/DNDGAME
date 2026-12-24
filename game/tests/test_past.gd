extends "res://tests/test_flight.gd"
## The new way of fighting: a blow and a shot of a hero meet a foe where the player saw it when they pressed. As far back as the
## line of that player is slow by the server's own measure and never further than 0.2 s; nobody is struck through a wall, dead,
## or back where they have leapt from; whoever has no screen strikes at what is there now, and so does the old way.

const Past := preload("res://sim/past.gd")
const Lag := preload("res://sim/lag.gd")

const MOST := 6 # ticks: 0.2 s
const RUN := C.RUN_SPEED / C.TPS
## The way there and back in ticks: in one room, a little over what counts, 100, 150 and 190 ms, 200 and 300 ms.
const WAYS := [0.0, 1.8, 3.0, 4.5, 5.7, 6.9, 9.0]
## Who strikes at arm's length with what, and who from afar.
const ARMS := ["fighter", "barbarian", "paladin", "rogue", "monk", "ranger"]


func run(tree: SceneTree) -> void:
	t = tree
	_reckoned()
	await _remembers()
	await _runners()
	await _out_of_reach()
	await _saved()
	await _walls()
	await _nobodys_word()
	await _remembered_press()
	await _rays()
	await _open()
	await _keys()
	await _former()


func _reckoned() -> void:
	t.check(Hand.LOOK_BACK == MOST and MOST / float(C.TPS) <= 0.2 and Hand.REMEMBERED / float(C.TPS) == 0.5, "0.2 s back at most, half a second is remembered")
	t.check(Hand.ahead(0.0) == 0.0 and Hand.behind(0.0) > 2.0 and Hand.behind(0.0) < 3.0, "in one room the screen leads nobody, and is itself %.2f ticks old" % Hand.behind(0.0))
	var last := 0.0
	for msec in range(0, 900, 7):
		var slow := Hand.lag(msec)
		var back := Hand.behind(slow)
		t.check(back >= last and back <= MOST and back <= maxf(slow, Hand.PRESS) + Hand.EASED + 0.001 and Hand.ahead(slow) <= Hand.AHEAD_MOST, "%d ms: %.2f ticks back, led by %.2f" % [msec, back, Hand.ahead(slow)])
		if msec <= 200: # as the server measures a line of 150 ms and more
			t.check(is_equal_approx(back + Hand.ahead(slow), maxf(slow, Hand.PRESS) + Hand.EASED) and (msec > 135 or Hand.ahead(slow) == 0.0), "%d ms: all of it is made up for" % msec)
		last = back
	t.check(Hand.onward(Vector3.ZERO, Vector3(RUN * 2, 0, 0), 2, 5.0).is_equal_approx(Vector3(RUN * Hand.ahead(5.0), 0, 0)) and Hand.onward(Vector3.ZERO, Vector3(1.5, 0, 0), 2, 5.0) == Vector3.ZERO \
		and Hand.onward(Vector3.ZERO, Vector3(1, 0, 0), 0, 0.0) == Vector3.ZERO, "a runner is led, whoever is pushed is not")
	t.groups_done += 1


## So many ticks with the guard going so far in each. Returns where it was at the end of every tick.
func _go(sim: Match, from: Vector3, step: Vector3, ticks: int) -> Dictionary:
	var guard: Actor = sim.actors[GUARD]
	var track := {}
	guard.position = from
	for i in ticks:
		sim.step()
		guard.position += step
		track[sim.tick] = guard.position
	return track


func _stood(track: Dictionary, tick: float) -> Vector3:
	return (track[floori(tick)] as Vector3).lerp(track[ceili(tick)], tick - floorf(tick))


## One hero, nobody thinks, and the player is this far away; null: there is no player at a screen.
func _match(kind: String, slow: Variant = null) -> Match:
	var sim: Match = await _duel(kind)
	sim.brains.clear()
	sim.actors[GUARD].max_hp = 9999
	sim.actors[GUARD].hp = 9999
	_far(sim, slow)
	return sim


func _far(sim: Match, slow: Variant) -> void:
	sim.lags = {} if slow == null else {sim.actors[1].seat: slow}


func _remembers() -> void:
	var sim: Match = await _match("fighter")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	var track := _go(sim, FREE + Vector3(-3, 0, -2), Vector3(RUN, 0, 0.03), 40)
	t.check(guard.past.size() == Hand.REMEMBERED and guard.past[-1][0] == sim.tick - 1 and hero.past.is_empty(), "half a second of the foes and nothing more: %d" % guard.past.size())
	for slow: float in WAYS:
		_far(sim, slow)
		sim.looking = Past.looks(sim, hero)
		var back := Hand.behind(slow)
		t.check(Past.place(sim, hero, guard).is_equal_approx(_stood(track, sim.tick - back)), "%.1f ticks away: %.2f ticks ago" % [slow, back])
		t.check(Past.place(sim, guard, guard) == guard.position, "for nobody else")
		sim.kept = 2
		sim.looking = Past.looks(sim, hero)
		sim.kept = 0
		t.check(Past.place(sim, hero, guard).is_equal_approx(_stood(track, sim.tick - minf(back + 2, MOST))), "kept by the server for two more, %.1f" % slow)
	sim.away = [hero.seat]
	t.check(Past.looks(sim, hero).is_empty(), "nobody is at the table")
	sim.away = []
	sim.looking = {}
	t.check(Past.place(sim, hero, guard) == guard.position, "and between the commands everything is where it is")
	_done(sim)
	t.groups_done += 1


## The left button at the body as if it stood there. {} when nothing was struck.
func _blow(sim: Match, there: Vector3, more := {}) -> Dictionary:
	var hero: Actor = sim.actors[1]
	hero.face_towards(there)
	hero.arrows = 99
	hero.vex_until = 0
	hero.beams = {}
	hero.sneak_ready_at = 9999999
	return _loosed(sim, there + Vector3(0, 1.0, 0), {"target": GUARD}.merged(more))


## A runner crosses before the hero at a full run: what the screen has in the middle is struck in the middle, on every line.
func _runners() -> void:
	for kind: String in ARMS + SHOOTERS.keys():
		var sim: Match = await _match(kind)
		var hero: Actor = _put(sim, 1, FREE)
		var shoots: bool = kind in SHOOTERS and kind not in ARMS
		hero.weapon = {"warlock": "beam", "sorcerer": "burst"}.get(kind, hero.weapon)
		hero.repel = false
		for afar: bool in [shoots] if kind not in ["rogue", "ranger"] else [false, true]:
			if kind in ["rogue", "ranger"]:
				hero.weapon = "bow" if afar else "sword" if kind == "rogue" else hero.weapon
			var off := 7.0 if afar else 1.3
			for slow: Variant in [null] + WAYS:
				_far(sim, slow)
				var track := _go(sim, FREE + Vector3(-off, 0, -RUN * 12), Vector3(0, 0, RUN), 16)
				var back: float = Hand.behind(slow) if slow != null else 0.0
				var name := "%s, %.1f m, %s ticks away" % [kind, off, slow]
				var told := _blow(sim, _stood(track, sim.tick - back))
				t.check(told.get("clean", "?") == "perfect", "%s: %s" % [name, told])
				if slow != null:
					var now := _blow(sim, sim.actors[GUARD].position)
					t.check(now.get("clean", "") != "perfect", "%s: and not where the screen does not have it yet: %s" % [name, now])
		_done(sim)
	t.groups_done += 1


## On the screen it is still at arm's length, and here it is gone already; and the other way round.
func _out_of_reach() -> void:
	for kind: String in ARMS:
		var sim: Match = await _match(kind)
		var hero: Actor = _put(sim, 1, FREE)
		if kind == "rogue":
			hero.weapon = "sword"
		for slow: Variant in [null, 0.0, 4.5]:
			_far(sim, slow)
			var back: float = Hand.behind(slow) if slow != null else 0.0
			for seen: float in [1.7, 2.1]: # an arm and half a body are 1.9
				var track := _go(sim, FREE + Vector3(-seen + RUN * (16 - back), 0, 0), Vector3(-RUN, 0, 0), 16)
				if kind == "ranger":
					hero.combo = 0
				var told := _blow(sim, _stood(track, sim.tick - back))
				t.check((told.has("off")) == (seen < 1.9), "%s, %s ticks away: seen at %.1f m, now at %.2f: %s" % [kind, slow, seen, Reach.flat(hero.position, sim.actors[GUARD].position), told])
		_done(sim)
	t.groups_done += 1


## Dead, gone, thrown elsewhere, or leapt aside: there is nothing to look back at.
func _saved() -> void:
	for kind: String in ["fighter", "wizard"]:
		var sim: Match = await _match(kind, 9.0)
		var hero: Actor = _put(sim, 1, FREE)
		var guard: Actor = sim.actors[GUARD]
		var there := FREE + Vector3(-1.4 if kind == "fighter" else -5.0, 0, 0)
		var stay := func() -> void:
			guard.dodge_until = 0
			_go(sim, there, Vector3.ZERO, 20)
		stay.call()
		guard.position += Vector3(0, 0, 2.2)
		t.check(_blow(sim, there).get("clean", "") == "perfect", "%s: a push is seen late like any other step" % kind)
		for how: String in ["leapt", "leaping", "elsewhere", "away", "fallen", "dead", "captured"]:
			stay.call()
			var ticks := 2
			match how:
				"leapt", "leaping":
					guard.dodge_until = sim.tick + (2 if how == "leapt" else 9)
					guard.dodge_dir = Vector3(0, 0, 1)
				"elsewhere":
					guard.position += Vector3(0, 0, C.TELEPORT + 0.2)
				"away":
					guard.away_until = sim.tick + 2
				"fallen":
					guard.falling_until = sim.tick + 2
				"dead":
					guard.set_dead()
				"captured":
					guard.captured = true
			_steps(sim, ticks)
			if how in ["away", "fallen"]: # back again, and elsewhere
				guard.falling_until = 0
				guard.away_until = 0
				guard.position = there + Vector3(0, 0, 2.2)
				sim.step()
			var known := guard.past.size()
			var told := _blow(sim, there)
			guard.hp = 9999 if not guard.dead else 0
			_far(sim, null) # as whoever strikes at what is there now
			var now := _blow(sim, there)
			_far(sim, 9.0)
			told.erase("guard_hp")
			now.erase("guard_hp")
			t.check(told.get("clean", "") in ["", "poor"] and told == now and known <= 2, "%s: %s: not where it was: %s, but %s" % [kind, how, told, now])
			if how not in ["dead", "captured"]:
				guard.position = there if guard.past.is_empty() else guard.position
				var spot := guard.position
				if Reach.flat(spot, hero.position) < 1.8 or kind != "fighter":
					t.check(_blow(sim, spot).get("clean", "") == "perfect", "%s: %s: but where it is" % [kind, how])
			guard.dead = false
			guard.captured = false
			guard.hp = 9999
		_done(sim)
	t.groups_done += 1


## The gate is shut: whoever is seen behind it is not struck through it, wherever they are by now; and whoever has gone behind it is
## struck where they were seen before it, as on the screen.
func _walls() -> void:
	var gate := Vector3(5.5, 0, -8.7)
	for kind: String in ["fighter", "wizard"]:
		for behind: bool in [true, false]:
			var sim: Match = await _match(kind, 4.5)
			await t.physics_frame
			var guard: Actor = sim.actors[GUARD]
			_put(sim, 1, Vector3(5.5, 0, -9.7))
			var inside := Vector3(5.5, 0, -8.1)
			var outside := Vector3(5.5, 0, -11.0)
			t.check(not sim.line_clear(sim.actors[1].eye(), inside + Vector3(0, guard.eyes, 0)) and sim.line_clear(sim.actors[1].eye(), outside + Vector3(0, guard.eyes, 0)), "the gate is shut at %s" % gate)
			var seen := inside if behind else outside
			_go(sim, seen, Vector3.ZERO, 16)
			guard.position = outside if behind else inside
			sim.step()
			var told := _blow(sim, seen)
			t.check(told.get("clean", "") == ("" if behind else "perfect"), "%s, seen behind the gate %s: %s" % [kind, behind, told])
			_done(sim)
	t.groups_done += 1


## Whatever a client says of the moment, or leaves out, the same is struck.
func _nobodys_word() -> void:
	for kind: String in ["fighter", "wizard"]:
		var sim: Match = await _match(kind)
		_put(sim, 1, FREE)
		for slow: float in [0.0, 4.5, 30.0]:
			_far(sim, slow)
			for says: Variant in [null, 0, -99999, sim.tick - 12, sim.tick + 12, 1 << 40]:
				for old: int in [0, 3, 6, 9, 14]: # where the runner was so many ticks ago
					var track := _go(sim, FREE + Vector3(-1.3 if kind == "fighter" else -7.0, 0, -RUN * 12), Vector3(0, 0, RUN), 16)
					var told := _blow(sim, _stood(track, sim.tick - old), {"moment": says} if says != null else {})
					var near := absf(old - Hand.behind(slow)) <= 1.0
					t.check((told.get("clean", "") in ["perfect", "clean"]) == near, "%s, %.1f ticks away, says %s, aims at %d ticks ago: %s" % [kind, slow, says, old, told])
		_done(sim)
	t.groups_done += 1


## Pressed a little before the hand is ready: the blow is for the picture of the press, though no older than any may be.
func _remembered_press() -> void:
	var sim: Match = await _match("fighter")
	var hero: Actor = _put(sim, 1, FREE)
	for slow: float in [0.0, 4.5]:
		for wait: int in [1, 2, C.INPUT_BUFFER_TICKS]:
			_far(sim, slow)
			var track := _go(sim, FREE + Vector3(-1.3, 0, -RUN * 10), Vector3(0, 0, RUN), 14)
			var pressed := sim.tick
			var there := _stood(track, maxf(pressed - Hand.behind(slow), pressed + wait - MOST))
			_ready_again(hero)
			hero.face_towards(there)
			hero.hands_at = sim.tick + wait
			var began := sim.Tempo.button_left(sim, hero)
			sim.take_events()
			t.check(began == wait and sim.command(1, "attack", {"target": GUARD, "aim": there + Vector3(0, 1, 0)}) == "" and _of(sim.take_events(), "attack").is_empty(), "%d ticks early: it is remembered" % wait)
			var told: Array = []
			for i in wait:
				sim.step()
				sim.actors[GUARD].position += Vector3(0, 0, RUN)
				told.append_array(_of(sim.take_events(), "attack"))
			t.check(told.size() == 1 and told[0]["data"]["clean"] == "perfect" and sim.looking.is_empty(), "%.1f ticks away, %d early: %s" % [slow, wait, told])
	_done(sim)
	t.groups_done += 1


## The rays that follow the first one by themselves go after the body from where the first has met it.
func _rays() -> void:
	var sim: Match = await _match("warlock", 4.5)
	var hero: Actor = _put(sim, 1, FREE)
	hero.weapon = "beam"
	hero.repel = false
	var track := _go(sim, FREE + Vector3(-7, 0, -RUN * 12), Vector3(0, 0, RUN), 16)
	var told := [_blow(sim, _stood(track, sim.tick - Hand.behind(4.5)))]
	for i in 40:
		sim.step()
		sim.actors[GUARD].position += Vector3(0, 0, RUN / 4)
		for event: Dictionary in _of(sim.take_events(), "attack"):
			told.append(event["data"])
	t.check(told.size() == hero.stats.get("beams", 2) and told.all(func(ray: Dictionary) -> bool: return ray["clean"] == "perfect"), "every ray: %s" % [told])
	_done(sim)
	t.groups_done += 1


## A foe is open as long as the clock of that screen has it so.
func _open() -> void:
	var sim: Match = await _match("fighter")
	_put(sim, 1, FREE)
	var there := FREE + Vector3(-1.4, 0, 0)
	_go(sim, there, Vector3.ZERO, 16)
	for case: Array in [[null, 1, true], [null, 0, false], [0.0, 0, true], [0.0, -1, false], [4.5, -4, true], [4.5, -5, false], [30.0, -5, true], [30.0, -6, false]]:
		_far(sim, case[0])
		sim.actors[GUARD].open_until = sim.tick + case[1]
		var told := _blow(sim, there)
		t.check(told["clean"] == "perfect" and told["crit"] == case[2], "%s ticks away, open for %d more: %s" % [case[0], case[1], told["crit"]])
	_done(sim)
	t.groups_done += 1


## A shot of another key meets the runner in the same place, and one at hand by the picture is at hand: the hand trembles.
func _keys() -> void:
	var sim: Match = await _match("barbarian", 4.5)
	var hero: Actor = _put(sim, 1, FREE)
	var back := Hand.behind(4.5)
	for slow: Variant in [null, 4.5]:
		_far(sim, slow)
		hero.hatchets = 3
		_ready_again(hero)
		var track := _go(sim, FREE + Vector3(-5, 0, -RUN * 12), Vector3(0, 0, RUN), 16)
		var there := _stood(track, sim.tick - (back if slow != null else 0.0))
		sim.take_events()
		var why := sim.command(1, "skill", {"n": 4, "aim": there + Vector3(0, 1, 0), "yaw": atan2(-(there.x - FREE.x), -(there.z - FREE.z))})
		var told := _of(sim.take_events(), "attack")
		t.check(why == "" and told.size() == 1 and told[0]["data"]["clean"] == "perfect", "the axe, %s: '%s' %s" % [slow, why, told])
	_go(sim, FREE + Vector3(-1.5 - RUN * 12, 0, 0), Vector3(RUN, 0, 0), 12)
	t.check(sim.Blows.hostile_adjacent(sim, hero), "it has run up")
	sim.looking = Past.looks(sim, hero)
	t.check(not sim.Blows.hostile_adjacent(sim, hero), "not yet on the screen")
	sim.looking = {}
	_done(sim)
	t.groups_done += 1


func _former() -> void:
	var sim: Match = await _duel("fighter", Combat.OLD)
	sim.brains.clear()
	var guard: Actor = sim.actors[GUARD]
	_far(sim, 9.0)
	_go(sim, FREE + Vector3(-1.3, 0, -RUN * 12), Vector3(0, 0, RUN), 16)
	t.check(guard.past.is_empty() and Past.looks(sim, sim.actors[1]).is_empty() and Lag.behind(sim, sim.actors[1]) == 0.0, "the old way remembers nothing")
	_done(sim)
	t.groups_done += 1
