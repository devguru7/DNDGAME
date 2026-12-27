extends "res://tests/test_grimoire.gd"
## A hero who strikes by the dice in the new way (sim/throw.gd): a click beside the foe will do, the player is told the face it takes and
## that very face decides, advantage and cover are in it, a round has as many blows as by hand, an arrow lies on the floor, and a blow after
## somebody who leaves is a throw too.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const HandView := preload("res://view/hand_view.gd")
const Quiver := preload("res://sim/quiver.gd")
const Tempo := preload("res://sim/tempo.gd")
const Throw := preload("res://sim/throw.gd")

const STRIKERS := {"fighter": 1.4, "barbarian": 1.4, "rogue": 6.0, "monk": 1.4, "wizard": 6.0, "druid": 6.0, "paladin": 1.4, "ranger": 6.0, "sorcerer": 6.0, "warlock": 6.0}


func run(tree: SceneTree) -> void:
	t = tree
	_chances()
	await _promised()
	await _beside()
	await _tempo()
	await _arrow()
	await _after()


func _chances() -> void:
	for face in range(2, 21):
		for tilt: int in [-1, 0, 1]:
			var hits := 0
			for one in range(1, 21):
				for other in range(1, 21):
					hits += int((one if tilt == 0 else maxi(one, other) if tilt > 0 else mini(one, other)) >= face)
			t.check(is_equal_approx(HandView.chance(face, tilt), hits / 400.0), "%d and more, %d: %.3f" % [face, tilt, HandView.chance(face, tilt)])
	t.groups_done += 1


func _ready_for(cls: String, distance: float) -> Match:
	var sim := await _with(cls, [], distance)
	sim.combat = Combat.NEW
	sim.brains.clear()
	sim.actors[HERO].weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(cls, sim.actors[HERO].weapon)
	sim.actors[HERO].arrows = 20
	sim.command(HERO, "ways", {"sort": "all", "way": "dice"})
	return sim


func _throws(sim: Match, more := {}) -> Array:
	var hero: Actor = sim.actors[HERO]
	var foe: Actor = sim.actors[GUARD]
	t.rest(hero)
	hero.beams = {}
	hero.arrows = maxi(hero.arrows, 5)
	foe.hp = foe.max_hp
	hero.face_towards(foe.position)
	sim.take_events()
	var why := sim.command(HERO, "attack", {"target": GUARD, "aim": foe.eye(), "stroke": "thrust"}.merged(more, true))
	return [why, _of(sim.events, "attack")]


## For every class: the face it takes is the face that decides, one less does not hit; so with advantage and disadvantage.
func _promised() -> void:
	for cls: String in STRIKERS:
		var sim := await _ready_for(cls, STRIKERS[cls])
		var foe: Actor = sim.actors[GUARD]
		for state: String in ["", "shaken", "sapped"]:
			for step: int in [0, -1]:
				_again(sim, STRIKERS[cls])
				foe.shaken_until = sim.tick + 500 if state == "shaken" else 0
				sim.actors[HERO].sapped_until = sim.tick + 500 if state == "sapped" else 0
				sim.actors[HERO].vex_until = 0
				foe.prone = false
				var told: Array = sim.snapshot(false, HERO)["faces"].get(GUARD, [])
				t.check(told.size() == 3 and told[1] == {"": 0, "shaken": 1, "sapped": -1}[state], "%s, '%s': told: %s" % [cls, state, told])
				sim.dice._queue.clear()
				sim.dice.script_faces([told[0] + step, told[0] + step] if state != "" else [told[0] + step])
				var done := _throws(sim)
				var blow: Dictionary = done[1][0]["data"] if not done[1].is_empty() else {}
				t.check(done[0] == "" and blow.get("face", 0) == told[0] + step and blow["hit"] == (step == 0) and not blow.has("clean") and not blow.has("hide"), "%s, '%s', %d: %s %s" % [cls, state, told[0] + step, done[0], blow])
				sim.dice._queue.clear()
		_done(sim)
	t.groups_done += 1


func _beside() -> void:
	for cls: String in ["fighter", "wizard"]:
		var sim := await _ready_for(cls, STRIKERS[cls])
		var foe: Actor = sim.actors[GUARD]
		var aside: Vector3 = (foe.position - sim.actors[HERO].position).normalized().cross(Vector3.UP)
		for case: Array in [[1.0, true], [3.0, false]]:
			_again(sim, STRIKERS[cls])
			var done := _throws(sim, {"target": 0, "aim": foe.position + aside * (foe.radius + case[0]) + Vector3(0, 1, 0)})
			t.check(done[1].is_empty() != case[1], "%s: a click %.0f m beside the foe is %s" % [cls, case[0], "for him" if case[1] else "for nobody"])
		_again(sim, STRIKERS[cls])
		foe.hidden = 5
		t.check(Throw.near(sim, sim.actors[HERO], foe.position) == null and sim.snapshot(false, HERO)["faces"].is_empty(), "%s: nobody is told of whom he does not see" % cls)
		sim.command(HERO, "ways", {"sort": "all", "way": "hands"})
		t.check(sim.snapshot(false, HERO)["faces"].is_empty(), "by hand there are no faces")
		_done(sim)
	t.groups_done += 1


## Neither way is quicker: the same clocks after the blow.
func _tempo() -> void:
	for cls: String in STRIKERS:
		var clocks := []
		for way: String in ["dice", "hands"]:
			var sim := await _ready_for(cls, STRIKERS[cls])
			sim.command(HERO, "ways", {"sort": "all", "way": way})
			_throws(sim)
			var hero: Actor = sim.actors[HERO]
			clocks.append([Tempo.main_left(sim, hero), Tempo.button_left(sim, hero), hero.blows, hero.arrows])
			_done(sim)
		t.check(clocks[0] == clocks[1], "%s: %s" % [cls, clocks])
	t.groups_done += 1


func _arrow() -> void:
	var places := []
	for way: String in ["dice", "hands"]:
		var sim := await _ready_for("ranger", 6.0)
		sim.command(HERO, "ways", {"sort": "all", "way": way})
		sim.actors[HERO].splinters = false # this one does not break
		sim.dice.script_faces([20])
		_throws(sim)
		places.append(Quiver.heaps(sim).map(func(pile: Dictionary) -> Array: return [pile["n"], pile["at"]]))
		_done(sim)
	t.check(places[0].size() == 1 and places[0] == places[1], "the arrow lies where one shot by hand would: %s" % [places])
	var sim := await _ready_for("ranger", 6.0)
	sim.dice.script_faces([2])
	_throws(sim)
	t.check(Quiver.heaps(sim).size() == 1, "and so does one that has missed")
	_done(sim)
	t.groups_done += 1


## A foe leaves the reach: by hand the blow after him is certain, by the dice it is thrown.
func _after() -> void:
	var sim := await _ready_for("fighter", 1.4)
	for way: String in ["dice", "hands"]:
		_again(sim, 1.4)
		sim.command(HERO, "ways", {"sort": "attack", "way": way})
		var hero: Actor = sim.actors[HERO]
		sim.take_events()
		sim.Blows.strike(sim, hero, sim.actors[GUARD], "Меч", 1, 8, 3, false, {"near": true, "reaction": true, "arm": "longsword", "type": "slashing"})
		var blow: Dictionary = _of(sim.events, "attack")[0]["data"]
		t.check(blow.has("face") == (way == "dice") and blow.has("chance") == (way == "hands"), "after him, %s: %s" % [way, blow])
	_done(sim)
	t.groups_done += 1
