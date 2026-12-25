extends RefCounted
## The new way of fighting: the roll and the dash of a hero, both on one key, and the breath they and the shorter dashes of a bonus action take. For a moment after
## the press whatever a foe does goes past whoever rolls. The numbers and the reckoning of the moment and of the breath
## are core/hand.gd, the step itself is the one of the old way (`_dodge` in sim/match.gd), the places where a blow asks
## are Threats.come_true and Reactions.step. A body the master plays steps aside as it always did.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Lag := preload("res://sim/lag.gd")
const Tempo := preload("res://sim/tempo.gd")


# --- the player ----------------------------------------------------------------

## The key goes down. data: "dir", "moment", the tick the player saw then, with its fraction.
static func begin(m: Node, hero: Actor, data: Dictionary) -> String:
	var why := _hinders(hero)
	if why != "":
		return why
	if m.tick < hero.dodge_ready_at:
		return "Перекат ещё не закончен"
	why = HandRules.out_of_breath(hero.fresh_at, m.tick, HandRules.ROLL_BREATH)
	if why == "":
		why = m._dodge(hero, data.get("dir", Vector2.ZERO))
	if why != "":
		return why
	hero.rolled_at = HandRules.believed(data.get("moment"), m.tick, Lag.of(m, hero))
	# The next one may follow as soon as this one no longer saves, but nobody turns back in the middle of a leap.
	hero.dodge_ready_at = m.tick + (C.LEAP_TICKS if hero.leaping else roundi(HandRules.ROLL_SAFE * C.TPS))
	hero.fresh_at = HandRules.spent(hero.fresh_at, m.tick, HandRules.ROLL_BREATH)
	return ""


## The key is still down when the roll is over. What cannot come of it costs nothing.
static func dash(m: Node, hero: Actor) -> String:
	if m.combat != Combat.NEW:
		return "Такой рывок есть только в новом бою"
	if not hero.is_hero():
		return "Это могут герои"
	var why := _hinders(hero)
	if why != "":
		return why
	if hero.wish.length() < 0.1:
		return "Рывок — на бегу: держите ещё и направление"
	if hero.dash_until > m.tick:
		return HandRules.no_dash(hero.fresh_at, m.tick, hero.dash_until)
	why = Tempo.main_refusal(m, hero)
	var paid: bool = hero.rolled_at > 0.0 and m.tick <= hero.dodge_until + HandRules.DASH_LATE # it grows out of a roll
	if why == "" and not paid:
		why = HandRules.no_dash(hero.fresh_at, m.tick, hero.dash_until)
	if why != "":
		return why
	Tempo.spend_main(m, hero, HandRules.DASH_PAUSE)
	if not paid:
		hero.fresh_at = HandRules.spent(hero.fresh_at, m.tick, HandRules.DASH_BREATH)
	hero.dash_until = m.tick + C.CUNNING_TICKS
	hero.dash_short = false
	m.emit("sprint", {"actor": hero.id})
	return ""


## Why a dash for a bonus action would not do now: cunning, the step of the wind, the gift of an orc, Expeditious Retreat. ""
## when it would; in the old way it always does.
static func hinders_hurry(m: Node, hero: Actor) -> String:
	return HandRules.no_dash(hero.fresh_at, m.tick, hero.dash_until) if m.combat == Combat.NEW and hero.is_hero() else ""


## And that dash itself. Whoever calls has asked, and takes the bonus action.
static func hurry(m: Node, hero: Actor) -> void:
	hero.dash_until = m.tick + C.CUNNING_TICKS
	hero.dash_short = m.combat == Combat.NEW and hero.is_hero()
	if hero.dash_short:
		hero.fresh_at = HandRules.spent(hero.fresh_at, m.tick, HandRules.DASH_BREATH)


static func _hinders(hero: Actor) -> String:
	if hero.prone:
		return "Сначала встаньте"
	return "Вас что-то держит: с места не сойти" if hero.under("still") else ""


# --- a blow goes past ------------------------------------------------------------

## Whether what comes goes past this body. A steed leaps with whoever rides it. came: the tick of it, when it has waited.
static func slips(m: Node, body: Actor, came := -1) -> bool:
	var hero: Actor = m.actors.get(body.rider, body)
	return m.combat == Combat.NEW and hero.rolled_at > 0.0 and hero.dodge_until >= m.tick and HandRules.meets(hero.rolled_at, m.tick if came < 0 else came, HandRules.ROLL_SAFE)


## All of those in the party.
static func rolling(m: Node, came := -1) -> Array:
	return m._party().filter(func(actor: Actor) -> bool: return slips(m, actor, came)) if m.combat == Combat.NEW and m.guard_attacks else []


## Whether this hero may still roll now.
static func may(m: Node, hero: Actor) -> bool:
	return hero.is_hero() and _hinders(hero) == "" and m.tick >= hero.dodge_ready_at and HandRules.breathless(hero.fresh_at, m.tick, HandRules.ROLL_BREATH) == 0.0


## source: null for the lantern and the cargo. threat: what has gone past, {} for a blow at whoever leaves.
static func tell(m: Node, source: Actor, hero: Actor, threat := {}) -> void:
	m.emit("slipped", {"actor": hero.id, "source": source.id if source != null else 0, "kind": threat.get("kind", "")})


# --- the screen ------------------------------------------------------------------

## What is on its way to this hero and is not for a block to meet: waves, the lantern's light and the cargo, as [whose, 0 for nobody's,
## the tick it comes at, a word of HandRules.LEAVE, the percent of the damage that would come through to whoever stays]. The blows of arms and the arrows are told by Block.foretells.
static func foretells(m: Node, hero: Actor) -> Array:
	var out: Array = []
	if m.combat != Combat.NEW or not hero.can_act():
		return out
	for coming: Array in m.Threats.sweeps(m):
		var body: Actor = coming[0]
		if (body == null or body.hidden == 0 and Ailments.sees(hero, body)) and hero in m.Threats.found(m, body, coming[1]):
			out.append([body.id if body != null else 0, coming[2], coming[1]["kind"], HandRules.percent(m.Zone.foretold(m, body, coming[1]["kind"], hero))])
	return out
