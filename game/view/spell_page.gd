extends PanelContainer
## An open page at the edge of the screen: what can be said, which key does the same and
## what the recogniser is doing. It is drawn while the magic key is held or a choice waits.

const C := preload("res://core/config.gd")
const Pact := preload("res://core/pact.gd")
const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")
const PetsView := preload("res://view/pets_view.gd")
const Phrases := preload("res://voice/phrases.gd")
const Settings := preload("res://view/settings.gd")

const INK := Color(0.20, 0.14, 0.10)
const RUNE := Color(0.70, 0.20, 0.06)
const SPENT := Color(0.20, 0.14, 0.10, 0.38)

var _title := Label.new()
var _rows := VBoxContainer.new()
var _note := Label.new()
var _lamp := ProgressBar.new()
var _kind := ""
var _book: Array = [] # the spells on the four quick keys
var _names: Dictionary = {} # ability -> its line


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	custom_minimum_size = Vector2(300, 0)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.91, 0.85, 0.70, 0.93)
	paper.border_color = Color(0.45, 0.31, 0.16)
	paper.border_width_left = 7 # the binding
	paper.border_width_top = 1
	paper.border_width_bottom = 1
	paper.border_width_right = 1
	paper.corner_radius_top_right = 10
	paper.corner_radius_bottom_right = 10
	paper.set_content_margin_all(12)
	add_theme_stylebox_override("panel", paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	add_child(column)
	_line(_title, 17, INK)
	column.add_child(_title)
	column.add_child(_rows)
	_rows.add_theme_constant_override("separation", 3)
	_lamp.custom_minimum_size = Vector2(0, 7)
	_lamp.show_percentage = false
	_lamp.max_value = 1.0
	for pair: Array in [["background", Color(0.45, 0.31, 0.16, 0.25)], ["fill", RUNE]]:
		var style := StyleBoxFlat.new()
		style.bg_color = pair[1]
		style.set_corner_radius_all(3)
		_lamp.add_theme_stylebox_override(pair[0], style)
	column.add_child(_lamp)
	_line(_note, 14, INK)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_note)


func _line(label: Label, size_px: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _write(kind: String, book: Array) -> void:
	_kind = kind
	_book = book
	_names.clear()
	for row in _rows.get_children():
		row.queue_free()
	for id: String in Phrases.spoken(kind, book):
		var line := Label.new()
		_line(line, 15, INK)
		_rows.add_child(line)
		_names[id] = line


static func key_of(id: String, book: Array = []) -> String:
	if Grimoire.ALL.has(id):
		return Settings.key_name("book%d" % (book.find(id) + 1)) if id in book else "голос"
	if Abilities.ALL[id]["class"] == "pet":
		return key_of(Abilities.ALL[id]["spell"], book)
	var key: int = Abilities.ALL[id].get("with", Abilities.ALL[id]["key"])
	return "ЛКМ" if key == 0 else ("Shift+" if Abilities.ALL[id].has("alt") else "") + Settings.key_name("skill%d" % key if key > 0 else "react")


func refresh(state: Dictionary, spoken: Node) -> void:
	var kind: String = state.get("kind", "")
	visible = not state.is_empty() and (spoken.page or spoken.busy() or spoken.note != "") and not Abilities.spoken(kind).is_empty()
	if not visible:
		return
	if kind != _kind or spoken.view.quick_spells() != _book:
		_write(kind, spoken.view.quick_spells())
	_title.text = {"priest": "Молитвенник", "bard": "Песенник", "druid": "Травник", "paladin": "Обеты", "ranger": "Приметы и наговоры", "sorcerer": "Голос крови", "warlock": "Слова договора"}.get(kind, "Книга заклинаний")
	var offered: Array = spoken.ids if spoken.stage == "choose" else []
	for id: String in _names:
		var entry: Dictionary = Phrases.entry(id)
		var number := offered.find(id) + 1
		var chosen: bool = id == spoken.ability or id in spoken.ids
		var able := can_pay(id, state)
		_names[id].text = "%s  %s · «%s»" % ["%d —" % number if number > 0 else key_of(id, _book), entry["name"], entry["voice"][1]]
		_names[id].add_theme_color_override("font_color", RUNE if chosen else (INK if able else SPENT))
		_names[id].visible = offered.is_empty() or number > 0
	_lamp.visible = spoken.stage == "listen"
	_lamp.value = spoken.voice.level if spoken.voice != null else 0.0
	_note.text = spoken.note if spoken.note != "" else (Phrases.entry(spoken.ability)["name"] + ": " + (Grimoire.about(spoken.ability) if Grimoire.ALL.has(spoken.ability) else Abilities.about(spoken.ability)) if spoken.ability != "" else {"listen": "Слушаю… отпустите %s, когда договорите" % Settings.key_name("magic"),
		"wait": "Разбираю…"}.get(spoken.stage, "Удерживайте %s и произнесите формулу" % Settings.key_name("magic")))
	if spoken.stage == "listen" and spoken.voice.auto and spoken.ability == "":
		_note.text = "Слушаю… %s — отмена" % Settings.key_name("magic")


## Slots of the spell's own circle or a higher one, or charges.
static func can_pay(id: String, state: Dictionary) -> bool:
	if id == "wild_shape":
		return state.get("form", "") != "" or state.get("shapes", 0) > 0 or Array(state.get("slots", [])).any(func(left: int) -> bool: return left > 0)
	if state.get("form", "") != "": # no words for spells in a beast's throat; a called storm obeys without them
		return id == "call_lightning" and state.get("conc", "") == "storm"
	if PetsView.calls(id) and (PetsView.gratis(id, state) or state.get("pocket", "") != "" and id == "find_familiar"):
		return true
	if id == "lands_aid":
		return state.get("shapes", 0) > 0
	if id == "call_lightning" and state.get("conc", "") == "storm":
		return true
	if id == "divine_smite" and state.get("smite_free", false):
		return true
	if id == "lay_on_hands":
		return state.get("lay", 0) > 0
	if id == "hunters_mark" and (state.get("marks", 0) > 0 or state.get("conc", "") == "mark"): # a fallen prey's mark moves for nothing
		return true
	if id == "trackless" and state.get("conc", "") == "trackless": # said again, it hides the hunter
		return true
	if id in ["divine_spark", "sacred_weapon"]:
		return state.get("sparks", 0) > 0
	var gift: String = Pact.WAYS.get(Phrases.entry(id).get("way", ""), {}).get("gift", "")
	if gift != "":
		return gift in state["pact"]["gifts"]
	if id == "hex" and state.get("conc", "") == "hex": # it moves from the fallen for nothing
		return true
	if id == "innate_sorcery":
		return state["sorcery"]["innates"] > 0
	if id == "dragon_breath" and state.get("conc", "") == "breath" and state.get("breath", "") != "": # it is already in the chest
		return true
	if id == "bardic_inspiration":
		return state.get("verses", 0) > 0
	var circle: int = Phrases.entry(id).get("circle", 0)
	if circle == 0:
		return true
	return Array(state.get("slots", [0, 0, 0])).slice(circle - 1).any(func(left: int) -> bool: return left > 0)
