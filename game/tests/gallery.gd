extends SceneTree
## Pictures of the figures for people to look at. It checks nothing.
##   SHOTS=dir xvfb-run -a -s "-screen 0 1600x900x24" godot --audio-driver Dummy --resolution 1600x900 \
##     --path game --script res://tests/gallery.gd -- cast=fighter,guard view=front pose=slash
## view: front, side, back, quarter. pose: rest, walk, run, back, strafe, a clip or a HOLD name.
## kin: species for the figures in turn, elf-wood,dwarf; one figure stands once for each of them.
## gap, tall: metres between the figures and of the frame, for mice and horses.
## Birds in the air: cast=familiar:owl,familiar:raven,familiar:hawk pose=fly gap=1.4 tall=1.4
## guise: face and colours in turn, hair:braids+eyes:green,hair:bun. heads=1 shows portraits. With one figure and a clip it shows the moments of the clip side by side.

const Figure := preload("res://view/figure.gd")
const Motion := preload("res://view/motion.gd")
const C := preload("res://core/config.gd")
const Stage := preload("res://view/stage_light.gd")

var options := {"cast": "", "view": "quarter", "pose": "rest", "name": "shot", "weapon": "bow", "react": "off", "dark": "", "element": "fire", "craft": "", "kin": "", "heads": "", "guise": "", "gap": "", "tall": ""}
var _count := -1


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		options[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
	_run()


func _figure(entry: String) -> Figure:
	_count += 1
	var figure := Figure.new()
	figure.solid = false
	figure.own = true
	figure.on_map = false
	figure.predicted = true
	var kind := entry.get_slice(":", 0)
	var beast := kind if Figure.Forms.ALL.has(kind) else ""
	var bloods: Array = Array((options["kin"] as String).split(","))
	figure.build(kind if beast == "" else "druid", entry.get_slice(":", 1) if ":" in entry else "", beast, str(bloods[_count % bloods.size()]).replace("-", ":"),
		str(options["guise"]).get_slice(",", _count % maxi(1, options["guise"].get_slice_count(","))).replace(":", "=").replace("+", ";"))
	figure.apply({"pos": Vector3.ZERO, "yaw": 0.0, "dead": false, "prone": false, "captured": false, "moving": false, "hp": 1, "max_hp": 1,
		"sorcery": {"element": str(options["element"]).get_slice(",", _count % options["element"].get_slice_count(",")), "craft": ["careful"] if options["craft"] != "" else [], "innate": 0} if kind == "sorcerer" else {},
		"name": "", "dying": false, "stable": false, "weapon": options["weapon"], "react": options["react"], "hidden": false})
	return figure


## Plays the pose for a while with a fixed step, so a picture is the same on any machine.
static func advance(figure: Figure, pose: String, moment: float) -> void:
	var start := figure.position
	var speeds := {"walk": Vector3(0, 0, -4.5), "run": Vector3(0, 0, -6.2), "back": Vector3(0, 0, 4.5), "strafe": Vector3(4.5, 0, 0)}
	var step := 1.0 / 60.0
	if speeds.has(pose):
		for i in int((1.0 + moment) * 60.0):
			figure.position += (speeds[pose] as Vector3).rotated(Vector3.UP, figure.rotation.y) * step
			figure._process(step)
		figure.position = start
		return
	if pose == "fly":
		figure.aloft = true # the figure tells its motion every frame
		for i in int((1.0 + moment) * 60.0):
			figure.position += Vector3(0, 0, -7.0).rotated(Vector3.UP, figure.rotation.y) * step
			figure._process(step)
		figure.position = start
		figure._body.position = Vector3(0, 0.35, 0) # it is drawn a little behind the point it flies to
		return
	if pose == "sneak":
		figure.data["hidden"] = true
	elif pose == "work":
		figure.busy = true
	elif pose == "down":
		figure.data["prone"] = true
	elif pose in ["windup", "draw"]:
		figure.windup(9.0)
	for i in 60:
		figure._process(step)
	if figure._motion.CLIPS.has(pose):
		if pose == "flinch":
			figure.flinch()
		else:
			figure._motion.play(pose)
		for i in maxi(1, int(moment * 60.0)):
			figure._process(step)


func _run() -> void:
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	Stage.light(world, options["dark"] != "")
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mesh.mesh = plane
	floor_mesh.material_override = preload("res://sim/arena.gd").material(Color(0.30, 0.33, 0.35))
	world.add_child(floor_mesh)
	var cast: Array = Array((options["cast"] as String).split(",", false))
	if cast.is_empty():
		for kind: String in C.LOOKS:
			for entry: Array in C.LOOKS[kind]:
				cast.append(kind + ":" + str(entry[0]))
	while cast.size() < maxi((options["kin"] as String).get_slice_count(","), (options["guise"] as String).get_slice_count(",")):
		cast.append(cast[0])
	var pose: String = options["pose"]
	var moments: Array = [0.0]
	var clip := Motion.CLIPS.has(pose) or preload("res://view/beast_motion.gd").CLIPS.has(pose)
	if cast.size() == 1 and (clip or pose in ["walk", "run", "back", "strafe", "fly"]):
		moments = [0.03, 0.08, 0.13, 0.2, 0.3, 0.42] if clip else [0.0, 0.07, 0.14, 0.21, 0.28, 0.35]
		if pose in ["answer", "cast", "guard", "howl", "plant", "summon", "sow", "breathe", "glide", "lay", "bid", "salute", "track", "whistle", "point"]:
			moments = [0.05, 0.15, 0.3, 0.45, 0.65, 0.9]
	var turn: float = {"front": PI, "side": PI / 2, "back": 0.0, "quarter": PI * 0.82}[options["view"]]
	var count := cast.size() * moments.size()
	var gap := 1.7
	if cast.any(func(entry: String) -> bool: return entry.begins_with("keeper")):
		gap = 2.4
	if options["gap"] != "":
		gap = float(options["gap"])
	var index := 0
	for entry: String in cast:
		for moment: float in moments:
			var figure := _figure(entry)
			figure.position = Vector3((index - (count - 1) / 2.0) * gap, 0, 0)
			figure.rotation.y = turn
			world.add_child(figure)
			figure.set_process(false) # after ready, which switches it on
			advance(figure, pose, moment)
			index += 1
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL # every figure from the same angle
	var aspect := float(root.size.x) / root.size.y
	var tall := 3.6 if gap > 2.0 else 2.6
	if options["tall"] != "":
		tall = float(options["tall"])
	camera.size = maxf(tall, count * gap / aspect)
	if options["heads"] != "": # as many portraits in a row, the heads on one line
		var row := world.get_children().filter(func(node: Node) -> bool: return node is Figure)
		for i in row.size():
			(row[i] as Node3D).position = Vector3((i - (row.size() - 1) / 2.0) * 0.95, 1.6 - (row[i] as Figure)._joints["Head"].global_position.y, 0)
		camera.size = maxf(1.0, row.size() * 0.95 / aspect)
		camera.look_at_from_position(Vector3(0, 1.75, 12.0), Vector3(0, 1.75, 0))
	else:
		camera.look_at_from_position(Vector3(0, camera.size * 0.34 + (1.2 if tall > 2.0 else 4.0), 12.0), Vector3(0, camera.size * 0.34, 0))
	camera.current = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("SHOTS")
	root.get_texture().get_image().save_png(folder.path_join(str(options["name"]) + ".png"))
	quit()
