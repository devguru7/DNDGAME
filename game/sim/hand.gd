extends RefCounted
## The new way of fighting, on the server: whether a blow the player aims lands, on a body or on a
## thing, and how well. Its numbers and formulas are core/hand.gd, the other steps of the blow
## sim/blows.gd. Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Past := preload("res://sim/past.gd")
const Powers := preload("res://sim/powers.gd")
const Way := preload("res://sim/way.gd")


## Whether this blow is the hand's to land. options "hand" is set by whoever swings where the
## player points, "follows" by the same swing going on into a second foe: how cleanly it has met the
## first, "flown" by a shot: how it has passed, see sim/flight.gd. What turns to its target by itself
## still throws the d20, and so does a hero who has chosen the dice.
static func leads(m: Node, actor: Actor, options: Dictionary) -> bool:
	return m.combat == Combat.NEW and (options.get("hand", false) and Way.by_hand(m, actor) or options.get("follows", "") != "" or options.has("flown"))


## Whether a swing that has met the first foe so cleanly may go on into a second one: past the first it
## is past everybody. By the dice the second blow is a throw of its own.
static func goes_on(m: Node, actor: Actor, clean: String) -> bool:
	return not Way.by_hand(m, actor) or clean != ""


## Whether the client asks for a stroke there is; without the word it is a thrust. The old way does not look at it.
static func refuses(m: Node, data: Dictionary) -> String:
	return "" if m.combat != Combat.NEW or Hand.STROKES.has(data.get("stroke", Hand.THRUST)) else "Такого взмаха нет"


## Where the player points the blow, and where it comes from. data: a command that refuses() let through.
static func takes(m: Node, actor: Actor, at: Vector3, data: Dictionary) -> void:
	actor.hand_at = at
	if m.combat == Combat.NEW:
		actor.stroke = data.get("stroke", Hand.THRUST)
		saw(m, actor, data)


## The moment the player saw when they pressed: how the hands trembled then. The old way does not look at it.
static func saw(m: Node, actor: Actor, data: Dictionary) -> void:
	if m.combat == Combat.NEW:
		actor.moment = data["moment"] if data.get("moment") is int else m.tick


## What to tell of the swing itself, whether it lands or not; a shot has no side.
static func tells(m: Node, actor: Actor, options: Dictionary) -> Dictionary:
	return {"stroke": actor.stroke} if leads(m, actor, options) and not options.has("flown") else {}


## In place of Blows.decide, for the same fields of the blow. bonus: all there is to hit without the dice.
static func decide(m: Node, blow: RefCounted, bonus: int) -> void:
	var source: Actor = blow.source
	var target: Actor = blow.target
	var clean: String = blow.options.get("follows", "")
	if blow.options.has("flown"):
		clean = blow.options["flown"]["clean"]
		blow.told["gap"] = blow.options["flown"]["gap"]
	elif clean == "":
		var met := _meets(source, Past.place(m, source, target), target.radius, int(target.stats["dex_save"]), _spare(m, source, bonus, [blow.advantage, blow.disadvantage]))
		clean = met["clean"]
		blow.told["off"] = met["off"]
	var armor := Powers.armor(m, target)
	if clean != "" and source.grade != "": # the small game says how well, the aim has only said whether
		clean = source.grade
	if clean != "" and ripostes(m, source, target):
		clean = "perfect"
		source.riposte = 0
	blow.options["clean"] = clean
	blow.hit = clean != ""
	blow.critical = blow.hit and (clean == "perfect" and target.open_until > Past.clock(m, source) or blow.near and target.under("felled"))
	if blow.hit:
		blow.share = Hand.share(clean)
		blow.hide = Hand.hide(armor)
	# Cover is what it looks like: a wall between, and Reach.strikes or the flight has seen to that.
	blow.told.merge({"clean": clean, "ac": armor, "cover": 0, "hit": blow.hit, "crit": blow.critical, "share": blow.share, "hide": blow.hide}, true)


## In place of the d20 for a rope or a lock, see Blows.hit_thing: what to tell of the blow. It has an
## armor like a body, but nothing opens it, so it is never critical. odds: [advantage, disadvantage].
## flown: of a shot, how it has passed.
static func decide_thing(m: Node, actor: Actor, at: Vector3, armor: int, bonus: int, odds: Array[bool], flown := {}) -> Dictionary:
	var out: Dictionary = _meets(actor, at, Hand.THING, 0, _spare(m, actor, bonus, odds)) if flown.is_empty() else flown.duplicate()
	var hit: bool = out["clean"] != ""
	if hit and actor.grade != "":
		out["clean"] = actor.grade
	return out.merged({"ac": armor, "hit": hit, "crit": false, "share": Hand.share(out["clean"]) if hit else 100, "hide": Hand.hide(armor) if hit else 100})


## How the blow the player has pointed passes what stands there: {"clean", "off": degrees from its middle}.
static func _meets(source: Actor, at: Vector3, radius: float, dex: int, spare: float) -> Dictionary:
	var off := Hand.aside(source.position, Hand.line(source.position, source.forward(), source.hand_at), at)
	return {"clean": Hand.judge(off, Hand.half(source.position, at, radius), spare, source.kind, dex), "off": roundi(off)}


## Degrees forgiven to a blow beyond the body itself. odds: [advantage, disadvantage].
static func _spare(m: Node, source: Actor, bonus: int, odds: Array[bool]) -> float:
	return Hand.grace(worth(m, source, bonus), odds[0], odds[1])


## The bonus with what a blessing and a curse add to it.
static func worth(m: Node, source: Actor, bonus: int) -> float:
	return bonus + (Hand.BLESSING if Powers.blessed(m, source) else 0.0) - (Hand.BLESSING if Grimoire.baned(m, source) else 0.0)


## For the player's screen, before the blow: what the left button may soon strike at arm's length, the
## number of a foe, "rope" or the name of a brace -> [degrees forgiven, 1 with advantage, -1 with
## disadvantage]. Nothing is spent. A foe the hero does not see is not in it: where exactly it stands
## must not be told.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	var out := {}
	if not Way.chosen(m, hero, "attack") or not hero.can_act():
		return out
	if m.cargo == "intact" and Reach.near(hero.position, Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z), Hand.FORESEEN):
		_foretell_thing(m, hero, "rope", out)
	for id: String in Map.BRACES:
		if m.mission.braces.get(id, 0) > 0 and Reach.thing(hero.position, Map.BRACES[id]["point"], Hand.FORESEEN):
			_foretell_thing(m, hero, id, out)
	var options: Dictionary = m.Strikes.at_hand(m, hero)
	if options.is_empty():
		return out
	for foe: Actor in m.actors.values():
		if not foe.is_foe() or not foe.in_fight() or not Reach.near(hero.position, foe.position, foe.radius + Hand.FORESEEN) \
				or foe.hidden > 0 or not Ailments.sees(hero, foe):
			continue
		out[foe.id] = forgives(m, hero, foe, options)
	return out


## What is forgiven to one blow at one foe, in the same words. options: as for Blows.strike.
static func forgives(m: Node, hero: Actor, foe: Actor, options: Dictionary) -> Array:
	var blow: RefCounted = m.Blows.foreseen(m, hero, foe, options)
	return [_spare(m, hero, m.Blows.bonus_of(m, blow), [blow.advantage, blow.disadvantage]), int(blow.advantage) - int(blow.disadvantage)]


static func _foretell_thing(m: Node, hero: Actor, what: String, out: Dictionary) -> void:
	var options: Dictionary = m.Strikes.at_thing(hero, what == "rope")
	if not options.is_empty():
		var odds: Array[bool] = m.Blows.thing_odds(m, hero, false)
		out[what] = [_spare(m, hero, m.Blows.thing_bonus(m, hero, options.get("arm", ""), false)[0], odds), int(odds[0]) - int(odds[1])]


## Whoever has just struck has not raised the arm again yet.
static func opens(m: Node, body: Actor) -> void:
	if m.combat == Combat.NEW:
		body.open_until = maxi(body.open_until, m.tick + Hand.OPEN_TICKS)


## A block has gone to the very side the blow came from: the foe stands open, and the next blow of this hero at it is perfect.
static func countered(m: Node, hero: Actor, body: Actor) -> void:
	body.open_until = m.tick + Hand.COUNTERED
	hero.riposte = body.id
	hero.riposte_until = m.tick + Hand.RIPOSTE


## Whether this blow is that one.
static func ripostes(m: Node, hero: Actor, foe: Actor) -> bool:
	return hero.riposte == foe.id and m.tick < hero.riposte_until
