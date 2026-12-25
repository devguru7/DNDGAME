extends RefCounted
## Familiars, steeds and the raised dead: how they come, what they are told, and how they go.
## The mind that walks them is hound.gd; the ranger's dog obeys the same words.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Combat := preload("res://core/combat.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Forms := preload("res://core/forms.gd")
const Rules := preload("res://core/rules.gd")
const Skills := preload("res://core/skills.gd")
const G := preload("res://core/grimoire.gd")
const Table := preload("res://core/pets.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Hound := preload("res://sim/hound.gd")
const Druid := preload("res://sim/druid.gd") # only for where the floor is

const CORPSE_REACH := 3.0
const STEED_REACH := 9.0
const HEEL := 2.5 # pointing this close to one's own feet means "to me"
const ROT := 150 # ticks a raised body lies before it falls to dust
const RESTLESS := "Нужен покой: враги ещё ищут вас"
const DAZED := "Скакун сейчас не может"


static func owned(m: Node, owner: int, spell := "") -> Array:
	return m.minds.keys().map(func(id: int) -> Actor: return m.actors[id]).filter(func(pet: Actor) -> bool:
		return pet.owner_id == owner and not pet.dead and (spell == "" or Table.KINDS[pet.kind]["spell"] == spell))


static func one(m: Node, owner: int, spell: String) -> Actor:
	var all := owned(m, owner, spell)
	return null if all.is_empty() else all[0]


## A body with a mind beside its owner. The place is chosen by the caller or by settle().
static func make(m: Node, owner: Actor, kind: String, look: String, circle := 2, id := 0) -> Actor:
	if id == 0:
		id = int(Table.KINDS[kind]["ids"]) + owner.id
		if kind in ["zombie", "skeleton"]:
			id = int(Table.KINDS[kind]["ids"]) + owner.id * 10
			while m.actors.has(id):
				id += 1
	var pet := Actor.new()
	pet.look = look
	pet.circle = circle
	pet.owner_id = owner.id
	pet.setup(id, kind, Table.stats(kind, look, circle), owner.position)
	pet.order = "heel"
	pet.yaw = owner.yaw
	pet.gloom = m.glooms
	m.actors[id] = pet
	m.add_child(pet)
	m.minds[id] = Hound.new()
	return pet


## Puts it on a free place next to a point its owner can see.
static func settle(m: Node, pet: Actor, owner: Actor, around: Vector3, first := false) -> void:
	pet.position = around
	var steps := [[0.75, PI], [0.75, 0.0], [0.75, PI / 2], [0.75, -PI / 2], [1.3, PI], [1.3, 0.0], [1.3, PI / 2], [1.3, -PI / 2], [1.9, PI], [1.9, 0.0], [1.9, PI / 2], [1.9, -PI / 2]]
	if first:
		steps.push_front([0.0, 0.0])
	for step: Array in steps:
		var spot: Vector3 = around + owner.forward().rotated(Vector3.UP, step[1]) * float(step[0])
		spot.y = Map.height_at(spot.x, spot.z)
		if _free(m, pet, owner, spot, around.y):
			pet.position = spot
			break
	pet.yaw = owner.yaw


static func _free(m: Node, body: Actor, owner: Actor, spot: Vector3, height: float) -> bool:
	return Map.walkable(spot.x, spot.z) and absf(spot.y - height) < 0.6 and m.line_clear(owner.eye(), spot + Vector3(0, 0.6, 0)) \
		and Landing.room(m.get_world_3d().direct_space_state, spot, body.radius, [], C.LAYER_WORLD) \
		and not m.actors.values().any(func(other: Actor) -> bool: return other != body and not other.dead and other.position.distance_to(spot) < other.radius + body.radius)


# --- calling -------------------------------------------------------------------------

## The key of such a spell: the first press calls, the next ones command.
static func cast(m: Node, actor: Actor, id: String, data: Dictionary, target: Actor, aim: Vector3) -> String:
	var mine := owned(m, actor.id, id)
	var pick := G.pick_or_first(id, str(data.get("pick", "")))
	if not mine.is_empty() and not _anew(m, actor, id, mine, pick, target, aim):
		if id == "find_familiar" and target == mine[0]:
			return _pocket(m, actor, mine[0])
		return told(m, actor, mine, target, aim, bool(data.get("alt", false)))
	var spell: Dictionary = G.ALL[id]
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	if id == "find_familiar" and actor.pocket != "": # no words are needed to open the pocket
		m.Grimoire._took(m, actor, "main")
		var back := make(m, actor, "familiar", actor.pocket)
		back.hp = clampi(actor.pocket_hp, 1, back.max_hp)
		actor.pocket = ""
		settle(m, back, actor, actor.position)
		m.emit("pet_come", {"actor": actor.id, "pets": [back.id], "spell": id, "at": back.position, "back": true, "free": true, "pick": back.look})
		return ""
	if m.Grimoire.hushed(m, actor):
		return m.Grimoire.HUSHED
	if spell.get("calm", false) and not m.Grimoire.calm(m):
		return RESTLESS
	var remains := {}
	var place := aim
	if id == "animate_dead":
		remains = corpse(m, actor, aim)
		if remains.is_empty():
			return "Рядом нет ни тела, ни костей: подойдите на %s" % G.metres(CORPSE_REACH)
		if mine.size() >= Table.HORDE:
			return "Больше %d мертвецов вам не удержать" % Table.HORDE
	elif id == "find_steed":
		var spot: Variant = stable(m, actor, aim)
		if spot is String:
			return spot
		place = spot
	var free: bool = spell.get("ritual", false) or id == "find_steed" and actor.steed_free and not data.get("alt", false)
	var circle := int(spell["circle"])
	if not free:
		var slot: Dictionary = m.Powers._slot(m, actor, spell["circle"], bool(data.get("alt", false)))
		if slot["reason"] != "":
			return slot["reason"]
		circle = slot["circle"]
		m.Powers._spend(m, actor, circle)
	elif id == "find_steed":
		actor.steed_free = false
	actor.sealed = true
	actor.hidden = 0
	actor.channel_until = 0
	m.Grimoire._took(m, actor, "main")
	m.Grimoire.unwarded(m, actor)
	var came: Array = []
	match id:
		"find_familiar":
			for old: Actor in mine: # one only: the spirit takes another shape
				m._remove(old.id)
			came = [make(m, actor, "familiar", pick)]
			settle(m, came[0], actor, actor.position)
		"find_steed":
			came = [make(m, actor, "steed", pick, circle)]
			came[0].position = place
		"animate_dead":
			for i in 1 + 2 * (circle - int(spell["circle"])):
				if i > 0:
					remains = corpse(m, actor, aim)
				if remains.is_empty() or mine.size() + came.size() >= Table.HORDE:
					break
				came.append(_raise(m, actor, remains))
	m.emit("pet_come", {"actor": actor.id, "pets": came.map(func(pet: Actor) -> int: return pet.id), "spell": id, "circle": circle, "at": came[0].position, "back": false, "free": free, "pick": pick})
	return ""


## Whether this press calls somebody although there already is one.
static func _anew(m: Node, actor: Actor, id: String, mine: Array, pick: String, target: Actor, aim: Vector3) -> bool:
	match id:
		"find_familiar":
			return target == null and mine[0].look != pick and actor.flat_distance(aim) <= HEEL and m.Grimoire.calm(m)
		"animate_dead":
			var remains := corpse(m, actor, aim)
			return target == null and not remains.is_empty() and (remains["at"] as Vector3).distance_to(aim) <= 1.5 and m.Grimoire.calm(m)
	return false


## The nearest dead man or heap of bones: {"at", "body"} or {"at", "bones"}, {} for none.
static func corpse(m: Node, actor: Actor, aim: Vector3) -> Dictionary:
	var best := {}
	for other: Actor in m.actors.values():
		if other.is_foe() and other.dead and not other.risen and other.stats.get("type", "") == "humanoid" and other.falling_until == 0:
			best = nearer(actor.position, aim, best, {"at": other.position, "body": other.id})
	for i in Table.BONES.size():
		if i not in m.bones:
			best = nearer(actor.position, aim, best, {"at": Table.BONES[i], "bones": i})
	return best


## The one pointed at among those within an arm's reach and a step; the screen asks it too.
static func nearer(from: Vector3, aim: Vector3, best: Dictionary, next: Dictionary) -> Dictionary:
	if from.distance_to(next["at"]) > CORPSE_REACH:
		return best
	return next if best.is_empty() or (next["at"] as Vector3).distance_to(aim) < (best["at"] as Vector3).distance_to(aim) else best


static func _raise(m: Node, actor: Actor, remains: Dictionary) -> Actor:
	var pet: Actor
	if remains.has("body"):
		var body: Actor = m.actors[remains["body"]]
		body.risen = true
		pet = make(m, actor, "zombie", body.kind)
		pet.yaw = body.yaw
	else:
		m.bones.append(remains["bones"])
		pet = make(m, actor, "skeleton", "")
	pet.position = remains["at"]
	pet.order = "stay"
	pet.goal = pet.position
	return pet


static func stable(m: Node, actor: Actor, aim: Vector3) -> Variant:
	return stall(m.get_world_3d().direct_space_state, actor.position, actor.eye(), actor.forward(), aim)


## Where a horse has room: the point aimed at or the nearest to it. A reason when nowhere.
## The screen of the player asks the same.
static func stall(space: PhysicsDirectSpaceState3D, from: Vector3, eye: Vector3, ahead: Vector3, aim: Vector3) -> Variant:
	var spot: Vector3 = Druid.ground(aim)
	if spot == Vector3.INF:
		spot = from + ahead * 1.6
		spot.y = Map.height_at(spot.x, spot.z)
	if from.distance_to(spot) > STEED_REACH:
		return "Слишком далеко: до " + G.metres(STEED_REACH)
	for far: float in [0.0, 0.8, 1.5]:
		for i in (1 if far == 0.0 else 8):
			var at := spot + Vector3.FORWARD.rotated(Vector3.UP, i * PI / 4) * far
			at.y = Map.height_at(at.x, at.z)
			if Map.walkable(at.x, at.z) and absf(at.y - spot.y) < 0.6 and Landing.clear(space, eye, at + Vector3(0, 1.0, 0)) \
					and Landing.room(space, at, Table.STEED["radius"], [], C.LAYER_WORLD | C.LAYER_ACTOR, Table.STEED["height"]):
				return at
	return "Скакуну здесь не встать: мало места"


## Into the pocket between the worlds, and out of danger.
static func _pocket(m: Node, actor: Actor, pet: Actor) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	m.Grimoire._took(m, actor, "main")
	actor.pocket = pet.look
	actor.pocket_hp = pet.hp
	leave(m, pet, "pocket")
	return ""


# --- commands ---------------------------------------------------------------------------

## One key for everything: at a foe "take him", at one's own feet "to me", at the ground "go
## there and wait". With the second key held: what only this one can do.
static func told(m: Node, actor: Actor, pets: Array, target: Actor, aim: Vector3, special: bool) -> String:
	if special:
		return order(m, actor, pets, "special", target, aim)
	if target != null and target.is_foe() and target.in_fight():
		return order(m, actor, pets, "attack", target, aim)
	return order(m, actor, pets, "heel" if actor.flat_distance(aim) <= HEEL and absf(aim.y - actor.position.y) < 1.5 else "go", null, aim)


static func order(m: Node, actor: Actor, pets: Array, word: String, target: Actor, at: Vector3) -> String:
	if pets.is_empty():
		return "Звать некого"
	var kind: String = pets[0].kind
	var facts: Dictionary = Table.KINDS[kind]
	if word not in ["attack", "heel", "stay", "go", "special"]:
		return "Такого приказа нет"
	if kind == "hound" and pets[0].hp <= 0:
		return "%s лежит без сил: подойдите и перевяжите ({use})" % pets[0].stats["name"]
	var near := pets.filter(func(pet: Actor) -> bool: return actor.position.distance_to(pet.position) <= float(facts["range"]))
	if near.is_empty():
		return "Слишком далеко: слышит до " + G.metres(facts["range"])
	if word == "special":
		return _special(m, actor, near[0], target, at)
	if near[0].rider != 0:
		return "Верхом он слушается поводьев: сперва спешьтесь ({use})"
	if word == "attack" and (target == null or not target.is_foe() or not target.in_fight()):
		return "Наведите на врага"
	if word == "attack" and not Ailments.sees(actor, target):
		return m.Powers.UNSEEN
	if word == "go":
		var spot: Vector3 = m.Druid.ground(at) if at.is_finite() else Vector3.INF
		if spot == Vector3.INF or actor.position.distance_to(spot) > 36.0:
			return "Туда не послать: наведите на пол ближе 36 м"
		at = spot
	if facts["spell"] == "animate_dead" or kind == "hound" and word == "attack": # the dead need a will behind them every time
		var reason: String = Tempo.bonus_refusal(m, actor)
		if reason != "":
			return reason
		Tempo.spend_bonus(m, actor)
	for pet: Actor in near:
		pet.order = "stay" if word == "go" else word
		pet.quarry = target.id if word == "attack" else 0
		pet.goal = at if word == "go" else pet.position
		m.minds[pet.id].told = false
		m.minds[pet.id].lost = 0
	m.emit("pet", {"actor": actor.id, "pet": near[0].id, "order": word, "target": target.id if word == "attack" else 0, "count": near.size()})
	return ""


static func _special(m: Node, actor: Actor, pet: Actor, target: Actor, at: Vector3) -> String:
	match pet.kind:
		"familiar":
			var reason: String = Tempo.bonus_refusal(m, actor)
			if reason != "":
				return reason
			Tempo.spend_bonus(m, actor)
			actor.eyes_until = m.tick + C.ROUND
			m.emit("pet_eyes", {"actor": actor.id, "pet": pet.id, "until": actor.eyes_until})
			return ""
		"steed":
			return _gift(m, actor, pet, target, at)
	return "Этого они не умеют: только идти и бить"


## Once until a long rest: a cure, a leap between the worlds, or a glare.
static func _gift(m: Node, actor: Actor, pet: Actor, target: Actor, at: Vector3) -> String:
	if actor.steed_gift:
		return "«%s» вернётся после долгого отдыха" % Table.SPIRITS[pet.look]["gift"]
	if not pet.can_act():
		return DAZED
	match pet.look:
		"celestial":
			var found: Variant = patient(pet.state(), 0 if target == null else target.id, m.actors.values().map(func(other: Actor) -> Dictionary: return other.state()))
			if found is String:
				return found
			var friend: Actor = m.actors[found["id"]]
			actor.steed_gift = true
			m.emit("pet_gift", {"actor": actor.id, "pet": pet.id, "look": pet.look, "target": friend.id, "at": friend.at_height(1.0),
				"healed": m.Powers.heal(m, friend, Rules.total(m.dice.rolls(2, 8)) + pet.circle)})
		"fey":
			var mover := actor if pet.rider == actor.id else pet
			var spot := Landing.find(m.get_world_3d().direct_space_state, mover.position, mover.radius, [mover.get_rid()], at, false, mover.eyes, mover.tall, Table.GIFT_RANGE)
			if spot.has("reason"):
				return spot["reason"]
			actor.steed_gift = true
			m.emit("pet_gift", {"actor": actor.id, "pet": pet.id, "look": pet.look, "target": 0, "from": mover.position, "at": spot["goal"]})
			mover.position = spot["goal"]
			pet.position = spot["goal"]
		_:
			if target == null or not target.is_foe() or not target.in_fight() or pet.position.distance_to(target.position) > Table.GIFT_RANGE \
					or not Ailments.sees(pet, target) or not m.line_clear(pet.eye(), target.eye()):
				return "Наведите на врага, которого видит скакун, до " + G.metres(Table.GIFT_RANGE)
			actor.steed_gift = true
			var dc: int = m.Wonders.dc(m, actor)
			var roll: Dictionary = m.Powers.save(m, target, "wis", dc, 0, false, false, "frightened")
			if not roll["saved"]:
				Ailments.afflict(m, target, "frightened", pet.id, C.ROUND, {"spell": "fell_glare"})
			m.emit("pet_gift", {"actor": actor.id, "pet": pet.id, "look": pet.look, "target": target.id, "at": target.eye(), "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": dc, "saved": roll["saved"]})
	return ""


## Whom the healing touch would reach: the friend pointed at (named, 0 for nobody), otherwise the
## worst hurt hero beside the steed. All bodies are in the words of Actor.state(), so the screen
## asks the same with its snapshot. A reason when there is nobody to heal.
static func patient(steed: Dictionary, named: int, bodies: Array) -> Variant:
	var best := {}
	var pointed := false
	for body: Dictionary in bodies:
		if body["id"] == steed["id"] or C.MONSTERS.has(body["kind"]):
			continue
		var chosen: bool = body["id"] == named
		pointed = pointed or chosen
		if body["dead"] or body["captured"] or not Reach.near(steed["pos"], body["pos"], Forms.of(body)["radius"]):
			continue
		if chosen:
			return body if body["hp"] < body["max_hp"] else "%s и так без ран" % body["name"]
		var wound: int = body["max_hp"] - body["hp"]
		var worst: int = 0 if best.is_empty() else best["max_hp"] - best["hp"]
		if C.HEROES.has(body["kind"]) and (wound > worst or wound == worst and wound > 0 and body["id"] < best["id"]):
			best = body
	return "Лечить некого: раненый должен стоять рядом со скакуном" if pointed or best.is_empty() else best


# --- what a familiar does for a friend ----------------------------------------------------

## Who gets in the foe's way: the next blow at him is truer, and whoever deals it spends that help.
static func helper(m: Node, source: Actor, target: Actor) -> Actor:
	if source.is_foe():
		return null
	for id: int in m.minds:
		var pet: Actor = m.actors[id]
		if pet != source and pet.helping_until > m.tick and pet.quarry == target.id and pet.can_act():
			return pet
	return null


## A familiar that can carry the touch of its master to somebody out of arm's reach.
static func hand(m: Node, actor: Actor, target: Actor, spell: Dictionary) -> Actor:
	if not spell.has("school") or not spell.get("touch", false) or spell.get("own", false):
		return null
	var pet := one(m, actor.id, "find_familiar")
	if pet == null or pet == target or not pet.can_act() or not Tempo.reaction_ready(m, pet) or actor.position.distance_to(pet.position) > float(Table.KINDS["familiar"]["range"]):
		return null
	var there: bool = Reach.near(pet.position, target.position, target.radius + Reach.SPARE) and m.line_clear(pet.eye(), target.at_height(0.8))
	return pet if there else null


## Spells that heal their caster's friend heal the steed beside him as much.
static func bond(m: Node, hero: Actor, amount: int) -> void:
	var steed := one(m, hero.id, "find_steed")
	if steed == null or amount <= 0 or hero.position.distance_to(steed.position) > C.REACH + steed.radius:
		return
	var healed: int = m.Powers.heal(m, steed, amount)
	if healed > 0:
		m.emit("heal", {"actor": hero.id, "target": steed.id, "amount": healed, "what": "Узы жизни"})


# --- in the saddle ------------------------------------------------------------------------

## The key of use beside one's own steed, or in its saddle. "" when there is nothing to say.
static func saddle(m: Node, actor: Actor) -> String:
	if actor.mount != 0:
		return "dismount"
	var steed := one(m, actor.id, "find_steed")
	return "mount" if steed != null and steed.hp > 0 and Table.by_saddle(actor.position, steed.position) else ""


static func climb(m: Node, actor: Actor) -> String:
	var what := saddle(m, actor)
	var reason := Table.no_seat(actor.state()) if what == "mount" else ""
	if reason != "":
		return reason
	m.mission._channel(m, actor, what, C.STAND_UP_TICKS) # half the pace of a round, like getting up
	return ""


static func climbed(m: Node, actor: Actor) -> void:
	if actor.channel_kind == "dismount":
		unseat(m, actor, false)
	elif saddle(m, actor) == "mount":
		var steed := one(m, actor.id, "find_steed")
		var reason := Table.no_seat(actor.state()) # much may happen on the way up
		if reason == "" and not Landing.room(m.get_world_3d().direct_space_state, steed.position, Table.STEED["radius"], [actor.get_rid()], C.LAYER_WORLD | C.LAYER_ACTOR, actor.tall + Table.SADDLE):
			reason = "Здесь слишком низко, чтобы сесть верхом"
		if reason != "":
			tell(m, actor, steed.id, reason)
			return
		steed.order = "heel"
		steed.quarry = 0
		steed.rider = actor.id
		actor.mount = steed.id
		actor.hidden = 0
		actor.position = steed.position
		actor.measure()
		m.emit("saddle", {"actor": actor.id, "pet": steed.id, "what": "up"})


## Why the saddle has stood in the way of something nobody has asked for just now.
static func tell(m: Node, actor: Actor, steed: int, why: String) -> void:
	m.emit("saddle", {"actor": actor.id, "pet": steed, "what": "no", "why": why}, [actor.id])


## Down beside the steed, on the feet or not.
static func unseat(m: Node, actor: Actor, thrown: bool, roll: Dictionary = {}) -> void:
	var steed: Actor = m.actors.get(actor.mount)
	var id := actor.mount
	actor.mount = 0
	actor.measure()
	if steed != null:
		steed.rider = 0
		steed.velocity = Vector3.ZERO
		var spot := actor.position
		for step: Array in [[1.0, -PI / 2], [1.0, PI / 2], [1.2, PI], [1.2, 0.0]]:
			var at: Vector3 = steed.position + actor.forward().rotated(Vector3.UP, step[1]) * float(step[0])
			at.y = Map.height_at(at.x, at.z)
			if _free(m, actor, steed, at, steed.position.y):
				spot = at
				break
		actor.position = spot
	if thrown and actor.hp > 0:
		actor.fall_out()
		actor.stands_at = 0
	var data := {"actor": actor.id, "pet": id, "what": "thrown" if thrown else "down"}
	data.merge(roll)
	m.emit("saddle", data)


## Shoved, tripped, or the steed gone from under: a Dexterity save keeps the rider up, in the new way without the die.
## part: see Zone.unseats. True when he stays on.
static func jolt(m: Node, actor: Actor, part := -1.0) -> bool:
	if actor.mount == 0:
		return true
	if m.combat == Combat.NEW:
		if m.Zone.unseats(m, actor, Table.FALL_DC, part):
			unseat(m, actor, true)
			return false
		m.emit("saddle", {"actor": actor.id, "pet": actor.mount, "what": "held"})
		return true
	var roll: Dictionary = m.Powers.save(m, actor, "dex", Table.FALL_DC)
	var seen := {"face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": Table.FALL_DC}
	if roll["saved"]:
		m.emit("saddle", {"actor": actor.id, "pet": actor.mount, "what": "held"}.merged(seen))
		return true
	unseat(m, actor, true, seen)
	return false


# --- wounds, time and parting ---------------------------------------------------------------

## Called instead of the common rule when one of them is hurt.
static func wounded(m: Node, pet: Actor, amount: int, critical: bool) -> void:
	if pet.hp <= 0:
		return
	if amount >= pet.hp and pet.kind == "zombie" and not critical and pet.struck_by != "radiant":
		var dc := 5 + amount
		var roll: Dictionary = m.Powers.save(m, pet, "con", dc)
		m.emit("fortitude", {"actor": pet.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": dc, "saved": roll["saved"]})
		if roll["saved"]:
			pet.hp = 1
			return
	pet.hp = maxi(0, pet.hp - amount)
	if pet.hp > 0:
		return
	pet.order = "heel"
	pet.quarry = 0
	if pet.kind == "hound": # it lies hurt until somebody helps it up; nothing here kills a dog
		pet.stable = true
		pet.fall_out()
		m.emit("down", {"actor": pet.id})
		return
	var rider: Actor = m.actors.get(pet.rider)
	if rider != null and jolt(m, rider):
		unseat(m, rider, false)
	pet.set_dead()
	pet.died_at = m.tick
	m.emit("death" if pet.kind in ["zombie", "skeleton"] else "pet_gone", {"actor": pet.id, "owner": pet.owner_id, "why": "wound", "at": pet.position, "kind": pet.kind, "look": pet.look})


static func leave(m: Node, pet: Actor, why: String) -> void:
	var rider: Actor = m.actors.get(pet.rider)
	if rider != null:
		unseat(m, rider, false)
	m.emit("pet_gone", {"actor": pet.id, "owner": pet.owner_id, "why": why, "at": pet.position, "kind": pet.kind, "look": pet.look})
	m._remove(pet.id)


## The raised who were told nothing only guard themselves: the Dodge action.
static func wary(pet: Actor) -> bool:
	return pet.kind in ["zombie", "skeleton"] and pet.order == "heel" and pet.can_act() and not pet.under("still")


## At the end of a tick: who has fallen to dust, and whose master is gone.
static func step(m: Node) -> void:
	for id: int in m.minds.keys():
		var pet: Actor = m.actors[id]
		if pet.dead:
			if m.tick >= pet.died_at + (ROT if pet.kind in ["zombie", "skeleton"] else 0):
				m._remove(id)
		elif pet.kind == "steed" and (not m.actors.has(pet.owner_id) or m.actors[pet.owner_id].dead):
			leave(m, pet, "owner")


## Right after everybody has moved: the steed goes with its rider, and either of them losing
## the ground under the feet may part them.
static func carry(m: Node) -> void:
	for id: int in m.minds:
		var pet: Actor = m.actors[id]
		if pet.rider == 0:
			continue
		var rider: Actor = m.actors.get(pet.rider)
		if rider == null:
			pet.rider = 0
			continue
		if rider.hp <= 0 or rider.captured or rider.gone() or rider.large_until > m.tick:
			unseat(m, rider, false)
		elif rider.prone or pet.prone:
			if jolt(m, rider):
				rider.prone = false
				rider.stands_at = 0
			pet.prone = false
			pet.stands_at = 0
		if rider.mount == pet.id:
			pet.position = rider.position
			pet.yaw = rider.yaw
			pet.moving = rider.moving
			pet.velocity = rider.velocity
