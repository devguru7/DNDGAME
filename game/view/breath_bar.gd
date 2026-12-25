extends Control
## The breath of the player's hero in the new way of fighting: a short strip under the crosshair, in two halves, for a roll
## takes one of them and a dash too, and a run the whole of it little by little. It is there only while some of it is gone.
## Bright: the moment the roll saves in; red: not enough even for one, with the seconds left to wait on the right. On the left it is
## said why the run key does nothing now, and for how long; the thin mark is where one runs again. The reckoning is that of the
## server, core/hand.gd.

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
var walk := "" # why the hero only walks, though the run key is down
var color := FULL
var _rolled := -INF # the moment of the last press, as it was sent


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func press(tick: float) -> void:
	_rolled = tick


## Whether what comes at this tick will go past: the player has just rolled.
func slips(comes: float) -> bool:
	return Hand.promised(_rolled, comes, Hand.ROLL_SAFE)


## tick: that of the blows. fresh: see Hand.breath, with what the server has not told of yet, reckoned at `now`.
## run: for how many ticks a run pressed for does not come yet.
func follow(tick: float, fresh: float, now: float, run: float, on: bool) -> void:
	part = Hand.breath(fresh, now)
	visible = on and (part < 1.0 or run > 0.0)
	walk = "" if run == 0.0 else "шагом: " + Hand.seconds(run)
	var wait := Hand.breathless(fresh, now, Hand.ROLL_BREATH)
	word = "" if wait == 0.0 else Hand.seconds(wait)
	color = SAFE if slips(tick) else FULL if wait == 0.0 else SHORT
	queue_redraw()


func _draw() -> void:
	var at := get_viewport_rect().size / 2 + Vector2(-LONG / 2, BELOW)
	draw_rect(Rect2(at, Vector2(LONG, TALL)).grow(1.5), DARK)
	draw_rect(Rect2(at, Vector2(LONG * part, TALL)), color)
	draw_rect(Rect2(at + Vector2(LONG * Hand.ROLL_BREATH / Hand.BREATH - 1.0, -1.5), Vector2(2, TALL + 3)), Color.BLACK)
	if walk != "":
		draw_rect(Rect2(at + Vector2(LONG * Hand.RUN_AGAIN / Hand.BREATH, 0), Vector2(1, TALL)), Color.WHITE)
		_say(walk, at + Vector2(-8 - get_theme_default_font().get_string_size(walk, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x, TALL + 3), SHORT)
	if word != "":
		_say(word, at + Vector2(LONG + 8, TALL + 3), color)


func _say(text: String, start: Vector2, tone: Color) -> void:
	draw_string_outline(get_theme_default_font(), start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, 5, DARK)
	draw_string(get_theme_default_font(), start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, tone)
