extends RefCounted
## "The lighthouse that calls onto the shoal", section 9 of the design. The same object
## also serves the free courtyard fight, where it has nothing to do.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Actor := preload("res://sim/actor.gd")
const Skills := preload("res://core/skills.gd")
const Finale := preload("res://core/finale.gd")
const Situations := preload("res://sim/situations.gd")

const HINT := "Механик: «Разверните оба зеркала — смотритель узнает старый сигнал и остановится»."
const MARK: String = Situations.S.ALL["crest"]["note"]
const TRUTH := "Я поставил стекло точно по чертежу. Только вот на чертеже море было с другой стороны."
const TALK_SKILLS := ["persuasion", "deception", "intimidation", "insight", "performance"]
const SPEAKERS := ["Ведущий", "Механик", "Страж", "Дозорный", "Смотритель"]

const NOTHING := "Здесь нечего использовать"
var scene := "yard"
var stage := "" # pier → yard → gallery → finale
var braces: Dictionary = {} # id -> hit points left
var turned: Dictionary = {} # mirror id -> true
var gate_open := false
var stance := "" # how the mechanic feels, chosen by the master
var talk := "" # "", "told", "failed"
var clues: Array[String] = []
var finale_start := 0
var odds: Dictionary = {} # the keeper against this party, settled at the start of the attempt
var phase2 := false
var reinforced := false
var lock_key := false # the bunch taken from the guard opens every brace
var checkpoint: Dictionary = {}
var deeds: Dictionary = {} # situation -> {"state": won or lost, "by": seat}
var tried: Dictionary = {} # situation -> seats that failed since the last rest
var notes: Array = [] # {"id", "text", "seats"}: what only some of the group have learned
var beam_lead := C.BEAM_WARNING # settled at every bell, so that a beam is never skipped or doubled
var jammed_until := 0


## keep_checkpoint survives a restore; a new run forgets everything.
func reset() -> void:
	stage = "pier" if scene == "mission" else ""
	braces.clear()
	for id: String in Map.BRACES:
		braces[id] = C.BRACE_HP
	turned.clear()
	gate_open = false
	stance = ""
	talk = ""
	clues = []
	finale_start = 0
	odds = {}
	phase2 = false
	reinforced = false
	lock_key = false
	deeds.clear()
	tried.clear()
	notes = []
	beam_lead = C.BEAM_WARNING
	jammed_until = 0


func active() -> bool:
	return scene == "mission"


func time_left(tick: int) -> int:
	return maxi(0, finale_start + C.FINALE_TICKS - tick) if stage == "finale" else 0


func near_mirror(actor: Actor) -> bool:
	for id: String in Map.MIRRORS:
		if actor.flat_distance(Map.MIRRORS[id]["handle"]) <= 2.5 and absf(actor.position.y - Map.GALLERY.y) < 1.0:
			return true
	return false


## A wave never starts close to a beam: together they could cover every way out.
func wave_allowed(tick: int) -> bool:
	if stage != "finale":
		return false
	var to_bell := C.BELL_TICKS - (tick - finale_start) % C.BELL_TICKS
	return to_bell > wave_warning() + beam_lead


func _known(id: String) -> bool:
	return deeds.get(id, {}).get("state", "") == "won"


func wave_warning() -> int:
	return int(C.MONSTERS["keeper"]["moves"]["wave"]["windup"]) + (C.FOREWARNED if _known("foam") else 0)


func turn_ticks() -> int:
	return C.TURN_TICKS / 2 if _known("mirage") else C.TURN_TICKS


func rope_dc() -> int:
	return C.WEAK_ROPE_DC if _known("chain") else C.ROPE_BREAK_DC


## What reading a person beforehand is worth in the talk: 1 when it went well, -1 when he
## noticed the stare. Only for the hero who tried.
func leaning(id: String, seat: int) -> int:
	var before: String = {"talk": "fear", "aside": "boast"}.get(id, "")
	if before == "":
		return 0
	if notes.any(func(note: Dictionary) -> bool: return note["id"] == before and seat in note["seats"]):
		return 1
	return -1 if seat in tried.get(before, []) else 0


## The journal of one seat: what everybody knows and what this hero was there for. The
## master (seat 0) sees all of it, with the names of those who know.
func journal(match_node: Node, seat: int) -> Array:
	var out: Array = clues.duplicate()
	for note: Dictionary in notes:
		if note["text"] in out:
			continue
		if seat != 0 and seat in note["seats"]:
			out.append(note["text"])
		elif seat == 0:
			var names := PackedStringArray()
			for knower: int in note["seats"]:
				if match_node.actors.has(knower):
					names.append(match_node.actors[knower].stats["name"])
			out.append("%s (%s)" % [note["text"], ", ".join(names)])
	return out


## What one seat may know about the situations: knowledge is told only to those who have it.
func seen_deeds(seat: int) -> Dictionary:
	var out := {}
	for id: String in deeds:
		var private: bool = Situations.S.ALL.get(id, {}).has("personal")
		if seat == 0 or not private or deeds[id]["state"] == "lost" or notes.any(func(note: Dictionary) -> bool: return note["id"] == id and seat in note["seats"]):
			out[id] = deeds[id]["state"]
	return out


func learn(match_node: Node, clue: String) -> void:
	if not clues.has(clue):
		clues.append(clue)
		match_node.emit("clue", {"text": clue})


# --- the game master -------------------------------------------------------

func game_master(match_node: Node, kind: String, data: Dictionary) -> String:
	if kind == "say":
		return _say(match_node, str(data.get("who", "Ведущий")), str(data.get("text", "")))
	if not active():
		return "Это действие миссии"
	if match_node.phase != "running" and not (kind == "checkpoint" and match_node.phase == "ended"):
		return "Сцена не запущена"
	match kind:
		"rest":
			return _rest(match_node)
		"stance":
			if talk == "told":
				return "Механик уже всё рассказал"
			var value := str(data.get("value", ""))
			if value not in ["agree", "refuse", "doubt"]:
				return "Неизвестное отношение"
			stance = value
			if value == "agree":
				_tell(match_node)
			elif value == "refuse":
				_say(match_node, "Механик", "Не моё это дело. Маяк принял работу, деньги я получил.")
			else:
				_say(match_node, "Механик", "Не знаю… А вам-то что за дело?")
		"persuade":
			return _persuade(match_node, int(data.get("seat", 0)), str(data.get("skill", "")), int(data.get("mode", 0)))
		"retry_talk":
			if talk != "failed":
				return "Повторять пока нечего"
			talk = ""
			stance = "doubt"
		"skip": # straight to the courtyard, past the pier
			if stage != "pier":
				return "Группа уже во дворе"
			match_node.enter_courtyard()
		"countdown":
			if stage == "finale":
				return "Отсчёт уже идёт"
			_save_checkpoint(match_node)
			_begin_finale(match_node)
		"checkpoint":
			if checkpoint.is_empty():
				return "Контрольной точки ещё нет"
			match_node.restore(checkpoint)
		"lens": # the master accepts the presented lens at any point, pause included
			match_node.finish("lens")
		_:
			return "Неизвестная команда"
	return ""


func _say(match_node: Node, who: String, text: String) -> String:
	var clean := ""
	for i in text.length():
		if text.unicode_at(i) >= 32 and text.unicode_at(i) != 127:
			clean += text[i]
	clean = clean.strip_edges().left(200)
	if clean == "" or who not in SPEAKERS:
		return "Нечего сказать"
	match_node.emit("say", {"who": who, "text": clean})
	return ""


## An hour of quiet: hit dice, breath and prayers come back.
func _rest(match_node: Node) -> String:
	if stage == "finale":
		return "Во время отсчёта не отдохнуть"
	for foe: Actor in match_node.actors.values():
		if not foe.is_foe() or not foe.in_fight():
			continue
		for hero: Actor in match_node.actors.values():
			if hero.is_hero() and not hero.dead and foe.position.distance_to(hero.position) < 25.0 and match_node.line_clear(foe.eye(), hero.eye()):
				return "Рядом враг: отдохнуть не получится"
	match_node.Powers.rest(match_node)
	tried.clear() # rested, everybody may have another go
	return ""


func _tell(match_node: Node) -> void:
	talk = "told"
	_say(match_node, "Механик", TRUTH)
	learn(match_node, "Механик: «%s»" % TRUTH)
	learn(match_node, HINT)


## DC is the greater of 15 and the NPC's Intelligence; attitude gives advantage or not.
func _persuade(match_node: Node, seat: int, skill: String, mode: int) -> String:
	if stance != "doubt":
		return "Проверка нужна, только если механик сомневается"
	if talk != "":
		return "Бросок уже сделан" if talk == "failed" else "Механик уже всё рассказал"
	var hero: Actor = match_node.actors.get(seat)
	if hero == null or not hero.is_hero() or not hero.can_act():
		return "Выберите героя"
	if skill not in TALK_SKILLS:
		return "Выберите способ разговора"
	var dc := maxi(15, C.MECHANIC_INT)
	var roll: Dictionary = match_node.Powers.check(match_node, hero, skill, dc, clampi(mode + leaning("talk", seat), -1, 1))
	var success: bool = roll["success"]
	match_node.emit("check", {"actor": seat, "skill": Skills.title(skill), "face": roll["face"], "bonus": roll["bonus"], "dc": dc, "success": success})
	if success:
		_tell(match_node)
	else:
		talk = "failed"
		_say(match_node, "Механик", "Нет. И не просите.")
	return ""


# --- heroes and their hands -------------------------------------------------

## The E key. Returns "" when something started, otherwise why nothing did.
func use(match_node: Node, actor: Actor) -> String:
	var paws := actor.form != "" # a beast looks and carries, but does not turn handles
	if braces["wicket"] > 0 and _reaches(match_node, actor, Map.WICKET_BACK):
		if paws:
			return match_node.Druid.PAWS
		_channel(match_node, actor, "bolt:wicket", C.KEY_TICKS)
		return ""
	for id: String in Map.BRACES:
		var point: Vector3 = Map.BRACES[id]["point"]
		if braces[id] <= 0 or not _reaches(match_node, actor, point):
			continue
		if paws:
			return match_node.Druid.PAWS
		_channel(match_node, actor, ("key:" if lock_key else "pick:") + id, C.KEY_TICKS if lock_key else C.LOCK_TICKS)
		return ""
	for id: String in Map.MIRRORS:
		var handle: Vector3 = Map.MIRRORS[id]["handle"]
		if turned.has(id) or not _reaches(match_node, actor, handle + Vector3(0, 1.0, 0)):
			continue
		if paws:
			return match_node.Druid.PAWS
		_channel(match_node, actor, "turn:" + id, turn_ticks())
		return ""
	if key_beside(match_node, actor):
		lock_key = true
		match_node.emit("key", {"actor": actor.id})
		return ""
	return NOTHING


## The guard of the courtyard carries the keys; they can be taken once it is out.
func key_beside(match_node: Node, actor: Actor) -> bool:
	var guard: Actor = match_node.actors.get(match_node.GUARD_ID)
	return active() and not lock_key and guard != null and (guard.dead or guard.captured) \
		and actor.flat_distance(guard.position) <= C.REACH + 0.3 and absf(actor.position.y - guard.position.y) < 1.2


func _reaches(match_node: Node, actor: Actor, point: Vector3) -> bool:
	return match_node.in_reach(actor, point, 0.2) and absf(point.y - 1.0 - actor.position.y) < 1.2 and match_node.line_clear(actor.eye(), point)


func _channel(match_node: Node, actor: Actor, kind: String, ticks: int) -> void:
	if actor.channel_until > match_node.tick and actor.channel_kind == kind:
		return
	actor.channel_kind = kind
	actor.channel_until = match_node.tick + ticks
	actor.wish = Vector3.ZERO
	match_node.emit("working", {"actor": actor.id, "what": kind, "until": actor.channel_until})


## Called when a hero kept still, unhurt, for the whole duration.
func finish_channel(match_node: Node, actor: Actor) -> void:
	var kind := actor.channel_kind.get_slice(":", 0)
	var id := actor.channel_kind.get_slice(":", 1)
	if kind == "don":
		match_node.Gear.bonded(match_node, actor, int(id))
	elif kind == "sit":
		Situations.ask(match_node, actor, id)
	elif kind == "bolt" and braces.get(id, 0) > 0 and _reaches(match_node, actor, Map.WICKET_BACK):
		break_brace(match_node, id, str(actor.stats["name"]))
	elif kind == "key" and lock_key and braces.get(id, 0) > 0 and _reaches(match_node, actor, Map.BRACES[id]["point"]):
		break_brace(match_node, id, str(actor.stats["name"]))
	elif kind == "pick" and braces.get(id, 0) > 0 and _reaches(match_node, actor, Map.BRACES[id]["point"]):
		var roll: Dictionary = match_node.Powers.check(match_node, actor, "sleight", C.LOCK_DC, 1 if Skills.handy(actor.stats, "sleight") else 0) # thieves' tools
		match_node.emit("check", {"actor": actor.id, "skill": Skills.title("sleight"), "face": roll["face"], "bonus": roll["bonus"], "dc": C.LOCK_DC, "success": roll["success"]})
		if roll["success"]:
			break_brace(match_node, id, str(actor.stats["name"]))
		elif id == "wicket":
			match_node.alert(Map.BRACES[id]["point"])
	elif kind == "turn" and not turned.has(id) and braces.get(id, 0) <= 0 and _reaches(match_node, actor, Map.MIRRORS[id]["handle"] + Vector3(0, 1.0, 0)):
		turned[id] = true
		match_node.emit("mirror", {"actor": actor.id, "id": id, "count": turned.size()})
	elif kind == "turn" and braces.get(id, 0) > 0:
		match_node.emit("locked", {"actor": actor.id, "id": id})


func damage_brace(match_node: Node, id: String, amount: int, by: String) -> void:
	if braces.get(id, 0) <= 0:
		return
	braces[id] = maxi(0, braces[id] - amount)
	if braces[id] == 0:
		break_brace(match_node, id, by)


func break_brace(match_node: Node, id: String, by: String) -> void:
	braces[id] = 0
	match_node.emit("brace", {"id": id, "by": by})
	if id == "wicket":
		gate_open = true
		match_node.open_door()


# --- the finale ----------------------------------------------------------------

func _save_checkpoint(match_node: Node) -> void:
	var bodies: Array[Dictionary] = []
	for actor: Actor in match_node.actors.values():
		bodies.append({"id": actor.id, "kind": actor.kind, "hp": actor.hp, "dead": actor.dead, "captured": actor.captured,
			"dying": actor.dying, "stable": actor.stable, "tally": actor.tally.duplicate(), "pos": actor.position,
			"name": actor.stats["name"], "kept": {"slots": actor.slots.duplicate(), "winds": actor.winds, "surges": actor.surges,
				"arrows": actor.arrows, "inspiration": actor.inspiration, "weapon": actor.weapon, "react": actor.react,
				"use_inspiration": actor.use_inspiration, "grip": actor.grip, "trick": actor.trick, "sparks": actor.sparks,
				"potions": actor.potions, "hit_dice": actor.hit_dice, "recovered": actor.recovered, "rages": actor.rages, "exhaustion": actor.exhaustion,
				"hatchets": actor.hatchets, "reckless": actor.reckless, "verses": actor.verses, "bardic_until": actor.bardic_until,
				"shapes": actor.shapes, "shape": actor.shape, "poise": actor.poise, "renewed": actor.renewed, "style": actor.style, "daggers": actor.daggers,
				"smite": actor.smite, "smite_free": actor.smite_free, "lay": actor.lay, "portion": actor.portion,
				"marks": actor.marks, "prey": actor.prey, "prey_used": actor.prey_used,
				"points": actor.points, "restored": actor.restored, "innates": actor.innates, "element": actor.element, "known": actor.known.duplicate(), "crafted": actor.crafted,
				"gifts": actor.gifts.duplicate(), "pledged": actor.pledged, "cunning": actor.cunning, "repel": actor.repel, "wound": actor.wound, "hexing": actor.hexing,
				"kin_used": actor.kin_used.duplicate(), "kin_ready": actor.kin_ready,
				"brews": actor.brews.duplicate(), "studied": actor.studied.duplicate(), "sealed": actor.sealed, "prayed": actor.prayed,
				"steed_free": actor.steed_free, "steed_gift": actor.steed_gift, "pocket": actor.pocket, "pocket_hp": actor.pocket_hp}})
		if match_node.minds.has(actor.id):
			bodies[-1].merge({"look": actor.look, "circle": actor.circle, "owner": actor.owner_id})
		if actor.risen:
			bodies[-1]["risen"] = true
	checkpoint = {"bodies": bodies, "braces": braces.duplicate(), "turned": turned.duplicate(), "gate_open": gate_open,
		"talk": talk, "stance": stance, "clues": clues.duplicate(), "lock_key": lock_key,
		"deeds": deeds.duplicate(true), "tried": tried.duplicate(true), "notes": notes.duplicate(true),
		"things": match_node.things.duplicate(true), "next_thing": match_node.next_thing, "bones": match_node.bones.duplicate(),
		"cargo": "intact" if match_node.cargo == "intact" else "landed", "rope_hp": match_node.rope_hp}


func apply_checkpoint(saved: Dictionary) -> void:
	braces = saved["braces"].duplicate()
	turned = saved["turned"].duplicate()
	gate_open = saved["gate_open"]
	talk = saved["talk"]
	stance = saved["stance"]
	clues.assign(saved["clues"])
	lock_key = saved.get("lock_key", false)
	deeds = saved.get("deeds", {}).duplicate(true)
	tried = saved.get("tried", {}).duplicate(true)
	notes = saved.get("notes", []).duplicate(true)
	beam_lead = C.BEAM_WARNING
	jammed_until = 0
	stage = "gallery"
	finale_start = 0
	odds = {}
	phase2 = false
	reinforced = false


func _begin_finale(match_node: Node) -> void:
	match_node.before_finale.emit()
	stage = "finale"
	finale_start = match_node.tick
	var party := 0
	for actor: Actor in match_node.actors.values():
		if actor.is_hero() and not actor.dead:
			party += 1
	odds = Finale.odds(party)
	match_node.spawn_keeper()
	match_node.emit("finale", {"until": finale_start + C.FINALE_TICKS})
	if not deeds.has("sailor"): # nobody came for him, and the sea is rising
		deeds["sailor"] = {"state": "lost", "by": 0}
		match_node.emit("deed", {"actor": 0, "id": "sailor", "success": false, "text": "Волна сорвала моряка с причала. Крик оборвался.", "at": Situations.S.ALL["sailor"]["at"][0]})


func step(match_node: Node) -> void:
	Situations.step(match_node)
	if not active():
		return
	if stage == "pier":
		for actor: Actor in match_node.actors.values():
			if actor.is_hero() and actor.position.x > Map.YARD_LINE:
				stage = "yard"
				match_node.emit("stage", {"stage": stage})
				break
	if stage != "finale":
		return
	var elapsed: int = match_node.tick - finale_start
	if elapsed % C.BELL_TICKS <= 1:
		beam_lead = C.BEAM_WARNING + (C.FOREWARNED if _known("bells") else 0)
	if elapsed % C.BELL_TICKS == C.BELL_TICKS - beam_lead and elapsed < C.FINALE_TICKS - C.BELL_TICKS:
		match_node.start_beam(elapsed / C.BELL_TICKS)
	var keeper: Actor = match_node.actors.get(match_node.KEEPER_ID)
	if keeper == null or not keeper.in_fight():
		return
	if not phase2 and (keeper.hp * 2 <= keeper.max_hp or not turned.is_empty()):
		phase2 = true
		jammed_until = match_node.tick + (C.JAM_TICKS if _known("figure") else 0)
		match_node.emit("phase2", {})
	# The reinforcement is called once the current attack is over.
	var over: bool = turned.size() == Map.MIRRORS.size() or match_node.tick - finale_start >= C.FINALE_TICKS
	if phase2 and not reinforced and match_node.tick >= jammed_until and not over and keeper.windup_until <= match_node.tick and not match_node.hazard_of(keeper.id, "wave"):
		reinforced = true
		match_node.spawn_reinforcement()


## Mirrors, then the keeper's fate, then the clock; defeat is checked by the match.
func check_outcome(match_node: Node) -> void:
	if not active() or stage != "finale":
		return
	var keeper: Actor = match_node.actors.get(match_node.KEEPER_ID)
	if turned.size() == Map.MIRRORS.size():
		learn(match_node, MARK) # the keeper names who ordered the lens
		match_node.finish("mirrors")
	elif keeper != null and keeper.dead:
		match_node.finish("slain")
	elif keeper != null and keeper.captured:
		match_node.finish("captured")
	else:
		var elapsed: int = match_node.tick - finale_start
		if elapsed > 0 and elapsed % C.BELL_TICKS == 0:
			match_node.emit("bell", {"number": elapsed / C.BELL_TICKS})
		if elapsed >= C.FINALE_TICKS:
			match_node.finish("wreck")
