extends RefCounted
## What everybody carries. A thing is one entry of match.things with one owner (0: it lies
## on the ground), so it can never be in two bags: whoever is served first gets it and the
## second hand finds nothing. Numbers come from core/items.gd.

const C := preload("res://core/config.gd")
const Items := preload("res://core/items.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")
const Rules := preload("res://core/rules.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Grimoire := preload("res://sim/grimoire.gd")

const NOT_YOURS := "Этой вещи у вас нет"
const PAWS := "В облике зверя вещами не пользуются"
const LIMIT := 80 # things in one match, the master's gifts included


# --- the list ----------------------------------------------------------------

static func add(m: Node, kind: String, owner: int, at := Vector3.ZERO, n := 1) -> Dictionary:
	var id: int = m.next_thing
	m.next_thing += 1
	m.things[id] = {"id": id, "kind": kind, "n": n, "left": int(Items.ALL[kind].get("charges", 0)), "owner": owner, "at": at, "worn": false}
	return m.things[id]


static func of(m: Node, owner: int, worn: Variant = null) -> Array:
	var ids: Array = []
	for id: int in m.things: # asked many times a tick
		if m.things[id]["owner"] == owner and (worn == null or m.things[id]["worn"] == worn):
			ids.append(id)
	ids.sort()
	return ids.map(func(id: int) -> Dictionary: return m.things[id])


static func has(actor: Actor, kind: String) -> bool:
	return kind in actor.stats.get("gear", {}).get("worn", [])


static func _carried(m: Node, actor: Actor, kind: String, worn: Variant = null) -> Dictionary:
	for thing: Dictionary in of(m, actor.id, worn):
		if thing["kind"] == kind and (not Items.ALL[kind].has("charges") or thing["left"] > 0):
			return thing
	return {}


## Lays the worn things and the drunk potions over the hero's own numbers.
static func refit(m: Node, actor: Actor) -> void:
	if not actor.is_hero():
		return
	var own: Dictionary = actor.stats.get("own", actor.stats)
	var fresh := Items.fitted(own, of(m, actor.id, true).map(func(thing: Dictionary) -> String: return thing["kind"]), actor.brews)
	fresh["name"] = own["name"]
	actor.stats = fresh
	if actor.form != "":
		actor.wear(actor.form)
	actor.max_hp = int(fresh["max_hp"]) + int(Grimoire.on(m, actor.id, "aid").get("left", 0))
	actor.hp = mini(actor.hp, actor.max_hp) # and never more for putting something on


## Moves up to n pieces into the bag or onto the belt. Returns how many fitted.
static func stow(m: Node, actor: Actor, thing: Dictionary, n: int) -> int:
	var facts: Dictionary = Items.ALL[thing["kind"]]
	n = mini(n, thing["n"])
	var left := n
	if facts.has("belt"):
		left = maxi(0, n - maxi(0, int(facts["hold"]) - int(actor.get(facts["belt"]))))
		actor.set(facts["belt"], int(actor.get(facts["belt"])) + n - left)
	else:
		if facts.has("stack"):
			for other: Dictionary in of(m, actor.id):
				if other["kind"] == thing["kind"] and left > 0:
					var more := mini(left, int(facts["stack"]) - int(other["n"]))
					other["n"] += more
					left -= more
		if left > 0 and of(m, actor.id, false).size() < Items.BAG:
			if left == thing["n"]: # the thing itself changes hands, with all it has left
				thing["owner"] = actor.id
				thing["worn"] = false
				return n
			add(m, thing["kind"], actor.id, Vector3.ZERO, left)
			left = 0
	thing["n"] -= n - left
	if thing["n"] <= 0:
		m.things.erase(thing["id"])
	return n - left


## Puts pieces on the ground, on top of a pile of the same if there is one.
static func lay(m: Node, thing: Dictionary, n: int, at: Vector3) -> void:
	var facts: Dictionary = Items.ALL[thing["kind"]]
	if facts.has("stack") or facts.has("belt"):
		for other: Dictionary in of(m, 0):
			if other["kind"] == thing["kind"] and not other.has("spread") and (other["at"] as Vector3).distance_to(at) < 0.9:
				other["n"] += n
				thing["n"] -= n
				if thing["n"] <= 0:
					m.things.erase(thing["id"])
				return
	if n < thing["n"]:
		thing["n"] -= n
		add(m, thing["kind"], 0, at, n)
		return
	thing["owner"] = 0
	thing["worn"] = false
	thing["at"] = at


## The dead and the taken drop everything where they lie.
static func spill(m: Node, actor: Actor) -> void:
	for id: int in Items.BELTS:
		var field: String = Items.ALL[Items.BELTS[id]]["belt"]
		if actor.is_hero() and int(actor.get(field)) > 0:
			add(m, Items.BELTS[id], actor.id, Vector3.ZERO, int(actor.get(field)))
			actor.set(field, 0)
	var mine := of(m, actor.id)
	for i in mine.size():
		var spot := actor.position + Vector3(0.7, 0, 0).rotated(Vector3.UP, TAU * i / mine.size())
		lay(m, mine[i], mine[i]["n"], spot if m.line_clear(actor.position + Vector3(0, 0.4, 0), spot + Vector3(0, 0.4, 0)) and Map.walkable(spot.x, spot.z) else actor.position)
	if not mine.is_empty():
		refit(m, actor)
		m.emit("spilled", {"actor": actor.id, "count": mine.size()})


# --- commands ----------------------------------------------------------------

static func command(m: Node, actor: Actor, data: Dictionary) -> String:
	if not actor.is_hero():
		return "Это могут герои"
	if actor.form != "":
		return PAWS
	if actor.grappling != 0:
		return "Руки заняты: вы держите врага"
	var id := int(data.get("id", 0))
	var n := maxi(1, int(data.get("n", 1)))
	var what := str(data.get("do", ""))
	if what == "take":
		return _take(m, actor, m.things.get(id, {}))
	var thing: Dictionary = m.things.get(id, {})
	if Items.BELTS.has(id) and what in ["drop", "give"]:
		var field: String = Items.ALL[Items.BELTS[id]]["belt"]
		n = mini(n, int(actor.get(field)))
		thing = {"id": 0, "kind": Items.BELTS[id], "n": n, "left": 0, "owner": actor.id, "at": Vector3.ZERO, "worn": false} if n > 0 else {}
	if thing.is_empty() or thing["owner"] != actor.id:
		return NOT_YOURS
	n = mini(n, thing["n"])
	var aim: Variant = data.get("aim", Vector3.ZERO)
	var target: Actor = m.actors.get(int(data.get("target", 0)))
	match what:
		"drop":
			if thing["id"] == 0:
				actor.set(Items.ALL[thing["kind"]]["belt"], int(actor.get(Items.ALL[thing["kind"]]["belt"])) - n)
				thing = add(m, thing["kind"], actor.id, Vector3.ZERO, n)
			lay(m, thing, n, actor.position)
			m.Quiver.leaves(m, actor)
			refit(m, actor)
			m.emit("dropped", {"actor": actor.id, "kind": thing["kind"], "n": n})
			return ""
		"give":
			return _give(m, actor, m.actors.get(int(data.get("to", 0))), thing, n)
		"wear":
			return _wear(m, actor, thing)
		"off":
			return _take_off(m, actor, thing)
		"use":
			return _use(m, actor, thing, target, aim if aim is Vector3 and (aim as Vector3).is_finite() else actor.position, data)
	return "Неизвестная команда"


static func _reaches(m: Node, actor: Actor, at: Vector3) -> bool:
	return Reach.loose(m.get_world_3d().direct_space_state, actor.position, actor.eye(), at)


static func _take(m: Node, actor: Actor, thing: Dictionary) -> String:
	if thing.is_empty() or thing["owner"] != 0:
		return "Это уже подняли"
	if thing.has("spread"):
		return "Рассыпаны: собирать дольше, чем бой"
	if not _reaches(m, actor, thing["at"]):
		return "Подойдите ближе"
	var kind: String = thing["kind"]
	var free: bool = m.Quiver.heap(m, thing)
	var moved := stow(m, actor, thing, thing["n"])
	if moved == 0:
		return "Больше не унести: %s" % Items.ALL[kind]["name"] if Items.ALL[kind].has("belt") else "Сумка полна: %d из %d" % [Items.BAG, Items.BAG]
	if not free:
		Tempo.delay_main(m, actor, C.PICK_TICKS)
	actor.channel_until = 0
	m.emit("took", {"actor": actor.id, "kind": kind, "n": moved, "at": actor.position})
	return ""


static func _give(m: Node, actor: Actor, other: Actor, thing: Dictionary, n: int) -> String:
	if other == null or other == actor or not other.is_hero() or other.dead:
		return "Некому передать"
	if not _reaches(m, actor, other.position):
		return "Подойдите к товарищу ближе"
	if other.form != "":
		return "Товарищ в облике зверя: взять нечем"
	var kind: String = thing["kind"]
	var belt: bool = thing["id"] == 0
	var moved := stow(m, other, thing, n)
	if belt:
		actor.set(Items.ALL[kind]["belt"], int(actor.get(Items.ALL[kind]["belt"])) - moved)
	if moved == 0:
		return "%s: некуда положить" % other.stats["name"]
	refit(m, actor)
	m.emit("gave", {"actor": actor.id, "to": other.id, "kind": kind, "n": moved})
	return ""


## Why this hero cannot put the thing on, or "".
static func unfit(actor: Actor, kind: String) -> String:
	if not Items.wearable(kind):
		return "Это не носят"
	if Items.fits(kind, actor.kind, Stocks.slots_of(actor.kind) != [0, 0, 0]):
		return ""
	if kind == "bracers_defense":
		return "Действуют только без доспеха и щита"
	return "Нужен тот, кто колдует" if Items.ALL[kind]["who"] is String else "%s с этим не обращается" % C.HEROES[actor.kind]["name"]


static func _wear(m: Node, actor: Actor, thing: Dictionary) -> String:
	if thing["worn"]:
		return "Уже надето"
	var reason := unfit(actor, thing["kind"])
	if reason == "":
		reason = _bond_free(m, actor, thing)
	if reason != "":
		return reason
	if not Tempo.hands_free(m, actor):
		return "Руки ещё заняты"
	if Items.ALL[thing["kind"]].get("bond", false): # the thing has to get used to its new owner
		m.mission._channel(m, actor, "don:%d" % thing["id"], C.BOND_TICKS)
		return ""
	Tempo.delay_main(m, actor, C.DON_TICKS)
	_put_on(m, actor, thing)
	return ""


static func _bond_free(m: Node, actor: Actor, thing: Dictionary) -> String:
	if not Items.ALL[thing["kind"]].get("bond", false):
		return ""
	var bonds := of(m, actor.id, true).filter(func(other: Dictionary) -> bool: return Items.ALL[other["kind"]].get("bond", false))
	if bonds.any(func(other: Dictionary) -> bool: return other["kind"] == thing["kind"]):
		return "Вторая такая же вещь не подействует"
	var same := bonds.filter(func(other: Dictionary) -> bool: return Items.ALL[other["kind"]]["slot"] == Items.ALL[thing["kind"]]["slot"])
	var frees: bool = same.size() >= Items.SLOTS[Items.ALL[thing["kind"]]["slot"]][1]
	return "Настроиться можно только на %d вещи: снимите одну" % Items.BONDS if bonds.size() >= Items.BONDS and not frees else ""


## The place on the body is freed first; what was there goes into the bag the thing left.
static func _put_on(m: Node, actor: Actor, thing: Dictionary) -> void:
	var slot: String = Items.ALL[thing["kind"]]["slot"]
	var there := of(m, actor.id, true).filter(func(other: Dictionary) -> bool: return Items.ALL[other["kind"]]["slot"] == slot)
	if there.size() >= int(Items.SLOTS[slot][1]):
		there[0]["worn"] = false
	thing["worn"] = true
	actor.channel_until = 0
	refit(m, actor)
	m.emit("donned", {"actor": actor.id, "kind": thing["kind"]})


## Called when the hero kept still for the whole attunement.
static func bonded(m: Node, actor: Actor, id: int) -> void:
	var thing: Dictionary = m.things.get(id, {})
	if not thing.is_empty() and thing["owner"] == actor.id and not thing["worn"] and unfit(actor, thing["kind"]) == "" and _bond_free(m, actor, thing) == "" and actor.form == "":
		_put_on(m, actor, thing)


static func _take_off(m: Node, actor: Actor, thing: Dictionary) -> String:
	if not thing["worn"]:
		return "И так не надето"
	if of(m, actor.id, false).size() >= Items.BAG:
		return "Сумка полна: снять некуда"
	if not Tempo.hands_free(m, actor):
		return "Руки ещё заняты"
	Tempo.delay_main(m, actor, C.DON_TICKS)
	thing["worn"] = false
	refit(m, actor)
	m.emit("doffed", {"actor": actor.id, "kind": thing["kind"]})
	return ""


# --- using -------------------------------------------------------------------

static func _use(m: Node, actor: Actor, thing: Dictionary, target: Actor, aim: Vector3, data: Dictionary) -> String:
	match Items.ALL[thing["kind"]].get("use", ""):
		"drink":
			return _drink(m, actor, thing, target)
		"throw":
			return _throw(m, actor, thing, target, bool(data.get("rope", false)))
		"scatter":
			return _scatter(m, actor, thing)
		"scroll":
			return Scrolls.read(m, actor, thing, target, aim, bool(data.get("alt", false)))
		"heels":
			return _heels(m, actor, thing)
		"pearl":
			return _pearl(m, actor, thing)
		"missiles":
			return _wand(m, actor, thing, target, 3 if data.get("alt", false) else 1)
	return "Наденьте эту вещь" if Items.wearable(thing["kind"]) else "Пригодится само: %s" % Items.ALL[thing["kind"]]["text"]


static func _spend(m: Node, thing: Dictionary) -> void:
	thing["n"] -= 1
	if thing["n"] <= 0:
		m.things.erase(thing["id"])


static func _drink(m: Node, actor: Actor, thing: Dictionary, target: Actor) -> String:
	if not Tempo.bonus_ready(m, actor):
		return Tempo.bonus_refusal(m, actor)
	var facts: Dictionary = Items.ALL[thing["kind"]]
	var drinker := actor
	if target != null and target != actor and target.is_hero() and not target.dead and not target.gone() and _reaches(m, actor, target.position):
		drinker = target
	var amount := 0
	if facts.has("heal"):
		if drinker.hp >= drinker.max_hp:
			return "%s и так цел" % drinker.stats["name"]
		amount = m.Powers.heal(m, drinker, Rules.total(m.dice.rolls(facts["heal"][0], facts["heal"][1])) + int(facts["heal"][2]))
	elif not drinker.in_fight():
		return "Сейчас это не поможет"
	elif drinker.form != "":
		return PAWS
	elif drinker.brews.has(facts["brew"]) or facts["brew"] == "invisible" and drinker.has("invisible") or facts["brew"] == "haste" and Scrolls.hasted(m, drinker):
		return "Уже действует"
	elif facts["brew"] == "giant" and int(drinker.stats["abilities"]["str"]) >= 21:
		return "Сильнее уже не стать"
	else:
		match facts["brew"]:
			"invisible":
				Ailments.afflict(m, drinker, "invisible", drinker.id, 0, {"breaks": "attack", "spell": "potion"})
			"haste":
				Scrolls.quicken(m, drinker, 0)
			"heroism":
				drinker.temp_hp = maxi(drinker.temp_hp, 10)
				drinker.brews["heroism"] = true
			_:
				drinker.brews[facts["brew"]] = true
		refit(m, drinker)
	_spend(m, thing)
	Tempo.spend_bonus(m, actor)
	actor.channel_until = 0
	m.emit("drank", {"actor": actor.id, "target": drinker.id, "kind": thing["kind"], "amount": amount})
	return ""


static func flask_dc(actor: Actor) -> int:
	return 8 + Skills.PROFICIENCY + Skills.modifier(int(actor.stats["abilities"]["dex"]))


## A flask replaces a blow: the target saves by Dexterity or takes all of it.
static func _throw(m: Node, actor: Actor, thing: Dictionary, target: Actor, at_rope: bool) -> String:
	if not Tempo.main_ready(m, actor):
		return Tempo.main_refusal(m, actor)
	at_rope = at_rope and m.cargo == "intact"
	if not at_rope and (target == null or not target.is_foe() or not target.in_fight()):
		return "Наведите на врага или на верёвку"
	if not at_rope and Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if not at_rope and not Ailments.sees(actor, target):
		return m.Powers.UNSEEN
	var goal: Vector3 = C.ROPE_POINT if at_rope else target.eye()
	if actor.eye().distance_to(goal) > C.FLASK_RANGE:
		return "Слишком далеко: до 6 м"
	if not m.line_clear(actor.eye(), goal):
		return "Преграда на пути"
	var kind: String = thing["kind"]
	var facts: Dictionary = Items.ALL[kind]
	_spend(m, thing)
	Tempo.spend_main(m, actor, C.FLASK_INTERVAL)
	actor.channel_until = 0
	actor.hidden = 0
	Ailments.broke_cover(m, actor)
	var told := {"actor": actor.id, "kind": kind, "from": actor.eye(), "to": goal, "target": 0 if at_rope else target.id}
	if at_rope:
		m.emit("flask", told)
		if facts["harm"] == "fire":
			m.ignite(C.ROPE_POINT, 0.5)
		else:
			m._hit_rope(actor, "Кислота", facts["dice"][0], facts["dice"][1], 0)
		return ""
	var roll: Dictionary = m.Powers.save(m, target, "dex", flask_dc(actor))
	var faces: Array[int] = [] as Array[int] if roll["saved"] else m.dice.rolls(facts["dice"][0], facts["dice"][1])
	var amount: int = m.Powers.soak(m, target, Rules.total(faces), facts["harm"])
	told.merge({"face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": flask_dc(actor), "saved": roll["saved"], "faces": faces, "damage": amount})
	m.emit("flask", told)
	if roll["saved"]:
		return ""
	m.hurt(target, amount, false, actor)
	if facts["harm"] == "fire" and target.in_fight():
		kindle(m, target)
	return ""


static func _scatter(m: Node, actor: Actor, thing: Dictionary) -> String:
	if not Tempo.main_ready(m, actor):
		return Tempo.main_refusal(m, actor)
	var spot: Vector3 = actor.position + actor.forward() * 1.2
	spot.y = Map.height_at(spot.x, spot.z)
	if not Map.walkable(spot.x, spot.z) or not m.line_clear(actor.eye(), spot + Vector3(0, 0.3, 0)):
		return "Здесь не рассыпать"
	_spend(m, thing)
	Tempo.spend_main(m, actor, C.FLASK_INTERVAL)
	actor.channel_until = 0
	var laid := add(m, "caltrops", 0, spot)
	laid["spread"] = {actor.id: m.tick + C.ROUND} # not under one's own feet at once
	m.emit("scattered", {"actor": actor.id, "at": spot})
	return ""


## Boots of Speed: a click starts a minute, another one ends it.
static func _heels(m: Node, actor: Actor, thing: Dictionary) -> String:
	if not thing["worn"]:
		return "Сначала настройтесь: надеть"
	if not Tempo.bonus_ready(m, actor):
		return Tempo.bonus_refusal(m, actor)
	var on: bool = actor.heels_until <= m.tick
	if on and thing["left"] <= 0:
		return "Сапоги отдали силу до завтра"
	if on:
		thing["left"] -= 1
	actor.heels_until = m.tick + C.HEELS_TICKS if on else 0
	Tempo.spend_bonus(m, actor)
	m.emit("heels", {"actor": actor.id, "on": on, "left": thing["left"]})
	return ""


static func _pearl(m: Node, actor: Actor, thing: Dictionary) -> String:
	if not thing["worn"]:
		return "Сначала настройтесь: надеть"
	if thing["left"] <= 0:
		return "Жемчужина отдала силу и погасла до завтра"
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var full := Stocks.slots_of(actor.kind)
	for circle: int in [3, 2, 1]:
		if actor.slots[circle - 1] < full[circle - 1]:
			actor.slots[circle - 1] += 1
			thing["left"] -= 1
			Tempo.spend_main(m, actor, C.FLASK_INTERVAL)
			actor.channel_until = 0
			m.emit("pearl", {"actor": actor.id, "circle": circle})
			return ""
	return "Все ячейки целы"


## Magic Missile out of a wand: the same spell, paid with charges instead of a slot.
static func _wand(m: Node, actor: Actor, thing: Dictionary, target: Actor, charges: int) -> String:
	charges = mini(charges, thing["left"])
	if charges <= 0:
		return "Жезл пуст до рассвета"
	if m.Powers.raging(m, actor):
		return "В ярости не колдуют"
	actor.lent = charges
	var reason: String = m.Powers._missiles(m, actor, target, false)
	actor.lent = 0
	if reason != "":
		return reason
	thing["left"] -= charges
	if thing["left"] <= 0 and m.dice.roll(20) == 1:
		m.things.erase(thing["id"])
		m.emit("crumbled", {"actor": actor.id, "kind": thing["kind"]})
	return ""


## Healer's kit: first aid that needs no roll.
static func dress(m: Node, actor: Actor) -> bool:
	var kit := _carried(m, actor, "healer_kit")
	if kit.is_empty():
		return false
	kit["left"] -= 1
	if kit["left"] <= 0:
		m.things.erase(kit["id"])
	return true


## Ring of Evasion: a failed Dexterity save becomes a success for a reaction and a charge.
## H keeps it back, like inspiration.
static func evades(m: Node, actor: Actor) -> bool:
	if not may_evade(m, actor) or not m.Reactions.agrees(m, actor, "evade"):
		return false
	var ring := _carried(m, actor, "ring_evasion", true)
	ring["left"] -= 1
	Tempo.spend_reaction(m, actor)
	m.emit("evaded", {"actor": actor.id, "left": ring["left"]})
	return true


static func may_evade(m: Node, actor: Actor) -> bool:
	return has(actor, "ring_evasion") and actor.use_inspiration and m.Reactions.ready(m, actor) and not _carried(m, actor, "ring_evasion", true).is_empty()


# --- fire and spikes ----------------------------------------------------------

static func kindle(m: Node, actor: Actor) -> void:
	if actor.ablaze == 0:
		actor.ablaze = m.tick + C.ROUND
		m.emit("kindled", {"actor": actor.id})


## Falling down and rolling on the ground takes the action. What comes from outside does
## not: by is "wave" or the spell that put the flame out.
static func douse(m: Node, actor: Actor, by := "") -> String:
	if actor.ablaze == 0:
		return "Вы не горите"
	if by == "":
		if not Tempo.main_ready(m, actor):
			return Tempo.main_refusal(m, actor)
		Tempo.spend_main(m, actor, C.FLASK_INTERVAL)
		actor.channel_until = 0
		actor.dodge_until = 0
		actor.prone = true
		actor.stands_at = 0
	actor.ablaze = 0
	m.emit("doused", {"actor": actor.id, "by": by})
	return ""


static func step(m: Node) -> void:
	for actor: Actor in m.actors.values():
		if actor.ablaze > 0:
			_burn(m, actor)
	var ids: Array = m.things.keys()
	ids.sort()
	for id: int in ids:
		var thing: Dictionary = m.things.get(id, {})
		if thing.is_empty():
			continue
		if thing.has("spread"):
			_prick(m, thing)
		elif thing["owner"] != 0:
			var owner: Actor = m.actors.get(thing["owner"])
			if owner != null and (owner.dead or owner.captured):
				spill(m, owner)
	for actor: Actor in m.actors.values():
		if actor.is_hero() and actor.dead and actor.potions > 0:
			spill(m, actor)


## The guards drop and roll as soon as it has hurt them; the keeper of the light does
## not kneel for a flame, only his own wave puts it out.
static func _burn(m: Node, actor: Actor) -> void:
	if not actor.in_fight():
		actor.ablaze = 0
		return
	if m.tick < actor.ablaze:
		return
	actor.ablaze = m.tick + C.ROUND
	var amount: int = m.Powers.soak(m, actor, m.dice.roll(4), "fire")
	m.emit("scorched", {"actor": actor.id, "damage": amount})
	m.hurt(actor, amount, false)
	if actor.kind in ["guard", "lookout"] and actor.can_act() and actor.windup_until <= m.tick and actor.id != m.gm_body:
		Tempo.hurry_main(m, actor)
		douse(m, actor)


static func _prick(m: Node, thing: Dictionary) -> void:
	for actor: Actor in m.actors.values():
		if not actor.in_fight() or actor.captured or absf(actor.position.y - thing["at"].y) > 0.5:
			continue
		var inside := actor.flat_distance(thing["at"]) <= C.CALTROPS_RADIUS
		if not inside:
			thing.get_or_add("came", {}).erase(actor.id)
		if not inside or m.tick < int(thing["spread"].get(actor.id, 0)) or m.Zone.still_leaving(m, thing.get_or_add("came", {}), actor):
			continue
		thing["spread"][actor.id] = m.tick + C.ROUND
		var roll: Dictionary = m.Zone.caught(m, actor, "dex", C.CALTROPS_DC)
		var amount: int = 0 if roll["saved"] else m.Powers.soak(m, actor, 1, "piercing")
		m.emit("snagged", {"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "whole": roll.has("whole"), "dc": C.CALTROPS_DC, "saved": roll["saved"], "damage": amount})
		if not roll["saved"]:
			actor.pinned_until = m.tick + C.ROUND
			m.hurt(actor, amount, false)


# --- where things come from ---------------------------------------------------

const PIER_PLACE := Vector3(-13.6, 0.0, 3.1)
const YARD_PLACE := Vector3(-9.6, 0.0, 6.4)
const RACK_PLACE := Vector3(-9.6, 0, -3.0) # of the free fight: a row along the wall
const FINDS := {
	"pier": ["healer_kit", "alchemist_fire", "acid"],
	"yard": ["caltrops", "acid", "alchemist_fire", "antitoxin"],
	"arms": ["longsword_1", "greataxe_1", "mace_1", "shortsword_1", "dagger_1", "shortbow_1", "longbow_1", "war_wand", "shield_1"],
	"scrolls": ["scroll_missiles", "scroll_cure", "scroll_bless", "scroll_misty", "scroll_fireball", "scroll_haste", "scroll_revivify"],
	"worn": ["cloak_elvenkind", "boots_elvenkind", "bracers_archery", "headband_intellect", "wand_missiles", "luckstone"],
	"rare": ["cloak_protection", "ring_protection", "amulet_health", "bracers_defense", "pearl_power", "gauntlets_ogre", "ring_evasion", "periapt_closure", "boots_speed"],
	"drinks": ["potion_greater", "potion_heroism", "potion_resistance", "potion_giant", "potion_invisibility", "potion_speed"],
}


## One thing of the pool that somebody of this party has a use for.
static func _choose(m: Node, pool: String) -> String:
	var kinds: Array = m.actors.values().filter(func(actor: Actor) -> bool: return actor.is_hero()).map(func(actor: Actor) -> String: return actor.kind)
	var fit: Array = FINDS[pool].filter(func(kind: String) -> bool:
		return kinds.is_empty() or kinds.any(func(cls: String) -> bool: return Items.fits(kind, cls, Stocks.slots_of(cls) != [0, 0, 0])))
	return fit[m.dice.pick(fit.size())] if not fit.is_empty() else "potion_speed" if pool == "scrolls" else "potion_greater"


## The free fight and the practice yard: a row of things to try, no luck in it.
static func rack(m: Node) -> void:
	var row: Array = []
	for actor: Actor in m.actors.values():
		if actor.is_hero():
			for kind: String in FINDS["arms"]:
				if kind not in row and Items.fits(kind, actor.kind, Stocks.slots_of(actor.kind) != [0, 0, 0]):
					row.append(kind)
					break
	row = row.slice(0, 3) + ["ring_protection", "alchemist_fire", "acid", "caltrops", "potion_heroism"]
	for actor: Actor in m.actors.values(): # and a scroll for the first who can read one
		var scrolls: Array = FINDS["scrolls"].filter(func(kind: String) -> bool: return actor.is_hero() and actor.kind in Items.ALL[kind]["list"])
		if not scrolls.is_empty():
			row.append(scrolls[0])
			break
	for i in row.size():
		add(m, row[i], 0, RACK_PLACE + Vector3(0, 0, 0.9 * i))


## A new mission: things by the way, and what its people carry.
static func furnish(m: Node) -> void:
	add(m, _choose(m, "pier"), 0, PIER_PLACE, 1)
	add(m, _choose(m, "yard"), 0, YARD_PLACE, 1)
	add(m, _choose(m, "scrolls"), 0, YARD_PLACE + Vector3(-0.8, 0, 0.5), 1)
	add(m, "potion_healing", 0, YARD_PLACE + Vector3(0.9, 0, 0.2), 1)
	equip(m, m.GUARD_ID)
	equip(m, m.LOOKOUT_ID)


static func equip(m: Node, id: int) -> void:
	if not m.actors.has(id) or not of(m, id).is_empty():
		return
	match (m.actors[id] as Actor).kind if id != m.EXTRA_ID else "":
		"guard":
			add(m, _choose(m, "arms"), id)
		"lookout":
			add(m, _choose(m, "worn"), id)
			add(m, "arrows", id, Vector3.ZERO, 12)
		"keeper":
			add(m, _choose(m, "rare"), id)
		_:
			add(m, _choose(m, "drinks"), id)


## The master hands a thing to a hero or puts it down; a full bag leaves it at the feet.
static func grant(m: Node, kind: String, seat: int, at: Vector3) -> String:
	if m.phase != "running":
		return "Сцена не запущена"
	if not Items.ALL.has(kind):
		return "Выберите вещь"
	if m.things.size() - m.Quiver.heaps(m).size() >= LIMIT:
		return "Вещей на сцене уже слишком много"
	var hero: Actor = m.actors.get(seat)
	if seat != 0 and (hero == null or not hero.is_hero() or hero.dead):
		return "Выберите живого героя"
	if hero == null:
		if not at.is_finite() or not Map.walkable(at.x, at.z):
			return "Туда вещь не положить"
		at.y = Map.height_at(at.x, at.z)
	var thing := add(m, kind, 0, hero.position if hero != null else at, 10 if kind == "arrows" else 1)
	if hero != null and hero.form == "":
		stow(m, hero, thing, thing["n"])
	m.emit("granted", {"actor": seat, "kind": kind})
	return ""


# --- views -------------------------------------------------------------------

## All but the heaps of arrows of the new way: those are many and go apart, see Quiver.packed.
static func ground(m: Node) -> Array:
	return of(m, 0).filter(func(thing: Dictionary) -> bool: return not m.Quiver.heap(m, thing)).map(func(thing: Dictionary) -> Dictionary:
		return {"id": thing["id"], "kind": thing["kind"], "n": thing["n"], "at": thing["at"], "spread": thing.has("spread")})


static func bag(m: Node, owner: int) -> Array:
	return of(m, owner).map(func(thing: Dictionary) -> Dictionary:
		return {"id": thing["id"], "kind": thing["kind"], "n": thing["n"], "left": thing["left"], "worn": thing["worn"]})
