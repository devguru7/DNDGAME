extends SceneTree
## The new way of fighting over a slow line: a server, a bad network (udp_proxy.gd) and two clients in processes of their own.
## Two guards strike the two heroes again and again; both players press the right button, the roll and R by the strips on their
## own screens, at any moment the strip calls the right one; "help" is inspiration under the light of the lantern. The server counts how many of those were in time.
## godot --headless --path game --script res://tests/slow_line.gd -- presses=100 delay=75 loss=2
## delay is one way: 75 is a ping of 150 ms. jitter=MS, what=block,roll,answer,help, least=95 (in a hundred; less fails).

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Map := preload("res://core/map.gd")
const Server := preload("res://net/server.gd")
const Ports := preload("res://tests/ports.gd")

const PLAYERS := ["wizard", "sorcerer"] # both have a Shield to answer with
const PLACES := [Vector3(0, 0, 6), Vector3(0, 0, 2.5)]
const GUARDS := [100, 110]
const HEALTH := 200


## A player: the real window of the game, only the mouse is not its own.
class Player extends "res://tests/test_view_answers.gd":
	var told := "" # the file with what to press now
	var log_file: FileAccess
	var dice := RandomNumberGenerator.new()

	func run(tree: SceneTree) -> void:
		t = tree
		var options: Dictionary = tree.options
		told = options["told"]
		dice.seed = int(options["port"]) + hash(options["class"])
		log_file = FileAccess.open(options["log"], FileAccess.WRITE)
		_main = Main.new()
		await _join(options["class"], "herocode", int(options["port"]))
		_view._controls = Held.new()
		_view._controls.setup(_view)
		var last := 0
		while true:
			if not await _until(func() -> bool: return _comes() > last, 1800):
				break # the server has nothing more
			last = _comes()
			await _press_in_time(last)
		_main.free()

	## The tick of the blow at this player that is on its way.
	func _comes() -> int:
		var blows: Array = _client.snap.get("block", {}).get("blows", [])
		var lights: Array = _client.snap.get("roll", []).filter(func(row: Array) -> bool: return row[2] == "beam")
		return blows[0][1] if not blows.is_empty() else lights[0][1] if not lights.is_empty() else 0

	func _press_in_time(comes: int) -> void:
		var what := FileAccess.get_file_as_string(told)
		if what == "":
			return
		var foe := {}
		if what != "help": # the light is nobody's
			foe = _view.figures[_client.snap["block"]["blows"][0][0]].data
			var to: Vector3 = foe["pos"] - _view._my_state()["pos"]
			_view._yaw = atan2(-to.x, -to.z)
		var part := dice.randf()
		var bar: Control = _question() if what in ["answer", "help"] else _bar()
		if not await _until(func() -> bool: return bar.visible, 120):
			return
		var wide: float = {"block": _bar().wide, "roll": Hand.ROLL_SAFE, "answer": 0.0, "help": 0.0}[what]
		if what in ["answer", "help"]:
			wide = bar.left
		await _until(func() -> bool: return bar.left <= wide * part or not bar.visible, 120)
		var left: float = bar.left
		if not bar.visible or left <= 0.0:
			return # too late by this very screen: such a press is not a right one
		match what:
			"block":
				_click(MOUSE_BUTTON_RIGHT)
				_click(MOUSE_BUTTON_RIGHT, false)
			"roll":
				_press(KEY_SPACE)
			"answer", "help":
				_tap_r()
				_tap_r(false)
		# How long the arm is still up on this screen when the strip is over.
		var after := 0.0
		if what == "block":
			var figure: Node = _view.figures[foe["id"]]
			await _until(func() -> bool: return _view._blow_tick() >= comes, 60)
			var ended := Time.get_ticks_msec()
			await _until(func() -> bool: return figure._windup <= 0.0, 60)
			after = (Time.get_ticks_msec() - ended) / 1000.0
		log_file.store_line(JSON.stringify({"what": what, "comes": comes, "left": left, "arm": after, "ping": _client.snap["roster"].filter(func(row: Dictionary) -> bool: return row["seat"] == _client.seat)[0]["ping"]}))
		log_file.flush()


var options := {"presses": "100", "delay": "75", "loss": "2", "jitter": "0", "what": "block,roll,answer,help", "least": "95", "class": "", "port": "0", "told": "", "log": ""}
var failures := 0
var groups_done := 0
var _server: Server
var _base := ""
var _outcome := {} # [hero, tick of the blow] -> whether the press was in time


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		options[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
	Engine.max_fps = 60
	_go()


func check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL " + text)


func _go() -> void:
	await process_frame
	if options["class"] != "":
		await Player.new().run(self)
	else:
		await _table()
	quit(1 if failures > 0 else 0)


func _child(script: String, log_name: String, arguments: Array) -> int:
	return OS.create_process(OS.get_executable_path(), ["--headless", "--no-header", "--log-file", _base + log_name, "--path", ProjectSettings.globalize_path("res://"), "--script", script, "--"] + arguments)


func _table() -> void:
	_server = Server.new()
	root.add_child(_server)
	var port := Ports.spare()
	check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	_base = OS.get_user_data_dir().path_join("line-%d-" % port)
	var relay := Ports.away()
	var children := [_child("res://tests/udp_proxy.gd", "proxy.log", ["--listen=%d" % relay, "--target=%d" % port, "--delay=" + options["delay"], "--loss=" + options["loss"], "--jitter=" + options["jitter"], "--ready-file=" + _base + "ready"])]
	check(await _until(func() -> bool: return FileAccess.file_exists(_base + "ready"), 30.0), "the line is there")
	for kind: String in PLAYERS:
		children.append(_child("res://tests/slow_line.gd", kind + ".log", ["class=" + kind, "port=%d" % relay, "told=" + _base + "what", "log=" + _base + kind]))
	var sim: Node = _server.sim
	# By name: the guard of the yard is there before anybody has come.
	var here := await _until(func() -> bool: return range(PLAYERS.size()).all(func(i: int) -> bool: return _hero(i) != null) and _server.roster().all(func(row: Dictionary) -> bool: return row["ping"] > 0), 30.0)
	check(here, "both players are at the table")
	if here:
		sim.game_master("combat", {"value": Combat.NEW})
		sim.game_master("start", {"scene": "yard"})
		sim.game_master("spawn", {"what": "guard", "place": 0})
		sim.brains.clear()
		await _ticks(90) # the way is measured
		await _phase("")
		check(_outcome.size() == 2 * PLAYERS.size() and not true in _outcome.values(), "whoever presses nothing is struck: %s" % [_outcome])
		for what: String in options["what"].split(","):
			await _phase(what)
			for i in PLAYERS.size():
				_told(i, what)
	for id: int in children:
		OS.kill(id)
	for file in DirAccess.get_files_at(_base.get_base_dir()):
		if file.begins_with(_base.get_file()):
			if file.ends_with(".log"):
				check(not "ERROR" in FileAccess.get_file_as_string(_base.get_base_dir().path_join(file)), "%s: no errors of the engine" % file)
			DirAccess.remove_absolute(_base.get_base_dir().path_join(file))
	print("%s slow line, %s ms there and back, %s in a hundred lost" % ["PASS" if failures == 0 else "FAILED", 2 * int(options["delay"]), options["loss"]])


func _hero(number: int) -> Node:
	for actor: Node in _server.sim.actors.values():
		if actor.kind == PLAYERS[number]:
			return actor
	return null


## Everybody is struck at once. what: "" for nothing to be pressed.
func _phase(what: String) -> void:
	FileAccess.open(_base + "what", FileAccess.WRITE).store_string(what)
	await _ticks(15)
	var done := [0]
	for i in PLAYERS.size():
		_strikes(i, what, done)
	while done[0] < PLAYERS.size():
		await physics_frame


## One guard strikes one hero until there are enough presses, or it is clear there will not be.
func _strikes(number: int, what: String, done: Array) -> void:
	var sim: Node = _server.sim
	var hero := _hero(number)
	var guard: Node = sim.actors[GUARDS[number]]
	var most := int(options["presses"])
	for i in most * 2 if what != "" else 2:
		if what != "" and _presses(number, what).size() >= most:
			break
		_put(guard, PLACES[number] + Vector3(1.6, 0, 0), PLACES[number])
		_put(hero, PLACES[number], guard.position)
		hero.max_hp = HEALTH
		hero.hp = HEALTH
		hero.react = "off"
		hero.asks = what in ["answer", "help"]
		hero.inspiration = what == "help"
		hero.block_ready_at = 0
		hero.dodge_ready_at = 0
		hero.fresh_at = 0
		hero.shield_until = 0
		hero.reaction_ready_at = 0
		hero.slots = [4, 3, 2]
		await _ticks(16 + i % 5) # it gets there, and the blow comes at any moment between two snapshots
		hero.pinned_until = sim.tick + 9999 if what == "roll" else 0 # only the moment saves, not the step
		if what == "help":
			var light: int = sim._next_hazard
			var lit: int = sim.tick + sim.mission.beam_lead
			sim.Threats._warn(sim, {"kind": "beam", "owner": 0, "from": PLACES[number] + Vector3(-3, 0, 0), "dir": Vector3.RIGHT, "length": 6.0, "width": C.BEAM_WIDTH, "until": lit})
			while sim.hazards.any(func(hazard: Dictionary) -> bool: return hazard["id"] == light) or sim.held.any(func(record: Dictionary) -> bool: return record["asked"].has(hero.id)):
				await physics_frame
			_outcome[[number, lit]] = not hero.inspiration
			await _ticks(10)
			continue
		guard.attack_ready_at = 0
		sim.Threats.start_swing(sim, guard, hero)
		var comes: int = guard.windup_until
		while guard.windup_until > 0:
			await physics_frame
		_outcome[[number, comes]] = hero.shield_until > 0 if what == "answer" else hero.hp == HEALTH
		await _ticks(10)
	await _ticks(20)
	done[0] += 1


func _put(actor: Node, at: Vector3, towards: Vector3) -> void:
	actor.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	actor.face_towards(towards)


func _presses(number: int, what: String) -> Array:
	var rows := Array(FileAccess.get_file_as_string(_base + PLAYERS[number]).split("\n", false)).map(func(line: String) -> Variant: return JSON.parse_string(line))
	return rows.filter(func(row: Variant) -> bool: return row is Dictionary and row["what"] == what)


func _told(number: int, what: String) -> void:
	var rows := _presses(number, what)
	var late := rows.filter(func(row: Dictionary) -> bool: return not _outcome.get([number, int(row["comes"])], false))
	var saved := rows.size() - late.size()
	var line := "%s, %s: %d of %d in time, ping %d" % [what, PLAYERS[number], saved, rows.size(), rows[-1]["ping"] if not rows.is_empty() else -1]
	if not late.is_empty():
		line += ", not those pressed %s s before the end" % ", ".join(late.map(func(row: Dictionary) -> String: return "%.2f" % row["left"]))
	if what == "block" and not rows.is_empty():
		var arms := rows.map(func(row: Dictionary) -> float: return row["arm"])
		arms.sort()
		line += "; the arm comes down %.2f s after the strip" % arms[arms.size() / 2]
	print(line)
	check(rows.size() >= int(options["presses"]), "%s, %s: only %d presses" % [what, PLAYERS[number], rows.size()])
	check(saved * 100 >= rows.size() * int(options["least"]), "%s, %s: less than %s in a hundred" % [what, PLAYERS[number], options["least"]])


func _ticks(count: int) -> void:
	var until: int = _server.sim.tick + count
	while _server.sim.tick < until:
		await physics_frame


func _until(done: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not done.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return done.call()
