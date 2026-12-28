extends Control
## The editor of a hero: class, species, outfit, face, colours, name and story. The main menu
## opens it whole; in the waiting room the class, the species and the name are settled and
## only the looks can change. It never decides a rule: the server reads the result again.

const Windows := preload("res://view/windows.gd")
const C := preload("res://core/config.gd")
const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")
const Wardrobe := preload("res://view/wardrobe.gd")
const Heroes := preload("res://view/heroes.gd")
const Settings := preload("res://view/settings.gd")

signal changed(hero: Dictionary) ## after every choice
signal done(hero: Dictionary) ## the player is satisfied, or has taken everything back

const PAGES := {"hero": "Герой", "head": "Лицо и волосы", "body": "Тело и одежда", "kept": "Сохранённые"}
const STEPS := 60 # how far back one can go
const GOLD := Color(0.95, 0.76, 0.36)

var hero: Dictionary = Heroes.fresh()
var fixed := false # in the waiting room
var turntable: Wardrobe

var _page := "hero"
var _first: Dictionary # as it was when the editor opened
var _past: Array[Dictionary] = []
var _future: Array[Dictionary] = []
var _looks: Dictionary = {} # class -> the outfit last worn, so that a look around costs nothing
var _lines: Dictionary = {} # species -> the branch last chosen
var _offers: Array[Dictionary] = [] # heroes standing side by side to choose from
var _rng := RandomNumberGenerator.new()
var _tabs: Dictionary = {}
var _list := VBoxContainer.new() # what the open page holds
var _scroll := ScrollContainer.new()
var _notice := Label.new()
var _taking := HBoxContainer.new()
var _tools := HFlowContainer.new()
var _undo: Button
var _redo: Button
var _marks: Array = [] # [button, whether it is the current choice]
var _notes: Dictionary = {} # part -> [title label, note label, button that uncovers the head]
var _typing: Dictionary = {} # the hero before the player began to type
var _sure := -1 # the kept hero whose cross was pressed once


func setup(at_table := false) -> void:
	fixed = at_table
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = Color(0.06, 0.11, 0.15)
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Windows.Frames.on():
		theme = Windows.theme()
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", Windows.Frames.box("panel"))
		add_child(frame)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28 if Windows.Frames.on() else 18)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var whole := VBoxContainer.new()
	whole.add_theme_constant_override("separation", 10)
	margin.add_child(whole)
	var sides := HBoxContainer.new()
	sides.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sides.add_theme_constant_override("separation", 22)
	whole.add_child(sides)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.8
	sides.add_child(left)
	turntable = Wardrobe.new()
	turntable.size_flags_vertical = Control.SIZE_EXPAND_FILL
	turntable.setup(Vector2i(300, 240), Wardrobe.Doll.BESIDE if Settings.flat and Windows.Frames.on() else Wardrobe.Doll.NONE)
	left.add_child(turntable)
	turntable.chosen.connect(func(look: String) -> void: _change({"look": look}))
	_taking.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_child(_taking)
	_tools.alignment = FlowContainer.ALIGNMENT_CENTER
	left.add_child(_tools)
	_press(_tools, "Лицо", func() -> void: turntable.zoom = 1.0)
	_press(_tools, "Весь рост", func() -> void: turntable.zoom = 0.0)
	var light := _press(_tools, "Ровный свет", func() -> void: pass)
	light.toggle_mode = true
	_paint(light, false)
	light.toggled.connect(func(on: bool) -> void: turntable.neutral(on))
	for motion: Array in [["Бег", "run"], ["Удар", "swing"], ["Защита", "defend"], ["Магия", "answer"]]:
		_press(_tools, motion[0], func() -> void: turntable.act(motion[1]))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	sides.add_child(right)
	var tabs := HBoxContainer.new()
	right.add_child(tabs)
	for page: String in PAGES:
		_tabs[page] = _press(tabs, PAGES[page], open_page.bind(page))
		_tabs[page].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	right.add_child(_scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	_scroll.add_child(_list)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.custom_minimum_size = Vector2(200, 44)
	_notice.add_theme_color_override("font_color", GOLD)
	_notice.add_theme_font_size_override("font_size", 14)
	right.add_child(_notice)

	var foot := HFlowContainer.new()
	foot.alignment = FlowContainer.ALIGNMENT_CENTER
	whole.add_child(foot)
	_undo = _press(foot, "Отменить", undo)
	_redo = _press(foot, "Вернуть", redo)
	_press(foot, "Сбросить внешность", func() -> void: _change({"guise": {}}))
	_press(foot, "Случайная внешность", func() -> void: _change({"guise": Guise.random(hero["kin"], hero["line"], _rng)}))
	_press(foot, "Три варианта", offer_random)
	_press(foot, "Сравнить наряды", offer_outfits)
	_press(foot, "Отказаться", cancel)
	_press(foot, "Готово", finish).add_theme_color_override("font_color", GOLD)


func open(of: Dictionary) -> void:
	hero = Heroes.proper(of)
	if hero.is_empty():
		hero = Heroes.fresh()
	_first = hero.duplicate(true)
	_past.clear()
	_future.clear()
	_typing = {}
	_looks[hero["cls"]] = hero["look"]
	_lines[hero["kin"]] = hero["line"]
	_close_offers()
	visible = true
	_notice.text = "Класс, вид и имя уже известны серверу. Сменить их можно в главном меню." if fixed else ""
	open_page("head" if fixed else "hero")


func open_page(page: String) -> void:
	_page = page
	_sure = -1
	turntable.zoom = 1.0 if page == "head" else 0.0
	_build()


func finish() -> void:
	_close_offers()
	visible = false
	done.emit(hero.duplicate(true))


## Everything as it was before the editor opened.
func cancel() -> void:
	if hero != _first:
		hero = _first.duplicate(true)
		changed.emit(hero.duplicate(true))
	finish()


func undo() -> void:
	_travel(_past, _future)


func redo() -> void:
	_travel(_future, _past)


func _travel(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	_typing = {}
	if from.is_empty():
		return
	to.append(hero.duplicate(true))
	hero = from.pop_back()
	_build()
	changed.emit(hero.duplicate(true))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _offers.is_empty():
			cancel()
		else:
			_close_offers()
	elif event.ctrl_pressed and event.physical_keycode in [KEY_Z, KEY_Y]:
		var focus := get_viewport().gui_get_focus_owner()
		if not focus is LineEdit and not focus is TextEdit: # the field takes back letters itself
			get_viewport().set_input_as_handled()
			if event.physical_keycode == KEY_Z and not event.shift_pressed:
				undo()
			else:
				redo()


## The one way a choice is made. What another class or species cannot use is kept aside.
func _change(what: Dictionary) -> void:
	var next := hero.duplicate(true)
	next.merge(what.duplicate(true), true)
	if next == hero:
		return
	_typing = {}
	_past.append(hero)
	if _past.size() > STEPS:
		_past.pop_front()
	_future.clear()
	var other: bool = next["cls"] != hero["cls"] or next["kin"] != hero["kin"] or next["line"] != hero["line"]
	hero = next
	_looks[hero["cls"]] = hero["look"]
	_lines[hero["kin"]] = hero["line"]
	if other:
		_notice.text = _set_aside(hero["kin"], hero["line"], "Отложено")
	elif not fixed:
		_notice.text = ""
	if other or _page == "kept":
		_build()
	else:
		_refresh()
	changed.emit(hero.duplicate(true))


func choose(part: String, id: String) -> void:
	var guise: Dictionary = hero["guise"].duplicate()
	guise[part] = id
	if id == "":
		guise.erase(part)
	_change({"guise": guise})


func choose_class(cls: String) -> void:
	if not fixed:
		_change({"cls": cls, "look": C.look_or_default(cls, _looks.get(cls, ""))})


func choose_kin(kin: String, line := "") -> void:
	if not fixed:
		var blood := Kin.proper(kin, line if line != "" else str(_lines.get(kin, "")))
		_change({"kin": blood[0], "line": blood[1]})


## "Отложено: рога, цвет рогов ..." - or nothing when the species can show every choice.
func _set_aside(kin: String, line: String, verb: String) -> String:
	var lost := PackedStringArray()
	for part: String in hero["guise"]:
		if not Guise.options(part, kin, line).has(hero["guise"][part]):
			lost.append(str(Guise.PARTS[part][0]).to_lower())
	return "" if lost.is_empty() else "%s: %s. Выбор вернётся вместе с подходящим видом." % [verb, ", ".join(lost)]


## What the server and the figures get: only what this species has.
static func line_of(of: Dictionary) -> String:
	return Guise.write(Guise.fit(of["guise"], of["kin"], of["line"]))


static func _figure_of(of: Dictionary) -> Array:
	return [of["cls"], of["look"], Kin.join(of["kin"], of["line"]), line_of(of)]


# --- side by side ------------------------------------------------------------------------

func offer_random() -> void:
	var list: Array[Dictionary] = []
	for i in 3:
		var other := hero.duplicate(true)
		other["guise"] = Guise.random(hero["kin"], hero["line"], _rng)
		list.append(other)
	_offer(list, "Ещё три", offer_random)


func offer_outfits() -> void:
	var list: Array[Dictionary] = []
	for entry: Array in C.LOOKS[hero["cls"]]:
		var other := hero.duplicate(true)
		other["look"] = entry[0]
		list.append(other)
	_offer(list, "", Callable())


func _offer(list: Array[Dictionary], more: String, again: Callable) -> void:
	_offers = list
	turntable.compare(list.map(_figure_of))
	_empty(_taking)
	for i in list.size():
		_press(_taking, "Взять %d" % (i + 1), take.bind(i))
	if more != "":
		_press(_taking, more, again)
	_press(_taking, "Оставить своё", _close_offers)
	_taking.visible = true
	_tools.visible = false


func take(index: int) -> void:
	var picked := _offers[index]
	_close_offers()
	_change({"look": picked["look"], "guise": picked["guise"]})


func _close_offers() -> void:
	_offers = []
	turntable.compare([])
	_taking.visible = false
	_tools.visible = true


# --- pages -------------------------------------------------------------------------------

func _build() -> void:
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var held := str(focus.name) if focus != null and _list.is_ancestor_of(focus) else ""
	_empty(_list)
	_marks.clear()
	_notes.clear()
	match _page:
		"hero": _hero_page()
		"kept": _kept_page()
		_:
			if _page == "body":
				var row := _row("Наряд", "")
				for entry: Array in C.LOOKS[hero["cls"]]:
					_chip(row, entry[1], func() -> void: _change({"look": entry[0]}), func() -> bool: return hero["look"] == entry[0])
			for part: String in Guise.PARTS:
				if Guise.PARTS[part][1] == _page and not Guise.options(part, hero["kin"], hero["line"]).is_empty():
					_part(part)
	for page: String in _tabs:
		(_tabs[page] as Button).add_theme_color_override("font_color", GOLD if page == _page else Color(0.8, 0.84, 0.88))
	_refresh()
	for node: Node in (_list.find_children(held, "Control", true, false) if held != "" else []):
		(node as Control).grab_focus()
		break


## Marks and notes only: the buttons stay, so the keyboard does not lose its place.
func _refresh() -> void:
	var outfit := str(hero["cls"]) + ":" + str(hero["look"])
	for mark: Array in _marks:
		_paint(mark[0], (mark[1] as Callable).call())
	for part: String in _notes:
		var fitting: Dictionary = Guise.fit(hero["guise"], hero["kin"], hero["line"])
		var why := Guise.hidden(part, outfit, fitting, hero["kin"])
		(_notes[part][0] as Label).text = "%s: %s" % [Guise.PARTS[part][0], Guise.title(part, hero["kin"], hero["line"], str(fitting.get(part, ""))).to_lower()]
		(_notes[part][1] as Label).text = "" if why == "" else "не видно: %s" % why if part not in ["gear", "inktint"] else why
		(_notes[part][2] as Button).visible = why.begins_with("закрывает")
	_undo.disabled = _past.is_empty()
	_redo.disabled = _future.is_empty()
	turntable.wear.callv(_figure_of(hero))


func _hero_page() -> void:
	if not fixed:
		var name_row := _row("Имя", "")
		var field := LineEdit.new()
		field.name = "NameField"
		field.max_length = C.NAME_LIMIT
		field.placeholder_text = "До %d букв" % C.NAME_LIMIT
		field.text = hero["name"]
		field.custom_minimum_size = Vector2(260, 0)
		name_row.add_child(field)
		field.text_changed.connect(func(text: String) -> void: _type("name", text.strip_edges()))
	var classes := _row("Класс: " + str(C.HEROES[hero["cls"]]["name"]).to_lower(), "%d HP: %s." % [C.HEROES[hero["cls"]]["max_hp"], C.CLASS_HINTS[hero["cls"]]])
	var kins := _row("Вид: " + Kin.title(hero["kin"], hero["line"]).to_lower(), Kin.describe(hero["kin"], hero["line"]))
	if not fixed:
		for cls: String in C.HEROES:
			_chip(classes, C.HEROES[cls]["name"], choose_class.bind(cls), func() -> bool: return hero["cls"] == cls)
		for kin: String in Kin.ALL:
			var chip := _chip(kins, Kin.ALL[kin]["name"], choose_kin.bind(kin), func() -> bool: return hero["kin"] == kin)
			var warn := func() -> void: # before the choice, not after it
				var blood := Kin.proper(kin, str(_lines.get(kin, "")))
				_notice.text = "" if kin == hero["kin"] else _set_aside(blood[0], blood[1], "Если выбрать «%s», будет отложено" % Kin.ALL[kin]["name"])
			chip.mouse_entered.connect(warn)
			chip.focus_entered.connect(warn)
		var lines: Dictionary = Kin.ALL[hero["kin"]]["lines"]
		if lines.size() > 1:
			var branches := _row({"human": "Черта", "dragonborn": "Предок", "goliath": "Дар великанов", "tiefling": "Наследие"}.get(hero["kin"], "Ветвь"), "")
			for line: String in lines:
				_chip(branches, lines[line][0], choose_kin.bind(hero["kin"], line), func() -> bool: return hero["line"] == line)
	var story := _row("О герое", "Прочтут все за столом: %s, рядом с журналом. До %d знаков." % [Settings.key_name("sheet"), Guise.BIO_LIMIT])
	var words := TextEdit.new()
	words.name = "BioField"
	words.text = hero["bio"]
	words.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	words.custom_minimum_size = Vector2(420, 92)
	words.placeholder_text = "Откуда герой, чего боится, что ищет у маяка"
	story.add_child(words)
	words.text_changed.connect(func() -> void:
		if words.text.length() > Guise.BIO_LIMIT:
			var at := words.get_caret_column()
			words.text = words.text.left(Guise.BIO_LIMIT)
			words.set_caret_column(at)
		_type("bio", Guise.clean_bio(words.text)))


## One step back undoes a whole piece of typing, not a letter.
func _type(field: String, text: String) -> void:
	if hero[field] == text:
		return
	if _typing.get("field", "") != field:
		_typing = {"field": field}
		_past.append(hero.duplicate(true))
		_future.clear()
	hero[field] = text
	_refresh()
	changed.emit(hero.duplicate(true))


func _kept_page() -> void:
	var list := Heroes.all()
	var top := _row("Сохранённые герои: %d из %d" % [list.size(), Heroes.LIMIT], "Хранятся только на этом компьютере." + (" Здесь можно взять внешность: класс и вид уже выбраны." if fixed else ""))
	var keep := _press(top, "Сохранить этого героя", func() -> void:
		var now := Heroes.all()
		now.append(hero.duplicate(true))
		Heroes.keep(now)
		_build())
	keep.disabled = list.size() >= Heroes.LIMIT
	for i in list.size():
		var row := HBoxContainer.new()
		_list.add_child(row)
		var kept := list[i]
		var name_button := _press(row, Heroes.caption(kept), func() -> void:
			if not fixed:
				_change(kept)
			else:
				_change({"guise": kept["guise"], "look": kept["look"] if kept["cls"] == hero["cls"] else hero["look"]}))
		name_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_press(row, "Точно удалить?" if _sure == i else "Удалить", func() -> void:
			if _sure != i:
				_sure = i
			else:
				_sure = -1
				var now := Heroes.all()
				now.remove_at(i)
				Heroes.keep(now)
			_build())


func _part(part: String) -> void:
	var box := VBoxContainer.new()
	_list.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var title := Label.new()
	head.add_child(title)
	var note := Label.new()
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
	head.add_child(note)
	var open_head := _press(head, "Снять", func() -> void: choose("gear", "off"))
	open_head.add_theme_font_size_override("font_size", 13)
	_notes[part] = [title, note, open_head]
	var flow := HFlowContainer.new()
	box.add_child(flow)
	var kin: String = hero["kin"]
	var line: String = hero["line"]
	var options := Guise.options(part, kin, line)
	if not Guise.USUAL.has(part):
		_chip(flow, str(Guise.PARTS[part][2]), choose.bind(part, ""), func() -> bool: return not Guise.options(part, kin, line).has(hero["guise"].get(part, "")))
	for id: String in options:
		var plain := Guise.colour(part, kin, line, id)
		var chip := _chip(flow, "" if plain != "" else Guise.title(part, kin, line, id), choose.bind(part, id),
			func() -> bool: return hero["guise"].get(part, Guise.USUAL.get(part, "")) == id)
		chip.name = "%s_%s" % [part, id]
		if plain != "":
			chip.tooltip_text = Guise.title(part, kin, line, id)
			chip.custom_minimum_size = Vector2(38, 30)
			chip.set_meta("colour", Color(plain))


# --- small parts -------------------------------------------------------------------------

func _row(title: String, hint: String) -> HFlowContainer:
	var box := VBoxContainer.new()
	_list.add_child(box)
	var label := Label.new()
	label.text = title
	box.add_child(label)
	var flow := HFlowContainer.new()
	box.add_child(flow)
	if hint != "":
		var small := Label.new()
		small.text = hint
		small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		small.add_theme_font_size_override("font_size", 13)
		small.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
		box.add_child(small)
	return flow


func _press(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	_paint(button, false)
	return button


func _chip(parent: Control, text: String, callback: Callable, current: Callable) -> Button:
	var chip := _press(parent, text, callback)
	_marks.append([chip, current])
	return chip


static func _paint(chip: Button, on: bool) -> void:
	if Windows.Frames.on() and not chip.has_meta("colour"):
		Windows.chip(chip, on)
		return
	var fill: Color = chip.get_meta("colour", Color(0.27, 0.24, 0.15) if on else Color(0.13, 0.19, 0.24))
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = fill.lightened(0.1) if state == "hover" else fill
		style.set_corner_radius_all(4)
		style.set_content_margin_all(5)
		style.content_margin_left = 10
		style.content_margin_right = 10
		if state == "pressed" and chip.toggle_mode: # stays down
			style.bg_color = Color(0.27, 0.24, 0.15)
		if state == "disabled":
			style.bg_color = fill.darkened(0.35)
		style.set_border_width_all(3 if on and chip.has_meta("colour") else 2 if on else 1)
		style.border_color = GOLD if on else Color(0.35, 0.42, 0.48)
		chip.add_theme_stylebox_override(state, style)


static func _empty(box: Control) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
