extends RefCounted
## The paladin of Devotion: smites paid for only by a blow that lands, a pool of healing
## in the hands, the oath's light on the blade, one word that bends a knee, and an aura
## that steadies whoever stands close. Every function takes the match.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")

const EMPTY_HANDS := "Сила в руках кончилась до долгого отдыха"
const NO_CHANNEL := "Божественный канал исчерпан до отдыха"
const HOLY := ["celestial", "fiend", "undead"] # what Divine Sense feels


static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor) -> String:
	match [number, alt]:
		[1, false]:
			return ready_smite(m, actor, "" if actor.smiting else actor.smite)
		[1, true]:
			return _next_smite(m, actor)
		[2, false]:
			return _lay(m, actor, target)
		[2, true]:
			actor.portion = C.PORTIONS[(C.PORTIONS.find(actor.portion) + 1) % C.PORTIONS.size()]
			return ""
		[3, false]:
			return _sacred_weapon(m, actor)
		[3, true]:
			return _sense(m, actor)
		[4, false]:
			return _command(m, actor, target)
		[4, true]:
			return m.Powers._shield_of_faith(m, actor, target)
	return "Такого умения нет"


# --- smites ------------------------------------------------------------------

## The oath's own Divine Smite needs no slot once; everything else does.
static func can_pay(actor: Actor, kind: String) -> bool:
	return kind == "divine" and actor.smite_free or _circle_for(actor, kind) > 0


static func _circle_for(actor: Actor, kind: String) -> int:
	for circle in range(int(C.SMITES[kind]["circle"]), actor.slots.size() + 1):
		if actor.slots[circle - 1] > 0:
			return circle
	return 0


## Holds a smite ready for the next blow that lands; "" lets it go. Nothing is spent yet.
static func ready_smite(_m: Node, actor: Actor, kind: String) -> String:
	if kind == "":
		actor.smiting = false
		return ""
	if not C.SMITES.has(kind):
		return "Такой кары нет"
	if not can_pay(actor, kind):
		return "%s: нет ячейки %s круга и выше" % [C.SMITES[kind]["name"], ["I", "II"][int(C.SMITES[kind]["circle"]) - 1]]
	actor.smite = kind
	actor.smiting = true
	return ""


## The next smite there is something to pay for; the choice stays held if it was.
static func _next_smite(_m: Node, actor: Actor) -> String:
	var kinds: Array = C.SMITES.keys()
	var at := kinds.find(actor.smite)
	for step in range(1, kinds.size()):
		var kind: String = kinds[(at + step) % kinds.size()]
		if not actor.smiting or can_pay(actor, kind):
			actor.smite = kind
			return ""
	return "На другую кару ячейки нет"


## Asked by every blow of the blade that has hit, before its damage is dealt. Returns the
## dice of the smite, or nothing: a miss, a thing, a blow that fells anyway and a bonus
## action or a slot not yet back cost nothing, and the smite stays ready.
static func smite(m: Node, actor: Actor, target: Actor, damage: int, critical: bool) -> Dictionary:
	if actor.kind != "paladin" or not actor.smiting or not Tempo.bonus_ready(m, actor) or damage >= target.hp + target.temp_hp:
		return {}
	var kind := actor.smite
	var free := kind == "divine" and actor.smite_free
	var circle := 1
	if not free:
		var slot: Dictionary = m.Powers._slot(m, actor, int(C.SMITES[kind]["circle"]), false)
		if slot["reason"] != "":
			actor.smiting = can_pay(actor, kind)
			return {}
		circle = slot["circle"]
		m.Powers._spend(m, actor, circle)
	else:
		actor.smite_free = false
	actor.smiting = false
	Tempo.spend_bonus(m, actor)
	var count: int = circle + (1 if kind == "divine" else 0)
	if kind == "divine" and target.stats.get("type", "") in ["fiend", "undead"]:
		count += 1
	var faces: Array[int] = m.dice.rolls(count * (2 if critical else 1), int(C.SMITES[kind]["die"]))
	return {"kind": kind, "circle": circle, "free": free, "faces": faces,
		"damage": m.Powers.soak(m, target, Rules.total(faces), C.SMITES[kind]["harm"])}


## What a smite leaves behind on whoever is still standing.
static func seal(m: Node, actor: Actor, target: Actor, done: Dictionary) -> void:
	if done.is_empty() or not target.in_fight():
		return
	match done["kind"]:
		"searing":
			target.searing = {"source": actor.id, "circle": done["circle"], "next": m.tick + C.ROUND, "until": m.tick + C.SMITE_TICKS}
		"shining":
			m.Powers._concentrate(m, actor, {"kind": "shining", "until": m.tick + C.SMITE_TICKS, "targets": [target.id]})


## Whether a shining smite glows on this body: everybody strikes it with advantage.
static func shone(m: Node, target: Actor) -> bool:
	return m.actors.values().any(func(other: Actor) -> bool: return other.conc.get("kind", "") == "shining" and target.id in other.conc["targets"])


## The fire bites at the start of every round, then the Constitution save may put it out.
static func _burn(m: Node, actor: Actor) -> void:
	if not actor.in_fight() or m.tick >= int(actor.searing["until"]):
		actor.searing = {}
		return
	if m.tick < int(actor.searing["next"]):
		return
	actor.searing["next"] = m.tick + C.ROUND
	var amount: int = m.Powers.soak(m, actor, Rules.total(m.dice.rolls(int(actor.searing["circle"]), 6)), "fire")
	m.emit("searing", {"actor": actor.id, "damage": amount})
	m.hurt(actor, amount, false)
	if not actor.in_fight():
		actor.searing = {}
		return
	var roll: Dictionary = m.Powers.save(m, actor, "con", C.PALADIN_DC)
	m.emit("searing_save", {"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": C.PALADIN_DC, "saved": roll["saved"]})
	if roll["saved"]:
		actor.searing = {}


# --- the blade ---------------------------------------------------------------

static func hallowed(m: Node, actor: Actor) -> bool:
	return actor.blade_until > m.tick


## Part of taking the attack action, so it costs no time of its own.
static func _sacred_weapon(m: Node, actor: Actor) -> String:
	if hallowed(m, actor):
		return "Меч уже освящён"
	if actor.sparks <= 0:
		return NO_CHANNEL
	actor.sparks -= 1
	actor.blade_until = m.tick + C.BLADE_TICKS
	m.emit("hallowed", {"actor": actor.id})
	return ""


## A hallowed blade harms with steel or with light, whichever the target bears worse.
static func harm(m: Node, actor: Actor, target: Actor, amount: int, type: String) -> String:
	if actor.kind == "paladin" and hallowed(m, actor) and m.Powers.soak(m, target, amount, "radiant") > m.Powers.soak(m, target, amount, type):
		return "radiant"
	return type


# --- hands, word and sense ---------------------------------------------------

## The touch heals the chosen portion of the pool, never more than is missing. Poison
## goes first and takes five points that heal nothing.
static func _lay(m: Node, actor: Actor, target: Actor) -> String:
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	if actor.lay <= 0:
		return EMPTY_HANDS
	var ally := target if target != null and not target.is_foe() else actor
	if ally.dead or ally.captured or ally.gone():
		return "Эту цель уже не вылечить"
	if ally != actor and not Reach.near(actor.position, ally.position, Reach.EASY):
		return "Нужно касание: подойдите вплотную"
	var poisoned := ally.has("poisoned") and actor.lay >= C.LAY_CURE
	if ally.hp >= ally.max_hp and not poisoned:
		return "%s и так цел" % ally.stats["name"] if not ally.has("poisoned") else "От яда нужно %d очков в руках" % C.LAY_CURE
	Tempo.spend_bonus(m, actor)
	actor.channel_until = 0
	if poisoned:
		actor.lay -= C.LAY_CURE
		Ailments.cure(m, ally, "poisoned")
	var healed: int = m.Powers.heal(m, ally, mini(actor.portion, actor.lay))
	actor.lay -= healed
	m.emit("lay", {"actor": actor.id, "target": ally.id, "amount": healed, "cured": poisoned, "left": actor.lay})
	return ""


## Command, of the five words always "Grovel": down on the ground, and the turn is gone.
static func _command(m: Node, actor: Actor, target: Actor) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if not Ailments.sees(actor, target):
		return m.Powers.UNSEEN
	if actor.eye().distance_to(target.eye()) > C.COMMAND_RANGE:
		return "Слишком далеко: до %d м" % C.COMMAND_RANGE
	if not m.line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	var slot: Dictionary = m.Powers._slot(m, actor, 1, false)
	if slot["reason"] != "":
		return slot["reason"]
	m.Powers._spend(m, actor, slot["circle"])
	Tempo.spend_main(m, actor, C.PRIEST_INTERVAL)
	var roll: Dictionary = m.Powers.save(m, target, "wis", C.PALADIN_DC)
	Will.turn(m, target, roll, Will.ACT)
	m.emit("command", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.PALADIN_DC, "saved": roll["saved"]})
	if not roll["saved"] and Ailments.afflict(m, target, "incapacitated", actor.id, C.ROUND, {"spell": "command"}) == "":
		target.fall_out()
		target.stands_at = 0
	return ""


static func _sense(m: Node, actor: Actor) -> String:
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	if actor.sense_until > m.tick:
		return "Чутьё уже открыто"
	if actor.sparks <= 0:
		return NO_CHANNEL
	actor.sparks -= 1
	Tempo.spend_bonus(m, actor)
	actor.sense_until = m.tick + C.BLADE_TICKS
	m.emit("sense", {"actor": actor.id, "found": sensed(m, actor)}, [actor.seat])
	return ""


## [id, type] of everything holy or unholy near an open sense, walls or not.
static func sensed(m: Node, actor: Actor) -> Array:
	var out: Array = []
	if actor.sense_until > m.tick:
		for other: Actor in m.actors.values():
			var type: String = other.stats.get("type", "")
			if type in HOLY and other.in_fight() and actor.position.distance_to(other.position) <= C.SENSE_RANGE:
				out.append([other.id, type])
	return out


# --- the aura ----------------------------------------------------------------

## The bonus to this hero's saving throws from the best aura he stands in, asked anew at
## every throw: nobody has to notice who came, left, fell or was loaded from a file.
static func aura(m: Node, actor: Actor) -> int:
	var best := 0
	if not actor.is_foe():
		for other: Actor in m.actors.values():
			if other.kind == "paladin" and other.can_act() and (other == actor or _inside(m, other, actor)):
				best = maxi(best, C.AURA_BONUS)
	return best


static func _inside(m: Node, holder: Actor, actor: Actor) -> bool:
	return holder.position.distance_to(actor.position) <= C.AURA_RADIUS \
		and (m.line_clear(holder.eye(), actor.eye()) or m.line_clear(holder.eye(), actor.at_height(0.3)))


# --- time --------------------------------------------------------------------

static func upkeep(m: Node, actor: Actor) -> void:
	if not actor.searing.is_empty() and m.phase == "running":
		_burn(m, actor)
	if shone(m, actor):
		actor.lit_until = maxi(actor.lit_until, m.tick + 2)
	if actor.kind != "paladin":
		return
	if actor.conc.get("kind", "") == "shining":
		var lit: Actor = m.actors.get(actor.conc["targets"][0])
		if lit == null or not lit.in_fight():
			m.Powers.end_concentration(m, actor, "nobody")
	if actor.blade_until > 0 and (m.tick >= actor.blade_until or actor.has("unconscious")): # it slips from the hand
		actor.blade_until = 0
		m.emit("hallowed_end", {"actor": actor.id})
	if actor.sense_until > 0 and (m.tick >= actor.sense_until or not actor.can_act()):
		actor.sense_until = 0
