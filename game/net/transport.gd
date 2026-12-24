extends RefCounted
## Thin ENet adapter. Channel 0 is reliable, channel 1 drops stale packets.

const RELIABLE := 0
const FAST := 1
## These the client sends twice in the new way of fighting: their moment is short, and a lost packet would come again too late.
const TWICE := ["block", "dodge", "answer"]
const MAX_INCOMING := 65536
# A snapshot of a full party is 20 KB, fifteen datagrams: with two in a hundred lost every
# fourth snapshot would never arrive. Squeezed it is two datagrams.
const SQUEEZED := 0x5A # the first byte; a plain message begins with the type of a dictionary
const SQUEEZE_FROM := 512
const MAX_PLAIN := 262144

var _host: ENetConnection
var limit := MAX_INCOMING
var _serves := false # whoever hosts squeezes and never unpacks what a stranger has sent


## With TLS options every datagram is DTLS; without them this is the trusted-LAN mode.
func host(port: int, max_peers: int, tls: TLSOptions = null) -> Error:
	_host = ENetConnection.new()
	limit = 4096
	_serves = true
	var error := _host.create_host_bound("*", port, max_peers, 2)
	if error != OK or tls == null:
		return error
	return _host.dtls_server_setup(tls)


func connect_to(address: String, port: int, tls: TLSOptions = null) -> ENetPacketPeer:
	_host = ENetConnection.new()
	if _host.create_host(1, 2) != OK:
		return null
	if tls != null and _host.dtls_client_setup(address, tls) != OK:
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
			if _serves:
				# After every jump of the delay ENet would throw a part of the snapshots away by itself.
				peer.throttle_configure(5000, 2, 0)
			out.append(["connect", peer, {}])
		elif type == ENetConnection.EVENT_DISCONNECT:
			out.append(["disconnect", peer, {}])
		else:
			var message: Variant = read(peer.get_packet())
			if message is Dictionary:
				out.append(["data", peer, message])
	return out


## The dictionary in these bytes, or null. Objects are never decoded.
func read(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 8 or bytes.size() > limit:
		return null
	if bytes[0] == SQUEEZED:
		var size := bytes.decode_u32(1)
		if _serves or size < 8 or size > MAX_PLAIN:
			return null
		bytes = bytes.slice(5).decompress(size, FileAccess.COMPRESSION_ZSTD)
		if bytes.size() != size:
			return null
	return bytes_to_var(bytes)


func pack(message: Dictionary) -> PackedByteArray:
	var plain := var_to_bytes(message)
	if not _serves or plain.size() < SQUEEZE_FROM:
		return plain
	var out := PackedByteArray([SQUEEZED, 0, 0, 0, 0])
	out.encode_u32(1, plain.size())
	out.append_array(plain.compress(FileAccess.COMPRESSION_ZSTD))
	return out


func send(peer: ENetPacketPeer, message: Dictionary, reliable: bool = true) -> void:
	if peer == null or peer.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return
	# Large snapshots must fragment without silently turning reliable.
	var flags := ENetPacketPeer.FLAG_RELIABLE if reliable else ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT
	peer.send(RELIABLE if reliable else FAST, pack(message), flags)


func flush() -> void:
	if _host != null:
		_host.flush()


func close() -> void:
	if _host != null:
		_host.destroy()
		_host = null
