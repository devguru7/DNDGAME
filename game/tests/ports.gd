extends RefCounted
## A port for the server of a test. Many suites run side by side, and the system gives ports away by itself, from 32768 up on
## Linux and from 49152 on Windows: so every one is tried first, and all of them are below those.

const FIRST := 20000
## From here on are the ports of the servers and relays that are processes of their own: they open theirs a second or two later,
## and no suite that opens one at once gets in between.
const AWAY := 28000
const END := 32000


## Nobody holds it now. 0 when there is none left; the caller opens it at once, or in another process with `away`.
static func spare(first := FIRST, end := AWAY) -> int:
	var from := randi() % (end - first)
	for i in end - first:
		var port := first + (from + i) % (end - first)
		var probe := PacketPeerUDP.new()
		var held := probe.bind(port) != OK
		probe.close()
		if not held:
			return port
	return 0


static func away() -> int:
	return spare(AWAY, END)
