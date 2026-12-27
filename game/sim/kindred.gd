extends RefCounted
## What a species does in play: its gifts, its luck and its stubbornness. Which species has
## what is written in core/kin.gd. A druid in a beast's skin has a beast's body and none of
## this (SRD 5.2.1, page 42). Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Kin := preload("res://core/kin.gd")
const Map := preload("res://core/map.gd")
const Rules := preload("res://core/rules.gd")
const Cover := preload("res://core/cover.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Shots := preload("res://sim/shots.gd")
const Flight := preload("res://sim/flight.gd")
const Ailments := preload("res://sim/ailments.gd")
const Charge := preload("res://sim/charge.gd")
const Bard := preload("res://sim/bard.gd")
const Ranger := preload("res://sim/ranger.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Warlock := preload("res://sim/warlock.gd")
const Way := preload("res://sim/way.gd")

## These gifts are made without a word and do not give away whoever hides.
const QUIET := ["hide", "toy", "stone_sense", "rush"]
const BLADES := ["slashing", "piercing", "bludgeoning"]
const BLOW := {"fighter": C.SWORD_INTERVAL, "wizard": C.FIREBOLT_INTERVAL, "rogue": C.ROGUE_INTERVAL, "priest": C.PRIEST_INTERVAL, "barbarian": C.AXE_INTERVAL,
	"bard": C.BARD_INTERVAL, "druid": C.DRUID_INTERVAL, "monk": C.MONK_INTERVAL, "paladin": C.SWORD_INTERVAL, "ranger": C.RANGER_INTERVAL,
	"sorcerer": C.SORCERER_INTERVAL, "warlock": C.WARLOCK_INTERVAL}


## The species as it counts right now.
static func of(actor: Actor) -> String:
	return actor.kin if actor.form == "" else ""


static func _line(actor: Actor, line: String) -> bool:
	return actor.form == "" and actor.line == line


static func left(actor: Actor, gift: String) -> int:
	return int(Kin.GIFTS[gift]["times"]) - int(actor.kin_used.get(Kin.pool(gift), 0))


static func _count(actor: Actor, gift: String) -> void:
	actor.kin_used[Kin.pool(gift)] = int(actor.kin_used.get(Kin.pool(gift), 0)) + 1


## One blow of the class in ticks, or a whole action, which for some is two blows.
static func pace(actor: Actor, whole := true) -> int:
	return int(BLOW[actor.kind]) * (2 if whole and actor.kind in C.TWICE else 1)


# --- the key ------------------------------------------------------------------------

static func use(m: Node, actor: Actor, gift: String, target: Actor, aim: Vector3) -> String:
	if gift not in Kin.gifts(actor.kin, actor.line):
		return "У вашего вида такого дара нет"
	if actor.form != "":
		return "В чужой шкуре дары вида спят"
	var entry: Dictionary = Kin.GIFTS[gift]
	if entry.get("ready", false):
		return _ready(actor, gift)
	if gift == "large" and actor.large_until > m.tick: # one may shrink back at any time
		return shrink(m, actor)
	var reason := ""
	match entry["cost"]:
		"bonus":
			reason = Tempo.bonus_refusal(m, actor)
		"action":
			reason = Tempo.spell_refusal(m, actor) if entry.get("magic", false) else Tempo.main_refusal(m, actor)
		"attack":
			reason = Tempo.blow_refusal(m, actor)
	if reason != "":
		return reason
	var times: int = entry["times"]
	var free := times == 0 or left(actor, gift) > 0
	if not free and not entry.has("circle"):
		return "Дар исчерпан: его вернёт %s отдых" % ("короткий" if entry.has("brief") else "долгий")
	# The first casting is free; after it the same spell takes a slot like any other. The
	# shared casting code below pays through "lent" when the casting is free.
	if entry.has("circle"):
		if free:
			actor.lent = entry["circle"]
		else:
			var slot: Dictionary = m.Powers._slot(m, actor, entry["circle"], false)
			if slot["reason"] != "":
				return "Дар уже использован, а %s" % str(slot["reason"]).to_lower()
	var before := Tempo.stamp(actor)
	reason = _do(m, actor, gift, target, aim)
	actor.lent = 0
	if reason != "":
		return reason
	if times > 0 and free:
		_count(actor, gift)
	# A spell shared with the classes has already paid for itself. The old way pays again, by the pace of the class.
	var paid := Tempo.by_turns(m, actor) and not Tempo.idle_since(actor, before)
	match "" if paid else str(entry["cost"]):
		"bonus":
			Tempo.spend_bonus(m, actor)
		"action":
			Tempo.spend_main(m, actor, pace(actor))
		"attack":
			Tempo.spend_blow(m, actor, pace(actor, false))
	actor.channel_until = 0
	if gift not in QUIET:
		actor.hidden = 0
	return ""


static func _ready(actor: Actor, gift: String) -> String:
	if not actor.kin_ready and left(actor, gift) <= 0 and not (Kin.GIFTS[gift].has("circle") and actor.slots.any(func(count: int) -> bool: return count > 0)):
		return "Дар исчерпан: его вернёт долгий отдых"
	actor.kin_ready = not actor.kin_ready
	return ""


static func _do(m: Node, actor: Actor, gift: String, target: Actor, aim: Vector3) -> String:
	match gift:
		"step":
			return m.Powers._misty_step(m, actor, aim)
		"jaunt":
			return _jaunt(m, actor, aim)
		"stride":
			return Ranger._stride(m, actor, target)
		"trackless":
			return Ranger._trackless(m, actor)
		"darkness":
			return Warlock._darkness(m, actor, aim)
		"hold":
			return Warlock._hold(m, actor, target)
		"faerie":
			return _faerie(m, actor, aim)
		"stone_sense":
			return _stone_sense(m, actor)
		"illusion":
			return _illusion(m, actor, aim)
		"toy":
			return _toy(m, actor)
		"large":
			return _grow(m, actor)
		"hide":
			return m.Powers._hide(m, actor, true)
		"rush":
			var hindered: String = m.Roll.hinders_hurry(m, actor)
			if hindered != "":
				return hindered
			m.Roll.hurry(m, actor)
			actor.temp_hp = maxi(actor.temp_hp, Kin.PB)
			m.emit("rush", {"actor": actor.id, "amount": Kin.PB})
			return ""
		"vigor":
			var amount: int = Rules.total(m.dice.rolls(2, 4)) + 4
			if actor.temp_hp >= amount:
				return "Прежние временные HP не хуже"
			_pay(m, actor, gift)
			actor.temp_hp = amount
			m.emit("bolster", {"actor": actor.id, "amount": amount})
			return ""
		"fire_bolt", "spray", "sickness", "touch":
			return _shoot(m, actor, target, aim, gift) if gift == "touch" or not Way.by_hand(m, actor) else _point(m, actor, aim, gift)
		"enfeeble":
			return _enfeeble(m, actor, target)
		"cone", "line":
			return _breathe(m, actor, gift)
	return "Такого дара нет"


## A spell cast by the code of this file: the slot goes unless the casting is free.
static func _pay(m: Node, actor: Actor, gift: String) -> void:
	m.Powers._spend(m, actor, m.Powers._slot(m, actor, Kin.GIFTS[gift]["circle"], false)["circle"])


# --- magic -------------------------------------------------------------------------------

## A bolt, a spray, a ray or a touch: a spell attack with the best of the three minds.
static func _shoot(m: Node, actor: Actor, target: Actor, aim: Vector3, gift: String) -> String:
	var reach: float = Kin.DARTS[gift]["far"]
	var ranged := gift != "touch"
	var things: bool = Kin.DARTS[gift]["harm"] == "fire"
	var rope: bool = things and target == null and m.cargo == "intact" and aim.distance_to(C.ROPE_POINT) < 0.35
	var brace := ""
	if things and target == null:
		for id: String in Map.BRACES:
			if aim.distance_to(Map.BRACES[id]["point"]) < 0.35:
				brace = id
	if target == null and not rope and brace == "" and not things:
		return "Наведите на врага"
	if target != null:
		var reason := Warlock._foe(m, actor, target, reach if ranged else 99.0)
		if reason != "" and reason != "Преграда на пути":
			return reason
		if not ranged and not Reach.within(actor.position, target.position, target.radius):
			return "Нужно коснуться: подойдите вплотную"
	var mark := Shots.mark(target, rope, brace, aim)
	if ranged and Shots.distance(m, actor, mark) > reach:
		return "Слишком далеко: до %d м" % reach
	if gift == "sickness":
		_pay(m, actor, "sickness")
	var shot := _dart(actor, gift)
	shot.past_walls = true
	if Shots.loose(m, actor, mark, shot):
		_sting(m, actor, target, gift)
	return ""


## The same where the player's hand decides: the bolt of fire costs nothing and may be let go at anything,
## the poisons are kept until somebody is there.
static func _point(m: Node, actor: Actor, aim: Vector3, gift: String) -> String:
	var shot := _dart(actor, gift)
	var mark := Flight.aimed(m, actor, shot, aim)
	var reason := Flight.refuses(actor, mark, shot)
	if reason != "":
		return reason
	if gift == "sickness":
		_pay(m, actor, "sickness")
	if Shots.loose(m, actor, mark, shot):
		_sting(m, actor, mark["passes"], gift)
	actor.hidden = 0
	return ""


static func _dart(actor: Actor, gift: String) -> Shots.Shot:
	var facts: Dictionary = Kin.DARTS[gift]
	var ranged := gift != "touch"
	var shot := Shots.Shot.new("dart" if ranged else "", Kin.GIFTS[gift]["name"], [facts["dice"][0], facts["dice"][1], 0], {"type": facts["harm"], "to_hit": skill(actor)})
	shot.told = {"element": facts["harm"]}
	shot.arm = gift
	shot.ranged = ranged
	shot.far = facts["far"]
	shot.things = facts["harm"] == "fire"
	shot.keeps = not shot.things
	return shot


## What the gifts of this hero would send flying: the gift -> the shot.
static func darts(actor: Actor) -> Dictionary:
	var out := {}
	for gift: String in Kin.gifts(actor.kin, actor.line):
		if Kin.DARTS.has(gift) and gift != "touch":
			out[gift] = _dart(actor, gift)
	return out


## What follows a hit.
static func _sting(m: Node, actor: Actor, target: Actor, gift: String) -> void:
	if not target.in_fight():
		return
	if gift == "sickness":
		Ailments.afflict(m, target, "poisoned", actor.id, C.ROUND)
	elif gift == "touch":
		target.chilled_until = m.tick + C.ROUND
		m.emit("chilled", {"actor": target.id})


## Faerie Fire: a square of six metres. Whoever does not leap aside glows and is easier to
## hit; nobody can be unseen in that light.
static func _faerie(m: Node, actor: Actor, aim: Vector3) -> String:
	if actor.eye().distance_to(aim) > C.HOLD_RANGE:
		return "Слишком далеко: до %d м" % C.HOLD_RANGE
	var center := Bard.middle(m.ray(actor.eye(), aim), aim)
	var dir := actor.forward()
	_pay(m, actor, "faerie")
	var dc := Kin.dc(actor.stats["abilities"])
	m.Powers._concentrate(m, actor, {"kind": "faerie", "until": m.tick + C.HOLD_TICKS, "targets": []})
	var victims: Array[Dictionary] = []
	for other: Actor in m.Powers._all(m):
		if not other.in_fight() or other.gone() or m.Zone.missed(m, other, null) \
				or not Bard.in_square(center, dir, other.position, 6.0) or not m.line_clear(center + Vector3(0, 0.6, 0), other.eye()):
			continue
		var roll: Dictionary = m.Zone.caught(m, other, "dex", dc)
		roll["actor"] = other.id
		victims.append(roll)
		if not roll["saved"]:
			actor.conc["targets"].append(other.id)
	m.emit("faerie", {"actor": actor.id, "at": center, "dir": dir, "dc": dc, "victims": victims})
	if actor.conc["targets"].is_empty():
		m.Powers.end_concentration(m, actor, "nobody")
	return ""


static func outlined(m: Node, target: Actor) -> bool:
	return _under(m, target, "faerie")


static func enfeebled(m: Node, target: Actor) -> bool:
	return _under(m, target, "enfeeble")


static func _under(m: Node, target: Actor, spell: String) -> bool:
	return m.actors.values().any(func(other: Actor) -> bool: return other.conc.get("kind", "") == spell and target.id in other.conc["targets"])


## Ray of Enfeeblement: the strength runs out of an arm for as long as it cannot be shaken off.
static func _enfeeble(m: Node, actor: Actor, target: Actor) -> String:
	var reason := Warlock._foe(m, actor, target, C.HOLD_RANGE)
	if reason != "":
		return reason
	_pay(m, actor, "enfeeble")
	var dc := Kin.dc(actor.stats["abilities"])
	var roll: Dictionary = m.Powers.save(m, target, "con", dc)
	m.emit("dart", {"actor": actor.id, "from": actor.eye(), "to": target.eye(), "element": "necrotic"})
	m.emit("enfeeble", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": dc, "saved": roll["saved"]})
	if roll["saved"]:
		target.sapped_until = m.tick + C.ROUND
	else:
		m.Powers._concentrate(m, actor, {"kind": "enfeeble", "until": m.tick + C.HOLD_TICKS, "targets": [target.id], "next": m.tick + C.ROUND, "dc": dc})
	return ""


# --- the breath of a dragon --------------------------------------------------------------

static func _breathe(m: Node, actor: Actor, shape: String) -> String:
	var element: String = Kin.BREATHS[actor.line]
	var tip := Sorcerer.mouth(actor.position, actor.tall)
	var dir := actor.forward()
	var dc := Kin.dc(actor.stats["abilities"], true)
	var total: int = Rules.total(m.dice.rolls(2, 10))
	Ailments.broke_cover(m, actor)
	m.emit("exhale", {"actor": actor.id, "element": element, "from": tip, "dir": dir, "shape": shape})
	var victims: Array[Dictionary] = []
	for other: Actor in caught(m, actor, shape):
		var roll: Dictionary = m.Zone.caught(m, other, "dex", dc, Cover.behind(m.get_world_3d().direct_space_state, tip, other.position, other.tall / 1.8))
		var amount: int = m.Powers.soak(m, other, Rules.half(total) if roll["saved"] else total, element)
		roll.merge({"actor": other.id, "damage": amount})
		victims.append(roll)
		m.hurt(other, amount, false, actor)
	m.emit("blast", {"total": total, "dc": dc, "victims": victims, "what": "Дыхание дракона", "element": element})
	if element == "fire" and reaches(tip, dir, shape, C.ROPE_POINT, 0.0):
		m.ignite(tip, C.KIN_LINE)
	return ""


## Whether a point lies in the breath: a cone of 4.5 m or a stripe 9 m long and 1.5 m wide.
static func reaches(tip: Vector3, dir: Vector3, shape: String, point: Vector3, radius: float) -> bool:
	if shape == "cone":
		return Sorcery.in_cone(tip, dir, C.BREATH_LENGTH, point, radius)
	var to := point - tip
	var along := to.dot(dir)
	return along > 0.0 and along <= C.KIN_LINE + radius and (to - dir * along).length() <= C.KIN_LINE_HALF + radius


static func caught(m: Node, actor: Actor, shape: String) -> Array[Actor]:
	var out: Array[Actor] = []
	var tip := Sorcerer.mouth(actor.position, actor.tall)
	for other: Actor in m.Powers._all(m):
		if other == actor or other.dead or other.captured or other.gone() or m.Zone.missed(m, other, actor):
			continue
		if reaches(tip, actor.forward(), shape, other.at_height(1.0), other.radius) and (m.line_clear(tip, other.eye()) or m.line_clear(tip, other.at_height(0.5))):
			out.append(other)
	return out


## What is left of a damage roll of somebody under the Ray of Enfeeblement.
static func weaken(m: Node, source: Actor, total: int) -> int:
	return maxi(0, total - m.dice.roll(8)) if total > 0 and enfeebled(m, source) else total


## To hit with a spell of the blood.
static func skill(actor: Actor) -> int:
	return Kin.PB + Kin.wits(actor.stats["abilities"])


# --- the body -----------------------------------------------------------------------------

## A giant's leap through the clouds: nine metres to a place in sight.
static func _jaunt(m: Node, actor: Actor, aim: Vector3) -> String:
	var place := Landing.find(m.get_world_3d().direct_space_state, actor.position, actor.radius, [actor.get_rid()], aim, false, actor.eyes, actor.tall)
	if place.has("reason"):
		return str(place["reason"]).replace("Туманный шаг", "Облачный прыжок")
	var reason := Landing.forbids(actor.position, place["goal"], actor.fears, actor.has("blinded"))
	if reason != "":
		return reason
	m.emit("misty", {"actor": actor.id, "from": actor.position, "to": place["goal"], "what": "Облачный прыжок"})
	actor.position = place["goal"]
	actor.dodge_until = 0
	return ""


## Large Form needs the room for a body a third taller and half as wide again.
static func _grow(m: Node, actor: Actor) -> String:
	var reason: String = m.Pets.Table.reins(actor.mount, "large")
	if reason != "":
		return reason
	if not room_to_grow(m, actor):
		return "Здесь не вырасти: мало места"
	grow(m, actor, m.tick + C.KIN_LARGE_TICKS)
	return ""


static func room_to_grow(m: Node, actor: Actor) -> bool:
	var after := Kin.body(actor.kin, true)
	return Landing.room(m.get_world_3d().direct_space_state, actor.position, after["radius"], [actor.get_rid()], C.LAYER_WORLD | C.LAYER_ACTOR, after["height"])


static func grow(m: Node, actor: Actor, until: int) -> void:
	actor.large_until = until
	actor.measure()
	m.emit("grow", {"actor": actor.id, "large": true})


static func shrink(m: Node, actor: Actor) -> String:
	actor.large_until = 0
	actor.measure()
	m.emit("grow", {"actor": actor.id, "large": false})
	return ""


static func _stone_sense(m: Node, actor: Actor) -> String:
	if actor.tremor_until > m.tick:
		return "Вы уже слушаете камень"
	if not Map.stone(actor.position.x, actor.position.z):
		return "Под ногами доски: встаньте на камень"
	actor.tremor_until = m.tick + C.KIN_TREMOR_TICKS
	m.emit("tremor", {"actor": actor.id})
	return ""


## Everybody whose steps the stone carries to a listening dwarf, walls or not.
static func felt(m: Node, actor: Actor) -> Array:
	var out: Array = []
	if actor.tremor_until <= m.tick or actor.form != "" or not Map.stone(actor.position.x, actor.position.z):
		return out
	for other: Actor in m.actors.values():
		if other.is_foe() and other.in_fight() and not other.gone() and Map.stone(other.position.x, other.position.z) and other.position.distance_to(actor.position) <= C.KIN_TREMOR_RANGE:
			out.append([other.id, "steps"])
	return out


# --- small tricks of the gnomes -----------------------------------------------------------

## Minor Illusion, a sound: whoever sees no hero comes to look, and coming close finds nothing.
static func _illusion(m: Node, actor: Actor, aim: Vector3) -> String:
	if actor.eye().distance_to(aim) > C.KIN_SOUND_RANGE:
		return "Слишком далеко: до %d м" % C.KIN_SOUND_RANGE
	var at := Bard.middle(m.ray(actor.eye(), aim), aim)
	at.y = Map.height_at(at.x, at.z)
	if not Map.walkable(at.x, at.z):
		return "Там никто не услышит: выберите место на земле"
	actor.mirage = {"at": at, "until": m.tick + C.KIN_SOUND_TICKS, "wise": []}
	m.emit("sound", {"actor": actor.id, "at": at, "what": "illusion", "heard": lure(m, at)})
	return ""


## Three clockwork boxes. The key sets one down, and beside one that stands winds it up.
static func _toy(m: Node, actor: Actor) -> String:
	var near := toy_beside(m, actor)
	if near != -1:
		return wind(m, actor, near)
	if m.toys.filter(func(toy: Dictionary) -> bool: return toy["by"] == actor.id).size() >= C.KIN_TOYS:
		return "Все три шкатулки уже стоят: подойдите к любой, чтобы завести"
	var at: Vector3 = actor.position + actor.forward() * 0.5
	at.y = Map.height_at(at.x, at.z)
	if not Map.walkable(at.x, at.z) or absf(at.y - actor.position.y) > 0.4:
		at = actor.position
	m.toys.append({"at": at, "by": actor.id})
	m.emit("toy", {"actor": actor.id, "at": at})
	return ""


static func toy_beside(m: Node, actor: Actor) -> int:
	for i: int in m.toys.size():
		if (m.toys[i]["at"] as Vector3).distance_to(actor.position) <= C.REACH:
			return i
	return -1


## Anybody may wind it: a bonus action and a touch.
static func wind(m: Node, actor: Actor, index: int) -> String:
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	Tempo.spend_bonus(m, actor)
	var at: Vector3 = m.toys[index]["at"]
	m.emit("sound", {"actor": actor.id, "at": at, "what": "toy", "heard": lure(m, at)})
	return ""


## Calls the foes that have nobody in sight to a place. Returns how many of them go.
static func lure(m: Node, at: Vector3, wise: Array = []) -> int:
	var count := 0
	for id: int in m.brains:
		var foe: Actor = m.actors[id]
		if id == m.gm_body or id in wise or not foe.can_act() or foe.has("deafened") or m.brains[id].target_id != 0 or foe.position.distance_to(at) > C.KIN_HEARD:
			continue
		m.brains[id].last_seen = at
		m.brains[id].search_until = m.tick + 6 * C.TPS
		count += 1
	return count


# --- by itself ----------------------------------------------------------------------------

## A blow of the giants for a hit with any attack roll: {"faces", "type", "line"} or nothing.
static func extra(m: Node, source: Actor, target: Actor, critical: bool) -> Dictionary:
	if of(source) != "goliath" or not source.kin_ready or source.line not in ["fire", "frost", "hill"] or source.line == "hill" and not Charge.falls(m, source, target):
		return {}
	var gift: String = Kin.gifts("goliath", source.line)[0]
	if left(source, gift) <= 0:
		return {}
	_count(source, gift)
	source.kin_ready = left(source, gift) > 0
	match source.line:
		"fire":
			return {"faces": m.dice.rolls(2 if critical else 1, 10), "type": "fire", "line": "fire"}
		"frost":
			return {"faces": m.dice.rolls(2 if critical else 1, 6), "type": "cold", "line": "frost"}
	return {"faces": [], "type": "", "line": "hill"}


static func after_hit(m: Node, target: Actor, line: String) -> void:
	if not target.in_fight():
		return
	if line == "frost":
		target.lamed_until = m.tick + C.ROUND
	elif line == "hill":
		target.fall_out()
		target.stands_at = 0


## Savage Attacker: once a round the dice of a weapon are thrown twice.
static func savage(m: Node, source: Actor, type: String, spell: bool) -> bool:
	if of(source) != "human" or source.line != "savage" or spell or m.tick < source.savage_at or type not in BLADES or (source.kind == "monk" and type != "piercing"):
		return false # a monk's fists are no weapon, the daggers are
	source.savage_at = m.tick + C.ROUND
	return true


## Stone's Endurance: less of any wound, as a reaction. Small wounds are let through, unless the player has asked for it.
static func endure(m: Node, target: Actor, amount: int) -> int:
	if not may_endure(m, target) or amount < C.KIN_ENDURE_FROM and not m.Answers.pressed(m, target, "endure") or not m.Reactions.agrees(m, target, "endure"):
		return amount
	_count(target, "endure")
	target.kin_ready = left(target, "endure") > 0
	m.Reactions.spend(m, target, "терпит, как камень")
	var held: int = mini(amount, m.dice.roll(12) + int(Kin.Skills.modifier(int(target.stats["abilities"]["con"]))))
	m.emit("endure", {"actor": target.id, "held": held, "left": amount - held})
	return amount - held


static func may_endure(m: Node, target: Actor) -> bool:
	return _line(target, "stone") and target.kin_ready and left(target, "endure") > 0 and target.hp > 0 and m.Reactions.ready(m, target)


## Storm's Thunder and the Hellish Rebuke of the infernal: whoever hurt them pays for it.
static func answer(m: Node, actor: Actor, source: Actor) -> void:
	var gift: String = {"storm": "thunder", "infernal": "retort"}.get(actor.line if actor.form == "" else "", "")
	if gift == "" or not actor.kin_ready or not source.is_foe() or not source.in_fight() or not m.Reactions.ready(m, actor):
		return
	if Ailments.charmed_by(actor, source) or not Ailments.sees(actor, source) or actor.eye().distance_to(source.eye()) > C.REBUKE_RANGE or not m.line_clear(actor.eye(), source.eye()):
		return
	var own := left(actor, gift) > 0
	var circle: int = m.Powers.free_slot(actor, 1, false) if gift == "retort" and not own else 0
	if not own and circle == 0 or not m.Reactions.agrees(m, actor, "kin_answer", true, {"source": source.id}):
		return
	if own:
		_count(actor, gift)
	else:
		actor.slots[circle - 1] -= 1 # in another's turn, like the Shield
	actor.kin_ready = left(actor, gift) > 0
	actor.hidden = 0
	if gift == "thunder":
		m.Reactions.spend(m, actor, "отвечает громом", source.id)
		var loud: int = m.Powers.soak(m, source, m.dice.roll(8), "thunder")
		m.emit("thunderclap", {"actor": actor.id, "target": source.id, "damage": loud})
		m.hurt(source, loud, false, actor)
		return
	m.Reactions.spend(m, actor, "возвращает боль пламенем", source.id)
	var total: int = Rules.total(m.dice.rolls(maxi(2, circle + 1), 10))
	var dc := Kin.dc(actor.stats["abilities"])
	var roll: Dictionary = m.Powers.save(m, source, "dex", dc)
	var amount: int = m.Powers.soak(m, source, Rules.half(total) if roll["saved"] else total, "fire")
	roll.merge({"actor": source.id, "damage": amount})
	m.emit("rebuke", {"actor": actor.id, "target": source.id})
	m.emit("blast", {"total": total, "dc": dc, "victims": [roll], "what": "Адское возмездие", "element": "fire"})
	m.hurt(source, amount, false, actor)


## Relentless Endurance: an orc who would fall stays at one hit point, once a day.
static func relentless(m: Node, target: Actor) -> bool:
	if of(target) != "orc" or target.kin_used.get("relentless", 0) > 0:
		return false
	target.kin_used["relentless"] = 1
	m.emit("relentless", {"actor": target.id})
	return true


## One d20 or two, with the luck of a halfling: a die that shows 1 is thrown once more.
static func d20(m: Node, actor: Actor, advantage: bool, disadvantage: bool) -> int:
	if of(actor) != "halfling":
		return Rules.d20(m.dice, advantage, disadvantage)
	var faces: Array[int] = [m.dice.roll(20)]
	if advantage != disadvantage:
		faces.append(m.dice.roll(20))
	var bad := faces.find(1)
	if bad != -1:
		faces[bad] = m.dice.roll(20)
		m.emit("luck", {"actor": actor.id, "face": faces[bad]})
	return faces[0] if faces.size() == 1 else (maxi(faces[0], faces[1]) if advantage else mini(faces[0], faces[1]))


## Naturally Stealthy: somebody bigger in between is cover enough to hide behind.
static func behind_somebody(m: Node, viewer: Actor, actor: Actor) -> bool:
	if of(actor) != "halfling":
		return false
	var bodies: Array = []
	for other: Actor in m.actors.values():
		if other != viewer and other != actor and other.in_fight() and not other.prone and not Kin.small(of(other)) and other.kind not in ["hound", "familiar"] and other.form in ["", "bear"]:
			bodies.append([other.position, other.radius, other.tall])
	return Cover.between(viewer.eye(), actor.eye(), bodies) and Cover.between(viewer.eye(), actor.at_height(0.8), bodies)


static func upkeep(m: Node, actor: Actor) -> void:
	if actor.large_until > 0 and m.tick >= actor.large_until:
		shrink(m, actor)
	match actor.conc.get("kind", ""):
		"faerie":
			actor.conc["targets"] = actor.conc["targets"].filter(func(id: int) -> bool: return m.actors.has(id) and m.actors[id].in_fight())
			for id: int in actor.conc["targets"]:
				m.actors[id].lit_until = maxi(m.actors[id].lit_until, m.tick + 2)
			if actor.conc["targets"].is_empty():
				m.Powers.end_concentration(m, actor, "nobody")
		"enfeeble":
			var target: Actor = m.actors.get(actor.conc["targets"][0])
			if target == null or not target.in_fight():
				m.Powers.end_concentration(m, actor, "nobody")
			elif m.tick >= int(actor.conc["next"]):
				actor.conc["next"] = m.tick + C.ROUND
				if m.Powers.save(m, target, "con", int(actor.conc["dc"]))["saved"]:
					m.Powers.end_concentration(m, actor, "nobody")
	if not actor.mirage.is_empty():
		if m.tick >= int(actor.mirage["until"]):
			actor.mirage = {}
		elif m.tick % C.TPS == 0:
			var at: Vector3 = actor.mirage["at"]
			for id: int in m.brains: # close enough to touch it: there is nobody here
				if id not in actor.mirage["wise"] and m.actors[id].position.distance_to(at) < 1.8:
					actor.mirage["wise"].append(id)
					if m.brains[id].last_seen == at:
						m.brains[id].search_until = m.tick
			lure(m, at, actor.mirage["wise"])


## Everything of a species that a long rest brings back.
static func refresh(actor: Actor) -> void:
	actor.kin_used = {}
	if actor.kin == "human":
		actor.inspiration = true
