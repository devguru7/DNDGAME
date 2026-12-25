extends "res://tests/test_heroes.gd"
## The new way of fighting, what a foe knows of the heroes. Its eyes look to one side, its ears all around but not far; whoever is only
## heard is looked for, not struck at. Every border is asked from both sides, and hiding asks the same question as the foe.
## In the old way everybody sees all around, as before.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Ailments := preload("res://sim/ailments.gd")
const Brain := preload("res://sim/brain.gd")
const Save := preload("res://sim/save.gd")
const Senses := preload("res://sim/senses.gd")
const Situations := preload("res://sim/situations.gd")

const GUARD := 100
const POST := Vector3(8, 0, 6) # with its back to the whole free side of the yard
const LOOK := Vector3(20, 0, 6)


func run(tree: SceneTree) -> void:
	t = tree
	await _eyes()
	await _noises()
	await _heard()
	await _from_behind()
	await _remembers()
	await _wounded()
	await _cries()
	await _light()
	await _unseen()
	await _errands()
	await _by_the_master()
	await _looks_round()
	await _through_a_file()
	await _old()


## The guard on its post, its back to the heroes, who are far off and quiet. Nobody dies of what happens here.
func _yard(classes: Array, combat := Combat.NEW) -> Match:
	var sim := await _party(classes)
	sim.combat = combat
	for hero: Actor in sim._heroes():
		hero.refill(combat)
		hero.max_hp = 200
		hero.hp = 200
		_put(sim, hero.id, Vector3(-10, 0, -8 + hero.id), LOOK)
	_foe(sim, GUARD, POST, LOOK)
	await t.physics_frame
	return sim


func _foe(sim: Match, id: int, at: Vector3, look: Vector3) -> Actor:
	var foe := _put(sim, id, at, look)
	foe.max_hp = 500
	foe.hp = 500
	sim.brains[id] = Brain.new()
	sim.brains[id].home = foe.position
	sim.brains[id].gaze = foe.yaw
	return foe


func _side(from: Vector3, look: Vector3, degrees: float, far: float) -> Vector3:
	return from + (look - from).normalized().rotated(Vector3.UP, deg_to_rad(degrees)) * far


## What the foe itself would choose now, asked once and with a clear head.
func _picks(sim: Match, foe: Actor) -> int:
	var brain := Brain.new()
	brain.choose_target(sim, foe, sim.tick)
	return brain.target_id


func _eyes() -> void:
	var sim := await _yard(["rogue"])
	var rogue: Actor = sim.actors[1]
	for kind: String in ["guard", "lookout", "keeper"]:
		var foe: Actor = sim.actors[GUARD]
		foe.stats = C.MONSTERS[kind].duplicate()
		_put(sim, GUARD, FREE, FREE + Vector3(5, 0, 0))
		sim.brains[GUARD].known.clear()
		for turn: float in [0.0, 59.0, -59.0, 61.0, -61.0, 90.0, 180.0]:
			rogue.position = _side(FREE, FREE + Vector3(5, 0, 0), turn, 2.8)
			var seen := absf(turn) < HandRules.SIGHT_SIDE
			t.check((_picks(sim, foe) == 1) == seen and Powers.seen_by_foe(sim, rogue) == seen, "%s, %d degrees aside: %s" % [kind, turn, seen])
	var guard := _foe(sim, GUARD, Vector3(-11, 0, 6), LOOK)
	guard.stats = C.MONSTERS["guard"].duplicate()
	for far: float in [C.GUARD_SIGHT - 0.1, C.GUARD_SIGHT + 0.1]:
		rogue.position = guard.position + Vector3(far, 0, 0)
		t.check((_picks(sim, guard) == 1) == (far < C.GUARD_SIGHT) and Powers.seen_by_foe(sim, rogue) == (far < C.GUARD_SIGHT), "%.1f m ahead" % far)
	_put(sim, 1, Vector3(-20, 0, 0)) # behind the wall
	_put(sim, GUARD, Vector3(-9, 0, 6), rogue.position)
	t.check(_picks(sim, guard) == 0 and not Powers.seen_by_foe(sim, rogue), "nor through a wall")
	# The crate: only the feet of whoever crouches behind it matter, and only to eyes that look there.
	_put(sim, 1, C.CRATE_CENTER + Vector3(-1.5, 0, 0))
	for look: float in [-1.0, 1.0]:
		_put(sim, GUARD, Vector3(-6.5, 0, 0.5), Vector3(-6.5 - look * 5, 0, 0.5))
		t.check(Situations._over_the_crate(sim, rogue) == (look < 0.0), "the crate and eyes turned %s" % ["to it", "away"][int(look > 0.0)])
	_done(sim)
	t.groups_done += 1


func _noises() -> void:
	var sim := await _yard(["barbarian"]) # without armour that is heard: that is test_mail.gd
	var guard: Actor = sim.actors[GUARD]
	var hero: Actor = sim.actors[1]
	for way: Array in [["stands", 1.5], ["walks", 4.0], ["runs", 9.0], ["dashes", 9.0], ["strikes", 9.0], ["hides", 0.0]]:
		hero.moving = way[0] in ["walks", "runs", "dashes"]
		hero.ran = way[0] == "runs"
		hero.dash_until = sim.tick + 9 if way[0] == "dashes" else 0
		hero.loud_until = sim.tick + 1 if way[0] == "strikes" else 0
		hero.hidden = 20 if way[0] == "hides" else 0
		t.check(is_equal_approx(Senses.noise(sim, hero), way[1]), "%s: %.1f m" % [way[0], Senses.noise(sim, hero)])
		for step: float in [-0.05, 0.05]:
			hero.position = guard.position - Vector3(way[1] + step, 0, 0)
			t.check(Senses.hears(sim, guard, hero) == (step < 0.0 and way[1] > 0.0), "whoever %s, %.2f m behind" % [way[0], way[1] + step])
	hero.hidden = 0
	hero.loud_until = sim.tick + 1
	# Through the wall between the pier and the yard, half as far.
	for step: float in [-0.05, 0.05]:
		_put(sim, GUARD, Vector3(-11, 0, 6), LOOK)
		hero.position = guard.position - Vector3(4.5 + step, 0, 0)
		t.check(not sim.line_clear(guard.eye(), hero.eye()) and Senses.hears(sim, guard, hero) == (step < 0.0), "through a wall, %.2f m" % (4.5 + step))
	_put(sim, GUARD, POST, LOOK)
	hero.position = guard.position - Vector3(3, 0, 0)
	Ailments.afflict(sim, guard, "deafened", 0, 90)
	t.check(not Senses.hears(sim, guard, hero), "the deaf hear nothing")
	Ailments.cure(sim, guard, "deafened")
	# What is loud: the commands themselves.
	hero.loud_until = 0
	hero.position = guard.position - Vector3(8, 0, 0)
	t.check(sim.command(1, "attack", {"yaw": 0.0}) == "" and hero.loud_until == sim.tick + HandRules.LOUD_TICKS and Senses.hears(sim, guard, hero), "a blow at the air is heard")
	_done(sim)

	sim = await _yard(["priest", "rogue"])
	guard = sim.actors[GUARD]
	t.check(_skill(sim, 1, 2) == "" and sim.actors[1].loud_until > sim.tick, "a prayer said aloud")
	t.check(_skill(sim, 2, 1) == "" and sim.actors[2].loud_until == 0, "another weapon in the hand is no noise")
	for case: Array in [["spell", "bless", true], ["spell", "true_strike", false], ["kin", "cone", true], ["kin", "toy", false], ["use", "", false]]:
		sim.actors[1].loud_until = 0
		Senses.obeyed(sim, sim.actors[1], case[0], {"id": case[1]})
		t.check((sim.actors[1].loud_until > 0) == case[2], "%s %s is loud: %s" % case)
	# Silence: nothing is heard out of it, nothing in it.
	var priest := _put(sim, 1, POST - Vector3(3, 0, 0))
	priest.loud_until = sim.tick + 30
	var quiet := {"n": 1, "id": "silence", "by": 2, "until": sim.tick + 900, "targets": [], "at": priest.position, "dir": Vector3.FORWARD, "radius": 1.0, "pick": "", "left": 0, "felt": {}, "circle": 2}
	for at: Vector3 in [priest.position, guard.position, POST + Vector3(0, 0, 3)]:
		quiet["at"] = at
		sim.charms = [quiet]
		t.check(Senses.hears(sim, guard, priest) == (at.z > 8.0), "silence at %s" % at)
	sim.charms.clear()
	_done(sim)
	t.groups_done += 1


## Five metres behind: whoever stands is not there, whoever runs is heard, looked for, seen and only then fought.
func _heard() -> void:
	var sim := await _yard(["fighter"])
	var guard: Actor = sim.actors[GUARD]
	var brain: Brain = sim.brains[GUARD]
	var hero := _put(sim, 1, POST - Vector3(5, 0, 0), LOOK)
	var seen := _steps(sim, 90)
	t.check(brain.target_id == 0 and brain.search_until == 0 and _of(seen, "windup").is_empty() and guard.flat_distance(POST) < 0.1, "nobody is noticed 5 m behind")
	t.check(not sim.bodies().any(func(entry: Dictionary) -> bool: return entry.has("senses")), "and no mark")
	var marks := PackedStringArray()
	var first := {}
	for i in 90:
		sim.set_input(1, Vector2(0, -1 if i % 20 < 10 else 1), hero.yaw, true)
		seen = _steps(sim, 1)
		var mark := ""
		for entry: Dictionary in sim.snapshot(false, 1)["actors"]:
			if entry["id"] == GUARD:
				mark = entry.get("senses", "")
		if mark != "" and (marks.is_empty() or marks[-1] != mark):
			marks.append(mark)
			first[mark] = sim.tick
			if mark == Senses.HEARS:
				t.check(brain.intent == "прислушивается" and brain.target_id == 0 and guard.wish == Vector3.ZERO, "it stops and listens first: " + brain.intent)
		if not _of(seen, "windup").is_empty():
			first["windup"] = sim.tick
			break
	t.check(marks == PackedStringArray([Senses.HEARS, Senses.SEES]), "the marks over it: %s" % marks)
	t.check(brain.target_id == 1 and first.get("windup", INF) > first.get(Senses.SEES, INF), "it is struck at after it has been seen: %s" % first)
	t.check(not str(sim.snapshot(false, 1)).contains("прислушивается") and sim.snapshot(true)["gm"].has("intents"), "what it means to do is told to the master only")
	_done(sim)

	# Behind a wall: it goes to look, and strikes at nobody.
	sim = await _yard(["fighter"])
	guard = _foe(sim, GUARD, Vector3(-11, 0, 6), LOOK)
	hero = _put(sim, 1, Vector3(-15, 0, 6))
	hero.loud_until = sim.tick + 30
	_steps(sim, 12)
	t.check(sim.brains[GUARD].last_seen.distance_to(hero.position) < 0.1 and sim.brains[GUARD].target_id == 0 and sim.brains[GUARD].search_until > sim.tick, "a noise behind the wall is looked into")
	sim.away = [1] # and nobody is there to be found
	_steps(sim, 20 * C.TPS)
	t.check(guard.flat_distance(Vector3(-11, 0, 6)) < 0.5 and absf(angle_difference(guard.yaw, sim.brains[GUARD].gaze)) < 0.05, "then it is on its post again and looks where it looked: %s" % guard.position)
	_done(sim)
	t.groups_done += 1


func _from_behind() -> void:
	var sim := await _yard(["rogue"])
	var rogue := _put(sim, 1, POST - Vector3(5, 0, 0), LOOK)
	_put(sim, GUARD, POST, rogue.position)
	t.check(_skill(sim, 1, 3) == Senses.EXPOSED and rogue.hidden == 0, "no hiding before its eyes")
	_put(sim, GUARD, POST, LOOK)
	_dice(sim, [9])
	t.check(_skill(sim, 1, 3) == "" and rogue.hidden == 19, "behind its back one may")
	var brain: Brain = sim.brains[GUARD]
	brain.known[1] = sim.tick + 900 # it may remember somebody was here
	rogue.position = POST - Vector3(1.2, 0, 0)
	_steps(sim, 30)
	t.check(rogue.hidden == 19 and brain.target_id == 0, "and come up to it")
	sim.actors[GUARD].face_towards(rogue.position)
	brain.gaze = sim.actors[GUARD].yaw
	_steps(sim, 8)
	t.check(rogue.hidden == 0 and brain.target_id == 1, "until it turns round")
	_done(sim)
	t.groups_done += 1


## Whoever is fought is not lost by running round the foe; another one, left behind its back, is forgotten in the time it remembers.
func _remembers() -> void:
	var sim := await _yard(["fighter", "rogue"])
	var guard := _foe(sim, GUARD, Vector3(2, 0, 6), LOOK)
	var brain: Brain = sim.brains[GUARD]
	var hero := _put(sim, 1, Vector3(3.4, 0, 6))
	var rogue := _put(sim, 2, Vector3(8, 0, 6))
	_steps(sim, 12)
	t.check(brain.target_id == 1 and Senses.knows(sim, guard, rogue), "both are seen, the nearer one is fought")
	guard.windup_until = 0
	hero.position = Vector3(0.6, 0, 6)
	_steps(sim, 6)
	t.check(brain.target_id == 1 and guard.forward().x < -0.9, "it turns after the one it fights")
	t.check(Powers.seen_by_foe(sim, rogue), "the other one is remembered")
	_steps(sim, int(guard.stats["memory"]) + 12)
	t.check(brain.target_id == 1 and guard.forward().x < -0.9 and not Powers.seen_by_foe(sim, rogue), "and forgotten after 4 s behind its back")
	_done(sim)
	t.groups_done += 1


func _wounded() -> void:
	var sim := await _yard(["ranger", "wizard"])
	var guard: Actor = sim.actors[GUARD]
	var hero := _put(sim, 1, POST - Vector3(12, 0, 0))
	sim.hurt(guard, 3, false)
	t.check(guard.forward().x > 0.9 and sim.brains[GUARD].target_id == 0, "a wound from nobody turns it nowhere")
	sim.hurt(guard, 3, false, hero)
	_steps(sim, 8)
	t.check(guard.forward().x < -0.9 and sim.brains[GUARD].target_id == 1, "one from a hero turns it to the hero")
	_foe(sim, GUARD, POST, LOOK)
	guard.windup_until = 0
	hero.position = Vector3(-10, 0, -8)
	_put(sim, 2, POST - Vector3(10, 0, 0))
	sim.dice.script_faces([15, 4])
	sim.Threats.Blows.strike(sim, hero, guard, "Лук", 1, 8, 4, true)
	t.check(guard.hp < guard.max_hp and sim.brains[GUARD].known.has(1) and sim.brains[GUARD].last_seen.distance_to(hero.position) < 0.1, "and so does an arrow")
	_foe(sim, GUARD, POST, LOOK)
	t.check(_skill(sim, 2, 4, GUARD) == "", "arrows of force")
	t.check(sim.brains[GUARD].known.has(2) and guard.forward().x < -0.9, "the same tick")
	sim.alert(Vector3(8, 0, -8))
	t.check(sim.brains[GUARD].last_seen.distance_to(sim.actors[2].position) < 0.1, "a noise elsewhere does not lead it away")
	_steps(sim, 8)
	t.check(sim.brains[GUARD].target_id == 2, "the spell of a hero does the same")
	_done(sim)
	t.groups_done += 1


## Whoever has noticed somebody calls those who stand nearer than nine metres; they come to look and strike at nobody unseen.
func _cries() -> void:
	for far: float in [8.8, 9.2]:
		var sim := await _yard(["fighter"])
		_foe(sim, GUARD, Vector3(2, 0, 6), LOOK)
		var other: Actor = sim._spawn_monster(300, "guard", Vector3(2 - far, 0, 6), Vector3(-20, 0, 6))
		sim.brains[300].lulled_until = sim.tick + 900
		_put(sim, 1, Vector3(9, 0, 6))
		_steps(sim, 7)
		t.check(sim.brains[GUARD].target_id == 1, "the first one sees")
		t.check((sim.brains[300].search_until > sim.tick) == (far < HandRules.CRY) and (sim.brains[300].lulled_until == 0) == (far < HandRules.CRY), "%.1f m off: called %s" % [far, far < HandRules.CRY])
		t.check(sim.brains[300].target_id == 0 and other.windup_until == 0, "nobody is fought unseen")
		_done(sim)
	t.groups_done += 1


func _light() -> void:
	var sim := await _yard(["rogue"])
	var guard: Actor = sim.actors[GUARD]
	var rogue := _put(sim, 1, POST - Vector3(6, 0, 0))
	t.check(not Powers.seen_by_foe(sim, rogue), "in the dark behind its back")
	sim.hazards.append({"id": 9999, "kind": "beam", "owner": 0, "from": rogue.position - Vector3(3, 0, 0), "dir": Vector3(1, 0, 0), "length": 6.0, "width": C.BEAM_WIDTH, "until": sim.tick + 900})
	t.check(Powers.seen_by_foe(sim, rogue) and _picks(sim, guard) == 1, "the light of the lantern shows the hero")
	rogue.position.z += C.BEAM_WIDTH
	t.check(not Powers.seen_by_foe(sim, rogue) and _picks(sim, guard) == 0, "but not beside the light")
	_put(sim, 1, Vector3(-20, 0, 0))
	sim.hazards[-1]["from"] = rogue.position - Vector3(3, 0, 0)
	t.check(not Powers.seen_by_foe(sim, rogue), "nor through a wall")
	_done(sim)
	t.groups_done += 1


## Whoever cannot be seen at all is fought by the ear, and only as near as that.
func _unseen() -> void:
	var sim := await _yard(["rogue"])
	var guard := _put(sim, GUARD, POST, Vector3(0, 0, 6))
	var rogue: Actor = sim.actors[1]
	Ailments.afflict(sim, rogue, "invisible", 1, 900)
	for way: Array in [[false, 1.4, true], [false, 1.6, false], [true, 3.9, true], [true, 4.1, false]]:
		rogue.moving = way[0]
		rogue.position = POST - Vector3(way[1], 0, 0)
		t.check((_picks(sim, guard) == 1) == way[2], "nobody to be seen, %s, %.1f m: %s" % ["walking" if way[0] else "still", way[1], way[2]])
		t.check(not Powers.seen_by_foe(sim, rogue), "one may hide")
	_done(sim)
	t.groups_done += 1


## Sent off by a tale or sure that all is well: eyes and ears are as dull as before.
func _errands() -> void:
	var sim := await _yard(["fighter"])
	var guard: Actor = sim.actors[GUARD]
	var brain: Brain = sim.brains[GUARD]
	var hero := _put(sim, 1, POST - Vector3(5, 0, 0))
	brain.lulled_until = sim.tick + 900
	hero.loud_until = sim.tick + 900
	t.check(not Senses.hears(sim, guard, hero), "the roll call was answered: a noise 5 m off is nothing")
	hero.position = POST - Vector3(3.9, 0, 0)
	t.check(Senses.hears(sim, guard, hero), "at 4 m it is")
	guard.face_towards(hero.position)
	t.check(Senses.watches(sim, guard, hero), "the eyes too")
	hero.position = POST - Vector3(4.1, 0, 0)
	t.check(not Senses.watches(sim, guard, hero), "and no further")
	brain.lulled_until = 0
	brain.errand_until = sim.tick + 900
	brain.errand_to = POST
	guard.face_towards(LOOK)
	hero.position = POST - Vector3(1.4, 0, 0)
	_steps(sim, 12)
	t.check(brain.target_id == 0 and brain.search_until == 0, "whoever is on an errand looks after the errand")
	_done(sim)
	t.groups_done += 1


## The master in the body of a foe has its eyes, and no memory and no mark: a person looks out of it.
func _by_the_master() -> void:
	var sim := await _yard(["rogue"])
	var rogue := _put(sim, 1, POST - Vector3(5, 0, 0))
	t.check(sim.game_master("take", {"id": GUARD}) == "", "the master is the guard")
	sim.brains[GUARD].known[1] = sim.tick + 900
	sim.brains[GUARD].search_until = sim.tick + 900
	t.check(not Powers.seen_by_foe(sim, rogue) and Senses.mark(sim, sim.actors[GUARD]) == "", "nobody is seen behind its back")
	_put(sim, GUARD, POST, rogue.position)
	t.check(Powers.seen_by_foe(sim, rogue), "turned round it sees")
	t.check(sim.game_master("release", {}) == "" and is_equal_approx(sim.brains[GUARD].gaze, sim.actors[GUARD].yaw), "left alone it watches the side it was left to watch")
	_done(sim)
	t.groups_done += 1


## In the finale nobody stands and looks at the wall: whoever has nobody to fight looks round. Anywhere else it keeps its side.
func _looks_round() -> void:
	for stage: String in ["finale", "yard"]:
		var sim := await _yard(["fighter"])
		var guard: Actor = sim.actors[GUARD]
		sim.away = [1]
		sim.mission.stage = stage
		var turned := 0.0
		for i in 3 * C.TPS:
			var before := guard.yaw
			Senses.stands(sim, guard)
			turned += absf(angle_difference(before, guard.yaw))
		t.check((turned > TAU * 0.9) == (stage == "finale") and (turned < 0.01) == (stage == "yard"), "%s: %.1f turned" % [stage, turned])
		_done(sim)
	t.groups_done += 1


func _through_a_file() -> void:
	var sim := await _yard(["fighter"])
	var brain: Brain = sim.brains[GUARD]
	brain.known = {1: sim.tick + 77}
	brain.pricked_until = sim.tick + 5
	brain.noticed_at = sim.tick - 3
	brain.gaze = 1.25
	sim.actors[1].loud_until = sim.tick + 11
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	brain = null
	sim.load_state(data)
	brain = sim.brains[GUARD]
	t.check(brain.known == {1: sim.tick + 77} and brain.pricked_until == sim.tick + 5 and brain.noticed_at == sim.tick - 3 and is_equal_approx(brain.gaze, 1.25) and sim.actors[1].loud_until == sim.tick + 11, "a game goes on with what they knew")
	_done(sim)
	t.groups_done += 1


func _old() -> void:
	var sim := await _yard(["rogue"], Combat.OLD)
	var guard: Actor = sim.actors[GUARD]
	var rogue := _put(sim, 1, POST - Vector3(5, 0, 0))
	t.check(Powers.seen_by_foe(sim, rogue) and _picks(sim, guard) == 1, "the old way: eyes all around")
	t.check(_skill(sim, 1, 3) == "Вас видят: уйдите за полное укрытие", "and the old word for it")
	t.check(sim.command(1, "attack", {"yaw": 0.0}) == "" and rogue.loud_until == 0, "nobody listens")
	_steps(sim, 12)
	t.check(not sim.bodies().any(func(entry: Dictionary) -> bool: return entry.has("senses")) and sim.brains[GUARD].known.is_empty(), "no marks and no memory")
	_done(sim)
	t.groups_done += 1
