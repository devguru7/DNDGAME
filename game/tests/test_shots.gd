extends "res://tests/test_heroes.gd"
## Everything a hero sends flying goes one way: from the eyes, straight, to the first wall or to what it
## was sent at. Whoever looses it, the path is told the same and only one thing is struck.

const Shots := preload("res://sim/shots.gd")
const Strikes := preload("res://sim/strikes.gd")

const GUARD := 100
const OUTSIDE := Vector3(5.5, 0, -10.7) # the wicket is shut between these two
const INSIDE := Vector3(5.5, 0, -7.0)
## class, what is pressed, what is told as it flies
const LOOSED := [
	["wizard", "attack", "bolt"], ["druid", "attack", "wisp"], ["rogue", "attack", "shot"], ["ranger", "attack", "shot"],
	["sorcerer", "attack", "burst"], ["warlock", "attack", "ray"], ["barbarian", "throw", "hatchet"], ["monk", "throw", "dagger"],
	["wizard", "fire_bolt", "dart"], ["druid", "spray", "dart"], ["wizard", "sickness", "dart"],
]


func run(tree: SceneTree) -> void:
	t = tree
	await _meeting()
	await _one_way()
	await _whose_hand()


func _loose(sim: Match, mark: Dictionary, faces: Array) -> Array:
	_dice(sim, faces)
	sim.take_events()
	var hit := Shots.loose(sim, sim.actors[1], mark, Shots.of("fire_bolt", "bolt"))
	return [hit, faces.size() - sim.dice.queued(), sim.take_events()]


func _meeting() -> void:
	var sim: Match = await _party(["wizard"])
	var wizard := _put(sim, 1, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(6, 0, 0))
	var far := FREE + Vector3(0, 1.5, 3)
	var brace: Vector3 = Map.BRACES["wicket"]["point"]
	t.check(Shots.point(sim, Shots.mark(guard, true, "wicket", far)) == C.ROPE_POINT and Shots.point(sim, Shots.mark(guard, false, "wicket", far)) == brace \
			and Shots.point(sim, Shots.mark(guard, false, "", far)) == guard.eye() and Shots.point(sim, Shots.mark(null, false, "", far)) == far, "the rope, a brace, a foe, the point looked at")
	t.check(is_equal_approx(Shots.distance(sim, wizard, Shots.mark(guard, false, "", far)), wizard.eye().distance_to(guard.eye())), "metres are from eye to eye")
	# A foe, hit and missed.
	var told := _loose(sim, Shots.mark(guard, false, "", far), [15, 4, 5])
	t.check(told[0] and told[1] == 3 and guard.hp == guard.max_hp - 9 and _of(told[2], "attack").size() == 1, "a foe is hit: 2d10")
	var flight: Dictionary = _of(told[2], "bolt")[0]["data"]
	t.check(flight["from"] == wizard.eye() and flight["to"] == guard.eye() and flight["actor"] == 1, "from the eyes to the eyes")
	told = _loose(sim, Shots.mark(guard, false, "", far), [2, 4, 5])
	t.check(not told[0] and told[1] == 1 and _of(told[2], "attack").size() == 1 and _of(told[2], "wall").is_empty(), "a miss is a miss")
	# The air, then whoever has fallen meanwhile.
	told = _loose(sim, Shots.mark(null, false, "", far), [15])
	t.check(not told[0] and told[1] == 0 and told[2].size() == 1 and _of(told[2], "bolt")[0]["data"]["to"] == far, "nothing there: it flies, no die is thrown")
	guard.captured = true
	told = _loose(sim, Shots.mark(guard, false, "", far), [15])
	t.check(not told[0] and told[1] == 0 and _of(told[2], "attack").is_empty(), "who no longer fights is not struck")
	guard.captured = false
	# Things, by the key of the weapon.
	_put(sim, 1, Vector3(C.ROPE_POINT.x + 3.0, 0, C.ROPE_POINT.z))
	told = _loose(sim, Shots.mark(null, true, "", far), [15, 1, 1])
	t.check(not told[0] and sim.rope_hp == C.ROPE_HP - 2 and _of(told[2], "attack")[0]["data"]["target"] == "rope", "the rope: %d" % sim.rope_hp)
	_put(sim, 1, INSIDE)
	var was: int = sim.mission.braces["wicket"]
	told = _loose(sim, Shots.mark(null, false, "wicket", far), [19, 1, 1])
	t.check(not told[0] and sim.mission.braces["wicket"] == was - 2 and _of(told[2], "attack")[0]["data"]["brace"] == "wicket", "a brace")
	# And a wall before it.
	_put(sim, 1, OUTSIDE)
	told = _loose(sim, Shots.mark(null, false, "wicket", far), [19, 1, 1])
	var stopped: Dictionary = _of(told[2], "bolt")[0]["data"]
	t.check(not told[0] and told[1] == 0 and sim.mission.braces["wicket"] == was - 2 and _of(told[2], "wall")[0]["data"]["at"] == stopped["to"] and stopped["to"] != brace, "the gate stops it")
	_done(sim)
	t.groups_done += 1


## The same foe in the open and behind the shut gate, for everybody who shoots.
func _one_way() -> void:
	for party: Array in [["wizard", "druid", "rogue", "ranger"], ["sorcerer", "warlock", "barbarian", "monk"]]:
		var sim: Match = await _party(party)
		var guard: Actor = sim.actors[GUARD]
		for row: Array in LOOSED:
			if row[0] not in party:
				continue
			var id: int = party.find(row[0]) + 1
			var hero: Actor = sim.actors[id]
			for shut: bool in [false, true]:
				for other in party.size():
					_put(sim, other + 1, FREE + Vector3(-12, 0, 3.0 * other))
				_put(sim, id, OUTSIDE if shut else FREE)
				_put(sim, GUARD, INSIDE if shut else FREE + Vector3(4, 0, 0), hero.position)
				hero.face_towards(guard.position)
				_ready_again(hero)
				hero.beams = {}
				hero.weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(hero.kind, hero.weapon)
				guard.hp = guard.max_hp
				_dice(sim, [15, 4, 4, 4, 4, 4, 4, 4, 4])
				sim.take_events()
				var eye := guard.eye() # a beam may push him away
				var said := ""
				match row[1]:
					"attack":
						said = sim.command(id, "attack", {"target": GUARD})
					"throw":
						said = _skill(sim, id, 4, GUARD)
					_:
						said = sim.Kindred._do(sim, hero, row[1], guard, guard.eye())
				var seen := sim.take_events()
				var flown := _of(seen, row[2])
				var walls := _of(seen, "wall")
				var name := "%s %s, %s" % [row[0], row[1], "gate shut" if shut else "in the open"]
				t.check(said == "" and flown.size() == 1 and flown[0]["data"]["from"] == hero.eye(), "%s: one flight from the eyes: '%s'" % [name, said])
				if shut:
					t.check(walls.size() == 1 and walls[0]["data"]["at"] == flown[0]["data"]["to"] and _of(seen, "attack").is_empty() and guard.hp == guard.max_hp, "%s: it ends in the wall and touches nobody" % name)
				else:
					t.check(walls.is_empty() and flown[0]["data"]["to"] == eye and _of(seen, "attack").size() == 1 and guard.hp < guard.max_hp, "%s: it reaches the foe" % name)
		_done(sim)
	t.groups_done += 1


## The left button is a hero's; the master's hand in a body winds up instead, and nothing lands at once.
func _whose_hand() -> void:
	var sim: Match = await _party(["fighter"])
	var fighter := _put(sim, 1, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
	fighter.face_towards(guard.position)
	sim.gm_body = GUARD
	t.check(sim.command(GUARD, "attack", {}) == "" and guard.windup_until > sim.tick and guard.windup_target == 1 and _of(sim.take_events(), "attack").is_empty(), "the guard raises his axe first")
	_dice(sim, [15, 5])
	t.check(Strikes.swing(sim, fighter, {"target": GUARD}) == "" and guard.hp == guard.max_hp - 9 and _of(sim.take_events(), "attack").size() == 1, "a hero strikes at once")
	t.check(fighter.attack_ready_at == sim.tick + C.SWORD_INTERVAL and Strikes.swing(sim, fighter, {"target": GUARD}) != "", "and has to recover")
	_done(sim)
	t.groups_done += 1
