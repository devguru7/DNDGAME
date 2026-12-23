extends SceneTree
## Server tick time in the heaviest scene the game allows: 5 heroes, the master and
## 8 monsters fighting for a minute. godot --headless --path game --script res://tests/perf.gd

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Kin := preload("res://core/kin.gd")

const TICKS := 1800 # one minute; minutes=5 watches the memory longer, with the clock four times faster


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var server := Server.new()
	root.add_child(server)
	server.set_physics_process(false) # called by hand below, inside physics frames, and timed
	var port := 27000 + randi() % 2000
	server.start(port, {"gm": "perf-master", "hero": "perf-hero"})
	var clients: Array[Client] = []
	var classes := ["ranger", "warlock", "druid", "ranger", "paladin"] # two hounds looking for a way, an aura to ask about at every save
	var origins := ["dwarf", "tiefling:infernal", "goliath:stone", "gnome:rock", "elf:drow"] # one of them always listens to the steps of all the others
	for i in 6:
		var client := Client.new()
		root.add_child(client)
		client.start("127.0.0.1", port, "perf-master" if i == 0 else "perf-hero", "fighter" if i == 0 else classes[i - 1], "", null, "", "", "" if i == 0 else origins[i - 1])
		clients.append(client)
		while client.seat == -1:
			await physics_frame
			server._physics_process(1.0 / C.TPS)
			await process_frame
	var sim: Node = server.sim
	for i in 60:
		await physics_frame
		server._physics_process(1.0 / C.TPS)
	sim.game_master("start", {"scene": "mission"})
	sim.mission.stage = "gallery"
	for i in 5:
		sim.actors[i + 1].position = Map.ring_point(120.0 + i * 28.0, 10.0)
	sim.game_master("countdown", {})
	for place in [4, 5, 6, 0, 1, 2]:
		if sim.actors.values().filter(func(a: Node) -> bool: return a.is_foe()).size() < 8:
			sim.game_master("spawn", {"what": "guard" if place % 2 == 0 else "lookout", "place": place})
	var monsters: int = sim.actors.values().filter(func(a: Node) -> bool: return a.is_foe()).size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var times: Array[float] = []
	var memory := OS.get_static_memory_usage()
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var minutes := 1
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("minutes="):
			minutes = argument.to_int()
			Engine.physics_ticks_per_second = C.TPS * 4
			Engine.time_scale = 4
	for tick in TICKS * minutes:
		await physics_frame
		if minutes > 1 and tick % TICKS == 0:
			print("PERF minute %d: %.2f MB, %d nodes, %d objects" % [tick / TICKS, OS.get_static_memory_usage() / 1048576.0,
				int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT))])
		for actor: Node in sim.actors.values(): # nobody falls out of the measurement
			actor.hp = actor.max_hp
			actor.dying = false
		sim.mission.finale_start = sim.tick - 300 - tick % 600 # the finale never runs out
		for i in range(1, 6):
			var client := clients[i]
			client.send_input(Vector2.from_angle(float(tick) / 40.0 + i), rng.randf() * TAU, i % 2 == 0)
			var foe: Node = sim.nearest_foe(sim.actors[i])
			if foe != null and tick % 12 == i:
				client.send_command("attack", {"target": foe.id, "rope": false, "brace": "", "aim": foe.position + Vector3.UP})
			if foe != null and tick % 90 == i * 11:
				var gifts: Array = Kin.gifts(sim.actors[i].kin, sim.actors[i].line)
				sim.actors[i].kin_used = {}
				client.send_command("kin", {"id": gifts[rng.randi() % gifts.size()], "target": foe.id, "aim": foe.position, "yaw": 0.0})
			if foe != null and tick % 90 == i * 7:
				client.send_command("skill", {"n": 1 + rng.randi() % 4, "alt": false, "target": foe.id, "aim": foe.position})
		var before := Time.get_ticks_usec()
		server._physics_process(1.0 / C.TPS)
		times.append((Time.get_ticks_usec() - before) / 1000.0)
		await process_frame
	var over := times.filter(func(value: float) -> bool: return value > 1000.0 / C.TPS).size()
	times.sort()
	var total := 0.0
	for value in times:
		total += value
	print("PERF cpu=%s cores=%d" % [OS.get_processor_name(), OS.get_processor_count()])
	print("PERF server tick, ms: mean %.2f, median %.2f, p95 %.2f, max %.2f (budget %.1f) · 5 heroes, master, %d monsters, %d ticks, running=%s" % [
		total / times.size(), times[times.size() / 2], times[int(times.size() * 0.95)], times[-1], 1000.0 / C.TPS, monsters, TICKS, sim.phase == "running"])
	print("PERF p99 %.2f ms, ticks over budget %d, memory %+.2f MB over the minute (now %.1f), nodes %+d" % [times[int(times.size() * 0.99)], over,
		(OS.get_static_memory_usage() - memory) / 1048576.0, OS.get_static_memory_usage() / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - nodes])
	for client in clients:
		client.leave()
	quit(0)
