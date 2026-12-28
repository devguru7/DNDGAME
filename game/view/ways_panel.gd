extends VBoxContainer
## The page of the settings about dice and hands: a choice for each sort of deeds and two buttons for all of them. What is chosen here is kept
## on this computer and sent to the server by view/game_view.gd; what the table of the master says is above it.

const Settings := preload("res://view/settings.gd")
const Ways := preload("res://core/ways.gd")

const TEXTS := {
	"attack": "кубиком — щёлкнуть врага или рядом, решит d20; руками — прицел и короткая игра",
	"guard": "кубиком — враг бросает d20 против вашей КД +%d; руками — блок, перекат и шаги" % Ways.DICE_GUARD[-1][1],
	"spell": "кубиком — попадание решает d20; руками — ваш прицел",
	"check": "кубиком — бросок d20; руками — короткая игра",
}
const ABOUT := "Оба способа равны по силе и по времени. Блок, перекат и выход\nиз опасного места остаются в обоих."

signal picked(sort: String, way: String)

var buttons: Dictionary = {} # sort -> its button
var _rule := Label.new()


func _init() -> void:
	name = "Кубик или руки"
	for sort: String in Ways.SORTS:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(func() -> void: pick(sort, Ways.other(chosen()[sort])))
		add_child(button)
		buttons[sort] = button
		var text := Label.new()
		text.text = TEXTS[sort]
		text.add_theme_font_size_override("font_size", 13)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(380, 0)
		add_child(text)
	var row := HBoxContainer.new()
	add_child(row)
	for entry: Array in [["Всё кубиком", Ways.DICE], ["Всё руками", Ways.HANDS]]:
		var all := Button.new()
		all.text = entry[0]
		all.focus_mode = Control.FOCUS_NONE
		all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		all.pressed.connect(func() -> void: pick("all", entry[1]))
		row.add_child(all)
	for label: Label in [Label.new(), _rule]:
		label.add_theme_font_size_override("font_size", 13)
		add_child(label)
	(get_child(-2) as Label).text = ABOUT


static func chosen() -> Dictionary:
	return Ways.cleaned(Settings.read("ways"))


func pick(sort: String, way: String) -> void:
	var now := chosen()
	for one: String in Ways.SORTS if sort == "all" else [sort]:
		now[one] = way
	Settings.put("ways", now)
	Settings.store()
	refresh()
	picked.emit(sort, way)


## table: the rule of the master, a word of Ways.TABLES.
func refresh(table := "each") -> void:
	var now := chosen()
	for sort: String in buttons:
		buttons[sort].text = "%s — %s" % [Ways.SORTS[sort], Ways.NAMES[now[sort]]]
	_rule.text = "" if table == "each" else "Сейчас правило мастера: %s." % str(Ways.TABLES[table]).to_lower()
