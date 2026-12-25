extends RefCounted
## The new way of fighting: what covers a place, a wave, the light of the lantern, the cargo that falls. There is no d20: whoever has
## walked out of it, rolled or stands behind a column is whole, and whoever has stayed takes as great a part of it as the saving throw
## of the rules would leave them on the average. The formula is core/hand.gd, whom it finds and when is the business of
## sim/threats.gd, and the same part is told to the screen beforehand (Roll.foretells).
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Rules := preload("res://core/rules.gd")
const Actor := preload("res://sim/actor.gd")
const Gear := preload("res://sim/gear.gd")
const Hand := preload("res://sim/hand.gd")
const Kindred := preload("res://sim/kindred.gd")
const Powers := preload("res://sim/powers.gd")

const CARGO := {"kind": "cargo"} # as a threat of sim/threats.gd: it is nobody's


## The part of it this one would take now, from 0 to 1. half: whether a good save takes a half and not nothing; cover: what a column
## adds. Throws and changes nothing.
static func part(m: Node, actor: Actor, dc: int, half: bool, cover := 0) -> float:
	if actor.under("limp"):
		return 1.0
	var odds := Powers.leans(m, actor, "dex")
	return HandRules.stayed(Hand.worth(m, actor, odds["bonus"] + cover), dc, odds["better"], odds["worse"], half, Kindred.of(actor) == "halfling")


## The same of what is on its way. body: null for what is nobody's.
static func foretold(m: Node, body: Actor, threat: Dictionary, actor: Actor) -> float:
	match threat["kind"]:
		"wave":
			return part(m, actor, body.move("wave")["dc"], true, m.Threats.cover_from(m, body, actor))
		"beam":
			return part(m, actor, C.BEAM_DC, false)
	return part(m, actor, C.CARGO_SAVE_DC, true)


## One roll of the damage for all of them. How much each takes is reckoned before the first is hurt: nobody loses the aura of a
## paladin who has fallen a moment earlier in the same wave.
static func strike(m: Node, victims: Array, total: int, dc: int, half: bool, covers := {}, type := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor: Actor in victims:
		var share := part(m, actor, dc, half, covers.get(actor.id, 0))
		var saved := 0.5 if half else 0.0
		if share > saved and Gear.evades(m, actor):
			share = saved
		out.append({"actor": actor.id, "part": HandRules.percent(share), "damage": HandRules.taken(total, share)})
	for entry in out:
		var actor: Actor = m.actors[entry["actor"]]
		entry["damage"] = Powers.soak(m, actor, entry["damage"], type)
		m.hurt(actor, entry["damage"], false)
	return out


## Whoever has a rider takes nothing by itself: the two are struck once.
static func carried(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and actor.rider != 0


## Whether the crate would come down on this one, friend or foe.
static func under_cargo(actor: Actor) -> bool:
	return not actor.dead and not actor.captured and actor.position.y <= 2.0 and actor.flat_distance(C.CARGO_CENTER) <= C.CARGO_RADIUS


## The crate has come down on whoever is still there.
static func fall(m: Node, victims: Array[Actor]) -> void:
	var rolled := Rules.damage(m.dice, C.CARGO_DICE[0], C.CARGO_DICE[1], 0, false)
	m.emit("cargo_hit", {"faces": rolled["faces"], "total": rolled["total"], "victims": strike(m, victims, rolled["total"], C.CARGO_SAVE_DC, true, {}, "bludgeoning")})


## Whether a rider falls out of the saddle: when more than a half of the blow has come through. A push that wounds nobody, or a
## steed that goes from under, throws whoever would by the rules sooner fall than hold on. came: the part of the blow, less than
## nothing for those.
static func unseats(m: Node, rider: Actor, dc: int, came: float) -> bool:
	return (came if came >= 0.0 else part(m, rider, dc, false)) > HandRules.SADDLE
