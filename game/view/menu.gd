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

static var last := {"name": "", "invite": "", "address": "127.0.0.1", "port": C.PORT, "code": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}

static var _known := false # the profile was read into the fields above

var _main: Node
var _error: Label


func setup(main: Node, error: String) -> void:
	_main = main
	if not _known: # the first menu of this launch
		_known = true
		last.merge(Settings.profile.duplicate(true), true)
	var back := ColorRect.new()
	back.color = Color(0.06, 0.11, 0.15)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 28)
	center.add_child(sides)
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 8)
	sides.add_child(box)
	_text(box, "Третий звон", 40)
	_text(box, "Первое испытание · сборка " + C.VERSION, 14)
	_error = _text(box, error, 16)
	_error.add_theme_color_override("font_color", Color(1.0, 0.55, 0.4))
	_button(box, "Создать по Wi-Fi (я мастер)", func() -> void: _main.host.call_deferred(C.PORT))
	box.add_child(HSeparator.new())
	_text(box, "Подключиться к игре", 18)
	var hero_name := _field(box, "Ваше имя (до %d букв)" % C.NAME_LIMIT, str(last["name"]))
	hero_name.max_length = C.NAME_LIMIT
	var classes := OptionButton.new()
	for kind: String in C.HEROES:
		classes.add_item("%s — %s" % [C.HEROES[kind]["name"], C.CLASS_HINTS[kind]])
	classes.selected = clampi(int(last["cls"]), 0, C.HEROES.size() - 1)
	box.add_child(classes)
	var blood := HBoxContainer.new()
	box.add_child(blood)
	var kins := OptionButton.new()
	kins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for kin: String in Kin.ALL:
		kins.add_item(Kin.ALL[kin]["name"])
	kins.selected = maxi(0, Kin.ALL.keys().find(last["kin"]))
	blood.add_child(kins)
	var lines := OptionButton.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blood.add_child(lines)
	var traits := _text(box, "", 13)
	traits.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	traits.custom_minimum_size = Vector2(520, 76) # the longest text: the buttons below do not jump
	var origin := func() -> String:
		var kin: String = Kin.ALL.keys()[kins.selected]
		return Kin.join(kin, Kin.ALL[kin]["lines"].keys()[maxi(0, lines.selected)])
	var guise := func() -> String: # the species shows only what it has, the rest waits
		var pair := Kin.split(origin.call())
		return Guise.write(Guise.fit(last["guise"], pair[0], pair[1]))
	var wardrobe := Wardrobe.new()
	wardrobe.alignment = BoxContainer.ALIGNMENT_CENTER
	wardrobe.setup(Vector2i(330, 430))
	wardrobe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sides.add_child(wardrobe)
	var dress := func(index: int) -> void:
		var kind: String = C.HEROES.keys()[index]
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
	wardrobe.add_child(edit)
	edit.pressed.connect(func() -> void:
		var pair := Kin.split(origin.call())
		creator.open({"cls": C.HEROES.keys()[classes.selected], "look": wardrobe.look, "kin": pair[0], "line": pair[1],
			"guise": last["guise"], "name": hero_name.text, "bio": last["bio"]}))
	var invite := _field(box, "Вставьте приглашение (начинается с TB1:)", str(last["invite"]))
	_text(box, "или введите вручную (только локальная сеть):", 13)
	var row := HBoxContainer.new()
	box.add_child(row)
	var address := _field(row, "Адрес", str(last["address"]))
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var port := _field(row, "Порт", str(last["port"]))
	port.custom_minimum_size = Vector2(80, 0)
	var code := _field(row, "Код", str(last["code"]))
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(box, "Подключиться", func() -> void:
		last = {"name": hero_name.text.strip_edges(), "invite": invite.text.strip_edges(), "address": address.text.strip_edges(),
			"port": port.text.to_int(), "code": code.text.strip_edges(), "cls": classes.selected, "looks": last["looks"], "kin": last["kin"], "lines": last["lines"],
			"guise": last["guise"], "bio": last["bio"]}
		_remember()
		var target := {"address": last["address"], "port": last["port"], "code": last["code"], "certificate": ""}
		if last["invite"] != "":
			target = Invite.decode(last["invite"])
			if target.is_empty():
				_error.text = "Приглашение повреждено: скопируйте строку целиком"
				return
		target["cls"] = C.HEROES.keys()[classes.selected]
		target["look"] = wardrobe.look
		target["origin"] = origin.call()
		target["guise"] = guise.call()
		target["bio"] = last["bio"]
		target["name"] = last["name"]
		_main.join.call_deferred(target))
	box.add_child(HSeparator.new())
	_button(box, "Тренировка в одиночку: удары, груз и формулы", func() -> void:
		last["name"] = hero_name.text.strip_edges()
		last["cls"] = classes.selected
		_remember()
		_main.practice.call_deferred(C.HEROES.keys()[classes.selected], wardrobe.look, origin.call(), guise.call()))
	var settings := SettingsPanel.new()
	add_child(settings)
	settings.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	settings.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings.grow_vertical = Control.GROW_DIRECTION_BOTH
	_button(box, "Настройки и клавиши", settings.open)
	_button(box, "Выход", func() -> void: get_tree().quit())
	_text(box, "Includes material from the SRD 5.2.1 by Wizards of the Coast LLC, CC BY 4.0.\nПолный текст — THIRD_PARTY_NOTICES.txt", 11)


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


func _button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
