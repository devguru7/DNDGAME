extends "res://tests/test_flight.gd"
## The new way of fighting from afar, the other keys: a thrown hatchet and dagger, the scorching rays, the
## chromatic orb, the gifts of the species and the bolts of the book fly where the player looks. Each of them
## against what the server has told the screen beforehand; what they cost when there is nobody; a wall of wind.

const Kin := preload("res://core/kin.gd")
const Grimoire := preload("res://sim/grimoire.gd")

const OTHER := 110
## Whose key looses what: the shot in the snapshot -> the class, the command, its data, the event of the flight.
const KEYS := {
	"hatchet": ["barbarian", "skill", {"n": 4, "alt": false}, "hatchet"],
	"dagger": ["monk", "skill", {"n": 4, "alt": false}, "dagger"],
	"scorching_ray": ["warlock", "skill", {"n": 3, "alt": false}, "ray"],
	"chromatic_orb": ["sorcerer", "skill", {"n": 1, "alt": false}, "orb"],
	"fire_bolt": ["fighter", "kin", {"id": "fire_bolt"}, "dart"],
	"spray": ["fighter", "kin", {"id": "spray"}, "dart"],
	"sickness": ["fighter", "kin", {"id": "sickness"}, "dart"],
	"ray_of_frost": ["wizard", "spell", {"id": "ray_of_frost"}, "grimoire"],
	"ice_knife": ["wizard", "spell", {"id": "ice_knife"}, "grimoire"],
	"acid_arrow": ["wizard", "spell", {"id": "acid_arrow"}, "grimoire"],
	"guiding_bolt": ["priest", "spell", {"id": "guiding_bolt"}, "grimoire"],
	"produce_flame": ["druid", "spell", {"id": "produce_flame"}, "grim_again"],
}
const FREELY := ["hatchet", "dagger", "fire_bolt"] # may be let go at nobody


func run(tree: SceneTree) -> void:
	t = tree
	await _each_key()
	await _at_nobody()
	await _far_and_near()
	await _their_things()
	await _rays()
	await _leaps()
	await _what_follows()
	await _walls()
	await _wind()
	await _moments()
	await _beasts()
	await _spoiled()
	await _keys_before()


## The hero of this shot, in the sky with the guard before them, everything ready and nothing spent.
func _who(id: String, mode := Combat.NEW) -> Match:
	var sim: Match = await _duel(KEYS[id][0], mode)
	var hero: Actor = sim.actors[1]
	if KEYS[id][1] == "kin":
		hero.kin = "tiefling"
		hero.line = "infernal" if id == "fire_bolt" else "abyssal"
	elif KEYS[id][1] == "spell":
		hero.studied.assign([id])
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	_fresh(sim, id, 5.0)
	return sim


func _fresh(sim: Match, id: String, metres: float) -> void:
	var hero: Actor = sim.actors[1]
	_aloft(sim, metres)
	_ready_again(hero)
	sim.actors[OTHER].position = SKY + Vector3(0, 0, 40)
	hero.hatchets = 9
	hero.daggers = 9
	hero.points = 5
	hero.element = "fire"
	hero.kin_used = {}
	hero.slots.assign([9, 9, 9])
	hero.slot_lock_until = 0
	hero.sealed = false
	hero.hidden = 0
	sim.actors[GUARD].ailments.clear()
	sim.charms.clear()
	if id == "produce_flame":
		Grimoire._hold(sim, hero, id, 0, [1])


## The key let go: [the answer, the events].
func _key(sim: Match, id: String, aim: Vector3, more := {}, faces: Array = [4, 4, 4, 4, 4, 4, 4, 4]) -> Array:
	_dice(sim, faces)
	sim.take_events()
	return [sim.command(1, KEYS[id][1], KEYS[id][2].merged({"target": 0, "aim": aim}).merged(more, true)), sim.take_events()]


func _promised(sim: Match, id: String) -> Dictionary:
	return sim.snapshot(false, 1).get("shots", {}).get(id, {})


## Everything a shot could cost.
func _purse(sim: Match) -> Array:
	var hero: Actor = sim.actors[1]
	return [hero.hatchets, hero.daggers, hero.points, hero.slots.duplicate(), hero.kin_used.duplicate(), hero.attack_ready_at, hero.beams.duplicate(), sim.charms.size(), hero.hidden]


## On each side of every border the shot is what was told beforehand, whoever the command names.
func _each_key() -> void:
	for id: String in KEYS:
		var sim: Match = await _who(id)
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		sim.take_events()
		var before := [hero.state(), guard.state(), sim.dice.queued()]
		_promised(sim, id)
		t.check([hero.state(), guard.state(), sim.dice.queued()] == before and sim.take_events().is_empty(), "%s: to look costs nothing" % id)
		for tilt: int in [0, 1, -1]:
			var ready := func() -> void:
				_fresh(sim, id, 5.0)
				guard.shaken_until = sim.tick + 99 if tilt == 1 else 0
				hero.sapped_until = sim.tick + 99 if tilt == -1 else 0
			ready.call()
			var told := _promised(sim, id)
			var odds: Array = told.get("odds", {}).get(GUARD, [])
			t.check(odds.size() == 3 and int(odds[1]) - int(odds[2]) == tilt and not told["shakes"] and told["keeps"] == (id not in FREELY), "%s, %+d: %s is told" % [id, tilt, told])
			if odds.size() != 3:
				continue
			for border: float in Hand.zone(guard.radius, Hand.drift(odds[0], odds[1], odds[2]), hero.kind, 2):
				for beside: float in [-0.005, 0.005]:
					ready.call()
					var said := _key(sim, id, _past(sim, 5.0, border + beside), {"target": OTHER})
					var clean := Hand.judge(border + beside, guard.radius, Hand.drift(odds[0], odds[1], odds[2]), hero.kind, 2)
					var struck: Dictionary = {} if _of(said[1], "attack").is_empty() else _of(said[1], "attack")[0]["data"]
					t.check(said[0] == "" and struck.get("clean", "?") == clean and struck["hit"] == (clean != "") and struck["target"] == GUARD and not struck.has("face") \
						and absf(struck["gap"] - (border + beside) * 100) <= 0.501 and int(struck["adv"]) - int(struck["dis"]) == tilt, "%s, %+d: %.3f m aside is '%s': %s" % [id, tilt, border + beside, clean, said])
					t.check(_of(said[1], KEYS[id][3]).size() == 1, "%s: it is seen to fly once" % id)
		_done(sim)
	t.groups_done += 1


## Nobody there: what costs something is kept and the answer says why, the rest flies.
func _at_nobody() -> void:
	for id: String in KEYS:
		var sim: Match = await _who(id)
		var hero: Actor = sim.actors[1]
		hero.hidden = 12
		var purse := _purse(sim)
		for metres: float in [2.5, 200.0]: # past everybody; past the range
			_fresh(sim, id, 5.0)
			hero.hidden = 12
			purse = _purse(sim)
			var aim := _past(sim, 5.0, metres) if metres < 5.0 else SKY + Vector3(9, 0, -metres)
			var said := _key(sim, id, aim, {"target": GUARD})
			if metres > 5.0:
				t.check(said[0].begins_with("Слишком далеко") and _purse(sim) == purse and said[1].is_empty(), "%s past its range: %s" % [id, said])
			elif id in FREELY:
				t.check(said[0] == "" and _of(said[1], "attack").is_empty() and _of(said[1], KEYS[id][3]).size() == 1 and sim.actors[GUARD].hp == 9999, "%s flies at nobody: %s" % [id, said])
			else:
				t.check(said[0].begins_with("Наведите на врага") and _purse(sim) == purse and said[1].is_empty(), "%s is kept: %s" % [id, said])
		_done(sim)
	t.groups_done += 1


## A thrown blade falls past its near range; magic flies straight.
func _far_and_near() -> void:
	for id: String in KEYS:
		var sim: Match = await _who(id)
		var told := _promised(sim, id)
		var thrown := id in ["hatchet", "dagger"]
		t.check((told["near"] == 6.0 and told["far"] == 18.0) if thrown else is_inf(told["near"]), "%s: the ranges are told: %s" % [id, told])
		var metres: float = float(told["far"]) - 0.6
		var low := Flight.drop(metres, told["near"])
		for led: bool in [true, false]:
			_fresh(sim, id, metres)
			var struck := _of(_key(sim, id, _past(sim, metres, 0.0, 1.0 + (low if led else 0.0)))[1], "attack")
			t.check(not struck.is_empty() and struck[0]["data"]["clean"] == "perfect" and struck[0]["data"]["dis"] == thrown if led or not thrown else struck.is_empty() or struck[0]["data"]["clean"] != "perfect", "%s at %.1f m, led by its fall: %s: %s" % [id, metres, led, struck])
		_done(sim)
	t.groups_done += 1


## The rope and the lock: only fire that may be thrown at things, and the rays, touch them.
func _their_things() -> void:
	for id: String in KEYS:
		var sim: Match = await _who(id)
		for what: String in SPOTS:
			var spot: Vector3 = SPOTS[what]
			_fresh(sim, id, 5.0)
			_put(sim, GUARD, FREE + Vector3(-9, 0, 0))
			_put(sim, OTHER, FREE + Vector3(-9, 0, 2))
			_put(sim, 1, Vector3(spot.x, 0, spot.z + 5.0)).yaw = 0.0
			sim.rope_hp = 99
			sim.mission.braces["wicket"] = 99
			var harms := id in ["fire_bolt", "scorching_ray", "produce_flame"]
			t.check(_promised(sim, id)["odds"].has(what) == harms, "%s, %s: is it told" % [id, what])
			var said := _key(sim, id, spot)
			var struck := _of(said[1], "attack")
			if harms:
				t.check(said[0] == "" and struck.size() == 1 and struck[0]["data"]["clean"] == "perfect" and 198 - sim.rope_hp - sim.mission.braces["wicket"] == struck[0]["data"]["damage"], "%s into the %s: %s" % [id, what, said])
			else:
				t.check(struck.is_empty() and sim.rope_hp == 99 and sim.mission.braces["wicket"] == 99, "%s harms no %s: %s" % [id, what, said])
		_done(sim)
	# The flame sets the rope alight only when it gets there.
	var sim: Match = await _who("produce_flame")
	for side: float in [0.0, 0.8]:
		_fresh(sim, "produce_flame", 5.0)
		_put(sim, GUARD, FREE + Vector3(-9, 0, 0))
		_put(sim, OTHER, FREE + Vector3(-9, 0, 2))
		_put(sim, 1, Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 5.0)).yaw = 0.0
		sim.rope_hp = 99
		var said := _key(sim, "produce_flame", C.ROPE_POINT + Vector3(side, 0, 0))
		t.check(said[0] == "" and (sim.rope_hp < 99) == (side == 0.0), "%.1f m aside of the rope: %s" % [side, said])
	_done(sim)
	t.groups_done += 1


## The slot is paid once; each ray goes where it is pointed, by the key or by the left button, whatever is in the hand.
func _rays() -> void:
	var sim: Match = await _who("scorching_ray")
	var hero: Actor = sim.actors[1]
	var other: Actor = sim.actors[OTHER]
	for weapon: String in ["beam", "blade"]:
		hero.gifts.erase("smite")
		_fresh(sim, "scorching_ray", 9.0)
		hero.weapon = weapon
		other.position = SKY + Vector3(3, 0, -9)
		other.hp = 999
		var slots: Array = hero.slots.duplicate()
		_key(sim, "scorching_ray", _past(sim, 9.0, 0.0))
		t.check(int(slots[2]) - int(hero.slots[2]) == 1 and hero.beams["left"] == 3, "one slot, three rays to come: %s" % hero.beams)
		var told := _shown(sim)
		t.check(told.get("odds", {}).has(OTHER) and not told["keeps"] and told["odds"] == _promised(sim, "scorching_ray")["odds"], "%s: the left button tells of the ray: %s" % [weapon, told])
		for turn: Array in [["attack", {"target": OTHER, "aim": other.position + Vector3(0, 1, 0)}, OTHER], ["skill", {"n": 3, "alt": false, "aim": _past(sim, 9.0, 0.3)}, GUARD]]:
			sim.tick = int(hero.beams["soon"])
			_dice(sim, [4, 4, 4, 4])
			sim.take_events()
			var why := sim.command(1, turn[0], turn[1])
			var struck := _of(sim.take_events(), "attack")
			t.check(why == "" and struck.size() == 1 and struck[0]["data"]["target"] == turn[2] and struck[0]["data"]["clean"] == ("perfect" if turn[2] == OTHER else "clean"), "%s, by the %s: '%s' %s" % [weapon, turn[0], why, struck])
		sim.tick = int(hero.beams["at"])
		sim.actors[GUARD].position += Vector3(-1.5, 0, 0)
		sim.take_events()
		_dice(sim, [4, 4])
		Warlock.upkeep(sim, hero)
		var last := _of(sim.take_events(), "attack")
		t.check(last.size() == 1 and last[0]["data"]["target"] == GUARD and hero.beams.is_empty() and int(slots[2]) - int(hero.slots[2]) == 1, "the last follows the foe by itself: %s" % [last])
	# Rays already paid for may go at nobody.
	_fresh(sim, "scorching_ray", 9.0)
	_key(sim, "scorching_ray", _past(sim, 9.0, 0.0))
	sim.tick = int(hero.beams["soon"])
	var free := _key(sim, "scorching_ray", _past(sim, 9.0, 3.0))
	t.check(free[0] == "" and _of(free[1], "attack").is_empty() and hero.beams["left"] == 2, "the second into the sky: %s" % [free])
	hero.beams = {}
	hero.weapon = "blade"
	hero.gifts.append("smite")
	t.check(_promised(sim, "scorching_ray").is_empty(), "the key of the smite looses nothing")
	hero.gifts.erase("smite")
	hero.slots[2] = 0
	t.check(_promised(sim, "scorching_ray").is_empty() and _key(sim, "scorching_ray", _past(sim, 9.0, 0.0))[0] != "", "nor do spent slots")
	_done(sim)
	t.groups_done += 1


## Two dice alike: the orb leaps by itself and strikes the next one as cleanly as the first.
func _leaps() -> void:
	var sim: Match = await _who("chromatic_orb")
	var hero: Actor = sim.actors[1]
	var other: Actor = sim.actors[OTHER]
	for case: Array in [[0.0, "perfect", [4, 4, 5], true], [0.3, "clean", [4, 4, 5], true], [0.0, "perfect", [3, 4, 5], false], [1.2, "", [4, 4, 5], false]]:
		_fresh(sim, "chromatic_orb", 9.0)
		other.position = sim.actors[GUARD].position + Vector3(-3, 0, 0)
		other.hp = 999
		var said := _key(sim, "chromatic_orb", _past(sim, 9.0, case[0]), {}, case[2] + [1, 2, 3])
		var struck := _of(said[1], "attack").map(func(event: Dictionary) -> Array: return [event["data"]["target"], event["data"]["clean"]])
		var flown := _of(said[1], "orb")
		t.check(struck == ([[GUARD, case[1]], [OTHER, case[1]]] if case[3] else [[GUARD, case[1]]]) and flown.size() == struck.size(), "%.1f m aside, %s: %s" % [case[0], case[2], struck])
		if case[3]:
			t.check(flown[1]["data"]["leap"] == 1 and flown[1]["data"]["from"].distance_to(sim.actors[GUARD].eye()) < 0.01, "from the first to the second: %s" % [flown])
	# Seeking: told only when there is a point left for it after everything else readied.
	for case: Array in [[["seeking"], 1, true], [["seeking"], 0, false], [["seeking", "distant"], 2, true], [["seeking", "distant"], 1, false]]:
		_fresh(sim, "chromatic_orb", 9.0)
		hero.known.assign(["seeking", "distant"])
		hero.craft.assign(case[0])
		hero.points = case[1]
		t.check(_promised(sim, "chromatic_orb")["seeks"] == case[2], "%s with %d points: seeks %s" % case)
		var said := _key(sim, "chromatic_orb", _past(sim, 9.0, 0.9), {}, [2, 3, 4])
		var struck := _of(said[1], "attack")
		t.check(said[0] == "" and struck.size() == 1 and struck[0]["data"]["clean"] == ("poor" if case[2] else "") and hero.points == 0 if case[2] else hero.points >= 0, "%s with %d points: %s" % [case[0], case[1], said])
	hero.craft.clear()
	hero.known.clear()
	_done(sim)
	t.groups_done += 1


## What a hit brings and what a miss does not; hiding helps the shot that gives the hero away.
func _what_follows() -> void:
	var sim: Match = await _who("sickness")
	var hero: Actor = sim.actors[1]
	for case: Array in [[0.0, true], [0.9, false]]:
		_fresh(sim, "sickness", 5.0)
		_key(sim, "sickness", _past(sim, 5.0, case[0]))
		t.check(sim.actors[GUARD].ailments.any(func(ail: Dictionary) -> bool: return ail["kind"] == "poisoned") == case[1] and hero.kin_used.get("sickness", 0) == 1, "the ray of sickness %.1f m aside: %s" % [case[0], hero.kin_used])
	_done(sim)
	sim = await _who("acid_arrow")
	for case: Array in [[0.0, true], [0.9, true]]:
		_fresh(sim, "acid_arrow", 5.0)
		_key(sim, "acid_arrow", _past(sim, 5.0, case[0]))
		t.check((sim.actors[GUARD].hp < 9999) == case[1], "acid splashes even past, %.1f m aside" % case[0])
	_done(sim)
	sim = await _who("ice_knife")
	for side: float in [0.0, 0.9]:
		_fresh(sim, "ice_knife", 5.0)
		sim.actors[OTHER].position = sim.actors[GUARD].position + Vector3(-0.9, 0, 0)
		sim.actors[OTHER].hp = 99
		_key(sim, "ice_knife", _past(sim, 5.0, side), {}, [4, 1, 1, 6, 6, 1, 6, 6])
		t.check(sim.actors[OTHER].hp < 99, "the knife bursts beside the foe, %.1f m aside" % side)
	_done(sim)
	for id: String in KEYS:
		sim = await _who(id)
		sim.actors[1].hidden = 12
		var odds: Array = _promised(sim, id)["odds"][GUARD]
		var struck := _of(_key(sim, id, _past(sim, 5.0, 0.0))[1], "attack")
		t.check(odds[1] and struck[0]["data"]["adv"] and sim.actors[1].hidden == 0, "%s from hiding: %s, %s" % [id, odds, struck])
		_done(sim)
	sim = await _duel("sorcerer") # the left button pays before it looses, too
	_aloft(sim, 9.0)
	sim.actors[1].hidden = 12
	t.check(_shown(sim)["odds"][GUARD][1] and _loosed(sim, _past(sim, 9.0, 0.7)).get("clean", "") == "poor" and sim.actors[1].hidden == 0, "the burst from hiding is forgiven twice as much")
	_done(sim)
	t.groups_done += 1


## PROGRESS.md, 20: in the new way no gift goes through a wall, whoever is named.
func _walls() -> void:
	for id: String in ["fire_bolt", "spray", "sickness"]:
		var sim: Match = await _who(id)
		_put(sim, 1, Vector3(5.5, 0, -10.7)).yaw = PI
		_put(sim, OTHER, FREE + Vector3(-9, 0, 0))
		var guard := _put(sim, GUARD, Vector3(5.5, 0, -7.0))
		var said := _key(sim, id, guard.position + Vector3(0, 1, 0), {"target": GUARD})
		t.check(guard.hp == 9999 and _of(said[1], "attack").is_empty(), "%s behind the gate: %s" % [id, said])
		_done(sim)
	t.groups_done += 1


## A wall of wind takes arrows alone, and the way of the shot ends there for the screen as well.
func _wind() -> void:
	var across := {"at": SKY + Vector3(0, 0, -3), "dir": Vector3(1, 0, 0)}
	var aside := {"at": SKY + Vector3(30, 0, -3), "dir": Vector3(1, 0, 0)}
	var gust := Flight.gust([across], SKY + Vector3(0, 1, 0), SKY + Vector3(0, 1, -9))
	t.check(gust.is_equal_approx(SKY + Vector3(0, 1, -3)), "where it is met: %s" % gust)
	t.check(not Flight.gust([aside], SKY + Vector3(0, 1, 0), SKY + Vector3(0, 1, -9)).is_finite() and not Flight.gust([across], SKY + Vector3(0, 1, -4), SKY + Vector3(0, 1, -9)).is_finite() \
		and not Flight.gust([across], SKY + Vector3(0, 9, 0), SKY + Vector3(0, 9, -9)).is_finite() and not Flight.gust([], Vector3.ZERO, Vector3.ONE).is_finite(), "beside it, behind it, over it, without it")
	for kind: String in SHOOTERS:
		var sim: Match = await _duel(kind)
		sim.actors[1].weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(kind, sim.actors[1].weapon)
		sim.actors[1].repel = false
		_aloft(sim, 9.0)
		Grimoire._hold(sim, sim.actors[1], "wind_wall", 3, [], across)
		var said := _press(sim, _past(sim, 9.0, 0.0))
		var arrow := kind in ["rogue", "ranger"]
		t.check(_of(said[1], "attack").is_empty() == arrow and _of(said[1], "grim_guard").size() == int(arrow), "%s through the wind: %s" % [kind, said])
		if arrow:
			t.check(_of(said[1], "shot")[0]["data"]["to"].distance_to(SKY + Vector3(0, 1.3, -3)) < 0.5 and _of(said[1], "grim_guard")[0]["data"].has("at"), "%s: the arrow gets no farther: %s" % [kind, said])
			_put(sim, GUARD, FREE + Vector3(-9, 0, 0))
			_put(sim, 1, Vector3(SPOTS["wicket"].x, 0, SPOTS["wicket"].z + 5.0)).yaw = 0.0
			sim.charms[0]["at"] = SPOTS["wicket"] + Vector3(0, -1, 2)
			sim.mission.braces["wicket"] = 99
			_press(sim, SPOTS["wicket"], {"brace": "wicket"})
			t.check(sim.mission.braces["wicket"] == 99, "%s: nor to a lock" % kind)
		_done(sim)
	for id: String in ["hatchet", "ray_of_frost"]:
		var sim: Match = await _who(id)
		Grimoire._hold(sim, sim.actors[1], "wind_wall", 3, [], across)
		t.check(_of(_key(sim, id, _past(sim, 5.0, 0.0))[1], "attack")[0]["data"]["clean"] == "perfect", "%s goes through the wind" % id)
		_done(sim)
	# The second arrow has a way of its own.
	var sim: Match = await _duel("ranger")
	var hero: Actor = sim.actors[1]
	hero.weapon = "bow"
	hero.prey = "horde"
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	_aloft(sim, 9.0)
	hero.prey_at = 0
	sim.actors[OTHER].position = SKY + Vector3(-1.5, 0, -9.5)
	sim.actors[OTHER].hp = 999
	Grimoire._hold(sim, hero, "wind_wall", 3, [], {"at": SKY + Vector3(-0.3 - float(Grimoire.G.ALL["wind_wall"]["wall"]) / 2, 0, -4), "dir": Vector3(1, 0, 0)})
	var two := _press(sim, _past(sim, 9.0, 0.0))
	t.check(_of(two[1], "attack").size() == 1 and _of(two[1], "grim_guard").size() == 1 and sim.actors[OTHER].hp == 999, "the first beside the wind, the second into it: %s" % [two])
	_done(sim)
	t.groups_done += 1


## The hand trembles by the moment of the press, and the wire carries it.
func _moments() -> void:
	for id: String in ["hatchet", "fire_bolt", "guiding_bolt"]:
		var sim: Match = await _who(id)
		var hero: Actor = sim.actors[1]
		sim.tick = 5000
		var seen := {}
		for moment in range(4980, 5021, 5):
			_fresh(sim, id, 5.0)
			sim.actors[OTHER].position = SKY + Vector3(1.2, 0, 0.6)
			var told := _promised(sim, id)
			var aim := _past(sim, 5.0, 0.3)
			var eye := hero.eye()
			var course := Flight.course(sim.get_world_3d().direct_space_state, eye, Flight.way(eye, hero.forward(), aim, moment), told["near"], told["far"], [_mark(GUARD, sim.actors[GUARD].position, told["odds"][GUARD])], hero.kind)
			var struck := _of(_key(sim, id, aim, {"moment": moment})[1], "attack")
			seen[course["clean"]] = true
			t.check(told["shakes"] and (struck[0]["data"]["clean"] if not struck.is_empty() else "") == course["clean"], "%s at %d: %s: %s" % [id, moment, course["clean"], struck])
		t.check(seen.size() > 1, "%s: the moment decides: %s" % [id, seen.keys()])
		_done(sim)
	var server: Node = Server.new()
	for kind: String in ["skill", "spell", "kin"]:
		var data: Dictionary = {"skill": {"n": 1, "alt": false}, "spell": {"id": "ice_knife"}, "kin": {"id": "spray"}}[kind]
		t.check(server._valid(kind, data.merged({"target": 0, "aim": Vector3.ZERO, "yaw": 0.0, "moment": 5})) and not server._valid(kind, data.merged({"moment": "5"})), "%s: the wire knows the word" % kind)
	server.free()
	t.groups_done += 1


## Who has nothing to throw is told nothing.
func _beasts() -> void:
	var sim: Match = await _who("produce_flame")
	t.check(not _promised(sim, "produce_flame").is_empty(), "the flame in the hand")
	sim.charms.clear()
	t.check(_promised(sim, "produce_flame").is_empty(), "and before it is lit")
	sim.actors[1].form = "wolf"
	t.check(sim.snapshot(false, 1)["shots"].is_empty(), "a wolf throws nothing")
	_done(sim)
	for case: Array in [["hatchet", "hatchets"], ["dagger", "daggers"]]:
		sim = await _who(case[0])
		sim.actors[1].set(case[1], 0)
		t.check(_promised(sim, case[0]).is_empty() and _key(sim, case[0], _past(sim, 5.0, 0.0))[0] != "", "%s: none left" % case[0])
		_done(sim)
	sim = await _who("ray_of_frost")
	sim.actors[1].studied.assign(["shocking_grasp", "true_strike"])
	t.check(sim.snapshot(false, 1)["shots"].is_empty(), "a touch does not fly")
	Powers.Ailments.afflict(sim, sim.actors[1], "charmed", GUARD, 0)
	sim.actors[1].studied.assign(["ray_of_frost"])
	_fresh(sim, "ray_of_frost", 5.0)
	t.check(_key(sim, "ray_of_frost", _past(sim, 5.0, 0.0), {"target": GUARD})[0] != "" and sim.actors[GUARD].hp == 9999, "the charmed harm nobody they are fond of")
	_done(sim)
	t.groups_done += 1


## PROGRESS.md, 13: a splash of thunder or acid is no shot of the bow, and a foe at hand does not spoil it.
func _spoiled() -> void:
	for mode: String in [Combat.NEW, Combat.OLD]:
		var sim: Match = await _duel("rogue", mode)
		var hero: Actor = _put(sim, 1, Vector3(SPOTS["wicket"].x, 0, SPOTS["wicket"].z + 3.0))
		hero.weapon = "bow"
		_put(sim, GUARD, hero.position + Vector3(1.0, 0, 0.5), hero.position)
		sim.mission.braces["wicket"] = 99
		sim.take_events()
		_dice(sim, [15, 2, 4, 4])
		sim._hit_brace(hero, "wicket", "Кислота", 2, 6, 0)
		var struck: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
		t.check(struck["face"] == (2 if mode == Combat.OLD else 15), "%s: %s" % [mode, struck])
		_done(sim)
	t.groups_done += 1


## The old way: whoever is named is struck by the d20, and the screen is told nothing.
func _keys_before() -> void:
	for id: String in KEYS:
		var sim: Match = await _who(id, Combat.OLD)
		t.check(not sim.snapshot(false, 1).has("shots"), "%s: nothing is told" % id)
		var guard: Actor = sim.actors[GUARD]
		var said := _key(sim, id, guard.position + Vector3(0, 1, 0), {"target": GUARD, "moment": 7}, [15, 4, 4, 4, 4, 4])
		var struck := _of(said[1], "attack")
		t.check(said[0] == "" and struck.size() == 1 and struck[0]["data"]["face"] == 15 and struck[0]["data"]["hit"] and not struck[0]["data"].has("clean") and sim.actors[1].moment == 0, "%s: %s" % [id, said])
		_done(sim)
	t.groups_done += 1
