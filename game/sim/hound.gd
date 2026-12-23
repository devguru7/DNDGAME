extends "res://sim/brain.gd"
## The mind of a hero's hound. It knows three words: heel, stay and take him. It follows
## the same paths as everybody, says when there is no way, and comes back by itself.

const Ranger := preload("res://sim/ranger.gd")

const NEAR := 2.2 # it rests this close to its owner
const FAR := 6.0 # beyond this it runs
const GAP := 1.3 # how far from its goal a path may end
const TIRED := 45 # ticks without a way before it gives up

var lost := 0 # ticks in a row with no way to the goal
var told := false # the owner has been told that it cannot come
var _thorns := false # the last step was refused by thorns, not by a wall


func think(m: Node, body: Actor, tick: int) -> void:
	body.wish = Vector3.ZERO
	body.running = false
	if not body.can_act():
		return
	if body.prone:
		m.stand_up(body)
		return
	var master: Actor = m.actors.get(body.owner_id)
	if master == null:
		return
	if _aside(m, body, tick):
		return
	if body.order == "attack":
		if _hunt(m, body, master, tick):
			return
	if body.order == "stay":
		intent = "ждёт"
		return
	_heel(m, body, master, tick)


## Off whatever is about to be struck, straight across it.
func _aside(m: Node, body: Actor, tick: int) -> bool:
	for hazard: Dictionary in m.hazards:
		if hazard["kind"] not in ["wave", "beam", "sector"]:
			continue
		var from: Vector3 = hazard["from"]
		var dir: Vector3 = hazard["dir"]
		var side := Vector3(-dir.z, 0, dir.x)
		var to := Vector3(body.position.x - from.x, 0, body.position.z - from.z)
		if absf(body.position.y - from.y) > 1.5:
			continue
		if hazard["kind"] == "sector":
			if to.length() < 3.0 and to.length() > 0.01:
				intent = "отскакивает"
				body.wish = to.normalized()
				body.running = true
				return true
			continue
		var along := to.dot(dir)
		var across := to.dot(side)
		if along > -0.5 and along < float(hazard["length"]) + 0.5 and absf(across) < float(hazard["width"]) / 2 + 0.5:
			intent = "отскакивает"
			steer(m, body, body.position + side * (2.0 if across >= 0.0 else -2.0), tick)
			body.running = true
			return true
	return false


## False when there is nothing left to hunt: the hound is on its way back.
func _hunt(m: Node, body: Actor, master: Actor, tick: int) -> bool:
	var prey: Actor = m.actors.get(body.quarry)
	if prey == null or not prey.in_fight() or Ailments.charmed_by(body, prey):
		prey = _next_prey(m, body, master)
		body.quarry = prey.id if prey != null else 0
		m.emit("hound", {"actor": master.id, "hound": body.id, "order": "attack" if prey != null else "heel", "target": body.quarry, "alone": true})
		if prey == null:
			body.order = "heel"
			return false
	if m.in_reach(body, prey.position, prey.radius) and absf(body.position.y - prey.position.y) < 1.2 and m.line_clear(body.eye(), prey.at_height(0.8)):
		intent = "кусает: %s" % prey.stats["name"]
		lost = 0
		body.face_towards(prey.position)
		if tick >= body.attack_ready_at:
			bite(m, body, prey)
		return true
	intent = "бежит к цели: %s" % prey.stats["name"]
	if _go(m, body, prey.position, tick, true):
		return true
	if lost >= TIRED:
		lost = 0
		body.order = "heel"
		body.quarry = 0
		m.emit("hound_lost", {"actor": master.id, "hound": body.id, "target": prey.id, "thorns": _thorns})
		return false
	return true


## The next one is the marked prey, else whoever is nearest to the hound and in its sight.
func _next_prey(m: Node, body: Actor, master: Actor) -> Actor:
	var marked: Actor = m.actors.get(Ranger.marked(master))
	if marked != null and marked.in_fight():
		return marked
	var best: Actor = null
	for foe: Actor in m.actors.values():
		if foe.is_foe() and foe.in_fight() and Ailments.sees(body, foe) and body.position.distance_to(foe.position) <= 10.0 and m.line_clear(body.eye(), foe.eye()) \
				and (best == null or body.position.distance_to(foe.position) < body.position.distance_to(best.position)):
			best = foe
	return best


## Teeth: a hit throws anybody of a man's size down, as in the stat block.
static func bite(m: Node, body: Actor, prey: Actor) -> void:
	body.attack_ready_at = m.tick + int(body.stats["interval"])
	var teeth: Array = body.stats["dice"]
	if m.strike(body, prey, "Укус", teeth[0], teeth[1], teeth[2], false, {"type": "piercing"}) and prey.in_fight() and not prey.prone and prey.radius < 0.6:
		prey.fall_out()
		prey.stands_at = 0
		m.emit("tripped", {"actor": body.id, "target": prey.id})


func _heel(m: Node, body: Actor, master: Actor, tick: int) -> void:
	var away := body.position.distance_to(master.position)
	if master.falling_until > 0 or away <= NEAR:
		intent = "рядом с хозяином"
		lost = 0
		told = false
		if away > 0.4 and away <= NEAR and master.falling_until == 0:
			body.face_towards(body.position + master.forward())
		return
	intent = "идёт к хозяину"
	if _go(m, body, master.position, tick, away > FAR):
		told = false
	elif lost >= TIRED and not told: # once: it waits at the end of the way and tries again
		told = true
		m.emit("hound_lost", {"actor": master.id, "hound": body.id, "target": 0, "thorns": _thorns})


## One step of the way. False while there is none; the hound still comes as near as it can.
func _go(m: Node, body: Actor, goal: Vector3, tick: int, fast: bool) -> bool:
	if body.under("still"):
		m.Druid.struggle(m, body)
		return true
	steer(m, body, goal, tick)
	body.running = fast
	var way := not _path.is_empty() and Vector2(_path[-1].x - goal.x, _path[-1].z - goal.z).length() <= GAP and absf(_path[-1].y - goal.y) < 1.5
	_thorns = way and body.wish != Vector3.ZERO and Ranger.in_thorns(m, body.position + body.wish * 0.6)
	if _thorns:
		way = false # no dog walks over thorns; standing among them does not hurt
		body.wish = Vector3.ZERO
	lost = 0 if way else lost + 1
	return way
