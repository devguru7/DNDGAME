extends RefCounted
## The druid: beast shapes, roots that hold, lightning called from a cloud, gifts of the
## land. The forms themselves are data in core/forms.gd. Every function takes the match.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Forms := preload("res://core/forms.gd")
const Charge := preload("res://sim/charge.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Map := preload("res://core/map.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Bard := preload("res://sim/bard.gd")
const Kindred := preload("res://sim/kindred.gd")

const PAWS := "Лапами не справиться: вернитесь в свой облик"
const NO_WORDS := "В зверином облике не колдуют: сначала вернитесь в свой"


static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	if number == 1:
		if alt:
			actor.shape = Forms.next(actor.shape)
			return ""
		return shift(m, actor) if actor.form == "" else leave(m, actor)
	if actor.form != "":
		if number == 2 and not alt: # what any beast can do, with its action
			var reason: String = Tempo.main_refusal(m, actor)
			return reason if reason != "" else m.Powers._hide(m, actor, true)
		if number == 3 and actor.conc.get("kind", "") == "storm": # the cloud obeys a beast as well
			return _bolt(m, actor, aim)
		return NO_WORDS
	match number:
		2:
			return _lands_aid(m, actor, aim) if alt else _entangle(m, actor, aim)
		3:
			return _bolt(m, actor, aim) if actor.conc.get("kind", "") == "storm" and not alt else _storm(m, actor, aim)
		4:
			return cure_wounds(m, actor, target, alt)
	return "Такого умения нет"


# --- Wild Shape --------------------------------------------------------------

## The nearest point where a body of this size fits, or null. Never through a wall.
static func _fit(m: Node, actor: Actor, radius: float, tall: float, farthest: float) -> Variant:
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var away := 0.0
	while away <= farthest + 0.001:
		for i in (1 if away == 0.0 else 12):
			var spot := actor.position + Vector3(sin(TAU * i / 12.0), 0, cos(TAU * i / 12.0)) * away
			spot.y = Map.height_at(spot.x, spot.z)
			if Map.walkable(spot.x, spot.z) and absf(spot.y - actor.position.y) < 0.8 \
					and (away == 0.0 or m.line_clear(actor.position + Vector3(0, 0.25, 0), spot + Vector3(0, 0.25, 0))) \
					and Landing.room(space, spot, radius, [actor.get_rid()], C.LAYER_WORLD | C.LAYER_ACTOR, tall):
				return spot
		away += 0.15
	return null


## A bonus action and one use; when none is left, Wild Resurgence buys one for a slot.
static func shift(m: Node, actor: Actor) -> String:
	var reason: String = m.Pets.Table.reins(actor.mount, "shape")
	if reason == "":
		reason = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	var circle := 0
	if actor.shapes <= 0:
		circle = m.Powers.free_slot(actor, 1, false)
		if circle == 0:
			return "Облики и ячейки кончились: нужен отдых"
	var body: Dictionary = Forms.ALL[actor.shape]
	var spot: Variant = _fit(m, actor, body["radius"], body["height"], 0.6)
	if spot == null:
		return "Здесь тесно: %s не поместится" % str(body["name"]).to_lower()
	if circle > 0: # not a spell: nothing else has to wait for it
		actor.slots[circle - 1] -= 1
		m.emit("wild_slot", {"actor": actor.id, "circle": circle})
	else:
		actor.shapes -= 1
	actor.stray = actor.shape == "cat" and not m.Powers.seen_by_foe(m, actor)
	Tempo.spend_bonus(m, actor)
	actor.channel_until = 0
	actor.claw_at = 0
	actor.form_until = m.tick + C.SHAPE_LASTS
	actor.temp_hp = maxi(actor.temp_hp, C.SHAPE_TEMP_HP)
	actor.position = spot
	actor.wear(actor.shape)
	m.emit("wild_shape", {"actor": actor.id, "form": actor.form, "stray": actor.stray})
	return ""


## Back on two feet: a bonus action, or at once when the beast falls or its time is up.
static func leave(m: Node, actor: Actor, forced := false) -> String:
	if not forced:
		var reason: String = Tempo.bonus_refusal(m, actor)
		if reason != "":
			return reason
	var spot: Variant = _fit(m, actor, C.ACTOR_RADIUS, Forms.TALL, 2.7 if forced else 0.45)
	if spot == null:
		if not forced:
			return "Здесь не выпрямиться: выйдите туда, где есть место"
		spot = actor.position
	if not forced:
		Tempo.spend_bonus(m, actor)
	actor.position = spot
	actor.wear("")
	actor.form_until = 0
	actor.claw_at = 0
	actor.stray = false
	m.emit("wild_end", {"actor": actor.id, "forced": forced})
	return ""


static func upkeep(m: Node, actor: Actor) -> void:
	if actor.form != "" and (m.tick >= actor.form_until or actor.under("no_act")):
		leave(m, actor, true)


## Teeth and claws. A pair of blows is one action: the second follows at once or is lost.
static func maul(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String) -> String:
	var beast: Dictionary = Forms.ALL[actor.form]
	var harm: String = beast["harm"]
	var hit: int = m.Strikes.beast_blow(m, actor, target, to_rope and harm == "slashing", brace, beast["weapon"], beast["dice"], {"type": harm})
	if Tempo.by_turns(m, actor):
		Tempo.spend_blow(m, actor, C.CLAW_GAP)
	elif beast.get("pair", false):
		if m.tick < actor.claw_at:
			Tempo.spend_main(m, actor, maxi(actor.claw_at - m.tick, C.CLAW_GAP))
			actor.claw_at = 0
		else:
			Tempo.spend_main(m, actor, C.CLAW_GAP)
			actor.claw_at = m.tick + int(beast["interval"])
	else:
		Tempo.spend_main(m, actor, int(beast["interval"]))
	if hit == 1 and actor.form == "wolf" and target.in_fight() and not target.prone and target.radius < 0.6 and m.tick >= actor.trip_at \
			and Charge.falls(m, actor, target):
		actor.trip_at = m.tick + C.TRIP_TICKS
		target.fall_out()
		target.stands_at = 0
		m.emit("tripped", {"actor": actor.id, "target": target.id})
	return ""


# --- spells ------------------------------------------------------------------

## Entangle: roots over a square of six metres; everyone else in it tries to break out.
static func _entangle(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var slot: Dictionary = m.Powers._slot(m, actor, 1, false)
	if slot["reason"] != "":
		return slot["reason"]
	if actor.eye().distance_to(aim) > C.ENTANGLE_RANGE:
		return "Слишком далеко: до 27 м"
	var center := ground(Bard.middle(m.ray(actor.eye(), aim), aim))
	if not center.is_finite():
		return "Корням нужна земля: цельтесь в пол"
	var dir := actor.forward()
	m.Powers._spend(m, actor, slot["circle"])
	Tempo.spend_main(m, actor, C.DRUID_INTERVAL)
	m.Powers._concentrate(m, actor, {"kind": "entangle", "until": m.tick + C.ENTANGLE_TICKS, "targets": [], "zone": {"at": center, "dir": dir}})
	var victims: Array[Dictionary] = []
	var caught: Array[Actor] = []
	for other: Actor in m.Powers._all(m):
		if other == actor or not other.in_fight() or m.Zone.missed(m, other, actor) or not rooted_ground(center, dir, other.position) \
				or not m.line_clear(center + Vector3(0, 0.6, 0), other.at_height(1.5)):
			continue
		var roll: Dictionary = m.Zone.caught(m, other, "str", C.SPELL_DC)
		if not roll["saved"]:
			caught.append(other)
		roll.merge({"actor": other.id})
		victims.append(roll)
	m.emit("entangle", {"actor": actor.id, "at": center, "dir": dir, "dc": C.SPELL_DC, "victims": victims})
	for other in caught:
		if Ailments.afflict(m, other, "restrained", actor.id, C.ENTANGLE_TICKS, {"spell": "entangle"}) == "":
			actor.conc["targets"].append(other.id)
			other.escape_at = m.tick + C.ESCAPE_TICKS / 2
	return ""


## The floor under a point, or INF when the point hangs in the air.
static func ground(at: Vector3) -> Vector3:
	var floor_at := Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	return floor_at if absf(floor_at.y - at.y) < 2.2 and Map.walkable(at.x, at.z) else Vector3.INF


static func rooted_ground(center: Vector3, dir: Vector3, point: Vector3) -> bool:
	return Bard.in_square(center, dir, point, C.ENTANGLE_SIZE)


## Plants that hold a body in place, and how hard it is to tear them.
const BONDS := {"entangle": C.SPELL_DC, "ensnare": C.RANGER_DC, "web": C.SPELL_DC}


static func bonds(actor: Actor) -> String:
	for spell: String in BONDS:
		if Ailments.spellbound(actor, spell):
			return spell
	return ""


## How hard this bond is to break.
static func bond_of(actor: Actor, spell: String) -> int:
	var dc: int = BONDS[spell]
	for entry: Dictionary in actor.ailments:
		if entry.get("spell", "") == spell:
			dc = entry.get("bond", dc)
	return dc


## An action against the roots: Athletics for a hero, the same check for a monster.
static func struggle(m: Node, actor: Actor) -> String:
	var spell := bonds(actor)
	if spell == "":
		return "Вас ничто не держит"
	var dc := bond_of(actor, spell)
	var reason: String = Tempo.main_refusal(m, actor)
	if reason != "":
		return reason
	if m.tick < actor.escape_at:
		return "Нужно собраться с силами"
	actor.escape_at = m.tick + C.ESCAPE_TICKS
	Tempo.spend_main(m, actor, int(actor.stats.get("interval", C.SWORD_INTERVAL)))
	actor.channel_until = 0
	_tears(m, actor, spell, dc)
	return ""


static func _tears(m: Node, actor: Actor, spell: String, dc: int) -> void:
	if bonds(actor) != spell: # it has let go meanwhile
		return
	if actor.is_hero() and m.Trials.asks(m, actor, "check.athletics", dc, m.Powers.tilt(m, actor, "athletics"), "Вырваться", func() -> void: _tears(m, actor, spell, dc)):
		return
	var roll := {}
	if actor.is_hero():
		roll = m.Powers.check(m, actor, "athletics", dc)
	else:
		var face := Rules.d20(m.dice, false, Ailments.weak(m, actor, "str") or Kindred.enfeebled(m, actor))
		var bonus := int(actor.stats["athletics"]) - Ailments.burden(actor)
		if face + bonus >= dc:
			bonus -= Bard.cut(m, actor, face + bonus - dc)
		roll = {"face": face, "bonus": bonus, "success": face + bonus >= dc}
	m.emit("struggle", {"actor": actor.id, "spell": spell, "face": roll["face"], "bonus": roll["bonus"], "dc": dc, "success": roll["success"]}.merged(roll.get("why", {})))
	if roll["success"]:
		Ailments.lift(m, actor, spell)


## Call Lightning: a cloud for ten minutes, the first bolt falls at once.
static func _storm(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var slot: Dictionary = m.Powers._slot(m, actor, 3, false)
	if slot["reason"] != "":
		return slot["reason"]
	if actor.eye().distance_to(aim) > C.STORM_RANGE:
		return "Слишком далеко: до 36 м"
	var point := _seen_point(m, actor, aim)
	m.Powers._spend(m, actor, slot["circle"])
	m.Powers._concentrate(m, actor, {"kind": "storm", "until": m.tick + C.STORM_TICKS, "targets": [], "zone": {"at": point}})
	m.emit("storm", {"actor": actor.id, "at": point})
	_strike(m, actor, point)
	return ""


## Another bolt from the same cloud: an action, but no slot and no words.
static func _bolt(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var point := _seen_point(m, actor, aim)
	var cloud: Vector3 = actor.conc["zone"]["at"]
	if Vector2(point.x - cloud.x, point.z - cloud.z).length() > C.STORM_RADIUS:
		return "Туча осталась позади: Shift — позвать новую за ячейку" if actor.form == "" else "Туча осталась позади"
	_strike(m, actor, point)
	return ""


## The lightning has to land where the druid sees it: on whatever is in the way.
static func _seen_point(m: Node, actor: Actor, aim: Vector3) -> Vector3:
	var wall: Dictionary = m.ray(actor.eye(), aim)
	var point := Bard.middle(wall, aim)
	return Vector3(point.x, Map.height_at(point.x, point.z), point.z) if Map.walkable(point.x, point.z) else point


static func _strike(m: Node, actor: Actor, point: Vector3) -> void:
	Tempo.spend_main(m, actor, C.DRUID_INTERVAL)
	actor.channel_until = 0
	actor.hidden = 0
	actor.stray = false
	var total: int = Rules.total(m.dice.rolls(3, 10))
	m.emit("lightning", {"actor": actor.id, "at": point, "total": total})
	var victims: Array[Dictionary] = []
	for other: Actor in m.Powers._all(m):
		if other.dead or other.captured or other.gone() or m.Zone.missed(m, other, actor) \
				or not in_bolt(point, other.position, other.radius):
			continue
		var roll: Dictionary = m.Zone.caught(m, other, "dex", C.SPELL_DC)
		var amount: int = m.Powers.soak(m, other, Rules.half(total) if roll["saved"] else total, "lightning")
		roll.merge({"actor": other.id, "damage": amount})
		victims.append(roll)
		m.hurt(other, amount, false, actor)
	m.emit("blast", {"total": total, "dc": C.SPELL_DC, "victims": victims, "what": "Молния"})
	m.alert(point)


static func in_bolt(point: Vector3, at: Vector3, radius: float) -> bool:
	return Vector2(at.x - point.x, at.z - point.z).length() <= C.BOLT_RADIUS + radius and absf(at.y - point.y) < 1.8


## Circle of the Land: a use of Wild Shape becomes thorns for the foes and flowers for the
## most wounded companion in the same three metres. The druid chooses, so nobody else suffers.
static func _lands_aid(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	if actor.shapes <= 0:
		return "Нужно использование Звериного облика: его вернёт отдых"
	if actor.eye().distance_to(aim) > C.LAND_RANGE:
		return "Слишком далеко: до 18 м"
	var center := Bard.middle(m.ray(actor.eye(), aim), aim)
	var foes: Array[Actor] = []
	var friend: Actor = null
	for other: Actor in m.Powers._all(m):
		if other.dead or other.captured or other.gone() or not in_gift(center, other.at_height(0.9), other.radius) or not m.line_clear(center, other.at_height(0.9)):
			continue
		if other.is_foe():
			if other.in_fight() and not Ailments.charmed_by(actor, other):
				foes.append(other)
		elif other.hp < other.max_hp and (friend == null or other.max_hp - other.hp > friend.max_hp - friend.hp):
			friend = other
	if foes.is_empty() and friend == null:
		return "Там некого лечить и ранить"
	actor.shapes -= 1
	Tempo.spend_main(m, actor, C.DRUID_INTERVAL)
	actor.channel_until = 0
	actor.hidden = 0
	var total: int = Rules.total(m.dice.rolls(2, 6))
	m.emit("land", {"actor": actor.id, "at": center, "total": total})
	var victims: Array[Dictionary] = []
	for other in foes:
		var roll: Dictionary = m.Powers.save(m, other, "con", C.SPELL_DC)
		var amount: int = m.Powers.soak(m, other, Rules.half(total) if roll["saved"] else total, "necrotic")
		roll.merge({"actor": other.id, "damage": amount})
		victims.append(roll)
		m.hurt(other, amount, false, actor)
	if not victims.is_empty():
		m.emit("blast", {"total": total, "dc": C.SPELL_DC, "victims": victims, "what": "Дары земли"})
	if friend != null:
		m.emit("heal", {"actor": actor.id, "target": friend.id, "amount": m.Powers.heal(m, friend, Rules.total(m.dice.rolls(2, 6))), "what": "Дары земли"})
	return ""


static func in_gift(center: Vector3, middle: Vector3, radius: float) -> bool:
	return center.distance_to(middle) <= C.LAND_RADIUS + radius


## Cure Wounds: an action and a touch, 2d8 for every circle of the slot. A ranger knows it too.
static func cure_wounds(m: Node, actor: Actor, target: Actor, highest: bool, wisdom := 4, interval := C.DRUID_INTERVAL) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and not target.is_foe() else actor
	if ally.dead or ally.gone():
		return "Эту цель уже не вылечить"
	if ally != actor and (not Reach.near(actor.position, ally.position, ally.radius) or not m.line_clear(actor.eye(), ally.at_height(0.3))):
		return "Нужно коснуться: подойдите вплотную"
	if ally.hp >= ally.max_hp:
		return "%s и так цел" % ally.stats["name"]
	var slot: Dictionary = m.Powers._slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	var circle: int = slot["circle"]
	m.Powers._spend(m, actor, circle)
	Tempo.spend_main(m, actor, interval)
	var healed: int = m.Powers.heal(m, ally, m.Powers.mend(m, ally, 2 * circle, 8) + wisdom)
	m.Pets.bond(m, ally, healed)
	m.emit("heal", {"actor": actor.id, "target": ally.id, "amount": healed, "what": "Лечение ран %s" % ["I", "II", "III"][circle - 1]})
	return ""
