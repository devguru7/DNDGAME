extends "res://tests/test_view.gd"
## The other half of the classes in a real window.


func run(tree: SceneTree) -> void:
	t = tree
	await _classes(C.HEROES.keys().slice(6))
