extends RefCounted
## Whether this hero does this sort of thing by hand or by the dice, see core/ways.gd. The one place that is asked about it: what the
## match itself is like, the long wind-ups, the leaps, the breath, the arrows on the floor, stays with Match.combat.
## The choice is fixed by the command, before the dice and before the swing: a command may name another way for itself alone ("way"),
## and what goes on from it, the rays of a volley or a swing asked for early, goes on in the same way.
## Every function takes the match.

const Abilities := preload("res://core/abilities.gd")
const Combat := preload("res://core/combat.gd")
const Ways := preload("res://core/ways.gd")
const Actor := preload("res://sim/actor.gd")

const DEEDS := {"attack": "attack", "shove": "attack", "skill": "attack", "spell": "spell", "kin": "spell", "item": "attack"} # command -> the sort of deed it is; a key of the class may be a spell too


## The way of this sort of deeds for this hero, with the rule of the table and the word for one deed.
static func of(m: Node, actor: Actor, sort: String) -> String:
	return Ways.now(actor.ways, m.table, actor.once, sort)


## Whether what this body is doing now is done by hand. Foes and companions of the new way never throw to hit; in the old way
## everybody does.
static func by_hand(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and (not actor.is_hero() or actor.deed == Ways.HANDS)


## The same of a sort of deeds that is not a command of the hero's own: "guard" and "check", and what the screen is told beforehand.
static func chosen(m: Node, actor: Actor, sort: String) -> bool:
	return m.combat == Combat.NEW and (not actor.is_hero() or of(m, actor, sort) == Ways.HANDS)


## The same way round: this hero throws dice for it, in the new way of the world.
static func dices(m: Node, actor: Actor, sort: String) -> bool:
	return m.combat == Combat.NEW and actor.is_hero() and of(m, actor, sort) == Ways.DICE


static func by_dice(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and not by_hand(m, actor)


## A command begins, or a swing asked for a moment ago: the way it names is its own, else it is the chosen one. Returns the command with it.
static func begins(m: Node, actor: Actor, kind: String, data: Dictionary) -> Dictionary:
	if DEEDS.has(kind) and actor.is_hero():
		var named: Variant = data.get("way", "")
		actor.grade = str(data.get("graded", ""))
		var magic: bool = kind == "skill" and actor.form == "" and Abilities.ALL.get(Abilities.by_key(actor.kind, int(data.get("n", 0)), bool(data.get("alt", false))), {}).has("circle")
		actor.deed = of(m, actor, "spell" if magic else DEEDS[kind])
		if named is String and Ways.NAMES.has(named) and m.table == "each":
			actor.deed = named
		return data.merged({"way": actor.deed}, true) # a swing that waits for its turn comes in the same way
	return data


## A deed has begun: the word for one of them is spent.
static func done(actor: Actor, kind: String) -> void:
	if DEEDS.has(kind):
		actor.once = false


## The next deed the other way, or as ever again.
static func flip(m: Node, actor: Actor, value: bool) -> String:
	if m.combat != Combat.NEW:
		return "Кубик или руки выбирают только в новом бою"
	if m.table != "each":
		return "Правило мастера: %s" % str(Ways.TABLES[m.table]).to_lower()
	actor.once = value
	return ""


## The player's choice for one sort of deeds, or for all of them with "all".
static func choose(actor: Actor, sort: String, way: String) -> String:
	if not Ways.NAMES.has(way) or sort != "all" and not Ways.SORTS.has(sort):
		return "Такого способа нет"
	for one: String in Ways.SORTS if sort == "all" else [sort]:
		actor.ways[one] = way
	return ""
