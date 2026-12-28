extends "res://tests/test_targets.gd"
## A guard leaps after whoever runs from it, in the new way. Where it will come down is shown on the floor, stops moving a little
## before it takes off, and leaves time to walk out of it. It costs the action, and not again for a while. It goes over a floor only:
## through no wall, over no gap, into nobody. In the old way there is nothing of it.

const Leap := preload("res://sim/leap.gd")
const LeapView := preload("res://view/leap_view.gd")

## As much of a figure as is asked for here.
class Shape extends Node3D:
	var hop := 0.0

const HERE := Vector3(-8, 0, 6) # with twenty metres of open deck to the east
const ALONG := Vector2(1, 0)


func run(tree: SceneTree) -> void:
	t = tree
	await _when()
	await _steps_of_it()
	await _out_of_it()
	await _whom()
	await _floors()
	await _stopped()
	await _parting()
	await _answered()
	await _by_key()
	await _a_minute()
	await _kept()


## The guard, and a hero so many metres east of it who answers nothing by himself.
func _pair(far := 5.0, kind := "fighter", combat := Combat.NEW) -> Match:
	var sim := await _yard([kind, "rogue"], combat)
	var foe := _one(sim, "guard", HERE)
	foe.face_towards(HERE + Vector3(5, 0, 0))
	foe.attack_ready_at = 0
	sim.brains[foe.id].harpoon_at = 99999 # its chain has a suite of its own, test_harpoon
	var hero := _put(sim, 1, HERE + Vector3(far, 0, 0), HERE)
	hero.asks = false
	hero.react = "off"
	return sim


func _row() -> Dictionary:
	return C.MONSTERS["guard"]["moves"]["leap"]


## The hero goes on that way; the match goes on until the circle is there, or so many ticks.
func _until_begun(sim: Match, way: Vector2, ticks := 12, running := false) -> bool:
	for i in ticks:
		_drive(sim, 1, way, 1, running)
		if not sim.hazards.is_empty():
			return true
	return false


func _landed(sim: Match, way: Vector2, running := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	while not sim.hazards.is_empty():
		out.append_array(_drive(sim, 1, way, 1, running))
	return out


func _hits(events: Array, id := 1) -> int:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack" and event["data"]["weapon"] == _row()["name"] and event["data"]["target"] == id).size()


func _when() -> void:
	for row: Array in [["", 5.0, ALONG, true], ["near", 3.5, ALONG, false], ["far", 7.3, ALONG, false], ["stands", 5.0, Vector2.ZERO, false], ["comes", 6.5, -ALONG, false], ["aside", 5.0, Vector2(0, -1), false],
			["old", 5.0, ALONG, false], ["hold", 5.0, ALONG, false], ["leash", 5.0, ALONG, false], ["again", 5.0, ALONG, false], ["busy", 5.0, ALONG, false], ["held", 5.0, ALONG, false],
			["fear", 5.0, ALONG, false], ["fire", 5.0, ALONG, false], ["lookout", 5.0, ALONG, false], ["swift", 5.0, ALONG, false]]:
		var sim := await _pair(row[1], "monk" if row[0] == "swift" else "fighter", Combat.OLD if row[0] == "old" else Combat.NEW)
		var foe: Actor = sim.actors[GUARD + 5]
		match row[0]:
			"hold":
				foe.order = "hold"
			"leash":
				sim.game_master("order", {"id": foe.id, "order": "guard"})
			"again":
				sim.brains[foe.id].leap_at = sim.tick + 99
			"busy":
				foe.attack_ready_at = sim.tick + 99
			"held":
				Ailments.afflict(sim, foe, "restrained", 1, 99)
			"fear":
				Ailments.afflict(sim, foe, "frightened", 1, 99)
			"fire": # all along the way
				Charms._hold(sim, sim.actors[2], "stinking_cloud", 3, [], {"at": HERE + Vector3(10, 0, 0), "radius": 4.0})
			"lookout":
				sim.gm_body = foe.id # only so that it does not shoot: the question is asked of its row
				foe.stats = C.MONSTERS["lookout"].duplicate()
				t.check(not Leap.begins(sim, foe, sim.actors[1]), "a lookout does not leap")
		var begun := _until_begun(sim, row[2], 8, row[0] == "swift")
		t.check(begun == row[3], "%s: %.1f m, going %s: %s" % [row[0], row[1], row[2], sim.brains[foe.id].intent])
		_done(sim)
	t.groups_done += 1


## The numbers of the row, tick by tick, and one who runs straight on is struck like by any other blow.
func _steps_of_it() -> void:
	var row := _row()
	for running: bool in [false, true]:
		var sim := await _pair(4.2)
		var foe: Actor = sim.actors[GUARD + 5]
		var hero: Actor = sim.actors[1]
		t.check(_until_begun(sim, ALONG, 12, running), "it begins")
		var hazard: Dictionary = sim.hazards[0]
		var begun := sim.tick
		t.check(foe.windup_until == begun + int(row["windup"]) + int(row["flight"]) and foe.attack_ready_at == begun + int(foe.stats["interval"]) and sim.brains[foe.id].leap_at == begun + int(row["every"]), "what it takes and costs")
		var from := foe.position
		var circle := Vector3.INF
		var moved := false
		var still := true
		var events: Array[Dictionary] = []
		while not sim.hazards.is_empty():
			var was: Vector3 = hazard["from"]
			events.append_array(_drive(sim, 1, ALONG, 1, running))
			if sim.tick < hazard["lock_at"]:
				moved = moved or was.distance_to(hazard["from"]) > 0.001
			else:
				still = still and (circle == Vector3.INF or circle == hazard["from"])
				circle = hazard["from"]
			if sim.tick <= hazard["off"]:
				still = still and foe.position == from
		t.check(sim.tick == begun + int(row["windup"]) + int(row["flight"]) and still and hazard["off"] - hazard["lock_at"] == int(row["lock"]), "running %s: it crouches, the circle stops, it goes" % running)
		t.check(hero.position.distance_to(circle) < 0.4 and _hits(events) == 1 and hero.hp < 200 and foe.windup_until == 0 and foe.open_until > sim.tick, "running %s: right there: %.2f m from the middle" % [running, hero.position.distance_to(circle)])
		var blow: Dictionary = events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")[0]["data"]
		t.check(blow["chance"] == roundi(HandRules.chance(5, hero.stats["ac"], false, false) * 100.0) and not blow.has("face"), "weighed as its ordinary one: %s" % blow)
		t.check(absf(foe.flat_distance(circle) - float(row["short"])) < 0.05 and foe.flat_distance(hero.position) >= foe.radius + hero.radius - 0.02, "beside him: %.2f m" % foe.flat_distance(hero.position))
		_done(sim)
	# Turned about before it stops: it follows, never further than it goes, nor off the floor.
	var sim := await _pair(4.6)
	_until_begun(sim, ALONG)
	var hazard: Dictionary = sim.hazards[0]
	for way: Vector2 in [Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1)]:
		_drive(sim, 1, way, 4)
		var on: Vector3 = sim.actors[1].position + sim.actors[1].velocity * float(hazard["until"] - sim.tick) / C.TPS
		t.check(Map.walkable(hazard["from"].x, hazard["from"].z) and (hazard["from"].distance_to(on) < 0.2 or not Leap.reaches(sim, sim.actors[GUARD + 5], on)), "going %s: the circle at %s" % [way, hazard["from"]])
	_done(sim)
	t.groups_done += 1


## Whoever has seen it stop has a third of a second to think and walks out of it.
func _out_of_it() -> void:
	for late: int in [0, 8, 9]:
		for way: Vector2 in [Vector2(0, -1), Vector2(-1, 0)]:
			var sim := await _pair(4.6)
			_until_begun(sim, ALONG)
			var hazard: Dictionary = sim.hazards[0]
			var events := _drive(sim, 1, ALONG, hazard["lock_at"] - sim.tick + late)
			events.append_array(_landed(sim, way))
			t.check(_hits(events) == 0 and sim.actors[1].hp == 200 and _count(events, "whiff") == 1, "%d ticks to think, then %s: whole, %.2f m from the middle" % [late, way, sim.actors[1].flat_distance(hazard["from"])])
			_done(sim)
	t.groups_done += 1


## Everybody in the circle, near the edge of it too; not beyond, not above, not whoever has charmed the guard, a rider once.
func _whom() -> void:
	var sim := await _pair(4.6)
	var foe: Actor = sim.actors[GUARD + 5]
	var other: Actor = sim.actors[2]
	_until_begun(sim, ALONG)
	var hazard: Dictionary = sim.hazards[0]
	for row: Array in [[Vector3(0, 0, 1.15), true], [Vector3(0, 0, 1.25), false], [Vector3(0, 2.0, 0.5), false], [Vector3(-1.15, 0, 0), true]]:
		other.position = hazard["from"] + row[0]
		t.check((other in sim.Threats.found(sim, foe, hazard)) == row[1], "%s from the middle" % row[0])
	other.position = hazard["from"] + Vector3(0, 0, 0.9)
	t.check(sim.Threats.found(sim, foe, hazard).has(other), "in it")
	Ailments.afflict(sim, foe, "charmed", 2, 99)
	t.check(not sim.Threats.found(sim, foe, hazard).has(other), "nor its friend")
	foe.ailments.clear()
	other.rider = 1
	t.check(not sim.Threats.found(sim, foe, hazard).has(other), "a steed goes with its rider")
	other.rider = 0
	_drive(sim, 1, ALONG, hazard["lock_at"] - sim.tick)
	other.position = hazard["from"] + Vector3(0, 0, 0.95)
	other.asks = false
	other.react = "off"
	var events := _landed(sim, ALONG)
	t.check(_hits(events, 1) == 1 and _hits(events, 2) == 1, "both of them")
	for hero: Actor in [sim.actors[1], other]:
		t.check(foe.flat_distance(hero.position) >= foe.radius + hero.radius - 0.05, "it stands on nobody: %.2f" % foe.flat_distance(hero.position))
	_done(sim)
	# With somebody on its very place it comes down beside him.
	sim = await _pair(4.6)
	foe = sim.actors[GUARD + 5]
	_until_begun(sim, ALONG)
	hazard = sim.hazards[0]
	_drive(sim, 1, ALONG, hazard["off"] - sim.tick)
	_put(sim, 2, hazard["to"])
	await t.physics_frame
	_landed(sim, ALONG)
	t.check(foe.flat_distance(sim.actors[2].position) >= 0.75 and foe.flat_distance(hazard["to"]) < 1.3 and Map.walkable(foe.position.x, foe.position.z), "a place taken: %.2f m beside" % foe.flat_distance(sim.actors[2].position))
	_done(sim)
	t.groups_done += 1


## From where to where it may at all.
func _floors() -> void:
	var sim := await _pair()
	var foe: Actor = sim.actors[GUARD + 5]
	for row: Array in [
		["the open deck", Vector3(-8, 0, 6), Vector3(0, 0, 6), true], ["too far", Vector3(-8, 0, 6), Vector3(3.2, 0, 6), false], ["over the edge", Vector3(8, 0, 6), Vector3(8, 0, 11), false],
		["the open passage", Vector3(-10, 0, 0), Vector3(-15, 0, 0), true], ["the closed wicket", Vector3(5.5, 0, -7), Vector3(5.5, 0, -12), false], ["a wall between yard and pier", Vector3(-10, 0, 3), Vector3(-15, 0, 3), false],
		["up a few steps", Vector3(9, 0, 0), Vector3(13.4, 0, 0), true], ["up to the gallery", Vector3(11, 0, 0), Vector3(17.5, 0, 0), false], ["down the stairs", Vector3(17.6, 0, 0), Vector3(11, 0, 0), true],
		["through the tower", Map.ring_point(180.0, 9.0), Map.ring_point(120.0, 9.0), false], ["along the gallery", Map.ring_point(180.0), Map.ring_point(160.0), true], ["from the gallery into the sea", Map.ring_point(90.0), Map.ring_point(90.0, 16.0), false],
	]:
		var from: Vector3 = row[1]
		var to: Vector3 = row[2]
		foe.position = Vector3(from.x, Map.height_at(from.x, from.z), from.z)
		t.check(Leap.reaches(sim, foe, Vector3(to.x, Map.height_at(to.x, to.z), to.z)) == row[3], row[0])
	sim.open_door()
	await t.physics_frame
	foe.position = Vector3(5.5, 0, -7)
	t.check(Leap.reaches(sim, foe, Vector3(5.5, Map.height_at(5.5, -12), -12)), "and when it is open")
	_done(sim)
	# Down the whole stairs: no fall, no hurt; up the last steps; and never under them.
	for row: Array in [[17.6, 11.0, 0.0], [16.9, 20.5, 4.0]]:
		sim = await _pair()
		foe = sim.actors[GUARD + 5]
		sim.gm_body = foe.id
		_put(sim, foe.id, Vector3(row[0], Map.height_at(row[0], 0), 0), Vector3(row[1], 0, 0))
		_put(sim, 1, Vector3(row[1], Map.height_at(row[1], 0), 0))
		t.check(sim.command(foe.id, "leap", {}) == "", "the master may")
		var under := false
		var events: Array[Dictionary] = []
		while not sim.hazards.is_empty():
			events.append_array(_steps(sim, 1))
			under = under or foe.position.y < Map.height_at(foe.position.x, foe.position.z) - 0.001 or not Map.walkable(foe.position.x, foe.position.z)
		t.check(absf(foe.position.x - row[1]) < 1.3 and absf(foe.position.y - row[2]) < 0.2 and foe.hp == 500 and _count(events, "fall") == 0 and not foe.prone and not under and _hits(events) == 1, "from %.1f to %.1f: %s" % [row[0], row[1], foe.position])
		_done(sim)
	t.groups_done += 1


## Held or thrown down before it goes it stays; struck senseless in the air it is down where it was, and strikes nobody.
func _stopped() -> void:
	for how: String in ["restrained", "prone", "stunned", "gate", "air"]:
		var sim := await _pair(4.6)
		var foe: Actor = sim.actors[GUARD + 5]
		_until_begun(sim, ALONG)
		var hazard: Dictionary = sim.hazards[0]
		_drive(sim, 1, ALONG, hazard["off"] - sim.tick + (4 if how == "air" else -3))
		var spot := foe.position
		match how:
			"prone":
				foe.fall_out()
			"gate": # carried off meanwhile, too far
				foe.position = Vector3(-11.5, 0, -7)
				spot = foe.position
			"air":
				Ailments.afflict(sim, foe, "stunned", 1, 60)
			_:
				Ailments.afflict(sim, foe, how, 1, 60)
		var hp: int = sim.actors[1].hp
		var events := _drive(sim, 1, ALONG, 20)
		t.check(_hits(events) == 0 and sim.actors[1].hp == hp and sim.hazards.is_empty() and (how == "gate" or foe.flat_distance(spot) < 0.1) and Map.walkable(foe.position.x, foe.position.z) and is_equal_approx(foe.position.y, 0.0), "%s: %s" % [how, foe.position])
		t.check((spot.distance_to(HERE) > 1.0) == (how in ["air", "gate"]) and sim.brains[foe.id].leap_at > sim.tick + _row()["every"] / 2, "%s: what it has paid is gone" % how)
		_done(sim)
	t.groups_done += 1


## It goes by its own will, so whoever stands beside it strikes: by himself, or when the player presses in the time it crouches.
func _parting() -> void:
	for how: String in ["rule", "ask", "late", "off", "away"]:
		var sim := await _pair(4.6)
		var foe: Actor = sim.actors[GUARD + 5]
		var beside := _put(sim, 2, HERE + Vector3(0, 0, 1.2 if how != "away" else 2.5), HERE)
		beside.weapon = "sword"
		beside.asks = how in ["ask", "late"]
		beside.react = "off" if how == "off" else "attack"
		beside.reaction_ready_at = 0
		sim.brains[foe.id].target_id = 1
		sim.brains[foe.id].held_since = sim.tick + 99
		t.check(sim.brains[foe.id].target_id == 1 and _until_begun(sim, ALONG), "%s: it goes after the other" % how)
		var hazard: Dictionary = sim.hazards[0]
		var events := _drive(sim, 1, ALONG, hazard["off"] - HandRules.ASK_TICKS - sim.tick)
		if how == "ask":
			var asked: Dictionary = sim.Answers.foretells(sim, beside)
			t.check(asked.get("what", "") == "leaving" and asked["source"] == foe.id and asked["until"] == hazard["off"], "he is asked for as long as it crouches: %s" % asked)
			_drive(sim, 1, ALONG, 10)
			t.check(sim.command(2, "answer", {"id": asked["id"], "aim": foe.position + Vector3(0, 1.1, 0)}) == "", "and presses")
			events.append_array(sim.take_events())
		events.append_array(_landed(sim, ALONG))
		var struck := events.filter(func(event: Dictionary) -> bool: return event["kind"] == "reaction" and event["data"]["actor"] == 2).size()
		t.check(struck == int(how in ["rule", "ask"]) and (foe.hp < 500) == (how in ["rule", "ask"]), "%s: %d blows after it" % [how, struck])
		t.check(foe.position.x > HERE.x + 5.0, "%s: and it has gone all the same: %s" % [how, foe.position])
		_done(sim)
	t.groups_done += 1


## A block, a roll and a reaction meet it like the blow of an arm.
func _answered() -> void:
	for how: String in ["block", "back", "roll", "shield"]:
		var sim := await _pair(4.6, "wizard" if how == "shield" else "fighter")
		var foe: Actor = sim.actors[GUARD + 5]
		var hero: Actor = sim.actors[1]
		_until_begun(sim, ALONG)
		var hazard: Dictionary = sim.hazards[0]
		if how == "shield":
			hero.asks = true
		var events := _drive(sim, 1, ALONG, hazard["until"] - sim.tick - 1)
		var told: Dictionary = sim.Block.foretells(sim, hero)
		t.check(told["blows"].size() == 1 and told["blows"][0].slice(0, 2) == [foe.id, hazard["until"]], "%s: the strip says when: %s" % [how, told])
		if how in ["block", "back"]:
			hero.face_towards(foe.position if how == "block" else hero.position * 2 - foe.position)
			t.check(sim.command(1, "block", {}) == "", "the hand is up")
			events.append_array(_steps(sim, 1))
			t.check(events.any(func(event: Dictionary) -> bool: return event["kind"] == "blocked" and event["data"]["kept"] == (how == "block")) and (hero.hp == 200) == (how == "block"), "%s: %d" % [how, hero.hp])
		elif how == "roll":
			t.check(sim.command(1, "dodge", {"dir": Vector2(0, 1), "moment": float(sim.tick)}) == "", "a roll")
			events.append_array(_steps(sim, 3))
			t.check(_count(events, "slipped") == 1 and hero.hp == 200, "from under it")
		else:
			events.append_array(_steps(sim, 2))
			var asked: Dictionary = sim.Answers.foretells(sim, hero)
			t.check(asked.get("what", "") == "shield" and hero.hp == 200, "the Shield is asked for: %s" % asked)
			t.check(sim.command(1, "answer", {"id": asked["id"]}) == "", "pressed")
			_steps(sim, 2)
			t.check(hero.shield_until > sim.tick and hero.hp < 200 and foe.windup_until == 0 and sim.held.is_empty(), "and it lands on it: %d" % hero.hp)
		_done(sim)
	t.groups_done += 1


## The key of the master: after whoever is ahead, or just ahead; a refusal says why and costs nothing.
func _by_key() -> void:
	var sim := await _pair(5.0)
	var foe: Actor = sim.actors[GUARD + 5]
	var brain: Brain = sim.brains[foe.id]
	sim.gm_body = foe.id
	foe.attack_ready_at = sim.tick + 5
	t.check(sim.command(foe.id, "leap", {}) == "Действие ещё не восстановилось" and brain.leap_at == 0, "no action")
	foe.attack_ready_at = 0
	foe.prone = true
	t.check(sim.command(foe.id, "leap", {}) == "Лёжа не прыгнуть", "lying")
	foe.prone = false
	Ailments.afflict(sim, foe, "restrained", 1, 99)
	t.check(sim.command(foe.id, "leap", {}) == "Его что-то держит: с места не сойти", "held")
	foe.ailments.clear()
	foe.face_towards(HERE + Vector3(-5, 0, 0)) # the wall is three metres ahead
	foe.position.x = -11.4
	t.check(sim.command(foe.id, "leap", {}) == Leap.NOWHERE and foe.attack_ready_at == 0 and brain.leap_at == 0, "into a wall")
	foe.position = HERE
	foe.face_towards(sim.actors[1].position)
	t.check(sim.command(foe.id, "leap", {}) == "" and sim.hazards[0]["target"] == 1 and sim.hazards[0]["from"].distance_to(sim.actors[1].position) < 0.01, "after a hero who only stands there")
	t.check(sim.command(foe.id, "attack", {}) != "" and sim.command(foe.id, "leap", {}) != "", "one thing at a time")
	t.check(_hits(_steps(sim, 40)) == 1, "and strikes")
	_steps(sim, int(foe.stats["interval"])) # the action is back
	t.check(sim.command(foe.id, "leap", {}).begins_with("Прыгнуть этот враг сможет через "), "not again yet: " + sim.command(foe.id, "leap", {}))
	brain.leap_at = 0
	foe.position = HERE
	foe.face_towards(HERE + Vector3(5, 0, 0))
	sim.actors[1].position = Vector3(-8, 0, -8)
	t.check(sim.command(foe.id, "leap", {}) == "" and is_equal_approx(foe.flat_distance(sim.hazards[0]["from"]), _row()["decide"][1]) and sim.hazards[0]["target"] == 0, "nobody there: straight on")
	_steps(sim, 40)
	t.check(foe.position.x > HERE.x + 5.5, "it goes there: %s" % foe.position)
	brain.leap_at = 0
	foe.attack_ready_at = 0
	Ailments.afflict(sim, foe, "charmed", 2, 600, {"spell": "suggestion"})
	t.check(sim.command(foe.id, "leap", {}) == "Ему внушили уйти: он ни на кого не нападает", "a suggestion")
	foe.ailments.clear()
	foe.stats = C.MONSTERS["lookout"].duplicate()
	t.check(sim.command(foe.id, "leap", {}) == "Это умение стража", "not a lookout")
	foe.stats = C.MONSTERS["guard"].duplicate()
	sim.combat = Combat.OLD
	t.check(sim.command(foe.id, "leap", {}) == "Такое есть только в новом бою" and sim.command(1, "leap", {}) != "", "nor in the old way, nor a hero")
	_done(sim)
	t.groups_done += 1


## On endless ground, both carried back every tick: whoever has only two ordinary legs is caught again and again, the swift are not.
func _a_minute() -> void:
	for kind: String in ["fighter", "monk", "steed"]:
		var sim := await _yard(["paladin" if kind == "steed" else kind])
		var hero := _put(sim, 1, Vector3(4, 0, 6))
		hero.react = "off"
		if kind == "steed":
			Following.make(sim, hero, "steed", "")
			sim.command(1, "use", {})
			_steps(sim, 40)
			t.check(hero.mount != 0, "in the saddle")
			_put(sim, 1, Vector3(4, 0, 6))
		var foe := _one(sim, "guard", Vector3(2, 0, 6))
		var hits := 0
		var ticks := 0
		while ticks < C.MINUTE and hits < 2 and hero.position.x - foe.position.x < 12.0:
			ticks += 1
			hits += _hits(_drive(sim, 1, ALONG, 1, true))
			hero.hp = 200
			var on := Vector3(hero.position.x - 4.0, 0, 0)
			for body: Actor in sim.actors.values():
				body.position -= on
			for hazard: Dictionary in sim.hazards:
				for point: String in ["from", "start", "to"]:
					if hazard.has(point):
						hazard[point] -= on
		t.check(hits == 2 if kind == "fighter" else hits == 0 and ticks < C.TPS * 10, "%s: caught %d times in %d s, %.1f m ahead" % [kind, hits, ticks / C.TPS, hero.position.x - foe.position.x])
		_done(sim)
	t.groups_done += 1


## Loaded in the air it comes down where it would have. And what the screen makes of it on the way.
func _kept() -> void:
	var sim := await _pair(4.6)
	_until_begun(sim, ALONG)
	var hazard: Dictionary = sim.hazards[0]
	_drive(sim, 1, ALONG, hazard["off"] - sim.tick - 1)
	var figure := Shape.new()
	var figures := {GUARD + 5: figure}
	var me: Dictionary = sim.actors[1].state()
	var shown: Array = sim.snapshot(false, 1)["mission"]["hazards"]
	LeapView.show(figures, shown, sim.tick)
	t.check(figure.hop < -0.2 and LeapView.alarm(shown[0], me) in ["ПРЫЖОК!  Прочь из круга", "ПРЫЖОК!  Не войдите в круг"] and LeapView.alarm(shown[0], sim.actors[2].state()) == "", "it crouches, and only the one it goes for is warned")
	_drive(sim, 1, ALONG, 5)
	shown = sim.snapshot(false, 1)["mission"]["hazards"]
	LeapView.show(figures, shown, sim.tick)
	t.check(figure.hop > 1.0 and figure.position.distance_to(sim.actors[GUARD + 5].position) < 0.01, "in the air: %.2f m up at %s" % [figure.hop, figure.position])
	LeapView.show(figures, [], sim.tick)
	t.check(figure.hop == 0.0, "and down")
	figure.free()
	sim.load_state(bytes_to_var(var_to_bytes(Save.capture(sim))))
	sim.paused = false
	var at: int = sim.brains[GUARD + 5].leap_at
	var events := _landed(sim, ALONG)
	t.check(sim.tick == hazard["until"] and _hits(events) == 1 and sim.actors[GUARD + 5].flat_distance(hazard["to"]) < 0.01 and at > sim.tick, "after loading")
	_done(sim)
	t.groups_done += 1
