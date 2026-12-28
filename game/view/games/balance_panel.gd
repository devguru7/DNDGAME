extends "res://view/games/panel.gd"
## The panel of the engine "balance", see core/games/balance.gd: a strip with a zone that creeps, and the mark of the player that goes with
## the mouse. Outside of the zone the mark is hollow, so it is not told by the colour alone.

const Balance := preload("res://core/games/balance.gd")

const ZONE := Color(0.5, 0.72, 0.62)
const MARK := Color(1.0, 0.82, 0.3)
const LOST := Color(0.9, 0.4, 0.35)

var at := 0.0 # where the mark is, -1 to 1
var _moved := false
var _noted := -1000
var _cracks: Array[float] = [] # where the thread has given: every time the mark was let out of the zone
var _in := true


func box() -> Vector2:
	return Vector2(300, 80)


func feed(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		var half := (size.x - PAD * 2) / 2
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			at = clampf(at + event.relative.x / half, -1.0, 1.0)
		else:
			at = clampf((event.position.x - position.x - size.x / 2) / half, -1.0, 1.0)
		_moved = _moved or now() >= 0
		return false # the pointer goes on over the world as well
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT


func follow() -> void:
	if ended or now() < 0:
		return
	if _moved and now() - _noted >= Balance.APART:
		_noted = now()
		note(Balance.MOVE, at)
	var inside: bool = absf(at - Balance.place(game, now())) <= game["wide"]
	if _in and not inside and now() >= game["after"]:
		_cracks.append(at)
	_in = inside
	if now() >= game["ms"]:
		finish(Balance.grade(game, inputs))


func paint(place: Rect2) -> void:
	var middle := place.get_center()
	var half := place.size.x / 2
	var ms := minf(now(), game["ms"])
	var zone := Balance.place(game, ms)
	var inside: bool = absf(at - zone) <= game["wide"]
	draw_line(Vector2(place.position.x, middle.y), Vector2(place.end.x, middle.y), Color(0.3, 0.3, 0.38), 3.0)
	var from := middle.x + zone * half
	var wide: float = game["wide"] * half
	draw_rect(Rect2(from - wide, middle.y - 16, wide * 2, 32), Color(ZONE, 0.55))
	draw_rect(Rect2(from - wide, middle.y - 16, wide * 2, 32), ZONE, false, 2.0)
	var mark := Vector2(middle.x + at * half, middle.y)
	if game["look"] == "thread": # it is stretched between the edge and the hand
		draw_line(Vector2(place.position.x, place.position.y + 6), mark, MARK if inside else LOST, 2.0)
		draw_line(mark, Vector2(place.end.x, place.position.y + 6), MARK if inside else LOST, 2.0)
	for crack: float in _cracks:
		var x := middle.x + crack * half
		draw_polyline([Vector2(x - 3, middle.y - 14), Vector2(x + 3, middle.y - 5), Vector2(x - 3, middle.y + 4), Vector2(x + 3, middle.y + 13)], LOST, 2.0)
	draw_circle(mark, 8.0, MARK if inside else LOST, inside, -1.0 if inside else 3.0)
