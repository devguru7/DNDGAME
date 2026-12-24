extends "res://tests/test_voice.gd"
## The practice yard for one player: every caster goes through all its lessons in a real
## window, by voice; the second half of them in test_practice_more.gd. Apart from the rest of the voice only to run beside it.


func run(tree: SceneTree) -> void:
	t = tree
	await _yard(C.CASTERS.slice(0, 4))
