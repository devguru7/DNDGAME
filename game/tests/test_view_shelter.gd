extends "res://tests/test_view_block.gd"
## Words are written in a real window while a guard strikes: the chat and the word to the master close the hero, the figure and the
## line on the left say so, nobody is asked for R; the field closed, everything is as usual. The bag and the menu do nothing of the kind.

const Unaimed := preload("res://sim/unaimed.gd")
const Shelter := preload("res://sim/shelter.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	_view._controls = Held.new()
	_view._controls.setup(_view)
	var hero: Node = sim.actors[_client.seat]
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(0.6, 0, 6), Vector3(-1, 0, 6))
	await _frames(8)
	await _written(hero, KEY_T)
	await _written(hero, KEY_F)
	await _not_these(hero)
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _tap(code: Key) -> void:
	_press(code)
	await _frames(2)


func _side() -> String:
	return _view._hud._self.text


func _struck(hero: Node, asks: bool) -> Dictionary:
	hero.asks = asks
	hero.reaction_ready_at = 0
	hero.shield_until = 0
	hero.slots = [4, 3, 2]
	await _attacked(hero)
	hero.react = "off"
	await _over()
	await _frames(4)
	return _told("attack")[0]["data"]


func _written(hero: Node, key: Key) -> void:
	var sim: Node = _server.sim
	var plain: float = Unaimed.foreseen(sim, sim.actors[GUARD], hero, false)
	await _tap(key)
	t.check(_view._hud.asking(), "%s: the field is open" % OS.get_keycode_string(key))
	t.check(await _until(func() -> bool: return _view._my_state().get("shelter", "") == "soon", 60) and _view.SHELTERS["soon"] in _side() and not _view.figures[hero.id].calm, "it says when: " + _side())
	t.check(await _until(func() -> bool: return _view._my_state().get("shelter", "") == "words", 120) and _view.SHELTERS["words"] in _side() and _view.figures[hero.id].calm, "closed, and it can be seen: " + _side())
	var blow := await _struck(hero, true)
	t.check(blow["dis"] and blow["chance"] == roundi(plain * plain * 100.0) and not _view._hud.answer_bar.visible and hero.slots[0] == 4 and _told("reaction").is_empty(), "%d%% of %d%%, no question: %s" % [blow["chance"], roundi(plain * 100.0), blow])
	_view._hud._ask_text.text_submitted.emit("Держусь!" if key == KEY_T else "")
	t.check(await _until(func() -> bool: return not _view._my_state().has("shelter"), 60) and not _view._hud.asking() and not _view.figures[hero.id].calm and not "Вы пишете" in _side(), "the field is closed, and it is over: " + _side())
	t.check(sim.writing.is_empty() and sim.sheltered.is_empty(), "on the server too")
	await _attacked(hero)
	hero.reaction_ready_at = 0
	t.check(await _until(func() -> bool: return _view._hud.answer_bar.visible, 90), "and R is asked for again")
	await _over()
	await _frames(4)
	t.check(not _told("attack")[0]["data"]["dis"], "a blow as any other")
	hero.asks = true
	t.groups_done += 1


## What is closed with one key while running does not count.
func _not_these(hero: Node) -> void:
	for key: Key in [KEY_I, KEY_TAB, KEY_ESCAPE]:
		await _tap(key)
		await _frames(90)
		t.check(not _view._my_state().has("shelter") and _server.sim.writing.is_empty(), "%s: nobody writes" % OS.get_keycode_string(key))
		await _tap(key)
	t.check(hero.hp > 0, "the hero stands")
	t.groups_done += 1
