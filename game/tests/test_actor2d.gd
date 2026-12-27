extends "res://tests/test_view.gd"
## The bodies of the flat picture (view2d/actor2d.gd): they answer to everything view/ asks of a figure, go exactly as the carved one
## does, and what is seen of them says what the server says. The real yard in a real window; every kind there is: test_everybody2d.gd.

const Settings := preload("res://view/settings.gd")
const Flat := preload("res://view2d/world2d.gd")
const Body := preload("res://view/body.gd")
const Figure := preload("res://view/figure.gd")
const Actor2d := preload("res://view2d/actor2d.gd")
const Token := preload("res://view2d/token2d.gd")
const Art := preload("res://view2d/art2d.gd")
const LeapView := preload("res://view/leap_view.gd")

const FRIEND := 2
const FOE := 100


func run(tree: SceneTree) -> void:
	t = tree
	await _open()
	_server.sim.add_hero(FRIEND, "wizard", "Ася")
	_put(_client.seat, Vector3(-3, 0, 4), Vector3(4, 0, 4))
	_put(FRIEND, Vector3(-6, 0, 6), Vector3(-6, 0, 0))
	_put(FOE, Vector3(2, 0, 5), Vector3(-3, 0, 5))
	await _until(func() -> bool: return _view.figures.has(FRIEND) and _still(FRIEND) and _still(FOE) and _still(_client.seat))
	_contract()
	_same_way()
	await _seen()
	await _in_the_air()
	await _pictures()
	await _gone()
	await _close()


## The practice yard in the flat picture, where nobody does anything by himself.
func _open() -> void:
	Settings.path = "user://settings-test-actor2d-%d.cfg" % OS.get_process_id()
	_main = Main.new()
	t.root.add_child(_main)
	_main._options["data"] = ProjectSettings.globalize_path("user://saves-test-actor2d-%d" % OS.get_process_id())
	_main._options["2d"] = ""
	await _frames(2)
	_main.practice("fighter", "")
	_view = _main._screen
	_client = _main.client
	_server = _main.server
	await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view._predictor.active())
	_view.practice.set_process(false)
	_server.sim.brains.clear()
	for actor: Node in _server.sim.actors.values(): # nobody comes near and pushes anybody
		actor.order = "hold"


func _close() -> void:
	_main.queue_free()
	await _frames(3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))


func _still(id: int) -> bool:
	var figure: Node3D = _view.figures[id]
	return figure.position.distance_to(_server.sim.actors[id].position) < 0.01 and absf(angle_difference(figure.rotation.y, _server.sim.actors[id].yaw)) < 0.01


## Whatever the carved figure answers to, and whatever view/ names of a figure in its text.
func _contract() -> void:
	var flat: Node = _view.new_figure()
	t.check(flat is Actor2d and _view.figures.values().all(func(one: Node) -> bool: return one is Actor2d) and _view._scenery.mechanic() is Actor2d and _view._deeds._sailor is Actor2d, "with the flag everybody is flat")
	var carved := Figure.new()
	carved.build("fighter")
	var methods := {}
	for one: Dictionary in flat.get_method_list():
		methods[one["name"]] = one["args"].size()
	for script: Script in [Figure, Body]:
		for one: Dictionary in script.get_script_method_list():
			if not (one["name"] as String).begins_with("_") and not (one["name"] as String).begins_with("@"):
				t.check(methods.get(one["name"], -1) == one["args"].size(), "a flat body has %s(), the same way" % one["name"])
		for one: Dictionary in script.get_script_property_list():
			if one["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not (one["name"] as String).begins_with("_"):
				t.check(one["name"] in flat and typeof(flat.get(one["name"])) == typeof(carved.get(one["name"])), "a flat body has %s" % one["name"])
	flat.free()
	carved.free()
	var named := RegEx.create_from_string("(?:\\bfigures\\[[^\\[\\]]*(?:\\[[^\\]]*\\])?\\]|\\bfigure|\\bghost|\\bbird|\\bsteed|_mechanic|_sailor)\\.(?!gd\\b)(\\w+)(\\()?")
	var asked := {}
	for file in DirAccess.get_files_at("res://view"):
		if not file.ends_with(".gd") or file in ["figure.gd", "body.gd", "wardrobe.gd"]: # the picture itself, and the turntable
			continue
		for found in named.search_all(FileAccess.get_file_as_string("res://view/" + file)):
			asked[found.get_string(1)] = [file, found.get_string(2) != ""]
	var mine: Node = _view.figures[_client.seat]
	for name: String in asked:
		t.check(mine.has_method(name) if asked[name][1] else name in mine, "%s asks a figure for %s, and a flat one has it" % [asked[name][0], name])
	t.check(asked.size() > 45 and asked.has("palm_at") and asked.has("target_pos"), "the text of view/ was read: %d names" % asked.size())
	for call: Array in [["cast", ["summon"]], ["swing", ["", "left"]], ["smite", ["divine", "left"]], ["rise", [1.0]], ["windup", [1.0]], ["keep_up", [1.0]], ["set_near", [true]], ["set_first_person", [true]], ["set_cracked", [true]],
		["strum", []], ["defend", []], ["block", []], ["shove", []], ["roar", []], ["exhale", []], ["arrive", []], ["hurl", []], ["answer", []], ["glide", []], ["flinch", []], ["bow", [true]]]:
		mine.callv(call[0], call[1])
	var there := Vector3(1, 2, 3)
	t.check(mine.palm_at(there) == there and mine.hand_at(there) == there and mine.eyes_at(1.5) == mine.position + Vector3(0, 1.5, 0) and mine.away_from_perch() == 0.0 and mine.name_height() > 1.5, "and the points it is asked for are those of the body")
	var thing := Node3D.new()
	mine.wear("RightItem", thing)
	t.check(thing.get_parent() == mine, "what a spell hangs on it goes with it")
	thing.free()
	t.groups_done += 1


## The same snapshots at the same moments: a carved and a flat one are at the same place, and stop others the same way.
func _same_way() -> void:
	var state: Dictionary = _view.figures[FOE].data.duplicate(true)
	for kind: String in ["guard", "wizard"]:
		var two: Array = [Figure.new(), _view.new_figure()]
		for one: Node3D in two:
			one.build(kind, "", "", "goliath:hill" if kind == "wizard" else "")
			_view.add_child(one)
			one.set_process(false)
		var same := true
		var bodies := true
		for step in 40:
			var now := state.duplicate()
			now.merge({"kind": kind, "pos": Vector3(step * 0.13, 0, sin(step * 0.4)) + (Vector3(20, 0, 0) if step > 25 else Vector3.ZERO), "yaw": step * 0.7, "falling": step > 34, "dead": step in [10, 11], "large": int(kind == "wizard" and step > 5)}, true)
			for one: Node3D in two:
				if step % 2 == 0:
					one.apply(now)
				one._process(0.017 + 0.003 * (step % 3))
			same = same and two[0].position == two[1].position and two[0].rotation == two[1].rotation
			bodies = bodies and two[0]._collider.disabled == two[1]._collider.disabled and two[0]._collider.shape.radius == two[1]._collider.shape.radius and two[0]._collider.shape.height == two[1]._collider.shape.height and two[0]._collider.position == two[1]._collider.position
		t.check(same and two[1].position.distance_to(Vector3.ZERO) > 15.0, kind + ": both went one and the same way")
		t.check(bodies and (kind == "guard" or two[1].radius == 0.6), "%s: and are as wide and as tall to others: %s %s" % [kind, bodies, two[1].radius])
		t.check(two[0]._label.text == two[1].title() and two[0]._label.text != "", kind + ": and are called the same")
		for one: Node3D in two:
			one.free()
	t.groups_done += 1


## What stands in the picture against what the server says.
func _seen() -> void:
	await _frames(3)
	var world: Flat = _view.world2d
	var me: Actor2d = _view.figures[_client.seat]
	var friend: Actor2d = _view.figures[FRIEND]
	var foe: Actor2d = _view.figures[FOE]
	for one: Actor2d in [me, friend, foe]:
		t.check(one.token.visible and one.token.get_parent() == world.bodies and one.token.position == Flat.whole(Flat.spot(one.position)), "%s stands in the picture where it is in the world" % one.kind)
		t.check(one.token.top > 10.0 and (world.to_screen(one.position) - world.in_window(Vector2(0, one.token.top))).distance_to(one.plate.get_global_transform().origin) < world.in_window(Vector2.ONE).length(), "%s: the name is over it in the window: %s, %s" % [one.kind, one.plate.get_global_transform().origin, world.to_screen(one.position)])
		for degrees: float in [0.0, 90.0, 200.0]:
			var ahead := Vector3(-sin(deg_to_rad(degrees)), 0, -cos(deg_to_rad(degrees)))
			if one == me:
				_view._yaw = deg_to_rad(degrees)
				_view.figures[_client.seat].rotation.y = deg_to_rad(degrees)
			_put(one.data["id"], _server.sim.actors[one.data["id"]].position, _server.sim.actors[one.data["id"]].position + ahead)
			await _until(func() -> bool: return absf(angle_difference(one.rotation.y, deg_to_rad(degrees))) < 0.02)
			await _frames(1)
			t.check(one.token._gaze.visible and Vector2.RIGHT.rotated(one.token._gaze.rotation).distance_to(Vector2(ahead.x, ahead.z)) < 0.05, "%s at %d degrees: the wedge points where it looks" % [one.kind, degrees])
	t.check(foe.token.is_foe() and not friend.token.is_foe() and not me.token.is_foe() and me.token._ring_color() == Token.OWN and friend.token._ring_color() != Token.OWN and foe.token._ring_color() == Token.FOE, "one's own, a friend and a foe are told apart")
	t.check(me.plate.rows.is_empty() and me.token._health.visible, "no name over one's own hero, but the hit points are there")
	t.check(friend.plate.rows[-1][0] == "Ася" and friend.plate.rows[0][0] == "32/32 HP" and foe.plate.rows[-1][0] == foe.data["name"] and friend.plate.rows[0][1] != foe.plate.rows[0][1], "a friend and a foe have names of different colours: %s" % [friend.plate.rows])
	t.check(friend.token._was[-1] == 16 and world.bodies.y_sort_enabled and world.bodies.get_index() > 0, "whole, on the floor, and who is lower in the picture is in front")

	var sick: Node = _server.sim.actors[FRIEND]
	sick.hp = 8
	await _until(func() -> bool: return friend.data["hp"] == 8)
	await _frames(2)
	t.check(friend.token._was[-1] == 4 and friend.plate.rows[0][0] == "8/32 HP", "a quarter of the hit points is left of the bar and in the words")
	sick.hidden = 5
	await _until(func() -> bool: return friend.data["hidden"])
	await _frames(2)
	t.check(is_equal_approx(friend.token._shape.modulate.a, 0.35) and is_equal_approx(friend.token._gaze.modulate.a, 0.35) and is_equal_approx(friend.token._shade.modulate.a, 0.35) and "скрыт" in friend.plate.rows[0][0], "the team sees a hidden one faintly, as in 3D")
	sick.hidden = 0
	sick.away_until = _server.sim.tick + 100000
	await _until(func() -> bool: return friend.data["away"] > 0 and not friend.visible)
	await _frames(2)
	t.check(not friend.token.visible and not friend.plate.visible, "whom the eyes do not see has neither a token nor a name")
	sick.away_until = 0
	await _until(func() -> bool: return friend.visible)
	await _frames(2)
	t.check(friend.token.visible and friend.plate.visible and friend.token._shape.modulate.a == 1.0, "and then it is there again")

	sick.prone = true
	await _until(func() -> bool: return friend.data["prone"])
	await _frames(2)
	t.check(friend.token.lies() and not friend.token._gaze.visible and friend.token.z_index == -1 and foe.token.z_index == 0 and friend.token._health.visible, "who is knocked down lies under the feet of the others and looks nowhere")
	var alive: Color = friend.token._tinted(Token.LOOKS["wizard"][1])
	sick.hp = 0
	sick.dead = true
	await _until(func() -> bool: return friend.data["dead"])
	await _frames(2)
	t.check(friend.token._tinted(Token.LOOKS["wizard"][1]) != alive and not friend.token._health.visible and "пал" in friend.plate.rows[0][0], "the dead have lost their colour and their hit points")

	_server.sim.actors[FOE].disengage_until = _server.sim.tick + 100000
	await _until(func() -> bool: return foe.backs)
	await _frames(2)
	t.check("отходит" in foe.plate.rows[-1][0], "over a foe that backs away it is said: %s" % [foe.plate.rows])
	foe.show_will(true, 2)
	t.check(foe.will == 2 and foe.token._was[2] == foe.open, "a boss shows how much will it has left")
	foe.set_open(true)
	t.check("ОТКРЫТ" in foe.title() and foe.token._tinted(Color.BLACK) != Color.BLACK, "an open one is bright")
	foe.show_will(false, 0)
	t.check(foe.will == -1, "and nobody else has it")
	t.groups_done += 1


## A body of its own beside the game's: the game sets these every frame for those it knows.
func _extra(kind: String, look := "") -> Actor2d:
	var state: Dictionary = _view.figures[FOE].data.duplicate(true)
	state.merge({"kind": kind, "look": look, "pos": Vector3(3, 0, 2), "yaw": 0.0, "name": "Проба", "weapon": "bow"}, true)
	var one: Actor2d = _view.new_figure()
	one.build(kind, look)
	one.position = state["pos"]
	_view.add_child(one)
	one.apply(state)
	return one


func _in_the_air() -> void:
	var one := _extra("bard")
	await _frames(2)
	var floor_at := one.token.position
	t.check(one.token._shape.position.y == 0.0, "it stands")
	var top := one.token.top
	one.lift = 1.0
	await _frames(2)
	t.check(one.token._shape.position.y == -Token.RAISE and one.token._shade.position.y == 0.0 and one.token.position == floor_at and one.token.top == top + Token.RAISE, "a flying one is higher, its shadow stays on the floor, the name goes up with it")
	one.lift = 0.0
	LeapView.show({1: one}, [{"kind": "leap", "owner": 1, "off": 0, "until": 10, "start": one.position, "to": one.position}], 5.0)
	await _frames(1)
	t.check(one.token._shape.position.y == -roundf(LeapView.HEIGHT * Token.RAISE), "in the middle of a leap it is at the height the view says")
	one.hop = 0.0
	var steed := _extra("steed")
	steed.predicted = true
	one.steed = steed
	one.saddle = 0.7
	one.target_pos = Vector3(4, 0, 2)
	await _until(func() -> bool: return one.position.distance_to(one.target_pos) < 0.001)
	await _frames(2)
	t.check(steed.position == one.position and one.token.position.y > steed.token.position.y and one.token.position.x == steed.token.position.x and one.token._shape.position.y < 0.0, "a rider is over the steed that goes with him, and drawn after it")
	var bird := _extra("familiar", "owl")
	await _frames(1)
	bird.perch = bird.position + Vector3(2, 1.5, 0)
	await _frames(3)
	t.check(bird.away_from_perch() > 0.3 and bird.token.position.x > Flat.spot(bird.position).x and absf(bird.token._gaze.rotation) < 1.4, "a bird flies to its perch and looks there: %.2f" % bird.token._gaze.rotation)
	await _until(func() -> bool: return bird.away_from_perch() < 0.01)
	await _frames(2)
	t.check(bird.token.position == Flat.whole(Flat.spot(bird.perch)) and bird.token._shape.position.y == -roundf(1.5 * Token.RAISE) and bird.eyes_at(0.2).distance_to(bird.perch) < 0.4, "and sits there")
	var ghost := _extra("bard")
	ghost.nameless = true
	ghost.set_ghostly(0.42)
	await _frames(2)
	t.check(ghost.plate.rows.is_empty() and not ghost.token._health.visible and is_equal_approx(ghost.token._shape.modulate.a, 0.58), "a reflection is thin and has no name")
	var falls: Dictionary = one.data.duplicate()
	falls["falling"] = true
	one.steed = null
	one.apply(falls)
	await _frames(20)
	t.check(one.token._shape.scale.x < 0.95, "who falls off the edge grows small")
	for extra: Node in [one, steed, bird, ghost]:
		extra.free()
	t.groups_done += 1


## With files named as docs/2d/ART.md says the picture is there instead of the disc.
func _pictures() -> void:
	var was := Art._found
	var bare := Art.off
	Art.off = false
	Art._found = {}
	t.check(Art.picture("heroes/nobody") == null and Art._found.has("heroes/nobody"), "without a file there is no picture, and it is looked for once")
	for kind: String in Token.LOOKS:
		t.check((Token.LOOKS[kind][0] as String).split("").size() > 0 and Array((Token.LOOKS[kind][0] as String).split("")).all(func(letter: String) -> bool: return Token.GLYPHS.has(letter) and Token.GLYPHS[letter].size() == 7 and Token.GLYPHS[letter].all(func(row: String) -> bool: return row.length() == 5)), kind + ": its letters can be drawn")
	for kind: String in C.HEROES.keys() + C.MONSTERS.keys():
		t.check(Token.LOOKS.has(kind) and C.HEROES.keys().filter(func(other: String) -> bool: return Token.LOOKS[other] == Token.LOOKS[kind]).size() <= 1, kind + " has a look of its own")
	var sheet := func(size: Vector2i) -> Texture2D: return ImageTexture.create_from_image(Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8))
	Art._found = {"heroes/fighter": sheet.call(Vector2i(64, 32)), "heroes/ranger": sheet.call(Vector2i(64, 32)), "monsters/keeper": sheet.call(Vector2i(128, 64)), "heroes/bard": null, "weapons/longbow": sheet.call(Vector2i(16, 16))}
	Art.still = ["heroes/ranger_", "monsters/keeper_", "heroes/bard_"]
	var one := _extra("ranger")
	var boss := _extra("keeper")
	var plain := _extra("bard")
	await _frames(2)
	t.check(one.is_carved() and boss.is_carved() and not plain.is_carved(), "whoever has a file is drawn by it")
	t.check(one.token.top == 32 + 2 + Token.BAR.y + 3 and boss.token.top == 64 + 2 + Token.BAR.y + 3, "the name is over the head of the picture: %s, %s" % [one.token.top, boss.token.top])
	t.check(not one.token._left and one.token._blade.visible and one.token._blade.texture.get_width() == 16 and is_equal_approx(one.token._blade.rotation, -PI / 2) and not plain.token._blade.visible, "the bow is in the hand and points where the hero looks")
	var turned := one.data.duplicate()
	turned.merge({"yaw": PI / 2, "moving": true}, true)
	one.apply(turned)
	var frames := {}
	await _until(func() -> bool:
		frames[one.token._was[6]] = true
		return one.token._left and frames.size() == 2)
	t.check(one.token._left and one.token._blade.flip_v and frames.size() == 2, "it turns to the left with the weapon and walks in two frames")
	# Whatever the size of a weapon, its handle is in the same place and its point goes where the hero looks; to the left it is upside down.
	for case: Array in [[Vector2i(16, 16), Rect2i(1, 6, 14, 3), Vector2(2, 7)], [Vector2i(24, 16), Rect2i(1, 6, 22, 3), Vector2(2, 7)], [Vector2i(16, 24), Rect2i(3, 1, 6, 22), Vector2(8, 12)]]:
		var image := Image.create_empty(case[0].x, case[0].y, false, Image.FORMAT_RGBA8)
		image.fill_rect(case[1], Color.WHITE)
		Art._found["weapons/longbow"] = ImageTexture.create_from_image(image)
		for yaw: float in [-PI / 2, PI / 2]:
			turned["yaw"] = yaw
			one.apply(turned)
			await _until(func() -> bool: return absf(angle_difference(one.rotation.y, yaw)) < 0.001 and one.token._blade.texture == Art._found["weapons/longbow"])
			await _frames(1)
			var blade: Sprite2D = one.token._blade
			var held: Vector2 = case[2] + Vector2.ONE * 0.5
			if yaw > 0.0:
				held.y = case[0].y - held.y
			var hand: Vector2 = blade.transform * (blade.offset + held) - one.token.middle() + one.token.position
			t.check(hand.distance_to(Vector2(-signf(yaw) * (Token.HAND + 0.5), -0.5)) < 1.1, "a weapon of %s is held by its handle, looking %.1f: %s" % [case[0], yaw, hand])
	# What is aimed at in a picture is its chest, and its edges are the edges of the body; a disc has its middle on its place.
	t.check(one.token.lift() == 14.0 and boss.token.lift() == 29.0 and Token.chest() == 14.0 and one.token.middle() == one.token.feet() - Vector2(0, 14), "the middle is the chest: %s, %s" % [one.token.lift(), boss.token.lift()])
	for part: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, -1), Vector2(-0.6, 0.8)]:
		var at: Vector2 = one.token.middle() + part * one.token.half()
		t.check(one.token.covers(at) and one.token.part(at).distance_to(part * one.radius) < 0.001, "on the picture at %s: %s" % [part, one.token.part(at)])
	t.check(one.token.covers(one.token.feet()) and not one.token.covers(one.token.middle() + Vector2(14, -14)) and not one.token.covers(one.token.feet() - Vector2(0, 32)), "from the feet to the head, and not the empty corners of the file")
	Art._found = was
	Art.still = []
	Art.off = bare
	for extra: Node in [one, boss, plain]:
		extra.free()
	t.groups_done += 1


## Nothing stays in the picture after its body.
func _gone() -> void:
	await _frames(2)
	var world: Flat = _view.world2d
	var known := func() -> int: return _view.figures.size() + 2 # and the mechanic, and the sailor
	t.check(_tokens(world) == known.call() and world.words.get_child_count() == known.call(), "one token and one name for a body: %d of %d" % [_tokens(world), known.call()])
	var friend: Actor2d = _view.figures[FRIEND]
	var token: Node = friend.token
	var plate: Node = friend.plate
	var before := _tokens(world)
	_server.sim.actors[FRIEND].queue_free()
	_server.sim.actors.erase(FRIEND)
	await _until(func() -> bool: return not _view.figures.has(FRIEND))
	await _frames(2)
	t.check(not is_instance_valid(friend) and not is_instance_valid(token) and not is_instance_valid(plate) and _tokens(world) == before - 1, "a body that is gone takes both along")
	_view._epoch = -1 # as a loaded game
	await _until(func() -> bool: return _view._epoch != -1)
	await _frames(2)
	t.check(_tokens(world) == known.call() and world.words.get_child_count() == known.call(), "all are made anew, and nobody is there twice")
	var mine: Node = _view.figures[_client.seat].token
	_main.show_menu("")
	await _frames(3)
	t.check(not is_instance_valid(mine) and not is_instance_valid(world), "and all go with the game")
	t.groups_done += 1


## How many bodies stand in the picture: the things of the place (view2d/props2d.gd) are among them there, and are not bodies.
static func _tokens(world: Flat) -> int:
	return world.bodies.get_children().filter(func(one: Node) -> bool: return one is Token).size()
