extends CanvasLayer
## Main screen. Entered fields survive a failed connection.

const C := preload("res://core/config.gd")

static var last := {"address": "127.0.0.1", "port": C.PORT, "code": "", "cls": 0}

var _main: Node


func setup(main: Node, error: String) -> void:
	_main = main
	var back := ColorRect.new()
	back.color = Color(0.06, 0.11, 0.15)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	_text(box, "Третий звон", 42)
	_text(box, "Первое испытание · сборка " + C.VERSION, 15)
	if error != "":
		_text(box, error, 17).add_theme_color_override("font_color", Color(1.0, 0.55, 0.4))
	_button(box, "Создать по Wi-Fi (я мастер)", func() -> void: _main.host.call_deferred(C.PORT))
	box.add_child(HSeparator.new())
	_text(box, "Подключиться к игре (роль определяется кодом)", 17)
	var address := _field(box, "Адрес сервера", str(last["address"]))
	var port := _field(box, "Порт UDP", str(last["port"]))
	var code := _field(box, "Код приглашения", str(last["code"]))
	var classes := OptionButton.new()
	classes.add_item("Воин — держит стража мечом и толчком")
	classes.add_item("Волшебник — бьёт издалека и жжёт верёвку")
	classes.selected = int(last["cls"])
	box.add_child(classes)
	_button(box, "Подключиться", func() -> void:
		last = {"address": address.text.strip_edges(), "port": port.text.to_int(), "code": code.text.strip_edges(), "cls": classes.selected}
		_main.join.call_deferred(last["address"], last["port"], last["code"], "fighter" if classes.selected == 0 else "wizard"))
	box.add_child(HSeparator.new())
	_button(box, "Выход", func() -> void: get_tree().quit())
	_text(box, "Includes material from the SRD 5.2.1 by Wizards of the Coast LLC, CC BY 4.0.\nПолный текст — THIRD_PARTY_NOTICES.txt", 12)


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
