extends Label3D
## Over the name of a foe, for everybody: that it listens, or that it has just noticed somebody (sim/senses.gd), and that it
## backs away and no blow will be struck after it (sim/stance.gd).
## It hangs on the label of the figure and is hidden with it.

const WORDS := {"hears": "? прислушивается", "sees": "! заметил", "backs": "отходит: вслед не ударить"}
const COLORS := {"hears": Color(1.0, 0.85, 0.35), "sees": Color(1.0, 0.35, 0.25), "backs": Color(0.72, 0.9, 1.0)}
const ABOVE := 58.0 # pixels of the letters of the label


## label: the name over the figure, whose size on the screen the mark takes.
func setup(label: Label3D) -> void:
	billboard = label.billboard
	fixed_size = label.fixed_size
	pixel_size = label.pixel_size
	font_size = label.font_size
	outline_size = label.outline_size
	offset = Vector2(0, ABOVE)
	label.add_child(self)


func follow(senses: String) -> void:
	visible = senses != ""
	if visible:
		text = WORDS[senses]
		modulate = COLORS[senses]
