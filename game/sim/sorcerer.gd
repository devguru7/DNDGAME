extends RefCounted
## The sorcerer of draconic blood: raw magic of any element, a leaping orb, a dragon's
## breath to lend to a friend, terror, and Metamagic that changes a spell before it is
## cast. What an option does to a spell is in core/sorcery.gd. Takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Flight := preload("res://sim/flight.gd")
const Rules := preload("res://core/rules.gd")
const Cover := preload("res://core/cover.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Stocks := preload("res://core/stocks.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Shots := preload("res://sim/shots.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")
const Bard := preload("res://sim/bard.gd")
const Way := preload("res://sim/way.gd")


static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	match [number, alt]:
		[1, false]:
			return _orb(m, actor, target, aim)
		[1, true]:
			return _next_element(actor)
		[2, false]:
			return exhale(m, actor) if breath_of(m, actor) == actor else _lend_breath(m, actor, target)
		[2, true]:
			return _unleash(m, actor)
		[3, false]:
			return _fireball(m, actor, aim)
		[3, true]:
			return _dread(m, actor)
		[4, false]:
			return _ready(actor)
	return "Такого умения нет"


static func surging(m: Node, actor: Actor) -> bool:
	return actor.innate_until > m.tick


static func dc(m: Node, actor: Actor) -> int:
	return C.SPELL_DC + (1 if surging(m, actor) else 0)


# --- points, slots and what is known -------------------------------------------

static func _next_element(actor: Actor) -> String:
	var order: Array = Sorcery.ELEMENTS.keys()
	actor.element = order[(order.find(actor.element) + 1) % order.size()]
	return ""


static func _ready(actor: Actor) -> String:
	var next := Sorcery.next_ready(actor.known, actor.craft)
	while not next.is_empty() and Sorcery.price(next) > actor.points: # what cannot be paid for is not offered
		next = Sorcery.next_ready(actor.known, next)
	if next.is_empty() and actor.craft.is_empty():
		return "Не хватает очков чародейства"
	actor.craft.assign(next)
	return ""


## Two options are chosen with the hero; until one has served, the choice is still open.
static func learn(actor: Actor, craft: String) -> String:
	if not Sorcery.CRAFTS.has(craft):
		return "Такого приёма нет"
	if actor.crafted:
		return "Приёмы выбирают до первого применения"
	if craft in actor.known:
		return "Этот приём вы уже знаете"
	actor.known.append(craft)
	while actor.known.size() > Sorcery.KNOWN:
		actor.known.pop_front()
	actor.craft.clear()
	return ""


## Font of Magic. A slot is made with a bonus action and undone with none.
static func font(m: Node, actor: Actor, circle: int, undo: bool) -> String:
	if circle < 1 or circle > Sorcery.SLOT_PRICE.size():
		return "Такой ячейки нет"
	if undo:
		if actor.slots[circle - 1] <= 0:
			return "Нет такой ячейки"
		var most: int = Stocks.full(actor.kind, "points", m.combat)
		if actor.points >= most:
			return "Очков и так полный запас"
		var before := actor.points
		actor.slots[circle - 1] -= 1
		actor.points = mini(most, actor.points + circle)
		m.emit("font", {"actor": actor.id, "circle": circle, "points": actor.points - before})
		return ""
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	if actor.points < Sorcery.SLOT_PRICE[circle - 1]:
		return "Нужно очков чародейства: %d" % Sorcery.SLOT_PRICE[circle - 1]
	actor.points -= Sorcery.SLOT_PRICE[circle - 1]
	actor.slots[circle - 1] += 1
	Tempo.spend_bonus(m, actor)
	m.emit("font", {"actor": actor.id, "circle": circle, "points": -Sorcery.SLOT_PRICE[circle - 1]})
	return ""


static func _unleash(m: Node, actor: Actor) -> String:
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	if surging(m, actor):
		return "Врождённая магия уже высвобождена"
	if actor.innates <= 0:
		return "Врождённая магия иссякла: нужен отдых"
	actor.innates -= 1
	actor.innate_until = m.tick + C.INNATE_TICKS
	Tempo.spend_bonus(m, actor)
	m.emit("unleash", {"actor": actor.id, "element": actor.element})
	return ""


# --- one casting -----------------------------------------------------------------

## Whether the readied option lets this spell go while the action is still on its way.
static func hastes(actor: Actor, spell: String) -> bool:
	return "quickened" in Sorcery.applied(actor.craft, spell, actor.element)


## Everything that has to be true before a spell: {"reason"} or what it will cost.
static func _plan(m: Node, actor: Actor, spell: String, bonus_action := false) -> Dictionary:
	var used := Sorcery.applied(actor.craft, spell, actor.element)
	if Sorcery.price(used) > actor.points:
		actor.craft.clear()
		return {"reason": "Не хватает очков чародейства: приём снят"}
	var quick := bonus_action or "quickened" in used
	var reason: String = Tempo.bonus_refusal(m, actor) if quick else Tempo.spell_refusal(m, actor)
	if reason == "":
		reason = Sorcery.wrong_element(spell, actor.element)
	if reason != "":
		return {"reason": reason}
	var circle: int = Sorcery.SPELLS[spell]["circle"]
	if "quickened" in used and m.tick < actor.slot_lock_until:
		return {"reason": "В этом раунде ячейка уже потрачена: ускорить нельзя"}
	if circle > 0:
		var slot: Dictionary = m.Powers._slot(m, actor, circle, false)
		if slot["reason"] != "":
			return {"reason": slot["reason"]}
		circle = slot["circle"]
	return {"reason": "", "spell": spell, "circle": circle, "craft": used, "quick": quick, "reach": Sorcery.reach(spell, used),
		"element": Sorcery.element_of(spell, used, actor.element)}


## Pays for it. After this nothing may refuse.
static func _commit(m: Node, actor: Actor, plan: Dictionary) -> void:
	var used: Array = plan["craft"]
	if plan["circle"] > 0:
		actor.slots[plan["circle"] - 1] -= 1
	if plan["circle"] > 0 or "quickened" in used: # after a quickened spell no slot is spent for a round, and the other way round
		actor.slot_lock_until = m.tick + C.SLOT_LOCK_TICKS
	if plan["quick"]:
		Tempo.spend_bonus(m, actor)
	else:
		Tempo.spend_main(m, actor, int(Arms.ALL.get(plan["spell"], {}).get("every", C.SORCERER_INTERVAL)))
	actor.channel_until = 0
	if "subtle" not in used:
		actor.hidden = 0 # the words give the caster away
	_spend(m, actor, used)


static func _spend(m: Node, actor: Actor, used: Array, more := {}) -> void:
	if used.is_empty():
		return
	actor.points -= Sorcery.price(used)
	actor.crafted = true
	actor.craft.assign(actor.craft.filter(func(craft: String) -> bool: return craft not in used))
	var told := {"actor": actor.id, "craft": used, "cost": Sorcery.price(used)}
	told.merge(more)
	m.emit("craft", told)


## Seeking Spell: a miss is thrown again before any luck is asked for.
static func seek(m: Node, actor: Actor, face: int, bonus: int, armor: int) -> int:
	if "seeking" not in actor.craft or actor.points < 1 or Rules.attack_hits(face, bonus, armor):
		return face
	var second: int = m.dice.roll(20)
	_spend(m, actor, ["seeking"], {"old": face, "face": second})
	return second


## The same where the player's hand decides (sim/flight.gd): the shot that misses closely turns to
## the foe, and only grazes them. The other options readied for this spell are paid for first.
static func seeks(actor: Actor, spell: String) -> bool:
	return "seeking" in actor.craft and actor.points - Sorcery.price(Sorcery.applied(actor.craft, spell, actor.element)) >= 1


static func sought(m: Node, actor: Actor) -> void:
	_spend(m, actor, ["seeking"], {"turned": true})


## Empowered Spell, and the dice a burst adds for every eight. rolled is changed in place.
static func temper(m: Node, actor: Actor, rolled: Dictionary, sides: int, spell: String) -> void:
	var faces: Array = rolled["faces"]
	if "empowered" in actor.craft and actor.points >= 1:
		var weak := Sorcery.weak_dice(faces, sides)
		if not weak.is_empty():
			var before := faces.duplicate()
			for i: int in weak:
				faces[i] = m.dice.roll(sides)
			_spend(m, actor, ["empowered"], {"before": before, "after": faces.duplicate()})
	rolled["first"] = faces.size()
	if spell == "sorcerous_burst":
		var added := 0
		var at := 0
		while at < faces.size() and added < C.CHARISMA:
			if faces[at] == sides:
				faces.append(m.dice.roll(sides))
				added += 1
			at += 1
	rolled["total"] = Rules.total(m.dice_array(faces))


# --- attacks ------------------------------------------------------------------------

## Sorcerous Burst: any foe, the rope or a brace; the element is the one chosen.
static func attack(m: Node, actor: Actor, mark: Dictionary) -> String:
	var plan := _plan(m, actor, "sorcerous_burst")
	if plan["reason"] != "":
		return plan["reason"]
	if Shots.distance(m, actor, mark) > plan["reach"]:
		return "Слишком далеко"
	if (mark["rope"] or mark["brace"] != "") and plan["element"] in ["poison", "psychic"]:
		return "Пеньке и железу это не вредит: смените стихию"
	var shot := _burst(m, actor, plan["craft"])
	Flight.reckon(m, actor, mark, shot)
	_commit(m, actor, plan)
	Shots.loose(m, actor, mark, shot)
	return ""


## The burst as it would leave now.
static func burst(m: Node, actor: Actor) -> Shots.Shot:
	return _burst(m, actor, Sorcery.applied(actor.craft, "sorcerous_burst", actor.element))


static func _burst(m: Node, actor: Actor, used: Array) -> Shots.Shot:
	var element := Sorcery.element_of("sorcerous_burst", used, actor.element)
	var shot := Shots.of("sorcerous_burst", "burst", {"type": element, "spell": "sorcerous_burst", "adv": surging(m, actor)})
	shot.told = {"element": element, "quiet": "subtle" in used}
	shot.far = Sorcery.reach("sorcerous_burst", used)
	return shot


const NAMES := {"sorcerous_burst": Arms.ALL["sorcerous_burst"]["name"], "chromatic_orb": "Цветная сфера"}


## Chromatic Orb: two dice alike, and it leaps to somebody else, as often as its circle.
static func _orb(m: Node, actor: Actor, target: Actor, aim: Vector3) -> String:
	var plan := _plan(m, actor, "chromatic_orb")
	if plan["reason"] != "":
		return plan["reason"]
	if Way.by_hand(m, actor):
		return _throw_orb(m, actor, plan, aim)
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if actor.eye().distance_to(target.eye()) > plan["reach"]:
		return "Слишком далеко: до %d м" % plan["reach"]
	if not m.line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	_commit(m, actor, plan)
	var from := actor.eye()
	var struck: Array[int] = []
	var next := target
	while next != null:
		struck.append(next.id)
		m.emit("orb", {"actor": actor.id, "target": next.id, "from": from, "to": next.eye(), "element": plan["element"], "leap": struck.size() - 1})
		var how := {"type": plan["element"], "spell": "chromatic_orb", "adv": surging(m, actor), "dis": false}
		if struck.size() > 1:
			how["from"] = from # it comes from the last one struck, not from the hands
		if not m.Blows.strike(m, actor, next, NAMES["chromatic_orb"], 2 + int(plan["circle"]), 8, 0, true, how) or struck.size() > int(plan["circle"]) or not _alike(how.get("rolled", [])):
			break
		from = next.eye()
		next = _leap_to(m, actor, next, struck)
	actor.hidden = 0
	return ""


## The same where the player's hand decides: it leaps by itself, as clean as it has struck the first.
static func _throw_orb(m: Node, actor: Actor, plan: Dictionary, aim: Vector3) -> String:
	var shot := orb(m, actor, plan["circle"])
	var mark := Flight.aimed(m, actor, shot, aim)
	var reason := Flight.refuses(actor, mark, shot)
	if reason != "":
		return reason
	_commit(m, actor, plan)
	var struck: Array[int] = []
	var next: Actor = mark["passes"]
	var from := actor.eye()
	while next != null:
		struck.append(next.id)
		shot.told.merge({"target": next.id, "leap": struck.size() - 1}, true)
		if not (Shots.loose(m, actor, mark, shot) if struck.size() == 1 else Flight.onward(m, actor, next, shot, mark["clean"], from)) \
				or struck.size() > int(plan["circle"]) or not _alike(shot.options.get("rolled", [])):
			break
		from = next.eye()
		next = _leap_to(m, actor, next, struck)
	return ""


## The orb as it would leave now, from a slot of this circle.
static func orb(m: Node, actor: Actor, circle := 1) -> Shots.Shot:
	var element := actor.element
	var shot := Shots.Shot.new("orb", NAMES["chromatic_orb"], [2 + circle, 8, 0], {"type": element, "spell": "chromatic_orb", "adv": surging(m, actor)})
	shot.told = {"element": element}
	shot.far = Sorcery.reach("chromatic_orb", Sorcery.applied(actor.craft, "chromatic_orb", element))
	shot.things = false
	shot.keeps = true
	return shot


static func _alike(faces: Array) -> bool:
	for face: int in faces:
		if faces.count(face) > 1:
			return true
	return false


static func _leap_to(m: Node, actor: Actor, last: Actor, struck: Array[int]) -> Actor:
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if not other.is_foe() or not other.in_fight() or other.id in struck or Ailments.charmed_by(actor, other) or last.position.distance_to(other.position) > C.ORB_LEAP \
				or not m.line_clear(last.eye(), other.eye()):
			continue
		if best == null or last.position.distance_to(other.position) < last.position.distance_to(best.position):
			best = other
	return best


static func _fireball(m: Node, actor: Actor, aim: Vector3) -> String:
	var plan := _plan(m, actor, "sorcerer_fireball")
	if plan["reason"] != "":
		return plan["reason"]
	if actor.eye().distance_to(aim) > plan["reach"]:
		return "Слишком далеко"
	_commit(m, actor, plan)
	var rolled := {"faces": m.dice.rolls(8, 6), "total": 0}
	temper(m, actor, rolled, 6, "sorcerer_fireball")
	m.Powers.explode(m, actor, aim, rolled["total"], dc(m, actor), plan["element"], plan["craft"])
	return ""


# --- the breath of a dragon ------------------------------------------------------

## Whose spell gives this body the breath, or null.
static func breath_of(m: Node, actor: Actor) -> Actor:
	for other: Actor in m.actors.values():
		if other.conc.get("kind", "") == "breath" and actor.id in other.conc["targets"]:
			return other
	return null


static func _lend_breath(m: Node, actor: Actor, target: Actor) -> String:
	var plan := _plan(m, actor, "dragon_breath", true)
	if plan["reason"] != "":
		return plan["reason"]
	var ally := target if target != null and target.is_hero() and target.in_fight() else actor
	if ally != actor:
		if actor.position.distance_to(ally.position) > plan["reach"] + ally.radius:
			return "%s слишком далеко: нужно касание" % ally.stats["name"] if plan["reach"] <= C.REACH else "Слишком далеко: до %d м" % plan["reach"]
		if not m.line_clear(actor.eye(), ally.eye()):
			return "Преграда на пути"
	_commit(m, actor, plan)
	var longer: bool = "extended" in plan["craft"]
	m.Powers._concentrate(m, actor, {"kind": "breath", "until": m.tick + C.BREATH_TICKS * (2 if longer else 1), "targets": [ally.id],
		"element": plan["element"], "circle": plan["circle"], "firm": longer})
	m.emit("breath", {"actor": actor.id, "target": ally.id, "element": plan["element"]})
	return ""


## Anybody who holds the breath spends an action on it; the spell stays the sorcerer's.
static func exhale(m: Node, actor: Actor) -> String:
	var caster := breath_of(m, actor)
	if caster == null:
		return "Дыхания дракона на вас нет"
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	Tempo.spend_main(m, actor, C.SORCERER_INTERVAL)
	actor.channel_until = 0
	actor.hidden = 0
	Ailments.broke_cover(m, actor)
	var goal := dc(m, caster)
	var total := Rules.total(m.dice.rolls(1 + int(caster.conc["circle"]), 6))
	var element: String = caster.conc["element"]
	var tip := mouth(actor.position, actor.tall)
	var victims: Array[Dictionary] = []
	var caught := _in_cone(m, actor, C.BREATH_LENGTH)
	m.emit("exhale", {"actor": actor.id, "element": element, "from": tip, "dir": actor.forward()})
	for other: Actor in caught:
		var roll: Dictionary = m.Zone.caught(m, other, "dex", goal, Cover.behind(m.get_world_3d().direct_space_state, tip, other.position, other.tall / 1.8))
		var amount: int = m.Powers.soak(m, other, Rules.half(total) if roll["saved"] else total, element)
		roll.merge({"actor": other.id, "damage": amount})
		victims.append(roll)
		m.hurt(other, amount, false, actor)
	m.emit("blast", {"total": total, "dc": goal, "victims": victims, "what": "Дыхание дракона", "element": element})
	if element == "fire" and Sorcery.in_cone(tip, actor.forward(), C.BREATH_LENGTH, C.ROPE_POINT, 0.0):
		m.ignite(tip, C.BREATH_LENGTH)
	return ""


static func mouth(at: Vector3, tall: float) -> Vector3:
	return at + Vector3(0, tall * 0.72, 0)


## Everybody else before the hero, foes and, where they are not spared, friends.
static func _in_cone(m: Node, actor: Actor, length: float) -> Array[Actor]:
	var out: Array[Actor] = []
	var tip := mouth(actor.position, actor.tall)
	for other: Actor in m.Powers._all(m):
		if other == actor or other.dead or other.captured or other.gone() or m.Zone.missed(m, other, actor):
			continue
		if Sorcery.in_cone(tip, actor.forward(), length, other.at_height(1.0), other.radius) and (m.line_clear(tip, other.eye()) or m.line_clear(tip, other.at_height(0.5))):
			out.append(other)
	return out


# --- terror -------------------------------------------------------------------------

static func _dread(m: Node, actor: Actor) -> String:
	var plan := _plan(m, actor, "dread")
	if plan["reason"] != "":
		return plan["reason"]
	_commit(m, actor, plan)
	var longer: bool = "extended" in plan["craft"]
	var ticks := C.DREAD_TICKS * (2 if longer else 1)
	var caught := _in_cone(m, actor, C.DREAD_LENGTH)
	var kept := spared(actor, caught) if "careful" in plan["craft"] else []
	var chief := pressed(actor.position, caught) if "heightened" in plan["craft"] else 0
	m.Powers._concentrate(m, actor, {"kind": "dread", "until": m.tick + ticks, "targets": [], "turns": {}, "firm": longer})
	var victims: Array[Dictionary] = []
	var broken: Array[Actor] = []
	for other in caught:
		if other.id in kept:
			victims.append({"actor": other.id, "saved": true, "spared": true})
			continue
		var roll: Dictionary = m.Zone.caught(m, other, "wis", dc(m, actor), 0, false, other.id == chief, "frightened")
		Will.turn(m, other, roll, Will.ACT)
		if not roll["saved"]:
			broken.append(other)
		roll.merge({"actor": other.id})
		victims.append(roll)
	m.emit("dread", {"actor": actor.id, "dir": actor.forward(), "dc": dc(m, actor), "victims": victims})
	for other in broken:
		if Ailments.afflict(m, other, "frightened", actor.id, ticks, {"spell": "dread"}) == "":
			actor.conc["targets"].append(other.id)
			_run(m, actor, other)
	if actor.conc["targets"].is_empty():
		m.Powers.end_concentration(m, actor, "nobody")
	return ""


## A terrified creature spends its turn running; cornered, it may turn and fight.
static func _run(m: Node, actor: Actor, victim: Actor) -> void:
	actor.conc["turns"][victim.id] = m.tick + C.ROUND
	if Bard.run_from(m, victim, actor, C.DREAD_RUN):
		Tempo.delay_main(m, victim, C.ROUND)


static func upkeep(m: Node, actor: Actor) -> void:
	if actor.innate_until > 0 and m.tick >= actor.innate_until:
		actor.innate_until = 0
		m.emit("unleash_end", {"actor": actor.id})
	match actor.conc.get("kind", ""):
		"breath":
			var bearer: Actor = m.actors.get(actor.conc["targets"][0])
			if bearer == null or not bearer.in_fight():
				m.Powers.end_concentration(m, actor, "nobody")
		"dread":
			_terror(m, actor)


## The turns of everyone the terror holds. Out of the sorcerer's sight they come to.
static func _terror(m: Node, actor: Actor) -> void:
	if m.phase != "running":
		return
	for id: int in actor.conc["turns"].keys():
		var victim: Actor = m.actors.get(id)
		if victim == null or not victim.in_fight() or not Ailments.spellbound(victim, "dread", actor.id):
			actor.conc["turns"].erase(id)
			actor.conc["targets"].erase(id)
			continue
		if m.Wrest.by_hand(m, victim):
			if m.Wrest.comes_to(m, victim, actor, actor.conc.get_or_add("unseen", {})):
				m.emit("came_to", {"actor": victim.id})
				Ailments.lift(m, victim, "dread", actor.id)
				actor.conc["turns"].erase(id)
				actor.conc["targets"].erase(id)
				continue
		if m.tick < int(actor.conc["turns"][id]):
			continue
		if not m.Wrest.by_hand(m, victim) and (not Ailments.sees(victim, actor) or not m.line_clear(victim.eye(), actor.eye())):
			var roll: Dictionary = m.Powers.save(m, victim, "wis", dc(m, actor), 0, false, false, "frightened")
			m.emit("dread_save", {"actor": victim.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": dc(m, actor), "saved": roll["saved"]})
			if roll["saved"]:
				Ailments.lift(m, victim, "dread", actor.id)
				actor.conc["turns"].erase(id)
				actor.conc["targets"].erase(id)
				continue
		_run(m, actor, victim)
	if actor.conc["targets"].is_empty():
		m.Powers.end_concentration(m, actor, "nobody")


# --- whom Metamagic picks -------------------------------------------------------------

static func spared(actor: Actor, caught: Array) -> Array:
	var people: Array = []
	for other: Actor in caught:
		if not other.is_foe():
			people.append([other.id, other.hp, other.is_hero()])
	return Sorcery.spared(actor.id, people)


static func pressed(at: Vector3, caught: Array) -> int:
	var foes: Array = []
	for other: Actor in caught:
		if other.is_foe():
			foes.append([other.id, at.distance_to(other.position)])
	return Sorcery.pressed(foes)
