extends "res://tests/test_reach.gd"
## The new way of fighting in a real window: what the screen says of the blow under the crosshair
## is what the server makes of the same press, from both cameras.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const HandView := preload("res://view/hand_view.gd")
const Controls := preload("res://view/controls.gd")
const Figure := preload("res://view/figure.gd")
const Motion := preload("res://view/motion.gd")
const Settings := preload("res://view/settings.gd")

const OTHER := 110


## A window without a screen never gets the mouse to itself: everything else of the real thing.
class Held extends "res://view/controls.gd":
	func _captured() -> bool:
		return true


func run(tree: SceneTree) -> void:
	t = tree
	_words()
	_clips()
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := 24000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	for kind: String in ["fighter", "ranger"]:
		await _join(kind, "herocode", port)
		var hero: Node = _server.sim.actors[_client.seat]
		if _server.sim.phase == "lobby":
			_server.sim.game_master("combat", {"value": Combat.NEW})
			_server.sim.game_master("start", {"scene": "yard"})
			_server.sim.game_master("spawn", {"what": "lookout", "place": 1})
		_server.sim.brains.clear()
		_server.sim.minds.clear()
		await _duel(hero)
		await _led(hero, kind)
		if kind == "fighter":
			await _two(hero)
			await _old(hero)
		await _leave()
		_server._seats.clear()
		_server.sim.remove_hero(hero.id)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _words() -> void:
	var foe := {"open": 50}
	for case: Array in [["perfect", 60.0, "удар: идеально ×1,3"], ["perfect", 40.0, "удар: идеально ×1,3 · враг открыт: крит"], ["clean", 60.0, "удар: чисто"], ["clean", 40.0, "удар: чисто · враг открыт: в середину будет крит"], ["", 40.0, "мимо тела: удар выйдет вскользь или в воздух"]]:
		t.check(HandView.promise(case[0], foe, case[1]) == case[2], "'%s' at %.0f: %s" % [case[0], case[1], HandView.promise(case[0], foe, case[1])])
	var blow := {"hit": true, "clean": "poor", "share": 70, "hide": 80, "ac": 15, "crit": false, "damage": 4, "off": 20}
	t.check(HandView.told(blow) == "вскользь ×0,7 · броня КД 15 ×0,8" and HandView.verdict(blow)[0] == "вскользь -4", HandView.told(blow))
	blow.merge({"clean": "perfect", "share": 130, "hide": 100, "ac": 13, "crit": true}, true)
	t.check(HandView.told(blow) == "идеально ×1,3 · крит · броня КД 13 не мешает" and HandView.verdict(blow)[0] == "КРИТ -4", HandView.told(blow))
	blow.merge({"clean": "clean", "share": 100, "crit": false}, true)
	t.check(HandView.told(blow) == "чисто · броня КД 13 не мешает" and HandView.verdict(blow)[0] == "-4", HandView.told(blow))
	blow["hit"] = false
	t.check(HandView.told(blow) == "мимо: на 20° в стороне" and HandView.verdict(blow)[0] == "мимо", HandView.told(blow))
	t.groups_done += 1


## Every hand that strikes at arm's length shows the four strokes apart, and none where the server names none.
func _clips() -> void:
	for case: Array in [["fighter", "", ["backslash", "slash", "judge", "thrust"]], ["paladin", "", ["backslash", "slash", "judge", "thrust"]], ["rogue", "", ["backslash", "slash", "judge", "thrust"]],
			["warlock", "", ["backslash", "slash", "judge", "thrust"]], ["druid", "", ["backslash", "slash", "judge", "thrust"]], ["barbarian", "", ["backslash", "mow", "chop", "thrust"]],
			["ranger", "curved", ["backslash", "reap", "judge", "thrust"]], ["ranger", "straight", ["slash", "backslash", "judge", "thrust"]],
			["bear", "", ["claw_left", "claw", "", ""]], ["wolf", "", ["bite", "bite", "bite", "bite"]], ["monk", "kick", ["kick", "kick", "kick", "kick"]]]:
		var figure := Figure.new()
		if case[0] in ["bear", "wolf"]:
			figure.build("druid", "", case[0])
		else:
			figure.build(case[0])
		t.root.add_child(figure)
		figure.set_process(false)
		var ghost := Figure.new() # a reflection repeats it
		ghost.build(figure.kind, "", figure.form)
		figure.add_child(ghost)
		ghost.set_process(false)
		figure.echoes.append(ghost)
		var strokes := Hand.STROKES.keys()
		for i in 4:
			for again in 2: # the arm does not take turns of its own
				figure.swing(case[1], strokes[i])
				var clip: String = figure._motion.playing()
				t.check(clip == case[2][i] if case[2][i] != "" else clip.begins_with("claw"), "%s %s, %s: %s" % [case[0], case[1], strokes[i], clip])
				t.check(ghost._motion.playing() == clip, "%s %s, %s: the reflection too" % [case[0], case[1], strokes[i]])
				if case[0] not in ["bear", "wolf", "monk"]:
					t.check(figure._motion._other_hand == (case[1] == "straight") and Motion.CLIPS.has(clip), "%s %s: with the hand that holds the blade" % [case[0], case[1]])
					var turn: float = (Motion.CLIPS[clip][2][1]["Torso"].y - Motion.CLIPS[clip][0][1]["Torso"].y) * (-1.0 if case[1] == "straight" else 1.0)
					t.check(turn < 0.0 if strokes[i] == "left" else turn > 0.0 if strokes[i] == "right" else true, "%s %s, %s: the chest turns after the blade" % [case[0], case[1], strokes[i]])
		if case[0] == "paladin":
			figure.smite("divine", "left")
			t.check(figure._motion.playing() == "backslash", "a smite comes from where it was led")
		figure.free()
	var frame := {"RightArm": Vector3(1, 2, 3), "LeftForearm": Vector3(4, 5, 6), "RightItem": Vector3(7, 0, 0), "Torso": Vector3(0.1, 0.2, 0.3)}
	t.check(Motion._mirrored(frame) == {"LeftArm": Vector3(1, -2, -3), "RightForearm": Vector3(4, -5, -6), "OffItem": Vector3(7, 0, 0), "Torso": Vector3(0.1, -0.2, -0.3)}, "the other hand is a reflection: %s" % Motion._mirrored(frame))
	var motion := Motion.new()
	for other: bool in [false, true]:
		var pose := {}
		motion.play("thrust", other)
		motion._lay(pose, "thrust", 0.05)
		t.check(pose.has("OffItem") == other and pose.has("RightItem") != other, "and that is the hand that moves: %s" % pose)
	t.groups_done += 1


## Moves the mouse by so many points in a few steps, the way the window hears it, and says where the look ought to be.
func _drag(by: Vector2, steps := 4) -> Vector2:
	var look := Vector2(_view._yaw, _view._pitch)
	for i in steps:
		var event := InputEventMouseMotion.new()
		event.relative = by / steps
		_view._unhandled_input(event)
		var speed: float = Controls.MOUSE_SPEED * float(Settings.read("mouse")) * (Controls.PRECISE_SPEED if _view._controls.precise else 1.0)
		look = Vector2(wrapf(look.x - by.x / steps * speed, -PI, PI), clampf(look.y - by.y / steps * speed * (-1.0 if Settings.read("invert") else 1.0), -1.1, 0.7))
	return look


func _click(button := MOUSE_BUTTON_LEFT, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	_view._unhandled_input(event)


## Real movements of the mouse and a press: what is sent, what the server tells, what is seen of it,
## and that the look goes exactly where it always has.
func _led(hero: Node, kind: String) -> void:
	var sim: Node = _server.sim
	_view._controls = Held.new()
	_view._controls.setup(_view)
	var inverted: bool = Settings.read("invert")
	for case: Array in [
			# points of the mouse, upside down, with the closer look, seconds before the press, stroke
			[Vector2(60, 5), false, false, 0.0, "left"], [Vector2(-60, -20), false, false, 0.0, "right"], [Vector2(10, 60), false, false, 0.0, "over"], [Vector2(0, -60), false, false, 0.0, "thrust"],
			[Vector2(0, 60), true, false, 0.0, "thrust"], [Vector2(0, -60), true, false, 0.0, "over"], [Vector2(40, 0), false, true, 0.0, "left"],
			[Vector2(6, 0), false, false, 0.0, "thrust"], [Vector2.ZERO, false, false, 0.0, "thrust"], [Vector2(60, 0), false, false, 0.25, "thrust"]].slice(0, 99 if kind == "fighter" else 3):
		var name := "%s, the mouse by %s%s%s, %.2f s before" % [kind, case[0], ", upside down" if case[1] else "", ", closer" if case[2] else "", case[3]]
		Settings.values["invert"] = case[1]
		_view._pitch = -0.2
		hero.attack_ready_at = 0
		await _until(func() -> bool: return _view._my_state()["attack_ready"] == 0, 60)
		await _point(hero, sim.actors[GUARD], 0.0)
		_view._aiming._sway.clear()
		if case[2]:
			_click(MOUSE_BUTTON_RIGHT)
		var look := _drag(case[0])
		t.check(Vector2(_view._yaw, _view._pitch).is_equal_approx(look), "%s: the look is at %.4f, %.4f, not %s" % [name, _view._yaw, _view._pitch, look])
		if case[3] > 0.0:
			await t.create_timer(case[3]).timeout
		hero.nick_at = sim.tick + 9999
		var blade: String = _view._aiming.blade_now(_view._aim)
		_client._last_message = {}
		_click()
		var sent: Dictionary = _client._last_message.get("data", {})
		t.check(_client._last_message.get("kind", "") == "attack" and sent.get("stroke", "") == case[4], "%s: %s is sent" % [name, sent])
		t.check(_view.figures[hero.id]._motion.playing() == HandView.clip(case[4], kind, blade), "%s: seen at once: %s" % [name, _view.figures[hero.id]._motion.playing()])
		t.check(await _until(func() -> bool: return hero.attack_ready_at > sim.tick, 60) and hero.stroke == case[4], "%s: the server has it: %s" % [name, hero.stroke])
		if case[2]:
			_click(MOUSE_BUTTON_RIGHT, false)
	Settings.values["invert"] = inverted
	# The mouse to and fro is no stroke; a wild client is refused by the same server.
	_view._aiming._sway.clear()
	_drag(Vector2(80, 0))
	_drag(Vector2(-78, 0))
	t.check(_view._aiming.stroke(_view._aim) == "thrust", "to and fro")
	_drag(Vector2(60, 0))
	t.check(_view._aiming.stroke({"target": 0}) == ("" if kind == "ranger" else "left"), "a blow at the air has a side, an arrow has none, after the blades either")
	_view.master = true
	_view._body_id = GUARD
	t.check(_view._my_state()["kind"] == "guard" and _view._aiming.stroke(_view._aim) == "", "nor has a foe in the master's hands")
	_view.master = false
	_view._body_id = 0
	var answer := []
	var hear := func(ok: bool, reason: String) -> void: answer.append([ok, reason])
	_client.command_answered.connect(hear)
	for wrong: Array in [["backhand", "Такого взмаха нет"], [Vector2(1, 0), "Неверные данные команды"]]:
		_client.send_command("attack", {"target": GUARD, "stroke": wrong[0]})
		t.check(await _until(func() -> bool: return [false, wrong[1]] in answer, 60), "%s is refused: %s" % [wrong[0], answer])
	_client.command_answered.disconnect(hear)
	# The journal says it, and the figure makes the stroke the server tells of.
	await _point(hero, sim.actors[GUARD], 0.0)
	await _until(func() -> bool: return not _view._predictor.active() or hero.attack_ready_at <= sim.tick, 200)
	var told := {"actor": hero.id, "target": GUARD, "weapon": "Меч", "stroke": "left", "clean": "clean", "hit": true, "crit": false, "share": 100, "hide": 100, "ac": 13, "off": 6, "damage": 4, "faces": [1], "sides": 8, "damage_bonus": 3}
	t.check(_view._dice(told).begins_with("слева · чисто"), "the journal: %s" % _view._dice(told))
	told.merge({"series": true, "move": "curved" if kind == "ranger" else ""}) # a blow the press itself has not drawn
	for case: Array in [["attack", told], ["whiff", told], ["attack", told.merged({"smite": {"kind": C.SMITES.keys()[0], "free": true, "circle": 1, "faces": [1, 1], "damage": 2}})]]:
		_view.figures[hero.id]._motion.play("")
		_view._on_event({"kind": case[0], "tick": sim.tick, "data": case[1]})
		t.check(_view.figures[hero.id]._motion.playing() == "backslash", "and so does the figure, %s: %s" % [case[0], _view.figures[hero.id]._motion.playing()])
	t.groups_done += 1


## Turns until the crosshair passes the foe so many metres to the side of its middle.
func _point(hero: Node, foe: Node, side: float) -> void:
	var to: Vector3 = foe.position - hero.position
	var beside: float = (0.0 if _view._first else _view._shoulder) - side
	_view._yaw = atan2(-to.x, -to.z) + asin(clampf(beside / Vector2(to.x, to.z).length(), -1.0, 1.0))
	await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
	await _frames(1)


## Presses and returns what the server has told of the blow.
func _strike_now(hero: Node) -> Dictionary:
	var sim: Node = _server.sim
	hero.attack_ready_at = 0
	hero.vex_until = 0
	hero.nick_at = sim.tick + 9999
	sim.events.clear()
	_view._controls.attack(_view._aim)
	t.check(sim.command(hero.id, "attack", _client._last_message["data"]) == "", "the server takes the press")
	var told: Array = sim.events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")
	return told[0]["data"] if not told.is_empty() else {}


func _duel(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	guard.max_hp = 9999
	guard.hp = 9999
	await _stand(OTHER, Vector3(-8, 0, 6))
	await _stand(hero.id, Vector3(-1, 0, 6))
	await _stand(GUARD, Vector3(0.4, 0, 6))
	var seen := {}
	for first: bool in [true, false]:
		_view._first = first
		for pitch: float in [-0.9, 0.0]:
			_view._pitch = pitch
			for side: float in [0.0, 0.1, -0.25, 0.3, 0.55, -0.7, 1.0]:
				await _point(hero, guard, side)
				var aim: Dictionary = _view._aim
				var name := "%s, %s, %.1f down, %.2f m aside" % [hero.kind, "from the eyes" if first else "over the shoulder", pitch, side]
				t.check(aim.get("struck", 0) == GUARD, "%s: the blow is for the guard: %s" % [name, aim])
				var marked: bool = _view._hud._crosshair.modulate != Color.WHITE
				var told := _strike_now(hero)
				if side == 0.0 or not first and absf(side) > 0.5:
					t.check(aim["clean"] == ("perfect" if side == 0.0 else ""), "%s: what is seen is what is struck: %s" % [name, aim])
				seen[told.get("clean", "?")] = true
				t.check(told.get("clean", "?") == aim["clean"] if aim["clean"] != "" else told.get("clean", "?") in ["poor", ""], "%s: '%s' on the screen, '%s' on the server, %s and %s degrees" % [name, aim["clean"], told.get("clean", "?"), aim.get("off"), told.get("off")])
				t.check(absf(aim["off"] - told["off"]) <= 1.0, "%s: the same angle" % name)
				t.check(marked == (aim["clean"] != ""), "%s: the crosshair lights up only for a sure blow" % name)
	t.check(seen.size() == 4, "every kind of a blow was tried: %s" % [seen.keys()])
	_view._first = false
	t.groups_done += 1


## Two foes at hand: without anybody under the crosshair the blade is for the one closest to its line, not to the hero.
func _two(hero: Node) -> void:
	_view._first = true
	_view._pitch = 1.3
	await _stand(OTHER, Vector3(-0.6, 0, 7.0))
	await _point(hero, _server.sim.actors[GUARD], 0.0)
	t.check(_view._aim["target"] == GUARD and _view._aim["clean"] == "perfect", "the one before the hero: %s" % _view._aim)
	await _point(hero, _server.sim.actors[OTHER], 0.0)
	t.check(_view._aim["target"] == OTHER and _view._aim["clean"] == "perfect", "and the other, once looked at: %s" % _view._aim)
	# One at hand, the other far behind under the crosshair itself: the blade is for the first, the rest for the second.
	_view._pitch = 0.0
	await _stand(OTHER, Vector3(6, 0, 9))
	await _point(hero, _server.sim.actors[OTHER], 0.0)
	var aim: Dictionary = _view._aim
	t.check(aim["target"] == OTHER and aim["struck"] == GUARD and _strike_now(hero).get("target", 0) == GUARD, "the blow is for the one at hand: %s" % aim)
	# A post hides the second one from the hero, not from the camera over the shoulder: the first is still at hand.
	_view._first = false
	var post := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(0.2, 4, 0.2)
	post.add_child(box)
	post.collision_layer = C.SOLID
	_view.add_child(post)
	post.global_position = hero.position + (_server.sim.actors[OTHER].position - hero.position).normalized() * 0.7
	await _point(hero, _server.sim.actors[OTHER], 0.0)
	aim = _view._aim
	t.check(aim["target"] == OTHER and aim["struck"] == GUARD and not aim["blocked"], "nothing is in the way of the blow: %s" % aim)
	post.free()
	_view._first = false
	t.groups_done += 1


## The same window in the old way says nothing of it and sends what it always has.
func _old(hero: Node) -> void:
	_server.sim.combat = Combat.OLD
	await _until(func() -> bool: return _client.snap["combat"] == Combat.OLD, 60)
	await _point(hero, _server.sim.actors[GUARD], 0.0)
	var aim: Dictionary = _view._aim
	_view._controls.attack(aim)
	t.check(not aim.has("clean") and not aim.has("at") and _client._last_message["data"]["aim"] == aim["aim"], "the old way: %s" % aim)
	_drag(Vector2(60, 0))
	_view._controls.attack(aim)
	t.check(_client._last_message["data"].keys() == ["target", "rope", "brace", "aim"], "and never a stroke: %s" % _client._last_message["data"])
	_server.sim.combat = Combat.NEW
	await _until(func() -> bool: return _client.snap["combat"] == Combat.NEW, 60)
	t.groups_done += 1
