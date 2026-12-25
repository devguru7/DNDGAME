extends "res://tests/test_targets.gd"
## A wave of the keeper, the light of the lantern and the cargo that falls, in the new way: nobody throws a d20 against them. Whoever has
## walked out or rolled is whole, whoever has stayed takes exactly the part the strip has shown, and what helps or hinders a
## saving throw of the rules moves that part. A rider is struck once. In the old way the throw is as it was.

const HandView := preload("res://view/hand_view.gd")
const Threats := preload("res://sim/threats.gd")
const Zone := preload("res://sim/zone.gd")
const Gear := preload("res://sim/gear.gd")

const HERE := Vector3(-8, 0, 6) # with twenty metres of open deck to the east
const KEEPER := GUARD + 5
const KINDS := {"wave": [5, 5, 5], "beam": [6, 6], "cargo": [5, 5, 5]} # the dice of the damage
const EXTRA := [1, 1, 1, 1] # for whoever would throw one more


func run(tree: SceneTree) -> void:
	t = tree
	_reckoning()
	await _everybody()
	await _more_or_less()
	await _column()
	await _shoved()
	await _saddle()
	await _bare_push()
	await _cargo()
	await _by_rule()
	await _as_before()


func _reckoning() -> void:
	for row: Array in [[2, 14, 0, true, 0.78], [2, 13, 0, false, 0.5], [2, 14, 1, true, 0.65], [2, 14, -1, true, 0.9], [2, 13, 1, false, 0.25], [2, 13, -1, false, 0.75], [12, 13, 0, false, 0.0], [12, 13, 0, true, 0.5],
			[-9, 13, 0, true, 1.0], [4.5, 13, 0, false, 0.38]]:
		var part := HandRules.stayed(row[0], row[1], row[2] > 0, row[2] < 0, row[3])
		t.check(absf(part - row[4]) < 0.0051 and is_equal_approx(part * 100.0, HandRules.percent(part)), "%s: %.3f" % [row, part])
		t.check(HandRules.stayed(row[0], row[1], true, true, row[3]) == HandRules.stayed(row[0], row[1], false, false, row[3]), "%s: one against the other is neither" % [row])
	t.check(HandRules.stayed(2, 13, false, false, false, true) < 0.5 and HandRules.stayed(12, 13, false, false, false, true) == 0.0, "the luck of a halfling")
	t.check(HandRules.taken(10, 0.0) == 0 and HandRules.taken(1, 0.05) == 1 and HandRules.taken(15, 0.78) == 12 and HandRules.taken(0, 1.0) == 0, "nothing only when nothing comes")
	t.groups_done += 1


## A keeper that does nothing by itself, and a hero before it who answers nothing by themselves.
func _facing(kind: String, combat := Combat.NEW, other := "rogue") -> Match:
	var sim := await _yard([kind, other], combat)
	var foe := _one(sim, "keeper", HERE)
	foe.base_speed = 0.0
	foe.face_towards(HERE + Vector3(5, 0, 0))
	for hero: Actor in sim._heroes():
		hero.asks = false
		hero.react = "off"
	return sim


## This one comes now: the place where the hero stands in it. Everything of an earlier one is over.
func _begin(sim: Match, what: String) -> Vector3:
	var hero: Actor = sim.actors[1]
	var foe: Actor = sim.actors[KEEPER]
	sim.hazards.clear()
	sim.cargo = "intact"
	sim.settle_at = 0
	foe.windup_until = 0
	foe.attack_ready_at = sim.tick + 9999
	sim.brains[KEEPER].wave_at = sim.tick + 9999
	sim.brains[KEEPER].harpoon_at = sim.tick + 9999
	hero.hp = hero.max_hp
	hero.temp_hp = 0
	hero.prone = false
	hero.stands_at = 0
	hero.fresh_at = 0
	hero.rolled_at = 0.0
	hero.dodge_until = 0
	hero.dodge_ready_at = 0
	sim.set_input(1, Vector2.ZERO, 0.0, false)
	var at := {"wave": HERE + Vector3(6, 0, 0), "beam": Vector3(9, 0, 6), "cargo": C.CARGO_CENTER + Vector3(0, 0, -1.0)}[what] as Vector3
	_put(sim, 1, at)
	match what:
		"wave":
			Threats.start_wave(sim, foe, Vector3.RIGHT, 0)
		"beam":
			Threats._warn(sim, {"kind": "beam", "owner": 0, "from": at + Vector3(-4, 0, 0), "dir": Vector3.RIGHT, "length": 8.0, "width": C.BEAM_WIDTH, "until": sim.tick + 45})
		"cargo":
			sim.break_rope("рука")
	return at


## What the screen of this hero says of it, [] for nothing.
func _told(sim: Match, id := 1) -> Array:
	var rows: Array = sim.snapshot(false, id)["roll"]
	return [] if rows.is_empty() else rows[0]


func _due(sim: Match) -> int:
	return sim.hazards[0]["until"] if not sim.hazards.is_empty() else sim.cargo_hit_at


## All that happens up to the tick it comes at, and that tick too. how: "stay", "walk", "roll". Returns the events, and what was told just
## before it.
func _through(sim: Match, what: String, how := "stay") -> Array:
	var told: Array = []
	var seen: Array[Dictionary] = []
	while sim.tick < _due(sim):
		if sim.tick == _due(sim) - 1:
			told = _told(sim)
			if how == "roll":
				t.check(sim.command(1, "dodge", {"dir": Vector2.ZERO, "moment": float(sim.tick)}) == "", "off")
			_dice(sim, KINDS[what] + EXTRA)
		seen.append_array(_drive(sim, 1, Vector2(0, -1), 1) if how == "walk" else _steps(sim, 1))
	return [seen, told]


## Every class against each of the three.
func _everybody() -> void:
	for kind: String in C.HEROES:
		var sim := await _facing(kind)
		var hero: Actor = sim.actors[1]
		for what: String in KINDS:
			for how: String in ["walk", "roll", "stay"]:
				var name := "%s, %s, %s" % [kind, what, how]
				_begin(sim, what)
				var early := _told(sim)
				t.check(early.size() == 4 and early[1] == _due(sim) and early[2] == what and early[0] == (KEEPER if what == "wave" else 0), "%s: whose, when and what: %s" % [name, early])
				var out := _through(sim, what, how)
				var came := _of(out[0], "cargo_hit" if what == "cargo" else what)
				t.check(came.size() == 1 and not came[0]["data"].has("dc") and sim.dice.queued() == EXTRA.size(), "%s: it has come, and only its damage was thrown: %d left" % [name, sim.dice.queued()])
				if how != "stay":
					t.check(hero.hp == hero.max_hp and came[0]["data"]["victims"].is_empty() and (how == "roll" or out[1].is_empty()), "%s: whole: %s, told %s" % [name, came, out[1]])
					t.check(_of(out[0], "slipped").map(func(event: Dictionary) -> String: return event["data"]["kind"]) == ([what] if how == "roll" else []), "%s: and it is said" % name)
					continue
				var total: int = came[0]["data"]["total"]
				var row: Dictionary = came[0]["data"]["victims"][0]
				t.check(out[1] == early and row["part"] == early[3] and early[3] > 0 and early[3] < 100, "%s: the part it has shown all along: %s, %s" % [name, early, row])
				t.check(hero.max_hp - hero.hp == roundi(total * early[3] / 100.0) and row["damage"] == hero.max_hp - hero.hp, "%s: %d%% of %d is %d" % [name, early[3], total, hero.max_hp - hero.hp])
		_done(sim)
	t.groups_done += 1


## What speaks for a save makes the part smaller, what speaks against it makes it larger, and the screen knows it.
func _more_or_less() -> void:
	var sim := await _facing("fighter", Combat.NEW, "paladin")
	var hero: Actor = sim.actors[1]
	var friend: Actor = sim.actors[2]
	for what: String in KINDS:
		var plain := 0
		for how: String in ["", "elude", "haste", "aura", "bless", "bane", "tired", "bound", "limp", "halfling"]:
			var at := _begin(sim, what)
			_put(sim, 2, Vector3(-10, 0, -8))
			match how:
				"elude":
					hero.eluding_until = sim.tick + 999
				"haste":
					hero.haste_until = sim.tick + 999
				"aura":
					_put(sim, 2, at + Vector3(0, 0, 2.6))
				"bless":
					friend.conc = {"kind": "bless", "targets": [1], "until": sim.tick + 999}
				"bane":
					sim.charms.append({"id": "bane", "by": 2, "n": 1, "until": sim.tick + 999, "targets": [1], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0})
				"tired":
					hero.exhaustion = 2
				"bound":
					sim.Ailments.afflict(sim, hero, "restrained", 0, 999)
				"limp":
					sim.Ailments.afflict(sim, hero, "paralyzed", 0, 999)
				"halfling":
					hero.kin = "halfling"
			var part := HandRules.percent(Zone.foretold(sim, sim.actors[KEEPER], what, hero))
			var out := _through(sim, what)
			var row: Dictionary = _of(out[0], "cargo_hit" if what == "cargo" else what)[0]["data"]["victims"].filter(func(one: Dictionary) -> bool: return one["actor"] == 1)[0]
			t.check(row["part"] == part and (how == "limp" or out[1][3] == part), "%s, %s: %d%% told, %s" % [what, how, part, row])
			if how == "":
				plain = part
			elif how == "limp":
				t.check(part == 100, "%s: whoever cannot move takes it whole" % what)
			else:
				t.check(part < plain if how in ["elude", "haste", "aura", "bless", "halfling"] else part > plain, "%s, %s: %d%%, without it %d%%" % [what, how, part, plain])
			hero.eluding_until = 0
			hero.haste_until = 0
			hero.exhaustion = 0
			hero.kin = ""
			hero.ailments.clear()
			friend.conc = {}
			sim.charms.clear()
	_done(sim)
	t.groups_done += 1


## A crate between the keeper and the hero.
func _column() -> void:
	var sim := await _facing("fighter")
	var hero: Actor = sim.actors[1]
	var parts: Array = []
	for high: float in [0.0, 1.0, 1.35, 3.0]:
		var at := _begin(sim, "wave")
		var post := StaticBody3D.new()
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(0.3, maxf(high, 0.01), 1.2)
		post.add_child(box)
		post.collision_layer = C.SOLID
		sim.add_child(post)
		post.global_position = at + Vector3(-0.8, high / 2, 0)
		await t.physics_frame
		await t.physics_frame
		var out := _through(sim, "wave")
		var struck: Array = _of(out[0], "wave")[0]["data"]["victims"]
		if high == 3.0:
			t.check(struck.is_empty() and out[1].is_empty() and hero.hp == hero.max_hp, "behind a whole column nobody is reached")
		else:
			t.check(struck.size() == 1 and out[1][3] == struck[0]["part"], "%.2f m: told %s, came %s" % [high, out[1], struck])
			parts.append(struck[0]["part"])
		post.free()
	t.check(parts[0] > parts[1] and parts[1] >= parts[2] and parts[0] > parts[2], "the more of it hides the hero the less comes: %s" % [parts])
	_done(sim)
	t.groups_done += 1


## Whoever has stayed is carried off by the wave, three metres of the same part; the light carries nobody.
func _shoved() -> void:
	for kind: String in ["fighter", "rogue"]:
		var sim := await _facing(kind)
		var hero: Actor = sim.actors[1]
		var push: float = sim.actors[KEEPER].move("wave")["push"]
		for what: String in ["wave", "beam"]:
			var at := _begin(sim, what)
			var out := _through(sim, what)
			var far := hero.position.x - at.x
			t.check(absf(far - (push * out[1][3] / 100.0 if what == "wave" else 0.0)) < 0.05 and hero.falling_until == 0, "%s, %s: %.2f m at %s" % [kind, what, far, out[1]])
		_done(sim)
	t.groups_done += 1


func _ride(sim: Match) -> Actor:
	var hero: Actor = sim.actors[1]
	var steed: Actor = Following.make(sim, hero, "steed", "")
	_mount(hero, steed)
	return steed


func _mount(hero: Actor, steed: Actor) -> void:
	hero.mount = steed.id
	steed.rider = hero.id
	hero.measure()
	steed.position = hero.position


## A rider is struck once, the steed not at all; more than a half of a wave throws out of the saddle, and the strip says so.
func _saddle() -> void:
	var sim := await _facing("paladin")
	var hero: Actor = sim.actors[1]
	var steed := _ride(sim)
	for what: String in KINDS:
		for sure: bool in [false, true]:
			var at := _begin(sim, what)
			if hero.mount == 0:
				_mount(hero, steed)
			steed.position = hero.position
			hero.stats["dex_save"] = 30 if sure else 0
			var hp := steed.hp
			var out := _through(sim, what)
			var struck: Array = _of(out[0], "cargo_hit" if what == "cargo" else what)[0]["data"]["victims"]
			var name := "%s, a sure save %s" % [what, sure]
			t.check(struck.map(func(row: Dictionary) -> int: return row["actor"]) == [1] and steed.hp == hp, "%s: one wound for the two: %s, %d of %d" % [name, struck, steed.hp, hp])
			var thrown := what == "wave" and not sure
			t.check((hero.mount == 0) == thrown and _of(out[0], "saddle").size() == int(what == "wave"), "%s: thrown %s: %s" % [name, thrown, _of(out[0], "saddle")])
			t.check(not _of(out[0], "saddle").any(func(event: Dictionary) -> bool: return event["data"].has("face")), "%s: and no die" % name)
			if what == "wave":
				t.check(HandView.leave(what, out[1][3], true).ends_with(HandRules.THROWN) == thrown and not HandView.leave(what, out[1][3], false).contains("седла"), "%s: the strip says it: %s" % [name, HandView.leave(what, out[1][3], true)])
			t.check(sure and what == "beam" and out[1].is_empty() or out[1][3] == struck[0]["part"], "%s: told %s" % [name, out[1]])
			t.check(at.distance_to(steed.position) < 4.0, "%s: the steed is by" % name)
	_done(sim)
	t.groups_done += 1


## A push that wounds nobody: whoever would by the rules sooner fall than hold on.
func _bare_push() -> void:
	for combat: String in [Combat.NEW, Combat.OLD]:
		var sim := await _yard(["paladin", "rogue"], combat)
		var hero: Actor = sim.actors[1]
		var steed := _ride(sim)
		for row: Array in [[0, "", true], [4, "", true], [0, "restrained", false], [-7, "", false], [9, "restrained", true]]:
			if hero.mount == 0:
				_mount(hero, steed)
			hero.stats["dex_save"] = row[0]
			hero.ailments.clear()
			if row[1] != "":
				sim.Ailments.afflict(sim, hero, row[1], 0, 999)
			_dice(sim, [20, 20, 20] if not row[2] else [1, 1, 1]) # the other way round
			sim.take_events()
			var holds: bool = Following.jolt(sim, hero)
			var told := _of(sim.take_events(), "saddle")
			if combat == Combat.NEW:
				t.check(holds == row[2] and (hero.mount != 0) == holds and sim.dice.queued() == 3 and told.size() == 1 and not told[0]["data"].has("face"), "%s: %s, %s" % [row, holds, told])
			else:
				t.check(sim.dice.queued() < 3 and told[0]["data"].has("face"), "the old way throws: %s: %s, %s" % [row, holds, told])
		_done(sim)
	t.groups_done += 1


## It falls on foes just as well, and on nobody a step away from it.
func _cargo() -> void:
	var sim := await _facing("fighter")
	var foe: Actor = sim.actors[KEEPER]
	var other: Actor = sim.actors[2]
	_begin(sim, "cargo")
	_put(sim, KEEPER, C.CARGO_CENTER + Vector3(1.4, 0, 0))
	_put(sim, 2, C.CARGO_CENTER + Vector3(-C.CARGO_RADIUS - 0.1, 0, 0))
	var hp := foe.hp
	var part := HandRules.percent(Zone.foretold(sim, null, "cargo", foe))
	t.check(_told(sim, 2).is_empty(), "a step away nothing is said")
	var out := _through(sim, "cargo")
	var struck: Array = _of(out[0], "cargo_hit")[0]["data"]["victims"]
	t.check(struck.size() == 2 and struck[1]["actor"] == KEEPER and struck[1]["part"] == part and hp - foe.hp == roundi(15 * part / 100.0), "the keeper too: %s, %d" % [struck, hp - foe.hp])
	t.check(other.hp == other.max_hp and sim.dice.queued() == EXTRA.size() and sim.cargo == "landed", "a step away nobody is hurt")
	t.check(_told(sim).is_empty(), "and it is over")
	_done(sim)
	t.groups_done += 1


## Nobody to ask, or a rule is set: the ring goes by the setting of R, the die and inspiration only when the blow would bring the hero
## down and does not with them. What is promised by HandRules is what the rules would give: half of what fails is thrown again.
func _by_rule() -> void:
	t.check(is_equal_approx(HandRules.stayed(2, 14, false, false, false, false, true), 0.3) and is_equal_approx(HandRules.stayed(2, 14, false, false, false), 0.55), "55% becomes 30%")
	t.check(is_equal_approx(HandRules.stayed(2 + HandRules.BARDIC, 14, false, false, false), 0.33) and HandRules.BARDIC == 4.5, "the average of a d8 for the save")
	var sim := await _facing("fighter")
	var hero: Actor = sim.actors[1]
	for what: String in KINDS:
		for help: String in ["bardic", "inspire"]:
			for row: String in ["", "falls", "too much", "kept", "away", "temp"]:
				var name := "%s, %s, %s" % [what, help, row]
				_begin(sim, what)
				hero.stats["dex_save"] = 0
				hero.bardic_until = sim.tick + 9999 if help == "bardic" else 0
				hero.inspiration = help == "inspire"
				hero.use_inspiration = row != "kept"
				hero.asks = row == "away"
				sim.away = [1] if row == "away" else []
				sim.sheltered.clear() # whoever is back is kept out of harm for a moment
				var foe: Actor = sim.actors[KEEPER]
				var total: int = KINDS[what].reduce(func(sum: int, face: int) -> int: return sum + face, 0) + (foe.move("wave")["dice"][2] if what == "wave" else 0)
				var whole := HandRules.taken(total, Zone.foretold(sim, foe, what, hero))
				var less := HandRules.taken(total, Zone.foretold(sim, foe, what, hero, help))
				t.check(less < whole, "%s: %d instead of %d" % [name, less, whole])
				match row:
					"falls", "kept", "away":
						hero.hp = whole
					"too much":
						hero.hp = less
					"temp":
						hero.hp = whole - 1
						hero.temp_hp = 1
				var had := hero.hp + hero.temp_hp
				var out := _through(sim, what)
				var used: bool = row in ["falls", "away", "temp"]
				var told := _of(out[0], "helped")
				t.check(told.size() == int(used) and (hero.bardic_until > 0 or hero.inspiration) != used, "%s: spent %s: %s" % [name, used, told])
				t.check(hero.hp + hero.temp_hp == maxi(0, had - (less if used else whole)) and (hero.hp > 0) == (used or row == ""), "%s: %d left of %d" % [name, hero.hp, had])
				hero.ailments.clear()
				hero.temp_hp = 0
				sim.phase = "running"
	sim.away = []
	# All of it in one pocket: one at a time, the ring first, and it is not worn out where a good save is sure anyway.
	for row: Array in [["evade", 0, 0], ["", 30, 0], ["bardic", 0, 9999], ["inspire", 0, 9999]]:
		_begin(sim, "cargo")
		sim.sheltered.clear()
		if not Gear.has(hero, "ring_evasion"):
			Gear.add(sim, "ring_evasion", 1)["worn"] = true
			Gear.refit(sim, hero)
		var ring: Dictionary = Gear.of(sim, 1).filter(func(thing: Dictionary) -> bool: return thing["kind"] == "ring_evasion")[0]
		ring["left"] = 3
		hero.react = C.REACTIONS["fighter"][0][0]
		hero.stats["dex_save"] = row[1]
		hero.reaction_ready_at = sim.tick + row[2]
		hero.bardic_until = sim.tick + 9999 if row[0] != "inspire" else 0
		hero.inspiration = true
		hero.hp = HandRules.taken(15, Zone.foretold(sim, null, "cargo", hero))
		var out := _through(sim, "cargo")
		t.check(_of(out[0], "helped").map(func(event: Dictionary) -> String: return event["data"]["what"]) == ([row[0]] if row[2] > 0 else []) and ring["left"] == 3 - int(row[0] == "evade"), "%s of the three: %s, %d left" % [row, _of(out[0], "helped"), ring["left"]])
		hero.ailments.clear()
	_done(sim)
	t.groups_done += 1


## In the old way: a throw for each, a half or nothing, the rider and the steed both, and no word on the screen.
func _as_before() -> void:
	var sim := await _facing("paladin", Combat.OLD)
	var hero: Actor = sim.actors[1]
	var steed := _ride(sim)
	for what: String in KINDS:
		for face: int in [1, 20]:
			_begin(sim, what)
			steed.max_hp = 100
			steed.hp = 100
			if hero.mount == 0:
				_mount(hero, steed)
			steed.position = hero.position
			t.check(not sim.snapshot(false, 1).has("roll"), "%s: nothing is told beforehand" % what)
			while sim.tick < _due(sim) - 1:
				_steps(sim, 1)
			_dice(sim, KINDS[what] + [face, face, 20, 20])
			var data: Dictionary = _of(_steps(sim, 1), "cargo_hit" if what == "cargo" else what)[0]["data"]
			var saved: int = 0 if what == "beam" else data["total"] / 2
			t.check(data.has("dc") and data["victims"].size() == 2 and data["victims"].all(func(row: Dictionary) -> bool: return row["face"] == face and not row.has("part") and row["damage"] == (saved if face == 20 else data["total"])), "%s, %d: %s" % [what, face, data])
	_done(sim)
	t.groups_done += 1
