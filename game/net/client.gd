extends Node
## Connection of one participant: sends intents, receives events and snapshots.

const C := preload("res://core/config.gd")
const Transport := preload("res://net/transport.gd")

signal welcomed(seat: int)
signal failed(reason: String)
signal snapshot_received(snap: Dictionary)
signal event_received(event: Dictionary)
signal command_answered(ok: bool, reason: String)

var seat := -1
var snap: Dictionary = {}
var _net := Transport.new()
var _peer: ENetPacketPeer
var _token := ""
var _class := "fighter"
var _next_id := 0
var _seq := 0
var _last_event := 0
var _last_message := {}
var _epoch := 0
var _wait := 0.0
var _done := false


func start(address: String, port: int, token: String, hero_class: String) -> bool:
	_token = token
	_class = hero_class
	_peer = _net.connect_to(address, port)
	return _peer != null


func _exit_tree() -> void:
	if _peer != null and _peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		_peer.peer_disconnect()
		_net.flush()
	_net.close()


func _fail(reason: String) -> void:
	if not _done:
		_done = true
		failed.emit(reason)


func _process(delta: float) -> void:
	if _done:
		return
	for entry: Array in _net.poll():
		match entry[0]:
			"connect":
				_peer.set_timeout(32, 3000, 8000)
				_net.send(_peer, {"t": "hello", "version": C.VERSION, "token": _token, "cls": _class})
			"disconnect":
				_fail("Связь с сервером потеряна")
			"data":
				_handle(entry[2])
		if _done:
			return
	if seat == -1:
		_wait += delta
		if _wait > 8.0:
			_fail("Сервер не отвечает. Проверьте адрес, порт и брандмауэр")
	_net.flush()


func _handle(message: Dictionary) -> void:
	match message.get("t", ""):
		"welcome":
			seat = message["seat"]
			_epoch = message["epoch"]
			welcomed.emit(seat)
		"reject":
			_fail(message["reason"])
		"snap":
			if not snap.is_empty() and (message["epoch"] < snap["epoch"] or (message["epoch"] == snap["epoch"] and message["tick"] < snap["tick"])):
				return
			snap = message
			_epoch = message["epoch"]
			snapshot_received.emit(snap)
		"events":
			for event: Dictionary in message["list"]:
				if event["id"] <= _last_event:
					continue
				_last_event = event["id"]
				event_received.emit(event)
		"ack":
			command_answered.emit(message["ok"], message["reason"])


func send_command(kind: String, data: Dictionary = {}) -> void:
	if seat == -1 or snap.is_empty():
		return
	_next_id += 1
	_last_message = {"t": "cmd", "id": _next_id, "epoch": _epoch, "ctl": snap["ctl"], "kind": kind, "data": data}
	_net.send(_peer, _last_message)


## Re-sends the previous packet unchanged, as a flaky network would.
func repeat_last_command() -> void:
	if not _last_message.is_empty():
		_net.send(_peer, _last_message)


func send_input(move: Vector2, yaw: float, running: bool) -> void:
	if seat == -1 or snap.is_empty():
		return
	_seq += 1
	_net.send(_peer, {"t": "input", "seq": _seq, "epoch": _epoch, "ctl": snap["ctl"], "move": move, "yaw": yaw, "run": running}, false)
