extends RefCounted
## The rules behind core/grimoire.gd. Whatever lasts is a charm in the match's own list:
## {"n", "id", "by", "circle", "until", "keep", "targets", "at", "dir", "radius", "pick",
## "felt", "next", "left"}. A charm that needs concentration ends together with it. Every
## function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const G := preload("res://core/grimoire.gd")
const Rules := preload("res://core/rules.gd")
const Map := preload("res://core/map.gd")
const Cover := preload("res://core/cover.gd")
const Path := preload("res://core/flight.gd")
const Reach := preload("res://core/reach.gd")
const Skills := preload("res://core/skills.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Shots := preload("res://sim/shots.gd")
const Flight := preload("res://sim/flight.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")
const Bard := preload("res://sim/bard.gd")
const Druid := preload("res://sim/druid.gd")
const Warlock := preload("res://sim/warlock.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Wonders := preload("res://sim/wonders.gd")
const Kindred := preload("res://sim/kindred.gd")
const Way := preload("res://sim/way.gd")

const ACTION := {"wizard": C.FIREBOLT_INTERVAL, "warlock": C.FIREBOLT_INTERVAL}
const HUSHED := "Здесь тихо: слова заклинания не звучат"
## Whose body is bare of armour, so Mage Armor has something to do.
const BARE := ["wizard", "sorcerer", "monk", "barbarian"]
const JUMP := 9.0
const BOND_REACH := 18.0


# --- what is known about the charms -------------------------------------------------

## The charm of this spell that works on somebody, or an empty dictionary.
static func on(m: Node, who: int, id: String) -> Dictionary:
	for charm: Dictionary in m.charms:
		if charm["id"] == id and who in charm["targets"]:
			return charm
	return {}


static func mine(m: Node, by: int, id: String) -> Dictionary:
	for charm: Dictionary in m.charms:
		if charm["id"] == id and charm["by"] == by:
			return charm
	return {}


## Whether a point lies in the place a charm takes up.
static func covers(charm: Dictionary, point: Vector3, width := 0.0) -> bool:
	var spell: Dictionary = G.ALL[charm["id"]]
	var at: Vector3 = charm["at"]
	if not at.is_finite():
		return false
	var dir: Vector3 = charm["dir"]
	var to := point - at
	if spell.has("square"):
		return absf(to.y) < 2.0 and absf(to.dot(dir)) <= float(spell["square"]) / 2 + width and absf(to.dot(Vector3(dir.z, 0, -dir.x))) <= float(spell["square"]) / 2 + width
	if spell.has("wall"):
		return absf(to.y) < 3.0 and absf(to.dot(dir)) <= float(spell["wall"]) / 2 and absf(to.dot(Vector3(dir.z, 0, -dir.x))) <= 0.4 + width
	if spell.has("length"):
		return absf(to.y) < 2.5 and to.dot(dir) > 0.0 and to.dot(dir) <= float(spell["length"]) and absf(to.dot(Vector3(dir.z, 0, -dir.x))) <= float(spell["width"]) / 2 + width
	return Vector2(to.x, to.z).length() <= float(charm["radius"]) + width and absf(to.y) < maxf(3.0, float(charm["radius"]) * 0.6)


## Whether a place puts out an open flame at this point. The hint asks the same.
static func quenches(charm: Dictionary, point: Vector3) -> bool:
	return G.ALL[charm["id"]].get("quench", false) and covers(charm, point)


static func hushed(m: Node, actor: Actor) -> bool:
	return m.charms.any(func(charm: Dictionary) -> bool: return charm["id"] == "silence" and covers(charm, actor.position))


## A shot does not get through a wall of wind.
static func windswept(m: Node, from: Vector3, to: Vector3) -> bool:
	return Path.gust(winds(m), from, to).is_finite()


static func winds(m: Node) -> Array:
	return m.charms.filter(func(charm: Dictionary) -> bool: return charm["id"] == "wind_wall")


## The places just past the ends of these walls, on this floor: from there an arrow goes round.
static func wind_ends(m: Node, height: float) -> Array:
	var out: Array = []
	for wind: Dictionary in winds(m):
		for side: float in [-1.0, 1.0]:
			var spot: Vector3 = wind["at"] + wind["dir"] * side * (float(G.ALL["wind_wall"]["wall"]) / 2 + 1.0)
			spot.y = Map.height_at(spot.x, spot.z)
			if Map.walkable(spot.x, spot.z) and absf(spot.y - height) < 1.5:
				out.append(spot)
	return out


## An arrow has met the wind. target: whom it was for, 0 and "at" when only the place is known.
static func swept(m: Node, source: Actor, target: int, at := Vector3.INF) -> void:
	m.emit("grim_guard", {"spell": "wind_wall", "actor": target, "source": source.id}.merged({"at": at} if at.is_finite() else {}))


## Whether a monster should rather not stand here. Only what hurts or holds foes counts.
static func harmful(m: Node, point: Vector3) -> bool:
	return m.charms.any(func(charm: Dictionary) -> bool:
		return G.ALL[charm["id"]].get("each", false) and covers(charm, point, 0.5))


## The nearest place outside, or INF when there is nothing to leave.
static func way_out(m: Node, from: Vector3) -> Vector3:
	if m.charms.is_empty() or not harmful(m, from):
		return Vector3.INF
	for far: float in [1.5, 3.0, 4.5, 6.0, 7.5]:
		for i in 8:
			var spot := from + Vector3.FORWARD.rotated(Vector3.UP, i * PI / 4) * far
			spot.y = Map.height_at(spot.x, spot.z)
			if absf(spot.y - from.y) < 1.5 and Map.walkable(spot.x, spot.z) and not harmful(m, spot) and m.line_clear(from + Vector3(0, 0.6, 0), spot + Vector3(0, 0.6, 0)):
				return spot
	return Vector3.INF


# --- the book itself -----------------------------------------------------------------

## The player's choice, made before the first spell of the book is cast.
static func study(actor: Actor, list: Array, room: Array = []) -> String:
	if not G.ROOM.has(actor.kind):
		return "Этот герой не колдует"
	if actor.sealed:
		return "Заклинания уже выбраны: сменить их можно после долгого отдыха"
	var chosen: Array[String] = []
	for entry: Variant in list:
		var id := str(entry)
		var reason: String = "Такого заклинания нет" if not G.ALL.has(id) or id in chosen else G.refusal(actor.kind, chosen, id, room)
		if reason != "":
			return reason
		chosen.append(id)
	actor.studied = chosen
	return ""


## data: "alt" the highest slot, "target", "aim", "pick", "rope", "brace".
static func cast(m: Node, actor: Actor, id: String, data: Dictionary) -> String:
	if not G.ALL.has(id):
		return "Такого заклинания нет"
	if not actor.is_hero() or not G.ROOM.has(actor.kind):
		return "Этот герой не колдует"
	if id not in G.ready(actor.kind, actor.studied) and not (m.Book.reads(m, actor) and G.ritual(actor.kind, id) and calm(m)):
		return "Это заклинание не подготовлено"
	var spell: Dictionary = G.ALL[id]
	if spell["shape"] == "auto":
		return "«%s» срабатывает само, реакцией" % spell["name"]
	if actor.form != "":
		return Druid.PAWS
	var given: Variant = data.get("aim", Vector3.ZERO)
	var aim: Vector3 = given if given is Vector3 and (given as Vector3).is_finite() else actor.position
	var target: Actor = m.actors.get(int(data.get("target", 0)))
	if spell["shape"] == "call":
		return m.Pets.cast(m, actor, id, data, target, aim)
	var held := mine(m, actor.id, id)
	if not held.is_empty() and spell.has("again"):
		return _again(m, actor, held, target, aim, data)
	if not spell.get("mute", false) and hushed(m, actor):
		return HUSHED
	var reason: String = Tempo.bonus_refusal(m, actor) if spell.get("time", "main") == "bonus" else Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var circle := 0
	if int(spell["circle"]) > 0:
		var slot: Dictionary = m.Powers._slot(m, actor, spell["circle"], bool(data.get("alt", false)))
		if slot["reason"] != "":
			return slot["reason"]
		circle = slot["circle"]
	var plan := _plan(m, actor, id, circle, target, aim)
	if plan["reason"] != "":
		return plan["reason"]
	actor.sealed = true
	if circle > 0:
		m.Powers._spend(m, actor, circle)
	actor.hidden = 0
	actor.channel_until = 0
	_took(m, actor, spell.get("time", "main"))
	unwarded(m, actor)
	_lend_hand(m, actor, spell, plan)
	_conduct(m, actor, id, circle, plan, G.pick_or_first(id, str(data.get("pick", ""))))
	return ""


## Who is out of the caster's reach is touched by the familiar, and that is its reaction.
static func _lend_hand(m: Node, actor: Actor, spell: Dictionary, plan: Dictionary) -> void:
	for other: Actor in plan["targets"]:
		if spell.get("touch", false) and other != actor and not _by_hand(m, actor, other, Reach.SPARE):
			var pet: Actor = m.Pets.hand(m, actor, other, spell)
			if pet != null:
				Tempo.spend_reaction(m, pet)
				plan["via"] = pet


static func _took(m: Node, actor: Actor, time: String) -> void:
	if time == "bonus":
		Tempo.spend_bonus(m, actor)
	elif time == "main":
		Tempo.spend_main(m, actor, int(ACTION.get(actor.kind, C.PRIEST_INTERVAL)))


static func _skill(actor: Actor) -> int:
	return Scrolls.skill_of(actor)


## Options of an attack roll made with magic.
static func _aimed(m: Node, actor: Actor, type: String, more: Dictionary = {}) -> Dictionary:
	var out := {"type": type, "to_hit": _skill(actor) + Skills.PROFICIENCY, "adv": actor.innate_until > m.tick, "magic": true}
	out.merge(more, true)
	return out


# --- whom and where ------------------------------------------------------------------

static func _plan(m: Node, actor: Actor, id: String, circle: int, target: Actor, aim: Vector3) -> Dictionary:
	var spell: Dictionary = G.ALL[id]
	var plan := {"reason": "", "targets": [], "at": Vector3.INF, "dir": actor.forward(), "rope": false, "braces": []}
	match str(spell["shape"]):
		"bolt":
			if Way.by_hand(m, actor) and not spell.get("touch", false):
				var shot := _missile(m, actor, id, circle)
				var mark := Flight.aimed(m, actor, shot, aim)
				plan["reason"] = Flight.refuses(actor, mark, shot)
				plan["targets"] = [mark["passes"]]
				plan["flight"] = [mark, shot]
				return plan
			plan["reason"] = _foe(m, actor, target, spell)
			plan["targets"] = [target]
		"metal":
			plan["reason"] = _foe(m, actor, target, spell)
			if plan["reason"] == "" and target.kind not in G.METAL:
				plan["reason"] = "На нём нет железа"
			plan["targets"] = [target]
		"mind":
			plan["reason"] = _foe(m, actor, target, spell)
			if plan["reason"] == "":
				plan["targets"] = _crowd(m, actor, spell, target, G.aims(id, circle))
		"ally":
			var friend := target if target != null and not target.is_foe() else actor
			plan["reason"] = _friend(m, actor, friend, spell, id)
			plan["targets"] = [friend]
		"allies":
			plan["targets"] = _company(m, actor, id, circle, target)
			if plan["targets"].is_empty():
				plan["reason"] = "Лечить некого: рядом все целы" if spell.has("heal") else "Рядом нет никого, кому это нужно"
			elif spell.get("calm", false) and not calm(m):
				plan["reason"] = "Нужен покой: враги ещё ищут вас"
		"any":
			if target != null and target.is_foe():
				plan["reason"] = _foe(m, actor, target, spell)
			else:
				target = actor if target == null else target
				plan["reason"] = _friend(m, actor, target, spell, id)
			plan["targets"] = [target]
		"burst", "zone", "servant":
			var place: Variant = _place(m, actor, id, aim if target == null or spell["shape"] != "servant" else target.position)
			if place is String:
				plan["reason"] = place
			else:
				plan["at"] = place
				plan["dir"] = _across(actor) if spell.has("wall") else actor.forward()
		"cone", "line":
			plan["at"] = actor.eye()
			plan["dir"] = (aim - actor.eye()).normalized() if aim.distance_to(actor.eye()) > 0.5 else actor.forward()
		"cube":
			plan["at"] = actor.position
		"self":
			if id == "expeditious_retreat": # the dash comes with it
				plan["reason"] = m.Roll.hinders_hurry(m, actor)
		"aura":
			plan["at"] = actor.position
	if plan["reason"] != "" or spell["shape"] not in ["burst", "cone", "line", "cube"]:
		return plan
	plan["targets"] = _caught(m, actor, id, plan["at"], plan["dir"])
	if spell.get("harm", "") == "fire" and spell["shape"] == "cone":
		plan["rope"] = m.cargo == "intact" and Sorcery.in_cone(plan["at"], plan["dir"], spell["length"], C.ROPE_POINT, 0.2) and m.line_clear(plan["at"], C.ROPE_POINT)
	if id == "shatter":
		plan["rope"] = m.cargo == "intact" and (plan["at"] as Vector3).distance_to(C.ROPE_POINT) <= float(spell["radius"]) and m.line_clear(plan["at"], C.ROPE_POINT)
		for brace: String in Map.BRACES:
			if m.mission.braces.get(brace, 0) > 0 and (plan["at"] as Vector3).distance_to(Map.BRACES[brace]["point"]) <= float(spell["radius"]):
				plan["braces"].append(brace)
	if plan["targets"].is_empty() and not plan["rope"] and plan["braces"].is_empty():
		plan["reason"] = "Там никого нет"
	return plan


static func _across(actor: Actor) -> Vector3:
	var ahead := actor.forward()
	return Vector3(ahead.z, 0, -ahead.x)


static func _foe(m: Node, actor: Actor, target: Actor, spell: Dictionary) -> String:
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if not spell.get("touch", false):
		return Warlock._foe(m, actor, target, float(spell.get("range", 18.0)))
	if Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if not _by_hand(m, actor, target, 0.0) and m.Pets.hand(m, actor, target, spell) == null:
		return "Нужно коснуться: подойдите вплотную"
	return ""


static func _by_hand(m: Node, actor: Actor, other: Actor, spare: float) -> bool:
	return Reach.near(actor.position, other.position, other.radius + spare) and m.line_clear(actor.eye(), other.eye() if spare == 0.0 else other.at_height(0.5))


## The one that was pointed at, then the nearest to it.
static func _crowd(m: Node, actor: Actor, spell: Dictionary, first: Actor, limit: int) -> Array:
	var others: Array = m.Powers._all(m).filter(func(other: Actor) -> bool:
		return other != first and other.is_foe() and _foe(m, actor, other, spell) == "" and other.position.distance_to(first.position) <= float(spell.get("near", 99.0)))
	others.sort_custom(func(a: Actor, b: Actor) -> bool: return a.position.distance_to(first.position) < b.position.distance_to(first.position))
	return ([first] + others).slice(0, limit)


static func _reachable(m: Node, actor: Actor, friend: Actor, spell: Dictionary) -> bool:
	if friend == actor:
		return true
	if friend.dead or friend.captured or friend.gone():
		return false
	if spell.get("touch", false):
		return _by_hand(m, actor, friend, Reach.SPARE) or m.Pets.hand(m, actor, friend, spell) != null
	return actor.eye().distance_to(friend.eye()) <= float(spell.get("range", 9.0)) and Ailments.sees(actor, friend) and (m.line_clear(actor.eye(), friend.eye()) or m.line_clear(actor.eye(), friend.at_height(0.3)))


static func _friend(m: Node, actor: Actor, friend: Actor, spell: Dictionary, id: String) -> String:
	if friend == actor and (spell.get("other", false) or spell.get("dying", false)):
		return "Наведите на товарища"
	if friend.dead:
		return "Ему это уже не поможет"
	if not _reachable(m, actor, friend, spell):
		return "Нужно коснуться: подойдите вплотную" if spell.get("touch", false) else "Союзника не видно или он дальше %s" % G.metres(spell["range"])
	match id:
		"spare_the_dying":
			return "" if friend.dying else "Он не при смерти"
		"lesser_restoration":
			return "" if MENDS.any(func(kind: String) -> bool: return friend.has(kind)) else "Лечить нечего: нет ни слепоты, ни глухоты, ни паралича, ни яда"
		"mage_armor":
			if friend.kind not in BARE:
				return "На нём доспех: это для тех, кто без брони"
			if _bare_armor(friend) <= int(friend.stats["ac"]):
				return "Свой КД не хуже: пользы не будет"
		"barkskin":
			if m.Powers.armor(m, friend) >= 17:
				return "КД и так не ниже 17"
		"enlarge":
			if friend.form != "" or friend.large_until > m.tick or not friend.is_hero():
				return "Сейчас ему не вырасти"
			if friend.mount != 0:
				return m.Pets.Table.reins(friend.mount, "large")
			if not _tall_enough(m, friend):
				return "Здесь не вырасти: мало места"
	if not friend.in_fight():
		return "Он лежит без сознания"
	return ""


const MENDS := ["paralyzed", "blinded", "poisoned", "deafened"]


static func _bare_armor(friend: Actor) -> int:
	return 13 + Skills.modifier(int(friend.stats["abilities"]["dex"])) + int(friend.stats.get("gear", {}).get("ac", 0))


static func _tall_enough(m: Node, friend: Actor) -> bool:
	return Kindred.room_to_grow(m, friend)


## Whom a spell for several friends reaches: the one pointed at first, then by need.
static func _company(m: Node, actor: Actor, id: String, circle: int, target: Actor) -> Array:
	var spell: Dictionary = G.ALL[id]
	var fits: Array = m.Powers._all(m).filter(func(other: Actor) -> bool:
		if other.is_foe() or other.dead or other.captured or other.gone() or not _reachable(m, actor, other, spell):
			return false
		if spell.has("heal"):
			return other.hp < other.max_hp and not (id == "prayer_of_healing" and other.prayed)
		if id == "aid":
			return on(m, other.id, "aid").is_empty()
		return other.in_fight() and on(m, other.id, id).is_empty())
	var worth := func(other: Actor) -> float:
		if other == target:
			return -100.0 if not spell.has("heal") or other.hp <= 0 else -2.0
		if spell.has("heal") or id == "aid":
			return -10.0 if other.hp <= 0 else float(other.hp) / other.max_hp
		return -1.0 if other == actor else actor.position.distance_to(other.position)
	fits.sort_custom(func(a: Actor, b: Actor) -> bool: return worth.call(a) < worth.call(b))
	return fits.slice(0, G.aims(id, circle))


## Nobody is looking for the party.
static func calm(m: Node) -> bool:
	if m.mission.stage == "finale":
		return false
	for id: int in m.brains:
		var foe: Actor = m.actors[id]
		if foe.in_fight() and (m.brains[id].target_id != 0 or m.brains[id].search_until > m.tick):
			return false
	return true


## The ground or the air a spell is put at: a point, or why not.
static func _place(m: Node, actor: Actor, id: String, aim: Vector3) -> Variant:
	var spell: Dictionary = G.ALL[id]
	if actor.has("blinded") and spell["shape"] != "burst":
		return "Нужно видеть, куда"
	var center := aim
	var wall: Dictionary = m.ray(actor.eye(), aim)
	if not wall.is_empty():
		center = wall["position"]
	center -= (center - actor.eye()).normalized() * 0.15
	if actor.eye().distance_to(center) > float(spell["range"]):
		return "Слишком далеко: до " + G.metres(spell["range"])
	if spell["shape"] == "burst":
		return center
	var floor_at := Druid.ground(center)
	if floor_at != Vector3.INF:
		return floor_at
	return "Наведите на пол или землю" if spell.get("flat", false) or spell["shape"] == "servant" else center


## Everybody a sudden burst of magic reaches.
static func _caught(m: Node, actor: Actor, id: String, at: Vector3, dir: Vector3) -> Array:
	var spell: Dictionary = G.ALL[id]
	var limit := INF
	if spell["shape"] == "line":
		var wall: Dictionary = m.ray(at, at + dir * float(spell["length"]))
		limit = INF if wall.is_empty() else at.distance_to(wall["position"])
	return m.Powers._all(m).filter(func(other: Actor) -> bool:
		if other.dead or other.captured or other.gone() or not other.is_foe() and (spell.get("chosen", false) or not m.friendly_fire and other != actor):
			return false
		var middle: Vector3 = other.at_height(0.9)
		match str(spell["shape"]):
			"burst":
				return at.distance_to(middle) <= float(spell["radius"]) + other.radius and (m.line_clear(at, other.eye()) or m.line_clear(at, other.at_height(0.4)))
			"cone":
				return other != actor and Sorcery.in_cone(at, dir, spell["length"], middle, other.radius) and m.line_clear(at, middle)
			"line":
				var far := (middle - at).dot(dir)
				return other != actor and far > 0.0 and far <= minf(limit, spell["length"]) + other.radius and (middle - at - dir * far).length() <= float(spell["width"]) / 2 + other.radius + 0.3
			"cube":
				var to: Vector3 = other.position - at
				return other != actor and absf(to.y) < 2.5 and to.dot(dir) > -0.2 and to.dot(dir) <= float(spell["length"]) + other.radius \
					and absf(to.dot(Vector3(dir.z, 0, -dir.x))) <= float(spell["width"]) / 2 + other.radius and m.line_clear(actor.eye(), middle)
		return false)


# --- casting --------------------------------------------------------------------------

static func _hold(m: Node, actor: Actor, id: String, circle: int, targets: Array, more: Dictionary = {}) -> Dictionary:
	var spell: Dictionary = G.ALL[id]
	for old: Dictionary in m.charms.duplicate(): # the same magic never doubles on one body; the newest stays
		if old["id"] != id or not targets.any(func(who: int) -> bool: return who in old["targets"]):
			continue
		if old["targets"].all(func(who: int) -> bool: return who in targets):
			_end(m, old, "new")
		else:
			for who: int in targets:
				old["targets"].erase(who)
	var until: int = m.tick + int(spell.get("lasts", 0))
	if spell.get("keep", false):
		m.Powers._concentrate(m, actor, {"kind": G.MARK + id, "until": until, "targets": targets.duplicate()})
	var charm := {"n": m.next_charm, "id": id, "by": actor.id, "circle": circle, "until": until, "keep": spell.get("keep", false), "targets": targets, "at": Vector3.INF,
		"dir": Vector3.FORWARD, "radius": G.radius(id, circle), "pick": "", "felt": {}, "next": m.tick + C.ROUND, "left": 0}
	if not m.craft.is_empty(): # what it does later is as good as it was cast
		charm["craft"] = m.craft.duplicate()
	charm.merge(more, true)
	m.next_charm += 1
	m.charms.append(charm)
	return charm


## Everything a charm has changed goes back.
static func _end(m: Node, charm: Dictionary, reason: String) -> void:
	var place := -1
	for i in m.charms.size():
		if m.charms[i]["n"] == charm["n"]:
			place = i
	if place == -1:
		return
	m.charms.remove_at(place)
	var id: String = charm["id"]
	for other: Actor in m.Powers._all(m):
		Ailments.lift(m, other, id, charm["by"])
		if other.id not in charm["targets"]:
			continue
		if id == "enlarge" and other.large_until > 0:
			Kindred.shrink(m, other)
		elif id == "aid":
			other.max_hp -= int(charm["left"])
			other.hp = mini(other.hp, other.max_hp)
		elif id == "blink":
			other.away_until = 0
	m.emit("grim_end", {"spell": id, "actor": charm["by"], "targets": charm["targets"].duplicate(), "reason": reason, "kept": charm["keep"]})
	var caster: Actor = m.actors.get(charm["by"])
	if charm["keep"] and caster != null and caster.conc.get("kind", "") == G.MARK + id:
		m.Powers.end_concentration(m, caster, reason)


## Concentration has ended, whatever the reason.
static func dropped(m: Node, by: int, kind: String) -> void:
	for charm: Dictionary in m.charms.duplicate():
		if charm["by"] == by and charm["keep"] and G.MARK + str(charm["id"]) == kind:
			_end(m, charm, "conc")


static func _shown(m: Node, actor: Actor, id: String, circle: int, plan: Dictionary, more: Dictionary = {}) -> void:
	var data := {"actor": actor.id, "spell": id, "circle": circle, "from": actor.eye(), "at": plan["at"], "dir": plan["dir"], "dc": Wonders.dc(m, actor),
		"targets": plan["targets"].map(func(other: Actor) -> int: return other.id), "rows": []}
	if plan.has("via"):
		data["via"] = plan["via"].id
		data["from"] = plan["via"].eye()
	data.merge(more, true)
	m.emit("grimoire", data)


static func _conduct(m: Node, actor: Actor, id: String, circle: int, plan: Dictionary, pick: String) -> void:
	var spell: Dictionary = G.ALL[id]
	match str(spell["shape"]):
		"bolt":
			_bolt(m, actor, id, circle, plan["targets"][0], plan)
		"burst", "cone", "line", "cube":
			_blast(m, actor, id, circle, plan)
		"mind", "metal":
			_mind(m, actor, id, circle, plan, pick)
		"any":
			_resize(m, actor, id, circle, plan)
		"ally", "allies":
			_gift(m, actor, id, circle, plan, pick)
		"self":
			plan["targets"] = [actor]
			_gift(m, actor, id, circle, plan, pick)
		"zone", "aura", "servant":
			_shown(m, actor, id, circle, plan)
			var charm := _hold(m, actor, id, circle, [], {"at": plan["at"], "dir": plan["dir"]})
			if id == "spiritual_weapon":
				_hammer(m, actor, charm, _beside(m, actor, plan["at"]))
			elif id == "wind_wall":
				for other: Actor in m.Powers._all(m):
					if _bears(m, charm, other) and covers(charm, other.position, other.radius):
						_touch(m, charm, other)


static func _beside(m: Node, actor: Actor, at: Vector3) -> Actor:
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if other.is_foe() and other.in_fight() and not Ailments.charmed_by(actor, other) and other.flat_distance(at) <= 1.6 + other.radius and absf(other.position.y - at.y) < 1.5 \
				and (best == null or other.flat_distance(at) < best.flat_distance(at)):
			best = other
	return best


static func _bolt(m: Node, actor: Actor, id: String, circle: int, target: Actor, plan: Dictionary) -> void:
	var spell: Dictionary = G.ALL[id]
	var pool := G.pool(id, circle)
	plan["at"] = target.at_height(1.2) if not plan.has("flight") else plan["flight"][0]["course"]["to"]
	_shown(m, actor, id, circle, plan, {} if not plan.has("flight") else {"met": plan["flight"][0]["course"]["clean"] != ""})
	var options := _aimed(m, actor, spell["harm"])
	if plan.has("via"):
		options.merge({"near": true, "from": plan["via"].eye()})
	var ranged: bool = not spell.get("touch", false)
	var hit := false
	if id == "true_strike":
		var pact := actor.kind == "warlock" and actor.weapon == "blade"
		var key: String = "pact" if pact else Arms.SIDEARM[actor.kind]
		var arm: Dictionary = Arms.ALL[key]
		options.erase("magic") # a blow of a real weapon, only guided by magic
		options["plus"] = [["Меткий удар", 1, 6, "radiant"]]
		options["type"] = actor.wound if pact else arm["harm"]
		options["arm"] = key
		options["blade"] = pact
		m.Blows.strike(m, actor, target, arm["name"], arm["dice"][0], arm["dice"][1], _skill(actor), false, options)
		return
	hit = m.Blows.strike(m, actor, target, spell["name"], pool[0], pool[1], 0, ranged, options) if not plan.has("flight") else Shots.loose(m, actor, plan["flight"][0], plan["flight"][1])
	match id:
		"ray_of_frost":
			if hit and target.in_fight():
				target.lamed_until = maxi(target.lamed_until, m.tick + C.ROUND)
		"shocking_grasp":
			if hit and target.in_fight():
				Tempo.delay_reaction(m, target, C.ROUND)
		"guiding_bolt":
			if hit and target.in_fight():
				target.shaken_until = m.tick + C.ROUND
		"ice_knife":
			_shards(m, actor, id, circle, target)
		"acid_arrow":
			if hit and target.in_fight():
				_hold(m, actor, id, circle, [target.id], {"until": m.tick + C.ROUND + 2})
			elif not hit and target.in_fight():
				_wound(m, actor, target, Rules.half(Rules.total(m.dice.rolls(pool[0], pool[1]))), "acid", id, {"missed": true})
		"vampiric_touch":
			_hold(m, actor, id, circle, [actor.id])
			_drain(m, actor, hit, options)


## A bolt of the book as it would leave now: it is meant for the living.
static func _missile(m: Node, actor: Actor, id: String, circle: int) -> Shots.Shot:
	var spell: Dictionary = G.ALL[id]
	var pool := G.pool(id, circle)
	var shot := Shots.Shot.new("", spell["name"], [pool[0], pool[1], 0], _aimed(m, actor, spell["harm"])) # "grimoire" tells of it
	shot.far = spell["range"]
	shot.things = false
	shot.keeps = true
	return shot


## The flame in the hand: it may be thrown at a thing as well.
static func _flame(m: Node, actor: Actor) -> Shots.Shot:
	var shot := _missile(m, actor, "produce_flame", 0)
	shot.things = true
	return shot


## What the book of this hero would send flying: the spell -> the shot.
static func bolts(m: Node, actor: Actor) -> Dictionary:
	var out := {}
	if not G.ROOM.has(actor.kind):
		return out
	for id: String in G.ready(actor.kind, actor.studied):
		if G.ALL[id]["shape"] == "bolt" and not G.ALL[id].get("touch", false):
			out[id] = _missile(m, actor, id, G.ALL[id]["circle"])
	if not mine(m, actor.id, "produce_flame").is_empty():
		out["produce_flame"] = _flame(m, actor)
	return out


static func _drain(m: Node, actor: Actor, hit: bool, options: Dictionary) -> void:
	if hit and int(options.get("dealt", 0)) > 1:
		var healed: int = m.Powers.heal(m, actor, Rules.half(options["dealt"]))
		if healed > 0:
			m.emit("grim_heal", {"actor": actor.id, "spell": "vampiric_touch", "rows": [[actor.id, healed]]})
			m.Pets.bond(m, actor, healed)


## The knife bursts whether it has hit or not.
static func _shards(m: Node, actor: Actor, id: String, circle: int, target: Actor) -> void:
	var spell: Dictionary = G.ALL[id]
	var pool := G.pool(id, circle, "burst")
	var total: int = m.Book.weighed(m, Rules.total(m.dice.rolls(pool[0], pool[1])))
	var at := target.at_height(0.9)
	for other: Actor in m.Powers._all(m):
		if other.dead or other.captured or other.gone() or m.Zone.missed(m, other, actor) \
				or at.distance_to(other.at_height(0.9)) > float(spell["radius"]) + other.radius or not m.line_clear(at, other.at_height(0.9)):
			continue
		var roll := _save(m, actor, other, "dex", at)
		if not roll["saved"]:
			_wound(m, actor, other, total, "cold", id, roll)
		else:
			m.emit("grim_touch", _row(m, actor, other, id, roll, 0))


static func _save(m: Node, actor: Actor, other: Actor, ability: String, from: Vector3, hindered := false, against := "") -> Dictionary:
	var cover := 0
	if ability == "dex" and from.is_finite():
		cover = Cover.behind(m.get_world_3d().direct_space_state, from, other.position, other.tall / 1.8)
	return m.Zone.caught(m, other, ability, Wonders.dc(m, actor), cover, false, hindered, against)


static func _row(m: Node, actor: Actor, other: Actor, id: String, roll: Dictionary, damage: int) -> Dictionary:
	return {"actor": actor.id, "target": other.id, "spell": id, "face": roll.get("face", 0), "bonus": int(roll.get("bonus", 0)) + int(roll.get("bless", 0)), "dc": Wonders.dc(m, actor),
		"saved": roll.get("saved", false), "rolled": roll.has("face"), "whole": roll.has("whole"), "missed": roll.get("missed", false), "damage": damage}


## Damage of a spell to one body, with what its caster's curse adds, told and dealt.
static func _wound(m: Node, actor: Actor, other: Actor, amount: int, type: String, id: String, roll: Dictionary = {}) -> int:
	var total: int = m.Powers.soak(m, other, amount, type)
	if total > 0 and _cursed(m, actor, other, "harm"):
		total += m.Powers.soak(m, other, m.dice.roll(8), "necrotic")
	m.emit("grim_touch", _row(m, actor, other, id, roll, total))
	m.hurt(other, total, false, actor)
	return total


static func _blast(m: Node, actor: Actor, id: String, circle: int, plan: Dictionary) -> void:
	var spell: Dictionary = G.ALL[id]
	var total := 0
	if spell.has("dice"):
		var pool := G.pool(id, circle)
		total = m.Book.weighed(m, Rules.total(m.dice.rolls(pool[0], pool[1])))
	var rows: Array = []
	var after: Array = [] # [body, damage, saved]
	for other: Actor in plan["targets"]:
		if m.Roll.slips(m, other):
			continue
		var roll: Dictionary
		if id == "sleep" and other.stats.get("type", "humanoid") in G.SLEEPLESS:
			roll = {"face": 0, "bonus": 0, "bless": 0, "saved": true}
		else:
			roll = _save(m, actor, other, spell["save"], plan["at"], id == "shatter" and other.stats.get("type", "") == "construct", spell.get("ail", ""))
			if id == "sleep":
				Will.turn(m, other, roll, Will.ACT)
		var amount := 0
		if total > 0 and (not roll["saved"] or spell.get("half", false)):
			amount = m.Powers.soak(m, other, Rules.half(total) if roll["saved"] else total, spell["harm"])
			if amount > 0 and _cursed(m, actor, other, "harm"):
				amount += m.Powers.soak(m, other, m.dice.roll(8), "necrotic")
		rows.append({"actor": other.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "saved": roll["saved"], "damage": amount, "whole": roll.has("whole")})
		after.append([other, amount, roll["saved"]])
	_shown(m, actor, id, circle, plan, {"rows": rows, "total": total})
	var asleep: Array = []
	for entry: Array in after:
		var other: Actor = entry[0]
		m.hurt(other, entry[1], false, actor)
		if entry[2] or not other.in_fight():
			continue
		match id:
			"thunderwave":
				var away := Vector3(other.position.x - actor.position.x, 0, other.position.z - actor.position.z)
				m._push(other, (away.normalized() if away.length() > 0.05 else plan["dir"]) * 3.0)
			"color_spray":
				Ailments.afflict(m, other, "blinded", actor.id, spell["for"], {"spell": id})
			"sleep":
				if Ailments.afflict(m, other, "incapacitated", actor.id, spell["lasts"], {"spell": id}) == "":
					asleep.append(other.id)
	if id == "sleep" and not asleep.is_empty():
		_hold(m, actor, id, circle, asleep)
	if plan["rope"]:
		if id == "shatter":
			m._hit_rope(actor, spell["name"], 3, 8, 0)
		else:
			m.ignite(C.ROPE_POINT, 0.5)
	for brace: String in plan["braces"]:
		m._hit_brace(actor, brace, spell["name"], 3, 8, 0)
	if spell.get("harm", "") == "fire":
		burn(m, plan["at"] + plan["dir"] * float(spell.get("length", 0.0)) / 2, maxf(float(spell.get("radius", 0.0)), float(spell.get("length", 0.0)) / 2))
	if spell.get("harm", "") == "thunder":
		m.alert(actor.position if spell["shape"] == "cube" else plan["at"])


static func _mind(m: Node, actor: Actor, id: String, circle: int, plan: Dictionary, pick: String) -> void:
	var spell: Dictionary = G.ALL[id]
	var total := 0
	if spell.has("dice") and id != "phantasmal_force":
		var pool := G.pool(id, circle)
		total = m.Book.weighed(m, Rules.total(m.dice.rolls(pool[0], pool[1])))
	var rows: Array = []
	var after: Array = []
	for other: Actor in plan["targets"]:
		var ail: String = pick if id == "blindness" else str(spell.get("ail", ""))
		var roll := _save(m, actor, other, spell["save"], Vector3.INF, false, ail)
		if id in ["hideous_laughter", "phantasmal_force"]: # the one is out at once, the other loses an action every round
			Will.turn(m, other, roll, Will.ACT)
		var amount := 0
		if total > 0 and (id == "heat_metal" or not roll["saved"] or spell.get("half", false)):
			amount = m.Powers.soak(m, other, Rules.half(total) if roll["saved"] and spell.get("half", false) else total, spell["harm"])
			if amount > 0 and _cursed(m, actor, other, "harm"):
				amount += m.Powers.soak(m, other, m.dice.roll(8), "necrotic")
		rows.append({"actor": other.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "saved": roll["saved"], "damage": amount, "whole": roll.has("whole")})
		after.append([other, amount, roll["saved"]])
	_shown(m, actor, id, circle, plan, {"rows": rows, "total": total, "pick": pick})
	var held: Array = []
	for entry: Array in after:
		var other: Actor = entry[0]
		m.hurt(other, entry[1], false, actor)
		if not other.in_fight() or (entry[2] and id != "heat_metal"):
			continue
		if id in ["hideous_laughter", "blindness"]:
			if Ailments.afflict(m, other, pick if id == "blindness" else "incapacitated", actor.id, spell["lasts"], {"spell": id, "save": spell["save"], "dc": Wonders.dc(m, actor)}) != "":
				continue
			if id == "hideous_laughter":
				other.fall_out()
				other.stands_at = 0
		elif not spell.has("lasts"):
			continue
		held.append(other.id)
	if not held.is_empty():
		_hold(m, actor, id, circle, held, {"pick": pick, "left": 0 if id != "heat_metal" or after[0][2] else m.tick + C.ROUND})


## Enlarge for a friend, Reduce for a foe.
static func _resize(m: Node, actor: Actor, id: String, circle: int, plan: Dictionary) -> void:
	var target: Actor = plan["targets"][0]
	var rows: Array = []
	var works := true
	if target.is_foe():
		var roll := _save(m, actor, target, "con", Vector3.INF)
		works = not roll["saved"]
		rows.append({"actor": target.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "saved": roll["saved"], "damage": 0})
	_shown(m, actor, id, circle, plan, {"rows": rows})
	if works:
		var charm := _hold(m, actor, id, circle, [target.id])
		if not target.is_foe():
			Kindred.grow(m, target, charm["until"])


static func _gift(m: Node, actor: Actor, id: String, circle: int, plan: Dictionary, pick: String) -> void:
	var spell: Dictionary = G.ALL[id]
	_shown(m, actor, id, circle, plan, {"pick": pick})
	if spell.has("heal"):
		_heal(m, actor, id, circle, plan["targets"])
		return
	match id:
		"spare_the_dying":
			var fallen: Actor = plan["targets"][0]
			fallen.dying = false
			fallen.stable = true
			fallen.tally = {"successes": 0, "failures": 0}
			return
		"lesser_restoration":
			for kind: String in MENDS:
				if plan["targets"][0].has(kind):
					Ailments.cure(m, plan["targets"][0], kind)
					break
			return
	var ids: Array = plan["targets"].map(func(other: Actor) -> int: return other.id)
	var charm := _hold(m, actor, id, circle, ids, {"pick": pick})
	match id:
		"aid":
			charm["left"] = 5 * (circle - 1)
			var rows: Array = []
			for friend: Actor in plan["targets"]:
				friend.max_hp += int(charm["left"])
				rows.append([friend.id, m.Powers.heal(m, friend, charm["left"])])
			m.emit("grim_heal", {"actor": actor.id, "spell": id, "rows": rows})
		"goodberry":
			charm["left"] = 10
		"mirror_image":
			charm["left"] = 3
		"magic_weapon":
			charm["left"] = 2 if circle >= 3 else 1
		"heroism":
			charm["next"] = m.tick
		"blink":
			charm["next"] = m.tick + C.ROUND / 2
		"expeditious_retreat":
			m.Roll.hurry(m, actor)
		"protection_from_poison":
			Ailments.cure(m, plan["targets"][0], "poisoned")


static func _heal(m: Node, actor: Actor, id: String, circle: int, friends: Array) -> void:
	var pool := G.pool(id, circle, "heal")
	var rows: Array = []
	if id == "prayer_of_healing": # ten minutes of peace are a short rest as well
		m.Rest.gives(m, friends)
	for friend: Actor in friends:
		if id == "prayer_of_healing":
			friend.prayed = true
		rows.append([friend.id, m.Powers.heal(m, friend, m.Powers.mend(m, friend, pool[0], pool[1]) + (_skill(actor) if id == "mass_healing_word" else 0))])
	m.emit("grim_heal", {"actor": actor.id, "spell": id, "rows": rows})
	for row: Array in rows:
		m.Pets.bond(m, m.actors[row[0]], row[1])


# --- the second press -------------------------------------------------------------------

static func _again(m: Node, actor: Actor, charm: Dictionary, target: Actor, aim: Vector3, data: Dictionary) -> String:
	var id: String = charm["id"]
	var spell: Dictionary = G.ALL[id]
	var cost: String = spell["again"]
	var reason: String = Tempo.bonus_refusal(m, actor) if cost == "bonus" else (Tempo.spell_refusal(m, actor) if cost == "main" else "")
	if reason != "":
		return reason
	if cost == "free" and m.tick < int(charm["left"]):
		return "Стая уже бежит: ещё %d с" % ceili((int(charm["left"]) - m.tick) / float(C.TPS))
	var pool := G.pool(id, charm["circle"]) if spell.has("dice") else [0, 0]
	match id:
		"expeditious_retreat":
			return m.Powers._cunning(m, actor, true)
		"goodberry":
			return _berry(m, actor, charm, target)
		"produce_flame":
			return _throw_flame(m, actor, spell, target, aim, data)
		"flame_blade", "vampiric_touch":
			reason = _foe(m, actor, target, {"touch": true})
			if reason != "":
				return reason
			_took(m, actor, cost)
			var options := _aimed(m, actor, spell["harm"])
			m.emit("grim_again", {"actor": actor.id, "spell": id, "from": actor.eye(), "at": target.at_height(1.2)})
			var hit: bool = m.Blows.strike(m, actor, target, spell["name"], pool[0], pool[1], _skill(actor) if id == "flame_blade" else 0, false, options)
			if id == "vampiric_touch":
				_drain(m, actor, hit, options)
			return ""
		"heat_metal":
			var worn: Actor = m.actors.get(charm["targets"][0])
			if worn == null or actor.eye().distance_to(worn.eye()) > float(spell["range"]) + 0.5:
				return "Слишком далеко от раскалённого железа"
			_took(m, actor, cost)
			var roll := _save(m, actor, worn, "con", Vector3.INF)
			if not roll["saved"]:
				charm["left"] = m.tick + C.ROUND
			_wound(m, actor, worn, Rules.total(m.dice.rolls(pool[0], pool[1])), "fire", id, roll)
			return ""
		"gust_of_wind":
			_took(m, actor, cost)
			charm["dir"] = actor.forward()
			charm["felt"].clear()
			m.emit("grim_again", {"actor": actor.id, "spell": id, "from": actor.eye(), "at": actor.eye() + actor.forward() * 6.0})
			return ""
	# What is left walks where it is told.
	var goal := target.position if target != null and target.is_foe() else aim
	var there := _walk(m, id, charm["at"], goal, 0.0 if target == null or id != "spiritual_weapon" else 1.0)
	if there == Vector3.INF:
		return "Туда не послать: нужен ровный путь"
	var victim := _beside(m, actor, there) if id == "spiritual_weapon" else null
	if (charm["at"] as Vector3).distance_to(there) < 0.3 and victim == null:
		return "Оно уже там"
	_took(m, actor, cost)
	m.emit("grim_again", {"actor": actor.id, "spell": id, "from": charm["at"], "at": there})
	charm["at"] = there
	match id:
		"spiritual_weapon":
			_hammer(m, actor, charm, victim)
		"flaming_sphere": # rolled into somebody it burns at once
			for other: Actor in m.Powers._all(m):
				if other.is_foe() and covers(charm, other.position, other.radius):
					charm["felt"].erase(other.id)
			burn(m, there, 1.0)
		"conjure_animals":
			charm["left"] = m.tick + C.ROUND
	return ""


## As far as a servant gets in a straight line. short: stops before the goal. The hammer and
## the sphere pass over what is lower than a metre and a half, light passes over everything.
static func _walk(m: Node, id: String, from: Vector3, goal: Vector3, short: float) -> Vector3:
	var to := Vector3(goal.x - from.x, 0, goal.z - from.z)
	var far := minf(float(G.ALL[id]["roams"]), maxf(0.0, to.length() - short))
	var lift := Vector3(0, 0.8 if id == "conjure_animals" else 1.6, 0)
	var end := from + to.normalized() * far
	end.y = Map.height_at(end.x, end.z)
	var wall: Dictionary = {} if id == "moonbeam" else m.ray(from + lift, end + lift)
	if not wall.is_empty():
		far = maxf(0.0, Vector2(wall["position"].x - from.x, wall["position"].z - from.z).length() - 0.4)
	while far >= 0.0:
		end = from + to.normalized() * far
		end.y = Map.height_at(end.x, end.z)
		if Map.walkable(end.x, end.z) and absf(end.y - from.y) < 4.0:
			return end
		far -= 0.5
	return Vector3.INF


static func _hammer(m: Node, actor: Actor, charm: Dictionary, victim: Actor) -> void:
	if victim == null:
		return
	var pool := G.pool("spiritual_weapon", charm["circle"])
	m.Blows.strike(m, actor, victim, "Духовное оружие", pool[0], pool[1], _skill(actor), false, _aimed(m, actor, "force", {"from": (charm["at"] as Vector3) + Vector3(0, 1.5, 0), "near": true}))


static func _throw_flame(m: Node, actor: Actor, spell: Dictionary, target: Actor, aim: Vector3, data: Dictionary) -> String:
	if Way.by_hand(m, actor):
		var shot := _flame(m, actor)
		var mark := Flight.aimed(m, actor, shot, aim)
		var why := Flight.refuses(actor, mark, shot)
		if why != "":
			return why
		_took(m, actor, "main")
		m.emit("grim_again", {"actor": actor.id, "spell": "produce_flame", "from": actor.eye(), "at": mark["course"]["to"]})
		Shots.loose(m, actor, mark, shot)
		actor.hidden = 0
		if mark["rope"]:
			m.ignite(C.ROPE_POINT, 0.5)
		return ""
	var brace := str(data.get("brace", ""))
	if m.mission.braces.get(brace, 0) <= 0:
		brace = ""
	var rope: bool = bool(data.get("rope", false)) and m.cargo == "intact"
	if target != null:
		var reason := _foe(m, actor, target, spell)
		if reason != "":
			return reason
		rope = false # a foe goes before the things here
		brace = ""
	elif not rope and brace == "":
		return "Наведите на врага, верёвку или скобу"
	var goal: Vector3 = target.at_height(1.2) if target != null else (C.ROPE_POINT if rope else Map.BRACES[brace]["point"] as Vector3)
	if actor.eye().distance_to(goal) > float(spell["range"]) or not m.line_clear(actor.eye(), goal):
		return "Слишком далеко или преграда на пути"
	_took(m, actor, "main")
	actor.hidden = 0
	m.emit("grim_again", {"actor": actor.id, "spell": "produce_flame", "from": actor.eye(), "at": goal})
	Shots.meet(m, actor, Shots.mark(target, rope, brace, goal), Shots.Shot.new("", spell["name"], [2, 8, 0], _aimed(m, actor, "fire")))
	if rope:
		m.ignite(C.ROPE_POINT, 0.5)
	return ""


static func _berry(m: Node, actor: Actor, charm: Dictionary, target: Actor) -> String:
	var eater := actor
	if target != null and target != actor and not target.is_foe() and _reachable(m, actor, target, {"touch": true}):
		eater = target
	if eater.hp >= eater.max_hp:
		return "%s и так цел" % eater.stats["name"]
	_took(m, actor, "bonus")
	charm["left"] = int(charm["left"]) - 1
	m.emit("grim_heal", {"actor": actor.id, "spell": "goodberry", "rows": [[eater.id, m.Powers.heal(m, eater, 1)]], "left": charm["left"]})
	if charm["left"] <= 0:
		_end(m, charm, "spent")
	return ""


# --- every tick ---------------------------------------------------------------------------

## Whether a zone does anything to this body at all.
static func _bears(m: Node, charm: Dictionary, other: Actor) -> bool:
	if not other.in_fight() or other.gone():
		return false
	if other.is_foe():
		return true
	return not G.ALL[charm["id"]].get("foes", false) and (m.friendly_fire or other.id == charm["by"])


static func step(m: Node) -> void:
	for actor: Actor in m.actors.values():
		actor.mired = false
		actor.flying = false
		actor.springy = false
	if m.charms.is_empty():
		return
	for charm: Dictionary in m.charms.duplicate():
		if not m.charms.any(func(other: Dictionary) -> bool: return other["n"] == charm["n"]):
			continue # another charm of this very tick has ended it
		var caster: Actor = m.actors.get(charm["by"])
		if caster == null:
			_end(m, charm, "gone")
		elif m.tick >= int(charm["until"]):
			_end(m, charm, "time")
		else:
			m.craft = charm.get("craft", {})
			_tend(m, charm, caster)
			m.craft = {}


static func _tend(m: Node, charm: Dictionary, caster: Actor) -> void:
	var id: String = charm["id"]
	var spell: Dictionary = G.ALL[id]
	if (charm["at"] as Vector3).is_finite():
		_ground(m, charm, caster, spell)
		return
	var there: Array = charm["targets"].filter(func(who: int) -> bool:
		var other: Actor = m.actors.get(who)
		if other == null or other.dead or other.captured:
			return false
		return not spell.has("ail") or Ailments.spellbound(other, id, caster.id))
	if there.size() != charm["targets"].size():
		charm["targets"] = there
		if not caster.conc.is_empty() and charm["keep"]:
			caster.conc["targets"] = there.duplicate()
	if there.is_empty():
		_end(m, charm, "nobody")
		return
	for who: int in there:
		var other: Actor = m.actors[who]
		match id:
			"fly":
				other.flying = true
			"jump":
				other.springy = m.tick >= int(charm["felt"].get(who, 0))
			"slow": # half the pace and no blows out of turn
				other.mired = true
				Tempo.delay_reaction(m, other, 2)
	if id == "warding_bond":
		var friend: Actor = m.actors[there[0]]
		if caster.hp <= 0 or caster.position.distance_to(friend.position) > BOND_REACH:
			_end(m, charm, "far")
		return
	if m.tick < int(charm["next"]):
		return
	charm["next"] = m.tick + C.ROUND
	for who: int in there:
		_beat(m, charm, caster, m.actors[who])


## What a charm does to its bearer once a round.
static func _beat(m: Node, charm: Dictionary, caster: Actor, other: Actor) -> void:
	var id: String = charm["id"]
	match id:
		"heroism":
			if other.in_fight():
				other.temp_hp = maxi(other.temp_hp, _skill(caster))
		"acid_arrow":
			_wound(m, caster, other, m.Book.weighed(m, Rules.total(m.dice.rolls(2 + maxi(0, int(charm["circle"]) - 2), 4))), "acid", id)
			_end(m, charm, "time")
		"blink":
			if other.in_fight() and m.dice.roll(6) >= 4:
				other.away_until = m.tick + C.ROUND / 2
				other.hidden = 0
				m.emit("grim_away", {"actor": other.id, "until": other.away_until})
		"phantasmal_force":
			_wound(m, caster, other, m.Book.weighed(m, Rules.total(m.dice.rolls(2, 8))), "psychic", id)
			if other.in_fight() and m.phase == "running": # it spends an action on looking closer
				Tempo.delay_main(m, other, C.GUARD_INTERVAL)
				var roll := _save(m, caster, other, "int", Vector3.INF)
				m.emit("grim_touch", _row(m, caster, other, id, roll, 0))
				if roll["saved"]:
					_end(m, charm, "seen")
		"slow":
			var roll := _save(m, caster, other, "wis", Vector3.INF)
			if roll["saved"]:
				charm["targets"].erase(other.id)
				m.emit("grim_touch", _row(m, caster, other, id, roll, 0))
		"bestow_curse":
			if charm["pick"] == "waste":
				var roll := _save(m, caster, other, "wis", Vector3.INF)
				Will.turn(m, other, roll, Will.ACT)
				if not roll["saved"]:
					other.windup_until = 0
					Tempo.delay_main(m, other, C.ROUND)
				m.emit("grim_touch", _row(m, caster, other, id, roll, 0))
		"sleep":
			if not Ailments.spellbound(other, id, caster.id) or other.has("unconscious"):
				return
			var roll := _save(m, caster, other, "wis", Vector3.INF)
			m.emit("grim_touch", _row(m, caster, other, id, roll, 0))
			Ailments.lift(m, other, id, caster.id)
			if not roll["saved"]:
				Ailments.afflict(m, other, "unconscious", caster.id, int(charm["until"]) - m.tick, {"spell": id})


## A place or a servant: who stands in it, and what it does to them.
static func _ground(m: Node, charm: Dictionary, caster: Actor, spell: Dictionary) -> void:
	var id: String = charm["id"]
	if spell["shape"] == "aura":
		charm["at"] = caster.position
		if not caster.in_fight():
			_end(m, charm, "down")
			return
	if spell.get("veil", false):
		m.glooms.append([(charm["at"] as Vector3) + Vector3(0, 1.0, 0), charm["radius"], "fog"])
	if spell.get("quench", false):
		_quench(m, charm)
	if id == "gust_of_wind":
		for other: Dictionary in m.charms.duplicate():
			if other["id"] in ["fog_cloud", "stinking_cloud"] and _blown(charm, other):
				_end(m, other, "wind")
	for other: Actor in m.Powers._all(m):
		var inside := covers(charm, other.position, other.radius if spell["shape"] in ["servant", "aura"] or spell.has("wall") else 0.0)
		if not inside:
			charm.get("came", {}).erase(other.id)
			if id == "web" and Ailments.spellbound(other, id, caster.id): # torn out of it by force
				Ailments.lift(m, other, id, caster.id)
			continue
		if id == "silence" and other.in_fight():
			Ailments.afflict(m, other, "deafened", caster.id, 6, {"spell": id})
		if not _bears(m, charm, other):
			continue
		if spell.get("rough", false) and not other.flying or id == "spirit_guardians":
			other.mired = true
		elif id == "gust_of_wind" and other.wish.dot(charm["dir"]) < -0.1:
			other.mired = true
		if id == "grease" and other.flying:
			continue
		if spell.get("each", false) and m.tick >= int(charm["felt"].get(other.id, 0)) and not m.Zone.still_leaving(m, charm.get_or_add("came", {}), other):
			charm["felt"][other.id] = m.tick + C.ROUND
			_touch(m, charm, other)


## The flame does not ask who is a friend: it goes out on everybody.
static func _quench(m: Node, charm: Dictionary) -> void:
	for other: Actor in m.Powers._all(m):
		if other.ablaze > 0 and not other.gone() and quenches(charm, other.position):
			m.Gear.douse(m, other, charm["id"])
	if quenches(charm, C.ROPE_POINT):
		m.quench_rope(charm["id"])


## The strip of wind crosses the round cloud.
static func _blown(wind: Dictionary, cloud: Dictionary) -> bool:
	var to: Vector3 = (cloud["at"] as Vector3) - (wind["at"] as Vector3)
	var far := clampf(to.dot(wind["dir"]), 0.0, float(G.ALL["gust_of_wind"]["length"]))
	return absf(to.y) < 4.0 and Vector2(to.x, to.z).distance_to(Vector2(wind["dir"].x, wind["dir"].z) * far) <= float(cloud["radius"])


## Grounds that throw down or take an action from whoever fails the save, not only hurt or hold.
const COSTLY := {"grease": Will.FALL, "sleet_storm": Will.FALL, "stinking_cloud": Will.ACT}


static func _touch(m: Node, charm: Dictionary, other: Actor) -> void:
	var id: String = charm["id"]
	var spell: Dictionary = G.ALL[id]
	var caster: Actor = m.actors[charm["by"]]
	if id == "web" and Ailments.spellbound(other, id, caster.id):
		return
	var roll := _save(m, caster, other, spell["save"], (charm["at"] as Vector3) + Vector3(0, 0.6, 0) if id == "flaming_sphere" else Vector3.INF, false, spell.get("ail", ""))
	if COSTLY.has(id):
		Will.turn(m, other, roll, COSTLY[id])
	if spell.has("dice"):
		var pool := G.pool(id, charm["circle"])
		var total: int = m.Book.weighed(m, Rules.total(m.dice.rolls(pool[0], pool[1])))
		if roll["saved"]:
			total = Rules.half(total) if spell.get("half", false) else 0
		_wound(m, caster, other, total, spell["harm"], id, roll)
		return
	m.emit("grim_touch", _row(m, caster, other, id, roll, 0))
	if roll["saved"]:
		return
	match id:
		"grease", "sleet_storm":
			other.fall_out()
			other.stands_at = 0
			if id == "sleet_storm":
				m.Powers.end_concentration(m, other, "damage")
		"web":
			Ailments.afflict(m, other, "restrained", caster.id, int(charm["until"]) - m.tick, {"spell": id, "bond": Wonders.dc(m, caster)})
		"stinking_cloud": # neither an action nor a bonus action while it lasts
			if Ailments.afflict(m, other, "poisoned", caster.id, C.ROUND, {"spell": id}) == "":
				Tempo.delay_main(m, other, C.ROUND)
				Tempo.delay_bonus(m, other, C.ROUND)
				other.windup_until = 0
				other.channel_until = 0
		"gust_of_wind":
			m._push(other, (charm["dir"] as Vector3) * 4.5)


## Fire takes the web and whoever hangs in it.
static func burn(m: Node, center: Vector3, radius: float) -> void:
	for charm: Dictionary in m.charms.duplicate():
		if charm["id"] != "web" or (charm["at"] as Vector3).distance_to(center) > radius + 3.0:
			continue
		var caster: Actor = m.actors[charm["by"]]
		var inside: Array = m.Powers._all(m).filter(func(other: Actor) -> bool: return _bears(m, charm, other) and covers(charm, other.position))
		m.emit("grim_burn", {"actor": charm["by"], "at": charm["at"], "dir": charm["dir"]})
		_end(m, charm, "fire")
		for other: Actor in inside:
			_wound(m, caster, other, Rules.total(m.dice.rolls(2, 4)), "fire", "web")


# --- what the rest of the rules asks ----------------------------------------------------------

static func _cursed(m: Node, source: Actor, target: Actor, pick: String) -> bool:
	return m.charms.any(func(charm: Dictionary) -> bool: return charm["id"] == "bestow_curse" and charm["by"] == source.id and target.id in charm["targets"] and charm["pick"] == pick)


## An attack that never comes to a roll: "" or the spell that has stopped it. arrow: wind carries it away.
static func guard(m: Node, source: Actor, target: Actor, arrow: bool) -> String:
	unwarded(m, source)
	var ward := on(m, target.id, "sanctuary")
	if not ward.is_empty() and source.is_foe() != target.is_foe():
		var warder: Actor = m.actors[ward["by"]]
		var roll := _save(m, warder, source, "wis", Vector3.INF)
		m.emit("grim_guard", {"spell": "sanctuary", "actor": target.id, "source": source.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": Wonders.dc(m, warder), "saved": roll["saved"]})
		if not roll["saved"]:
			if m.brains.has(source.id):
				m.brains[source.id].shun(target.id, m.tick + C.ROUND)
			return "sanctuary"
	if arrow and windswept(m, source.eye(), target.eye()):
		swept(m, source, target.id)
		return "wind_wall"
	return ""


## Peace is over for whoever breaks it.
static func unwarded(m: Node, actor: Actor) -> void:
	var ward := on(m, actor.id, "sanctuary")
	if not ward.is_empty():
		_end(m, ward, "broken")


## Advantage and disadvantage of an attack.
static func tilt(m: Node, source: Actor, target: Actor) -> Array[bool]:
	if m.charms.is_empty():
		return [false, false]
	var heated := on(m, source.id, "heat_metal")
	return [false, not on(m, target.id, "blur").is_empty() and not source.has("blinded") or _cursed(m, target, source, "aim") or not heated.is_empty() and m.tick < int(heated["left"])]


## Attacks with a weapon in the hand, a fist or a claw, not with a spell.
static func _armed(source: Actor, options: Dictionary) -> bool:
	return not options.get("magic", false) and (Arms.wields(options.get("arm", "")) or source.form != "" or not source.is_hero())


## What a charmed weapon adds to the roll and to the damage. It does not add to a magic one.
static func edge(m: Node, source: Actor, arm: String) -> int:
	if m.charms.is_empty() or not Arms.wields(arm) or Arms.ALL[arm].has("bare") or source.stats.get("gear", {}).get("edges", {}).has(Arms.thing(arm)):
		return 0
	return int(on(m, source.id, "magic_weapon").get("left", 0))


## The dice that come with a hit: [[whose, faces, type, sign], …].
static func extra(m: Node, source: Actor, target: Actor, critical: bool, options: Dictionary) -> Array:
	var out: Array = []
	var times := 2 if critical else 1
	for plus: Array in options.get("plus", []):
		out.append([plus[0], m.dice.rolls(int(plus[1]) * times, plus[2]), plus[3], 1])
	if m.charms.is_empty():
		return out
	var armed := _armed(source, options)
	if armed and not on(m, source.id, "divine_favor").is_empty():
		out.append(["Благоволение", m.dice.rolls(times, 4), "radiant", 1])
	if armed and not on(m, source.id, "enlarge").is_empty():
		out.append(["Рост", m.dice.rolls(times if not source.is_foe() else 1, 4), "", -1 if source.is_foe() else 1])
	if _cursed(m, source, target, "harm"):
		out.append(["Проклятие", m.dice.rolls(times, 8), "necrotic", 1])
	return out


## A reflection takes the blow. Returns how many are left, or -1 when the blow is real.
static func mirrored(m: Node, source: Actor, target: Actor) -> int:
	var glass := on(m, target.id, "mirror_image")
	if glass.is_empty() or source.has("blinded"):
		return -1
	if not m.dice.rolls(glass["left"], 6).any(func(face: int) -> bool: return face >= 3):
		return -1
	glass["left"] = int(glass["left"]) - 1
	var left: int = glass["left"]
	m.emit("grim_guard", {"spell": "mirror_image", "actor": target.id, "source": source.id, "left": left})
	if left <= 0:
		_end(m, glass, "spent")
	return left


static func armor(m: Node, actor: Actor, value: int) -> int:
	if m.charms.is_empty():
		return value
	if actor.form == "" and actor.kind in BARE and "shadows" not in actor.gifts and not on(m, actor.id, "mage_armor").is_empty():
		value = maxi(value, _bare_armor(actor))
	return value


## What comes on top of whatever the body wears.
static func armor_more(m: Node, actor: Actor, value: int) -> int:
	if m.charms.is_empty():
		return value
	if not on(m, actor.id, "warding_bond").is_empty():
		value += 1
	if not on(m, actor.id, "slow").is_empty():
		value -= 2
	return maxi(value, 17) if not on(m, actor.id, "barkskin").is_empty() else value


static func baned(m: Node, actor: Actor) -> bool:
	return not m.charms.is_empty() and not on(m, actor.id, "bane").is_empty()


## [bonus, advantage, disadvantage] of a saving throw.
static func save_tilt(m: Node, actor: Actor, ability: String, against: String) -> Array:
	if m.charms.is_empty():
		return [0, false, false]
	var size := on(m, actor.id, "enlarge")
	var bonus := (1 if not on(m, actor.id, "warding_bond").is_empty() else 0) - (2 if ability == "dex" and not on(m, actor.id, "slow").is_empty() else 0)
	return [bonus, ability == "wis" and not on(m, actor.id, "beacon_of_hope").is_empty() or against == "poisoned" and not on(m, actor.id, "protection_from_poison").is_empty() \
			or ability == "str" and not size.is_empty() and not actor.is_foe() or ability == "str" and _by_the_pack(m, actor),
		on(m, actor.id, "bestow_curse").get("pick", "") == ability or ability == "str" and not size.is_empty() and actor.is_foe()]


## The pack makes its caster stronger while it is close.
static func _by_the_pack(m: Node, actor: Actor) -> bool:
	var pack := mine(m, actor.id, "conjure_animals")
	return not pack.is_empty() and actor.flat_distance(pack["at"]) <= 3.0


## [bonus, advantage, disadvantage] of an ability check.
static func check_tilt(m: Node, actor: Actor, skill: String) -> Array:
	if m.charms.is_empty():
		return [0, false, false]
	var ability: String = Skills.LIST[skill][0]
	var led := on(m, actor.id, "guidance")
	var size := on(m, actor.id, "enlarge")
	return [m.dice.roll(4) if led.get("pick", "") == skill else 0, on(m, actor.id, "enhance_ability").get("pick", "") == ability or ability == "str" and not size.is_empty() and not actor.is_foe(),
		on(m, actor.id, "bestow_curse").get("pick", "") == ability or ability == "str" and not size.is_empty() and actor.is_foe()]


static func resists(m: Node, target: Actor, type: String) -> bool:
	if m.charms.is_empty():
		return false
	return not on(m, target.id, "warding_bond").is_empty() or type != "" and on(m, target.id, "protection_from_energy").get("pick", "") == type or type == "poison" and not on(m, target.id, "protection_from_poison").is_empty()


static func immune(m: Node, target: Actor, type: String) -> bool:
	return type == "thunder" and not m.charms.is_empty() and hushed(m, target)


## Resistance, the cantrip: a little less, once a round.
static func ease(m: Node, target: Actor, amount: int, type: String) -> int:
	if m.charms.is_empty() or amount <= 0:
		return amount
	var charm := on(m, target.id, "resistance")
	if charm.is_empty() or charm["pick"] != type or m.tick < int(charm["felt"].get(target.id, 0)):
		return amount
	charm["felt"][target.id] = m.tick + C.ROUND
	return maxi(0, amount - m.dice.roll(4))


## Any wound: laughter falters, and the one who is bound to the wounded bleeds as well.
static func stung(m: Node, target: Actor, amount: int) -> void:
	if m.charms.is_empty():
		return
	var joke := on(m, target.id, "hideous_laughter")
	if not joke.is_empty() and target.in_fight():
		var caster: Actor = m.actors.get(joke["by"])
		if caster != null:
			var roll: Dictionary = m.Powers.save(m, target, "wis", Wonders.dc(m, caster), 0, true)
			m.emit("grim_touch", _row(m, caster, target, "hideous_laughter", roll, 0))
			if roll["saved"]:
				Ailments.lift(m, target, "hideous_laughter", caster.id)
	var bond := on(m, target.id, "warding_bond")
	if bond.is_empty() or m.sharing or amount <= 0:
		return
	var friend: Actor = m.actors.get(bond["by"])
	if friend == null or friend.hp <= 0:
		return
	m.sharing = true # two who guard each other share a wound once
	m.emit("grim_touch", {"actor": friend.id, "target": friend.id, "spell": "warding_bond", "rolled": false, "saved": false, "missed": false, "damage": amount, "face": 0, "bonus": 0, "dc": 0})
	m.hurt(friend, amount, false)
	m.sharing = false


## Somebody falls from the gallery and a friend has the word ready.
static func feather(m: Node, fallen: Actor) -> bool:
	if fallen.is_foe():
		return false
	for other: Actor in m.Powers._all(m):
		if not other.is_hero() or not G.ROOM.has(other.kind) or "feather_fall" not in G.ready(other.kind, other.studied) or other.form != "":
			continue
		var able: bool = m.Reactions.ready(m, other) if other != fallen else other.hp > 0 and not other.under("no_act") and Tempo.reaction_ready(m, other)
		var circle: int = m.Powers.free_slot(other, 1, false)
		if not able or circle == 0 or hushed(m, other) or other != fallen and other.position.distance_to(fallen.position) > float(G.ALL["feather_fall"]["range"]) + 6.0 \
				or not m.Reactions.agrees(m, other, "feather"):
			continue
		other.slots[circle - 1] -= 1
		other.sealed = true
		m.Reactions.spend(m, other, "шепчет «Падение пёрышком»", fallen.id)
		m.emit("grim_guard", {"spell": "feather_fall", "actor": fallen.id, "source": other.id})
		fallen.feathered = true
		return true
	return false
