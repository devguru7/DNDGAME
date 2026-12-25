extends "res://tests/test_view.gd"
## Spells through the master and scrolls in real windows over real sockets: the page of
## the ask window, the master's card, the hint over a fallen friend, the friendly fire.

const Items := preload("res://core/items.gd")
const Gear := preload("res://sim/gear.gd")
const Book := preload("res://core/wonders.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "wonders view server starts")
	await _ask(port)
	await _card(port)
	await _papers(port)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _type(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	_view._hud._ask_text.gui_input.emit(event)


## The caster's window, while somebody sits at the master's place.
func _ask(port: int) -> void:
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	var seat: int = _client.seat
	var mage: Node = sim.actors[seat]
	sim.game_master("start", {"scene": "yard"})
	sim.things.clear()
	sim.brains.clear()
	sim.guard_attacks = false
	_put(seat, Vector3(-8, 0, 0), Vector3(-3, 0, 0))
	_put(100, Vector3(-4, 0, 0), Vector3(-8, 0, 0))
	_view._capture(true)
	await _point_at(sim.actors[100].position + Vector3(0, 1.2, 0))
	await _until(func() -> bool: return _view._aim["target"] == 100)
	var hud: Node = _view._hud
	_press(KEY_F)
	await _frames(2)
	t.check(hud._ask.visible and hud._ask_spell.visible and hud._ask_spell.text.contains("в книге"), "the window says there is a book: " + hud._ask_spell.text)
	var mine: Array = _view._wonders()
	t.check(mine.size() == preload("res://sim/wonders.gd").known("wizard").size() and mine.size() > 20, "the whole book of a wizard: %d" % mine.size())
	_type(KEY_DOWN)
	t.check(hud._ask_spell.text.begins_with(mine[0][1] + " · 1 из %d" % mine.size()), "an arrow opens the first page")
	_type(KEY_UP)
	_type(KEY_UP)
	t.check(hud._ask_spell.text.begins_with(mine[-1][1]), "and the book goes round")
	var fits := true
	for i in mine.size() + 1:
		_type(KEY_DOWN)
		await _frames(2)
		var box: Rect2 = hud._ask.get_global_rect()
		fits = fits and Rect2(Vector2.ZERO, t.root.get_visible_rect().size).encloses(box)
	t.check(fits, "every page fits the window")
	while not hud._ask_spell.text.begins_with(Book.ALL["charm_person"]["name"]):
		_type(KEY_DOWN)
	# Nobody at the table: the server says it plainly.
	hud._ask_text.text_submitted.emit("")
	t.check(await _until(func() -> bool: return hud._toast.text.contains("Мастера нет за столом")), "the refusal is seen: " + hud._toast.text)
	var master := Client.new()
	t.root.add_child(master)
	master.start("127.0.0.1", port, "mastercode", "fighter", "Мастер", null, "", "", "")
	t.check(await _until(func() -> bool: return sim.attended, 400), "a master comes")
	_press(KEY_F)
	await _frames(2)
	t.check(hud._ask_spell.text.contains("в книге"), "the window opens on its first page again")
	while not hud._ask_spell.text.begins_with(Book.ALL["charm_person"]["name"]):
		_type(KEY_DOWN)
	hud._ask_text.text_submitted.emit("Мы не враги")
	t.check(await _until(func() -> bool: return not sim.proposals.pending().is_empty()), "the card is on the server")
	var card: Dictionary = sim.proposals.pending()[0]
	t.check(card["spell"] == "charm_person" and card["text"] == "Мы не враги" and card["target"] == 100, "with the words, the spell and the foe in the crosshair: %s" % [card])
	t.check(mage.slots == Stocks.slots_of("wizard"), "nothing is paid yet")
	sim.dice.script_faces([2])
	master.send_command("check", {"pid": card["id"], "skill": "save", "dc": 12, "mode": 0, "hidden": false, "win": "charm_foe", "lose": "none", "note": ""})
	await _until(func() -> bool: return card["state"] == "rolled")
	master.send_command("apply", {"pid": card["id"]})
	t.check(await _until(func() -> bool: return sim.actors[100].has("charmed"), 400), "the guard fails his save and is charmed")
	sim.tick = maxi(sim.tick, mage.slot_lock_until)
	t.check(sim.command(seat, "propose", {"about": "", "text": "", "spell": "detect_magic", "target": 0}) == "" and sim.game_master("allow", {"pid": sim.proposals.pending()[0]["id"], "win": "none", "note": ""}) == "", "another")
	t.check(await _until(func() -> bool: return _view._my_state().get("conc", "") == "wonder:detect_magic") and _view.conc_name("wonder:detect_magic") == Book.ALL["detect_magic"]["name"], "the held spell has its name")
	await _frames(20)
	# Fire from paper: friends in it are named first, the second press is a decision.
	sim.add_hero(9, "rogue", "Лев")
	_put(9, sim.actors[100].position + Vector3(1.4, 0, 0.6), Vector3(-8, 0, 0))
	var fire := Gear.add(sim, "scroll_fireball", seat)
	mage.attack_ready_at = 0
	await _until(func() -> bool: return _view.figures.has(9) and _view._gear.bag().size() == 1)
	await _point_at(sim.actors[100].position + Vector3(0, 1.0, 0))
	await _frames(4)
	_press(KEY_6)
	await _frames(12)
	t.check(sim.things.has(fire["id"]) and hud._toast.text.begins_with("В огне окажутся: вы, Лев"), "the friend is named: " + hud._toast.text)
	_press(KEY_6)
	t.check(await _until(func() -> bool: return not sim.things.has(fire["id"])), "the second press reads it")
	sim.remove_hero(9)
	# In a beast's body the window has no book.
	master.leave()
	await _frames(5)
	master.queue_free()
	sim.game_master("lobby", {})
	sim.remove_hero(seat)
	await _leave()
	_server._seats.clear()


func _card(port: int) -> void:
	await _join("fighter", "mastercode", port)
	var sim: Node = _server.sim
	sim.add_hero(9, "priest", "Лев")
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.guard_attacks = false
	var judge: Node = _view._hud._judge
	await _until(func() -> bool: return sim.attended)
	t.check(sim.command(9, "propose", {"about": "", "text": "Кто тебя сюда поставил?", "spell": "zone_of_truth", "target": 100}) == "", "the priest asks")
	t.check(await _until(func() -> bool: return judge.visible) and judge._title.text.contains(Book.ALL["zone_of_truth"]["name"]) and judge._title.text.contains("Кто тебя сюда поставил?"), "the card names the spell and the words: " + judge._title.text)
	t.check(judge._story.visible and judge._story.text.begins_with(Book.ALL["zone_of_truth"]["card"]) and judge._story.text.contains("Отказ ничего не стоит"), "and what it does")
	t.check(judge._skill.get_item_metadata(judge._skill.selected) == "save" and judge._skill.get_item_text(judge._skill.selected) == "Спасбросок врага: Харизмы", "the save is offered at once: " + judge._skill.get_item_text(judge._skill.selected))
	sim.dice.script_faces([3])
	judge._press("check")
	t.check(await _until(func() -> bool: return sim.actors[9].slots[1] == 2), "one press rolls it and the slot is paid")
	t.check(await _until(func() -> bool: return judge._result.text.contains("Спасбросок врага")), "the result says who rolled: " + judge._result.text)
	judge._press("cancel")
	t.check(await _until(func() -> bool: return sim.actors[9].slots[1] == 3 and sim.actors[9].conc.is_empty()), "taken back, the slot returns")
	# A spell without a save: the choice is locked, a free idea after it is a free idea again.
	sim.tick = maxi(sim.tick, sim.actors[9].slot_lock_until)
	sim.command(9, "propose", {"about": "", "text": "", "spell": "speak_with_dead", "target": 0})
	await _until(func() -> bool: return judge.visible and judge._title.text.contains(Book.ALL["speak_with_dead"]["name"]))
	t.check(judge._skill.is_item_disabled(judge._skill.item_count - 1) and judge._skill.selected != judge._skill.item_count - 1, "no save for this one")
	judge._press("reject")
	t.check(await _until(func() -> bool: return sim.proposals.pending().is_empty()) and sim.actors[9].slots == Stocks.slots_of("priest"), "a refusal is free")
	sim.command(9, "propose", {"about": "", "text": "Помолюсь"})
	t.check(await _until(func() -> bool: return judge.visible and judge._title.text.contains("Помолюсь")) and not judge._story.visible, "words alone have no such lines")
	var box: Rect2 = judge.get_global_rect()
	t.check(Rect2(Vector2.ZERO, t.root.get_visible_rect().size).encloses(box), "the card is inside the window: %s" % box)
	sim.game_master("lobby", {})
	sim.remove_hero(9)
	await _leave()


func _papers(port: int) -> void:
	await _join("priest", "herocode", port)
	var sim: Node = _server.sim
	var seat: int = _client.seat
	var priest: Node = sim.actors[seat]
	sim.add_hero(9, "wizard", "Лев")
	sim.game_master("start", {"scene": "yard"})
	t.check(Gear.of(sim, 0).any(func(thing: Dictionary) -> bool: return thing["kind"] == "scroll_cure"), "the yard has a scroll for the reader")
	sim.things.clear()
	sim.brains.clear()
	sim.guard_attacks = false
	_put(seat, Vector3(-8, 0, 0), Vector3(-3, 0, 0))
	_put(9, Vector3(-8, 0, 1.3), Vector3(-3, 0, 0))
	_view._capture(true)
	Gear.add(sim, "scroll_fireball", seat)
	Gear.add(sim, "scroll_bless", seat, Vector3.ZERO, 2)
	Gear.add(sim, "scroll_revivify", seat)
	t.check(await _until(func() -> bool: return _view._gear.bag().size() == 3), "three scrolls")
	t.check(_view._gear.at_hand()["kind"] == "scroll_bless", "one not on the list never comes to hand")
	_view._gear.open()
	await _frames(3)
	var panel: Node = _view._gear.panel
	for thing: Dictionary in _view._gear.bag():
		panel._choose(thing["id"])
		var told := {"scroll_fireball": "Письмена не вашего класса", "scroll_bless": "Прочтёте без проверки", "scroll_revivify": "Прочтёте без проверки"}
		t.check(panel._change.text.begins_with(told[thing["kind"]]), "the bag says who reads it: " + panel._change.text)
	_view._gear.close()
	# A friend falls: the key is his while the minute lasts.
	sim.tick += 10
	sim.slay(sim.actors[9])
	t.check(await _until(func() -> bool: return _view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"]).contains("Свиток возрождения: поднять Лев")), "the hint: " + _view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"]))
	_press(KEY_6)
	t.check(await _until(func() -> bool: return not sim.actors[9].dead and sim.actors[9].hp == 1), "one key brings him back")
	t.check(await _until(func() -> bool: return not _view.figures[9].data["dead"] and not _view.figures[9]._collider.disabled), "and the body can be aimed at again")
	t.check(await _until(func() -> bool: return not _view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"]).contains("возрождения")), "the hint is gone")
	priest.attack_ready_at = 0
	await _until(func() -> bool: return _view._my_state().get("attack_ready", 0) <= sim.tick, 5)
	_press(KEY_6)
	t.check(await _until(func() -> bool: return priest.conc.get("kind", "") == "bless"), "and the next one is a blessing")
	# Haste: the state, the wake behind the heels, the end of it.
	sim.actors[9].slots = Stocks.slots_of("wizard")
	preload("res://sim/scrolls.gd").quicken(sim, priest, 0)
	t.check(await _until(func() -> bool: return is_instance_valid(_view._gear._trails.get(seat))), "light flies off the heels")
	t.check(await _until(func() -> bool: return _view._predictor.body.haste_until == priest.haste_until), "the player's own step knows of it")
	priest.haste_until = sim.tick + 3
	t.check(await _until(func() -> bool: return not is_instance_valid(_view._gear._trails.get(seat))), "and goes out in time")
	sim.game_master("lobby", {})
	sim.remove_hero(seat)
	sim.remove_hero(9)
	await _leave()
