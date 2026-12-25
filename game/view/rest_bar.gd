extends Control
## The short rest of the party in the new way of fighting: a strip at the top of everybody's screen, under what the mission wants,
## that fills up until the rest is over, with the seconds left. How long it takes is core/stocks.gd, what breaks it sim/rest.gd.

const Hand := preload("res://core/hand.gd")
const Stocks := preload("res://core/stocks.gd")

const LETTERS := 16
const NOTES := 14
const DARK := Color(0.03, 0.06, 0.09, 0.75)
const COLOR := Color(0.45, 0.85, 0.6)
const NOTE := "ходить можно; удар, заклинание, рана или враг рядом — сорвётся"
const WHY := {"foe": "показался враг", "bell": "начался отсчёт", "blow": "%s бьёт", "spell": "%s колдует", "deed": "%s тратит действие", "wound": "%s получает рану"}

var words := ""
var part := 0.0 # how much of it is over


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(480, 46)
	visible = false


## rest: of the snapshot, until when it lasts and how many are gone; [] in the old way.
func follow(rest: Array, tick: float, on: bool) -> void:
	visible = on and not rest.is_empty() and rest[0] > 0
	if visible:
		var wait := maxf(0.0, rest[0] - tick)
		part = clampf(1.0 - wait / Stocks.REST_TICKS, 0.0, 1.0)
		words = "Короткий отдых: ещё " + Hand.seconds(wait)
		queue_redraw()


## The button of the master.
static func button(rest: Array) -> String:
	if rest.is_empty():
		return "Короткий отдых группы"
	if rest[0] > 0:
		return "Группа отдыхает…"
	return "Короткий отдых группы: осталось %d из %d" % [maxi(0, Stocks.RESTS - rest[1]), Stocks.RESTS]


static func broken(why: String, who: String) -> String:
	var said: String = WHY[why]
	return "Отдых сорван: %s. Он не потрачен" % (said % who if "%s" in said else said)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 26)), DARK)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * part, 26)), Color(COLOR, 0.5))
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 26)), COLOR, false, 1.0)
	_say(words, 19, LETTERS)
	_say(NOTE, 42, NOTES)


func _say(text: String, y: float, letters: int) -> void:
	var font := get_theme_default_font()
	draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, letters, 5, Color.BLACK)
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, letters)
