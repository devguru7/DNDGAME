extends RefCounted
## The new way of fighting over a slow line: what a player has pressed in time gets here late, so a blow that has found them
## waits for it a little, never longer than the line itself takes. How slow it is the server measures (net/server.gd), the numbers
## and what the screen makes of them are core/hand.gd. The blow that waits lies with the others in sim/answers.gd. For whoever sits
## in the same room, or is not at the table, or has no player at all, nothing waits.
## Every function takes the match.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")


## In ticks, there and back.
static func of(m: Node, hero: Actor) -> float:
	return m.lags.get(hero.seat, 0.0) if m.combat == Combat.NEW and hero.is_hero() and hero.seat not in m.away else 0.0


## How old, in ticks, the picture was in which the player of this hero has pressed what comes now, see sim/past.gd. 0 for
## whoever has no screen here: the server tells of a line, slow or not, only for those at the table.
static func behind(m: Node, hero: Actor) -> float:
	return HandRules.behind(of(m, hero)) if m.combat == Combat.NEW and hero.is_hero() and m.lags.has(hero.seat) and hero.seat not in m.away else 0.0


static func hold(m: Node, hero: Actor) -> int:
	return HandRules.hold(of(m, hero))


## Those a blow that has come has to wait for: number -> the tick it waits no longer.
static func waits(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor], came: int) -> Dictionary:
	var out := {}
	if m.combat != Combat.NEW or not m.guard_attacks:
		return out
	for victim in victims:
		var until := came + hold(m, _player(m, victim))
		if waited(m, victim, body, threat, came, until):
			out[victim.id] = until
	return out


## Whether a press of this one that would have been in time may still come, or the last steps out of it: on their own screen whoever
## walks is already where these lead. Whoever has met the blow needs neither.
static func waited(m: Node, victim: Actor, body: Actor, threat: Dictionary, came: int, until: int) -> bool:
	var hero := _player(m, victim)
	return m.tick < until and of(m, hero) > 0.0 and hero.can_act() and not m.Block.stands(m, victim, body, threat, came) \
		and (hero.moving and strides(m, victim, came - 1) or maxf(hero.block_at, hero.rolled_at) <= came and (m.Roll.may(m, hero) or m.Block.may(m, victim, body, threat)))


## Whether the steps that come now were made before the end of the strip on the player's screen.
static func strides(m: Node, victim: Actor, came: int) -> bool:
	return m.tick <= came + HandRules.strides(of(m, _player(m, victim)))


## A steed goes where its rider leads it.
static func _player(m: Node, victim: Actor) -> Actor:
	return m.actors.get(victim.rider, victim)
