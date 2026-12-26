extends RefCounted
## Lobby, return after a lost connection, proposals and prediction over real ENet sockets.

const C := preload("res://core/config.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Invite := preload("res://net/invite.gd")
const Transport := preload("res://net/transport.gd")
const Skills := preload("res://core/skills.gd")
const Arena := preload("res://sim/arena.gd")
const Gear := preload("res://sim/gear.gd")
const Conditions := preload("res://core/conditions.gd")
const Stocks := preload("res://core/stocks.gd")
const Predictor := preload("res://view/predictor.gd")
const Ports := preload("res://tests/ports.gd")

var t: SceneTree
var server: Node
var port := 0
var _events: Dictionary = {} # client -> received events
var _answers: Dictionary = {} # client -> reasons of refused commands
var _replies: Dictionary = {} # client -> how many commands were answered
var _shots: Dictionary = {} # client -> how many snapshots came
var _failures: Dictionary = {} # client -> failure text


func run(tree: SceneTree) -> void:
	t = tree
	_pure()
	await _lobby_and_return()
	await _one_surge()
	await _one_pact()
	await _one_ring()
	await _proposals()
	await _one_die()
	await _one_shape()
	await _one_flurry()
	await _one_smite()
	await _one_hunt()
	await _conditions()
	await _prediction()
	await _mission()
	t.groups_done += 1


func _pure() -> void:
	t.check(Skills.bonus(C.HEROES["fighter"], "athletics") == 7, "fighter Athletics +7")
	t.check(Skills.bonus(C.HEROES["wizard"], "arcana") == 10, "wizard Arcana +10 with expertise")
	t.check(Skills.bonus(C.HEROES["wizard"], "sleight") == 3, "no proficiency, ability only")
	var line := Invite.encode("192.168.1.20", 7777, "abc123")
	var parsed := Invite.decode("  " + line.left(12) + "\n" + line.substr(12) + " ")
	t.check(parsed.get("address") == "192.168.1.20" and parsed.get("port") == 7777 and parsed.get("code") == "abc123", "invitation survives wrapping")
	for junk in ["", "TB1:", "TB1:!!!!", "hello", "TB1:" + Marshalls.utf8_to_base64("[1]"), "TB1:" + Marshalls.utf8_to_base64('{"a":"x","p":0,"c":"y"}')]:
		t.check(Invite.decode(junk).is_empty(), "junk invitation rejected: " + junk.left(20))
	_overtaking()
	_squeezed()
	_ports()
	t.check(Server.clean_name("  Очень\nдлинное имя героя!!! ").length() <= C.NAME_LIMIT, "names are trimmed")


## The welcome is resent when its packet is lost; snapshots travel separately and may come first.
func _overtaking() -> void:
	var client := Client.new()
	var seen := [0]
	client.snapshot_received.connect(func(_snap: Dictionary) -> void: seen[0] += 1)
	var early := {"t": "snap", "epoch": 1, "tick": 5}
	client._handle(early)
	t.check(seen[0] == 0 and client.snap.is_empty(), "a snapshot that overtakes the welcome is not shown to a client without a seat")
	client._handle({"t": "welcome", "seat": 0, "epoch": 1, "key": "k", "cls": "", "last_id": 0, "last_seq": 0})
	client._handle({"t": "snap", "epoch": 1, "tick": 7})
	t.check(seen[0] == 1 and client.snap["tick"] == 7, "the first snapshot after the welcome is taken")
	client.free()


## A suite that opens a server never stumbles on a port another suite or the system has taken.
func _ports() -> void:
	var held: Array[PacketPeerUDP] = []
	var left: Array[int] = []
	for i in 8:
		left.append(Ports.spare(Ports.AWAY, Ports.AWAY + 400))
		held.append(PacketPeerUDP.new())
		t.check(left[-1] > 0 and held[-1].bind(left[-1]) == OK, "the port it names can be opened: %d" % left[-1])
	var last := left[-1]
	t.check(left.all(func(port_held: int) -> bool: return left.count(port_held) == 1), "and is never one that is held: %s" % [left])
	t.check(Ports.spare(last, last + 1) == 0, "0 when all of them are")
	held[-1].close()
	t.check(Ports.spare(last, last + 1) == last, "a port let go is free again")
	for peer in held:
		peer.close()


## The server's long messages travel squeezed. Nobody can send the server a small packet that
## unfolds into a big one, and broken bytes are dropped.
func _squeezed() -> void:
	var host := Transport.new()
	var guest := Transport.new()
	t.check(host.host(0, 1) == OK, "a socket for the check opens")
	var long := {"t": "snap", "list": range(400).map(func(i: int) -> Dictionary: return {"id": i % 7, "name": "Герой"})}
	var packet := host.pack(long)
	t.check(packet[0] == Transport.SQUEEZED and packet.size() * 8 < var_to_bytes(long).size() and guest.read(packet) == long, "a long message is squeezed and comes out the same: %d of %d bytes" % [packet.size(), var_to_bytes(long).size()])
	t.check(host.pack({"t": "ok"}) == var_to_bytes({"t": "ok"}) and guest.read(host.pack({"t": "ok"})) == {"t": "ok"}, "a short one is sent as it is")
	t.check(guest.pack(long) == var_to_bytes(long) and host.read(packet) == null, "a guest sends plainly, and the server unpacks nothing")
	var greedy := packet.duplicate()
	greedy.encode_u32(1, Transport.MAX_PLAIN + 1)
	t.check(guest.read(greedy) == null and guest.read(PackedByteArray()) == null and guest.read(packet.slice(0, 5)) == null, "too big, empty and cut packets are dropped")
	host.close()


# --- helpers ----------------------------------------------------------------

func _until(condition: Callable, seconds: float = 6.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await t.process_frame
	return condition.call()


func _wait(seconds: float) -> void:
	await t.create_timer(seconds).timeout


func _start() -> void:
	server = Server.new()
	t.root.add_child(server)
	port = Ports.spare()
	t.check(server.start(port, {"gm": "master-code", "hero": "hero-code"}) == OK, "net test server starts")
	server.sim.guard_attacks = false


func _join(code: String, cls: String = "fighter", hero_name: String = "", resume: String = "") -> Node:
	var client := Client.new()
	t.root.add_child(client)
	var events: Array = []
	var answers: Array = []
	_events[client] = events
	_answers[client] = answers
	_replies[client] = 0
	_shots[client] = 0
	client.snapshot_received.connect(func(_snap: Dictionary) -> void:
		if _shots.has(client): # the last ones come while the scene is being taken down
			_shots[client] += 1)
	client.event_received.connect(func(event: Dictionary) -> void: events.append(event))
	client.command_answered.connect(func(ok: bool, reason: String) -> void:
		_replies[client] = _replies.get(client, 0) + 1
		if not ok:
			answers.append(reason))
	client.failed.connect(func(reason: String) -> void: _failures[client] = reason)
	client.start("127.0.0.1", port, code, cls, hero_name, null, resume)
	await _until(func() -> bool: return (client.seat != -1 and not client.snap.is_empty()) or _failures.has(client))
	return client


func _close(clients: Array) -> void:
	for client: Node in clients:
		client.queue_free()
	server.queue_free()
	_events.clear()
	_answers.clear()
	_replies.clear()
	_shots.clear()
	_failures.clear()
	await _wait(0.1)


## Returns when the server has answered and everybody has seen what came of it: a busy
## machine may need longer than usual, and a snapshot already on its way is an old one.
func _send(client: Node, kind: String, data: Dictionary = {}) -> void:
	var had: int = _replies[client]
	client.send_command(kind, data)
	await _wait(0.15)
	await _until(func() -> bool: return _replies[client] > had, 1.5)
	var seen := _shots.duplicate()
	await _until(func() -> bool: return seen.keys().all(func(other: Variant) -> bool:
		return not is_instance_valid(other) or _failures.has(other) or other.seat == -1 or other.snap.is_empty() or _shots[other] >= seen[other] + 2), 0.6)


func _seen(client: Node, kind: String) -> Array:
	return _events[client].filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _person(client: Node, seat: int) -> Dictionary:
	for person: Dictionary in client.snap.get("roster", []):
		if person["seat"] == seat:
			return person
	return {}


func _body(client: Node, id: int) -> Dictionary:
	for state: Dictionary in client.snap.get("actors", []):
		if state["id"] == id:
			return state
	return {}


func _lobby_and_return() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var heroes: Array = []
	for i in 5:
		heroes.append(await _join("hero-code", "wizard" if i == 1 else "fighter", "Герой%d" % (i + 1)))
	t.check(gm.seat == 0 and heroes.map(func(c: Node) -> int: return c.seat) == [1, 2, 3, 4, 5], "master and five heroes are seated")
	var sixth: Node = await _join("hero-code")
	t.check(str(_failures.get(sixth, "")).contains("заняты"), "a sixth hero does not fit")
	var second: Node = await _join("master-code")
	t.check(str(_failures.get(second, "")).contains("Мастер уже"), "a second master does not fit")
	await _send(heroes[0], "ready", {"value": true})
	t.check(_person(gm, 1).get("ready", false) and not _person(gm, 2).get("ready", true), "lobby shows readiness")
	t.check(_person(gm, 2).get("cls") == "wizard" and _person(gm, 2).get("name") == "Герой2" and _person(gm, 2).has("ping"), "lobby shows class, name and ping")
	await _send(heroes[0], "start")
	t.check(_answers[heroes[0]].has("Это решает мастер") and server.sim.phase == "lobby", "a hero cannot start the scene")
	await _send(gm, "start")
	t.check(server.sim.phase == "running", "one button starts the scene")

	var wizard: Node = heroes[1]
	var actor: Node = server.sim.actors[2]
	server.sim.hurt(actor, 9, false)
	var place: Vector3 = actor.position
	var key: String = wizard.resume_key
	await _send(wizard, "attack", {"rope": false, "aim": Vector3(0, 1, 0)})
	var casts := _seen(gm, "bolt").size()
	var old_packet: Dictionary = wizard._last_message
	wizard.leave()
	await _until(func() -> bool: return not _person(gm, 2).get("connected", true))
	t.check(server.sim.actors.has(2) and server.sim.actors[2].hp == 23, "the body stays in the world, not healed")
	t.check(int(_person(gm, 2).get("left", 0)) > 80, "the seat is held for 90 real seconds")

	var stranger: Node = await _join("hero-code", "wizard")
	t.check(str(_failures.get(stranger, "")).contains("заняты"), "a reserved seat is not handed out")
	var back: Node = await _join("", "fighter", "", key)
	t.check(back.seat == 2 and back.hero_class == "wizard", "the return key restores the same hero")
	t.check(server.sim.actors[2] == actor and actor.hp == 23 and actor.position.distance_to(place) < 0.05, "same body, same wounds, same place")
	t.check(back.resume_key != key, "a return key is used once")
	var imitator: Node = await _join("", "wizard", "", key)
	t.check(imitator.seat == -1, "the old key is dead")
	back._net.send(back._peer, old_packet) # a packet sent before the drop arrives late
	await _wait(0.3)
	t.check(_seen(gm, "bolt").size() == casts, "an old command is not executed again")
	await _wait(1.6)
	await _send(back, "attack", {"rope": false, "aim": Vector3(0, 1, 0)})
	t.check(_seen(gm, "bolt").size() == casts + 1, "new commands work after the return")

	# A crashed game returns before the server has noticed; a second window does not steal a seat.
	var third: Node = heroes[2]
	var third_key: String = third.resume_key
	var twin: Node = await _join("hero-code", "fighter", "", third_key)
	t.check(twin.seat != 3 and _person(gm, 3).get("connected", false), "a live seat is not taken over by a copy of its key")
	third.set_process(false) # no packets, no disconnect: what a frozen or unplugged game looks like
	await _wait(2.3)
	var revived: Node = await _join("hero-code", "fighter", "", third_key)
	t.check(revived.seat == 3 and server.sim.actors.size() == 6, "a silent connection gives the seat back to the key holder")

	# The master drops during the fight: the AI keeps the body, the world stops.
	await _send(gm, "take")
	gm.leave()
	await _until(func() -> bool: return server.sim.paused)
	t.check(server.sim.paused and server.sim.gm_body == 0, "without the master the scene pauses, the guard returns to the AI")
	var tick: int = server.sim.tick
	var gm_again: Node = await _join("master-code")
	t.check(gm_again.seat == 0 and server.sim.paused and server.sim.tick == tick, "the returning master decides when to continue")
	await _send(gm_again, "pause")
	t.check(not server.sim.paused, "the master resumes")

	# After the reservation lapses a newcomer of the same class takes the wounded body.
	server.reserve_seconds = 0.4
	back.leave()
	await _wait(0.9)
	var newcomer: Node = await _join("hero-code", "wizard", "Новый")
	t.check(newcomer.seat == 2 and server.sim.actors[2].hp == 23, "an abandoned body keeps its wounds")

	var wrong: Node = null
	for i in 5:
		wrong = await _join("guess-%d" % i)
	wrong = await _join("guess-again")
	t.check(str(_failures.get(wrong, "")).contains("Слишком много"), "guessing codes is throttled")
	var raw := preload("res://net/transport.gd").new()
	var peer: ENetPacketPeer = raw.connect_to("127.0.0.1", port)
	var replies: Array = []
	await _until(func() -> bool:
		for entry: Array in raw.poll():
			if entry[0] == "connect":
				raw.send(peer, {"t": "hello", "version": "0.0", "token": "hero-code"})
			elif entry[0] == "data":
				replies.append(entry[2])
		return not replies.is_empty())
	t.check(not replies.is_empty() and str(replies[0].get("reason", "")).contains("Разные версии"), "another version is told why")
	raw.close()
	await _close([gm, gm_again, sixth, second, twin, revived, stranger, imitator, newcomer, wrong, back] + heroes)


## Two hands at one ring, a gift to a friend whose line has dropped, the same packet six
## times, and a loaded game: every thing is in exactly one place, the same it was.
func _one_ring() -> void:
	_start()
	server.save_dir = OS.get_cache_dir().path_join("thirdbell-things-%d" % port)
	DirAccess.make_dir_recursive_absolute(server.save_dir)
	var gm: Node = await _join("master-code")
	var first: Node = await _join("hero-code", "fighter", "Аня")
	var second: Node = await _join("hero-code", "rogue", "Лев")
	await _send(gm, "start")
	var sim: Node = server.sim
	sim.brains.clear()
	sim.things.clear()
	sim.actors[1].position = Vector3(-8, 0, 0)
	sim.actors[2].position = Vector3(-8, 0, 1.2)
	for round in 6:
		var ring := Gear.add(sim, "ring_evasion", 0, Vector3(-8, 0, 0.6))
		ring["left"] = 2
		sim.actors[1].attack_ready_at = 0
		sim.actors[2].attack_ready_at = 0
		for client: Node in ([first, second] if round % 2 == 0 else [second, first]):
			client.send_command("item", {"do": "take", "id": ring["id"]})
			client.repeat_last_command()
		await _until(func() -> bool: return first.snap.get("ground", [0]).is_empty() and first.snap["bag"].size() + second.snap["bag"].size() == round + 1)
		var late: Node = second if ring["owner"] == 1 else first
		await _until(func() -> bool: return not _answers[late].is_empty())
		await _wait(0.1)
		t.check(_answers[first if late == second else second].is_empty() and _answers[late].all(func(text: String) -> bool: return text == "Это уже подняли"), "only the late hand is refused: %s %s" % [_answers[first], _answers[second]])
		_answers[late].clear()
		t.check(Gear.of(sim, 1).size() + Gear.of(sim, 2).size() == round + 1 and _seen(gm, "took").size() == round + 1, "race %d: one ring, one owner" % (round + 1))
	t.check(first.snap["bag"] == Gear.bag(sim, 1) and second.snap["bag"] == Gear.bag(sim, 2) and not first.snap.has("gm") and gm.snap["gm"]["bags"].size() == 2, "each sees the own bag, the master sees both")
	sim.things.clear()
	var acid := Gear.add(sim, "acid", 1, Vector3.ZERO, 5)
	var pearl := Gear.add(sim, "ring_evasion", 1)
	pearl["left"] = 1
	first.send_command("item", {"do": "give", "id": acid["id"], "to": 2, "n": 1})
	for i in 5:
		first.repeat_last_command()
	await _until(func() -> bool: return second.snap["bag"].size() == 1)
	await _wait(0.3)
	t.check(acid["n"] == 4 and Gear.of(sim, 2).size() == 1 and Gear.of(sim, 2)[0]["n"] == 1, "six copies of a packet hand over one flask")
	await _send(second, "item", {"do": "give", "id": pearl["id"], "to": 2, "n": 1})
	t.check(pearl["owner"] == 1, "nobody helps himself to a friend's bag")
	# The friend's line drops, the body stands: what was agreed on still changes hands.
	var key: String = second.resume_key
	second.leave()
	await _until(func() -> bool: return not _person(gm, 2).get("connected", true))
	await _send(first, "item", {"do": "give", "id": pearl["id"], "to": 2, "n": 1})
	t.check(pearl["owner"] == 2 and Gear.of(sim, 1).size() == 1, "given to a body whose player is away")
	var back: Node = await _join("", "rogue", "", key)
	t.check(back.seat == 2 and back.snap["bag"].size() == 2 and back.snap["bag"].any(func(thing: Dictionary) -> bool: return thing["id"] == pearl["id"] and thing["left"] == 1), "the returning friend has it, spent as it was: %s" % [back.snap["bag"]])
	# The giver vanishes together with the packet: it was either given or not.
	first.send_command("item", {"do": "give", "id": acid["id"], "to": 2, "n": 4})
	first.leave()
	await _wait(0.4)
	var flasks := func() -> int: return Gear.of(sim, 1).reduce(func(sum: int, thing: Dictionary) -> int: return sum + (thing["n"] if thing["kind"] == "acid" else 0), 0) + Gear.of(sim, 2).reduce(func(sum: int, thing: Dictionary) -> int: return sum + (thing["n"] if thing["kind"] == "acid" else 0), 0)
	t.check(flasks.call() == 5, "no flask is lost or doubled with the connection: %d" % flasks.call())
	# Saved, spent, loaded: what was spent is there again, once.
	await _send(back, "item", {"do": "drop", "id": pearl["id"], "n": 1})
	await _until(func() -> bool: return back.snap["ground"].size() == 1)
	var kept: Array = sim.things.values().map(func(thing: Dictionary) -> Array: return [thing["id"], thing["kind"], thing["n"], thing["left"], thing["owner"]])
	t.check(server.save_game("manual") == "", "saved with a thing on the ground")
	sim.actors[2].attack_ready_at = 0
	await _send(back, "item", {"do": "take", "id": pearl["id"]})
	t.check(server.load_game("manual") == "", "loaded")
	sim.brains.clear()
	t.check(sim.things.values().map(func(thing: Dictionary) -> Array: return [thing["id"], thing["kind"], thing["n"], thing["left"], thing["owner"]]) == kept, "every thing is where it was saved")
	var fresh := Gear.add(sim, "acid", 0, Vector3(-8, 0, 0.6))
	t.check(not kept.any(func(entry: Array) -> bool: return entry[0] == fresh["id"]), "a new one gets a number of its own")
	await _until(func() -> bool: return back.snap.get("ground", []).size() == 2)
	t.check(back.snap["ground"].size() == 2, "and the player sees both on the ground")
	await _close([gm, first, second, back])


## The master's first card in the wanted state. The snapshot that carries it may be
## late on a busy machine, so wait for it instead of counting on a fixed pause.
## The master's newest card. An older one may still lie in a late snapshot: name it in after.
func _card(gm: Node, state: String = "open", after := 0) -> Dictionary:
	var there := func() -> bool:
		var cards: Array = gm.snap.get("proposals", [])
		return not cards.is_empty() and cards[0]["state"] == state and cards[0]["id"] > after
	if not await _until(there):
		t.check(false, "the master got no %s proposal" % state)
		return {"id": -1, "state": "", "face": 0, "bonus": 0, "success": false, "text": ""}
	return gm.snap["proposals"][0]


## A bard's die through real sockets: however many times the packet comes, one die is
## spent and one is given; a late copy does not bring a used die back.
func _one_die() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var bard: Node = await _join("hero-code", "bard", "Лада")
	var other: Node = await _join("hero-code", "bard", "Марк")
	var fighter: Node = await _join("hero-code", "fighter", "Борис")
	await _send(gm, "start")
	server.sim.brains.clear()
	var bodies: Dictionary = server.sim.actors
	for seat: int in [bard.seat, other.seat, fighter.seat]:
		bodies[seat].position = Vector3(-6.0 + seat * 1.5, 0, 6)
	var order := {"n": 1, "alt": false, "target": fighter.seat, "aim": Vector3.ZERO}
	bard.send_command("skill", order)
	for i in 5:
		bard.repeat_last_command()
	t.check(await _until(func() -> bool: return _seen(fighter, "bardic").size() == 1 and _body(fighter, fighter.seat).get("bardic", 0) > 0), "the holder sees his die")
	await _wait(0.3)
	t.check(bodies[bard.seat].verses == Stocks.full("bard", "verses") - 1 and _seen(bard, "bardic").size() == 1 and _answers[bard].is_empty(), "six copies of one command spend one die and say nothing odd")
	# Another bard cannot put a second die into the same hands, and loses nothing.
	await _send(other, "skill", order)
	t.check(bodies[other.seat].verses == Stocks.full("bard", "verses") and _answers[other] == ["У героя уже есть кость вдохновения"], "a second die waits for the first: %s" % [_answers[other]])
	# The die is used; the old packet comes once more, then the last die goes.
	bodies[fighter.seat].bardic_until = 0
	bard.repeat_last_command()
	await _wait(0.3)
	t.check(bodies[fighter.seat].bardic_until == 0 and bodies[bard.seat].verses == Stocks.full("bard", "verses") - 1, "a stray copy does not bring the die back")
	bodies[bard.seat].verses = 1
	bodies[bard.seat].bonus_ready_at = 0
	bard.send_command("skill", order)
	bard.repeat_last_command()
	await _wait(0.3)
	t.check(bodies[bard.seat].verses == 0 and _seen(bard, "bardic").size() == 2 and bodies[fighter.seat].bardic_until > 0, "the last die is one die")
	bodies[bard.seat].bonus_ready_at = 0
	await _send(bard, "skill", {"n": 1, "alt": false, "target": other.seat, "aim": Vector3.ZERO})
	t.check(bodies[bard.seat].verses == 0 and bodies[other.seat].bardic_until == 0 and str(_answers[bard]).contains("Shift"), "none is left, and the player is told how to get one: %s" % [_answers[bard]])
	# The holder drops out and comes back with the die in his hand.
	var key: String = fighter.resume_key
	fighter.leave()
	await _wait(0.3)
	var back: Node = await _join("", "fighter", "Борис", key)
	t.check(back.seat == fighter.seat and _body(back, back.seat).get("bardic", 0) > 0, "a returning holder still has the die")
	await _close([gm, bard, other, fighter, back])


## Another body through real sockets: one use for however many packets, the same beast for
## everybody, and it waits for a druid who lost the connection.
func _one_shape() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var druid: Node = await _join("hero-code", "druid", "Веда")
	var friend: Node = await _join("hero-code", "fighter", "Борис")
	await _send(gm, "start")
	server.sim.brains.clear()
	var body: Node = server.sim.actors[druid.seat]
	body.position = Vector3(-4, 0, 6)
	druid.send_command("skill", {"n": 1, "alt": false, "target": 0, "aim": Vector3.ZERO})
	for i in 5:
		druid.repeat_last_command()
	t.check(await _until(func() -> bool: return _body(friend, druid.seat).get("form", "") == "wolf" and _body(gm, druid.seat).get("form", "") == "wolf"), "the wolf is seen by the friend and by the master")
	await _wait(0.3)
	t.check(body.shapes == Stocks.full("druid", "shapes") - 1 and _seen(druid, "wild_shape").size() == 1 and _answers[druid].is_empty(), "six copies of one command spend one shape")
	body.bonus_ready_at = 0
	druid.repeat_last_command()
	await _wait(0.3)
	t.check(body.form == "wolf", "a stray copy does not turn the wolf back")
	await _send(druid, "skill", {"n": 3, "alt": false, "target": 100, "aim": server.sim.actors[100].position})
	t.check(str(_answers[druid]).contains("не колдуют") and body.slots == Array(Stocks.SLOTS), "a wolf casts nothing, whatever the packet says: %s" % [_answers[druid]])
	await _send(druid, "use")
	var key: String = druid.resume_key
	druid.leave()
	await _wait(0.3)
	t.check(body.form == "wolf" and body.in_fight(), "the wolf stays in the yard without its player")
	var back: Node = await _join("", "druid", "Веда", key)
	t.check(back.seat == druid.seat and _body(back, back.seat).get("form", "") == "wolf", "and is there when the player comes back")
	body.bonus_ready_at = 0
	await _send(back, "skill", {"n": 1, "alt": false, "target": 0, "aim": Vector3.ZERO})
	t.check(body.form == "" and body.shapes == Stocks.full("druid", "shapes") - 1, "who can stand up again")
	await _close([gm, druid, friend, back])


## One focus point and one flurry, however many times the packet arrives; the player who
## drops out in the middle of it finds the same body and the same count.
func _one_flurry() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var monk: Node = await _join("hero-code", "monk", "Тисс")
	var friend: Node = await _join("hero-code", "fighter", "Борис")
	await _send(gm, "start")
	server.sim.brains.clear()
	server.sim.guard_attacks = false
	var body: Node = server.sim.actors[monk.seat]
	var guard: Node = server.sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	guard.wish = Vector3.ZERO # its mind was taken away in mid-step; walking off would earn it a kick
	body.position = Vector3(-4, 0, 6)
	guard.position = Vector3(-2.8, 0, 6)
	await _wait(0.2)
	var order := {"n": 1, "alt": false, "target": 100, "aim": Vector3.ZERO}
	var blows := func(who: Node) -> Array: return _seen(who, "attack").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == monk.seat)
	monk.send_command("skill", order)
	for i in 5:
		monk.repeat_last_command()
	t.check(await _until(func() -> bool: return blows.call(friend).size() == 2), "the friend sees both blows")
	await _wait(0.4)
	t.check(body.poise == Stocks.full("monk", "poise") - 1 and _seen(monk, "flurry").size() == 1 and blows.call(monk).size() == 2 and _answers[monk].is_empty(), "six copies of one command are one flurry for one point")
	body.bonus_ready_at = 0
	monk.repeat_last_command()
	await _wait(0.4)
	t.check(body.poise == Stocks.full("monk", "poise") - 1 and blows.call(monk).size() == 2, "a stray copy does not start another")
	t.check(_body(friend, monk.seat).get("poise", -1) == Stocks.full("monk", "poise") - 1 and _body(gm, monk.seat).get("combo", -1) == body.combo, "everyone sees the same count")
	await _send(monk, "skill", {"n": 3, "alt": false, "target": 100, "aim": Vector3.ZERO})
	var key: String = monk.resume_key
	monk.leave()
	await _wait(0.3)
	var back: Node = await _join("", "monk", "Тисс", key)
	var mine := _body(back, back.seat)
	t.check(back.seat == monk.seat and mine.get("poise", -1) == Stocks.full("monk", "poise") - 1 and mine.get("stunning", false), "a returning monk has the same focus and the blow still ready")
	await _close([gm, monk, friend, back])


## A spoken smite, held and paid for once: a miss is free, copies of the command and of the
## blow spend nothing more, and the player who drops out finds it as it was left.
func _one_smite() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var paladin: Node = await _join("hero-code", "paladin", "Вера")
	var friend: Node = await _join("hero-code", "wizard", "Аня")
	await _send(gm, "start")
	server.sim.brains.clear()
	server.sim.guard_attacks = false
	var body: Node = server.sim.actors[paladin.seat]
	var guard: Node = server.sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	guard.wish = Vector3.ZERO
	body.position = Vector3(-4, 0, 6)
	guard.position = Vector3(-2.8, 0, 6)
	body.face_towards(guard.position)
	server.sim.actors[friend.seat].position = Vector3(-4, 0, 7.5)
	await _wait(0.2)
	var blows := func(who: Node) -> Array: return _seen(who, "attack").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == paladin.seat)
	await _send(friend, "smite", {"kind": "divine"})
	t.check(not server.sim.actors[friend.seat].smiting and _answers[friend].has("Умение паладина"), "a wizard holds no smite")
	await _send(paladin, "smite", {"kind": "holy"})
	t.check(not body.smiting and _answers[paladin].has("Такой кары нет"), "nor is there one nobody has heard of")
	await _send(paladin, "smite", {"kind": "searing"})
	t.check(body.smiting and _body(paladin, paladin.seat).get("smite", "") == "searing" and body.slots == Stocks.HALF_SLOTS, "a spoken smite is held for nothing")
	var strike := {"target": 100, "rope": false, "brace": "", "aim": Vector3.ZERO}
	server.sim.dice.script_faces([2])
	await _send(paladin, "attack", strike)
	await _until(func() -> bool: return blows.call(friend).size() == 1)
	t.check(body.smiting and body.slots == Stocks.HALF_SLOTS and not blows.call(friend)[0]["data"].has("smite"), "a miss spends nothing")
	body.attack_ready_at = 0
	server.sim.dice.script_faces([15, 4, 3])
	paladin.send_command("attack", strike)
	for i in 5:
		paladin.repeat_last_command()
	await _until(func() -> bool: return blows.call(friend).size() == 2)
	await _wait(0.4)
	var story: Dictionary = blows.call(friend)[1]["data"]
	t.check(blows.call(paladin).size() == 2 and body.slots == [3, 2, 0] and not body.smiting, "six copies of the blow are one smite for one slot")
	t.check(story.get("smite", {}).get("kind", "") == "searing" and story["damage"] == 11 and _body(friend, 100).get("searing", false), "the friend sees 4+4 and 3 of fire, and the guard burning: %s" % [story])
	t.check(_body(friend, friend.seat).get("aura", 0) == C.AURA_BONUS and _body(gm, 100).get("aura", -1) == 0, "the aura is on the friend's screen, and never on a foe")
	await _send(paladin, "smite", {"kind": "shining"})
	body.lay = 12
	var key: String = paladin.resume_key
	paladin.leave()
	await _wait(0.3)
	t.check(_body(friend, friend.seat).get("aura", 0) == C.AURA_BONUS, "the aura does not depend on the player's connection")
	var back: Node = await _join("", "paladin", "Вера", key)
	var mine := _body(back, back.seat)
	t.check(back.seat == paladin.seat and mine.get("smite", "") == "shining" and mine.get("smiting", false) and mine.get("lay", 0) == 12 and mine.get("slots", []) == [3, 2, 0], "a returning paladin has the same smite, hands and slots")
	await _close([gm, paladin, friend, back])


## One mark, one arrow and one hound through a real connection: copies of a command spend
## nothing more, the friend sees the same hunt, and a hunter who drops out comes back to it.
func _one_hunt() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var ranger: Node = await _join("hero-code", "ranger", "Мирон")
	var friend: Node = await _join("hero-code", "wizard", "Аня")
	await _send(gm, "start")
	server.sim.brains.clear()
	server.sim.guard_attacks = false
	var body: Node = server.sim.actors[ranger.seat]
	var guard: Node = server.sim.actors[100]
	var dog: Node = server.sim.actors[C.HOUND_ID + ranger.seat]
	guard.max_hp = 9999
	guard.hp = 9999
	guard.wish = Vector3.ZERO
	body.position = Vector3(-6, 0, 6)
	body.prey_at = 99999 # the hunter's other die stays out of the sums
	guard.position = Vector3(2, 0, 6)
	body.face_towards(guard.position)
	server.sim.actors[friend.seat].position = Vector3(-6, 0, 8)
	await _wait(0.2)
	t.check(_body(friend, dog.id).get("kind", "") == "hound" and _body(friend, dog.id).get("owner", 0) == ranger.seat, "the friend sees the hound and whose it is")
	await _send(friend, "pet", {"spell": "hound", "order": "attack", "target": 100})
	t.check(dog.order == "heel" and not _answers[friend].is_empty(), "nobody else commands it: %s" % [_answers[friend]])
	await _send(ranger, "pet", {"spell": "hound", "order": "dance", "target": 0})
	t.check(dog.order == "heel" and _answers[ranger].has("Такого приказа нет"), "nor does it know every word")
	var hunt := {"n": 1, "alt": false, "target": 100, "aim": Vector3.ZERO}
	ranger.send_command("skill", hunt)
	for i in 5:
		ranger.repeat_last_command()
	await _until(func() -> bool: return _seen(friend, "mark").size() == 1)
	await _wait(0.4)
	t.check(body.marks == Stocks.full("ranger", "marks") - 1 and _seen(friend, "mark").size() == 1 and _body(friend, 100).get("marked", []) == [ranger.seat], "six copies of the command are one mark, and the friend sees whose")
	body.attack_ready_at = 0
	var arrows: int = body.arrows
	server.sim.dice._queue.clear()
	server.sim.dice.script_faces([15, 6, 5])
	ranger.send_command("attack", {"target": 100, "rope": false, "brace": "", "aim": Vector3.ZERO})
	for i in 5:
		ranger.repeat_last_command()
	var blows := func(who: Node) -> Array: return _seen(who, "attack").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == ranger.seat)
	await _until(func() -> bool: return blows.call(friend).size() == 1)
	await _wait(0.4)
	var story: Dictionary = blows.call(friend)[0]["data"]
	t.check(body.arrows == arrows - 1 and blows.call(friend).size() == 1 and _seen(friend, "shot").size() == 1, "one arrow leaves the string")
	t.check(story["damage"] == 15 and story.get("mark", []) == [5] and _body(friend, 100).get("lamed", 0) > server.sim.tick, "6+4 and 5 for the mark, and the guard limps: %s" % [story])
	body.bonus_ready_at = 0
	await _send(ranger, "pet", {"spell": "hound", "order": "attack", "target": 100})
	t.check(dog.order == "attack" and _body(friend, dog.id).get("order", "") == "attack", "the friend sees it sent")
	await _send(ranger, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO})
	dog.hp = 2
	var key: String = ranger.resume_key
	ranger.leave()
	await _wait(0.3)
	t.check(_body(friend, dog.id).get("hp", 0) == 2, "the hound stays with the body of its owner")
	var back: Node = await _join("", "ranger", "Мирон", key)
	var mine := _body(back, back.seat)
	t.check(back.seat == ranger.seat and mine.get("marks", -1) == Stocks.full("ranger", "marks") - 1 and mine.get("snaring", false) and mine.get("arrows", 0) == arrows - 1 and _body(back, 100).get("marked", []) == [back.seat]
		and _body(back, dog.id).get("order", "") == "attack" and _body(back, dog.id).get("hp", 0) == 2, "a returning ranger finds the mark, the vines, the arrows and the hound as they were")
	await _close([gm, ranger, friend, back])


## A sorcerer through a real connection: a copied command changes one spell, not two, the
## friend sees the same element, and points, options and the lent breath survive a return.
func _one_surge() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var caster: Node = await _join("hero-code", "sorcerer", "Мирон")
	var friend: Node = await _join("hero-code", "fighter", "Аня")
	await _send(gm, "start")
	server.sim.brains.clear()
	server.sim.guard_attacks = false
	var body: Node = server.sim.actors[caster.seat]
	var mate: Node = server.sim.actors[friend.seat]
	var guard: Node = server.sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	guard.wish = Vector3.ZERO
	body.position = Vector3(-6, 0, 6)
	guard.position = Vector3(3, 0, 6)
	mate.position = Vector3(1.5, 0, 7)
	mate.face_towards(guard.position)
	await _wait(0.2)
	await _send(friend, "font", {"circle": 1, "undo": false})
	await _send(friend, "learn", {"craft": "subtle"})
	t.check(mate.points == 0 and mate.known.is_empty() and _answers[friend].size() == 2, "another class has no such magic: %s" % [_answers[friend]])
	await _send(caster, "font", {"circle": 9, "undo": true})
	await _send(caster, "learn", {"craft": "wish"})
	t.check(body.points == Stocks.full("sorcerer", "points") and body.known == ["careful", "quickened"], "unknown circles and options are refused: %s" % [_answers[caster]])
	await _send(caster, "skill", {"n": 1, "alt": true, "target": 0, "aim": Vector3.ZERO})
	await _until(func() -> bool: return _body(friend, body.id).get("sorcery", {}).get("element", "") == body.element)
	t.check(body.element == "cold" and _body(friend, body.id)["sorcery"]["element"] == "cold", "the friend sees the element in the hands change")
	await _send(caster, "skill", {"n": 4, "alt": false, "target": 0, "aim": Vector3.ZERO})
	t.check(body.craft == ["careful"] and body.points == Stocks.full("sorcerer", "points"), "a readied option costs nothing yet")
	var health: int = mate.hp
	caster.send_command("skill", {"n": 3, "alt": false, "target": 0, "aim": Vector3(3, 0.5, 6)})
	for i in 5:
		caster.repeat_last_command()
	await _until(func() -> bool: return _seen(friend, "blast").size() == 1)
	await _wait(0.4)
	t.check(body.points == Stocks.full("sorcerer", "points") - 1 and body.slots[2] == 1 and _seen(friend, "fireball").size() == 1 and _seen(friend, "craft").size() == 1, "six copies are one ball, one slot and one point")
	t.check(mate.hp == health and guard.hp < 9999 and (_seen(friend, "blast")[0]["data"]["victims"] as Array).any(func(victim: Dictionary) -> bool: return victim["actor"] == mate.id and victim.get("spared", false)), "the friend stands in the fire unhurt and is told so")
	body.attack_ready_at = 0
	body.bonus_ready_at = 0
	body.slot_lock_until = 0
	body.position = Vector3(0.4, 0, 7)
	await _wait(0.2)
	await _send(caster, "skill", {"n": 2, "alt": false, "target": mate.id, "aim": mate.position})
	await _until(func() -> bool: return _body(friend, mate.id).get("breath", "") == "cold")
	t.check(_body(friend, mate.id).get("breath", "") == "cold", "the friend carries the breath and knows of what")
	mate.attack_ready_at = 0
	var before: int = guard.hp
	friend.send_command("use", {})
	for i in 5:
		friend.repeat_last_command()
	await _until(func() -> bool: return _seen(caster, "exhale").size() == 1)
	await _wait(0.4)
	t.check(_seen(caster, "exhale").size() == 1 and guard.hp < before, "and breathes it out once with E")
	var key: String = caster.resume_key
	caster.leave()
	await _wait(0.3)
	var back: Node = await _join("", "sorcerer", "Мирон", key)
	var mine: Dictionary = _body(back, back.seat).get("sorcery", {})
	t.check(back.seat == caster.seat and mine.get("points", -1) == body.points and mine.get("element", "") == "cold" and mine.get("known", []) == ["careful", "quickened"] and mine.get("crafted", false)
		and _body(back, back.seat).get("conc", "") == "breath" and _body(back, mate.id).get("breath", "") == "cold", "a returning sorcerer finds points, element, options and the lent breath")
	await _close([gm, caster, friend, back])


## A warlock through a real connection: a copied press is one volley, the second beam goes
## where the second press says, the friend sees the curse and the darkness, and the pact
## survives a return.
func _one_pact() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var caster: Node = await _join("hero-code", "warlock", "Влас")
	var friend: Node = await _join("hero-code", "fighter", "Аня")
	await _send(gm, "start")
	server.sim.brains.clear()
	server.sim.guard_attacks = false
	var body: Node = server.sim.actors[caster.seat]
	var mate: Node = server.sim.actors[friend.seat]
	var guard: Node = server.sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	guard.wish = Vector3.ZERO
	body.position = Vector3(-6, 0, 6)
	guard.position = Vector3(3, 0, 6)
	mate.position = Vector3(-4, 0, 9)
	await _wait(0.2)
	await _send(friend, "gift", {"id": "rite"})
	await _send(friend, "way", {"id": "blade"})
	await _send(caster, "way", {"id": "mock"})
	await _send(caster, "way", {"id": "sceptre"})
	await _send(caster, "gift", {"id": "tome"})
	t.check(_answers[friend].size() == 2 and _answers[caster].size() == 3 and body.weapon == "beam" and mate.weapon != "blade", "another class has no pact, and a pact gives only its own: %s %s" % [_answers[friend], _answers[caster]])
	await _send(caster, "gift", {"id": "repelling"})
	caster.send_command("attack", {"target": 100, "rope": false, "brace": "", "aim": guard.eye()})
	for i in 5:
		caster.repeat_last_command()
	await _until(func() -> bool: return _seen(friend, "ray").size() == 2)
	await _wait(0.6)
	t.check(_seen(friend, "ray").size() == 2 and _seen(friend, "repel").is_empty(), "six copies are one volley of two beams that do not push: %d" % _seen(friend, "ray").size())
	body.attack_ready_at = 0
	await _send(caster, "skill", {"n": 1, "alt": true, "target": 0, "aim": Vector3.ZERO})
	await _send(caster, "skill", {"n": 1, "alt": false, "target": 100, "aim": guard.eye()})
	await _until(func() -> bool: return caster.seat in _body(friend, 100).get("cursed", []))
	t.check(caster.seat in _body(friend, 100).get("cursed", []) and body.slots[2] == 1 and _seen(friend, "hex")[0]["data"]["ability"] == body.hexing, "the friend sees whose curse it is, and it cost one slot")
	body.attack_ready_at = 0
	body.bonus_ready_at = 0
	body.slot_lock_until = 0
	caster.send_command("skill", {"n": 2, "alt": false, "target": 100, "aim": guard.eye()})
	for i in 5:
		caster.repeat_last_command()
	await _until(func() -> bool: return _body(friend, 100).get("cursed", []).is_empty())
	await _wait(0.3)
	var balls: Array = friend.snap["mission"]["hazards"].filter(func(hazard: Dictionary) -> bool: return hazard["kind"] == "gloom")
	t.check(balls.size() == 1 and body.slots[2] == 0 and _body(friend, 100).get("cursed", []).is_empty() and _seen(friend, "darkness").size() == 1, "one darkness, one slot, and the curse is let go for it")
	body.attack_ready_at = 0
	await _send(caster, "gift", {"id": "rite"})
	await _until(func() -> bool: return _body(friend, body.id).get("pact", {}).get("rite", 0) > 0)
	t.check(_body(friend, body.id)["pact"]["rite"] > 0, "the friend sees the rite begin")
	var key: String = caster.resume_key
	caster.leave()
	await _wait(0.3)
	var back: Node = await _join("", "warlock", "Влас", key)
	var mine: Dictionary = _body(back, back.seat)
	t.check(back.seat == caster.seat and mine.get("slots", []) == [0, 0, 0] and mine.get("conc", "") == "darkness" and mine["pact"]["gifts"] == body.gifts and mine["pact"]["hexing"] == body.hexing and not mine["pact"]["repel"]
		and mine["pact"]["rite"] > 0, "a returning warlock finds spent slots, the darkness, the rite and every choice: %s" % [mine.get("pact", {})])
	await _close([gm, caster, friend, back])


func _proposals() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var fighter: Node = await _join("hero-code", "fighter", "Борис")
	var wizard: Node = await _join("hero-code", "wizard", "Аня")
	await _send(gm, "start")
	await _send(wizard, "propose", {"about": "rope", "text": "Ослаблю узел\tмагией\n"})
	var first: Dictionary = await _card(gm)
	t.check(gm.snap["proposals"].size() == 1 and first["text"] == "Ослаблю узелмагией", "the master sees the cleaned proposal")
	t.check(wizard.snap["mine"]["state"] == "open" and not fighter.snap.has("mine") and _seen(fighter, "proposal").is_empty(), "other heroes do not see it")
	await _send(wizard, "propose", {"about": "rope", "text": "и ещё"})
	t.check(_answers[wizard].size() == 1, "one open proposal per hero")
	var pid: int = first["id"]
	await _send(fighter, "check", {"pid": pid, "skill": "arcana", "dc": 5, "mode": 0, "hidden": false, "win": "none", "lose": "none", "note": ""})
	t.check(_answers[fighter].has("Это решает мастер"), "a hero cannot rule on a proposal")

	var order := {"pid": pid, "skill": "arcana", "dc": 14, "mode": 0, "hidden": true, "win": "release_cargo", "lose": "damage_hero", "note": "Узел поддаётся"}
	await _send(gm, "pause")
	server.sim.dice.script_faces([8])
	await _send(gm, "check", order)
	var rolled: Dictionary = await _card(gm, "rolled")
	t.check(rolled["state"] == "rolled" and rolled["face"] == 8 and rolled["bonus"] == 10 and rolled["success"], "8+10 against DC 14, rolled on pause")
	await _send(gm, "check", order)
	t.check(_answers[gm].has("Бросок уже сделан") and gm.snap["proposals"][0]["face"] == 8, "a double click does not reroll")
	t.check(_seen(wizard, "proposal_roll").is_empty() and _seen(fighter, "proposal_roll").is_empty() and _seen(gm, "proposal_roll").size() == 1, "a hidden roll never leaves the server")
	t.check(wizard.snap["mine"]["state"] == "open", "the player only knows the master is deciding")
	await _send(gm, "apply", {"pid": pid})
	await _wait(1.3)
	t.check(server.sim.cargo == "intact", "no physical consequences during pause")
	var had: int = _replies[gm]
	gm.send_command("pause", {}) # looked at the moment it goes on: _send would wait for a quarter of the warning
	await _until(func() -> bool: return server.sim.cargo != "intact", 1.5)
	t.check(server.sim.cargo_hit_at - server.sim.tick > C.CARGO_FALL_TICKS - 8, "the full warning follows the resume")
	await _until(func() -> bool: return _replies[gm] > had, 1.5)
	await _until(func() -> bool: return _seen(wizard, "proposal_done").size() == 1)
	t.check(_seen(wizard, "proposal_done")[0]["data"]["verdict"] == "resolved", "a hidden outcome is not announced")
	await _send(gm, "apply", {"pid": pid})
	t.check(_answers[gm].has("Это предложение уже обработано"), "applied once")

	await _send(fighter, "propose", {"about": "rope", "text": "Перегрызу верёвку"})
	var second: int = (await _card(gm, "open", pid))["id"]
	await _send(gm, "allow", {"pid": second, "win": "release_cargo", "note": ""})
	t.check(_answers[gm].has("Верёвка уже порвана") and gm.snap["proposals"].size() == 1, "the object is checked again")
	await _send(gm, "reject", {"pid": second, "note": "Уже поздно"})
	await _until(func() -> bool: return _seen(fighter, "proposal_done").size() == 2)
	t.check(_seen(fighter, "proposal_done")[-1]["data"]["note"] == "Уже поздно" and _seen(wizard, "proposal_done").size() == 1, "a refusal goes to its author with the reason")

	await _send(fighter, "propose", {"about": "guard", "text": "Уговорю сдаться"})
	var third: int = (await _card(gm, "open", second))["id"]
	server.sim.dice.script_faces([18])
	await _send(gm, "check", {"pid": third, "skill": "persuasion", "dc": 15, "mode": 0, "hidden": false, "win": "surrender", "lose": "none", "note": ""})
	t.check(await _until(func() -> bool: return _seen(wizard, "proposal_roll").size() == 1), "an open roll is seen by everyone")
	await _send(gm, "apply", {"pid": third})
	await _until(func() -> bool: return server.sim.phase == "ended")
	t.check(server.sim.result == "surrender", "a guard can be talked into surrender")
	await _close([gm, fighter, wizard])


## The own body moves at once, and ends up exactly where the server says.
## The master lays and lifts each of the fifteen conditions by commands over the wire; nobody
## else can, and nonsense is refused before anything changes.
func _conditions() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var player: Node = await _join("hero-code", "fighter", "Герой")
	await _send(gm, "afflict", {"id": 1, "kind": "blinded", "source": 0, "seconds": 0})
	t.check(_answers[gm] == ["Сцена не запущена"], "nothing is laid before the start: %s" % [_answers[gm]])
	await _send(gm, "start", {"scene": "yard"})
	var hero: Node = server.sim.actors[1]
	var guard: Node = server.sim.actors[100]
	server.sim.brains.clear()
	guard.wish = Vector3.ZERO # nobody drives it now
	guard.position = hero.position + Vector3(1.2, 0, 0)
	var data := {"id": 1, "kind": "poisoned", "source": 0, "seconds": 0}
	for kind: String in ["afflict", "cure"]:
		await _send(player, kind, data if kind == "afflict" else {"id": 1, "kind": "poisoned"})
	t.check(_answers[player] == ["Это решает мастер", "Это решает мастер"] and hero.ailments.is_empty(), "a hero lays and lifts nothing: %s" % [_answers[player]])
	_answers[gm].clear()
	for wrong: Dictionary in [{"id": "1"}, {"seconds": 6.0}, {"source": null}, {"kind": 7}, {"level": 6}]:
		await _send(gm, "afflict", data.merged(wrong, true))
	await _send(gm, "cure", {"id": 1, "kind": "poisoned", "source": 0})
	t.check(_answers[gm].size() == 6 and _answers[gm].all(func(reason: String) -> bool: return reason == "Неверные данные команды"), "wrong fields are refused by the server: %s" % [_answers[gm]])
	_answers[gm].clear()
	for verb: String in ["afflict", "cure"]:
		await _send(gm, verb, {"id": 1, "kind": "sleepy"})
		await _send(gm, verb, {"id": 77, "kind": "blinded"})
	t.check(_answers[gm] == ["Выберите цель и состояние", "Выберите цель и состояние", "Выберите цель и состояние", "Выберите цель и состояние"], "so are an unknown condition and an unknown target: %s" % [_answers[gm]])
	t.check(Conditions.present(hero.state()).is_empty() and _seen(player, "afflicted").is_empty(), "and nothing has changed")
	t.check(Conditions.ALL.size() == 15, "fifteen to try")
	for target: int in [1, 100]: # a hero and a foe
		for kind: String in Conditions.ALL:
			_answers[gm].clear()
			var source := 101 - target if Conditions.ALL[kind].has("needs_source") else 0
			await _send(gm, "afflict", {"id": target, "kind": kind, "source": source, "seconds": 600})
			t.check(_answers[gm].is_empty() and server.sim.actors[target].has(kind), "the master lays %s on %d: %s" % [kind, target, _answers[gm]])
			t.check(kind in Conditions.present(_body(player, target)), "%s on %d: the players see it" % [kind, target])
			await _send(gm, "cure", {"id": target, "kind": kind})
			t.check(_answers[gm].is_empty() and not server.sim.actors[target].has(kind), "and lifts %s from %d: %s" % [kind, target, _answers[gm]])
			t.check(kind not in Conditions.present(_body(player, target)), "%s on %d: the players see that too" % [kind, target])
			await _send(gm, "cure", {"id": target, "kind": kind})
			t.check(_answers[gm] == ["Этого состояния у цели нет"], "%s is lifted once: %s" % [kind, _answers[gm]])
			server.sim.actors[target].prone = false # whoever fainted still lies there
	t.check(_seen(player, "afflicted").size() == 30 and _seen(player, "condition_end").size() == 30, "each is told once: %d and %d" % [_seen(player, "afflicted").size(), _seen(player, "condition_end").size()])
	await _close([gm, player])
	t.groups_done += 1


func _prediction() -> void:
	_start()
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var arena := Arena.new()
	world.add_child(arena)
	arena.build()
	var predictor := Predictor.new()
	world.add_child(predictor)
	var hero: Node = await _join("hero-code", "fighter")
	var apply := func(snap: Dictionary) -> void:
		for state: Dictionary in snap["actors"]:
			if state["id"] == hero.seat:
				predictor.reconcile(state, snap["tick"], snap["you"]["seq"])
	apply.call(hero.snap)
	hero.snapshot_received.connect(apply)
	await t.physics_frame
	var start: Vector3 = predictor.body.position
	var yaw: float = server.sim.actors[hero.seat].yaw
	var drive := func(frames: int, move: Vector2) -> void:
		for i in frames:
			await t.physics_frame
			predictor.push(hero.send_input(move, yaw, false), move, yaw, false)
	await drive.call(1, Vector2(1, 0))
	t.check(predictor.body.position.x > start.x + 0.1, "the first press moves the body before any reply")
	await drive.call(60, Vector2(1, 0)) # walks into the crate and stops against it
	await drive.call(20, Vector2(0.6, 0.8)) # slides along it
	await drive.call(10, Vector2.ZERO)
	await _wait(0.4)
	var authoritative: Vector3 = server.sim.actors[hero.seat].position
	t.check(authoritative.distance_to(start) > 3.0 and predictor.body.position.distance_to(authoritative) < 0.02,
		"prediction matches the server after walking into the crate: %.3f m" % predictor.body.position.distance_to(authoritative))
	world.queue_free()
	await _close([hero])


## The mission from the room to the epilogue through real sockets, then once more.
func _mission() -> void:
	_start()
	var gm: Node = await _join("master-code")
	var fighter: Node = await _join("hero-code", "fighter", "Борис")
	var wizard: Node = await _join("hero-code", "wizard", "Аня")
	await _send(gm, "start", {"scene": "mission"})
	var mission: Dictionary = wizard.snap["mission"]
	t.check(mission["scene"] == "mission" and mission["stage"] == "pier" and wizard.snap["actors"].size() == 4, "everyone sees the pier")
	t.check(not wizard.snap.has("gm") and gm.snap["gm"]["intents"].size() == 2, "monsters' plans reach only the master")
	for order: Array in [["countdown", {}], ["skip", {}], ["say", {"who": "Страж", "text": "Стой!"}], ["lens", {}], ["take", {"id": 101}]]:
		await _send(fighter, order[0], order[1])
		t.check(_answers[fighter].has("Это решает мастер"), "a hero cannot " + str(order[0]))
		_answers[fighter].clear()
	t.check(server.sim.mission.stage == "pier" and server.sim.phase == "running" and server.sim.gm_body == 0, "and nothing changed")
	await _send(gm, "say", {"who": "Механик", "text": "Стекло\tцелое\n"})
	t.check(_seen(wizard, "say").size() == 1 and _seen(wizard, "say")[0]["data"]["text"] == "Стеклоцелое", "the master speaks for a character, cleaned")
	await _send(gm, "stance", {"value": "agree"})
	t.check(wizard.snap["mission"]["clues"].size() == 2 and not wizard.snap["mission"].has("stance"), "the journal is shared, his mood is not")
	await _send(gm, "skip")
	t.check(fighter.snap["mission"]["stage"] == "yard", "skipped to the courtyard")
	await _send(gm, "take", {"id": 101})
	t.check(server.sim.gm_body == 101 and gm.snap["gm"]["body"] == 101, "the master takes the lookout")
	await _send(gm, "release")
	server.sim.brains.clear()
	await _send(gm, "countdown")
	server.sim.brains.clear()
	await _until(func() -> bool: return wizard.snap["mission"]["stage"] == "finale")
	t.check(wizard.snap["mission"]["time_left"] > C.FINALE_TICKS - 700 and wizard.snap["actors"].size() == 5, "the countdown and the keeper are visible")
	var keeper: Node = server.sim.actors[server.sim.KEEPER_ID]
	t.check(keeper.max_hp == 260, "HP fixed by the party at the start")
	server.sim.Threats.start_wave(server.sim, keeper, Vector3(-1, 0, 0), 0)
	await _until(func() -> bool: return not fighter.snap["mission"]["hazards"].is_empty(), 1.0)
	t.check(not fighter.snap["mission"]["hazards"].is_empty(), "the warning reaches a hero's screen")
	await _send(gm, "pause")
	var left: int = wizard.snap["mission"]["time_left"]
	await _wait(0.5)
	t.check(wizard.snap["mission"]["time_left"] == left, "pause holds the countdown for everyone")
	await _send(gm, "pause")
	server.sim.mission.turned = {"mirror_south": true, "mirror_north": true}
	# Events are reliable, snapshots are not: wait for both before comparing.
	await _until(func() -> bool: return [gm, wizard, fighter].all(func(client: Node) -> bool: return _seen(client, "result").size() == 1 and client.snap["result"] != ""))
	t.check(wizard.snap["result"] == "mirrors" and fighter.snap["result"] == "mirrors" and _seen(gm, "result").size() == 1, "one result for all three")
	await _send(gm, "checkpoint")
	await _until(func() -> bool: return wizard.snap["phase"] == "running")
	t.check(wizard.snap["mission"]["stage"] == "gallery" and wizard.snap["result"] == "", "the checkpoint restores everyone")
	await _send(gm, "lobby")
	await _until(func() -> bool: return wizard.snap["phase"] == "lobby")
	t.check(wizard.snap["mission"]["scene"] == "yard" and wizard.snap["actors"].size() == 3, "back to the room clean")
	# Someone who played a hero takes the master's chair with the master's invitation.
	var key: String = fighter.resume_key
	fighter.leave()
	gm.leave()
	await _wait(0.4)
	var promoted: Node = await _join("master-code", "fighter", "Борис", key)
	t.check(promoted.seat == 0, "the invitation, not the old key, decides the role: seat %d" % promoted.seat)
	await _close([gm, fighter, wizard, promoted])
