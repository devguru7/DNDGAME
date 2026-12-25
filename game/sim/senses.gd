extends RefCounted
## The new way of fighting: whether this foe knows of this one. Eyes see to one side only, ears all around but not far, and
## whatever is only heard is looked into, not struck at. Whoever has been noticed stays so for as long as the foe remembers
## (`memory` in C.MONSTERS): nobody vanishes in the middle of a fight by running round it.
##
## sim/brain.gd asks whom to choose, sim/powers.gd whether a hero may hide, and the screen is told the same. Whoever cannot be
## seen at all, in the dark or invisible, is fought by the ear. In the old way everybody sees all around: nobody asks here then.
## The numbers are core/hand.gd. Every function takes the match; the foe's own memory lies in its brain: `known`, `pricked_until`,
## `noticed_at`, `gaze`. When the master plays the body, it remembers nobody.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Mail := preload("res://sim/mail.gd")

const HEARS := "hears"
const SEES := "sees"
## Why there is no hiding here.
const EXPOSED := "Вас видят: уйдите за укрытие или врагу за спину"


static func leads(m: Node) -> bool:
	return m.combat == Combat.NEW


static func _brain(m: Node, foe: Actor) -> RefCounted:
	return null if foe.id == m.gm_body else m.brains.get(foe.id)


# --- the eyes ---------------------------------------------------------------------

## Whether it can be the one to choose: seen, or heard where eyes are of no use.
static func finds(m: Node, foe: Actor, who: Actor) -> bool:
	return (_before(m, foe, who) if Ailments.sees(foe, who) else hears(m, foe, who)) and m.line_clear(foe.eye(), who.eye())


## Whether the foe has this one before its eyes. low: the body is looked for too, not the eyes alone.
static func watches(m: Node, foe: Actor, who: Actor, low := false) -> bool:
	return heeds(m, foe, who) and (m.line_clear(foe.eye(), who.eye()) or low and m.line_clear(foe.eye(), who.at_height(0.8)))


## The same but for walls: near enough and on the side it looks to, or noticed already, or in the light of the lantern.
static func heeds(m: Node, foe: Actor, who: Actor) -> bool:
	return Ailments.sees(foe, who) and _before(m, foe, who)


static func _before(m: Node, foe: Actor, who: Actor) -> bool:
	return foe.flat_distance(who.position) <= _far(m, foe, float(foe.stats["sight"])) \
		and (ahead(foe, who) or knows(m, foe, who) or _lit(m, who))


static func ahead(foe: Actor, who: Actor) -> bool:
	return Reach.ahead(foe.position, foe.forward(), who.position, HandRules.SIGHT_SIDE)


## Whether a hidden one may be noticed at all: only by eyes that are turned to it.
static func searches(m: Node, foe: Actor, who: Actor) -> bool:
	return heeds(m, foe, who) and (ahead(foe, who) or _lit(m, who)) and m.line_clear(foe.eye(), who.eye())


## Noticed not long ago.
static func knows(m: Node, foe: Actor, who: Actor) -> bool:
	var brain := _brain(m, foe)
	return brain != null and brain.known.get(who.id, 0) > m.tick


static func _lit(m: Node, who: Actor) -> bool:
	return m.hazards.any(func(threat: Dictionary) -> bool: return threat["kind"] == "beam" and who in m.Threats.in_light(m, threat))


## An errand and an answered roll call dull the eyes and the ears alike.
static func _far(m: Node, foe: Actor, far: float) -> float:
	var brain := _brain(m, foe)
	return far if brain == null else brain.dulled(far, m.tick)


## The foe that has this hero before its eyes, so that there is no hiding, or null.
static func watcher(m: Node, hero: Actor) -> Actor:
	for foe: Actor in m.actors.values():
		if foe.is_foe() and foe.can_act() and watches(m, foe, hero, true) and not m.Kindred.behind_somebody(m, foe, hero):
			return foe
	return null


# --- the ears ---------------------------------------------------------------------

## From how many metres this one is heard.
static func noise(m: Node, who: Actor) -> float:
	if who.hidden > 0 or who.stray or m.Grimoire.hushed(m, who):
		return 0.0
	if who.loud_until > m.tick or who.moving and (who.ran or who.dash_until > m.tick):
		return HandRules.NOISES["loud"]
	if not who.moving:
		return HandRules.NOISES["still"]
	return HandRules.NOISES["walk" if Mail.rattles(m, who) == "" else "mail"]


static func hears(m: Node, foe: Actor, who: Actor) -> bool:
	return _carries(m, foe, who, _far(m, foe, noise(m, who)))


## Whether a sound this one makes gets to the foe: through a wall it goes half as far.
static func _carries(m: Node, foe: Actor, who: Actor, loud: float) -> bool:
	var away := foe.position.distance_to(who.position)
	return away <= loud and not foe.has("deafened") and not m.Grimoire.hushed(m, foe) and (away <= loud * HandRules.THROUGH_WALL or m.line_clear(foe.eye(), who.eye()))


## A command of this one has been carried out: a blow and words of a spell are heard for a moment.
static func obeyed(m: Node, actor: Actor, kind: String, data: Dictionary) -> void:
	var loud := false
	match kind:
		"attack", "shove":
			loud = true
		"skill":
			loud = m._speaks(actor, kind, data)
		"spell":
			loud = not m.Grimoire.G.ALL.get(str(data.get("id", "")), {}).get("mute", false)
		"kin":
			loud = str(data.get("id", "")) not in m.Kindred.QUIET
	if loud and leads(m):
		actor.loud_until = m.tick + HandRules.LOUD_TICKS


# --- what comes of it -------------------------------------------------------------

## The eyes of this foe have just gone over everybody. seen: whom it may strike at. fresh: it had nobody before.
static func looked(m: Node, foe: Actor, seen: Array[Actor], fresh: bool) -> void:
	var brain := _brain(m, foe)
	if brain == null:
		return
	if brain.target_id == 0:
		listen(m, foe)
	elif fresh and not knows(m, foe, m.actors[brain.target_id]):
		cries(m, foe, m.actors[brain.target_id])
	for who: Actor in seen: # what is known is not learnt anew: behind its back it is forgotten in time
		if ahead(foe, who) or hears(m, foe, who) or _lit(m, who):
			brain.known[who.id] = m.tick + int(foe.stats["memory"])


## A foe with nobody to strike at listens: it turns to whoever is nearest of those it hears, and goes to look.
static func listen(m: Node, foe: Actor) -> void:
	var brain := _brain(m, foe)
	var nearest: Actor = null
	for who: Actor in m.actors.values():
		if not brain.may_choose(m, foe, who) or nearest != null and foe.position.distance_to(who.position) >= foe.position.distance_to(nearest.position):
			continue
		if hears(m, foe, who):
			nearest = who
	if nearest != null:
		hark(m, foe, nearest.position, m.tick + int(foe.stats["memory"]))


## Something has happened there: a foe that was at peace first stops and turns to it.
static func hark(m: Node, foe: Actor, at: Vector3, until: int) -> void:
	var brain := _brain(m, foe)
	if brain == null:
		return
	if brain.search_until <= m.tick:
		brain.pricked_until = m.tick + HandRules.PRICK_TICKS
	brain.last_seen = at
	brain.search_until = maxi(brain.search_until, until)


## Whether a noise elsewhere is nothing to this foe: it knows already whom to look for.
static func minds_its_own(m: Node, foe: Actor) -> bool:
	return leads(m) and m.brains[foe.id].known.values().any(func(until: int) -> bool: return until > m.tick)


## Somebody has been noticed who was not known: everybody near who has nobody to fight comes to look, the lulled ones too.
static func cries(m: Node, foe: Actor, who: Actor) -> void:
	_brain(m, foe).noticed_at = m.tick
	if m.Grimoire.hushed(m, foe):
		return
	for id: int in m.brains:
		var other: Actor = m.actors[id]
		if other == foe or id == m.gm_body or not other.can_act() or m.brains[id].target_id != 0 or m.brains[id].errand_until > m.tick:
			continue
		if _carries(m, other, foe, HandRules.CRY):
			m.brains[id].lulled_until = 0
			hark(m, other, who.position, m.tick + int(other.stats["memory"]))


## A wound tells where it has come from, and is not forgiven at once.
static func wounded(m: Node, foe: Actor, by: Actor) -> void:
	var brain := _brain(m, foe)
	if not leads(m) or brain == null or by == null or by.is_foe() or not foe.can_act():
		return
	if brain.target_id == 0 and not knows(m, foe, by):
		cries(m, foe, by)
	brain.known[by.id] = m.tick + int(foe.stats["memory"])
	brain.resent(by, m.tick + int(foe.stats["memory"]))
	if brain.target_id == 0:
		brain.last_seen = by.position
		brain.search_until = m.tick + int(foe.stats["memory"])
		if foe.windup_until <= m.tick:
			foe.face_towards(by.position)


## Turns on the spot: a step of this tick. slower: so many times.
static func turn(foe: Actor, goal: float, slower := 1.0) -> void:
	foe.yaw = rotate_toward(foe.yaw, goal, deg_to_rad(HandRules.TURN_PACE) / C.TPS / slower)


## What a foe that stands does with its eyes while it has nobody to fight: looks for what it has heard or lost, else watches
## the side it was put to watch.
static func stands(m: Node, foe: Actor) -> void:
	var brain := _brain(m, foe)
	var to: Vector3 = brain.last_seen - foe.position
	if m.tick >= brain.search_until and m.mission.stage == "finale": # the fight is on: nobody just stands there
		turn(foe, foe.yaw + PI / 2, 2.0)
	elif m.tick >= brain.search_until:
		if foe.flat_distance(brain.home) < 0.5:
			turn(foe, brain.gaze)
	elif Vector2(to.x, to.z).length() > 1.0:
		turn(foe, atan2(-to.x, -to.z))
	else: # here it was, and here is nobody: all around
		turn(foe, foe.yaw + PI / 2, 2.0)


## The mark over the figure, for everybody: that it listens, or that it has just noticed somebody. Whom is the master's to know.
static func mark(m: Node, foe: Actor) -> String:
	var brain := _brain(m, foe) if leads(m) and foe.is_foe() else null
	if brain == null or not foe.can_act():
		return ""
	if brain.target_id != 0:
		return SEES if m.tick < brain.noticed_at + HandRules.NOTICED_TICKS else ""
	return HEARS if m.tick < brain.search_until else ""
