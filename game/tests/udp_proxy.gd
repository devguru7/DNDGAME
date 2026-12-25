extends SceneTree
## A bad network on one machine: relays UDP between clients and the server,
## delaying every datagram and dropping some. ENet and DTLS see real conditions.
## godot --headless --path game --script res://tests/udp_proxy.gd -- --listen=A --target=B
## --jitter=MS adds a random delay, --spike=MS adds a fixed one from the 4th to the 7th second.
## Whoever started it kills it. If it was killed itself, or fell, nobody would: so the relay ends by itself when the server
## behind it has been silent for --idle=SECONDS, a minute unless said otherwise. ENet speaks at least every half a second.

var _server := UDPServer.new()
var _links: Array = [] # [client side, server side]
var _queue: Array = [] # [due msec, peer, packet]
var _delay := 100
var _loss := 2.0
var _jitter := 0
var _spike := 0
var _began := Time.get_ticks_msec()
var _target := 7777
var _idle := 60000
var _heard := Time.get_ticks_msec() # the last packet from the server
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var pair := argument.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() > 1 else ""
	_delay = int(options.get("delay", 100))
	_loss = float(options.get("loss", 2.0))
	_jitter = int(options.get("jitter", 0))
	_spike = int(options.get("spike", 0))
	_target = int(options.get("target", 7777))
	_idle = int(float(options.get("idle", 60)) * 1000)
	_rng.seed = 2027
	Engine.max_fps = 500
	if _server.listen(int(options.get("listen", 7700)), "127.0.0.1") != OK:
		quit(1)
		return
	if options.has("ready-file"):
		FileAccess.open(str(options["ready-file"]), FileAccess.WRITE).store_string("ready")


func _relay(from: PacketPeerUDP, to: PacketPeerUDP) -> void:
	while from.get_available_packet_count() > 0:
		var packet := from.get_packet()
		if _rng.randf() * 100.0 >= _loss:
			var now := Time.get_ticks_msec()
			var extra := _spike if now - _began > 4000 and now - _began < 7000 else 0
			_queue.append([now + _delay + extra + _rng.randi_range(0, _jitter), to, packet])


func _process(_delta: float) -> bool:
	_server.poll()
	while _server.is_connection_available():
		var client := _server.take_connection()
		var upstream := PacketPeerUDP.new()
		upstream.connect_to_host("127.0.0.1", _target)
		_links.append([client, upstream])
	for link: Array in _links:
		_relay(link[0], link[1])
		if (link[1] as PacketPeerUDP).get_available_packet_count() > 0:
			_heard = Time.get_ticks_msec()
		_relay(link[1], link[0])
	var now := Time.get_ticks_msec()
	while not _queue.is_empty() and _queue[0][0] <= now:
		var item: Array = _queue.pop_front()
		(item[1] as PacketPeerUDP).put_packet(item[2])
	return now - _heard > _idle
