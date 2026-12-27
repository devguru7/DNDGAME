extends "res://tests/test_pointer2d.gd"
## A blow at arm's length in the flat picture (view2d/blow2d.gd, view2d/gesture2d.gd): the arc on the floor is where the server lets
## the arm get to, the circles around the foe are what it forgives, and everybody sees whose blade goes which way and what has
## come of it. A real window, a real mouse, a real server.

const Hand := preload("res://core/hand.gd")
const Blow := preload("res://view2d/blow2d.gd")
const Gesture := preload("res://view2d/gesture2d.gd")
const Feel := preload("res://view2d/feel2d.gd")
const Nameplate := preload("res://view2d/nameplate2d.gd")

const HERE := YARD
const HAIR := 0.05 # metres to each side of an edge
const PIXEL := 1.0


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	for kind: String in ["barbarian", "monk", "druid", "rogue", "fighter"]:
		await _as(kind)
		if kind == "rogue":
			await _no_arm("a bow")
			_hero().weapon = "sword"
			await _until(func() -> bool: return _view._my_state()["weapon"] == "sword")
		if kind == "druid":
			await _no_arm("a wisp")
			_charm("shillelagh")
			await _until(func() -> bool: return not _view._tome.mine("shillelagh").is_empty())
		await _reach(kind)
		if kind == "barbarian":
			await _second()
		if kind == "druid":
			_server.sim.charms.clear()
			for form: String in ["wolf", "bear"]:
				_hero().shape = form
				_hero().bonus_ready_at = 0
				t.check(_server.sim.Druid.shift(_server.sim, _hero()) == "", "the druid turns into: " + form)
				await _until(func() -> bool: return _view._my_state().get("form", "") == form and _view.figures[_client.seat].form == form)
				await _reach(form)
				_hero().bonus_ready_at = 0
				t.check(_server.sim.Druid.leave(_server.sim, _hero()) == "", "and back")
				await _until(func() -> bool: return _view._my_state().get("form", "") == "")
	await _circles()
	await _rope()
	await _not_told()
	await _own_blade()
	await _theirs()
	await _old_way()
	await _close()
	t.root.size = size


func _charm(id: String) -> void:
	_server.sim.charms.append({"id": id, "by": _client.seat, "n": 1, "until": _server.sim.tick + 9999, "targets": [_client.seat], "keep": false, "next": 0, "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0, "felt": {}})


## With a bow or a spell in hand there is no arc, however near the foe is.
func _no_arm(name: String) -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	await _frames(1)
	t.check(_view.blow.ground.is_empty() and _view.blow.circles.is_empty(), "%s has no arc: %s %s" % [name, _view.blow.ground, _view.blow.circles])
	t.groups_done += 1


## The edge of a foe this far within the arc or without it, before the hero and at the side of the arc.
func _reach(name: String) -> void:
	var wide: float = _server.sim.actors[FOE].radius
	await _place(HERE, HERE + Vector3(1.5, 0, 0))
	await _on_body(FOE)
	await _frames(1)
	var ground: Dictionary = _view.blow.ground
	t.check(not ground.is_empty(), name + ": the arc is there")
	if ground.is_empty():
		return
	var far: float = ground["far"]
	for inside: bool in [true, false]:
		var way := Vector3(0.6, 0, 0.8)
		await _place(HERE, HERE + way * (far + wide + (-HAIR if inside else HAIR)))
		await _on_body(FOE)
		await _frames(1)
		if name == "druid" and not inside: # the staff is for whoever is at hand, for the others there is a wisp
			t.check(_view.blow.ground.is_empty() and _view._aim.has("shot"), "past the end of the staff it is a wisp: %s" % _view.blow.ground)
			continue
		var struck := await _shows(name + (", within the end of the arc" if inside else ", past the end of it"), inside)
		t.check(struck["who"] == (FOE if inside else 0), "%s, %s: struck is %d" % [name, "within" if inside else "past", struck["who"]])
	# The hero looks elsewhere: whom the arm gets to at the side is who it is for, though it goes past him.
	var arc: float = ground["arc"]
	if arc >= 180.0:
		t.groups_done += 1
		return
	for side: float in [-1.0, 1.0] if name == "barbarian" else [1.0]:
		for inside: bool in [true, false]:
			var to := Vector3(1, 0, 0).rotated(Vector3.UP, deg_to_rad((arc + (-3.0 if inside else 3.0)) * side))
			await _place(HERE, HERE + to * 1.3)
			await _over_floor(HERE + Vector3(4, 0, 0))
			await _frames(1)
			var struck := await _shows("%s, %s the %s side of the arc" % [name, "within" if inside else "past", "right" if side < 0.0 else "left"], inside)
			t.check(struck["who"] == 0 and struck["sent"]["target"] == (FOE if inside else 0), "%s: a blow at nobody hurts nobody: %s" % [name, struck])
	t.groups_done += 1


## The arc is bright exactly when the server finds somebody at arm's length: else the blow is told to be for nobody.
func _shows(name: String, gets: bool) -> Dictionary:
	var ground: Dictionary = _view.blow.ground
	t.check(not ground.is_empty() and ground["gets"] == gets and _view.blow.circles.size() == int(gets), "%s: %s %s" % [name, ground, _view.blow.circles])
	var struck := await _strike()
	var told := _told.filter(func(event: Dictionary) -> bool: return event["kind"] in ["attack", "whiff"] and event["data"]["actor"] == _client.seat)
	t.check(told.size() > 0 and told[0]["kind"] == ("attack" if gets else "whiff"), "%s: the server says the same: %s" % [name, told.map(func(event: Dictionary) -> String: return event["kind"])])
	return struck


## The great axe goes on into a second foe: within the arc, and not past it.
func _second() -> void:
	var sim: Node = _server.sim
	var others: Array = sim.actors.keys()
	sim.game_master("spawn", {"what": "guard", "place": 1})
	var second: int = sim.actors.keys().filter(func(id: int) -> bool: return id not in others)[0]
	sim.brains.clear()
	sim.actors[second].order = "hold"
	sim.actors[second].wish = Vector3.ZERO
	sim.actors[second].max_hp = 9999
	sim.actors[second].hp = 9999
	await _until(func() -> bool: return _view.figures.has(second))
	for case: Array in [[Vector2(1.5, 38.0), true], [Vector2(1.9 - HAIR, 30.0), true], [Vector2(1.9 + HAIR, 30.0), false]]:
		await _place(HERE, HERE + Vector3(1.45, 0, 0))
		var at := Vector3(case[0].x, 0, 0).rotated(Vector3.UP, deg_to_rad(case[0].y))
		_put(second, HERE + at, HERE)
		await _until(func() -> bool: return _still(second))
		await _on_body(FOE)
		await _frames(1)
		_hero().cleave_at = 0
		var ground: Dictionary = _view.blow.ground
		var in_arc: bool = at.length() - sim.actors[second].radius <= ground["far"] and case[0].y <= ground["arc"]
		await _strike()
		var hurt := _told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack" and event["data"]["target"] == second and event["data"]["hit"])
		t.check(in_arc == case[1] and hurt == case[1], "a second foe at %s: in the arc %s, struck %s" % [case[0], in_arc, hurt])
	_put(second, AWAY, Vector3.ZERO)
	await _until(func() -> bool: return _still(second))
	t.groups_done += 1


## One pixel to each side of every circle, with a common bonus, with advantage and with disadvantage: the mouse inside it means that blow, on the
## screen and on the server.
func _circles() -> void:
	var sim: Node = _server.sim
	var wholes := []
	var hints := {}
	for tilt: int in [0, 1, -1]:
		await _place(HERE, HERE + Vector3(0, 0, 1.45))
		sim.actors[FOE].shaken_until = sim.tick + 99999 if tilt == 1 else 0
		_hero().sapped_until = sim.tick + 99999 if tilt == -1 else 0
		await _on_body(FOE)
		t.check(await _until(func() -> bool: return _client.snap.get("hand", {}).get(FOE, [0, 9])[1] == tilt, 60), "tilted by %d" % tilt)
		await _frames(1)
		var token: Node2D = _view.figures[FOE].token
		var rings: Array = _view.blow.circles[0]["rings"].duplicate()
		wholes.append(rings[2])
		t.check(rings[0] < rings[1] and rings[1] <= rings[2] and absf(rings[1] - token._radius()) < 0.6, "tilt %d: the second circle is the body itself, %.1f: %s" % [tilt, token._radius(), rings])
		for i in 3:
			for off: float in [-PIXEL, PIXEL]:
				var side := 1.0 if i % 2 == 0 else -1.0
				var expected := ""
				for k in [2, 1, 0]:
					if rings[i] + off < rings[k]:
						expected = Hand.SHARES.keys()[k]
				if off > 0.0 and i == 1 and rings[1] == rings[2]:
					expected = ""
				# The mouse stands where the line comes nearest to the middle of the foe.
				var past: float = rings[i] + off
				var on: bool = token.covers(token.middle() + Vector2(past, 0))
				var metres: float = past / token.half().x * _server.sim.actors[FOE].radius if on else past / Flat.METRE
				var stretch: float = token.half().y / token.half().x if on else 1.0
				var turn := asin(metres / (_view.figures[FOE].position.z - _view.figures[_client.seat].position.z))
				await _follow(func() -> Vector2: return token.middle() + Vector2(cos(turn) * side, -sin(turn) * stretch) * past)
				await _frames(1)
				_hero().sapped_until = sim.tick + 99999 if tilt == -1 else 0
				sim.actors[FOE].shaken_until = sim.tick + 99999 if tilt == 1 else 0
				t.check(await _until(func() -> bool: return _client.snap.get("hand", {}).get(FOE, [0, 9])[1] == tilt, 60), "still tilted")
				await _frames(1)
				var name := "tilt %d, %.1f px aside, the circles are %s" % [tilt, (rings[i] + off) * side, rings]
				var circle: Dictionary = _view.blow.circles[0]
				t.check(circle["id"] == FOE and circle["clean"] == expected and circle["clean"] == _view._aim["clean"], "%s: shown as '%s', not '%s'" % [name, circle["clean"], expected])
				t.check(circle["off"].x * side > 0.0 and absf(circle["off"].length() - rings[i] - off) < 1.5, "%s: the mark is under the mouse: %s" % [name, circle["off"]])
				t.check((circle["off"].length() <= circle["rings"][2] + 0.01) == (expected != ""), name + ": the mark is in the circle when the blow lands, and only then")
				hints[expected] = _view._hud._prompt.text
				var struck := await _strike()
				t.check(struck["clean"] == expected, "%s: the server says '%s', not '%s'" % [name, struck["clean"], expected])
	sim.actors[FOE].shaken_until = 0
	_hero().sapped_until = 0
	t.check(wholes[1] > wholes[0] + 2.0 and wholes[0] > wholes[2] + 2.0, "advantage makes the circle wider, disadvantage takes it away: %s" % [wholes])
	t.check(hints.size() == 4 and "идеально" in hints["perfect"] and "мимо" in hints[""], "and it is said in words: %s" % hints)
	# A bigger bonus is a bigger circle, by the very numbers of core/hand.gd.
	var was: Dictionary = _hero().stats
	for bonus: int in [2, 12]:
		_hero().stats = was.merged({"attack": bonus}, true)
		await _until(func() -> bool: return absf(float(_client.snap.get("hand", {}).get(FOE, [0.0, 0])[0]) - bonus * Hand.GRACE) < 0.01, 60)
		await _on_body(FOE)
		await _frames(1)
		var away: float = _hero().position.distance_to(_server.sim.actors[FOE].position)
		var metres := away * sin(asin(_server.sim.actors[FOE].radius / away) + deg_to_rad(bonus * Hand.GRACE))
		var ring: float = _view.blow.circles[0]["rings"][2]
		t.check(absf(ring - _view.figures[FOE].token.drawn(metres, Vector2.RIGHT).x) < 0.2, "+%d: %.1f px for %.2f m" % [bonus, ring, metres])
		wholes.append(ring)
	_hero().stats = was
	t.check(wholes[3] < wholes[0] and wholes[4] > wholes[0] + 2.0, "a better hand, a wider circle: %s" % [wholes])
	t.groups_done += 1


## The weak place of the rope has its circles too.
func _rope() -> void:
	_put(FOE, Vector3(9, 0, 7), Vector3.ZERO)
	_put(_client.seat, Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z + 1.2), C.ROPE_POINT)
	await _until(func() -> bool: return _still(FOE) and _view.figures[_client.seat].position.distance_to(_hero().position) < 0.01)
	await _over_floor(C.ROPE_POINT)
	await _until(func() -> bool: return _client.snap.get("hand", {}).has("rope"), 60)
	await _frames(1)
	t.check(_view.blow.ground.get("gets", false) and _view.blow.circles.size() == 1 and _view.blow.circles[0]["id"] == 0 and _view.blow.circles[0]["clean"] == "perfect", "the rope: %s" % [_view.blow.circles])
	t.check(_view.blow.middle(_view.blow.circles[0]).distance_to(Flat.spot(C.ROPE_POINT) - Vector2(0, Token.chest())) < 1.5 and absf(_view.blow.circles[0]["rings"][1] - Hand.THING * Flat.METRE) < 0.1, "around it: %s" % [_view.blow.circles])
	t.groups_done += 1


## Nothing is drawn that the strip of the 3D window would not tell, nor when it is of no use.
func _not_told() -> void:
	var blow: Blow = _view.blow
	var sim: Node = _server.sim
	await _place(HERE, HERE + Vector3(9, 0, 0))
	await _on_body(FOE)
	await _frames(1)
	t.check(blow.ground.is_empty() and blow.circles.is_empty(), "nobody near, no arc")
	await _place(HERE, HERE + Vector3(3, 0, 0))
	await _on_body(FOE)
	await _frames(1)
	t.check(not blow.ground.is_empty() and not blow.ground["gets"] and blow.circles.is_empty(), "near, and out of reach: the dim arc, no circle")
	_charm("fog_cloud")
	sim.charms[-1].merge({"at": HERE + Vector3(4, 0, 0), "radius": 1.8}, true)
	t.check(await _until(func() -> bool: return not _view.figures[FOE].visible), "the fog hides him")
	await _frames(2)
	t.check(blow.ground.is_empty() and blow.circles.is_empty(), "whoever is not seen is not given away: %s" % blow.ground)
	_put(FOE, HERE + Vector3(1.4, 0, 0), HERE)
	sim.charms[-1]["at"] = HERE + Vector3(2.4, 0, 0)
	sim.charms[-1]["radius"] = 1.3
	await _until(func() -> bool: return _still(FOE))
	await _on_body(FOE)
	await _frames(4)
	t.check(not _view.figures[FOE].visible and blow.circles.is_empty(), "nor at arm's length: %s" % [blow.circles])
	sim.charms.clear()
	await _until(func() -> bool: return _view.figures[FOE].visible)
	await _on_body(FOE)
	await _frames(1)
	t.check(blow.circles.size() == 1, "seen again")
	t.check(blow.position == _view.world2d.words.position and blow._floor.get_index() < _view.world2d.bodies.get_index(), "the arc lies under the bodies")
	_view._gear.panel.visible = true
	await _frames(1)
	t.check(blow.ground.is_empty() and blow.circles.is_empty(), "under an open bag there is none")
	_view._gear.panel.visible = false
	await _frames(1)
	t.groups_done += 1


## The hero's own blade goes from the press on, the way the mouse went, and never past the arc.
func _own_blade() -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	var gesture: Gesture = _view.figures[_client.seat].token.gesture
	var far: float = _view.blow.ground["far"] * Flat.METRE
	for case: Array in [[Vector2(0, 1), "left"], [Vector2(0, -1), "right"], [Vector2(-1, 0), "over"], [Vector2.ZERO, "thrust"]]: # he looks to the right
		await _on_body(FOE)
		await _until(func() -> bool: return gesture.swinging <= 0.0)
		t.rest(_hero())
		await _until(func() -> bool: return _view._my_state()["attack_ready"] <= _client.snap["tick"], 60)
		_move(_was - case[0] * 4.0 * _view.world2d._zoom())
		await t.process_frame
		_view._aiming._sway.clear()
		_move(_was + case[0] * 8.0 * _view.world2d._zoom())
		await t.process_frame
		_button(_was)
		t.check(gesture.swinging > 0.0 and gesture.stroke == case[1], "%s: begins with the press: %s" % [case[1], gesture.stroke])
		var tips: Array[Vector2] = [gesture.tip()]
		while gesture.swinging > 0.0 and tips.size() < 200:
			await t.process_frame
			if gesture.swinging > 0.0:
				tips.append(gesture.tip())
		var look: Vector2 = Vector2.from_angle(_view.blow.ground["look"])
		var first := rad_to_deg(look.angle_to(tips[0]))
		var last := rad_to_deg(look.angle_to(tips[-1]))
		t.check(tips.all(func(tip: Vector2) -> bool: return tip.length() < far + 0.01 and absf(rad_to_deg(look.angle_to(tip))) < _view.blow.ground["arc"] + 2.0) and tips[-1].length() > far - 1.0, "%s: to the arc and not past it: %s" % [case[1], tips[-1]])
		match case[1]:
			"left": # of whoever strikes: up in the picture when he looks to the right
				t.check(first < -40.0 and last > 60.0, "from the left to the right: %.0f to %.0f" % [first, last])
			"right":
				t.check(first > 40.0 and last < -60.0, "from the right to the left: %.0f to %.0f" % [first, last])
			_:
				t.check(absf(first) < 3.0 and absf(last) < 3.0 and tips[0].length() < tips[-1].length() - 5.0, "%s: straight ahead: %.0f to %.0f" % [case[1], first, last])
		await _frames(3)
		t.check(await _until(func() -> bool: return _told.any(func(event: Dictionary) -> bool: return event["kind"] == "attack" and event["data"].get("stroke", "") == case[1]), 30), "%s: and the server was told so" % case[1])
	# Struck, and missed: another mark at the foe.
	var foe: Gesture = _view.figures[FOE].token.gesture
	for part: float in [0.0, 2.6]:
		await _on_body(FOE, Vector2(0, part))
		await _until(func() -> bool: return foe.marked <= 0.0)
		var struck := await _strike()
		await _lands(FOE)
		t.check(foe.marked > 0.0 and foe.mark == ("hit" if part == 0.0 else "miss") and (struck["who"] == FOE) == (part == 0.0) and foe._from.x < -0.9, "%.1f aside: %s from %s" % [part, foe.mark, foe._from])
	t.groups_done += 1


## Frames of a strip show the blow a moment after the server has told of it, no more than Feel.LATE.
func _lands(id: int) -> void:
	t.check(_view.figures[id].due() <= Feel.LATE, "it is seen to land %.3f s after it is told" % _view.figures[id].due())
	await _until(func() -> bool: return _view.figures[id].due() <= 0.0, 12)


## A friend's blow and a foe's: the arm goes up, the blade goes, and a hit is not like a block.
func _theirs() -> void:
	var sim: Node = _server.sim
	const OTHER := 3
	sim.guard_attacks = true
	sim.add_hero(OTHER, "paladin", "Вера")
	_put(OTHER, HERE + Vector3(1.4, 0, 1.45), HERE + Vector3(1.4, 0, 0))
	await _until(func() -> bool: return _view.figures.has(OTHER) and _still(OTHER))
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	var friend: Gesture = _view.figures[OTHER].token.gesture
	var foe: Gesture = _view.figures[FOE].token.gesture
	var mine: Gesture = _view.figures[_client.seat].token.gesture
	t.rest(sim.actors[OTHER])
	await _until(func() -> bool: return foe.marked <= 0.0)
	await _on_body(FOE)
	await _frames(1)
	var plate: Node2D = _view.figures[OTHER].plate
	t.check(plate.modulate.a < 0.5 and _view.figures[FOE].plate.modulate.a == 1.0, "the name of the friend lies over the guard and does not hide him")
	t.check(sim.command(OTHER, "attack", {"target": FOE, "aim": sim.actors[FOE].position + Vector3(0, 1, 0), "stroke": "right"}) == "", "the friend strikes")
	t.check(await _until(func() -> bool: return friend.swinging > 0.0, 30) and friend.stroke == "right" and friend.color == Gesture.STEEL and friend.length == C.REACH, "and is seen to, from the right: %s" % friend.stroke)
	await _lands(OTHER) # the paladin has a strip: the mark waits for the frame of the blow
	t.check(foe.mark == "hit" and foe.marked > 0.0, "the guard is hit: %s" % foe.mark)
	for blocks: bool in [false, true]:
		await _until(func() -> bool: return mine.marked <= 0.0 and mine.guarding <= 0.0 and foe.swinging <= 0.0)
		_hero().hp = _hero().max_hp
		_hero().react = "off"
		sim.actors[FOE].attack_ready_at = 0
		sim.actors[FOE].windup_until = 0
		_put(FOE, HERE + Vector3(1.4, 0, 0), HERE)
		await _on_body(FOE)
		sim.Threats.start_swing(sim, sim.actors[FOE], _hero())
		var comes: int = sim.actors[FOE].windup_until
		t.check(await _until(func() -> bool: return foe.raised > 0.0, 20) and foe.swinging <= 0.0 and foe.tip().length() > 10.0 and foe.color == Gesture.FOES, "the arm of the guard is up")
		var ready := foe.tip()
		if blocks:
			await _until(func() -> bool: return _view._blow_tick() >= comes - 4, 60)
			_button(_was, MOUSE_BUTTON_RIGHT)
			t.check(mine.guarding > 0.0 and mine.marked <= 0.0, "the shield goes up with the press")
			t.check(await _until(func() -> bool: return mine.marked > 0.0, 30) and mine.mark == "block" and _hero().hp == _hero().max_hp, "the block is seen: %s" % mine.mark)
		else:
			t.check(await _until(func() -> bool: return foe.swinging > 0.0, 60) and foe.raised <= 0.0 and foe.tip().angle_to(ready) < 0.6, "and goes down from there")
			t.check(await _until(func() -> bool: return mine.marked > 0.0, 10) and mine.mark == "hit" and mine.guarding <= 0.0 and _hero().hp < _hero().max_hp and mine._from.x > 0.9, "the hero is hit: %s" % mine.mark)
	await _over_floor(HERE + Vector3(-6, 0, 0))
	await _frames(1)
	await _until(func() -> bool: return is_equal_approx(plate.modulate.a, Nameplate.BEHIND), 30)
	t.check(_view.blow.circles.is_empty() and is_equal_approx(plate.modulate.a, Nameplate.BEHIND), "it stays pale without the circles too, for it still lies over the guard: %.2f" % plate.modulate.a)
	_put(OTHER, HERE + Vector3(-3, 0, 3), HERE)
	t.check(await _until(func() -> bool: return plate.modulate.a == 1.0, 60) and _view.blow.circles.is_empty(), "and is back once the friend has gone from there")
	sim.remove_hero(OTHER)
	await _until(func() -> bool: return not _view.figures.has(OTHER))
	t.groups_done += 1


## In the old way the d20 decides: the arc is the same, there are no circles, the words are of the armor, and armor is not a miss.
func _old_way() -> void:
	var sim: Node = _server.sim
	sim.combat = Combat.OLD
	await _until(func() -> bool: return not _view._aiming.new_way())
	var foe: Gesture = _view.figures[FOE].token.gesture
	for case: Array in [[20, "hit"], [1, "miss"], [5, "armor"]]:
		await _place(HERE, HERE + Vector3(1.4, 0, 0))
		await _on_body(FOE)
		await _until(func() -> bool: return foe.marked <= 0.0)
		var blow: Blow = _view.blow
		t.check(blow.circles.is_empty() and not blow.ground.is_empty(), "the old way: %s %s" % [blow.ground, blow.circles])
		sim.dice._queue.clear()
		sim.dice.script_faces([case[0], case[0]])
		var thrown := await _strike()
		await _lands(FOE)
		t.check(foe.marked > 0.0 and foe.mark == case[1] and thrown["who"] == (FOE if case[0] == 20 else 0) and _view.figures[_client.seat].token.gesture.swinging > 0.0, "the old way, a %d: %s" % [case[0], foe.mark])
	sim.dice._queue.clear()
	t.groups_done += 1
