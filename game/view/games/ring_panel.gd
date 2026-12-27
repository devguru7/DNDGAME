extends "res://view/games/panel.gd"
## The panel of the engine "ring", see core/games/ring.gd: a dial with a hand, a strip with a runner, or a circle that closes in. The
## zones differ by their breadth and by their notches, not by the colour alone.

const Ring := preload("res://core/games/ring.gd")

const ZONES := [["edge", Color(0.35, 0.42, 0.62), 6.0], ["good", Color(0.5, 0.72, 0.62), 11.0], ["core", Color(1.0, 0.82, 0.3), 17.0]] # drawn one over the other
const AWAY := 900.0 # ms before its zone the closing circle begins from the outside
const HANDS := Color(1.0, 0.97, 0.88)


func box() -> Vector2:
	return Vector2(240, 60) if game.get("look", "dial") == "bar" else Vector2(150, 150)


func feed(event: InputEvent) -> bool:
	var pressed: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not pressed and not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	if pressed and not ended and now() >= 0:
		note(Ring.PRESS, 0)
		if inputs.size() >= game["steps"].size():
			finish(Ring.grade(game, inputs))
	return true


func follow() -> void:
	if not ended and now() >= game["ms"]:
		finish(Ring.grade(game, inputs))


func paint(place: Rect2) -> void:
	var ms := float(now()) if over == "" or inputs.is_empty() else float(inputs[-1][2])
	match game["look"]:
		"bar":
			_bar(place, ms)
		"close":
			_close(place, ms)
		_:
			_dial(place, ms)


func _dial(place: Rect2, ms: float) -> void:
	var middle := place.get_center()
	var wide := place.size.y / 2 - 12
	draw_arc(middle, wide, 0, TAU, 48, Color(0.3, 0.3, 0.38), 3.0)
	for zone: Array in ZONES:
		for step: Dictionary in game["steps"]:
			var from := Ring.place(game, step["at"] - step[zone[0]]) * TAU - PI / 2
			var to := Ring.place(game, step["at"] + step[zone[0]]) * TAU - PI / 2
			draw_arc(middle, wide, minf(from, to), maxf(from, to), 24, zone[1], zone[2])
	var way := Vector2.from_angle(Ring.place(game, ms) * TAU - PI / 2)
	draw_line(middle, middle + way * (wide + 10), HANDS, 3.0)
	draw_circle(middle, 4.0, HANDS)


func _bar(place: Rect2, ms: float) -> void:
	var middle := place.get_center().y
	var across := func(at: float) -> float: return place.position.x + place.size.x * clampf(at / game["ms"], 0.0, 1.0)
	draw_line(Vector2(place.position.x, middle), Vector2(place.end.x, middle), Color(0.3, 0.3, 0.38), 3.0)
	for zone: Array in ZONES:
		for step: Dictionary in game["steps"]:
			var from: float = across.call(step["at"] - step[zone[0]])
			var to: float = across.call(step["at"] + step[zone[0]])
			draw_rect(Rect2(from, middle - zone[2], maxf(to - from, 2.0), zone[2] * 2), zone[1])
	var x: float = across.call(ms)
	draw_line(Vector2(x, middle - 24), Vector2(x, middle + 24), HANDS, 3.0)


func _close(place: Rect2, ms: float) -> void:
	var middle := place.get_center()
	var goal := place.size.y * 0.2
	var next: Dictionary = game["steps"][-1]
	for step: Dictionary in game["steps"]:
		if ms <= step["at"] + step["edge"]:
			next = step
			break
	var pixels := (place.size.y / 2 - goal) / AWAY # of a millisecond
	for zone: Array in ZONES:
		draw_arc(middle, goal, 0, TAU, 40, zone[1], maxf(2.0, next[zone[0]] * 2 * pixels))
	draw_arc(middle, clampf(goal + (next["at"] - ms) * pixels, 3.0, place.size.y / 2), 0, TAU, 48, HANDS, 3.0)
