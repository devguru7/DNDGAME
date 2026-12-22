extends RefCounted
## What the four heroes can do beyond a basic swing: spells, tricks, reactions,
## concentration and the dice that go with them. Every function takes the match.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Rules := preload("res://core/rules.gd")
const Skills := preload("res://core/skills.gd")
const Actor := preload("res://sim/actor.gd")


# --- dice ------------------------------------------------------------------

static func blessed(m: Node, actor: Actor) -> bool:
	for other: Actor in m.actors.values():
		if other.conc.get("kind", "") == "bless" and actor.id in other.conc["targets"]:
			return true
	return false


## Several blessings still give one d4, and only to attacks and saves.
static func bless_die(m: Node, actor: Actor) -> int:
	return m.dice.roll(4) if actor.is_hero() and blessed(m, actor) else 0


## Heroic inspiration rerolls one failed d20; the new face has to be kept.
static func inspire(m: Node, actor: Actor, face: int, failed: bool) -> int:
	if not failed or not actor.inspiration or not actor.use_inspiration:
		return face
	actor.inspiration = false
	var second: int = m.dice.roll(20)
	m.emit("inspiration", {"actor": actor.id, "old": face, "face": second})
	return second


## One saving throw. The unconscious fail Strength and Dexterity automatically.
static func save(m: Node, actor: Actor, ability: String, dc: int) -> Dictionary:
	if actor.hp <= 0 and ability in ["str", "dex"]:
		return {"face": 0, "bonus": 0, "bless": 0, "saved": false}
	var bonus := int(actor.stats[ability + "_save"])
	var face: int = m.dice.roll(20)
	var extra := bless_die(m, actor)
	face = inspire(m, actor, face, face + bonus + extra < dc)
	return {"face": face, "bonus": bonus, "bless": extra, "saved": face + bonus + extra >= dc}


static func check(m: Node, actor: Actor, skill: String, dc: int) -> Dictionary:
	var bonus := Skills.bonus(actor.stats, skill)
	var face: int = m.dice.roll(20)
	face = inspire(m, actor, face, face + bonus < dc)
	return {"face": face, "bonus": bonus, "success": face + bonus >= dc}


static func armor(m: Node, actor: Actor) -> int:
	var value := int(actor.stats["ac"])
	if actor.shield_until > m.tick:
		value += C.SHIELD_AC
	for other: Actor in m.actors.values():
		if other.conc.get("kind", "") == "faith" and actor.id in other.conc["targets"]:
			return value + C.FAITH_AC
	return value


# --- resources -------------------------------------------------------------

## The lowest free slot of at least this circle, or the highest when asked. 0: none.
static func free_slot(actor: Actor, minimum: int, highest: bool) -> int:
	var order := [3, 2, 1] if highest else [1, 2, 3]
	for circle: int in order:
		if circle >= minimum and actor.slots[circle - 1] > 0:
			return circle
	return 0


static func _main_ready(m: Node, actor: Actor) -> String:
	return "" if m.tick >= actor.attack_ready_at else "Действие ещё не восстановилось"


static func _bonus_ready(m: Node, actor: Actor) -> String:
	return "" if m.tick >= actor.bonus_ready_at else "Бонусное действие ещё не восстановилось"


## A spell cast with an action or a bonus action locks further slots for a while.
static func _slot(m: Node, actor: Actor, minimum: int, highest: bool) -> Dictionary:
	if m.tick < actor.slot_lock_until:
		return {"reason": "Ячейку только что тратили"}
	var circle := free_slot(actor, minimum, highest)
	if circle == 0:
		return {"reason": "Нет свободных ячеек"}
	return {"reason": "", "circle": circle}


static func _spend(m: Node, actor: Actor, circle: int) -> void:
	actor.slots[circle - 1] -= 1
	actor.slot_lock_until = m.tick + C.SLOT_LOCK_TICKS
	actor.hidden = 0 # the words give the caster away
	actor.channel_until = 0


# --- health ----------------------------------------------------------------

static func heal(m: Node, target: Actor, amount: int) -> int:
	if target.dead or target.captured or amount <= 0:
		return 0
	var before := maxi(0, target.hp)
	target.hp = mini(target.max_hp, before + amount)
	if before == 0:
		target.dying = false
		target.stable = false
		target.tally = {"successes": 0, "failures": 0}
	return target.hp - before


# --- concentration ---------------------------------------------------------

static func end_concentration(m: Node, caster: Actor, reason: String) -> void:
	if caster.conc.is_empty():
		return
	var kind: String = caster.conc["kind"]
	caster.conc = {}
	m.emit("conc_end", {"actor": caster.id, "spell": kind, "reason": reason})


static func _concentrate(m: Node, caster: Actor, conc: Dictionary) -> void:
	end_concentration(m, caster, "new")
	caster.conc = conc


## Every separate hit on a concentrating caster asks for a Constitution save.
static func concentration_damage(m: Node, caster: Actor, amount: int) -> void:
	if caster.conc.is_empty():
		return
	if caster.hp <= 0 or caster.dead:
		end_concentration(m, caster, "down")
		return
	var dc := mini(30, maxi(10, Rules.half(amount)))
	var roll := save(m, caster, "con", dc)
	m.emit("concentration", {"actor": caster.id, "dc": dc, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "kept": roll["saved"]})
	if not roll["saved"]:
		end_concentration(m, caster, "damage")


static func in_ice(m: Node, actor: Actor) -> bool:
	for caster: Actor in m.actors.values():
		if caster.conc.get("kind", "") != "ice":
			continue
		var zone: Dictionary = caster.conc["zone"]
		var at: Vector2 = m.along(zone["from"], zone["dir"], actor.position)
		if at.x > 0.5 and at.x <= float(zone["length"]) and at.y <= C.ICE_WIDTH / 2 and absf(actor.position.y - float(zone["from"].y)) < 1.2:
			return true
	return false


static func upkeep(m: Node, actor: Actor) -> void:
	if not actor.conc.is_empty() and m.tick >= int(actor.conc["until"]):
		end_concentration(m, actor, "time")
	if actor.surge_swings > 0 and m.tick >= actor.surge_until:
		actor.surge_swings = 0
	actor.slowed = actor.slow_until > m.tick or in_ice(m, actor)


# --- the class buttons -----------------------------------------------------

## Keys 1–3. Returns "" when done, otherwise why nothing happened.
static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	if not actor.is_hero():
		return "Это умения героев"
	if actor.prone and actor.kind == "rogue" and number == 3:
		return "Сначала встаньте"
	match [actor.kind, number]:
		["fighter", 1]:
			return m.shove(actor, target.id if target != null else 0, alt)
		["fighter", 2]:
			return _second_wind(m, actor)
		["fighter", 3]:
			return _surge(m, actor)
		["wizard", 1]:
			return _fireball(m, actor, aim)
		["wizard", 2]:
			return _misty_step(m, actor, aim)
		["wizard", 3]:
			return _ice(m, actor)
		["rogue", 1]:
			return _swap(m, actor)
		["rogue", 2]:
			return _cunning(m, actor, alt)
		["rogue", 3]:
			return _hide(m, actor)
		["priest", 1]:
			return _healing_word(m, actor, target, alt)
		["priest", 2]:
			return _bless(m, actor, target, alt)
		["priest", 3]:
			return _shield_of_faith(m, actor, target)
	return "Такого умения нет"


static func _second_wind(m: Node, actor: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	if actor.winds <= 0:
		return "Второе дыхание кончилось"
	if actor.hp >= actor.max_hp:
		return "Вы и так целы"
	actor.winds -= 1
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	var healed := heal(m, actor, m.dice.roll(10) + 5)
	actor.disengage_until = m.tick + C.TPS # a step back that provokes nobody
	m.emit("heal", {"actor": actor.id, "target": actor.id, "amount": healed, "what": "Второе дыхание"})
	return ""


static func _surge(m: Node, actor: Actor) -> String:
	if actor.surges <= 0:
		return "Всплеск действий уже потрачен"
	actor.surges -= 1
	actor.surge_swings = 2
	actor.surge_until = m.tick + 90
	actor.attack_ready_at = m.tick
	m.emit("surge", {"actor": actor.id})
	return ""


static func _fireball(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 3, false)
	if slot["reason"] != "":
		return slot["reason"]
	if actor.eye().distance_to(aim) > C.FIREBALL_RANGE:
		return "Слишком далеко"
	var center: Vector3 = aim
	var wall: Dictionary = m.ray(actor.eye(), aim)
	if not wall.is_empty(): # it bursts on whatever is in the way
		center = wall["position"]
	center -= (center - actor.eye()).normalized() * 0.15
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.FIREBOLT_INTERVAL
	var total: int = Rules.total(m.dice.rolls(8, 6))
	var caught: Array = []
	for other: Actor in _all(m):
		if other.dead or other.falling_until > 0 or (other.is_hero() and other != actor and not m.friendly_fire):
			continue
		var middle: Vector3 = other.position + Vector3(0, 0.9, 0)
		if center.distance_to(middle) > C.FIREBALL_RADIUS + other.radius:
			continue
		if m.line_clear(center, other.eye()) or m.line_clear(center, other.position + Vector3(0, 0.4, 0)):
			caught.append(other)
	m.emit("fireball", {"actor": actor.id, "from": actor.eye(), "at": center, "total": total, "dc": C.SPELL_DC})
	var victims: Array[Dictionary] = []
	for other: Actor in caught:
		var roll := save(m, other, "dex", C.SPELL_DC)
		var amount: int = Rules.half(total) if roll["saved"] else total
		roll.merge({"actor": other.id, "damage": amount})
		victims.append(roll)
		m.hurt(other, amount, false)
	m.emit("blast", {"total": total, "dc": C.SPELL_DC, "victims": victims, "what": "Огненный шар"})
	m.ignite(center, C.FIREBALL_RADIUS)
	m.alert(center)
	return ""


## A short teleport: it needs a visible, free spot and passes nobody's blade.
static func _misty_step(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 2, false)
	if slot["reason"] != "":
		return slot["reason"]
	var flat := Vector3(aim.x - actor.position.x, 0, aim.z - actor.position.z)
	if flat.length() > C.MISTY_RANGE + 0.25:
		return "Туманный шаг — не дальше 9 м"
	for back: float in [0.0, 0.5, 1.0]:
		var goal := actor.position + flat.limit_length(maxf(0.0, flat.length() - back))
		goal.y = Map.height_at(goal.x, goal.z)
		if absf(goal.y - aim.y) > 1.2 or not Map.walkable(goal.x, goal.z):
			continue
		if not m.line_clear(actor.eye(), goal + Vector3(0, 1.0, 0)) or not m.room_at(actor, goal):
			continue
		_spend(m, actor, slot["circle"])
		actor.bonus_ready_at = m.tick + C.BONUS_TICKS
		m.emit("misty", {"actor": actor.id, "from": actor.position, "to": goal})
		actor.position = goal
		actor.dodge_until = 0
		return ""
	return "Нет видимого свободного места"


static func _ice(m: Node, actor: Actor) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 2, false)
	if slot["reason"] != "":
		return slot["reason"]
	var dir := actor.forward()
	var from := actor.position
	var start := from + Vector3(0, 0.6, 0)
	var length := C.ICE_LENGTH
	var wall: Dictionary = m.ray(start, start + dir * C.ICE_LENGTH)
	if not wall.is_empty():
		length = start.distance_to(wall["position"])
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.FIREBOLT_INTERVAL
	_concentrate(m, actor, {"kind": "ice", "until": m.tick + C.ICE_TICKS, "targets": [], "zone": {"from": from, "dir": dir, "length": length}})
	m.emit("ice", {"actor": actor.id})
	return ""


static func _swap(m: Node, actor: Actor) -> String:
	actor.weapon = "sword" if actor.weapon == "bow" else "bow"
	actor.attack_ready_at = maxi(actor.attack_ready_at, m.tick + C.SWAP_TICKS) # no free extra attack
	m.emit("swap", {"actor": actor.id, "weapon": actor.weapon})
	return ""


static func _cunning(m: Node, actor: Actor, dash: bool) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	if dash:
		actor.dash_until = m.tick + C.CUNNING_TICKS
	else:
		actor.disengage_until = m.tick + C.CUNNING_TICKS
	m.emit("cunning", {"actor": actor.id, "dash": dash})
	return ""


static func seen_by_foe(m: Node, actor: Actor) -> bool:
	for other: Actor in m.actors.values():
		if other.is_hero() or not other.can_act():
			continue
		if m.line_clear(other.eye(), actor.eye()) or m.line_clear(other.eye(), actor.position + Vector3(0, 0.8, 0)):
			return true
	return false


static func _hide(m: Node, actor: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	if actor.hidden > 0:
		return "Вы уже скрыты"
	if seen_by_foe(m, actor):
		return "Вас видят: уйдите за полное укрытие"
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	var roll := check(m, actor, "stealth", C.HIDE_DC)
	if roll["success"]:
		actor.hidden = roll["face"] + roll["bonus"]
		actor.hide_serial += 1
	m.emit("hide", {"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.HIDE_DC, "success": roll["success"]})
	return ""


static func _healing_word(m: Node, actor: Actor, target: Actor, highest: bool) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and target.is_hero() else actor
	if ally.dead or ally.falling_until > 0:
		return "Эту цель уже не вылечить"
	if actor.eye().distance_to(ally.eye()) > C.HEAL_RANGE or not (ally == actor or m.line_clear(actor.eye(), ally.eye()) or m.line_clear(actor.eye(), ally.position + Vector3(0, 0.3, 0))):
		return "Союзника не видно или он дальше 18 м"
	if ally.hp >= ally.max_hp:
		return "%s и так цел" % ally.stats["name"]
	var slot := _slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	_spend(m, actor, slot["circle"])
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	var circle: int = slot["circle"]
	var healed := heal(m, ally, Rules.total(m.dice.rolls(2 * circle, 4)) + 4)
	m.emit("heal", {"actor": actor.id, "target": ally.id, "amount": healed, "what": "Лечащее слово %s" % ["I", "II", "III"][circle - 1]})
	return ""


## The aimed ally first, then the priest, then whoever stands nearest.
static func _bless(m: Node, actor: Actor, target: Actor, highest: bool) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	var near: Array = _all(m).filter(func(other: Actor) -> bool:
		return other.is_hero() and not other.dead and other != actor and other != target \
			and actor.eye().distance_to(other.eye()) <= C.BLESS_RANGE and m.line_clear(actor.eye(), other.eye()))
	near.sort_custom(func(a: Actor, b: Actor) -> bool: return actor.position.distance_squared_to(a.position) < actor.position.distance_squared_to(b.position))
	var chosen: Array = []
	if target != null and target.is_hero() and target != actor and not target.dead and actor.eye().distance_to(target.eye()) <= C.BLESS_RANGE:
		chosen.append(target)
	chosen.append(actor)
	chosen.append_array(near)
	chosen = chosen.slice(0, 2 + slot["circle"])
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.PRIEST_INTERVAL
	var ids: Array = chosen.map(func(other: Actor) -> int: return other.id)
	_concentrate(m, actor, {"kind": "bless", "until": m.tick + C.BLESS_TICKS, "targets": ids})
	m.emit("bless", {"actor": actor.id, "targets": ids})
	return ""


static func _shield_of_faith(m: Node, actor: Actor, target: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and target.is_hero() and not target.dead else actor
	if actor.eye().distance_to(ally.eye()) > C.HEAL_RANGE or not (ally == actor or m.line_clear(actor.eye(), ally.eye())):
		return "Союзника не видно или он дальше 18 м"
	var slot := _slot(m, actor, 1, false)
	if slot["reason"] != "":
		return slot["reason"]
	_spend(m, actor, slot["circle"])
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	_concentrate(m, actor, {"kind": "faith", "until": m.tick + C.FAITH_TICKS, "targets": [ally.id]})
	m.emit("faith", {"actor": actor.id, "target": ally.id})
	return ""


## E next to a dying companion: Medicine DC 10 stops the death saves.
static func dying_beside(m: Node, actor: Actor) -> Actor:
	var best: Actor = null
	for other: Actor in _all(m):
		if other != actor and other.is_hero() and other.dying and actor.flat_distance(other.position) <= C.REACH and absf(actor.position.y - other.position.y) < 1.2:
			if best == null or actor.flat_distance(other.position) < actor.flat_distance(best.position):
				best = other
	return best


static func first_aid(m: Node, actor: Actor, ally: Actor) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	actor.attack_ready_at = m.tick + C.SWORD_INTERVAL
	actor.hidden = 0
	var roll := check(m, actor, "medicine", C.AID_DC)
	m.emit("check", {"actor": actor.id, "skill": Skills.title("medicine"), "face": roll["face"], "bonus": roll["bonus"], "dc": C.AID_DC, "success": roll["success"]})
	if roll["success"]:
		ally.dying = false
		ally.stable = true
		ally.tally = {"successes": 0, "failures": 0}
		m.emit("stabilised", {"actor": ally.id, "by": actor.id})
	return ""


static func _all(m: Node) -> Array:
	var ids: Array = m.actors.keys()
	ids.sort()
	return ids.map(func(id: int) -> Actor: return m.actors[id])


# --- reactions -------------------------------------------------------------

static func can_react(m: Node, actor: Actor) -> bool:
	return actor.can_act() and m.tick >= actor.reaction_ready_at and actor.react != "off"


static func use_reaction(m: Node, actor: Actor, what: String, target: int = 0) -> void:
	actor.reaction_ready_at = m.tick + C.REACTION_TICKS
	m.emit("reaction", {"actor": actor.id, "what": what, "target": target})


## A fighter beside the victim gives the foe's roll disadvantage.
static func protect(m: Node, source: Actor, target: Actor) -> bool:
	for other: Actor in _all(m):
		if other == target or other.kind != "fighter" or not can_react(m, other) or other.react == "attack":
			continue
		if other.flat_distance(target.position) <= C.REACH and absf(other.position.y - target.position.y) < 1.2 and m.line_clear(other.eye(), source.eye()):
			use_reaction(m, other, "прикрывает щитом", target.id)
			return true
	return false


## Shield answers a blow that lands: by default only when +5 AC turns it aside.
static func shield(m: Node, target: Actor, face: int, total: int, ac: int) -> bool:
	if target.kind != "wizard" or not can_react(m, target) or target.shield_until > m.tick:
		return false
	var circle := free_slot(target, 1, false)
	if circle == 0 or (target.react == "save" and (face == 20 or total >= ac + C.SHIELD_AC)):
		return false
	target.slots[circle - 1] -= 1 # another creature's event: the slot lock does not apply
	target.shield_until = m.tick + C.SHIELD_TICKS
	target.hidden = 0
	use_reaction(m, target, "накрывается «Щитом»")
	return true


static func dodges(m: Node, source: Actor, target: Actor) -> bool:
	if target.kind != "rogue" or not can_react(m, target) or target.react == "attack":
		return false
	if not m.line_clear(target.eye(), source.eye()):
		return false
	use_reaction(m, target, "уклоняется")
	return true


## Whether this creature would strike at someone walking out of its reach.
static func guards_reach(m: Node, actor: Actor) -> bool:
	if not actor.can_act() or actor.prone or m.tick < actor.reaction_ready_at:
		return false
	match actor.kind:
		"fighter":
			return actor.react in ["all", "attack"]
		"rogue":
			return actor.react in ["all", "attack"] and actor.weapon == "sword"
		"priest":
			return actor.react == "on"
		"guard", "keeper":
			return m.guard_attacks
	return false
