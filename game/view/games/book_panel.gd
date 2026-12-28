extends Control
## The window of the living book: tabs of the leaves, up to four cards, the chosen spell with its runes, the slots left and the turn. When the spell
## is ready it shrinks to a ribbon at the top. Draws only; what a press on it does is view/living_book.gd's.

const Gestures := preload("res://core/games/gestures.gd")
const Table := preload("res://core/games/book.gd")
const Abilities := preload("res://core/abilities.gd")
const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const Turns := preload("res://core/turns.gd")
const Spellwork := preload("res://view/spellwork.gd")

const WIDE := 0.55 # of the window at most
const LARGE := Vector2(620, 430)
const RIBBON := Vector2(560, 58)
const UNDER := 132.0 # the ribbon hangs below the words of the mission
const PAD := 14.0
const TAB := 34.0
const CARD := 74.0
const Frames := preload("res://view/frames.gd")
const COVER := Color("5b3a1e")
const PAPER := Color("e7dcc0")
const FRESH := Color("f6eed9")
const GREY := Color("d3c6ab")
const TABBED := Color("b8a47c")
const INK := Color("2a1a10")
const PALE := Color("877a62")
const GOLD := Color("f0c850")
const RED := Color("8c1f16")
const ROMAN := ["", "I", "II", "III"]
const TINTS := {"fire": Color("e8823a"), "cold": Color("8fd0ee"), "lightning": Color("8fa8ff"), "acid": Color("a7cf4a"), "force": Color("c79bff"), "thunder": Color("9fb4c8"),
	"evocation": Color("e8823a"), "conjuration": Color("c7b04a"), "illusion": Color("b58be0"), "enchantment": Color("e58fb6"), "abjuration": Color("8fc2f2"), "transmutation": Color("7dbb7a"),
	"divination": Color("d7e2ea"), "necromancy": Color("7f8a7a")}

var book: Node
var _font: Font


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


## Every frame it is seen: its place, by the size of the window.
func follow() -> void:
	var window := get_viewport_rect().size
	if book.stage == "aim":
		size = Vector2(minf(RIBBON.x, window.x * WIDE), RIBBON.y)
		position = Vector2((window.x - size.x) / 2, UNDER).round()
	else:
		size = Vector2(minf(LARGE.x, window.x * WIDE), minf(LARGE.y, window.y * 0.7))
		position = Vector2(window.x - size.x - 16, minf((window.y - size.y) / 2 - 30, book.view._hud.screen.low() - size.y - 6)).round()
	queue_redraw()


# --- where what lies ------------------------------------------------------------------

func tab(which: int) -> Rect2:
	var wide := (size.x - PAD * 2) / maxi(5, book.leaves().size())
	return Rect2(PAD + wide * which, PAD / 2, wide - 4, TAB)


func card(which: int) -> Rect2:
	return Rect2(PAD + 8, PAD / 2 + TAB + 10 + (CARD + 6) * which, (size.x - PAD * 2) / 2 - 18, CARD)


func tab_at(at: Vector2) -> int:
	for i: int in book.leaves().size():
		if tab(i).has_point(at):
			return i
	return -1


func card_at(at: Vector2) -> String:
	for i: int in book.here().size():
		if card(i).has_point(at):
			return book.here()[i]
	return ""


# --- the drawing ------------------------------------------------------------------------

func _write(at: Vector2, text: String, letters: int, color: Color, wide := -1.0, how := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_font, at, text, how, wide, letters, color)


func _box(place: Rect2, fill: Color, rim: Color, thick := 1.0) -> void:
	draw_rect(place, fill)
	draw_rect(place, rim, false, thick)


## A line that may not fit gets smaller letters.
func _fit(text: String, wide: float, letters: int) -> int:
	while letters > 9 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > wide:
		letters -= 1
	return letters


func _draw() -> void:
	if book == null or not book.shown() or not book.reads():
		return
	_font = get_theme_default_font()
	if book.stage == "aim":
		_ribbon()
		return
	var bound := Frames.box("panel")
	if bound != null:
		draw_style_box(bound, Rect2(Vector2.ZERO, size))
	else:
		_box(Rect2(Vector2.ZERO, size), COVER, INK, 3.0)
	for i: int in book.leaves().size():
		var place := tab(i)
		var here: bool = i == book.leaf
		_box(place, PAPER if here else TABBED, INK, 2.0 if here else 1.0)
		var mark: int = book.marks().find(i)
		var name := "%d %s" % [i + 1, book.title(i)]
		_write(place.position + Vector2(4, 22), name, _fit(name, place.size.x - 8, 14), INK, place.size.x - 8, HORIZONTAL_ALIGNMENT_CENTER)
		if mark != -1: # a ribbon: this leaf opens by one of the four keys
			draw_rect(Rect2(place.end.x - 12, place.position.y, 8, 8), RED)
	var top := PAD / 2 + TAB + 2
	var half := (size.x - PAD * 2) / 2
	var tall := size.y - top - 62
	var turning: float = book.turning()
	_box(Rect2(PAD, top, half - 2, tall), PAPER, INK)
	_box(Rect2(PAD + half + 2, top, half - 2, tall), PAPER, INK)
	if turning > 0.0: # the leaf goes over
		draw_rect(Rect2(PAD + half * (1.0 - turning), top, half * absf(2.0 * turning - 1.0), tall), FRESH)
	else:
		for i: int in book.here().size():
			_card(book.here()[i], card(i))
		_right(Rect2(PAD + half + 14, top + 8, half - 26, tall - 12))
	_slots(size.y - 44)


func _tint(id: String) -> Color:
	var entry: Dictionary = Table.entry(id)
	return TINTS.get(entry.get("harm", {"fireball": "fire", "ice": "cold", "magic_missile": "force", "misty_step": "conjuration"}.get(id, entry.get("school", ""))), TABBED)


func _card(id: String, place: Rect2) -> void:
	var ready: bool = book.prepared(id)
	var able: bool = ready and book.pays(id)
	var chosen: bool = book.chosen == id
	var ink := INK if able else PALE
	_box(place, GOLD if chosen else FRESH if able else GREY, INK, 2.0 if chosen else 1.0)
	var sign_ := Rect2(place.position + Vector2(10, 13), Vector2(48, 48))
	_box(sign_, _tint(id) if able else TABBED, ink)
	if not ready: # a lock
		draw_rect(Rect2(sign_.get_center() + Vector2(-9, -2), Vector2(18, 14)), PALE)
		draw_arc(sign_.get_center() + Vector2(0, -2), 6.0, PI, TAU, 12, PALE, 3.0)
	elif Frames.big("interface/spells/" + id) != null:
		var sheet := Frames.big("interface/spells/" + id)
		draw_texture_rect(sheet, Rect2(sign_.get_center() - sheet.get_size() / 2.0, sheet.get_size()), false, Color.WHITE if able else Color(0.6, 0.6, 0.6))
	else:
		var letter: String = str(Table.entry(id)["name"]).left(1)
		_write(sign_.position + Vector2(0, 35), letter, 28, INK if able else PALE, 48, HORIZONTAL_ALIGNMENT_CENTER)
	var left := place.position.x + 68
	var wide := place.end.x - left - 6
	var name: String = Table.entry(id)["name"]
	_write(Vector2(left, place.position.y + 26), name, _fit(name, wide, 17), ink)
	var least: int = Table.entry(id)["circle"]
	var state: String = "заговор" if least == 0 else ROMAN[least]
	if chosen and book.circle(id) > least:
		state = "ячейка " + ROMAN[book.circle(id)]
	state += " · " + ("выбрано" if chosen else "готово" if able else "нет ячеек" if ready else "ритуал: держать ЛКМ" if book.quietly(id) else "не подготовлено")
	_write(Vector2(left, place.position.y + 45), state, _fit(state, wide, 13), ink)
	if able and book.breaks(id):
		var why: String = "прервёт: " + book.view.conc_name(book.view.hero()["conc"])
		_write(Vector2(left, place.position.y + 63), why, _fit(why, wide, 13), RED)
	elif able and not chosen and book.facts()["hands"]:
		_write(Vector2(left, place.position.y + 63), "руны " + " ".join(Table.runes(id).map(func(one: int) -> String: return str(one))), 13, PALE)
	if book.ritual == id:
		draw_rect(Rect2(place.position + Vector2(0, place.size.y - 6), Vector2(place.size.x * clampf(float(book._msec() - book._since) / book.READS, 0.0, 1.0), 6)), RED)


func _lines(text: String, at: Vector2, wide: float, letters: int, color: Color, most: int) -> float:
	draw_multiline_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, wide, letters, most, color)
	return minf(_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wide, letters, most).y, most * _font.get_height(letters))


func _right(place: Rect2) -> void:
	if book.chosen == "":
		_write(place.position + Vector2(0, 90), "Нажми на заклинание", _fit("Нажми на заклинание", place.size.x, 18), INK, place.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_write(place.position + Vector2(0, 116), "цифры и колесо: листы", 13, PALE, place.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_write(place.position + Vector2(0, 134), "ПКМ по карточке: высшая ячейка", _fit("ПКМ по карточке: высшая ячейка", place.size.x, 13), PALE, place.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		_write(place.position + Vector2(0, 152), "Shift+1–4: закладка на этот лист", _fit("Shift+1–4: закладка на этот лист", place.size.x, 13), PALE, place.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var id: String = book.chosen
	var entry: Dictionary = Table.entry(id)
	var y := place.position.y + 18
	_write(Vector2(place.position.x, y), entry["name"], _fit(entry["name"], place.size.x, 20), INK)
	var about: String = Table.Grimoire.about(id) if Table.Grimoire.ALL.has(id) else Abilities.about(id)
	y += 20 + _lines(about, Vector2(place.position.x, y + 20), place.size.x, 13, INK, 4)
	draw_line(Vector2(place.position.x, y - 8), Vector2(place.end.x, y - 8), PALE)
	if book.view._spoken.stage == "listen":
		_write(Vector2(place.position.x, y + 10), "Скажи заклинание:", 13, PALE)
		_write(Vector2(place.position.x, y + 30), "«%s» — 130%%" % entry["voice"][1], _fit("«%s» — 130%%" % entry["voice"][1], place.size.x, 16), RED)
		_write(Vector2(place.position.x, y + 48), "«%s» — 100%%" % entry["voice"][0], _fit("«%s» — 100%%" % entry["voice"][0], place.size.x, 14), INK)
		y += 58
	_write(Vector2(place.position.x, y + 12), "Набери руны цифрами:", 13, PALE)
	var signs := Table.runes(id)
	for i in signs.size():
		var one := Rect2(place.position.x + 48 * i, y + 20, 42, 42)
		var done: bool = i < book.laid.size()
		var right: bool = done and book.laid[i][0] == signs[i]
		_box(one, GOLD if right else RED if done else INK, INK if done else GOLD if i == book.laid.size() else PALE, 2.0)
		_write(one.position + Vector2(0, 30), str(signs[i]), 24, INK if right else FRESH, 42, HORIZONTAL_ALIGNMENT_CENTER)
	var times: Array = book.facts()["times"]
	var gone: int = book._msec() - book._since
	var line := Rect2(place.position.x, y + 70, place.size.x, 8)
	draw_rect(line, INK)
	draw_rect(Rect2(line.position, Vector2(line.size.x * clampf(1.0 - float(gone) / times[1], 0.0, 1.0), 8)), GOLD if gone <= times[0] else TABBED)
	draw_line(line.position + Vector2(line.size.x * (1.0 - float(times[0]) / times[1]), -2), line.position + Vector2(line.size.x * (1.0 - float(times[0]) / times[1]), 10), RED, 2.0)
	var worth: String = "быстро и без ошибок: 130%" if gone <= times[0] else "без ошибок: 100%" if gone <= times[1] else "уже поздно: 70%"
	_write(Vector2(place.position.x, y + 94), worth, 13, INK)


func _slots(y: float) -> void:
	var state: Dictionary = book.view.hero()
	var x := PAD + 4
	_write(Vector2(x, y + 13), "Ячейки:", 14, PAPER)
	x += 68
	for i: int in state["slots"].size():
		_write(Vector2(x, y + 13), ROMAN[i + 1], 14, GOLD)
		x += 24
		for n in maxi(int(state["slots"][i]), int(Table.Stocks.SLOTS[i])):
			var one := Rect2(x, y + 1, 14, 14)
			if n < state["slots"][i]:
				draw_rect(one, GOLD)
			else:
				draw_rect(one, TABBED, false)
			x += 18
		x += 14
	var wait := Turns.left(state, Turns.MAGIC, book.view._estimated_tick())
	var line := Rect2(PAD, size.y - 20, size.x - PAD * 2, 10)
	_box(line, INK, INK)
	draw_rect(Rect2(line.position, Vector2(line.size.x * clampf(1.0 - wait / C.ROUND, 0.0, 1.0), 10)), Color("5bc878"))
	_write(Vector2(size.x - PAD - 130, y + 13), "ход готов" if wait <= 0.0 else "ход через %.1f с" % (wait / C.TPS), 13, PAPER, 126, HORIZONTAL_ALIGNMENT_RIGHT)


func _ribbon() -> void:
	_box(Rect2(Vector2.ZERO, size), PAPER, INK, 2.0)
	draw_rect(Rect2(0, 0, 10, size.y), _tint(book.chosen))
	var head: String = Table.entry(book.chosen)["name"]
	if book.circle(book.chosen) > int(Table.entry(book.chosen)["circle"]):
		head += " · ячейка " + ROMAN[book.circle(book.chosen)]
	if book.grade != "":
		head += " · %s, %d%%" % [Hand.WORDS[book.grade], Hand.SHARES[book.grade]]
	var friends: Array = Array(book.view._shown.get("friends", PackedStringArray()))
	var under := "ЛКМ — бросить, ПКМ — отмена"
	if book.grade == "" and book.by_gesture(book.chosen):
		under = "ЛКМ по врагу — раздать огоньки" if Gestures.ALL[book.chosen]["engine"] == "assign" else "Зажмите ЛКМ, оттяните, отпустите"
	if str(book.view._shown.get("reason", "")) != "":
		under = str(book.view._shown["reason"]).replace("\n", ": ") + " · ПКМ — отмена"
	elif not friends.is_empty():
		under = "Свои в зоне: %s · %s" % [", ".join(friends), under]
	_write(Vector2(20, 24), head, _fit(head, size.x - 28, 18), INK)
	_write(Vector2(20, 46), under, _fit(under, size.x - 28, 14), RED if not friends.is_empty() or book.view._shown.get("reason", "") != "" else INK)
