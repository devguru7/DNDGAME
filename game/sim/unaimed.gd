extends RefCounted
## The new way of fighting, on the server: a blow no player points, of a foe, whoever leads it, of whoever
## follows a hero, and of a hero whose setting strikes at whoever leaves. There is no d20: a blow that has found somebody lands, and the chance the
## rules would give it says how much of the damage comes through. Getting away before it comes is the
## business of sim/threats.gd. The formula is core/hand.gd, the other steps of the blow sim/blows.gd.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Finale := preload("res://core/finale.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Bard := preload("res://sim/bard.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Guard := preload("res://sim/guard.gd")
const Way := preload("res://sim/way.gd")
const Hand := preload("res://sim/hand.gd")
const Powers := preload("res://sim/powers.gd")
const Reactions := preload("res://sim/reactions.gd")


## Whether this blow goes so; a hero who meets blows by the dice is thrown at (sim/guard.gd), and who has chosen the dice throws them for a blow after somebody too. A hero's other ones that turn to their target by themselves keep the d20.
static func leads(m: Node, source: Actor, target: Actor, options: Dictionary) -> bool:
	return m.combat == Combat.NEW and not Guard.dices(m, source, target) and (not source.is_hero() or options.get("reaction", false) and not Way.dices(m, source, "attack"))


## In place of Blows.decide, for the same fields of the blow. bonus: all there is to hit without the dice.
## The answers that turn a blow aside in the old way take a part of it here: the Shield is five more armor, a
## bard's word that much less bonus.
static func decide(m: Node, blow: RefCounted, bonus: int) -> void:
	var source: Actor = blow.source
	var target: Actor = blow.target
	var glass := Grimoire.mirrored(m, source, target) # a reflection takes the whole blow, so there is nothing to answer
	blow.hit = glass == -1
	blow.critical = blow.hit and blow.near and target.under("felled")
	var worth := Hand.worth(m, source, bonus)
	if blow.hit and target.is_hero():
		var bare := _chance(m, blow, worth)
		Reactions.raise_shield(m, target, _may_fell(blow, bare) and _chance(m, blow, worth, C.SHIELD_AC) < bare)
	if blow.hit and not target.is_foe() and _may_fell(blow, _chance(m, blow, worth)):
		worth -= Bard.cut(m, source, 0, "blow")
	blow.chance = _chance(m, blow, worth)
	blow.options["chance"] = blow.chance
	blow.told.merge({"chance": maxi(1, roundi(blow.chance * 100.0)), "ac": Powers.armor(m, target) + blow.cover, "hit": blow.hit, "crit": blow.critical})
	if glass != -1:
		blow.told["glass"] = glass


## The part of its damage this blow would come with now, before it is dealt: for whoever is asked about it. far: a shot;
## With the dice it is how likely it hits. more: armor on top of what there is, spoiled: disadvantage as well. Changes nothing.
static func foreseen(m: Node, source: Actor, target: Actor, far: bool, more := 0, spoiled := false) -> float:
	var blow: RefCounted = m.Blows.foreseen(m, source, target, {}, far)
	blow.cover = m.Blows.cover_of(m, source, target, far)
	blow.guard = Guard.armor(m, source, target)
	blow.disadvantage = blow.disadvantage or spoiled
	return _chance(m, blow, Hand.worth(m, source, m.Blows.bonus_of(m, blow)), more)


static func _chance(m: Node, blow: RefCounted, worth: float, more := 0) -> float:
	return HandRules.chance(worth, Powers.armor(m, blow.target) + blow.cover + blow.guard + more, blow.advantage, blow.disadvantage)


## Whether the worst dice would bring the target down, before anything that makes a wound smaller.
static func _may_fell(blow: RefCounted, chance: float) -> bool:
	var worst: int = Finale.blow(blow.source.stats, blow.count * blow.sides * (2 if blow.critical else 1) + blow.bonus)
	return HandRules.weighed(worst, chance) >= blow.target.hp + blow.target.temp_hp
