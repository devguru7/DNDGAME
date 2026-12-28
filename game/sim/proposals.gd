extends RefCounted
## "I want to try…": a hero proposes, the game master rules. Text is only ever displayed,
## never executed; consequences come from a fixed list of permitted operations.

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Skills := preload("res://core/skills.gd")
const Situations := preload("res://sim/situations.gd")
const Mail := preload("res://sim/mail.gd")
const Wonders := preload("res://sim/wonders.gd")

const CONSEQUENCES := {
	"none": "Без изменений",
	"release_cargo": "Порвать подвес",
	"prone_foe": "Ближайший враг сбит с ног",
	"prone_hero": "Герой сбит с ног",
	"damage_foe": "1d6 урона ближайшему врагу",
	"damage_hero": "1d6 урона герою",
	"surrender": "Ближайший враг сдаётся",
	"hint": "Подсказка в журнал (текст — в пояснении)",
	"open_door": "Открыть проход: калитку",
	"break_brace": "Сломать ближайший замок",
	"blast": "1d6 всем в 2,5 м от врага",
	"slow_foe": "Враг замедлен на 10 с",
	"slow_hero": "Герой замедлен на 10 с",
	"blind_foe": "Враг ослеплён на " + Clock.ROUND,
	"scare_foe": "Враг боится героя " + Clock.TWO_ROUNDS,
	"bind_foe": "Враг опутан на " + Clock.TWO_ROUNDS,
	"charm_foe": "Враг не трогает героя " + Clock.TWO_ROUNDS,
	"move": "Перенести героя к объекту",
	"plan": "Как задумано в ситуации",
}
const ABOUT := {"": "обстановка", "guard": "враг", "rope": "верёвка", "brace": "замок", "mirror": "зеркало", "mechanic": "механик", "deed": "ситуация"}
const TEXT_LIMIT := 200

var items: Dictionary = {} # id -> proposal
var _next := 1


func clear() -> void:
	items.clear()


static func clean(text: String) -> String:
	var out := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 32 and code != 127:
			out += text[i]
	return out.strip_edges().left(TEXT_LIMIT)


func open_of(seat: int) -> Dictionary:
	for item: Dictionary in items.values():
		if item["seat"] == seat and item["state"] in ["open", "rolled"]:
			return item
	return {}


func latest_of(seat: int) -> Dictionary:
	var found := {}
	for item: Dictionary in items.values():
		if item["seat"] == seat:
			found = item
	return found


func pending() -> Array:
	return items.values().filter(func(item: Dictionary) -> bool: return item["state"] in ["open", "rolled"])


func add(match_node: Node, seat: int, about: String, text: String, spell := "", target := 0) -> String:
	var actor: Node = match_node.actors.get(seat)
	text = clean(text)
	if spell != "":
		var barrier := Wonders.refusal(match_node, actor, spell)
		if barrier != "":
			return barrier
		if text.is_empty():
			text = Wonders.Book.ALL[spell]["card"]
	if text.is_empty():
		return "Опишите, что вы делаете"
	if not ABOUT.has(about) or about == "deed":
		return "Неизвестный объект"
	if not open_of(seat).is_empty():
		return "Мастер ещё не ответил на прошлое предложение"
	var item := {"id": _next, "seat": seat, "name": actor.stats["name"], "cls": actor.kind, "about": about, "text": text, "state": "open"}
	if spell != "":
		item["spell"] = spell
	var aimed: Node = match_node.actors.get(target)
	if aimed != null and aimed.is_foe() and aimed.in_fight(): # the one under the crosshair, not whoever is nearest by then
		item["target"] = target
	items[_next] = item
	_next += 1
	match_node.emit("proposal", {"pid": item["id"], "actor": seat, "about": about, "text": text, "spell": spell}, [seat])
	return ""


## The master asks a hero for a roll without waiting to be asked.
func request(match_node: Node, seat: int) -> String:
	var actor: Node = match_node.actors.get(seat)
	if actor == null or not actor.is_hero() or not actor.can_act():
		return "Выберите героя"
	if not open_of(seat).is_empty():
		return "Сначала разберите прошлую карточку этого героя"
	var item := {"id": _next, "seat": seat, "name": actor.stats["name"], "cls": actor.kind, "about": "", "text": "Проверка по просьбе ведущего", "state": "open"}
	items[_next] = item
	_next += 1
	return ""


## A hero does what the place offers; the plan is on the card, and the master may change it.
func add_situation(match_node: Node, actor: Node, id: String) -> void:
	var entry: Dictionary = Situations.S.ALL[id]
	var hot: bool = match_node.brains.values().any(func(brain: RefCounted) -> bool: return brain.target_id != 0)
	items[_next] = {"id": _next, "seat": actor.id, "name": actor.stats["name"], "cls": actor.kind, "about": "deed", "text": entry["title"], "state": "open",
		"sit": id, "odds": Situations.odds(match_node, actor, id), "answer_by": match_node.tick + (C.ASK_FIGHT_TICKS if hot else C.ASK_TICKS)}
	if entry["skill"] == "stealth":
		items[_next]["mail"] = Mail.rattles(match_node, actor)
	match_node.emit("proposal", {"pid": _next, "actor": actor.id, "about": "deed", "text": entry["title"]}, [actor.id])
	_next += 1


func close(match_node: Node, item: Dictionary, why: String) -> void:
	item["state"] = "cancelled"
	match_node.emit("proposal_done", {"pid": item["id"], "actor": item["seat"], "verdict": "closed", "note": why}, [item["seat"]])


## The verdict of the master on a situation. "" or why it cannot be done now.
func _judge_situation(match_node: Node, item: Dictionary, kind: String, data: Dictionary, note: String) -> String:
	var actor: Node = match_node.actors.get(item["seat"])
	var id: String = item["sit"]
	if kind == "reject":
		item["state"] = "rejected"
		var had: Array = match_node.mission.tried.get_or_add(id, [])
		if item["seat"] not in had:
			had.append(item["seat"])
		match_node.emit("proposal_done", {"pid": item["id"], "actor": item["seat"], "verdict": "rejected", "note": note}, [item["seat"]])
		if id == "talk":
			return match_node.mission.game_master(match_node, "stance", {"value": "refuse"})
		return ""
	var reason: String = "Герой не может действовать" if actor == null or not actor.can_act() else Situations.refusal(match_node, actor, id)
	if reason != "":
		return "Сейчас не выйдет: " + reason
	if kind == "allow":
		item["state"] = "done"
		match_node.emit("proposal_done", {"pid": item["id"], "actor": item["seat"], "verdict": "allowed", "note": note, "effect": "plan"})
		Situations.settle(match_node, actor, id, true, note)
		return ""
	var skill := str(data.get("skill", ""))
	var dc := int(data.get("dc", 0))
	if not Skills.LIST.has(skill) or dc < 5 or dc > 30:
		return "Проверьте навык и СЛ (5–30)"
	item["state"] = "done"
	Situations.resolve(match_node, actor, id, {"skill": skill, "dc": dc, "mode": clampi(int(data.get("mode", 0)), -1, 1), "hidden": bool(data.get("hidden", false)), "note": note})
	return ""


## Every step of "open → rolled → done" happens once; a double click changes nothing.
func judge(match_node: Node, kind: String, data: Dictionary) -> String:
	var item: Dictionary = items.get(int(data.get("pid", 0)), {})
	if item.is_empty():
		return "Такого предложения нет"
	var seat: int = item["seat"]
	var note := clean(str(data.get("note", "")))
	if item.has("sit") and item["state"] == "open" and match_node.phase == "running":
		var own: bool = str(data.get("win", "plan")) != "plan" or str(data.get("lose", "plan")) != "plan"
		if kind == "reject" or kind in ["allow", "check"] and not own:
			return _judge_situation(match_node, item, kind, data, note)
	match kind:
		"reject":
			if item["state"] != "open":
				return "Это предложение уже обработано"
			item["state"] = "rejected"
			match_node.emit("proposal_done", {"pid": item["id"], "actor": seat, "verdict": "rejected", "note": note}, [seat])
		"allow":
			if item["state"] != "open":
				return "Это предложение уже обработано"
			var reason := _able(match_node, item, str(data.get("win", "none")), note)
			if reason == "" and item.has("spell"):
				reason = Wonders.cast(match_node, match_node.actors.get(seat), item)
			if reason == "":
				reason = _perform(match_node, item, str(data.get("win", "none")), note)
			if reason != "":
				return reason
			item["state"] = "done"
			match_node.emit("proposal_done", {"pid": item["id"], "actor": seat, "verdict": "allowed", "note": note, "effect": data.get("win", "none")})
		"check":
			if item["state"] != "open":
				return "Бросок уже сделан" if item["state"] == "rolled" else "Это предложение уже обработано"
			if item.get("asked", false) and match_node.trials.any(func(one: Dictionary) -> bool: return one["hero"] == item["seat"]):
				return "Игрок сейчас проходит эту проверку"
			return _roll(match_node, item, data, note)
		"apply":
			if item["state"] != "rolled":
				return "Сначала назначьте проверку" if item["state"] == "open" else "Это предложение уже обработано"
			var effect: String = item["win"] if item["success"] else item["lose"]
			var reason := _perform(match_node, item, effect, note if note != "" else str(item["note"]))
			if reason != "":
				return reason
			item["state"] = "done"
			var verdict := "resolved" if item["hidden"] else ("success" if item["success"] else "failure")
			match_node.emit("proposal_done", {"pid": item["id"], "actor": seat, "verdict": verdict, "note": item["note"], "effect": effect})
		"cancel":
			if item["state"] not in ["open", "rolled"]:
				return "Это предложение уже обработано"
			item["state"] = "cancelled"
			if item.has("spell"):
				Wonders.undo(match_node, item)
			match_node.emit("proposal_done", {"pid": item["id"], "actor": seat, "verdict": "cancelled", "note": note}, [seat])
	return ""


func _roll(match_node: Node, item: Dictionary, data: Dictionary, note: String) -> String:
	var actor: Node = match_node.actors.get(item["seat"])
	if actor == null or not actor.can_act():
		return "Герой сейчас не может действовать"
	var skill := str(data.get("skill", ""))
	var dc := int(data.get("dc", 0))
	var mode := int(data.get("mode", 0))
	var win := str(data.get("win", "none"))
	var lose := str(data.get("lose", "none"))
	var saves: String = Wonders.Book.ALL[item["spell"]]["save"] if item.has("spell") else ""
	if not (Skills.LIST.has(skill) or skill == "save" and saves != "") or dc < 5 or dc > 30 or not CONSEQUENCES.has(win) or not CONSEQUENCES.has(lose):
		return "Проверьте навык, СЛ (5–30) и последствия"
	var target: Node = target_of(match_node, item)
	if skill == "save" and target == null:
		return "Врагов рядом нет: спасать некому"
	if item.has("spell"):
		var reason := Wonders.cast(match_node, actor, item)
		if reason != "":
			return reason
	var roll: Dictionary
	if skill == "save": # the foe resists the caster, so the hero succeeds when the save fails
		dc = Wonders.dc(match_node, actor)
		roll = match_node.Powers.save(match_node, target, saves, dc, 0, mode < 0, mode > 0)
		if win in ["prone_foe", "surrender"]:
			match_node.Will.turn(match_node, target, roll, match_node.Will.FALL if win == "prone_foe" else match_node.Will.ACT)
		roll["success"] = not roll["saved"]
		roll["bonus"] = roll["bonus"] + roll["bless"]
		item["target"] = target.id
	else:
		var again := func() -> void:
			if item["state"] == "open":
				_checked(match_node, item, data, note)
		if not data.get("hidden", false) and match_node.Trials.asks(match_node, actor, "check." + skill, dc, match_node.Powers.tilt(match_node, actor, skill, mode, target), Skills.title(skill), again):
			item["asked"] = true
			return ""
		_checked(match_node, item, data, note)
		return ""
	_rolled(match_node, item, data, note, roll)
	return ""


## The check itself, by the die or as the player has just played it.
func _checked(match_node: Node, item: Dictionary, data: Dictionary, note: String) -> void:
	item.erase("asked")
	_rolled(match_node, item, data, note, match_node.Powers.check(match_node, match_node.actors.get(item["seat"]), data["skill"], int(data["dc"]), int(data.get("mode", 0)), target_of(match_node, item)))


## What the table and the master are told of it.
func _rolled(match_node: Node, item: Dictionary, data: Dictionary, note: String, roll: Dictionary) -> void:
	var skill := str(data["skill"])
	var dc := Wonders.dc(match_node, match_node.actors.get(item["seat"])) if skill == "save" else int(data["dc"])
	var mode := int(data.get("mode", 0))
	var win := str(data.get("win", "none"))
	var lose := str(data.get("lose", "none"))
	item.merge({"state": "rolled", "skill": skill, "dc": dc, "mode": mode, "hidden": bool(data.get("hidden", false)),
		"win": win, "lose": lose, "note": note, "face": roll["face"], "bonus": roll["bonus"], "success": roll["success"]}, true)
	var audience: Variant = [] if item["hidden"] else null
	match_node.emit("proposal_roll", {"pid": item["id"], "actor": item["seat"], "skill": skill, "face": roll["face"],
		"bonus": roll["bonus"], "dc": dc, "success": item["success"], "hidden": item["hidden"], "target": item.get("target", 0) if skill == "save" else 0}.merged(roll.get("why", {})), audience)


## The foe the proposal is about: the one that was pointed at, else the nearest.
static func target_of(match_node: Node, item: Dictionary) -> Node:
	var aimed: Node = match_node.actors.get(int(item.get("target", 0)))
	return aimed if aimed != null and aimed.is_foe() and aimed.in_fight() else match_node.nearest_foe(match_node.actors.get(int(item["seat"])))


## The object is checked again at the moment of execution.
func _perform(match_node: Node, item: Dictionary, effect: String, note: String) -> String:
	var reason := _able(match_node, item, effect, note)
	if reason != "" or effect == "none":
		return reason
	if effect == "plan":
		Situations.settle(match_node, match_node.actors.get(item["seat"]), item["sit"], item.get("success", true), note)
		return ""
	match_node.queue_effect({"effect": effect, "seat": item["seat"], "by": item["name"], "note": note, "about": item["about"], "target": item.get("target", 0)})
	return ""


## Whether the consequence can happen now; changes nothing.
func _able(match_node: Node, item: Dictionary, effect: String, note: String) -> String:
	if not CONSEQUENCES.has(effect):
		return "Неизвестное последствие"
	if effect == "none":
		return ""
	if effect == "plan":
		if not item.has("sit"):
			return "У своего действия нет готового замысла"
		var doer: Node = match_node.actors.get(item["seat"])
		if doer == null or not doer.can_act():
			return "Герой не может действовать"
		return Situations.refusal(match_node, doer, item["sit"])
	if match_node.phase != "running":
		return "Сцена не запущена"
	if effect == "release_cargo" and (match_node.cargo != "intact" or match_node.queued_effect("release_cargo")):
		return "Верёвка уже порвана"
	var author: Node = match_node.actors.get(item["seat"])
	if effect in ["prone_foe", "damage_foe", "surrender"] and (author == null or match_node.nearest_foe(author) == null):
		return "Врагов не осталось"
	if effect in ["prone_hero", "damage_hero"]:
		var hero: Node = match_node.actors.get(item["seat"])
		if hero == null or hero.dead:
			return "Героя уже нет"
	if effect == "hint" and note == "":
		return "Напишите подсказку в поле пояснения"
	if effect == "open_door" and match_node.mission.gate_open:
		return "Проход уже открыт"
	if effect == "break_brace" and match_node.nearest_brace(author) == "":
		return "Рядом нет целого замка"
	if effect in ["blast", "slow_foe", "blind_foe", "scare_foe", "bind_foe", "charm_foe"] and (author == null or match_node.nearest_foe(author) == null):
		return "Врагов не осталось"
	if effect == "move" and match_node.place_near(item["about"], author) == null:
		return "Некуда перенести: в заявке не выбран объект"
	return ""
