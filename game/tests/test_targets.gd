extends "res://tests/test_senses.gd"
## Whom a foe strikes and from where. In the new way whoever has wounded it last seems nearer; an archer does not shoot into a wall
## of wind but goes round it; a keeper in the fire strikes whomever its anchor reaches; whoever holds a hero by the master's word
## stays with him. In the old way all of it is as it was.

const Charms := preload("res://sim/grimoire.gd")
const Following := preload("res://sim/pets.gd")
const Shelter := preload("res://sim/shelter.gd")

const EAST := Vector3(20, 0, 0)
const WEST := Vector3(-20, 0, 0)
const MODES := [Combat.OLD, Combat.NEW]


func run(tree: SceneTree) -> void:
	t = tree
	await _wounds()
	await _pets()
	await _wind()
	await _spots()
	await _shut_in()
	await _bones()
	await _fire()
	await _held()


## One foe of this kind in the middle of the yard, awake and looking west.
func _one(sim: Match, kind: String, at: Vector3) -> Actor:
	sim._remove(GUARD)
	sim._spawn_monster(GUARD + 5, kind, at, WEST)
	return _foe(sim, GUARD + 5, at, at + WEST)


## The foe looks over everybody once more, long after its last choice.
func _again(sim: Match, foe: Actor) -> int:
	var brain: Brain = sim.brains[foe.id]
	brain.held_since = -999
	brain.choose_target(sim, foe, sim.tick)
	return brain.target_id


func _wounds() -> void:
	for combat: String in MODES:
		var new := combat == Combat.NEW
		for kind: String in C.MONSTERS:
			var sim := await _yard(["fighter", "rogue"], combat)
			var foe := _one(sim, kind, Vector3(8, 0, 0))
			var close := _put(sim, 1, Vector3(3, 0, 1))
			var far := _put(sim, 2, Vector3(1.5, 0, -1))
			t.check(_again(sim, foe) == 1, "%s, %s: the nearer one first" % [combat, kind])
			sim.hurt(foe, 1, false)
			t.check(_again(sim, foe) == 1, "%s, %s: a trap is nobody's" % [combat, kind])
			sim.hurt(foe, 1, false, far)
			t.check(_again(sim, foe) == (2 if new else 1), "%s, %s: then whoever has wounded it, 1.5 m farther" % [combat, kind])
			sim.hurt(foe, 1, false, close)
			t.check(_again(sim, foe) == 1, "%s, %s: only the last one" % [combat, kind])
			far.position.x = -1.0
			sim.hurt(foe, 1, false, far)
			t.check(_again(sim, foe) == 1, "%s, %s: but not somebody 4 m farther" % [combat, kind])
			far.position.x = 1.5
			if new:
				var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
				sim.load_state(data)
				foe = sim.actors[GUARD + 5]
				t.check(_again(sim, foe) == 2, "%s: a file keeps the grudge" % kind)
				sim.away = [2]
				sim.sheltered[2] = {"since": 0, "unseen": 0}
				t.check(not Shelter.passed_over(sim, sim.actors[2]) or _again(sim, foe) == 1, "%s: whose player is away is let alone" % kind)
				sim.away = []
				sim.sheltered.clear()
				sim.tick += int(foe.stats["memory"])
				t.check(_again(sim, foe) == 1, "%s: and forgets in time" % kind)
			_done(sim)
	t.groups_done += 1


## Pets are struck as unwillingly as before, in both ways.
func _pets() -> void:
	for combat: String in MODES:
		var sim := await _yard(["fighter", "ranger"], combat)
		var foe := _one(sim, "guard", Vector3(8, 0, 0))
		_put(sim, 2, Vector3(-10, 0, 8))
		for kind: String in C.NUISANCE:
			var pet: Actor = Following.make(sim, sim.actors[2], kind, "")
			pet.position = Vector3(5, 0, 0)
			pet.max_hp = 50
			pet.hp = 50
			for more: float in [-0.2, 0.2]:
				_put(sim, 1, Vector3(5.0 - float(C.NUISANCE[kind]) - more, 0, 0))
				sim.brains[foe.id].target_id = 0
				t.check(_again(sim, foe) == (1 if more < 0.0 else pet.id), "%s: a %s or a hero %.1f m farther" % [combat, kind, float(C.NUISANCE[kind]) + more])
			sim.actors.erase(pet.id)
			pet.queue_free()
		_done(sim)
	t.groups_done += 1


func _blow_wind(sim: Match, at: Vector3, dir: Vector3) -> void:
	Charms._hold(sim, sim.actors[2], "wind_wall", 3, [], {"at": at, "dir": dir})
	sim.charms[-1]["keep"] = false


func _count(events: Array, kind: String) -> int:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == kind).size()


## A lookout with a wall of wind before it: not one arrow into it, and one past it before long.
func _wind() -> void:
	for combat: String in MODES:
		for z: float in [0.0, 5.0]:
			var sim := await _yard(["fighter", "druid"], combat)
			var archer := _one(sim, "lookout", Vector3(8, 0, 0))
			_put(sim, 1, Vector3(-3, 0, 0))
			_blow_wind(sim, Vector3(3, 0, z), Vector3(0, 0, 1))
			var from := archer.position
			var events := _steps(sim, C.TPS * 2)
			t.check((_count(events, "grim_guard") > 0) == (combat == Combat.OLD), "%s: into the wind it %s" % [combat, "shoots" if combat == Combat.OLD else "does not shoot"])
			if combat == Combat.NEW:
				t.check(archer.position.distance_to(from) > 2.0, "it goes round: %s" % sim.brains[archer.id].intent)
				events += _steps(sim, C.TPS * 5)
				t.check(_count(events, "grim_guard") == 0 and _count(events, "arrow") > 0, "and shoots past it within seven seconds: %d, %s" % [_count(events, "arrow"), sim.brains[archer.id].intent])
			_done(sim)
	t.groups_done += 1


## The place it goes to: past the wind, at a distance it shoots from, a known post or the end of the wall itself.
func _spots() -> void:
	var sim := await _yard(["fighter", "druid"])
	var archer := _one(sim, "lookout", Vector3(8, 0, 0))
	archer.stats["moves"] = C.MONSTERS["lookout"]["moves"].duplicate(true)
	archer.stats["moves"]["attack"]["stand"] = [2.0, 16.0] # even one that likes it close keeps to where it shoots from
	var decide: Array = archer.move("attack")["decide"]
	var long := float(Charms.G.ALL["wind_wall"]["wall"]) / 2
	var ends := 0
	var close := 0
	for at: Vector3 in [Vector3(-3, 0, 0), Vector3(-1, 0, 6), Vector3(3, 0, -4), Vector3(-6, 0, -5)]:
		for x: float in [0.0, 2.0, 5.0]:
			for z: float in [-6.0, 0.0, 6.0]:
				var hero := _put(sim, 1, at)
				sim.charms.clear()
				_blow_wind(sim, Vector3(x, 0, z), Vector3(0, 0, 1))
				if not Charms.windswept(sim, archer.eye(), hero.eye()):
					continue
				var spot: Vector3 = Brain.new().choose_post(sim, archer, hero.position, hero)
				var far := Vector2(spot.x - at.x, spot.z - at.z).length()
				if spot == archer.position:
					continue
				t.check(far >= decide[0] and far <= decide[1] and not Charms.windswept(sim, spot + Vector3(0, 1.6, 0), hero.eye()), "a wall at %s, a hero at %s: it goes to %s" % [Vector3(x, 0, z), at, spot])
				ends += int(is_equal_approx(absf(spot.z - z), long + 1.0) and is_equal_approx(spot.x, x))
				close += int(Map.posts(false).any(func(post: Vector3) -> bool: return post.distance_to(at) < decide[0]))
	t.check(ends > 0 and close > 0, "the end of the wall itself is such a place: %d, some posts are too near: %d" % [ends, close])
	_done(sim)
	t.groups_done += 1


## Wind on every side: there is no such place, so it waits, and shoots when the wind has gone.
func _shut_in() -> void:
	var sim := await _yard(["fighter", "druid"])
	var archer := _one(sim, "lookout", Vector3(8, 0, 0))
	var hero := _put(sim, 1, Vector3(-1, 0, 0))
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		_blow_wind(sim, hero.position + side * 1.5, Vector3(side.z, 0, side.x))
	var from := archer.position
	var events := _steps(sim, C.TPS * 3)
	t.check(_count(events, "aim") == 0 and archer.position.distance_to(from) < 0.1 and sim.brains[archer.id].intent == "ждёт, пока стихнет ветер", "nowhere to go: it waits: %s" % sim.brains[archer.id].intent)
	sim.charms.clear()
	t.check(_count(_steps(sim, C.TPS), "aim") == 1, "and shoots when the wind is gone")
	_done(sim)
	t.groups_done += 1


## A raised skeleton with a bow comes through the wind and shoots from the other side.
func _bones() -> void:
	for combat: String in MODES:
		var sim := await _yard(["fighter", "druid"], combat)
		var foe := _one(sim, "guard", Vector3(8, 0, 0))
		foe.stats["speed"] = 0.0
		var bones: Actor = Following.make(sim, sim.actors[1], "skeleton", "")
		bones.position = Vector3(-3, 0, 0)
		_blow_wind(sim, Vector3(0, 0, 0), Vector3(0, 0, 1))
		var mind: RefCounted = sim.minds[bones.id]
		mind._close(sim, bones, foe, sim.tick)
		t.check((_count(sim.take_events(), "shot") == 1) == (combat == Combat.OLD) and (bones.wish.x > 0.5) == (combat == Combat.NEW), "%s: into the wind or nearer" % combat)
		bones.attack_ready_at = 0
		bones.position = Vector3(1, 0, 0)
		mind._close(sim, bones, foe, sim.tick)
		t.check(_count(sim.take_events(), "shot") == 1, "%s: past it there is nothing to wait for" % combat)
		_done(sim)
	t.groups_done += 1


## The keeper stands in a cloud. In the new way it asks its own anchor whether there is somebody to strike.
func _fire() -> void:
	for combat: String in MODES:
		for metres: float in [1.2, 2.0, 2.2, 2.4]:
			var sim := await _yard(["fighter", "wizard"], combat)
			var keeper := _one(sim, "keeper", Vector3(6, 0, 0))
			sim.brains[keeper.id].wave_at = sim.tick + 9999
			_put(sim, 1, Vector3(6 - metres, 0, 0))
			Charms._hold(sim, sim.actors[2], "stinking_cloud", 3, [], {"at": Vector3(9.0, 0, 0), "radius": 4.0})
			t.check(Charms.harmful(sim, keeper.position), "it is no good place")
			var brain: Brain = sim.brains[keeper.id]
			_again(sim, keeper)
			brain.think(sim, keeper, sim.tick)
			var stays := metres < (2.3 if combat == Combat.NEW else C.REACH + C.ACTOR_RADIUS)
			t.check((keeper.windup_until > sim.tick) == stays and (keeper.wish == Vector3.ZERO) == stays, "%s, a hero at %.1f m: %s" % [combat, metres, brain.intent])
			_done(sim)
	t.groups_done += 1


## Told to hold a hero it stays with him, whoever else wounds it; another word of the master ends it.
func _held() -> void:
	for combat: String in MODES:
		var new := combat == Combat.NEW
		for kind: String in ["guard", "lookout"]:
			var sim := await _yard(["fighter", "rogue"], combat)
			var foe := _one(sim, kind, Vector3(4, 0, 0))
			foe.attack_ready_at = sim.tick + 9999
			var held := _put(sim, 1, Vector3(2.9, 0, 0))
			var other := _put(sim, 2, Vector3(3.2, 0, 0.6))
			_again(sim, foe)
			t.check(sim.brains[foe.id].target_id == 2, "%s, %s: the nearer one is its target" % [combat, kind])
			var refused := sim.game_master("afflict", {"id": 1, "kind": "grappled", "source": foe.id})
			t.check(refused == "", "the master bids it hold the farther one: %s" % refused)
			for i in 5:
				_put(sim, 2, foe.position + Vector3(0, 0, 2.5))
				sim.hurt(foe, 1, false, other)
				_steps(sim, 15)
			t.check((held.grappled_by == foe.id) == (new or kind == "guard"), "%s, %s: held for as long as the word is good: %s" % [combat, kind, sim.brains[foe.id].intent])
			if new:
				t.check(sim.brains[foe.id].target_id == 1 and foe.flat_distance(Vector3(4, 0, 0)) < 0.3, "%s: it has stayed: %s" % [kind, foe.position])
				Charms._hold(sim, other, "stinking_cloud", 3, [], {"at": foe.position, "radius": 4.0})
				_steps(sim, 25)
				t.check(held.grappled_by == foe.id and foe.flat_distance(Vector3(4, 0, 0)) < 0.3, "%s: not even for a cloud" % kind)
				sim.game_master("order", {"id": foe.id, "order": "retreat"})
				_steps(sim, 60)
				t.check(held.grappled_by == 0, "%s: ordered back it lets go" % kind)
			_done(sim)
	t.groups_done += 1
