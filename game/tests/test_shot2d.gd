extends "res://tests/test_pointer2d.gd"
## Shots in the flat picture (view2d/shot2d.gd, flights2d.gd, floats2d.gd): the way promised before the press is the way the server sends it and the
## way it is seen to go, and it ends in what the server has found there; the words over the bodies are read and give nobody away. A real
## window, a real mouse, a real server.

const CoreFlight := preload("res://core/flight.gd")
const Hand := preload("res://core/hand.gd")
const Quiver := preload("res://sim/quiver.gd")
const Flights := preload("res://view2d/flights2d.gd")
const Floats2d := preload("res://view2d/floats2d.gd")
const Rings := preload("res://view2d/rings2d.gd")

const LANE := Vector3(-8, 0, -1.8) # nothing stands to the east of here for 20 metres

var _flown: Array = [] # [the event, what of it is in the air], as they come


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	await _shooter("rogue")
	await _ends_as_promised()
	await _circles()
	await _trembling()
	await _hides_nobody()
	await _quiver()
	await _words()
	await _theirs()
	await _by_dice()
	await _shooter("wizard")
	await _every_button()
	await _keys_too()
	await _all_told()
	await _close()
	t.root.size = size


func _shooter(kind: String) -> void:
	await _as(kind)
	_server.sim.guard_attacks = false
	_server.sim.rope_hp = 99
	_hero().weapon = {"rogue": "bow", "ranger": "bow", "warlock": "beam"}.get(kind, _hero().weapon)
	_client.event_received.connect(func(event: Dictionary) -> void:
		if Flights.LOOKS.has(event["kind"]):
			_flown.append([event, _view.flights.flying.duplicate(true)]))
	await _until(func() -> bool: return _view._my_state().get("weapon", "") == _hero().weapon)


## One press: what the line on the floor has promised, what the server has told and what of it is seen to fly.
func _loose() -> Dictionary:
	var path: Dictionary = _view.aimed.path.duplicate()
	_flown.clear()
	var struck := await _strike()
	path = path if path.is_empty() or path["shakes"] else _view.aimed.path if _view.aimed.path.is_empty() else path
	struck["path"] = path
	struck["event"] = _flown[0][0] if not _flown.is_empty() else {}
	struck["flight"] = _flown[0][1][-1] if not _flown.is_empty() else {}
	return struck


## Into a body, past it into a wall, into a crate, into the floor, and out of range: the promise, the server and the picture say the same.
func _ends_as_promised() -> void:
	var seen := {}
	for case: Array in [["a hit", LANE, LANE + Vector3(7, 0, 0), Vector2.ZERO, "body"], ["a miss", LANE, LANE + Vector3(7, 0, 0), Vector2(0, 30), "wall"],
			["down from the gallery into the yard", Vector3(20.2, 0, 0.6), Vector3(-9, 0, -7), Vector2.INF, "floor"], ["a hit across the yard", Vector3(-24, 0, 0.6), Vector3(10, 0, 0.6), Vector2.ZERO, "body"]]:
		await _place(case[1], case[2])
		if case[3].is_finite():
			await _follow(func() -> Vector2: return _view.figures[FOE].token.middle() + case[3])
		else:
			await _over_floor(Vector3(9, 0, 0))
		await _frames(1)
		var shot: Dictionary = _view.shot_now()
		t.check(_view.aimed.path["end"] == case[4] and _view.aimed.path["to"] == shot["to"], "%s: the line ends in: %s" % [case[0], _view.aimed.path])
		var fallen: int = Quiver.unpacked(_client.snap).size()
		var made := await _loose()
		var flight: Dictionary = made["flight"]
		t.check(not flight.is_empty() and flight["end"] == case[4] and flight["shape"] == "arrow", "%s: so it is seen: %s" % [case[0], flight])
		if flight.is_empty():
			continue
		var data: Dictionary = made["event"]["data"]
		t.check(flight["from"] == data["from"] and flight["to"] == data["to"] and (data["to"] as Vector3).distance_to(made["path"]["to"]) < 0.06, "%s: to %s, promised %s" % [case[0], data["to"], made["path"]["to"]])
		t.check((made["who"] == FOE) == (case[4] == "body"), "%s: struck is %d" % [case[0], made["who"]])
		_as_the_server(case[0], flight, made["sent"]["aim"], 24.0)
		seen[case[4]] = true
		# The end is seen after it, and then nothing is left.
		t.check(await _until(func() -> bool: return _view.flights.flying.is_empty(), 60) and _view.flights.ends.size() == 1 and _view.flights.ends[0]["end"] == case[4], "%s: the end of it: %s" % [case[0], _view.flights.ends])
		t.check(_view.flights.ends.is_empty() or (_view.flights.ends[0]["at"] as Vector2).distance_to(Flights.seen(flight["from"], flight["to"], 24.0, 1.0)) < 0.01, case[0] + ": there")
		t.check(await _until(func() -> bool: return _view.flights.ends.is_empty(), 90), case[0] + ": and it goes away")
		if case[4] != "body":
			t.check(await _until(func() -> bool: return Quiver.unpacked(_client.snap).size() == fallen + 1, 60), case[0] + ": the arrow lies there")
	t.check(seen.size() == 3, "%s" % [seen.keys()])
	# Straight over the picture: from the disc of the hero to the disc of the foe, up the stairs as in the yard, and never past its ends.
	for ways: Array in [[Vector3(4, 0, 0), Vector3(16, 0, 0.5)], [LANE, LANE + Vector3(9, 0, 0)]]:
		await _place(ways[0], ways[1])
		await _on_body(FOE)
		await _frames(1)
		var path: Dictionary = _view.aimed.path
		var start := Flights.seen(path["from"], path["to"], path["near"], 0.0)
		var end := Flights.seen(path["from"], path["to"], path["near"], 1.0)
		t.check(start.distance_to(_view.figures[_client.seat].token.middle()) < 4.0 and end.distance_to(_view.figures[FOE].token.middle()) < 6.0, "from the hero at %s to the foe at %s: %s, %s" % [_view.figures[_client.seat].token.middle(), _view.figures[FOE].token.middle(), start, end])
		for i in 9:
			var at := Flights.seen(path["from"], path["to"], path["near"], i / 8.0)
			t.check(at.distance_to(Geometry2D.get_closest_point_to_segment(at, start, end)) < 3.0, "no step on the way: %s between %s and %s" % [at, start, end])
	t.groups_done += 1


## The way it is seen to go against the way the server has reckoned, by the point sent, metre after metre; and how long it takes.
func _as_the_server(name: String, flight: Dictionary, aim: Vector3, near: float) -> void:
	var from: Vector3 = flight["from"]
	var to: Vector3 = flight["to"]
	var dir := CoreFlight.way(from, _hero().forward(), aim)
	t.check(flight["near"] == near, "%s: falls past %s m, not %s" % [name, near, flight["near"]])
	var whole := Vector2(to.x - from.x, to.z - from.z).length()
	var off := 0.0
	for i in 21:
		var gone := from.distance_to(to) * i / 20.0
		var at := from + dir * gone - Vector3(0, CoreFlight.drop(gone, near), 0)
		off = maxf(off, at.distance_to(Flights.along(from, to, near, Vector2(at.x - from.x, at.z - from.z).length() / whole)))
	t.check(off < 0.08, "%s: the way of the server, %.3f m off" % [name, off])
	var look: Array = Flights.LOOKS[{"arrow": "shot", "blade": "hatchet"}.get(flight["shape"], "bolt")]
	t.check(absf(flight["time"] - clampf(from.distance_to(to) / look[1], Flights.TIME.x, Flights.TIME.y)) < 0.001, "%s: as fast as in the 3D window: %.2f s" % [name, flight["time"]])


## A pixel to each side of every circle around the foe a shot is for: the mark, the words and the server agree.
func _circles() -> void:
	await _place(LANE, LANE + Vector3(8, 0, 0))
	_hero().vex_until = 0
	await _until(func() -> bool: return _client.snap["shot"]["odds"].get(FOE, [0, true])[1] == false, 60)
	await _on_body(FOE)
	await _frames(1)
	var token: Node2D = _view.figures[FOE].token
	t.check(_view.aimed.circles.size() == 1 and _view.blow.circles.is_empty() and _view.blow.ground.is_empty(), "the circles of a shot and no arc: %s" % [_view.aimed.circles])
	var wide: Array = _view.aimed.circles[0]["rings"]
	t.check(wide[0] < wide[1] and wide[1] < wide[2] and absf(wide[1] - token.half().x) < 0.6, "the second one is the body itself, %.1f: %s" % [token.half().x, wide])
	var rings: Array = _view.aimed.circles[0]["tall"].duplicate() # he shoots to the right: aside is up and down in the picture
	t.check(rings[0] < rings[1] and rings[1] < rings[2] and absf(rings[1] - token.half().y) < 0.6, "and as tall as it is, %.1f: %s" % [token.half().y, rings])
	for i in 3:
		for off: float in [-1.0, 1.0]:
			_hero().vex_until = 0 # a hit gives a rogue the better throw of two
			var side := 1.0 if i % 2 == 0 else -1.0
			var expected := ""
			for k in [2, 1, 0]:
				if rings[i] + off < rings[k]:
					expected = Hand.SHARES.keys()[k]
			await _follow(func() -> Vector2: return token.middle() + Vector2(0, (rings[i] + off) * side))
			await _until(func() -> bool: return _client.snap["shot"]["odds"].get(FOE, [0, true])[1] == false, 60)
			await _frames(1)
			var circle: Dictionary = _view.aimed.circles[0]
			var name := "%.1f px aside, the circles are %s" % [(rings[i] + off) * side, rings]
			t.check(circle["id"] == FOE and circle["clean"] == expected and _view.aimed.path["clean"] == expected, "%s: shown as '%s', not '%s'" % [name, circle["clean"], expected])
			t.check((circle["off"].length() <= circle["tall"][2] + 0.01) == (expected != "") and circle["off"].y * side > 0.0 and absf(circle["off"].length() - rings[i] - off) < 1.6, "%s: the mark is where it passes: %s" % [name, circle["off"]])
			_hero().sneak_ready_at = 9999999
			var made := await _loose()
			t.check(made["clean"] == expected, "%s: the server says '%s', not '%s'" % [name, made["clean"], expected])
	# Past the edge of the window the circles are gone, and his arrow has their colour.
	await _place(Vector3(-24, 0, 0.6), Vector3(11, 0, 0.6))
	await _on_floor(Vector3(-23, 0, 0.6))
	await _frames(2)
	for i in 30:
		_move(_view.far.marks[FOE][0])
		await t.process_frame
		_view._follower._aside = _view._follower._aside.lerp(_view._follower._goal, 0.55)
	t.check(_view.aimed.path["sure"] and _view.shot_now()["by"] == FOE and _view.far.marks.has(FOE), "by his arrow the shot is promised too: %s" % _view.aimed.path)
	t.groups_done += 1


## With a foe at hand the line trembles as the hand does; a wall in the way ends it, and the server's too.
func _trembling() -> void:
	var sim: Node = _server.sim
	await _place(LANE, LANE + Vector3(8, 0, 0))
	var others: Array = sim.actors.keys()
	sim.game_master("spawn", {"what": "guard", "place": 1})
	var second: int = sim.actors.keys().filter(func(id: int) -> bool: return id not in others)[0]
	sim.brains.clear()
	_put(second, LANE + Vector3(-1.2, 0, 0.5), LANE)
	await _until(func() -> bool: return _view.figures.has(second) and _still(second) and _client.snap["shot"]["shakes"])
	await _on_body(FOE)
	var ends := {}
	var right := 0
	for i in 24:
		await _frames(2)
		var path: Dictionary = _view.aimed.path
		if path["shakes"]:
			right += 1
			var off := rad_to_deg(Flat.spot(path["to"] - path["from"]).angle_to(Flat.spot(path["point"] - path["from"])))
			ends[roundi(off)] = true
			t.check(absf(off) <= Hand.TREMBLE.x + 0.2, "within the two lines: %.1f" % off)
	t.check(right == 24 and ends.size() >= 5, "the line goes from side to side: %s" % [ends.keys()])
	_put(second, AWAY, Vector3.ZERO)
	await _until(func() -> bool: return _still(second) and not _client.snap["shot"]["shakes"])
	await _place(Vector3(2, 0, -8), Vector3(8, 0, -12)) # the corridor behind the wall
	await _on_body(FOE)
	await _frames(1)
	var blocked: Dictionary = _view.aimed.path
	t.check(blocked["end"] == "wall" and not blocked["sure"] and _view.aimed.circles.is_empty(), "a wall is in the way: %s" % blocked)
	var made := await _loose()
	t.check(made["who"] == 0 and made["flight"]["end"] == "wall" and made["flight"]["to"].distance_to(blocked["to"]) < 0.06, "and the arrow stays in it: %s" % made)
	t.groups_done += 1


## In a fog there is no circle around whoever is not seen, and no word over him. Under a page there is no line at all.
func _hides_nobody() -> void:
	var sim: Node = _server.sim
	sim.add_hero(FRIEND, "wizard", "Ася")
	_put(FRIEND, AWAY, Vector3.ZERO)
	await _place(LANE, LANE + Vector3(8, 0, 0))
	sim.charms.append({"id": "fog_cloud", "by": FRIEND, "n": 1, "until": sim.tick + 9999, "targets": [], "keep": false, "next": 0, "at": sim.actors[FOE].position + Vector3(1, 0, 0), "dir": Vector3.ZERO, "radius": 2.0, "pick": "", "left": 0, "felt": {}})
	t.check(await _until(func() -> bool: return not _view.figures[FOE].visible), "the fog hides him")
	await _on_body(FOE)
	await _frames(1)
	t.check(_view.aimed.circles.is_empty() and not _view.aimed.path.is_empty() and _view.aimed.path["clean"] == "", "whoever is not seen is not told of: %s" % _view.aimed.path)
	var made := await _loose()
	_view._float_text(FOE, "-5", Color.RED)
	await _frames(1)
	t.check(not made["event"].is_empty() and _view._floats.shown().filter(func(word: Array) -> bool: return is_same(word[0], FOE)).is_empty(), "nor are there words over him: %s" % [_view._floats.shown()])
	sim.charms.clear()
	await _until(func() -> bool: return _view.figures[FOE].visible)
	_view._gear.panel.visible = true
	await _frames(1)
	t.check(_view.aimed.path.is_empty() and _view.aimed.circles.is_empty(), "under an open bag there is no line")
	_view._gear.panel.visible = false
	await _place(LANE, LANE + Vector3(1.3, 0, 0))
	_hero().weapon = "sword"
	await _until(func() -> bool: return _view._my_state()["weapon"] == "sword")
	await _on_body(FOE)
	await _frames(1)
	t.check(_view.aimed.path.is_empty() and _view.blow.circles.size() == 1, "nor with a blade in hand")
	_hero().weapon = "bow"
	await _until(func() -> bool: return _view._my_state()["weapon"] == "bow")
	t.groups_done += 1


## What has been shot lies there and is gathered; with an almost empty quiver the nearest is told of from anywhere.
func _quiver() -> void:
	var sim: Node = _server.sim
	var heaps := Quiver.unpacked(_client.snap)
	t.check(heaps.size() > 0 and heaps.all(func(heap: Dictionary) -> bool: return Map.walkable(heap["at"].x, heap["at"].z)), "arrows lie on the floor: %d" % heaps.size())
	var lit := []
	_view.flights._floor.draw.connect(func() -> void: lit.append(1), CONNECT_ONE_SHOT)
	await _frames(2)
	t.check(lit.size() == 1, "and are drawn")
	for id: int in sim.things.keys():
		if sim.things[id]["kind"] == Quiver.KIND:
			sim.things.erase(id)
	_put(FOE, AWAY + Vector3(3, 0, 0), Vector3.ZERO)
	sim.Quiver.lands(sim, _hero(), Vector3(9, 1.5, -1.8), Vector3(9, 0, -1.8), null)
	_put(_client.seat, Vector3(-24, 0, 0.6), Vector3(0, 0, 0.6))
	_hero().arrows = 0
	t.check(await _until(func() -> bool: return not _view._gear.called.is_empty() and _view._my_state()["arrows"] == 0), "with an empty quiver the nearest is called: %s" % _view._gear.called)
	_put(_client.seat, Vector3(9, 0, -1.8), Vector3.ZERO)
	t.check(await _until(func() -> bool: return Quiver.unpacked(_client.snap).is_empty() and _hero().arrows == 1) and await _until(func() -> bool: return _view._gear.called.is_empty()), "and gathered by walking past")
	_hero().arrows = 20
	_hero().weapon = "bow" # without arrows he has drawn the blade
	await _until(func() -> bool: return _view._my_state()["weapon"] == "bow")
	t.groups_done += 1


# --- the words -----------------------------------------------------------------------------------

func _over(id: int) -> Array:
	return _view._floats.shown().filter(func(word: Array) -> bool: return is_same(word[0], id))


## Many words over two who stand side by side: none lies on another, all are in the window, and in a moment they are gone. At every edge of the window
## too; past it they stand by the arrow of whoever is seen there.
func _words() -> void:
	var floats: Floats2d = _view._floats
	var sim: Node = _server.sim
	await _place(LANE, LANE + Vector3(4, 0, 0))
	await _on_body(FOE)
	var second: int = sim.actors.keys().filter(func(id: int) -> bool: return id not in [FOE, _client.seat] and sim.actors[id].is_foe())[0]
	_put(second, LANE + Vector3(4, 0, 0.9), LANE)
	await _until(func() -> bool: return _still(second))
	var room := Rect2(Vector2.ZERO, t.root.get_visible_rect().size)
	var most := 0
	var clash := ""
	var out := ""
	for i in 80:
		if i % 9 == 0 and i < 45:
			for id: int in [FOE, second, _client.seat]:
				_view._float_text(id, ["-9", "КРИТ -124", "сбит с ног", "мимо", "УВОРОТ"][i / 9], Color.WHITE, Vector3.ZERO, [72, 104, 72, 64, 84][i / 9])
		await _frames(1)
		var words: Array = floats.shown()
		most = maxi(most, words.size())
		for one in words.size():
			if not room.encloses(words[one][2]):
				out = str(words[one])
			for other in one:
				if (words[one][2] as Rect2).grow(-0.5).intersects(words[other][2]):
					clash = "%s on %s" % [words[one], words[other]]
	t.check(most >= 9 and clash == "", "%d words, none on another: %s" % [most, clash])
	t.check(out == "", "all in the window: %s" % out)
	t.check(await _until(func() -> bool: return floats._piles.is_empty(), 90) and floats._sheet.get_child_count() == 0, "and they go away")
	# How tall they are, and where: over the name.
	_view._float_text(FOE, "-7", Color.WHITE)
	await _frames(2) # it rises 61 pixels a second: after a single short frame it is not over the name yet
	var word: Rect2 = _over(FOE)[0][2]
	var plate: Node2D = _view.figures[FOE].plate
	var name: Rect2 = plate.box()
	name.position += _view.world2d.words.position
	t.check(word.size.y > 20.0 and word.end.y <= name.position.y + 12.0 and absf(word.get_center().x - name.get_center().x) < 2.0 and floats._piles[FOE]["words"][0]["label"].get_global_rect().get_center().distance_to(word.get_center()) < 1.5, "over the name at %s: %s" % [name, word])
	_put(second, AWAY, Vector3.ZERO)
	# The camera goes away from him until he is at the edge, then past it.
	for case: Array in [["at the upper edge", Vector3(LANE.x, 0, 7.6), Vector3(LANE.x, 0, 0.0), true], ["past the edge, seen", Vector3(-24, 0, 0.6), Vector3(10, 0, 0.6), true], ["past the edge, behind a wall", Vector3(-24, 0, 0.6), Vector3(9, 0, -8), false]]:
		await _place(case[1], case[2])
		await _follow(func() -> Vector2: return Flat.spot(case[1]) + Vector2(4, 0))
		await _frames(2)
		await _until(func() -> bool: return floats._piles.is_empty(), 90)
		_view._float_text(FOE, "-37", Color.WHITE)
		_view._float_text(FOE, "сбит с ног", Color.WHITE)
		var places: Array = []
		for i in 5:
			await _frames(1)
			places += _over(FOE).map(func(shown: Array) -> Rect2: return shown[2])
		t.check(places.size() == (10 if case[3] else 0) and places.all(func(place: Rect2) -> bool: return room.encloses(place)), "%s: %s" % [case[0], places.slice(0, 2)])
		if case[0] == "past the edge, seen":
			t.check(places[0].get_center().distance_to(_view.far.marks[FOE][0]) < 90.0, "by his arrow: %s, %s" % [places[0], _view.far.marks[FOE]])
	# A real shot tells how much.
	await _place(LANE, LANE + Vector3(7, 0, 0))
	await _on_body(FOE)
	await _until(func() -> bool: return floats._piles.is_empty(), 90)
	for aside: float in [0.0, 26.0]:
		await _follow(func() -> Vector2: return _view.figures[FOE].token.middle() + Vector2(0, aside))
		await _loose()
		var texts: Array = _view._floats.shown().map(func(shown: Array) -> String: return shown[1])
		t.check(texts.any(func(text: String) -> bool: return ("-" in text) == (aside == 0.0) and ("преграда" in text or "мимо" in text) == (aside > 0.0)), "%.0f px aside it says: %s" % [aside, texts])
		await _until(func() -> bool: return floats._piles.is_empty(), 90)
	t.groups_done += 1


## An arrow of the lookout and of a friend: seen to fly, theirs in a colour of its own, and what has come of it is told over the hero.
func _theirs() -> void:
	var sim: Node = _server.sim
	var others: Array = sim.actors.keys()
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	var lookout: int = sim.actors.keys().filter(func(id: int) -> bool: return id not in others)[0]
	sim.brains.clear()
	sim.guard_attacks = true
	await _until(func() -> bool: return _view.figures.has(lookout))
	await _place(LANE, AWAY + Vector3(3, 0, 0))
	_put(lookout, LANE + Vector3(9, 0, 0), LANE)
	await _until(func() -> bool: return _still(lookout))
	for case: Array in [["straight at him", 0.0, "body"], ["he has gone aside", 3.0, "air"]]:
		_put(_client.seat, LANE, LANE + Vector3(9, 0, 0))
		await _until(func() -> bool: return _view.figures[_client.seat].position.distance_to(_hero().position) < 0.01)
		await _until(func() -> bool: return _view._floats._piles.is_empty(), 90)
		_hero().hp = _hero().max_hp
		_hero().react = "off"
		sim.actors[lookout].attack_ready_at = 0
		sim.Threats.start_aim(sim, sim.actors[lookout], _hero())
		_flown.clear()
		if case[1] > 0.0:
			for hazard: Dictionary in sim.hazards:
				hazard["lock_at"] = 0
			await _frames(4)
			_put(_client.seat, LANE + Vector3(0, 0, case[1]), LANE + Vector3(9, 0, 0))
		t.check(await _until(func() -> bool: return not _flown.is_empty(), 120), case[0] + ": the arrow is loosed")
		if _flown.is_empty():
			continue
		var flight: Dictionary = _flown[0][1][-1]
		t.check(flight["shape"] == "arrow" and flight["color"] == Flights.FOES and flight["near"] == INF and flight["end"] == case[2], "%s: %s" % [case[0], flight])
		await _frames(2)
		t.check((_hero().hp < _hero().max_hp) == (case[2] == "body") and (_over(_client.seat).any(func(word: Array) -> bool: return "-" in word[1])) == (case[2] == "body"), "%s: %d hit points, %s" % [case[0], _hero().hp, _view._floats.shown()])
	sim.actors.erase(lookout)
	sim.guard_attacks = false
	t.groups_done += 1


## In the old way a die decides: a line to whoever is pointed at, or to the wall before him.
func _by_dice() -> void:
	var sim: Node = _server.sim
	sim.combat = Combat.OLD
	await _until(func() -> bool: return not _view._aiming.new_way())
	for case: Array in [["open", LANE, LANE + Vector3(7, 0, 0), true], ["behind a wall", Vector3(5.5, 0, -6), Vector3(5.5, 0, -11), false]]:
		await _place(case[1], case[2])
		await _on_body(FOE)
		await _frames(1)
		var path: Dictionary = _view.aimed.path.duplicate()
		t.check(_view.aimed.circles.is_empty() and path.get("sure", not case[3]) == case[3] and path["end"] == ("body" if case[3] else "wall"), "the old way, %s: %s" % [case[0], path])
		sim.dice._queue.clear()
		sim.dice.script_faces([20, 20])
		var made := await _loose()
		t.check((made["who"] == FOE) == case[3] and made["flight"]["near"] == INF and made["flight"]["to"].distance_to(path["to"]) < 0.8, "%s: so it goes: %s" % [case[0], made["flight"]])
	sim.dice._queue.clear()
	sim.combat = Combat.NEW
	t.groups_done += 1


## Every class that shoots with the left button: the way promised and the way it goes.
func _every_button() -> void:
	for kind: String in ["wizard", "druid", "sorcerer", "ranger", "warlock"]:
		if kind != "wizard":
			await _shooter(kind)
		await _place(LANE, LANE + Vector3(7, 0, 0))
		await _on_body(FOE)
		await _frames(1)
		var made := await _loose()
		var flight: Dictionary = made["flight"]
		t.check(made["who"] == FOE and flight.get("end", "") == "body" and flight["to"].distance_to(made["path"]["to"]) < 0.06, "%s: %s, promised %s" % [kind, flight, made["path"]])
		if kind == "warlock":
			t.check(flight["shape"] == "beam" and _view.flights.ends.size() >= 1, "a beam is there at once: %s" % flight)
		else:
			_as_the_server(kind, flight, made["sent"]["aim"], 45.0 if kind == "ranger" else INF)
	t.groups_done += 1


## What the other keys throw: the key held down shows its line, let go it goes there; a thrown blade falls on the way.
func _keys_too() -> void:
	for case: Array in [["barbarian", "hatchet", KEY_2, 10.0, "blade", 6.0], ["monk", "dagger", KEY_2, 4.0, "blade", 6.0], ["warlock", "scorching_ray", 0, 7.0, "ray", INF], ["sorcerer", "chromatic_orb", 0, 7.0, "orb", INF], ["wizard", "ray_of_frost", 0, 7.0, "ray", INF], ["wizard", "ice_knife", 0, 7.0, "ball", INF]]:
		if _hero().kind != case[0]:
			await _shooter(case[0])
		var hero: Node = _hero()
		if case[0] == "wizard":
			hero.studied.assign([case[1]])
		await _place(LANE, LANE + Vector3(case[3], 0, 0))
		hero.bonus_ready_at = 0
		hero.slot_lock_until = 0
		hero.slots.assign([3, 3, 3])
		hero.hatchets = 9
		hero.daggers = 9
		t.check(await _until(func() -> bool: return _client.snap.get("shots", {}).has(case[1]), 90), "%s: the server tells of it: %s" % [case[1], _client.snap.get("shots", {}).keys()])
		await _on_body(FOE)
		var number: int = _view._tome.number_of(case[1]) if case[0] == "wizard" else int(_view.Abilities.ALL[case[1]]["key"])
		_view._controls.hold(number, false)
		await _frames(3)
		var path: Dictionary = _view.aimed.path.duplicate()
		t.check(path.get("end", "") == "body" and path["near"] == case[5] and _view.aimed.circles.size() == 1 and _view.blow.circles.is_empty() and _view.blow.ground.is_empty(), "%s: held down it shows its line: %s" % [case[1], path])
		_flown.clear()
		_view._controls.let_go(number)
		t.check(await _until(func() -> bool: return not _flown.is_empty(), 60), case[1] + ": let go it flies")
		if _flown.is_empty():
			continue
		var flight: Dictionary = _flown[0][1][-1]
		t.check(flight["shape"] == case[4] and flight["end"] == "body" and flight["near"] == case[5] and flight["to"].distance_to(path["to"]) < 0.1, "%s: there: %s, promised %s" % [case[1], flight, path["to"]])
		if case[1] == "hatchet": # at ten metres it goes up first
			var up := Flights.along(flight["from"], flight["to"], 6.0, 0.6).y - (flight["from"] as Vector3).lerp(flight["to"], 0.6).y
			t.check(up > 0.05, "a thrown axe goes in a bow: %.2f" % up)
	t.groups_done += 1


## Everything that flies, told at once with whom nobody knows, leaves nothing behind; whatever is told of a place nobody could draw is not drawn.
func _all_told() -> void:
	await _until(func() -> bool: return _view.flights.flying.is_empty() and _view.flights.ends.is_empty(), 120)
	var before: int = _view.get_child_count() + _view.world2d.ground.get_child_count() + _view.world2d.get_child_count()
	for actor: int in [_client.seat, FOE, 987]:
		for event: Array in [["shot", {}], ["arrow", {}], ["bolt", {}], ["wisp", {}], ["hatchet", {}], ["dagger", {}], ["burst", {"element": "acid"}], ["orb", {"element": "cold", "leap": 2}], ["dart", {"element": "radiant"}], ["fireball", {}], ["flask", {"kind": "alchemist_fire"}],
				["ray", {"kind": "blast"}], ["ray", {"kind": "rays"}], ["grimoire", {"spell": "guiding_bolt"}], ["grimoire", {"spell": "fog_cloud"}], ["grim_again", {"spell": "produce_flame"}], ["harpoon", {}], ["missiles", {"faces": [1, 2, 3], "target": FOE}], ["give_back", {"ranged": true, "target": FOE}], ["give_back", {"ranged": true, "target": 988}]]:
			_view.flights.tell({"kind": event[0], "tick": 1, "data": {"actor": actor, "from": LANE + Vector3(0, 1.5, 0), "to": LANE + Vector3(6, 1.2, 0), "at": LANE + Vector3(6, 1.2, 0)}.merged(event[1], true)})
	t.check(_view.flights.flying.size() > 40, "they fly: %d" % _view.flights.flying.size())
	var shapes := {}
	for one: Dictionary in _view.flights.flying:
		shapes[one["shape"]] = true
	t.check(shapes.size() == 8, "every shape there is: %s" % [shapes.keys()])
	await _frames(4)
	t.check(await _until(func() -> bool: return _view.flights.flying.is_empty() and _view.flights.ends.is_empty(), 180), "and all are gone")
	t.check(_view.get_child_count() + _view.world2d.ground.get_child_count() + _view.world2d.get_child_count() <= before, "with nothing left behind")
	t.groups_done += 1
