extends RefCounted
## The new way of fighting: two actions of the rules any hero has, on one key. Withdrawing (Disengage) is to walk away from a
## foe without a blow after one; eluding (Dodge) is to do nothing but keep out of the way: whoever is seen strikes with
## disadvantage and Dexterity saves have advantage. Each takes the whole action, and what would give nothing is refused and
## costs nothing. The withdrawal itself is `disengage_until`, the same the abilities of the classes give, and Reactions.step
## asks for it; eluding is asked for by sim/blows.gd and by the saves in sim/powers.gd, together with that of a monk.
## A foe may withdraw too: it backs away at a walk, its face to whoever is there, and not again for a while.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Monk := preload("res://sim/monk.gd")
const Tempo := preload("res://sim/tempo.gd")
const Shelter := preload("res://sim/shelter.gd")


static func withdraw(m: Node, body: Actor) -> String:
	var why := _hinders(m, body, body.is_foe())
	if why == "" and body.disengage_until > m.tick:
		why = "Вы и так отходите: вслед не ударят"
	if why == "" and body.is_foe() and m.brains[body.id].withdraw_at > m.tick:
		why = "Отойти этот враг сможет через " + HandRules.seconds(m.brains[body.id].withdraw_at - m.tick)
	if why == "":
		why = Tempo.main_refusal(m, body)
	if why != "":
		return why
	_pay(m, body)
	body.disengage_until = m.tick + C.CUNNING_TICKS
	if body.is_foe():
		m.brains[body.id].withdraw_at = m.tick + HandRules.WITHDRAW_AGAIN
	m.emit("withdraw", {"actor": body.id})
	return ""


## The nearest hero who would strike at this foe if it just walked away, or null.
static func presses(m: Node, foe: Actor) -> Actor:
	var nearest: Actor = null
	for hero: Actor in m._heroes():
		if hero.in_fight() and hero.hidden == 0 and not hero.stray and not Shelter.passed_over(m, hero) and m.Reactions.may_guard(m, hero) \
				and Reach.near(hero.position, foe.position, foe.radius) and Ailments.sees(hero, foe) and m.line_clear(hero.eye(), foe.eye()) \
				and (nearest == null or foe.flat_distance(hero.position) < foe.flat_distance(nearest.position)):
			nearest = hero
	return nearest


## Whether this foe backs away now: no faster than at a walk.
static func backs(m: Node, foe: Actor) -> bool:
	return foe.is_foe() and foe.disengage_until > m.tick


static func elude(m: Node, hero: Actor) -> String:
	var why := _hinders(m, hero)
	if why == "" and eludes(m, hero):
		why = "Вы и так уклоняетесь"
	if why == "":
		why = Tempo.main_refusal(m, hero)
	if why != "":
		return why
	_pay(m, hero)
	hero.eluding_until = m.tick + HandRules.ELUDE_TICKS
	m.emit("elude", {"actor": hero.id})
	return ""


## Whether this body does nothing but keep out of the way: by either means, or because nobody plays it just now.
static func eludes(m: Node, actor: Actor) -> bool:
	return Monk.evades(m, actor) or (actor.eluding_until > m.tick or Shelter.covers(m, actor)) and actor.can_act() and not actor.under("still")


## After a command of this hero. stamp: Tempo.stamp before it. Whoever has struck or done anything else that takes an action or a
## bonus action no longer eludes; a reaction does not count.
static func acted(m: Node, hero: Actor, stamp: Dictionary) -> void:
	if hero.eluding_until > m.tick and not Tempo.idle_since(hero, stamp):
		_stop(m, hero, "deed")


## Every tick. Held in place, nobody eludes; what takes the senses ends it in Match.interrupt.
static func upkeep(m: Node, actor: Actor) -> void:
	if actor.eluding_until > m.tick and actor.under("still"):
		_stop(m, actor, "held")
	elif actor.eluding_until <= m.tick:
		actor.eluding_until = 0


static func _stop(m: Node, hero: Actor, why: String) -> void:
	hero.eluding_until = 0
	m.emit("elude_over", {"actor": hero.id, "why": why})


## too: whether this one may do it though it is no hero.
static func _hinders(m: Node, hero: Actor, too := false) -> String:
	if m.combat != Combat.NEW:
		return "Такое есть только в новом бою"
	if not hero.is_hero() and not too:
		return "Это могут герои"
	return "Вас что-то держит: с места не сойти" if hero.under("still") else ""


## The whole action; whatever the hands were busy with is dropped.
static func _pay(m: Node, hero: Actor) -> void:
	Tempo.spend_main(m, hero, HandRules.STANCE_PAUSE)
	hero.channel_until = 0
