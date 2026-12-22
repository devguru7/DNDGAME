extends PanelContainer
## The master's card for one proposal: allow, refuse, or ask for a check.

signal ruling(kind: String, data: Dictionary)

const Skills := preload("res://core/skills.gd")
const Proposals := preload("res://sim/proposals.gd")

var _title := Label.new()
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


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	add_child(box)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(360, 0)
	box.add_child(_title)
	box.add_child(_form)
	box.add_child(_rolled)
	_note.placeholder_text = "Пояснение игрокам (причина, подсказка)"
	_note.max_length = Proposals.TEXT_LIMIT
	_form.add_child(_note)
	_row(_form, [_button("Разрешить без броска", "allow"), _button("Отклонить", "reject")])
	for skill: String in Skills.LIST:
		_skill.add_item(Skills.title(skill))
		_skill.set_item_metadata(-1, skill)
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
func show_queue(proposals: Array) -> void:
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
	var waiting := "" if proposals.size() == 1 else "  (ещё в очереди: %d)" % (proposals.size() - 1)
	_title.text = "%s · %s%s\n«%s»" % [item["name"], Proposals.ABOUT[item["about"]], waiting, item["text"]]
	var rolled: bool = item["state"] == "rolled"
	set_deferred("offset_top", offset_bottom) # shrink to the new contents, growing upward
	_form.visible = not rolled
	_rolled.visible = rolled
	if rolled:
		_result.text = "%s: %d + %d против СЛ %d — %s%s\nПрименится: %s" % [Skills.title(item["skill"]), item["face"], item["bonus"], item["dc"],
			"УСПЕХ" if item["success"] else "ПРОВАЛ", " (скрыто от игроков)" if item["hidden"] else "",
			Proposals.CONSEQUENCES[item["win"] if item["success"] else item["lose"]]]
