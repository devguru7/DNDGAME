extends SceneTree
## How often a protected join succeeds over a lossy network, and how long it takes.
## Start udp_proxy.gd first, then:
## godot --headless --path game --script res://tests/joins.gd -- listen=7901 port=7900 rounds=12

const C := preload("res://core/config.gd")
const Client := preload("res://net/client.gd")
const Server := preload("res://net/server.gd")
const Identity := preload("res://net/identity.gd")
const Invite := preload("res://net/invite.gd")


func _initialize() -> void:
	_run()


func _run() -> void:
	var options := {"listen": "7901", "port": "7900", "rounds": "12"}
	for argument in OS.get_cmdline_user_args():
		options[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
	await process_frame
	var folder := "user://joins-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(folder)
	var card := Identity.certificate(folder)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	var times: Array[int] = []
	var failed := 0
	for round_index in int(options["rounds"]):
		var server := Server.new() # an empty room every time
		root.add_child(server)
		server.start(int(options["port"]), {"gm": "gm", "hero": "hero"}, null, card["options"])
		var clients: Array = []
		var state := {"left": 5}
		for i in 5:
			var client := Client.new()
			root.add_child(client)
			var began := Time.get_ticks_msec()
			client.failed.connect(func(_reason: String) -> void:
				state["left"] -= 1
				state["failed"] = state.get("failed", 0) + 1)
			client.welcomed.connect(func(_a = null, _b = null, _c = null, _d = null) -> void:
				state["left"] -= 1
				times.append(Time.get_ticks_msec() - began))
			client.start("127.0.0.1", int(options["listen"]), "hero", "fighter", "", Invite.client_options(card["certificate"], C.TLS_NAME))
			clients.append(client)
		while state["left"] > 0:
			await process_frame
		failed += state.get("failed", 0)
		for client: Client in clients:
			client.leave()
			client.queue_free()
		await create_timer(0.3).timeout
		server.free()
		await process_frame
	times.sort()
	print("JOINS ok=%d failed=%d median=%d ms max=%d ms" % [times.size(), failed, times[times.size() / 2] if not times.is_empty() else -1, times[-1] if not times.is_empty() else -1])
	quit()
