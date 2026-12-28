extends "res://view/games/ring_panel.gd"
## The panel of the engine "sling", see core/games/sling.gd: the button is already down when it opens, a circle closes in on the light one, and the
## throw goes when the button is let go. "spot" of ctx tells where it would land now; there the panel goes along over the place.

const Sling := preload("res://core/games/sling.gd")
const OVER := 120.0 # pixels over the place


func word() -> int:
	return 1


func box() -> Vector2:
	return Vector2(270, 90)


func feed(event: InputEvent) -> bool:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not event.pressed and not ended:
		if now() - int(ctx.get("late", 0)) < Sling.TAP:
			finish("")
		else:
			note(Sling.UP, ctx["spot"].call() if game["aims"] and ctx.has("spot") else 0)
			finish(Sling.grade(game, inputs))
	return true


func follow() -> void:
	if game["aims"] and ctx.has("over"):
		var at: Vector2 = ctx["over"].call()
		if at.is_finite():
			var window := Vector2(get_viewport_rect().size.x, ctx.get("floor", get_viewport_rect().size.y))
			position = (at - Vector2(size.x / 2, size.y + OVER - 60.0)).clamp(Vector2(4, 4), (window - size - Vector2(4, 4)).max(Vector2(4, 4))).round()
	if not ended and now() >= game["ms"]:
		finish("") # it was never let go


func paint(place: Rect2) -> void:
	_close(place, float(now()) if over == "" or inputs.is_empty() else float(inputs[0][2]))
