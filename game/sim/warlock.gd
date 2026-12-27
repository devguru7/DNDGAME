extends RefCounted
## The warlock of the Fiend: beams that choose their targets one by one, a curse that goes
## from foe to foe, darkness only its maker sees through, a voice nobody argues with, and
## a weapon or a book, as the pact gave it. Its two slots are of circle III and come back
## with a short rest. What the invocations mean is in core/pact.gd. Takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Rules := preload("res://core/rules.gd")
const Pact := preload("res://core/pact.gd")
const Kin := preload("res://core/kin.gd")
const Stocks := preload("res://core/stocks.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Shots := preload("res://sim/shots.gd")
const Flight := preload("res://sim/flight.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")
const Bard := preload("res://sim/bard.gd")
const Way := preload("res://sim/way.gd")


static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	match [number, alt]:
		[1, false]:
			return _hex(m, actor, target)
		[1, true]:
			actor.hexing = Pact.next_of(Pact.ABILITIES.keys(), actor.hexing)
			return ""
		[2, false]:
			return _darkness(m, actor, aim)
		[2, true]:
			return _suggest(m, actor, target)
		[3, false]:
			if _smites(actor):
				return _ready_smite(actor)
			return _rays(m, actor, target, aim)
		[3, true]:
			return _hold(m, actor, target)
		[4, false]:
			return _next_way(m, actor)
	return "Такого умения нет"


# --- the pact --------------------------------------------------------------------

## Invocations are chosen with the hero; the first blow or spell seals the choice.
static func learn(actor: Actor, gift: String) -> String:
	if actor.pledged:
		return "Воззвания выбирают до первого заклинания или удара"
	var after := Pact.chosen(actor.gifts, gift)
	if after.has("reason"):
		return after["reason"]
	actor.gifts.assign(after["gifts"])
	if actor.weapon not in Pact.ways(actor.gifts):
		actor.weapon = "beam"
	return ""


## The lines of the panel that do something: the push, the kind of wound, vigour, the rite.
static func use_gift(m: Node, actor: Actor, gift: String) -> String:
	if gift == "rite":
		return _begin_rite(m, actor)
	if gift not in actor.gifts:
		return "Этого воззвания у вас нет"
	match gift:
		"repelling":
			actor.repel = not actor.repel
			return ""
		"blade":
			actor.wound = Pact.next_of(Pact.HARMS.keys(), actor.wound)
			return ""
		"vigor":
			var reason: String = Tempo.spell_refusal(m, actor)
			if reason != "":
				return reason
			if actor.temp_hp >= C.VIGOR:
				return "Мощь исчадия уже с вами"
			Tempo.spend_main(m, actor, C.WARLOCK_INTERVAL)
			actor.pledged = true
			actor.temp_hp = C.VIGOR
			m.emit("vigor", {"actor": actor.id, "amount": C.VIGOR})
			return ""
	return "Оно действует само"


static func _next_way(m: Node, actor: Actor) -> String:
	var ways := Pact.ways(actor.gifts)
	return take_up(m, actor, Pact.next_of(ways, actor.weapon)) if ways.size() > 1 else "Договор не дал другого оружия: Shift+{skill4}"


## One of the ways to strike, by name: a spoken formula asks for it like that.
static func take_up(m: Node, actor: Actor, next: String) -> String:
	if next not in Pact.ways(actor.gifts):
		return "Ваш договор этого не даёт: Shift+{skill4}" if Pact.WAYS.has(next) else "Такого оружия нет"
	if next == "blade" and not actor.forged: # called once with a bonus action, it stays within reach
		var reason: String = Tempo.bonus_refusal(m, actor)
		if reason != "":
			return reason
		Tempo.spend_bonus(m, actor)
		actor.forged = true
		m.emit("forge", {"actor": actor.id})
	actor.weapon = next
	actor.dooming = false
	return ""


## Magical Cunning: a minute of quiet rite brings one of the two slots back, once a day.
static func _begin_rite(m: Node, actor: Actor) -> String:
	if not actor.rite.is_empty():
		return "Обряд уже идёт"
	if actor.cunning:
		return "Обряд уже был: нужен долгий отдых"
	if actor.slots[2] >= Stocks.slots_of(actor.kind)[2]:
		return "Обе ячейки договора целы"
	var reason: String = Tempo.main_refusal(m, actor)
	if reason != "":
		return reason
	actor.rite = {"until": m.tick + C.RITE_TICKS, "hp": actor.hp}.merged(Tempo.stamp(actor))
	m.emit("rite", {"actor": actor.id, "state": "begun"})
	return ""


static func _rite(m: Node, actor: Actor) -> void:
	if not actor.can_act() or not Tempo.idle_since(actor, actor.rite) or actor.hp < actor.rite["hp"]:
		actor.rite = {}
		m.emit("rite", {"actor": actor.id, "state": "broken"})
	elif m.tick >= int(actor.rite["until"]):
		actor.rite = {}
		actor.cunning = true
		actor.slots[2] = mini(Stocks.slots_of(actor.kind)[2], actor.slots[2] + 1)
		m.emit("rite", {"actor": actor.id, "state": "done"})


## Dark One's Blessing, for a foe the warlock brought down or anybody else's beside them.
static func reap(m: Node, victim: Actor) -> void:
	for actor: Actor in m.actors.values():
		if actor.kind == "warlock" and actor.in_fight() and actor.position.distance_to(victim.position) <= C.BOON_NEAR + victim.radius:
			_boon(m, actor)


static func _boon(m: Node, actor: Actor) -> void:
	if actor.in_fight() and actor.temp_hp < C.BOON:
		actor.temp_hp = C.BOON
		m.emit("boon", {"actor": actor.id, "amount": C.BOON})


# --- one casting -----------------------------------------------------------------

## Why this spell cannot be cast now, or "". Every slot of the pact is of circle III.
static func _can_cast(m: Node, actor: Actor, bonus := false) -> String:
	var reason: String = Tempo.bonus_refusal(m, actor) if bonus else Tempo.spell_refusal(m, actor)
	return reason if reason != "" else str(m.Powers._slot(m, actor, 1, false)["reason"]).replace("Нет свободных ячеек", "Ячейки договора пусты: их вернёт короткий отдых")


static func _pay(m: Node, actor: Actor, bonus := false) -> void:
	# The darkness and the hold are the blood of some tieflings as well, whatever their class.
	m.Powers._spend(m, actor, 3 if actor.kind == "warlock" else int(m.Powers._slot(m, actor, 2, false)["circle"]))
	actor.pledged = actor.kind == "warlock"
	if bonus:
		Tempo.spend_bonus(m, actor)
	else:
		Tempo.spend_main(m, actor, C.WARLOCK_INTERVAL)


## A foe that can be pointed at from here, or why not.
static func _foe(m: Node, actor: Actor, target: Actor, reach: float) -> String:
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if not Ailments.sees(actor, target):
		return m.Powers.UNSEEN
	if actor.eye().distance_to(target.eye()) > reach:
		return "Слишком далеко: до %d м" % reach
	return "" if m.line_clear(actor.eye(), target.eye()) else "Преграда на пути"


# --- the curse ---------------------------------------------------------------------

static func hexed(m: Node, target: Actor, ability: String) -> bool:
	return m.actors.values().any(func(other: Actor) -> bool: return other.conc.get("kind", "") == "hex" and target.id in other.conc["targets"] and other.conc["ability"] == ability)


static func cursed_by(m: Node, target: Actor) -> Array:
	return m.actors.values().filter(func(other: Actor) -> bool: return other.conc.get("kind", "") == "hex" and target.id in other.conc["targets"]).map(func(other: Actor) -> int: return other.id)


## Hex. When its bearer has fallen the same curse goes on for a bonus action alone.
static func _hex(m: Node, actor: Actor, target: Actor) -> String:
	var held: bool = actor.conc.get("kind", "") == "hex"
	var old: Actor = m.actors.get(actor.conc["targets"][0]) if held else null
	var moves := held and (old == null or not old.in_fight())
	var reason: String = Tempo.bonus_refusal(m, actor) if moves else _can_cast(m, actor, true)
	if reason == "":
		reason = _foe(m, actor, target, C.HEX_RANGE)
	if reason != "":
		return reason
	if old == target and actor.conc["ability"] == actor.hexing:
		return "Сглаз уже на этой цели"
	if moves:
		actor.conc["targets"] = [target.id]
		Tempo.spend_bonus(m, actor)
	else:
		_pay(m, actor, true)
		m.Powers._concentrate(m, actor, {"kind": "hex", "until": m.tick + C.HEX_TICKS, "targets": [target.id], "ability": actor.hexing})
	m.emit("hex", {"actor": actor.id, "target": target.id, "ability": actor.conc["ability"], "moved": moves})
	return ""


## What the curse and the smite add to a hit: {"hex": faces, "doom": faces}, or nothing.
static func extra(m: Node, source: Actor, target: Actor, critical: bool, blade: bool) -> Dictionary:
	var out := {}
	if source.kind != "warlock":
		return out
	var count := 2 if critical else 1
	if source.conc.get("kind", "") == "hex" and target.id in source.conc["targets"]:
		out["hex"] = m.dice.rolls(count, 6)
	if blade and source.dooming and source.slots[2] > 0 and m.tick >= source.doom_at:
		source.dooming = false
		source.doom_at = m.tick + C.ROUND
		source.slots[2] -= 1 # not a spell, so the round's one slot for spells is not touched
		out["doom"] = m.dice.rolls(C.DOOM_DICE * count, 8)
	return out


# --- beams -------------------------------------------------------------------------

## The left button. While beams are still to come, another press sends the next one there.
static func attack(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, aim: Vector3) -> String:
	var goal := Shots.pointed(m, actor, target, to_rope, brace, aim)
	match actor.weapon:
		"blade":
			return _slash(m, actor, target, to_rope, brace)
		"flame":
			var reason: String = m.Strikes.sacred_flame(m, actor, target)
			actor.pledged = actor.pledged or reason == ""
			return reason
		"mock":
			var why := Bard.mock(m, actor, target)
			actor.pledged = actor.pledged or why == ""
			return why
	return _volley(m, actor, "blast", goal)


static func _rays(m: Node, actor: Actor, target: Actor, aim: Vector3) -> String:
	var foe := target if target != null and target.is_foe() and target.in_fight() else null
	if not actor.beams.is_empty():
		return direct(m, actor, foe, false, "", aim)
	var reason := _can_cast(m, actor)
	if reason != "":
		return reason
	if Way.by_hand(m, actor):
		var shot := beam(actor, "rays")
		var goal := Flight.aimed(m, actor, shot, aim)
		reason = Flight.refuses(actor, goal, shot)
		return reason if reason != "" else _volley(m, actor, "rays", goal)
	if foe == null:
		return "Наведите на врага"
	if Ailments.charmed_by(actor, foe):
		return m.Powers.CHARMED
	return _volley(m, actor, "rays", Shots.mark(foe, false, "", aim))


static func _volley(m: Node, actor: Actor, kind: String, goal: Dictionary) -> String:
	if Shots.distance(m, actor, goal) > Pact.VOLLEYS[kind]["far"]:
		return "Слишком далеко"
	if kind == "rays":
		_pay(m, actor)
	else:
		Tempo.spend_main(m, actor, int(Pact.VOLLEYS[kind]["every"]))
		actor.pledged = true
	actor.channel_until = 0
	actor.beams = {"kind": kind, "left": Pact.VOLLEYS[kind]["beams"], "shot": 0, "goal": goal, "aimed": false, "at": m.tick, "soon": m.tick, "until": m.tick + C.BEAM_HOLD}
	_loose(m, actor)
	return ""


## Sends the next beam at somebody else, or at the same one without waiting.
static func direct(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, aim: Vector3) -> String:
	var goal := Shots.pointed(m, actor, target, to_rope, brace, aim)
	if Shots.distance(m, actor, goal) > Pact.VOLLEYS[actor.beams["kind"]]["far"]:
		return "Слишком далеко"
	actor.beams["goal"] = goal
	actor.beams["aimed"] = true
	if m.tick >= int(actor.beams["soon"]):
		_loose(m, actor)
	return ""


## Whether a beam nobody has pointed anywhere else may follow the one before it.
static func _still_there(m: Node, actor: Actor, goal: Dictionary) -> bool:
	if goal["rope"]:
		return m.cargo == "intact"
	if goal["brace"] != "":
		return m.mission.braces.get(goal["brace"], 0) > 0
	if goal["target"] == 0:
		return not goal.has("flies") # where the hand decides, a miss is not repeated: the next one waits to be pointed
	var target: Actor = m.actors.get(goal["target"])
	return target != null and target.in_fight() and not Ailments.charmed_by(actor, target) and actor.eye().distance_to(target.eye()) <= Pact.VOLLEYS[actor.beams["kind"]]["far"] and m.line_clear(actor.eye(), target.eye())


static func _loose(m: Node, actor: Actor) -> void:
	var volley: Dictionary = actor.beams
	var goal: Dictionary = volley["goal"]
	if goal.has("flies") and volley["shot"] > 0 and not volley["aimed"]:
		Flight.follow(m, actor, goal)
	volley["left"] -= 1
	volley["shot"] += 1
	volley["aimed"] = false
	volley["at"] = m.tick + C.BEAM_GAP
	volley["soon"] = m.tick + C.BEAM_LEAST
	if volley["left"] <= 0:
		actor.beams = {}
	if goal["rope"] and not goal.has("flies"): # a beam at the rope is for nothing else, even when it has parted by then
		goal = Shots.mark(null, true, "", goal["aim"])
	var shot := beam(actor, volley["kind"])
	shot.told = {"kind": volley["kind"], "shot": volley["shot"], "left": volley["left"]}
	if Shots.loose(m, actor, goal, shot) and volley["kind"] == "blast" and actor.repel and "repelling" in actor.gifts:
		var target: Actor = m.actors[goal["target"]]
		if target.in_fight():
			_repel(m, actor, target)
	actor.hidden = 0


## What the key of the rays would loose: those still to come go first, whichever they are; null when there is
## nothing to cast them with, or the key readies the smite.
static func by_key(actor: Actor) -> Shots.Shot:
	if not actor.beams.is_empty():
		return beam(actor, actor.beams["kind"])
	return beam(actor, "rays") if actor.slots[2] > 0 and not _smites(actor) else null


static func _smites(actor: Actor) -> bool:
	return actor.weapon == "blade" and "smite" in actor.gifts


static func beam(actor: Actor, kind: String) -> Shots.Shot:
	var facts: Dictionary = Pact.VOLLEYS[kind]
	var key := "eldritch_blast" if kind == "blast" else ""
	var bonus: int = C.WARLOCK_CHARISMA if kind == "blast" and "agonizing" in actor.gifts else 0
	var shot := Shots.Shot.new("ray", facts["name"], [facts["dice"][0], facts["dice"][1], bonus], {"type": facts["harm"], "arm": key})
	shot.arm = key
	shot.far = facts["far"]
	shot.keeps = kind == "rays" and actor.beams.is_empty() # the slot is spent: the rest may go anywhere
	return shot


## Repelling Blast: straight away, as far as nothing stands behind; over a broken edge too.
static func _repel(m: Node, actor: Actor, target: Actor) -> void:
	var away := Vector3(target.position.x - actor.position.x, 0, target.position.z - actor.position.z)
	if away.length() < 0.01:
		away = actor.forward()
	var from := target.position
	m._push(target, away.normalized() * C.BLAST_PUSH)
	m.emit("repel", {"actor": actor.id, "target": target.id, "from": from, "far": Vector2(target.position.x - from.x, target.position.z - from.z).length()})


# --- the blade of the pact ------------------------------------------------------------

static func _slash(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String) -> String:
	var arm: Dictionary = Arms.ALL["pact"]
	Tempo.spend_blow(m, actor, int(arm["every"]) * (1 if "thirsting" in actor.gifts else 2))
	actor.pledged = true
	actor.combo = (actor.combo + 1) % 2
	m.Strikes.beast_blow(m, actor, target, to_rope, brace, arm["name"], arm["dice"], {"type": actor.wound, "arm": "pact", "blade": true})
	actor.hidden = 0
	return ""


static func _ready_smite(actor: Actor) -> String:
	if not actor.dooming and actor.slots[2] <= 0:
		return "Ячейки договора пусты: их вернёт короткий отдых"
	actor.dooming = not actor.dooming
	return ""


# --- darkness -----------------------------------------------------------------------

## Every ball of darkness there is now. The bodies share the very same list.
static func shade(m: Node) -> void:
	m.glooms.clear()
	for actor: Actor in m.actors.values():
		if actor.conc.get("kind", "") == "darkness":
			m.glooms.append([actor.conc["zone"]["at"], C.GLOOM_RADIUS])


static func _darkness(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason := _can_cast(m, actor)
	if reason != "":
		return reason
	if actor.eye().distance_to(aim) > C.GLOOM_RANGE:
		return "Слишком далеко: до %d м" % C.GLOOM_RANGE
	var center := Bard.middle(m.ray(actor.eye(), aim), aim)
	_pay(m, actor)
	m.Powers._concentrate(m, actor, {"kind": "darkness", "until": m.tick + C.GLOOM_TICKS, "targets": [], "zone": {"at": center}})
	shade(m)
	m.emit("darkness", {"actor": actor.id, "at": center})
	return ""


# --- the will of others ----------------------------------------------------------------

## Suggestion, always the same one: leave and forget about us. Any wound breaks it.
static func _suggest(m: Node, actor: Actor, target: Actor) -> String:
	var reason := _can_cast(m, actor)
	if reason == "":
		reason = _foe(m, actor, target, C.SUGGEST_RANGE)
	if reason == "" and target.has("deafened"):
		reason = "Цель вас не слышит"
	if reason != "":
		return reason
	_pay(m, actor)
	var roll: Dictionary = m.Powers.save(m, target, "wis", C.SPELL_DC)
	Will.turn(m, target, roll, Will.ACT)
	var why := ""
	if not roll["saved"]:
		m.Powers._concentrate(m, actor, {"kind": "suggestion", "until": m.tick + C.HEX_TICKS, "targets": [target.id]})
		why = Ailments.afflict(m, target, "charmed", actor.id, C.HEX_TICKS, {"spell": "suggestion"})
		if why == "":
			target.windup_until = 0
			m.Threats.drop_hazards(m, target.id, "sector")
			if m.brains.has(target.id):
				m.brains[target.id].take_order(m, target, "retreat")
		else:
			m.Powers.end_concentration(m, actor, "nobody")
	m.emit("suggest", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "dc": C.SPELL_DC, "saved": roll["saved"], "immune": why})
	return ""


## Hold Person with a slot of circle III: the one pointed at and the nearest other human.
static func _hold(m: Node, actor: Actor, target: Actor) -> String:
	var reason := _can_cast(m, actor)
	if reason == "":
		reason = _foe(m, actor, target, C.HOLD_RANGE)
	if reason == "" and target.stats.get("type", "") != "humanoid":
		reason = "%s — не человек: удержать нельзя" % target.stats["name"]
	if reason != "":
		return reason
	var circle := int(m.Powers._slot(m, actor, 2, false)["circle"])
	var dc := C.SPELL_DC if actor.kind == "warlock" else Kin.dc(actor.stats["abilities"])
	_pay(m, actor)
	var caught: Array[Actor] = [target]
	var second := second_held(m, actor, target) if circle >= 3 else null
	if second != null:
		caught.append(second)
	m.Powers._concentrate(m, actor, {"kind": "hold", "until": m.tick + C.HOLD_TICKS, "targets": []})
	var victims: Array[Dictionary] = []
	for other in caught:
		var roll: Dictionary = m.Powers.save(m, other, "wis", dc)
		Will.turn(m, other, roll, Will.ACT)
		roll["actor"] = other.id
		victims.append(roll)
		if not roll["saved"] and Ailments.afflict(m, other, "paralyzed", actor.id, C.HOLD_TICKS, {"spell": "hold", "save": "wis", "dc": dc}) == "":
			actor.conc["targets"].append(other.id)
	m.emit("hold", {"actor": actor.id, "dc": dc, "victims": victims})
	if actor.conc["targets"].is_empty():
		m.Powers.end_concentration(m, actor, "nobody")
	return ""


static func second_held(m: Node, actor: Actor, first: Actor) -> Actor:
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if other == first or other.stats.get("type", "") != "humanoid" or _foe(m, actor, other, C.HOLD_RANGE) != "":
			continue
		if best == null or other.position.distance_to(first.position) < best.position.distance_to(first.position):
			best = other
	return best


# --- answers -------------------------------------------------------------------------

## Hellish Rebuke: whoever has just hurt the warlock burns for it.
static func rebuke(m: Node, actor: Actor, source: Actor) -> void:
	if actor.kind != "warlock" or actor.slots[2] <= 0 or not m.Reactions.ready(m, actor) or not source.is_foe() or not source.in_fight():
		return
	if Ailments.charmed_by(actor, source) or not Ailments.sees(actor, source) or actor.eye().distance_to(source.eye()) > C.REBUKE_RANGE or not m.line_clear(actor.eye(), source.eye()) \
			or not m.Reactions.agrees(m, actor, "rebuke", actor.hp * 2 <= actor.max_hp, {"source": source.id}):
		return
	actor.slots[2] -= 1
	actor.pledged = true
	actor.hidden = 0
	m.Reactions.spend(m, actor, "возвращает боль пламенем", source.id)
	var total := Rules.total(m.dice.rolls(C.REBUKE_DICE, 10))
	var roll: Dictionary = m.Powers.save(m, source, "dex", C.SPELL_DC)
	var amount: int = m.Powers.soak(m, source, Rules.half(total) if roll["saved"] else total, "fire")
	roll.merge({"actor": source.id, "damage": amount})
	m.emit("rebuke", {"actor": actor.id, "target": source.id})
	m.emit("blast", {"total": total, "dc": C.SPELL_DC, "victims": [roll], "what": "Адское возмездие", "element": "fire"})
	m.hurt(source, amount, false, actor)
	if not source.in_fight():
		_boon(m, actor)


## Spare the Dying from the book: a word at nine metres instead of hands and a roll.
static func fading(m: Node, actor: Actor) -> Actor:
	if actor.kind != "warlock" or "tome" not in actor.gifts:
		return null
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if not other.dying or other.position.distance_to(actor.position) > C.SPARE_RANGE or not m.line_clear(actor.eye(), other.eye()):
			continue
		if best == null or other.position.distance_to(actor.position) < best.position.distance_to(actor.position):
			best = other
	return best


static func spare(m: Node, actor: Actor, ally: Actor) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	Tempo.spend_main(m, actor, C.PRIEST_INTERVAL)
	actor.pledged = true
	actor.hidden = 0
	ally.dying = false
	ally.stable = true
	ally.tally = {"successes": 0, "failures": 0}
	m.emit("stabilised", {"actor": ally.id, "by": actor.id, "word": true})
	return ""


static func upkeep(m: Node, actor: Actor) -> void:
	match actor.conc.get("kind", ""):
		"hold", "suggestion":
			var kind: String = actor.conc["kind"]
			actor.conc["targets"] = actor.conc["targets"].filter(func(id: int) -> bool: return m.actors.has(id) and m.actors[id].in_fight() and Ailments.spellbound(m.actors[id], kind, actor.id))
			if actor.conc["targets"].is_empty():
				m.Powers.end_concentration(m, actor, "nobody")
	if actor.kind != "warlock":
		return
	if not actor.rite.is_empty():
		_rite(m, actor)
	if actor.beams.is_empty():
		return
	if m.phase != "running" or not actor.can_act():
		actor.beams = {}
	elif actor.beams["aimed"] and m.tick >= int(actor.beams["soon"]) or m.tick >= int(actor.beams["at"]) and _still_there(m, actor, actor.beams["goal"]):
		_loose(m, actor)
	elif m.tick >= int(actor.beams["until"]):
		actor.beams = {}
