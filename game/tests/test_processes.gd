extends RefCounted
## Real server, game master, fighter and wizard as four processes over ENet.

const STEPS := 5

var t: SceneTree
var _pids: Array[int] = []


func run(tree: SceneTree) -> void:
	t = tree
	for escape in [false, true]:
		await _session(escape)
	t.groups_done += 1


func _spawn(dir: String, name: String, token_env: Dictionary, arguments: PackedStringArray) -> int:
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
	var port := 20000 + randi() % 20000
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


func _stop() -> void:
	for pid in _pids:
		if OS.is_process_running(pid):
			OS.kill(pid)
	_pids.clear()
