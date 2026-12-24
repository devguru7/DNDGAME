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


## The key goes down. data: "moment", the tick the player saw then, with its fraction.
static func raise(m: Node, hero: Actor, data: Dictionary) -> String:
	if m.combat != Combat.NEW:
		return "Блок есть только в новом бою"
	if not hero.is_hero():
		return "Это могут герои"
	if hero.prone:
		return "Лёжа не закрыться"
	if m.tick < hero.block_ready_at:
		return "Рука ещё не вернулась"
	var saw: Variant = data.get("moment")
	hero.block_at = clampf(saw, m.tick - HandRules.BLOCK_LATE, m.tick + 1.0) if saw is float and is_finite(saw) else float(m.tick)
	hero.block_ready_at = m.tick + HandRules.BLOCK_PAUSE
	m.emit("block", {"actor": hero.id})
	return ""


## Those of the ones it has found who turn this blow aside. It is told, and nothing is left of it for them.
static func met(m: Node, body: Actor, threat: Dictionary, victims: Array[Actor]) -> Array[Actor]:
	var out: Array[Actor] = []
	if m.combat != Combat.NEW or not m.guard_attacks or body == null or threat["kind"] not in ["swing", "aim"]:
		return out
	for hero in victims:
		var early: float = m.tick - hero.block_at
		if not hero.is_hero() or not hero.can_act() or hero.block_at <= 0.0 or early < 0.0 or early > HandRules.BLOCK_PAUSE:
			continue # nothing was raised against it
		var why := _hinders(m, hero, body, threat)
		var wide := window(m, hero)
		if why == "" and HandRules.meets(hero.block_at, m.tick, wide):
			hero.block_ready_at = m.tick
			out.append(hero)
			m.emit("blocked", {"actor": hero.id, "source": body.id, "kept": true})
		else:
			m.emit("blocked", {"actor": hero.id, "source": body.id, "kept": false, "why": why, "early": maxf(early / C.TPS - wide, 0.0)}, [hero.seat])
	return out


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
