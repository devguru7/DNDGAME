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
const Combat := preload("res://core/combat.gd")
const Forms := preload("res://core/forms.gd")
const HandRules := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Hand := preload("res://sim/hand.gd")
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
	return target.kind in ["wizard", "sorcerer"] and ready(m, target) and not (m.Book.reads(m, target) and "shield" in target.shut) and target.shield_until <= m.tick and Powers.free_slot(target, 1, false) > 0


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


## Whether this creature would strike at someone walking out of its reach. about: whom, see agrees: a player is asked now, and
## strikes later or not at all.
static func guards_reach(m: Node, actor: Actor, about := {}) -> bool:
	return may_guard(m, actor) and agrees(m, actor, "leaving", true, about)


static func may_guard(m: Node, actor: Actor) -> bool:
	if not ready(m, actor) or actor.prone:
		return false
	return m.guard_attacks and not m.Threats.shoots(actor) if actor.is_foe() else Arms.chase(actor.kind, actor.weapon) != ""


## A tick of the match: one strike at whoever walks out of reach, before they cross the line.
## before: where everybody stood a tick ago, by number.
static func step(m: Node, before: Dictionary) -> void:
	for id: int in before:
		var attacker: Actor = m.actors.get(id)
		if attacker == null or not ready(m, attacker) or m.Answers.holds(m, id, true):
			continue
		var mover := _leaver(m, attacker, before)
		if mover == null or not guards_reach(m, attacker, {"source": mover.id}):
			continue
		var after := mover.position
		mover.position = before[mover.id]
		if attacker.is_foe() and m.guard_attacks and m.Roll.slips(m, mover): # it has struck, and spent what it costs
			spend(m, attacker, "бьёт уходящего", mover.id)
			m.Roll.tell(m, attacker, mover)
		elif attacker.is_foe():
			attacker.guards = {}
			m.Answers.come(m, attacker, CHASE, [mover], [])
		else:
			strike_leaving(m, attacker, mover)
		if mover.in_fight():
			mover.position = after


## Whether this one would strike at that one for going away.
static func _minds(m: Node, attacker: Actor, mover: Actor) -> bool:
	return mover.rider == 0 and mover.is_foe() != attacker.is_foe() and mover.in_fight() and Ailments.sees(attacker, mover) \
		and not Ailments.charmed_by(attacker, mover) and mover.hidden == 0 and not mover.stray and mover.disengage_until <= m.tick


## The new way: a foe that crouches for a leap leaves as well, by its own will. It is gone at once, so it is struck while it still
## crouches, and a player is asked just so long before it takes off.
static func at_leaper(m: Node, body: Actor) -> void:
	for attacker: Actor in Powers._all(m):
		if ready(m, attacker) and _minds(m, attacker, body) and Reach.near(attacker.position, body.position, body.radius) and m.line_clear(attacker.eye(), body.eye()) \
				and body.windup_until > m.tick and guards_reach(m, attacker, {"source": body.id}):
			strike_leaving(m, attacker, body)


## The first one to have left the reach of this creature on its own feet and in its sight.
static func _leaver(m: Node, attacker: Actor, before: Dictionary) -> Actor:
	for id: int in before:
		var mover: Actor = m.actors.get(id)
		if mover == null or not mover.moving or not _minds(m, attacker, mover):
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


## The new way: a player strikes by hand at whoever has just left, where they stand by now. data: the command, where it is
## pointed. A miss is a blow as well, and costs the reaction. may_follow has been asked by then: without it there is no question.
static func follow(m: Node, hero: Actor, mover: Actor, data: Dictionary) -> void:
	if not agrees(m, hero, "leaving"):
		return
	var aim: Variant = data.get("aim")
	Hand.takes(m, hero, aim if aim is Vector3 and (aim as Vector3).is_finite() else hero.eye() + hero.forward() * 5.0, data)
	_chase(m, hero, mover, true)


## Whether such a blow still gets there: a step or two further than the arm, but not through a wall.
static func may_follow(m: Node, hero: Actor, mover: Actor) -> bool:
	return may_guard(m, hero) and mover.in_fight() and mover.hidden == 0 and Ailments.sees(hero, mover) and not Ailments.charmed_by(hero, mover) \
		and Reach.near(hero.position, mover.position, mover.radius + HandRules.FOLLOW) and m.line_clear(hero.eye(), mover.eye())


## by_hand: it goes where the player points, else the attacker turns to whoever leaves.
static func _chase(m: Node, attacker: Actor, mover: Actor, by_hand := false) -> void:
	spend(m, attacker, "бьёт уходящего", mover.id)
	if not by_hand:
		attacker.face_towards(mover.position)
	if attacker.is_foe():
		var dice_set: Array = attacker.move("attack")["dice"]
		m.Blows.strike(m, attacker, mover, "Удар вдогонку", dice_set[0], dice_set[1], dice_set[2], false)
		return
	var blow := chases_with(m, attacker)
	var options: Dictionary = blow["options"]
	options["hand"] = by_hand
	if not m.Blows.strike(m, attacker, mover, blow["weapon"] + " вдогонку", blow["dice"][0], blow["dice"][1], blow["dice"][2], false, options):
		return
	if options.has("arm") and Arms.masters(options["arm"], "sap") and mover.in_fight():
		m.Blows.sap(m, mover)
	if attacker.kind == "monk":
		Monk.landed(m, attacker, mover)


## The blow of a hero at whoever leaves: {"weapon": its name, "dice", "options": as for Blows.strike}.
static func chases_with(m: Node, attacker: Actor) -> Dictionary:
	# In the new way it is one blow with those of the left button, though the other body is out of reach by then.
	var also := {"near": true, "reaction": true} if m.combat == Combat.NEW else {}
	if attacker.kind == "druid" and attacker.form != "":
		var beast: Dictionary = Forms.ALL[attacker.form]
		return {"weapon": beast["weapon"], "dice": beast["dice"], "options": {"type": beast["harm"]}.merged(also)}
	var key: String = Arms.CHASE[attacker.kind]
	if attacker.kind == "druid" and m.combat == Combat.NEW: # the staff under its spell; forgotten in the old way, see PROGRESS.md, 2
		key = m.Strikes.at_hand(m, attacker).get("arm", key)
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
	return {"weapon": weapon, "dice": [arm["dice"][0], Arms.sides(key, attacker.grip, attacker.grappling), arm["dice"][2]], "options": options.merged(also)}
