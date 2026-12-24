extends Control
## The turn of the player's hero in the new way of fighting: three plates over the line of the keys, for the action, the bonus
## action and the reaction. A bright one is there to be taken; a dark one fills up until it is back and says in how many seconds.
## The action also says how many blows it is, and how many are left of the one begun, and of the one more the surge gives. The reckoning is that of the server,
## core/turns.gd.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const Turns := preload("res://core/turns.gd")

const PLATE := Vector2(150, 24)
const GAP := 6.0
const LETTERS := 14
const DARK := Color(0.03, 0.06, 0.09, 0.75)
const WORDS := {Turns.ACTION: "Действие", Turns.BONUS: "Бонусное", Turns.REACTION: "Реакция"}
const COLORS := {Turns.ACTION: Color(1.0, 0.72, 0.25), Turns.BONUS: Color(0.5, 0.88, 0.45), Turns.REACTION: Color(0.72, 0.65, 1.0)}

var plates: Array = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(PLATE.x * 3 + GAP * 2, PLATE.y)
	visible = false


## What the plates say: [which, whether there is something to take, what part of the wait is over, the words after its name].
static func read(state: Dictionary, tick: float) -> Array:
	var out: Array = []
	for what: String in WORDS:
		var wait := Turns.left(state, what, tick)
		var note := "" if wait == 0.0 else Hand.seconds(wait)
		var on := wait == 0.0
		if what == Turns.ACTION:
			var begun := Turns.blows(state, tick)
			if begun > 0:
				on = true
				note = "· ещё удар" if begun == 1 else "· ещё ударов %d" % begun
			elif on and Turns.by_button(state) > 1:
				note = "· ударов %d" % Turns.by_button(state)
			if state.get("extra", 0) > tick:
				note = "· ещё одно" if begun == 0 and state["attack_ready"] > tick else note + " +1"
		out.append([what, on, clampf(1.0 - wait / C.ROUND, 0.0, 1.0), note])
	return out


func follow(state: Dictionary, tick: float, on: bool) -> void:
	visible = on
	if on:
		plates = read(state, tick)
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for i in plates.size():
		var plate: Array = plates[i]
		var color: Color = COLORS[plate[0]]
		var box := Rect2(Vector2(i * (PLATE.x + GAP), 0), PLATE)
		draw_rect(box, DARK)
		draw_rect(Rect2(box.position, Vector2(PLATE.x * plate[2], PLATE.y)), Color(color, 0.5 if plate[1] else 0.18))
		draw_rect(box, color if plate[1] else Color(color, 0.35), false, 2.0 if plate[1] else 1.0)
		var words: String = WORDS[plate[0]] + (" " + plate[3] if plate[3] != "" else "")
		var letters := LETTERS
		while letters > 9 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > PLATE.x - 8:
			letters -= 1
		var start := box.position + Vector2(0, PLATE.y / 2 + letters * 0.36)
		draw_string_outline(font, start, words, HORIZONTAL_ALIGNMENT_CENTER, PLATE.x, letters, 4, Color.BLACK)
		draw_string(font, start, words, HORIZONTAL_ALIGNMENT_CENTER, PLATE.x, letters, Color.WHITE if plate[1] else Color(0.8, 0.82, 0.86))
