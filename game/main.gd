extends Node
## Entry point. Without arguments it shows the menu; automation passes arguments after "--".
## Invitation secrets travel through the environment, never through the command line.
## --2d: the world of the game is a flat picture, see view2d/.

const C := preload("res://core/config.gd")
const Client := preload("res://net/client.gd")
const Invite := preload("res://net/invite.gd")
const Identity := preload("res://net/identity.gd")
const Settings := preload("res://view/settings.gd")
const Voice := preload("res://voice/voice.gd")

const SESSION_FILE := "user://session.cfg"

var server: Node # net/server.gd, see _new_server
var client: Client
var _screen: Node
var _options: Dictionary = {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		_options[pair[0]] = pair[1] if pair.size() > 1 else ""
	if not _options.has("server") and not _options.has("bot") and not OS.has_feature("dedicated_server"):
		Voice.current = Voice.new()
		add_child(Voice.current)
		Settings.restore()
		Settings.apply(get_tree())
		get_tree().root.size_changed.connect(func() -> void: Settings.fit(get_tree().root))
	if _options.has("server") or OS.has_feature("dedicated_server"):
		_serve()
	elif _options.has("bot"):
		_bot()
	elif _options.has("join"):
		join(_ticket())
	else:
		show_menu("")


## Only whoever hosts needs the rules: the rest of the players do without reading them.
func _new_server() -> Node:
	return (load("res://net/server.gd") as Script).new()


func _port() -> int:
	return int(_options.get("port", C.PORT))


func _test_resource(path: String) -> Script:
	return load(path) if ResourceLoader.exists(path) else null


## Connection details of an automated or launcher-started participant.
func _ticket() -> Dictionary:
	var target := {"address": str(_options.get("address", "127.0.0.1")), "port": _port(),
		"code": OS.get_environment("TB_TICKET"), "certificate": "", "cls": str(_options.get("class", "fighter")),
		"name": str(_options.get("name", "")), "look": str(_options.get("look", "")), "origin": str(_options.get("kin", "")), "guise": str(_options.get("guise", ""))}
	if OS.has_environment("TB_INVITE"):
		target.merge(Invite.decode(OS.get_environment("TB_INVITE")), true)
	return target


# --- headless roles -------------------------------------------------------

func _fail(message: String) -> void:
	printerr(message)
	get_tree().quit(1)


## Test processes get their codes from the environment. A real dedicated server keeps
## them in its data folder and protects the connection unless --lan says otherwise.
func _serve() -> void:
	var tokens: Dictionary = {}
	var roster: Variant = JSON.parse_string(OS.get_environment("TB_ROSTER")) if OS.has_environment("TB_ROSTER") else null
	var tls: TLSOptions = null
	var certificate := ""
	var directory := str(_options.get("data", ProjectSettings.globalize_path("user://server")))
	if roster is Dictionary:
		tokens = roster
	else:
		if DirAccess.make_dir_recursive_absolute(directory) != OK:
			_fail("Не удалось создать каталог сервера: " + directory)
			return
		tokens = Identity.lan_codes() if _options.has("lan") else Identity.codes(directory, _options.has("new-invites"))
		if tokens.is_empty():
			_fail("Нет права записи в каталог сервера: " + directory)
			return
		if not _options.has("lan"):
			var identity := Identity.certificate(directory)
			if identity.is_empty():
				_fail("Не удалось подготовить сертификат в " + directory)
				return
			tls = identity["options"]
			certificate = identity["certificate"]
	var scenario: Script = null
	if _options.has("scenario"):
		scenario = _test_resource("res://tests/scenario.gd")
	server = _new_server()
	add_child(server)
	server.verbose = true
	if not roster is Dictionary or _options.has("data"):
		server.save_dir = directory
	if server.start(_port(), tokens, scenario.new() if scenario != null else null, tls) != OK:
		_fail("Не удалось открыть UDP-порт %d: возможно, он занят" % _port())
		return
	if not roster is Dictionary:
		_write_invites(directory, tokens, certificate)
	print("Сервер слушает UDP-порт %d, режим: %s" % [_port(), "защищённый (DTLS)" if tls != null else "локальная сеть без шифрования"])
	if _options.has("trace-dir"):
		var bot: Script = _test_resource("res://tests/bot.gd")
		if bot != null:
			var observer: Node = bot.new()
			add_child(observer)
			observer.call("observe_server", server, _options)
	if _options.has("ready-file"):
		var ready_file := FileAccess.open(str(_options["ready-file"]), FileAccess.WRITE)
		ready_file.store_string("ready")


## Master and heroes get different lines; neither is ever printed to the log.
func _write_invites(directory: String, tokens: Dictionary, certificate: String) -> void:
	var address := str(_options.get("public-address", ""))
	if address == "":
		address = local_addresses()[0]
		print("Адрес в приглашениях: %s. Для игроков из интернета задайте --public-address=ВАШ_АДРЕС" % address)
	for role: Array in [["gm", "invite-master.txt"], ["hero", "invite-heroes.txt"]]:
		var file := FileAccess.open(directory.path_join(role[1]), FileAccess.WRITE)
		file.store_string(Invite.encode(address, _port(), tokens[role[0]], certificate) + "\n")
		file.close()
	print("Приглашения записаны в ", directory)


static func local_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or (address.begins_with("172.") and int(address.get_slice(".", 1)) in range(16, 32)):
			out.append(address)
	if out.is_empty():
		out.append("127.0.0.1")
	return out


func _bot() -> void:
	var bot: Script = _test_resource("res://tests/bot.gd")
	if bot == null:
		get_tree().quit(1)
		return
	client = Client.new()
	add_child(client)
	var driver: Node = bot.new()
	add_child(driver)
	driver.call("drive", client, _options, _ticket())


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
	Settings.flat = _options.has("2d")
	var menu: Node = (load("res://view/menu.gd") as Script).new()
	_screen = menu
	add_child(menu)
	menu.call("setup", self, error)


## Local host: the simulation and the game master's window in one application.
func host(port: int) -> void:
	_clear()
	server = _new_server()
	add_child(server)
	var tokens := {"gm": server.make_token(), "hero": server.make_token()}
	server.save_dir = str(_options.get("data", ProjectSettings.globalize_path("user://saves")))
	if server.start(port, tokens) != OK:
		show_menu("Не удалось открыть UDP-порт %d. Закройте другую копию игры или смените порт." % port)
		return
	var invite := Invite.encode(local_addresses()[0], port, tokens["hero"])
	_play({"address": "127.0.0.1", "port": port, "code": tokens["gm"], "cls": "fighter", "name": "", "certificate": ""},
		{"invite": invite, "code": tokens["hero"], "port": port})


## A yard for one: the same server and rules, a dummy and a patient friend, no master.
func practice(cls: String, look: String, origin := "", guise := "") -> void:
	_clear()
	server = _new_server()
	add_child(server)
	var tokens := {"gm": server.make_token(), "hero": server.make_token()}
	var port := 0
	for attempt in 20: # any free port: nobody else joins
		port = 41000 + randi() % 20000
		var probe := PacketPeerUDP.new() # asks quietly: the engine calls a port that is taken an error
		var free_now := probe.bind(port) == OK
		probe.close()
		if free_now and server.start(port, tokens) == OK:
			break
		port = 0
	if port == 0:
		show_menu("Не удалось открыть порт для тренировки")
		return
	_play({"address": "127.0.0.1", "port": port, "code": tokens["hero"], "cls": cls, "look": look, "origin": origin, "guise": guise, "name": "", "certificate": "", "alone": true}, {})
	var lessons: Node = (load("res://view/practice.gd") as Script).new()
	_screen.add_child(lessons)
	lessons.setup(server, _screen, client, cls)
	_screen.practice = lessons


## target: address, port, code, cls, look, origin, guise, bio, name, certificate (empty in LAN mode).
func join(target: Dictionary) -> void:
	_clear()
	_play(target, {})


static func _session_key(target: Dictionary) -> String:
	return "%s:%d|%s" % [target["address"], target["port"], target.get("name", "")]


func _play(target: Dictionary, host_info: Dictionary) -> void:
	var tls: TLSOptions = null
	if str(target.get("certificate", "")) != "":
		tls = Invite.client_options(target["certificate"], C.TLS_NAME)
		if tls == null:
			show_menu("В приглашении повреждён сертификат. Попросите новое")
			return
	client = Client.new()
	add_child(client)
	var game: Node = (load("res://view/game_view.gd") as Script).new()
	_screen = game
	Settings.flat = _options.has("2d")
	game.set("in_2d", Settings.flat)
	add_child(game)
	game.call("setup", self, client, host_info)
	if _options.has("shots"):
		var bot: Script = _test_resource("res://tests/camera_tour.gd")
		if bot != null:
			var tour: Node = bot.new()
			add_child(tour)
			tour.call("start", game, client, _options)
	client.failed.connect(show_menu)
	var sessions := ConfigFile.new()
	sessions.load(SESSION_FILE)
	var key := _session_key(target)
	var resume := str(sessions.get_value(key, "key", ""))
	client.welcomed.connect(func(_seat: int) -> void:
		if target.has("alone"): # nothing to come back to
			return
		var stored := ConfigFile.new()
		stored.load(SESSION_FILE)
		stored.set_value(key, "key", client.resume_key)
		stored.save(SESSION_FILE))
	if not client.start(target["address"], target["port"], target["code"], target["cls"], target.get("name", ""), tls, resume, str(target.get("look", "")), str(target.get("origin", "")), str(target.get("guise", "")), str(target.get("bio", ""))):
		show_menu("Неверный адрес сервера")
