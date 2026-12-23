extends "res://tests/test_view.gd"
## The druid's beasts in a real window.


func run(tree: SceneTree) -> void:
	t = tree
	await _beast()
