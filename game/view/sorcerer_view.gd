extends Node
## The sorcerer's part of the player's screen: what the events look and sound like, where
## a changed spell would land before it is cast, the lines about points and Metamagic, and
## the small list «Источник магии». It decides nothing; the rules it draws with are the
## same functions the server asks (core/sorcery.gd).

const Windows := preload("res://view/windows.gd")
const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Forms := preload("res://core/forms.gd")
const HandView := preload("res://view/hand_view.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Landing := preload("res://core/landing.gd")
const Marker := preload("res://view/marker.gd")
const Settings := preload("res://view/settings.gd")
const Sorcerer := preload("res://sim/sorcerer.gd") # only for where a mouth is
const Surge := preload("res://view/surge.gd")

const CIRCLES := ["I", "II", "III"]
const PEN := Color(0.94, 0.91, 0.84)

var view: Node

var _box := PanelContainer.new()
var _text := Label.new()
var _page := "" # "" closed, "font", "crafts"


func setup(game_view: Node, hud: CanvasLayer) -> void:
	view = game_view
	if not Windows.dress(_box, "panel_dark", 22):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.10, 0.07, 0.13, 0.9)
		style.border_color = Color(Surge.CRAFT, 0.7)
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
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16) # the only side where nothing is written
	_box.offset_top += 60
	_box.offset_bottom += 60
	_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN


# --- the list of points and options ----------------------------------------------------

func open() -> bool:
	return _page != ""


func toggle() -> void:
	_page = "" if _page != "" else "font"
	refresh()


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
	if number < 1 or number > 9:
		return false
	if _page == "font":
		if number <= Sorcery.SLOT_PRICE.size():
			view.client.send_command("font", {"circle": number, "undo": event.shift_pressed})
		elif number == 4 and event.shift_pressed:
			close()
		elif number == 4:
			_page = "crafts"
			refresh()
	elif number <= Sorcery.CRAFTS.size():
		view.client.send_command("learn", {"craft": Sorcery.CRAFTS.keys()[number - 1]})
	return true


## Every frame: the numbers follow the snapshot.
func refresh() -> void:
	var state: Dictionary = view.hero()
	if _page != "" and (state.get("kind", "") != "sorcerer" or state["hp"] <= 0 or view._hud.menu_open()):
		_page = ""
	_box.visible = _page != ""
	if _page == "":
		return
	var magic: Dictionary = state["sorcery"]
	var lines := PackedStringArray()
	if _page == "font":
		lines.append("Источник магии · очков %d из %d" % [magic["points"], view.most(state, "points")])
		for i in Sorcery.SLOT_PRICE.size():
			lines.append("%d  ячейка %s круга за %d очка%s" % [i + 1, CIRCLES[i], Sorcery.SLOT_PRICE[i], "" if magic["points"] >= Sorcery.SLOT_PRICE[i] else " — не хватает"] if Sorcery.SLOT_PRICE[i] < 5
				else "%d  ячейка %s круга за %d очков%s" % [i + 1, CIRCLES[i], Sorcery.SLOT_PRICE[i], "" if magic["points"] >= Sorcery.SLOT_PRICE[i] else " — не хватает"])
		lines.append("     бонусным действием, до долгого отдыха")
		lines.append("Shift + 1, 2, 3  вернуть ячейку: +1, +2, +3 очка")
		lines.append("4  приёмы метамагии: %s" % names(magic["known"]))
	else:
		lines.append("Приёмы метамагии · вы знаете два" + (", выбор уже сделан" if magic["crafted"] else ""))
		var number := 0
		for craft: String in Sorcery.CRAFTS:
			number += 1
			var entry: Dictionary = Sorcery.CRAFTS[craft]
			lines.append("%d %s %s (%d) — %s" % [number, "»" if craft in magic["known"] else "  ", entry["name"], entry["cost"], entry["text"]])
		if not magic["crafted"]:
			lines.append("Цифра — выучить вместо более давнего из двух")
	lines.append("%s или Shift+%s — закрыть" % ["Esc", Settings.key_name("skill4")])
	_text.text = "\n".join(lines)


static func names(crafts: Array) -> String:
	return ", ".join(PackedStringArray(crafts.map(func(craft: String) -> String: return str(Sorcery.CRAFTS[craft]["name"]))))


# --- lines on the screen ------------------------------------------------------------

func resources(state: Dictionary, tick: float) -> PackedStringArray:
	var magic: Dictionary = state["sorcery"]
	var lines := PackedStringArray(["Очки чародейства  %d из %d" % [magic["points"], view.most(state, "points")],
		"Стихия: %s (Shift+%s — другая)" % [Sorcery.ELEMENTS[magic["element"]]["name"], Settings.key_name("skill1")]])
	if magic["innate"] > tick:
		lines.append("Врождённая магия: %d с" % ceili((magic["innate"] - tick) / C.TPS))
	return lines


func abilities(state: Dictionary, main: String, bonus: String, dodge: String) -> String:
	var magic: Dictionary = state["sorcery"]
	var k: Callable = view.skill_key
	return "ЛКМ Вспышка%s    %s Сфера    %s %s (Shift%s — кровь ×%d)%s    %s Шар (Shift — Ужас)    %s Приём%s (Shift — источник)    %s" % [main, k.call(1), k.call(2),
		"Выдохнуть" if state.get("breath", "") != "" and state["conc"] == "breath" else "Дыхание", " или %s" % Settings.key_name("quick") if view._aiming.new_way() else "", magic["innates"], bonus, k.call(3), k.call(4),
		"" if magic["craft"].is_empty() else " готов", dodge]


## What the readied options will do to a spell, said before it is cast.
static func changes(spell: String, magic: Dictionary) -> String:
	var said := PackedStringArray()
	for craft: String in magic["craft"]:
		var why := Sorcery.misfit(craft, spell, magic["element"])
		said.append("%s (−%d)" % [Sorcery.CRAFTS[craft]["name"], Sorcery.CRAFTS[craft]["cost"]] if why == "" else "%s не подойдёт: %s" % [Sorcery.CRAFTS[craft]["name"], why])
	return "" if said.is_empty() else "\nМетамагия: " + " · ".join(said)


## The line under the crosshair while an option is ready and nothing is held.
func ready_line(state: Dictionary) -> String:
	var magic: Dictionary = state["sorcery"]
	if magic["craft"].is_empty():
		return ""
	var fits := PackedStringArray()
	for entry: Array in [["sorcerous_burst", "ЛКМ"], ["chromatic_orb", Settings.key_name("skill1")], ["dragon_breath", Settings.key_name("skill2")], ["sorcerer_fireball", Settings.key_name("skill3")], ["dread", "Shift+" + Settings.key_name("skill3")]]:
		if magic["craft"].any(func(craft: String) -> bool: return Sorcery.misfit(craft, entry[0], magic["element"]) == ""):
			fits.append(entry[1])
	return "%s наготове · изменит: %s" % [names(magic["craft"]), ", ".join(fits) if not fits.is_empty() else "ничего, смените стихию"]


# --- where it would land ----------------------------------------------------------------

func breathing(state: Dictionary) -> bool:
	return state["conc"] == "breath" and state.get("breath", "") != ""


## Fills `shown` the way the server will act. See game_view._place.
func place(shown: Dictionary, number: int, alt: bool, aim: Dictionary, yaw: float) -> void:
	var state: Dictionary = view.hero()
	var magic: Dictionary = state["sorcery"]
	var me: Node3D = view.figures[state["id"]]
	var eye := me.position + Vector3(0, Forms.eyes(state), 0)
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var dir := Vector3(-sin(yaw), 0, -cos(yaw))
	if number == 1:
		_place_orb(shown, magic, eye, aim, space)
	elif number == 2:
		_place_cone(shown, me, dir, C.BREATH_LENGTH, state["breath"], [], space)
		shown["note"] += "\nДыхание: %dd6 %s, спасбросок ЛОВ — половина" % [3, Sorcery.ELEMENTS[state["breath"]]["by"]]
	elif alt:
		var used := Sorcery.applied(magic["craft"], "dread", magic["element"])
		_place_cone(shown, me, dir, C.DREAD_LENGTH, "", used, space)
		shown["note"] += "\nСпасбросок МУД или бегут прочь" + changes("dread", magic)
	else:
		_place_ball(shown, magic, eye, aim, space)


func _place_orb(shown: Dictionary, magic: Dictionary, eye: Vector3, aim: Dictionary, space: PhysicsDirectSpaceState3D) -> void:
	var reach := Sorcery.reach("chromatic_orb", Sorcery.applied(magic["craft"], "chromatic_orb", magic["element"]))
	var tone := Surge.tone(magic["element"])
	var wrong := Sorcery.wrong_element("chromatic_orb", magic["element"])
	if shown.has("shot"): # the way there is known already
		shown["reason"] = wrong if wrong != "" else shown["reason"]
		if shown["reason"] == "" and shown["target"] != 0:
			shown["note"] += _leap(view.figures[shown["target"]], tone)
		shown["note"] += changes("chromatic_orb", magic)
		return
	if not view.figures.has(aim["target"]):
		shown["reason"] = "Наведите на врага"
		return
	var foe: Node3D = view.figures[aim["target"]]
	var chest: Vector3 = foe.position + Vector3(0, 1.5, 0)
	shown["reason"] = wrong
	if shown["reason"] == "" and eye.distance_to(chest) > reach:
		shown["reason"] = "Слишком далеко: до %d м" % reach
	elif shown["reason"] == "" and aim["blocked"]:
		shown["reason"] = "Преграда на пути"
	view._marker.ring(foe.position, 0.7, Marker.BAD if shown["reason"] != "" else tone)
	if shown["reason"] != "":
		return
	shown["ids"].append(aim["target"])
	shown["note"] = "Цветная сфера · 3d8 %s" % Sorcery.ELEMENTS[magic["element"]]["by"]
	shown["note"] += _leap(foe, tone)
	shown["note"] += changes("chromatic_orb", magic)


## To whom the orb leaps from this foe, "" when there is nobody.
func _leap(foe: Node3D, tone: Color) -> String:
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var chest: Vector3 = foe.position + Vector3(0, 1.5, 0)
	var next := 0
	for id: int in view.figures:
		var other: Node3D = view.figures[id]
		if other == foe or not view._is_foe(other) or other.data["dead"] or other.data["captured"] or foe.position.distance_to(other.position) > C.ORB_LEAP \
				or not Landing.clear(space, chest, other.position + Vector3(0, 1.5, 0)):
			continue
		if next == 0 or foe.position.distance_to(other.position) < foe.position.distance_to(view.figures[next].position):
			next = id
	if next == 0:
		return ""
	view._marker.ring(view.figures[next].position, 0.45, Color(tone, 0.6))
	return "\nДве одинаковые кости — перескочит: %s" % view._who(next)


func _place_ball(shown: Dictionary, magic: Dictionary, eye: Vector3, aim: Dictionary, space: PhysicsDirectSpaceState3D) -> void:
	var used := Sorcery.applied(magic["craft"], "sorcerer_fireball", magic["element"])
	var element := Sorcery.element_of("sorcerer_fireball", used, magic["element"])
	var goal: Vector3 = aim["aim"]
	if view.figures.has(aim["target"]):
		goal = view.figures[aim["target"]].position + Vector3(0, 0.9, 0)
	shown["aim"] = goal
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID))
	var center: Vector3 = goal if wall.is_empty() else wall["position"]
	center -= (center - eye).normalized() * 0.15
	var far := eye.distance_to(goal) > Sorcery.reach("sorcerer_fireball", used)
	shown["reason"] = "Слишком далеко" if far else ""
	view._marker.ball(center, C.FIREBALL_RADIUS, Marker.BAD if far else Surge.tone(element))
	_sort(shown, used, center, func(other: Node) -> bool:
		var body: float = float(C.MONSTERS[other.data["kind"]]["radius"]) if C.MONSTERS.has(other.data["kind"]) else C.ACTOR_RADIUS
		return center.distance_to(view._at(other, 0.9)) <= C.FIREBALL_RADIUS + body \
			and (Landing.clear(space, center, view._at(other, 1.5)) or Landing.clear(space, center, view._at(other, 0.4))))
	shown["note"] += "\nШар: 8d6 %s" % Sorcery.ELEMENTS[element]["by"] + changes("sorcerer_fireball", magic)


func _place_cone(shown: Dictionary, me: Node3D, dir: Vector3, length: float, element: String, used: Array, space: PhysicsDirectSpaceState3D) -> void:
	var tip := Sorcerer.mouth(me.position, Forms.height(me.data))
	view._marker.cone(me.position, dir, length, Surge.tone(element) if element != "" else Color(0.72, 0.45, 1.0))
	_sort(shown, used, me.position, func(other: Node) -> bool: return other != me and in_cone(space, tip, dir, length, other))


func in_cone(space: PhysicsDirectSpaceState3D, tip: Vector3, dir: Vector3, length: float, other: Node) -> bool:
	return not other.data["falling"] and Sorcery.in_cone(tip, dir, length, view._at(other, 1.0), C.MONSTERS.get(other.kind, Forms.of(other.data)).get("radius", C.ACTOR_RADIUS)) \
		and (Landing.clear(space, tip, view._at(other, 1.5)) or Landing.clear(space, tip, view._at(other, 0.5)))


## Who is caught, who of them is spared and who will find it hardest to escape.
func _sort(shown: Dictionary, used: Array, center: Vector3, inside: Callable) -> void:
	view._caught(shown, inside)
	if "careful" in used:
		var people: Array = []
		for id: int in shown["ids"]:
			if not view._is_foe(view.figures[id]):
				people.append([id, view.figures[id].data["hp"], C.HEROES.has(view.figures[id].kind)])
		var kept := Sorcery.spared(view._my_id(), people)
		if not kept.is_empty():
			var called := PackedStringArray()
			for id: int in kept:
				var name: String = "вас" if id == view._my_id() else str(view.figures[id].data["name"])
				called.append(name)
				shown["friends"].erase(name)
				view._marker.ring(view.figures[id].position, 0.72, Surge.CRAFT)
			var hurt := PackedStringArray()
			for id: int in shown["ids"]:
				if id not in kept:
					hurt.append(str(view.figures[id].data["name"]) + ("" if view._is_foe(view.figures[id]) else " (СВОЙ)"))
			shown["spared"] = kept
			shown["note"] = "Заденет: %s · сбережёт: %s" % [", ".join(hurt) if not hurt.is_empty() else "никого", ", ".join(called)]
	if "heightened" in used:
		var foes: Array = []
		for id: int in shown["ids"]:
			if view._is_foe(view.figures[id]):
				foes.append([id, center.distance_to(view.figures[id].position)])
		var chief := Sorcery.pressed(foes)
		if chief != 0:
			view._marker.ring(view.figures[chief].position, 0.72, Surge.CRAFT)
			shown["note"] += " · с помехой: " + str(view._who(chief))


## Somebody else holds the breath: whom it would reach if E were pressed now.
func breath_prompt(state: Dictionary) -> String:
	var me: Node3D = view.figures[state["id"]]
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var dir := Vector3(-sin(view.yaw_now()), 0, -cos(view.yaw_now()))
	var tip := Sorcerer.mouth(me.position, Forms.height(state))
	var reached := PackedStringArray()
	for id: int in view.figures:
		var other: Node = view.figures[id]
		if other == me or other.data["dead"] or other.data["captured"] or not view._is_foe(other) and not view.client.snap.get("friendly", true) or not in_cone(space, tip, dir, C.BREATH_LENGTH, other):
			continue
		reached.append(str(other.data["name"]) + ("" if view._is_foe(other) else " (СВОЙ)"))
	return "%s — выдохнуть дыхание дракона, %s\n%s" % [Settings.key_name("use"), Sorcery.ELEMENTS[state["breath"]]["name"],
		"Заденет: " + ", ".join(reached) if not reached.is_empty() else "Перед вами никого: подойдите на %s м" % str(C.BREATH_LENGTH).replace(".", ",")]


# --- what has happened ----------------------------------------------------------------

func _bright() -> bool:
	return Settings.read("flashes")


## From the open hand that threw it, wherever the figure holds it now.
func _hand(actor: int, otherwise: Vector3) -> Vector3:
	return view.figures[actor].palm_at(otherwise) if view.figures.has(actor) else otherwise


## Returns whether the event was the sorcerer's own.
func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	var figure: Node = view.figures.get(actor)
	var hud: Node = view._hud
	var who: String = view._who(actor)
	match event["kind"]:
		"burst":
			if not data["quiet"]:
				view._swing(actor)
			view.add_child(Surge.bolt(_hand(actor, data["from"]), data["to"], data["element"], 1.0, 40.0, _bright()))
			view._sfx.play("surge_" + data["element"])
		"orb":
			if data["leap"] == 0 and figure != null:
				figure.cast("launch")
			var start: Vector3 = _hand(actor, data["from"]) if data["leap"] == 0 else data["from"]
			view.add_child(Surge.bolt(start, data["to"], data["element"], 1.9, 26.0, _bright(), 0.34 * data["leap"]))
			if data["leap"] > 0:
				hud.add_log("  Сфера перескакивает: %s" % view._who(data["target"]))
			view._sfx.play("surge_" + data["element"])
		"breath":
			if figure != null:
				figure.cast("lay" if data["target"] != actor else "press")
			hud.add_log("%s: Дыхание дракона (%s) — %s, %s, пока держит" % [who, Sorcery.ELEMENTS[data["element"]]["name"], view._who(data["target"]), Clock.A_MINUTE])
			view._float_text(data["target"], "дыхание дракона", Surge.tone(data["element"]))
			if data["target"] == view._my_id():
				hud.toast("В груди дыхание дракона: %s — выдохнуть" % Settings.key_name("skill2" if data["target"] == actor else "use"))
			view._sfx.play("surge_blood")
		"exhale":
			if figure != null:
				figure.exhale()
			view.add_child(Surge.exhale(data["from"], data["dir"], data["element"], _bright(), data.get("shape", "cone")))
			view._jolt(data["from"], 0.4)
			hud.add_log("%s выдыхает: %s" % [who, Sorcery.ELEMENTS[data["element"]]["name"]])
			view._sfx.play("surge_breath")
			view._sfx.play("surge_" + data["element"])
		"dread":
			if figure != null:
				figure.cast("dread")
				view.add_child(Surge.dread(figure.position, data["dir"], _bright()))
			hud.add_log("%s: Ужас, спасбросок МУД против СЛ %d" % [who, data["dc"]])
			for victim: Dictionary in data["victims"]:
				if victim.get("spared", false):
					hud.add_log("  %s: сбережён" % view._who(victim["actor"]))
					_spare(victim["actor"])
					continue
				hud.add_log("  %s: %s%s" % [view._who(victim["actor"]), HandView.thrown(victim), "не дрогнул" if victim["saved"] else "бежит в ужасе"])
				if victim["saved"]:
					view._float_text(victim["actor"], "не дрогнул", Color(0.85, 0.85, 0.9))
			if data["victims"].is_empty():
				hud.add_log("  Перед вами никого не было" if actor == view._my_id() else "  Никого не задело")
			view._sfx.play("surge_dread")
		"dread_save":
			hud.add_log("  %s: спасбросок МУД %d + %d против СЛ %d · %s" % [who, data["face"], data["bonus"], data["dc"], "приходит в себя" if data["saved"] else "ужас держит"])
		"unleash":
			if figure != null:
				figure.cast("unleash")
				view.add_child(Surge.unleash(figure.position, data["element"], _bright()))
			hud.add_log("%s высвобождает врождённую магию: преимущество атакам заклинаний, СЛ +1, %s" % [who, Clock.A_MINUTE])
			view._sfx.play("surge_blood")
		"unleash_end":
			hud.add_log("%s: врождённая магия утихает" % who)
		"font":
			if figure != null:
				figure.cast("press")
			hud.add_log("%s: ячейка %s круга %s" % [who, CIRCLES[data["circle"] - 1], "растоплена, очков +%d" % data["points"] if data["points"] > 0 else "за %d очков чародейства" % -data["points"]])
			view._float_text(actor, "+%d оч." % data["points"] if data["points"] > 0 else "ячейка %s" % CIRCLES[data["circle"] - 1], Surge.CRAFT)
			view._sfx.play("surge_spring")
		"craft":
			var more := ""
			if data.has("old"):
				more = " · промах %d, новая кость %d" % [data["old"], data["face"]]
			elif data.has("turned"):
				more = " · промах доворачивает к цели"
			elif data.has("before"):
				more = " · кости %s стали %s" % ["+".join(PackedStringArray(data["before"].map(str))), "+".join(PackedStringArray(data["after"].map(str)))]
			hud.add_log("%s: метамагия — %s (−%d)%s" % [who, names(data["craft"]), data["cost"], more])
			view._float_text(actor, names(data["craft"]).to_lower(), Surge.CRAFT, Vector3.ZERO, 56)
			view._sfx.play("surge_craft")
		_:
			return false
	return true


func _spare(id: int) -> void:
	if view.figures.has(id):
		view.add_child(Surge.spared(view.figures[id].position))
		view._float_text(id, "сбережён", Surge.CRAFT)


## A ball of any element: the pieces fly to the edge of the blast.
func explosion(data: Dictionary) -> void:
	var element: String = data.get("element", "fire")
	view.add_child(Surge.splash(data["at"], element, C.FIREBALL_RADIUS * 0.8, _bright(), 60))
	if element != "fire":
		view._sfx.play("surge_" + element)


func blast_line(victim: Dictionary) -> bool:
	if not victim.get("spared", false):
		return false
	view._hud.add_log("  %s: сбережён, урона нет" % view._who(victim["actor"]))
	_spare(victim["actor"])
	return true
