extends PanelContainer
## Every key there is, on F1: on the left what this hero can do now, on the right the keys that are the same for all. F1 or Esc shuts it;
## the world goes on meanwhile and the mouse stays with the hero.

const Settings := preload("res://view/settings.gd")
const Frames := preload("res://view/frames.gd")

const ALWAYS := [["ЛКМ", "Удар, выстрел, заговор"], ["ПКМ", "Блок"], ["Колесо, средняя", "Предмет рядом, метка"], ["Esc", "Меню и настройки"], ["Enter", "Готов (в комнате)"], ["F1", "Этот список"], ["F3", "Скорость и связь"]]
const COMMON := ["forward", "left", "back", "right", "run", "dodge", "dash", "withdraw", "elude", "use", "quick", "react", "rule", "reserve", "potion", "item", "gift", "bag", "book", "magic", "eyes", "mercy", "drop", "force", "propose", "sheet", "ring", "chat"]

var _own := Label.new()
var _all := Label.new()
var _more := Label.new()


func _init() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	var pages := HBoxContainer.new()
	pages.mouse_filter = MOUSE_FILTER_IGNORE
	pages.add_theme_constant_override("separation", 28)
	add_child(pages)
	for page: Label in [_own, _all, _more]:
		page.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		page.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		page.add_theme_color_override("font_color", Frames.TEXT)
		pages.add_child(page)


## The keys nobody loses: [key, what it does].
static func common() -> Array:
	var out: Array = ALWAYS.duplicate()
	for action: String in COMMON:
		var held := Settings.HOLDS.has(action)
		var name: String = Settings.HOLDS[action][0] if held else Settings.FLAT.get(action, Settings.ACTIONS[action][0])
		name = name.trim_suffix(" (новый бой)")
		out.append([("держать " if held and Settings.key(action) == Settings.key(Settings.HOLDS[action][1]) else "") + Settings.key_name(action), name])
	return out


func toggle(view: Node) -> void:
	visible = not visible
	if not visible:
		return
	if Frames.on():
		add_theme_stylebox_override("panel", Frames.box("panel_dark", 24))
	var mine := PackedStringArray(["Ваш герой"])
	for row: Dictionary in view.ring.entries() if not view._my_state().is_empty() else []:
		if row["right"]:
			mine.append("%s — %s" % [row["key"], row["name"]])
	var rest := common().map(func(row: Array) -> String: return "%s — %s" % row)
	var half := ceili(rest.size() / 2.0)
	_own.text = "\n".join(mine)
	_all.text = "Для всех\n" + "\n".join(rest.slice(0, half))
	_more.text = "\n" + "\n".join(rest.slice(half))
	var window: Vector2 = view._hud._root.size
	for letters in [16, 15, 14, 13, 12, 11, 10]:
		for page: Label in [_own, _all, _more]:
			page.add_theme_font_size_override("font_size", letters)
		reset_size()
		if get_combined_minimum_size().y <= window.y - 24 and get_combined_minimum_size().x <= window.x - 24:
			break
	size = get_combined_minimum_size()
	position = ((window - size) / 2).round()
