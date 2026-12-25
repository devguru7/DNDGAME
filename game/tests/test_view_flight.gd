extends "res://tests/test_view_hand.gd"
## Shooting in the new way in a real window: what the screen promises of the arrow, with its fall and the
## trembling hand, is what the server makes of the same press, from both cameras.

const ShotZone := preload("res://view/shot_zone.gd")
const Flight := preload("res://core/flight.gd")
const Aiming := preload("res://view/aiming.gd")
const Quiver := preload("res://sim/quiver.gd")

const LANE := -1.8 # z of a clear line over the yard, half a metre and more to each side
const WEST := -24.0


func run(tree: SceneTree) -> void:
	t = tree
	_said()
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	for kind: String in ["wizard", "rogue", "ranger", "warlock"]:
		await _join(kind, "herocode", port)
		var hero: Node = _server.sim.actors[_client.seat]
		if _server.sim.phase == "lobby":
			_server.sim.game_master("combat", {"value": Combat.NEW})
			_server.sim.game_master("start", {"scene": "yard"})
			_server.sim.game_master("spawn", {"what": "lookout", "place": 1})
		_server.sim.brains.clear()
		_server.sim.minds.clear()
		hero.weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(kind, hero.weapon)
		hero.repel = false
		var guard: Node = _server.sim.actors[GUARD]
		guard.max_hp = 9999
		guard.hp = 9999
		_server.sim.rope_hp = 99 # what flies past the guard is not to part it yet
		await _apart(hero)
		if kind in ["wizard", "ranger"]:
			await _trembling(hero)
		if kind in ["wizard", "rogue"]:
			await _hung(hero)
		if kind == "ranger":
			await _by_distance(hero)
		if kind in ["rogue", "ranger"]:
			await _dry(hero)
		if kind == "wizard":
			await _nobody(hero)
			await _former(hero)
		await _leave()
		_server._seats.clear()
		_server.sim.remove_hero(hero.id)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


func _said() -> void:
	var foe := {"open": 50, "dead": false, "captured": false, "ac": 15}
	var shot := {"by": 100, "clean": "clean", "gap": 0.3, "sought": false, "long": false, "low": 0.0, "shakes": false, "far": false, "wind": false, "tilt": 0, "zone": [0.1, 0.4, 0.6]}
	for case: Array in [
			[{}, "выстрел: чисто\nброня средняя: урон ×0,8"],
			[{"clean": "perfect", "tilt": 1}, "выстрел: идеально ×1,3\nброня средняя: урон ×0,8 · преимущество: зона шире"],
			[{"clean": "poor", "sought": true}, "выстрел: вскользь ×0,7 · довернёт сам\nброня средняя: урон ×0,8"],
			[{"clean": "", "gap": 0.72, "tilt": -1, "shakes": true}, "мимо: на 72 см в стороне\nброня средняя: урон ×0,8 · помеха: только по самому телу\nвраг рядом: рука дрожит"],
			[{"long": true, "tilt": -1, "low": 0.52}, "выстрел: чисто\nброня средняя: урон ×0,8 · далеко: только по самому телу\nупадёт на 0,5 м: берите выше"],
			[{"far": true}, "слишком далеко: не долетит"], [{"by": null, "clean": "", "low": 1.96, "shakes": true}, "мимо\nвраг рядом: рука дрожит · упадёт на 2,0 м: берите выше"]]:
		var text := HandView.promise_shot(shot.merged(case[0], true), foe, 15, 60.0)
		t.check(text == case[1], "%s: %s" % [case[0], text])
	t.check(HandView.promise_shot(shot, foe, 15, 40.0).begins_with("выстрел: чисто · враг открыт: в середину будет крит\n") and HandView.promise_shot(shot, {}, 19, 40.0) == "выстрел: чисто\nброня тяжёлая: урон ×0,65", "open, and a lock never is")
	var unseen := shot.duplicate()
	unseen.erase("zone")
	t.check(HandView.promise_shot(unseen, foe, 15, 40.0) == "не видно: выстрел вслепую", "nothing of the unseen")
	# The command names whom the shot meets, whatever is under the crosshair.
	for case: Array in [[100, "poor", 100, false, ""], [100, "", 0, true, "wicket"], ["rope", "clean", 0, true, "wicket"], [null, "", 0, true, "wicket"]]:
		var sent := Aiming.wish({"target": 7, "rope": true, "brace": "wicket", "aim": Vector3.ONE, "shot": {"by": case[0], "clean": case[1], "point": Vector3.UP, "tick": 9}})
		t.check(sent == {"target": case[2], "rope": case[3], "brace": case[4], "aim": Vector3.UP, "moment": 9}, "%s, '%s': %s is sent" % [case[0], case[1], sent])
	t.check(HandView.told({"hit": false, "clean": "", "gap": 43, "share": 100, "hide": 100, "ac": 15}) == "мимо: на 43 см в стороне", "in the journal")
	t.groups_done += 1


## Turns the look until the crosshair covers this point.
func _cover(hero: Node, spot: Vector3) -> void:
	for i in 4:
		var to: Vector3 = spot - _view._camera.global_position
		_view._yaw = atan2(-to.x, -to.z) if i == 0 else wrapf(_view._yaw + angle_difference(atan2(_view._camera.global_basis.z.x, _view._camera.global_basis.z.z), atan2(-to.x, -to.z)), -PI, PI)
		_view._pitch = clampf(_view._pitch + atan2(to.y, Vector2(to.x, to.z).length()) - asin(-_view._camera.global_basis.z.y), -1.1, 0.7)
		await _frames(1)
	await _until(func() -> bool: return absf(angle_difference(hero.yaw, _view._yaw)) < 0.001, 60)
	await _frames(1)


## The mark on the screen lies in the part of the zone the words name.
func _under() -> String:
	var zone: Control = _view._hud.shot_zone
	var under := ""
	for band: Array in zone.bands:
		if Geometry2D.is_point_in_polygon(zone.mark, band[1]):
			under = band[0]
	return under


## Near and far, in the middle and aside, high and low: the promise and what comes of it.
func _apart(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	await _stand(OTHER, Vector3(-8, 0, 11))
	await _stand(hero.id, Vector3(WEST, 0, LANE))
	var bow: bool = hero.kind in ["rogue", "ranger"]
	var seen := {}
	for far: float in {"rogue": [7.0, 36.0], "ranger": [21.0]}.get(hero.kind, [7.0]): # only the short bow falls so near
		await _stand(GUARD, Vector3(WEST + far, 0, LANE))
		await _until(func() -> bool: return _view.figures[GUARD].position.distance_to(guard.position) < 0.01, 90)
		for first: bool in [true, false]:
			_view._first = first
			for off: Vector2 in [Vector2.ZERO, Vector2(0.25, 0), Vector2(-0.5, 0.1), Vector2(0.55, 0.3), Vector2(0, 0.35), Vector2(-0.95 if far < 9.0 else 0.7, 0), Vector2(0, 2.4)]:
				hero.vex_until = 0
				hero.arrows = 99
				hero.beams = {}
				hero.sneak_ready_at = 9999999
				await _until(func() -> bool: return _client.snap.get("shot", {}).get("odds", {}).get(GUARD, [0, true])[1] == false, 60)
				var low := Flight.drop(far, 24.0 if hero.kind == "rogue" else 45.0 if bow else INF)
				await _cover(hero, guard.position + Vector3(0, 1.0 + off.y + low, off.x))
				var aim: Dictionary = _view._aim
				var name := "%s, %.0f m, %s, %s aside" % [hero.kind, far, "from the eyes" if first else "over the shoulder", off]
				t.check(aim.has("shot"), "%s: it is a shot: %s" % [name, aim])
				if not aim.has("shot"):
					continue
				var shot: Dictionary = aim["shot"]
				var lit: bool = _view._hud._crosshair.modulate == Color(1.0, 0.75, 0.35)
				var under := _under()
				var words: String = _view._about_blow(_client.snap["tick"])
				var drawn: bool = _view._hud.shot_zone.visible
				var told := _strike_now(hero)
				seen[told.get("clean", "?")] = true
				if off.y < 1.0:
					t.check(shot["by"] == GUARD and told.get("clean", "?") == shot["clean"] and absf(told["gap"] - shot["gap"] * 100.0) <= 3.0, "%s: '%s' and %.2f on the screen, on the server %s" % [name, shot["clean"], shot["gap"], told])
					t.check(off.y != 0.0 or absf(shot["gap"] - absf(off.x)) < 0.08, "%s: it goes where the crosshair is: %.2f" % [name, shot["gap"]])
					t.check(int(told["adv"]) - int(told["dis"]) == shot["tilt"], "%s: tilted by %d: %s" % [name, shot["tilt"], told])
					t.check(absf(shot["low"] - low) < 0.05 and (low > 0.0) == ("берите выше" in words), "%s: the fall is told, %.2f m: %s" % [name, low, words])
				else:
					t.check(shot["by"] == null and told.is_empty(), "%s: past everybody: %s, %s" % [name, shot, told])
				if off == Vector2.ZERO:
					t.check(shot["clean"] == "perfect", "%s: led by its fall it goes into the middle: %s" % [name, shot])
				t.check(drawn and lit == (shot["clean"] != ""), "%s: the crosshair lights up only for a sure shot" % name)
				t.check(under == shot["clean"], "%s: the mark is over '%s', the words say '%s'" % [name, under, shot["clean"]])
	t.check(seen.size() == 5, "every kind of a shot was tried: %s" % [seen.keys()])
	_view._first = false
	t.groups_done += 1


## A foe at hand: the mark swims, and the shot goes where it was at the press, however late the server hears of it.
func _trembling(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	var bow: bool = hero.kind == "ranger"
	_view._first = true
	await _stand(GUARD, Vector3(WEST + 9.0, 0, LANE))
	await _stand(OTHER, Vector3(WEST + 0.4, 0, LANE + (1.45 if bow else 1.2)))
	if bow: # its own blades would find whoever is at hand; the bow is for who stands farther
		sim.actors[OTHER].hp = sim.actors[OTHER].max_hp
	await _until(func() -> bool: return _client.snap.get("shot", {}).get("shakes", false), 60)
	var seen := {}
	var marks := {}
	for i in 14:
		await _cover(hero, guard.position + Vector3(0, 1.0, 0))
		await _frames(i % 5)
		hero.arrows = 99
		var aim: Dictionary = _view._aim
		var name := "%s, a trembling hand, %d" % [hero.kind, i]
		if not aim.has("shot"):
			t.check(bow and aim.get("struck", 0) == OTHER, "%s: only the blades take it from the bow: %s" % [name, aim])
			continue
		var shot: Dictionary = aim["shot"]
		t.check(shot["shakes"] and "рука дрожит" in _view._about_blow(_client.snap["tick"]), "%s: the words say so: %s" % [name, _view._about_blow(_client.snap["tick"])])
		t.check(absi(shot["tick"] - sim.tick) <= 6, "%s: the moment is that of the server, %d of %d" % [name, shot["tick"], sim.tick])
		marks[_view._hud.shot_zone.mark.round()] = true
		if i % 2 == 0: # as after a slow wire
			sim.tick += 12
		var told := _strike_now(hero)
		seen[shot["clean"]] = true
		t.check(_client._last_message["data"]["moment"] == shot["tick"], "%s: the moment is sent" % name)
		t.check(shot["by"] == null and told.is_empty() or told.get("clean", "?") == shot["clean"] and absf(told["gap"] - shot["gap"] * 100.0) <= 3.0, "%s: '%s', %.2f on the screen, on the server %s" % [name, shot["clean"], shot["gap"], told])
		t.check(shot["by"] == null or not shot.has("tilt") or shot["tilt"] == -1, "%s: at a disadvantage" % name)
	if not bow:
		t.check(marks.size() > 5 and seen.size() > 1, "the mark moves and the press chooses: %s, %s" % [marks.keys(), seen.keys()])
	await _stand(OTHER, Vector3(-8, 0, 11))
	await _until(func() -> bool: return not _client.snap.get("shot", {}).get("shakes", true), 60)
	await _frames(1)
	t.check(not _view._aim["shot"]["shakes"], "%s: alone again, the hand is steady" % hero.kind)
	_view._first = false
	t.groups_done += 1


## The rope and the lock.
func _hung(hero: Node) -> void:
	var sim: Node = _server.sim
	await _stand(GUARD, Vector3(-4, 0, 8))
	for what: String in ["rope", "wicket"]:
		var spot: Vector3 = C.ROPE_POINT if what == "rope" else Map.BRACES[what]["point"]
		await _stand(hero.id, Vector3(spot.x, 0, spot.z + 5.0))
		for first: bool in [true, false]:
			_view._first = first
			for side: float in [0.0, 0.12, -0.3, 0.42]:
				sim.rope_hp = 99
				sim.mission.braces["wicket"] = 99
				await _cover(hero, spot + Vector3(side, 0, 0))
				var aim: Dictionary = _view._aim
				var name := "%s, %s, %s, %.2f m aside" % [hero.kind, what, "from the eyes" if first else "over the shoulder", side]
				if what == "rope" and hero.kind == "rogue":
					t.check(aim["rope"] and aim.get("thing", "?") == "" and not aim.has("shot") and _view._hud._crosshair.modulate == Color.WHITE and not _view._hud.shot_zone.visible, "%s: an arrow does not cut hemp: %s" % [name, aim])
					continue
				var shot: Dictionary = aim["shot"]
				var under := _under()
				var text: String = _view._about_thing("", 11, 9, _client.snap["tick"])
				t.check("выстрел: " in text if shot["clean"] != "" else "мимо" in text, "%s: the words: %s" % [name, text])
				var told := _strike_now(hero)
				t.check(shot["by"] == what and told.get("clean", "?") == shot["clean"] and under == shot["clean"] and told["target"] == ("rope" if what == "rope" else "brace"), "%s: '%s' on the screen, '%s' under the mark, on the server %s" % [name, shot["clean"], under, told])
				t.check(shot["clean"] == {0.0: "perfect", 0.12: "clean", -0.3: "poor"}.get(side, shot["clean"]), "%s: what is seen is what is struck: %s" % [name, shot])
		# At hand the keys are named as well.
		_view._first = true
		await _stand(hero.id, Vector3(spot.x, 0, spot.z + 1.2))
		await _cover(hero, spot)
		var both: String = _view._place_prompt(_client.snap, _view._my_state(), _client.snap["mission"])
		t.check((both.ends_with("\nвыстрел: идеально ×1,3\n" + HandView.armor(C.ROPE_AC if what == "rope" else C.BRACE_AC)) and both.count("выстрел") == 1) == (what == "wicket" or hero.kind == "wizard"), "%s, %s at hand: %s" % [hero.kind, what, both])
	# Somebody before the rope takes the bolt, and the words say who.
	if hero.kind == "wizard":
		var here := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 5.0)
		_view._first = true
		await _stand(hero.id, here)
		await _stand(GUARD, here + Vector3(0.55, 0, -2.0))
		await _until(func() -> bool: return _view.figures[GUARD].position.distance_to(_server.sim.actors[GUARD].position) < 0.01, 90)
		await _cover(hero, C.ROPE_POINT)
		var shot: Dictionary = _view._aim["shot"]
		var told := _strike_now(hero)
		t.check(is_same(shot["by"], "rope") and is_same(told["target"], "rope"), "past the guard into the rope: %s, %s" % [shot, told])
		await _stand(GUARD, here + Vector3(0.1, 0, -2.0))
		await _until(func() -> bool: return _view.figures[GUARD].position.distance_to(_server.sim.actors[GUARD].position) < 0.01, 90)
		await _cover(hero, C.ROPE_POINT)
		shot = _view._aim["shot"]
		told = _strike_now(hero)
		t.check(is_same(shot["by"], GUARD) and is_same(told["target"], GUARD) and not _client._last_message["data"]["rope"], "into the guard before the rope: %s, %s" % [shot, told])
	_view._first = false
	t.groups_done += 1


## The hunter: whoever is as near as the blades is for them, whoever is farther for the bow.
func _by_distance(hero: Node) -> void:
	await _stand(hero.id, Vector3(WEST, 0, LANE))
	for far: float in [1.4, 6.0]:
		await _stand(GUARD, Vector3(WEST + far, 0, LANE))
		await _until(func() -> bool: return _view.figures[GUARD].position.distance_to(_server.sim.actors[GUARD].position) < 0.01, 90)
		await _cover(hero, _server.sim.actors[GUARD].position + Vector3(0, 1.0, 0))
		var aim: Dictionary = _view._aim
		t.check(aim.has("struck") == (far < 2.0) and aim.has("shot") == (far > 2.0), "%.1f m: %s" % [far, aim])
		t.check(_view._hud.zone.visible == (far < 2.0) and _view._hud.shot_zone.visible == (far > 2.0), "%.1f m: one picture at a time" % far)
		hero.arrows = 99
		var told := _strike_now(hero)
		t.check(told.get("weapon", "") != "Длинный лук" if far < 2.0 else true, "%.1f m: the blades: %s" % [far, told])
		t.check(told.get("weapon", "") == ("Длинный лук" if far > 2.0 else told.get("weapon", "?")) and told.has("gap") == (far > 2.0), "%.1f m: %s" % [far, told])
	# The far one is under the crosshair over the shoulder, the near one in the way of the hero: the blades take that one.
	await _stand(GUARD, Vector3(WEST + 12.0, 0, LANE))
	await _stand(OTHER, Vector3(WEST + 1.3, 0, LANE - 0.2))
	await _until(func() -> bool: return _client.snap["hand"].has(OTHER) and _view.figures[GUARD].position.distance_to(_server.sim.actors[GUARD].position) < 0.01 and _view.figures[OTHER].position.distance_to(_server.sim.actors[OTHER].position) < 0.01, 90)
	await _cover(hero, _server.sim.actors[GUARD].position + Vector3(0, 1.0, 0))
	var both: Dictionary = _view._aim
	var cut := _strike_now(hero)
	t.check(both["target"] == GUARD and both.get("struck", 0) == OTHER and not both.has("shot") and cut.get("target", 0) == OTHER and cut["clean"] == both["clean"] and cut.has("stroke"), "who is in the way at hand: %s, %s" % [both, cut])
	await _stand(OTHER, Vector3(-8, 0, 11))
	# A foe farther than any yard is wide: the long bow gets there, so does the crosshair. Only the picture of them is moved.
	_view._first = true
	_view._pitch = 0.5
	await _frames(2)
	var figure: Node3D = _view.figures[GUARD]
	var here := figure.position
	figure.position = _view._camera.global_position - _view._camera.global_basis.z * 120.0 - Vector3(0, 1, 0)
	var seen: Dictionary = _view._aiming.look()
	t.check(seen["target"] == GUARD and not seen["shot"]["far"] and absf(seen["shot"]["low"] - Flight.drop(120.0, 45.0)) < 0.1, "at 120 m: %s" % seen)
	figure.position = here
	_view._first = false
	t.groups_done += 1


## Far past the range, at the sky and at a wall; whom the hero does not see.
func _nobody(hero: Node) -> void:
	var sim: Node = _server.sim
	await _stand(hero.id, Vector3(WEST, 0, LANE))
	await _stand(GUARD, Vector3(WEST + 38.0, 0, LANE))
	await _until(func() -> bool: return _view.figures[GUARD].position.distance_to(sim.actors[GUARD].position) < 0.01, 90)
	await _cover(hero, sim.actors[GUARD].position + Vector3(0, 1.0, 0))
	t.check(_view._aim["target"] == GUARD and _view._aim["shot"]["far"] and "слишком далеко" in _view._about_foe(_view._my_state(), 0.0) and _view._hud._crosshair.modulate == Color.WHITE and not _view._hud.shot_zone.visible, "past the range: %s" % _view._aim)
	t.rest(hero)
	_view._controls.attack(_view._aim)
	t.check(sim.command(hero.id, "attack", _client._last_message["data"]) == "Слишком далеко", "and it is refused")
	await _cover(hero, Vector3(WEST + 10.0, 7.0, LANE))
	t.check(_view._aim["shot"]["by"] == null and not _view._aim["shot"]["far"], "at the sky it may be let go: %s" % _view._aim["shot"])
	t.rest(hero)
	_view._controls.attack(_view._aim)
	t.check(sim.command(hero.id, "attack", _client._last_message["data"]) == "", "and is")
	_view._on_event({"kind": "craft", "tick": sim.tick, "data": {"actor": hero.id, "craft": ["seeking"], "cost": 1, "turned": true}})
	t.check("промах доворачивает к цели" in "\n".join(_view._hud._lines), "Seeking Spell in the journal")
	await _stand(GUARD, Vector3(WEST + 9.0, 0, LANE))
	sim.actors[OTHER].conc = {"kind": "darkness", "until": sim.tick + 99999, "targets": [], "zone": {"at": sim.actors[GUARD].eye()}}
	t.check(await _until(func() -> bool: return not _client.snap["shot"]["odds"].has(GUARD), 60), "the server says nothing of the unseen")
	await _cover(hero, sim.actors[GUARD].position + Vector3(0, 1.0, 0))
	var shot: Dictionary = _view._aim["shot"]
	t.check(not shot.has("zone") and not shot.has("tilt") and _view._hud.shot_zone.bands.is_empty(), "nor does the screen: %s" % shot)
	sim.actors[OTHER].conc = {}
	await _until(func() -> bool: return _client.snap["shot"]["odds"].has(GUARD), 60)
	t.groups_done += 1


## The old way: the same command as ever, no picture and no words.
func _former(hero: Node) -> void:
	var sim: Node = _server.sim
	sim.combat = Combat.OLD
	await _until(func() -> bool: return _client.snap["combat"] == Combat.OLD, 60)
	await _cover(hero, sim.actors[GUARD].position + Vector3(0, 1.0, 0))
	var aim: Dictionary = _view._aim
	_view._controls.attack(aim)
	var sent: Dictionary = _client._last_message["data"]
	t.check(not aim.has("shot") and aim["target"] == GUARD and sent.keys() == ["target", "rope", "brace", "aim"] and sent["target"] == GUARD and sent["aim"] == aim["aim"], "sent: %s" % sent)
	t.check(not _view._hud.shot_zone.visible and not "выстрел" in _hint() and not "броня" in _hint(), "nothing of it on the screen: %s" % _hint())
	sim.combat = Combat.NEW
	await _until(func() -> bool: return _client.snap["combat"] == Combat.NEW, 60)
	t.groups_done += 1


## An empty quiver: said before the press in the words of the server, and where the nearest arrows are; walked over, they are
## counted and nothing more is said.
func _dry(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	sim.things.clear()
	await _stand(hero.id, Vector3(WEST, 0, LANE))
	await _stand(GUARD, Vector3(WEST + 9.0, 0, LANE))
	hero.arrows = 7
	for at: Vector3 in [Vector3(WEST + 0.5, 0, 3.0), Vector3(WEST + 5.0, 0, 3.0)]:
		Quiver.Gear.add(sim, "arrows", 0, at, 3)
	var labels := func() -> Array: return _view._gear._lying.values().map(func(node: Node3D) -> Label3D: return node.get_meta("label")).filter(func(label: Label3D) -> bool: return label.visible).map(func(label: Label3D) -> String: return label.text)
	await _until(func() -> bool: return _view._gear._lying.size() == 2 and _view._my_state()["arrows"] == 7)
	t.check(_view._gear._lying.size() == 2 and labels.call().is_empty() and _view._gear.dry(_view._my_state()) == "", "%s: with arrows left nothing is said: %s" % [hero.kind, labels.call()])
	hero.arrows = 0
	await _until(func() -> bool: return _client.snap["shot"].is_empty() and _view._my_state()["arrows"] == 0)
	await _cover(hero, guard.position + Vector3(0, 1.0, 0))
	t.check(labels.call() == ["Стрелы ×3 · 5 м"], "%s: the nearest are shown: %s" % [hero.kind, labels.call()])
	var aim: Dictionary = _view._aim
	t.check(aim.has("dry") and not aim.has("shot") and _view._hud._crosshair.modulate == Color.WHITE, "%s: the crosshair promises nothing: %s" % [hero.kind, aim])
	var words: String = _view._about_foe(_view._my_state(), _client.snap["tick"])
	t.rest(hero)
	var refused: String = sim.command(hero.id, "attack", Aiming.wish(aim))
	t.check(refused == Quiver.EMPTY and refused in words and "Ближайшие стрелы — 5 м" in words, "%s: '%s' before, '%s' after" % [hero.kind, words, refused])
	await _stand(hero.id, Vector3(WEST + 0.5, 0, 2.2))
	t.check(await _until(func() -> bool: return _view._my_state()["arrows"] == 3) and await _until(func() -> bool: return _view._gear._lying.size() == 1), "%s: walked over, gathered" % hero.kind)
	var keys: String = _view._abilities(_view._my_state(), _view._estimated_tick())
	t.check(("стрел 3" if hero.kind == "rogue" else "Лук ×3") in keys and _view._gear.dry(_view._my_state()) == "", "%s: and counted: %s" % [hero.kind, keys])
	sim.things.clear()
