extends "res://tests/test_view_answers.gd"
## A blow at whoever leaves in a real window: the question comes as the guard walks off, says how the blow would land and
## shows its zone, and R strikes just so, where the player points.

const Clock := preload("res://core/clock.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	await _join("fighter", "herocode", port)
	var sim: Node = _server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.guard_attacks = false
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	_view._controls = Held.new()
	_view._controls.setup(_view)
	var hero: Node = sim.actors[_client.seat]
	sim.actors[GUARD].max_hp = 9999
	sim.gm_body = GUARD
	await _promised(hero)
	await _in_its_moment(hero)
	await _let_go(hero)
	await _with_a_rule(hero)
	await _backs_away(hero)
	await _leaps(hero)
	await _harpoon(hero)
	await _leave()
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## The guard at arm's length turns and walks off on its own feet: whether the player is asked.
func _walks_off(hero: Node) -> bool:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	hero.reaction_ready_at = 0
	guard.hp = 9999
	guard.sapped_until = 0
	guard.wish = Vector3.ZERO
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(0.5, 0, 6), Vector3(5, 0, 6))
	await _frames(6)
	await _point(hero, guard, 0.0)
	_heard.clear()
	t.check(not _question().visible and not _question().zone.is_visible_in_tree(), "nothing is asked while the guard stands")
	sim.set_input(GUARD, Vector2(1, 0), -PI / 2, false)
	return await _until(func() -> bool: return _question().visible, 60)


## From both cameras, pointed well, badly and past the guard: the words, the strip and the blow are one.
func _promised(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	var seen := {}
	for first: bool in [false, true]:
		_view._first = first
		for side: float in [0.0, 0.3, 0.6, 1.6]:
			var name := "%s, %.1f m aside" % ["from the eyes" if first else "over the shoulder", side]
			t.check(await _walks_off(hero), "%s: the question comes" % name)
			sim.replies[0]["until"] += 6000 # time enough to look at it
			await _until(func() -> bool: return not guard.moving and _view.figures[GUARD].position.distance_to(guard.position) < 0.005, 90)
			await _point(hero, guard, side)
			await _until(func() -> bool: return absf(_view._estimated_tick() - _client.snap["tick"]) < 3.0, 10)
			var blow: Dictionary = _view._aiming.chased()
			seen[blow["clean"]] = true
			t.check(_question().title == "R — ударить вслед" and _question().line == "уходит: %s · %s" % [guard.stats["name"], HandView.landing(blow["clean"])], "%s: %s" % [name, _question().line])
			t.check(_question().zone.visible and _question().zone.bands.size() == 3 and not _view._hud.zone.visible, "%s: its zone, and none of the left button, which does not get there" % name)
			var under: Array = _question().zone.bands.filter(func(band: Array) -> bool: return _question().zone.mark >= band[1] and _question().zone.mark <= band[2])
			t.check((under[-1][0] if not under.is_empty() else "") == blow["clean"], "%s: the mark is over '%s': %s" % [name, blow["clean"], under])
			_tap_r()
			_tap_r(false)
			await _over()
			await _frames(4)
			var told: Array = _told("attack")
			t.check(told.size() == 1 and told[0]["data"]["clean"] == blow["clean"] and absf(told[0]["data"]["off"] - blow["off"]) <= 1.0 and told[0]["data"]["stroke"] == "thrust", "%s: '%s' of %.1f degrees was promised: %s" % [name, blow["clean"], blow["off"], told])
			t.check((guard.hp < 9999) == (blow["clean"] != "") and hero.reaction_ready_at > 0 and not _question().visible, "%s: dealt and over" % name)
	t.check(seen.size() == 4, "every kind of a blow was tried: %s" % [seen.keys()])
	_view._first = false
	t.groups_done += 1


## Nobody helps the clock: R within the moment, and the mouse says which way the blade goes.
func _in_its_moment(hero: Node) -> void:
	t.check(await _walks_off(hero), "asked")
	t.check(_question().left > 0.3, "with %.2f of the moment left" % _question().left)
	_view._aiming._sway.clear()
	_view._aiming.sway(Vector2(0.2, 0))
	_tap_r()
	_tap_r(false)
	_client._last_message = {}
	_tap_r()
	_tap_r(false)
	t.check(_client._last_message.is_empty(), "a second press sends nothing")
	await _over()
	await _frames(4)
	var told: Array = _told("attack")
	t.check(told.size() == 1 and told[0]["data"]["hit"] and told[0]["data"]["stroke"] == "left" and "вдогонку" in told[0]["data"]["weapon"], "struck from the left: %s" % [told])
	t.check("вдогонку · слева · " in "\n".join(_view._hud._lines), "and it is in the journal")
	t.groups_done += 1


func _let_go(hero: Node) -> void:
	t.check(await _walks_off(hero), "asked")
	t.check(await _until(func() -> bool: return not _question().visible, 90) and not _question().zone.is_visible_in_tree(), "it goes by itself")
	_tap_r()
	_tap_r(false)
	await _frames(6)
	t.check(_view._hud._toast.text.begins_with("Сейчас отвечать не на что") and _told("attack").is_empty() and hero.reaction_ready_at == 0, "nobody was struck, and nothing is spent")
	t.groups_done += 1


## A setting that strikes by itself: told as a blow nobody has pointed.
func _with_a_rule(hero: Node) -> void:
	hero.asks = false
	hero.react = "attack"
	_view._floats._piles.clear()
	t.check(not await _walks_off(hero), "nothing is asked")
	var told: Array = _told("attack")
	t.check(told.size() == 1 and told[0]["data"].has("chance"), "struck by itself: %s" % [told])
	t.check("сила удара %d%%" % told[0]["data"]["chance"] in "\n".join(_view._hud._lines), "and the journal says how strongly")
	hero.asks = true
	t.groups_done += 1


## The guard has paid for its way out: the screen says so over its head, and there is no question.
func _backs_away(hero: Node) -> void:
	var sim: Node = _server.sim
	var figure: Node = _view.figures[GUARD]
	hero.asks = true
	hero.reaction_ready_at = 0
	sim.brains[GUARD] = preload("res://sim/brain.gd").new()
	sim.actors[GUARD].attack_ready_at = 0
	sim.actors[GUARD].wish = Vector3.ZERO
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(0.5, 0, 6), Vector3(-1, 0, 6))
	await _frames(6)
	t.check(not figure.backs and (figure._senses == null or not figure._senses.visible), "nothing over it before")
	t.check(sim.command(GUARD, "withdraw", {}) == "", "it may")
	t.check(await _until(func() -> bool: return figure.backs and figure._senses.visible and figure._senses.text == "отходит: вслед не ударить", 60), "said over its head")
	var asked := false
	for i in 30:
		sim.set_input(GUARD, Vector2(1, 0), PI / 2, false)
		await _frames(2)
		asked = asked or _question().visible
	t.check(not asked and sim.replies.is_empty() and sim.actors[GUARD].position.x > 2.5, "it is away and nobody was asked: %s" % sim.actors[GUARD].position)
	t.check("отходит: %s вслед не ударят" % Clock.HALF_ROUND in "\n".join(_view._hud._lines), "and the journal")
	t.check(await _until(func() -> bool: return not figure.backs and not figure._senses.visible, 60 + 2 * C.CUNNING_TICKS), "until it is over")
	sim.brains.clear()
	t.groups_done += 1


## The guard leaps at the hero: a circle on the floor, words in big letters, the strip for the block; it goes through the air and is
## drawn where the server has it in the end.
func _leaps(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	var figure: Node3D = _view.figures[GUARD]
	sim.brains[GUARD] = preload("res://sim/brain.gd").new()
	sim.guard_attacks = true
	guard.disengage_until = 0
	guard.attack_ready_at = 0
	guard.wish = Vector3.ZERO
	hero.react = "off"
	hero.asks = false
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	_put(GUARD, Vector3(4, 0, 6), Vector3(-1, 0, 6))
	await _frames(6)
	_heard.clear() # the blows before it are not what is waited for
	t.check(sim.command(GUARD, "leap", {}) == "", "it may")
	t.check(await _until(func() -> bool: return _view._hud._alarm.text == "ПРЫЖОК!  Прочь из круга", 60), "in big letters: " + _view._hud._alarm.text)
	var circles: Array = _view._scenery._hazards.keys().filter(func(id: String) -> bool: return id.begins_with("leap"))
	t.check(circles.size() == 1 and (_view._scenery._hazards[circles[0]] as Node3D).position.distance_to(hero.position) < 0.2, "the circle lies under the hero")
	t.check(await _until(func() -> bool: return figure.hop < -0.15, 60), "it crouches")
	t.check(await _until(func() -> bool: return _view._hud.block_bar.visible, 60), "the strip of the block")
	t.check(await _until(func() -> bool: return figure.hop > 0.3 and figure.position.x < 3.9, 60), "it is in the air")
	t.check(await _until(func() -> bool: return figure.hop == 0.0 and not _told("attack").is_empty(), 60) and _told("attack")[0]["data"]["weapon"] == "Прыжок стража" and "Прыжок стража" in "\n".join(_view._hud._lines), "it has landed, and the journal says what it was: %s, %s" % [_told("attack"), _view._hud._lines.slice(-3)])
	await _frames(20)
	t.check(figure.position.distance_to(guard.position) < 0.1 and _view._hud._alarm.text == "" and guard.position.distance_to(hero.position) < 1.3, "beside the hero: %s" % figure.position)
	sim.brains.clear()
	t.groups_done += 1


## The harpoon of the keeper: a narrow strip of a colour of its own, words in big letters only while the hero stands in it, the strip for
## the block; then the chain is seen, the journal says who was hauled, and the hero is drawn where the server has him.
func _harpoon(hero: Node) -> void:
	var sim: Node = _server.sim
	_put(GUARD, Vector3(-10, 0, -7), Vector3(-10, 0, 0))
	sim.gm_body = 0
	_put(hero.id, Vector3(-1, 0, 6), Vector3(5, 0, 6))
	var keeper: Node = sim._spawn_monster(GUARD + 5, "keeper", Vector3(6, 0, 6), Vector3(-1, 0, 6))
	sim.brains.erase(GUARD)
	sim.gm_body = keeper.id
	hero.hp = hero.max_hp
	await _until(func() -> bool: return _view.figures.has(keeper.id), 60)
	_heard.clear()
	t.check(sim.command(keeper.id, "harpoon", {}) == "", "it may")
	t.check(await _until(func() -> bool: return _view._hud._alarm.text == "ГАРПУН!  Шаг в сторону", 60), "in big letters: " + _view._hud._alarm.text)
	var strips: Array = _view._scenery._hazards.keys().filter(func(id: String) -> bool: return id.begins_with("harpoon"))
	t.check(strips.size() == 1, "its strip")
	var box: AABB = (_view._scenery._hazards[strips[0]] as MeshInstance3D).mesh.get_aabb()
	t.check(absf(box.size.z - 1.0) < 0.05 and absf(box.size.x - 9.0) < 0.05, "as wide and as long as it is dangerous: %s" % box)
	t.check(await _until(func() -> bool: return _view._hud.block_bar.visible, 60), "the strip of the block")
	t.check(await _until(func() -> bool: return not _told("hauled").is_empty(), 60) and "Гарпун подтянул" in "\n".join(_view._hud._lines), "who was hauled")
	await _frames(20)
	t.check(_view._hud._alarm.text == "" and absf(hero.position.x - 2.0) < 0.1 and _view.figures[hero.id].position.distance_to(hero.position) < 0.1, "and he is drawn there: %s, %s" % [hero.position, _view.figures[hero.id].position])
	t.groups_done += 1
