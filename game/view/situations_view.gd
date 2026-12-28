extends Node3D
## The situations on the player's screen: the things they are about, a glint over the ones
## still open, the choice of what the action key does, and what their events look and sound
## like. What is offered comes from the server ("can"); nothing is decided here.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const S := preload("res://core/situations.gd")
const Skills := preload("res://core/skills.gd")
const Arena := preload("res://sim/arena.gd")
const Body := preload("res://view/body.gd")
const Settings := preload("res://view/settings.gd")

const NEAR := 7.0 # how close one has to be to notice that a place offers something
const WET := Color(0.05, 0.07, 0.09, 0.75)
const FEATHER := Color(0.07, 0.09, 0.1)
const PAPER := Color(0.82, 0.76, 0.62)

var view: Node

var _props: Dictionary = {} # situation -> its node
var _glints: Dictionary = {} # situation -> the lights over its places
var _sailor: Body
var _bird: Node3D
var _gone_at := 0.0 # when the bird took off
var _swing := 0.0 # the thread, the bells and the gong keep moving for a while
var _pick := 0
var _choices: Array = []
var _asked := false # the prompt on the screen is about this place


func setup(game_view: Node) -> void:
	view = game_view
	_build_sailor()
	_build_crane()
	_build_thread()
	_build_board()
	_build_bells()
	_build_bird()
	_build_silhouette()
	_build_tracks()
	_build_foam()
	_build_gong()
	for id: String in S.ALL:
		if S.ALL[id].has("built") or not S.ALL[id].has("at"):
			continue
		var lights: Array[Node3D] = []
		for point: Vector3 in S.ALL[id]["at"]:
			var light := MeshInstance3D.new()
			var shape := SphereMesh.new() # four sides and two rings make a cut stone
			shape.radius = 0.05
			shape.height = 0.15
			shape.radial_segments = 4
			shape.rings = 1
			light.mesh = shape
			light.material_override = Arena.material(Color(0.25, 0.7, 0.95), 0.7)
			light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			light.position = point + Vector3(0, 0.9 if id == "thread" else 1.95, 0)
			light.visible = false
			add_child(light)
			lights.append(light)
		_glints[id] = lights


# --- the things -----------------------------------------------------------------------

func _prop(id: String, at: Vector3, turn := 0.0) -> Node3D:
	var node := Node3D.new()
	node.position = at
	node.rotation.y = turn
	add_child(node)
	_props[id] = node
	return node


static func _tube(low: float, high: float, height: float, color: Color, at: Vector3, sides := 12, emission := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.bottom_radius = low
	shape.top_radius = high
	shape.height = height
	shape.radial_segments = sides
	shape.rings = 1
	node.mesh = shape
	node.material_override = Arena.material(color, emission)
	node.position = at
	return node


static func _ball(radius: float, color: Color, at: Vector3, stretch := Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 10
	shape.rings = 5
	node.mesh = shape
	node.material_override = Arena.material(color)
	node.position = at
	node.scale = stretch
	return node


## A brass bell with its tongue, hanging from its own origin so that it can swing.
static func _bell(size: float) -> Node3D:
	var bell := Node3D.new()
	bell.add_child(_tube(size, size * 0.45, size * 1.5, Arena.BRASS, Vector3(0, -size * 1.05, 0), 12, 0.25))
	bell.add_child(_tube(size * 1.15, size, size * 0.2, Arena.BRASS, Vector3(0, -size * 1.85, 0), 12, 0.25))
	bell.add_child(_ball(size * 0.22, Color(0.2, 0.17, 0.13), Vector3(0, -size * 2.05, 0)))
	return bell


## Whom the story has put on the pier, null while there is nobody.
func sailor() -> Node3D:
	return _sailor


func _build_sailor() -> void:
	var node := _prop("sailor", Vector3(-21.5, -0.5, 4.42), 0.0)
	_sailor = view.new_figure()
	_sailor.solid = false
	_sailor.only_name = true
	_sailor.build("mechanic")
	node.add_child(_sailor)
	node.add_child(_tube(0.55, 0.75, 0.05, Color(0.75, 0.85, 0.88, 0.5), Vector3(0, -1.0, 0), 20))


func _build_crane() -> void:
	var node := _prop("crane", Vector3(-15.5, 0, -3.75))
	node.add_child(Arena.box_mesh(Vector3(0.26, 3.4, 0.26), Arena.WOOD, Vector3(0, 1.7, 0)))
	for side: float in [-1.0, 1.0]:
		var brace := Arena.box_mesh(Vector3(0.12, 1.5, 0.12), Arena.WOOD, Vector3(side * 0.4, 0.6, 0))
		brace.rotation.z = side * 0.6
		node.add_child(brace)
	for step in 5: # rungs, so that one sees how to get up
		node.add_child(Arena.box_mesh(Vector3(0.6, 0.05, 0.08), Arena.WOOD.darkened(0.2), Vector3(0, 0.45 + step * 0.55, 0.16)))
	var boom := Node3D.new()
	boom.name = "Boom"
	boom.position = Vector3(0, 3.45, 0)
	boom.rotation.y = atan2(2.6, 5.6) # over the wall, towards the inner side of the gate
	node.add_child(boom)
	boom.add_child(Arena.box_mesh(Vector3(7.6, 0.2, 0.3), Arena.WOOD, Vector3(2.6, 0, 0)))
	boom.add_child(Arena.box_mesh(Vector3(0.5, 0.34, 0.44), Arena.BRASS.darkened(0.3), Vector3(-1.1, 0, 0)))
	boom.add_child(_tube(0.02, 0.02, 1.1, Color(0.7, 0.6, 0.42), Vector3(6.2, -0.6, 0), 6))
	boom.add_child(_tube(0.1, 0.05, 0.22, Color(0.35, 0.36, 0.38), Vector3(6.2, -1.2, 0), 6))


func _build_thread() -> void:
	var node := _prop("thread", Vector3(8.4, 0.2, -12.0))
	node.add_child(Arena.box_mesh(Vector3(0.012, 0.012, 2.9), Color(0.9, 0.88, 0.78), Vector3.ZERO, 0.5))
	var bell := _bell(0.07)
	bell.name = "Bell"
	bell.position = Vector3(0, 0.36, -1.32)
	node.add_child(bell)
	node.add_child(Arena.box_mesh(Vector3(0.06, 0.5, 0.06), Arena.WOOD, Vector3(0, 0.12, -1.42)))


func _build_board() -> void:
	var node := _prop("signal", Vector3(-6.0, 1.75, 8.86))
	node.add_child(Arena.box_mesh(Vector3(1.9, 1.25, 0.08), Arena.WOOD, Vector3.ZERO))
	for leg: float in [-0.8, 0.8]:
		node.add_child(Arena.box_mesh(Vector3(0.12, 2.5, 0.12), Arena.WOOD.darkened(0.25), Vector3(leg, -0.5, 0.06)))
	for edge: float in [-0.66, 0.66]:
		node.add_child(Arena.box_mesh(Vector3(2.0, 0.08, 0.12), Arena.WOOD.darkened(0.25), Vector3(0, edge, 0)))
	# Two mirrors turned the same way, a bell between them, the sea below; half of it has peeled off.
	for side: float in [-1.0, 1.0]:
		var glass := Arena.box_mesh(Vector3(0.34, 0.44, 0.02), PAPER, Vector3(side * 0.6, 0.12, -0.05))
		glass.rotation.z = 0.35
		node.add_child(glass)
		for ray in 3:
			node.add_child(Arena.box_mesh(Vector3(0.16, 0.025, 0.02), PAPER.darkened(0.1), Vector3(side * 0.6 - 0.3 + ray * 0.02, -0.02 + ray * 0.12, -0.052)))
	node.add_child(_tube(0.15, 0.06, 0.26, PAPER.darkened(0.05), Vector3(0, 0.1, -0.04), 8))
	for wave in 7:
		var crest := Arena.box_mesh(Vector3(0.2, 0.035, 0.02), PAPER.darkened(0.2), Vector3(-0.72 + wave * 0.24, -0.4, -0.05))
		crest.rotation.z = 0.45 if wave % 2 == 0 else -0.45
		node.add_child(crest)


func _build_bells() -> void:
	var node := _prop("bells", Vector3(22.36, 6.35, 0))
	node.add_child(Arena.box_mesh(Vector3(0.14, 0.12, 1.7), Arena.WOOD, Vector3.ZERO))
	node.add_child(Arena.box_mesh(Vector3(0.06, 0.34, 1.5), Arena.BRASS.darkened(0.35), Vector3(0.1, -1.15, 0)))
	for line in 2: # the prayer below them
		node.add_child(Arena.box_mesh(Vector3(0.02, 0.03, 1.2 - line * 0.3), PAPER, Vector3(0.06, -1.08 - line * 0.12, 0), 0.3))
	for i in 3:
		var bell := _bell(0.13 + 0.035 * i)
		bell.name = "Bell%d" % i
		bell.position = Vector3(0, -0.06, -0.55 + i * 0.55)
		node.add_child(bell)


func _build_bird() -> void:
	var out := Vector3(20.8 - Map.GALLERY.x, 0, -7.2).normalized()
	_bird = _prop("bird", Map.GALLERY + out * (Map.GALLERY_OUTER - 0.05) + Vector3(0, 1.12, 0), atan2(out.x, out.z) + 0.6)
	_bird.add_child(_ball(0.15, FEATHER, Vector3(0, 0.2, 0), Vector3(0.8, 1.35, 0.95)))
	_bird.add_child(_ball(0.1, Color(0.62, 0.6, 0.55), Vector3(0, 0.24, -0.08), Vector3(0.7, 1.2, 0.7)))
	var neck := _tube(0.05, 0.035, 0.24, FEATHER, Vector3(0, 0.46, -0.05), 8)
	neck.rotation.x = -0.25
	_bird.add_child(neck)
	_bird.add_child(_ball(0.055, FEATHER, Vector3(0, 0.59, -0.09)))
	var beak := _tube(0.02, 0.006, 0.15, Color(0.95, 0.7, 0.25), Vector3(0, 0.585, -0.2), 5)
	beak.rotation.x = -PI / 2
	_bird.add_child(beak)
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.name = "Wing%d" % int(side)
		wing.position = Vector3(side * 0.1, 0.3, 0)
		var feather := Arena.box_mesh(Vector3(0.42, 0.03, 0.2), FEATHER.lightened(0.06), Vector3(side * 0.2, 0, 0.03))
		wing.add_child(feather)
		wing.rotation.z = -side * 1.35
		_bird.add_child(wing)
		_bird.add_child(_tube(0.012, 0.012, 0.1, Color(0.85, 0.6, 0.25), Vector3(side * 0.05, 0.03, 0), 5))
	var tail := Arena.box_mesh(Vector3(0.12, 0.02, 0.22), FEATHER, Vector3(0, 0.05, 0.17))
	tail.rotation.x = -0.7
	_bird.add_child(tail)
	_bird.add_child(_tube(0.022, 0.022, 0.07, Arena.BRASS, Vector3(0.05, 0.05, 0), 6, 0.5)) # the letter


func _build_silhouette() -> void:
	var out := Vector3(4.1, 0, 8.2).normalized()
	var node := _prop("figure", Map.GALLERY + out * (Map.GALLERY_INNER + 0.02) + Vector3(0, 1.35, 0), atan2(out.x, out.z))
	node.add_child(Arena.box_mesh(Vector3(1.5, 2.2, 0.06), Arena.BRASS.darkened(0.3), Vector3.ZERO))
	node.add_child(Arena.box_mesh(Vector3(1.32, 2.02, 0.08), Color(0.36, 0.42, 0.4), Vector3.ZERO, 0.45))
	var shade := Node3D.new()
	shade.name = "Shade"
	node.add_child(shade)
	var dark := Color(0.04, 0.05, 0.06)
	shade.add_child(Arena.box_mesh(Vector3(0.46, 0.95, 0.02), dark, Vector3(0, -0.5, 0.045)))
	shade.add_child(Arena.box_mesh(Vector3(0.58, 0.2, 0.02), dark, Vector3(0, 0.02, 0.045)))
	shade.add_child(_ball(0.15, dark, Vector3(0, 0.3, 0.03), Vector3(1, 1.15, 0.2)))
	var bow := Arena.box_mesh(Vector3(0.05, 1.1, 0.02), dark, Vector3(0.42, -0.15, 0.045))
	bow.rotation.z = -0.15
	shade.add_child(bow)
	for bar: float in [-0.33, 0.33]:
		node.add_child(Arena.box_mesh(Vector3(0.05, 2.02, 0.04), Arena.BRASS.darkened(0.3), Vector3(bar, 0, 0.06)))


func _build_tracks() -> void:
	var node := _prop("tracks", Vector3(-13.6, 0.012, 1.9))
	for i in 9: # one heavy and straight, one light that turns aside
		var heavy := _tube(0.13, 0.13, 0.006, WET, Vector3(-2.4 + i * 0.6, 0, 0.35 + (0.14 if i % 2 == 0 else -0.14)), 10)
		heavy.scale.z = 0.5
		node.add_child(heavy)
		if i < 7:
			var light := _tube(0.09, 0.09, 0.006, WET, Vector3(-1.9 + i * 0.5, 0, -0.45 - 0.05 * i * i + (0.1 if i % 2 == 0 else -0.1)), 10)
			light.scale.z = 0.5
			light.rotation.y = 0.1 * i
			node.add_child(light)


func _build_foam() -> void:
	var node := _prop("foam", Vector3(-38.0, -1.4, 0.0))
	for i in 22: # a spiral that runs against the tide
		var turn := i * 0.62
		var far := 0.5 + i * 0.2
		var flake := _tube(0.3 + 0.04 * (i % 4), 0.22, 0.03, Color(0.86, 0.93, 0.95, 0.75), Vector3(cos(turn) * far, 0, sin(turn) * far), 9)
		flake.scale.x = 1.7
		flake.rotation.y = -turn + PI / 2
		node.add_child(flake)


func _build_gong() -> void:
	var node := _prop("call", Vector3(-11.3, 1.6, 3.5))
	node.add_child(Arena.box_mesh(Vector3(0.5, 0.1, 0.1), Arena.WOOD, Vector3(-0.05, 0.62, 0)))
	var plate := Node3D.new()
	plate.name = "Plate"
	plate.position = Vector3(0.14, 0.6, 0)
	node.add_child(plate)
	var disc := _tube(0.42, 0.42, 0.05, Color(0.42, 0.36, 0.28), Vector3(0, -0.55, 0), 18)
	disc.rotation.z = PI / 2
	plate.add_child(disc)
	var boss := _tube(0.13, 0.1, 0.09, Arena.BRASS, Vector3(0.03, -0.55, 0), 12, 0.2)
	boss.rotation.z = PI / 2
	plate.add_child(boss)
	node.add_child(Arena.box_mesh(Vector3(0.05, 0.5, 0.05), Arena.WOOD.lightened(0.1), Vector3(0.1, -0.35, 0.62)))


# --- every frame ----------------------------------------------------------------------

func refresh(delta: float) -> void:
	var snap: Dictionary = view.client.snap
	var mission: Dictionary = snap.get("mission", {})
	var scene: String = mission.get("scene", "")
	var deeds: Dictionary = mission.get("deeds", {})
	var now := Time.get_ticks_msec() * 0.001
	_swing = maxf(0.0, _swing - delta * 0.5)
	var there := scene == "mission"
	for id: String in _props:
		_props[id].visible = there
	if there:
		_dress(mission, deeds, now, delta)
	var mine: Dictionary = view._my_state()
	var tried: Array = snap.get("tried", [])
	var stage: String = mission.get("stage", "")
	var open: bool = snap.get("phase", "") == "running" and not mine.is_empty() and mine.get("hp", 0) > 0
	for id: String in _glints:
		var entry: Dictionary = S.ALL[id]
		var offered: bool = open and scene in S.scenes(id) and (not entry.has("stages") or stage in entry["stages"]) and not deeds.has(id) and (id not in tried or entry.has("again")) \
			and not (id == "chain" and snap.get("cargo", "") != "intact") and not (id == "mirage" and mission.get("turned", []).size() == Map.MIRRORS.size()) \
			and not (id == "crates" and mine.get("hidden", false))
		for light: Node3D in _glints[id]:
			var near: bool = offered and light.position.distance_to(mine["pos"]) < NEAR
			light.visible = near
			if near:
				light.rotation.y = now * 1.4
				light.scale = Vector3.ONE * (0.85 + 0.2 * sin(now * 3.0))


func _dress(mission: Dictionary, deeds: Dictionary, now: float, delta: float) -> void:
	var rocking := sin(now * 9.0) * _swing
	# The sailor holds on, stands on the planks, or is gone.
	var fate: String = deeds.get("sailor", "")
	_props["sailor"].visible = fate != "lost"
	var safe := fate == "won"
	var place := Vector3(-22.4, 0, 2.9) if safe else Vector3(-21.5, -0.5 + 0.06 * sin(now * 1.7), 4.42)
	_props["sailor"].position = _props["sailor"].position.lerp(place, 1.0 - exp(-delta * 3.0))
	(_props["sailor"].get_child(1) as Node3D).visible = not safe
	_sailor.apply({"name": "Моряк", "pos": Vector3.ZERO, "yaw": PI * 0.8 if safe else 0.0, "hp": 4, "max_hp": 4, "dead": false, "dying": false, "stable": false,
		"prone": false, "moving": false, "channel": 1 << 30 if not safe else 0, "channel_kind": "aid"})
	_sailor.position = Vector3.ZERO
	(_props["crane"].get_node("Boom") as Node3D).rotation.z = 0.025 * sin(now * 0.9) + 0.05 * rocking
	_props["thread"].visible = not deeds.has("thread")
	for i in 3:
		(_props["bells"].get_node("Bell%d" % i) as Node3D).rotation.x = 0.03 * sin(now * (1.3 + i * 0.2)) + rocking * 0.6
	(_props["call"].get_node("Plate") as Node3D).rotation.z = 0.02 * sin(now) + rocking * 0.25
	(_props["figure"].get_node("Shade") as Node3D).visible = not deeds.has("figure") and mission.get("stage", "") != "finale"
	(_props["figure"].get_node("Shade") as Node3D).position.x = 0.12 * sin(now * 0.35)
	_props["foam"].rotation.y = -now * 0.35
	_props["foam"].position.y = -1.4 + 0.05 * sin(now * 1.1)
	# The bird sits, turns its head, and one day flies to the ship.
	var flying: bool = deeds.get("bird", "") == "won"
	if flying and _gone_at == 0.0:
		_gone_at = now
	elif not flying:
		_gone_at = 0.0
	var away := now - _gone_at if flying else 0.0
	_bird.visible = away < 7.0
	var home := Map.GALLERY + Vector3(20.8 - Map.GALLERY.x, 0, -7.2).normalized() * (Map.GALLERY_OUTER - 0.05) + Vector3(0, 1.12, 0)
	_bird.position = home + Vector3(away * 5.0, away * 1.1, away * 6.0) + Vector3(0, 0.012 * sin(now * 2.0), 0)
	if flying:
		_bird.rotation.y = atan2(-5.0, -6.0)
	for side: int in [-1, 1]:
		(_bird.get_node("Wing%d" % side) as Node3D).rotation.z = -side * (0.5 * sin(now * 11.0) if flying else 1.35)


# --- the key --------------------------------------------------------------------------

## What the action key can do here. "" is the ordinary use of the place, and it goes first.
func choices(state: Dictionary, ordinary: bool) -> Array:
	var out: Array = [["", 0, 0]] if ordinary else []
	out.append_array(view.client.snap.get("can", []))
	if out.size() > 0 and not ordinary and state["kind"] == "ranger":
		out.append(["", 0, 0]) # the ranger still wants to read the ground
	var names := out.map(func(choice: Array) -> String: return choice[0])
	if names != _choices:
		var kept := names.find(_choices[_pick]) if _pick < _choices.size() else -1
		_pick = maxi(kept, 0)
		_choices = names
	return out


## Shift with the action key turns to the next choice. True when there was one.
func turn() -> bool:
	if not _asked or _choices.size() < 2:
		return false
	_pick = (_pick + 1) % _choices.size()
	return true


## The situation the action key would start now, "" for the ordinary use.
func chosen() -> String:
	return _choices[_pick] if _asked and _pick < _choices.size() else ""


## Before every prompt: something more urgent may take the action key.
func forget() -> void:
	_asked = false


func prompt(state: Dictionary, ordinary: String) -> String:
	var all := choices(state, ordinary != "")
	_asked = true
	if all.is_empty():
		return ordinary
	var use := Settings.key_name("use")
	var choice: Array = all[_pick]
	var text := ordinary if ordinary != "" else use + " — искать следы"
	if choice[0] != "":
		var entry: Dictionary = S.ALL[choice[0]]
		var help := ""
		if choice[2] != 0 and view.figures.has(choice[2]):
			help = ", помогает %s: преимущество" % view.figures[choice[2]].data["name"]
		if entry["skill"] == "stealth":
			help += Skills.rattle(view.client.snap.get("mail", ""))
		text = "%s — %s (%s %+d%s)\n%s" % [use, entry["title"].to_lower(), Skills.LIST[entry["skill"]][1], choice[1], help, entry["goal"]]
	if all.size() > 1:
		text += "\nShift+%s — другое дело здесь (%d из %d)" % [use, _pick + 1, all.size()]
	return text


# --- what happens ------------------------------------------------------------------------

func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	match str(event["kind"]):
		"deed":
			var success: bool = data["success"]
			var who: String = view._who(actor) if actor != 0 else ""
			view._hud.add_log(("%s · %s: %s" % [who, S.ALL[data["id"]]["title"], data["text"]]) if who != "" else str(data["text"]))
			view._hud.subtitle(who if who != "" else "Море", data["text"])
			if data["id"] in ["bells", "call", "crane", "chain"]:
				_swing = 1.0
			var sound: String = {"sailor": "deed_splash", "foam": "deed_splash", "bird": "deed_croak", "bells": "deed_bell", "call": "deed_gong", "thread": "" if not success else "ping", "crane": "creak", "chain": "chain"}.get(data["id"], "ping" if success else "deny")
			if sound != "": # a torn thread rings by itself
				view._sfx.play(sound)
			if view.figures.has(actor) and success:
				view.figures[actor].answer()
		"mishap":
			view._float_text(actor, "-%d" % data["damage"], Color(1.0, 0.45, 0.35))
			if view.figures.has(actor):
				view.figures[actor].flinch()
		"thread":
			view._hud.add_log("%s задевает нить: колокольчик звенит на весь маяк" % view._who(actor))
			view._hud.toast("Звон колокольчика: дозор идёт проверить коридор")
			view._sfx.play("deed_bell")
		"hands_off":
			view._hud.add_log("Ситуации решаются сразу, по замыслу" if data["value"] else "О каждой ситуации спрашивают мастера")
		_:
			return false
	return true


## How the check line ends: who helped, and whether luck leaned to one side.
func manner(data: Dictionary) -> String:
	var out := ""
	if data.get("mode", 0) != 0:
		out = " · преимущество" if data["mode"] > 0 else " · помеха"
	if data.get("helper", 0) != 0:
		out += ", помогает " + view._who(data["helper"])
	return out + Skills.rattle(data.get("mail", ""))


## The lines of the epilogue that the group has earned on the way.
static func aftermath(mission: Dictionary, result: String) -> PackedStringArray:
	var deeds: Dictionary = mission.get("deeds", {})
	var out := PackedStringArray()
	match deeds.get("sailor", ""):
		"won":
			out.append("Моряк Тим жив: вы вытащили его из воды.")
		"lost":
			out.append("Моряка, цеплявшегося за причал, никто не вытащил.")
	if deeds.get("bird", "") == "won":
		out.append("Баклан донёс письмо вовремя: команда спустила шлюпки, и экипаж добрался до берега." if result == "wreck" else "Баклан донёс письмо: команда знает, кому обязана.")
	elif result == "wreck":
		out.append("Предупредить команду было некому: шлюпки спускали уже на мели.")
	return out
