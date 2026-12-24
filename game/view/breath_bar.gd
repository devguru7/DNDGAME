extends Control
## The breath of the player's hero in the new way of fighting: a short strip under the crosshair, in two halves, for a roll
## takes one of them and a dash too. It is there only while some of it is gone. Bright: the moment the roll saves in; red:
## not enough even for one, with the seconds left to wait. The reckoning is that of the server, core/hand.gd.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")

const BELOW := 17.0 # pixels under the crosshair: the zone of a blow lies lower
const LONG := 96.0
const TALL := 5.0
const LETTERS := 14
const FULL := Color(0.55, 0.9, 1.0)
const SAFE := Color(0.45, 0.95, 0.6)
const SHORT := Color(0.95, 0.42, 0.34)
const DARK := Color(0, 0, 0, 0.65)

var part := 1.0 # what is left of it, from 1 to 0
var word := ""
var color := FULL
var _rolled := -INF # the moment of the last press, as it was sent


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func press(tick: float) -> void:
	_rolled = tick


## Whether what comes at this tick will go past: the player has just rolled.
func slips(comes: float) -> bool:
	return Hand.meets(_rolled, comes, Hand.ROLL_SAFE)


## fresh: see Hand.breath, with the rolls the server has not told of yet.
func follow(tick: float, fresh: float, on: bool) -> void:
	part = Hand.breath(fresh, tick)
	visible = on and part < 1.0
	var wait := Hand.breathless(fresh, tick, Hand.ROLL_BREATH)
	word = "" if wait == 0.0 else Hand.seconds(wait)
	color = SAFE if slips(tick) else FULL if wait == 0.0 else SHORT
	queue_redraw()


func _draw() -> void:
	var at := get_viewport_rect().size / 2 + Vector2(-LONG / 2, BELOW)
	draw_rect(Rect2(at, Vector2(LONG, TALL)).grow(1.5), DARK)
	draw_rect(Rect2(at, Vector2(LONG * part, TALL)), color)
	draw_rect(Rect2(at + Vector2(LONG * Hand.ROLL_BREATH / Hand.BREATH - 1.0, -1.5), Vector2(2, TALL + 3)), Color.BLACK)
	if word != "":
		var start := at + Vector2(LONG + 8, TALL + 3)
		draw_string_outline(get_theme_default_font(), start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, 5, DARK)
		draw_string(get_theme_default_font(), start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, color)
