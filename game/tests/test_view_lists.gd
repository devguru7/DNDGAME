extends "res://tests/test_view.gd"
## The warlock's list and the hints of the other casters in a real window. Apart from the
## beasts only to run beside them.


func run(tree: SceneTree) -> void:
	t = tree
	await _lists()
