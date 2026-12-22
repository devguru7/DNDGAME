extends "res://tests/test_voice.gd"
## The practice yard for one player: every class goes through all its lessons in a real
## window, the casters by voice. Apart from the rest of the voice only to run beside it.


func run(tree: SceneTree) -> void:
	t = tree
	await _yard()
