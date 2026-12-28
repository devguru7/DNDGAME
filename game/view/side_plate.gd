extends "res://view/plate.gd"
## At the bottom on the right: dice or hands for each sort of deed, one press each, and the bag, the book, the chat and the voice.

const Settings := preload("res://view/settings.gd")
const Ways := preload("res://core/ways.gd")
const WaysBar := preload("res://view/ways_bar.gd")

const SIZE := Vector2(292, 154)
const SHORT := {"attack": "Атака", "guard": "Защита", "spell": "Чары", "check": "Проверки"}
const WIDE := 66.0 # of one sort
const PAIR := {Ways.DICE: ["switch_die_", 0.0], Ways.HANDS: ["switch_hand_", 32.0]}
const DOORS := [["bag", "Сумка", "bag"], ["book", "Книга", "book"], ["chat", "Чат", "chat"], ["voice", "Книга и голос: держите клавишу и говорите", "magic"]] # [icon, name, the action of its key]

var cells: Array = [] # WaysBar.read


func _init() -> void:
	super()
	size = SIZE


func follow(view: Node, state: Dictionary, table: String) -> void:
	cells = WaysBar.read(state, table)
	spots = []
	for i in cells.size():
		for way: String in PAIR:
			var sort: String = cells[i][0]
			spots.append({"at": Rect2(12 + i * (WIDE + 2) + PAIR[way][1], 30, 32, 36), "name": "%s: %s" % [Ways.SORTS[sort], Ways.NAMES[way]],
				"about": ("Решает d20" if way == Ways.DICE else "Решают руки и короткая игра") if table == "each" else "Так решил мастер: %s" % str(Ways.TABLES[table]).to_lower(),
				"run": view._hud.ways.pick.bind(sort, way) if table == "each" else Callable(), "piece": PAIR[way][0] + ("on" if cells[i][1] == way else "off"), "lit": cells[i][1] == way})
	var controls: RefCounted = view._controls
	var runs := {"bag": controls.bag, "book": controls.book, "chat": controls.chat, "voice": Callable()}
	for i in DOORS.size():
		var door: Array = DOORS[i]
		spots.append({"at": Rect2(12 + i * (WIDE + 2) + 9, 70, 48, 48), "name": "%s · %s" % [door[1], Settings.key_name(door[2])], "about": "", "run": runs[door[0]], "icon": door[0], "key": Settings.key_name(door[2])})
	queue_redraw()


func _draw() -> void:
	draw_style_box(Frames.box("panel"), Rect2(Vector2.ZERO, size))
	for i in cells.size():
		Frames.write(self, Vector2(12 + i * (WIDE + 2), 25), SHORT[cells[i][0]], WIDE, 13, Frames.GOLD if cells[i][2] else Frames.TEXT, true)
	Frames.write(self, Vector2(12, 146), "F1 — все клавиши · %s — круг действий" % Settings.key_name("ring"), size.x - 24, 12, Frames.DIM, true)
	for i in spots.size():
		var at: Rect2 = spots[i]["at"]
		if spots[i].has("piece"):
			draw_texture(Frames.piece(spots[i]["piece"]), at.position - Vector2(2, 0), Color.WHITE if (spots[i]["run"] as Callable).is_valid() or spots[i]["lit"] else Color(0.6, 0.6, 0.6))
		else:
			draw_texture(Frames.piece("button_" + ("pressed" if i == down else "hover" if i == over else "normal")), at.position)
			mark("interface/icons/" + spots[i]["icon"], spots[i]["name"], at)
			Frames.write(self, at.position + Vector2(-8, 60), spots[i]["key"], 64, 13, Frames.TEXT, true)
