extends RefCounted
## The new way of fighting, on the server: whether a blow the player aims lands, and how well. Its
## numbers and formulas are core/hand.gd, the other steps of the blow sim/blows.gd. Every
## function takes the match.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Powers := preload("res://sim/powers.gd")


## Whether this blow is the hand's to land. options "hand" is set by whoever swings where the
## player points; what turns to its target by itself still throws the d20.
static func leads(m: Node, options: Dictionary) -> bool:
	return m.combat == Combat.NEW and options.get("hand", false)


## In place of Blows.decide, for the same fields of the blow. bonus: all there is to hit without the dice.
static func decide(m: Node, blow: RefCounted, bonus: int) -> void:
	var source: Actor = blow.source
	var target: Actor = blow.target
	var blessing := (Hand.BLESSING if Powers.blessed(m, source) else 0.0) - (Hand.BLESSING if Grimoire.baned(m, source) else 0.0)
	var spare := Hand.grace(bonus + blessing, blow.advantage, blow.disadvantage)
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


## Whoever has just struck has not raised the arm again yet.
static func opens(m: Node, body: Actor) -> void:
	if m.combat == Combat.NEW:
		body.open_until = m.tick + Hand.OPEN_TICKS
