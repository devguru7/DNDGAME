extends RefCounted
## Fits the figure of a class outfit to the body of a species: how it is built, the colour
## of its skin and hair, and what is laid over the head. One outfit serves all species: no
## model is stored for a combination. Presentation only, the size that counts is Kin.body.
##
## tools/figures/build.py marks what may be repainted in the alpha of the vertex colours.

const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")
const Look := preload("res://view/look.gd")

## head: against the body; wide: trunk and limbs; legs: their length; arms: their length;
## neck: how far the head comes forward, in radians; items: what the hands hold.
const PLAIN := {"head": 1.0, "wide": 1.0, "legs": 1.0, "arms": 1.0, "neck": 0.0, "items": 1.0}
const BUILD := {
	"human": PLAIN,
	"elf": {"head": 0.95, "wide": 0.9, "legs": 1.07, "arms": 1.02, "neck": 0.05, "items": 1.0},
	"dwarf": {"head": 1.16, "wide": 1.3, "legs": 0.74, "arms": 0.98, "neck": 0.0, "items": 1.12},
	"gnome": {"head": 1.42, "wide": 0.98, "legs": 0.8, "arms": 0.95, "neck": 0.0, "items": 1.18},
	"halfling": {"head": 1.3, "wide": 1.08, "legs": 0.86, "arms": 0.96, "neck": 0.0, "items": 1.18},
	"orc": {"head": 1.02, "wide": 1.17, "legs": 0.96, "arms": 1.06, "neck": -0.14, "items": 1.0},
	"goliath": {"head": 0.86, "wide": 1.12, "legs": 1.08, "arms": 1.03, "neck": 0.0, "items": 0.95},
	"tiefling": {"head": 0.98, "wide": 0.96, "legs": 1.03, "arms": 1.0, "neck": 0.03, "items": 1.0},
	"dragonborn": {"head": 1.04, "wide": 1.1, "legs": 1.0, "arms": 1.02, "neck": -0.06, "items": 1.0},
}
## Skin, its darker marks and hair by "species" or "species:line"; a missing one leaves what the outfit has.
const PAINT := {
	"elf:wood": {"skin": "b27c50", "hair": "6e4424"},
	"elf:drow": {"skin": "6a6078", "hair": "e9e5f0"},
	"dwarf": {"skin": "d3906c", "hair": "a4491f"},
	"gnome:forest": {"skin": "c48c5c", "hair": "e6d9b4"},
	"gnome:rock": {"skin": "d2a184", "hair": "b9b6b2"},
	"halfling": {"skin": "d79c70", "hair": "7a4a24"},
	"orc": {"skin": "7d9360", "hair": "2a2524"},
	"goliath:cloud": {"skin": "a9b6c0", "shade": "6b7f93", "hair": "e6e9ec"},
	"goliath:fire": {"skin": "8c5a4a", "shade": "5a2a22", "hair": "c1481c"},
	"goliath:frost": {"skin": "8fb0c8", "shade": "4f7ea6", "hair": "e2edf2"},
	"goliath:hill": {"skin": "a48c70", "shade": "6e573d", "hair": "4d3a2a"},
	"goliath:stone": {"skin": "8f8f8b", "shade": "55585c", "hair": "3c3c3d"},
	"goliath:storm": {"skin": "7d88a6", "shade": "465076", "hair": "2e3550"},
	"tiefling:infernal": {"skin": "b24a3c", "hair": "2a1620"},
	"tiefling:abyssal": {"skin": "7e5698", "hair": "1f1830"},
	"tiefling:chthonic": {"skin": "93a09c", "hair": "20292c"},
	"dragonborn:red": {"skin": "ac352a"}, "dragonborn:gold": {"skin": "d2a043"}, "dragonborn:brass": {"skin": "b98d50"},
	"dragonborn:blue": {"skin": "32609f"}, "dragonborn:bronze": {"skin": "8a6c42"},
	"dragonborn:white": {"skin": "dbe2e6"}, "dragonborn:silver": {"skin": "a3afb9"},
	"dragonborn:black": {"skin": "3c3e47"}, "dragonborn:copper": {"skin": "b46a3e"}, "dragonborn:green": {"skin": "41794a"},
}
const BALD := ["dragonborn"]
## What the alpha of a vertex says, in tenths; anything else is left alone.
const CLOTH := 9
const SKIN := 8
const INK := 7
const SHADE := 6
const HORN := 5
const HAIR := 4
const BROW := 3
const BEARD := 2
const IRIS := 1
const TRIM := "trim.glb" # every piece the editor may put on a head, one joint for each
const PIECES := {"hair": {"crop": "HairCrop", "side": "HairSide", "long": "HairLong", "tail": "HairTail", "braids": "HairBraids", "bun": "HairBun", "mohawk": "HairMohawk", "curls": "HairCurls", "bob": "HairBob"},
	"beard": {"goatee": "BeardGoatee", "short": "BeardShort", "long": "BeardLong", "moustache": "BeardMoustache", "braided": "BeardBraided", "sides": "BeardSides"},
	"horns": {"ram": "HornsRam", "swept": "HornsSwept", "crown": "HornsCrown", "back": "HornsBack", "short": "HornsShort"},
	"ears": {"long": "EarsLong", "up": "EarsUp", "low": "EarsLow"}, "tip": {"spade": "TipSpade", "fork": "TipFork", "tuft": "TipTuft"},
	"scar": {"eye": "ScarEye", "cheek": "ScarCheek", "lip": "ScarLip", "freckles": "ScarFreckles"},
	"ink": {"band": "InkBand", "stripes": "InkStripes", "runes": "InkRunes", "half": "InkHalf"},
	"face": {"sharp": "FaceSharp", "soft": "FaceSoft", "broad": "FaceBroad", "old": "FaceOld"}}
const OWN_HORNS := {"infernal": "ram", "abyssal": "swept", "chthonic": "crown"}
const KEPT := 600 # repainted meshes; the editor makes many

static var _trim: Dictionary = {} # piece -> mesh
static var _meshes: Dictionary = {} # source mesh + colours -> the repainted copy


static func build(kin: String) -> Dictionary:
	return BUILD.get(kin, PLAIN)


## Height of the crown in the measures of the outfit, before the whole body is scaled.
static func crown(kin: String) -> float:
	var of := build(kin)
	return 0.8 + 0.65 * float(of["legs"]) + 0.43 * float(of["head"])


## What the whole figure is multiplied by to stand as tall as the server says.
static func scale_of(kin: String, large := false) -> float:
	return float(Kin.body(kin, large)["height"]) / 1.8 * crown("human") / crown(kin)


static func paint(kin: String, line: String) -> Dictionary:
	return PAINT.get(kin + ":" + line, PAINT.get(kin, {}))


static func head_path(kin: String, line: String) -> String:
	return Look.folder + "kin_" + (kin if kin != "tiefling" else "tiefling_" + line) + ".glb"


## joints: of a carved figure, as look.gd found them. New ones (a tail, a jaw) are added.
## guise: what the player chose, see core/guise.gd; outfit: "wizard:storm".
static func fit(joints: Dictionary, kin: String, line: String, guise := {}, outfit := "") -> void:
	if not Kin.has(kin, line): # from an old save: a human body
		kin = "human"
		line = ""
	var own := _own_colours(joints)
	var worn := Guise.head(outfit)
	var bare: bool = guise.get("gear", "") == "off" and worn[1] != ""
	var open: int = 2 if bare else worn[0]
	var chosen := guise.duplicate()
	if bare: # whoever is inside
		for child: Node in (joints["Head"] as Node).get_children():
			if child is MeshInstance3D:
				child.free()
		chosen["hair"] = str(guise.get("hair", worn[2]))
		if kin != "dwarf":
			chosen["beard"] = str(guise.get("beard", worn[3]))
		_add_piece(joints, "Head", "Bare")
	if kin not in ["human", "elf"]: # an elf is told by the ears alone
		_lay_head(joints, kin, line)
	var gone := {} # marks whose surface is taken away
	if kin in BALD:
		gone = {HAIR: true, BROW: true, BEARD: true}
	else:
		if chosen.get("hair", "") != "" and open == 2:
			gone[HAIR] = true
			_choose(joints, "hair", chosen["hair"])
		if chosen.get("beard", "") != "" and (open >= 1 or kin == "dwarf"):
			gone[BEARD] = true
			_choose(joints, "beard", chosen["beard"])
	if not gone.is_empty():
		for name: String in ["Head", "Jaw"]:
			for child: Node in ((joints[name] as Node).get_children() if joints.has(name) else []):
				if child is MeshInstance3D and not str(child.name).begins_with("Trim"):
					(child as MeshInstance3D).mesh = _painted((child as MeshInstance3D).mesh, {}, gone)
	for part: String in ["face", "scar", "ink"]:
		if chosen.get(part, "") != "" and open >= 1:
			_choose(joints, part, chosen[part])
	match kin:
		"elf":
			_choose(joints, "ears", chosen.get("ears", "long"))
		"tiefling":
			_choose(joints, "horns", chosen.get("horns", OWN_HORNS[line]))
			_choose(joints, "tip", chosen.get("tip", "spade"))
		"dragonborn":
			_choose(joints, "horns", chosen.get("horns", "back"))
	var wanted := _colours(kin, line, chosen, own)
	var stand_in := own.merged({HORN: Color("f0d8a9") if kin == "dragonborn" else Color("3a3230"), INK: Color(Guise.INK_COLOURS["blue"][1])}).merged(wanted, true)
	stand_in.erase(IRIS) # carved with a real colour already
	if wanted.has(IRIS):
		stand_in[IRIS] = wanted[IRIS]
	for name: String in joints:
		for child: Node in (joints[name] as Node).get_children():
			if child is MeshInstance3D:
				var added := str(child.name).begins_with("Trim") or str(child.name).begins_with("Kin")
				var tones := stand_in if added else wanted
				if str(child.name).begins_with("TrimScar"): # it has to show on any skin
					tones = stand_in.merged({SHADE: (stand_in[SKIN] as Color).darkened(0.3 if "Freckles" in str(child.name) else 0.45)}, true)
				(child as MeshInstance3D).mesh = _painted((child as MeshInstance3D).mesh, tones, {})
	var of := build(kin).duplicate()
	of["wide"] *= {"slim": 0.9, "broad": 1.12}.get(chosen.get("build", ""), 1.0)
	_stretch(joints, of)


## Mark -> the colour the species or the player gives it. The pieces laid over an outfit are
## carved in stand-in colours: what is not here they take from the outfit itself.
static func _colours(kin: String, line: String, chosen: Dictionary, own: Dictionary) -> Dictionary:
	var blood := paint(kin, line)
	var out := {}
	if blood.has("skin"):
		out[SKIN] = Color(str(blood["skin"]))
		out[SHADE] = Color(str(blood["shade"])) if blood.has("shade") else (out[SKIN] as Color).darkened(0.22)
	if blood.has("hair"):
		for mark: int in [HAIR, BROW, BEARD]:
			out[mark] = Color(str(blood["hair"]))
	if chosen.get("skin", "") != "":
		var plain := Guise.colour("skin", kin, line, chosen["skin"])
		if plain != "":
			out[SKIN] = Color(plain)
		else: # a dragonborn stays the colour of the ancestor
			var scales: Color = out.get(SKIN, own[SKIN])
			out[SKIN] = scales.lightened(0.28) if chosen["skin"] == "pale" else scales.darkened(0.32)
		out[SHADE] = (out[SKIN] as Color).darkened(0.22)
	if chosen.get("tint", "") != "":
		for mark: int in [HAIR, BROW, BEARD]:
			out[mark] = Color(Guise.colour("tint", kin, line, chosen["tint"]))
	for entry: Array in [["eyes", IRIS], ["horntint", HORN], ["inktint", INK], ["dye", CLOTH]]:
		if chosen.get(entry[0], "") != "":
			out[entry[1]] = Color(Guise.colour(entry[0], kin, line, chosen[entry[0]]))
	return out


## The colours the outfit was carved with, so that a taken-off hat shows the same person.
static func _own_colours(joints: Dictionary) -> Dictionary:
	var out := {}
	for name: String in ["Head", "RightForearm", "RightArm", "Torso"]:
		for child: Node in (joints[name] as Node).get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				var mesh := (child as MeshInstance3D).mesh
				for i in mesh.get_surface_count():
					var tints: Variant = mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
					if tints != null:
						for tint: Color in (tints as PackedColorArray):
							var mark := roundi(tint.a * 10.0)
							if mark in [SKIN, SHADE, HAIR, BROW, BEARD, IRIS] and not out.has(mark):
								out[mark] = Color(tint, 1.0)
		if out.has(SKIN) and out.has(BROW):
			break
	var skin: Color = out.get(SKIN, Color("d9a27c"))
	var hair: Color = out.get(HAIR, out.get(BROW, Color("4a3524")))
	out.merge({SKIN: skin, SHADE: skin.darkened(0.12), HAIR: hair, BROW: hair, BEARD: out.get(BROW, hair)})
	return out


static func _choose(joints: Dictionary, part: String, id: String) -> void:
	if (PIECES[part] as Dictionary).has(id):
		_add_piece(joints, "Tail3" if part == "tip" else "Head", PIECES[part][id])


static func _add_piece(joints: Dictionary, at: String, name: String) -> void:
	var scene := Look.scene(Look.folder + TRIM)
	if scene == null or not joints.has(at):
		return
	if not _trim.has(name):
		var root := scene.instantiate() as Node3D
		for node: Node in root.find_children("*Shape", "MeshInstance3D", true, false):
			_trim[str(node.name).trim_suffix("Shape")] = (node as MeshInstance3D).mesh
		root.free()
	if not _trim.has(name):
		return
	var part := MeshInstance3D.new()
	part.name = "Trim%sShape" % name
	part.mesh = _trim[name]
	(joints[at] as Node3D).add_child(part)


static func _lay_head(joints: Dictionary, kin: String, line: String) -> void:
	var scene := Look.scene(head_path(kin, line))
	if scene == null:
		return
	var root := scene.instantiate() as Node3D
	for node: Node in root.find_children("*", "Node3D", true, false):
		var name := str(node.name)
		if name.ends_with("Shape") or not node is Node3D:
			continue
		var above := str(node.get_parent().name)
		if not joints.has(name) and joints.has(above): # a joint the outfit does not know
			var joint := Node3D.new()
			joint.name = name
			joint.position = (node as Node3D).position
			(joints[above] as Node3D).add_child(joint)
			joints[name] = joint
		if joints.has(name):
			for child: Node in node.get_children():
				if child is MeshInstance3D:
					var part := MeshInstance3D.new()
					part.name = "Kin%sShape" % name
					part.mesh = (child as MeshInstance3D).mesh
					(joints[name] as Node3D).add_child(part)
	root.free()


## The joints keep their own scale of one (the motion turns them), only what hangs on them
## is stretched; the head is the exception, everything on it grows together.
static func _stretch(joints: Dictionary, of: Dictionary) -> void:
	if of == PLAIN:
		return
	var wide: float = of["wide"]
	var legs: float = of["legs"]
	var arms: float = of["arms"]
	var sizes := {}
	for side: String in ["Left", "Right"]:
		sizes[side + "Arm"] = Vector3(lerpf(1.0, wide, 0.8), arms, lerpf(1.0, wide, 0.8))
		sizes[side + "Forearm"] = sizes[side + "Arm"]
		sizes[side + "Leg"] = Vector3(lerpf(1.0, wide, 0.8), legs, lerpf(1.0, wide, 0.8))
		sizes[side + "Shin"] = sizes[side + "Leg"]
		sizes[side + "Foot"] = Vector3.ONE * lerpf(1.0, wide, 0.5)
		(joints[side + "Arm"] as Node3D).position.x *= wide
		(joints[side + "Forearm"] as Node3D).position.y *= arms
		(joints[side + "Leg"] as Node3D).position.x *= wide
		(joints[side + "Shin"] as Node3D).position.y *= legs
		(joints[side + "Foot"] as Node3D).position.y *= legs
		if joints.has(side + "Item"):
			(joints[side + "Item"] as Node3D).position.y *= arms
			(joints[side + "Item"] as Node3D).scale = Vector3.ONE * float(of["items"])
	if joints.has("OffItem"):
		(joints["OffItem"] as Node3D).position.y *= arms
		(joints["OffItem"] as Node3D).scale = Vector3.ONE * float(of["items"])
	for name: String in ["Hips", "Torso", "Cape", "Stowed", "BackItem"]:
		sizes[name] = Vector3(wide, 1.0, lerpf(1.0, wide, 0.8))
	for name: String in ["SkirtFront", "SkirtBack"]:
		sizes[name] = Vector3(wide, legs, lerpf(1.0, wide, 0.8) + 0.06) # the knees stay inside
	for name: String in sizes:
		if joints.has(name):
			for child: Node in (joints[name] as Node).get_children():
				if child is MeshInstance3D:
					(child as MeshInstance3D).scale = sizes[name]
	(joints["Head"] as Node3D).scale = Vector3.ONE * float(of["head"])


static func _painted(source: Mesh, colours: Dictionary, gone: Dictionary) -> Mesh:
	if source == null or (colours.is_empty() and gone.is_empty()):
		return source
	var key := "%s %s %s" % [source.get_instance_id(), colours, gone.keys()]
	if _meshes.has(key):
		return _meshes[key]["mesh"]
	var out := ArrayMesh.new()
	var changed := false
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var material := source.surface_get_material(i)
		var metal := material != null and material.resource_name == "Metal"
		var tints: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var cut := {} # corners of what is taken away
		for k in tints.size():
			var mark := roundi(tints[k].a * 10.0)
			if gone.has(mark):
				cut[k] = true
				changed = true
			elif colours.has(mark) and not metal:
				tints[k] = Color(_dyed(tints[k], colours[mark]) if mark == CLOTH else colours[mark] as Color, tints[k].a)
				changed = true
		arrays[Mesh.ARRAY_COLOR] = tints
		if not cut.is_empty():
			var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for k in range(0, corners.size(), 3):
				if not cut.has(corners[k]):
					kept.append_array(corners.slice(k, k + 3))
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, material)
	if _meshes.size() >= KEPT:
		_meshes.clear() # what is worn stays alive on the figures
	_meshes[key] = {"mesh": out if changed else source, "of": source} # the source stays alive, so its number is not reused
	return _meshes[key]["mesh"]


## The folds and borders keep their light and dark, only the colour is new.
static func _dyed(old: Color, dye: Color) -> Color:
	return Color.from_hsv(dye.h, dye.s * clampf(0.55 + old.s * 0.6, 0.55, 1.0), clampf(old.v * 0.75 + (dye.v - 0.4) * 0.7, 0.08, 0.97))
