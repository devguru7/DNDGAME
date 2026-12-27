extends RefCounted
## The new way of fighting: what covers a place, a wave, the light of the lantern, the cargo that falls. There is no d20: whoever has
## walked out of it, rolled or stands behind a column is whole, and whoever has stayed takes as great a part of it as the saving throw
## of the rules would leave them on the average. The formula is core/hand.gd, whom it finds and when is the business of
## sim/threats.gd, and the same part is told to the screen beforehand (Roll.foretells).
## A ring of evasion, the die of a bard and inspiration make that part smaller, when the player answers with them (sim/answers.gd).
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Rules := preload("res://core/rules.gd")
const Actor := preload("res://sim/actor.gd")
const Bard := preload("res://sim/bard.gd")
const Gear := preload("res://sim/gear.gd")
const Hand := preload("res://sim/hand.gd")
const Kindred := preload("res://sim/kindred.gd")
const Powers := preload("res://sim/powers.gd")

const CARGO := {"kind": "cargo"} # as a threat of sim/threats.gd: it is nobody's


## The part of it this one would take now, from 0 to 1. half: whether a good save takes a half and not nothing; cover: what a column
## adds; help: a word of HandRules.HELPS. Throws and changes nothing.
static func part(m: Node, actor: Actor, dc: int, half: bool, cover := 0, help := "") -> float:
	if actor.under("limp"):
		return 1.0
	if help == "evade":
		return 0.5 if half else 0.0
	var odds := Powers.leans(m, actor, "dex")
	return HandRules.stayed(Hand.worth(m, actor, odds["bonus"] + cover) + (HandRules.BARDIC if help == "bardic" else 0.0), dc, odds["better"], odds["worse"], half,
		Kindred.of(actor) == "halfling", help == "inspire")


## The same of what is on its way. body: null for what is nobody's; kind: a word of HandRules.LEAVE.
static func foretold(m: Node, body: Actor, kind: String, actor: Actor, help := "") -> float:
	match kind:
		"wave":
			return part(m, actor, body.move("wave")["dc"], true, m.Threats.cover_from(m, body, actor), help)
		"beam":
			return part(m, actor, C.BEAM_DC, false, 0, help)
	return part(m, actor, C.CARGO_SAVE_DC, true, 0, help)


## What each of them takes as it comes, by number: it stays so while an answer is waited for, wherever they go meanwhile.
static func parts(m: Node, body: Actor, kind: String, victims: Array) -> Dictionary:
	var out := {}
	for actor: Actor in victims:
		out[actor.id] = foretold(m, body, kind, actor)
	return out


## One roll of the damage for all of them. How much each takes is reckoned before the first is hurt: nobody loses the aura of a
## paladin who has fallen a moment earlier in the same wave.
static func strike(m: Node, body: Actor, kind: String, victims: Array, total: int, type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var came: Dictionary = m.landing.get("parts", {})
	for actor: Actor in victims:
		var share := _helped(m, body, kind, actor, came[actor.id] if came.has(actor.id) else foretold(m, body, kind, actor), total)
		out.append({"actor": actor.id, "part": HandRules.percent(share), "damage": HandRules.taken(total, share)})
	for entry in out:
		var actor: Actor = m.actors[entry["actor"]]
		entry["damage"] = Powers.soak(m, actor, entry["damage"], type)
		m.hurt(actor, entry["damage"], false)
	return out


# --- the ring, the die of a bard, inspiration -----------------------------------------

## What R would make of it now, in percent: {} when there is nothing to use or it would not help. now: the part that has come.
static func offers(m: Node, hero: Actor, what: String, body: Actor, kind: String, now: float) -> Dictionary:
	var then := foretold(m, body, kind, hero, what) if _has(m, hero, what) else now
	return {"now": HandRules.percent(now), "then": HandRules.percent(then)} if then < now else {}


## Whoever keeps it back with H is not asked and spends nothing.
static func _has(m: Node, hero: Actor, what: String) -> bool:
	match what:
		"evade":
			return Gear.may_evade(m, hero)
		"bardic":
			return hero.use_inspiration and Bard.holds_die(m, hero)
	return hero.use_inspiration and hero.inspiration


## One help for one hero: what the player has pressed for, or where nobody is asked what the rule says. Returns the part that is left.
static func _helped(m: Node, body: Actor, kind: String, hero: Actor, share: float, total: int) -> float:
	for what: String in HandRules.HELPS if hero.is_hero() else []:
		var then := foretold(m, body, kind, hero, what) if _has(m, hero, what) else share
		var pressed: bool = m.Answers.pressed(m, hero, what)
		if pressed: # exactly what was promised
			then = m.landing["asked"][hero.id]["then"] / 100.0
		if then >= share or not _spends(m, hero, what, pressed, HandRules.taken(total, share), HandRules.taken(total, then)):
			continue
		if what in HandRules.NO_REACTION: # the ring tells of itself
			m.emit("helped", {"actor": hero.id, "what": what, "now": HandRules.percent(share), "then": HandRules.percent(then)})
		return then
	return share


## Whether it is used, and then it is gone. The ring goes by the setting of R, as ever; the die and inspiration are kept for a wound that
## would bring the hero down and does not with them.
static func _spends(m: Node, hero: Actor, what: String, pressed: bool, wound: int, less: int) -> bool:
	if what == "evade":
		return Gear.evades(m, hero)
	var health := hero.hp + hero.temp_hp
	if not (_has(m, hero, what) and (pressed or not m.Answers.asks(m, hero) and wound >= health and less < health)):
		return false
	if what == "bardic":
		hero.bardic_until = 0
	else:
		hero.inspiration = false
	return true


# --- the fire of one's own side ----------------------------------------------------------

## A spell of one's own side has caught this one. A hero throws nothing against it and takes the whole of it: what saves them is to
## be asked beforehand, to roll (`missed`), to walk out, a ring and a sorcerer who is careful. Everybody else throws a saving throw.
static func caught(m: Node, other: Actor, ability: String, dc: int, cover := 0, favoured := false, hindered := false, against := "") -> Dictionary:
	if not whole(m, other):
		return Powers.save(m, other, ability, dc, cover, favoured, hindered, against)
	return {"face": 0, "bonus": 0, "bless": 0, "saved": ability == "dex" and Gear.evades(m, other), "whole": true}


static func whole(m: Node, other: Actor) -> bool:
	return m.combat == Combat.NEW and other.is_hero()


## Whether it goes past somebody the caster would not hurt: by the word of the master, or by a roll of the caught one.
static func missed(m: Node, other: Actor, caster: Actor) -> bool:
	return not other.is_foe() and other != caster and not m.friendly_fire or m.Roll.slips(m, other)


## What lies on the ground, spell or spikes, does nothing in the first half a second. Remembers in `came` who stands there since when.
static func still_leaving(m: Node, came: Dictionary, other: Actor) -> bool:
	return whole(m, other) and m.tick < int(came.get_or_add(other.id, m.tick)) + HandRules.LEAVE_TICKS


# --- who is in it -------------------------------------------------------------

## Whoever has a rider takes nothing by itself: the two are struck once.
static func carried(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and actor.rider != 0


## Whether the crate would come down on this one, friend or foe.
static func under_cargo(actor: Actor) -> bool:
	return not actor.dead and not actor.captured and actor.position.y <= 2.0 and actor.flat_distance(C.CARGO_CENTER) <= C.CARGO_RADIUS


## The crate has come down on whoever is still there.
static func fall(m: Node, victims: Array[Actor]) -> void:
	var rolled := Rules.damage(m.dice, C.CARGO_DICE[0], C.CARGO_DICE[1], 0, false)
	m.emit("cargo_hit", {"faces": rolled["faces"], "total": rolled["total"], "victims": strike(m, null, "cargo", victims, rolled["total"], "bludgeoning")})


## Whether a rider falls out of the saddle: when more than a half of the blow has come through. A push that wounds nobody, or a
## steed that goes from under, throws whoever would by the rules sooner fall than hold on. came: the part of the blow, less than
## nothing for those.
static func unseats(m: Node, rider: Actor, dc: int, came: float) -> bool:
	return (came if came >= 0.0 else part(m, rider, dc, false)) > HandRules.SADDLE
