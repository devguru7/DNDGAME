extends Node
## Owns the match and the sockets. Clients send intents; only this node changes the world.

const C := preload("res://core/config.gd")
const Match := preload("res://sim/match.gd")
const Transport := preload("res://net/transport.gd")

signal event_published(event: Dictionary)

const GM_SEAT := 0
const MAX_HEROES := 5
const COMMANDS_PER_SECOND := 40

var sim: Match
var _net := Transport.new()
var _peers: Dictionary = {} # peer -> session
var _tokens: Dictionary = {} # role -> secret
var _queue: Array = []
var _clock := 0


func start(port: int, tokens: Dictionary, scenario: Object = null) -> Error:
	_tokens = tokens
	var error := _net.host(port, MAX_HEROES + 3)
	if error != OK:
		return error
	var world := SubViewport.new() # separate physics space from any local client view
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(world)
	sim = Match.new()
	if scenario != null:
		scenario.call("configure", sim)
	world.add_child(sim)
	return OK


static func make_token() -> String:
	return Crypto.new().generate_random_bytes(5).hex_encode()


func _exit_tree() -> void:
	_net.close()


func _physics_process(_delta: float) -> void:
	if sim == null:
		return
	_clock += 1
	for entry: Array in _net.poll():
		var peer: ENetPacketPeer = entry[1]
		match entry[0]:
			"connect":
				_peers[peer] = {"seat": -1, "last": 0, "acks": {}, "budget": COMMANDS_PER_SECOND, "seq": 0, "epoch": 0}
				peer.set_timeout(32, 3000, 8000)
			"disconnect":
				_drop(peer)
			"data":
				if _peers.has(peer):
					_handle(peer, entry[2])
	if _clock % C.TPS == 0:
		for session: Dictionary in _peers.values():
			session["budget"] = COMMANDS_PER_SECOND
	for item: Array in _queue:
		_execute(item[0], item[1])
	_queue.clear()
	sim.step()
	_broadcast()
	_net.flush()


func _drop(peer: ENetPacketPeer) -> void:
	if not _peers.has(peer):
		return
	var seat: int = _peers[peer]["seat"]
	_peers.erase(peer)
	if seat == GM_SEAT:
		if sim.guard_owner == "gm":
			sim.game_master("release", {})
		if sim.phase == "running" and not sim.paused:
			sim.game_master("pause", {})
	elif seat > 0:
		# Keeping a disconnected hero in the world with a return key is stage B.
		if sim.phase == "lobby":
			sim.remove_hero(seat)


func _refuse(peer: ENetPacketPeer, reason: String) -> void:
	_net.send(peer, {"t": "reject", "reason": reason})
	peer.peer_disconnect_later()


func _taken(seat: int) -> bool:
	if sim.actors.has(seat) and seat != GM_SEAT:
		return true
	for session: Dictionary in _peers.values():
		if session["seat"] == seat:
			return true
	return false


func _hello(peer: ENetPacketPeer, message: Dictionary) -> void:
	var session: Dictionary = _peers[peer]
	if session["seat"] != -1:
		return
	if str(message.get("version", "")) != C.VERSION:
		_refuse(peer, "Версия игры не совпадает с сервером")
		return
	var token := str(message.get("token", ""))
	var seat := -1
	var hero_class := str(message.get("cls", "fighter"))
	if token == _tokens.get("gm", "?"):
		if _taken(GM_SEAT):
			_refuse(peer, "Мастер уже за столом")
			return
		seat = GM_SEAT
	elif token == _tokens.get("hero", "?"):
		if not C.HEROES.has(hero_class):
			_refuse(peer, "Неизвестный класс")
			return
		for candidate in range(1, MAX_HEROES + 1):
			if not _taken(candidate):
				seat = candidate
				break
		if seat == -1:
			_refuse(peer, "Все пять мест героев заняты")
			return
	else:
		_refuse(peer, "Неверный код приглашения")
		return
	session["seat"] = seat
	if seat != GM_SEAT:
		sim.add_hero(seat, hero_class)
	_net.send(peer, {"t": "welcome", "seat": seat, "epoch": sim.epoch})


func _handle(peer: ENetPacketPeer, message: Dictionary) -> void:
	var session: Dictionary = _peers[peer]
	var type := str(message.get("t", ""))
	if type == "hello":
		_hello(peer, message)
		return
	var seat: int = session["seat"]
	if seat == -1:
		return
	if type == "input":
		_input_message(seat, session, message)
	elif type == "cmd":
		if int(session["budget"]) <= 0:
			return
		session["budget"] -= 1
		_queue.append([peer, message])


func _input_message(seat: int, session: Dictionary, message: Dictionary) -> void:
	var move: Variant = message.get("move")
	var yaw: Variant = message.get("yaw")
	if not move is Vector2 or not (move as Vector2).is_finite() or not yaw is float or not is_finite(yaw):
		return
	if message.get("epoch") != sim.epoch or message.get("ctl") != sim.ctl_for(seat == GM_SEAT):
		return
	var seq := int(message.get("seq", 0))
	if seq <= int(session["seq"]):
		return
	session["seq"] = seq
	var actor := Match.GUARD_ID if seat == GM_SEAT else seat
	sim.set_input(actor, move, yaw, bool(message.get("run", false)))


## A repeated command id returns the original answer and changes nothing.
func _execute(peer: ENetPacketPeer, message: Dictionary) -> void:
	if not _peers.has(peer):
		return
	var session: Dictionary = _peers[peer]
	var seat: int = session["seat"]
	var id := int(message.get("id", 0))
	var epoch := int(message.get("epoch", -1))
	if epoch != sim.epoch:
		_net.send(peer, {"t": "ack", "id": id, "ok": false, "reason": "Команда из прошлой попытки"})
		return
	if session["epoch"] != epoch:
		session["epoch"] = epoch
		session["last"] = 0
		session["acks"] = {}
	var acks: Dictionary = session["acks"]
	if acks.has(id):
		_net.send(peer, acks[id])
		return
	if id <= int(session["last"]):
		return
	session["last"] = id
	var kind := str(message.get("kind", ""))
	var data: Variant = message.get("data", {})
	if not data is Dictionary:
		data = {}
	var reason := ""
	var gm_kinds := ["start", "pause", "take", "release", "order", "release_cargo", "replay", "lobby"]
	if kind in gm_kinds:
		reason = sim.game_master(kind, data) if seat == GM_SEAT else "Это решает мастер"
	elif int(message.get("ctl", -1)) != sim.ctl_for(seat == GM_SEAT):
		reason = "Команда устарела"
	elif _types_ok(data):
		reason = sim.command(Match.GUARD_ID if seat == GM_SEAT else seat, kind, data)
	else:
		reason = "Неверные данные команды"
	var ack := {"t": "ack", "id": id, "ok": reason == "", "reason": reason}
	acks[id] = ack
	if acks.size() > 64:
		acks.erase(acks.keys()[0])
	_net.send(peer, ack)


func _types_ok(data: Dictionary) -> bool:
	var expected := {"target": TYPE_INT, "rope": TYPE_BOOL, "aim": TYPE_VECTOR3, "knock": TYPE_BOOL, "dir": TYPE_VECTOR2}
	for key: Variant in data:
		if not expected.has(key) or typeof(data[key]) != expected[key]:
			return false
	return true


func _broadcast() -> void:
	var fresh := sim.take_events()
	for event in fresh:
		event_published.emit(event)
	var snap := _clock % C.SNAPSHOT_EVERY == 0
	var public := {}
	var master := {}
	if snap:
		public = sim.snapshot(false)
		public["t"] = "snap"
		master = sim.snapshot(true)
		master["t"] = "snap"
	for peer: ENetPacketPeer in _peers:
		var seat: int = _peers[peer]["seat"]
		if seat == -1:
			continue
		if not fresh.is_empty():
			_net.send(peer, {"t": "events", "list": fresh})
		if snap:
			_net.send(peer, master if seat == GM_SEAT else public, false)
