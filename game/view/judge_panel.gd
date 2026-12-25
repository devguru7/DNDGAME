extends PanelContainer
## The master's card for one proposal: allow, refuse, or ask for a check.

signal ruling(kind: String, data: Dictionary)

const Skills := preload("res://core/skills.gd")
const Proposals := preload("res://sim/proposals.gd")
const Situations := preload("res://core/situations.gd")
const Wonders := preload("res://core/wonders.gd")
const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const SAVES := {"str": "Силы", "dex": "Ловкости", "con": "Телосложения", "int": "Интеллекта", "wis": "Мудрости", "cha": "Харизмы"}

var _title := Label.new()
var _story := Label.new()
var _planned: Button
var _form := VBoxContainer.new()
var _rolled := VBoxContainer.new()
var _result := Label.new()
var _skill := OptionButton.new()
var _dc := SpinBox.new()
var _mode := OptionButton.new()
var _hidden := CheckBox.new()
var _win := OptionButton.new()
var _lose := OptionButton.new()
var _note := LineEdit.new()
var _shown := 0
var _pid := 0
var _sit := "" # the situation the card is about, "" for a free idea
var _spell := "" # the spell the hero casts through the master


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	add_child(box)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(360, 0)
	box.add_child(_title)
	_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story.custom_minimum_size = Vector2(360, 0)
	_story.add_theme_font_size_override("font_size", 14)
	_story.modulate = Color(1, 1, 1, 0.85)
	box.add_child(_story)
	_planned = _button("", "planned")
	box.add_child(_planned)
	box.add_child(_form)
	box.add_child(_rolled)
	_note.placeholder_text = "Пояснение игрокам (причина, подсказка)"
	_note.max_length = Proposals.TEXT_LIMIT
	_form.add_child(_note)
	_row(_form, [_button("Разрешить без броска", "allow"), _button("Отклонить", "reject")])
	for skill: String in Skills.LIST:
		_skill.add_item(Skills.title(skill))
		_skill.set_item_metadata(-1, skill)
	_skill.add_item("Спасбросок врага")
	_skill.set_item_metadata(-1, "save")
	_dc.min_value = 5
	_dc.max_value = 30
	_dc.value = 14
	_dc.prefix = "СЛ"
	_row(_form, [_skill, _dc])
	for text in ["Обычный бросок", "Преимущество", "Помеха"]:
		_mode.add_item(text)
	_hidden.text = "Скрытый бросок"
	_row(_form, [_mode, _hidden])
	for pair: Array in [[_win, "Успех: "], [_lose, "Провал: "]]:
		for effect: String in Proposals.CONSEQUENCES:
			pair[0].add_item(pair[1] + Proposals.CONSEQUENCES[effect])
			pair[0].set_item_metadata(-1, effect)
		_form.add_child(pair[0])
	_form.add_child(_button("Назначить проверку и бросить", "check"))
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rolled.add_child(_result)
	_row(_rolled, [_button("Применить", "apply"), _button("Отменить", "cancel")])
	for control: Control in [_skill, _mode, _hidden, _win, _lose]:
		control.focus_mode = Control.FOCUS_NONE
	visible = false


func _row(parent: Control, children: Array) -> void:
	var row := HBoxContainer.new()
	for child: Control in children:
		child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(child)
	parent.add_child(row)


func _button(text: String, kind: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_press.bind(kind))
	return button


func _press(kind: String) -> void:
	var data := {"pid": _pid}
	var note := _note.text.strip_edges()
	var win: String = _win.get_item_metadata(_win.selected)
	if kind == "planned":
		var entry: Dictionary = Situations.ALL[_sit]
		ruling.emit("check", {"pid": _pid, "skill": entry["skill"], "dc": entry["dc"], "mode": 0, "hidden": false, "win": "plan", "lose": "plan", "note": note})
		return
	match kind:
		"allow":
			data.merge({"win": win, "note": note})
		"reject":
			data["note"] = note
		"check":
			var mode: int = [0, 1, -1][_mode.selected]
			data.merge({"skill": _skill.get_item_metadata(_skill.selected), "dc": int(_dc.value), "mode": mode,
				"hidden": _hidden.button_pressed, "win": win, "lose": _lose.get_item_metadata(_lose.selected), "note": note})
	ruling.emit(kind, data)


## Shows the oldest unanswered proposal; keeps the master's choices while it stays the same.
func show_queue(proposals: Array, tick := 0.0) -> void:
	visible = not proposals.is_empty()
	if proposals.is_empty():
		_shown = 0
		return
	var item: Dictionary = proposals[0]
	_pid = item["id"]
	if _shown != _pid:
		_shown = _pid
		_note.text = ""
		_note.release_focus()
		_sit = item.get("sit", "")
		_spell = item.get("spell", "")
		_lay_out()
	var waiting := "" if proposals.size() == 1 else "  (ещё в очереди: %d)" % (proposals.size() - 1)
	_title.text = "%s · %s%s\n«%s»" % [item["name"], Proposals.ABOUT[item["about"]], waiting, item["text"]]
	var rolled: bool = item["state"] == "rolled"
	_story.visible = _sit != "" or _spell != ""
	if _spell != "":
		var spell: Dictionary = Wonders.ALL[_spell]
		_title.text = "%s · заклинание%s\n%s — %s" % [item["name"], waiting, spell["name"], "заговор" if spell["circle"] == 0 else ["I", "II", "III"][int(spell["circle"]) - 1] + " круг" + (", вне боя ритуал" if spell["ritual"] else "")]
		if item["text"] != spell["card"]:
			_title.text += "\n«%s»" % item["text"]
		_story.text = "%s\n%s · %s · %s%s%s\nОтказ ничего не стоит, разрешение и бросок тратят ячейку" % [spell["card"], Clock.told(spell["time"]), spell["range"], "концентрация, " if spell["keep"] else "", Clock.told(spell["lasts"]),
			" · материалы на %d зм" % spell["cost"] if spell["cost"] > 0 else ""]
	_planned.visible = _sit != "" and not rolled
	if _sit != "":
		var entry: Dictionary = Situations.ALL[_sit]
		_title.text = "%s · ситуация%s\n%s" % [item["name"], waiting, entry["title"]]
		_story.text = "%s\nУспех: %s\nПровал: %s" % [entry["goal"], entry["win"], entry["lose"]]
		_planned.text = "По замыслу: %s СЛ %d%s · ещё %d с" % [Skills.LIST[entry["skill"]][1], entry["dc"], {1: ", преимущество", -1: ", помеха"}.get(int(item.get("odds", 0)), "") + Skills.rattle(item.get("mail", "")),
			maxi(0, ceili((float(item["answer_by"]) - tick) / C.TPS))]
	set_deferred("offset_top", offset_bottom) # shrink to the new contents, growing upward
	_form.visible = not rolled
	_rolled.visible = rolled
	if rolled:
		_result.text = "%s: %d + %d против СЛ %d — %s%s\nПрименится: %s" % ["Спасбросок врага" if item["skill"] == "save" else Skills.title(item["skill"]), item["face"], item["bonus"], item["dc"],
			"УСПЕХ" if item["success"] else "ПРОВАЛ", " (скрыто от игроков)" if item["hidden"] else "",
			Proposals.CONSEQUENCES[item["win"] if item["success"] else item["lose"]]]


## A new card: for a situation the plan is already filled in and only waits for changes.
func _lay_out() -> void:
	for list: OptionButton in [_win, _lose]:
		for i in list.item_count:
			var plan: bool = list.get_item_metadata(i) == "plan"
			if plan:
				list.set_item_disabled(i, _sit == "")
			if plan if _sit != "" else i == 0:
				list.select(i)
	if _sit != "":
		_skill.select(Skills.LIST.keys().find(Situations.ALL[_sit]["skill"]))
		_dc.value = Situations.ALL[_sit]["dc"]
	var saves: String = Wonders.ALL[_spell]["save"] if _spell != "" else ""
	_skill.set_item_disabled(_skill.item_count - 1, saves == "")
	_skill.set_item_text(_skill.item_count - 1, "Спасбросок врага" + (": " + SAVES[saves] if saves != "" else ""))
	if saves != "":
		_skill.select(_skill.item_count - 1)
	elif _skill.selected == _skill.item_count - 1:
		_skill.select(0)
	if _spell != "":
		for i in _win.item_count:
			if _win.get_item_metadata(i) == Wonders.ALL[_spell]["win"]:
				_win.select(i)
	_mode.select(0)
	_hidden.button_pressed = false
