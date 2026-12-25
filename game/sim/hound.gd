extends "res://sim/brain.gd"
## The mind of whoever follows a hero: the hound, a familiar, a steed, the raised dead. It
## knows three words: heel, stay and take him. It follows the same paths as everybody, says
## when there is no way, and comes back by itself.

const Ranger := preload("res://sim/ranger.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Pets := preload("res://core/pets.gd")
const Charge := preload("res://sim/charge.gd")

const NEAR := 2.2 # it rests this close to its owner
const FAR := 6.0 # beyond this it runs
const GAP := 1.3 # how far from its goal a path may end
const TIRED := 45 # ticks without a way before it gives up
const WATCH := 5.0 # a foe this near to the place it guards is met with teeth
const BOWSHOT := 24.0

var lost := 0 # ticks in a row with no way to the goal
var told := false # the owner has been told that it cannot come
var _thorns := false # the last step was refused by thorns, not by a wall


func think(m: Node, body: Actor, tick: int) -> void:
	body.wish = Vector3.ZERO
	body.running = false
	if not body.can_act() or body.rider != 0:
		return
	if body.prone:
		m.stand_up(body)
		return
	var master: Actor = m.actors.get(body.owner_id)
	if master == null:
		return
	if _aside(m, body, tick):
		return
	if Shelter.gone(m, master): # nobody has sent it anywhere: the word it had is good again when the player is back
		_heel(m, body, master, tick)
		return
	if body.order == "attack":
		if _hunt(m, body, master, tick):
			return
	if body.kind == "steed" and body.order == "heel" and not master.can_act(): # nobody holds the reins: it guards its master
		var near := _nearest(m, body, master.position, WATCH)
		if near != null:
			_close(m, body, near, tick)
			return
	if body.order == "stay":
		_watch(m, body, tick)
		return
	_heel(m, body, master, tick)


## At the place it was told to wait. The steed and the dead do not let anybody near it.
func _watch(m: Node, body: Actor, tick: int) -> void:
	var foe := _nearest(m, body, body.goal, WATCH) if body.kind in ["steed", "zombie", "skeleton"] else null
	if foe != null and _close(m, body, foe, tick):
		return
	intent = "ждёт"
	if body.goal == Vector3.ZERO or body.flat_distance(body.goal) < 0.5:
		lost = 0
		return
	intent = "идёт, куда послали"
	if not _go(m, body, body.goal, tick, true) and lost >= TIRED:
		lost = 0
		body.goal = body.position
		m.emit("pet_lost", {"actor": body.owner_id, "pet": body.id, "target": 0, "thorns": _thorns})


func _nearest(m: Node, body: Actor, around: Vector3, far: float) -> Actor:
	var best: Actor = null
	for foe: Actor in m.actors.values():
		if foe.is_foe() and foe.in_fight() and foe.position.distance_to(around) <= far and Ailments.sees(body, foe) and m.line_clear(body.eye(), foe.eye()) \
				and (best == null or body.position.distance_to(foe.position) < body.position.distance_to(best.position)):
			best = foe
	return best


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
			if to.length() < float(hazard["length"]) + C.ACTOR_RADIUS and to.length() > 0.01:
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
		m.emit("pet", {"actor": master.id, "pet": body.id, "order": "attack" if prey != null else "heel", "target": body.quarry, "alone": true})
		if prey == null:
			body.order = "heel"
			return false
	if _close(m, body, prey, tick):
		return true
	if lost >= TIRED:
		lost = 0
		body.order = "heel"
		body.quarry = 0
		m.emit("pet_lost", {"actor": master.id, "pet": body.id, "target": prey.id, "thorns": _thorns})
		return false
	return true


## A step nearer or a blow. An archer comes nearer too while a wall of wind is between them. False when there is no way to him.
func _close(m: Node, body: Actor, prey: Actor, tick: int) -> bool:
	var beside: bool = Reach.near(body.position, prey.position, prey.radius) and m.line_clear(body.eye(), prey.at_height(0.8))
	var shoots: bool = body.kind == "skeleton" and not beside and body.position.distance_to(prey.position) <= BOWSHOT and Ailments.sees(body, prey) and m.line_clear(body.eye(), prey.eye()) and not _blown(m, body, body.position, prey)
	if beside or shoots:
		intent = ("мешает: %s" if body.kind == "familiar" else "стреляет: %s" if shoots else "кусает: %s" if body.kind == "hound" else "бьёт: %s") % prey.stats["name"]
		lost = 0
		body.face_towards(prey.position)
		if Tempo.main_ready(m, body):
			if body.kind == "hound":
				bite(m, body, prey)
			elif body.kind == "familiar":
				_distract(m, body, prey)
			else:
				_blow(m, body, prey, shoots)
		return true
	intent = "бежит к цели: %s" % prey.stats["name"]
	return _go(m, body, prey.position, tick, true)


## The next one is the marked prey, else whoever is nearest to the hound and in its sight.
func _next_prey(m: Node, body: Actor, master: Actor) -> Actor:
	var marked: Actor = m.actors.get(Ranger.marked(master))
	if marked != null and marked.in_fight():
		return marked
	return _nearest(m, body, body.position, 10.0)


## A familiar cannot strike, but wings in the face open a man to the next blow of a friend.
func _distract(m: Node, body: Actor, prey: Actor) -> void:
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	body.helping_until = m.tick + C.ROUND
	body.quarry = prey.id
	m.emit("pet_help", {"actor": body.owner_id, "pet": body.id, "target": prey.id})


## Hooves, dead fists, a short sword or a short bow.
func _blow(m: Node, body: Actor, prey: Actor, shoots: bool) -> void:
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	var dice: Array = body.stats["dice"]
	if body.kind == "steed":
		m.Blows.strike(m, body, prey, "Удар копытом", dice[0], dice[1], dice[2], false,
			{"type": Pets.SPIRITS[body.look]["harm"], "to_hit": m.Scrolls.skill_of(m.actors[body.owner_id]) + m.Skills.PROFICIENCY})
		return
	if shoots and m.combat == Combat.NEW: # the first foe in its way takes the arrow, and the wind may have it
		var course: Dictionary = m.Flight.arrow(m, body, (m.Flight.sights(prey) - body.eye()).normalized(), Arms.ALL["shortbow"]["far"], m.actors.values().filter(func(actor: Actor) -> bool: return actor.is_foe()))
		m.emit("shot", {"actor": body.id, "from": body.eye(), "to": course["to"]})
		m.Flight.lost(m, body, course)
		if course["by"] == null:
			return
		prey = m.actors[course["by"]]
	elif shoots:
		m.emit("shot", {"actor": body.id, "from": body.eye(), "to": prey.at_height(1.2)})
	m.Blows.strike(m, body, prey, body.stats["bow"] if shoots else body.stats["weapon"], dice[0], dice[1], dice[2], shoots,
		{"type": "piercing"} if shoots else {"type": body.stats["harm"], "arm": body.stats.get("arm", "")})


## Teeth: a hit throws anybody of a man's size down, as in the stat block. In the new way every bite is a hit, so
## whoever has just got up stands firm, as after a shove.
static func bite(m: Node, body: Actor, prey: Actor) -> void:
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	var teeth: Array = body.stats["dice"]
	if m.Blows.strike(m, body, prey, "Укус", teeth[0], teeth[1], teeth[2], false, {"type": "piercing"}) and prey.in_fight() and not prey.prone and prey.radius < 0.6 \
			and Charge.falls(m, body, prey):
		prey.fall_out()
		prey.stands_at = 0
		m.emit("tripped", {"actor": body.id, "target": prey.id})


func _heel(m: Node, body: Actor, master: Actor, tick: int) -> void:
	var away := body.position.distance_to(master.position)
	if master.falling_until > 0 or away <= (0.9 if Pets.winged(body.kind, body.look) else NEAR): # a bird sits down on the shoulder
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
		m.emit("pet_lost", {"actor": master.id, "pet": body.id, "target": 0, "thorns": _thorns})


## One step of the way. False while there is none; the hound still comes as near as it can.
func _go(m: Node, body: Actor, goal: Vector3, tick: int, fast: bool) -> bool:
	if body.under("still"):
		m.Druid.struggle(m, body)
		return true
	steer(m, body, goal, tick)
	body.running = fast
	var way := not _path.is_empty() and Vector2(_path[-1].x - goal.x, _path[-1].z - goal.z).length() <= GAP and absf(_path[-1].y - goal.y) < 1.5
	_thorns = way and not Pets.winged(body.kind, body.look) and body.wish != Vector3.ZERO and Ranger.in_thorns(m, body.position + body.wish * 0.6)
	if _thorns:
		way = false # no dog walks over thorns; standing among them does not hurt
		body.wish = Vector3.ZERO
	lost = 0 if way else lost + 1
	return way
