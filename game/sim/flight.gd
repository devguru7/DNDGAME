extends RefCounted
## The new way of fighting, on the server: a shot of the left button goes where the player looks and
## strikes whom it meets there. The path is core/flight.gd, its numbers core/hand.gd; a shot is made by
## whoever looses it, see sim/shots.gd. Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Flight := preload("res://core/flight.gd")
const HandRules := preload("res://core/hand.gd")
const Map := preload("res://core/map.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Hand := preload("res://sim/hand.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")


## In place of the straight flight of Shots.loose, for the same mark and shot. Whom it has met is
## left in the mark: "target", "rope", "brace", "clean": how well, and "stood", where that body was.
static func loose(m: Node, actor: Actor, at: Dictionary, shot: RefCounted) -> bool:
	var eye := actor.eye()
	var odds := _odds(m, actor, shot)
	var marks: Array = []
	for foe: Actor in m.actors.values():
		if foe.is_foe() and foe.in_fight() and not Ailments.charmed_by(actor, foe): # a hand that cannot be raised at somebody looses past them
			marks.append(Flight.body(foe.id, foe.kind, foe.position, foe.prone).merged({"odds": odds.get(foe.id, [])}))
	for id: String in _things(m, shot):
		marks.append(Flight.thing(id, _spot(id)).merged({"odds": odds[id]}))
	var tick := -1
	if m.Blows.hostile_adjacent(m, actor):
		tick = actor.moment if absi(actor.moment - m.tick) <= HandRules.LATE else m.tick
	var course := Flight.course(m.get_world_3d().direct_space_state, eye, Flight.way(eye, actor.forward(), at["aim"], tick), shot.near, shot.far, marks, actor.kind, Sorcerer.seeks(actor))
	var by: Variant = course["by"]
	var met: bool = course["clean"] != ""
	at.merge({"target": by if met and by is int else 0, "rope": met and by is String and by == "rope", "brace": by if met and by is String and by != "rope" else "", "clean": course["clean"]}, true)
	m.emit(shot.event, {"actor": actor.id, "from": eye, "to": course["to"]}.merged(shot.told))
	if by == null:
		if course["wall"]:
			m.emit("wall", {"at": course["to"]})
		return false
	if course["sought"]:
		Sorcerer.sought(m, actor)
	var flown := {"clean": course["clean"], "gap": roundi(course["gap"] * 100.0)}
	if by is String:
		if by == "rope":
			m._hit_rope(actor, shot.name, shot.dice[0], shot.dice[1], shot.dice[2], shot.arm, false, flown)
		else:
			m._hit_brace(actor, by, shot.name, shot.dice[0], shot.dice[1], shot.dice[2], shot.arm, false, flown)
		return false
	var target: Actor = m.actors[by]
	at["stood"] = target.position
	return _strike(m, actor, target, shot, flown, course["long"])


static func _strike(m: Node, actor: Actor, target: Actor, shot: RefCounted, flown: Dictionary, long: bool) -> bool:
	return m.Blows.strike(m, actor, target, shot.name, shot.dice[0], shot.dice[1], shot.dice[2], true, shot.options.merged({"flown": flown, "dis": long}, true))


## A second arrow that goes on by itself into somebody beside the first foe: as clean as the first.
static func onward(m: Node, actor: Actor, target: Actor, shot: RefCounted, clean: String) -> bool:
	m.emit(shot.event, {"actor": actor.id, "from": actor.eye(), "to": target.eye()}.merged(shot.told))
	return _strike(m, actor, target, shot, {"clean": clean, "gap": 0}, actor.eye().distance_to(target.eye()) > shot.near)


## A ray nobody has pointed anywhere since goes the way of the one before it, after the same body.
static func follow(m: Node, actor: Actor, at: Dictionary) -> void:
	actor.moment = m.tick
	var target: Actor = m.actors.get(at["target"])
	if target != null:
		at["aim"] += target.position - at["stood"]


## For the player's screen, before the shot: the ranges of what the left button would loose now, whether the
## hands tremble, whether a miss will be turned back, and for everything it may meet, the number of a foe,
## "rope" or the name of a brace, [the bonus, advantage, disadvantage]. {} when the left button looses nothing.
## Nothing is spent. A foe the hero does not see is not in it.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	if m.combat != Combat.NEW or not hero.can_act():
		return {}
	var shot: RefCounted = m.Strikes.from_afar(m, hero)
	if shot == null:
		return {}
	return {"arm": shot.arm, "near": shot.near, "far": shot.far, "shakes": m.Blows.hostile_adjacent(m, hero), "seeks": Sorcerer.seeks(hero), "odds": _odds(m, hero, shot)}


## What speaks for this shot and against it, whoever it meets: id -> [the bonus, advantage, disadvantage].
static func _odds(m: Node, actor: Actor, shot: RefCounted) -> Dictionary:
	var out := {}
	var options: Dictionary = shot.options.merged({"dis": false}, true) # how far it is, the path says
	for foe: Actor in m.actors.values():
		if foe.is_foe() and foe.in_fight() and foe.hidden <= 0 and Ailments.sees(actor, foe):
			var blow: RefCounted = m.Blows.foreseen(m, actor, foe, options, true)
			out[foe.id] = [Hand.worth(m, actor, m.Blows.bonus_of(m, blow)), blow.advantage, blow.disadvantage]
	for id: String in _things(m, shot):
		var odds: Array[bool] = m.Blows.thing_odds(m, actor, true)
		out[id] = [Hand.worth(m, actor, m.Blows.thing_bonus(m, actor, shot.arm, true)[0]), odds[0], odds[1]]
	return out


## The rope and the braces this shot can harm: an arrow only goes through hemp, poison and thought do nothing to either.
static func _things(m: Node, shot: RefCounted) -> Array[String]:
	var out: Array[String] = []
	if shot.options.get("type", "") in ["poison", "psychic"]:
		return out
	if m.cargo == "intact" and not Arms.looses(shot.arm):
		out.append("rope")
	for id: String in Map.BRACES:
		if m.mission.braces.get(id, 0) > 0:
			out.append(id)
	return out


static func _spot(id: String) -> Vector3:
	return C.ROPE_POINT if id == "rope" else Map.BRACES[id]["point"]
