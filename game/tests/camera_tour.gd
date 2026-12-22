extends Node
## Takes screenshots of a windowed client while the master plays one short beat.

var _game: Node
var _client: Node
var _dir := ""
var _who := ""


func start(game: Node, client: Node, options: Dictionary) -> void:
	_game = game
	_client = client
	_dir = str(options["shots"])
	_who = str(options.get("name", "view"))
	_run()


func _sleep(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("%s-%s.png" % [_who, label]))


func _run() -> void:
	while _client.seat == -1 or _client.snap.is_empty() or _client.snap["actors"].size() < 3:
		await _sleep(0.2)
	await _sleep(2.5)
	await _shot("1-lobby")
	if _client.seat == 0:
		_client.send_command("order", {"order": "hold"})
		_client.send_command("start")
	await _sleep(1.5)
	if _client.seat == 0:
		_client.send_command("release_cargo")
	await _sleep(0.6)
	await _shot("2-warning")
	await _sleep(1.0)
	await _shot("3-impact")
	await _sleep(1.0)
	get_tree().quit()
