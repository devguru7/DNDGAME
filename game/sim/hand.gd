extends RefCounted
## The new way of fighting, on the server: whether a blow the player aims lands, and how well. Its
## numbers and formulas are core/hand.gd, the other steps of the blow sim/blows.gd. Every
## function takes the match.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Powers := preload("res://sim/powers.gd")


## Whether this blow is the hand's to land. options "hand" is set by whoever swings where the
## player points; what turns to its target by itself still throws the d20.
static func leads(m: Node, options: Dictionary) -> bool:
	return m.combat == Combat.NEW and options.get("hand", false)


## Whether the client asks for a stroke there is; without the word it is a thrust. The old way does not look at it.
static func refuses(m: Node, data: Dictionary) -> String:
	return "" if m.combat != Combat.NEW or Hand.STROKES.has(data.get("stroke", Hand.THRUST)) else "Такого взмаха нет"


## Where the player points the blow, and where it comes from. data: a command that refuses() let through.
static func takes(m: Node, actor: Actor, at: Vector3, data: Dictionary) -> void:
	actor.hand_at = at
	if m.combat == Combat.NEW:
		actor.stroke = data.get("stroke", Hand.THRUST)


## What to tell of the swing itself, whether it lands or not. options: "hand", or "follows" for
## the same swing going on into a second foe, which still throws the d20.
static func tells(m: Node, actor: Actor, options: Dictionary) -> Dictionary:
	return {"stroke": actor.stroke} if m.combat == Combat.NEW and (options.get("hand", false) or options.get("follows", false)) else {}


## In place of Blows.decide, for the same fields of the blow. bonus: all there is to hit without the dice.
static func decide(m: Node, blow: RefCounted, bonus: int) -> void:
	var source: Actor = blow.source
	var target: Actor = blow.target
	var spare := _spare(m, blow, bonus)
	var way := Hand.line(source.position, source.forward(), source.hand_at)
	var off := Hand.aside(source.position, way, target.position)
	var clean := Hand.judge(off, Hand.half(source.position, target.position, target.radius), spare, source.kind, int(target.stats["dex_save"]))
	var armor := Powers.armor(m, target)
	blow.hit = clean != ""
	blow.critical = blow.hit and (clean == "perfect" and target.open_until > m.tick or blow.near and target.under("felled"))
	if blow.hit:
		blow.share = Hand.SHARES[clean]
		blow.hide = Hand.hide(armor)
	# At arm's length cover is what it looks like: a wall between, and Reach.strikes has seen to that.
	blow.told.merge({"clean": clean, "off": roundi(off), "ac": armor, "cover": 0, "hit": blow.hit, "crit": blow.critical, "share": blow.share, "hide": blow.hide}, true)


## Degrees forgiven to this blow beyond the body.
static func _spare(m: Node, blow: RefCounted, bonus: int) -> float:
	var blessing := (Hand.BLESSING if Powers.blessed(m, blow.source) else 0.0) - (Hand.BLESSING if Grimoire.baned(m, blow.source) else 0.0)
	return Hand.grace(bonus + blessing, blow.advantage, blow.disadvantage)


## For the player's screen, before the blow: whom the left button may soon strike at arm's length ->
## [degrees forgiven, 1 with advantage, -1 with disadvantage]. Nothing is spent. A foe the hero
## does not see is not in it: where exactly it stands must not be told.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	var out := {}
	var options: Dictionary = m.Strikes.at_hand(m, hero) if m.combat == Combat.NEW and hero.can_act() else {}
	if options.is_empty():
		return out
	for foe: Actor in m.actors.values():
		if not foe.is_foe() or not foe.in_fight() or not Reach.near(hero.position, foe.position, foe.radius + Hand.FORESEEN) \
				or foe.hidden > 0 or not Ailments.sees(hero, foe):
			continue
		var blow: RefCounted = m.Blows.foreseen(m, hero, foe, options)
		out[foe.id] = [_spare(m, blow, m.Blows.bonus_of(m, blow)), int(blow.advantage) - int(blow.disadvantage)]
	return out


## Whoever has just struck has not raised the arm again yet.
static func opens(m: Node, body: Actor) -> void:
	if m.combat == Combat.NEW:
		body.open_until = m.tick + Hand.OPEN_TICKS
