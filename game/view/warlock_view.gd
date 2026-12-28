extends Node
## The warlock's part of the player's screen: what the events look and sound like, where the
## darkness would fall, the lines about the pact and the list «Договор». It decides nothing:
## the rules it draws with are the ones the server asks (core/pact.gd).

const Windows := preload("res://view/windows.gd")
const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Forms := preload("res://core/forms.gd")
const Pact := preload("res://core/pact.gd")
const Stocks := preload("res://core/stocks.gd")
const Marker := preload("res://view/marker.gd")
const Settings := preload("res://view/settings.gd")
const Abyss := preload("res://view/abyss.gd")
const Surge := preload("res://view/surge.gd")
const Bard := preload("res://sim/bard.gd") # only for where a point before a wall is

const PEN := Color(0.94, 0.91, 0.84)
const FLAME := Color(1.0, 0.55, 0.15)

signal opened # the practice yard waits for it

var view: Node

var _box := PanelContainer.new()
var _text := Label.new()
var _page := "" # "" closed, "pact", "gifts"
var _glooms: Dictionary = {} # caster id -> the ball of darkness


func setup(game_view: Node, hud: CanvasLayer) -> void:
	view = game_view
	if not Windows.dress(_box, "panel_dark", 22):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.05, 0.09, 0.92)
		style.border_color = Color(0.5, 0.55, 0.7, 0.7)
		style.set_border_width_all(1)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(12)
		_box.add_theme_stylebox_override("panel", style)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.visible = false
	_text.add_theme_font_size_override("font_size", 16)
	_text.add_theme_color_override("font_color", PEN)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_text)
	hud.add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_box.offset_top += 60
	_box.offset_bottom += 60
	_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN


# --- the pact and its invocations ------------------------------------------------------

func open() -> bool:
	return _page != ""


func toggle() -> void:
	_page = "" if _page != "" else "pact"
	refresh()
	if _page != "":
		opened.emit()


func close() -> void:
	_page = ""
	refresh()


## Digits belong to the list while it is open. Returns whether the key was taken.
func key(event: InputEventKey) -> bool:
	if _page == "":
		return false
	if event.physical_keycode == KEY_ESCAPE:
		close()
		return true
	var number := event.physical_keycode - KEY_0
	if number < 0 or number > 9:
		return false
	var state: Dictionary = view.hero()
	if _page == "gifts":
		var gifts := Pact.GIFTS.keys()
		var index := 9 if number == 0 else number - 1 # ten lines: the last one is 0
		if index < gifts.size():
			view.client.send_command("learn", {"craft": gifts[index]})
	elif number == 4 and event.shift_pressed:
		close()
	elif number == 9:
		_page = "gifts"
		refresh()
	elif number >= 1:
		var lines := actions(state)
		if number <= lines.size():
			view.client.send_command("gift", {"id": lines[number - 1][0]})
	return true


## The lines of the first page that do something: [what is asked of the server, what is read].
static func actions(state: Dictionary) -> Array:
	var pact: Dictionary = state["pact"]
	var out: Array = []
	if "repelling" in pact["gifts"]:
		out.append(["repelling", "Отталкивающий заряд: %s" % ("луч отбрасывает на 3 м" if pact["repel"] else "сейчас придержан")])
	if "blade" in pact["gifts"]:
		out.append(["blade", "Клинок договора ранит: %s" % Pact.HARMS[pact["wound"]]])
	if "vigor" in pact["gifts"]:
		out.append(["vigor", "Мощь исчадия: 12 временных HP за действие, без ячейки"])
	out.append(["rite", "Обряд: %s покоя вернёт ячейку" % Clock.MINUTE + (" — уже был, нужен долгий отдых" if pact["cunning"] else "")])
	return out


## Every frame: the lines follow the snapshot.
func refresh() -> void:
	_shade()
	var state: Dictionary = view.hero()
	if _page != "" and (state.get("kind", "") != "warlock" or state["hp"] <= 0 or view._hud.menu_open()):
		_page = ""
	_box.visible = _page != ""
	if _page == "":
		return
	var pact: Dictionary = state["pact"]
	var lines := PackedStringArray()
	if _page == "pact":
		lines.append("Договор · ячейки III круга: %d из %d" % [state["slots"][2], Stocks.slots_of("warlock")[2]])
		var number := 0
		for line: Array in actions(state):
			number += 1
			lines.append("%d  %s" % [number, line[1]])
		lines.append("9  воззвания: какие есть и какие можно взять")
	else:
		lines.append("Воззвания · вы знаете %d из %d%s" % [pact["gifts"].size(), Pact.KNOWN, ", выбор уже сделан" if pact["pledged"] else ""])
		var number := 0
		for gift: String in Pact.GIFTS:
			number += 1
			var entry: Dictionary = Pact.GIFTS[gift]
			lines.append("%d %s %s — %s" % [number % 10, "»" if gift in pact["gifts"] else "  ", entry["name"], entry["text"]])
		if not pact["pledged"]:
			lines.append("Цифра — взять или вернуть; выбор закроет первое заклинание или удар")
	lines.append("Esc или Shift+%s — закрыть" % Settings.key_name("skill4"))
	_text.text = "\n".join(lines)


# --- lines on the screen ------------------------------------------------------------

func resources(state: Dictionary, tick: float) -> PackedStringArray:
	var pact: Dictionary = state["pact"]
	var lines := PackedStringArray(["Ячейки договора (III)  %d из %d" % [state["slots"][2], Stocks.slots_of("warlock")[2]]])
	if state["slots"][2] == 0:
		lines.append("Их вернёт короткий отдых")
	if pact["cursed"] == 0:
		lines.append("Сглаз помешает: %s (Shift+%s)" % [Pact.ABILITIES[pact["hexing"]], Settings.key_name("skill1")])
	if pact["rite"] > tick:
		lines.append("Обряд: ещё %d с, не нападайте" % ceili((pact["rite"] - tick) / C.TPS))
	if pact["dooming"]:
		lines.append("Мистическая кара — в следующий удар клинком")
	return lines


func abilities(state: Dictionary, main: String, bonus: String, dodge: String) -> String:
	var pact: Dictionary = state["pact"]
	var k: Callable = view.skill_key
	var way: String = Pact.WAYS[state["weapon"]]["short"]
	var third := "Кара: %s" % ("ДА" if pact["dooming"] else "нет") if state["weapon"] == "blade" and "smite" in pact["gifts"] else "Лучи"
	return "ЛКМ %s%s    %s Сглаз%s    %s Тьма (Shift — внушить)    %s %s (Shift — удержать)    %s %s (Shift — договор)    %s" % [way, main if pact["beams"] == 0 else ": ещё %d" % pact["beams"],
		k.call(1), bonus, k.call(2), k.call(3), third, k.call(4), "Сменить" if Pact.ways(pact["gifts"]).size() > 1 else "Оружие", dodge]


## While beams wait for a target the crosshair says so.
func beams_line(state: Dictionary) -> String:
	var left: int = state["pact"]["beams"]
	return "" if left == 0 else "Ещё %d %s · ЛКМ по другой цели направит %s" % [left, "луч" if left == 1 else "луча", "его" if left == 1 else "следующий"]


## Whom the book would hold on the brink from here, or "".
func fading(state: Dictionary) -> String:
	if state["kind"] != "warlock" or "tome" not in state["pact"]["gifts"]:
		return ""
	var near := C.SPARE_RANGE
	var found := ""
	for id: int in view.figures:
		var other: Dictionary = view.figures[id].data
		if other.get("dying", false) and view.figures[id].visible and (other["pos"] as Vector3).distance_to(state["pos"]) <= near:
			near = (other["pos"] as Vector3).distance_to(state["pos"])
			found = other["name"]
	return found


func word(by: int, to: int) -> void:
	if view.figures.has(by) and view.figures.has(to):
		view.figures[by].cast("tempt")
		view.add_child(Abyss.whisper(_chest(by, 1.6), _chest(to, 0.4), _look(by), _bright()))
	view._sfx.play("abyss_whisper")


# --- where it would land ----------------------------------------------------------------

## Fills `shown` the way the server will act. See game_view._place.
func place(shown: Dictionary, number: int, aim: Dictionary) -> void:
	var state: Dictionary = view.hero()
	var me: Node3D = view.figures[state["id"]]
	var eye := _eye(me)
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var color := Abyss.tone(me.look)
	if number == 2:
		var goal: Vector3 = aim["aim"]
		if view.figures.has(aim["target"]):
			goal = view.figures[aim["target"]].position + Vector3(0, 0.1, 0)
		shown["aim"] = goal
		if eye.distance_to(goal) > C.GLOOM_RANGE:
			shown["reason"] = "Слишком далеко: до %d м" % C.GLOOM_RANGE
		var center := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)), goal)
		view._marker.ball(center, C.GLOOM_RADIUS, Marker.BAD if shown["reason"] != "" else color)
		view._caught(shown, func(other: Node) -> bool: return center.distance_to(_eye(other)) < C.GLOOM_RADIUS)
		var blind: PackedStringArray = shown["friends"]
		var sees: bool = "sight" in state.get("pact", {}).get("gifts", []) # others borrow this darkness from their blood
		if sees:
			blind = PackedStringArray(Array(blind).filter(func(name: String) -> bool: return name != "вас"))
			shown["friends"] = blind
		shown["note"] = "Тьма: внутрь и наружу видите только вы" + ("" if blind.is_empty() else "\nОслепит своих: " + ", ".join(blind))
		if not sees:
			shown["note"] = "Тьма: не видит никто, и вы тоже" + ("" if blind.is_empty() else "\nОслепит своих: " + ", ".join(blind))
		return
	if not view.figures.has(aim["target"]):
		shown["reason"] = "Наведите на человека"
		return
	var foe: Node3D = view.figures[aim["target"]]
	var there := _eye(foe)
	if not _human(foe):
		shown["reason"] = "%s — не человек: удержать нельзя" % foe.data["name"]
	elif eye.distance_to(there) > C.HOLD_RANGE:
		shown["reason"] = "Слишком далеко: до %d м" % C.HOLD_RANGE
	view._marker.ring(foe.position, 0.7, Marker.BAD if shown["reason"] != "" else color)
	if shown["reason"] != "":
		return
	shown["ids"].append(aim["target"])
	var second: Node3D = null
	for id: int in view.figures if state["kind"] == "warlock" else {}: # a second one needs a slot of the third circle
		var other: Node3D = view.figures[id]
		if other == foe or not view._is_foe(other) or not _human(other) or other.data["hp"] <= 0 or eye.distance_to(_eye(other)) > C.HOLD_RANGE \
				or not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, _eye(other), C.SOLID)).is_empty():
			continue
		if second == null or other.position.distance_to(foe.position) < second.position.distance_to(foe.position):
			second = other
	shown["note"] = "Удержание личности: %s" % foe.data["name"]
	if second != null:
		shown["ids"].append(second.data["id"])
		view._marker.ring(second.position, 0.6, color)
		shown["note"] += " и %s" % second.data["name"]
	shown["note"] += "\nСпасбросок МУД или не шевельнутся; вблизи по ним только криты"


static func _eye(figure: Node3D) -> Vector3:
	return figure.position + Vector3(0, Forms.eyes(figure.data), 0)


static func _human(figure: Node3D) -> bool:
	return C.MONSTERS.get(figure.data["kind"], {}).get("type", "") == "humanoid"


# --- darkness ---------------------------------------------------------------------------

## Whether the player's hero cannot see that figure through the balls there are now.
func hides(other: Node3D) -> bool:
	var state: Dictionary = view.hero()
	if _glooms.is_empty() or state.is_empty() or other.data["id"] == state["id"]:
		return false
	var me: Node3D = view.figures[state["id"]]
	var eye := _eye(me)
	var there := _eye(other)
	return not _pierces(state, eye.distance_to(there)) and Pact.veiled(eye, there, _balls())


## Whether the hero stands in the dark and sees nothing at all.
func blinds() -> bool:
	var state: Dictionary = view.hero()
	if _glooms.is_empty() or state.is_empty() or _pierces(state, 0.0):
		return false
	var eye := _eye(view.figures[state["id"]])
	return _balls().any(func(ball: Array) -> bool: return eye.distance_to(ball[0]) < ball[1])


static func _pierces(state: Dictionary, away: float) -> bool:
	return state["kind"] == "warlock" and "sight" in state["pact"]["gifts"] and away <= C.DEVIL_SIGHT


func _balls() -> Array:
	return _glooms.values().map(func(entry: Dictionary) -> Array: return [entry["at"], C.GLOOM_RADIUS])


## The balls follow the snapshot, and so does what may be seen in them.
func _shade() -> void:
	var seen: Array = []
	var state: Dictionary = view.hero()
	var clear: bool = view.master or not state.is_empty() and _pierces(state, 0.0)
	for hazard: Dictionary in view.client.snap.get("mission", {}).get("hazards", []):
		if hazard["kind"] != "gloom":
			continue
		var id: int = -int(hazard["id"])
		seen.append(id)
		if _glooms.has(id) and (_glooms[id]["at"] != hazard["from"] or _glooms[id]["clear"] != clear):
			_glooms[id]["node"].queue_free()
			_glooms.erase(id)
		if not _glooms.has(id):
			var node := Abyss.gloom(hazard["from"], view.figures[id].look if view.figures.has(id) else "bell", clear)
			view.add_child(node)
			_glooms[id] = {"at": hazard["from"], "clear": clear, "node": node}
	for id: int in _glooms.keys():
		if id not in seen:
			_glooms[id]["node"].queue_free()
			_glooms.erase(id)
	for id: int in view.figures:
		view.figures[id].visible = not hides(view.figures[id]) and not view._tome.hides(view.figures[id])


# --- what has happened ----------------------------------------------------------------

func _bright() -> bool:
	return Settings.read("flashes")


func _look(id: int) -> String:
	return view.figures[id].look if view.figures.has(id) else "bell"


func _chest(id: int, high := 1.2) -> Vector3:
	return view.figures[id].position + Vector3(0, high, 0) if view.figures.has(id) else Vector3.ZERO


## Returns whether the event was the warlock's own.
func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	var figure: Node = view.figures.get(actor)
	var hud: Node = view._hud
	var who: String = view._who(actor)
	var look := _look(actor)
	match event["kind"]:
		"ray":
			if figure != null and not (data["kind"] == "blast" and data["shot"] == 1 and actor == view._my_id() and view._predictor.active()): # that one has moved already
				figure.swing("ray" if data["kind"] == "rays" else "beam")
			var start: Vector3 = figure.hand_at(data["from"]) if figure != null else data["from"]
			if data["kind"] == "rays":
				view.add_child(Abyss.ray(start, data["to"], look, _bright()))
				view._sfx.play("abyss_ray")
			else:
				view.add_child(Abyss.beam(start, data["to"], look, data["shot"], _bright()))
				view.add_child(Abyss.strike(data["to"], start, look, _bright(), 0.75))
				view._sfx.play("abyss_beam")
		"repel":
			if data["far"] > 0.2:
				view.add_child(Abyss.ripple(data["from"], _chest(actor, 0.0), look))
				hud.add_log("  %s: отброшен на %s м" % [view._who(data["target"]), ("%.1f" % data["far"]).replace(".", ",")])
		"hex":
			if figure != null:
				figure.cast("curse")
				view.add_child(Abyss.strike(_chest(data["target"], 1.5), figure.position, look, _bright(), 1.2))
			hud.add_log("%s: Сглаз%s — %s, помеха проверкам: %s" % [who, " переходит" if data["moved"] else "", view._who(data["target"]), Pact.ABILITIES[data["ability"]]])
			view._float_text(data["target"], "сглаз", Abyss.tone(look))
			view._sfx.play("abyss_curse")
		"darkness":
			if figure != null:
				figure.cast("smother")
			hud.add_log("%s: Тьма" % who)
			view._sfx.play("abyss_dark")
		"suggest":
			if figure != null:
				figure.cast("tempt")
				view.add_child(Abyss.whisper(_chest(actor, 1.6), _chest(data["target"], 1.6), look, _bright()))
			hud.add_log("%s: Внушение · %s: спасбросок МУД %d + %d против СЛ %d · %s" % [who, view._who(data["target"]), data["face"], data["bonus"], data["dc"],
				"не слушает" if data["saved"] else data["immune"] if data["immune"] != "" else "уходит"])
			if data["saved"] or data["immune"] != "": # otherwise the condition itself says so
				view._float_text(data["target"], "не слушает", Color(0.85, 0.85, 0.9))
			view._sfx.play("abyss_whisper")
		"hold":
			if figure != null:
				figure.cast("clench")
			hud.add_log("%s: Удержание личности, спасбросок МУД против СЛ %d" % [who, data["dc"]])
			for victim: Dictionary in data["victims"]:
				var id: int = victim["actor"]
				hud.add_log("  %s: %d + %d · %s" % [view._who(id), victim["face"], victim["bonus"] + victim["bless"], "вырвался" if victim["saved"] else "не шевелится"])
				if victim["saved"]: # otherwise the condition itself says so
					view._float_text(id, "вырвался", Color(0.85, 0.85, 0.9))
				elif view.figures.has(id):
					view.add_child(Abyss.grasp(view.figures[id].position, float(C.MONSTERS.get(view.figures[id].kind, {}).get("radius", C.ACTOR_RADIUS)), 1.8, look))
			view._sfx.play("abyss_hold")
		"rebuke":
			if figure != null:
				figure.cast("curse")
			if view.figures.has(data["target"]):
				var foe: Node3D = view.figures[data["target"]]
				view.add_child(Surge.unleash(foe.position, "fire", _bright()))
				view.add_child(Abyss.strike(_chest(data["target"]), _chest(actor), look, _bright(), 1.4))
			view._sfx.play("abyss_rebuke")
		"forge":
			if figure != null:
				figure.cast("draw_blade")
				view.add_child(Abyss.forge(figure.hand_at(_chest(actor)), look))
			hud.add_log("%s: клинок договора в руке" % who)
			view._sfx.play("abyss_forge")
		"boon", "vigor":
			if figure != null:
				view.add_child(Abyss.boon(figure.position, look, _bright()))
			hud.add_log("%s: %s, +%d временных HP" % [who, "Благословение Тёмного" if event["kind"] == "boon" else "Мощь исчадия", data["amount"]])
			view._float_text(actor, "+%d врем." % data["amount"], Abyss.tone(look))
			view._sfx.play("abyss_boon")
		"rite":
			if data["state"] == "begun" and figure != null:
				figure.cast("curse")
			hud.add_log("%s: %s" % [who, {"begun": "обряд начат, " + Clock.MINUTE + " без ударов и ран", "broken": "обряд прерван, начните заново", "done": "обряд завершён, ячейка договора вернулась"}[data["state"]]])
			if data["state"] != "begun" and actor == view._my_id():
				hud.toast("Обряд прерван" if data["state"] == "broken" else "Ячейка договора вернулась")
			view._sfx.play("abyss_curse" if data["state"] != "done" else "abyss_boon")
		_:
			return false
	return true


## What a hit of the warlock adds to the line in the log.
static func extras(data: Dictionary) -> String:
	var out := ""
	if data.has("hex"):
		out += " · сглаз +%dd6" % data["hex"].size()
	if data.has("doom"):
		out += " · Мистическая кара: %dd8 = %d" % [data["doom"].size(), data["doom"].reduce(func(sum: int, face: int) -> int: return sum + face, 0)]
	return out
