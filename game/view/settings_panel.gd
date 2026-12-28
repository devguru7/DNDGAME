extends PanelContainer
## The settings window, the same in the main menu and during a game.

const Windows := preload("res://view/windows.gd")
const Settings := preload("res://view/settings.gd")
const WaysPanel := preload("res://view/ways_panel.gd")
const VoicePanel := preload("res://view/voice_panel.gd")

signal closed

var _waiting := "" # the action whose new key is awaited
var _refused := false # the last key pressed for it will not do
var _buttons: Dictionary = {}
var _refresh: Array[Callable] = []
var _voice: VoicePanel
var ways := WaysPanel.new()
var table := "each" # the rule of the master, while a game goes on
var _mouse_hint := Label.new()
var _flat := false
var _checks: Dictionary = {}


func _init() -> void:
	if not Windows.dress(self, "panel", 22):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.07, 0.10, 0.13)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(12)
		add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	add_child(column)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 24)
	column.add_child(sides)
	var view := VBoxContainer.new()
	view.custom_minimum_size = Vector2(330, 0)
	sides.add_child(view)
	_head(view, "Изображение, звук и мышь")
	_slider(view, "Угол обзора", "fov", "%d°", 1.0)
	_slider(view, "Скорость мыши", "mouse", "%d%%", 100.0)
	_slider(view, "Громкость", "volume", "%d%%", 100.0)
	_slider(view, "Размер текста и панелей", "text", "%d%%", 100.0)
	var quality := OptionButton.new()
	for text in ["Графика: быстрая", "Графика: обычная", "Графика: чёткая"]:
		quality.add_item(text)
	quality.focus_mode = Control.FOCUS_NONE
	quality.item_selected.connect(func(index: int) -> void: _change("quality", index))
	_refresh.append(func() -> void: quality.select(Settings.read("quality")))
	view.add_child(quality)
	for entry: Array in [["shadows", "Тени"], ["flashes", "Яркие вспышки"], ["shake", "Тряска камеры"], ["fewer", "Меньше эффектов"], ["invert", "Обратная мышь по вертикали"], ["fullscreen", "Во весь экран"]]:
		var check := CheckButton.new()
		check.text = entry[1]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void: _change(entry[0], on))
		_refresh.append(func() -> void: check.set_pressed_no_signal(Settings.read(entry[0])))
		view.add_child(check)
		_checks[entry[0]] = check
	_checks["fewer"].visible = false # there are such effects only in the flat picture

	var tabs := TabContainer.new()
	tabs.focus_mode = Control.FOCUS_NONE
	sides.add_child(tabs)
	var keys := VBoxContainer.new()
	keys.name = "Клавиши"
	tabs.add_child(keys)
	_head(keys, "Клавиши: нажмите на строку, затем на новую клавишу")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(380, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	keys.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for action: String in Settings.ACTIONS:
		_bound(list, action)
	_head(list, "Ещё в новом бою: та же клавиша, но держать")
	for action: String in Settings.HOLDS:
		_bound(list, action)
	_mouse_hint.text = "Мышь: левая — удар, правая — точное наведение (в новом\nбою коротко — блок, держать — наведение), средняя —\nметка союзникам. Esc, Enter и F3 не меняются."
	_mouse_hint.add_theme_font_size_override("font_size", 13)
	keys.add_child(_mouse_hint)
	tabs.add_child(ways)
	_voice = VoicePanel.new()
	_voice.name = "Голос"
	tabs.add_child(_voice)
	_slider(_voice.sliders, "Чувствительность микрофона", "mic_gain", "%d%%", 100.0)
	var row := HBoxContainer.new()
	column.add_child(row)
	_button(row, "Клавиши по умолчанию", func() -> void:
		Settings.reset_keys()
		Settings.store()
		_names())
	_button(row, "Готово", close)
	visible = false


## For the game in the flat picture, where the mouse has a pointer.
func flatten() -> void:
	_flat = true
	_checks["flashes"].text = "Вспышки от ударов и мигание огней"
	_checks["shake"].text = "Тряска картинки от ударов"
	_checks["fewer"].visible = true
	_mouse_hint.text = "Мышь: герой смотрит на указатель; левая — удар, правая —\nблок (в новом бою), средняя — метка союзникам.\nСкорость указателя — та же, что во всей системе."


func _bound(list: Control, action: String) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func() -> void:
		_waiting = action
		_refused = false
		_names())
	list.add_child(button)
	_buttons[action] = button


func _head(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	parent.add_child(label)


func _button(parent: Control, text: String, pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(pressed)
	parent.add_child(button)


func _slider(parent: Control, title: String, name: String, format: String, factor: float) -> void:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)
	var slider := HSlider.new()
	var limits: Array = Settings.LIMITS[name]
	slider.min_value = limits[0]
	slider.max_value = limits[1]
	slider.step = limits[2]
	slider.focus_mode = Control.FOCUS_NONE
	var caption := func() -> void: label.text = title + ": " + format % roundi(float(Settings.read(name)) * factor)
	slider.value_changed.connect(func(value: float) -> void:
		Settings.put(name, value)
		caption.call()
		if name != "text":
			Settings.apply(get_tree()))
	# Resizing the window under the pointer while dragging would make the slider jump.
	slider.drag_ended.connect(func(_changed: bool) -> void: _change(name, slider.value))
	_refresh.append(func() -> void:
		slider.set_value_no_signal(Settings.read(name))
		caption.call())
	parent.add_child(slider)


func _change(name: String, value: Variant) -> void:
	Settings.put(name, value)
	Settings.store()
	if is_inside_tree():
		Settings.apply(get_tree())


func _names() -> void:
	for action: String in _buttons:
		var held := Settings.HOLDS.has(action)
		var now := ("держать " if held else "") + Settings.key_name(action)
		if action == _waiting:
			now = "эта занята, нажмите другую…" if _refused else "нажмите клавишу…"
		var name: String = (Settings.HOLDS if held else Settings.ACTIONS)[action][0]
		if _flat and action in Settings.ONLY_3D:
			name = "%s (%s — только в 3D)" % [Settings.FLAT[action], name.to_lower()] if Settings.FLAT.has(action) else name + " · только в 3D"
		_buttons[action].text = "%s — %s" % [name, now]


func open() -> void:
	_waiting = ""
	for update in _refresh:
		update.call()
	_names()
	_voice.refresh()
	ways.refresh(table)
	visible = true


func close() -> void:
	_waiting = ""
	_voice.leave()
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled() # nothing behind this window hears the keys
	if event.physical_keycode == KEY_ESCAPE:
		if _waiting == "":
			close()
		_waiting = ""
	elif _waiting != "":
		_refused = not Settings.bind(_waiting, event.physical_keycode)
		if not _refused:
			_waiting = ""
			Settings.store()
	_names()
