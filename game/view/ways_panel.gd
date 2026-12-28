extends VBoxContainer
## The page of the settings about dice and hands: a choice for each sort of deeds and two buttons for all of them. What is chosen here is kept
## on this computer and sent to the server by view/game_view.gd; what the table of the master says is above it.

const Settings := preload("res://view/settings.gd")
const Ease := preload("res://core/games/ease.gd")
const TapCheck := preload("res://view/tap_check.gd")
const Ways := preload("res://core/ways.gd")

const TEXTS := {
	"attack": "кубиком — щёлкнуть врага или рядом, решит d20; руками — прицел и короткая игра",
	"guard": "кубиком — враг бросает d20 против вашей КД +%d; руками — блок, перекат и шаги" % Ways.DICE_GUARD[-1][1],
	"spell": "кубиком — попадание решает d20; руками — ваш прицел",
	"check": "и спасброски, и сосредоточение: кубиком — бросок d20; руками — короткая игра",
}
const ABOUT := "Оба способа равны по силе и по времени. Блок, перекат и выход\nиз опасного места остаются в обоих."

signal picked(sort: String, way: String)
signal felt(value: String)

var buttons: Dictionary = {} # sort -> its button
var gestures: Dictionary = {} # whether spells go by their gestures -> its button
var feels: Dictionary = {} # how strict the small games are -> its button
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
	var strict := HBoxContainer.new()
	add_child(strict)
	var word := Label.new()
	word.text = "Короткие игры:"
	strict.add_child(word)
	for value: String in Ease.FEELS:
		var one := Button.new()
		one.text = Ease.FEEL_NAMES[value]
		one.toggle_mode = true
		one.focus_mode = Control.FOCUS_NONE
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		one.pressed.connect(func() -> void: feel(value))
		strict.add_child(one)
		feels[value] = one
	var spells := HBoxContainer.new()
	add_child(spells)
	var about := Label.new()
	about.text = "Заклинания руками:"
	spells.add_child(about)
	for entry: Array in [["жестом", true], ["рунами", false]]:
		var one := Button.new()
		one.text = entry[0]
		one.toggle_mode = true
		one.focus_mode = Control.FOCUS_NONE
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		one.pressed.connect(func() -> void: gesture(entry[1]))
		spells.add_child(one)
		gestures[entry[1]] = one
	add_child(TapCheck.new())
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


func feel(value: String) -> void:
	Settings.put("feel", value)
	Settings.store()
	refresh()
	felt.emit(value)


## Where a spell has no gesture yet, it goes by the runes anyway.
func gesture(on: bool) -> void:
	Settings.put("gestures", on)
	Settings.store()
	refresh()


## table: the rule of the master, a word of Ways.TABLES.
func refresh(table := "each") -> void:
	var now := chosen()
	for sort: String in buttons:
		buttons[sort].text = "%s — %s" % [Ways.SORTS[sort], Ways.NAMES[now[sort]]]
	for value: String in feels:
		feels[value].set_pressed_no_signal(value == Settings.read("feel"))
	for on: bool in gestures:
		gestures[on].set_pressed_no_signal(on == Settings.read("gestures"))
	_rule.text = "" if table == "each" else "Сейчас правило мастера: %s." % str(Ways.TABLES[table]).to_lower()
