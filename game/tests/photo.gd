extends SceneTree
## Frames of the real client connected to a real server, for people to look at.
##   SHOTS=dir xvfb-run -a -s "-screen 0 1366x768x24" godot --audio-driver Dummy --resolution 1366x768 \
##     --path game --script res://tests/photo.gd -- cls=fighter look=channel frames=menu,yard,eyes

const C := preload("res://core/config.gd")
const KinView := preload("res://view/kin_view.gd")
const Map := preload("res://core/map.gd")
const Stocks := preload("res://core/stocks.gd")
const Server := preload("res://net/server.gd")
const Crowd := preload("res://tests/crowd.gd")
const Ports := preload("res://tests/ports.gd")

var options := {"cls": "fighter", "look": "", "frames": "menu,wardrobe,room,yard,left,eyes,fight,pier,gallery", "name": "photo", "seat": "hero", "kin": "", "guise": "", "gift": "", "after": "0.35", "with": "fighter,wizard,rogue,priest,barbarian"}
var main: Node
var server: Server


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		options[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
	_run()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _snap(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOTS").path_join("%s-%s.png" % [options["name"], shot]))


func _put(id: int, at: Vector3, towards: Vector3) -> void:
	if not server.sim.actors.has(id):
		return
	var actor: Node = server.sim.actors[id]
	actor.position = Vector3(at.x, Map.height_at(at.x, at.z), at.z)
	actor.face_towards(towards)


func client_smite(view: Node, kind: String) -> void:
	view.client.send_command("smite", {"kind": kind})


func _look_at(point: Vector3) -> void:
	var view: Node = main._screen
	for i in 6:
		var to := point - (view._camera as Camera3D).global_position
		view._yaw = atan2(-to.x, -to.z)
		view._pitch = asin(clampf(to.y / maxf(to.length(), 0.1), -1.0, 1.0))
		await process_frame
		await process_frame


func _run() -> void:
	await process_frame
	main = (load("res://main.gd") as Script).new()
	root.add_child(main)
	await _wait(0.4)
	var shots: PackedStringArray = (options["frames"] as String).split(",")
	var origin: String = (options["kin"] as String).replace("-", ":")
	if "menu" in shots:
		if origin != "": # what the player would have chosen before
			var menu := load("res://view/menu.gd")
			menu.last["kin"] = origin.get_slice(":", 0)
			menu.last["lines"][menu.last["kin"]] = origin.get_slice(":", 1) if ":" in origin else ""
			menu.last["cls"] = preload("res://core/config.gd").HEROES.keys().find(options["cls"])
			main.show_menu("")
		await _wait(0.6)
		await _snap("menu")
	if "editor" in shots or "editor_head" in shots or "editor_body" in shots or "editor_three" in shots: # the hero editor of the main menu
		if main._screen == null:
			main.show_menu("")
		var editor: Control = load("res://view/creator.gd").new()
		main._screen.add_child(editor)
		editor.setup()
		editor.open({"cls": options["cls"], "look": options["look"], "kin": origin.get_slice(":", 0), "line": origin.get_slice(":", 1) if ":" in origin else "",
			"guise": preload("res://core/guise.gd").read(options["guise"].replace(":", "=").replace("+", ";")), "name": "Мирон", "bio": "Вырос на маяке. Боится тишины."})
		for page: String in ["hero", "head", "body"]:
			if ("editor" if page == "hero" else "editor_" + page) in shots:
				editor.open_page(page)
				await _wait(0.8)
				await _snap("editor" if page == "hero" else "editor_" + page)
		if "editor_three" in shots:
			editor.offer_random()
			await _wait(0.6)
			await _snap("editor_three")
		editor.queue_free()
	if "practice" in shots: # the yard for one, with its own server
		main.practice(options["cls"], options["look"], origin)
		await _wait(2.0)
		main._screen._capture(true)
		await _look_at(main.server.sim.actors[100].position + Vector3(0, 1.2, 0))
		await _wait(0.2)
		await _snap("practice")
		main._screen._hud.set_menu(true)
		main._screen._hud.open_settings()
		main._screen._hud._settings._voice.get_parent().current_tab = 1
		await _wait(0.3)
		await _snap("voice")
		main.show_menu("")
	server = Server.new()
	root.add_child(server)
	var port := Ports.spare()
	server.start(port, {"gm": "gm", "hero": "hero"})
	server.sim.guard_attacks = false
	var master: bool = options["seat"] == "gm"
	main.join({"address": "127.0.0.1", "port": port, "code": "gm" if master else "hero", "cls": options["cls"], "look": options["look"], "origin": origin, "guise": options["guise"].replace(":", "=").replace("+", ";"), "name": "Мирон", "certificate": ""})
	await _wait(1.0)
	var others := Array((options["with"] as String).split(",")).filter(func(kind: String) -> bool: return kind != options["cls"] or master).slice(0, 4)
	for i in others.size():
		server.sim.add_hero(5 - i, others[i], ["Ася", "Лев", "Нина", "Пётр"][i], str(C.LOOKS[others[i]][i % 3][0]))
	await _wait(0.8)
	var view: Node = main._screen
	if "room" in shots:
		await _snap("room")
	if "wardrobe" in shots:
		view._dress()
		await _wait(0.5)
		await _snap("wardrobe")
		view._dress()
	server.sim.game_master("start", {"scene": "yard"})
	server.sim.brains.clear()
	await _wait(0.6)
	if not master:
		view._capture(true)
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
	_put(100, Vector3(1.6, 0, 3.4), Vector3(-3, 0, 4))
	_put(5, Vector3(-1.2, 0, 6.4), Vector3(2, 0, 3))
	_put(4, Vector3(-6, 0, 2.5), Vector3(2, 0, 3))
	await _wait(0.5)
	for shot: String in ["yard", "left", "eyes", "fight"]:
		if shot not in shots:
			continue
		if not master:
			view._shoulder = -0.55 if shot == "left" else 0.55
			view._first = shot == "eyes"
			await _look_at(server.sim.actors[100].position + Vector3(0, 1.2, 0))
			if shot == "fight":
				_put(1, Vector3(0.2, 0, 4.0), Vector3(1.6, 0, 3.4))
				await _wait(0.4)
				await _look_at(server.sim.actors[100].position + Vector3(0, 1.2, 0))
				server.sim.actors[1].attack_ready_at = 0
				server.sim.dice.script_faces([18, 7])
				server.sim.command(1, "attack", {"target": 100, "aim": server.sim.actors[100].position})
				await _wait(0.16)
		await _wait(0.12)
		await _snap(shot)
	if not master:
		view._first = false
	for shot: String in ["states", "blind"]: # what a condition looks like
		if shot not in shots:
			continue
		var sim: Node = server.sim
		sim.game_master("afflict", {"id": 100, "kind": "petrified"})
		sim.game_master("afflict", {"id": 5, "kind": "stunned", "seconds": 60})
		sim.game_master("afflict", {"id": 4, "kind": "invisible", "seconds": 60})
		sim.game_master("afflict", {"id": 1, "kind": "poisoned", "seconds": 30})
		sim.game_master("afflict", {"id": 1, "kind": "frightened", "seconds": 60, "source": 100})
		if shot == "blind":
			sim.game_master("afflict", {"id": 1, "kind": "blinded", "seconds": 30})
		if master:
			view._hud._tools.visible = true
		else:
			sim.actors[1].temp_hp = 8
			view._yaw += 0.12
		await _wait(0.8)
		await _snap(shot)
		for id: int in sim.actors:
			sim.actors[id].ailments.clear()
	for shot: String in ["far5", "far15"]: # do the figures read against the place
		if shot in shots:
			var away := 5.0 if shot == "far5" else 15.0
			_put(1, Vector3(-9.5, 0, 5.2), Vector3(5, 0, 5.2))
			view._distance = 1.6
			var row := [5, 4, 3, 100]
			for i in row.size():
				_put(row[i], Vector3(-9.5 + away, 0, 1.8 + i * 1.9), Vector3(-9.5, 0, 5))
			await _wait(0.6)
			await _look_at(Vector3(-9.5 + away, 1.0, 4.6))
			await _wait(0.2)
			await _snap(shot)
	if "holder" in shots: # what a hero with a bard's die sees
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(4.6, 0, 3.4), Vector3(-3, 0, 4))
		server.sim.actors[1].bardic_until = server.sim.tick + 9000
		server.sim.actors[5].bardic_until = server.sim.tick + 9000
		await _look_at(server.sim.actors[100].position + Vector3(0, 1.2, 0))
		await _wait(0.6)
		await _snap("holder")
	for shot: String in ["inspire", "mock", "whispers", "weaveaim", "weave", "dream"]: # the bard at work
		if shot not in shots:
			continue
		var sim: Node = server.sim
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(4.6, 0, 3.4), Vector3(-3, 0, 4))
		_put(5, Vector3(0.2, 0, 6.6), Vector3(4, 0, 3))
		var hero: Node = sim.actors[1]
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.slot_lock_until = 0
		await _look_at((sim.actors[5] if shot == "inspire" else sim.actors[100]).position + Vector3(0, 1.2, 0))
		sim.dice.script_faces([4, 5, 5, 5] if shot == "whispers" else [5, 5, 5, 5])
		match shot:
			"inspire":
				view._controls.use(1, false, view._aim)
				await _wait(0.45)
			"mock":
				view._controls.attack(view._aim)
				await _wait(0.42)
			"whispers":
				view._controls.use(2, false, view._aim)
				await _wait(0.5)
			"weaveaim":
				view._controls.held = 3
				await _wait(0.4)
			"weave":
				view._controls.drop_held()
				view._controls.use_place(3, false, view._aim, view._place(3, false, view._aim, view._yaw))
				await _wait(0.75)
			"dream":
				_put(1, Vector3(1.2, 0, 3.8), Vector3(4.6, 0, 3.4))
				await _wait(3.2)
				await _look_at(sim.actors[100].position + Vector3(0, 1.2, 0))
		await _snap(shot)
		if shot == "whispers":
			await _wait(2.5) # it runs and is put back
	for shot: String in ["wisp", "rootsaim", "roots", "boltaim", "bolt", "gift", "wolf", "wolfeyes", "wolfbite", "bear", "beareyes", "bearclaw", "cat", "cateyes", "wolfbiteeyes", "bearclaweyes", "catclaweyes", "hatch", "sky"]: # the druid
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		var beast: String = {"w": "wolf", "b": "bear", "c": "cat"}.get(shot.left(1), "") if shot.begins_with("wolf") or shot.begins_with("bear") or shot.begins_with("cat") else ("cat" if shot == "hatch" else "")
		if hero.form != beast:
			if hero.form != "":
				sim.Druid.leave(sim, hero, true)
			if beast != "":
				hero.refill()
				hero.shape = beast
				hero.bonus_ready_at = 0
				sim.Druid.shift(sim, hero)
				await _wait(0.25)
				await _snap(shot + "-turn")
				await _wait(1.0)
		view._controls.drop_held()
		view._first = shot.ends_with("eyes")
		var near := shot.contains("bite") or shot.contains("claw")
		_put(1, Vector3(1.4, 0, 3.7) if near else Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(2.8, 0, 3.4) if near else Vector3(3.4, 0, 3.4), Vector3(-3, 0, 4))
		_put(5, Vector3(0.6, 0, 6.2), Vector3(4, 0, 3))
		sim.actors[5].hp = 12
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.slot_lock_until = 0
		if shot == "hatch": # before the hole under the wicket
			_put(1, Map.WICKET_BACK + Vector3(0, 0, 2.6), Map.WICKET_BACK)
			await _wait(0.3)
			await _look_at(Map.WICKET_BACK + Vector3(0, -0.4, 0))
			await _wait(0.4)
			await _snap(shot)
			continue
		await _look_at(sim.actors[100].position + Vector3(0, 0.9, 0))
		sim.dice.script_faces([15, 4, 5, 5, 5, 5])
		match shot:
			"wisp":
				view._controls.attack(view._aim)
				await _wait(0.3)
			"rootsaim", "boltaim":
				view._controls.held = 2 if shot == "rootsaim" else 3
				await _wait(0.5)
			"roots", "bolt":
				sim.dice.script_faces([3, 3, 3, 3, 3])
				var key := 2 if shot == "roots" else 3
				view._controls.use_place(key, false, view._aim, view._place(key, false, view._aim, view._yaw))
				await _wait(1.0 if shot == "roots" else 0.3)
			"sky":
				view._controls.use_place(3, false, view._aim, view._place(3, false, view._aim, view._yaw))
				await _wait(1.2)
				await _look_at(sim.actors[100].position + Vector3(0, 9.0, 0))
			"gift":
				await _look_at(sim.actors[5].position + Vector3(0, 0.9, 0))
				view._controls.use_place(2, true, view._aim, view._place(2, true, view._aim, view._yaw))
				await _wait(0.6)
			"wolfbite", "bearclaw", "wolfbiteeyes", "bearclaweyes", "catclaweyes":
				view._controls.attack(view._aim)
				await _wait(0.22)
			_:
				await _wait(0.4)
		await _snap(shot)
	view._controls.drop_held()
	for shot: String in ["fist", "kick", "kickeyes", "fisteyes", "flurry", "stun", "windstep", "patience", "renew", "toss", "parry"]: # the monk
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		Engine.time_scale = 0.15 # a software renderer is slow; the blow must be caught halfway
		var near := shot not in ["windstep", "toss", "patience", "renew"]
		view._first = shot.ends_with("eyes")
		_put(1, Vector3(1.4, 0, 3.7) if near else Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(2.8, 0, 3.4) if near else Vector3(3.4, 0, 3.4), Vector3(-3, 0, 4))
		hero.refill()
		hero.poise = 5 if shot != "renew" else 1
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.patient_until = 0
		hero.combo = 2 if shot.begins_with("kick") else 0
		sim.actors[100].prone = false
		sim.actors[100].ailments.clear()
		sim.actors[100].reaction_ready_at = 0
		await _wait(0.3)
		await _look_at(sim.actors[100].position + Vector3(0, 0.9, 0))
		sim.dice.script_faces([15, 4, 5, 5, 5, 5])
		match shot:
			"fist", "kick", "fisteyes", "kickeyes":
				view._controls.attack(view._aim)
				await _wait(0.17)
			"flurry":
				view._controls.use(1, false, view._aim)
				await _wait(0.5)
			"stun":
				sim.dice.script_faces([15, 4, 2])
				view._controls.use(3, false, view._aim)
				await _wait(0.2)
				view._controls.attack(view._aim)
				await _wait(0.6)
			"windstep":
				view._controls.use(2, false, view._aim)
				await _wait(0.22)
			"patience":
				view._controls.use(2, true, view._aim)
				await _wait(0.6)
			"renew":
				hero.hp = 21
				view._controls.use(3, true, view._aim)
				await _wait(0.5)
			"toss":
				view._controls.use(4, false, view._aim)
				await _wait(0.2)
			"parry":
				hero.hp = hero.max_hp
				sim.dice.script_faces([15, 4, 10, 2, 5, 5])
				sim.Blows.strike(sim, sim.actors[100], hero, "Меч", 1, 8, 3, false)
				await _wait(0.22)
		await _snap(shot)
	for shot: String in ["ready", "smite", "smiteeyes", "searing", "burning", "shining", "hands", "hallow", "hallowed", "kneel"]: # the paladin
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		var guard: Node = sim.actors[100]
		Engine.time_scale = 0.15
		view._first = shot.ends_with("eyes")
		var touch := shot == "hands"
		_put(1, Vector3(1.4, 0, 3.7) if shot != "kneel" else Vector3(-1.5, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(2.8, 0, 3.4) if not touch else Vector3(6.5, 0, 0), Vector3(-3, 0, 4))
		if touch:
			_put(5, Vector3(2.5, 0, 3.3), Vector3(-3, 0, 4))
			sim.actors[5].hp = 12
		hero.refill()
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.blade_until = sim.tick + C.BLADE_TICKS if shot == "hallowed" else 0
		guard.prone = false
		guard.hp = guard.max_hp
		guard.ailments.clear()
		guard.searing = {"source": 1, "circle": 1, "next": sim.tick + 900, "until": sim.tick + 1800} if shot == "burning" else {}
		sim.brains.clear()
		await _wait(0.3)
		await _look_at((sim.actors[5] if touch else guard).position + Vector3(0, 0.9, 0))
		await _wait(0.1)
		sim.dice._queue.clear()
		sim.dice.script_faces([15, 4, 6, 5, 5, 5])
		match shot:
			"ready":
				view._controls.use(1, false, view._aim)
				await _wait(0.4)
			"smite", "smiteeyes", "searing", "shining":
				client_smite(view, {"searing": "searing", "shining": "shining"}.get(shot, "divine"))
				await _wait(0.25)
				view._controls.attack(view._aim)
				var struck := [false] # the light lives for a third of a second
				view.client.event_received.connect(func(event: Dictionary) -> void: struck[0] = struck[0] or event["kind"] == "attack")
				while not struck[0]:
					await process_frame
				await _wait(0.1)
			"hands":
				view._controls.use(2, false, view._aim)
				await _wait(0.4)
			"hallow":
				view._controls.use(3, false, view._aim)
				await _wait(0.75)
			"hallowed", "burning":
				await _wait(0.4)
			"kneel":
				sim.dice._queue.clear()
				sim.dice.script_faces([2])
				view._controls.use(4, false, view._aim)
				await _wait(0.4)
		await _snap(shot)
	for shot: String in ["marked", "markedeyes", "arrow", "blades", "vines", "thornhint", "thorns", "thornseyes", "prints", "printseyes", "senteyes", "sent", "bite", "hurthound", "whistled", "hush"]: # the ranger
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		var guard: Node = sim.actors[100]
		var dog: Node = sim.actors[C.HOUND_ID + 1]
		Engine.time_scale = 0.15
		view._first = shot.ends_with("eyes")
		var close := shot in ["blades", "vines"] or shot.begins_with("prints")
		_put(1, Vector3(1.4, 0, 3.7) if close else Vector3(-3.2, 0, 4.6), Vector3(4, 0, 3))
		_put(100, Vector3(2.8, 0, 3.4) if close else Vector3(4.6, 0, 3.0), Vector3(-3, 0, 4))
		_put(C.HOUND_ID + 1, Vector3(3.5, 0, 3.9) if shot == "bite" else Vector3(-1.4, 0, 3.9), Vector3(4.6, 0, 3))
		hero.refill()
		hero.conc = {}
		hero.snaring = false
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		dog.hp = 0 if shot == "hurthound" else dog.max_hp
		dog.order = "stay"
		dog.quarry = 0
		guard.prone = false
		guard.hp = guard.max_hp
		guard.ailments.clear()
		sim.brains.clear()
		await _wait(0.35)
		await _look_at(guard.position + Vector3(0, 0.05 if shot.begins_with("thorn") else 1.0, 0))
		await _wait(0.1)
		sim.dice._queue.clear()
		sim.dice.script_faces([15, 4, 3, 5, 5, 5])
		match shot:
			"marked", "markedeyes":
				view._controls.use(1, false, view._aim)
				await _wait(0.45)
			"arrow":
				view._controls.attack(view._aim)
				await _wait(0.12)
			"blades":
				view._controls.attack(view._aim)
				await _wait(0.2)
			"vines":
				view._controls.use(2, false, view._aim)
				await _wait(0.1)
				view._controls.attack(view._aim)
				await _wait(0.6)
			"thornhint":
				view._controls.ability(3, false)
				await _wait(0.2)
			"thorns", "thornseyes":
				view._controls.held = 0
				view.client.send_command("skill", {"n": 3, "alt": false, "target": 0, "aim": guard.position + Vector3(0, 0.05, 0), "yaw": 0.0})
				await _wait(0.8)
			"prints", "printseyes":
				view.client.send_command("use", {})
				await _wait(1.3)
			"sent", "senteyes":
				view._controls.use(4, false, view._aim)
				await _wait(0.3)
			"bite":
				view._controls.use(4, false, view._aim)
				await _wait(0.1)
				sim.Blows.strike(sim, dog, guard, "Укус", 1, 6, 3, false, {"type": "piercing"})
				await _wait(0.15)
			"whistled":
				view._aim["target"] = 0
				view.client.send_command("pet", {"spell": "hound", "order": "heel", "target": 0})
				await _wait(0.25)
			"hush":
				view._controls.use(3, true, view._aim)
				await _wait(0.45)
			"hurthound":
				_put(1, Vector3(-2.2, 0, 4.4), Vector3(4, 0, 3))
				await _wait(0.4)
		await _snap(shot)
	for shot: String in ["pact", "pacteyes", "beam", "beameyes", "strike", "beams", "hexed", "gloomhint", "gloom", "gloomin", "gloomblind", "suggest", "rays", "holdhint", "held", "rebuke", "forge", "blade", "book", "rite", "panel", "gifts"]:
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		var guard: Node = sim.actors[100]
		Engine.time_scale = 0.15
		view._first = shot.ends_with("eyes")
		_put(1, Vector3(-2.6, 0, 4.6), Vector3(4, 0, 3))
		_put(100, Vector3(3.4, 0, 3.2), Vector3(-3, 0, 4))
		_put(5, Vector3(-4.6, 0, 2.6), Vector3(4, 0, 3))
		hero.refill()
		hero.conc = {}
		hero.beams = {}
		hero.weapon = "beam"
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.gifts.assign(["agonizing", "repelling", "sight", "blade", "tome"])
		guard.hp = guard.max_hp
		guard.ailments.clear()
		guard.flee_until = 0
		sim.brains.clear()
		if shot in ["gloomin", "gloomblind"]:
			_put(1, Vector3(1.0, 0, 3.6), Vector3(4, 0, 3))
		if shot == "gloomblind":
			hero.gifts.assign(["agonizing", "repelling", "blade", "tome", "vigor"])
		if shot in ["blade", "book"]:
			_put(100, Vector3(-0.9, 0, 4.2), Vector3(-3, 0, 4))
			hero.weapon = "blade" if shot == "blade" else "flame"
			hero.forged = true
		if shot == "held":
			_put(110, Vector3(3.8, 0, 5.4), Vector3(-3, 0, 4))
		await _wait(0.35)
		await _look_at(guard.position + Vector3(0, 1.2, 0))
		await _wait(0.1)
		sim.dice._queue.clear()
		sim.dice.script_faces([15, 8, 15, 5, 5, 5, 15, 4, 4])
		match shot:
			"beam", "beameyes", "blade", "book":
				view._controls.attack(view._aim)
				await _wait(0.13)
			"strike":
				view._controls.attack(view._aim)
				await _wait(0.2)
			"beams":
				view._controls.attack(view._aim)
				await _wait(0.62)
			"hexed":
				view._controls.use(1, false, view._aim)
				await _wait(0.5)
			"gloomhint":
				view._controls.ability(2, false)
				await _wait(0.2)
			"gloom", "gloomin", "gloomblind":
				hero.repel = false
				view._controls.use_place(2, false, view._aim, view._place(2, false, view._aim, view._yaw))
				await _wait(0.8)
			"suggest":
				sim.dice._queue.clear()
				sim.dice.script_faces([2])
				view._controls.use(2, true, view._aim)
				await _wait(0.45)
			"rays":
				view._controls.use(3, false, view._aim)
				await _wait(0.13)
			"holdhint":
				view._controls.ability(3, true)
				await _wait(0.2)
			"held":
				sim.dice._queue.clear()
				sim.dice.script_faces([2, 2])
				view._controls.use_place(3, true, view._aim, view._place(3, true, view._aim, view._yaw))
				await _wait(0.4)
			"rebuke":
				hero.react = "first"
				hero.reaction_ready_at = 0
				sim.Warlock.rebuke(sim, hero, guard)
				await _wait(0.2)
			"forge":
				view._controls.use(4, false, view._aim)
				await _wait(0.3)
			"rite":
				hero.slots = [0, 0, 1]
				view.client.send_command("gift", {"id": "rite"})
				await _wait(0.6)
			"panel":
				view._abyss.toggle()
				await _wait(0.2)
			"gifts":
				view._abyss.toggle()
				view._abyss._page = "gifts"
				await _wait(0.2)
		await _snap(shot)
		view._abyss.close()
		if view._controls.held != 0:
			view._controls.drop_held()
	for shot: String in ["palms", "palmseyes", "burst", "bursteyes", "orbhint", "orb", "ballhint", "ball", "careful", "dreadhint", "dread", "breathhint", "exhale", "exhaleeyes", "unleash", "font", "crafts", "lent"]: # the sorcerer
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		var guard: Node = sim.actors[100]
		Engine.time_scale = 0.15
		view._first = shot.ends_with("eyes")
		var close := shot in ["breathhint", "exhale", "exhaleeyes", "lent", "dreadhint", "dread"]
		_put(1, Vector3(-0.4, 0, 4.4) if close else Vector3(-3.6, 0, 4.8), Vector3(4, 0, 3))
		_put(100, Vector3(2.8, 0, 3.4) if close else Vector3(4.6, 0, 3.0), Vector3(-3, 0, 4))
		_put(5, Vector3(3.2, 0, 4.9) if shot in ["ballhint", "careful"] else Vector3(-7.0, 0, 3.0), Vector3(4, 0, 3))
		hero.refill()
		hero.conc = {}
		hero.element = options.get("element", "fire")
		hero.craft.clear()
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.innate_until = 0
		guard.prone = false
		guard.hp = guard.max_hp
		guard.ailments.clear()
		guard.flee_until = 0
		sim.brains.clear()
		if shot == "lent":
			_put(5, Vector3(0.9, 0, 4.9), Vector3(4, 0, 3))
		if shot == "careful":
			hero.known.assign(["careful", "heightened"])
			hero.craft.assign(["careful"])
		if shot in ["breathhint", "exhale", "exhaleeyes"]:
			view._controls.use(2, false, {"target": 0, "ally": 1, "aim": hero.position, "rope": false, "blocked": false})
			await _wait(0.3)
			hero.attack_ready_at = 0
		await _wait(0.35)
		await _look_at(guard.position + Vector3(0, 1.2, 0))
		await _wait(0.1)
		sim.dice._queue.clear()
		sim.dice.script_faces([15, 8, 3, 5, 5, 5])
		match shot:
			"burst", "bursteyes":
				view._controls.attack(view._aim)
				await _wait(0.16)
			"orbhint":
				view._controls.ability(1, false)
				await _wait(0.2)
			"orb":
				view._controls.use(1, false, view._aim)
				await _wait(0.26)
			"ballhint", "careful":
				view._controls.ability(3, false)
				await _wait(0.2)
			"ball":
				view._controls.use(3, false, view._aim)
				await _wait(0.4)
			"dreadhint":
				view._controls.ability(3, true)
				await _wait(0.2)
			"dread":
				view._controls.use(3, true, view._aim)
				await _wait(0.4)
			"breathhint":
				view._controls.ability(2, false)
				await _wait(0.2)
			"exhale", "exhaleeyes":
				view._controls.use(2, false, view._aim)
				await _wait(0.3)
			"unleash":
				view._controls.use(2, true, view._aim)
				await _wait(0.4)
			"font":
				view._controls.ability(4, true)
				await _wait(0.2)
			"lent": # the breath is in a friend's chest
				view._controls.use(2, false, {"target": 0, "ally": 5, "aim": hero.position, "rope": false, "blocked": false})
				await _wait(0.5)
			"crafts":
				view._magic._page = "crafts"
				view._magic.refresh()
				await _wait(0.2)
		await _snap(shot)
		view._controls.held = 0
		view._marker.begin()
		view._marker.finish()
		view._magic.close()
	Engine.time_scale = 1.0
	view._first = false
	for shot: String in ["spell", "spelleyes", "book", "bookback", "run"]: # the open book and the raised page
		if shot not in shots:
			continue
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(2.6, 0, 3.4), Vector3(-3, 0, 4))
		view._first = shot == "spelleyes"
		await _look_at(server.sim.actors[100].position + Vector3(0, 1.2, 0))
		view._spoken.page = shot != "run"
		view._controls.magic_down = shot != "run"
		if shot in ["spell", "spelleyes"]:
			view._spoken.ability = "fire_bolt"
			view._spoken.note = "Слушаю…"
			view._spoken._note_left = 9.0
		if shot.begins_with("book"): # another player's view, close
			view._spoken.page = false
			view._controls.magic_down = false
			_put(4 if options["cls"] != "wizard" else 1, Vector3(0.2, 0, 4.4), Vector3(-3, 0, 4.5) if shot == "book" else Vector3(4, 0, 4.4))
			server.sim.actors[4].focus = true
			view._distance = 2.0
			await _look_at(Vector3(0.2, 1.15, 4.4))
		await _wait(0.5)
		await _snap(shot)
		view._spoken.ability = ""
		view._spoken.note = ""
		view._spoken.page = false
		view._controls.magic_down = false
	for shot: String in ["kin", "kineyes", "kinsheet", "gifthint", "gift", "giftside", "gifteyes"]: # a species and what its gift looks like; gift= names it
		if shot not in shots:
			continue
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		if sim.phase != "running":
			sim.game_master("start", {"scene": "yard"})
		sim.brains.clear()
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 4.5))
		_put(100, Vector3(1.0, 0, 4.2), Vector3(-3, 0, 4))
		_put(5, Vector3(-3.6, 0, 7.4), Vector3(2, 0, 4))
		_put(4, Vector3(-6, 0, 2.5), Vector3(2, 0, 3))
		view._first = shot.ends_with("eyes")
		view._distance = 3.4
		await _wait(0.6)
		var foe: Vector3 = sim.actors[100].position + Vector3(0, 1.2, 0)
		var gift: String = options["gift"]
		var spot: Vector3 = Vector3(0.6, 0.02, 6.4) if gift in ["step", "jaunt", "illusion"] else sim.actors[100].position + Vector3(0, 0.05, 0) if gift in ["faerie", "darkness"] else foe
		if shot.begins_with("kin"):
			if shot == "kinsheet":
				view._hud.toggle_sheet(view._sheet())
			if shot == "kin":
				view._shoulder = 0.0
				view._distance = 2.6
			await _look_at(foe)
			await _wait(0.3)
			await _snap(shot)
			view._shoulder = 0.55
			if shot == "kinsheet":
				view._hud.toggle_sheet("")
			continue
		hero.kin_used = {}
		hero.conc = {}
		hero.bonus_ready_at = 0
		hero.attack_ready_at = 0
		while view._blood.gift(view.hero()) != gift:
			view._controls.gift(KinView.GIFT, true)
		if shot == "giftside": # somebody else's eyes, from the side
			view.set_process(false)
			var eye := Camera3D.new()
			view.add_child(eye)
			eye.look_at_from_position(Vector3(-1.2, 1.9, 9.2), Vector3(-1.2, 1.1, 4.4))
			eye.make_current()
		await _look_at(spot)
		await _wait(0.5)
		if shot == "gifthint":
			view._controls.gift(KinView.GIFT, false)
			await _wait(0.5)
			await _snap(shot)
			view._controls.held = 0
			continue
		Engine.time_scale = 0.15
		sim.dice.script_faces([14, 6, 7, 8, 5, 6, 7])
		sim.command(1, "kin", {"id": gift, "target": 100, "aim": spot, "yaw": hero.yaw})
		await _wait(float(options["after"]))
		await _snap(shot)
		Engine.time_scale = 1.0
		view.set_process(true)
	if "settings" in shots:
		view._hud.set_menu(true)
		view._hud.open_settings()
		await _wait(0.3)
		await _snap("settings")
		view._hud.set_menu(false)
	if "pier" in shots:
		server.sim.game_master("lobby", {})
		await _wait(0.3)
		server.sim.game_master("start", {"scene": "mission"})
		server.sim.brains.clear()
		await _wait(0.6)
		if not master:
			_put(1, Vector3(-20.5, 0, -0.5), Map.MECHANIC)
			await _wait(0.3)
			view._capture(true)
			await _look_at(Map.MECHANIC + Vector3(0, 1.2, 0))
		await _wait(0.2)
		await _snap("pier")
	for shot: String in shots: # a situation: "sit_crane", or "card_crane" from the master's place
		if not shot.begins_with("sit_") and not shot.begins_with("card_"):
			continue
		var id := shot.get_slice("_", 1)
		var entry: Dictionary = preload("res://core/situations.gd").ALL[id]
		if server.sim.mission.scene != "mission":
			server.sim.game_master("lobby", {})
			server.sim.game_master("start", {"scene": "mission"})
			server.sim.brains.clear()
			server.sim.actors[101].hidden = 0
		server.sim.mission.stage = "gallery" if entry.has("at") and entry["at"][0].y > 3.0 else "yard"
		var stand: Vector3 = entry["at"][0] if entry.has("at") else Map.MECHANIC + Vector3(0, 0, 0.9)
		var thing: Vector3 = {"sailor": Vector3(-21.5, 0.4, 4.6), "crane": Vector3(-12.0, 3.0, -5.2), "thread": Vector3(8.4, 0.3, -12.6), "signal": Vector3(-6, 1.7, 8.8), "bells": Vector3(22.4, 5.7, 0),
			"bird": Vector3(19.6, 5.3, -8.0), "figure": Vector3(34.8, 5.4, 7.7), "tracks": Vector3(-14.2, 0, 1.6), "foam": Vector3(-34.5, -1.4, 0.2), "call": Vector3(-11.3, 1.6, 3.5)}.get(id, stand + Vector3(0, 1.2, 0))
		var back := (stand - thing) * Vector3(1, 0, 1)
		var hero := 1 if not master else 5
		_put(hero, stand + (back.normalized() * 0.9 if back.length() > 0.1 else Vector3(0.9, 0, 0.9)), thing)
		if server.sim.actors.has(4):
			_put(4, stand + Vector3(1.5, 0, 0.8), thing)
		await _wait(0.6)
		if master:
			server.sim.command(hero, "try", {"id": id})
			for i in int(entry.get("ticks", 0)) + 6:
				await physics_frame
			await _wait(0.5)
		else:
			view._capture(true)
			view._first = shot.ends_with("_eyes")
			await _look_at(thing)
			await _wait(0.3)
		await _snap(shot)
	for shot: String in shots: # things: "gear_ground", "gear_bag", "gear_fire", "gear_tools" (the master)
		if not shot.begins_with("gear_"):
			continue
		var gear := preload("res://sim/gear.gd")
		var items := preload("res://core/items.gd")
		var sim: Node = server.sim
		for id: int in sim.things.keys():
			sim.things.erase(id)
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(1.6, 0, 3.4), Vector3(-3, 0, 4))
		_put(5, Vector3(-1.2, 0, 6.4), Vector3(2, 0, 3))
		if shot == "gear_ground":
			var row := 0
			for kind: String in items.ALL:
				gear.add(sim, kind, 0, Vector3(-1.4 + 0.62 * (row % 9), 0, 2.6 + 0.75 * (row / 9)))
				row += 1
			_put(100, Vector3(9, 0, -6), Vector3(4, 0, 3))
			_put(5, Vector3(-6, 0, 7), Vector3(2, 0, 3))
			gear.add(sim, "caltrops", 0, Vector3(-2.4, 0, 2.0))["spread"] = 1
		else:
			for kind: String in ["ring_protection", "cloak_protection", "longsword_1", "shield_1", "luckstone", "alchemist_fire", "acid", "potion_heroism", "healer_kit"]:
				if items.fits(kind, options["cls"], Stocks.slots_of(options["cls"]) != [0, 0, 0]):
					gear.add(sim, kind, 1, Vector3.ZERO, 2 if items.ALL[kind].has("stack") else 1)
			for thing: Dictionary in gear.of(sim, 1).slice(0, 2):
				thing["worn"] = true
			if sim.actors.has(1):
				gear.refit(sim, sim.actors[1])
		_put(4, Vector3(-4.0, 0, 5.2) if shot == "gear_bag" else Vector3(-1.0, 0, 0.6), Vector3(2, 0, 3))
		await _wait(0.5)
		if master:
			view._hud.toggle_tools()
			await _wait(0.4)
			await _snap(shot)
			continue
		view._capture(true)
		await _look_at(Vector3(1.2, 0.2, 3.6) if shot == "gear_ground" else sim.actors[100].position + Vector3(0, 1.1, 0))
		if shot == "gear_bag":
			view._gear.open()
		elif shot == "gear_fire":
			sim.command(1, "item", {"do": "use", "id": gear.of(sim, 1).filter(func(thing: Dictionary) -> bool: return thing["kind"] == "alchemist_fire")[0]["id"], "target": 100, "rope": false, "aim": Vector3.ZERO})
			gear.kindle(sim, sim.actors[100])
			await _wait(1.0)
		await _wait(0.4)
		await _snap(shot)
		view._gear.close()
	for shot: String in shots: # "wonder_ask" (the player), "wonder_card" (the master), "wonder_haste", "wonder_scrolls"
		if not shot.begins_with("wonder_"):
			continue
		var gear := preload("res://sim/gear.gd")
		var items := preload("res://core/items.gd")
		var sim: Node = server.sim
		for id: int in sim.things.keys():
			sim.things.erase(id)
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(1.6, 0, 3.4), Vector3(-3, 0, 4))
		if sim.actors.has(5):
			_put(5, Vector3(-1.2, 0, 5.4), Vector3(4, 0, 3))
		await _wait(0.4)
		if master:
			sim.attended = true
			sim.command(5, "propose", {"about": "", "text": "Стой. Мы пришли помочь", "spell": options.get("spell", "zone_of_truth"), "target": 100})
			await _wait(0.8)
			await _snap(shot)
			continue
		view._capture(true)
		await _look_at(sim.actors[100].position + Vector3(0, 1.1, 0))
		if shot == "wonder_ask":
			view._hud.open_ask("Предложить своё действие", "Что делает герой? Enter — мастеру, Esc — отмена", view._wonders())
			for i in 4:
				view._hud._turn_page(1)
		elif shot == "wonder_haste":
			for id: int in [1, 5]:
				if sim.actors.has(id):
					preload("res://sim/scrolls.gd").quicken(sim, sim.actors[id], 0)
			_put(5, Vector3(0.2, 0, 2.0), Vector3(8, 0, 2.0))
			_put(100, Vector3(9, 0, -6), Vector3(4, 0, 3))
			await _look_at(Vector3(1.5, 1.0, 2.6))
			for i in 14:
				sim.set_input(5, Vector2(0, -1), sim.actors[5].yaw, false)
				await physics_frame
		elif shot == "wonder_scrolls":
			var row := 0
			for kind: String in items.ALL:
				if items.ALL[kind].has("list") or kind in ["potion_speed", "boots_speed"]:
					gear.add(sim, kind, 0, Vector3(-1.6 + 0.7 * (row % 5), 0, 3.0 + 0.9 * (row / 5)))
					row += 1
			_put(100, Vector3(9, 0, -6), Vector3(4, 0, 3))
			_put(5, Vector3(-6, 0, 7), Vector3(2, 0, 3))
			await _look_at(Vector3(0.2, 0.2, 3.4))
			await _wait(0.5)
		await _wait(0.2)
		await _snap(shot)
		view._hud.close_ask()
	if "busy" in shots or "words" in shots: # text=1.3: the largest letters of the settings
		root.content_scale_factor = float(options.get("text", "1.0"))
		_put(1, Vector3(-3, 0, 4.5), Vector3(4, 0, 3))
		_put(100, Vector3(0.6, 0, 3.4), Vector3(-3, 0, 4))
		_put(5, Vector3(-4.6, 0, 5.0), Vector3(4, 0, 3)) # by the camera
		await _wait(0.4)
		await _look_at(server.sim.actors[100].position + Vector3(0, 1.2, 0))
		if "words" in shots: # several words over one foe, one after another, and a word over a friend by the camera
			for word: Array in [["-9", 0.0], ["метка", 0.25], ["сбит с ног", 0.4]]:
				await _wait(word[1])
				view._float_text(100, word[0], Color(1.0, 0.6, 0.4))
			view._float_text(5, "ошеломлён", Color(0.85, 0.7, 1.0))
			await _wait(0.1)
			await _snap("words")
		if "busy" in shots:
			Crowd.fill(view)
			await _wait(0.3)
			await _snap("busy")
			Crowd.leave(view)
	if "gallery" in shots:
		if server.sim.mission.scene != "mission":
			server.sim.game_master("lobby", {})
			server.sim.game_master("start", {"scene": "mission"})
			server.sim.brains.clear()
		server.sim.mission.stage = "gallery"
		server.sim.game_master("countdown", {})
		await _wait(0.4)
		server.sim.brains.clear()
		for id: int in server.sim.actors:
			if id == 102:
				_put(id, Map.ring_point(150.0), Map.ring_point(180.0))
			elif id <= 5:
				_put(id, Map.ring_point(172.0 + id * 5.0), Map.ring_point(150.0))
		await _wait(0.4)
		if not master:
			await _look_at(Map.ring_point(150.0) + Vector3(0, 2.0, 0))
		await _wait(0.2)
		await _snap("gallery")
	quit()
