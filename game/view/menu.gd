extends CanvasLayer
## Main screen. Entered fields survive a failed connection.

const C := preload("res://core/config.gd")
const Kin := preload("res://core/kin.gd")
const Invite := preload("res://net/invite.gd")
const Wardrobe := preload("res://view/wardrobe.gd")
const Settings := preload("res://view/settings.gd")
const Guise := preload("res://core/guise.gd")
const Creator := preload("res://view/creator.gd")
const SettingsPanel := preload("res://view/settings_panel.gd")
const Windows := preload("res://view/windows.gd")
const Cursor := preload("res://view2d/cursor2d.gd")

const HERO := 350 # the fields of the hero, pixels
const TABLE := 300 # and of the table


## The lighthouse behind the menu: every pixel of it a whole number of pixels of the screen.
class Lighthouse:
	extends Control

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		var sheet := Windows.Frames.Art.picture("interface/menu_back")
		draw_rect(Rect2(Vector2.ZERO, size), Color("14121c"))
		if sheet == null:
			return
		var scale_now := get_viewport().get_screen_transform().get_scale().x
		var times := ceilf(maxf(size.x / sheet.get_width(), size.y / sheet.get_height()) * scale_now) / scale_now
		var whole := sheet.get_size() * times
		draw_texture_rect(sheet, Rect2((size - whole) / 2.0, whole), false)

static var last := {"name": "", "invite": "", "address": "127.0.0.1", "port": C.PORT, "code": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}

static var _known := false # the profile was read into the fields above

var _main: Node
var _error: Label


func setup(main: Node, error: String) -> void:
	_main = main
	if not _known: # the first menu of this launch
		_known = true
		last.merge(Settings.profile.duplicate(true), true)
	var pictures := Windows.Frames.on()
	if pictures:
		add_child(Lighthouse.new())
	else:
		var back := ColorRect.new()
		back.color = Color(0.06, 0.11, 0.15)
		back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := PanelContainer.new()
	if not Windows.dress(frame):
		frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	center.add_child(frame)
	if pictures:
		center.resized.connect(_aside.bind(center, frame))
		frame.resized.connect(_aside.bind(center, frame))
	var whole := VBoxContainer.new()
	whole.add_theme_constant_override("separation", 6)
	frame.add_child(whole)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	whole.add_child(head)
	_text(head, "Третий звон", 36).autowrap_mode = TextServer.AUTOWRAP_OFF
	_text(head, "Первое испытание · сборка " + C.VERSION, 13).autowrap_mode = TextServer.AUTOWRAP_OFF
	_error = _text(whole, error, 16)
	_error.add_theme_color_override("font_color", Color(1.0, 0.55, 0.4))
	_error.visible = error != ""
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 12)
	whole.add_child(halves)
	var hero := _half(halves, "panel_paper", "Герой")
	var table := _half(halves, "panel_dark", "Игровой стол")
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 14)
	hero.add_child(sides)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(HERO, 0)
	box.add_theme_constant_override("separation", 8)
	sides.add_child(box)
	var hero_name := _field(box, "Ваше имя (до %d букв)" % C.NAME_LIMIT, str(last["name"]))
	hero_name.max_length = C.NAME_LIMIT
	var classes := OptionButton.new()
	for kind: String in C.HEROES:
		classes.add_item(C.HEROES[kind]["name"])
		classes.set_item_tooltip(-1, C.CLASS_HINTS[kind])
	classes.selected = clampi(int(last["cls"]), 0, C.HEROES.size() - 1)
	box.add_child(classes)
	var calling := _small(box, HERO)
	var blood := HBoxContainer.new()
	box.add_child(blood)
	var kins := OptionButton.new()
	kins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for kin: String in Kin.ALL:
		kins.add_item(Kin.ALL[kin]["name"])
	kins.selected = maxi(0, Kin.ALL.keys().find(last["kin"]))
	kins.fit_to_longest_item = false
	blood.add_child(kins)
	var lines := OptionButton.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.fit_to_longest_item = false
	blood.add_child(lines)
	var traits := _small(box, HERO)
	traits.custom_minimum_size.y = 118 # the longest text: the window does not jump
	var origin := func() -> String:
		var kin: String = Kin.ALL.keys()[kins.selected]
		return Kin.join(kin, Kin.ALL[kin]["lines"].keys()[maxi(0, lines.selected)])
	var guise := func() -> String: # the species shows only what it has, the rest waits
		var pair := Kin.split(origin.call())
		return Guise.write(Guise.fit(last["guise"], pair[0], pair[1]))
	var wardrobe := Wardrobe.new()
	wardrobe.alignment = BoxContainer.ALIGNMENT_CENTER
	wardrobe.setup(Vector2i(204, 236), Wardrobe.Doll.ALONE if Settings.flat and pictures else Wardrobe.Doll.NONE)
	sides.add_child(wardrobe)
	var dress := func(index: int) -> void:
		var kind: String = C.HEROES.keys()[index]
		calling.text = C.CLASS_HINTS[kind]
		wardrobe.wear(kind, str(last["looks"].get(kind, "")), origin.call(), guise.call())
	var branch := func(_index: int) -> void:
		var pair := Kin.split(origin.call())
		last["kin"] = pair[0]
		last["lines"][pair[0]] = pair[1]
		traits.text = Kin.describe(pair[0], pair[1])
		dress.call(classes.selected)
	var descend := func(index: int) -> void:
		var kin: String = Kin.ALL.keys()[index]
		lines.clear()
		for line: String in Kin.ALL[kin]["lines"]:
			lines.add_item(str(Kin.ALL[kin]["lines"][line][0]))
		lines.visible = lines.item_count > 1
		lines.selected = maxi(0, Kin.ALL[kin]["lines"].keys().find(last["lines"].get(kin, "")))
		branch.call(0)
	descend.call(kins.selected)
	classes.item_selected.connect(dress)
	kins.item_selected.connect(descend)
	lines.item_selected.connect(branch)
	wardrobe.chosen.connect(func(look: String) -> void: last["looks"][wardrobe.kind] = look)
	var creator := Creator.new()
	add_child(creator)
	creator.setup()
	creator.visible = false
	creator.done.connect(func(hero: Dictionary) -> void:
		hero_name.text = hero["name"]
		last["name"] = hero["name"]
		last["bio"] = hero["bio"]
		last["guise"] = hero["guise"]
		last["looks"][hero["cls"]] = hero["look"]
		last["lines"][hero["kin"]] = hero["line"]
		last["cls"] = C.HEROES.keys().find(hero["cls"])
		classes.selected = last["cls"]
		kins.selected = Kin.ALL.keys().find(hero["kin"])
		descend.call(kins.selected)
		_remember())
	var edit := Button.new()
	edit.text = "Лицо, волосы, цвета, история"
	edit.focus_mode = Control.FOCUS_ALL
	hero.add_child(edit)
	edit.pressed.connect(func() -> void:
		var pair := Kin.split(origin.call())
		creator.open({"cls": C.HEROES.keys()[classes.selected], "look": wardrobe.look, "kin": pair[0], "line": pair[1],
			"guise": last["guise"], "name": hero_name.text, "bio": last["bio"]}))
	var invite := _field(table, "Приглашение: строка TB1:…", str(last["invite"]))
	_small(table, TABLE).text = "Или адрес и код, только в одной сети"
	var row := HBoxContainer.new()
	table.add_child(row)
	var address := _field(row, "Адрес", str(last["address"]))
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var port := _field(row, "Порт", str(last["port"]))
	port.custom_minimum_size = Vector2(80, 0)
	var code := _field(row, "Код", str(last["code"]))
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connect(table, func() -> void:
		last = {"name": hero_name.text.strip_edges(), "invite": invite.text.strip_edges(), "address": address.text.strip_edges(),
			"port": port.text.to_int(), "code": code.text.strip_edges(), "cls": classes.selected, "looks": last["looks"], "kin": last["kin"], "lines": last["lines"],
			"guise": last["guise"], "bio": last["bio"]}
		_remember()
		var target := {"address": last["address"], "port": last["port"], "code": last["code"], "certificate": ""}
		if last["invite"] != "":
			target = Invite.decode(last["invite"])
			if target.is_empty():
				_error.text = "Приглашение повреждено: скопируйте строку целиком"
				_error.visible = true
				return
		target["cls"] = C.HEROES.keys()[classes.selected]
		target["look"] = wardrobe.look
		target["origin"] = origin.call()
		target["guise"] = guise.call()
		target["bio"] = last["bio"]
		target["name"] = last["name"]
		_main.join.call_deferred(target))
	table.add_child(HSeparator.new())
	_button(table, "Создать по Wi-Fi (я мастер)", func() -> void: _main.host.call_deferred(C.PORT))
	_button(table, "Тренировка в одиночку", func() -> void:
		last["name"] = hero_name.text.strip_edges()
		last["cls"] = classes.selected
		_remember()
		_main.practice.call_deferred(C.HEROES.keys()[classes.selected], wardrobe.look, origin.call(), guise.call()))
	var settings := SettingsPanel.new()
	add_child(settings)
	settings.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	settings.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings.grow_vertical = Control.GROW_DIRECTION_BOTH
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	whole.add_child(foot)
	_button(foot, "Настройки и клавиши", settings.open)
	var law := _text(foot, "Includes material from the SRD 5.2.1 by Wizards of the Coast LLC, CC BY 4.0.\nПолный текст — THIRD_PARTY_NOTICES.txt", 11)
	law.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(foot, "Выход", func() -> void: get_tree().quit())
	Cursor.put("cursor")


## The lighthouse stands to the right of the window.
func _aside(center: Control, frame: Control) -> void:
	center.offset_right = -maxf(0.0, center.get_viewport_rect().size.x - frame.size.x - 108.0)


## One half of the window under its own name.
func _half(parent: Control, picture: String, title: String) -> VBoxContainer:
	var half := PanelContainer.new()
	if not Windows.dress(half, picture, 20):
		half.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent.add_child(half)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	half.add_child(column)
	_text(column, title, 20).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return column


func _small(parent: Control, wide: int) -> Label:
	var label := _text(parent, "", 13)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size = Vector2(wide, 0)
	return label


## The way to the others' game: the greatest button here, under a seal.
func _connect(parent: Control, callback: Callable) -> void:
	var button := _button(parent, "Подключиться", callback)
	Windows.main(button)
	if Windows.Frames.on():
		var seal := Windows.mark("interface/seal")
		button.add_child(seal)
		seal.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)


func _remember() -> void: # never the code
	Settings.profile = {"name": last["name"], "cls": last["cls"], "looks": last["looks"], "kin": last["kin"], "lines": last["lines"], "guise": last["guise"], "bio": last["bio"]}
	Settings.store()


func _text(parent: Control, text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _field(parent: Control, hint: String, value: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = hint
	edit.text = value
	parent.add_child(edit)
	return edit


func _button(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
