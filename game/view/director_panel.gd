extends PanelContainer
## The master's mission controls: the mechanic, the countdown, speaking for others.

signal ruling(kind: String, data: Dictionary)

const RestBar := preload("res://view/rest_bar.gd")
const Stocks := preload("res://core/stocks.gd")
const Skills := preload("res://core/skills.gd")
const Mission := preload("res://sim/mission.gd")
const Situations := preload("res://core/situations.gd")

const HINT_LINE := "Пусть сам выбьет засов. Встань перед ним и вовремя отойди."

var _state := Label.new()
var _clues := Label.new()
var _hands_off := CheckBox.new()
var _places: Button
var _listing := false
var _hero := OptionButton.new()
var _skill := OptionButton.new()
var _mode := OptionButton.new()
var _speaker := OptionButton.new()
var _line := LineEdit.new()
var _lens: Button
var _countdown: Button
var _checkpoint: Button
var _skip: Button
var _rest: Button
var _talk_controls: Array[Control] = []
var _lens_armed := 0.0
var _heroes: Array = []


func _button(parent: Control, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(330, 0)
	add_child(box)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_state.custom_minimum_size = Vector2(330, 0)
	box.add_child(_state)
	var stances := _row(box)
	for entry: Array in [["agree", "Согласен"], ["refuse", "Против"], ["doubt", "Сомневается"]]:
		_talk_controls.append(_button(stances, entry[1], func() -> void: ruling.emit("stance", {"value": entry[0]})))
	var who := _row(box)
	who.add_child(_hero)
	for skill: String in Mission.TALK_SKILLS:
		_skill.add_item(Skills.title(skill))
		_skill.set_item_metadata(-1, skill)
	who.add_child(_skill)
	for text in ["Обычный", "Преимущество", "Помеха"]:
		_mode.add_item(text)
	var roll := _row(box)
	roll.add_child(_mode)
	_talk_controls.append(_button(roll, "Бросить", func() -> void:
		if _hero.item_count > 0:
			ruling.emit("persuade", {"seat": _hero.get_item_id(_hero.selected), "skill": _skill.get_item_metadata(_skill.selected),
				"mode": [0, 1, -1][_mode.selected]})))
	_button(box, "Разрешить повторить разговор", func() -> void: ruling.emit("retry_talk", {}))
	_rest = _button(box, "Короткий отдых группы", func() -> void: ruling.emit("rest", {}))
	_skip = _button(box, "Сразу перейти во двор", func() -> void: ruling.emit("skip", {}))
	_countdown = _button(box, "Начать отсчёт (финал)", func() -> void: ruling.emit("countdown", {}))
	_checkpoint = _button(box, "Вернуться к контрольной точке", func() -> void: ruling.emit("checkpoint", {}))
	_lens = _button(box, "Принять предъявление линзы (развязка)", func() -> void:
		if _lens_armed > 0.0:
			ruling.emit("lens", {})
			_lens_armed = 0.0
		else:
			_lens_armed = 4.0)
	_hands_off.text = "Ситуации без меня: сразу бросок по замыслу"
	_hands_off.focus_mode = Control.FOCUS_NONE
	_hands_off.toggled.connect(func(on: bool) -> void: ruling.emit("hands_off", {"value": on}))
	box.add_child(_hands_off)
	_places = _button(box, "", func() -> void: _listing = not _listing)
	_clues.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_clues.custom_minimum_size = Vector2(330, 0)
	_clues.add_theme_font_size_override("font_size", 14)
	box.add_child(_clues)
	var say := _row(box)
	for speaker: String in Mission.SPEAKERS:
		_speaker.add_item(speaker)
	say.add_child(_speaker)
	_line.placeholder_text = "Реплика, Enter"
	_line.max_length = 200
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.text_submitted.connect(func(text: String) -> void:
		ruling.emit("say", {"who": Mission.SPEAKERS[_speaker.selected], "text": text})
		_line.text = ""
		_line.release_focus())
	_line.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			_line.accept_event()
			_line.release_focus())
	say.add_child(_line)
	_button(box, "Подсказка про засов", func() -> void: ruling.emit("say", {"who": "Ведущий", "text": HINT_LINE}))
	for option: OptionButton in [_hero, _skill, _mode, _speaker]:
		option.focus_mode = Control.FOCUS_NONE
	visible = false


## heroes: [[seat, name], ...]; snap: the master's snapshot.
func refresh(snap: Dictionary, heroes: Array) -> void:
	var mission: Dictionary = snap.get("mission", {})
	var info: Dictionary = snap.get("gm", {})
	if heroes != _heroes:
		_heroes = heroes
		var chosen := _hero.get_item_id(_hero.selected) if _hero.item_count > 0 else 0
		_hero.clear()
		for entry: Array in heroes:
			_hero.add_item(entry[1], entry[0])
			if entry[0] == chosen:
				_hero.select(_hero.item_count - 1)
	var running: bool = snap.get("phase", "") == "running"
	var active: bool = mission.get("scene", "yard") == "mission"
	var talk: String = info.get("talk", "")
	var feeling: String = {"": "не определено", "agree": "согласен", "refuse": "против", "doubt": "сомневается"}[info.get("stance", "")]
	_state.text = "Механик: %s%s" % [feeling, {"": "", "told": " · всё рассказал", "failed": " · уговорить не вышло"}[talk]]
	if not active:
		_state.text = "Свободный бой: миссия не идёт, доступны только реплики."
	for control: Control in _talk_controls:
		(control as Button).disabled = not (running and active and talk == "")
	var rest: Array = mission.get("rest", [])
	_rest.text = RestBar.button(rest)
	_rest.disabled = not (running and active and mission.get("stage", "") != "finale") or not rest.is_empty() and (rest[0] > 0 or rest[1] >= Stocks.RESTS)
	_skip.disabled = not (running and active and mission.get("stage", "") == "pier")
	_countdown.disabled = not (running and active and mission.get("stage", "") != "finale")
	_checkpoint.disabled = not (active and mission.get("checkpoint", false))
	_lens.disabled = not (running and active)
	_lens.text = "Нажмите ещё раз: корабль спасён линзой" if _lens_armed > 0.0 else "Принять предъявление линзы (развязка)"
	_hands_off.set_pressed_no_signal(info.get("hands_off", false))
	_places.text = "Показать журнал группы" if _listing else "Показать, что можно сделать на этой сцене"
	if _listing:
		_clues.text = _offers(mission, info, heroes)
		return
	var clues: Array = mission.get("clues", [])
	_clues.text = "Что узнала группа:\n" + ("— пока ничего" if clues.is_empty() else "• " + "\n• ".join(PackedStringArray(clues)))


func _process(delta: float) -> void:
	_lens_armed = maxf(0.0, _lens_armed - delta)


## Every situation of the present stage: what it is, what it asks, and how it stands.
func _offers(mission: Dictionary, info: Dictionary, heroes: Array) -> String:
	var lines := PackedStringArray()
	var stage: String = mission.get("stage", "")
	for id: String in Situations.ALL:
		var entry: Dictionary = Situations.ALL[id]
		if entry.has("built") or mission.get("scene", "yard") not in Situations.scenes(id) or (entry.has("stages") and stage not in entry["stages"]):
			continue
		var state: String = {"won": "сделано", "lost": "упущено"}.get(mission.get("deeds", {}).get(id, ""), "")
		var tried: Array = info.get("tried", {}).get(id, [])
		if state == "" and not tried.is_empty():
			var names := PackedStringArray()
			for hero: Array in heroes:
				if hero[0] in tried:
					names.append(hero[1])
			state = "не вышло: " + ", ".join(names)
		lines.append("%s · %s %d%s" % [entry["title"], Skills.LIST[entry["skill"]][1], entry["dc"], "" if state == "" else " · " + state])
	return "\n".join(lines)
