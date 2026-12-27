extends RefCounted
## The blow and the shot of a hero who throws dice, in the new way of fighting (sim/way.gd): a click at the foe or beside it is enough, the
## d20 with everything the rules give decides, sim/blows.gd as in the old way. Here is what that needs besides: whom a click close by is
## for, what the player is told beforehand, and the arrow that has to lie somewhere. Foes, their wind-ups and the turns are the same for all.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Reach := preload("res://core/reach.gd")
const Arms := preload("res://core/arms.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Way := preload("res://sim/way.gd")

const BESIDE := 1.5 # metres from the click to the body it may still be for


## Whom the click is for when it names nobody: the closest foe beside that point the hero can get at. by_hand: at arm's length.
static func near(m: Node, actor: Actor, at: Vector3) -> Actor:
	var best: Actor = null
	var least := BESIDE
	var shot: RefCounted = m.Strikes.from_afar(m, actor)
	for foe: Actor in m.actors.values():
		if not foe.is_foe() or not foe.in_fight() or foe.hidden > 0 or not Ailments.sees(actor, foe) or Ailments.charmed_by(actor, foe):
			continue
		var gap := Vector2(foe.position.x - at.x, foe.position.z - at.z).length() - foe.radius
		if gap < least and (m.can_strike(actor, foe) or shot != null and actor.eye().distance_to(foe.eye()) <= shot.far and m.line_clear(actor.eye(), foe.eye())):
			least = gap
			best = foe
	return best


## For the screen: foe -> [the least face that hits, 1 with advantage and -1 with disadvantage, cover]. Nothing is spent; a foe the
## hero does not see is not in it.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	var out := {}
	if not Way.dices(m, hero, "attack") or not hero.can_act():
		return out
	var near_by: Dictionary = m.Strikes.at_hand(m, hero)
	var shot: RefCounted = m.Strikes.from_afar(m, hero)
	for foe: Actor in m.actors.values():
		if not foe.is_foe() or not foe.in_fight() or foe.hidden > 0 or not Ailments.sees(hero, foe):
			continue
		var at_hand: bool = not near_by.is_empty() and m.can_strike(hero, foe, C.REACH, Reach.AROUND)
		if not at_hand and shot == null:
			continue
		var options: Dictionary = near_by if at_hand else shot.options.merged({"dis": hero.eye().distance_to(foe.eye()) > shot.near}, true)
		var blow: RefCounted = m.Blows.foreseen(m, hero, foe, options, not at_hand)
		var cover: int = m.Blows.cover_of(m, hero, foe, not at_hand)
		out[foe.id] = [clampi(m.Powers.armor(m, foe) + cover - m.Blows.bonus_of(m, blow), 2, 20), int(blow.advantage) - int(blow.disadvantage), cover]
	return out


## An arrow loosed at somebody by the dice lies where it has ended, as every arrow does here.
static func lies(m: Node, actor: Actor, shot: RefCounted, to: Vector3, hit: Actor) -> void:
	if Way.by_dice(m, actor) and Arms.looses(shot.arm):
		m.Quiver.lands(m, actor, actor.eye(), to, hit)
