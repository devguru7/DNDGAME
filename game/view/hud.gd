extends CanvasLayer
## All 2D interface. It displays state and reports button presses; it decides nothing.

signal action(name: String)
signal proposed(text: String)
signal ruling(kind: String, data: Dictionary)
signal preview(point: Vector3)

const Windows := preload("res://view/windows.gd")
const Judge := preload("res://view/judge_panel.gd")
const Director := preload("res://view/director_panel.gd")
const Tools := preload("res://view/gm_tools.gd")
const Saves := preload("res://view/save_panel.gd")
const Wardrobe := preload("res://view/wardrobe.gd")
const Creator := preload("res://view/creator.gd")
const Combat := preload("res://core/combat.gd")
const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")
const Settings := preload("res://view/settings.gd")
const SettingsPanel := preload("res://view/settings_panel.gd")
const SpellPage := preload("res://view/spell_page.gd")
const Fit := preload("res://view/fit.gd")
const HandZone := preload("res://view/hand_zone.gd")
const ShotZone := preload("res://view/shot_zone.gd")
const BlockBar := preload("res://view/block_bar.gd")
const BreathBar := preload("res://view/breath_bar.gd")
const WrestBar := preload("res://view/wrest_bar.gd")
const WaysBar := preload("res://view/ways_bar.gd")
const TurnBar := preload("res://view/turn_bar.gd")
const AnswerBar := preload("res://view/answer_bar.gd")
const RestBar := preload("res://view/rest_bar.gd")
const BattleScreen := preload("res://view/battle_screen.gd")
const KeyList := preload("res://view/key_list.gd")
const Frames := preload("res://view/frames.gd")

var _root := Control.new()
var _group := Label.new()
var _top := Label.new()
var _self := Label.new()
var _health := ProgressBar.new()
var _abilities := Label.new()
var _asked_line := "" # what the ability line was laid out for, and in what width
var _asked_room := 0.0
var _asked_own: Array = []
var _shown_own := ""
var _covered := false # by the page of the book
var _master := false
# What each line has to say; how much of it is written, and how large, depends on the room.
var _group_text := ""
var _own := ""
var _told: Array = []
var _chatted: Array = []
var _status_text := ""
var _heading := ""
var _goal := ""
var _clock := ""
var _danger := ""
var _toast_text := ""
var _hint := ""
var _speech := ""
var _prompt := Label.new()
var _log := Label.new()
var _toast := Label.new()
var _alarm := Label.new()
const DARK := Color(0.01, 0.015, 0.02, 0.965)
const OFF_BODY := 26.0 # in the flat picture: how much further the strips over and under the crosshair are from the middle of the hero
var flat := false # the world is a flat picture: the mouse has a pointer, and the middle of the window belongs to those who fight there
var _crosshair := Label.new()
var zone := HandZone.new() # of a blow, under the crosshair; only in the new way of fighting
var shot_zone := ShotZone.new() # of a shot, around whom it is for; the same
var block_bar := BlockBar.new() # when to press against a blow; the same
var wrest_bar := WrestBar.new() # how long to hold the key to get free; the same
var breath_bar := BreathBar.new() # what is left for rolls and dashes; the same
var ways_bar := WaysBar.new() # dice or hands for each sort of deed; the same
var turn_bar := TurnBar.new() # the action, the bonus action and the reaction; the same
var answer_bar := AnswerBar.new() # what R would answer right now; the same
var rest_bar := RestBar.new() # the short rest that goes on; the same
var screen := BattleScreen.new() # the plates of a hero in the flat picture; while they are there, his lines and those of the keys are not
var keys := KeyList.new() # on F1
var _invite := VBoxContainer.new()
var _dark := ColorRect.new() # a blinded hero sees no more than this
var _gm_panel := PanelContainer.new()
var _gm_info := Label.new()
var _result := PanelContainer.new()
var _result_title := Label.new()
var _result_buttons := HBoxContainer.new()
var _menu := PanelContainer.new()
var _sheet := PanelContainer.new()
var _sheet_text := Label.new()
var _sheet_log := Label.new()
var _lines: PackedStringArray = []
var _toast_left := 0.0
var gm_buttons: Dictionary = {}
var _judge := Judge.new()
var _ask := PanelContainer.new()
var _ask_title := Label.new()
var _ask_text := LineEdit.new()
var _ask_spell := Label.new()
var _spells: Array = [] # what may be cast through the master: [id, title, note]
var _chosen := 0 # 0: no spell
var asked_spell := "" # what was chosen when the line was sent
var _status := Label.new()
var _countdown := Label.new()
var _objective := Label.new()
var _subtitle := Label.new()
var _subtitle_left := 0.0
var _foes := VBoxContainer.new()
var _foe_scroll := ScrollContainer.new() # up to eight enemies must still fit a 768 px screen
var _info_scroll := ScrollContainer.new()
var _foe_buttons: Dictionary = {}
var _restore: Button
var _combat := OptionButton.new() # the way of fighting, the master's choice in the room
var _director := Director.new()
var _tools := Tools.new()
var _saves := Saves.new()
var _closet: Creator # built when first opened
var _wardrobe: Wardrobe
var _settings := SettingsPanel.new()
var ways: Control = _settings.ways # the page about dice and hands
var _page := SpellPage.new()
var _chat := Label.new()
var _chat_lines: Array = [] # [text, seconds left]


func _label(node: Label, preset: Control.LayoutPreset, size: int = 17) -> Label:
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_outline_color", Color.BLACK)
	node.add_theme_constant_override("outline_size", 5)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)
	node.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 16)
	node.grow_horizontal = Control.GROW_DIRECTION_BOTH if preset in [Control.PRESET_CENTER, Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM] else node.grow_horizontal
	return node


## Light stone and bright sky lie behind the words now.
func _backdrop(node: Label) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.06, 0.09, 0.55)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	node.add_theme_stylebox_override("normal", style)


## Gives every line its place: the group and the hero on the left, talk and the journal on the
## right, the rest in the middle above and below the crosshair. Each takes the room its
## neighbours have left, so no two lines meet and the crosshair stays free.
func _arrange() -> void:
	var room := get_viewport().get_visible_rect().size
	var side := Fit.side(room)
	var middle := Fit.middle(room)
	var over := room.y - maxf(84.0, _abilities.size.y + 28.0) # above the abilities, however many lines they take
	_health.position = Vector2(Fit.EDGE, over - _health.size.y)
	_health.visible = not _master and not screen.visible
	var plates := screen.visible
	var left_at := screen.hero.position.y - Fit.GAP if plates else over # the lowest the words at the left may come
	var right_at := screen.side.position.y - Fit.GAP if plates else over

	var top := left_at - (0.0 if plates else 26.0)
	if not _covered and _own != "":
		if _asked_own != [_own, side]: # it changes once a second, not every frame
			_asked_own = [_own, side]
			_shown_own = Fit.column(_own, _self, side, "ещё %d — " + Settings.key_name("sheet"))
		var own := Fit.write(_self, _shown_own, side, INF, [_self.get_theme_font_size("font_size")])
		top -= own.y
		Fit.put(_self, Vector2(Fit.EDGE, top), own)
	else:
		_self.visible = false
	var group := Fit.write(_group, _group_text, side, top - Fit.EDGE - Fit.GAP, [17, 15, 13])
	Fit.put(_group, Vector2(Fit.EDGE, Fit.EDGE), group)
	_invite.position = Vector2(Fit.EDGE, Fit.EDGE + group.y + Fit.GAP)

	var right := room.x - Fit.EDGE - side - (300.0 if _master else 0.0) # the right edge belongs to the master's panel
	var bottom := right_at - 2.0
	for entry: Array in [[_log, _told, 14], [_chat, _chatted, 16]]:
		var label: Label = entry[0]
		var said := Vector2.ZERO
		if not _covered or label == _chat:
			if label.get_meta("told", []) != [entry[1], side]:
				label.set_meta("told", [entry[1].duplicate(), side])
				label.set_meta("last", Fit.latest(label, entry[1], side, entry[2]))
			said = Fit.write(label, label.get_meta("last"), side, INF, [entry[2]])
		if _master and label == _chat: # its panels are on the right
			Fit.put(label, Vector2(Fit.EDGE, (room.y - said.y) / 2), said)
			continue
		Fit.put(label, Vector2(right, bottom - said.y), Vector2(side if said.y > 0.0 else 0.0, said.y))
		bottom -= said.y + (Fit.GAP if said.y > 0.0 else 0.0)
	var asked := Fit.write(_status, _status_text, side, bottom - Fit.EDGE, [15, 13])
	Fit.put(_status, Vector2(right, bottom - asked.y), Vector2(side if asked.y > 0.0 else 0.0, asked.y))

	var y := Fit.EDGE
	var high := room.y / 2 - Fit.ABOVE
	for entry: Array in [[_top, _heading, [20, 18]], [_objective, _goal, [16, 15, 14]], [_countdown, _clock, [30, 26]], [_alarm, _danger, [30, 26, 22]]]:
		var size := Fit.write(entry[0], entry[1], middle, high - y, entry[2])
		Fit.put(entry[0], Vector2((room.x - size.x) / 2, y), size)
		y += size.y + (3.0 if size.y > 0.0 else 0.0)
	if rest_bar.visible:
		rest_bar.position = Vector2((room.x - rest_bar.size.x) / 2, y)
		y += rest_bar.size.y + 3.0
	var told := Fit.write(_toast, _toast_text, middle, high - y, [18, 16, 14])
	Fit.put(_toast, Vector2((room.x - told.x) / 2, y if flat else high - told.y), told)

	var low := room.y / 2 + Fit.BELOW
	var floor_at := (screen.deeds.position.y if plates else _abilities.position.y if _abilities.visible else over) - Fit.GAP
	if turn_bar.visible:
		turn_bar.position = Vector2((room.x - turn_bar.size.x) / 2, floor_at - turn_bar.size.y)
		floor_at -= turn_bar.size.y + Fit.GAP
	if ways_bar.visible:
		ways_bar.position = Vector2((room.x - ways_bar.size.x) / 2, floor_at - ways_bar.size.y)
		floor_at -= ways_bar.size.y + Fit.GAP
	var kept := 0.0 if _speech == "" else 32.0 # at least a row for whoever speaks: the journal has all of it
	var prompt := Fit.write(_prompt, _hint, middle, floor_at - low - kept, [18, 16, 14])
	if flat: # at the bottom, over the clocks of the turn
		low = floor_at - prompt.y
		floor_at = low - Fit.GAP if prompt.y > 0.0 else floor_at
	Fit.put(_prompt, Vector2((room.x - prompt.x) / 2, low), prompt)
	var spare := floor_at - low - (prompt.y + Fit.GAP if prompt.y > 0.0 else 0.0)
	var speech := Fit.write(_subtitle, _speech, middle, floor_at - (room.y / 2 + Fit.BELOW) if flat else spare, [20, 18, 16, 14])
	Fit.put(_subtitle, Vector2((room.x - speech.x) / 2, floor_at - speech.y), speech)


## The page of the book lies where the hero's lines and the journal are. The bar of health stays.
func make_room(yes: bool) -> void:
	_covered = yes
	_arrange()


func _button(parent: Control, text: String, name: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: action.emit(name))
	parent.add_child(button)
	return button


func setup(master: bool) -> void:
	_master = master
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_dark.color = DARK
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.visible = false
	_root.add_child(_dark) # over the world, under every word
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(_group, Control.PRESET_TOP_LEFT)
	_label(_top, Control.PRESET_CENTER_TOP, 20)
	_label(_alarm, Control.PRESET_CENTER_TOP, 30)
	_alarm.add_theme_color_override("font_color", Color(1.0, 0.45, 0.25))
	_label(_objective, Control.PRESET_CENTER_TOP, 16)
	_objective.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_label(_countdown, Control.PRESET_CENTER_TOP, 30)
	_label(_subtitle, Control.PRESET_CENTER_BOTTOM, 20)
	_subtitle.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	_label(_self, Control.PRESET_BOTTOM_LEFT, 20)
	_self.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_health.show_percentage = false
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.custom_minimum_size = Vector2(240, 14)
	for pair: Array in [["background", Color(0.12, 0.05, 0.05, 0.85)], ["fill", Color(0.78, 0.22, 0.18)]]:
		var style := StyleBoxFlat.new()
		style.bg_color = pair[1]
		_health.add_theme_stylebox_override(pair[0], style)
	_root.add_child(_health)
	_health.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_health.visible = not master
	_label(_abilities, Control.PRESET_CENTER_BOTTOM, 18)
	_abilities.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_abilities.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_backdrop(_abilities)
	_backdrop(_prompt)
	_label(_prompt, Control.PRESET_CENTER, 18)
	_label(_toast, Control.PRESET_CENTER, 18)
	_label(_log, Control.PRESET_BOTTOM_RIGHT, 14)
	_log.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(_status, Control.PRESET_BOTTOM_RIGHT, 15)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label: Label in [_top, _objective, _countdown, _alarm, _toast, _prompt, _subtitle]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for node: Control in [_group, _self, _health, _log, _status, _top, _objective, _countdown, _alarm, _toast, _prompt, _subtitle]:
		node.set_anchors_preset(Control.PRESET_TOP_LEFT) # see _arrange

	_root.add_child(_ask)
	var ask_box := VBoxContainer.new()
	ask_box.custom_minimum_size = Vector2(520, 0)
	_ask.add_child(ask_box)
	ask_box.add_child(_ask_title)
	_ask_text.max_length = 200
	_ask_text.text_submitted.connect(func(text: String) -> void:
		asked_spell = _spells[_chosen - 1][0] if _chosen > 0 else ""
		close_ask()
		proposed.emit(text))
	# The field would swallow Escape itself, so it is caught before the field sees it.
	_ask_text.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			_ask_text.accept_event()
			asked_spell = ""
			close_ask()
			proposed.emit("")
		elif event is InputEventKey and event.pressed and event.physical_keycode in [KEY_UP, KEY_DOWN] and not _spells.is_empty():
			_ask_text.accept_event()
			_turn_page(1 if event.physical_keycode == KEY_DOWN else -1)
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not _spells.is_empty():
			_ask_text.accept_event()
			_turn_page(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
	ask_box.add_child(_ask_text)
	_ask_spell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask_spell.add_theme_font_size_override("font_size", 15)
	_ask_spell.custom_minimum_size = Vector2(520, 0)
	ask_box.add_child(_ask_spell)
	_ask.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_ask.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ask.grow_vertical = Control.GROW_DIRECTION_BOTH
	_ask.visible = false

	_root.add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_page.grow_vertical = Control.GROW_DIRECTION_BOTH

	_root.add_child(_judge)
	_judge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	_judge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_judge.ruling.connect(func(kind: String, data: Dictionary) -> void: ruling.emit(kind, data))

	_root.add_child(zone)
	zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shot_zone)
	shot_zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(block_bar)
	block_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(wrest_bar)
	wrest_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(breath_bar)
	breath_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(turn_bar)
	_root.add_child(ways_bar)
	_root.add_child(rest_bar)
	_root.add_child(answer_bar)
	answer_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(_crosshair, Control.PRESET_CENTER, 24)
	_crosshair.text = "+"
	_crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH

	_root.add_child(_invite)
	_invite.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	_root.add_child(_gm_panel)
	_gm_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_gm_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_gm_panel.visible = master
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(250, 0)
	_gm_panel.add_child(column)
	for mode: String in Combat.ALL:
		_combat.add_item(Combat.ALL[mode]["name"])
		_combat.set_item_metadata(-1, mode)
		_combat.set_item_tooltip(-1, Settings.spelled(Combat.title(mode)))
	_combat.focus_mode = Control.FOCUS_NONE
	_combat.item_selected.connect(func(index: int) -> void: ruling.emit("combat", {"value": _combat.get_item_metadata(index)}))
	column.add_child(_combat)
	for entry: Array in [["start_mission", "Начать: миссия «Маяк»"], ["start", "Начать: свободный бой"], ["pause", "Пауза / продолжить"]]:
		gm_buttons[entry[0]] = _button(column, entry[1], entry[0])
	column.add_child(_foe_scroll)
	_foe_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_foe_scroll.add_child(_foes)
	_foes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry: Array in [["release", "Вернуть ИИ  (%s)" % Settings.key_name("release")], ["hold", "Приказ: всем стоять"], ["unhold", "Снять приказы"],
			["release_cargo", "Освободить груз"], ["director", "Реплики и миссия (%s)…" % Settings.key_name("director")], ["tools", "Импровизация (%s)…" % Settings.key_name("tools")],
			["saves", "Сохранения…"],
			["replay", "Повторить"], ["lobby", "В комнату"]]:
		gm_buttons[entry[0]] = _button(column, entry[1], entry[0])
	_gm_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gm_info.add_theme_font_size_override("font_size", 14)
	_gm_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_info_scroll)
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_info_scroll.custom_minimum_size = Vector2(0, 86)
	_info_scroll.add_child(_gm_info)
	_root.add_child(_director)
	_director.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_director.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_director.offset_right -= 300
	_director.offset_left -= 300
	_director.offset_top += 150
	_director.ruling.connect(func(kind: String, data: Dictionary) -> void: ruling.emit(kind, data))
	_root.add_child(_tools)
	_tools.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_tools.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tools.offset_right -= 300
	_tools.offset_left -= 300
	_tools.offset_top += 110
	_tools.ruling.connect(func(kind: String, data: Dictionary) -> void: ruling.emit(kind, data))
	_tools.preview.connect(func(point: Vector3) -> void: preview.emit(point))
	_root.add_child(_saves)
	_saves.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_saves.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_saves.offset_right -= 300
	_saves.offset_left -= 300
	_saves.offset_top += 150
	_saves.ruling.connect(func(kind: String, data: Dictionary) -> void: ruling.emit(kind, data))

	_root.add_child(_result)
	var result_box := VBoxContainer.new()
	_result.add_child(result_box)
	_result_title.add_theme_font_size_override("font_size", 30)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_box.add_child(_result_title)
	result_box.add_child(_result_buttons)
	_result_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_title.custom_minimum_size = Vector2(620, 0)
	_result_title.add_theme_font_size_override("font_size", 22)
	if master:
		_button(_result_buttons, "Повторить", "replay")
		_button(_result_buttons, "В комнату", "lobby")
		_restore = _button(_result_buttons, "С контрольной точки", "checkpoint")
	_result.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_result.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result.grow_vertical = Control.GROW_DIRECTION_BOTH
	_result.visible = false

	_root.add_child(_menu)
	var menu_box := VBoxContainer.new()
	menu_box.custom_minimum_size = Vector2(280, 0)
	_menu.add_child(menu_box)
	var title := Label.new()
	title.text = "Личное меню · мир не на паузе"
	menu_box.add_child(title)
	_button(menu_box, "Продолжить", "resume")
	_button(menu_box, "Настройки и клавиши", "settings")
	_button(menu_box, "Выйти в главное меню", "leave")
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu.visible = false

	_root.add_child(_sheet)
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", 26)
	_sheet.add_child(pages)
	for page: Label in [_sheet_text, _sheet_log]:
		page.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		page.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pages.add_child(page)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sheet.grow_vertical = Control.GROW_DIRECTION_BOTH
	_sheet.visible = false
	_root.add_child(keys)
	_root.add_child(_settings)
	_settings.z_index = 2
	if flat:
		_settings.flatten()
	_settings.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_settings.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_settings.grow_vertical = Control.GROW_DIRECTION_BOTH
	_label(_chat, Control.PRESET_TOP_LEFT, 16)
	_chat.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
	_chat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chat.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if master else HORIZONTAL_ALIGNMENT_RIGHT
	for panel: PanelContainer in [_result, _director, _tools, _saves, _menu, _sheet, _ask]:
		_opaque(panel)


## Panels that cover the game are opaque enough to read over anything.
func _opaque(panel: PanelContainer) -> void:
	panel.z_index = 1 # over the words in the corners
	if Windows.dress(panel, "panel_dark" if panel in [_director, _tools, _saves] else "panel", 18):
		return
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.10, 0.13, 0.94)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)


func show_invite(line: String, code: String, addresses: PackedStringArray, port: int) -> void:
	var label := Label.new()
	label.text = "Приглашение для героев\nАдрес: %s\nПорт UDP: %d\nКод: %s" % [", ".join(addresses), port, code]
	_invite.add_child(label)
	for place: Control in [_invite, _menu.get_child(0)]:
		var copy := Button.new()
		copy.text = "Скопировать приглашение"
		copy.focus_mode = Control.FOCUS_NONE
		copy.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(line)
			toast("Скопировано. Отправьте эту строку друзьям"))
		place.add_child(copy)


## spells: what a caster may also ask for here, chosen with the arrows.
func open_ask(title: String, hint: String, spells: Array = []) -> void:
	_spells = spells
	_chosen = 0
	asked_spell = ""
	_ask_spell.visible = not spells.is_empty()
	_turn_page(0)
	_ask_title.text = title
	_ask_text.placeholder_text = hint
	_ask_text.text = ""
	_ask.visible = true
	_ask_text.grab_focus()


func _turn_page(step: int) -> void:
	_chosen = posmod(_chosen + step, _spells.size() + 1)
	_ask_spell.text = "Стрелки вверх и вниз — заклинание, исход которого решит мастер (%d в книге)" % _spells.size() if _chosen == 0 \
		else "%s · %d из %d\n%s" % [_spells[_chosen - 1][1], _chosen, _spells.size(), _spells[_chosen - 1][2]]
	_ask.set_deferred("size", Vector2.ZERO) # shrink back to a shorter note


func open_settings(table := "each") -> void:
	_settings.table = table
	_settings.open()


func add_chat(who: String, text: String) -> void:
	_chat_lines.append(["%s: %s" % [who, text], 14.0])
	while _chat_lines.size() > 5:
		_chat_lines.pop_front()
	_lines.append("[%s] %s" % [who, text]) # stays in the journal


## Whether the master is choosing a place for a new enemy.
func placing() -> bool:
	return _tools.visible


func close_ask() -> void:
	_ask.visible = false
	_ask_text.release_focus()


func asking() -> bool:
	return _ask.visible


## The looks of the hero, while the room waits for the start.
func open_wardrobe(kind: String, look: String, origin := "", guise := "", bio := "") -> void:
	if _closet == null:
		_closet = Creator.new()
		_root.add_child(_closet)
		_closet.setup(true)
		_wardrobe = _closet.turntable
		_closet.changed.connect(func(hero: Dictionary) -> void:
			ruling.emit("look", {"id": hero["look"], "guise": Creator.line_of(hero), "bio": hero["bio"]}))
		_closet.done.connect(func(_hero: Dictionary) -> void: action.emit("dressed"))
	var blood := Kin.split(origin)
	_closet.open({"cls": kind, "look": look, "kin": blood[0], "line": blood[1], "guise": Guise.read(guise), "bio": bio})


func close_wardrobe() -> void:
	if _closet != null:
		_closet.visible = false


func dressing() -> bool:
	return _closet != null and _closet.visible


func set_status(text: String) -> void:
	_status_text = text


func show_proposals(queue: Array, tick := 0.0) -> void:
	_judge.show_queue(queue, tick)


func set_invite_visible(value: bool) -> void:
	_invite.visible = value


func set_texts(top: String, group: String, mine: String, abilities: String, prompt: String) -> void:
	_heading = top
	_group_text = group
	_own = mine
	_hint = prompt
	if abilities != _asked_line or _asked_room != get_viewport().get_visible_rect().size.x:
		_asked_line = abilities
		_asked_room = get_viewport().get_visible_rect().size.x
		for size: int in [18, 17, 16, 15]: # a third line would lie on the health and the journal
			_abilities.add_theme_font_size_override("font_size", size)
			_abilities.text = Fit.broken(_abilities, abilities, "    ", _asked_room - 48.0)
			if _abilities.text.count("\n") <= maxi(1, abilities.count("\n")):
				break
		_abilities.reset_size() # else the backdrop stays that of the letters tried first
	_abilities.visible = abilities != "" and not screen.visible and not (flat and not _master and Frames.on())


func set_health(value: int, maximum: int) -> void:
	_health.max_value = maximum
	_health.value = value


func set_crosshair(visible_now: bool, color: Color) -> void:
	_crosshair.visible = visible_now and not flat
	_crosshair.modulate = color


## In the flat picture the strips of a blow, a question and the breath stand by the hero, wherever the camera has him in the window.
func stand_by(hero: Vector2) -> void:
	var aside := hero - get_viewport().get_visible_rect().size / 2
	block_bar.position = aside - Vector2(0, OFF_BODY)
	answer_bar.position = block_bar.position
	breath_bar.position = aside + Vector2(0, OFF_BODY)
	wrest_bar.position = breath_bar.position


func set_alarm(text: String) -> void:
	_danger = text


## haze: standing in a cloud, where at least the light comes through.
func set_blind(on: bool, haze := Color(0, 0, 0, 0)) -> void:
	_dark.visible = on or haze.a > 0.0
	_dark.color = DARK if on else haze


func set_gm_info(text: String) -> void:
	_gm_info.text = text


## The open book: formulas, keys and what the recogniser is doing.
func show_page(state: Dictionary, spoken: Node) -> void:
	_page.refresh(state, spoken)


func toast(text: String) -> void:
	_toast_text = text
	_toast_left = 2.5


func add_log(line: String) -> void:
	_lines.append(line)
	while _lines.size() > 40:
		_lines.remove_at(0)
	_told = Array(_lines.slice(maxi(0, _lines.size() - 5)))


func clear_log() -> void:
	_lines.clear()
	_told = []
	_speech = ""


func set_result(text: String, checkpoint: bool = false) -> void:
	_result.visible = text != ""
	if _result.visible:
		_toast_text = ""
	_result_title.text = text
	if _restore != null:
		_restore.visible = checkpoint
	if text == "":
		_result.reset_size()


func set_mission(objective: String, countdown: String) -> void:
	_goal = objective
	_clock = countdown


func subtitle(who: String, text: String) -> void:
	_speech = "%s: «%s»" % [who, text]
	_subtitle_left = 6.0


## The side panels share a place: opening one closes the others.
func _side(panel: PanelContainer) -> void:
	var open := not panel.visible
	for other: PanelContainer in [_director, _tools, _saves]:
		other.visible = false
	panel.visible = open


func toggle_director() -> void:
	_side(_director)


func toggle_tools() -> void:
	_side(_tools)


func toggle_saves() -> void:
	_side(_saves)


func show_saves(snap: Dictionary) -> void:
	if _saves.visible:
		_saves.refresh(snap)


func show_tools(snap: Dictionary, heroes: Array, monsters: Array) -> void:
	if _tools.visible:
		_tools.refresh(snap, heroes, monsters)


## Only in the room: in a fight the panel has no line to spare, and the heading names the new way.
func show_combat(mode: String, open: bool) -> void:
	_combat.select(Combat.ALL.keys().find(mode))
	_combat.tooltip_text = Settings.spelled(Combat.title(mode))
	_combat.visible = open


func show_mission_controls(snap: Dictionary, heroes: Array) -> void:
	if _director.visible:
		_director.refresh(snap, heroes)


## One button per enemy: press to take over its body. list: [[id, text, enabled], ...]
func show_foes(list: Array) -> void:
	var seen: Array = []
	for entry: Array in list:
		var id: int = entry[0]
		seen.append(id)
		if not _foe_buttons.has(id):
			var button := Button.new()
			button.focus_mode = Control.FOCUS_NONE
			button.add_theme_font_size_override("font_size", 14)
			button.pressed.connect(func() -> void: ruling.emit("take", {"id": id}))
			_foes.add_child(button)
			_foe_buttons[id] = button
		_foe_buttons[id].text = entry[1]
		_foe_buttons[id].disabled = not entry[2]
	for id: int in _foe_buttons.keys():
		if id not in seen:
			_foe_buttons[id].queue_free()
			_foe_buttons.erase(id)
	var row := 0.0
	if not _foe_buttons.is_empty():
		row = (_foe_buttons.values()[0] as Button).get_combined_minimum_size().y + _foes.get_theme_constant("separation")
	_foe_scroll.custom_minimum_size = Vector2(0, row * mini(list.size(), 4))


func set_menu(open: bool) -> void:
	_menu.visible = open
	if not open:
		_settings.visible = false


func menu_open() -> bool:
	return _menu.visible


## The page of the hero with the journal.
func reading() -> bool:
	return _sheet.visible


## Whether something the player has opened here wants the mouse for itself.
func wants_mouse() -> bool:
	return menu_open() or asking() or dressing() or reading() or _director.visible or _tools.visible or _saves.visible


## A label knows its lines before it is laid out, but not the gaps between them.
static func _height_of(label: Label) -> float:
	return label.get_line_count() * (label.get_line_height() + label.get_theme_constant("line_spacing"))


## The hero on the left page, the journal on the right one. The letters shrink until both fit
## into the window, whatever its size and the size of the text in the settings.
func toggle_sheet(text: String, party := "") -> void:
	_sheet.visible = not _sheet.visible
	if not _sheet.visible:
		return
	var room := get_viewport().get_visible_rect().size - Vector2(70, 60)
	var wide := minf(room.x, 1280.0) - 26.0
	_sheet_text.text = text
	for letters in [16, 15, 14, 13, 12, 11, 10]:
		var tall := 0.0
		for page: Array in [[_sheet_text, 0.64], [_sheet_log, 0.36]]:
			var label: Label = page[0]
			label.add_theme_font_size_override("font_size", letters)
			label.custom_minimum_size = Vector2(wide * page[1], 0)
			label.size.x = wide * page[1]
			if label == _sheet_log: # as much of it as stands beside the hero
				var last := _lines.size() - 1
				var head := party + ("\n\n" if party != "" else "") + "Журнал"
				label.text = head
				var told := ""
				while last >= 0:
					told = "\n" + _lines[last] + told
					label.text = head + told
					if _height_of(label) > maxf(tall, room.y * 0.6) - 24.0:
						break
					last -= 1
			tall = maxf(tall, _height_of(label))
		if tall <= room.y - 24.0:
			break
	_sheet.reset_size()
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _process(delta: float) -> void:
	_subtitle_left -= delta
	if _subtitle_left <= 0.0:
		_speech = ""
	for line: Array in _chat_lines:
		line[1] -= delta
	_chat_lines = _chat_lines.filter(func(line: Array) -> bool: return line[1] > 0.0)
	_chatted = _chat_lines.map(func(line: Array) -> String: return line[0])
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast_text = ""
	_arrange()
