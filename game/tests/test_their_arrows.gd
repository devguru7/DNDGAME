extends "res://tests/test_keyed.gd"
## The new way of fighting: the arrows nobody points with a hand. The lookout's goes where the strip on the floor
## says and passes over and under whoever is not in its way; the skeleton's meets the first foe and a wall of wind.

const Threats := preload("res://sim/threats.gd")
const Scenery := preload("res://view/scenery.gd")
const Ailments := preload("res://sim/ailments.gd")
const Following := preload("res://sim/pets.gd")

const FAR := Vector3(0, 0, -200)


func run(tree: SceneTree) -> void:
	t = tree
	await _heights()
	await _strip()
	await _downstairs()
	await _stopped()
	await _bones()


## The lookout in the sky, looking along -Z at the first of two heroes; nobody else is near.
func _post(mode := Combat.NEW) -> Match:
	var sim: Match = await _duel("fighter", mode)
	sim.add_hero(2, "wizard").asks = false
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	_put(sim, GUARD, SKY + FAR)
	_again(sim, Vector3(0, 0, -10))
	return sim


## Everybody fresh, the target there and the other far away.
func _again(sim: Match, there: Vector3) -> Actor:
	var body: Actor = sim.actors[OTHER]
	sim.hazards.clear()
	sim.charms.clear()
	body.position = SKY
	body.yaw = 0.0
	body.windup_until = 0
	body.attack_ready_at = 0
	body.ailments.clear()
	for id: int in [1, 2]:
		sim.actors[id].hp = sim.actors[id].max_hp
		sim.actors[id].prone = false
	sim.actors[1].position = SKY + there
	sim.actors[2].position = SKY + FAR + Vector3(9, 0, 0)
	sim.take_events()
	return body


## The tick the arrow is due: [who it is at, the events].
func _fired(sim: Match, faces: Array = [15, 3, 3, 3]) -> Array:
	_dice(sim, faces)
	sim.take_events()
	sim.tick = int(sim.hazards[0]["until"])
	Threats.advance(sim)
	var events := sim.take_events()
	sim.dice._queue.clear()
	return [_of(events, "attack").map(func(event: Dictionary) -> int: return event["data"]["target"]), events]


func _heights() -> void:
	for mode: String in [Combat.NEW, Combat.OLD]:
		var sim := await _post(mode)
		var other: Actor = sim.actors[2]
		# The other hero halfway, so much higher than the feet of both, so far aside: whether the arrow is theirs.
		for case: Array in [[0.0, 0.0, true], [0.0, 0.65, true], [0.0, 0.75, false], [2.15, 0.0, true], [2.25, 0.0, false], [9.0, 0.0, false], [-0.95, 0.0, true], [-1.05, 0.0, false], [-9.0, 0.0, false]]:
			var body := _again(sim, Vector3(0, 0, -10))
			other.position = SKY + Vector3(case[1], case[0], -5)
			Threats.start_aim(sim, body, sim.actors[1])
			var out := _fired(sim)
			var theirs: bool = case[2] if mode == Combat.NEW else case[1] < 0.7
			t.check(out[0] == [2 if theirs else 1], "%s, %.2f m higher, %.2f aside: struck %s" % [mode, case[0], case[1], out[0]])
			t.check(_of(out[1], "arrow").size() == 1 and _of(out[1], "attack")[0]["data"].has("face") == (mode == Combat.OLD), "%s: one arrow; whether it wounds is a throw of the dice only in the old way" % mode)
		_done(sim)
	var sim := await _post()
	var hero: Actor = sim.actors[1]
	var other: Actor = sim.actors[2]
	# A target on another height is led to, and whoever stands under that way is not in it.
	for up: float in [6.0, -6.0]:
		for case: Array in [[up / 2, 2], [0.0, 1], [up, 1]]:
			var body := _again(sim, Vector3(0, up, -10))
			other.position = SKY + Vector3(0, case[0], -5)
			Threats.start_aim(sim, body, hero)
			t.check(_fired(sim)[0] == [case[1]], "aimed %+.0f m up, the other at %+.0f" % [up, case[0]])
	# It follows the target until it is fixed, in height too, and no further.
	for case: Array in [[20, true], [10, false]]:
		var body := _again(sim, Vector3(0, 0, -10))
		Threats.start_aim(sim, body, hero)
		sim.tick = int(sim.hazards[0]["until"]) - case[0]
		hero.position.y += 4.0
		Threats.advance(sim)
		t.check((_fired(sim)[0] == [1]) == case[1], "climbed %d ticks before" % case[0])
	# Small, lying, and nobody at all.
	for case: Array in [["a small one", 0.0, [1]], ["a lying one", 0.0, [1]], ["the master's, at nobody", 0.0, [1]], ["the master's, at nobody", 3.0, []]]:
		var body := _again(sim, Vector3(0, case[1], -10))
		hero.prone = case[0] == "a lying one"
		if case[0] == "a small one":
			hero.tall = 0.9
			hero.eyes = 0.75
		Threats.start_aim(sim, body, hero if case[0].begins_with("a ") else null)
		hero.position.y = SKY.y + case[1]
		t.check(_fired(sim)[0] == case[2], "%s, %.0f m up" % [case[0], case[1]])
		hero.tall = 1.8
		hero.eyes = 1.5
	# On the level it passes over the small and the lying halfway, unless the arrow is meant for them.
	for case: Array in [[0.5, false], [1.8, true]]:
		var short := _again(sim, Vector3(0, 0, -10))
		other.position = SKY + Vector3(0, 0, -5)
		other.tall = case[0]
		other.prone = case[1]
		Threats.start_aim(sim, short, hero)
		t.check(_fired(sim)[0] == [1], "over one %.1f m tall, lying %s" % case)
		other.tall = 1.8
	# Past whoever has charmed the shooter, as a hero's shot goes; the held fist of the master wounds nobody.
	var body := _again(sim, Vector3(0, 0, -10))
	other.position = SKY + Vector3(0, 0, -5)
	Ailments.afflict(sim, body, "charmed", 2, 600)
	Threats.start_aim(sim, body, hero)
	t.check(Ailments.charmed_by(body, other) and _fired(sim)[0] == [1], "past the one who has charmed it")
	body = _again(sim, Vector3(0, 0, -10))
	Threats.start_aim(sim, body, hero)
	sim.guard_attacks = false
	var held := _fired(sim)
	t.check(held[0].is_empty() and _of(held[1], "arrow").size() == 1 and hero.hp == hero.max_hp, "held back: only the flight")
	sim.guard_attacks = true
	_done(sim)
	t.groups_done += 1


## The strip in the snapshot is where the arrow goes.
func _strip() -> void:
	var sim := await _post()
	var hero: Actor = sim.actors[1]
	for up: float in [0.0, 5.0, -5.0]:
		var body := _again(sim, Vector3(0, up, -10))
		Threats.start_aim(sim, body, hero)
		var told: Dictionary = sim.snapshot(false, 1)["mission"]["hazards"][0]
		var way := Vector3(told["dir"].x, told["climb"], told["dir"].z)
		t.check((SKY + way * 10.0).distance_to(hero.position) < 0.01 and is_equal_approx(told["length"], 30.0) and is_equal_approx(told["width"], 1.4), "from the feet to the feet, %+.0f m: %s" % [up, told])
		# The same on the screen.
		var scenery := Scenery.new()
		sim.get_parent().add_child(scenery)
		scenery._draw_hazards([told])
		var mark: MeshInstance3D = scenery._hazards.values()[0]
		var drawn: PackedVector3Array = mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lifted := SKY + Vector3(0, 0.08, 0)
		t.check(((drawn[0] + drawn[1]) / 2).distance_to(lifted) < 0.01 and ((drawn[-1] + drawn[-2]) / 2).distance_to(lifted + way.normalized() * 30.0) < 0.01 and is_equal_approx(drawn[0].distance_to(drawn[1]), 1.4) and mark.global_transform.is_equal_approx(Transform3D.IDENTITY), "drawn from its feet on, %+.0f m" % up)
		scenery.queue_free()
		# Whoever stands on it anywhere is struck, whoever stands well over or under it is not.
		for metres: float in [3.0, 6.0, 9.0]:
			for off: float in [0.0, 3.0, -3.0]:
				_again(sim, Vector3(0, up, -10))
				Threats.start_aim(sim, body, hero)
				sim.actors[2].position = SKY + way * metres + Vector3(0.5, off, 0)
				t.check(_fired(sim)[0] == [2 if off == 0.0 else 1], "%+.0f m, %.0f along the strip and %+.0f over it" % [up, metres, off])
	_done(sim)
	sim = await _post(Combat.OLD)
	Threats.start_aim(sim, sim.actors[OTHER], sim.actors[1])
	t.check(not sim.snapshot(false, 1)["mission"]["hazards"][0].has("climb") and sim.hazards[0]["length"] == 30.0 and not sim.hazards[0].has("flies"), "the old way tells what it told")
	_done(sim)
	t.groups_done += 1


## Down the stairs of the tower: the arrow goes on over the floor behind the one it was meant for, and so does the strip.
func _downstairs() -> void:
	var sim := await _post()
	var hero: Actor = sim.actors[1]
	var other: Actor = sim.actors[2]
	var top := Vector3(Map.STAIRS_TO + 0.3, Map.height_at(Map.STAIRS_TO + 0.3, 0), 0)
	for metres: float in [2.0, 6.0]:
		var body := _again(sim, FAR)
		body.position = top
		hero.position = Vector3(top.x - 12.0, 0, 0)
		Threats.start_aim(sim, body, hero)
		var told: Dictionary = sim.snapshot(false, 1)["mission"]["hazards"][0]
		var line := Scenery.strip(told["from"], Vector3(told["dir"].x, told["climb"], told["dir"].z).normalized(), told["length"])
		hero.position = FREE + Vector3(0, 0, 30)
		other.position = Vector3(top.x - 12.0 - metres, 0, 0)
		var red := false
		for point: Vector3 in line:
			t.check(point.y >= Map.height_at(point.x, point.z), "never under the floor")
			red = red or point.distance_to(other.position) < 0.5
		var out := _fired(sim)
		t.check(red == (metres == 2.0) and out[0] == ([2] if red else []), "%.0f m behind: red %s, struck %s" % [metres, red, out[0]])
	_done(sim)
	t.groups_done += 1


## Walls and a wall of wind.
func _stopped() -> void:
	var sim := await _post()
	var hero: Actor = sim.actors[1]
	var across := {"at": SKY + Vector3(0, 0, -4), "dir": Vector3(1, 0, 0)}
	for late: bool in [false, true]: # it may rise when the arrow is already fixed
		var body := _again(sim, Vector3(0, 0, -10))
		if not late:
			Grimoire._hold(sim, hero, "wind_wall", 3, [], across)
		Threats.start_aim(sim, body, hero)
		if late:
			sim.tick = int(sim.hazards[0]["until"]) - 3
			Grimoire._hold(sim, hero, "wind_wall", 3, [], across)
			Threats.advance(sim)
		t.check(absf(sim.snapshot(false, 1)["mission"]["hazards"][0]["length"] - 4.0) < 0.01, "the strip ends in the wind")
		var out := _fired(sim)
		t.check(out[0].is_empty() and hero.hp == hero.max_hp and _of(out[1], "grim_guard").size() == 1 and absf(_of(out[1], "arrow")[0]["data"]["to"].z + 4.0) < 0.01, "the wind has the arrow, once: %s" % [out[1]])
		body = _again(sim, Vector3(0, 0, -10))
		Grimoire._hold(sim, hero, "wind_wall", 3, [], across)
		sim.actors[2].position = SKY + Vector3(0, 0, -2)
		Threats.start_aim(sim, body, hero)
		out = _fired(sim)
		t.check(out[0] == [2] and _of(out[1], "grim_guard").is_empty(), "but whoever stands before it is struck")
	# The wind beside the way of the arrow, though it lies between the two: nothing stops it.
	var body := _again(sim, Vector3(0, 0, -10))
	sim.actors[2].position = SKY + Vector3(0.6, 0, -5)
	Grimoire._hold(sim, hero, "wind_wall", 3, [], {"at": across["at"] + Vector3(0.2 + float(Grimoire.G.ALL["wind_wall"]["wall"]) / 2, 0, 0), "dir": across["dir"]})
	Threats.start_aim(sim, body, hero)
	t.check(Grimoire.windswept(sim, body.eye(), sim.actors[2].eye()) and _fired(sim)[0] == [2], "the wind is asked once, on the way")
	# Behind a column nobody is met, however close the arrow passes.
	var column := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.5, 4, 0.2)
	column.add_child(shape)
	column.position = SKY + Vector3(0.45, 1, -4.5)
	column.collision_layer = C.LAYER_WORLD
	sim.get_parent().add_child(column)
	await t.physics_frame
	await t.physics_frame
	for behind: bool in [true, false]:
		body = _again(sim, Vector3(0, 0, -10))
		sim.actors[2].position = SKY + Vector3(0.5, 0, -5 if behind else -4)
		Threats.start_aim(sim, body, hero)
		t.check(_fired(sim)[0] == [1 if behind else 2], "beside a column, behind it: %s" % behind)
	column.free()
	# The shut gate.
	var gate := Vector3(5.5, 0, -10.7)
	body = _again(sim, Vector3.ZERO)
	body.position = gate
	hero.position = gate + Vector3(0, 0, 5)
	Threats.start_aim(sim, body, hero)
	var length: float = sim.hazards[0]["length"]
	var out := _fired(sim)
	t.check(length < 3.0 and out[0].is_empty() and hero.hp == hero.max_hp, "a wall stops the strip and the arrow: %.1f" % length)
	_done(sim)
	t.groups_done += 1


## A raised skeleton with a bow against the guard.
func _bones() -> void:
	for mode: String in [Combat.NEW, Combat.OLD]:
		var sim := await _post(mode)
		var guard: Actor = sim.actors[GUARD]
		var other: Actor = sim.actors[OTHER]
		var bones: Actor = Following.make(sim, sim.actors[1], "skeleton", "")
		sim.minds.clear()
		var mind: RefCounted = sim.Hound.new()
		var ready := func(there: Vector3, beside: Vector3) -> void:
			_again(sim, FAR)
			bones.position = SKY
			bones.attack_ready_at = 0
			bones.ailments.clear()
			for foe: Actor in [guard, other]:
				foe.max_hp = 999
				foe.hp = 999
				foe.prone = false
			guard.position = SKY + there
			other.position = SKY + beside
		var shot := func(prey: Actor) -> Array:
			_dice(sim, [15, 3, 15, 3])
			sim.take_events()
			mind._close(sim, bones, prey, sim.tick)
			var events := sim.take_events()
			return [_of(events, "attack").map(func(event: Dictionary) -> int: return event["data"]["target"]), events]
		var new := mode == Combat.NEW
		ready.call(Vector3(0, 0, -20), Vector3(5, 0, -10))
		var out: Array = shot.call(guard)
		t.check(out[0] == [GUARD] and _of(out[1], "shot").size() == 1 and _of(out[1], "attack")[0]["data"]["weapon"] == "Короткий лук", "%s: the skeleton shoots: %s" % [mode, out[0]])
		# The wind of number 14.
		Grimoire._hold(sim, sim.actors[1], "wind_wall", 3, [], {"at": SKY + Vector3(0, 0, -4), "dir": Vector3(1, 0, 0)})
		bones.attack_ready_at = 0
		out = shot.call(guard)
		if new: # it knows better; an arrow let go all the same is lost
			t.check(out[0].is_empty() and _of(out[1], "shot").is_empty() and bones.attack_ready_at == 0, "new: the skeleton sees the wind and keeps its arrow")
			_dice(sim, [15, 3, 15, 3])
			mind._blow(sim, bones, guard, true)
			var events := sim.take_events()
			out = [_of(events, "attack"), events]
		t.check(out[0] == ([] if new else [GUARD]) and _of(out[1], "grim_guard").size() == int(new) and (not new or absf(_of(out[1], "shot")[0]["data"]["to"].z + 4.0) < 0.01), "%s: through a wall of wind: %s" % [mode, out[1]])
		t.check(bones.attack_ready_at > sim.tick, "%s: the shot is spent" % mode)
		# Another foe in the way takes it, one over it does not.
		for case: Array in [[Vector3(0, 0, -10), OTHER], [Vector3(0.6, 0, -10), GUARD], [Vector3(0, 3, -10), GUARD]]:
			ready.call(Vector3(0, 0, -20), case[0])
			out = shot.call(guard)
			t.check(out[0] == [case[1] if new else GUARD], "%s: with another foe at %s: %s" % [mode, case[0], out[0]])
		ready.call(Vector3(0, 0, -10), Vector3(5, 0, -10))
		Grimoire._hold(sim, sim.actors[1], "wind_wall", 3, [], {"at": SKY + Vector3(0, 0, -12), "dir": Vector3(1, 0, 0)})
		out = shot.call(guard)
		t.check(out[0] == [GUARD] and _of(out[1], "grim_guard").is_empty(), "%s: a wind behind the prey is nothing to it" % mode)
		ready.call(Vector3(0, -7, -10), Vector3(0, 0, -10))
		t.check(shot.call(guard)[0] == [GUARD], "%s: down at the prey" % mode)
		ready.call(Vector3(0, 0, -10), Vector3(5, 0, -10))
		guard.prone = true
		t.check(shot.call(guard)[0] == [GUARD], "%s: at a lying one" % mode)
		_done(sim)
	t.groups_done += 1
