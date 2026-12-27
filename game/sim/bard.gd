extends RefCounted
## The bard: dice given away before they are needed, words that hurt or drive off, a
## pattern nobody can look away from. Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Rules := preload("res://core/rules.gd")
const Reach := preload("res://core/reach.gd")
const Stocks := preload("res://core/stocks.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")


# --- Bardic Inspiration ----------------------------------------------------

static func holds_die(m: Node, actor: Actor) -> bool:
	return actor.bardic_until > m.tick


## A bonus action for somebody else who hears or sees the bard. alt: a slot buys a die back.
static func inspire(m: Node, actor: Actor, target: Actor, alt: bool) -> String:
	if alt:
		return _refill(m, actor)
	var reason: String = Tempo.bonus_refusal(m, actor)
	if reason != "":
		return reason
	if actor.verses <= 0:
		return "Кости вдохновения кончились: Shift вернёт одну за ячейку"
	if target == null or not target.is_hero() or target == actor:
		return "Наведите на союзника: себя вдохновить нельзя"
	if not target.in_fight() or target.has("unconscious") or target.gone():
		return "Союзник вас сейчас не услышит"
	if actor.eye().distance_to(target.eye()) > C.BARD_RANGE:
		return "Слишком далеко: до 18 м"
	if target.has("deafened") and not (Ailments.sees(target, actor) and m.line_clear(target.eye(), actor.eye())):
		return "Союзник вас не видит и не слышит"
	if holds_die(m, target):
		return "У героя уже есть кость вдохновения"
	actor.verses -= 1
	Tempo.spend_bonus(m, actor)
	actor.channel_until = 0
	actor.hidden = 0
	target.bardic_until = m.tick + C.BARDIC_LASTS
	m.Wrest.heartened(m, target)
	m.emit("bardic", {"actor": actor.id, "target": target.id})
	return ""


## Font of Inspiration: no action, no spell, so nothing else has to wait for it.
static func _refill(m: Node, actor: Actor) -> String:
	if actor.verses >= Stocks.full(actor.kind, "verses", m.combat):
		return "Все кости вдохновения при вас"
	var circle: int = m.Powers.free_slot(actor, 1, false)
	if circle == 0:
		return "Нет свободных ячеек"
	actor.slots[circle - 1] -= 1
	actor.verses += 1
	m.emit("bardic_slot", {"actor": actor.id, "circle": circle})
	return ""


## The holder adds the die to a failed roll, but only when it can still save it.
static func lift(m: Node, actor: Actor, missing: int) -> int:
	if missing <= 0 or missing > C.BARDIC_DIE or not actor.use_inspiration or not holds_die(m, actor):
		return 0
	actor.bardic_until = 0
	var extra: int = m.dice.roll(C.BARDIC_DIE)
	m.emit("bardic_used", {"actor": actor.id, "extra": extra, "missing": missing, "success": extra >= missing})
	return extra


# --- Cutting Words ---------------------------------------------------------

## Takes a die off a foe's successful roll. margin: by how much it succeeded. mode "damage" takes it off the damage,
## "blow" off a blow that is not rolled for, see sim/unaimed.gd: that only grows weaker.
static func cut(m: Node, foe: Actor, margin: int, mode := "save") -> int:
	if not foe.is_foe() or (mode == "save" and margin >= C.BARDIC_DIE):
		return 0 # not even the best die would turn it
	for bard: Actor in m.Powers._all(m):
		if not may_cut(m, bard, foe) or not m.Reactions.agrees(m, bard, "cut_" + ("save" if mode == "blow" else mode)):
			continue
		bard.verses -= 1
		bard.hidden = 0
		m.Reactions.spend(m, bard, "сбивает острым словом", foe.id)
		var extra: int = m.dice.roll(C.BARDIC_DIE)
		var told := {"actor": bard.id, "target": foe.id, "extra": extra, "damage": mode == "damage", "success": mode == "damage" or extra > margin}
		if mode == "blow":
			told["weaker"] = true
		m.emit("retort", told)
		return extra
	return 0


static func may_cut(m: Node, bard: Actor, foe: Actor) -> bool:
	return bard.kind == "bard" and bard.verses > 0 and m.Reactions.ready(m, bard) \
		and bard.eye().distance_to(foe.eye()) <= C.BARD_RANGE and Ailments.sees(bard, foe) and m.line_clear(bard.eye(), foe.eye())


# --- spells ----------------------------------------------------------------

static func _reach(m: Node, actor: Actor, target: Actor, needs_sight: bool, far := C.BARD_RANGE) -> String:
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if Ailments.charmed_by(actor, target):
		return m.Powers.CHARMED
	if actor.eye().distance_to(target.eye()) > far:
		return "Слишком далеко: до %d м" % far
	if not m.line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	if needs_sight and not Ailments.sees(actor, target):
		return m.Powers.UNSEEN
	return ""


## Vicious Mockery: enough to hear the target. The next attack of the stung one goes wrong.
static func mock(m: Node, actor: Actor, target: Actor) -> String:
	var arm: Dictionary = Arms.ALL["vicious_mockery"]
	var reason := _reach(m, actor, target, actor.has("deafened"), arm["far"])
	if reason != "":
		return reason
	Tempo.spend_main(m, actor, int(arm["every"]))
	actor.channel_until = 0
	actor.hidden = 0
	var roll: Dictionary = m.Powers.save(m, target, arm["save"], C.SPELL_DC)
	var amount := 0
	if not roll["saved"]:
		amount = m.Powers.soak(m, target, Rules.total(m.dice.rolls(arm["dice"][0], arm["dice"][1])), arm["harm"])
		target.sapped_until = m.tick + C.MOCK_TICKS
	m.emit("mock", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.SPELL_DC,
		"saved": roll["saved"], "damage": amount})
	m.hurt(target, amount, false, actor)
	return ""


## Dissonant Whispers: 3d6, and whoever fails spends the reaction on running away.
static func whispers(m: Node, actor: Actor, target: Actor, highest: bool) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason == "":
		reason = _reach(m, actor, target, true)
	if reason != "":
		return reason
	var slot: Dictionary = m.Powers._slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	m.Powers._spend(m, actor, slot["circle"])
	Tempo.spend_main(m, actor, C.BARD_INTERVAL)
	var total := Rules.total(m.dice.rolls(2 + int(slot["circle"]), 6))
	var roll: Dictionary = m.Powers.save(m, target, "wis", C.SPELL_DC)
	if Tempo.reaction_ready(m, target): # else it does not run
		Will.turn(m, target, roll, Will.ACT)
	var amount: int = m.Powers.soak(m, target, Rules.half(total) if roll["saved"] else total, "psychic")
	var ran := false
	m.emit("whispers", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.SPELL_DC,
		"saved": roll["saved"], "damage": amount})
	m.hurt(target, amount, false, actor)
	if not roll["saved"] and target.in_fight():
		ran = _drive_off(m, target, actor)
	if ran:
		m.emit("flees", {"actor": target.id, "from": actor.id})
	return ""


static func _drive_off(m: Node, target: Actor, from: Actor) -> bool:
	if not Tempo.reaction_ready(m, target) or not run_from(m, target, from, C.FLEE_RANGE):
		return false
	Tempo.spend_reaction(m, target)
	return true


## The safest way: whichever walkable spot that far away ends farthest from the terror.
static func run_from(m: Node, target: Actor, from: Actor, far: float) -> bool:
	if not target.can_act() or target.under("still") or target.prone:
		return false
	var best := target.position
	var map: RID = m.get_world_3d().navigation_map
	for i in 16:
		var way := Vector3(sin(TAU * i / 16.0), 0, cos(TAU * i / 16.0))
		for reach: float in [far, far * 0.5]:
			var spot := NavigationServer3D.map_get_closest_point(map, target.position + way * reach)
			if absf(spot.y - target.position.y) > 1.5 or spot.distance_to(from.position) <= best.distance_to(from.position) + 0.1:
				continue
			var path := NavigationServer3D.map_get_path(map, target.position, spot, true)
			var length := 0.0
			for step in range(1, path.size()):
				length += path[step - 1].distance_to(path[step])
			if path.size() > 1 and length <= far + 0.5:
				best = spot
	if best == target.position:
		return false
	target.windup_until = 0
	target.channel_until = 0
	target.flee_to = best
	target.flee_until = m.tick + ceili(far / target.base_speed * C.TPS)
	return true


## Hypnotic Pattern: a square of nine metres, turned the way the bard looks.
static func pattern(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var slot: Dictionary = m.Powers._slot(m, actor, 3, false)
	if slot["reason"] != "":
		return slot["reason"]
	if actor.eye().distance_to(aim) > C.PATTERN_RANGE:
		return "Слишком далеко"
	var center := middle(m.ray(actor.eye(), aim), aim)
	var dir := actor.forward()
	if in_square(center, dir, actor.position):
		return "Вы сами окажетесь в узоре: цельтесь дальше"
	m.Powers._spend(m, actor, slot["circle"])
	Tempo.spend_main(m, actor, C.BARD_INTERVAL)
	m.Powers._concentrate(m, actor, {"kind": "hypnotic", "until": m.tick + C.PATTERN_TICKS, "targets": []})
	var victims: Array[Dictionary] = []
	var caught: Array[Actor] = []
	for other: Actor in m.Powers._all(m):
		if other == actor or not other.in_fight() or other.gone() or m.Zone.missed(m, other, actor) \
				or not in_square(center, dir, other.position) or other.has("blinded") or not m.line_clear(center + Vector3(0, 0.6, 0), other.eye()):
			continue
		var roll: Dictionary = m.Zone.caught(m, other, "wis", C.SPELL_DC, 0, false, false, "charmed")
		Will.turn(m, other, roll, Will.ACT)
		if not roll["saved"]:
			caught.append(other)
		roll.merge({"actor": other.id})
		victims.append(roll)
	m.emit("pattern", {"actor": actor.id, "at": center, "dir": dir, "dc": C.SPELL_DC, "victims": victims})
	for other in caught:
		if Ailments.afflict(m, other, "charmed", actor.id, C.PATTERN_TICKS, {"spell": "hypnotic"}) == "":
			actor.conc["targets"].append(other.id)
	if actor.conc["targets"].is_empty():
		m.Powers.end_concentration(m, actor, "nobody")
	return ""


## Where the pattern hangs: at the point aimed at, or just off whatever is in the way.
static func middle(hit: Dictionary, aim: Vector3) -> Vector3:
	return aim if hit.is_empty() else (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.1


static func in_square(center: Vector3, dir: Vector3, point: Vector3, size := C.PATTERN_SIZE) -> bool:
	var to := point - center
	var side := Vector3(dir.z, 0, -dir.x)
	return absf(to.dot(dir)) <= size / 2 and absf(to.dot(side)) <= size / 2 and absf(to.y) < size / 2


## Somebody else's action wakes a dreamer. Used by the E key and by the foes themselves.
static func dreamer_beside(m: Node, actor: Actor, reach := C.REACH) -> Actor:
	var best: Actor = null
	for other: Actor in m.Powers._all(m):
		if other != actor and other.is_foe() == actor.is_foe() and (Ailments.spellbound(other, "hypnotic") or Ailments.spellbound(other, "sleep")) \
				and Reach.near(actor.position, other.position, other.radius, reach) and (best == null or actor.flat_distance(other.position) < actor.flat_distance(best.position)):
			best = other
	return best


static func shake(m: Node, actor: Actor, other: Actor) -> String:
	var reason: String = Tempo.main_refusal(m, actor)
	if reason != "":
		return reason
	Tempo.spend_main(m, actor, int(actor.stats.get("interval", C.SWORD_INTERVAL)))
	actor.channel_until = 0
	m.emit("shaken", {"actor": actor.id, "target": other.id})
	Ailments.lift(m, other, "hypnotic")
	Ailments.lift(m, other, "sleep")
	return ""
