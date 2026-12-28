extends RefCounted
## The defence of a hero who throws dice, in the new way of fighting (sim/way.gd): the blow of a foe that has got to him is a d20 with
## its bonus against his armor and the few points of Ways.DICE_GUARD, with advantage and disadvantage, and by hand it is a part of the damage (sim/unaimed.gd). A block and
## a roll still save him, before anything is thrown; out of a marked place he walks himself.
## Every function takes the match.

const Ways := preload("res://core/ways.gd")
const Actor := preload("res://sim/actor.gd")
const Way := preload("res://sim/way.gd")


## A foe raises its arm: how each hero meets that blow is settled now, whatever they choose before it lands.
static func notes(m: Node, body: Actor) -> void:
	body.guards = {}
	for hero: Actor in m._heroes():
		body.guards[hero.id] = Way.dices(m, hero, "guard")


## Whether this blow at this one is thrown. What comes with no arm raised beforehand, a blow at whoever leaves, asks for the choice of now.
static func dices(m: Node, source: Actor, target: Actor) -> bool:
	return target.is_hero() and not source.is_hero() and bool(source.guards.get(target.id, Way.dices(m, target, "guard")))


## The armor on top of his own.
static func armor(m: Node, source: Actor, target: Actor) -> int:
	return Ways.guard(int(target.stats["ac"])) if dices(m, source, target) else 0
