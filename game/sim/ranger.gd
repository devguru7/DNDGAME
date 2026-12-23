extends RefCounted
## The ranger, a Hunter: a mark that goes from prey to prey, a long bow and two light
## blades, vines, thorns, silence for the whole party, tracks, and a hound to send.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Map := preload("res://core/map.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Bard := preload("res://sim/bard.gd")
const Druid := preload("res://sim/druid.gd")

const STEPS := { # what the ground tells about each of them
	"guard": "тяжёлые подкованные сапоги, цепь волочится по камню — страж",
	"lookout": "лёгкий шаг, часто останавливался и привставал на носки — стрелок",
	"keeper": "огромные мокрые следы и борозда от якоря — смотритель",
}


static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	match [number, alt]:
		[1, false]:
			return _mark(m, actor, target)
		[1, true]:
			return _choose_prey(actor)
		[2, false]:
			return _ready_snare(actor)
		[2, true]:
			return _stride(m, actor, target)
		[3, false]:
			return _thorns(m, actor, aim)
		[3, true]:
			return m.Powers._hide(m, actor, true) if actor.conc.get("kind", "") == "trackless" else _trackless(m, actor)
		[4, false]:
			return _send(m, actor, target)
		[4, true]:
			return Druid.cure_wounds(m, actor, target, false, 3, C.RANGER_INTERVAL)
	return "Такого умения нет"


# --- the mark ----------------------------------------------------------------

static func marked(actor: Actor) -> int:
	return actor.conc["targets"][0] if actor.conc.get("kind", "") == "mark" else 0


## A new mark costs a free casting or a slot. When its bearer has fallen, the same mark
## goes on to the next prey for nothing but the bonus action.
static func _mark(m: Node, actor: Actor, target: Actor) -> String:
	var reason: String = m.Powers._bonus_ready(m, actor)
	if reason != "":
		return reason
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if not Ailments.sees(actor, target):
		return m.Powers.UNSEEN
	if actor.eye().distance_to(target.eye()) > C.MARK_RANGE:
		return "Слишком далеко: до %d м" % C.MARK_RANGE
	if not m.line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	var old := marked(actor)
	if old == target.id:
		return "Метка уже на этой добыче"
	var prey: Actor = m.actors.get(old)
	if old != 0 and (prey == null or not prey.in_fight()):
		actor.conc["targets"] = [target.id]
		actor.bonus_ready_at = m.tick + C.BONUS_TICKS
		m.emit("mark", {"actor": actor.id, "target": target.id, "moved": true})
		return ""
	var circle := 0
	if actor.marks > 0:
		actor.marks -= 1
		actor.hidden = 0 # the words give the hunter away
		actor.channel_until = 0
	else:
		var slot: Dictionary = m.Powers._slot(m, actor, 1, false)
		if slot["reason"] != "":
			return slot["reason"]
		circle = slot["circle"]
		m.Powers._spend(m, actor, circle)
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	m.Powers._concentrate(m, actor, {"kind": "mark", "until": m.tick + C.MARK_TICKS, "targets": [target.id]})
	m.emit("mark", {"actor": actor.id, "target": target.id, "moved": false, "circle": circle})
	return ""


## Hunter's Lore: what the mark tells its owner about this kind of prey.
static func lore(stats: Dictionary) -> String:
	const HARMS := {"slashing": "рубящий", "piercing": "колющий", "bludgeoning": "дробящий", "fire": "огонь", "cold": "холод", "lightning": "молния", "thunder": "звук", "acid": "кислота",
		"poison": "яд", "necrotic": "некротический", "radiant": "свет", "force": "силовой", "psychic": "психический"}
	var out := PackedStringArray()
	for trait_name: Array in [["resist", "стойкость"], ["immune", "неуязвимость"], ["vulnerable", "уязвимость"]]:
		var kinds: Array = stats.get(trait_name[0], []).map(func(harm: String) -> String: return HARMS[harm])
		if not kinds.is_empty():
			out.append("%s (%s)" % [trait_name[1], ", ".join(kinds)])
	return "; ".join(out) if not out.is_empty() else "ни стойкости, ни слабых мест"


## Everybody whose mark this body carries.
static func hunters(m: Node, target: Actor) -> Array:
	return m.actors.values().filter(func(other: Actor) -> bool: return marked(other) == target.id).map(func(other: Actor) -> int: return other.id)


## Hunter's Prey may be changed after any rest, until it has served for the first time.
static func _choose_prey(actor: Actor) -> String:
	if actor.prey_used:
		return "Приём охотника меняют после отдыха"
	actor.prey = C.PREY[1][0] if actor.prey == C.PREY[0][0] else C.PREY[0][0]
	return ""


# --- the weapons ---------------------------------------------------------------

## The main hand: blades for whatever is at arm's length, the bow for everything else.
static func attack(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, aim: Vector3) -> String:
	var near: bool = target != null and _at_hand(m, actor, target)
	if to_rope and m.cargo == "intact" and m.in_reach(actor, C.ROPE_POINT, 0.2) and actor.position.y < 1.2:
		near = true
	if brace != "" and m.in_reach(actor, Map.BRACES[brace]["point"], 0.2) and absf(actor.position.y - Map.BRACES[brace]["point"].y + 1.0) < 1.2:
		near = true
	if near:
		actor.weapon = "sword"
		return _slash(m, actor, target, to_rope, brace)
	if actor.arrows <= 0:
		return "Стрелы кончились: подойдите и бейте клинками"
	actor.weapon = "bow"
	return _shoot(m, actor, target, to_rope, brace, aim)


static func _at_hand(m: Node, actor: Actor, target: Actor) -> bool:
	return m.in_reach(actor, target.position, target.radius) and absf(actor.position.y - target.position.y) < 1.2 \
		and m._in_front(actor, target.position, 75.0) and m.line_clear(actor.eye(), target.eye())


## The short sword and the scimitar take turns; hemp is always for the curved one.
static func _slash(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String) -> String:
	actor.attack_ready_at = m.tick + C.RANGER_INTERVAL
	var curved := to_rope or actor.combo % 2 == 1
	actor.combo = (actor.combo + 1) % 2
	_cut(m, actor, target, to_rope, brace, curved, 4)
	if target != null and brace == "" and not to_rope:
		if m.tick >= actor.nick_at:
			actor.nick_at = m.tick + C.ROUND
			actor.offhand = {"at": m.tick + C.NICK_GAP, "target": target.id, "curved": not curved}
		_horde(m, actor, target, func(other: Actor) -> void: _cut(m, actor, other, false, "", curved, 4), func(other: Actor) -> bool: return _at_hand(m, actor, other))
	actor.hidden = 0
	return ""


static func _cut(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, curved: bool, bonus: int, second := false) -> void:
	m.beast_blow(actor, target, to_rope, brace, "Скимитар" if curved else "Короткий меч", [1, 6, bonus],
		{"type": "slashing" if curved else "piercing", "vex": not curved, "move": "curved" if curved else "straight", "series": second})


static func _shoot(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, aim: Vector3) -> String:
	if to_rope:
		return "Стрелой верёвку не перебить: подойдите и рубите"
	var goal := aim
	if brace != "":
		goal = Map.BRACES[brace]["point"]
	elif target != null:
		goal = target.eye()
	if actor.eye().distance_to(goal) > C.LONGBOW_LONG:
		return "Слишком далеко"
	actor.attack_ready_at = m.tick + C.RANGER_INTERVAL
	actor.channel_until = 0
	_loose(m, actor, target, brace, goal)
	if target != null and brace == "":
		_horde(m, actor, target, func(other: Actor) -> void: _loose(m, actor, other, "", other.eye()),
			func(other: Actor) -> bool: return actor.arrows > 0 and m.line_clear(actor.eye(), other.eye()))
	actor.hidden = 0
	return ""


static func _loose(m: Node, actor: Actor, target: Actor, brace: String, goal: Vector3) -> void:
	actor.arrows -= 1
	var blocked: Dictionary = m.ray(actor.eye(), goal)
	var end: Vector3 = goal if blocked.is_empty() else blocked["position"]
	m.emit("shot", {"actor": actor.id, "from": actor.eye(), "to": end})
	if not blocked.is_empty():
		m.emit("wall", {"at": end})
	elif brace != "":
		m._hit_brace(actor, brace, "Длинный лук", 1, 8, 4)
	elif target != null and m.strike(actor, target, "Длинный лук", 1, 8, 4, true,
			{"dis": actor.eye().distance_to(goal) > C.LONGBOW_RANGE, "to_hit": int(actor.stats["attack"]) + C.ARCHERY}) and target.in_fight():
		target.lamed_until = m.tick + C.ROUND # the mastery of the longbow: Slow


## Horde Breaker: the same weapon at another foe beside the first, once a round.
static func _horde(m: Node, actor: Actor, first: Actor, blow: Callable, within: Callable) -> void:
	if actor.prey != "horde" or m.tick < actor.prey_at:
		return
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if other == first or not other.is_foe() or not other.in_fight() or Ailments.charmed_by(actor, other) or not Ailments.sees(actor, other) \
				or other.position.distance_to(first.position) > C.PREY_NEAR + other.radius + first.radius or not within.call(other):
			continue
		if best == null or other.position.distance_to(first.position) < best.position.distance_to(first.position):
			best = other
	if best == null:
		return
	actor.prey_at = m.tick + C.ROUND
	actor.prey_used = true
	m.emit("horde", {"actor": actor.id, "target": best.id})
	blow.call(best)


## What the hunter adds to a hit: {"colossus": faces, "mark": faces}, or nothing.
static func extra(m: Node, source: Actor, target: Actor, critical: bool) -> Dictionary:
	var out := {}
	if source.kind != "ranger":
		return out
	var count := 2 if critical else 1
	if source.prey == "colossus" and target.hp < target.max_hp and m.tick >= source.prey_at:
		source.prey_at = m.tick + C.ROUND
		source.prey_used = true
		out["colossus"] = m.dice.rolls(count, 8)
	if marked(source) == target.id:
		out["mark"] = m.dice.rolls(count, 6)
	return out


## The blade in the other hand: no strength behind it, once a round.
static func _nick(m: Node, actor: Actor) -> void:
	if m.tick < int(actor.offhand["at"]):
		return
	var target: Actor = m.actors.get(actor.offhand["target"])
	var curved: bool = actor.offhand["curved"]
	actor.offhand = {}
	if target != null and target.in_fight() and actor.can_act() and not Ailments.charmed_by(actor, target) and _at_hand(m, actor, target):
		_cut(m, actor, target, false, "", curved, 0, true)


# --- vines and thorns ----------------------------------------------------------

static func _ready_snare(actor: Actor) -> String:
	if not actor.snaring and actor.slots.max() <= 0:
		return "Нет свободных ячеек"
	actor.snaring = not actor.snaring
	return ""


## Asked after every hit. Paid for only here: a miss, a foe who fell, and a bonus action
## or a slot not yet back cost nothing, and the vines stay ready.
static func bind(m: Node, actor: Actor, target: Actor) -> void:
	if actor.kind != "ranger" or not actor.snaring or not target.in_fight() or m.tick < actor.bonus_ready_at:
		return
	var slot: Dictionary = m.Powers._slot(m, actor, 1, false)
	if slot["reason"] != "":
		actor.snaring = actor.slots.max() > 0
		return
	actor.snaring = false
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	m.Powers._spend(m, actor, slot["circle"])
	var roll: Dictionary = m.Powers.save(m, target, "str", C.RANGER_DC, 0, target.radius >= 0.6) # the large tear free more easily
	m.emit("snare", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": C.RANGER_DC, "saved": roll["saved"]})
	m.Powers._concentrate(m, actor, {"kind": "ensnare", "until": m.tick + C.SNARE_TICKS, "targets": [target.id], "circle": slot["circle"], "next": m.tick + C.ROUND})
	if roll["saved"] or Ailments.afflict(m, target, "restrained", actor.id, C.SNARE_TICKS, {"spell": "ensnare"}) != "":
		m.Powers.end_concentration(m, actor, "nobody")
	else:
		target.escape_at = m.tick + C.ESCAPE_TICKS / 2


static func _thorns(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason: String = m.Powers._main_ready(m, actor)
	if reason != "":
		return reason
	var slot: Dictionary = m.Powers._slot(m, actor, 2, false)
	if slot["reason"] != "":
		return slot["reason"]
	if actor.eye().distance_to(aim) > C.SPIKE_RANGE:
		return "Слишком далеко: до %d м" % C.SPIKE_RANGE
	var center := Druid.ground(Bard.middle(m.ray(actor.eye(), aim), aim))
	if not center.is_finite():
		return "Шипам нужна земля: цельтесь в пол"
	m.Powers._spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.RANGER_INTERVAL
	m.Powers._concentrate(m, actor, {"kind": "spikes", "until": m.tick + C.SPIKE_TICKS, "targets": [], "zone": {"at": center}})
	m.emit("spikes", {"actor": actor.id, "at": center})
	return ""


static func thorny(center: Vector3, point: Vector3) -> bool:
	return Vector2(point.x - center.x, point.z - center.z).length() <= C.SPIKE_RADIUS and absf(point.y - center.y) < 1.2


## Whether thorns grow under this point, whoever called them.
static func in_thorns(m: Node, point: Vector3) -> bool:
	return m.actors.values().any(func(caster: Actor) -> bool: return caster.conc.get("kind", "") == "spikes" and thorny(caster.conc["zone"]["at"], point))


## 2d4 for every metre and a half walked over them, however the body got there. The rest
## of a step is remembered, so a careful walk hurts as much as one long run.
static func tread(m: Node, before: Dictionary) -> void:
	if not m.actors.values().any(func(caster: Actor) -> bool: return caster.conc.get("kind", "") == "spikes"):
		return
	for id: int in before:
		var actor: Actor = m.actors.get(id)
		if actor == null or not actor.in_fight() or (not actor.is_foe() and not m.friendly_fire):
			continue
		var gone := actor.flat_distance(before[id])
		if gone < 0.001 or gone > 1.0 or not in_thorns(m, actor.position): # a teleport treads on nothing
			continue
		actor.trodden += gone
		if actor.trodden >= C.SPIKE_STEP:
			actor.trodden -= C.SPIKE_STEP
			var amount: int = m.Powers.soak(m, actor, Rules.total(m.dice.rolls(2, 4)), "piercing")
			m.emit("pricked", {"actor": actor.id, "damage": amount})
			m.hurt(actor, amount, false)


# --- the party on the march ------------------------------------------------------

static func _trackless(m: Node, actor: Actor) -> String:
	var reason: String = m.Powers._main_ready(m, actor)
	if reason != "":
		return reason
	var slot: Dictionary = m.Powers._slot(m, actor, 2, false)
	if slot["reason"] != "":
		return slot["reason"]
	m.Powers._spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.RANGER_INTERVAL
	m.Powers._concentrate(m, actor, {"kind": "trackless", "until": m.tick + C.TRACKLESS_TICKS, "targets": []})
	m.emit("trackless", {"actor": actor.id})
	return ""


## What Pass without Trace adds to a Stealth check made here and now.
static func hush(m: Node, actor: Actor) -> int:
	return C.TRACKLESS_BONUS if not actor.is_foe() and m.actors.values().any(func(other: Actor) -> bool:
		return other.conc.get("kind", "") == "trackless" and other.position.distance_to(actor.position) <= C.TRACKLESS_RADIUS) else 0


static func _stride(m: Node, actor: Actor, target: Actor) -> String:
	var reason: String = m.Powers._main_ready(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and not target.is_foe() else actor
	if not ally.in_fight():
		return "Ему сейчас не до ходьбы"
	if ally != actor and (not m.in_reach(actor, ally.position, ally.radius) or absf(actor.position.y - ally.position.y) > 1.2):
		return "Нужно коснуться: подойдите вплотную"
	if ally.stride_until > m.tick:
		return "%s и так идёт скоро" % ally.stats["name"]
	var slot: Dictionary = m.Powers._slot(m, actor, 1, false)
	if slot["reason"] != "":
		return slot["reason"]
	m.Powers._spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.RANGER_INTERVAL
	ally.stride_until = m.tick + C.STRIDE_TICKS
	m.emit("stride", {"actor": actor.id, "target": ally.id})
	return ""


# --- tracks ----------------------------------------------------------------------

## Remembers where every foe has walked, a print a step, the newest last.
static func leave_tracks(m: Node) -> void:
	for id: int in m.actors:
		var foe: Actor = m.actors[id]
		if not foe.is_foe() or not foe.moving or not foe.in_fight():
			continue
		var trail: Array = m.trails.get_or_add(id, [])
		if trail.is_empty() or (trail[-1] as Vector3).distance_to(foe.position) >= C.TRACK_STEP:
			trail.append(foe.position)
			if trail.size() > C.TRACK_KEEP:
				trail.pop_front()


## How this foe came here: down from the tower at first, then whatever it has walked since.
static func _trail(m: Node, foe: Actor) -> PackedVector3Array:
	var out := PackedVector3Array()
	var walked: Array = m.trails.get(foe.id, [])
	if walked.size() < C.TRACK_KEEP / 3:
		out = _resample(NavigationServer3D.map_get_path(m.get_world_3d().navigation_map, Map.KEEPER_SPAWN, walked[0] if not walked.is_empty() else foe.position, true))
	out.append_array(PackedVector3Array(walked))
	return out


static func _resample(path: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in path.size():
		var point := Vector3(path[i].x, Map.height_at(path[i].x, path[i].z), path[i].z)
		while not out.is_empty() and out[-1].distance_to(point) > C.TRACK_STEP:
			var next := out[-1].move_toward(point, C.TRACK_STEP)
			out.append(Vector3(next.x, Map.height_at(next.x, next.z), next.z))
			if out.size() > 200:
				return out
		if out.is_empty():
			out.append(point)
	return out


## The E key where there is nothing else to use: an action and a Survival check. The whole
## party sees what the ranger points out. A marked prey is easier to follow.
static func read_tracks(m: Node, actor: Actor) -> String:
	if actor.has("blinded"):
		return "Вы ничего не видите"
	var reason: String = m.Powers._main_ready(m, actor)
	if reason != "":
		return reason
	var found: Array = []
	var hunted := false
	for foe: Actor in m.Powers._all(m):
		if not foe.is_foe() or foe.dead or foe.captured or foe.falling_until > 0:
			continue
		var trail := _trail(m, foe)
		if trail.size() >= 3 and Array(trail).any(func(point: Vector3) -> bool: return point.distance_to(actor.position) <= C.TRACK_REACH):
			found.append({"id": foe.id, "points": trail, "what": STEPS.get(foe.kind, "чужие следы")})
			hunted = hunted or marked(actor) == foe.id
	actor.attack_ready_at = m.tick + C.ROUND
	actor.channel_until = 0
	if found.is_empty():
		m.emit("tracks", {"actor": actor.id, "found": [], "success": false, "face": 0, "bonus": 0, "dc": 0})
		return ""
	var roll: Dictionary = m.Powers.check(m, actor, "survival", C.TRACK_DC, 1 if hunted else 0)
	m.emit("tracks", {"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.TRACK_DC, "success": roll["success"], "found": found if roll["success"] else []})
	return ""


# --- the hound -------------------------------------------------------------------

static func hound_of(m: Node, actor: Actor) -> Actor:
	return m.actors.get(C.HOUND_ID + actor.id)


## One key: at a foe it is "take him", at nothing "stay" and "heel" by turns.
static func _send(m: Node, actor: Actor, target: Actor) -> String:
	if target != null and target.is_foe() and target.in_fight():
		return order(m, actor, "attack", target)
	var hound := hound_of(m, actor)
	return order(m, actor, "stay" if hound != null and hound.order == "heel" else "heel", null)


## attack, heel or stay. Only sending it at somebody takes the ranger's time.
static func order(m: Node, actor: Actor, word: String, target: Actor) -> String:
	if word not in ["attack", "heel", "stay"]:
		return "Такой команды собака не знает"
	var hound := hound_of(m, actor)
	if hound == null:
		return "Собаки рядом нет"
	if hound.hp <= 0:
		return "%s лежит без сил: подойдите и перевяжите (E)" % hound.stats["name"]
	if word == "attack":
		if target == null or not target.is_foe() or not target.in_fight():
			return "Наведите на врага"
		var reason: String = m.Powers._bonus_ready(m, actor)
		if reason != "":
			return reason
		if not Ailments.sees(actor, target):
			return m.Powers.UNSEEN
		actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	hound.order = word
	hound.quarry = target.id if word == "attack" else 0
	m.emit("hound", {"actor": actor.id, "hound": hound.id, "order": hound.order, "target": hound.quarry})
	return ""


## A hurt hound at arm's length, anybody's.
static func hurt_hound(m: Node, actor: Actor) -> Actor:
	for other: Actor in m.Powers._all(m):
		if other.kind == "hound" and other.hp <= 0 and not other.dead and actor.flat_distance(other.position) <= C.REACH and absf(actor.position.y - other.position.y) < 1.2:
			return other
	return null


static func tend(m: Node, actor: Actor, hound: Actor) -> String:
	if actor.form != "":
		return Druid.PAWS
	var reason: String = m.Powers._main_ready(m, actor)
	if reason != "":
		return reason
	actor.attack_ready_at = m.tick + C.SWORD_INTERVAL
	actor.hidden = 0
	m.emit("heal", {"actor": actor.id, "target": hound.id, "amount": m.Powers.heal(m, hound, 1), "what": "Перевязка"})
	return ""


# --- time --------------------------------------------------------------------------

static func upkeep(m: Node, actor: Actor) -> void:
	if actor.kind != "ranger":
		return
	if not actor.offhand.is_empty() and m.phase == "running":
		_nick(m, actor)
	if actor.conc.get("kind", "") != "ensnare":
		return
	var held: Actor = m.actors.get(actor.conc["targets"][0])
	if held == null or not held.in_fight() or not Ailments.spellbound(held, "ensnare", actor.id):
		m.Powers.end_concentration(m, actor, "nobody")
	elif m.tick >= int(actor.conc["next"]) and m.phase == "running":
		actor.conc["next"] = m.tick + C.ROUND
		var amount: int = m.Powers.soak(m, held, Rules.total(m.dice.rolls(int(actor.conc["circle"]), 6)), "piercing")
		m.emit("pricked", {"actor": held.id, "damage": amount, "vines": true})
		m.hurt(held, amount, false)
