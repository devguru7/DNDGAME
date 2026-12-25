extends RefCounted
## The monk of the Open Hand: fists and feet, a flurry paid for once, a stunning blow, the
## wind step, and a hand that turns a blow back. Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Charge := preload("res://sim/charge.gd")
const Rules := preload("res://core/rules.gd")
const Stocks := preload("res://core/stocks.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")

const SPENT := "Сосредоточение кончилось: нужен отдых"
const NOBODY := "Нет врага рядом"
## The blows go round: which limb lands is told to everybody, so all see the same one.
const MOVES := [["punch", "Кулак"], ["palm", "Ладонь"], ["kick", "Нога"]]


static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	match [number, alt]:
		[1, false]:
			return _flurry(m, actor, target)
		[1, true]:
			actor.style = next_style(actor.style)
			return ""
		[2, false]:
			return _wind_step(m, actor)
		[2, true]:
			return _patience(m, actor)
		[3, false]:
			return _aim_stun(actor)
		[3, true]:
			return _renew(m, actor)
	if number == 4:
		return m.Powers.throw_blade(m, actor, target, aim, "thrown_dagger", {"field": "daggers", "none": "Кинжалы кончились", "event": "dagger"})
	return "Такого умения нет"


static func next_style(style: String) -> String:
	for i in C.STYLES.size():
		if C.STYLES[i][0] == style:
			return C.STYLES[(i + 1) % C.STYLES.size()][0]
	return C.STYLES[0][0]


# --- blows -------------------------------------------------------------------

## One unarmed strike, whoever asked for it. 1: a foe was hit.
static func blow(m: Node, actor: Actor, target: Actor, brace: String, prefix := "", options: Dictionary = {}) -> int:
	var move: Array = MOVES[actor.combo % MOVES.size()]
	actor.combo = (actor.combo + 1) % MOVES.size()
	var all := {"type": Arms.ALL["fist"]["harm"], "arm": "fist", "move": move[0], "series": prefix != ""}
	all.merge(options)
	var hit: int = m.Strikes.beast_blow(m, actor, target, false, brace, str(move[1]) if prefix == "" else prefix + str(move[1]).to_lower(), Arms.ALL["fist"]["dice"], all)
	if hit == 1:
		landed(m, actor, target)
	return hit


## Stunning Strike: once a round, and only a blow that lands costs anything.
static func landed(m: Node, actor: Actor, target: Actor) -> void:
	if not actor.stunning or actor.poise <= 0 or m.tick < actor.stun_at or not target.in_fight() or not target.is_foe() or not Will.stunnable(m, target):
		return
	actor.poise -= 1
	actor.stunning = false
	actor.stun_at = m.tick + C.ROUND
	var roll: Dictionary = m.Powers.save(m, target, "con", C.MONK_DC)
	Will.turn(m, target, roll, Will.ACT)
	m.emit("stun_try", {"actor": actor.id, "target": target.id, "ability": "ТЕЛ", "face": roll["face"], "bonus": roll["bonus"], "dc": C.MONK_DC, "saved": roll["saved"]})
	if roll["saved"]:
		target.slow_until = maxi(target.slow_until, m.tick + C.ROUND)
		target.shaken_until = m.tick + C.ROUND
	else:
		Will.stun(m, actor, target)


static func _aim_stun(actor: Actor) -> String:
	if not actor.stunning and actor.poise <= 0:
		return SPENT
	actor.stunning = not actor.stunning
	return ""


## The nearest foe an arm can reach, the one pointed at first.
static func _in_reach(m: Node, actor: Actor, wanted: Actor) -> Actor:
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if not other.is_foe() or not other.in_fight() or Ailments.charmed_by(actor, other) or not m.can_touch(actor, other):
			continue
		if other == wanted:
			return other
		if best == null or actor.flat_distance(other.position) < actor.flat_distance(best.position):
			best = other
	return best


## One focus point and one bonus action buy two blows, whatever becomes of them. Without
## focus the bonus action still gives one.
static func _flurry(m: Node, actor: Actor, target: Actor) -> String:
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	if target != null and Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	var foe := _in_reach(m, actor, target)
	if foe == null:
		return NOBODY
	var paid := actor.poise > 0
	if paid:
		actor.poise -= 1
	Tempo.spend_bonus(m, actor)
	m.emit("flurry", {"actor": actor.id, "target": foe.id, "blows": 2 if paid else 1})
	actor.flurry = {"left": 2 if paid else 1, "at": m.tick, "target": foe.id, "hits": 0, "paid": paid}
	_next_blow(m, actor)
	return ""


## The rest of a flurry follows by itself, at its own tick.
static func step(m: Node, actor: Actor) -> void:
	if actor.flurry.is_empty() or m.tick < int(actor.flurry["at"]):
		return
	if not actor.can_act():
		actor.flurry = {}
		return
	_next_blow(m, actor)


static func _next_blow(m: Node, actor: Actor) -> void:
	var series: Dictionary = actor.flurry
	var first: Actor = m.actors.get(series["target"])
	var foe := _in_reach(m, actor, first)
	series["left"] -= 1
	if foe != first and first != null and first.in_fight() and series["hits"] > 0: # a push it was already owed
		_impose(m, actor, first)
		series["hits"] = 0
	if foe != null:
		actor.face_towards(foe.position)
		if foe.id != series["target"]:
			series["hits"] = 0
			series["target"] = foe.id
	if blow(m, actor, foe, "", "Шквал: ", {"hand": false}) == 1:
		series["hits"] += 1
	if series["paid"] and foe != null and foe.in_fight():
		if actor.style != "push":
			if series["hits"] > 0:
				_impose(m, actor, foe)
				series["hits"] = 0
		elif series["left"] == 0: # a push at once would carry the foe out of the second blow
			while series["hits"] > 0 and not _impose(m, actor, foe):
				series["hits"] -= 1
	if series["left"] <= 0:
		actor.flurry = {}
	else:
		series["at"] = m.tick + C.FLURRY_GAP


## Open Hand Technique, one effect for every blow of the flurry that landed.
static func _impose(m: Node, actor: Actor, foe: Actor) -> bool:
	if actor.style == "addle":
		Tempo.delay_reaction(m, foe, C.ROUND)
		m.emit("open_hand", {"actor": actor.id, "target": foe.id, "style": "addle", "saved": false})
		return true
	if actor.style == "topple" and (foe.prone or not Charge.falls(m, actor, foe)):
		return true
	var ability := "str" if actor.style == "push" else "dex"
	var roll: Dictionary = m.Powers.save(m, foe, ability, C.MONK_DC)
	if actor.style == "topple":
		Will.turn(m, foe, roll, Will.FALL)
	m.emit("open_hand", {"actor": actor.id, "target": foe.id, "style": actor.style, "ability": "СИЛ" if ability == "str" else "ЛОВ",
		"face": roll["face"], "bonus": roll["bonus"], "dc": C.MONK_DC, "saved": roll["saved"]})
	if roll["saved"]:
		return false
	if actor.style == "push":
		var away := Vector3(foe.position.x - actor.position.x, 0, foe.position.z - actor.position.z)
		m._push(foe, (away.normalized() if away.length() > 0.01 else actor.forward()) * C.HAND_PUSH)
	else:
		foe.fall_out()
		foe.stands_at = 0
	return true


# --- footwork ----------------------------------------------------------------

## A dash for nothing; with a foe at arm's length one focus point also buys a clean exit.
static func _wind_step(m: Node, actor: Actor) -> String:
	var reason := _footwork(m, actor)
	if reason == "":
		reason = m.Roll.hinders_hurry(m, actor)
	if reason != "":
		return reason
	var clean: bool = actor.poise > 0 and m.Blows.hostile_adjacent(m, actor)
	if clean:
		actor.poise -= 1
		actor.disengage_until = m.tick + C.CUNNING_TICKS
	m.Roll.hurry(m, actor)
	Tempo.spend_bonus(m, actor)
	m.emit("wind_step", {"actor": actor.id, "clean": clean})
	return ""


## Leaving without a blow after one is free; a focus point also turns attacks aside for a round.
static func _patience(m: Node, actor: Actor) -> String:
	var reason := _footwork(m, actor)
	if reason != "":
		return reason
	var full := actor.poise > 0
	if full:
		actor.poise -= 1
		actor.patient_until = m.tick + C.ROUND
	actor.disengage_until = m.tick + C.CUNNING_TICKS
	Tempo.spend_bonus(m, actor)
	m.emit("patience", {"actor": actor.id, "full": full})
	return ""


static func _footwork(m: Node, actor: Actor) -> String:
	if actor.prone:
		return "Сначала встаньте"
	return Tempo.bonus_refusal(m, actor)


## Dodge: gone as soon as its bearer is held or cannot act.
static func evades(m: Node, actor: Actor) -> bool:
	return actor.patient_until > m.tick and actor.can_act() and not actor.under("still")


## Uncanny Metabolism, once until a long rest: all focus back and some health.
static func _renew(m: Node, actor: Actor) -> String:
	if actor.renewed:
		return "Второй раз собраться можно только после долгого отдыха"
	var most: int = Stocks.full(actor.kind, "poise", m.combat)
	if actor.poise >= most:
		return "Сосредоточение и так полное"
	actor.renewed = true
	actor.poise = most
	m.emit("renewed", {"actor": actor.id})
	m.emit("heal", {"actor": actor.id, "target": actor.id, "amount": m.Powers.heal(m, actor, m.dice.roll(C.FIST_DIE) + 5), "what": "Собраться с духом"})
	return ""


# --- reactions -----------------------------------------------------------------

## Deflect Attacks: 1d10 + 9 off a blow or a shot. Returns what was taken off.
static func deflect(m: Node, source: Actor, target: Actor, total: int, type: String) -> int:
	if total <= 0 or not may_deflect(m, target, type) or not m.Reactions.agrees(m, target, "deflect"):
		return 0
	m.Reactions.spend(m, target, "отводит удар", source.id)
	return mini(total, m.dice.roll(10) + C.DEFLECT)


static func may_deflect(m: Node, target: Actor, type: String) -> bool:
	return target.kind == "monk" and type in m.Powers.HARD and m.Reactions.ready(m, target)


## What was stopped entirely goes back for a focus point: to the attacker if it is near.
static func give_back(m: Node, actor: Actor, source: Actor, ranged: bool, type: String) -> void:
	if actor.poise <= 0 or not actor.can_act():
		return
	var far := C.RETURN_RANGE if ranged else C.REACH + source.radius
	if not source.in_fight() or not source.is_foe() or Ailments.charmed_by(actor, source) or not Ailments.sees(actor, source) \
			or actor.position.distance_to(source.position) > far or not m.line_clear(actor.eye(), source.eye()) \
			or not m.Reactions.agrees(m, actor, "give_back", true, {"source": source.id, "ranged": ranged, "type": type}):
		return
	actor.poise -= 1
	var roll: Dictionary = m.Powers.save(m, source, "dex", C.MONK_DC)
	var amount := 0
	if not roll["saved"]:
		amount = m.Powers.soak(m, source, Rules.total(m.dice.rolls(2, C.FIST_DIE)) + 4, type)
	m.emit("give_back", {"actor": actor.id, "target": source.id, "ranged": ranged, "ability": "ЛОВ", "face": roll["face"], "bonus": roll["bonus"],
		"dc": C.MONK_DC, "saved": roll["saved"], "damage": amount})
	m.hurt(source, amount, false, actor)


## Slow Fall: what is left of the damage of a fall.
static func soft_landing(m: Node, actor: Actor, amount: int) -> int:
	if actor.kind != "monk" or not m.Reactions.ready(m, actor) or not m.Reactions.agrees(m, actor, "soft_landing"):
		return amount
	m.Reactions.spend(m, actor, "смягчает падение")
	return maxi(0, amount - C.SLOW_FALL)
