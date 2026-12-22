extends Node
## Entry point. Without arguments it shows the menu; automation passes arguments after "--".
## Invitation secrets travel through the environment, never through the command line.

const C := preload("res://core/config.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")

var server: Server
var client: Client
var _screen: Node
var _options: Dictionary = {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		_options[pair[0]] = pair[1] if pair.size() > 1 else ""
	if _options.has("server") or OS.has_feature("dedicated_server"):
		_serve()
	elif _options.has("bot"):
		_bot()
	elif _options.has("join"):
		join(str(_options.get("address", "127.0.0.1")), _port(), OS.get_environment("TB_TICKET"), str(_options.get("class", "fighter")))
	else:
		show_menu("")


func _port() -> int:
	return int(_options.get("port", C.PORT))


func _test_resource(path: String) -> Script:
	return load(path) if ResourceLoader.exists(path) else null


# --- headless roles -------------------------------------------------------

func _serve() -> void:
	var tokens: Dictionary = {}
	var roster: Variant = JSON.parse_string(OS.get_environment("TB_ROSTER")) if OS.has_environment("TB_ROSTER") else null
	if roster is Dictionary:
		tokens = roster
	else:
		tokens = {"gm": Server.make_token(), "hero": Server.make_token()}
		var file := FileAccess.open("user://invites.txt", FileAccess.WRITE)
		file.store_string("Мастер: %s\nГерои: %s\n" % [tokens["gm"], tokens["hero"]])
		file.close()
		print("Приглашения записаны в ", ProjectSettings.globalize_path("user://invites.txt"))
	var scenario: Script = _test_resource("res://tests/scenario.gd") if _options.has("scenario") else null
	server = Server.new()
	add_child(server)
	if server.start(_port(), tokens, scenario.new() if scenario != null else null) != OK:
		printerr("Не удалось открыть UDP-порт %d: возможно, он занят" % _port())
		get_tree().quit(1)
		return
	print("Сервер слушает UDP-порт %d" % _port())
	if _options.has("trace-dir"):
		var bot: Script = _test_resource("res://tests/bot.gd")
		if bot != null:
			var observer: Node = bot.new()
			add_child(observer)
			observer.call("observe_server", server, _options)
	if _options.has("ready-file"):
		var ready_file := FileAccess.open(str(_options["ready-file"]), FileAccess.WRITE)
		ready_file.store_string("ready")


func _bot() -> void:
	var bot: Script = _test_resource("res://tests/bot.gd")
	if bot == null:
		get_tree().quit(1)
		return
	client = Client.new()
	add_child(client)
	var driver: Node = bot.new()
	add_child(driver)
	driver.call("drive", client, _options)
	client.start(str(_options.get("address", "127.0.0.1")), _port(), OS.get_environment("TB_TICKET"), str(_options.get("class", "fighter")))


# --- windowed play ----------------------------------------------------------

func _clear() -> void:
	for node: Node in [_screen, client, server]:
		if node != null and is_instance_valid(node):
			node.queue_free()
			remove_child(node)
	_screen = null
	client = null
	server = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_menu(error: String) -> void:
	_clear()
	var menu: Node = (load("res://view/menu.gd") as Script).new()
	_screen = menu
	add_child(menu)
	menu.call("setup", self, error)


## Local host: the simulation and the game master's window in one application.
func host(port: int) -> void:
	_clear()
	server = Server.new()
	add_child(server)
	var tokens := {"gm": Server.make_token(), "hero": Server.make_token()}
	if server.start(port, tokens) != OK:
		show_menu("Не удалось открыть UDP-порт %d. Закройте другую копию игры или смените порт." % port)
		return
	_play("127.0.0.1", port, tokens["gm"], "fighter", tokens["hero"])


func join(address: String, port: int, token: String, hero_class: String) -> void:
	_clear()
	_play(address, port, token, hero_class, "")


func _play(address: String, port: int, token: String, hero_class: String, invite: String) -> void:
	client = Client.new()
	add_child(client)
	var game: Node = (load("res://view/game_view.gd") as Script).new()
	_screen = game
	add_child(game)
	game.call("setup", self, client, invite, port)
	if _options.has("shots"):
		var bot: Script = _test_resource("res://tests/camera_tour.gd")
		if bot != null:
			var tour: Node = bot.new()
			add_child(tour)
			tour.call("start", game, client, _options)
	client.failed.connect(show_menu)
	if not client.start(address, port, token, hero_class):
		show_menu("Неверный адрес сервера")
