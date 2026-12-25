extends RefCounted
## What the monsters can do, C.MONSTERS "moves": the table is sound, the server strikes exactly
## as far, as wide and as hard as it says, and a changed line changes the fight by itself.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Rules := preload("res://core/rules.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Brain := preload("res://sim/brain.gd")
const Hound := preload("res://sim/hound.gd")

const HERO := 1
const HIGH := Vector3(0, 40, 6) # above every wall
const WARNINGS := ["sector", "aim", "wave", "leap", "harpoon"]
## The numbers the owner has played with: metres and half the arc, or half the width.
const KNOWN := {
	"guard": {"name": "Удар стража", "dice": [1, 8, 3], "windup": 23, "far": 1.9, "half": 60.0},
	"keeper": {"name": "Якорь", "dice": [2, 6, 3], "windup": 33, "far": 3.0, "half": 50.0},
	"lookout": {"name": "Стрела", "dice": [1, 6, 3], "windup": 27, "far": 30.0, "side": 0.7},
}
## Another blow for each of them, put on one body only: everything has to follow.
const OTHER := {
	"guard": {"name": "Багор", "harm": "piercing", "dice": [2, 4, 1], "windup": 41, "length": 3.1, "angle": 40.0, "by_hand": {"length": 3.4, "angle": 30.0}},
	"keeper": {"name": "Цепь", "harm": "slashing", "dice": [1, 10, 2], "windup": 50, "length": 4.2, "angle": 60.0, "decide": [1.0, 3.7], "by_hand": {"length": 5.0, "angle": 50.0}},
	"lookout": {"name": "Гарпун", "harm": "slashing", "dice": [2, 8, 0], "windup": 40, "length": 9.0, "width": 3.0, "lock": 20, "decide": [2.0, 7.0], "stand": [4.0, 6.0], "by_hand": {"length": 8.0, "angle": 60.0}},
}

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	var sim := await _finale()
	_blows(sim)
	_minds(sim)
	_wave(sim)
	_braces(sim)
	sim.get_parent().queue_free()


func _finale() -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	sim.add_hero(HERO, "fighter")
	await t.physics_frame
	await t.physics_frame
	sim.game_master("start", {"scene": "mission"})
	sim.game_master("countdown", {})
	t.check(sim.brains[sim.KEEPER_ID].wave_at - sim.tick == 240, "the first wave comes 8 s after the bell")
	return sim


func _body(sim: Match, kind: String) -> Actor:
	return sim.actors[{"guard": sim.GUARD_ID, "lookout": sim.LOOKOUT_ID, "keeper": sim.KEEPER_ID}[kind]]


func _table() -> void:
	for kind: String in C.MONSTERS:
		var stats: Dictionary = C.MONSTERS[kind]
		t.check(int(stats["memory"]) > 0 and stats["moves"].has("attack"), "%s: remembers and strikes" % kind)
		for id: String in stats["moves"]:
			var label := "%s %s" % [kind, id]
			var move: Dictionary = stats["moves"][id]
			var dice: Array = move["dice"]
			t.check(dice.size() == 3 and dice[0] >= 1 and dice[1] >= 4 and dice[2] >= 0 and move["harm"] != "", "%s: whole dice and a harm" % label)
			t.check(int(move["windup"]) >= C.TPS / 2 and int(move["windup"]) < int(move.get("every", stats["interval"])), "%s: seen for half a second and over before the next" % label)
			var warns: String = move.get("warns", "")
			t.check(warns == "" or warns in WARNINGS, "%s: a shape the screen can draw" % label)
			t.check(float(move["length"]) > 0.0 and move.has("width") == (warns in ["aim", "wave", "leap", "harpoon"]) and move.has("angle") == (warns in ["", "sector"]) and move.has("lock") == move.has("width"), "%s: the shape has its measures" % label)
			t.check(warns != "leap" or int(move["flight"]) > 0 and float(move["short"]) < float(move["width"]) and int(move["lock"]) + int(move["flight"]) >= roundi((0.25 + float(move["width"]) / C.WALK_SPEED) * C.TPS), "%s: whoever sees the circle stop has a quarter of a second to think, and walks out of it" % label)
			t.check(warns != "harpoon" or int(move["lock"]) > ceili((0.25 + float(move["width"]) / 2 / C.WALK_SPEED) * C.TPS) + 1 and float(move["pull"]) > 0.0, "%s: the same of whoever sees the strip stop" % label)
			t.check(int(move.get("lock", 0)) < int(move["windup"]), "%s: it aims before it is fixed" % label)
			if id != "attack":
				continue
			t.check(move["name"] != "" and move["by_hand"]["length"] > 0.0 and move["by_hand"]["angle"] <= 360.0, "%s: the master can use it" % label)
			if move.has("decide"):
				t.check(move["decide"][0] < move["decide"][1] and move["decide"][1] <= float(move["length"]) + C.ACTOR_RADIUS, "%s: begun only where it can reach" % label)
			t.check(move.has("stand") == (warns == "aim") and (not move.has("stand") or move["decide"][0] < move["stand"][0] and move["stand"][0] < move["stand"][1] and move["stand"][1] <= move["decide"][1]), "%s: a shooter stands where it can shoot" % label)
	t.groups_done += 1


## The foe strikes once along the deck; the hero stands this far along and to the side.
func _strike(sim: Match, foe: Actor, spot: Vector3, faces: Array) -> Array[Dictionary]:
	_clean(sim, foe)
	var hero: Actor = sim.actors[HERO]
	hero.position = HIGH + spot
	if foe.kind == "lookout":
		sim.Threats.start_aim(sim, foe, null)
	else:
		sim.Threats.start_swing(sim, foe, null)
		foe.windup_target = HERO
	sim.dice.script_faces(faces)
	if foe.kind == "lookout":
		sim.Threats.come_true(sim, foe, sim.hazards[0])
	else:
		sim.Threats.come_true(sim, foe, sim.Threats.SWING)
	return sim.take_events()


func _clean(sim: Match, foe: Actor) -> void:
	sim.brains.clear()
	sim.hazards.clear()
	sim.dice._queue.clear()
	for actor: Actor in sim.actors.values():
		actor.position = Vector3(-60, 40, actor.id * 3)
		actor.hp = actor.max_hp
		actor.attack_ready_at = 0
		actor.windup_until = 0
		actor.falling_until = 0 # a wave throws it off this high place
	foe.position = HIGH
	foe.face_towards(HIGH + Vector3.RIGHT)
	sim.take_events()


func _hit(events: Array[Dictionary]) -> Dictionary:
	var found := events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")
	return {} if found.is_empty() else found[0]["data"]


func _turned(degrees: float, metres: float) -> Vector3:
	return Vector3(cos(deg_to_rad(degrees)), 0, sin(deg_to_rad(degrees))) * metres


func _blows(sim: Match) -> void:
	for kind: String in KNOWN:
		var foe := _body(sim, kind)
		var known: Dictionary = KNOWN[kind]
		_judge(sim, foe, known)
		var other: Dictionary = OTHER[kind]
		foe.stats["moves"] = C.MONSTERS[kind]["moves"].duplicate(true)
		foe.stats["moves"]["attack"].merge(other, true)
		_judge(sim, foe, {"name": other["name"], "dice": other["dice"], "windup": other["windup"], "far": float(other["length"]) + (0.0 if kind == "lookout" else C.ACTOR_RADIUS),
			"half": float(other.get("angle", 0.0)) / 2, "side": float(other.get("width", 0.0)) / 2})
		foe.stats["moves"] = C.MONSTERS[kind]["moves"]
	t.groups_done += 1


## One body against the numbers it should have: `far`, and `half` an arc or `side` of a line.
func _judge(sim: Match, foe: Actor, wanted: Dictionary) -> void:
	var hero: Actor = sim.actors[HERO]
	var move := foe.move("attack")
	var label := "%s, %s" % [foe.kind, wanted["name"]]
	var far: float = wanted["far"]
	var line := foe.kind == "lookout"
	var data := _hit(_strike(sim, foe, Vector3(far - 0.02, 0, 0), [19, 3, 3]))
	t.check(data.get("weapon", "") == wanted["name"] and [data["faces"].size(), data["sides"], data["damage_bonus"]] == wanted["dice"], "%s: strikes with %s up to %.1f m: %s" % [label, wanted["dice"], far, data])
	t.check(data.get("hit", false) and hero.struck_by == move["harm"], "%s: the harm is %s" % [label, hero.struck_by])
	t.check(_hit(_strike(sim, foe, Vector3(far + 0.02, 0, 0), [19, 3, 3])).is_empty(), "%s: not further" % label)
	for step: float in [-1.0, 1.0]:
		var inside := Vector3(far / 2, 0, step * (float(wanted["side"]) - 0.02)) if line else _turned(step * (float(wanted["half"]) - 1.0), far - 0.3)
		var outside := Vector3(far / 2, 0, step * (float(wanted["side"]) + 0.02)) if line else _turned(step * (float(wanted["half"]) + 1.0), far - 0.3)
		t.check(not _hit(_strike(sim, foe, inside, [19, 3, 3])).is_empty() and _hit(_strike(sim, foe, outside, [19, 3, 3])).is_empty(), "%s: as wide as it is, side %d" % [label, step])
	# What everybody sees on the floor is what will be struck.
	_clean(sim, foe)
	if line:
		sim.Threats.start_aim(sim, foe, null)
	else:
		sim.Threats.start_swing(sim, foe, null)
	t.check(foe.windup_until - sim.tick == wanted["windup"], "%s: raised for %d ticks" % [label, foe.windup_until - sim.tick])
	t.check(sim.hazards.size() == (1 if move.has("warns") else 0), "%s: a warning on the floor if it has a shape" % label)
	for hazard: Dictionary in sim.hazards:
		t.check(hazard["kind"] == move["warns"] and is_equal_approx(hazard["length"], far - (0.0 if line else C.ACTOR_RADIUS)) and is_equal_approx(hazard["width"], 2.0 * float(wanted["side"] if line else wanted["half"])), "%s: drawn as it strikes: %s" % [label, hazard])
		if line:
			t.check(hazard["until"] - hazard["lock_at"] == move["lock"], "%s: the line stands still for the last %d ticks" % [label, move["lock"]])
		else:
			for metres: float in [far - 0.02, far + 0.02]:
				hero.position = HIGH + Vector3(metres, 0, 0)
				t.check(Hound.new()._aside(sim, hero, sim.tick) == (metres < far), "%s: a dog jumps out of it at %.2f m" % [label, metres])
	# The blow at whoever walks away is the same blow under another name.
	_clean(sim, foe)
	hero.position = HIGH + Vector3(1.2, 0, 0)
	sim.dice.script_faces([19, 3, 3])
	sim.Reactions.strike_leaving(sim, foe, hero)
	data = _hit(sim.take_events())
	t.check([data["faces"].size(), data["sides"], data["damage_bonus"]] == wanted["dice"] and hero.struck_by == move["harm"], "%s: the same dice at the back" % label)
	# The master's own hand finds a target just as far.
	sim.gm_body = foe.id
	var hand: Dictionary = move["by_hand"]
	for near: bool in [true, false]:
		for spot: Vector3 in [Vector3(float(hand["length"]) + (-0.02 if near else 0.02), 0, 0), _turned(float(hand["angle"]) / 2 + (-1.0 if near else 1.0), float(hand["length"]) - 0.3)]:
			_clean(sim, foe)
			hero.position = HIGH + spot
			var said := sim.command(foe.id, "attack", {})
			var found: int = sim.hazards[0]["target"] if line else foe.windup_target
			t.check(said == "" and (found == HERO) == near, "%s: by the master's hand %s: %s" % [label, "it is found" if near else "it is too far", said])
	sim.gm_body = 0


## When a monster left to itself begins, and how long it remembers.
func _minds(sim: Match) -> void:
	for case: Array in [["guard", 0.0, 1.9], ["keeper", 0.0, 2.3], ["lookout", 5.0, 18.0]]:
		var foe := _body(sim, case[0])
		for changed: bool in [false, true]:
			var from: float = case[1]
			var to: float = case[2]
			if changed:
				foe.stats["moves"] = C.MONSTERS[case[0]]["moves"].duplicate(true)
				foe.stats["moves"]["attack"].merge(OTHER[case[0]], true)
				foe.stats["memory"] = 33
				var decide: Array = OTHER[case[0]].get("decide", [0.0, float(OTHER[case[0]]["length"]) + C.ACTOR_RADIUS])
				from = decide[0]
				to = decide[1]
			for metres: float in [from - 0.02, from + 0.02, to - 0.02, to + 0.02]:
				if metres < 0.0:
					continue
				_clean(sim, foe)
				sim.actors[HERO].position = HIGH + Vector3(maxf(metres, 0.5), 0, 0)
				var brain := Brain.new()
				brain.target_id = HERO
				brain.held_since = sim.tick
				brain.wave_at = sim.tick + 9999
				sim.brains[foe.id] = brain
				brain.think(sim, foe, sim.tick)
				t.check((foe.windup_until > 0) == (metres > from and metres < to), "%s: %.2f m, %s" % [case[0], metres, brain.intent])
				t.check(brain.search_until - sim.tick == (33 if changed else 120), "%s: looks for the lost one for %d ticks" % [case[0], brain.search_until - sim.tick])
			foe.stats["moves"] = C.MONSTERS[case[0]]["moves"]
			foe.stats["memory"] = C.MONSTERS[case[0]]["memory"]
	# Between two shots the lookout comes closer only from beyond 16 m.
	var lookout := _body(sim, "lookout")
	for metres: float in [4.9, 15.9, 16.1]:
		_clean(sim, lookout)
		lookout.attack_ready_at = sim.tick + 50
		sim.actors[HERO].position = HIGH + Vector3(metres, 0, 0)
		var brain := Brain.new()
		brain.target_id = HERO
		brain.held_since = sim.tick
		sim.brains[lookout.id] = brain
		brain.think(sim, lookout, sim.tick)
		t.check((brain.intent == "меняет позицию") == (metres != 15.9), "the lookout at %.1f m: %s" % [metres, brain.intent])
	# The spot it chooses is the one nearest to the distance it likes.
	var focus: Vector3 = Map.posts(false)[0]
	for liked: float in [3.0, 11.0, 18.0]:
		_clean(sim, lookout)
		lookout.stats["moves"] = C.MONSTERS["lookout"]["moves"].duplicate(true)
		lookout.stats["moves"]["attack"]["stand"] = [liked, 40.0]
		lookout.position = focus
		var chosen: Vector3 = Brain.new().choose_post(sim, lookout, focus)
		var worth := func(spot: Vector3) -> float: return -absf(spot.distance_to(focus) - liked) - 0.3 * spot.distance_to(focus)
		var open := Map.posts(false).filter(func(spot: Vector3) -> bool: return sim.line_clear(spot + Vector3(0, 1.5, 0), focus + Vector3(0, 1.5, 0)))
		t.check(open.size() > 1 and open.all(func(spot: Vector3) -> bool: return worth.call(spot) <= worth.call(chosen) + 0.001), "it goes to stand %.0f m away: %.1f m" % [liked, chosen.distance_to(focus)])
	lookout.stats["moves"] = C.MONSTERS["lookout"]["moves"]
	# In the second phase whoever works at a mirror seems 12 m nearer to the keeper, and to nobody else.
	var hero: Actor = sim.actors[HERO]
	hero.position = Map.MIRRORS.values()[0]["handle"]
	for kind: String in KNOWN:
		var mind := Brain.new()
		sim.mission.phase2 = false
		var before := mind._score(sim, _body(sim, kind), hero)
		sim.mission.phase2 = true
		t.check(is_equal_approx(mind._score(sim, _body(sim, kind), hero) - before, 12.0 if kind == "keeper" else 0.0), "%s and the mirrors" % kind)
	sim.mission.phase2 = false
	t.groups_done += 1


func _wave(sim: Match) -> void:
	var keeper := _body(sim, "keeper")
	var hero: Actor = sim.actors[HERO]
	keeper.stats["might"] = 100
	for changed: bool in [false, true]:
		var wave := {"dice": [3, 6, 0], "dc": 14, "length": 12.0, "width": 3.0, "lock": 24, "every": 360, "push": 3.0, "harm": "bludgeoning"}
		if changed:
			wave = {"dice": [2, 8, 5], "dc": 11, "length": 7.0, "width": 5.0, "lock": 9, "every": 200, "push": 1.0, "harm": "cold"}
			keeper.stats["moves"] = C.MONSTERS["keeper"]["moves"].duplicate(true)
			keeper.stats["moves"]["wave"].merge(wave, true)
		var side: float = wave["width"] / 2 + C.ACTOR_RADIUS / 2
		for spot: Vector3 in [Vector3(wave["length"] - 0.02, 0, 0), Vector3(wave["length"] + 0.02, 0, 0), Vector3(4, 0, side - 0.02), Vector3(4, 0, -side - 0.02)]:
			_clean(sim, keeper)
			hero.position = HIGH + spot
			sim.Threats.start_wave(sim, keeper, Vector3.RIGHT, 0)
			var hazard: Dictionary = sim.hazards[0]
			t.check(hazard["length"] == wave["length"] and hazard["width"] == wave["width"] and hazard["until"] - hazard["lock_at"] == wave["lock"] and hazard["until"] - sim.tick == 45, "the strip is drawn as it strikes: %s" % hazard)
			var faces: Array = []
			for i: int in wave["dice"][0]:
				faces.append(4)
			sim.dice.script_faces(faces + [12 - int(hero.stats["dex_save"])]) # a 12: enough against 11, not against 14
			sim.Threats.come_true(sim, keeper, hazard)
			var data: Dictionary = sim.take_events().filter(func(event: Dictionary) -> bool: return event["kind"] == "wave")[0]["data"]
			var inside: bool = spot.x < wave["length"] and absf(spot.z) < side
			t.check(data["victims"].size() == (1 if inside else 0) and data["total"] == faces.size() * 4 + wave["dice"][2] and data["dc"] == wave["dc"], "the wave at %s: %s" % [spot, data])
			if inside:
				t.check(hero.struck_by == wave["harm"] and data["victims"][0]["saved"] == changed, "the harm of the wave and the save against it: %s, %s" % [hero.struck_by, data["victims"]])
		sim.gm_body = keeper.id
		_clean(sim, keeper)
		sim.brains[keeper.id] = Brain.new()
		t.check(sim.command(keeper.id, "wave", {}) == "" and sim.brains[keeper.id].wave_at - sim.tick == wave["every"], "the next wave in %d ticks" % wave["every"])
		sim.gm_body = 0
		var mind := Brain.new()
		mind.target_id = HERO
		mind.held_since = sim.tick
		_clean(sim, keeper)
		hero.position = HIGH + Vector3(6, 0, 0)
		sim.brains[keeper.id] = mind
		mind.think(sim, keeper, sim.tick)
		t.check(sim.Threats.hazard_of(sim, keeper.id, "wave") and mind.wave_at - sim.tick == wave["every"], "and the same when it is left to itself: %s" % mind.intent)
	keeper.stats["moves"] = C.MONSTERS["keeper"]["moves"]
	# On the real deck: the push.
	for metres: float in [3.0, 1.0]:
		keeper.stats["moves"] = C.MONSTERS["keeper"]["moves"].duplicate(true)
		if metres != 3.0:
			keeper.stats["moves"]["wave"]["push"] = metres
		_clean(sim, keeper)
		keeper.position = Vector3(-6, 0, 6)
		hero.position = Vector3(-3, 0, 6)
		sim.Threats.start_wave(sim, keeper, Vector3.RIGHT, 0)
		sim.dice.script_faces([4, 4, 4, 1])
		sim.Threats.come_true(sim, keeper, sim.hazards[0])
		t.check(absf(hero.position.x + 3.0 - metres) < 0.2, "thrown back by %.0f m: %.2f" % [metres, hero.position.x + 3.0])
	keeper.stats["moves"] = C.MONSTERS["keeper"]["moves"]
	# The lantern is nobody's body: its numbers are beside its other ones.
	_clean(sim, keeper)
	sim.Threats.start_beam(sim, 0)
	sim.dice.script_faces([5, 6])
	sim.Threats.come_true(sim, null, sim.hazards[0])
	t.check(sim.take_events().any(func(event: Dictionary) -> bool: return event["kind"] == "beam" and event["data"]["total"] == 11), "2d6 from the lantern")
	t.groups_done += 1


## A heavy blow tears a brace off from 2.1 m and 55 degrees to each side.
func _braces(sim: Match) -> void:
	var id: String = "wicket"
	var point: Vector3 = Map.BRACES[id]["point"]
	for kind: String in ["guard", "keeper"]:
		for case: Array in [[2.08, 0.0, true], [2.12, 0.0, false], [1.5, 54.0, true], [1.5, 56.0, false]]:
			var foe := _body(sim, kind)
			_clean(sim, foe)
			sim.mission.braces[id] = C.BRACE_HP
			foe.position = point + Vector3(0, -1.0, case[0])
			foe.face_towards(foe.position + Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(case[1])))
			sim.Threats.start_swing(sim, foe, null)
			sim.Threats.come_true(sim, foe, sim.Threats.SWING)
			t.check((sim.mission.braces[id] == 0) == case[2], "%s: the brace at %.2f m and %.0f degrees" % [kind, case[0], case[1]])
	t.groups_done += 1
