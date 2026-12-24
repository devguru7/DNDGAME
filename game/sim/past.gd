extends RefCounted
## The new way of fighting: where the foes stood when the player pressed. The player strikes at the picture on their screen, and
## it is always a little old: a runner is a step further by the time the press gets here. So a blow and a shot of a hero
## meet a foe where it was then. How old the picture is the server reckons by the line it has measured (sim/lag.gd), never by
## the word of the client, and nothing is looked for further back than core/hand.gd says. Only places are remembered: whoever
## is dead, gone or hidden now is so for every blow, and a wall is where it is now.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Lag := preload("res://sim/lag.gd")


## A tick of the match, before anybody moves: where this one has stood until now. Whoever leaps aside, falls, is gone or
## appears elsewhere has no past: a step that has saved it is not taken back.
static func keep(m: Node, body: Actor) -> void:
	if m.combat != Combat.NEW or not body.is_foe():
		return
	if not body.in_fight() or body.dodge_until >= m.tick or not body.past.is_empty() and body.past[-1][1].distance_to(body.position) > C.TELEPORT:
		body.past.clear()
	if body.in_fight() and body.dodge_until < m.tick:
		body.past.append([m.tick - 1, body.position])
		if body.past.size() > HandRules.REMEMBERED:
			body.past.pop_front()


## What a command of this one is carried out with, for `looking` of the match: who has pressed, the tick of the picture they
## saw then, and that of the clock on their screen. {} for whoever sees everything as it is.
static func looks(m: Node, actor: Actor) -> Dictionary:
	var back := Lag.behind(m, actor) if actor != null else 0.0
	return {"hero": actor.id, "at": _back(m, back + m.kept), "clock": _back(m, HandRules.late(Lag.of(m, actor)) + m.kept)} if back > 0.0 else {}


## The same press when it has waited here for the hand to be ready: the picture is still that of the press, but not older
## than any may be.
static func waited(m: Node, looking: Dictionary) -> Dictionary:
	var most := _back(m, INF)
	return looking.merged({"at": maxf(looking["at"], most), "clock": maxf(looking["clock"], most)}, true) if not looking.is_empty() else {}


static func _back(m: Node, ticks: float) -> float:
	return m.tick - minf(ticks, HandRules.LOOK_BACK)


## What time it was for whoever acts: a foe is open as long as they saw it so.
static func clock(m: Node, actor: Actor) -> float:
	return m.looking["clock"] if m.looking.get("hero", 0) == actor.id else float(m.tick)


## Where this foe is for whoever acts: as they saw it, when it is the command of a hero that is being carried out.
static func place(m: Node, actor: Actor, foe: Actor) -> Vector3:
	if m.looking.get("hero", 0) != actor.id or foe.past.is_empty() or not foe.is_foe():
		return foe.position
	var at: float = m.looking["at"]
	var next := [m.tick, foe.position]
	for i in range(foe.past.size() - 1, -1, -1):
		var one: Array = foe.past[i]
		if one[0] <= at:
			return (one[1] as Vector3).lerp(next[1], clampf((at - one[0]) / maxf(next[0] - one[0], 1.0), 0.0, 1.0))
		next = one
	return next[1]
