extends Control
## The halt of the wizard with a living book: what is prepared, nine places for all of it, and on which leaf every spell lies. A click prepares a
## spell or puts it away, one dragged onto a leaf lies there from now on, the right button changes its variant. Orders only: the server decides
## (sim/book.gd); this page opens instead of view/grimoire_panel.gd, by the same key.

const Table := preload("res://core/games/book.gd")
const Abilities := preload("res://core/abilities.gd")
const Book := preload("res://view/games/book_panel.gd")

const LARGE := Vector2(1120, 640)
const PAD := 18.0
const HEAD := 74.0 # of the title
const ROW := 27.0
const FOOT := 88.0 # what the spell under the mouse does
const RIGHT := 330.0 # of the leaves
const CIRCLES := ["Заговоры", "I круг", "II круг", "III круг"]
const MOVED := 6.0 # pixels: less is a click

signal studies(id: String)
signal lays(leaves: Array)
signal varies(id: String)

var book: Node # view/living_book.gd
var over := "" # the spell under the mouse
var dragged := ""
var _from := Vector2.ZERO
var _font: Font


func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	visible = false


## Every spell of the book by circles, the reactions too: they are prepared, and lie on no leaf.
static func columns() -> Array:
	var out: Array = [[], [], [], []]
	for id: String in Table.OWN.keys() + Table.FREE.keys() + Table.Grimoire.list_of(Table.CLASS):
		out[Table.entry(id)["circle"]].append(id)
	for column: Array in out:
		column.sort_custom(func(a: String, b: String) -> bool: return str(Table.entry(a)["name"]).naturalnocasecmp_to(Table.entry(b)["name"]) < 0)
	return out


func follow() -> void:
	var window := get_viewport_rect().size
	size = LARGE
	scale = Vector2.ONE * minf(1.0, minf((window.x - 24) / size.x, (window.y - 24) / size.y))
	position = ((window - size * scale) / 2).round()
	queue_redraw()


# --- where what lies --------------------------------------------------------------------

func _column() -> float:
	return (size.x - RIGHT - PAD * 3) / 4


func row(column: int, which: int) -> Rect2:
	return Rect2(PAD + _column() * column, HEAD + 24 + ROW * which, _column() - 8, ROW - 2)


func leaf(which: int) -> Rect2:
	return Rect2(size.x - RIGHT - PAD + (RIGHT / 2) * (which % 2), HEAD + 24 + 92.0 * (which / 2), RIGHT / 2 - 6, 88)


func card(which: int, place: int) -> Rect2:
	var on := leaf(which)
	return Rect2(on.position + Vector2(4, 18 + 17 * place), Vector2(on.size.x - 8, 17))


func leaf_at(at: Vector2) -> int:
	for i in Table.LEAVES:
		if leaf(i).has_point(at):
			return i
	return -1


func spell_at(at: Vector2) -> String:
	var all := columns()
	for c in all.size():
		for i: int in all[c].size():
			if row(c, i).has_point(at):
				return all[c][i]
	var laid: Array = book.leaves()
	for i in laid.size():
		for n: int in laid[i].size():
			if card(i, n).has_point(at):
				return laid[i][n]
	return ""


# --- the hands ----------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		over = spell_at(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragged = spell_at(event.position)
			_from = event.position
		elif dragged != "":
			var id := dragged
			dragged = ""
			if _from.distance_to(event.position) < MOVED:
				if leaf_at(event.position) == -1:
					studies.emit(id)
			elif leaf_at(event.position) != -1:
				_lay(id, leaf_at(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var id := spell_at(event.position)
		if id != "" and Table.Grimoire.ALL.has(id) and Table.Grimoire.picks(id).size() > 1:
			varies.emit(id)
	accept_event()


## Onto this leaf; from a full one the last spell goes to where this one lay.
func _lay(id: String, there: int) -> void:
	if id in Table.UNLEAVED:
		book.view.tell("Реакции в листы не кладутся: их предложит подсказка")
		return
	var laid: Array = book.leaves().duplicate(true)
	while laid.size() <= there:
		laid.append([])
	var was := Table.leaf_of(laid, id)
	if was == there:
		return
	if was != -1:
		laid[was].erase(id)
	if laid[there].size() >= Table.ON_LEAF:
		var out: String = laid[there].pop_back()
		if was != -1:
			laid[was].append(out)
	laid[there].append(id)
	while not laid.is_empty() and laid[-1].is_empty():
		laid.pop_back()
	lays.emit(laid)


# --- the drawing ----------------------------------------------------------------------------

func _write(at: Vector2, text: String, letters: int, color: Color, wide := -1.0, how := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while wide > 0.0 and letters > 9 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > wide:
		letters -= 1
	draw_string(_font, at, text, how, wide, letters, color)


func _draw() -> void:
	if book == null or not book.reads():
		return
	_font = get_theme_default_font()
	var facts: Dictionary = book.facts()
	var taken := Table.taken(facts["studied"], facts["shut"])
	var sheet := Book.Frames.box("panel_paper")
	if sheet != null:
		draw_style_box(sheet, Rect2(Vector2.ZERO, size))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Book.PAPER)
		draw_rect(Rect2(Vector2.ZERO, size), Book.COVER, false, 5.0)
	_write(Vector2(PAD, 36), "Привал: что подготовить", 24, Book.INK)
	var state := "после долгого отдыха" if not facts["sealed"] else "короткий отдых: можно заменить одно" if facts["recall"] else "выбор закрыт до отдыха"
	_write(Vector2(PAD, 58), "Щелчок — подготовить или убрать, перетащить на лист — положить туда, ПКМ — вариант · " + state, 13, Book.PALE)
	_write(Vector2(size.x - 420, 36), "Заговоры %d из %d · заклинания %d из %d" % [taken[0], Table.ROOM[0], taken[1], Table.ROOM[1]], 18, Book.RED, 400, HORIZONTAL_ALIGNMENT_RIGHT)
	var all := columns()
	for c in all.size():
		_write(Vector2(PAD + _column() * c, HEAD + 14), CIRCLES[c], 15, Book.RED)
		for i: int in all[c].size():
			_row(all[c][i], row(c, i))
	_write(Vector2(size.x - RIGHT - PAD, HEAD + 14), "Листы книги", 15, Book.RED)
	var laid: Array = book.leaves()
	for i in Table.LEAVES:
		var on := leaf(i)
		draw_rect(on, Book.FRESH if i < laid.size() else Book.GREY)
		draw_rect(on, Book.GOLD if dragged != "" and on.has_point(get_local_mouse_position()) else Book.INK, false, 1.0)
		_write(on.position + Vector2(5, 14), "%d %s" % [i + 1, book.title(i) if i < laid.size() else "пустой"], 12, Book.RED if i < laid.size() else Book.PALE, on.size.x - 8)
		for n: int in laid[i].size() if i < laid.size() else 0:
			var id: String = laid[i][n]
			_write(card(i, n).position + Vector2(4, 13), Table.entry(id)["name"], 12, Book.INK if book.prepared(id) else Book.PALE, card(i, n).size.x - 6)
	var about := over if over != "" else dragged
	if about != "":
		_write(Vector2(PAD, size.y - FOOT + 26), "%s%s" % [Table.entry(about)["name"], _variant(about)], 17, Book.INK)
		draw_multiline_string(_font, Vector2(PAD, size.y - FOOT + 46), Table.Grimoire.about(about) if Table.Grimoire.ALL.has(about) else Abilities.about(about), HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 2, 13, 3, Book.INK)
	if dragged != "" and get_local_mouse_position().distance_to(_from) >= MOVED:
		_write(get_local_mouse_position() + Vector2(10, 4), Table.entry(dragged)["name"], 15, Book.RED)


func _row(id: String, place: Rect2) -> void:
	var free: bool = Table.FREE.has(id)
	var known: bool = book.prepared(id)
	if over == id:
		draw_rect(place, Book.GREY)
	var box := Rect2(place.position + Vector2(2, 5), Vector2(15, 15))
	draw_rect(box, Book.GOLD if known else Book.PAPER)
	draw_rect(box, Book.INK, false, 1.0)
	if known:
		draw_polyline(PackedVector2Array([box.position + Vector2(3, 8), box.position + Vector2(6, 12), box.position + Vector2(12, 3)]), Book.INK, 2.0)
	_write(place.position + Vector2(23, 18), str(Table.entry(id)["name"]) + (" · всегда" if free else " · ритуал" if Table.ritual(id) else " · реакция" if id in Table.UNLEAVED else ""), 13, Book.INK if known else Book.PALE, place.size.x - 26)


func _variant(id: String) -> String:
	if not Table.Grimoire.ALL.has(id) or Table.Grimoire.picks(id).size() <= 1:
		return ""
	return " · " + book.view._tome.pick_name(id, book.view._tome.pick(book.view.hero(), id)) + " (ПКМ — другой)"
