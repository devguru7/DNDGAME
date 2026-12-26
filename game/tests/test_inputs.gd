extends RefCounted
## What the player's keys leave waiting on the server. After a hitch the server catches up with the player again, and a step
## aside begins with the very step the player's own picture has begun it with, however much waits.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Inputs := preload("res://net/inputs.gd")
const Ports := preload("res://tests/ports.gd")

## A line that notes what goes through it, and may lose the reliable commands: they come again later, as ENet does it.
class Lossy extends "res://net/transport.gd":
	var sent: Array = [] # [the frame, the message, whether it is reliable]
	var loses := false
	var lost: Array = []

	func send(peer: ENetPacketPeer, message: Dictionary, reliable: bool = true) -> void:
		if message["t"] == "cmd":
			sent.append([Engine.get_process_frames(), message, reliable])
			if loses and reliable:
				lost.append([peer, message])
				return
		super.send(peer, message, reliable)

	func again() -> void:
		loses = false
		for one: Array in lost:
			super.send(one[0], one[1])
		lost.clear()


## Dice that note for how long the command they are thrown for has been kept.
class Noting extends "res://core/dice.gd":
	var sim: Node
	var kept := 0

	func roll(sides: int) -> int:
		kept = maxi(kept, sim.kept)
		return super.roll(sides)


const HITCH := 8 # ticks the server stands still for: longer than what it keeps

var t: SceneTree
var _server: Node
var _client: Node


func run(tree: SceneTree) -> void:
	t = tree
	_patience()
	await _after_a_hitch()


## The rule by itself: what lies over for long goes one by one, the last one much later and never on the walk; a step of whoever stands
## goes sooner. On a link that loses two in a hundred one is kept, and hardly ever anything is thrown away.
func _patience() -> void:
	var walks: Array = Inputs.PATIENCE
	var stands: Array = Inputs.STANDING
	t.check(stands[3] < walks[3] and stands[2] < walks[2] and stands[1] < walks[1], "whoever stands loses nothing by it, so it is done sooner")
	for move: Vector2 in [Vector2.RIGHT, Vector2.ZERO]:
		var inputs := Inputs.new()
		var next := 0
		for i in 9:
			next += 1
			inputs.add([next, move, 0.0, false])
		t.check(inputs.size() == Inputs.LIMIT and inputs.before(next) == Inputs.LIMIT and inputs.before(next - 1) == Inputs.LIMIT - 1 and inputs.before(0) == 0, "so many are kept, the newest, and one can ask how many came before")
		var left: Array = [] # after how many ticks fewer lie over
		var last := 0
		var most := 0
		var fair := true
		for tick in 400:
			var item: Array = inputs.take()
			fair = fair and item[0] > last and item[0] - last <= (Inputs.LIMIT + 2 if tick == 0 else 2)
			last = item[0]
			if tick == 0:
				most = inputs.size()
			elif inputs.size() < most:
				most = inputs.size()
				left.append(tick + 1)
			next += 1
			inputs.add([next, move, 0.0, false])
		t.check(fair, "%s: none twice, and no more than one is left out at once" % move)
		if move == Vector2.ZERO:
			t.check(left == [stands[3], stands[3] + stands[2], stands[3] + stands[2] + stands[1]], "three, two and one go in their time: %s" % [left])
		else:
			t.check(left == [walks[3], walks[3] + walks[2]], "three and two go in their time, the last one stays while the walk goes on: %s" % [left])
			for tick in 3: # the last step of the walk, the first of the stand
				t.check(inputs.take()[1] == (Vector2.ZERO if tick > 1 else move), "not a step of the walk is lost at its end")
				next += 1
				inputs.add([next, Vector2.ZERO, 0.0, false])
			t.check(inputs.size() == 1, "and it goes as soon as he stands: %d" % inputs.size())
			# One lies over again, and then a hitch leaves two more: they do not hide behind it.
			for tick in 50:
				next += 1
				inputs.add([next, move, 0.0, false])
				inputs.take()
			t.check(inputs.size() == 1, "one lies over: %d" % inputs.size())
			for tick in walks[3] + walks[2]:
				for i in 3 if tick == 0 else 1:
					next += 1
					inputs.add([next, move, 0.0, false])
				inputs.take()
			t.check(inputs.size() == 1, "and soon it is one again: %d" % inputs.size())
		inputs.clear()
		t.check(inputs.take().is_empty() and inputs.size() == 0, "nothing for a tick in which nothing came")
		var random := RandomNumberGenerator.new()
		random.seed = 5
		next = 0
		last = 0
		var gaps := 0
		var thrown := 0
		for tick in 10 * 60 * C.TPS: # every datagram repeats the last three steps
			next += 1
			if random.randf() >= 0.02:
				for number in range(maxi(last + 1, next - 2), next + 1):
					inputs.add([number, move, 0.0, false])
					last = number
			var before := inputs.size()
			gaps += int(inputs.take().is_empty())
			thrown += int(before - inputs.size() == 2)
		t.check(gaps <= 40 and thrown <= 40 and inputs.size() <= 2, "%s: ten minutes with two losses in a hundred: %d ticks without a step, %d thrown away" % [move, gaps, thrown])
	t.groups_done += 1


func _start() -> void:
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	_client = Client.new()
	_client._net = Lossy.new()
	t.root.add_child(_client)
	_client.start("127.0.0.1", port, "herocode", "fighter")
	for i in 300:
		if _client.seat != -1 and not _client.snap.is_empty():
			break
		await t.physics_frame


func _stop() -> void:
	_client.queue_free()
	_server.queue_free()
	for i in 3:
		await t.process_frame


func _walk(frames: int, move := Vector2(1, 0)) -> void:
	for i in frames:
		await t.physics_frame
		_client.send_input(move, 0.0, false)


func _waiting() -> int:
	return _server._seats[_client.seat]["inputs"].size()


func _hitch() -> void:
	_server.set_physics_process(false)
	await _walk(HITCH)
	_server.set_physics_process(true)
	await _walk(4)


## A step aside is asked for now. Returns the step the server has begun it with, 0 when it never came, and how many ticks it took.
func _roll(hero: Node, send: Callable, drive := _walk) -> Array:
	hero.dodge_ready_at = 0
	hero.fresh_at = 0
	hero.position = Vector3(-6, 0, 5)
	var rolls: int = hero.rolls
	send.call()
	for i in 20:
		await drive.call(1, Vector2(0, 1))
		if hero.rolls > rolls:
			return [_server._seats[_client.seat]["applied"], i + 1]
	return [0, 20]


func _after_a_hitch() -> void:
	await _start()
	var sim: Node = _server.sim
	var refused: Array = []
	_client.command_answered.connect(func(ok: bool, reason: String) -> void: refused.append(reason if not ok else ""))
	for combat: String in Combat.ALL:
		sim.game_master("combat", {"value": combat})
		sim.game_master("start", {"scene": "yard"})
		sim.brains.clear()
		await _walk(20)
		var hero: Node = sim.actors[_client.seat]
		t.check(_waiting() <= 1, "%s: on an even link nothing waits: %d" % [combat, _waiting()])
		for hitch: bool in [false, true]:
			if hitch:
				await _hitch()
			var waited := _waiting()
			t.check(not hitch or waited >= 2, "%s: the hitch has left some waiting: %d" % [combat, waited])
			var from: int = _client.next_input()
			var got: Array = await _roll(hero, func() -> void: _client.send_command("dodge", {"dir": Vector2(0, 1)}))
			t.check(absi(got[0] - from) <= 1, "%s, hitch %s, %d waiting: the roll begins with step %d, the picture began with %d" % [combat, hitch, waited, got[0], from])
		await _walk(100)
		t.check(_waiting() <= 1, "%s: and the hitch is forgotten: %d still wait" % [combat, _waiting()])
		sim.game_master("lobby", {})
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	await _walk(20)
	await _in_order(sim, refused)
	await _on_the_way(sim)
	await _lies(sim)
	await _twice(sim, refused)
	await _stop()
	t.groups_done += 1


## What is sent right after a step aside that waits is done after it, and both are done, once each.
func _in_order(sim: Node, refused: Array) -> void:
	var hero: Node = sim.actors[_client.seat]
	await _hitch()
	refused.clear()
	hero.block_at = 0.0
	var seen: Array = []
	_client.event_received.connect(func(event: Dictionary) -> void: seen.append(event["kind"]))
	var before: int = hero.rolls
	var overtaken := [false]
	var got: Array = await _roll(hero, func() -> void:
		_client.send_command("dodge", {"dir": Vector2(0, 1)})
		_client.repeat_last_command()
		_client.send_command("block", {"moment": float(sim.tick)})
		, func(frames: int, move: Vector2) -> void:
			await _walk(frames, move)
			overtaken[0] = overtaken[0] or hero.block_at != 0.0 and hero.rolls == before)
	t.check(not overtaken[0], "the block has not overtaken the roll")
	var rolls: int = hero.rolls
	await _walk(8)
	t.check(got[0] > 0 and hero.rolls == rolls and seen.count("block") == 1 and refused == ["", "", ""], "the roll, its copy and the block: each is answered, the copy does nothing: %s" % [refused])


## A blow pressed on the run is dealt from where the steps before it lead, however many still lie here, and the picture it was pressed in is older by as
## many ticks; pressed on the spot it waits for nothing, and in the old way it never does.
func _on_the_way(sim: Node) -> void:
	var hero: Node = sim.actors[_client.seat]
	var told: Array = [] # [the step it was dealt after, for how long it was kept]
	var note := func(event: Dictionary) -> void:
		if event["kind"] in ["attack", "whiff"] and event["data"]["actor"] == hero.id:
			told.append([_server._seats[_client.seat]["applied"], sim.dice.kept])
	_server.event_published.connect(note)
	var dice: RefCounted = sim.dice
	sim.dice = Noting.new()
	sim.dice.sim = sim
	var guard: Node = sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	for case: Array in [[Combat.NEW, Vector2(0, -1)], [Combat.NEW, Vector2.ZERO], [Combat.OLD, Vector2(0, -1)]]:
		sim.combat = case[0]
		_server.set_physics_process(false)
		await _walk(HITCH, case[1])
		_server.set_physics_process(true)
		await _walk(4, case[1])
		var waits := _waiting()
		t.rest(hero)
		hero.position = Vector3(-6, 0, 5)
		guard.position = Vector3(-6, 0, 3.2) # before the hero, who looks that way
		told.clear()
		sim.dice.kept = 0
		var pressed: int = _client.next_input() - 1
		_client.send_command("attack", {"target": 100, "aim": guard.position + Vector3(0, 1, 0)})
		await _walk(8, case[1])
		t.check(waits >= 2 and told.size() == 1, "%s: %d waiting, dealt once: %s" % [case, waits, told])
		if told.size() == 1:
			var on: bool = case[0] == Combat.NEW and case[1] != Vector2.ZERO
			t.check(absi(told[0][0] - pressed) <= 1 and told[0][1] in [waits - 1, waits] if on else told[0][0] < pressed - 1 and told[0][1] == 0, "%s: pressed at step %d, dealt after %s" % [case, pressed, told])
	_server.event_published.disconnect(note)
	sim.dice = dice
	sim.combat = Combat.NEW
	t.groups_done += 1


## A player's program that names a step far ahead, or none, or nonsense, or sends twice as many as there are ticks: the roll still
## goes, no later than what is kept here may take.
func _lies(sim: Node) -> void:
	var hero: Node = sim.actors[_client.seat]
	var flood := func(frames: int, move: Vector2) -> void:
		for i in frames:
			await t.physics_frame
			_client.send_input(move, 0.0, false)
			_client.send_input(move, 0.0, false)
	for after: Variant in [1 << 50, -1, null, "a", 1.5]:
		await flood.call(6, Vector2(1, 0))
		t.check(_waiting() >= 2, "more come than are taken: %d" % _waiting())
		var got: Array = await _roll(hero, func() -> void:
			_client._next_id += 1
			_client._net.send(_client._peer, {"t": "cmd", "id": _client._next_id, "epoch": _client._epoch, "ctl": _client.snap["ctl"], "after": after, "kind": "dodge", "data": {"dir": Vector2(0, 1)}}), flood)
		t.check(got[0] > 0 and got[1] <= C.TPS / 5, "%s named: it goes all the same, after %d ticks" % [after, got[1]])
		await _walk(30)


## A block, a roll and an answer go twice in the new way, the second time by themselves and past what is lost: the server does each once,
## answers it once to the player, and still does what was sent before them when that comes at last.
func _twice(sim: Node, answers: Array) -> void:
	var hero: Node = sim.actors[_client.seat]
	var line: Lossy = _client._net
	var all := {"block": {"moment": 0.0}, "dodge": {"dir": Vector2(0, 1)}, "answer": {"id": 1}, "react": {"mode": "off"}}
	for combat: String in Combat.ALL:
		sim.combat = combat
		await _walk(10)
		for kind: String in all:
			await _walk(3)
			line.sent.clear()
			_client.send_command(kind, all[kind])
			await _walk(4)
			var twice: bool = combat == Combat.NEW and kind != "react"
			t.check(line.sent.size() == (2 if twice else 1), "%s, %s: sent %d times" % [combat, kind, line.sent.size()])
			t.check(not twice or line.sent[0][1] == line.sent[1][1] and line.sent[0][2] and not line.sent[1][2] and line.sent[1][0] > line.sent[0][0], "%s, %s: the same number, in a packet of its own that waits for no other" % [combat, kind])
	sim.combat = Combat.NEW
	await _walk(30)
	hero.react = "first"
	hero.asks = false
	hero.block_ready_at = 0
	hero.block_at = 0.0
	answers.clear()
	line.loses = true
	_client.send_command("react", {"mode": "off"})
	_client.send_command("block", {"moment": float(sim.tick)})
	await _walk(6)
	t.check(line.lost.size() == 2 and hero.block_at > 0.0 and hero.react == "first" and answers == [""], "the copy has come, what was before it has not: %s" % [answers])
	var raised: float = hero.block_at
	hero.block_ready_at = 0
	line.again()
	await _walk(6)
	t.check(hero.react == "off" and hero.block_at == raised and answers == ["", ""], "and it comes at last, and the block is not raised once more: %s" % [answers])
	# As fast as fingers go: ten of everything in a second, and nothing is thrown away as too much.
	await _walk(40)
	answers.clear()
	line.sent.clear()
	for i in 10:
		for kind: String in ["dodge", "attack", "block", "answer"] if i % 2 == 0 else ["dodge", "attack"]:
			_client.send_command(kind, all.get(kind, {"target": 0}))
		await _walk(3)
	await _walk(10)
	t.check(line.sent.size() == 50 and answers.size() == 30, "thirty commands in fifty packets are all answered: %d, %d" % [line.sent.size(), answers.size()])
	t.groups_done += 1
