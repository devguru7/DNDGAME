extends RefCounted
## The outfits: every one loads, moves and stays an appearance; the choice survives
## joining, replaying, loading and an old save.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Actor := preload("res://sim/actor.gd")
const Match := preload("res://sim/match.gd")
const Save := preload("res://sim/save.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Figure := preload("res://view/figure.gd")
const Look := preload("res://view/look.gd")
const Kin := preload("res://core/kin.gd")
const Physique := preload("res://view/physique.gd")
const Motion := preload("res://view/motion.gd")
const Wardrobe := preload("res://view/wardrobe.gd")
const Pets := preload("res://core/pets.gd")
const Gallery := preload("res://tests/gallery.gd")
const Ports := preload("res://tests/ports.gd")

const STEP := 1.0 / 60.0

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_models()
	await _contract()
	await _feet()
	await _species()
	await _choice()
	await _joining()
	_wings()


func _state(kind: String) -> Dictionary:
	return {"name": "x", "pos": Vector3.ZERO, "yaw": 0.0, "hp": 5, "max_hp": 5, "dead": false, "dying": false, "stable": false,
		"prone": false, "moving": false, "hidden": false, "falling": false, "weapon": "bow" if kind == "rogue" else "", "react": "off"}


func _figure(kind: String, look: String, own := true) -> Figure:
	var figure := Figure.new()
	figure.own = own
	figure.on_map = false
	figure.build(kind, look)
	t.root.add_child(figure)
	figure.set_process(false)
	figure.apply(_state(kind))
	return figure


func _all() -> Array:
	var out: Array = [["guard", ""], ["lookout", ""], ["keeper", ""], ["mechanic", ""]]
	for kind: String in C.LOOKS:
		for entry: Array in C.LOOKS[kind]:
			out.append([kind, entry[0]])
	return out


## The gallery shows every bird on the wing where the camera looks, and sitting without the pose.
func _wings() -> void:
	for look: String in Pets.FORMS.keys().filter(func(form: String) -> bool: return Pets.winged("familiar", form)):
		for pose: String in ["rest", "fly"]:
			var bird := _figure("familiar", look)
			Gallery.advance(bird, pose, 0.0)
			var spread: bool = bird._joints["LeftWing"].visible and bird._joints["RightWing"].visible and not bird._joints["Folded"].visible
			t.check(spread == (pose == "fly") and is_equal_approx(bird._motion._air, 1.0 if pose == "fly" else 0.0), "%s, %s: the wings are %s" % [look, pose, "open" if spread else "folded"])
			t.check(bird.position == Vector3.ZERO and bird._body.position.length() < 0.5, "%s, %s: it is in the frame: %s" % [look, pose, bird._body.position])
			bird.free()
	t.groups_done += 1


func _models() -> void:
	t.check(C.LOOKS.keys() == C.HEROES.keys(), "every class has outfits")
	for kind: String in C.LOOKS:
		var ids := {}
		for entry: Array in C.LOOKS[kind]:
			ids[entry[0]] = true
		t.check(ids.size() == 3, "three outfits for " + kind)
	t.check(C.look_or_default("fighter", "") == "channel" and C.look_or_default("fighter", "../x") == "channel" and C.look_or_default("guard", "x") == "", "unknown outfits fall back")
	for entry: Array in _all():
		var joints := Look.make(entry[0], entry[1])
		var label := "%s %s" % entry
		t.check(not joints.is_empty(), "the model loads: " + label)
		if joints.is_empty():
			continue
		var root: Node3D = joints["root"]
		var triangles := 0
		var painted := true
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				triangles += mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
				painted = painted and (mesh.surface_get_material(i) as BaseMaterial3D).vertex_color_use_as_albedo
		t.check(triangles > 1500 and triangles < 8000 and painted, "%s: %d painted triangles" % [label, triangles])
		root.free()
	t.groups_done += 1


## The same calls work for the carved models and for the plain figure behind them.
func _contract() -> void:
	for folder: String in [Look.FOLDER, "res://assets/nowhere/"]:
		Look.folder = folder
		var carved := folder == Look.FOLDER
		var sizes := {}
		for entry: Array in _all():
			var figure := _figure(entry[0], entry[1], false)
			var label := "%s %s%s" % [entry[0], entry[1], "" if carved else " (plain)"]
			t.check(figure.is_carved() == carved, "the right figure is shown: " + label)
			var shape: CapsuleShape3D = figure._collider.shape
			var seen: String = "%.3f %.3f" % [shape.radius, shape.height]
			t.check(sizes.get(entry[0], seen) == seen, "clothes do not change the body: " + label)
			sizes[entry[0]] = seen
			for call: String in ["swing", "swing", "cast", "strum", "defend", "shove", "flinch", "answer"]:
				figure.call(call)
				for i in 9:
					figure._process(STEP)
			figure.windup(0.5)
			figure.set_cracked(true)
			figure.set_cracked(false)
			figure.busy = true
			for i in 6:
				figure._process(STEP)
			figure.busy = false
			for change: Dictionary in [{"hidden": true}, {"prone": true}, {"dead": true}, {"falling": true}, {"weapon": "sword", "react": "on"}]:
				figure.apply(_state(entry[0]).merged(change, true))
				for i in 6:
					figure._process(STEP)
			var sound := true
			for name: String in figure._joints:
				sound = sound and (figure._joints[name] as Node3D).transform.is_finite()
			t.check(sound, "every joint stays finite: " + label)
			# From the eyes: no helmet, chest or legs in front of the camera.
			figure.apply(_state(entry[0]))
			figure.set_first_person(true)
			var hidden := true
			for name: String in ["Head", "Torso", "Hips", "LeftLeg", "RightShin"]:
				for child: Node in figure._joints[name].get_children():
					if str(child.name).ends_with("Shape") or child is MeshInstance3D:
						hidden = hidden and not (child as Node3D).visible
			t.check(hidden, "nothing of the body blocks the eyes: " + label)
			figure.set_first_person(false)
			var back := true
			for child: Node in figure._joints["Torso"].get_children():
				if str(child.name).ends_with("Shape"):
					back = back and (child as Node3D).visible
			t.check(back and is_equal_approx((figure._joints["LeftArm"] as Node3D).position.x, -0.36), "and it returns over the shoulder: " + label)
			figure.free()
		await t.process_frame
	Look.folder = Look.FOLDER
	Look._scenes.clear()
	t.groups_done += 1


## A planted foot carries the body without sliding; nobody walks above or under the floor.
func _feet() -> void:
	for entry: Array in [["fighter", "channel"], ["rogue", "scout"], ["guard", ""]]:
		for move: Vector3 in [Vector3(0, 0, -4.5), Vector3(0, 0, -6.2), Vector3(0, 0, 4.5)]:
			var figure := _figure(entry[0], entry[1])
			figure.predicted = true
			figure._process(STEP)
			var slid := 0.0
			var carried := 0
			var lowest := INF
			var was := {}
			for i in 180:
				figure.position += move * STEP
				figure._process(STEP)
				if i < 60:
					continue
				for side: String in ["LeftFoot", "RightFoot"]:
					var at: Vector3 = (figure._joints[side] as Node3D).global_position
					lowest = minf(lowest, at.y / figure._body.scale.y - Motion.ANKLE)
					var down: bool = at.y / figure._body.scale.y < Motion.ANKLE + 0.02
					if down and was.has(side):
						slid += Vector2(at.x - was[side].x, at.z - was[side].z).length()
						carried += 1
					if down:
						was[side] = at
					else:
						was.erase(side)
			var speed := slid / maxf(1.0, carried) / STEP
			t.check(carried > 20 and speed < move.length() * 0.3, "%s at %.1f m/s: a planted foot drifts %.2f m/s" % [entry[0], move.length(), speed])
			t.check(lowest > -0.05, "%s: feet stay on the floor, lowest %.3f" % [entry[0], lowest])
			figure.free()
	# On the stairs both feet find their steps.
	var climber := _figure("fighter", "beacon")
	climber.predicted = true
	climber.on_map = true
	climber.position = Vector3(15, Map.height_at(15, 0), 0)
	climber.rotation.y = -PI / 2
	for i in 60:
		climber._process(STEP)
	for side: String in ["LeftFoot", "RightFoot"]:
		var at: Vector3 = (climber._joints[side] as Node3D).global_position
		t.check(absf(at.y - Motion.ANKLE - Map.height_at(at.x, at.z)) < 0.06, "%s rests on the slope: %.3f" % [side, at.y - Motion.ANKLE - Map.height_at(at.x, at.z)])
	climber.free()
	await t.process_frame
	t.groups_done += 1


## Every outfit on every species: one height with the server, whole joints, nothing before
## the eyes, feet on the floor. No model is stored for a combination.
func _species() -> void:
	var worn := 0
	for kin: String in Kin.ALL:
		for line: String in Kin.ALL[kin]["lines"]:
			var one := Figure.new()
			t.root.add_child(one)
			one.build("fighter", "channel", "", Kin.join(kin, line))
			var told: Array = one._joints["Head"].get_children().filter(func(child: Node) -> bool: return child is MeshInstance3D and (str(child.name).begins_with("Kin") or str(child.name).begins_with("Trim")))
			t.check(told.is_empty() == (kin == "human"), "%s %s is told from a human by the head: %d pieces" % [kin, line, told.size()])
			one.free()
		var line: String = Kin.ALL[kin]["lines"].keys()[0]
		var body := Kin.body(kin)
		var sound := true
		var tall := true
		var hidden := true
		for entry: Array in _all():
			if not C.HEROES.has(entry[0]):
				continue
			var figure := Figure.new()
			figure.on_map = false
			figure.build(entry[0], entry[1], "", Kin.join(kin, line))
			t.root.add_child(figure)
			figure.set_process(false)
			figure.apply(_state(entry[0]).merged({"kin": kin, "line": line, "large": 0}))
			var shape: CapsuleShape3D = figure._collider.shape
			tall = tall and is_equal_approx(shape.height, body["height"]) and is_equal_approx(shape.radius, body["radius"]) \
				and absf(figure._body.scale.y * Physique.crown(kin) / Physique.crown("human") - float(body["height"]) / 1.8) < 0.001
			for call: String in ["swing", "cast", "exhale", "flinch"]:
				figure.call(call)
				for i in 4:
					figure._process(STEP)
			for name: String in figure._joints:
				sound = sound and (figure._joints[name] as Node3D).transform.is_finite()
			figure.set_first_person(true)
			for name: String in ["Head", "Torso", "Hips", "Jaw", "Tail", "Tail2", "Tail3"]:
				for child: Node in (figure._joints[name] as Node).get_children() if figure._joints.has(name) else []:
					hidden = hidden and not (child is MeshInstance3D and (child as MeshInstance3D).visible)
			worn += 1
			figure.free()
		t.check(tall, "%s stands as tall as on the server in every outfit" % kin)
		t.check(sound, "%s: every joint stays finite" % kin)
		t.check(hidden, "%s: nothing of the body blocks the eyes" % kin)
		await t.process_frame
	t.check(worn == 324, "twelve classes, three outfits, nine species: %d" % worn)
	# The colours reach the meshes, once for all who share them.
	var ids := {}
	for i in 2:
		var orc := Figure.new()
		orc.build("rogue", "shadow", "", "orc")
		var head: MeshInstance3D = orc._joints["Head"].get_node("HeadShape")
		ids[head.mesh.get_instance_id()] = true
		var skins := {}
		for surface in head.mesh.get_surface_count():
			for tint: Color in head.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]:
				if roundi(tint.a * 10.0) == Physique.SKIN:
					skins[Color(tint, 1.0).to_html(false).left(1)] = true
		t.check(skins.size() == 1 and skins.has("7"), "the skin of an orc is green: %s" % [skins.keys()])
		orc.free()
	t.check(ids.size() == 1, "two orcs share one painted mesh")
	var dragon := Figure.new()
	dragon.build("barbarian", "whaler", "", "dragonborn:blue")
	var strands := 0
	for name: String in dragon._joints:
		for child: Node in (dragon._joints[name] as Node).get_children():
			for surface in (child as MeshInstance3D).mesh.get_surface_count() if child is MeshInstance3D else 0:
				var arrays := (child as MeshInstance3D).mesh.surface_get_arrays(surface)
				for corner: int in arrays[Mesh.ARRAY_INDEX]:
					strands += int(roundi(arrays[Mesh.ARRAY_COLOR][corner].a * 10.0) in [Physique.HAIR, Physique.BROW, Physique.BEARD])
	t.check(strands == 0, "a dragonborn wears no hair or beard: %d" % strands)
	dragon.free()
	# A giant grows on the screen as in the simulation, and comes back.
	var giant := Figure.new()
	giant.build("fighter", "channel", "", "goliath:stone")
	t.root.add_child(giant)
	giant.set_process(false)
	var state := _state("fighter").merged({"kin": "goliath", "line": "stone", "large": 0})
	giant.apply(state)
	var small := giant._body.scale.x
	giant.apply(state.merged({"large": 999}, true))
	for i in 180:
		giant._process(STEP)
	t.check(absf(giant._body.scale.x / small - 1.3) < 0.01 and is_equal_approx((giant._collider.shape as CapsuleShape3D).height, 2.2 * 1.3), "a grown goliath: x%.2f" % (giant._body.scale.x / small))
	giant.apply(state.merged({"large": 0}, true))
	for i in 180:
		giant._process(STEP)
	t.check(absf(giant._body.scale.x / small - 1.0) < 0.01, "and its own size again")
	giant.free()
	for origin: String in ["dwarf", "gnome:rock", "halfling", "elf:high", "goliath:hill"]:
		var walker := Figure.new()
		walker.on_map = false
		walker.predicted = true
		walker.build("rogue", "scout", "", origin)
		t.root.add_child(walker)
		walker.set_process(false)
		walker.apply(_state("rogue").merged({"kin": origin.get_slice(":", 0), "large": 0}))
		var lowest := INF
		var highest := 0.0
		for i in 150:
			walker.position.z -= 4.5 * STEP
			walker._process(STEP)
			if i > 60:
				for side: String in ["LeftFoot", "RightFoot"]:
					var high: float = (walker._joints[side] as Node3D).global_position.y / walker._body.scale.y - Motion.ANKLE
					lowest = minf(lowest, high)
					highest = maxf(highest, high)
		t.check(lowest > -0.05 and lowest < 0.03 and highest > 0.04, "%s: feet touch the floor and lift from it, %.3f to %.3f" % [origin, lowest, highest])
		walker.free()
	# With no models at all the boxes are as tall as the species too.
	Look.folder = "res://assets/nowhere/"
	var plain := Figure.new()
	plain.build("wizard", "stars", "", "gnome:forest")
	t.check(not plain.is_carved() and is_equal_approx(plain._body.scale.x, 1.1 / 1.8), "the plain figure is as small as the gnome")
	plain.free()
	Look.folder = Look.FOLDER
	Look._scenes.clear()
	await t.process_frame
	t.groups_done += 1


func _match() -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	return sim


func _choice() -> void:
	var sim := _match()
	sim.add_hero(1, "fighter", "Мирон", "beacon")
	sim.add_hero(2, "fighter", "Мирон", "veteran")
	sim.add_hero(3, "wizard", "Ася", "nonsense")
	t.check(sim.actors[1].look == "beacon" and sim.actors[2].look == "veteran" and sim.actors[3].look == "stars", "each hero wears what was asked for")
	var plain: Dictionary = sim.actors[1].state()
	var other: Dictionary = sim.actors[2].state()
	for key: String in plain:
		if key not in ["id", "seat", "pos", "yaw", "look"]:
			t.check(plain[key] == other[key], "an outfit changes nothing else: " + key)
	t.check(sim.actors[1].radius == sim.actors[2].radius and sim.actors[1].base_speed == sim.actors[2].base_speed and sim.actors[1].stats == sim.actors[2].stats, "nor armour, reach or speed")
	t.check(sim.set_look(1, "channel") == "" and sim.set_look(1, "stars") != "" and sim.actors[1].look == "channel", "only outfits of the own class")
	sim.game_master("start", {"scene": "mission"})
	t.check(sim.set_look(1, "beacon") != "" and sim.actors[1].look == "channel", "clothes are changed before the start")
	var file := Save.capture(sim)
	sim.game_master("replay", {})
	t.check(sim.actors[2].look == "veteran" and sim.actors[3].look == "stars", "a replay keeps the clothes")
	sim.load_state(file)
	t.check(sim.actors[1].look == "channel" and sim.actors[2].look == "veteran", "so does a loaded game")
	sim.game_master("lobby", {})
	t.check(sim.actors[2].look == "veteran", "and the way back to the room")
	for body: Dictionary in file["bodies"]:
		if body["id"] == 1:
			body.erase("look") # a file of build 0.5
		elif body["id"] == 2:
			body["look"] = "removed-later"
	sim.load_state(file)
	t.check(sim.actors[1].look == "channel" and sim.actors[2].look == "channel", "old and unknown outfits in a file become the first one")
	sim.get_parent().queue_free()

	# A file of the first format still opens; its header is all that differs.
	var folder := ProjectSettings.globalize_path("user://looks-test-%d" % OS.get_process_id())
	var path := folder.path_join("old.tbsave")
	Save.write(path, file)
	var bytes := FileAccess.get_file_as_bytes(path)
	var end := bytes.find(10)
	var header := bytes.slice(0, end).get_string_from_utf8()
	t.check(header.begins_with("THIRDBELL-SAVE 2 " + C.VERSION), "new files carry the new format: " + header.left(28))
	var old := FileAccess.open(path, FileAccess.WRITE)
	old.store_buffer((header.replace("SAVE 2 " + C.VERSION, "SAVE 1 0.5-e") + "\n").to_utf8_buffer() + bytes.slice(end + 1))
	old.close()
	t.check(Save.read(path).has("data"), "a save of the previous format is read")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)

	var wardrobe := Wardrobe.new()
	t.root.add_child(wardrobe)
	wardrobe.setup(Vector2i(64, 64))
	wardrobe.wear("rogue", "")
	var picked: Array = []
	wardrobe.chosen.connect(func(look: String) -> void: picked.append(look))
	for i in 3:
		wardrobe._step(1)
	wardrobe._step(-1)
	t.check(picked == ["smuggler", "scout", "shadow", "scout"], "the arrows go round the outfits: %s" % [picked])
	wardrobe.play()
	for i in 90:
		wardrobe._process(0.08)
	t.check(wardrobe._show_at < 0.0 and not wardrobe._running, "the demonstration ends by itself")
	wardrobe.queue_free()
	await t.process_frame
	t.groups_done += 1


func _join(port: int, cls: String, name: String, look: String) -> Client:
	var client := Client.new()
	t.root.add_child(client)
	client.start("127.0.0.1", port, "hero-code", cls, name, null, "", look)
	for i in 200:
		await t.physics_frame
		await t.process_frame
		if client._done or not client.snap.is_empty():
			break
	return client


func _look_of(client: Client, id: int) -> String:
	for state: Dictionary in client.snap["actors"]:
		if state["id"] == id:
			return state["look"]
	return "?"


func _joining() -> void:
	var folder := ProjectSettings.globalize_path("user://looks-net-%d" % OS.get_process_id())
	var server := Server.new()
	server.save_dir = folder
	t.root.add_child(server)
	var port := Ports.spare()
	t.check(server.start(port, {"gm": "master-code", "hero": "hero-code"}) == OK, "looks test server starts")
	var reasons: Array = []
	var forger := Client.new()
	t.root.add_child(forger)
	forger.failed.connect(func(reason: String) -> void: reasons.append(reason))
	forger.start("127.0.0.1", port, "hero-code", "fighter", "Чужой", null, "", "stars")
	for i in 60:
		await t.physics_frame
		await t.process_frame
	t.check(reasons == ["Неизвестный облик"] and server._seats.is_empty(), "the server refuses an outfit of another class: %s" % [reasons])
	forger.queue_free()

	# Two warriors with one name, told apart by nothing but their clothes and seats.
	var first := await _join(port, "fighter", "Мирон", "veteran")
	var second := await _join(port, "fighter", "Мирон", "beacon")
	t.check(first.seat == 1 and second.seat == 2 and _look_of(second, 1) == "veteran" and _look_of(first, 2) == "beacon", "everyone sees everyone's outfit")
	first.send_command("look", {"id": "channel"})
	for i in 20:
		await t.physics_frame
		await t.process_frame
	t.check(_look_of(second, 1) == "channel", "a change in the waiting room reaches the others")
	server.sim.game_master("start", {"scene": "yard"})
	server.sim.actors[1].hp = 11
	server.sim.actors[2].hp = 22
	server.sim.game_master("pause", {})
	t.check(server.save_game("manual") == "" and server.load_game("manual") == "", "saved and loaded with both present")
	for i in 20:
		await t.physics_frame
		await t.process_frame
	t.check(first.seat == 1 and second.seat == 2 and server.sim.actors[1].hp == 11 and server.sim.actors[2].look == "beacon", "namesakes return to their own bodies")
	# Everybody left, the server started again: the clothes tell who is who.
	first.queue_free()
	second.queue_free()
	for i in 20:
		await t.physics_frame
		await t.process_frame
	server._seats.clear()
	for id: int in [1, 2]:
		server.sim.remove_hero(id)
	server.load_game("manual")
	var back := await _join(port, "fighter", "Мирон", "beacon")
	t.check(back.seat == 2 and server.sim.actors[2].hp == 22, "a namesake is recognised by the outfit: seat %d" % back.seat)
	back.queue_free()
	server.save_dir = ""
	server.queue_free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	await t.process_frame
	t.groups_done += 1
