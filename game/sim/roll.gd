extends RefCounted
## The new way of fighting: the roll and the dash of a hero, both on one key, and the breath they take. For a moment after
## the press whatever a foe does goes past whoever rolls. The numbers and the reckoning of the moment and of the breath
## are core/hand.gd, the step itself is the one of the old way (`_dodge` in sim/match.gd), the places where a blow asks
## are Threats.come_true and Reactions.step. A body the master plays steps aside as it always did.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Tempo := preload("res://sim/tempo.gd")


# --- the player ----------------------------------------------------------------

## The key goes down. data: "dir", "moment", the tick the player saw then, with its fraction.
static func begin(m: Node, hero: Actor, data: Dictionary) -> String:
	var why := _hinders(hero)
	if why != "":
		return why
	if m.tick < hero.dodge_ready_at:
		return "Перекат ещё не закончен"
	why = _breathless(m, hero, HandRules.ROLL_BREATH)
	if why == "":
		why = m._dodge(hero, data.get("dir", Vector2.ZERO))
	if why != "":
		return why
	var saw: Variant = data.get("moment")
	hero.rolled_at = clampf(saw, m.tick - HandRules.BLOCK_LATE, m.tick + 1.0) if saw is float and is_finite(saw) else float(m.tick)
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
		return "Вы и так в рывке"
	why = Tempo.main_refusal(m, hero)
	var paid: bool = hero.rolled_at > 0.0 and m.tick <= hero.dodge_until + HandRules.DASH_LATE # it grows out of a roll
	if why == "" and not paid:
		why = _breathless(m, hero, HandRules.DASH_BREATH)
	if why != "":
		return why
	Tempo.spend_main(m, hero, HandRules.DASH_PAUSE)
	if not paid:
		hero.fresh_at = HandRules.spent(hero.fresh_at, m.tick, HandRules.DASH_BREATH)
	hero.dash_until = m.tick + C.CUNNING_TICKS
	m.emit("sprint", {"actor": hero.id})
	return ""


static func _hinders(hero: Actor) -> String:
	if hero.prone:
		return "Сначала встаньте"
	return "Вас что-то держит: с места не сойти" if hero.under("still") else ""


static func _breathless(m: Node, hero: Actor, cost: int) -> String:
	var wait := HandRules.breathless(hero.fresh_at, m.tick, cost)
	return "" if wait == 0.0 else "Вы запыхались: ещё " + HandRules.seconds(wait)


# --- a blow goes past ------------------------------------------------------------

## Whether what comes in this very tick goes past this body. A steed leaps with whoever rides it.
static func slips(m: Node, body: Actor) -> bool:
	var hero: Actor = m.actors.get(body.rider, body)
	return m.combat == Combat.NEW and hero.rolled_at > 0.0 and hero.dodge_until >= m.tick and HandRules.meets(hero.rolled_at, m.tick, HandRules.ROLL_SAFE)


## All of those in the party.
static func rolling(m: Node) -> Array:
	return m._party().filter(func(actor: Actor) -> bool: return slips(m, actor)) if m.combat == Combat.NEW and m.guard_attacks else []


## source: null for the lantern.
static func tell(m: Node, source: Actor, hero: Actor) -> void:
	m.emit("slipped", {"actor": hero.id, "source": source.id if source != null else 0})


# --- the screen ------------------------------------------------------------------

## What is on its way to this hero and is not for a block to meet: waves and the lantern's light, as [whose, 0 for nobody's,
## the tick it comes at]. The blows of arms and the arrows are told by Block.foretells.
static func foretells(m: Node, hero: Actor) -> Array:
	var out: Array = []
	if m.combat != Combat.NEW or not hero.can_act():
		return out
	for coming: Array in m.Threats.sweeps(m):
		var body: Actor = coming[0]
		if (body == null or body.hidden == 0 and Ailments.sees(hero, body)) and hero in m.Threats.found(m, body, coming[1]):
			out.append([body.id if body != null else 0, coming[2]])
	return out
