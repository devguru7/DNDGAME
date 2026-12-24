extends "res://tests/test_reach.gd"
## The new way of fighting in a real window: what the screen says of the blow under the crosshair
## is what the server makes of the same press, from both cameras.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const HandView := preload("res://view/hand_view.gd")

const OTHER := 110


func run(tree: SceneTree) -> void:
	t = tree
	_words()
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
	_server.sim.combat = Combat.NEW
	await _until(func() -> bool: return _client.snap["combat"] == Combat.NEW, 60)
	t.groups_done += 1
