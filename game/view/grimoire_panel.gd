extends PanelContainer
## The page of the book: every spell the class can cast here, what is prepared, what each of
## them does and which key it lies on. The arrows, Enter and the four keys do everything the
## mouse can. What may be prepared is worked out by the table the server asks.

signal order(what: String, id: String, more: String)
signal closed

const Windows := preload("res://view/windows.gd")
const G := preload("res://core/grimoire.gd")
const Glyphs := preload("res://view/glyphs.gd")
const Spellwork := preload("res://view/spellwork.gd")
const Settings := preload("res://view/settings.gd")
const PetsView := preload("res://view/pets_view.gd")

const INK := Color(0.16, 0.11, 0.07)
const FADED := Color(0.16, 0.11, 0.07, 0.55)
const RED := Color(0.58, 0.10, 0.08)
const KEYED := " · 0" # room for the key a spell lies on
const FEW := 4 # more ways than this go one at a time, with a button on either side
const ROMAN := ["Заговоры", "I круг", "II круг", "III круг"]


## The sign of a spell inside the frame of its school, drawn with ink.
class Sign extends Control:
	var id := ""
	var ink := INK

	func _init(space: Vector2) -> void:
		custom_minimum_size = space
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_spell(spell: String, color: Color) -> void:
		if id != spell or ink != color:
			id = spell
			ink = color
			queue_redraw()

	func _draw() -> void:
		if id == "":
			return
		var side := minf(size.x, size.y)
		var middle := size / 2
		var scale_of := side * 0.92
		if side > 60.0: # in a line of the list the frame would only blot
			var frame := Glyphs.frame(G.ALL[id]["school"])
			var rect := Rect2(frame[0][0], Vector2.ZERO)
			for stroke: PackedVector2Array in frame:
				for point in stroke:
					rect = rect.expand(point)
			scale_of = minf((size.x - 6.0) / rect.size.x, (size.y - 6.0) / rect.size.y)
			middle += Vector2(-rect.get_center().x, rect.get_center().y) * scale_of # a triangle hangs lower on one side
			for stroke: PackedVector2Array in frame:
				draw_polyline(_placed(stroke, middle, scale_of), Color(ink, 0.45), side * 0.016, true)
			scale_of *= 0.92
		for stroke: PackedVector2Array in Glyphs.strokes(id):
			draw_polyline(_placed(stroke, middle, scale_of), ink, maxf(1.6, side * 0.03), true)

	func _placed(stroke: PackedVector2Array, middle: Vector2, side: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for point in stroke:
			out.append(middle + Vector2(point.x, -point.y) * side)
		return out


var _title := Label.new()
var _left := HBoxContainer.new()
var _name := Label.new()
var _sort := Label.new()
var _sign := Sign.new(Vector2(230, 140))
var _text := Label.new()
var _orders := Label.new() # what the same key does later
var _state_line := Label.new()
var _actions := VBoxContainer.new()
var _help := Label.new()
var _rows: Dictionary = {} # id -> [Button, Sign, Label]
var _order_of: Array = [] # ids as the arrows go
var _chosen := ""
var _kind := ""
var _studied: Array = []
var _sealed := false
var _laid: Array = []
var _picks: Dictionary = {}
var _made := ""


func _init() -> void:
	z_index = 1 # over the words in the corners
	if not Windows.dress(self, "panel_paper", 17):
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.90, 0.84, 0.71, 0.98)
		style.border_color = Color(0.42, 0.28, 0.14)
		style.set_border_width_all(3)
		style.set_corner_radius_all(5)
		style.set_content_margin_all(16)
		style.shadow_color = Color(0, 0, 0, 0.5)
		style.shadow_size = 12
		add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_dress(_title, 20, INK)
	box.add_child(_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	_left.add_theme_constant_override("separation", 14)
	row.add_child(_left)
	var card := VBoxContainer.new()
	card.custom_minimum_size = Vector2(300, 0)
	card.add_theme_constant_override("separation", 6)
	row.add_child(card)
	_sign.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_child(_sign)
	for entry: Array in [[_name, 21, INK], [_sort, 14, FADED], [_text, 15, INK], [_orders, 13, FADED], [_state_line, 15, RED]]:
		_dress(entry[0], entry[1], entry[2])
		entry[0].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry[0].custom_minimum_size = Vector2(300, 0)
		card.add_child(entry[0])
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sort.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(_actions)
	_dress(_help, 13, FADED)
	box.add_child(_help)
	visible = false


static func _dress(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)


## A line of the page: flat, without the look of a button of the menu.
static func _line(button: Button, chosen: bool) -> void:
	if Windows.Frames.on():
		Windows.row(button, chosen, true)
		button.focus_mode = Control.FOCUS_NONE
		return
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.55, 0.36, 0.16, 0.32 if chosen else (0.14 if state == "hover" else 0.0))
		back.set_corner_radius_all(3)
		back.set_content_margin_all(2)
		button.add_theme_stylebox_override(state, back)
	button.focus_mode = Control.FOCUS_NONE


func refresh(state: Dictionary, book: Dictionary, laid: Array, picks: Dictionary) -> void:
	var studied: Array = book.get("studied", [])
	var now := str([state["kind"], studied, book.get("sealed", false), laid, picks, _chosen, Settings.key_name("book"), range(1, 5).map(func(i: int) -> String: return Settings.key_name("book%d" % i))])
	if now == _made: # a button that is rebuilt under the mouse cannot be pressed
		return
	_studied = studied
	_sealed = book.get("sealed", false)
	_laid = laid
	_picks = picks
	if state["kind"] != _kind:
		_kind = state["kind"]
		_build()
	_made = str([_kind, studied, _sealed, laid, picks, _chosen, Settings.key_name("book"), range(1, 5).map(func(i: int) -> String: return Settings.key_name("book%d" % i))])
	_paint()


func _build() -> void:
	for old: Node in _left.get_children():
		_left.remove_child(old)
		old.queue_free()
	_rows.clear()
	_order_of.clear()
	var list := G.list_of(_kind)
	for circle in 4:
		var ids := list.filter(func(id: String) -> bool: return G.ALL[id]["circle"] == circle)
		if ids.is_empty():
			continue
		ids.sort_custom(func(a: String, b: String) -> bool: return G.ALL[a]["name"].naturalnocasecmp_to(G.ALL[b]["name"]) < 0)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 1)
		var head := Label.new()
		head.text = ROMAN[circle]
		var wide := 0.0
		_dress(head, 15, RED)
		column.add_child(head)
		for id: String in ids:
			var button := Button.new()
			button.custom_minimum_size = Vector2(0, 27)
			var row := HBoxContainer.new()
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			row.add_theme_constant_override("separation", 7)
			var mark := Sign.new(Vector2(24, 24))
			var label := Label.new()
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dress(label, 13, INK)
			wide = maxf(wide, label.get_theme_font("font").get_string_size(G.ALL[id]["name"] + KEYED, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
			row.add_child(mark)
			row.add_child(label)
			button.add_child(row)
			button.pressed.connect(_choose.bind(id))
			column.add_child(button)
			_rows[id] = [button, mark, label]
			_order_of.append(id)
		_left.add_child(column)
		column.custom_minimum_size.x = ceilf(wide) + 33.0 # the sign, the gap and the edges
	if _chosen not in _order_of:
		var first := G.ready(_kind, _studied).filter(func(id: String) -> bool: return id in _order_of)
		_chosen = first[0] if not first.is_empty() else _order_of[0]


func _paint() -> void:
	var own := G.ready(_kind, _studied)
	var always: Array = G.ALWAYS.get(_kind, [])
	var room: Array = G.ROOM[_kind]
	var counts := [0, 0]
	for id: String in own:
		if G.ALL.has(id) and id not in always and not G.ALL[id].get("ritual", false): # a ritual is read from the page and takes no place
			counts[0 if G.ALL[id]["circle"] == 0 else 1] += 1
	_title.text = "Гримуар · %sзаклинаний %d из %d%s" % ["заговоров %d из %d · " % [counts[0], room[0]] if room[0] > 0 else "", counts[1], room[1], " · выбор закрыт до долгого отдыха" if _sealed else ""]
	for id: String in _rows:
		var known: bool = id in own
		var key := _laid.find(id)
		_line(_rows[id][0], id == _chosen)
		(_rows[id][1] as Sign).show_spell(id, INK if known else Color(INK, 0.32))
		var label: Label = _rows[id][2]
		label.text = "%s%s" % [G.ALL[id]["name"], " · %s" % Settings.key_name("book%d" % (key + 1)) if key != -1 else ""]
		label.add_theme_color_override("font_color", INK if known else Color(INK, 0.42))
	var spell: Dictionary = G.ALL[_chosen]
	_orders.text = PetsView.ORDERS.get(_chosen, "")
	_orders.visible = _orders.text != ""
	_sign.custom_minimum_size.y = 74.0 if _orders.visible else 140.0 # with three lines of facts the page still fits on a small screen
	_sign.show_spell(_chosen, INK)
	_name.text = spell["name"]
	_sort.text = "%s · %s" % [G.SCHOOLS[spell["school"]], G.facts(_chosen)]
	_text.text = str(spell["text"]).left(1).to_upper() + str(spell["text"]).substr(1)
	for old: Node in _actions.get_children():
		_actions.remove_child(old)
		old.queue_free()
	var known: bool = _chosen in own
	var reason := "" if known or _sealed else G.refusal(_kind, _studied, _chosen)
	_state_line.text = "Всегда подготовлено" if _chosen in always else "Подготовлено" if known else "Не подготовлено" + ("" if reason == "" else ". " + reason)
	if _chosen not in always and not _sealed and (known or reason == ""):
		_button("Enter · " + ("Убрать из подготовленных" if known else "Подготовить"), func() -> void: order.emit("study", _chosen, ""))
	if known and G.picks(_chosen).size() > 1:
		var now := G.pick_or_first(_chosen, str(_picks.get(_chosen, "")))
		if G.picks(_chosen).size() > FEW:
			_ways(now)
		else:
			for entry: Array in G.picks(_chosen):
				_button(("» " if entry[0] == now else "   ") + str(entry[1]), func() -> void: order.emit("pick", _chosen, entry[0]))
	if known and spell["shape"] != "auto":
		var row := HBoxContainer.new()
		var words := Label.new()
		words.text = "На клавишу"
		_dress(words, 14, FADED)
		row.add_child(words)
		for i in G.KEYS:
			var button := Button.new()
			button.text = Settings.key_name("book%d" % (i + 1))
			button.focus_mode = Control.FOCUS_NONE
			button.disabled = _laid.find(_chosen) == i
			button.pressed.connect(func() -> void: order.emit("key", _chosen, str(i)))
			row.add_child(button)
		_actions.add_child(row)
	elif known:
		_help.text = ""
	_help.text = "Стрелки — выбрать%s · Enter — подготовить или убрать · %s, %s, %s, %s — положить на клавишу · %s или Esc — закрыть" % [
		" (влево и вправо — вариант)" if known and G.picks(_chosen).size() > 1 else " (влево и вправо — круг)", Settings.key_name("book1"), Settings.key_name("book2"), Settings.key_name("book3"), Settings.key_name("book4"), Settings.key_name("book")]


## One way out of many: « Скрытность · 4 из 18 ».
func _ways(now: String) -> void:
	var all := G.picks(_chosen)
	var at := all.map(func(entry: Array) -> String: return entry[0]).find(now)
	var row := HBoxContainer.new()
	var words := Label.new()
	words.text = "%s · %d из %d" % [str(all[at][1]).left(1).to_upper() + str(all[at][1]).substr(1), at + 1, all.size()]
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.custom_minimum_size = Vector2(220, 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dress(words, 15, INK)
	for step: int in [-1, 0, 1]:
		if step == 0:
			row.add_child(words)
			continue
		var button := Button.new()
		button.text = "«" if step < 0 else "»"
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_aside.bind(step))
		row.add_child(button)
	_actions.add_child(row)


func _button(text: String, press: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(press)
	_actions.add_child(button)


func _choose(id: String) -> void:
	_chosen = id
	_made = ""
	_paint()


func chosen() -> String:
	return _chosen


## Returns whether the key was the page's own. Everything else stays with the game.
func key(code: int) -> bool:
	if not visible or _order_of.is_empty():
		return false
	var at := _order_of.find(_chosen)
	match code:
		KEY_UP:
			_choose(_order_of[posmod(at - 1, _order_of.size())])
		KEY_DOWN:
			_choose(_order_of[posmod(at + 1, _order_of.size())])
		KEY_LEFT, KEY_RIGHT:
			_aside(1 if code == KEY_RIGHT else -1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _chosen in G.ALWAYS.get(_kind, []) or _sealed:
				return true
			order.emit("study", _chosen, "")
		KEY_ESCAPE:
			closed.emit()
		_:
			for i in G.KEYS:
				if code == Settings.key("book%d" % (i + 1)):
					if _chosen in G.ready(_kind, _studied) and G.ALL[_chosen]["shape"] != "auto":
						order.emit("key", _chosen, str(i))
					return true
			return false
	return true


## Left and right go through the ways of the spell when it has them, or to the next column.
func _aside(step: int) -> void:
	var ways := G.picks(_chosen)
	if ways.size() > 1 and _chosen in G.ready(_kind, _studied):
		var now := G.pick_or_first(_chosen, str(_picks.get(_chosen, "")))
		var names := ways.map(func(entry: Array) -> String: return entry[0])
		order.emit("pick", _chosen, names[posmod(names.find(now) + step, names.size())])
		return
	var circle: int = G.ALL[_chosen]["circle"]
	for i in 4:
		circle = posmod(circle + step, 4)
		var column := _order_of.filter(func(id: String) -> bool: return G.ALL[id]["circle"] == circle)
		if not column.is_empty():
			var row := _order_of.filter(func(id: String) -> bool: return G.ALL[id]["circle"] == G.ALL[_chosen]["circle"]).find(_chosen)
			_choose(column[mini(row, column.size() - 1)])
			return
