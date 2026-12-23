extends VBoxContainer
## Microphone settings and a trial of formulas. The trial only shows what was understood:
## it has no hero, no target and no way to cast.

const C := preload("res://core/config.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Phrases := preload("res://voice/phrases.gd")
const Abilities := preload("res://core/abilities.gd")
const Settings := preload("res://view/settings.gd")
const Voice := preload("res://voice/voice.gd")

const TRIAL := 4.0 # seconds to speak

var sliders := VBoxContainer.new() # filled by the settings window
var verdict_text := "" # what the trial heard last, for the checks

var _on := CheckButton.new()
var _auto := CheckButton.new()
var _devices := OptionButton.new()
var _state := Label.new()
var _lamp := ProgressBar.new()
var _class := OptionButton.new()
var _try := Button.new()
var _answer := Label.new()
var _request := 0
var _left := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(380, 0)
	add_theme_constant_override("separation", 7)
	_text(self, "Заклинания можно произносить. Звук распознаётся на этом компьютере, не сохраняется и никуда не отправляется.", 13)
	_on.text = "Микрофон включён"
	_on.focus_mode = Control.FOCUS_NONE
	_on.toggled.connect(func(on: bool) -> void:
		Settings.put("mic", on)
		_store()
		refresh())
	add_child(_on)
	_devices.focus_mode = Control.FOCUS_NONE
	_devices.clip_text = true
	_devices.item_selected.connect(func(index: int) -> void:
		Settings.put("mic_device", _devices.get_item_metadata(index))
		_store())
	add_child(_devices)
	add_child(sliders)
	_lamp.custom_minimum_size = Vector2(0, 12)
	_lamp.show_percentage = false
	_lamp.max_value = 1.0
	add_child(_lamp)
	_state.add_theme_font_size_override("font_size", 14)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_state)
	_auto.text = "Замечать конец фразы самому"
	_auto.tooltip_text = "Нажмите клавишу магии один раз и говорите. Без этого клавишу нужно держать"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.toggled.connect(func(on: bool) -> void:
		Settings.put("mic_auto", on)
		_store())
	add_child(_auto)
	add_child(HSeparator.new())
	var row := HBoxContainer.new()
	add_child(row)
	for kind: String in C.HEROES:
		if not Abilities.spoken(kind).is_empty():
			_class.add_item(C.HEROES[kind]["name"])
			_class.set_item_metadata(-1, kind)
	_class.focus_mode = Control.FOCUS_NONE
	row.add_child(_class)
	_try.text = "Проверить формулу"
	_try.focus_mode = Control.FOCUS_NONE
	_try.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_try.pressed.connect(trial)
	row.add_child(_try)
	_answer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_answer.custom_minimum_size = Vector2(0, 66)
	add_child(_answer)


func _text(parent: Control, text: String, size_px: int) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _store() -> void:
	Settings.store()
	Settings.hear()


func _ready() -> void:
	if Voice.current != null:
		Voice.current.decided.connect(_on_decided)
		Voice.current.state_changed.connect(refresh)


func refresh() -> void:
	_on.set_pressed_no_signal(Settings.read("mic"))
	_auto.set_pressed_no_signal(Settings.read("mic_auto"))
	_devices.clear()
	for device in Voice.devices():
		_devices.add_item("Устройство: " + ("как в системе" if device == "Default" else device))
		_devices.set_item_metadata(-1, device)
		if device == Settings.read("mic_device"):
			_devices.select(_devices.item_count - 1)
	var voice: Node = Voice.current
	var state: String = voice.state if voice != null else "off"
	_state.text = {"off": "Микрофон выключен. Все заклинания есть на клавишах", "starting": "Готовлю распознавание…",
		"ready": "Готово. Полоса показывает громкость", "failed": "Не работает: %s. Играть можно с клавиатуры" % (voice.fault if voice != null else "")}[state]
	if state == "ready" and voice.fault != "":
		_state.text = voice.fault
	_try.disabled = state != "ready"
	if state != "ready":
		_request = 0


## Listens once and shows the result.
func trial() -> void:
	var kind: String = _class.get_selected_metadata()
	Voice.current.reserved = true # the hero in the game behind this window may be of another class
	Voice.current.prepare(kind, Grimoire.ready(kind, Grimoire.FIRST.get(kind, [])).filter(func(id: String) -> bool: return Grimoire.ALL[id]["shape"] != "auto"))
	_request = Voice.current.listen()
	_left = TRIAL
	var some: Array = Abilities.spoken(kind)
	_answer.text = "Говорите: «%s» или любую формулу класса" % Abilities.ALL[some.pick_random()]["voice"].pick_random()


func leave() -> void:
	if _request != 0:
		Voice.current.drop()
		Voice.current.reserved = false
	_request = 0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_lamp.value = Voice.current.level if Voice.current != null else 0.0
	if _request != 0 and _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			Voice.current.finish()


func _on_decided(id: int, verdict: Dictionary) -> void:
	if id != _request:
		return
	_request = 0
	Voice.current.reserved = false
	var heard := "«%s»" % verdict["text"]
	verdict_text = {"cast": "Понято: %s" % (Phrases.entry(verdict["id"])["name"] if verdict.has("id") else ""),
		"choose": "%s подходит к двум заклинаниям: в игре будет выбор" % heard, "cancel": "Понято: отмена",
		"none": {"silence": "Ничего не слышно. Прибавьте чувствительность или смените устройство", "refusal": "%s — похоже на разговор, заклинания не будет" % heard,
			"unsure": "Неразборчиво: %s. Скажите чётче или ближе к микрофону" % heard, "late": "Компьютер не успевает распознавать", "closed": "%s — заклинание гримуара: в игре положите его на быструю клавишу" % heard}.get(verdict.get("why", ""),
			"%s — не формула" % heard)}[verdict["verdict"]]
	_answer.text = verdict_text
