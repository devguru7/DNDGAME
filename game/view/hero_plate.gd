extends "res://view/plate.gd"
## The hero himself, at the bottom on the left: his face, what has befallen him, his health, the thread of the concentration and the slots,
## each spent one flying apart. Only the picture: every number is the one the line of the hero had (GameView._resources).

const Art := preload("res://view2d/art2d.gd")
const C := preload("res://core/config.gd")
const Conditions := preload("res://core/conditions.gd")
const Stocks := preload("res://core/stocks.gd")
const Settings := preload("res://view/settings.gd")

const SIZE := Vector2(360, 154)
const SHORT := 112.0 # how tall it is for whoever has no slots
const FACE := Rect2(14, 14, 76, 76)
const LEFT := 100.0 # where the words begin
const ROMAN := ["I", "II", "III"]
const HEX := 26.0
## What has befallen a body, and the icon of it; the rest have their first letter.
const ICONS := {"blinded": "blind", "frightened": "fear", "grappled": "grapple", "incapacitated": "stun", "stunned": "stun", "paralyzed": "stun", "unconscious": "stun",
	"petrified": "stun", "poisoned": "poison", "invisible": "invisible", "restrained": "restrained", "prone": "prone", "exhaustion": "exhaustion"}
## What else is on him: [the field of the snapshot, whether it is a tick it lasts until, the icon, its name].
const MARKS := [["ablaze", false, "burning", "Горит"], ["blessed", false, "bless", "Благословение"], ["haste", true, "haste", "Ускорение"], ["slowed", false, "slow", "Замедлен"],
	["shield", true, "defense", "Щит +5"], ["hidden", false, "invisible", "Скрыт"], ["dash", true, "dash", "Рывок"]]

var _state: Dictionary = {}
var _held := "" # the name of the spell he holds
var _slots: Array = [] # as they were a frame ago
var _gone: Array = [] # [circle, which of them, when it was spent, ms]


func _init() -> void:
	super()
	size = SIZE


## The signs over his name: [icon, name].
static func signs(state: Dictionary, tick: float) -> Array:
	var out: Array = []
	for kind: String in Conditions.present(state):
		out.append(["interface/icons/" + ICONS[kind] if ICONS.has(kind) else "", Conditions.title(state, kind)])
	for row: Array in MARKS:
		if float(state.get(row[0], 0)) > tick if row[1] else bool(state.get(row[0], false)):
			out.append(["interface/icons/" + row[2], row[3]])
	return out


## What of the hero's own lines is not on the plate already.
static func rest(mine: String, state: Dictionary, tick: float) -> String:
	var seen := signs(state, tick).map(func(sign: Array) -> String: return sign[1].to_lower())
	var out := PackedStringArray()
	for line: String in mine.split("\n").slice(2):
		var word := line.get_slice(" (", 0).get_slice(":", 0).to_lower()
		if not line.begins_with("Ячейки") and not line.begins_with("Держит: ") and not line.begins_with("Их вернёт") and word not in seen:
			out.append(line)
	return "\n".join(out)


func follow(state: Dictionary, tick: float, held: String, whole: String, drop: Callable) -> void:
	_state = state
	size.y = SHORT if Stocks.slots_of(state["kind"]) == Stocks.NO_SLOTS else SIZE.y
	_held = held
	var now: Array = state.get("slots", [0, 0, 0])
	if _slots.size() == now.size():
		for i in now.size():
			for n in range(now[i], _slots[i]):
				_gone.append([i, n, Time.get_ticks_msec()])
	_slots = now.duplicate()
	spots = [{"at": Rect2(FACE.position, Vector2(FACE.size.x, 64)), "name": state["title"], "about": whole, "run": Callable()}]
	var row := signs(state, tick)
	for i in mini(row.size(), 7):
		spots.append({"at": Rect2(LEFT + i * 34, 10, 32, 32), "name": row[i][1], "about": "", "run": Callable(), "icon": row[i][0]})
	if held != "":
		spots.append({"at": Rect2(LEFT, 84, SIZE.x - LEFT - 14, 20), "name": "Сосредоточение: " + held, "about": "Щёлкните или %s — отпустить" % Settings.key_name("drop"), "run": drop})
	queue_redraw()


func _draw() -> void:
	if _state.is_empty():
		return
	draw_style_box(Frames.box("panel"), Rect2(Vector2.ZERO, size))
	draw_style_box(Frames.box("panel_dark"), FACE)
	mark("interface/portraits/" + _state["kind"], _state["title"], FACE, Color.WHITE if _state["hp"] > 0 else Color(0.5, 0.5, 0.55))
	var room := size.x - LEFT - 14
	for i in range(1, spots.size()):
		if spots[i].has("icon"):
			mark(spots[i]["icon"], spots[i]["name"], spots[i]["at"])
	var name: String = _state["name"] if _state["name"] == _state["title"] else "%s · %s" % [_state["name"], _state["title"]]
	Frames.write(self, Vector2(LEFT, 58), name, room - 62, 15)
	Frames.write(self, Vector2(LEFT + room - 56, 58), "КД %d" % _state["ac"], 56, 15, Frames.GOLD, true)
	bar(Rect2(LEFT, 64, room, 20), "bar_health", float(_state["hp"]) / maxi(1, _state["max_hp"]))
	var health := "%d / %d%s" % [_state["hp"], _state["max_hp"], " +%d" % _state["temp_hp"] if _state["temp_hp"] > 0 else ""]
	_over(Rect2(LEFT, 64, room, 20), health)
	if _held != "":
		var icon := Frames.piece("icons/concentration")
		if icon != null:
			draw_texture(icon, Vector2(LEFT - 4, 80))
		var thread := Frames.piece("bar_focus")
		if thread != null:
			draw_texture_rect(thread, Rect2(LEFT + 30, 88, 46, 16), false)
		Frames.write(self, Vector2(LEFT + 80, 101), _held, room - 80, 14, Color("8fd0ee"))
	_draw_slots()


func bar(place: Rect2, fill: String, part: float) -> void:
	draw_style_box(Frames.box("bar_frame"), place)
	var wide := roundf((place.size.x - 8) * clampf(part, 0.0, 1.0) / Frames.PX) * Frames.PX
	if wide >= 4.0:
		draw_style_box(Frames.box(fill), Rect2(place.position + Vector2(4, 2), Vector2(wide, 16)))


func _over(place: Rect2, text: String) -> void:
	var font := get_theme_default_font()
	var at := place.position + Vector2(0, 15)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 14, 4, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 14, Color.WHITE)


func _draw_slots() -> void:
	var most := Stocks.slots_of(_state["kind"])
	var x := 16.0
	var flying := Art.strip("interface/slot_spend")
	var now := Time.get_ticks_msec()
	_gone = _gone.filter(func(row: Array) -> bool: return not flying.is_empty() and (now - row[2]) / 1000.0 < flying["begins"][-1])
	for i in most.size():
		if most[i] == 0:
			continue
		var have := int(_slots[i]) if i < _slots.size() else 0
		Frames.write(self, Vector2(x, 133), ROMAN[i], 24, 15, Frames.GOLD if have > 0 else Frames.DIM)
		x += 8.0 + 5.0 * (i + 1)
		for n in maxi(most[i], have): # a spell slot may also be made of points
			var place := Vector2(x + n * HEX, 112)
			var gone := _gone.filter(func(row: Array) -> bool: return row[0] == i and row[1] == n)
			if not gone.is_empty() and n >= have:
				var frame := Art.frame_at(flying, (now - gone[-1][2]) / 1000.0)
				draw_texture_rect_region(flying["picture"], Rect2(place, flying["frame"] * Frames.PX), Rect2(Vector2(frame * flying["frame"].x, 0), flying["frame"]))
			else:
				draw_texture(Frames.piece("slot_full" if n < have else "slot_empty"), place)
		x += maxi(most[i], have) * HEX + 14.0
