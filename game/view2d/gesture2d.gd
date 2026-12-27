extends Node2D
## What a body in the flat picture does with its arms, and what has come of a blow at it: a line for the blade and the way it has gone,
## a bar for whatever is held up against a blow, a small mark where one has met the body. A child of token2d.gd: where the body
## is and where it looks is the token's. Each shape differs from the others, not only its colour.

const World := preload("res://view2d/world2d.gd")

const INK := Color("14121c")
const STEEL := Color("f0ece0")
const FOES := Color("ff9a7a") # the blade of a foe
const LIGHT := Color("f0c850") # and one with a smite in it
const SWING := 0.26 # seconds of the whole gesture
const GOES := 0.6 # the part of it the blade moves for; then it fades
const CHOP := 9.0 # degrees to each side of what comes down from above
const STAYS := 0.25 # seconds an arm is still up after the time is over: the blow itself comes with the next snapshot
const GUARD := 0.35
const MARK := 0.4
const MEETS := 0.5 # the part of its way a blade has gone when it meets the body
const MARKS := {"hit": Color("ff5040"), "miss": Color("c0ccd8"), "armor": Color("dce6ff"), "block": Color("73f299")}

var length := 0.0 # of the blade, in metres from the middle of the body
var half := 0.0 # degrees to each side it goes
var stroke := "" # a key of Hand.STROKES
var swinging := 0.0 # seconds left
var raised := 0.0
var guarding := 0.0
var marked := 0.0
var mark := "" # a key of MARKS
var color := STEEL
var drawn := false # pictures show the arm or the way of the blade now (motion2d.gd): then there is no line for it

var _from := Vector2.UP # where what has met the body came from
var _stop := 0.0 # seconds of the still frame left
var _turns := 0 # strokes nobody has named go now from the left, now from the right


## stroke: "" when nobody has named it.
func swing(metres: float, degrees: float, side: String) -> void:
	length = metres
	half = degrees
	stroke = side if side != "" else _next()
	if side == "":
		_turns += 1
	swinging = SWING
	raised = 0.0
	color = FOES if get_parent().is_foe() else STEEL


## The arm goes up and waits.
func rise(metres: float, degrees: float, seconds: float) -> void:
	length = metres
	half = degrees
	stroke = _next()
	raised = seconds + STAYS
	color = FOES if get_parent().is_foe() else STEEL


func guard() -> void:
	guarding = GUARD


## how: a key of MARKS; from: the place of the world it came from.
func met(how: String, from: Vector3) -> void:
	if not MARKS.has(how): # nothing to show of it
		return
	mark = how
	marked = MARK
	var way: Vector2 = World.spot(from - get_parent().body.position)
	_from = way.normalized() if way.length() > 0.1 else Vector2.UP


## The still frame of a blow: a blade waits on the body it has met, a mark stays as it is.
func stop(seconds: float) -> void:
	_stop = seconds


## Where the end of the blade is now, in pixels from the middle of the body; ZERO when no arm is up.
func tip() -> Vector2:
	if swinging <= 0.0 and raised <= 0.0:
		return Vector2.ZERO
	var far := length * World.METRE
	if swinging <= 0.0:
		return Vector2.from_angle(_look() - deg_to_rad(half) * _side()) * far * 0.8
	var gone := _gone()
	if stroke in ["left", "right"]:
		return Vector2.from_angle(_look() + deg_to_rad(half) * _side() * (2.0 * gone - 1.0)) * far
	return Vector2.from_angle(_look()) * lerpf(_near(), far, gone)


func _next() -> String:
	return "left" if _turns % 2 == 0 else "right"


## From the left it goes to the right of the body, which is the way of the clock.
func _side() -> float:
	return -1.0 if stroke == "right" else 1.0


func _gone() -> float:
	return ease(clampf((1.0 - swinging / SWING) / GOES, 0.0, 1.0), 0.5)


func _look() -> float:
	return -get_parent().body.seen_yaw() - PI / 2


func _near() -> float:
	return get_parent()._radius() * 0.8


func _process(delta: float) -> void:
	if swinging <= 0.0 and raised <= 0.0 and guarding <= 0.0 and marked <= 0.0:
		_stop = 0.0
		return
	raised = maxf(0.0, raised - delta) # what is still to come does not wait
	if _stop > 0.0 and (swinging <= 0.0 or _gone() >= MEETS):
		_stop -= delta
		queue_redraw()
		return
	swinging = maxf(0.0, swinging - delta)
	guarding = maxf(0.0, guarding - delta)
	marked = maxf(0.0, marked - delta)
	if get_parent().body.is_down():
		swinging = 0.0
		raised = 0.0
		guarding = 0.0
	queue_redraw() # and once more when it is over


func _draw() -> void:
	if not drawn and (swinging > 0.0 or raised > 0.0):
		_draw_blade()
	if guarding > 0.0:
		_bar(Vector2.from_angle(_look()), get_parent()._radius() + 5.0, STEEL, 1.0)
	if marked > 0.0:
		_draw_mark()


func _draw_blade() -> void:
	var end := tip()
	var there := minf(1.0, swinging / SWING / (1.0 - GOES)) if swinging > 0.0 else 1.0
	if swinging > 0.0 and stroke in ["left", "right"]: # the way it has gone
		var far := length * World.METRE
		draw_arc(Vector2.ZERO, far * 0.85, end.angle() - deg_to_rad(half) * 2.0 * _side() * _gone(), end.angle(), 16, Color(color, 0.4 * there), far * 0.3)
	elif swinging > 0.0 and stroke == "over":
		var aside := end.length() * tan(deg_to_rad(CHOP)) * end.normalized().orthogonal()
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, end - aside, end + aside]), Color(color, 0.4 * there))
	var start := end.normalized() * minf(_near(), end.length())
	draw_line(start, end, Color(INK, there), 4.0)
	draw_line(start, end, Color(color, there), 2.0)


## Across the way it looks, like a shield seen from above.
func _bar(way: Vector2, far: float, paint: Color, seen: float) -> void:
	var middle := way * far
	var across := way.orthogonal() * 7.0
	for part: Array in [[5.0, INK], [3.0, paint]]:
		draw_polyline(PackedVector2Array([middle - across - way * 2.0, middle - across * 0.5, middle + across * 0.5, middle + across - way * 2.0]), Color(part[1], seen), part[0])


func _draw_mark() -> void:
	var seen := minf(1.0, marked / MARK * 2.0)
	var gone := 1.0 - marked / MARK
	var paint: Color = MARKS[mark]
	var rim: float = get_parent()._radius()
	match mark:
		"hit": # a burst where it has gone in
			for part: Array in [[3.0, INK], [1.0, paint]]:
				for i in 6:
					var ray := Vector2.from_angle(_from.angle() + TAU * i / 6.0)
					draw_line(_from * rim + ray * 2.0, _from * rim + ray * (5.0 + 4.0 * gone), Color(part[1], seen), part[0])
		"miss": # two lines that go on past the body
			for part: Array in [[3.0, INK], [1.0, paint]]:
				for side: float in [-1.0, 1.0]:
					var beside := _from.orthogonal() * side * (rim + 4.0)
					draw_line(beside + _from * (6.0 - 10.0 * gone), beside - _from * (4.0 + 10.0 * gone), Color(part[1], seen), part[0])
		_: # what has stopped it stands there and is thrown back a little
			_bar(_from, rim + 6.0 - 3.0 * gone, paint, seen)
			if mark == "block":
				for side: float in [-1.0, 1.0]:
					var spark := _from.rotated(0.6 * side)
					draw_line(spark * (rim + 9.0), spark * (rim + 11.0 + 4.0 * gone), Color(paint, seen), 1.0)
