extends RefCounted
## Scrolls, and the two spells the game knows only from them: Haste and Revivify.
## SRD 5.2.1 p. 244: the reader needs the spell on the list of the class; a circle above
## one's own asks for a check of the spellcasting ability, DC 10 + circle; a scroll whose
## spell could not be cast is not lost, a failed check empties it.

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Items := preload("res://core/items.gd")
const Rules := preload("res://core/rules.gd")
const Skills := preload("res://core/skills.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Turns := preload("res://core/turns.gd")
const Stocks := preload("res://core/stocks.gd")
const Ailments := preload("res://sim/ailments.gd")
const Druid := preload("res://sim/druid.gd")


static func skill_of(actor: Actor) -> int:
	return Skills.modifier(int(actor.stats["abilities"][Items.CASTING[actor.kind]])) if Items.CASTING.has(actor.kind) else 0


## The highest circle this hero casts without help.
static func highest(kind: String) -> int:
	var slots := Stocks.slots_of(kind)
	for circle: int in [3, 2, 1]:
		if slots[circle - 1] > 0:
			return circle
	return 0


## exact: the reader was shown this very point, so no other one will do.
static func read(m: Node, actor: Actor, thing: Dictionary, target: Actor, aim: Vector3, exact := false) -> String:
	var facts: Dictionary = Items.ALL[thing["kind"]]
	if actor.kind not in facts["list"]:
		return "Письмена непонятны: этого заклинания нет в списке вашего класса"
	if m.Powers.raging(m, actor):
		return "В ярости не читают"
	if actor.has("blinded"):
		return "Нужно видеть письмена"
	var circle: int = facts["circle"]
	var reason := _cast(m, actor, facts["spell"], target, aim, exact, true)
	if reason != "":
		return reason
	if circle > highest(actor.kind):
		var face: int = m.dice.roll(20)
		var bonus := skill_of(actor)
		var read_well := face + bonus >= 10 + circle
		m.emit("deciphered", {"actor": actor.id, "kind": thing["kind"], "face": face, "bonus": bonus, "dc": 10 + circle, "success": read_well})
		if not read_well:
			_spend(m, thing)
			Tempo.spend_main(m, actor, C.FLASK_INTERVAL)
			actor.channel_until = 0
			return ""
	actor.lent = circle
	reason = _cast(m, actor, facts["spell"], target, aim, exact, false)
	actor.lent = 0
	if reason == "":
		_spend(m, thing)
		m.emit("scroll_read", {"actor": actor.id, "kind": thing["kind"], "left": thing["n"]})
	return reason


static func _spend(m: Node, thing: Dictionary) -> void:
	thing["n"] -= 1
	if thing["n"] <= 0:
		m.things.erase(thing["id"])


## only_ask: whether it could be cast at all, before a check is rolled for it.
static func _cast(m: Node, actor: Actor, spell: String, target: Actor, aim: Vector3, exact: bool, only_ask: bool) -> String:
	if only_ask and spell not in ["haste", "revivify"]:
		return "" # the shared code asks by itself, and nobody needs a check for these
	match spell:
		"missiles":
			return m.Powers._missiles(m, actor, target, false)
		"misty":
			return m.Powers._misty_step(m, actor, aim, exact)
		"fireball":
			return m.Powers._fireball(m, actor, aim)
		"bless":
			return m.Powers._bless(m, actor, target, false)
		"cure":
			return Druid.cure_wounds(m, actor, target, false, skill_of(actor))
		"haste":
			return _haste(m, actor, target, only_ask)
		"revivify":
			return _revivify(m, actor, only_ask)
	return "Неизвестное заклинание"


# --- Haste -------------------------------------------------------------------

static func hasted(m: Node, actor: Actor) -> bool:
	return actor.haste_until > m.tick


static func _haste(m: Node, actor: Actor, target: Actor, only_ask: bool) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and target.is_hero() and target.in_fight() else actor
	if ally != actor and (actor.eye().distance_to(ally.eye()) > C.HASTE_RANGE or not m.line_clear(actor.eye(), ally.eye()) or not Ailments.sees(actor, ally)):
		return "Союзника не видно или он дальше 9 м"
	if hasted(m, ally):
		return "%s и так ускорен" % ally.stats["name"]
	if only_ask:
		return ""
	m.Powers._spend(m, actor, 3)
	Tempo.spend_main(m, actor, C.FIREBOLT_INTERVAL)
	m.Powers._concentrate(m, actor, {"kind": "haste", "until": m.tick + C.HASTE_TICKS, "targets": [ally.id]})
	quicken(m, ally, actor.id)
	return ""


## by: whose concentration holds it, 0 for a potion.
static func quicken(m: Node, ally: Actor, by: int) -> void:
	ally.haste_until = m.tick + C.HASTE_TICKS + (1 if by != 0 else 0) # a spell ends with its concentration, not before
	ally.haste_by = by
	ally.haste_next = 0
	m.emit("hasted", {"actor": ally.id, "by": by})


## The caster lets go: the wave of lethargy.
static func tire(m: Node, caster: int) -> void:
	for other: Actor in m.actors.values():
		if other.haste_by == caster and other.haste_until > 0:
			other.haste_until = 0
			other.haste_by = 0
			m.emit("slowed_down", {"actor": other.id, "tired": true})
			Ailments.afflict(m, other, "incapacitated", caster, C.ROUND, {"spell": "lethargy"})


static func upkeep(m: Node, actor: Actor) -> void:
	if actor.haste_until > 0 and m.tick >= actor.haste_until:
		actor.haste_until = 0
		actor.haste_by = 0
		m.emit("slowed_down", {"actor": actor.id, "tired": false})
	if actor.heels_until > 0 and (m.tick >= actor.heels_until or not m.Gear.has(actor, "boots_speed")):
		actor.heels_until = 0


## The extra action takes only one attack: once a round the hands are free again at once.
static func again(m: Node, actor: Actor) -> void:
	if hasted(m, actor) and m.tick >= actor.haste_next and Turns.of_action(actor.kind, actor.weapon, actor.form, actor.gifts) > 0:
		if Tempo.one_more_blow(m, actor, C.HASTE_GAP):
			actor.haste_next = m.tick + C.ROUND


# --- Revivify ----------------------------------------------------------------

## The fallen companion at the reader's feet who died within a minute.
static func fresh_dead(m: Node, actor: Actor) -> Actor:
	var best: Actor = null
	for other: Actor in m.actors.values():
		if other != actor and other.is_hero() and other.dead and not other.gone() and m.tick - other.died_at <= C.REVIVE_TICKS \
				and Reach.near(actor.position, other.position):
			if best == null or actor.flat_distance(other.position) < actor.flat_distance(best.position):
				best = other
	return best


static func _revivify(m: Node, actor: Actor, only_ask: bool) -> String:
	var reason: String = Tempo.spell_refusal(m, actor)
	if reason != "":
		return reason
	var fallen := fresh_dead(m, actor)
	if fallen == null:
		return "Рядом нет товарища, который погиб меньше %s назад" % Clock.OF_MINUTE
	if only_ask:
		return ""
	m.Powers._spend(m, actor, 3)
	Tempo.spend_main(m, actor, C.FIREBOLT_INTERVAL)
	fallen.rise()
	m.emit("revived", {"actor": fallen.id, "by": actor.id})
	return ""
