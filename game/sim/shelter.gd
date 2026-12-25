extends RefCounted
## The new way of fighting: nobody plays this hero just now. There are two reasons.
##
## The player has lost the line. The hero does nothing but keep out of the way, as with Dodge (sim/stance.gd asks `covers`), and foes
## and the lantern look for somebody else: neither the hero nor whoever follows it is chosen, and foes walk past as if nobody stood
## there, so it holds no door. What sweeps the floor, an arrow meant for whoever is behind and the hand of the master find it as they
## find anybody. It is no hiding place: no blow of its own begins there, a spell that has to be held goes after a while, and whoever
## comes back has it only until the first step or command, and is seen at once.
##
## The player writes in the chat or to the master. The hero eludes in the same way, but is there: foes choose it as anybody. The screen
## of the player says that words are being written, so it must not be worth a lie: it costs what Dodge costs. The hero stands, does
## nothing, has nothing in work and does not use the action it has; what it would answer a blow with, the setting answers, see sim/answers.gd.
##
## Who is at the table and who writes is said by the server, in Match.away and Match.writing. `sheltered` of the match: seat -> "gone" and
## "unseen", the ticks since when the player is away and foes pass the hero over; "back" and "until", the tick of the return and how long
## it is still kept out of harm; "words", since when the hero has stood still while the player writes.
## The numbers are core/hand.gd. Every function takes the match.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")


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


## The same with its reason, for the screen: "gone", "back", "words" or "".
static func why(m: Node, actor: Actor) -> String:
	if gone(m, actor):
		return "gone"
	var kept: Dictionary = m.sheltered.get(actor.seat, {}) if actor.is_hero() else {}
	if kept.get("until", 0) > m.tick:
		return "back"
	if kept.has("words") and m.tick >= int(kept["words"]) + HandRules.WORDS_AFTER and actor.channel_until <= m.tick and Tempo.main_ready(m, actor):
		return "words"
	return ""


## And "soon" for whoever writes but is not out of harm yet.
static func told(m: Node, actor: Actor) -> String:
	var reason := why(m, actor)
	return "soon" if reason == "" and actor.is_hero() and m.sheltered.get(actor.seat, {}).has("words") else reason


## Whether foes do not choose this one: such a hero, or a companion of one, which does not fight either.
static func passed_over(m: Node, actor: Actor) -> bool:
	var hero: Actor = actor if actor.is_hero() else m.actors.get(actor.owner_id)
	return hero != null and gone(m, hero) and m.sheltered.get(hero.seat, {}).get("unseen", 0) <= m.tick


## This hero is being played: a command, or a step.
static func stirs(m: Node, hero: Actor) -> void:
	var kept: Dictionary = m.sheltered.get(hero.seat, {}) if hero != null and hero.is_hero() else {}
	if kept.has("until"):
		kept["until"] = 0
	if kept.has("words"):
		kept["words"] = m.tick


## Every tick, before anybody moves.
static func step(m: Node) -> void:
	if m.combat != Combat.NEW: # it may have been chosen a moment ago, in the room
		m.sheltered.clear()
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
		else:
			if hero.seat not in m.writing:
				kept.erase("words")
			elif not kept.has("words"):
				kept["words"] = m.tick
				m.sheltered[hero.seat] = kept
			if hero.wish.length() > 0.1:
				stirs(m, hero)
			if m.tick >= int(kept.get("back", m.tick)) + HandRules.BACK_AGAIN:
				kept.erase("back")
				kept.erase("until")
			if kept.is_empty():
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
