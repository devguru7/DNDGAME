extends RefCounted
## Whether this hero does this sort of thing by hand or by the dice, see core/ways.gd. The one place that is asked about it: what the
## match itself is like, the long wind-ups, the leaps, the breath, the arrows on the floor, stays with Match.combat.
## The choice is fixed by the command, before the dice and before the swing: a command may name another way for itself alone ("way"),
## and what goes on from it, the rays of a volley or a swing asked for early, goes on in the same way.
## Every function takes the match.

const Combat := preload("res://core/combat.gd")
const Ways := preload("res://core/ways.gd")
const Actor := preload("res://sim/actor.gd")

const DEEDS := {"attack": "attack", "shove": "attack", "skill": "spell", "spell": "spell", "kin": "spell", "item": "attack"} # command -> the sort of deed it is


## Whether what this body is doing now is done by hand. Foes and companions of the new way never throw to hit; in the old way
## everybody does.
static func by_hand(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and (not actor.is_hero() or actor.deed == Ways.HANDS)


## The same of a sort of deeds that is not a command of the hero's own: "guard" and "check", and what the screen is told beforehand.
static func chosen(m: Node, actor: Actor, sort: String) -> bool:
	return m.combat == Combat.NEW and (not actor.is_hero() or actor.ways[sort] == Ways.HANDS)


## A command begins, or a swing asked for a moment ago: the way it names is its own, else it is the chosen one.
static func begins(actor: Actor, kind: String, data: Dictionary) -> void:
	if DEEDS.has(kind) and actor.is_hero():
		var named: Variant = data.get("way", "")
		actor.grade = str(data.get("graded", ""))
		actor.deed = named if named is String and Ways.NAMES.has(named) else actor.ways[DEEDS[kind]]


## The player's choice for one sort of deeds, or for all of them with "all".
static func choose(actor: Actor, sort: String, way: String) -> String:
	if not Ways.NAMES.has(way) or sort != "all" and not Ways.SORTS.has(sort):
		return "Такого способа нет"
	for one: String in Ways.SORTS if sort == "all" else [sort]:
		actor.ways[one] = way
	return ""
