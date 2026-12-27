extends Control
## The strip under the hero while the key of deeds is held down against a grip, roots or a web: it fills until the hold gives. How long
## that is the server says beforehand (snapshot "wrest"), so the prompt and the strip promise the same.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")

const BELOW := 30.0 # pixels under the crosshair, lower than the breath
const LONG := 150.0
const TALL := 7.0
const LETTERS := 14
const COLOR := Color(0.95, 0.8, 0.35)
const DARK := Color(0, 0, 0, 0.65)

var part := 0.0
var word := ""
var _began := 0.0
var _until := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## needs: ticks it takes in all; until: the tick it ends at, or not after `tick` when nobody pulls.
func follow(needs: int, until: float, tick: float) -> void:
	visible = until > tick
	if visible and until != _until:
		_began = tick if not is_equal_approx(_until, 0.0) and _until > tick else until - needs # a spurt shortens what is left, not what is done
		if _began == tick:
			_began = tick - part * (until - tick) / maxf(0.05, 1.0 - part)
	_until = until if visible else 0.0
	part = clampf((tick - _began) / maxf(1.0, until - _began), 0.0, 1.0) if visible else 0.0
	word = Hand.seconds(until - tick) if visible else ""
	queue_redraw()


func _draw() -> void:
	var at := get_viewport_rect().size / 2 + Vector2(-LONG / 2, BELOW)
	draw_rect(Rect2(at, Vector2(LONG, TALL)).grow(1.5), DARK)
	draw_rect(Rect2(at, Vector2(LONG * part, TALL)), COLOR)
	var start := at + Vector2(LONG + 8, TALL + 3)
	draw_string_outline(get_theme_default_font(), start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, 5, DARK)
	draw_string(get_theme_default_font(), start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, COLOR)
