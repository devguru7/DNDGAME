extends RefCounted
## The die on the screen (view/die.gd): what is seen is what the server threw, soon enough, with the pictures and without them.

const Die := preload("res://view/die.gd")
const Digits := preload("res://view/digits.gd")

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	var die := Die.new()
	t.root.add_child(die)
	die.set_process(false)
	var pictures := Digits.can("0")
	t.check(not die.visible, "no die before a throw")
	for theirs: bool in [false, true]:
		for face: int in range(1, 21):
			die.throw(face, face > 9, Vector2(300, 300), theirs, [4, 8], 8)
			t.check(die.visible and die.position + die.size / 2.0 == Vector2(300, 300), "it falls where it was thrown")
			t.check(die.harm == ([4, 8] if face > 9 and pictures else []), "%d: the damage falls after a hit only: %s" % [face, die.harm])
			var seen := {}
			while die.passed < die.tumbles() - 0.02:
				seen[die.shown()] = true
				die._process(0.02)
			t.check(seen.size() > 2 and die.passed < 0.5, "it tumbles, and not for long: %s" % [seen.keys()])
			die._process(0.04)
			t.check(die.shown() == face, "and shows %d: %d" % [face, die.shown()])
			while die.visible and die.passed < 9.0:
				die._process(0.05)
			t.check(die.passed < 0.7, "it is gone soon: %.2f" % die.passed)
	die.throw(12, true, Vector2.ZERO, false, [3], 7)
	t.check(die.harm.is_empty(), "there is no die of seven sides")
	die.throw(12, true, Vector2.ZERO, false, [1, 2, 3, 4, 5, 6, 1, 2, 3], 6)
	t.check(die.harm.size() <= Die.MOST, "a great heap does not cross the window")
	die._process(0.1)
	die.throw(5, false, Vector2.ZERO)
	t.check(die.passed == 0.0 and die.face == 5, "a new throw takes the place of the last one")
	die.queue_free()
	if pictures:
		_strips()
	t.check(Digits.can("-14") == pictures and Digits.can("+7") == pictures and not Digits.can("мимо") and not Digits.can("14 HP") and not Digits.can(""), "a number is written in figures, words are not")
	t.check(Digits.wide("-14", 2.0) > Digits.wide("-4", 2.0), "the longer, the wider")
	t.groups_done += 1


func _strips() -> void:
	for sides: int in [4, 6, 8, 10, 12, 20]:
		for whose: String in ["", "_foe"] if sides == 20 else [""]:
			t.check(not Die.strip("d%d_roll%s" % [sides, whose]).is_empty() and Digits.Frames.Art.picture("dice/d%d_face%s" % [sides, whose]) != null, "a d%d%s falls and lies" % [sides, whose])
	for name: String in ["d20_crit", "d20_fail", "d20_crit_foe", "d20_fail_foe"]:
		t.check(not Die.strip(name).is_empty(), "%s is there" % name)
	t.check(Digits.Frames.Art.picture("dice/digits").get_size() == Digits.GLYPH * Vector2(Digits.ORDER.length(), 1), "every figure has its place")
