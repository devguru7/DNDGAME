extends RefCounted
## The attacks of the monsters and of the lantern. Each is begun, shown for as long as C.MONSTERS says,
## and then comes true; what is shown on the floor lies in the match, in `hazards`. Coming true is two
## questions, one after the other: whom it finds (`found`) and what it does to them (`land`). It goes past
## whoever rolls just then, a block that is already up meets it between the two, both in `come_true`, and there sim/answers.gd may hold the blow until
## a reaction is answered for. When a monster attacks is the business of sim/brain.gd, the blow itself of
## sim/blows.gd. Every function takes the match.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Rules := preload("res://core/rules.gd")
const Reach := preload("res://core/reach.gd")
const Cover := preload("res://core/cover.gd")
const Finale := preload("res://core/finale.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Blows := preload("res://sim/blows.gd")
const Powers := preload("res://sim/powers.gd")
const Flight := preload("res://sim/flight.gd")
const Hand := preload("res://sim/hand.gd")
const Block := preload("res://sim/block.gd")
const Roll := preload("res://sim/roll.gd")
const Lag := preload("res://sim/lag.gd")
const Gear := preload("res://sim/gear.gd")
const Kindred := preload("res://sim/kindred.gd")
const Warlock := preload("res://sim/warlock.gd")
const Shelter := preload("res://sim/shelter.gd")
const Zone := preload("res://sim/zone.gd")

## The blow of an arm. A sector on the floor only shows it: it comes true with the raised arm itself.
const SWING := {"kind": "swing"}


# --- begun -------------------------------------------------------------------

## The master strikes with a body of his own.
static func by_hand(m: Node, body: Actor) -> String:
	if _busy(m, body):
		return "Атака ещё не восстановилась"
	var move := body.move("attack")
	var ahead := _hero_ahead(m, body, move["by_hand"]["length"], move["by_hand"]["angle"])
	if shoots(body):
		start_aim(m, body, ahead)
	else:
		start_swing(m, body, ahead)
	return ""


## Raises a wave with a body of his own, straight ahead.
static func wave_by_hand(m: Node, body: Actor) -> String:
	var move := body.move("wave")
	if move.is_empty():
		return "Это умение смотрителя"
	if m.tick < m.brains[body.id].wave_at or hazard_of(m, body.id, "wave") or body.windup_until > m.tick:
		return "Волна ещё не готова"
	m.brains[body.id].wave_at = m.tick + int(move["every"])
	start_wave(m, body, body.forward(), 0)
	return ""


## Whether its ordinary attack is a shot along a line and not the blow of an arm.
static func shoots(body: Actor) -> bool:
	return body.move("attack").get("warns", "") == "aim"


## Whether another shooter has taken this place.
static func post_taken(m: Node, id: int, spot: Vector3) -> bool:
	for other: int in m.brains:
		if other != id and shoots(m.actors[other]) and m.actors[other].in_fight() and m.brains[other].post.distance_to(spot) < 1.0:
			return true
	return false


static func _busy(m: Node, body: Actor) -> bool:
	return not Tempo.main_ready(m, body) or body.windup_until > m.tick or body.prone


## angle: the whole arc in degrees.
static func _hero_ahead(m: Node, body: Actor, reach: float, angle: float) -> Actor:
	var best: Actor = null
	for actor: Actor in m._party():
		if actor.in_fight() and actor.hidden == 0 and not actor.stray and Reach.within(body.position, actor.position, 0.0, reach) and Reach.ahead(body.position, body.forward(), actor.position, angle / 2):
			if best == null or body.flat_distance(actor.position) < body.flat_distance(best.position):
				best = actor
	return best


## For how many ticks the arm is up before this blow of the table.
static func windup(m: Node, move: Dictionary) -> int:
	return HandRules.windup(move) if m.combat == Combat.NEW else int(move["windup"])


## A melee wind-up. The keeper's anchor sweeps a whole marked sector. The numbers of every blow
## are in C.MONSTERS.
static func start_swing(m: Node, body: Actor, target: Actor) -> void:
	if _busy(m, body):
		return
	if target != null:
		body.face_towards(target.position)
	var move := body.move("attack")
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	body.windup_until = m.tick + windup(m, move)
	m.Guard.notes(m, body)
	body.windup_target = target.id if target != null else 0
	if m.combat == Combat.NEW: # not by the dice: they are what the rules throw
		body.stroke = HandRules.SIDES.keys()[hash([m.tick, body.id, m.epoch]) % HandRules.SIDES.size()]
	if move.has("warns"):
		_warn(m, {"kind": move["warns"], "owner": body.id, "from": body.position, "dir": body.forward(), "length": move["length"], "width": move["angle"], "until": body.windup_until})
	m.emit("windup", {"actor": body.id, "until": body.windup_until})


## The lookout leans out and shows where the arrow will go.
static func start_aim(m: Node, body: Actor, target: Actor) -> void:
	if _busy(m, body):
		return
	if target != null:
		body.face_towards(target.position)
	var move := body.move("attack")
	Tempo.spend_main(m, body, int(body.stats["interval"]))
	body.windup_until = m.tick + windup(m, move)
	m.Guard.notes(m, body)
	_warn(m, {"kind": move["warns"], "owner": body.id, "from": body.position, "dir": body.forward(), "length": move["length"], "width": move["width"],
		"until": body.windup_until, "lock_at": body.windup_until - int(move["lock"]), "target": target.id if target != null else 0,
		"rise": (target.position.y - body.position.y) if target != null else 0.0})
	_points(m, body, m.hazards[-1], target)
	m.emit("aim", {"actor": body.id, "until": body.windup_until})


## In the new way an arrow has a height, and the strip on the floor tells the truth of it. "flies": where the arrow goes,
## from eye to eye, "climb": how many metres up a metre along the floor the strip goes, from feet to feet. target:
## null for nobody, straight ahead then.
static func _points(m: Node, body: Actor, hazard: Dictionary, target: Actor) -> void:
	if m.combat != Combat.NEW:
		return
	var off := maxf(body.flat_distance(target.position), 0.5) if target != null else 1.0
	hazard["climb"] = (target.position.y - body.position.y) / off if target != null else 0.0
	hazard["flies"] = (hazard["dir"] + Vector3(0, (Flight.sights(target).y - body.eye().y) / off if target != null else 0.0, 0)).normalized()
	_measure(m, body, hazard)


## The strip is as long as the arrow would fly now: a wall and a wall of wind stop both.
static func _measure(m: Node, body: Actor, hazard: Dictionary) -> void:
	hazard["length"] = body.eye().distance_to(_past_all(m, body, hazard)["to"])


## The way of the arrow, or of the harpoon, when nobody is in it.
static func _past_all(m: Node, body: Actor, threat: Dictionary) -> Dictionary:
	if threat["kind"] == "harpoon":
		return m.Harpoon.flies(m, body, threat, [])
	return Flight.arrow(m, body, threat["flies"], body.move("attack")["length"], [])


static func start_wave(m: Node, body: Actor, direction: Vector3, target: int) -> void:
	var dir := Vector3(direction.x, 0, direction.z).normalized()
	var move := body.move("wave")
	body.windup_until = m.tick + m.mission.wave_warning()
	body.windup_target = 0
	_warn(m, {"kind": move["warns"], "owner": body.id, "from": body.position, "dir": dir, "length": move["length"], "width": move["width"],
		"until": body.windup_until, "lock_at": body.windup_until - int(move["lock"]), "target": target})
	m.emit("wave_warning", {"actor": body.id, "until": body.windup_until})


## The lantern turns towards one of the heroes whose player is there and will flash along the floor.
static func start_beam(m: Node, number: int) -> void:
	var able: Array = m._heroes().filter(func(actor: Actor) -> bool: return actor.in_fight() and not Shelter.gone(m, actor))
	var dir := Vector3(-1, 0, 0)
	if not able.is_empty():
		var chosen: Actor = able[number % able.size()]
		var to := Vector3(chosen.position.x - Map.GALLERY.x, 0, chosen.position.z - Map.GALLERY.z)
		if to.length() > 0.1:
			dir = to.normalized()
	_warn(m, {"kind": "beam", "owner": 0, "from": Map.GALLERY + dir * Map.GALLERY_INNER, "dir": dir,
		"length": Map.GALLERY_OUTER - Map.GALLERY_INNER, "width": C.BEAM_WIDTH, "until": m.tick + m.mission.beam_lead})
	m.emit("beam_warning", {})


# --- on its way --------------------------------------------------------------

static func _warn(m: Node, hazard: Dictionary) -> void:
	hazard["id"] = m._next_hazard
	m._next_hazard += 1
	m.hazards.append(hazard)


static func hazard_of(m: Node, owner: int, kind: String) -> bool:
	return m.hazards.any(func(hazard: Dictionary) -> bool: return hazard["owner"] == owner and hazard["kind"] == kind)


## Whether the arm is up for something with a shape of its own on the floor, and not for the ordinary blow.
static func _other_blow(m: Node, id: int) -> bool:
	return hazard_of(m, id, "wave") or hazard_of(m, id, "leap") or hazard_of(m, id, "harpoon")


static func drop_hazards(m: Node, owner: int, kind: String) -> void:
	m.hazards = m.hazards.filter(func(hazard: Dictionary) -> bool: return hazard["owner"] != owner or hazard["kind"] != kind)


## A tick of the match: first the raised arms, by the numbers of the bodies, then what was on its way.
static func step(m: Node, ids: Array) -> void:
	m.Answers.step(m)
	for id: int in ids:
		var body: Actor = m.actors.get(id)
		if body != null and body.is_foe() and not shoots(body) and body.windup_until > 0 and m.tick >= body.windup_until and body.can_act() and not _other_blow(m, id):
			come_true(m, body, SWING)
	advance(m)


static func advance(m: Node) -> void:
	var waiting: Array[Dictionary] = []
	var due: Array[Dictionary] = []
	for hazard: Dictionary in m.hazards:
		var body: Actor = m.actors.get(hazard["owner"])
		if hazard["owner"] != 0 and (body == null or not body.can_act() or body.windup_until == 0):
			continue # knocked out or interrupted: the attack is gone
		if hazard.has("lock_at") and m.tick < hazard["lock_at"]:
			var target: Actor = m.actors.get(hazard["target"])
			if target != null and target.in_fight() and hazard["kind"] == "leap":
				m.Leap.follow(m, body, hazard, target)
			elif target != null and target.in_fight():
				body.face_towards(target.position)
				hazard["dir"] = body.forward()
				if hazard["kind"] in ["aim", "harpoon"]:
					_points(m, body, hazard, target)
		if hazard["kind"] in ["aim", "harpoon", "sector"]: # it goes from the hands, wherever they have been shoved to
			hazard["from"] = body.position
		if hazard.has("flies"): # a wall of wind may rise after it is fixed
			_measure(m, body, hazard)
		if m.tick >= hazard["until"] and hazard["kind"] != "sector":
			due.append(hazard)
		else:
			waiting.append(hazard)
	m.hazards = waiting
	for hazard: Dictionary in due:
		come_true(m, m.actors.get(hazard["owner"]), hazard)


# --- come true ---------------------------------------------------------------

## body: null for the lantern, which is nobody's. came: the tick it has come at, when it had to be looked at once more: an
## arrow somebody on a slow line has rolled from under flies on.
static func come_true(m: Node, body: Actor, threat: Dictionary, came := -1) -> void:
	var rolling := Roll.rolling(m, came)
	var victims := found(m, body, threat, rolling)
	if not rolling.is_empty() and came < 0:
		for hero: Actor in found(m, body, threat):
			if hero in rolling:
				Roll.tell(m, body, hero, threat)
	came = m.tick if came < 0 else came
	var late := Lag.waits(m, body, threat, victims, came)
	var met := Block.met(m, body, threat, victims.filter(func(actor: Actor) -> bool: return not late.has(actor.id)), came)
	m.Answers.come(m, body, threat, victims.filter(func(actor: Actor) -> bool: return actor not in met), met, late, came)


## The blows of arms, the arrows, the harpoons and the leaps that are on their way: [who strikes, what come_true will be given, the tick].
static func on_their_way(m: Node) -> Array[Array]:
	var out: Array[Array] = []
	for body: Actor in m.actors.values():
		if body.is_foe() and not shoots(body) and body.windup_until > m.tick and body.can_act() and not _other_blow(m, body.id) and not m.Answers.holds(m, body.id):
			out.append([body, SWING, body.windup_until])
	for hazard: Dictionary in m.hazards:
		var body: Actor = m.actors.get(hazard["owner"])
		if hazard["kind"] in ["aim", "leap", "harpoon"] and body != null and body.can_act() and body.windup_until > 0:
			out.append([body, hazard, hazard["until"]])
	return out


## What covers a place, in the same way. Nobody blocks it. body: null for the lantern and the cargo.
static func sweeps(m: Node) -> Array[Array]:
	var out: Array[Array] = []
	for hazard: Dictionary in m.hazards:
		var body: Actor = m.actors.get(hazard["owner"])
		if hazard["kind"] == "beam" or hazard["kind"] == "wave" and body != null and body.can_act() and body.windup_until > 0:
			out.append([body, hazard, hazard["until"]])
	if m.cargo in ["released", "falling"]:
		out.append([null, Zone.CARGO, m.cargo_hit_at])
	return out


## Whom it finds, where everybody stands now. Throws no dice and changes nothing. rolling: those it goes past; an arrow
## flies on to whoever is behind them.
static func found(m: Node, body: Actor, threat: Dictionary, rolling := []) -> Array[Actor]:
	var out: Array[Actor] = []
	match threat["kind"]:
		"swing":
			out = _in_arc(m, body)
		"aim":
			return _in_line(m, body, threat, rolling)
		"wave":
			out = _in_strip(m, body, threat)
		"leap":
			out = m.Leap.found(m, body, threat)
		"harpoon":
			return m.Harpoon.found(m, body, threat, rolling)
		"cargo":
			for actor: Actor in m.actors.values():
				if Zone.under_cargo(actor) and not Zone.carried(m, actor):
					out.append(actor)
		_:
			out = in_light(m, threat)
	return out if rolling.is_empty() else out.filter(func(actor: Actor) -> bool: return actor not in rolling)


## What it does to those it has found, whether there is anybody or not. met: who has turned it aside.
static func land(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor], met: Array[Actor] = []) -> void:
	if body != null:
		Hand.opens(m, body)
	match threat["kind"]:
		"swing":
			_swing(m, body, victims, met)
		"aim":
			_arrow(m, body, threat, victims, met)
		"wave":
			_wave(m, body, threat, victims)
		"leap":
			m.Leap.land(m, body, victims, met)
		"harpoon":
			m.Harpoon.land(m, body, threat, victims, met)
		"beam":
			_beam(m, victims)
		"cargo":
			Zone.fall(m, victims)


## A marked sector catches everybody in it, a plain blow only the one it was meant for.
static func _in_arc(m: Node, body: Actor) -> Array[Actor]:
	var move := body.move("attack")
	var out: Array[Actor] = []
	for actor: Actor in m._party() if move.has("warns") else [m.actors.get(body.windup_target)]:
		if actor != null and not actor.dead and not Ailments.charmed_by(body, actor) and m.can_strike(body, actor, move["length"], move["angle"] / 2):
			out.append(actor)
	return out


## The first one on the line. In the old way it has no height, and whoever has charmed the shooter stops the arrow
## too, unhurt. In the new way the arrow flies: whoever stands above it or below it is not met, nor anybody behind a
## wall of wind.
static func _in_line(m: Node, body: Actor, threat: Dictionary, rolling: Array) -> Array[Actor]:
	var move := body.move("attack")
	var out: Array[Actor] = []
	if m.combat == Combat.NEW:
		var seen: Array = m._party().filter(func(actor: Actor) -> bool: return actor not in rolling and m.line_clear(body.eye(), actor.eye()))
		var met: Variant = Flight.arrow(m, body, threat["flies"], move["length"], seen, move["width"] / 2)["by"]
		if met != null:
			out.append(m.actors[met])
		return out
	var nearest: float = move["length"]
	for actor: Actor in m._party():
		var at: Vector2 = m.along(body.position, threat["dir"], actor.position)
		if actor.in_fight() and at.x > 0.0 and at.x < nearest and at.y <= move["width"] / 2 and m.line_clear(body.eye(), actor.eye()):
			out = [actor]
			nearest = at.x
	return out


static func _in_strip(m: Node, body: Actor, threat: Dictionary) -> Array[Actor]:
	var move := body.move("wave")
	var from: Vector3 = threat["from"]
	var out: Array[Actor] = []
	for actor: Actor in m._party():
		var at: Vector2 = m.along(from, threat["dir"], actor.position)
		if not actor.dead and not Zone.carried(m, actor) and at.x >= 0.0 and at.x <= move["length"] and at.y <= move["width"] / 2 + actor.radius * 0.5 and Reach.level(actor.position.y, from.y) and m.line_clear(body.eye(), actor.eye()):
			out.append(actor)
	return out


static func in_light(m: Node, threat: Dictionary) -> Array[Actor]:
	var from: Vector3 = threat["from"]
	var out: Array[Actor] = []
	for actor: Actor in m._party():
		var at: Vector2 = m.along(from, threat["dir"], actor.position)
		if not actor.dead and not Zone.carried(m, actor) and at.x >= -0.5 and at.x <= float(threat["length"]) + 0.5 and at.y <= C.BEAM_WIDTH / 2 and Reach.level(actor.position.y, from.y):
			out.append(actor)
	return out


static func _swing(m: Node, body: Actor, victims: Array[Actor], met: Array[Actor]) -> void:
	body.windup_until = 0
	drop_hazards(m, body.id, "sector")
	var move := body.move("attack")
	var dice_set: Array = move["dice"]
	if victims.is_empty():
		m.emit("whiff", {"actor": body.id} if met.is_empty() else {"actor": body.id, "met": true})
	for victim: Actor in victims:
		if m.guard_attacks:
			Blows.strike(m, body, victim, move["name"], dice_set[0], dice_set[1], dice_set[2], false)
	# A heavy blow tears an iron brace off at once.
	for id: String in Map.BRACES:
		var point: Vector3 = Map.BRACES[id]["point"]
		if m.mission.braces[id] > 0 and Reach.thing(body.position, point, 0.0, C.BRACE_BLOW["length"]) and Reach.ahead(body.position, body.forward(), point, C.BRACE_BLOW["angle"] / 2) and m.line_clear(body.eye(), point):
			m.mission.break_brace(m, id, str(body.stats["name"]))


static func _arrow(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor], met: Array[Actor]) -> void:
	body.windup_until = 0
	var move := body.move("attack")
	var victim: Actor = null if victims.is_empty() else victims[0]
	if not met.is_empty():
		m.emit("arrow", {"actor": body.id, "from": body.eye(), "to": Flight.sights(met[0])})
		return
	if m.combat == Combat.NEW:
		var past := _past_all(m, body, threat) if victim == null else {}
		m.emit("arrow", {"actor": body.id, "from": body.eye(), "to": past["to"] if victim == null else Flight.sights(victim)})
		if victim == null:
			Flight.lost(m, body, past)
		else:
			_wounds(m, body, victim, {}) # the wind has had its chance on the way
		return
	var to: Vector3 = victim.eye() if victim != null else body.eye() + (threat["dir"] as Vector3) * float(move["length"])
	var wall: Dictionary = m.ray(body.eye(), to)
	m.emit("arrow", {"actor": body.id, "from": body.eye(), "to": to if wall.is_empty() else wall["position"]})
	if victim != null and not Ailments.charmed_by(body, victim):
		_wounds(m, body, victim, {"arrow": true})


## The arrow has got there. options: for Blows.strike.
static func _wounds(m: Node, body: Actor, victim: Actor, options: Dictionary) -> void:
	if m.guard_attacks:
		var move := body.move("attack")
		var dice_set: Array = move["dice"]
		Blows.strike(m, body, victim, move["name"], dice_set[0], dice_set[1], dice_set[2], true, options)


static func _wave(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor]) -> void:
	body.windup_until = 0
	var move := body.move("wave")
	var dir: Vector3 = threat["dir"]
	var total: int = Kindred.weaken(m, body, Finale.blow(body.stats, Rules.total(m.dice.rolls(move["dice"][0], move["dice"][1])) + int(move["dice"][2])))
	if not m.guard_attacks:
		victims = []
	var covers := {}
	for actor: Actor in victims:
		covers[actor.id] = cover_from(m, body, actor)
	var struck := Zone.strike(m, body, "wave", victims, total, move["harm"]) if m.combat == Combat.NEW else area(m, victims, total, move["dc"], true, covers, move["harm"])
	Gear.douse(m, body, "wave")
	for entry: Dictionary in struck:
		var actor: Actor = m.actors[entry["actor"]]
		Gear.douse(m, actor, "wave")
		if entry.has("part"): # it carries off whoever has stayed, as far as it has got to them
			if entry["part"] > 0 and not actor.dead:
				m._push(actor, dir * float(move["push"]) * entry["part"] / 100.0, entry["part"] / 100.0)
		elif not entry["saved"] and not actor.dead:
			m._push(actor, dir * float(move["push"]))
		if int(entry["damage"]) > 0:
			Kindred.answer(m, actor, body)
			Warlock.rebuke(m, actor, body)
	m.emit("wave", _told(m, move["dc"], {"total": total, "victims": struck, "from": threat["from"], "dir": dir}))


## What a column between the keeper and this one adds to the save.
static func cover_from(m: Node, body: Actor, actor: Actor) -> int:
	return Cover.behind(m.get_world_3d().direct_space_state, body.eye(), actor.position, actor.tall / 1.8)


static func _beam(m: Node, victims: Array[Actor]) -> void:
	var total := Rules.total(m.dice.rolls(C.BEAM_DICE[0], C.BEAM_DICE[1]))
	if not m.guard_attacks:
		victims = []
	m.emit("beam", _told(m, C.BEAM_DC, {"total": total, "victims": Zone.strike(m, null, "beam", victims, total, "radiant") if m.combat == Combat.NEW else area(m, victims, total, C.BEAM_DC, false, {}, "radiant")}))


## In the new way nobody throws against it.
static func _told(m: Node, dc: int, data: Dictionary) -> Dictionary:
	return data if m.combat == Combat.NEW else data.merged({"dc": dc})


## One damage roll, separate saves: the old way, the new one is sim/zone.gd. covers: what each one's cover adds to the save, by number.
static func area(m: Node, victims: Array, total: int, dc: int, half_on_save: bool, covers := {}, type := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor: Actor in victims:
		var roll := Powers.save(m, actor, "dex", dc, covers.get(actor.id, 0))
		var amount := total if not roll["saved"] else (Rules.half(total) if half_on_save else 0)
		amount = Powers.soak(m, actor, amount, type)
		out.append({"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "saved": roll["saved"], "damage": amount})
		m.hurt(actor, amount, false)
	return out
