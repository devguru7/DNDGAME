extends Control
## The strip over the crosshair in the new way of fighting, while a blow that would find the player is on its way:
## it fills until the blow comes, and the bright end of it is the time to press the right button; the last bit, marked with
## the key of the roll, is the time for that. What covers a place is there too, with what it would do to whoever stays: only a roll is against
## it, and to walk away. What comes, how long
## a block stands and why it would not help the server says beforehand (Block.foretells), so the strip never promises
## what the server will not do. On a slow line the strip runs ahead of the raised arm: pressed by it, the block gets there in time.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const HandView := preload("res://view/hand_view.gd")
const Settings := preload("res://view/settings.gd")

const ABOVE := 36.0 # pixels over the crosshair: the lines of the middle start higher still
const LONG := 220.0 # of the whole strip
const TALL := 10.0
const SPAN := 1.0 # seconds before the blow the strip begins to fill
const AFTER := 0.5 # for so many seconds after the blow a press is told to be late
const LETTERS := 17
const WAIT := Color(0.62, 0.68, 0.76)
const PRESS := Color(1.0, 0.8, 0.2)
const SHUT := Color(0.45, 0.95, 0.6)
const VAIN := Color(0.85, 0.42, 0.36)
const ROLL := Color(0.55, 0.9, 1.0)
const DARK := Color(0, 0, 0, 0.65)

var left := 0.0 # seconds until the blow comes
var wide := 0.0 # seconds a block stands
var word := ""
var color := WAIT
var rolls := false # there is breath for one
var _raised := -INF # the tick of the last press, as it was sent
var _last := -INF # when the last blow that could be met has come


## Whether a press has met what came at this tick, by the player's own screen.
func met(comes: float) -> bool:
	return comes == _last and Hand.promised(_raised, comes, wide)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## The right button went down at this moment, in ticks. Says whether it was only just too late.
func press(tick: float) -> bool:
	_raised = tick
	return not visible and tick > _last and tick - _last < AFTER * C.TPS


## view: the window of the game; on: whether there is a crosshair at all.
func follow(view: Node, on: bool) -> void:
	var told: Dictionary = view.client.snap.get("block", {})
	var tick: float = view._blow_tick()
	var coming: Array = told.get("blows", []) + view.client.snap.get("roll", []) # these two are alike up to the word
	coming = coming.filter(func(blow: Array) -> bool: return blow[1] >= tick)
	coming.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	visible = on and not coming.is_empty() and (coming[0][1] - tick) / C.TPS <= SPAN
	if not coming.is_empty():
		var blow: Array = coming[0]
		left = (blow[1] - tick) / C.TPS
		wide = told["wide"] if not Hand.LEAVE.has(blow[2]) else 0.0
		if blow[2] == "":
			_last = blow[1]
		rolls = not view._my_state()["prone"] and Hand.breathless(view._controls.fresh(), view._controls.breath_tick(), Hand.ROLL_BREATH) == 0.0
		if view._hud.breath_bar.slips(blow[1]):
			word = "увернулись"
			color = SHUT
		elif blow[2] != "" and rolls and Hand.promised(tick, blow[1], Hand.ROLL_SAFE):
			word = Settings.key_name("dodge") + "!"
			color = PRESS
		elif Hand.LEAVE.has(blow[2]):
			word = HandView.leave(blow[2], blow[3], view._my_state()["mount"] != 0)
			color = VAIN
		elif blow[2] != "":
			word = Hand.BLOCK_NOT[blow[2]]
			color = VAIN
		elif Hand.promised(_raised, blow[1], wide):
			word = "закрылись"
			color = SHUT
		elif told["ready"] > tick or tick - _raised < 3.0: # just pressed: the answer is still on its way
			word = "рано: рука ещё не вернулась"
			color = VAIN
		elif Hand.promised(tick, blow[1], wide):
			word = "ПКМ!" if view.pointer != null or view._my_state()["kind"] not in Hand.COUNTERS or not view.figures.has(blow[0]) else "ПКМ %s!" % Hand.SIDES.get(view.figures[blow[0]].data.get("side", ""), "")
			color = PRESS
		else:
			word = "ПКМ в конце полосы"
			color = WAIT
	queue_redraw()


func _draw() -> void:
	var at := get_viewport_rect().size / 2 + Vector2(-LONG / 2, -ABOVE)
	var open := LONG * clampf(1.0 - (wide - Hand.SCREEN_AHEAD / C.TPS if wide > 0.0 else 0.0) / SPAN, 0.0, 1.0)
	draw_rect(Rect2(at, Vector2(LONG, TALL)).grow(2.0), DARK)
	draw_rect(Rect2(at + Vector2(open, -3), Vector2(LONG - open, TALL + 6)), Color(PRESS, 0.4))
	draw_rect(Rect2(at, Vector2(LONG * clampf(1.0 - left / SPAN, 0.0, 1.0), TALL)), color)
	var font := get_theme_default_font()
	var tone := ROLL if rolls else Color(WAIT, 0.5)
	var last := at + Vector2(LONG * (1.0 - Hand.ROLL_SAFE / SPAN), TALL + 4)
	draw_rect(Rect2(last, Vector2(LONG * Hand.ROLL_SAFE / SPAN, 3)), tone)
	draw_string_outline(font, last + Vector2(0, 15), Settings.key_name("dodge"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, DARK)
	draw_string(font, last + Vector2(0, 15), Settings.key_name("dodge"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tone)
	var line := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS)
	var start := Vector2(get_viewport_rect().size.x / 2 - line.x / 2, at.y - 8)
	draw_string_outline(font, start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, 6, DARK)
	draw_string(font, start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, color)
