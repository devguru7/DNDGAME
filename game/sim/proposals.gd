extends RefCounted
## "I want to try…": a hero proposes, the game master rules. Text is only ever displayed,
## never executed; consequences come from a fixed list of permitted operations.

const Skills := preload("res://core/skills.gd")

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
	"blind_foe": "Враг ослеплён на 6 с",
	"scare_foe": "Враг боится героя 12 с",
	"bind_foe": "Враг опутан на 12 с",
	"charm_foe": "Враг не трогает героя 12 с",
	"move": "Перенести героя к объекту",
}
const ABOUT := {"": "обстановка", "guard": "враг", "rope": "верёвка", "brace": "замок", "mirror": "зеркало", "mechanic": "механик"}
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


func add(match_node: Node, seat: int, about: String, text: String) -> String:
	var actor: Node = match_node.actors.get(seat)
	text = clean(text)
	if text.is_empty():
		return "Опишите, что вы делаете"
	if not ABOUT.has(about):
		return "Неизвестный объект"
	if not open_of(seat).is_empty():
		return "Мастер ещё не ответил на прошлое предложение"
	var item := {"id": _next, "seat": seat, "name": actor.stats["name"], "cls": actor.kind, "about": about, "text": text, "state": "open"}
	items[_next] = item
	_next += 1
	match_node.emit("proposal", {"pid": item["id"], "actor": seat, "about": about, "text": text}, [seat])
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


## Every step of "open → rolled → done" happens once; a double click changes nothing.
func judge(match_node: Node, kind: String, data: Dictionary) -> String:
	var item: Dictionary = items.get(int(data.get("pid", 0)), {})
	if item.is_empty():
		return "Такого предложения нет"
	var seat: int = item["seat"]
	var note := clean(str(data.get("note", "")))
	match kind:
		"reject":
			if item["state"] != "open":
				return "Это предложение уже обработано"
			item["state"] = "rejected"
			match_node.emit("proposal_done", {"pid": item["id"], "actor": seat, "verdict": "rejected", "note": note}, [seat])
		"allow":
			if item["state"] != "open":
				return "Это предложение уже обработано"
			var reason := _perform(match_node, item, str(data.get("win", "none")), note)
			if reason != "":
				return reason
			item["state"] = "done"
			match_node.emit("proposal_done", {"pid": item["id"], "actor": seat, "verdict": "allowed", "note": note, "effect": data.get("win", "none")})
		"check":
			if item["state"] != "open":
				return "Бросок уже сделан" if item["state"] == "rolled" else "Это предложение уже обработано"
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
	if not Skills.LIST.has(skill) or dc < 5 or dc > 30 or not CONSEQUENCES.has(win) or not CONSEQUENCES.has(lose):
		return "Проверьте навык, СЛ (5–30) и последствия"
	var roll: Dictionary = match_node.Powers.check(match_node, actor, skill, dc, mode, match_node.nearest_foe(actor))
	item.merge({"state": "rolled", "skill": skill, "dc": dc, "mode": mode, "hidden": bool(data.get("hidden", false)),
		"win": win, "lose": lose, "note": note, "face": roll["face"], "bonus": roll["bonus"], "success": roll["success"]}, true)
	var audience: Variant = [] if item["hidden"] else null
	match_node.emit("proposal_roll", {"pid": item["id"], "actor": item["seat"], "skill": skill, "face": roll["face"],
		"bonus": roll["bonus"], "dc": dc, "success": item["success"], "hidden": item["hidden"]}, audience)
	return ""


## The object is checked again at the moment of execution.
func _perform(match_node: Node, item: Dictionary, effect: String, note: String) -> String:
	if not CONSEQUENCES.has(effect):
		return "Неизвестное последствие"
	if effect == "none":
		return ""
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
	match_node.queue_effect({"effect": effect, "seat": item["seat"], "by": item["name"], "note": note, "about": item["about"]})
	return ""
