extends "res://tests/test_voice.gd"
## The second half of the lessons in the practice yard.


func run(tree: SceneTree) -> void:
	t = tree
	await _yard(C.CASTERS.slice(4))
