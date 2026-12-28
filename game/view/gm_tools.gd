extends PanelContainer
## The master's improvisation: ask for a roll, reward, correct health with a reason,
## bring in reinforcements and give orders.

signal ruling(kind: String, data: Dictionary)
signal preview(point: Vector3)

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Ease := preload("res://core/games/ease.gd")
const Ways := preload("res://core/ways.gd")
const Clock := preload("res://core/clock.gd")
const Map := preload("res://core/map.gd")
const Conditions := preload("res://core/conditions.gd")
const Items := preload("res://core/items.gd")

const SPAWNABLE := ["guard", "lookout"]
const SPANS := [C.ROUND, 5 * C.ROUND, C.MINUTE, 0] # 0: until the master lifts it
const ORDERS := [["hold", "Стоять"], ["guard", "Охранять точку"], ["retreat", "Отступить"], ["", "Снять приказ"]]

var _hero := OptionButton.new()
var _anyone := OptionButton.new()
var _condition := OptionButton.new()
var _span := OptionButton.new()
var _source := OptionButton.new()
var _condition_buttons: Array[Button] = []
var _reason := LineEdit.new()
var _kind := OptionButton.new()
var _place := OptionButton.new()
var _friendly := CheckButton.new()
var _feel := OptionButton.new() # how strict the small games are for all of them
var _shaky := CheckBox.new()
var _table := OptionButton.new() # dice or hands for all of them
var _hero_buttons: Array[Button] = []
var _hp_buttons: Array[Button] = []
var _order_buttons: Array[Button] = []
var _thing := OptionButton.new()
var _add: Button
var _clear: Button
var _listed: Array = []
var _heroes: Array = []
var _monsters: Array = []


func _button(parent: Control, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row


func _head(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	parent.add_child(label)


func _init() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(330, 0)
	add_child(box)
	_head(box, "Герой")
	box.add_child(_hero)
	var rewards := _row(box)
	_hero_buttons.append(_button(rewards, "Запросить бросок", func() -> void: ruling.emit("roll", {"seat": _picked(_hero)})))
	_hero_buttons.append(_button(rewards, "Вдохновение", func() -> void: ruling.emit("inspire", {"seat": _picked(_hero)})))

	for kind: String in Items.ALL:
		_thing.add_item(Items.ALL[kind]["name"])
		_thing.set_item_metadata(-1, kind)
		_thing.set_item_tooltip(-1, Items.ALL[kind]["text"])
	_thing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thing.clip_text = true
	var gifts := _row(box)
	gifts.add_child(_thing)
	_hero_buttons.append(_button(gifts, "Дать", func() -> void: ruling.emit("grant", {"what": _thing.get_selected_metadata(), "seat": _picked(_hero)})))
	_hero_buttons.append(_button(gifts, "Под камеру", func() -> void: ruling.emit("grant", {"what": _thing.get_selected_metadata(), "seat": 0})))

	_head(box, "Кто: правка HP, приказы, состояния")
	box.add_child(_anyone)
	_reason.placeholder_text = "Причина правки (обязательна)"
	_reason.max_length = 200
	box.add_child(_reason)
	_reason.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ESCAPE, KEY_ENTER]:
			_reason.accept_event()
			_reason.release_focus())
	var health := _row(box)
	for delta: int in [-5, -1, 1, 5]:
		_hp_buttons.append(_button(health, "%+d" % delta, func() -> void:
			ruling.emit("adjust", {"id": _picked(_anyone), "delta": delta, "reason": _reason.text.strip_edges()})))
	var orders := GridContainer.new()
	orders.columns = 2
	box.add_child(orders)
	for entry: Array in ORDERS:
		_order_buttons.append(_button(orders, entry[1], func() -> void: ruling.emit("order", {"id": _picked(_anyone), "order": entry[0]})))

	var state := _row(box)
	for kind: String in Conditions.ALL:
		_condition.add_item(Conditions.ALL[kind]["noun"])
		_condition.set_item_metadata(-1, kind)
		_condition.set_item_tooltip(-1, Conditions.ALL[kind]["text"])
	_condition.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_condition.item_selected.connect(func(_index: int) -> void: _describe())
	state.add_child(_condition)
	for ticks: int in SPANS:
		_span.add_item(Clock.during(ticks) if ticks > 0 else "пока не сниму")
	state.add_child(_span)
	_source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_source)
	var verbs := _row(box)
	_condition_buttons.append(_button(verbs, "Наложить", func() -> void:
		ruling.emit("afflict", {"id": _picked(_anyone), "kind": _condition.get_selected_metadata(), "source": _picked(_source), "seconds": SPANS[_span.selected] / C.TPS})))
	_condition_buttons.append(_button(verbs, "Снять", func() -> void:
		ruling.emit("cure", {"id": _picked(_anyone), "kind": _condition.get_selected_metadata()})))

	_head(box, "Враги: до боя и подкрепление")
	var spawn := _row(box)
	for kind: String in SPAWNABLE:
		_kind.add_item(C.MONSTERS[kind]["name"])
	spawn.add_child(_kind)
	for place: Array in Map.spawn_places():
		_place.add_item(place[0])
	_place.add_item("В кольце под камерой")
	_place.item_selected.connect(func(index: int) -> void:
		if index < Map.spawn_places().size():
			preview.emit(Map.spawn_places()[index][1]))
	spawn.add_child(_place)
	_add = _button(box, "Добавить врага", func() -> void:
		var here: bool = _place.selected >= Map.spawn_places().size()
		if not here:
			preview.emit(Map.spawn_places()[_place.selected][1])
		ruling.emit("spawn", {"what": SPAWNABLE[_kind.selected], "place": -2 if here else _place.selected}))
	_clear = _button(box, "Убрать расставленных", func() -> void: ruling.emit("clear", {}))

	_friendly.text = "Взрывы задевают своих"
	_friendly.button_pressed = true
	_friendly.focus_mode = Control.FOCUS_NONE
	_friendly.toggled.connect(func(on: bool) -> void: ruling.emit("friendly", {"value": on}))
	box.add_child(_friendly)
	for rule: String in Ways.TABLES:
		_table.add_item("Бой и проверки: " + str(Ways.TABLES[rule]).to_lower())
		_table.set_item_metadata(-1, rule)
	_table.focus_mode = Control.FOCUS_NONE
	_table.item_selected.connect(func(index: int) -> void: ruling.emit("table", {"value": _table.get_item_metadata(index)}))
	box.add_child(_table)
	for rule: String in [Ease.EACH] + Ease.FEELS.keys():
		_feel.add_item("Короткие игры: " + ("как выбрал игрок" if rule == Ease.EACH else str(Ease.FEEL_NAMES[rule])))
		_feel.set_item_metadata(-1, rule)
	_feel.focus_mode = Control.FOCUS_NONE
	_feel.item_selected.connect(func(index: int) -> void: ruling.emit("feel", {"value": _feel.get_item_metadata(index)}))
	box.add_child(_feel)
	_shaky.text = "Удар сбивает руку в короткой игре"
	_shaky.focus_mode = Control.FOCUS_NONE
	_shaky.toggled.connect(func(on: bool) -> void: ruling.emit("feel", {"shaky": on}))
	box.add_child(_shaky)
	for option: OptionButton in [_hero, _thing, _anyone, _kind, _place, _condition, _span, _source]:
		option.focus_mode = Control.FOCUS_NONE
	visible = false


## Whom one fears or loves, and who holds, has to be somebody; the rest may come from the scene itself.
func _describe() -> void:
	var kind: String = _condition.get_selected_metadata()
	_condition.tooltip_text = Conditions.ALL[kind]["text"]
	_source.disabled = not Conditions.ALL[kind].has("needs_source")
	_span.disabled = not Conditions.timed(kind)


func _picked(option: OptionButton) -> int:
	return option.get_item_id(option.selected) if option.item_count > 0 else 0


func _fill(option: OptionButton, entries: Array) -> void:
	var chosen := _picked(option)
	option.clear()
	for entry: Array in entries:
		option.add_item(entry[1], entry[0])
		if entry[0] == chosen:
			option.select(option.item_count - 1)


## heroes and monsters: [[id, name], ...].
func refresh(snap: Dictionary, heroes: Array, monsters: Array) -> void:
	if heroes != _heroes:
		_heroes = heroes.duplicate(true)
		_fill(_hero, heroes)
	if heroes + monsters != _listed:
		_listed = (heroes + monsters).duplicate(true)
		_fill(_anyone, _listed)
		_fill(_source, [[0, "От кого: обстановка"]] + _listed.map(func(entry: Array) -> Array: return [entry[0], "От кого: " + str(entry[1])]))
		_describe()
	_monsters = monsters.map(func(entry: Array) -> int: return entry[0])
	var running: bool = snap.get("phase", "") == "running"
	for button: Button in _hero_buttons:
		button.disabled = not running or heroes.is_empty()
	for button: Button in _hp_buttons:
		button.disabled = not running or _listed.is_empty()
	for button: Button in _condition_buttons:
		button.disabled = not running or _listed.is_empty()
	for button: Button in _order_buttons:
		button.disabled = not running or _picked(_anyone) not in _monsters
	_add.disabled = snap.get("phase", "") == "ended"
	_clear.disabled = snap.get("phase", "") != "lobby"
	_friendly.disabled = snap.get("phase", "") != "lobby"
	_friendly.set_pressed_no_signal(snap.get("friendly", true))
	_table.select(maxi(0, Ways.TABLES.keys().find(snap.get("table", "each"))))
	_table.disabled = snap.get("combat", "") != Combat.NEW
	_feel.select(([Ease.EACH] + Ease.FEELS.keys()).find(snap.get("feel", Ease.EACH)))
	_feel.disabled = _table.disabled
	_shaky.set_pressed_no_signal(snap.get("shaky", true))
	_shaky.disabled = _table.disabled
