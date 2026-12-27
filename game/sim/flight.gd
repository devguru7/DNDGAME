extends RefCounted
## The new way of fighting, on the server: a shot, of the left button or of another key, goes where the
## player looks and strikes whom it meets there. The path is core/flight.gd, its numbers core/hand.gd; a
## shot is made by whoever looses it, see sim/shots.gd. An arrow of the lookout or of the raised dead goes the
## same path without a hand: when and whether it wounds is up to them. Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Flight := preload("res://core/flight.gd")
const HandRules := preload("res://core/hand.gd")
const Map := preload("res://core/map.gd")
const Way := preload("res://sim/way.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Hand := preload("res://sim/hand.gd")
const Past := preload("res://sim/past.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")


## Where this shot will go, before it is paid for: Flight.course is kept in the mark until loose(), so
## that what the hero gives away by paying, hiding for one, changes nothing of what the screen has promised.
static func reckon(m: Node, actor: Actor, at: Dictionary, shot: RefCounted) -> void:
	if at.has("flies"):
		at["course"] = _course(m, actor, at, shot)


## The mark of a shot whose way decides whether it is loosed at all: already reckoned, and "passes" is the
## foe it meets or misses closely, null when there is none.
static func aimed(m: Node, actor: Actor, shot: RefCounted, aim: Vector3) -> Dictionary:
	var at := {"target": 0, "rope": false, "brace": "", "aim": aim, "flies": true}
	reckon(m, actor, at, shot)
	at["passes"] = m.actors[at["course"]["by"]] if at["course"]["by"] is int else null
	return at


## Why such a shot is not loosed at all, or "".
static func refuses(actor: Actor, at: Dictionary, shot: RefCounted) -> String:
	return Flight.refusal(at["course"], actor.eye().distance_to(at["aim"]), shot.far, shot.keeps, shot.things)


static func _course(m: Node, actor: Actor, at: Dictionary, shot: RefCounted) -> Dictionary:
	var eye := actor.eye()
	var odds := _odds(m, actor, shot)
	var marks: Array = []
	for foe: Actor in m.actors.values():
		if foe.is_foe() and foe.in_fight() and not Ailments.charmed_by(actor, foe): # a hand that cannot be raised at somebody looses past them
			marks.append(Flight.body(foe.id, foe.kind, Past.place(m, actor, foe), foe.prone).merged({"odds": odds.get(foe.id, [])}))
	for id: String in _things(m, shot):
		marks.append(Flight.thing(id, _spot(id)).merged({"odds": odds[id]}))
	var tick := -1
	if m.Blows.hostile_adjacent(m, actor):
		tick = actor.moment if absi(actor.moment - m.tick) <= HandRules.LATE else m.tick
	var out := Flight.course(m.get_world_3d().direct_space_state, eye, Flight.way(eye, actor.forward(), at["aim"], tick), shot.near, shot.far, marks, actor.kind, _seeks(actor, shot), Grimoire.winds(m) if Arms.looses(shot.arm) else [])
	out["adv"] = out["by"] is int and odds.get(out["by"], [0, false])[1] # for the journal: hiding is over by the time of the blow
	return out


static func _seeks(actor: Actor, shot: RefCounted) -> bool:
	return shot.options.has("spell") and Sorcerer.seeks(actor, shot.options["spell"])


## In place of the straight flight of Shots.loose, for the same mark and shot. Whom it has met is
## left in the mark: "target", "rope", "brace", "clean": how well, and "stood", where that body was.
static func loose(m: Node, actor: Actor, at: Dictionary, shot: RefCounted) -> bool:
	if not at.has("course"):
		reckon(m, actor, at, shot)
	var course: Dictionary = at["course"]
	at.erase("course") # the next ray of a volley has a way of its own
	var by: Variant = course["by"]
	var met: bool = course["clean"] != ""
	at.merge({"target": by if met and by is int else 0, "rope": met and by is String and by == "rope", "brace": by if met and by is String and by != "rope" else "", "clean": course["clean"]}, true)
	if shot.event != "":
		m.emit(shot.event, {"actor": actor.id, "from": actor.eye(), "to": course["to"]}.merged(shot.told))
	if course["wind"] and not met:
		Grimoire.swept(m, actor, 0, course["to"])
	if Arms.looses(shot.arm):
		m.Quiver.lands(m, actor, actor.eye(), course["to"], m.actors[by] if met and by is int else null)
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
	at["stood"] = Past.place(m, actor, target)
	flown["adv"] = course["adv"]
	return _strike(m, actor, target, shot, flown, course["long"])


static func _strike(m: Node, actor: Actor, target: Actor, shot: RefCounted, flown: Dictionary, long: bool) -> bool:
	shot.options.merge({"flown": flown, "dis": long}, true) # and the blow leaves its dice there
	return m.Blows.strike(m, actor, target, shot.name, shot.dice[0], shot.dice[1], shot.dice[2], true, shot.options)


## What goes on by itself into somebody beside the first foe, a second arrow or a leaping orb: as clean as
## the first was. from: where it comes from, if not from the hands.
static func onward(m: Node, actor: Actor, target: Actor, shot: RefCounted, clean: String, from := Vector3.INF) -> bool:
	from = from if from.is_finite() else actor.eye()
	var swept := Flight.gust(Grimoire.winds(m) if Arms.looses(shot.arm) else [], from, target.eye())
	m.emit(shot.event, {"actor": actor.id, "from": from, "to": swept if swept.is_finite() else target.eye()}.merged(shot.told))
	if swept.is_finite():
		Grimoire.swept(m, actor, 0, swept)
	if Arms.looses(shot.arm):
		m.Quiver.lands(m, actor, from, swept, null if swept.is_finite() else target)
	if swept.is_finite():
		return false
	return _strike(m, actor, target, shot, {"clean": clean, "gap": 0}, from.distance_to(target.eye()) > shot.near)


## A ray nobody has pointed anywhere since goes the way of the one before it, after the same body.
static func follow(m: Node, actor: Actor, at: Dictionary) -> void:
	actor.moment = m.tick
	var target: Actor = m.actors.get(at["target"])
	if target != null:
		at["aim"] += target.position - at["stood"]


# --- without a player's hand ---------------------------------------------------

## The point the lookout and the raised dead send an arrow at.
static func sights(target: Actor) -> Vector3:
	return target.position + Vector3(0, Flight.LYING / 2, 0) if target.prone else target.eye()


## The whole way of such an arrow, see Flight.course: straight from the eyes, and the first body in it takes the
## arrow, whoever it was meant for. It does not fall, a wall and a wall of wind stop it. Only looks. those: who may be
## met; a foe is as wide as it is, for the others aside says how many metres from the body are still a hit. winds: the walls of
## wind in its way.
static func arrow(m: Node, source: Actor, way: Vector3, far: float, those: Array, aside := 0.0, winds: Array = Grimoire.winds(m)) -> Dictionary:
	var marks: Array = []
	for one: Actor in those:
		if one.in_fight() and not Ailments.charmed_by(source, one): # past them, as a hero's shot goes
			var mark := Flight.body(one.id, one.kind, one.position, one.prone) if one.is_foe() else Flight.figure(one.id, one.position, one.tall, one.prone, aside)
			marks.append(mark.merged({"odds": []}))
	return Flight.course(m.get_world_3d().direct_space_state, source.eye(), way, INF, far, marks, "", false, winds)


## Told of an arrow that has met nobody: the wind has it.
static func lost(m: Node, source: Actor, course: Dictionary) -> void:
	if course["wind"] and course["by"] == null:
		Grimoire.swept(m, source, 0, course["to"])


# --- told beforehand -----------------------------------------------------------

## For the player's screen, before the shot: the ranges of what the left button would loose now, whether the
## hands tremble, whether a miss will be turned back, and for everything it may meet, the number of a foe,
## "rope" or the name of a brace, [the bonus, advantage, disadvantage]; "past": whom it goes past, those the hero is
## charmed by. {} when the left button looses nothing. Nothing is spent. A foe the hero does not see is not in it.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	var shot: RefCounted = m.Strikes.from_afar(m, hero) if Way.chosen(m, hero, "attack") and hero.can_act() else null
	return _told(m, hero, shot) if shot != null else {}


## The same of every shot of the other keys: the ability, the gift or the spell of the book -> as above.
static func foretells_keys(m: Node, hero: Actor) -> Dictionary:
	var out := {}
	var shots := keys(m, hero) if m.combat == Combat.NEW and hero.can_act() else {}
	for id: String in shots:
		if not Way.chosen(m, hero, "attack" if Arms.wields(shots[id].arm) else "spell"):
			continue
		out[id] = _told(m, hero, shots[id])
	return out


static func _told(m: Node, hero: Actor, shot: RefCounted) -> Dictionary:
	return {"arm": shot.arm, "near": shot.near, "far": shot.far, "shakes": m.Blows.hostile_adjacent(m, hero), "seeks": _seeks(hero, shot), "keeps": shot.keeps, "things": shot.things, "odds": _odds(m, hero, shot),
		"past": m.actors.values().filter(func(foe: Actor) -> bool: return Ailments.charmed_by(hero, foe)).map(func(foe: Actor) -> int: return foe.id)}


## What the other keys would send flying now, each made by whoever looses it: id -> the shot. What there is
## nothing left for is not here, and the server says why at the press.
static func keys(m: Node, hero: Actor) -> Dictionary:
	var out := {}
	if hero.form != "":
		return out
	match hero.kind:
		"barbarian":
			if hero.hatchets > 0:
				out["hatchet"] = m.Powers.thrown("handaxe", "hatchet")
		"monk":
			if hero.daggers > 0:
				out["dagger"] = m.Powers.thrown("thrown_dagger", "dagger")
		"sorcerer":
			out["chromatic_orb"] = Sorcerer.orb(m, hero)
		"warlock":
			var rays: RefCounted = m.Warlock.by_key(hero)
			if rays != null:
				out["scorching_ray"] = rays
	out.merge(m.Kindred.darts(hero))
	out.merge(Grimoire.bolts(m, hero))
	return out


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


## The rope and the braces this shot can harm: an arrow only goes through hemp, poison and thought do nothing
## to either, and some shots are meant for the living alone.
static func _things(m: Node, shot: RefCounted) -> Array[String]:
	var out: Array[String] = []
	if not shot.things or shot.options.get("type", "") in ["poison", "psychic"]:
		return out
	if m.cargo == "intact" and not Arms.looses(shot.arm):
		out.append("rope")
	for id: String in Map.BRACES:
		if m.mission.braces.get(id, 0) > 0:
			out.append(id)
	return out


static func _spot(id: String) -> Vector3:
	return C.ROPE_POINT if id == "rope" else Map.BRACES[id]["point"]
