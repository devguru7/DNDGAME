extends Node3D
## Three marks under the name of a boss: so many failed saves its will may still turn (core/boss.gd). A spent one goes out.
## They hang on the label of the figure and are hidden with it.

const HandRules := preload("res://core/hand.gd")
const LIT := Color(1.0, 0.85, 0.35)
const SPENT := Color(0.25, 0.25, 0.28)
const APART := 44.0 # pixels of the letters of the label
const BELOW := -52.0

var left := -1


## label: the name over the figure, whose size on the screen the marks take.
func setup(label: Label3D) -> void:
	for i in HandRules.BOSS_WILL:
		var mark := Label3D.new()
		mark.text = "•"
		mark.billboard = label.billboard
		mark.fixed_size = label.fixed_size
		mark.pixel_size = label.pixel_size
		mark.font_size = label.font_size * 4
		mark.outline_size = label.outline_size
		mark.offset = Vector2(APART * (i - (HandRules.BOSS_WILL - 1) / 2.0), BELOW)
		add_child(mark)
	label.add_child(self)


func follow(will: int) -> void:
	if will == left:
		return
	left = will
	for i in get_child_count():
		(get_child(i) as Label3D).modulate = LIT if i < will else SPENT
