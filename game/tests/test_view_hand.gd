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
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	for kind: String in ["fighter", "ranger", "bard", "rogue"]:
		await _join(kind, "herocode", port)
		var hero: Node = _server.sim.actors[_client.seat]
		if _server.sim.phase == "lobby":
			_server.sim.game_master("combat", {"value": Combat.NEW})
			_server.sim.game_master("start", {"scene": "yard"})
			_server.sim.game_master("spawn", {"what": "lookout", "place": 1})
		_server.sim.brains.clear()
		_server.sim.minds.clear()
		if kind in ["fighter", "ranger"]:
			await _duel(hero)
			await _shown(hero)
			await _led(hero, kind)
		else:
			hero.weapon = "sword" if kind == "rogue" else hero.weapon
		await _things(hero)
		if kind == "fighter":
			await _two(hero)
			await _by_a_foe(hero)
			await _old(hero)
		await _leave()
		_server._seats.clear()
		_server.sim.remove_hero(hero.id)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _words() -> void:
	var foe := {"open": 50, "dead": false, "captured": false, "ac": 13}
	for case: Array in [["perfect", 60.0, "удар: идеально ×1,3"], ["perfect", 40.0, "удар: идеально ×1,3 · враг открыт: крит"], ["clean", 60.0, "удар: чисто"], ["clean", 40.0, "удар: чисто · враг открыт: в середину будет крит"],
			["poor", 60.0, "удар: вскользь ×0,7"], ["poor", 40.0, "удар: вскользь ×0,7 · враг открыт: в середину будет крит"], ["", 60.0, "мимо: удар уйдёт в воздух"], ["", 40.0, "мимо: удар уйдёт в воздух · враг открыт: в середину будет крит"]]:
		var said := HandView.promise({"clean": case[0], "tilt": 0}, foe, case[1])
		t.check(said == case[2] + "\nброня лёгкая: не мешает", "'%s' at %.0f: %s" % [case[0], case[1], said])
	for case: Array in [[13, 0, "броня лёгкая: не мешает"], [15, 1, "броня средняя: урон ×0,8 · преимущество: зона шире"], [18, -1, "броня тяжёлая: урон ×0,65 · помеха: только по самому телу"]]:
		var said := HandView.promise({"clean": "clean", "tilt": case[1]}, foe.merged({"ac": case[0]}, true), 60.0)
		t.check(said.get_slice("\n", 1) == case[2] and not str(case[0]) in said, "AC %d, tilt %d: %s, and no number of it" % [case[0], case[1], said])
	t.check(HandView.promise_thing({"thing": "wicket", "clean": "poor", "tilt": 1}, 19) == "удар: вскользь ×0,7\nброня тяжёлая: урон ×0,65 · преимущество: зона шире" and HandView.promise_thing({"thing": "rope", "clean": "", "tilt": 0}, 11) == "мимо: удар уйдёт в воздух\nброня лёгкая: не мешает", "of a lock and a rope")
	t.check(HandView.promise_thing({"thing": ""}, 11) == "не достать: подойдите ближе" and HandView.promise_thing({}, 11) == "", "out of reach, and not by hand at all")
	t.check(HandView.promise({"at": Vector3.ZERO, "off": 3.0}, foe, 40.0) == "не видно: удар вслепую", "of the unseen neither the armor nor that it is open")
	var helpless := foe.merged({"ailments": [["paralyzed", 0, 0, ""]]})
	for clean: String in ["perfect", "poor", ""]:
		t.check(("беспомощен: крит" in HandView.promise({"clean": clean, "tilt": 0}, helpless, 60.0)) == (clean != ""), "any blow at the helpless is critical, '%s'" % clean)
	for case: Array in [[{}, 49.9, true], [{}, 50.0, false], [{"dead": true}, 40.0, false], [{"captured": true}, 40.0, false], [{"open": 0}, 40.0, false]]:
		t.check(HandView.opened(foe.merged(case[0], true), case[1]) == case[2], "open at %.1f with %s: %s" % [case[1], case[0], case[2]])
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
		t.rest(hero)
		var rested: int = sim.tick # a zero of an older snapshot is not this one: the last blow may still be on its way
		await _until(func() -> bool: return _client.snap["tick"] > rested and _view._my_state()["attack_ready"] == 0, 60)
		await _point(hero, sim.actors[GUARD], 0.0)
		_view._aiming._sway.clear()
		if case[2]:
			_click(MOUSE_BUTTON_RIGHT)
			t.check(await _until(func() -> bool: return _view._controls.precise, 60), "held, the right button brings the look closer")
		var look := _drag(case[0])
		t.check(Vector2(_view._yaw, _view._pitch).is_equal_approx(look), "%s: the look is at %.4f, %.4f, not %s" % [name, _view._yaw, _view._pitch, look])
		var moved := Time.get_ticks_msec() # by the clock on the wall, as the screen counts it: a timer of the game runs ahead after a slow frame
		while Time.get_ticks_msec() - moved < case[3] * 1000.0:
			await t.process_frame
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


## What stands under the crosshair about the foe; a window without the mouse asks for a click instead.
func _hint() -> String:
	return _view._about_foe(_view._my_state(), _client.snap["tick"])


## Turns until the crosshair passes the foe so many metres to the side of its middle.
func _point(hero: Node, foe: Node, side: float) -> void:
	await _point_past(hero, foe.position, side)


func _point_past(hero: Node, spot: Vector3, side: float) -> void:
	var to: Vector3 = spot - hero.position
	var beside: float = (0.0 if _view._first else _view._shoulder) - side
	_view._yaw = atan2(-to.x, -to.z) + asin(clampf(beside / Vector2(to.x, to.z).length(), -1.0, 1.0))
	await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
	await _frames(1)


## Presses and returns what the server has told of the blow.
func _strike_now(hero: Node) -> Dictionary:
	var sim: Node = _server.sim
	t.rest(hero)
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
	var number := 0
	for first: bool in [true, false]:
		_view._first = first
		for pitch: float in [-0.9, 0.0]:
			_view._pitch = pitch
			for side: float in [0.0, 0.1, -0.25, 0.3, 0.55, -0.7, 1.0]:
				var tilt: int = [0, 1, -1][number % 3] # seven sides: every one meets all three
				number += 1
				hero.vex_until = 0
				guard.shaken_until = sim.tick + 9999 if tilt == 1 else 0
				hero.sapped_until = sim.tick + 9999 if tilt == -1 else 0
				await _until(func() -> bool: return _client.snap.get("hand", {}).get(GUARD, [0, 9])[1] == tilt, 60)
				await _point(hero, guard, side)
				var aim: Dictionary = _view._aim
				var name := "%s, %s, %.1f down, %.2f m aside" % [hero.kind, "from the eyes" if first else "over the shoulder", pitch, side]
				t.check(aim.get("struck", 0) == GUARD, "%s: the blow is for the guard: %s" % [name, aim])
				var marked: bool = _view._hud._crosshair.modulate != Color.WHITE
				var told := _strike_now(hero)
				if side == 0.0 or not first and absf(side) > 0.5:
					t.check(aim["clean"] == ("perfect" if side == 0.0 else "poor" if tilt == 0 and absf(side) < 0.8 or tilt == 1 else ""), "%s: what is seen is what is struck: %s" % [name, aim])
				seen[told.get("clean", "?")] = true
				t.check(told.get("clean", "?") == aim["clean"], "%s: '%s' on the screen, '%s' on the server, %s and %s degrees" % [name, aim["clean"], told.get("clean", "?"), aim.get("off"), told.get("off")])
				t.check(absf(aim["off"] - told["off"]) <= 1.0, "%s: the same angle" % name)
				t.check(marked == (aim["clean"] != ""), "%s: the crosshair lights up only for a sure blow" % name)
				t.check(aim["tilt"] == tilt and int(told["adv"]) - int(told["dis"]) == tilt, "%s: tilted by %d, shown %s" % [name, tilt, aim["tilt"]])
	guard.shaken_until = 0
	hero.sapped_until = 0
	t.check(seen.size() == 4, "every kind of a blow was tried: %s" % [seen.keys()])
	_view._first = false
	t.groups_done += 1


## What is drawn: the strip under the crosshair, the open foe, and nothing of whom the hero does not see.
func _shown(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	var strip: Control = _view._hud.zone
	hero.vex_until = 0
	_view._pitch = -0.2
	var seen := {}
	for far: float in [1.4, 0.7]: # close by, the blow no longer reaches as far aside as the crosshair
		await _stand(GUARD, hero.position + Vector3(far, 0, 0))
		await _until(func() -> bool: return _client.snap["hand"].get(GUARD, [0, 9])[1] == 0, 60)
		for first: bool in [true, false]:
			_view._first = first
			for step in 25:
				_view._yaw = -PI / 2 + deg_to_rad(-60 + step * 5)
				await t.process_frame
				await t.process_frame
				var aim: Dictionary = _view._aim
				if not aim.has("zone"):
					t.check(not strip.visible, "nobody before the hero, no strip")
					continue
				var under := ""
				for band: Array in strip.bands:
					t.check(band[1] <= band[2], "from left to right: %s" % [strip.bands])
					if strip.mark >= band[1] and strip.mark <= band[2]:
						under = band[0]
				seen[under] = true
				t.check(strip.visible and strip.bands.size() == 3 and under == aim["clean"], "%.1f m, %s, turned by %d: the mark is over '%s', the blow is '%s': %s %s" % [far, first, -60 + step * 5, under, aim["clean"], strip.bands, strip.mark])
				if far > 1.0:
					t.check(absf(strip.mark) < 1.5, "the mark is under the crosshair: %.1f" % strip.mark)
	t.check(seen.size() == 4, "the mark has been over every part: %s" % [seen.keys()])
	_view._first = false
	await _stand(GUARD, Vector3(0.4, 0, 6))
	await _point(hero, guard, 0.0)
	# Open: on the body itself, in the words, and only as long as it is.
	var figure: Node = _view.figures[GUARD]
	t.check(not figure.open and not "ОТКРЫТ" in figure._label.text and _hint().ends_with("\nудар: идеально ×1,3\nброня средняя: урон ×0,8"), "before it strikes: %s" % _hint())
	sim.Threats.come_true(sim, guard, {"kind": "swing"})
	t.check(await _until(func() -> bool: return figure.open, 30) and "ОТКРЫТ" in figure._label.text and figure._coat == Figure.OPEN, "it has struck and is open: %s" % figure._label.text)
	await _frames(1)
	t.check("враг открыт: крит" in _hint(), "the hint too: %s" % _hint())
	t.check(await _until(func() -> bool: return not figure.open, 90) and not "ОТКРЫТ" in figure._label.text and figure._coat != Figure.OPEN and sim.tick >= guard.open_until - 3, "and closed again: %d of %d" % [sim.tick, guard.open_until])
	# In the dark: it is heard at hand, but not where, what it wears or that it is open.
	sim.actors[OTHER].conc = {"kind": "darkness", "until": sim.tick + 99999, "targets": [], "zone": {"at": guard.eye()}}
	guard.open_until = sim.tick + 9999
	t.check(await _until(func() -> bool: return not _client.snap["hand"].has(GUARD), 60), "the server says nothing of it")
	await _frames(2)
	var aim: Dictionary = _view._aim
	t.check(aim["struck"] == GUARD and not aim.has("clean") and not aim.has("zone") and not strip.visible and _view._hud._crosshair.modulate == Color.WHITE, "nor does the crosshair: %s" % aim)
	t.check(_hint().ends_with("\nне видно: удар вслепую") and not "открыт" in _hint(), "nor the words: %s" % _hint())
	t.check(not figure.visible, "nor the body")
	t.check(_strike_now(hero).has("clean"), "a blind blow is still a blow")
	sim.actors[OTHER].conc = {}
	guard.open_until = 0
	await _until(func() -> bool: return _client.snap["hand"].has(GUARD), 60)
	t.groups_done += 1


## A foe strikes: the journal says what part of the blow has come through and why, and in which way of fighting.
func _by_a_foe(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	for mode: String in [Combat.OLD, Combat.NEW]:
		sim.combat = mode
		await _until(func() -> bool: return _client.snap["combat"] == mode, 60)
		hero.hp = hero.max_hp
		guard.sapped_until = sim.tick + 9999
		_view._hud._lines.clear()
		sim.dice.script_faces([15, 15, 6] if mode == Combat.OLD else [6])
		sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
		sim.emit("whiff", {"actor": GUARD})
		await _until(func() -> bool: return "Удар стража" in "\n".join(_view._hud._lines), 60)
		var line := "\n".join(_view._hud._lines)
		var whole := int(sim.Powers.armor(sim, hero))
		var part := Hand.chance(5, whole, false, true)
		t.check(("сила удара %d%% · КД %d · помеха · 1d8 выпало 6 + 3 · урон %d" % [roundi(part * 100.0), whole, Hand.weighed(9, part)] in line) == (mode == Combat.NEW) and ("15 + 5 = 20 против КД" in line) == (mode == Combat.OLD), "%s: %s" % [mode, line])
		var words: Array = _view._floats._piles.get(GUARD, {"words": []})["words"].map(func(word: Dictionary) -> String: return word["label"].text)
		t.check(("мимо" in words) == (mode == Combat.NEW), "%s: over the foe whose blow you have left: %s" % [mode, words])
		t.check(_view._reaction_name({"kind": "wizard", "react": "save", "reaction_ready": 0}) == "Реакция: Щит, если " + ("удар может свалить" if mode == Combat.NEW else "спасёт"), "%s: what R is set to" % mode)
	sim.charms.append({"id": "mirror_image", "by": hero.id, "n": 1, "until": sim.tick + 9999, "targets": [hero.id], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 3})
	sim.dice.script_faces([6, 6, 6])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	sim.charms.clear()
	await _until(func() -> bool: return "мимо · по отражению" in "\n".join(_view._hud._lines), 60)
	t.check(_view._hud._lines[-1].ends_with("мимо · по отражению") and _view._floats._piles[hero.id]["words"].filter(func(word: Dictionary) -> bool: return word["label"].text == "отражение").size() == 1, "a blow into a reflection, said once: %s" % _view._hud._lines[-1])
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


## A rope and a lock: the screen says before the blow what the server makes of it; far away they do not
## take the blade from the foe at hand; what nobody points at is not found through a wall or behind the back.
func _things(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	guard.max_hp = 9999
	guard.hp = 9999
	hero.combo = 0
	await _stand(OTHER, Vector3(-8, 0, 6))
	await _stand(GUARD, Vector3(-4, 0, 8))
	for what: String in ["rope", "wicket"]:
		var spot: Vector3 = C.ROPE_POINT if what == "rope" else Map.BRACES[what]["point"]
		var by_hand: bool = what == "wicket" or hero.kind in ["fighter", "ranger"] # a needle does not cut hemp, and a bard only sings at it
		await _stand(hero.id, Vector3(spot.x, 0, spot.z + 1.2))
		for first: bool in [true, false]:
			_view._first = first
			for side: float in [0.0, 0.12, -0.3, 0.36] if by_hand else [0.0]:
				sim.rope_hp = 99
				sim.mission.braces["wicket"] = 99
				await _until(func() -> bool: return _client.snap.get("hand", {}).has(what) == by_hand, 60)
				await _point_past(hero, spot, side)
				_view._pitch = -0.1 if first else -0.35
				await _frames(1)
				_view._pitch = atan2(spot.y - _view._camera.global_position.y, Vector2(spot.x - _view._camera.global_position.x, spot.z - _view._camera.global_position.z).length())
				await _frames(1)
				var aim: Dictionary = _view._aim
				var name := "%s, %s, %s, %.2f m aside" % [hero.kind, what, "from the eyes" if first else "over the shoulder", side]
				t.check(aim["rope"] == (what == "rope" and hero.kind != "bard") and aim["brace"] == ("" if what == "rope" else what), "%s: under the crosshair: %s" % [name, aim])
				var lit: bool = _view._hud._crosshair.modulate != Color.WHITE
				if not by_hand:
					t.check(not aim.has("clean") and not _view._hud.zone.visible, "%s: not with that: %s" % [name, aim])
					t.check(hero.kind == "bard" or aim["thing"] == "" and not lit and _strike_now(hero).is_empty() and sim.rope_hp == 99, "%s: and nothing is promised" % name)
					continue
				t.check(aim.get("thing", "") == what and not aim["blocked"], "%s: the blow is for it: %s" % [name, aim])
				var under := ""
				for band: Array in _view._hud.zone.bands:
					if _view._hud.zone.mark >= band[1] and _view._hud.zone.mark <= band[2]:
						under = band[0]
				var words: String = _view._about_blow(_client.snap["tick"])
				t.check(_view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"]).ends_with("\n" + words), "%s: the keys and the blow are named together" % name)
				var drawn: String = _view._aiming.blade_now(aim)
				var told := _strike_now(hero)
				t.check(told.get("clean", "?") == aim["clean"] and under == aim["clean"] and lit == (aim["clean"] != ""), "%s: '%s' on the screen, '%s' under the mark, '%s' on the server" % [name, aim["clean"], under, told.get("clean", "?")])
				t.check(aim["clean"] == {0.0: "perfect", 0.12: "clean", -0.3: "poor"}.get(side, aim["clean"]), "%s: what is seen is what is struck" % name)
				t.check(told.has("stroke") and _client._last_message["data"].has("stroke") and words == HandView.promise_thing(aim, told["ac"]), "%s: told: %s, %s" % [name, words, told])
				t.check(hero.kind != "ranger" or told["weapon"] == {"curved": "Скимитар", "straight": "Короткий меч"}.get(drawn, ""), "%s: with the blade that is drawn: %s, %s" % [name, drawn, told])
	if hero.kind == "bard":
		t.groups_done += 1
		return
	# Far away under the crosshair, a foe at hand: the blade is for the foe, the rest of the aim for the rope.
	_view._first = true
	var here := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 4.0)
	await _stand(hero.id, here)
	await _stand(GUARD, here + Vector3(0.9, 0, -1.0))
	await _until(func() -> bool: return _client.snap["hand"].has(GUARD), 60)
	await _point_past(hero, C.ROPE_POINT, 0.0)
	_view._pitch = atan2(C.ROPE_POINT.y - _view._camera.global_position.y, 4.0)
	hero.combo = 0
	await _until(func() -> bool: return _view._my_state().get("combo", 0) == 0, 60)
	await _frames(1)
	var aim: Dictionary = _view._aim
	t.check(aim["rope"] and aim["target"] == 0 and aim["struck"] == GUARD and _view._aiming.blade_now(aim) == ("straight" if hero.kind == "ranger" else ""), "%s, a rope behind the foe: %s" % [hero.kind, aim])
	t.check(str(guard.stats["name"]) + ": " in _view._about_thing("Верёвка", 11, 2, _client.snap["tick"]) and not "КД" in _view._about_thing("Верёвка", 11, 2, _client.snap["tick"]), "%s: whom the blow is for" % hero.kind)
	var struck := _strike_now(hero)
	t.check(struck.get("target", 0) is int and struck.get("target", 0) == GUARD and struck["clean"] == aim["clean"], "%s: and the server strikes the foe: %s" % [hero.kind, struck])
	t.check(not _client._last_message["data"]["rope"], "%s: no rope is asked for" % hero.kind)
	await _stand(GUARD, Vector3(-4, 0, 8))
	await _frames(1)
	aim = _view._aim
	t.check(aim["rope"] and aim.get("thing", "?") == "" and _view._hud._crosshair.modulate == Color.WHITE and not _view._hud.zone.visible, "%s, only the rope, far away: %s" % [hero.kind, aim])
	# The lock from the other side of the wicket, and what hangs behind the back: only the old way finds them.
	var back := Vector3(Map.WICKET_BACK.x, 0, Map.WICKET_BACK.z - 0.6)
	for case: Array in [["the lock through the wicket", back, 0.0, "wicket"], ["the rope behind the back", Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 1.0), 0.0, "rope"]]:
		if hero.kind == "rogue" and case[3] == "rope":
			continue
		await _stand(hero.id, case[1])
		_view._yaw = PI
		_view._pitch = 0.7
		for mode: String in [Combat.OLD, Combat.NEW]:
			sim.combat = mode
			await _until(func() -> bool: return _client.snap["combat"] == mode, 60)
			await _frames(1)
			aim = _view._aim
			var found: bool = aim["rope"] or aim["brace"] != ""
			t.check(found == (mode == Combat.OLD) and not (aim["blocked"] and mode == Combat.NEW), "%s, %s, %s: %s" % [hero.kind, case[0], mode, aim])
	_view._first = false
	_view._pitch = -0.2
	await _stand(hero.id, Vector3(-1, 0, 6))
	await _stand(GUARD, Vector3(0.4, 0, 6))
	t.groups_done += 1


## The same window in the old way says nothing of it and sends what it always has.
func _old(hero: Node) -> void:
	_server.sim.combat = Combat.OLD
	await _until(func() -> bool: return _client.snap["combat"] == Combat.OLD, 60)
	await _point(hero, _server.sim.actors[GUARD], 0.0)
	var aim: Dictionary = _view._aim
	_view._controls.attack(aim)
	t.check(not _client.snap.has("hand") and not _view._hud.zone.visible and not "броня" in _hint() and not "удар:" in _hint() and not "мимо" in _hint(), "no strip and no words of it: %s" % _hint())
	t.check(not aim.has("clean") and not aim.has("at") and _client._last_message["data"]["aim"] == aim["aim"], "the old way: %s" % aim)
	_drag(Vector2(60, 0))
	_view._controls.attack(aim)
	t.check(_client._last_message["data"].keys() == ["target", "rope", "brace", "aim"], "and never a stroke: %s" % _client._last_message["data"])
	_server.sim.combat = Combat.NEW
	await _until(func() -> bool: return _client.snap["combat"] == Combat.NEW, 60)
	t.groups_done += 1
