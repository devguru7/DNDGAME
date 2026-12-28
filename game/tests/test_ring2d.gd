extends "res://tests/test_at_hand2d.gd"
## The ring of all actions (view/ring.gd): it opens under the key held down, the hero walks and looks where he looked; what is chosen is
## done as by its own key, and no class has anything on it that the server would always refuse.

const Classes := preload("res://core/config.gd")
const Ring := preload("res://view/ring.gd")
const ALL := ["fighter", "barbarian", "rogue", "monk", "wizard", "priest", "bard", "druid", "paladin", "ranger", "sorcerer", "warlock"]

## What cannot be had in an open yard, but can behind a wall.
const ELSEWHERE := ["Вас видят: уйдите за укрытие или врагу за спину"]

var _answers: Array = []
var KINDS := ALL if OS.get_environment("KINDS") == "" else Array(OS.get_environment("KINDS").split(","))


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	for kind: String in KINDS:
		await _as(kind)
		_hero().react = "off"
		_hero().asks = false
		_client.command_answered.connect(func(ok: bool, reason: String) -> void: _answers.append([ok, reason]))
		if kind == "fighter":
			await _held_down()
		if kind == "wizard":
			await _by_click()
		await _all(kind)
	await _close()
	t.root.size = size
	t.groups_done += 1


func _moved(by: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _was + by
	event.global_position = event.position
	event.relative = by
	t.root.push_input(event, true)


## The mouse goes to this row of the ring.
func _to(name: String) -> bool:
	var ring: Control = _view.ring
	for i in ring.rows.size():
		if ring.rows[i]["name"] == name:
			ring._way = Vector2.ZERO
			var at: Vector2 = ring._cell(i).get_center() - ring.size / 2
			at.x = signf(at.x) * (Ring.INNER + Ring.BULGE)
			_moved(at)
			return ring.picked == i
	return false


func _held_down() -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	_others(20)
	await _join_mate(HERE + Vector3(3.4, 0, 0))
	await _on_body(FOE)
	await _rests()
	var yaw: float = _view._yaw
	_keys([KEY_TAB], true)
	await _until(func() -> bool: return _view.ring.visible, 60)
	t.check(_view.ring.visible and not _view._hud._sheet.visible and _view.ring.picked == -1, "held down it opens")
	var room := Rect2(Vector2.ZERO, _view.ring.size)
	for i in _view.ring.rows.size():
		var cell: Rect2 = _view.ring._cell(i)
		t.check(room.encloses(cell) and range(i).all(func(j: int) -> bool: return not cell.intersects(_view.ring._cell(j))), "%s is in the window and by itself" % _view.ring.rows[i]["name"])
	t.check(_to("Уклонение"), "the mouse chooses")
	_keys([KEY_S], true)
	var from: Vector3 = _hero().position
	var tick: int = _server.sim.tick
	await _until(func() -> bool: return _hero().position.distance_to(from) > 0.3, 60)
	_keys([KEY_S], false)
	t.check(_hero().position.distance_to(from) > 0.3 and _server.sim.tick > tick and _view.ring.visible, "he walks and time goes on")
	t.check(absf(angle_difference(yaw, _view._yaw)) < 0.6 and _view.pointer.frozen, "and looks where he looked")
	_client._last_message = {}
	_keys([KEY_TAB], false)
	t.check(_said().get("kind", "") == "elude" and not _view.ring.visible and not _view.pointer.frozen and not _view._hud._sheet.visible, "let go it is done: %s" % _said())
	# Nothing chosen, the right button, and a short press.
	for case: String in ["nothing", "right", "short"]:
		_client._last_message = {}
		_keys([KEY_TAB], true)
		if case != "short":
			await _until(func() -> bool: return _view.ring.visible, 60)
		if case == "right":
			_to("Отход")
			_button(_was, MOUSE_BUTTON_RIGHT)
			t.check(not _view.ring.visible, "the right button shuts it")
		_keys([KEY_TAB], false)
		t.check(_said().is_empty() and _view._hud._sheet.visible == (case == "short"), "%s: %s" % [case, _said()])
	_keys([KEY_TAB], true)
	_keys([KEY_TAB], false)
	t.check(not _view._hud._sheet.visible, "the sheet as before")
	# The same as the keys.
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	for pair: Array in [["Толкнуть", KEY_1, false], ["Сбить с ног", KEY_1, true], ["Зелье лечения", KEY_5, false], ["Помощь", KEY_E, false]]:
		await _place(HERE, HERE + Vector3(1.4, 0, 0))
		await _on_body(FOE)
		await _rests()
		_view.ring.open()
		var there := _to(pair[0])
		_client._last_message = {}
		_view.ring.close(true)
		var chosen := _said()
		var key := _tap(pair[1], pair[2])
		t.check(there and not chosen.is_empty() and chosen == key, "%s: %s, the key: %s" % [pair[0], chosen, key])
		await _rests()


## What needs a place is shown, and the left button agrees to it.
func _by_click() -> void:
	await _place(HERE, HERE + Vector3(5, 0, 0))
	await _on_body(FOE)
	_view._controls.hold(1, false)
	_view._controls.by_click = true
	await _frames(20)
	t.check(_view._controls.held == 1 and not _view._shown.is_empty(), "it waits without a key")
	var slots: Array = _hero().slots.duplicate()
	_button(_was)
	t.check(await _until(func() -> bool: return _view._controls.held == 0 and _hero().slots != slots, 60), "the left button lets it go: %s" % [_hero().slots])


## Every row of every class: somewhere the server agrees to it, or it opens a page.
func _all(kind: String) -> void:
	_others(20)
	if not _server.sim.actors.has(MATE):
		await _join_mate(HERE + Vector3(3.4, 0, 0))
	var left: Dictionary = {}
	await _ready_for("foe")
	_view.ring.open()
	for row: Dictionary in _view.ring.rows:
		left[row["name"]] = ""
	_view.ring.close()
	t.check(left.size() == _view.ring.rows.size() and left.size() >= 8, "%s: %d actions, each once" % [kind, left.size()])
	for near: String in ["foe", "far", "mate"]:
		for name: String in left.keys():
			await _ready_for(near)
			_view.ring.open()
			var there := _to(name)
			_answers = []
			_client._last_message = {}
			if name == "Рывок":
				_keys([KEY_D], true)
				await _until(func() -> bool: return _hero().wish.length() > 0.1, 30)
			_view.ring.close(true)
			if _view._controls.held != 0:
				await _frames(14)
				_button(_was)
				await _until(func() -> bool: return _view._controls.held == 0, 30)
			var opened: bool = _view._gear.panel.visible or _view._hud.asking() or _view._living.shown() or _view._tome.panel.visible or _view._hud.menu_open() or _view._magic._page != "" or _view._abyss._page != ""
			if _said().is_empty() and (opened or _view._aiming == null):
				left.erase(name)
			elif not _said().is_empty():
				await _until(func() -> bool: return not _answers.is_empty(), 40)
				if not _answers.is_empty() and (_answers[0][0] or _answers[0][1] in ELSEWHERE):
					left.erase(name)
				else:
					left[name] += " | %s %s" % [near, _answers]
			else:
				left[name] += " | %s nothing sent, there %s: %s, under the pointer %s, mate %s" % [near, there, _view._hud._toast_text, [_view._aim["target"], _view._aim["ally"]], [_server.sim.actors[MATE].hp, _server.sim.actors[MATE].dead, _server.sim.actors[MATE].position, _hero().position]]
			_keys([KEY_D], false)
			_view._hud.close_ask()
			_view._chatting = false
			_view._capture(true)
			_view._living.close()
			_view._magic.close()
			_view._abyss.close()
			_view._gear.panel.visible = false
	t.check(left.is_empty(), "%s: what the server never agreed to: %s" % [kind, left])


func _ready_for(near: String) -> void:
	var sim: Node = _server.sim
	var hero := _hero()
	hero.max_hp = 200
	hero.hp = 90
	hero.fresh_at = 0
	hero.dash_until = 0
	hero.disengage_until = 0
	hero.eluding_until = 0
	hero.form = ""
	hero.bonus_ready_at = 0
	hero.slot_lock_until = 0
	hero.surge_until = 0
	hero.prone = false
	if hero.kind == "fighter":
		hero.grip = "two"
	if hero.grappling != 0:
		sim.Powers.release(sim, hero)
	if not hero.conc.is_empty():
		sim.Powers.end_concentration(sim, hero, "choice")
	hero.potions = 3
	for stock: String in ["winds", "surges", "rages", "hatchets", "poise", "daggers", "verses", "sparks", "points", "lay"]:
		if stock in hero and hero.get(stock) is int:
			hero.set(stock, 5)
	for i in hero.slots.size():
		hero.slots[i] = 3
	sim.actors[FOE].hp = 9000
	sim.actors[FOE].prone = false
	sim.actors[FOE].steady_until = 0
	sim.actors[FOE].ailments.clear()
	hero.patient_until = 0
	hero.poise = mini(hero.poise, 2)
	hero.renewed = false
	var mate: Node = sim.actors[MATE]
	mate.max_hp = 200
	mate.hp = 100
	mate.dead = false
	mate.dying = false
	mate.prone = false
	mate.bardic_until = 0
	mate.ailments.clear()
	hero.ailments.clear()
	_put(_client.seat, HERE, HERE + Vector3(1, 0, 0))
	_put(FOE, HERE + Vector3(1.4 if near == "foe" else 6.0, 0, 0), HERE)
	_put(MATE, HERE + Vector3(-1.2, 0, 0), HERE)
	await _until(func() -> bool: return _still(FOE) and _still(MATE), 60)
	await _on_body(MATE if near == "mate" else FOE)
	await _rests()
