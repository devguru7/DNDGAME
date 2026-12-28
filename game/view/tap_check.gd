extends Button
## How late the presses of this player come on this computer: the button is pressed ten times with the flashes of its lamp, and the middle one of
## the delays is kept (Settings "tap_late"); the small games take it off every press, view/games/panel.gd.

const Settings := preload("res://view/settings.gd")

const EVERY := 700 # ms between two flashes
const TAPS := 10
const FLASH := 90 # ms the lamp is lit
const MOST := 250 # nobody's screen is later than this
const RAGGED := 160 # ms between the quarter of the earliest and the quarter of the latest: that is no rhythm

var clock := Callable() # a test holds the time itself
var _began := -1 # -1: not at it
var _offs: Array[float] = []
var _word := ""


func _init() -> void:
	focus_mode = FOCUS_NONE
	action_mode = ACTION_MODE_BUTTON_PRESS
	custom_minimum_size = Vector2(380, 34)
	pressed.connect(_tap)
	_tell()


func _msec() -> int:
	return clock.call() if clock.is_valid() else Time.get_ticks_msec()


## The correction out of the delays, -1 when they are too ragged to say.
static func correction(offs: Array[float]) -> int:
	var row := offs.duplicate()
	row.sort()
	if row.size() < TAPS or row[row.size() * 3 / 4] - row[row.size() / 4] > RAGGED:
		return -1
	return clampi(roundi((row[(row.size() - 1) / 2] + row[row.size() / 2]) / 2.0), 0, MOST)


func _tap() -> void:
	if _began < 0:
		_began = _msec()
		_offs.clear()
		_word = ""
	else:
		var since := float(_msec() - _began)
		_offs.append(since - maxf(1.0, roundf(since / EVERY)) * EVERY)
		if _offs.size() >= TAPS:
			var found := correction(_offs)
			_began = -1
			_word = "слишком неровно, попробуйте ещё" if found < 0 else "готово"
			if found >= 0:
				Settings.put("tap_late", found)
				Settings.store()
	_tell()


func _tell() -> void:
	text = "Жмите сюда со вспышками: %d из %d" % [_offs.size(), TAPS] if _began >= 0 else "Проверить задержку мыши и экрана: поправка %d мс%s" % [Settings.read("tap_late"), "" if _word == "" else " · " + _word]


func _process(_delta: float) -> void:
	if _began >= 0:
		if not is_visible_in_tree() or _msec() - _began > EVERY * TAPS * 2: # he has gone away
			_began = -1
			_tell()
		queue_redraw()


func _draw() -> void:
	if _began >= 0:
		var since := _msec() - _began
		var lit := since >= EVERY and since % EVERY < FLASH
		draw_circle(Vector2(size.x - 20, size.y / 2), 9.0 if lit else 5.0, Color(1.0, 0.85, 0.35) if lit else Color(0.4, 0.4, 0.45))
