extends RefCounted
## The new way of fighting: the player answers with a reaction by hand. A blow of a foe that has found somebody is held
## here for a moment when a reaction would help, and lands when it is answered for, or when the moment is over: nothing
## waits any longer than that, whoever is at the table. What a wound may be answered with is asked after it and holds
## nothing, and so is a blow at whoever walks away. The numbers are core/hand.gd; what a reaction needs and does lies with the reaction, see sim/reactions.gd.
## Both lists are plain data, they are saved as they are.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Hand := preload("res://sim/hand.gd")
const Lag := preload("res://sim/lag.gd")

const BLOWS := ["swing", "aim", "leap", "harpoon", "chase"] # and the rest are waves and lights, thrown against
const FLIES := ["aim", "harpoon"] # past whoever is not there on to whoever is next


# --- the setting ---------------------------------------------------------------

## R held down: the player answers, or a rule of the class does it for them.
static func choose(hero: Actor, mode: String) -> String:
	if not HandRules.ways(hero.kind).any(func(way: Array) -> bool: return way[0] == mode):
		return "Такой настройки нет"
	hero.asks = mode == HandRules.ASK
	hero.react = C.REACTIONS[hero.kind][0][0] if hero.asks else mode
	return ""


## Whether there is a player to answer for this one. Whoever is away, or has both hands on the letters, is answered for by the setting.
static func asks(m: Node, hero: Actor) -> bool:
	return m.combat == Combat.NEW and hero.is_hero() and hero.asks and hero.seat not in m.away and hero.seat not in m.writing


## Whether it is the player who decides about this answer now: while a blow of a foe lands, and not about what goes by itself;
## and always about a blow of their own at whoever leaves.
static func decides(m: Node, what: String) -> bool:
	return what == "leaving" or not m.landing.is_empty() and what not in HandRules.UNASKED


# --- a blow --------------------------------------------------------------------

## It has found its victims: it lands at once, or is held for whoever may answer. body: null for the lantern. late: those of
## the victims whose block or roll may still be on its way, see Lag.waits; came: the tick the blow has come at. The question and that
## wait go side by side and are counted from one tick, so they do not add up.
static func come(m: Node, body: Actor, threat: Dictionary, victims: Array, met: Array, late := {}, came := -1) -> void:
	came = m.tick if came < 0 else came
	var parts: Dictionary = m.Zone.parts(m, body, threat["kind"], victims) if m.combat == Combat.NEW and HandRules.LEAVE.has(threat["kind"]) else {}
	var asked := _asked(m, body, threat, victims, parts)
	if asked.is_empty() and late.is_empty():
		_deal(m, body, threat, victims, met, {}, {}, parts)
		return
	var until: int = came
	for id: int in asked: # an answer needs its time on the way as well
		until = maxi(until, came + HandRules.ASK_TICKS + Lag.hold(m, m.actors[id]))
	for id: int in late:
		until = maxi(until, late[id])
	var record := {"id": _next(m), "body": body.id if body != null else 0, "threat": threat, "came": came, "until": until, "asked": asked, "late": late,
		"victims": victims.map(func(victim: Actor) -> int: return victim.id), "met": met.map(func(hero: Actor) -> int: return hero.id), "at": {}, "parts": parts}
	if threat["kind"] in BLOWS: # it is dealt where it came, wherever they run meanwhile
		for actor: Actor in (victims if threat["kind"] not in FLIES else m._party()) + [body]: # an arrow may fly on to somebody else
			record["at"][actor.id] = actor.position
	if threat["kind"] != "chase" and body != null: # the arm stays raised, and whoever has raised it is busy
		body.windup_until = until
	m.held.append(record)


## A tick of the match, before new blows come true. A blow somebody is asked about is gone with whoever deals it, like a raised
## arm; one that only waits for a slow line has come already, and lands whatever becomes of them.
static func step(m: Node) -> void:
	for record: Dictionary in m.held.duplicate():
		var body: Actor = m.actors.get(record["body"])
		if record["body"] != 0 and (body == null or not record["asked"].is_empty() and (not body.can_act() or record["threat"]["kind"] != "chase" and body.windup_until == 0)):
			m.held.erase(record)
		elif not record["late"].is_empty() and _flies_on(m, body, record):
			pass
		elif m.tick >= record["until"] or record["late"].is_empty() and not record["asked"].keys().any(func(id: int) -> bool: return _awaited(m, record, id)):
			m.held.erase(record)
			_deal(m, body, record["threat"], _still(m, record["victims"]), _still(m, record["met"]), record["asked"], record["at"], record.get("parts", {}))
	m.replies = m.replies.filter(func(reply: Dictionary) -> bool: return m.tick < reply["until"])


## What has come meanwhile from those on a slow line: a block or a roll is judged by the tick of the blow, as if it had not
## waited, and whoever has walked out of it by now has done so in time by their own screen. Whether it is an arrow that flies on
## to whoever is next, and this record is over.
static func _flies_on(m: Node, body: Actor, record: Dictionary) -> bool:
	var late: Dictionary = record["late"]
	var threat: Dictionary = record["threat"]
	var now := _put(m, record["at"])
	var past := false # it goes past somebody
	for id: int in late.keys():
		var one: Actor = m.actors.get(id)
		if one != null and m.Roll.slips(m, one, record["came"]):
			m.Roll.tell(m, body, one, threat)
			past = true
			record["victims"].erase(id)
		elif one != null and Lag.strides(m, one, record["came"]) and not m.Block.stands(m, one, body, threat, record["came"]) and _out(m, body, record, one, now.get(id, one.position)):
			past = true
			record["victims"].erase(id)
		elif one != null and Lag.waited(m, one, body, threat, record["came"], late[id]):
			continue
		elif one != null and not m.Block.met(m, body, threat, [one] as Array[Actor], record["came"]).is_empty():
			record["met"].append(id)
			record["victims"].erase(id)
		late.erase(id)
	for id: int in record["asked"].keys(): # what would have saved somebody who is safe
		var offer: Dictionary = record["asked"][id]
		if offer["what"] == "cut_damage" and not record["victims"].is_empty():
			offer["for"] = record["victims"][0]
		elif offer["for"] not in record["victims"]:
			record["asked"].erase(id)
	var on: bool = past and threat["kind"] in FLIES
	if on:
		m.held.erase(record)
		m.Threats.come_true(m, body, threat, record["came"])
	_put(m, now)
	return on


## Whether this one stands where the blow does not get, everybody else being where it came. at: the place. They are left there then.
static func _out(m: Node, body: Actor, record: Dictionary, one: Actor, at: Vector3) -> bool:
	var came := one.position
	one.position = at
	if one in m.Threats.found(m, body, record["threat"], m.Roll.rolling(m, record["came"])):
		one.position = came
		return false
	record["at"].erase(one.id)
	return true


## Everybody in these places. Returns where they were.
static func _put(m: Node, at: Dictionary) -> Dictionary:
	var were := {}
	for id: int in at:
		if m.actors.has(id):
			were[id] = m.actors[id].position
			m.actors[id].position = at[id]
	return were


## Whether a blow of this body is held. chase: that at whoever leaves it, else that of a raised arm.
static func holds(m: Node, id: int, chase := false) -> bool:
	return m.held.any(func(record: Dictionary) -> bool: return record["body"] == id and (record["threat"]["kind"] == "chase") == chase)


static func _next(m: Node) -> int:
	m.next_ask += 1
	return m.next_ask - 1


static func _still(m: Node, ids: Array) -> Array[Actor]:
	var out: Array[Actor] = []
	for id: int in ids:
		var actor: Actor = m.actors.get(id)
		if actor != null and not actor.dead and not actor.gone():
			out.append(actor)
	return out


## Whether this one may still say yes and has not.
static func _awaited(m: Node, record: Dictionary, id: int) -> bool:
	var hero: Actor = m.actors.get(id)
	return hero != null and not record["asked"][id]["yes"] and asks(m, hero) and _able(m, hero, record["asked"][id]["what"])


## Whether this hero could answer with this now: not everything takes the reaction.
static func _able(m: Node, hero: Actor, what: String) -> bool:
	return hero.in_fight() if what in HandRules.NO_REACTION else m.Reactions.ready(m, hero)


## asked: what was answered; at: where everybody stood when it came; parts: how much of a wave each of them was to take then, see sim/zone.gd.
static func _deal(m: Node, body: Actor, threat: Dictionary, victims: Array, met: Array, asked: Dictionary, at := {}, parts := {}) -> void:
	var now := _put(m, at)
	m.landing = {"asked": asked, "parts": parts}
	if threat["kind"] != "chase":
		m.Threats.land(m, body, threat, victims, met)
	elif not victims.is_empty():
		m.Reactions.strike_leaving(m, body, victims[0])
	m.landing = {}
	_put(m, now)


# --- who is asked about what ----------------------------------------------------

## Number of a hero -> {"what": a word of HandRules.ASKED, "for": whom it saves, "yes": answered}, and for what changes
## the part of the damage that comes through "now" and "then", in percent.
static func _asked(m: Node, body: Actor, threat: Dictionary, victims: Array, parts: Dictionary) -> Dictionary:
	var out := {}
	if m.combat != Combat.NEW or not m.guard_attacks or victims.is_empty():
		return out
	for hero: Actor in m._heroes():
		if not asks(m, hero):
			continue
		for what: String in HandRules.ASKED:
			var offer := _offer(m, hero, what, body, threat["kind"], victims, parts) if _able(m, hero, what) else {}
			if not offer.is_empty():
				out[hero.id] = offer.merged({"what": what, "yes": false})
				break
	return out


## {} when this answer would not help.
static func _offer(m: Node, hero: Actor, what: String, body: Actor, kind: String, victims: Array, parts: Dictionary) -> Dictionary:
	var blow := kind in BLOWS
	var own := {"for": hero.id} if hero in victims else {}
	match what:
		"protect":
			for friend: Actor in victims if blow else []:
				if m.Reactions.may_protect(m, hero, body, friend):
					var part := _part(m, body, friend, kind, 0, true)
					if not part.is_empty():
						return part
		"shield":
			if blow and not own.is_empty() and m.Reactions.may_shield(m, hero):
				return _part(m, body, hero, kind, C.SHIELD_AC, false)
		"dodge":
			return own if blow and m.Reactions.may_dodge(m, body, hero) else {}
		"deflect":
			return own if blow and m.Monk.may_deflect(m, hero, body.move("attack").get("harm", "")) else {}
		"cut_damage":
			return {"for": victims[0].id} if blow and m.Bard.may_cut(m, hero, body) else {}
		"evade", "bardic", "inspire":
			var offer: Dictionary = m.Zone.offers(m, hero, what, body, kind, parts[hero.id]) if parts.has(hero.id) else {}
			return own.merged(offer) if not offer.is_empty() else {}
		"endure":
			return own if m.Kindred.may_endure(m, hero) else {}
	return {}


static func _part(m: Node, body: Actor, victim: Actor, kind: String, more: int, spoiled: bool) -> Dictionary:
	var now := roundi(m.Unaimed.foreseen(m, body, victim, kind in FLIES) * 100.0)
	var then := roundi(m.Unaimed.foreseen(m, body, victim, kind in FLIES, more, spoiled) * 100.0)
	return {"for": victim.id, "now": now, "then": then}.merged({"dice": true} if m.Guard.dices(m, body, victim) else {}) if then < now else {}


## The answer of the player, for Reactions.agrees. about: see there; "for": whom this one would save.
static func given(m: Node, hero: Actor, what: String, about: Dictionary) -> bool:
	if not HandRules.ASKED_AFTER.has(what):
		return pressed(m, hero, what) and about.get("for", hero.id) in [hero.id, m.landing["asked"][hero.id]["for"]]
	if m.landing.get("reply", []) == [hero.id, what]:
		m.landing["done"] = true
		return true
	_ask_after(m, hero, what, about)
	return false


## Whether the player has pressed for this very answer to the blow that lands now.
static func pressed(m: Node, hero: Actor, what: String) -> bool:
	var answer: Dictionary = m.landing.get("asked", {}).get(hero.id, {})
	return answer.get("yes", false) and answer["what"] == what


# --- after a wound --------------------------------------------------------------

## One question to one hero, the newest: of two about one wound that of the class, which is asked after that of the kind.
## Whoever leaves waits for nobody, but does not take the place of what is asked already: the player is pointing at it.
static func _ask_after(m: Node, hero: Actor, what: String, about: Dictionary) -> void:
	if what == "leaving" and m.replies.any(func(reply: Dictionary) -> bool: return reply["hero"] == hero.id and _stands(m, reply)):
		return
	m.replies = m.replies.filter(func(reply: Dictionary) -> bool: return reply["hero"] != hero.id)
	m.replies.append({"id": _next(m), "hero": hero.id, "what": what, "until": m.tick + HandRules.ASK_TICKS + Lag.hold(m, hero), "about": about})


static func _stands(m: Node, reply: Dictionary) -> bool:
	var hero: Actor = m.actors.get(reply["hero"])
	var source: Actor = m.actors.get(reply["about"]["source"])
	if hero != null and source != null and reply["what"] == "leaving":
		return asks(m, hero) and m.Reactions.may_follow(m, hero, source)
	return hero != null and source != null and source.in_fight() and asks(m, hero) and (hero.can_act() if reply["what"] == "give_back" else m.Reactions.ready(m, hero))


## The same call that has asked, once more: whether it is still possible is looked at again there.
static func _reply(m: Node, hero: Actor, reply: Dictionary, data: Dictionary) -> bool:
	var about: Dictionary = reply["about"]
	var source: Actor = m.actors[about["source"]]
	m.landing = {"reply": [hero.id, reply["what"]]}
	match reply["what"]:
		"give_back":
			m.Monk.give_back(m, hero, source, about["ranged"], about["type"])
		"rebuke":
			m.Warlock.rebuke(m, hero, source)
		"kin_answer":
			m.Kindred.answer(m, hero, source)
		"leaving":
			m.Reactions.follow(m, hero, source, data)
	var done: bool = m.landing.has("done")
	m.landing = {}
	return done


# --- the player ----------------------------------------------------------------

## R. data: "id", the question the player has seen, so that a late press does not answer another one; with a blow at whoever
## leaves also "aim" and "stroke", as with the left button.
static func press(m: Node, hero: Actor, data: Dictionary) -> String:
	var id := int(data.get("id", 0))
	if m.combat != Combat.NEW:
		return "Отвечать по подсказке можно только в новом бою"
	if foretells(m, hero).get("id", 0) != id or id <= 0:
		return "Поздно: отвечать уже не на что"
	var wrong := Hand.refuses(m, data)
	if wrong != "":
		return wrong
	for record: Dictionary in m.held:
		if record["id"] == id:
			record["asked"][hero.id]["yes"] = true
			return ""
	for reply: Dictionary in m.replies:
		if reply["id"] == id:
			m.replies.erase(reply)
			return "" if _reply(m, hero, reply, data) else "Ответить уже не выйдет: враг вне досягаемости"
	return ""


## For this player's screen: what R would answer now, {} for nothing. Of a foe the hero does not see neither the number nor the
## strength of the blow is told, only that it comes. "after": the blow is over, and what is asked is an answer to it.
## "kind": what kind of a threat it is, with "now" and "then" only. "hand": what is forgiven to a blow at whoever leaves, see Hand.foretells.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	if not asks(m, hero):
		return {}
	var answered: bool = m.held.any(func(record: Dictionary) -> bool: return record["asked"].get(hero.id, {}).get("yes", false))
	for record: Dictionary in m.held if not answered else []:
		if record["asked"].has(hero.id) and _awaited(m, record, hero.id):
			var asked: Dictionary = record["asked"][hero.id]
			var out := {"id": record["id"], "what": asked["what"], "until": record["until"], "came": record["came"], "for": asked["for"], "source": 0, "after": false}
			var body: Actor = m.actors.get(record["body"])
			var seen: bool = body != null and body.hidden == 0 and Ailments.sees(hero, body)
			if seen:
				out["source"] = body.id
			if asked.has("now") and (seen or record["body"] == 0): # the lantern and the cargo are nobody's secret
				out.merge({"now": asked["now"], "then": asked["then"], "kind": record["threat"]["kind"], "dice": asked.get("dice", false)})
			return out
	for reply: Dictionary in m.replies if not answered else []:
		if reply["hero"] == hero.id and _stands(m, reply):
			var out := {"id": reply["id"], "what": reply["what"], "until": reply["until"], "for": hero.id, "source": reply["about"]["source"], "after": true}
			if reply["what"] == "leaving":
				out["hand"] = Hand.forgives(m, hero, m.actors[out["source"]], m.Reactions.chases_with(m, hero)["options"])
			return out
	return {}
