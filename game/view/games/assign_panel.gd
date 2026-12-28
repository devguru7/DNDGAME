extends "res://view/games/ring_panel.gd"
## The panel of the engine "assign", see core/games/assign.gd: the sparks stand in a row, each flares in its turn, and a press gives it to the foe under
## the pointer. "foe" of ctx tells who that is, 0 for nobody.

const SPARK := Color(0.6, 0.75, 1.0)


func word() -> int:
	return 1


func box() -> Vector2:
	return Vector2(270, 60)


func feed(event: InputEvent) -> bool:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if event.pressed and not ended and now() >= 0:
		var foe: int = ctx["foe"].call() if ctx.has("foe") else 0
		if foe != 0:
			note(Ring.PRESS, foe)
			if inputs.size() >= game["steps"].size():
				finish(Ring.grade(game, inputs))
	return true


func paint(place: Rect2) -> void:
	var apart: float = place.size.x / game["steps"].size()
	for i in game["steps"].size():
		var step: Dictionary = game["steps"][i]
		var at := place.position + Vector2(apart * (i + 0.5), place.size.y / 2)
		var given: bool = i < inputs.size()
		draw_circle(at, 8.0, SPARK if given else Color(SPARK, 0.35))
		draw_arc(at, 13.0, 0, TAU, 32, ZONES[2][1] if absf(now() - step["at"]) <= step["good"] else ZONES[0][1], 4.0)
		if not given:
			draw_arc(at, clampf(13.0 + (step["at"] - now()) * 0.05, 2.0, place.size.y / 2), 0, TAU, 32, Color(HANDS, 1.0 if now() < step["at"] + step["edge"] else 0.2), 2.0)
