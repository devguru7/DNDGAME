extends RefCounted
## The new way of fighting: the will of a boss. A save it has failed, and by which it would lose an action or fall, becomes a
## good one, three times in a scene; a wound and a lesser nuisance are never worth it. The server spends it by itself, whoever
## plays the body, and everybody sees how much is left. And a boss is stunned for a moment only.
## Whoever makes a foe save against such a thing asks here right after the save. Every function takes the match.

const C := preload("res://core/config.gd")
const Boss := preload("res://core/boss.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")

const FALL := "fall"
const ACT := "act"


## roll: of Powers.save, it is put right here. what: what the save was against, one of the words above.
static func turn(m: Node, foe: Actor, roll: Dictionary, what: String) -> void:
	if roll["saved"] or what == FALL and foe.prone or Boss.will(m.combat, foe.kind, foe.will_used) == 0:
		return
	foe.will_used += 1
	roll["saved"] = true
	m.emit("will", {"actor": foe.id, "what": what, "left": Boss.will(m.combat, foe.kind, foe.will_used)})


## Whether a stunning blow is worth trying: not on a boss that has just been stunned.
static func stunnable(m: Node, foe: Actor) -> bool:
	return not Boss.is_one(m.combat, foe.kind) or Boss.undazed(foe.daze_at, m.tick) == ""


static func stun(m: Node, source: Actor, foe: Actor) -> void:
	var boss := Boss.is_one(m.combat, foe.kind)
	if boss:
		foe.daze_at = m.tick + HandRules.BOSS_DAZE + HandRules.BOSS_DAZE_AGAIN
	Ailments.afflict(m, foe, "stunned", source.id, HandRules.BOSS_DAZE if boss else C.ROUND)
