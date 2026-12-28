extends PanelContainer
## The hero's things: what is worn, what is in the bag and on the belt. The fight goes on
## behind it. Everything can be done with the arrows and letters or with the mouse; what a
## thing would change is worked out by the same table the server uses.

signal order(what: String, thing: Dictionary, more: Dictionary)

const Windows := preload("res://view/windows.gd")
const C := preload("res://core/config.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Items := preload("res://core/items.gd")
const Settings := preload("res://view/settings.gd")
const Kin := preload("res://core/kin.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")

const WIDE := 780.0
const SAVES := {"str": "СИЛ", "dex": "ЛОВ", "con": "ТЕЛ", "int": "ИНТ", "wis": "МУД", "cha": "ХАР"}

var _title := Label.new()
var _worn := VBoxContainer.new()
var _bag := VBoxContainer.new()
var _name := Label.new()
var _text := Label.new()
var _change := Label.new()
var _actions := VBoxContainer.new()
var _keys := Label.new()
var _chosen := 0 # id of the thing, below zero: the belt
var _shown: Array = [] # ids in the order of the arrows
var _things: Array = []
var _state: Dictionary = {}
var _mates: Array = [] # [seat, name] within arm's reach
var _made := "" # what the buttons were built for


func _init() -> void:
	z_index = 1 # over the words in the corners
	custom_minimum_size = Vector2(WIDE, 0)
	if not Windows.dress(self, "panel", 22):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.07, 0.10, 0.13, 0.94)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(14)
		add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_title.add_theme_font_size_override("font_size", 19)
	box.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	for page: Array in [["На себе", _worn, 220], ["С собой", _bag, 230]]:
		var column := VBoxContainer.new()
		column.custom_minimum_size = Vector2(page[2], 0)
		column.add_child(_label(page[0], 14, Color(0.75, 0.85, 1.0)))
		page[1].add_theme_constant_override("separation", 3)
		column.add_child(page[1])
		row.add_child(column)
	var card := VBoxContainer.new()
	card.custom_minimum_size = Vector2(270, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 6)
	row.add_child(card)
	_name.add_theme_font_size_override("font_size", 18)
	for label: Label in [_name, _text, _change]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(270, 0)
		card.add_child(label)
	_text.add_theme_font_size_override("font_size", 15)
	_change.add_theme_font_size_override("font_size", 15)
	_change.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	card.add_child(_actions)
	_keys.add_theme_font_size_override("font_size", 13)
	_keys.modulate = Color(1, 1, 1, 0.7)
	box.add_child(_keys)
	visible = false


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


static func title(thing: Dictionary) -> String:
	var facts: Dictionary = Items.ALL[thing["kind"]]
	var out: String = facts["name"]
	if thing["n"] > 1 or facts.has("stack") or facts.has("belt"):
		out += " ×%d" % thing["n"]
	if facts.has("charges"):
		out += " · зарядов %d" % thing["left"]
	return out


func _find(id: int) -> Dictionary:
	for thing: Dictionary in _things:
		if thing["id"] == id:
			return thing
	return {}


## things: the bag from the server; mates: who stands close enough to take something.
func refresh(state: Dictionary, bag: Array, mates: Array) -> void:
	_state = state
	_mates = mates
	_things = bag.duplicate()
	for id: int in Items.BELTS:
		var kind: String = Items.BELTS[id]
		if int(state.get(Items.ALL[kind]["belt"], 0)) > 0 and (kind != "arrows" or state["kind"] in Items.ALL[kind]["who"] or state["arrows"] > 0):
			_things.append({"id": id, "kind": kind, "n": state[Items.ALL[kind]["belt"]], "left": 0, "worn": false})
	var worn := _things.filter(func(thing: Dictionary) -> bool: return thing["worn"])
	var loose := _things.filter(func(thing: Dictionary) -> bool: return not thing["worn"])
	_shown = (worn + loose).map(func(thing: Dictionary) -> int: return thing["id"])
	if _chosen not in _shown:
		_chosen = _shown[0] if not _shown.is_empty() else 0
	var now := str([worn, loose, _chosen, mates, state["form"]])
	if now == _made: # a button that is rebuilt under the mouse cannot be pressed
		return
	_made = now
	var bonds := worn.filter(func(thing: Dictionary) -> bool: return Items.ALL[thing["kind"]].get("bond", false)).size()
	_title.text = "Вещи · сумка %d из %d · настройка %d из %d" % [loose.filter(func(thing: Dictionary) -> bool: return thing["id"] > 0).size(), Items.BAG, bonds, Items.BONDS]
	for list: VBoxContainer in [_worn, _bag, _actions]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	for slot: String in Items.SLOTS:
		var there := worn.filter(func(thing: Dictionary) -> bool: return Items.ALL[thing["kind"]]["slot"] == slot)
		for thing: Dictionary in there:
			_worn.add_child(_entry(thing, str(Items.SLOTS[slot][0]) + ": " + title(thing)))
		if there.is_empty() and slot not in ["", "off"] or slot == "off" and there.is_empty() and state["kind"] in Items.SHIELDED:
			_worn.add_child(_label("%s: %s" % [Items.SLOTS[slot][0], "своё" if slot in ["main", "off"] else "—"], 14, Color(1, 1, 1, 0.45)))
	for thing: Dictionary in loose:
		_bag.add_child(_entry(thing, title(thing)))
	if loose.is_empty():
		_bag.add_child(_label("Пусто. Вещи лежат по дороге\nи падают с побеждённых.", 14, Color(1, 1, 1, 0.45)))
	_card()


func _entry(thing: Dictionary, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.toggle_mode = true
	button.button_pressed = thing["id"] == _chosen
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	button.tooltip_text = text
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(func() -> void: _choose(thing["id"]))
	if Windows.Frames.on():
		Windows.row(button, button.button_pressed)
		button.icon = Windows.Frames.big(Windows.thing(thing["kind"]))
	return button


func _choose(id: int) -> void:
	_chosen = id
	_made = ""
	refresh(_state, _things.filter(func(thing: Dictionary) -> bool: return thing["id"] > 0), _mates)


## The numbers of this hero with some of the things on.
func _numbers(kinds: Array) -> Dictionary:
	var own := Kin.fit(C.HEROES[_state["kind"]], _state.get("kin", ""), _state.get("line", ""))
	var brews := {}
	for brew: String in _state.get("brews", []):
		brews[brew] = true
	return Items.fitted(own, kinds, brews)


## "КД 18 » 19": what putting the chosen thing on, or taking it off, would change.
func difference(thing: Dictionary) -> String:
	var worn: Array = _things.filter(func(other: Dictionary) -> bool: return other["worn"])
	var after := worn.filter(func(other: Dictionary) -> bool: return other["id"] != thing["id"])
	var slot: String = Items.ALL[thing["kind"]]["slot"]
	var lost := ""
	if not thing["worn"]:
		var there := after.filter(func(other: Dictionary) -> bool: return Items.ALL[other["kind"]]["slot"] == slot)
		if there.size() >= int(Items.SLOTS[slot][1]):
			after.erase(there[0])
			lost = "Снимется: %s" % Items.ALL[there[0]["kind"]]["name"]
		after.append(thing)
	var of := func(list: Array) -> Array: return list.map(func(other: Dictionary) -> String: return other["kind"])
	var old := _numbers(of.call(worn))
	var new := _numbers(of.call(after))
	var lines := PackedStringArray()
	var guard := func(from: Dictionary) -> int: return int(from["ac"]) + (int(from.get("gear", {}).get("guard", 0)) if _state["grip"] != "two" else 0)
	if guard.call(old) != guard.call(new):
		lines.append("КД %d » %d" % [_state["ac"], _state["ac"] + guard.call(new) - guard.call(old)])
	if old["max_hp"] != new["max_hp"]:
		lines.append("HP %d » %d" % [old["max_hp"], new["max_hp"]])
	var saves := PackedStringArray()
	for ability: String in SAVES:
		if old[ability + "_save"] != new[ability + "_save"]:
			saves.append("%s %+d » %+d" % [SAVES[ability], old[ability + "_save"], new[ability + "_save"]])
	if saves.size() == 6:
		lines.append("Все спасброски %+d" % (int(new["wis_save"]) - int(old["wis_save"])))
	elif not saves.is_empty():
		lines.append("Спасброски: " + ", ".join(saves))
	var better := PackedStringArray()
	for skill: String in Skills.LIST:
		if Skills.bonus(old, skill) != Skills.bonus(new, skill):
			better.append("%s %+d » %+d" % [Skills.LIST[skill][1], Skills.bonus(old, skill), Skills.bonus(new, skill)])
	if better.size() == Skills.LIST.size():
		lines.append("Все навыки %+d" % (Skills.bonus(new, "arcana") - Skills.bonus(old, "arcana")))
	elif not better.is_empty():
		lines.append(", ".join(better))
	if lost != "":
		lines.append(lost)
	return "\n".join(lines) if not lines.is_empty() else "Другие числа не изменятся"


## The first word is what Enter does.
func _choices(thing: Dictionary) -> Array:
	var facts: Dictionary = Items.ALL[thing["kind"]]
	var out: Array = []
	if thing["id"] == -1:
		out.append(["Выпить (Enter)", "potion", {}])
	elif facts.has("use") and not (facts.has("slot") and not thing["worn"] and facts.get("bond", false)):
		out.append([{"drink": "Выпить (Enter)", "scatter": "Рассыпать перед собой (Enter)", "pearl": "Вернуть ячейку (Enter)", "heels": "Щёлкнуть каблуками (Enter)"}.get(facts["use"], "Взять под руку (Enter)"), "use" if facts["use"] in ["drink", "scatter", "pearl", "heels"] else "quick", {}])
	if facts.has("slot"):
		var wear: Array = ["Снять", "off", {}] if thing["worn"] else ["Надеть" + (": 10 с покоя" if facts.get("bond", false) else ""), "wear", {}]
		if out.is_empty():
			wear[0] += " (Enter)"
		out.append(wear)
	if facts.get("use", "") in ["drink", "scatter", "pearl", "heels", "throw", "missiles"] and out[0][1] != "quick":
		out.append(["Держать под рукой (Q)", "quick", {}])
	for i in _mates.size():
		out.append(["Отдать: %s (%d)" % [_mates[i][1], i + 1], "give", {"to": _mates[i][0], "n": _portion(thing)}])
	out.append(["Положить на землю (Del)", "drop", {"n": _portion(thing)}])
	return out


## Arrows go by the ten, the rest one by one.
func _portion(thing: Dictionary) -> int:
	return mini(10, thing["n"]) if thing["kind"] == "arrows" else 1


func _card() -> void:
	var thing := _find(_chosen)
	_name.text = title(thing) if not thing.is_empty() else "Вещей нет"
	_text.text = ""
	_change.text = ""
	_keys.text = "Стрелки — выбор   Enter — главное действие   Q — под руку   1–4 — отдать стоящему рядом   Del — положить   %s или Esc — закрыть" % Settings.key_name("bag")
	if thing.is_empty():
		return
	var facts: Dictionary = Items.ALL[thing["kind"]]
	_text.text = str(facts["text"]).left(1).to_upper() + str(facts["text"]).substr(1) + "."
	if facts.has("slot"):
		var casts := Stocks.slots_of(_state["kind"]) != [0, 0, 0]
		if not Items.fits(thing["kind"], _state["kind"], casts):
			_change.text = "Вам не подходит: отдайте тому, кому нужнее"
			_change.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5))
		else:
			_change.text = difference(thing).replace(" -", " −")
			_change.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5) if thing["worn"] else Color(0.6, 1.0, 0.7))
	elif facts.has("list"):
		var circle: int = facts["circle"]
		var readable: bool = _state["kind"] in facts["list"]
		_change.text = "Письмена не вашего класса: отдайте тому, кто прочтёт" if not readable \
			else "Круг выше вашего: проверка СЛ %d, провал стирает свиток" % (10 + circle) if circle > Scrolls.highest(_state["kind"]) else "Прочтёте без проверки"
		_change.add_theme_color_override("font_color", Color(1.0, 0.8, 0.5) if not readable or circle > Scrolls.highest(_state["kind"]) else Color(0.6, 1.0, 0.7))
	for choice: Array in _choices(thing):
		var button := Button.new()
		button.text = choice[0]
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = _state["form"] != ""
		button.pressed.connect(func() -> void: order.emit(choice[1], thing, choice[2]))
		_actions.add_child(button)


## Returns whether the key belonged to the panel. Walking keys are left to the hero.
func key(code: int) -> bool:
	if not visible:
		return false
	var at := _shown.find(_chosen)
	var thing := _find(_chosen)
	match code:
		KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT:
			if not _shown.is_empty():
				_choose(_shown[posmod(at + (-1 if code in [KEY_UP, KEY_LEFT] else 1), _shown.size())])
		KEY_ENTER, KEY_KP_ENTER:
			if not thing.is_empty():
				order.emit(_choices(thing)[0][1], thing, _choices(thing)[0][2])
		KEY_Q:
			if not thing.is_empty() and Items.ALL[thing["kind"]].has("use"):
				order.emit("quick", thing, {})
		KEY_DELETE, KEY_BACKSPACE:
			if not thing.is_empty():
				order.emit("drop", thing, {"n": _portion(thing)})
		KEY_1, KEY_2, KEY_3, KEY_4:
			if not thing.is_empty() and code - KEY_1 < _mates.size():
				order.emit("give", thing, {"to": _mates[code - KEY_1][0], "n": _portion(thing)})
		_:
			return false
	return true
