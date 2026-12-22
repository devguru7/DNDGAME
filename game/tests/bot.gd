extends Node
## Scripted participant for multi-process checks. Excluded from exports.

const C := preload("res://core/config.gd")
const Invite := preload("res://net/invite.gd")

const STEPS := ["gm_take", "ai_resume", "rope_cut", "cargo_hit", "settled"]

var _client: Node
var _role := ""
var _options: Dictionary = {}
var _trace: FileAccess
var _stage := 0
var _snaps := 0
var _age := 0.0
var _counts: Dictionary = {}
var _settled_at := -1
var _rejections: Array[String] = []
var _walking := false


func _open_trace(who: String) -> void:
	_trace = FileAccess.open(str(_options["trace-dir"]).path_join(who + ".jsonl"), FileAccess.WRITE)


func _record(event: Dictionary, who: String) -> void:
	var kind: String = event["kind"]
	_counts[kind] = int(_counts.get(kind, 0)) + 1
	if kind in STEPS and event["epoch"] == 1 and _trace != null:
		_trace.store_line(JSON.stringify({
			"run": str(_options.get("run", "dev")), "process": who, "kind": kind,
			"event": event["id"], "tick": event["tick"], "hp": event["data"]["guard_hp"],
		}))
		_trace.flush()


func observe_server(server: Node, options: Dictionary) -> void:
	_options = options
	_open_trace("server")
	server.event_published.connect(func(event: Dictionary) -> void: _record(event, "server"))


func drive(client: Node, options: Dictionary, target: Dictionary) -> void:
	_client = client
	if OS.has_environment("TB_EXPECT_ERRORS"):
		Engine.print_error_messages = false
	_options = options
	_role = str(options.get("bot", ""))
	_open_trace(str(options.get("trace-name", _role)))
	client.event_received.connect(_on_event)
	client.snapshot_received.connect(_on_snapshot)
	client.command_answered.connect(_on_answer)
	client.failed.connect(_on_failed)
	var tls: TLSOptions = null
	if target["certificate"] != "":
		var expected := str(options.get("tls-name", C.TLS_NAME))
		tls = Invite.client_options(target["certificate"], expected)
	if options.has("no-tls"):
		tls = null
	client.start(target["address"], target["port"], target["code"], target["cls"], target["name"], tls)


func _on_failed(reason: String) -> void:
	print("BOT %s failed: %s" % [_role, reason])
	get_tree().quit(3)


func _on_answer(ok: bool, reason: String) -> void:
	if not ok:
		_rejections.append(reason)


func _on_event(event: Dictionary) -> void:
	_record(event, _role)
	if event["kind"] == "ai_resume" and _role == "wizard":
		_client.send_command("attack", {"rope": true, "aim": C.ROPE_POINT})
		_client.repeat_last_command()
		_client.repeat_last_command()
	if event["kind"] == "settled":
		_settled_at = _snaps


func _actor(snap: Dictionary, id: int) -> Dictionary:
	for actor: Dictionary in snap["actors"]:
		if actor["id"] == id:
			return actor
	return {}


func _on_snapshot(snap: Dictionary) -> void:
	_snaps += 1
	if _role == "gm":
		_master(snap)
	elif _role == "fighter" and _stage == 0 and snap["phase"] == "running":
		_client.send_command("take") # a hero must not control monsters
		_stage = 1
	# First report after the hit has settled, then wait for the replay.
	if _settled_at >= 0 and _snaps == _settled_at + 8:
		_report("first", snap)
	if snap["epoch"] > 1 and _stage < 10:
		_stage = 10
		_settled_at = _snaps + 1000000
		if _role == "wizard":
			_client.repeat_last_command() # stale packet from the previous epoch
		var at := _snaps + 12
		set_meta("replay_report", at)
	if has_meta("replay_report") and _snaps == int(get_meta("replay_report")):
		_report("replay", snap)
		get_tree().quit(0)


func _report(label: String, snap: Dictionary) -> void:
	print("BOT %s %s guard_hp=%d cargo=%s cargo_hit=%d rope_cut=%d rejected=%s" % [
		_role, label, _actor(snap, 100).get("hp", -1), snap["cargo"],
		int(_counts.get("cargo_hit", 0)), int(_counts.get("rope_cut", 0)), "|".join(_rejections)])


func _master(snap: Dictionary) -> void:
	var guard := _actor(snap, 100)
	match _stage:
		0:
			if snap["actors"].size() > int(_options.get("party", 2)):
				_client.send_command("order", {"order": "hold"})
				_client.send_command("start")
				_stage = 1
				set_meta("at", _snaps)
		1:
			if snap["phase"] == "running" and _snaps > int(get_meta("at")) + 4:
				_client.send_command("take")
				_stage = 2
				set_meta("at", _snaps)
		2:
			if _snaps > int(get_meta("at")) + 6 and snap["gm"]["body"] == 100:
				var away: bool = (guard["pos"] as Vector3).distance_to(C.CARGO_CENTER) > C.CARGO_RADIUS + 0.8
				if _options.has("escape") and not away:
					_walking = true
				else:
					_walking = false
					_client.send_command("release")
					_stage = 3
		3:
			if _settled_at >= 0 and _snaps > _settled_at + 20:
				_client.send_command("replay")
				_stage = 4


func _physics_process(delta: float) -> void:
	if _client == null:
		return
	if _walking:
		_client.send_input(Vector2(1, 0), -PI / 2, false)
	_age += delta
	if _age > 40.0:
		var last: Dictionary = _client.snap
		print("BOT %s timeout stage=%d seat=%d snaps=%d phase=%s paused=%s actors=%d events=%s rejected=%s" % [_role, _stage, _client.seat, _snaps,
			last.get("phase", ""), last.get("paused", ""), last.get("actors", []).size(), _counts, "|".join(_rejections)])
		get_tree().quit(2)
