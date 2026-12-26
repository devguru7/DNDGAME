extends "res://tests/test_view.gd"
## The situations in a real window over real sockets: the hint, the second choice, the
## journal, the master's card, and every event of every situation.

const S := preload("res://core/situations.gd")
const Clock := preload("res://core/clock.gd")
const Deeds := preload("res://view/situations_view.gd")
const HandRules := preload("res://core/hand.gd")
const Quiver := preload("res://sim/quiver.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "situation view server starts")
	await _hero(port)
	await _master(port)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _text() -> String:
	return _view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"]) # a window without a mouse asks to be clicked instead


## A short rest in the new way: the strip is on the screen of whoever sits here, master or player, and a broken one says why.
func _camp(sim: Node, disturb: Callable, words: String) -> void:
	sim.game_master("combat", {"value": "new"})
	sim.game_master("start", {"scene": "mission"})
	sim.brains.clear()
	var bar: Control = _view._hud.rest_bar
	await _until(func() -> bool: return _client.snap["phase"] == "running" and _client.snap["mission"].has("rest"))
	await _frames(2)
	t.check(not bar.visible, "no strip without a rest")
	t.check(sim.game_master("rest", {}) == "" and await _until(func() -> bool: return bar.visible), "the strip is there")
	t.check(bar.words.begins_with("Короткий отдых: ещё ") and bar.part < 0.1 and get_rect(bar).intersection(get_rect(_view._hud._prompt)).get_area() == 0.0, "it has just begun: %s, %.2f" % [bar.words, bar.part])
	disturb.call()
	t.check(await _until(func() -> bool: return not bar.visible and words in _view._hud._toast_text), "broken, and said why: %s" % _view._hud._toast_text)
	t.check(sim.game_master("rest", {}) == "" and await _until(func() -> bool: return bar.visible), "another one")
	sim.mission.rest_until = sim.tick + 1
	t.check(await _until(func() -> bool: return not bar.visible and _client.snap["mission"]["rest"] == [0, 1]), "over, one is gone")
	sim.game_master("lobby", {})
	sim.game_master("combat", {"value": "old"})
	await _until(func() -> bool: return _client.snap["phase"] == "lobby")


func get_rect(node: Control) -> Rect2:
	return Rect2(node.global_position, node.size) if node.visible else Rect2()


func _hero(port: int) -> void:
	await _join("fighter", "herocode", port)
	var sim: Node = _server.sim
	var seat: int = _client.seat
	await _camp(sim, func() -> void:
		sim.actors[seat].face_towards(Vector3(-40, 0, 0))
		sim.command(seat, "attack", {"target": 0, "aim": sim.actors[seat].eye() + Vector3(-3, 0, 0), "moment": sim.tick}), "сорван: %s бьёт" % sim.actors[seat].stats["name"])
	var hero: Node = sim.actors[seat]
	sim.game_master("start", {"scene": "mission"})
	sim.brains.clear()
	_view._capture(true)
	_put(seat, Map.MECHANIC + Vector3(0, 0, 1.4), Map.MECHANIC)
	t.check(await _until(func() -> bool: return _text().contains("осмотреть оправу линзы (Анализ")), "the hint names the thing, the skill and the bonus: %s" % _text())
	t.check(_text().contains("Shift+") and _text().contains("(1 из 3)"), "and says that there is more: %s" % _text())
	_press(KEY_E, true)
	t.check(await _until(func() -> bool: return _text().contains("понять, чего боится механик")), "Shift with the key turns to the next: %s" % _text())
	_press(KEY_E, true)
	_press(KEY_E, true)
	t.check(await _until(func() -> bool: return _text().contains("осмотреть оправу")), "and round again")
	t.check(_view._deeds._glints["sailor"][0].visible and not _view._deeds._glints["bells"][0].visible and not _view._deeds._glints["figure"][0].visible, "a glint over what is near, none over the rest")
	hero.use_inspiration = false
	sim.dice.script_faces([20])
	_press(KEY_E)
	t.check(await _until(func() -> bool: return hero.channel_kind == "sit:crest"), "the key starts it")
	t.check(await _until(func() -> bool: return _client.snap["mission"]["clues"].size() == 1, 400), "the note is in the journal")
	await _until(func() -> bool: return _text().contains("чего боится"))
	t.check(_view._sheet().contains("Эдмар Солт") and not _text().contains("осмотреть оправу"), "what is done is offered no more: %s" % _text())
	# The rope has its own use, and the squeaking chain is the second thing.
	_put(seat, Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 0.9), C.ROPE_POINT)
	if S.ALL["chain"]["at"][0].distance_to(hero.position) < S.reach("chain"):
		t.check(await _until(func() -> bool: return _text().contains("перерезать") and _text().contains("(1 из 2)")), "the rope first: %s" % _text())
		t.check(_text().contains("СЛ %d" % C.ROPE_BREAK_DC), "with today's number")
		sim.mission.deeds["chain"] = {"state": "won", "by": seat}
		t.check(await _until(func() -> bool: return _text().contains("СЛ %d" % C.WEAK_ROPE_DC) and not _text().contains("из 2")), "a weak strand is torn more easily: %s" % _text())
	# Something more urgent takes the key back.
	_put(seat, Map.MECHANIC + Vector3(0, 0, 1.4), Map.MECHANIC)
	await _until(func() -> bool: return _text().contains("чего боится"))
	hero.prone = true
	hero.stands_at = 0
	t.check(await _until(func() -> bool: return _view._deeds.chosen() == ""), "on the ground the key does not start a talk")
	hero.prone = false
	# Every story is told without a slip, whoever did it.
	for id: String in S.ALL:
		if S.ALL[id].has("built"):
			continue
		for success: bool in [true, false]:
			sim.emit("deed", {"actor": seat, "id": id, "success": success, "text": S.ALL[id]["win" if success else "lose"], "at": hero.position})
		sim.mission.deeds[id] = {"state": "won", "by": seat}
		if S.ALL[id].has("personal"):
			sim.mission.notes.append({"id": id, "text": S.ALL[id]["note"], "seats": [seat]})
		await _frames(2)
	sim.emit("mishap", {"actor": seat, "damage": 3})
	sim.emit("thread", {"actor": seat})
	sim.emit("deed", {"actor": 0, "id": "sailor", "success": false, "text": "Волна.", "at": Vector3.ZERO})
	await _frames(20)
	t.check(not _view._deeds._props["thread"].visible and _view._deeds._props["sailor"].visible and _view._deeds._props["sailor"].position.y > -0.2, "the thread is gone, the sailor stands on the planks")
	t.check(S.ALL.keys().all(func(id: String) -> bool: return not _view._deeds._glints.has(id) or not _view._deeds._glints[id][0].visible or S.ALL[id].has("again")), "nothing glints that is done")
	sim.mission.deeds["sailor"] = {"state": "lost", "by": 0}
	await _frames(10)
	t.check(not _view._deeds._props["sailor"].visible, "a lost one is not there")
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "yard"})
	await _frames(10)
	t.check(_view._deeds._props.values().all(func(prop: Node3D) -> bool: return not prop.visible), "the free fight has none of it")
	await _firm(sim, seat)
	await _strewn(sim, seat)
	await _senses(sim, seat)
	await _bells(sim)
	for result: String in ["wreck", "mirrors"]:
		var lines := Deeds.aftermath({"deeds": {"sailor": "won", "bird": "won"}}, result)
		t.check(lines.size() == 2 and lines[0].contains("жив") and lines[1].contains("шлюпки") == (result == "wreck"), "the epilogue remembers them: %s" % [lines])
	t.check(Deeds.aftermath({"deeds": {"sailor": "lost"}}, "wreck").size() == 2 and Deeds.aftermath({}, "mirrors").is_empty(), "and what was left undone")
	sim.game_master("lobby", {})
	sim.remove_hero(seat)
	await _leave()
	_server._seats.erase(seat)


## The countdown of the finale: told in words when it begins, and kept in minutes and seconds.
func _bells(sim: Node) -> void:
	sim.game_master("lobby", {})
	sim.game_master("start", {"scene": "mission"})
	sim.brains.clear()
	await _until(func() -> bool: return _client.snap["phase"] == "running" and _client.snap["mission"].get("stage", "") == "pier")
	await _frames(2)
	t.check(sim.game_master("countdown", {}) == "", "the countdown begins")
	sim.brains.clear()
	sim.game_master("pause", {})
	var told := "до третьего звона " + Clock.span(C.FINALE_TICKS)
	t.check(await _until(func() -> bool: return not _view._hud._lines.is_empty() and Array(_view._hud._lines).any(func(line: String) -> bool: return line.ends_with(told))), "the log says how long it is: %s, %s" % [told, _view._hud._lines])
	var whole := C.FINALE_TICKS / C.TPS
	for case: Array in [[whole, "%d:%02d" % [whole / 60, whole % 60]], [61, "1:01"], [60, "1:00"], [59, "0:59"], [1, "0:01"]]:
		sim.mission.finale_start = sim.tick - C.FINALE_TICKS + int(case[0]) * C.TPS
		t.check(await _until(func() -> bool: return _view._hud._clock == "До третьего звона " + case[1]), "%d s left are shown as %s: %s" % [case[0], case[1], _view._hud._clock])


## Why Shift with the shove would not throw the foe down: the hint and the server say the same.
func _firm(sim: Node, seat: int) -> void:
	sim.brains.clear()
	var guard: Node = sim.actors[100]
	var line := func() -> String: return _view._firm(_view._my_state(), _view.figures[100].data, _view._estimated_tick())
	_put(100, Vector3(-6.5, 0, 0.5), Vector3(-8.0, 0, 0.5))
	_put(seat, Vector3(-8.0, 0, 0.5), guard.position)
	await _frames(6)
	t.check(line.call() == "", "nothing is said of a foe who can be thrown down: " + line.call())
	guard.fall_out()
	sim.stand_up(guard)
	t.check(await _until(func() -> bool: return _view.figures[100].data["prone"]) and line.call() == "" and "лежит" in _view._condition(_view.figures[100].data, sim.tick), "one who lies is said to lie")
	t.check(await _until(func() -> bool: return line.call().contains("Враг крепко стоит: сбить можно через")), "up again, the foe stands firm: " + line.call())
	var firm: Dictionary = _view.figures[100].data
	t.check(_view._firm({"kind": "barbarian"}, firm, 0.0) != "" and _view._firm({"kind": "wizard"}, firm, 0.0) == "", "the barbarian is told too, those who do not shove are not")
	var told: Array = []
	_client.command_answered.connect(func(ok: bool, reason: String) -> void: told.append([ok, reason]))
	_press(KEY_1, true)
	t.check(await _until(func() -> bool: return not told.is_empty()) and not told[0][0] and str(told[0][1]).contains("Враг крепко стоит") and not guard.prone, "and the server answers the key with the same words: %s" % [told])
	guard.steady_until = sim.tick
	t.check(await _until(func() -> bool: return line.call() == ""), "when the time is out the line is gone")
	# In the new way there is one shove in an action, and that is said beforehand too.
	sim.combat = "new"
	t.rest(sim.actors[seat])
	sim.dice.script_faces([20])
	var keys := func() -> String: return _view._abilities(_view._my_state(), _view._estimated_tick())
	t.check(await _until(func() -> bool: return _view._aiming.new_way()) and line.call() == "" and "Толкнуть (Shift — сбить)" in keys.call(), "nothing is said before the first: %s" % keys.call())
	told.clear()
	_press(KEY_1)
	t.check(await _until(func() -> bool: return not told.is_empty()) and told[0][0] and await _until(func() -> bool: return line.call() == "\nТолчок — раз за действие, остался удар"), "after a shove the line over the foe: %s %s" % [told, line.call()])
	t.check("Толчок уже был" in keys.call(), "and the line of the keys: %s" % keys.call())
	told.clear()
	_press(KEY_1)
	t.check(await _until(func() -> bool: return not told.is_empty()) and not told[0][0] and "\n" + str(told[0][1]) == line.call(), "the server says the same: %s" % [told])
	sim.actors[seat].blows_until = sim.tick
	t.check(await _until(func() -> bool: return line.call() == ""), "with the end of the turn it is gone")
	# With only the action of the surge left, the line of a gift that is a spell waits, a breath does not.
	var gift := func(more: Dictionary) -> String:
		return _view._blood.key_line(_view._my_state().merged({"form": "", "attack_ready": 1090, "extra": 1150, "hands": 0, "blows": 0}, true).merged(more, true), 1000)
	t.check("Снаряд (3.0 с)" in gift.call({"kin": "tiefling", "line": "infernal"}) and " с)" not in gift.call({"kin": "dragonborn", "line": "red"}), "the line of a gift: %s" % gift.call({"kin": "tiefling", "line": "infernal"}))
	# Blows that throw down ask the same, and the sword says when it may spoil an attack again.
	var foe := firm.merged({"prone": false, "steady": 1090, "sapped": 0, "sap_at": 0}, true)
	var blows := [{"kind": "rogue", "trick": "trip"}, {"kind": "monk", "style": "topple"}, {"kind": "druid", "form": "wolf"}, {"kind": "warlock", "weapon": "blade", "pact": {"dooming": true}}]
	var others := [{"kind": "rogue", "trick": "poison"}, {"kind": "monk", "style": "push"}, {"kind": "druid", "form": "bear"}, {"kind": "warlock", "weapon": "beam", "pact": {"dooming": true}}, {"kind": "wizard"}]
	for mine: Dictionary in blows:
		t.check(_view._firm(mine, foe, 1000) == "\nВраг крепко стоит: сбить можно через 3 с" and _view._firm(mine, foe, 1090) == "" and _view._firm(mine, foe.merged({"prone": true}, true), 1000) == "", "%s is told of a firm foe" % mine)
	t.check(others.all(func(mine: Dictionary) -> bool: return _view._firm(mine, foe, 1000) == ""), "whose blow throws nobody down is not")
	foe.merge({"steady": 0, "sap_at": 1090}, true)
	for kind: String in ["fighter", "paladin"]:
		t.check(_view._firm({"kind": kind}, foe, 1000) == "\n" + HandRules.unsapped(1090, 1000) and _view._firm({"kind": kind}, foe, 1090) == "" and _view._firm({"kind": kind}, foe.merged({"sapped": 1050}, true), 1000) == "", "%s: the sword: %s" % [kind, _view._firm({"kind": kind}, foe, 1000)])
	t.check(_view._firm({"kind": "barbarian"}, foe, 1000) == "", "an axe spoils nothing")
	t.check(_view._firm({"kind": "wizard", "line": "hill", "blood": {"ready": true}}, firm.merged({"prone": false, "steady": 1090}, true), 1000) == "\nВраг крепко стоит: сбить можно через 3 с" \
		and _view._firm({"kind": "wizard", "line": "hill", "blood": {"ready": false}}, firm.merged({"prone": false, "steady": 1090}, true), 1000) == "", "a hill goliath with the gift ready is told, with the gift held back is not")
	await _boss(sim, seat, told)
	sim.combat = "old"
	t.rest(sim.actors[seat])
	await _until(func() -> bool: return not _view._aiming.new_way())
	foe["steady"] = 1090
	t.check(blows.all(func(mine: Dictionary) -> bool: return _view._firm(mine, foe, 1000) == ""), "in the old way they throw down whoever stands")


## A boss falls only to a run-up: the line over it says so until the hero has run up, and the server answers the key with the same.
func _boss(sim: Node, seat: int, told: Array) -> void:
	var hero: Node = sim.actors[seat]
	var at := Vector3(0, 0, 6)
	var boss: Node = sim._spawn_monster(104, "keeper", at, at - Vector3(1, 0, 0))
	sim.brains.clear()
	var line := func() -> String: return _view._firm(_view._my_state(), _view.figures[104].data, _view._estimated_tick())
	_put(seat, at - Vector3(1.8, 0, 0), at)
	hero.fresh_at = 0
	_view._yaw = -PI / 2
	t.rest(hero)
	hero.shoved = false
	var needs := "Босса валит только разбег: 3 м бегом прямо на него"
	t.check(await _until(func() -> bool: return _view.figures.has(104) and _view._aim.get("target", 0) == 104 and line.call() == "\n" + needs), "beside a boss: %s, %s" % [_view._aim.get("target", 0), line.call() if _view.figures.has(104) else ""])
	t.check(_view._firm({"kind": "druid", "form": "wolf"}, _view.figures[104].data, 1000) == "", "a wolf is not sent to run: its teeth do not throw down anybody so large")
	told.clear()
	_press(KEY_1, true)
	t.check(await _until(func() -> bool: return not told.is_empty()) and told[0] == [false, needs] and not boss.prone and hero.attack_ready_at <= sim.tick, "the server says the same, and takes nothing: %s" % [told])
	var figure: Node = _view.figures[104]
	t.check(figure._will.visible and figure._will.left == 3 and "воля 3 из 3" in _view._condition(figure.data, sim.tick) and not _view.figures[100]._will, "three marks under its name")
	for spent: int in [0, 3]: # its will turns the save, or there is none of it left
		boss.will_used = spent
		boss.position = at
		_put(seat, at - Vector3(5.6, 0, 0), at)
		t.rest(hero)
		hero.blows = 0
		hero.shoved = false
		hero.fresh_at = 0
		await _until(func() -> bool: return line.call() == "\n" + needs and figure._will.left == 3 - spent)
		told.clear()
		sim.dice._queue.clear()
		sim.dice.script_faces([1])
		for code: Key in [KEY_SHIFT, KEY_W]:
			_steer(code, true)
		var ran := await _until(func() -> bool: return line.call() == "" and _view._aim.get("target", 0) == 104 and hero.position.distance_to(at) < 2.0)
		_press(KEY_1, true)
		for code: Key in [KEY_SHIFT, KEY_W]:
			_steer(code, false)
		t.check(ran and await _until(func() -> bool: return not told.is_empty()) and told[0][0], "after a run the line is gone, and the key shoves: %s, %s" % [ran, told])
		t.check(boss.prone == (spent == 3) and boss.will_used == maxi(spent, 1), "down %s, the will spent %d" % [boss.prone, boss.will_used])
		if spent == 0:
			t.check(await _until(func() -> bool: return figure._will.left == 2) and "воля 2 из 3" in _view._condition(figure.data, sim.tick), "one mark goes out: %d" % figure._will.left)
			t.check(await _until(func() -> bool: return _view._hud._log.text.contains("воля босса — провал спасброска стал успехом, он устоял на ногах. Осталось 2 из 3")), "and the log says why: " + _view._hud._log.text.right(200))
			t.check((figure._will.get_child(2) as Label3D).modulate == figure._will.SPENT and (figure._will.get_child(1) as Label3D).modulate == figure._will.LIT, "the last one of the three")
	boss.daze_at = sim.tick + 150
	t.check(await _until(func() -> bool: return _view._firm({"kind": "monk", "style": "push", "stunning": true}, figure.data, sim.tick).begins_with("\nБосса ошеломить снова можно через ")), "a monk is told that it was stunned: " + _view._firm({"kind": "monk", "style": "push", "stunning": true}, figure.data, sim.tick))
	t.check(_view._firm({"kind": "monk", "style": "push", "stunning": false}, figure.data, sim.tick) == "", "who does not mean to stun is not")
	sim.dice._queue.clear()
	sim.actors.erase(104)
	boss.queue_free()
	_put(seat, Vector3(-8.0, 0, 0.5), Vector3.ZERO)
	await _until(func() -> bool: return not _view.figures.has(104))


func _steer(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Arrows on the floor, in the new way, before one who shoots none: they glint for nobody and have no name, the key takes them
## when there is nothing else here to do with it.
func _strewn(sim: Node, seat: int) -> void:
	var hero: Node = sim.actors[seat]
	sim.combat = "new"
	sim.things.clear()
	var floor_at := Vector3(-3, 0, 3.5) # out of reach of the crate, or its own offer comes into the prompt a few ticks later
	_put(seat, floor_at, floor_at + Vector3(0, 0, 3))
	Quiver.Gear.add(sim, "arrows", 0, floor_at + Vector3(0, 0, 0.5), 3)
	var rope := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 0.9)
	Quiver.Gear.add(sim, "arrows", 0, rope, 4)
	t.check(await _until(func() -> bool: return "поднять: Стрелы ×3" in _text()), "a fighter may take them for a friend: " + _text())
	t.check(_view._gear._lying.size() == 2 and _view._gear._lying.values().all(func(node: Node3D) -> bool: return not node.get_meta("label").visible and not node.get_meta("glint").visible), "nothing hangs over them")
	_press(KEY_E)
	t.check(await _until(func() -> bool: return hero.arrows == 3) and await _until(func() -> bool: return _text() == ""), "the key takes them: %d, %s" % [hero.arrows, _text()])
	_put(seat, rope, C.ROPE_POINT)
	t.check(await _until(func() -> bool: return "перерезать" in _text() and _view._gear._near.get("n", 0) == 4) and "Стрелы" not in _text(), "at the rope the key is for the rope: " + _text())
	t.check(not _view._gear.take(), "and does not take the arrows instead")
	hero.arrows = 0
	sim.things.clear()
	sim.combat = "old"
	await _until(func() -> bool: return not _view._aiming.new_way())


## What a foe knows of the heroes, over its name, and whether there is any hiding from it, beside the key.
func _senses(sim: Node, seat: int) -> void:
	sim.combat = "new"
	sim.guard_attacks = false
	t.check(await _until(func() -> bool: return _view._aiming.new_way()) and not _client.snap.has("watched"), "whoever cannot hide is not told")
	var kin: String = sim.actors[seat].kin
	sim.actors[seat].kin = "halfling"
	var guard: Node = sim.actors[100]
	guard.prone = false
	guard.windup_until = 0
	_put(100, Vector3(8, 0, 6), Vector3(20, 0, 6))
	_put(seat, Vector3(3, 0, 6), Vector3(8, 0, 6))
	sim.add_hero(7, "rogue")
	_put(7, Vector3(-10, 0, -8), Vector3.ZERO)
	sim.brains[100] = (load("res://sim/brain.gd") as Script).new()
	sim.brains[100].home = guard.position
	sim.brains[100].gaze = guard.yaw
	var mark := func() -> Label3D: return _view.figures[100]._senses
	var keys := func() -> String: return _view._abilities(_view.figures[7].data, _view._estimated_tick())
	t.check(await _until(func() -> bool: return _view.figures.has(7) and not _client.snap.get("watched", true)) and "Спрятаться    " in keys.call(), "behind its back nothing is said: " + keys.call())
	t.check(mark.call() == null or not mark.call().visible, "and nothing hangs over it")
	t.check(_view._blood.hiding() == " · помеха: кольчуга гремит", "the mail is told of beside the gift of hiding: " + _view._blood.hiding())
	_put(seat, Vector3(-4.6, 0, 0.5), Vector3(-3, 0, 0.5))
	t.check(await _until(func() -> bool: return "помеха: кольчуга гремит" in _text()), "and beside the crate: " + _text())
	_put(seat, Vector3(3, 0, 6), Vector3(8, 0, 6))
	sim.actors[seat].loud_until = sim.tick + 20
	t.check(await _until(func() -> bool: return mark.call() != null and mark.call().visible and mark.call().text == "? прислушивается"), "it listens")
	t.check(await _until(func() -> bool: return mark.call().visible and mark.call().text == "! заметил"), "it has noticed somebody")
	t.check(await _until(func() -> bool: return _client.snap["watched"]) and "Спрятаться (вас видят)" in keys.call(), "and there is no hiding: " + keys.call())
	t.check(await _until(func() -> bool: return not mark.call().visible), "the mark goes")
	sim.brains.clear()
	sim._remove(7)
	sim.actors[seat].kin = kin
	sim.guard_attacks = true
	sim.combat = "old"
	t.check(await _until(func() -> bool: return not _client.snap.has("watched") and not _view.figures.has(7)) and _view.watched() == "", "the old way says nothing of it")


func _master(port: int) -> void:
	await _join("fighter", "mastercode", port)
	var sim: Node = _server.sim
	sim.add_hero(9, "rogue", "Лев")
	sim.game_master("start", {"scene": "mission"})
	sim.brains.clear()
	sim.actors[9].use_inspiration = false
	await _frames(6)
	var judge: Node = _view._hud._judge
	sim.command(9, "propose", {"about": "", "text": "Свистну чайкам"})
	t.check(await _until(func() -> bool: return judge.visible and judge._title.text.contains("Свистну чайкам")) and not judge._planned.visible and not judge._story.visible, "a free idea comes without a plan")
	t.check(judge._win.get_item_metadata(judge._win.selected) == "none", "and with no consequence chosen")
	sim.game_master("reject", {"pid": sim.proposals.pending()[0]["id"], "note": ""})
	_put(9, Map.MECHANIC + Vector3(0, 0, 1.4), Map.MECHANIC)
	await _until(func() -> bool: return sim.command(9, "try", {"id": "crest"}) == "", 5)
	t.check(await _until(func() -> bool: return judge.visible and judge._title.text.contains("Осмотреть оправу"), 400), "the card of a situation: %s" % judge._title.text)
	t.check(judge._planned.visible and judge._planned.text.contains("Анализ СЛ 12") and judge._story.text.contains("Успех:") and judge._win.get_item_metadata(judge._win.selected) == "plan" and int(judge._dc.value) == 12, "with the plan on it: %s" % judge._planned.text)
	sim.dice.script_faces([20])
	judge._planned.pressed.emit()
	t.check(await _until(func() -> bool: return sim.mission.notes.size() == 1 and not judge.visible), "one press follows it")
	# The same card, changed by hand, and the switch that asks no more.
	sim.command(9, "try", {"id": "fear"})
	await _until(func() -> bool: return judge.visible, 300)
	judge._dc.value = 30
	judge._hidden.button_pressed = true
	judge._press("check")
	t.check(await _until(func() -> bool: return sim.mission.tried.has("fear")), "a harder number is the master's right")
	_view._hud.toggle_director()
	await _frames(4)
	var director: Node = _view._hud._director
	director._listing = true
	await _frames(6)
	t.check(director._clues.text.contains("Понять, чего боится механик · Проницательность 12 · не вышло: Лев"), "the list says who has tried: %s" % director._clues.text)
	var rest: Button = director._rest
	t.check(rest.text == "Короткий отдых группы" and not rest.disabled, "the old way counts no rests: " + rest.text)
	for case: Array in [[[0, 0], "осталось 2 из 2", false], [[0, 1], "осталось 1 из 2", false], [[0, 2], "осталось 0 из 2", true], [[99, 1], "отдыхает", true]]:
		var shown: Dictionary = _client.snap.duplicate(true)
		shown["mission"]["rest"] = case[0]
		director.refresh(shown, [])
		t.check(case[1] in rest.text and rest.disabled == case[2], "%s: %s" % [case[0], rest.text])
	director._hands_off.button_pressed = true
	t.check(await _until(func() -> bool: return sim.hands_off), "the switch reaches the server")
	sim.dice._queue.clear()
	sim.dice.script_faces([20, 20]) # he has been caught staring: two dice
	sim.command(9, "try", {"id": "talk"})
	t.check(await _until(func() -> bool: return sim.mission.talk == "told", 300) and sim.proposals.pending().is_empty(), "and then nobody is asked")
	sim.game_master("lobby", {})
	# The free fight: two foes give up one after the other, and only the second one ends it.
	sim.hands_off = false
	sim.game_master("spawn", {"what": "lookout", "place": -2, "at": Vector3(9, 0, 7.5)})
	sim.game_master("start", {"scene": "yard"})
	sim.actors[9].use_inspiration = false
	for id: int in [sim.GUARD_ID, sim.SPAWNED_ID]:
		var foe: Node = sim.actors[id]
		foe.order = "hold"
		foe.hp = foe.max_hp / 4
		foe.position = Vector3(-6, 0, 3)
		_put(9, Vector3(-8, 0, 3), foe.position)
		sim.actors[9].attack_ready_at = 0
		t.check(sim.command(9, "try", {"id": "yield"}) == "", "the hero demands it")
		await _until(func() -> bool: return judge.visible and judge._title.text.contains("Потребовать сдачи"), 300)
		sim.dice._queue.clear()
		sim.dice.script_faces([20])
		judge._planned.pressed.emit()
		t.check(await _until(func() -> bool: return foe.captured), "and gets it")
		foe.position = Vector3(9, 0, -7)
		await _frames(20)
		var last: bool = id == sim.SPAWNED_ID
		t.check(_view._hud._result.visible == last and _client.snap["phase"] == ("ended" if last else "running"), "the result is on the screen after the last one only")
	t.check(_view._hud._result_title.text.contains("последний враг сдался"), "it says how it was won: %s" % _view._hud._result_title.text)
	var offered: Array = _view._hud._result_buttons.get_children().filter(func(button: Node) -> bool: return button.visible).map(func(button: Node) -> String: return button.text)
	t.check(offered == ["Повторить", "В комнату"], "and what to do next: %s" % [offered])
	sim.game_master("lobby", {})
	sim.remove_hero(9)
	await _leave()
