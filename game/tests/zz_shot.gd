extends SceneTree
const Suite := preload("res://tests/test_view_gestures.gd")
var groups_done := 0
var shooter: Shooter
func check(ok: bool, label: String) -> void:
	if not ok: print("FAIL ", label)
func rest(actor: Node) -> void:
	(load("res://tests/run.gd") as GDScript).new().rest(actor)
class Shooter extends Suite:
	func run(tree: SceneTree) -> void:
		t = tree
		Deck.on = true
		t.root.size = Vector2i(1366, 768)
		await _open()
		t.root.size = Vector2i(1366, 768)
		await _as("wizard")
		_view._living.clock = func() -> int: return _ms
		await _stand(8.0)
		_card("fireball")
		await _on_floor(YARD + Vector3(6, 0, 0))
		_left(true)
		_move(_was + Vector2(-30, 0))
		await _at(_panel().game["steps"][0]["at"] - 250)
		await _snap("sling")
		_view._games.drop()
		_living().close()
		await _stand(5.0)
		_card("magic_missile")
		await _on_body(FOE)
		_left(true)
		_left(false)
		await _at(_panel().game["steps"][0]["at"])
		_left(true)
		_left(false)
		await _at(_panel().game["steps"][1]["at"] - 60)
		await _snap("assign")
		t.quit()
	func _snap(name: String) -> void:
		await RenderingServer.frame_post_draw
		t.root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/" + name + ".png")
func _initialize() -> void:
	shooter = Shooter.new()
	shooter.run(self)
