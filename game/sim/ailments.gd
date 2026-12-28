extends RefCounted
## Who has which condition, from whom and until when. Several sources of the same one are
## kept apart, so the end of one never lifts another. Every function takes the match.

const C := preload("res://core/config.gd")
const Conditions := preload("res://core/conditions.gd")
const Actor := preload("res://sim/actor.gd")

const LONGEST := 600 # seconds the master may give at once; 0 is until lifted


## ticks 0: until somebody lifts it. extra: {"save": "con", "dc": 15} repeats a saving throw
## every round; {"breaks": "attack"} ends it when its bearer attacks.
static func afflict(m: Node, actor: Actor, kind: String, source: int, ticks: int, extra: Dictionary = {}) -> String:
	if not Conditions.ALL.has(kind) or Conditions.ALL[kind].has("derived"):
		return "Такое состояние не накладывается"
	if not actor.in_fight():
		return "Цель выбыла"
	if Conditions.ALL[kind].has("needs_source") and (not m.actors.has(source) or source == actor.id):
		return "Выберите, от кого это состояние"
	if kind in actor.stats.get("condition_immune", []) or (kind == "poisoned" and actor.has("petrified")):
		return "На эту цель не действует: %s" % Conditions.ALL[kind]["name"]
	if kind == "frightened" and not m.Grimoire.on(m, actor.id, "heroism").is_empty():
		return "Героизм не даёт испугаться"
	if kind == "exhaustion":
		actor.exhaustion += 1
		m.emit("afflicted", {"actor": actor.id, "kind": kind, "source": source, "level": actor.exhaustion})
		if actor.exhaustion >= Conditions.WORST:
			m.slay(actor)
		return ""
	var until: int = m.tick + ticks if ticks > 0 else 0
	var entry := {"kind": kind, "source": source, "until": until}
	entry.merge(extra)
	if entry.has("save"):
		entry["next"] = m.tick + C.ESCAPE_TICKS
	# The same source renews its own condition; it never piles up.
	for i in actor.ailments.size():
		if actor.ailments[i]["kind"] == kind and actor.ailments[i]["source"] == source and actor.ailments[i].get("spell", "") == entry.get("spell", ""):
			if until != 0:
				entry["until"] = 0 if actor.ailments[i]["until"] == 0 else maxi(until, actor.ailments[i]["until"])
			actor.ailments[i] = entry
			return ""
	actor.ailments.append(entry)
	m.emit("afflicted", {"actor": actor.id, "kind": kind, "source": source, "until": until, "spell": entry.get("spell", "")})
	if Conditions.entry_brings(entry, "no_act"):
		m.interrupt(actor)
	if Conditions.entry_brings(entry, "still"):
		actor.dodge_until = 0
	if kind == "unconscious":
		actor.fall_out()
		actor.stands_at = 0
	return ""


## source -1: every source. Returns whether anything was lifted.
static func cure(m: Node, actor: Actor, kind: String, source := -1) -> bool:
	if kind == "exhaustion":
		if actor.exhaustion <= 0:
			return false
		actor.exhaustion -= 1
		m.emit("condition_end", {"actor": actor.id, "kind": kind, "still": actor.exhaustion > 0})
		return true
	return _drop(m, actor, func(entry: Dictionary) -> bool: return entry["kind"] == kind and (source == -1 or entry["source"] == source))


## The master may lay any condition on anybody, or lift it.
static func ruling(m: Node, verb: String, data: Dictionary) -> String:
	var actor: Actor = m.actors.get(int(data.get("id", 0)))
	var kind := str(data.get("kind", ""))
	if m.phase != "running":
		return "Сцена не запущена"
	if actor == null or not Conditions.ALL.has(kind):
		return "Выберите цель и состояние"
	if verb == "cure":
		return _absolve(m, actor, kind)
	var source := int(data.get("source", 0))
	match kind:
		"prone":
			if not actor.in_fight():
				return "Цель выбыла"
			actor.fall_out()
			actor.stands_at = 0
			source = 0
		"grappled": # a hold needs hands: somebody beside has to do it
			var reason: String = m.Powers.hold(m, m.actors.get(source), actor)
			if reason != "":
				return reason
		_:
			return afflict(m, actor, kind, source, clampi(int(data.get("seconds", 0)), 0, LONGEST) * C.TPS)
	m.emit("afflicted", {"actor": actor.id, "kind": kind, "source": source, "until": 0})
	return ""


static func _absolve(m: Node, actor: Actor, kind: String) -> String:
	if kind == "grappled" and actor.grappled_by != 0:
		var holder: Actor = m.actors.get(actor.grappled_by)
		if holder != null:
			m.Powers.release(m, holder)
		actor.grappled_by = 0
	elif kind == "prone" and actor.prone and actor.in_fight():
		actor.get_up(m.tick)
	elif cure(m, actor, kind):
		return ""
	else:
		return "Цель без сил: её поднимет лечение, а не слово" if kind == "unconscious" and actor.has(kind) else "Этого состояния у цели нет"
	m.emit("condition_end", {"actor": actor.id, "kind": kind, "still": false})
	return ""


## One spell from one caster, or that spell from everybody when source is -1.
static func lift(m: Node, actor: Actor, spell: String, source := -1) -> bool:
	return _drop(m, actor, func(entry: Dictionary) -> bool: return entry.get("spell", "") == spell and (source == -1 or entry["source"] == source))


static func spellbound(actor: Actor, spell: String, source := -1) -> bool:
	return actor.ailments.any(func(entry: Dictionary) -> bool: return entry.get("spell", "") == spell and (source == -1 or entry["source"] == source))


static func _drop(m: Node, actor: Actor, gone: Callable) -> bool:
	var ended := PackedStringArray()
	var kept: Array[Dictionary] = []
	for entry: Dictionary in actor.ailments:
		if gone.call(entry):
			if entry["kind"] not in ended:
				ended.append(entry["kind"])
		else:
			kept.append(entry)
	if ended.is_empty():
		return false
	actor.ailments = kept
	for kind in ended:
		m.emit("condition_end", {"actor": actor.id, "kind": kind, "still": actor.has(kind)})
	return true


static func upkeep(m: Node, actor: Actor) -> void:
	actor.fears.clear()
	if actor.ailments.is_empty():
		return
	_drop(m, actor, func(entry: Dictionary) -> bool:
		if entry["until"] > 0 and m.tick >= entry["until"]:
			return true
		if Conditions.ALL[entry["kind"]].has("needs_source"): # nobody fears or loves the fallen
			var other: Actor = m.actors.get(entry["source"])
			return other == null or not other.in_fight()
		return false)
	for entry: Dictionary in actor.ailments.duplicate():
		if entry.has("save") and m.tick >= int(entry["next"]):
			entry["next"] = m.tick + C.ESCAPE_TICKS
			_shakes_off(m, actor, entry)
	for entry: Dictionary in actor.ailments:
		if entry["kind"] == "frightened":
			actor.fears.append((m.actors[entry["source"]] as Actor).position)


static func _shakes_off(m: Node, actor: Actor, entry: Dictionary) -> void:
	if entry not in actor.ailments: # it has passed while the player was at it
		return
	if m.Trials.asks(m, actor, "save." + entry["save"], int(entry["dc"]), m.Powers.leans(m, actor, entry["save"], entry["kind"]), str(Conditions.ALL[entry["kind"]]["name"]), func() -> void: _shakes_off(m, actor, entry)):
		return
	if m.Powers.save(m, actor, entry["save"], int(entry["dc"]), 0, false, false, entry["kind"])["saved"]:
		cure(m, actor, entry["kind"], entry["source"])


## An attack or a spell gives away whoever was unseen on that condition.
static func broke_cover(m: Node, actor: Actor) -> void:
	_drop(m, actor, func(entry: Dictionary) -> bool: return entry.get("breaks", "") == "attack")


## Any damage breaks the spells that say so.
static func struck(m: Node, actor: Actor) -> void:
	_drop(m, actor, func(entry: Dictionary) -> bool: return Conditions.SPELLS.get(entry.get("spell", ""), {}).get("breaks", "") == "damage")


static func sees(viewer: Actor, target: Actor) -> bool:
	return not viewer.has("blinded") and not target.has("invisible") and not viewer.dark_to(target)


static func charmed_by(actor: Actor, other: Actor) -> bool:
	return actor.ailments.any(func(entry: Dictionary) -> bool: return entry["kind"] == "charmed" and entry["source"] == other.id)


## Fear weighs on the rolls only while its source is in sight; it forbids approach always.
static func scared(m: Node, actor: Actor) -> bool:
	return actor.ailments.any(func(entry: Dictionary) -> bool:
		if entry["kind"] != "frightened" or not m.actors.has(entry["source"]):
			return false
		var source: Actor = m.actors[entry["source"]]
		return sees(actor, source) and m.line_clear(actor.eye(), source.eye()))


## The effect of the conditions on an attack roll: [advantage, disadvantage].
static func on_attack(m: Node, source: Actor, target: Actor) -> Array[bool]:
	var better := target.under("open") or not sees(target, source) and (source.has("invisible") or target.dark_to(source))
	var worse := source.under("clumsy") or not sees(source, target) or scared(m, source) \
		or (source.grappled_by != 0 and source.grappled_by != target.id)
	return [better, worse]


## ability: which one the check is made with, for a curse that hampers only that one.
static func weak(m: Node, actor: Actor, ability: String) -> bool:
	return actor.under("weak") or scared(m, actor) or m.Warlock.hexed(m, actor, ability)


static func burden(actor: Actor) -> int:
	return Conditions.PER_LEVEL * actor.exhaustion


## Why this hero cannot do anything at all, in one line.
static func reason(actor: Actor) -> String:
	for kind: String in Conditions.ALL:
		if Conditions.brings(kind, "no_act") and actor.has(kind) and actor.in_fight():
			return "Герой %s и не может действовать" % Conditions.ALL[kind]["name"]
	for entry: Dictionary in actor.ailments:
		if Conditions.entry_brings(entry, "no_act") and actor.in_fight():
			return "Герой %s и не может действовать" % Conditions.SPELLS[entry["spell"]]["name"]
	return "Герой не может действовать"
