extends RefCounted
## The new way of fighting: nobody plays this hero just now, because the player has lost the line. The hero does nothing but keep
## out of the way, as with Dodge (sim/stance.gd asks `covers`), and foes and the lantern look for somebody else: neither the hero
## nor whoever follows it is chosen, and foes walk past as if nobody stood there, so it holds no door. What sweeps
## the floor, an arrow meant for whoever is behind and the hand of the master find it as they find anybody. It is no hiding place:
## nothing is struck from it, a spell that has to be held goes after a while, and whoever comes back has it only until the first
## step or command, and is seen at once.
## Who is at the table is said by the server, in Match.away. `sheltered` of the match: seat -> "gone" and "unseen", the ticks since when
## the player is away and foes pass the hero over; "back" and "until", the tick of the return and how long it is still kept out of harm.
## The numbers are core/hand.gd. Every function takes the match.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")


## Whether the player of this hero is not at the table.
static func gone(m: Node, hero: Actor) -> bool:
	return m.combat == Combat.NEW and hero.is_hero() and hero.seat in m.away


## Whether there is nobody at all to play: heroes are alive, and all their players are away.
static func empty(m: Node) -> bool:
	var alive: Array = m._heroes().filter(func(hero: Actor) -> bool: return not hero.dead)
	return not alive.is_empty() and alive.all(func(hero: Actor) -> bool: return gone(m, hero))


## Whether this body eludes because of it. What hinders any eluding is looked at in Stance.eludes.
static func covers(m: Node, actor: Actor) -> bool:
	return why(m, actor) != ""


## The same with its reason, for the screen: "gone", "back" or "".
static func why(m: Node, actor: Actor) -> String:
	if gone(m, actor):
		return "gone"
	return "back" if actor.is_hero() and m.sheltered.get(actor.seat, {}).get("until", 0) > m.tick else ""


## Whether foes do not choose this one: such a hero, or a companion of one, which does not fight either.
static func passed_over(m: Node, actor: Actor) -> bool:
	var hero: Actor = actor if actor.is_hero() else m.actors.get(actor.owner_id)
	return hero != null and gone(m, hero) and m.sheltered.get(hero.seat, {}).get("unseen", 0) <= m.tick


## This hero is being played: a command, or a step.
static func stirs(m: Node, hero: Actor) -> void:
	if hero != null and hero.is_hero() and m.sheltered.has(hero.seat):
		m.sheltered[hero.seat]["until"] = 0


## Every tick, before anybody moves.
static func step(m: Node) -> void:
	if m.combat != Combat.NEW:
		return
	for hero: Actor in m._heroes():
		var kept: Dictionary = m.sheltered.get(hero.seat, {})
		if gone(m, hero):
			if not kept.has("gone"):
				m.sheltered[hero.seat] = {"gone": m.tick, "unseen": m.tick + (HandRules.FORGET_TICKS if kept.has("back") else 0)}
				_drops_all(m, hero)
			elif m.tick == int(kept["gone"]) + HandRules.LETS_GO:
				m.Powers.end_concentration(m, hero, "gone")
			_let_by(m, hero, true)
		elif kept.has("gone"):
			m.sheltered[hero.seat] = {"back": m.tick, "until": m.tick + HandRules.BACK_TICKS}
			_let_by(m, hero, false)
		elif kept.has("back"):
			if hero.wish.length() > 0.1:
				stirs(m, hero)
			if m.tick >= int(kept["back"]) + HandRules.BACK_AGAIN:
				m.sheltered.erase(hero.seat)


## Whatever was begun by hand is over: the one held, the lock, the blows that would follow by themselves.
static func _drops_all(m: Node, hero: Actor) -> void:
	m.Powers.release(m, hero)
	hero.channel_until = 0
	hero.buffered = {}
	hero.flurry = {}
	hero.beams = {}
	hero.focus = false


## Foes walk through the body, or no longer do.
static func _let_by(m: Node, hero: Actor, by: bool) -> void:
	for foe: Actor in m.actors.values():
		if foe.is_foe() and by:
			foe.add_collision_exception_with(hero)
		elif foe.is_foe():
			foe.remove_collision_exception_with(hero)
