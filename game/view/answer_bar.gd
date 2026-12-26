extends Control
## The question over the crosshair in the new way of fighting: a blow has come, or has just hurt the hero, and R would answer
## it. Big, with a strip that runs out: the moment is 0.6 s long. What may be answered the server says (Answers.foretells),
## and it is the same question the press goes back with. A blow at whoever leaves is pointed by hand, so under the strip
## lies its zone, the same as that of the left button has under the crosshair. On a slow line the strip ends sooner than the
## server's moment: an answer given by its end is in time.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const HandView := preload("res://view/hand_view.gd")
const HandZone := preload("res://view/hand_zone.gd")
const Settings := preload("res://view/settings.gd")

const ABOVE := 96.0 # pixels from the crosshair up to the strip: the one of the block and its words are lower
const LONG := 300.0
const TALL := 8.0
const TITLE := 34
const LINE := 18
const CALL := Color(0.55, 0.9, 1.0)
const GIVEN := Color(0.45, 0.95, 0.6)
const DARK := Color(0, 0, 0, 0.65)

var title := ""
var line := ""
var zone := HandZone.new()
var left := 0.0 # of the moment, from 1 to 0
var _id := 0 # what is asked now, 0 for nothing
var _given := 0 # what has been answered


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	zone.below = 24.0 - ABOVE
	add_child(zone)
	zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## R goes down: the number of the question to answer, 0 when there is none or it has been answered.
func press() -> int:
	if not visible or _id == _given:
		return 0
	_given = _id
	return _id


func follow(view: Node) -> void:
	var ask: Dictionary = view.client.snap.get("ask", {}) if not view.master else {}
	var tick: float = view._estimated_tick()
	left = 0.0 if ask.is_empty() else clampf((ask["until"] - tick - Hand.unseen(view._lag())) / Hand.ASK_TICKS, 0.0, 1.0)
	visible = left > 0.0
	if visible and view._lag() > 0.0 and ask.has("came") and tick <= ask["came"] + Hand.HOLD_MOST: # a block or a roll has met it and is on its way
		visible = not view._hud.block_bar.met(ask["came"]) and not view._hud.breath_bar.slips(ask["came"])
	if not visible:
		return
	if ask["id"] != _id:
		_id = ask["id"]
		view._sfx.play("ping")
	var blow: Dictionary = view._aiming.chased()
	zone.follow(view, blow if view.world2d == null else {})
	var words := HandView.asked(ask, view._my_state(), view._who, "" if blow.is_empty() else HandView.promise(blow, view.figures[ask["source"]].data, view._estimated_tick()))
	title = "%s — %s" % [Settings.key_name("react"), words[0]]
	line = words[1]
	queue_redraw()


func _draw() -> void:
	var middle := get_viewport_rect().size / 2
	var color := GIVEN if _id == _given else CALL
	var at := middle + Vector2(-LONG / 2, -ABOVE)
	draw_rect(Rect2(at, Vector2(LONG, TALL)).grow(2.0), DARK)
	draw_rect(Rect2(at, Vector2(LONG * left, TALL)), color)
	_words(line, Vector2(middle.x, at.y - 10), LINE, Color.WHITE)
	_words(title, Vector2(middle.x, at.y - 34), TITLE, color)


func _words(text: String, at: Vector2, letters: int, color: Color) -> void:
	var font := get_theme_default_font()
	var start := Vector2(at.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x / 2, at.y)
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, 8, DARK)
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, color)
