extends "res://tests/test_view.gd"
## The same real window and sockets for the gifts of the species. A suite of its own only
## because it takes minutes and runs beside the others.

const Kin := preload("res://core/kin.gd")
const KinView := preload("res://view/kin_view.gd")


func run(tree: SceneTree) -> void:
	t = tree
	await _kins()


## The gifts of the species in the window: the key, the places it shows against the places
## the server uses, the camera, the lines and the log.
func _kins() -> void:
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := 24000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "species test server starts")
	var sim: Node = _server.sim
	var started := false
	for origin: String in ["human:savage", "elf:drow", "dwarf", "gnome:rock", "gnome:forest", "goliath:cloud", "goliath:hill", "halfling", "orc", "tiefling:infernal", "dragonborn:red"]:
		await _join("fighter", "herocode", port, origin)
		var seat: int = _client.seat
		var hero: Node = sim.actors[seat]
		t.check(seat > 0 and Kin.join(hero.kin, hero.line) == Kin.join.callv(Kin.split(origin)) and _view.figures[seat].origin == Kin.join(hero.kin, hero.line), "%s joins and is seen as such" % origin)
		if not started:
			started = true
			await _frames(3)
			t.check("Человек" in _view._hud._group.text, "the room names the species: %s" % _view._hud._group.text)
			_view._dress()
			t.check(_view._hud._wardrobe.origin == origin, "the wardrobe of the room shows it too")
			_view._dress()
			sim.game_master("start", {"scene": "yard"})
			for id: int in [110, 111]:
				sim.game_master("spawn", {"what": "lookout", "place": id - 110})
			sim.add_hero(20, "wizard", "Лев")
		sim.brains.clear()
		sim.phase = "running"
		for actor: Node in sim.actors.values():
			actor.max_hp = 9999
			actor.hp = 9999
		_put(seat, Vector3(-3, 0, 5), Vector3(5, 0, 5))
		_put(100, Vector3(1.0, 0, 5), Vector3(-3, 0, 5))
		_put(110, Vector3(2.6, 0, 6.6), Vector3(-3, 0, 5))
		_put(111, Vector3(-1.6, 0, 3.4), Vector3(-3, 0, 5))
		_put(20, Vector3(-0.6, 0, 6.2), Vector3(-3, 0, 5))
		sim.things.clear() # the row of the yard and the belts of those who have left
		_view._yaw = hero.yaw
		await _until(func() -> bool: return _view.figures.has(100) and _view.figures[100].position.distance_to(sim.actors[100].position) < 0.1 and _view.figures[seat].position.distance_to(hero.position) < 0.1)
		_view._first = true
		await _frames(4)
		var high: float = _view._camera.global_position.y - hero.position.y
		t.check(absf(high - Kin.body(hero.kin)["eyes"] * 1.1) < 0.08, "%s looks from %.2f m" % [origin, high])
		_view._first = false
		var gifts: Array = Kin.gifts(hero.kin, hero.line)
		var sheet: String = _view._sheet()
		t.check("· HP %d ·" % _view.hero()["max_hp"] in sheet and Kin.ALL[hero.kin]["hint"] in sheet and gifts.all(func(id: String) -> bool: return Kin.GIFTS[id]["name"] in sheet), "%s: the sheet tells of the species and its hit points" % origin)
		if gifts.is_empty():
			_press(KEY_G)
			t.check(_view._controls.held == 0 and _view._blood.resources(_view.hero(), 0.0).is_empty(), "a human has no key to press and no line about it")
			sim.dice._queue.clear()
			await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
			_put(100, hero.position + Vector3(1.2, 0, 0), hero.position)
			await _frames(12)
			sim.dice.script_faces([15, 2, 7])
			hero.attack_ready_at = 0
			hero.savage_at = 0
			_view._controls.strike()
			t.check(await _until(func() -> bool: return "Дикий атакующий: " in _log()), "the log tells of both throws")
			sim.remove_hero(seat)
			await _leave()
			_server._seats.erase(seat)
			continue
		t.check(Kin.GIFTS[gifts[0]]["name"] in _panel(), "%s: the panel names the gift: %s" % [origin, _panel()])
		for gift: String in gifts:
			t.check(_view._blood.gift(_view.hero()) == gift, "%s: Shift and the key go through the gifts in order, now %s" % [origin, _view._blood.gift(_view.hero())])
			t.check(_view._blood.TEXTS.has(gift), "%s has its line" % gift)
			await _use_gift(hero, gift)
			_press(KEY_G, true)
		t.check(_view._blood.gift(_view.hero()) == gifts[0], "%s: and come round" % origin)
		if gifts.size() > 1 and hero.kin == "dragonborn" or origin in ["elf:drow", "goliath:cloud", "gnome:forest"]:
			for gift: String in gifts.filter(func(id: String) -> bool: return Kin.GIFTS[id]["aim"] in ["place", "front"]):
				await _gift_hints(hero, gift)
		sim.remove_hero(seat)
		await _leave()
		_server._seats.erase(seat)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _log() -> String:
	return _view._hud._log.text


func _panel() -> String:
	return "\n".join(_view._blood.resources(_view.hero(), float(_server.sim.tick)))


## One press does what the gift says, and the screen tells about it.
func _use_gift(hero: Node, gift: String) -> void:
	var sim: Node = _server.sim
	_put(hero.id, Vector3(-3, 0, 5), Vector3(5, 0, 5)) # the last gift may have carried it next to somebody
	hero.kin_used = {}
	hero.kin_ready = false
	hero.conc = {}
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.reaction_ready_at = 0
	hero.temp_hp = 0
	sim.dice._queue.clear()
	var heard: Array = []
	var listen := func(event: Dictionary) -> void: heard.append(event["kind"])
	_client.event_received.connect(listen)
	await _until(func() -> bool: return _view.hero()["blood"]["used"].is_empty() and not _view.hero()["blood"]["ready"] and _view.hero()["bonus_ready"] <= sim.tick)
	var aim: String = Kin.GIFTS[gift]["aim"]
	if aim == "foe":
		_put(100, hero.position + Vector3(1.2 if gift == "touch" else 4.0, 0, 0), hero.position)
		await _until(func() -> bool: return _view.figures[100].position.distance_to(sim.actors[100].position) < 0.1)
		await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
	elif aim == "place":
		await _point_at(hero.position + Vector3(3.0, 0.02, 1.4))
	var said: Array = []
	var hear_all := func(ok: bool, reason: String) -> void: said.append(reason if not ok else "yes")
	_client.command_answered.connect(hear_all)
	_press(KEY_G)
	var wanted: Array = {"step": ["misty"], "jaunt": ["misty"], "faerie": ["faerie"], "darkness": ["darkness"], "stone_sense": ["tremor"], "illusion": ["sound"], "toy": ["toy"], "large": ["grow"],
		"rush": ["rush"], "fire_bolt": ["dart", "attack"], "cone": ["exhale", "blast"], "line": ["exhale", "blast"]}.get(gift, [])
	if Kin.GIFTS[gift].get("ready", false):
		await _until(func() -> bool: return _view.hero()["blood"]["ready"])
		t.check(hero.kin_ready and "наготове" in _panel(), "%s waits ready and the panel says so" % gift)
	elif gift == "hide": # nothing to hide behind out here: the refusal is read, too
		var answers: Array = []
		var hear := func(ok: bool, reason: String) -> void: answers.append([ok, reason])
		_client.command_answered.connect(hear)
		_press(KEY_G)
		t.check(await _until(func() -> bool: return not answers.is_empty()), "%s is answered: %s" % [gift, answers])
		_client.command_answered.disconnect(hear)
	else:
		var done := await _until(func() -> bool: return wanted.all(func(kind: String) -> bool: return kind in heard))
		t.check(done and not wanted.is_empty(), "%s: %s arrive, heard %s, said %s" % [gift, wanted, heard, said])
	if gift == "stone_sense":
		t.check(await _until(func() -> bool: return _view._blood._steps.has(100) and _view._blood._steps.has(110)), "the dwarf sees rings under the steps of the watch")
		t.check("Чувство камня" in _panel(), "and how long it lasts")
		hero.tremor_until = 0
		t.check(await _until(func() -> bool: return _view._blood._steps.is_empty()), "they are gone with the sense")
	elif gift == "toy":
		t.check(await _until(func() -> bool: return _view._blood._toys.size() == 1 and "шкатулк" in _view._blood.prompt(_view.hero())), "the box stands and offers the key")
		hero.bonus_ready_at = 0
		heard.clear()
		_press(KEY_E)
		t.check(await _until(func() -> bool: return "sound" in heard), "the ordinary key winds it: heard %s, said %s, near %s, chosen %s" % [heard, said, _view._gear._near, _view._deeds.chosen()])
	elif gift == "large":
		t.check(await _until(func() -> bool: return _view.hero()["large"] > 0 and _view._predictor.body.radius == 0.6 and _view.figures[hero.id]._body.scale.x > 1.4), "the figure and the predicted body grow")
		t.check("Великанский рост" in _panel(), "the panel counts the time")
		hero.bonus_ready_at = 0
		_press(KEY_G)
		t.check(await _until(func() -> bool: return _view.hero()["large"] == 0 and _view._predictor.body.radius < 0.5), "another press brings the own size back")
	_client.command_answered.disconnect(hear_all)
	_client.event_received.disconnect(listen)


## A place shown for a gift and what the server makes of the same press.
func _gift_hints(hero: Node, gift: String) -> void:
	var sim: Node = _server.sim
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var stands := {100: Vector3(1.0, 0, 5), 110: Vector3(2.6, 0, 6.6), 111: Vector3(-1.6, 0, 3.4), 20: Vector3(-0.6, 0, 6.2)}
	while _view._blood.gift(_view.hero()) != gift:
		_press(KEY_G, true)
	var heard: Array = []
	var listen := func(event: Dictionary) -> void: heard.append(event)
	_client.event_received.connect(listen)
	var agreed := 0
	var refused := 0
	var touched := 0
	for i in 24:
		for id: int in stands:
			_put(id, stands[id], hero.position)
			sim.actors[id].hp = 9000
			sim.actors[id].prone = false
		_put(hero.id, Vector3(-3, 0, 5), Vector3(5, 0, 5))
		hero.kin_used = {}
		hero.conc = {}
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		sim.hazards.clear()
		await _until(func() -> bool: return _view.figures[hero.id].position.distance_to(hero.position) < 0.02 and _view.hero()["conc"] == "" and _view.figures[100].position.distance_to(sim.actors[100].position) < 0.02)
		var at := Vector3(dice.randf_range(-8, 8) if i % 6 else 34.0, dice.randf_range(0.0, 2.0) if i % 4 == 0 else 0.05, dice.randf_range(-4, 9))
		var yaw := dice.randf_range(-PI, PI)
		if gift in ["cone", "line"] and i % 3: # most of them towards the crowd
			yaw = -PI / 2 + dice.randf_range(-0.9, 0.9)
		var aim := {"aim": at, "target": 0, "ally": 0}
		var shown: Dictionary = _view._place(KinView.GIFT, false, aim, yaw)
		hero.yaw = dice.randf_range(-PI, PI)
		sim.dice._queue.clear()
		heard.clear()
		var reason: String = sim.command(hero.id, "kin", {"id": gift, "target": 0, "aim": shown["aim"], "yaw": float(shown["yaw"])})
		if shown["reason"] != "" or reason != "":
			agreed += int(shown["reason"] != "" and reason != "")
			if (shown["reason"] != "") != (reason != ""):
				print("  hint and server differ: %s at %s from %s: '%s' / '%s'" % [gift, at, hero.position, shown["reason"], reason])
			refused += 1
			continue
		if gift in ["jaunt", "step"]:
			agreed += int(hero.position.distance_to(shown["aim"]) < 0.05)
			if hero.position.distance_to(shown["aim"]) >= 0.05:
				print("  hint and server differ: %s to %s, shown %s, landed %s" % [gift, at, shown["aim"], hero.position])
			continue
		var kind: String = {"cone": "blast", "line": "blast", "faerie": "faerie", "illusion": "sound", "darkness": "darkness"}[gift]
		await _until(func() -> bool: return heard.any(func(event: Dictionary) -> bool: return event["kind"] == kind))
		var event: Dictionary = heard.filter(func(entry: Dictionary) -> bool: return entry["kind"] == kind)[0]["data"]
		if not event.has("victims"):
			agreed += 1
			continue
		var struck: Array = (event["victims"] as Array).map(func(victim: Dictionary) -> int: return victim["actor"])
		var promised: Array = shown["ids"].duplicate()
		struck.sort()
		promised.sort()
		agreed += int(struck == promised)
		touched += struck.size()
	t.check(agreed == 24, "%s: the hint and the server agree %d of 24" % [gift, agreed])
	t.check(refused > 0 or gift in ["cone", "line", "jaunt"], "%s: with places out of reach among them (%d)" % [gift, refused]) # a leap always finds a nearer place
	t.check(touched > 0 or gift not in ["cone", "line", "faerie"], "%s: %d creatures caught" % [gift, touched])
	_client.event_received.disconnect(listen)
