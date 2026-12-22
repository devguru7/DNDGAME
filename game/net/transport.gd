extends RefCounted
## Thin ENet adapter. Channel 0 is reliable, channel 1 drops stale packets.

const RELIABLE := 0
const FAST := 1
const MAX_INCOMING := 65536

var _host: ENetConnection
var limit := MAX_INCOMING


func host(port: int, max_peers: int) -> Error:
	_host = ENetConnection.new()
	limit = 4096
	return _host.create_host_bound("*", port, max_peers, 2)


func connect_to(address: String, port: int) -> ENetPacketPeer:
	_host = ENetConnection.new()
	if _host.create_host(1, 2) != OK:
		return null
	return _host.connect_to_host(address, port, 2)


## Returns [type, peer, message] triples without blocking.
func poll() -> Array:
	var out: Array = []
	if _host == null:
		return out
	for i in 128:
		var event: Array = _host.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = event[1]
		if type == ENetConnection.EVENT_CONNECT:
			out.append(["connect", peer, {}])
		elif type == ENetConnection.EVENT_DISCONNECT:
			out.append(["disconnect", peer, {}])
		else:
			var bytes := peer.get_packet()
			if bytes.size() < 4 or bytes.size() > limit:
				continue
			var message: Variant = bytes_to_var(bytes) # objects are never decoded
			if message is Dictionary:
				out.append(["data", peer, message])
	return out


func send(peer: ENetPacketPeer, message: Dictionary, reliable: bool = true) -> void:
	if peer == null or peer.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return
	var flags := ENetPacketPeer.FLAG_RELIABLE if reliable else 0
	peer.send(RELIABLE if reliable else FAST, var_to_bytes(message), flags)


func flush() -> void:
	if _host != null:
		_host.flush()


func close() -> void:
	if _host != null:
		_host.destroy()
		_host = null
