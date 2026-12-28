extends RefCounted
## The new way of fighting: a block. The player raises it by hand at the very end of the wind-up, and a blow it meets
## does nothing at all. The numbers and the reckoning of the window are core/hand.gd, the place where a blow asks
## is Threats.come_true. Whoever does not press is simply struck: nothing here waits for an answer.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Arms := preload("res://core/arms.gd")
const HandRules := preload("res://core/hand.gd")
const Items := preload("res://core/items.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Hand := preload("res://sim/hand.gd")
const Lag := preload("res://sim/lag.gd")

const MEETS := ["swing", "aim", "leap", "harpoon"] # nobody turns a wave or a light aside


## The key goes down. data: "moment", the tick the player saw then, with its fraction; "side": where the mouse went with it, see SIDES in core/hand.gd.
static func raise(m: Node, hero: Actor, data: Dictionary) -> String:
	if m.combat != Combat.NEW:
		return "Блок есть только в новом бою"
	if not hero.is_hero():
		return "Это могут герои"
	if data.get("side", "") not in HandRules.SIDES and data.get("side", "") != "":
		return "Такой стороны нет"
	if hero.prone:
		return "Лёжа не закрыться"
	if m.tick < hero.block_ready_at:
		return "Рука ещё не вернулась"
	hero.block_at = HandRules.believed(data.get("moment"), m.tick, Lag.of(m, hero))
	hero.block_side = data.get("side", "")
	hero.block_ready_at = m.tick + HandRules.BLOCK_PAUSE
	m.emit("block", {"actor": hero.id})
	return ""


## Those of the ones it has found who turn this blow aside. It is told, and nothing is left of it for them. came: the tick
## it has come at, when it has waited for them.
static func met(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor], came := -1) -> Array[Actor]:
	var out: Array[Actor] = []
	if m.combat != Combat.NEW or not m.guard_attacks or body == null or threat["kind"] not in MEETS:
		return out
	came = m.tick if came < 0 else came
	for hero in victims:
		var early: float = came - hero.block_at
		if not hero.is_hero() or not hero.can_act() or hero.block_at <= 0.0 or early < 0.0 or early > HandRules.BLOCK_PAUSE:
			continue # nothing was raised against it
		if stands(m, hero, body, threat, came):
			hero.block_ready_at = m.tick
			out.append(hero)
			var counter: bool = hero.kind in HandRules.COUNTERS and hero.form == "" and threat["kind"] == "swing" and hero.block_side == body.stroke
			if counter:
				Hand.countered(m, hero, body)
			m.emit("blocked", {"actor": hero.id, "source": body.id, "kept": true}.merged({"counter": true} if counter else {}))
		else:
			m.emit("blocked", {"actor": hero.id, "source": body.id, "kept": false, "why": _hinders(m, hero, body, threat), "early": maxf(early / C.TPS - window(m, hero), 0.0)}, [hero.seat])
	return out


## Whether the block of this hero meets what comes at this tick.
static func stands(m: Node, hero: Actor, body: Actor, threat: Dictionary, came: int) -> bool:
	return body != null and threat["kind"] in MEETS and hero.is_hero() and hero.can_act() and hero.block_at > 0.0 \
		and _hinders(m, hero, body, threat) == "" and HandRules.meets(hero.block_at, came, window(m, hero))


## Whether this hero may still press against a blow that has come: only the turn of the head may be on its way as well.
static func may(m: Node, hero: Actor, body: Actor, threat: Dictionary) -> bool:
	return body != null and threat["kind"] in MEETS and hero.is_hero() and m.tick >= hero.block_ready_at and _hinders(m, hero, body, threat) in ["", "turn"]


## For how many seconds this hero's block stands: by the bonus to hit of what is in the hands. Whoever would strike with
## disadvantage because of their own state has only the shortest.
static func window(m: Node, hero: Actor) -> float:
	if hero.under("clumsy") or Ailments.scared(m, hero):
		return HandRules.block_window(0.0)
	return HandRules.block_window(Hand.worth(m, hero, m.Blows.bonus_of(m, m.Blows.Blow.new(hero, hero, "", 0, 0, 0, false, _held(m, hero)))))


## What the hero meets a blow with, as options for a blow of it.
static func _held(m: Node, hero: Actor) -> Dictionary:
	var held: Dictionary = m.Strikes.at_hand(m, hero)
	if not held.is_empty():
		return held
	var key: String = Arms.GUARD[hero.kind]
	return {"arm": key, "to_hit": Arms.own_bonus(key, hero.stats.get("bare", hero.stats)["abilities"])}


## A word of HandRules.BLOCK_NOT, "" when a block would meet this blow.
static func _hinders(m: Node, hero: Actor, body: Actor, threat: Dictionary) -> String:
	if hero.prone:
		return "prone"
	if threat["kind"] == "aim" and (hero.kind not in Items.SHIELDED or hero.grip == "two" or hero.form != ""):
		return "arrow"
	if not Ailments.sees(hero, body):
		return "unseen"
	return "" if Reach.ahead(hero.position, hero.forward(), body.position, HandRules.BLOCK_SIDE) else "turn"


## For the player's screen: the blows on their way that would find this hero right now, the nearest first, as [who strikes,
## the tick it comes at, a word of HandRules.BLOCK_NOT], the seconds a block stands, the tick the next one may be raised
## at. A foe the hero does not see is not in it.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	if m.combat != Combat.NEW or not hero.can_act():
		return {}
	var blows: Array = []
	for coming: Array in m.Threats.on_their_way(m):
		var body: Actor = coming[0]
		if body.hidden == 0 and Ailments.sees(hero, body) and hero in m.Threats.found(m, body, coming[1]):
			blows.append([body.id, coming[2], _hinders(m, hero, body, coming[1])])
	blows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return {"wide": window(m, hero), "ready": hero.block_ready_at, "blows": blows}
