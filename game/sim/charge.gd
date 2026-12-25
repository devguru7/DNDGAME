extends RefCounted
## The new way of fighting: a hero who runs straight at a foe, and whom that throws down. A boss falls to nobody else.
## The numbers are core/hand.gd, the reckoning is core/footing.gd, which the hint under the crosshair asks as well.
## Whatever throws a body down with a blow asks here. Every function takes the match.

const Combat := preload("res://core/combat.gd")
const Footing := preload("res://core/footing.gd")
const Actor := preload("res://sim/actor.gd")


## Everybody has made the step of this tick. before: where each body was. A roll and a crawl are no run, a dash is one.
static func step(m: Node, before: Dictionary) -> void:
	if m.combat != Combat.NEW:
		return
	for hero: Actor in m._heroes():
		if hero.prone or hero.dodge_until >= m.tick:
			hero.run_up = []
		elif hero.moving and (hero.ran or hero.dash_until > m.tick):
			hero.run_up = Footing.run_on(hero.run_up, before[hero.id], hero.position, m.tick)


static func _rooted(m: Node, source: Actor, foe: Actor) -> bool:
	return Footing.rooted(m.combat, foe.kind, foe.position, source.run_up, m.tick)


## Why a shove of this one would not throw that one down, or "".
static func holds(m: Node, source: Actor, foe: Actor) -> String:
	return Footing.holds(foe.prone, foe.steady_until, m.tick, _rooted(m, source, foe))


## Whether a blow that has landed does.
static func falls(m: Node, source: Actor, foe: Actor) -> bool:
	return Footing.falls(m.combat, foe.prone, foe.steady_until, m.tick, _rooted(m, source, foe))
