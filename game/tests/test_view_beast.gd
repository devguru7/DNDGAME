extends "res://tests/test_view.gd"
## The druid's beasts and the sorcerer's list in a real window.


func run(tree: SceneTree) -> void:
	t = tree
	await _beast()
