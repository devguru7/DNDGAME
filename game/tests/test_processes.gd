extends RefCounted
## Real server, game master and heroes as separate processes over ENet.

const Invite := preload("res://net/invite.gd")
const Ports := preload("res://tests/ports.gd")

const STEPS := 5

var t: SceneTree
var _pids: Array[int] = []


func run(tree: SceneTree) -> void:
	t = tree
	for escape in [false, true]:
		await _session(escape)
	await _full_table()
	await _protected()
	t.groups_done += 1


func _spawn(dir: String, name: String, token_env: Dictionary, arguments: PackedStringArray) -> int:
	token_env = token_env.duplicate()
	if name == "server":
		token_env["TB_LIFETIME"] = "200" # a run that is killed must not leave a server behind
	for key: String in token_env:
		OS.set_environment(key, token_env[key])
	var full := PackedStringArray(["--headless", "--no-header", "--log-file", dir.path_join(name + ".log"),
		"--path", ProjectSettings.globalize_path("res://"), "--"])
	full.append_array(arguments)
	var pid := OS.create_process(OS.get_executable_path(), full)
	for key: String in token_env:
		OS.unset_environment(key)
	_pids.append(pid)
	return pid


func _wait(until: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if until.call():
			return true
		await t.create_timer(0.05).timeout
	return false


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _session(escape: bool) -> void:
	var dir := OS.get_user_data_dir().path_join("processes-%d-%d" % [Time.get_ticks_usec(), int(escape)])
	DirAccess.make_dir_recursive_absolute(dir)
	var port := Ports.away()
	var crypto := Crypto.new()
	var gm := crypto.generate_random_bytes(12).hex_encode()
	var hero := crypto.generate_random_bytes(12).hex_encode()
	var run_id := crypto.generate_random_bytes(6).hex_encode()
	var common := PackedStringArray(["--port=%d" % port, "--trace-dir=" + dir, "--run=" + run_id])
	var label := "escape" if escape else "hit"
	var server_args := PackedStringArray(["--server", "--scenario", "--ready-file=" + dir.path_join("ready")])
	server_args.append_array(common)
	var server := _spawn(dir, "server", {"TB_ROSTER": JSON.stringify({"gm": gm, "hero": hero})}, server_args)
	var up: bool = await _wait(func() -> bool: return FileAccess.file_exists(dir.path_join("ready")), 20.0)
	t.check(up, label + ": server is ready")
	if not up:
		print(_read(dir.path_join("server.log")))
		_stop()
		return
	# A wrong invitation never gets a seat.
	var intruder := _spawn(dir, "intruder", {"TB_TICKET": "wrong"}, PackedStringArray(["--bot=intruder", "--port=%d" % port, "--trace-dir=" + dir]))
	await _wait(func() -> bool: return not OS.is_process_running(intruder), 15.0)
	t.check(_read(dir.path_join("intruder.log")).contains("Неверный код приглашения"), label + ": wrong invitation is refused")
	var clients: Array[int] = []
	for role: String in ["gm", "fighter", "wizard"]:
		var arguments := PackedStringArray(["--bot=" + role, "--class=" + ("wizard" if role == "wizard" else "fighter")])
		arguments.append_array(common)
		if escape:
			arguments.append("--escape")
		clients.append(_spawn(dir, role, {"TB_TICKET": gm if role == "gm" else hero}, arguments))
	var finished: bool = await _wait(func() -> bool: return clients.all(func(pid: int) -> bool: return not OS.is_process_running(pid)), 60.0)
	t.check(finished, label + ": all clients finish")
	_stop()
	var hp := 44 if escape else 32
	for role: String in ["gm", "fighter", "wizard"]:
		var log := _read(dir.path_join(role + ".log"))
		var first := "BOT %s first guard_hp=%d cargo=landed cargo_hit=1 rope_cut=1" % [role, hp]
		t.check(log.contains(first), "%s: %s sees %d HP after one impact" % [label, role, hp])
		t.check(log.contains("BOT %s replay guard_hp=44 cargo=intact cargo_hit=1 rope_cut=1" % role), "%s: %s sees a clean replay" % [label, role])
		t.check(not log.contains("ERROR:"), "%s: %s log has no engine errors" % [label, role])
		if not log.contains(first):
			print(log)
	t.check(_read(dir.path_join("fighter.log")).contains("Это решает мастер"), label + ": hero cannot take the guard")
	t.check(_read(dir.path_join("wizard.log")).contains("Команда из прошлой попытки"), label + ": old packet is ignored after replay")
	var server_log := _read(dir.path_join("server.log"))
	t.check(not server_log.contains("ERROR:"), label + ": server log has no engine errors")
	if server_log.contains("ERROR:"):
		print(server_log)
	var traces: Array[String] = []
	for role: String in ["server", "gm", "fighter", "wizard"]:
		var rows: PackedStringArray = _read(dir.path_join(role + ".jsonl")).strip_edges().split("\n")
		var stripped := ""
		for row in rows:
			var record: Variant = JSON.parse_string(row)
			if record is Dictionary:
				stripped += "%s:%d:%d:%d;" % [record["kind"], record["event"], record["tick"], record["hp"]]
		traces.append(stripped)
	t.check(traces[0].count(";") == STEPS and traces.count(traces[0]) == 4, label + ": four identical event traces")
	if not escape:
		var analyzer := ProjectSettings.globalize_path("res://").path_join("../checks/check_scene.py").simplify_path()
		var output: Array = []
		var code := OS.execute("python3", [analyzer, dir, "--run", run_id], output, true)
		t.check(code == 0, "kit trace analyser: " + str(output).strip_edges())
		print(str(output[0]).strip_edges())


## Five heroes and the master, every client behind 100 ms each way and 2 % loss.
func _full_table() -> void:
	var dir := OS.get_user_data_dir().path_join("table-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var port := Ports.away()
	var relay := Ports.away()
	var tokens := {"gm": "table-master", "hero": "table-hero"}
	_spawn(dir, "server", {"TB_ROSTER": JSON.stringify(tokens)},
		PackedStringArray(["--server", "--scenario", "--port=%d" % port, "--ready-file=" + dir.path_join("ready")]))
	var full := PackedStringArray(["--headless", "--no-header", "--log-file", dir.path_join("proxy.log"), "--path",
		ProjectSettings.globalize_path("res://"), "--script", "res://tests/udp_proxy.gd", "--",
		"--listen=%d" % relay, "--target=%d" % port, "--delay=100", "--loss=2", "--ready-file=" + dir.path_join("relay-ready")])
	_pids.append(OS.create_process(OS.get_executable_path(), full))
	var up: bool = await _wait(func() -> bool: return FileAccess.file_exists(dir.path_join("ready")) and FileAccess.file_exists(dir.path_join("relay-ready")), 30.0)
	t.check(up, "table: server and bad network are ready")
	if not up:
		_stop()
		return
	var roles := {"gm": "gm", "fighter": "fighter", "wizard": "wizard", "extra1": "extra", "extra2": "extra", "extra3": "extra"}
	var clients: Array[int] = []
	for name: String in roles:
		var arguments := PackedStringArray(["--bot=" + roles[name], "--class=" + ("wizard" if name in ["wizard", "extra2"] else "fighter"),
			"--port=%d" % relay, "--party=5", "--trace-dir=" + dir])
		if name.begins_with("extra"):
			arguments.append("--trace-name=" + name)
		clients.append(_spawn(dir, name, {"TB_TICKET": tokens["gm" if name == "gm" else "hero"]}, arguments))
	var finished: bool = await _wait(func() -> bool: return clients.all(func(pid: int) -> bool: return not OS.is_process_running(pid)), 60.0)
	t.check(finished, "table: six clients finish over 200 ms ping")
	_stop()
	for name: String in roles:
		var log := _read(dir.path_join(name + ".log"))
		var first := "BOT %s first guard_hp=32 cargo=landed cargo_hit=1 rope_cut=1" % roles[name]
		t.check(log.contains(first) and not log.contains("ERROR:"), "table: %s agrees on one outcome" % name)
		if not log.contains(first):
			print(log)


## Dedicated server: DTLS, invitations from its data folder, and three ways in that must fail.
func _protected() -> void:
	var dir := OS.get_user_data_dir().path_join("dtls-%d" % Time.get_ticks_usec())
	var data := dir.path_join("server-data")
	DirAccess.make_dir_recursive_absolute(dir)
	var port := Ports.away()
	_spawn(dir, "server", {"TB_EXPECT_ERRORS": "1"}, PackedStringArray(["--server", "--scenario", "--port=%d" % port, "--data=" + data,
		"--public-address=127.0.0.1", "--ready-file=" + dir.path_join("ready")]))
	var up: bool = await _wait(func() -> bool: return FileAccess.file_exists(dir.path_join("ready")), 60.0)
	t.check(up, "dtls: server is ready")
	if not up:
		print(_read(dir.path_join("server.log")))
		_stop()
		return
	var master := _read(data.path_join("invite-master.txt")).strip_edges()
	var heroes := _read(data.path_join("invite-heroes.txt")).strip_edges()
	var parsed := Invite.decode(heroes)
	t.check(parsed.get("certificate", "") != "" and parsed.get("code") != Invite.decode(master).get("code"),
		"dtls: separate invitations carry the certificate")
	var clients: Array[int] = []
	for role: String in ["gm", "fighter", "wizard"]:
		var arguments := PackedStringArray(["--bot=" + role, "--class=" + ("wizard" if role == "wizard" else "fighter"), "--trace-dir=" + dir])
		clients.append(_spawn(dir, role, {"TB_INVITE": master if role == "gm" else heroes}, arguments))
	var finished: bool = await _wait(func() -> bool: return clients.all(func(pid: int) -> bool: return not OS.is_process_running(pid)), 60.0)
	t.check(finished, "dtls: clients finish")
	for role: String in ["gm", "fighter", "wizard"]:
		var log := _read(dir.path_join(role + ".log"))
		t.check(log.contains("BOT %s first guard_hp=32 cargo=landed cargo_hit=1 rope_cut=1" % role), "dtls: %s plays the whole beat" % role)
	var other := Crypto.new()
	var other_key := other.generate_rsa(2048)
	var other_cert := other.generate_self_signed_certificate(other_key, "CN=thirdbell-server,O=ThirdBell,C=XX", "20260101000000", "20360101000000")
	var forged := Invite.encode("127.0.0.1", port, parsed["code"], other_cert.save_to_string())
	var cases := {"wrong-name": [heroes, "--tls-name=someone-else"], "wrong-cert": [forged, "--party=2"], "no-tls": [heroes, "--no-tls"]}
	var intruders: Array[int] = []
	for name: String in cases:
		intruders.append(_spawn(dir, name, {"TB_INVITE": cases[name][0], "TB_EXPECT_ERRORS": "1"},
			PackedStringArray(["--bot=intruder", "--trace-dir=" + dir, "--trace-name=" + name, cases[name][1]])))
	await _wait(func() -> bool: return intruders.all(func(pid: int) -> bool: return not OS.is_process_running(pid)), 30.0)
	_stop()
	for name: String in cases:
		var log := _read(dir.path_join(name + ".log"))
		t.check(log.contains("failed:"), "dtls: %s never gets in" % name)
	var server_log := _read(dir.path_join("server.log"))
	t.check(not server_log.contains(parsed["code"]) and not server_log.contains("PRIVATE KEY"), "dtls: no secrets in the server log")
	t.check(FileAccess.get_file_as_string(data.path_join("server.key")).contains("PRIVATE KEY"), "dtls: the key stays in the data folder")


func _stop() -> void:
	for pid in _pids:
		if OS.is_process_running(pid):
			OS.kill(pid)
	_pids.clear()
