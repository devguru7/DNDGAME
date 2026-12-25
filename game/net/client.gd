extends Node
## Connection of one participant: sends intents, receives events and snapshots.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Transport := preload("res://net/transport.gd")

const ATTEMPTS := 3 # to reach the server at all; a refusal is never repeated

signal welcomed(seat: int)
signal failed(reason: String)
signal snapshot_received(snap: Dictionary)
signal event_received(event: Dictionary)
signal command_answered(ok: bool, reason: String)

var seat := -1
var snap: Dictionary = {}
var resume_key := "" # lets this player get the same hero back after a lost connection
var hero_class := "fighter"
var look := "" # the outfit asked for when joining
var origin := "" # the species asked for, "elf:wood"
var guise := "" # face, hair and colours asked for, see core/guise.gd
var bio := ""
var writing := false # words to the table or the master: every packet of steps says it again, so none that is lost matters
var faces: Dictionary = {} # seat -> {"guise", "bio"}: sent once, not with every snapshot
var _net := Transport.new()
var _peer: ENetPacketPeer
var _token := ""
var _name := ""
var _next_id := 0
var _seq := 0
var _recent: Array = []
var _last_event := 0
var _last_message := {}
var _copies: Array = [] # [the frame it was sent in, the message]
var _echoes := {} # number of a command sent twice -> whether it has been answered
var _epoch := 0
var _target: Array = []
var _attempt := 1
var _reached := false
var _wait := 0.0
var _done := false
var _beat := 0.0
var _protected := false


func start(address: String, port: int, token: String, cls: String, hero_name: String = "", tls: TLSOptions = null, resume: String = "", outfit: String = "", blood: String = "", chosen: String = "", story: String = "") -> bool:
	look = outfit
	origin = blood
	guise = chosen
	bio = story
	_token = token
	_name = hero_name
	hero_class = cls
	resume_key = resume
	_protected = tls != null
	_target = [address, port, tls]
	_peer = _net.connect_to(address, port, tls)
	return _peer != null


## A handshake that lost several packets waits longer and longer. A fresh one is quicker.
func _try_again() -> void:
	_attempt += 1
	_wait = 0.0
	_net.close()
	_peer = _net.connect_to(_target[0], _target[1], _target[2])
	if _peer == null:
		_fail(_no_answer())


func _exit_tree() -> void:
	leave()


func leave() -> void:
	_done = true
	if _peer != null and _peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		_peer.peer_disconnect()
		_net.flush()
	_net.close()
	_peer = null


func _fail(reason: String) -> void:
	if not _done:
		_done = true
		# Free the server's slot at once instead of leaving it to time out.
		if _peer != null and _peer.get_state() != ENetPacketPeer.STATE_DISCONNECTED:
			_peer.peer_disconnect_now()
		_net.close()
		_peer = null
		failed.emit(reason)


func _process(delta: float) -> void:
	if _done:
		return
	for entry: Array in _net.poll():
		match entry[0]:
			"connect":
				_reached = true
				_wait = 0.0
				_peer.set_timeout(32, 3000, 8000)
				_net.send(_peer, {"t": "hello", "version": C.VERSION, "token": _token, "cls": hero_class, "name": _name, "look": look, "origin": origin, "guise": guise, "bio": bio, "resume": resume_key})
			"disconnect":
				if seat == -1:
					_fail(_no_answer())
				else:
					_fail("Связь с сервером потеряна. Нажмите «Подключиться», чтобы вернуться в своего героя")
			"data":
				_handle(entry[2])
		if _done:
			return
	if _done:
		return
	if seat == -1:
		_wait += delta
		if not _reached and _wait > 5.0 and _attempt < ATTEMPTS:
			_try_again()
		elif _wait > (8.0 if _reached else 5.0):
			_fail(_no_answer())
			return
	else:
		_beat += delta
		if _beat >= 0.5: # tells the server this connection is alive, whatever the role
			_beat = 0.0
			_net.send(_peer, {"t": "alive"}, false)
	while not _copies.is_empty() and _copies[0][0] < Engine.get_process_frames():
		_net.send(_peer, _copies.pop_front()[1], false) # past the reliable ones: those wait for whatever is lost before them
	_net.flush()


func _no_answer() -> String:
	if _protected:
		return "Защищённое соединение не установлено. Проверьте, что приглашение свежее, адрес верный и порт открыт"
	return "Сервер не отвечает. Проверьте адрес, порт, брандмауэр и изоляцию клиентов Wi-Fi"


func _handle(message: Dictionary) -> void:
	match message.get("t", ""):
		"welcome":
			seat = message["seat"]
			_epoch = message["epoch"]
			resume_key = message["key"]
			if seat > 0:
				hero_class = message["cls"]
			_next_id = message["last_id"]
			_seq = message["last_seq"]
			welcomed.emit(seat)
		"reject":
			_fail(message["reason"])
		"snap":
			if seat == -1: # it overtook a lost welcome; commands would vanish until we know our seat
				return
			if not snap.is_empty() and (message["epoch"] < snap["epoch"] or (message["epoch"] == snap["epoch"] and message["tick"] < snap["tick"])):
				return
			snap = message
			if message["epoch"] != _epoch:
				_epoch = message["epoch"]
				_next_id = 0
				_copies.clear()
				_echoes.clear()
				_recent.clear()
			snapshot_received.emit(snap)
		"faces":
			faces = message["of"]
		"events":
			for event: Dictionary in message["list"]:
				if event["id"] <= _last_event:
					continue
				_last_event = event["id"]
				event_received.emit(event)
		"ack":
			var id: int = message["id"]
			if _echoes.get(id, false): # the answer to the copy
				_echoes.erase(id)
				return
			if _echoes.has(id):
				_echoes[id] = true
			command_answered.emit(message["ok"], message["reason"])


func send_command(kind: String, data: Dictionary = {}) -> void:
	if seat == -1 or snap.is_empty() or _done:
		return
	_next_id += 1
	_last_message = {"t": "cmd", "id": _next_id, "epoch": _epoch, "ctl": snap["ctl"], "after": _seq, "kind": kind, "data": data}
	_net.send(_peer, _last_message)
	if kind in Transport.TWICE and snap["combat"] == Combat.NEW:
		_copies.append([Engine.get_process_frames(), _last_message]) # in a datagram of its own
		_echoes[_next_id] = false
		if _echoes.size() > 32:
			_echoes.erase(_echoes.keys()[0])


## Re-sends the previous packet unchanged, as a flaky network would.
func repeat_last_command() -> void:
	if not _last_message.is_empty() and not _done:
		_net.send(_peer, _last_message)


func next_input() -> int:
	return _seq + 1


## Returns the sequence number of this input, or 0 when nothing was sent.
func send_input(move: Vector2, yaw: float, running: bool) -> int:
	if seat == -1 or snap.is_empty() or _done:
		return 0
	_seq += 1
	_recent.append([_seq, move, yaw, running])
	if _recent.size() > 3:
		_recent.pop_front()
	var message := {"t": "input", "epoch": _epoch, "ctl": snap["ctl"], "list": _recent}
	if writing:
		message["writes"] = true
	_net.send(_peer, message, false)
	return _seq
