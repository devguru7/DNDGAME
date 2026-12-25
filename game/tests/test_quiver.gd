extends "res://tests/test_heroes.gd"
## The new way of fighting: twenty arrows and what becomes of them. As many lie on the floor as was promised, always where
## somebody can go, and whoever shoots gathers them by walking past, for nothing. The old way leaves none.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Items := preload("res://core/items.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Stocks := preload("res://core/stocks.gd")
const Path := preload("res://core/flight.gd")
const Gear := preload("res://sim/gear.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Quiver := preload("res://sim/quiver.gd")
const Save := preload("res://sim/save.gd")
const GUARD := 100
const CORNER := Vector3(-10, 0, -8)


func run(tree: SceneTree) -> void:
	t = tree
	await _anywhere()
	for kind: String in ["rogue", "ranger"]:
		await _twenty(kind)
		await _empty(kind)
	await _hands()
	await _kept()
	await _many()
	await _old()


func _fight(classes: Array, combat := Combat.NEW, scene := "yard") -> Match:
	var sim: Match = await _party(classes, scene)
	sim.combat = combat
	sim.tick = 1000
	sim.things.clear()
	for hero: Actor in sim._heroes():
		hero.refill(combat)
	for id: int in sim.actors:
		if id >= GUARD:
			_put(sim, id, CORNER)
	return sim


func _lying(sim: Match) -> int:
	return Quiver.heaps(sim).reduce(func(sum: int, heap: Dictionary) -> int: return sum + heap["n"], 0)


func _shoot(sim: Match, id: int, at: Vector3, more := {}) -> String:
	var hero: Actor = sim.actors[id]
	t.rest(hero)
	hero.face_towards(at)
	return sim.command(id, "attack", {"target": 0, "aim": at, "moment": sim.tick}.merged(more, true))


## Shots from everywhere to everywhere: over the walls, into the sea, into the sky, off the gallery. Wherever one ends, there is
## a way there on foot, and whoever has come has it.
func _anywhere() -> void:
	var sim := await _fight(["rogue"])
	sim.arena.set_door(true)
	var hero: Actor = sim.actors[1]
	var space := sim.get_world_3d().direct_space_state
	var map := sim.get_world_3d().navigation_map
	await t.physics_frame
	await t.physics_frame
	var dice := RandomNumberGenerator.new()
	dice.seed = 285
	var tried := 0
	var over := 0 # ended where nobody can stand
	while tried < 240:
		var from := Vector3(dice.randf_range(-26, 44), 0, dice.randf_range(-13.5, 13))
		from.y = Map.height_at(from.x, from.z)
		if not Map.walkable(from.x, from.z) or not Landing.room(space, from, C.ACTOR_RADIUS, [], C.LAYER_WORLD):
			continue
		tried += 1
		var eye := from + Vector3(0, 1.5, 0)
		var dir := Vector3(0, 0, -1).rotated(Vector3.RIGHT, dice.randf_range(-0.5, 0.35)).rotated(Vector3.UP, dice.randf() * TAU)
		var to: Vector3 = Path.course(space, eye, dir, 24.0, 96.0, [], "rogue")["to"]
		var at := Quiver.rests(space, eye, to)
		over += int(not Map.walkable(to.x, to.z))
		var way := NavigationServer3D.map_get_path(map, Map.PIER_SPAWN, at, true)
		var ends: Vector3 = way[-1] if not way.is_empty() else Vector3.INF
		t.check(Map.walkable(at.x, at.z) and is_equal_approx(at.y, Map.height_at(at.x, at.z)) and Reach.near(ends, at, 0.0, Hand.ARROW_NEAR), "from %s to %s: lies at %s, one gets to %s" % [from, to, at, ends])
		hero.arrows = 0
		hero.position = ends
		Gear.add(sim, "arrows", 0, at)
		Quiver.step(sim)
		t.check(hero.arrows == 1 and sim.things.is_empty(), "from %s to %s: taken at %s" % [from, to, at])
	t.check(over > 40, "many of them flew off the map: %d" % over)
	# By name: over the low wall into the sea, and off the gallery.
	for case: Array in [[Vector3(0, 0, 6), Vector3(0, 6, 40), "the sea"], [Vector3(-24, 0, 0), Vector3(-60, 4, 0), "the pier"], [Map.ring_point(90.0), Map.ring_point(90.0, 60.0) + Vector3(0, 3, 0), "the gallery"]]:
		_put(sim, 1, case[0])
		hero.arrows = 2
		t.check(_shoot(sim, 1, case[1]) == "" and hero.arrows == 1 and _lying(sim) == 1, "%s takes nothing" % case[2])
		var lies: Vector3 = Quiver.heaps(sim)[0]["at"]
		t.check(absf(lies.y - hero.position.y) < 0.1 and Reach.flat(lies, case[1]) < Reach.flat(hero.position, case[1]), "%s: at the edge, %s" % [case[2], lies])
		sim.things.clear()
	# A wall of wind only stops it.
	_put(sim, 1, FREE)
	Grimoire._hold(sim, hero, "wind_wall", 3, [], {"at": Vector3(4, 0, 6), "dir": Vector3(0, 0, 1)})
	hero.arrows = 2
	_shoot(sim, 1, Vector3(9, 1.5, 6))
	t.check(_lying(sim) == 1 and absf(Quiver.heaps(sim)[0]["at"].x - 4.0) < 0.3, "the wind drops it at its foot: %s" % [Quiver.heaps(sim)])
	_done(sim)
	t.groups_done += 1


## A whole quiver at a wall, another one at the guard; then a walk past them.
func _twenty(kind: String) -> void:
	var sim := await _fight([kind])
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	guard.max_hp = 99999
	guard.hp = 99999
	var full: int = Stocks.full(kind, "arrows", Combat.NEW)
	t.check(full == 20 and hero.arrows == 20, "%s: twenty arrows" % kind)
	var wall := Vector3(-3, 1.0, 9.0)
	_put(sim, 1, Vector3(-3, 0, 3))
	for i in full:
		t.check(_shoot(sim, 1, wall + Vector3(i * 0.3, 0, 0)) == "", "%s: shot %d" % [kind, i])
	t.check(hero.arrows == 0 and _lying(sim) == 20 and Quiver.heaps(sim).size() < 8, "%s: all twenty lie by the wall, in %d heaps" % [kind, Quiver.heaps(sim).size()])
	t.check(Quiver.heaps(sim).all(func(heap: Dictionary) -> bool: return heap["at"].z > 8.0 and heap["at"].z < 9.0), "%s: at its foot" % kind)
	t.rest(hero)
	sim.take_events()
	var clocks := [hero.attack_ready_at, hero.bonus_ready_at, hero.reaction_ready_at, hero.hands_at, hero.fresh_at]
	hero.position = Vector3(-4.5, 0, 8.2)
	for i in 90:
		sim.set_input(1, Vector2(1, 0), -PI / 2, false)
		sim.step()
	var gathered := _of(sim.take_events(), "gathered")
	t.check(hero.arrows == 20 and _lying(sim) == 0 and not gathered.is_empty() and gathered[0]["only"] == [1], "%s: gathered on the way: %d, left %d" % [kind, hero.arrows, _lying(sim)])
	t.check(clocks == [hero.attack_ready_at, hero.bonus_ready_at, hero.reaction_ready_at, hero.hands_at, hero.fresh_at], "%s: for nothing" % kind)
	# Every second of those that have struck is whole, at the feet of whoever is struck.
	hero.weapon = "bow" # a rogue has taken the sword with the last arrow
	_put(sim, 1, Vector3(-3, 0, 3))
	_put(sim, GUARD, Vector3(3, 0, 3))
	var hits := 0
	for i in full:
		_shoot(sim, 1, guard.position + Vector3(0, 1.0, 0))
		var event := _of(sim.take_events(), "attack")
		hits += int(not event.is_empty() and event[0]["data"]["hit"])
		t.check(_lying(sim) == ceili((i + 1) / 2.0), "%s: after %d hits %d lie there" % [kind, i + 1, _lying(sim)])
	t.check(hits == 20 and hero.arrows == 0 and Reach.flat(Quiver.heaps(sim)[0]["at"], guard.position) < 0.5, "%s: twenty hits, ten arrows back at its feet" % kind)
	_done(sim)
	t.groups_done += 1


## Nothing to shoot with: the blade for whoever is at hand, a refusal for nothing for everybody else.
func _empty(kind: String) -> void:
	var sim := await _fight([kind])
	var hero: Actor = _put(sim, 1, FREE)
	var guard: Actor = _put(sim, GUARD, FREE + Vector3(6, 0, 0))
	guard.max_hp = 99999
	guard.hp = 99999
	hero.arrows = 1
	var at := guard.position + Vector3(0, 1, 0)
	t.check(not sim.Flight.foretells(sim, hero).is_empty() and _shoot(sim, 1, at, {"target": GUARD}) == "" and hero.arrows == 0, "%s: the last one" % kind)
	sim.things.clear()
	sim.step()
	t.rest(hero)
	sim.take_events()
	t.check(sim.Flight.foretells(sim, hero).is_empty(), "%s: no shot is promised any more" % kind)
	var before := sim.dice.save_state()
	t.check(_shoot(sim, 1, at, {"target": GUARD}) == Quiver.EMPTY, "%s: told what to do" % kind)
	t.check(sim.Tempo.button_left(sim, hero) == 0 and sim.take_events().is_empty() and sim.dice.save_state() == before, "%s: the refusal costs nothing" % kind)
	_put(sim, GUARD, FREE + Vector3(1.4, 0, 0))
	sim.step()
	t.rest(hero)
	sim.take_events()
	var said := _shoot(sim, 1, at, {"target": GUARD})
	t.check(said == "", "%s: somebody at hand: %s" % [kind, said])
	var blow := _of(sim.take_events(), "attack")
	t.check(blow.size() >= 1 and blow[0]["data"]["weapon"] in [Arms.ALL["shortsword"]["name"], Arms.ALL["scimitar"]["name"]], "%s: is struck with the blade: %s" % [kind, blow])
	if kind == "rogue":
		t.check(hero.weapon == "sword" and sim.command(1, "skill", {"n": 1}) == "Стрелы кончились" and hero.weapon == "sword", "no bow without arrows")
		Gear.add(sim, "arrows", 0, hero.position, 3)
		sim.step()
		t.rest(hero)
		t.check(hero.arrows == 3 and hero.weapon == "sword" and sim.command(1, "skill", {"n": 1}) == "" and hero.weapon == "bow", "found some: the bow comes back when asked for, not in the middle of a fight")
	_done(sim)
	t.groups_done += 1


## Who may take a heap, and that nobody takes it twice.
func _hands() -> void:
	var sim := await _fight(["rogue", "ranger", "fighter"])
	var rogue: Actor = _put(sim, 1, FREE + Vector3(-1.0, 0, 0))
	var ranger: Actor = _put(sim, 2, FREE + Vector3(0.8, 0, 0))
	var fighter: Actor = _put(sim, 3, FREE + Vector3(0, 0, 0.5))
	rogue.arrows = 4
	ranger.arrows = 4
	Gear.add(sim, "arrows", 0, FREE, 6)
	sim.step()
	t.check([rogue.arrows, ranger.arrows, fighter.arrows, _lying(sim)] == [4, 10, 0, 0], "the nearest archer has the heap, once; the fighter does not")
	# The one next to him: by the key, and for nothing too; and hands them over.
	_put(sim, 1, CORNER)
	_put(sim, 2, CORNER)
	var heap := Gear.add(sim, "arrows", 0, FREE, 5)
	sim.step()
	t.rest(fighter)
	t.check(_lying(sim) == 5 and sim.command(3, "item", {"do": "take", "id": heap["id"]}) == "" and fighter.arrows == 5 and sim.Tempo.button_left(sim, fighter) == 0, "a friend takes them with the key and keeps the action")
	_put(sim, 1, FREE + Vector3(0.8, 0, 0))
	t.check(sim.command(3, "item", {"do": "give", "id": -2, "to": 1, "n": 5}) == "" and rogue.arrows == 9 and fighter.arrows == 0, "and gives them to the rogue")
	# Laid down for another: they do not jump back.
	t.check(sim.command(1, "item", {"do": "drop", "id": -2, "n": 4}) == "" and rogue.arrows == 5, "laid down")
	_steps(sim, 30)
	t.check(rogue.arrows == 5 and _lying(sim) == 4, "whoever has laid them down leaves them")
	_put(sim, 1, FREE + Vector3(4, 0, 0))
	sim.step()
	_put(sim, 1, FREE + Vector3(0.8, 0, 0))
	sim.step()
	t.check(rogue.arrows == 9 and _lying(sim) == 0, "until having gone away and come back")
	# Not through a wall, not from the floor above, not lying down, not more than the quiver holds.
	for case: String in ["down", "holds", "wall", "full"]:
		sim.things.clear()
		rogue.hp = rogue.max_hp
		rogue.grappling = 0
		rogue.arrows = 5
		_put(sim, 1, FREE)
		var at := FREE
		match case:
			"down":
				rogue.hp = 0
			"holds":
				rogue.grappling = GUARD
			"wall":
				_put(sim, 1, Vector3(-3, 0, -8.6))
				at = Vector3(-3, 0, -9.7)
			"full":
				rogue.arrows = Items.ALL["arrows"]["hold"]
		var had := rogue.arrows
		Gear.add(sim, "arrows", 0, at, 2)
		Quiver.step(sim)
		t.check(rogue.arrows == had and _lying(sim) == 2, "%s: they stay" % case)
	_done(sim)
	t.groups_done += 1


## What lies on the floor and how the last hit has ended go through a file and through the checkpoint.
func _kept() -> void:
	var sim := await _fight(["ranger", "rogue"], Combat.NEW, "mission")
	var hero: Actor = sim.actors[1]
	hero.arrows = 13
	hero.splinters = true
	sim.actors[2].arrows = 20
	sim.things.clear()
	var spots := [Vector3(-20, 0, 1), Vector3(-15, 0, -2)]
	Gear.add(sim, "arrows", 0, spots[0], 3)
	Gear.add(sim, "arrows", 0, spots[1], 4)
	var other := await _fight(["ranger"], Combat.OLD)
	other.load_state(bytes_to_var(var_to_bytes(Save.capture(sim))))
	t.check(other.combat == Combat.NEW and other.actors[1].arrows == 13 and other.actors[1].splinters and Quiver.packed(other) == Quiver.packed(sim) and _lying(other) == 7, "a file keeps every heap")
	_done(other)
	sim.game_master("countdown", {})
	for time in 2:
		sim.things.clear()
		hero.arrows = 0
		hero.splinters = false
		var back := sim.game_master("checkpoint", {})
		t.check(back == "", "back: " + back)
		hero = sim.actors[1]
		t.check(hero.arrows == 13 and hero.splinters and _lying(sim) == 7 and Quiver.heaps(sim).map(func(heap: Dictionary) -> Vector3: return heap["at"]) == spots, "return %d: the quiver and the heaps are as they were" % time)
	# The room: whichever way is chosen last, that many there are, and nothing lies there from before.
	sim.game_master("lobby", {})
	for combat: String in [Combat.OLD, Combat.NEW, Combat.OLD, Combat.NEW]:
		sim.game_master("combat", {"value": combat})
		t.check(sim._heroes().all(func(one: Actor) -> bool: return one.arrows == (20 if combat == Combat.NEW else 100)) and sim.things.is_empty(), "%s: chosen in the room" % combat)
	_done(sim)
	t.groups_done += 1


## Forty heaps, the most there are: what the network pays for them, and the master still has things to give.
func _many() -> void:
	var sim := await _fight(["rogue", "fighter"])
	var none := var_to_bytes(sim.snapshot(false, 1)).size()
	for i in 60:
		_put(sim, 1, Vector3(-11 + (i % 12) * 2.0, 0, -7.5 + (i / 12) * 3.6))
		var hero: Actor = sim.actors[1]
		Quiver.lands(sim, hero, hero.eye(), hero.position + Vector3(0, 0.1, 0), null)
	_put(sim, 1, Map.PIER_SPAWN)
	t.check(Quiver.heaps(sim).size() == Hand.ARROW_HEAPS and _lying(sim) == 60, "no more heaps than %d, and no arrow is lost: %d" % [Hand.ARROW_HEAPS, _lying(sim)])
	var snap := sim.snapshot(false, 1)
	var grown := var_to_bytes(snap).size() - none
	print("forty heaps of arrows: %d bytes more in a snapshot of %d" % [grown, none])
	t.check(grown <= 1024, "forty heaps are %d bytes" % grown)
	var seen := Quiver.unpacked(bytes_to_var(var_to_bytes(snap)))
	t.check(seen.size() == 40 and snap["ground"].is_empty(), "they go apart from the other things")
	for i in 40:
		var heap: Dictionary = Quiver.heaps(sim)[i]
		t.check([seen[i]["id"], seen[i]["n"], seen[i]["at"], seen[i]["kind"]] == [heap["id"], heap["n"], heap["at"], "arrows"], "heap %d is the same on the screen" % i)
	for i in Gear.LIMIT:
		t.check(sim.game_master("grant", {"what": "luckstone", "seat": 0, "at": FREE}) == "", "the master lays thing %d" % i)
	t.check(sim.game_master("grant", {"what": "luckstone", "seat": 0, "at": FREE}) != "", "and no more than before")
	_done(sim)
	t.groups_done += 1


## The way the owner knows: a hundred, nothing on the floor, and what is laid there waits for the key.
func _old() -> void:
	var sim := await _fight(["rogue"], Combat.OLD)
	var hero: Actor = _put(sim, 1, FREE)
	t.check(hero.arrows == 100 and _shoot(sim, 1, Vector3(0, 1, 9)) == "" and hero.arrows == 99 and sim.things.is_empty(), "a shot leaves nothing")
	Gear.add(sim, "arrows", 0, hero.position, 3)
	_steps(sim, 5)
	t.check(hero.arrows == 99 and sim.snapshot(false, 1)["ground"].size() == 1 and not sim.snapshot(false, 1).has("strewn"), "and is not gathered by itself")
	t.rest(hero)
	t.check(sim.command(1, "item", {"do": "take", "id": sim.things.keys()[0]}) == "" and hero.arrows == 102 and hero.attack_ready_at > sim.tick, "the key takes them, and the hands are busy for a moment")
	hero.arrows = 0
	sim.step()
	t.check(hero.weapon == "bow" and _shoot(sim, 1, Vector3(0, 1, 9)) != "", "an empty quiver changes nothing in the hand")
	_done(sim)
	t.groups_done += 1
