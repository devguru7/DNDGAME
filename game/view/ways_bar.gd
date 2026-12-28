extends Control
## How the player's hero does each sort of thing in the new way of fighting: a small die or a palm beside its name, over the plates of the
## turn (view/turn_bar.gd). A golden one is for the next deed only: the key of that has been pressed. Drawn by the code.

const Ways := preload("res://core/ways.gd")

const CELL := Vector2(108, 20)
const GAP := 6.0
const PIXEL := 2.0
const LETTERS := 12
const DARK := Color(0.03, 0.06, 0.09, 0.75)
const ONCE := Color(1.0, 0.82, 0.3)
const COLORS := {Ways.DICE: Color(0.72, 0.8, 1.0), Ways.HANDS: Color(1.0, 0.82, 0.68)}
## Eight by eight: a die with its face, a palm.
const ICONS := {
	Ways.DICE: ["...##...", ".##..##.", "#..##..#", "#.#..#.#", "##....##", "########", ".#....#.", "..####.."],
	Ways.HANDS: ["..#.#...", "..#.#.#.", "..#.#.#.", "#.#####.", "#######.", ".######.", ".#####..", "..####.."],
}

var cells: Array = [] # [the sort, its way now, whether it is for one deed]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(CELL.x * Ways.SORTS.size() + GAP * (Ways.SORTS.size() - 1), CELL.y)
	visible = false


static func read(state: Dictionary, table: String) -> Array:
	return Ways.SORTS.keys().map(func(sort: String) -> Array:
		var now := Ways.now(state["ways"], table, state["once"], sort)
		return [sort, now, now != Ways.now(state["ways"], table, false, sort)])


func follow(state: Dictionary, table: String, on: bool) -> void:
	visible = on
	if on:
		cells = read(state, table)
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for i in cells.size():
		var at := Vector2(i * (CELL.x + GAP), 0)
		var color: Color = ONCE if cells[i][2] else COLORS[cells[i][1]]
		draw_rect(Rect2(at, CELL), DARK)
		var rows: Array = ICONS[cells[i][1]]
		for y in rows.size():
			for x in str(rows[y]).length():
				if rows[y][x] == "#":
					draw_rect(Rect2(at + Vector2(3 + x * PIXEL, 2 + y * PIXEL), Vector2(PIXEL, PIXEL)), color)
		draw_string(font, at + Vector2(23, 15), Ways.SORTS[cells[i][0]], HORIZONTAL_ALIGNMENT_LEFT, CELL.x - 24, LETTERS, color)
