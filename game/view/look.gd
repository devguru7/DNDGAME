extends RefCounted
## Finds the carved model of a figure and hands out its joints. Resources come from the
## project only and are loaded once; when a model is missing or incomplete the caller
## builds the plain wooden figure instead and the reason goes to the log.

const C := preload("res://core/config.gd")
const Forms := preload("res://core/forms.gd")
const Pets := preload("res://core/pets.gd")

const FOLDER := "res://assets/figures/"
## Without these joints the model cannot be moved; everything else is optional.
const NEEDED := ["Hips", "Torso", "Head", "LeftArm", "LeftForearm", "RightArm", "RightForearm",
	"LeftLeg", "LeftShin", "LeftFoot", "RightLeg", "RightShin", "RightFoot"]
const WINGED := ["Hips", "Torso", "Head", "Folded", "LeftWing", "LeftTip", "RightWing", "RightTip", "Tail", "LeftFoot", "RightFoot"]

static var folder := FOLDER # automated checks point it at an empty place
static var _scenes: Dictionary = {} # path -> PackedScene, or null after a failure


static func path_of(kind: String, look: String) -> String:
	match kind:
		"hound": # the scarf of the owner
			return folder + "hound_" + C.look_or_default("ranger", look) + ".glb"
		"familiar":
			return folder + (look if look != "cat" else "cat_spirit") + ".glb"
		"steed":
			return folder + "steed_" + (look if Pets.SPIRITS.has(look) else "celestial") + ".glb"
		"zombie":
			return folder + "zombie_" + (look if look == "lookout" else "guard") + ".glb"
	if Forms.ALL.has(kind): # a beast wears the colours of the druid inside
		return folder + kind + "_" + C.look_or_default("druid", look) + ".glb"
	return folder + (kind if not C.LOOKS.has(kind) else kind + "_" + C.look_or_default(kind, look)) + ".glb"


static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		var found: PackedScene = null
		if ResourceLoader.exists(path, "PackedScene"):
			found = load(path) as PackedScene
		if found == null:
			print("Облик: нет модели %s — показана простая фигура" % path)
		_scenes[path] = found
	return _scenes[path]


## {"root": Node3D, joint name: Node3D, ...}, or {} when the plain figure has to do.
static func make(kind: String, look: String) -> Dictionary:
	var path := path_of(kind, look)
	var found := scene(path)
	if found == null:
		return {}
	var root := found.instantiate() as Node3D
	if root == null:
		return {}
	var joints := {"root": root}
	for node: Node in root.find_children("*", "Node3D", true, false):
		if not str(node.name).ends_with("Shape"):
			joints[str(node.name)] = node
	for name: String in (WINGED if Pets.winged(kind, look) else NEEDED):
		if not joints.has(name):
			print("Облик: в модели %s нет сустава %s — показана простая фигура" % [path, name])
			_scenes[path] = null
			root.free()
			return {}
	return joints
