extends PanelContainer
## The master's saves: keep the game on pause, bring back a kept one.

signal ruling(kind: String, data: Dictionary)

const Combat := preload("res://core/combat.gd")
const TITLES := {"manual": "Моё сохранение", "auto": "Автосохранение"}
const PLACES := {"pier": "причал", "yard": "двор", "gallery": "галерея", "finale": "финал", "": "свободный бой"}

var _save: Button
var _loads: Dictionary = {} # slot -> Button
var _infos: Dictionary = {}
var _armed := "" # loading throws away what is on screen, so it takes two presses


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(360, 0)
	add_child(box)
	_save = _button(box, "Сохранить сейчас (на паузе)", func() -> void: ruling.emit("save", {}))
	for slot: String in TITLES:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 14)
		box.add_child(label)
		_infos[slot] = label
		_loads[slot] = _button(box, "", func() -> void: _load(slot))
	var note := Label.new()
	note.text = "Автосохранение пишется перед финалом, при уходе мастера, при закрытии игры и раз в минуту боя."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85))
	box.add_child(note)
	visible = false


func _button(parent: Control, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _load(slot: String) -> void:
	if _armed != slot:
		_armed = slot
		return
	_armed = ""
	ruling.emit("load", {"slot": slot})


func refresh(snap: Dictionary) -> void:
	_save.disabled = snap.get("phase", "") != "running" or not snap.get("paused", false)
	var saves: Dictionary = snap.get("gm", {}).get("saves", {})
	for slot: String in TITLES:
		var info: Dictionary = saves.get(slot, {})
		var button: Button = _loads[slot]
		button.disabled = info.is_empty()
		button.text = "Загрузить: нажмите ещё раз" if _armed == slot else "Загрузить"
		if info.is_empty():
			(_infos[slot] as Label).text = "%s — пусто" % TITLES[slot]
			continue
		var zone: int = Time.get_time_zone_from_system()["bias"] * 60
		var at := Time.get_datetime_dict_from_unix_time(int(info["at"]) + zone)
		var place: String = PLACES.get(info["stage"], str(info["stage"]))
		(_infos[slot] as Label).text = "%s — %02d.%02d %02d:%02d, %s, %d-я секунда, %s\n%s" % [TITLES[slot],
			at["day"], at["month"], at["hour"], at["minute"], place, int(info["seconds"]), (Combat.ALL[info["combat"]]["name"] as String).to_lower(), info["heroes"]]
