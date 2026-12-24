extends RefCounted
## What a creature does out of its turn, in answer to somebody else: the shield raised beside a friend,
## the word Shield, a step aside, the strike at whoever walks out of reach. The reactions of the other
## classes, of the kinds and of the things lie in their own files. All go the same way: `ready`, then
## what this answer needs, then `agrees`, then `spend`. Whether to react is decided in `agrees` and
## nowhere else, and it is asked last, when there is something to answer. In the new way of fighting the
## player has been asked before that, by sim/answers.gd, which needs to know beforehand what would help:
## the functions called may_... say it, and change nothing.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Forms := preload("res://core/forms.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Monk := preload("res://sim/monk.gd")
const Powers := preload("res://sim/powers.gd")


## Able to act, and has not reacted for a while.
static func ready(m: Node, actor: Actor) -> bool:
	return actor.can_act() and Tempo.reaction_ready(m, actor)


## Whether it answers now. what: a word from the rows of C.REACTIONS, or from C.REACTIONS_ANY. worth:
## whether the answer would change anything; the careful settings do not waste it. about: "source", the number of
## whoever is answered, and what else the same call needs to be made again later. Spends nothing.
static func agrees(m: Node, actor: Actor, what: String, worth := true, about := {}) -> bool:
	if not actor.is_hero():
		return true # a monster has no settings
	if m.Answers.asks(m, actor) and m.Answers.decides(m, what):
		return m.Answers.given(m, actor, what, about)
	if C.REACTIONS_ANY.has(what):
		return C.REACTIONS_ANY[what] or actor.react != "off"
	for way: Array in C.REACTIONS[actor.kind]:
		if way[0] == actor.react:
			return what in way[2] and (worth or actor.react not in C.REACTIONS_CAREFUL)
	return false


static func spend(m: Node, actor: Actor, what: String, target: int = 0) -> void:
	Tempo.spend_reaction(m, actor)
	m.emit("reaction", {"actor": actor.id, "what": what, "target": target})


# --- in answer to a blow -----------------------------------------------------

## A fighter beside the victim gives the foe's roll disadvantage.
static func protect(m: Node, source: Actor, target: Actor) -> bool:
	for other: Actor in Powers._all(m):
		if may_protect(m, other, source, target) and agrees(m, other, "protect", true, {"for": target.id}):
			spend(m, other, "прикрывает щитом", target.id)
			return true
	return false


static func may_protect(m: Node, other: Actor, source: Actor, target: Actor) -> bool:
	return other != target and other.kind == "fighter" and other.grip != "two" and ready(m, other) \
		and Reach.near(other.position, target.position) and Ailments.sees(other, source) and m.line_clear(other.eye(), source.eye())


## Shield answers a blow that lands: by default only when +5 AC turns it aside.
static func shield(m: Node, target: Actor, face: int, total: int, ac: int) -> bool:
	return raise_shield(m, target, face != 20 and total < ac + C.SHIELD_AC)


## worth: whether +5 AC would save whoever raises it.
static func raise_shield(m: Node, target: Actor, worth: bool) -> bool:
	if not may_shield(m, target) or not agrees(m, target, "shield", worth):
		return false
	target.slots[Powers.free_slot(target, 1, false) - 1] -= 1 # another creature's event: the slot lock does not apply
	target.shield_until = m.tick + C.SHIELD_TICKS
	target.hidden = 0
	spend(m, target, "накрывается «Щитом»")
	return true


static func may_shield(m: Node, target: Actor) -> bool:
	return target.kind in ["wizard", "sorcerer"] and ready(m, target) and target.shield_until <= m.tick and Powers.free_slot(target, 1, false) > 0


static func dodges(m: Node, source: Actor, target: Actor) -> bool:
	if not may_dodge(m, source, target) or not agrees(m, target, "dodge"):
		return false
	spend(m, target, "уклоняется")
	return true


static func may_dodge(m: Node, source: Actor, target: Actor) -> bool:
	return target.kind == "rogue" and ready(m, target) and Ailments.sees(target, source) and m.line_clear(target.eye(), source.eye())


# --- at whoever walks away -----------------------------------------------------

## The blow of a foe at whoever leaves it, beside those of sim/threats.gd.
const CHASE := {"kind": "chase"}


## Whether this creature would strike at someone walking out of its reach.
static func guards_reach(m: Node, actor: Actor) -> bool:
	if not ready(m, actor) or actor.prone:
		return false
	var armed: bool = m.guard_attacks and not m.Threats.shoots(actor) if actor.is_foe() else Arms.chase(actor.kind, actor.weapon) != ""
	return armed and agrees(m, actor, "leaving")


## A tick of the match: one strike at whoever walks out of reach, before they cross the line.
## before: where everybody stood a tick ago, by number.
static func step(m: Node, before: Dictionary) -> void:
	for id: int in before:
		var attacker: Actor = m.actors.get(id)
		if attacker == null or not ready(m, attacker) or m.Answers.holds(m, id, true):
			continue
		var mover := _leaver(m, attacker, before)
		if mover == null or not guards_reach(m, attacker):
			continue
		var after := mover.position
		mover.position = before[mover.id]
		if attacker.is_foe():
			m.Answers.come(m, attacker, CHASE, [mover], [])
		else:
			strike_leaving(m, attacker, mover)
		if mover.in_fight():
			mover.position = after


## The first one to have left the reach of this creature on its own feet and in its sight.
static func _leaver(m: Node, attacker: Actor, before: Dictionary) -> Actor:
	for id: int in before:
		var mover: Actor = m.actors.get(id)
		if mover == null or mover.rider != 0 or mover.is_foe() == attacker.is_foe() or not mover.moving or not mover.in_fight() \
				or not Ailments.sees(attacker, mover) or Ailments.charmed_by(attacker, mover) or mover.hidden > 0 or mover.stray or mover.disengage_until > m.tick:
			continue
		var from: Vector3 = before[id]
		if not Reach.near(attacker.position, from, mover.radius) or Reach.within(attacker.position, mover.position, mover.radius):
			continue
		if m.line_clear(attacker.eye(), from + Vector3(0, mover.eyes, 0)):
			return mover
	return null


static func strike_leaving(m: Node, attacker: Actor, mover: Actor) -> void:
	m._chased = mover.id if mover.heels_until > m.tick else 0
	_chase(m, attacker, mover)
	m._chased = 0


static func _chase(m: Node, attacker: Actor, mover: Actor) -> void:
	spend(m, attacker, "бьёт уходящего", mover.id)
	attacker.face_towards(mover.position)
	if attacker.kind == "druid" and attacker.form != "":
		var beast: Dictionary = Forms.ALL[attacker.form]
		m.Blows.strike(m, attacker, mover, beast["weapon"] + " вдогонку", beast["dice"][0], beast["dice"][1], beast["dice"][2], false, {"type": beast["harm"]})
		return
	if attacker.is_foe():
		var dice_set: Array = attacker.move("attack")["dice"]
		m.Blows.strike(m, attacker, mover, "Удар вдогонку", dice_set[0], dice_set[1], dice_set[2], false)
		return
	var key: String = Arms.CHASE[attacker.kind]
	var arm: Dictionary = Arms.ALL[key]
	var weapon: String = arm["name"]
	# A smite is a bonus action, and those belong to one's own turn: hence "reaction".
	var options := {"type": arm["harm"], "arm": key, "reaction": true, "sneak": attacker.kind == "rogue", "vex": Arms.masters(key, "vex")}
	if arm.has("to_hit"):
		options["to_hit"] = arm["to_hit"]
	match attacker.kind:
		"warlock":
			options["type"] = attacker.wound
		"monk":
			weapon = Monk.MOVES[-1][1]
			options.merge({"move": Monk.MOVES[-1][0], "series": true})
	if not m.Blows.strike(m, attacker, mover, weapon + " вдогонку", arm["dice"][0], Arms.sides(key, attacker.grip, attacker.grappling), arm["dice"][2], false, options):
		return
	if Arms.masters(key, "sap") and mover.in_fight():
		mover.sapped_until = m.tick + C.SAP_TICKS
	if attacker.kind == "monk":
		Monk.landed(m, attacker, mover)
