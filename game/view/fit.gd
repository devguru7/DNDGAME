extends RefCounted
## Fits the lines of the interface into the room there is for them. The window is divided into
## a left column, a right one and the middle; a text too long for its place wraps, then takes
## smaller letters, and only then loses its end.

const EDGE := 16.0
const GAP := 8.0
const SIDE := 0.28 # what part of the window a side column takes
const SIDE_LEAST := 260.0
const SIDE_MOST := 370.0
const ABOVE := 56.0 # nothing in the middle comes closer to the crosshair than this
const BELOW := 50.0
const ROWS := 8 # the hero's own column is no longer than this
const RIGHT_ROWS := 8 # nor the journal and the chat
const MARK := "  •  " # between things that share a row


static func side(room: Vector2) -> float:
	return clampf(room.x * SIDE, SIDE_LEAST, SIDE_MOST)


static func middle(room: Vector2) -> float:
	return room.x - 2.0 * (EDGE + side(room) + GAP)


static func _margins(label: Label) -> Vector2:
	return label.get_theme_stylebox("normal").get_minimum_size()


static func _tall(label: Label, rows: int) -> float:
	return rows * label.get_line_height() + maxi(0, rows - 1) * label.get_theme_constant("line_spacing") + _margins(label).y


static func rows_of(label: Label, text: String, wide: float, letters: int) -> int:
	label.add_theme_font_size_override("font_size", letters)
	label.text = text
	label.custom_minimum_size.x = wide
	label.size.x = wide
	return label.get_line_count()


## Writes the text and returns its size. sizes: letters to try, the largest first.
static func write(label: Label, text: String, wide: float, tall: float, sizes: Array) -> Vector2:
	if text == "":
		label.text = ""
		return Vector2.ZERO
	var asked := [text, wide, tall]
	if label.get_meta("asked", []) == asked and label.text == text:
		return label.get_meta("given")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = -1
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var rows := 0
	for letters: int in sizes:
		rows = rows_of(label, text, wide, letters)
		if _tall(label, rows) <= tall:
			break
	while rows > 1 and _tall(label, rows) > tall:
		rows -= 1
		label.max_lines_visible = rows
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	# A short line has a short backdrop.
	var letters := label.get_theme_font_size("font_size")
	var needed := 0.0
	for line: String in text.split("\n"):
		needed = maxf(needed, label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x)
	var given := Vector2(minf(wide, ceilf(needed + _margins(label).x) + 2.0), _tall(label, rows))
	label.custom_minimum_size.x = given.x
	label.set_meta("asked", asked)
	label.set_meta("given", given)
	return given


static func put(label: Label, at: Vector2, size: Vector2) -> void:
	label.visible = size.y > 0.0
	label.position = at
	label.size = size


## Whole entries on every row, as many as go in.
static func broken(label: Label, text: String, gap: String, room: float) -> String:
	var font := label.get_theme_font("font")
	var letters := label.get_theme_font_size("font_size")
	var out := PackedStringArray()
	for line: String in text.split("\n"):
		var part := ""
		for entry: String in line.split(gap, false):
			var longer := entry if part == "" else part + gap + entry
			if part != "" and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room:
				out.append(part)
				part = entry
			else:
				part = longer
		out.append(part)
	return "\n".join(out)


## The hero's column: a line for each thing while they fit, then several things in a row, then
## the last ones give way to a word about where to read them. The first two lines stay as they are.
static func column(text: String, label: Label, wide: float, more: String) -> String:
	const LETTERS := [20, 18, 16, 15]
	for letters: int in LETTERS:
		if rows_of(label, text, wide, letters) <= ROWS:
			return text
	var lines := text.split("\n")
	var head := "\n".join(lines.slice(0, 2)) + "\n"
	var rest := Array(lines.slice(2))
	var packed := ""
	for letters: int in LETTERS.slice(1):
		label.add_theme_font_size_override("font_size", letters)
		packed = head + broken(label, MARK.join(PackedStringArray(rest)), MARK, wide)
		if rows_of(label, packed, wide, letters) <= ROWS:
			return packed
	var hidden := 0
	while rest.size() > 1 and rows_of(label, packed, wide, LETTERS[-1]) > ROWS:
		rest.pop_back()
		hidden += 1
		packed = head + broken(label, MARK.join(PackedStringArray(rest + [more % hidden])), MARK, wide)
	return packed


## The last of the entries, as many as go into the rows.
static func latest(label: Label, entries: Array, wide: float, letters: int) -> String:
	var text := ""
	for i in range(entries.size() - 1, -1, -1):
		var longer: String = entries[i] + ("" if text == "" else "\n" + text)
		if text != "" and rows_of(label, longer, wide, letters) > RIGHT_ROWS:
			break
		text = longer
	return text
