extends "res://tests/test_pointer2d.gd"
## How a blow feels in the flat picture (view2d/feel2d.gd, struck2d.gd, impacts2d.gd, torches2d.gd): whoever is struck goes white, stops, flies aside
## and comes back; the picture shakes, dust rises, the lamps flicker. And that none of it touches the game: the bodies are where they were, the
## pointer finds what it found, the clock of a danger does not wait; and the two switches of the settings put it out at once. Real blows, a real
## window, a real server.

const Feel := preload("res://view2d/feel2d.gd")
const Impacts := preload("res://view2d/impacts2d.gd")
const Torches := preload("res://view2d/torches2d.gd")

const HERE := Vector3(-8, 0, 5)
const SOON := 2.0 / 60 # seconds: two frames of slack

var _probe: Probe


## What there is to see at the end of every frame, once everybody has moved.
class Probe extends Node:
	var view: Node
	var foe := 0
	var at := Vector2.ZERO # the mouse
	var frames: Array[Dictionary] = []

	func _init(game_view: Node) -> void:
		view = game_view
		process_priority = 20

	func _process(delta: float) -> void:
		if not view.figures.has(foe):
			return
		var one: Node3D = view.figures[foe]
		var me: Node3D = view.figures[view._my_id()]
		frames.append({"delta": delta, "place": one.token.middle(), "aside": one.token.struck.aside, "white": one.token._shape.material != null, "drawn": one.token._shape.position, "shift": view.world2d._picture.canvas_transform.origin,
			"under": view.world2d.on_ground(at), "ground": view.world2d.ground.position, "target": view.pointer.found.get("target", 0), "swing": me.token.gesture.swinging, "mine": me.token.struck.aside, "my_white": me.token._shape.material != null,
			"me": me.position, "stop": me.token.gesture._stop, "raised": one.token.gesture.raised})


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	await _as("fighter")
	_probe = Probe.new(_view)
	_view.add_child(_probe)
	_server.sim.add_hero(FRIEND, "wizard", "Ася")
	_put(FRIEND, AWAY, Vector3.ZERO)
	_hero().react = "off"
	_hero().asks = false
	_hero().max_hp = 9999
	_hero().hp = 9999
	await _until(func() -> bool: return _view.figures.has(FRIEND))
	await _own_blow()
	await _at_me()
	await _pushed()
	await _left_behind()
	await _many()
	await _unseen()
	await _dust()
	await _lamps()
	await _close()
	t.root.size = size


func _sum(what: Callable) -> float:
	var out := 0.0
	for frame in _probe.frames:
		out += frame["delta"] if what.call(frame) else 0.0
	return out


func _most(what: Callable) -> float:
	var out := 0.0
	for frame in _probe.frames:
		out = maxf(out, what.call(frame))
	return out


func _begin_watch(foe: int) -> void:
	_probe.foe = foe
	_probe.at = _was
	_probe.frames.clear()


## Everything of the last blow is over.
func _calm() -> void:
	t.check(await _until(func() -> bool: return _view.impacts.shaken == 0.0 and _view.impacts.clouds.is_empty() and _view.figures.values().all(func(one: Node) -> bool: return one.token.struck.aside == Vector2.ZERO and one.token.struck._apart <= 0.0 and one.token.struck._rest <= 0.0), 90), "a blow is over soon, and nothing is left of it")


## By the switches of the real page of the settings.
func _switch(name: String, on: bool) -> void:
	_view._hud._settings._checks[name].button_pressed = on
	t.check(Settings.read(name) == on, "the switch of %s is the setting" % name)


# --- a blow --------------------------------------------------------------------------------------

func _own_blow() -> void:
	for case: Array in [["everything on", true, true], ["no flashes", false, true], ["no shake", true, false]]:
		_switch("flashes", case[1])
		_switch("shake", case[2])
		await _place(HERE, HERE + Vector3(1.4, 0, 0))
		await _on_body(FOE)
		await _calm()
		_begin_watch(FOE)
		var tick: int = _server.sim.tick
		var struck := await _strike()
		await _frames(24)
		var name: String = case[0]
		var place: Vector2 = _probe.frames[0]["place"]
		t.check(struck["who"] == FOE and _server.sim.tick > tick + 20 and Engine.time_scale == 1.0 and not t.paused, "%s: it has landed and the game goes on: %s" % [name, struck["who"]])
		var late := maxf(SOON, _most(func(frame: Dictionary) -> float: return frame["delta"])) # a busy machine has longer frames, and nothing ends in the middle of one
		var white := _sum(func(frame: Dictionary) -> bool: return frame["white"])
		t.check(white > Feel.FLASH if case[1] else white == 0.0, "%s: white for %.3f s" % [name, white])
		t.check(white < Feel.FLASH + Feel.STOP + late * 2 and not _probe.frames[-1]["white"], "%s: and no longer: %.3f s" % [name, white])
		var flown := _most(func(frame: Dictionary) -> float: return frame["aside"].x)
		t.check(flown >= Feel.FLY["hit"] - 2.0 and flown <= Feel.FLY["hit"] and _probe.frames.all(func(frame: Dictionary) -> bool: return frame["aside"].x >= 0.0 and frame["aside"].y == 0.0), "%s: thrown %d pixels away from the blow" % [name, flown])
		t.check(_probe.frames[-1]["aside"] == Vector2.ZERO and _probe.frames.all(func(frame: Dictionary) -> bool: return frame["drawn"] == frame["aside"] and frame["place"] == place and frame["mine"] == Vector2.ZERO), name + ": it is drawn there and is back; its place is the same all the time, and the hero does not stir")
		t.check(_probe.frames.all(func(frame: Dictionary) -> bool: return frame["target"] == FOE), name + ": the pointer has found it in every frame")
		var far := _most(func(frame: Dictionary) -> float: return frame["shift"].length())
		t.check(far > 0.0 and far <= 1.5 if case[2] else far == 0.0, "%s: the picture shakes %.1f pixels" % [name, far])
		t.check(_probe.frames.all(func(frame: Dictionary) -> bool: return frame["shift"] == frame["shift"].round() and frame["under"].distance_to(_probe.frames[0]["under"]) < 0.001 and frame["ground"] == _probe.frames[0]["ground"]), name + ": by whole pixels, and what is under the mouse does not shake with it")
		# The blade waits on the body, half of its way done.
		var waits := 0.0
		for i in range(1, _probe.frames.size()):
			var swing: float = _probe.frames[i]["swing"]
			if swing > 0.0 and swing == _probe.frames[i - 1]["swing"]:
				waits += _probe.frames[i]["delta"]
		t.check(waits > Feel.STOP - SOON and waits < Feel.STOP + late * 2, "%s: the blade waits %.3f s on the body" % [name, waits])
	_switch("shake", true)
	t.groups_done += 1


## A blow of a foe at the hero, who runs meanwhile: he goes on, and his danger fills on. A stronger shake than of his own.
func _at_me() -> void:
	var sim: Node = _server.sim
	sim.guard_attacks = true
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	await _calm()
	_begin_watch(FOE)
	sim.brains[FOE] = preload("res://sim/brain.gd").new()
	sim.actors[FOE].attack_ready_at = 0
	sim.Threats.start_swing(sim, sim.actors[FOE], _hero())
	sim.brains.clear()
	var hp: int = _hero().hp
	var ready := func() -> bool: return sim.actors[FOE].windup_until > 0 and sim.actors[FOE].windup_until - sim.tick <= 3
	t.check(await _until(ready, 90), "the arm is up")
	_keys([KEY_S], true) # along the face of the foe, still within its reach
	await _until(func() -> bool: return _hero().hp < hp, 20)
	await _frames(12)
	_keys([KEY_S], false)
	await _frames(12)
	var far := _most(func(frame: Dictionary) -> float: return frame["shift"].length())
	t.check(_hero().hp < hp and far >= 2.0 and far <= Feel.SHAKE_MOST * 1.5, "struck, he feels it more than what he strikes: %.1f pixels" % far)
	t.check(_sum(func(frame: Dictionary) -> bool: return frame["my_white"]) > 0.0 and _most(func(frame: Dictionary) -> float: return -frame["mine"].x) >= 2.0, "he goes white for %.3f s and %.1f pixels away from the foe" % [_sum(func(frame: Dictionary) -> bool: return frame["my_white"]), _most(func(frame: Dictionary) -> float: return -frame["mine"].x)])
	var back := 0.0
	var still := 0.0
	var going := false
	for i in range(1, _probe.frames.size()):
		var step: float = _probe.frames[i]["me"].z - _probe.frames[i - 1]["me"].z
		back = maxf(back, -step)
		going = going or step > 0.01
	for frame in _probe.frames:
		still = maxf(still, frame["mine"].x) # behind his place or before it he is drawn only by the blow itself
	t.check(going and back < 0.001 and still == 0.0 and _view.figures[_client.seat].token.struck._lag == Vector2.ZERO, "the hero himself neither stops nor goes back: %.4f m" % back)
	t.check(_server.sim.actors[FOE].windup_until == 0 and _view.dangers.zones.is_empty(), "and what was to come has come in its time")
	sim.guard_attacks = false
	t.groups_done += 1


## Whom the server throws back by itself does not fly twice; and one that is struck again and again does not fly off.
func _pushed() -> void:
	for push: float in [0.0, 1.5]:
		var foe: Node = _server.sim.actors[FOE]
		await _place(HERE, HERE + Vector3(1.4, 0, 0))
		await _calm()
		_begin_watch(FOE)
		await _frames(1)
		var from: float = _probe.frames[-1]["place"].x
		foe.position.x += push
		await _until(func() -> bool: return push == 0.0 or _view.figures[FOE].target_pos.x > HERE.x + 1.4 + push - 0.01, 10)
		_view.figures[FOE].met("hit", _view.figures[_client.seat].position)
		await _frames(30)
		var most := _most(func(frame: Dictionary) -> float: return frame["place"].x + frame["aside"].x - from)
		var goal := push * Flat.METRE
		t.check(most >= goal + (3.0 if push == 0.0 else -1.0) and most <= goal + (Feel.FLY["hit"] if push == 0.0 else 1.0), "pushed %.1f m by the server it is drawn %.0f pixels away at the most, not more than its place" % [push, most])
		t.check(_probe.frames[-1]["aside"] == Vector2.ZERO, "and stands there")
	t.groups_done += 1


## A foe on its way waits for the still frame and catches up, never far behind; its place goes on.
func _left_behind() -> void:
	var sim: Node = _server.sim
	var foe: Node = sim.actors[FOE]
	await _place(HERE, HERE + Vector3(3, 0, -4))
	await _calm()
	var figure: Node3D = _view.figures[FOE]
	_begin_watch(FOE)
	for i in 40:
		foe.position.z += 0.07
		if i == 20:
			figure.met("block", figure.position + Vector3(0, 0, 1)) # against his way, so it is not taken for a push
		await _frames(1)
	await _frames(24)
	var behind := _most(func(frame: Dictionary) -> float: return -frame["aside"].y)
	var stood := 0.0 # the longest its picture has stood while its place went on
	var run := 0.0
	var from := 0.0
	for i in range(1, _probe.frames.size()):
		var now: Dictionary = _probe.frames[i]
		var last: Dictionary = _probe.frames[i - 1]
		if now["place"] + now["aside"] != last["place"] + last["aside"]:
			run = 0.0
			from = now["place"].y
			continue
		run += now["delta"]
		if now["place"].y - from >= 2.0:
			stood = maxf(stood, run)
	t.check(behind >= 2.0 and behind <= Feel.STOP_LAG and stood > Feel.STOP - SOON, "it stands for %.3f s and is %d pixels behind at the most" % [stood, behind])
	t.check(_probe.frames[-1]["aside"] == Vector2.ZERO, "and has caught up")
	t.groups_done += 1


## A crowd of blows in a second: the shake is no stronger than of the hardest one and ends, no body goes white more than three times a second, all of
## them together are a small part of the picture, and nothing piles up.
func _many() -> void:
	await _calm()
	var before: int = _view.get_child_count() + _view.world2d.ground.get_child_count() + _view.world2d.bodies.get_child_count()
	_begin_watch(FOE)
	var from: Vector3 = _view.figures[_client.seat].position
	for i in 60:
		for id: int in _view.figures:
			_view.impacts.tell({"kind": "attack", "tick": 1, "data": {"actor": FOE if id == _client.seat else _client.seat, "target": id, "hit": true, "move": "", "stroke": ""}})
			_view.figures[id].met("hit", from + Vector3(0.1, 0, 0))
			_view.impacts.dust("leap", _view.figures[id].position)
		_view._jolt(_view._camera.global_position, 1.0)
		await t.process_frame
	t.check(_view.impacts.clouds.size() <= Feel.DUST_MOST and _view.impacts.shaken <= 1.0, "no more than so much: %d clouds, a shake of %.2f" % [_view.impacts.clouds.size(), _view.impacts.shaken])
	var far := _most(func(frame: Dictionary) -> float: return maxf(absf(frame["shift"].x), absf(frame["shift"].y)))
	var seconds := _sum(func(_frame: Dictionary) -> bool: return true)
	var flashes := 0
	for i in range(1, _probe.frames.size()):
		flashes += int(_probe.frames[i]["white"] and not _probe.frames[i - 1]["white"])
	t.check(far >= 2.0 and far <= Feel.SHAKE_MOST, "sixty of the hardest shake %d pixels" % far)
	t.check(flashes >= 1 and flashes <= ceili(seconds * 3.0) and Feel.FLASH_APART > 1.0 / 3.0, "%d flashes of one body in %.2f s" % [flashes, seconds])
	t.check(_most(func(frame: Dictionary) -> float: return frame["aside"].length()) <= Feel.FLY["hit"] + 1.0, "it flies no further for being struck more often")
	var widest := 0.0
	for kind: String in C.MONSTERS:
		widest = maxf(widest, C.MONSTERS[kind].get("radius", C.ACTOR_RADIUS))
	var area := 14.0 * pow((widest * Token.SIZE + 1.0) * 2.0, 2.0) / (Flat.PICTURE.x * Flat.PICTURE.y) # five heroes, eight foes and a companion, all as large as the largest
	t.check(area < 0.25, "and all bodies at once are %.2f of the picture" % area)
	await _calm()
	t.check(_view.world2d._picture.canvas_transform.origin == Vector2.ZERO and before == _view.get_child_count() + _view.world2d.ground.get_child_count() + _view.world2d.bodies.get_child_count(), "nothing is left behind")
	t.groups_done += 1


## Whoever is in a fog is struck without a sign of it, and there is none when he comes out.
func _unseen() -> void:
	var sim: Node = _server.sim
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _calm()
	sim.charms.append({"id": "fog_cloud", "by": FRIEND, "n": 1, "until": sim.tick + 9999, "targets": [], "keep": false, "next": 0, "at": sim.actors[FOE].position + Vector3(2, 0, 0), "dir": Vector3.ZERO, "radius": 3.0, "pick": "", "left": 0, "felt": {}})
	t.check(await _until(func() -> bool: return not _view.figures[FOE].visible), "the fog hides him")
	_begin_watch(FOE)
	var told := {"actor": _client.seat, "target": FOE, "hit": true, "move": "", "stroke": ""}
	_view.impacts.tell({"kind": "attack", "tick": 1, "data": told})
	_view.impacts.tell({"kind": "whiff", "tick": 1, "data": {"actor": FOE}})
	_view.figures[FOE].met("hit", _view.figures[_client.seat].position)
	await _frames(4)
	t.check(_probe.frames.all(func(frame: Dictionary) -> bool: return not frame["white"] and frame["aside"] == Vector2.ZERO and frame["shift"] == Vector2.ZERO) and _view.impacts.clouds.is_empty() and not _view.figures[FOE].token.visible, "nothing is seen of a blow at whoever is not seen")
	_view.figures[FOE].met("hit", _view.figures[_client.seat].position)
	sim.charms.clear()
	t.check(await _until(func() -> bool: return _view.figures[FOE].visible), "he comes out")
	await _frames(1)
	t.check(not _probe.frames[-1]["white"] and _probe.frames[-1]["aside"] == Vector2.ZERO, "as whole as he was")
	t.groups_done += 1


# --- the floor -----------------------------------------------------------------------------------

func _clouds(kind: String) -> Array:
	return _view.impacts.clouds.filter(func(cloud: Dictionary) -> bool: return cloud["kind"] == kind)


## A roll of one's own on the press, of others when the server says so; a leap that comes down; a blow at the floor; the crate. Once each.
func _dust() -> void:
	var sim: Node = _server.sim
	await _place(HERE, HERE + Vector3(9, 0, 0))
	await _calm()
	_hero().dodge_ready_at = 0
	await _frames(4)
	_keys([KEY_D, KEY_SPACE], true)
	_keys([KEY_D, KEY_SPACE], false)
	await _frames(1)
	await t.process_frame
	t.check(_clouds("roll").size() == 1 and _clouds("roll")[0]["at"].distance_to(Flat.spot(HERE)) < 8.0, "dust where the hero has begun to roll: %s" % [_view.impacts.clouds])
	var rolled := [0]
	var count := func() -> void:
		for cloud: Dictionary in _view.impacts.clouds:
			if not cloud.has("counted"):
				cloud["counted"] = true
				rolled[0] += 1
	for i in 30:
		count.call()
		await _frames(1)
	t.check(rolled[0] == 1 and _hero().rolls == 1, "one roll, one cloud: %d" % rolled[0])
	await _calm()
	sim.actors[FRIEND].dodge_ready_at = 0
	_put(FRIEND, HERE + Vector3(0, 0, -3), HERE)
	await _until(func() -> bool: return _still(FRIEND))
	sim.command(FRIEND, "dodge", {"dir": Vector2(1, 0)})
	rolled[0] = 0
	for i in 30:
		count.call()
		await _frames(1)
	t.check(rolled[0] == 1 and sim.actors[FRIEND].rolls == 1, "and of a friend: %d" % rolled[0])
	_put(FRIEND, AWAY, Vector3.ZERO)
	# A leap of the guard at an empty place: dust where it comes down, not before.
	await _place(HERE, HERE + Vector3(7, 0, 0))
	await _calm()
	sim.hazards.clear()
	sim.brains[FOE] = preload("res://sim/brain.gd").new()
	sim.actors[FOE].attack_ready_at = 0
	sim.Leap._start(sim, sim.actors[FOE], sim.Leap._floor(HERE + Vector3(3, 0, 0)), _hero())
	sim.brains.clear()
	var early := false
	for i in 150:
		await _frames(1)
		if not _clouds("leap").is_empty():
			break
		early = early or not _view.impacts.clouds.is_empty()
	t.check(not early and _clouds("leap").size() == 1 and _clouds("leap")[0]["at"].distance_to(Flat.spot(sim.actors[FOE].position)) < 20.0 and sim.actors[FOE].position.x < HERE.x + 5.0, "dust where a leap comes down: %s" % [_view.impacts.clouds])
	t.check(_view.impacts.shaken > 0.0, "and the picture shakes from it")
	await _until(func() -> bool: return sim.hazards.is_empty(), 30)
	await _place(HERE, HERE + Vector3(9, 0, 0))
	await _calm()
	# A blow of the guard that finds nobody meets the floor.
	sim.actors[FOE].face_towards(HERE)
	await _until(func() -> bool: return _still(FOE))
	sim.emit("whiff", {"actor": FOE})
	await _until(func() -> bool: return not _view.impacts.clouds.is_empty(), 10)
	var arm: float = C.MONSTERS["guard"]["moves"]["attack"]["length"]
	t.check(_clouds("blow").size() == 1 and _clouds("blow")[0]["at"].distance_to(Flat.spot(sim.actors[FOE].position) - Vector2(arm * Flat.METRE, 0)) < 8.0, "a blow at nobody raises dust before him: %s" % [_view.impacts.clouds])
	await _calm()
	for told: Dictionary in [{"actor": FOE, "met": true}, {"actor": _client.seat, "stroke": "left"}, {"actor": 987}]:
		_view.impacts.tell({"kind": "whiff", "tick": 1, "data": told})
	_view.impacts.dust("leap", Vector3(-24, 0, 9))
	t.check(_view.impacts.clouds.is_empty(), "no dust from a blow that was blocked or goes through the air, nor on the water: %s" % [_view.impacts.clouds])
	_view.impacts.tell({"kind": "cargo_hit", "tick": 1, "data": {}})
	t.check(_clouds("cargo").size() == 1, "and a great deal of it from the crate")
	await _calm()
	t.groups_done += 1


# --- the lamps -----------------------------------------------------------------------------------

func _lamps() -> void:
	var torches: Torches = _view.world2d.ground.get_child(1)
	var lights: Array = _view.find_children("*", "OmniLight3D", true, false)
	t.check(lights.size() > 8 and torches.pools.size() == lights.size(), "a pool for every lamp of the place: %d of %d" % [torches.pools.size(), lights.size()])
	for i in mini(lights.size(), torches.pools.size()):
		t.check(torches.pools[i].position.distance_to(Flat.spot(lights[i].global_position)) < 1.0 and Color(torches.pools[i].modulate, 1.0).is_equal_approx(Color(lights[i].light_color, 1.0)), "in its place and of its colour: %s" % lights[i].position)
	t.check(_view.dangers.get_index() > torches.get_index() and _view.world2d.bodies.get_index() > torches.get_index(), "under the dangers and the bodies")
	var now := func() -> Array: return torches.pools.map(func(pool: Sprite2D) -> float: return pool.modulate.a)
	_switch("flashes", true)
	await _frames(1)
	var first: Array = now.call()
	await _frames(12)
	var second: Array = now.call()
	t.check(first != second and second.min() < second.max(), "they flicker, each by itself")
	# No large part of the picture may change by a tenth of the whole brightness more than three times a second: it never changes by so much.
	for i in torches.pools.size():
		var least := INF
		var most := 0.0
		var turns := 0
		for step in 600:
			var share := Torches.flicker(step / 60.0, i)
			turns += int((Torches.flicker((step + 1) / 60.0, i) - share) * (share - Torches.flicker((step - 1) / 60.0, i)) < 0.0)
			least = minf(least, share)
			most = maxf(most, share)
		t.check(most <= 1.0 and least >= 1.0 - Feel.FLICKER and (most - least) * torches.pools[i].self_modulate.a < 0.1 and turns <= 60, "lamp %d is calm: from %.2f to %.2f, %d turns in ten seconds" % [i, least, most, turns])
	_switch("flashes", false)
	await _frames(1)
	first = now.call()
	await _frames(12)
	t.check(first == now.call() and first.all(func(share: float) -> bool: return is_equal_approx(share, Torches.EVEN)), "without flashes the light is even: %s" % [first])
	_switch("shake", false)
	Settings.values = Settings.DEFAULTS.duplicate()
	Settings.restore()
	t.check(not Settings.read("flashes") and not Settings.read("shake"), "both are kept in the file")
	_switch("flashes", true)
	_switch("shake", true)
	t.groups_done += 1
