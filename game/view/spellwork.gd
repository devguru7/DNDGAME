extends RefCounted
## What the magic of the book looks like. Every spell has a sign (see glyphs.gd), a tone, a
## shape its pieces have, a gesture and a voice, and its own order of steps: what leaves the
## hand, what happens where it lands, what stays. Nothing here decides anything: the server
## has already said what happened. What lasts is built by `zone` and by grimoire_view.gd.

const Glyphs := preload("res://view/glyphs.gd")
const Surge := preload("res://view/surge.gd")
const Wind := preload("res://view/wind.gd")
const Wild := preload("res://view/wild.gd")
const Look := preload("res://view/look.gd")
const BeastMotion := preload("res://view/beast_motion.gd")
const MIST := preload("res://view/mist.gdshader")
const GALE := preload("res://view/gale.gdshader")

const FIRE := Color(1.0, 0.48, 0.12)
const ICE := Color(0.62, 0.88, 1.0)
const SPARK := Color(0.55, 0.70, 1.0)
const ACID := Color(0.62, 0.95, 0.20)
const BOOM := Color(0.80, 0.84, 0.95)
const GOLD := Color(1.0, 0.86, 0.48)
const PALE := Color(0.95, 0.96, 1.0)
const AIR := Color(0.78, 0.93, 0.96)
const ELEMENTS := {"cold": ICE, "fire": FIRE, "acid": ACID, "lightning": SPARK, "thunder": BOOM,
	"celestial": Color(1.0, 0.93, 0.7), "fey": Color(0.55, 0.95, 0.6), "fiend": Color(1.0, 0.36, 0.14)}

## [tone, shape, gesture, voice, its pitch, steps from the hand, steps where it lands]
const SHOWS := {
	"acid_splash": [ACID, "drop", "fling", "surge_acid", 1.3, [["orb", 0.7]], [["splash", 1.5], ["patch", 1.3]]],
	"guidance": [Color(0.75, 1.0, 0.7), "star", "lay", "book_lead", 1.0, [["thread"]], [["rise", 6]]],
	"produce_flame": [FIRE, "tongue", "clench", "surge_fire", 1.4, [], [["rise", 5]]],
	"ray_of_frost": [ICE, "needle", "beam", "surge_cold", 1.3, [["ray"]], [["splash", 0.7], ["patch", 0.8]]],
	"resistance": [Color(0.85, 0.68, 0.42), "splinter", "ward", "kin_stone", 1.35, [], [["shell"], ["ring", 0.9]]],
	"shillelagh": [Color(0.6, 0.9, 0.35), "leaf", "plant", "book_wood", 1.0, [], [["rise", 9], ["ring", 0.7]]],
	"shocking_grasp": [SPARK, "jag", "press", "surge_lightning", 1.3, [["arc", 3]], [["splash", 0.6]]],
	"spare_the_dying": [Color(1.0, 0.95, 0.8), "star", "lay", "oath_lay", 1.25, [["thread"]], [["pillar", 0.45]]],
	"true_strike": [Color(1.0, 0.9, 0.55), "needle", "", "book_aim", 1.0, [], [["sign", 0.9]]],

	"bane": [Color(0.8, 0.22, 0.3), "splinter", "curse", "book_hex", 1.0, [["thread"]], [["sink", 8], ["sign", 0.7]]],
	"burning_hands": [FIRE, "tongue", "launch", "surge_breath", 1.25, [["cone"]], []],
	"color_spray": [Color(1.0, 0.7, 0.9), "splinter", "sweep", "book_colors", 1.0, [["fan"]], [["sign", 0.6]]],
	"divine_favor": [GOLD, "star", "salute", "oath_hallow", 1.2, [], [["pillar", 0.6], ["rise", 5]]],
	"expeditious_retreat": [Color(0.7, 0.95, 1.0), "needle", "unleash", "monk_step", 1.15, [], [["ring", 1.5], ["sink", 5]]],
	"feather_fall": [PALE, "feather", "ward", "book_wings", 1.3, [["thread"]], [["rise", 9], ["shell"]]],
	"fog_cloud": [Color(0.82, 0.87, 0.92), "drop", "smother", "book_fog", 1.0, [["orb", 0.5]], [["ring", 6.0]]],
	"find_familiar": [Color(0.5, 0.92, 1.0), "star", "bid", "pet_summon", 1.0, [["thread"]], [["splash", 0.8], ["ring", 0.9]]],
	"goodberry": [Color(0.95, 0.3, 0.42), "drop", "sow", "book_berry", 1.0, [], [["rise", 10]]],
	"grease": [Color(0.58, 0.48, 0.24), "drop", "fling_left", "book_grease", 1.0, [["orb", 0.6]], [["splash", 1.2]]],
	"guiding_bolt": [Color(1.0, 0.95, 0.65), "star", "judge", "book_star", 1.0, [["orb", 0.8], ["ray"]], [["splash", 0.9], ["pillar", 0.3]]],
	"heroism": [Color(1.0, 0.75, 0.3), "tongue", "raise", "book_brave", 1.0, [["thread"]], [["rise", 8], ["ring", 1.0]]],
	"hideous_laughter": [Color(1.0, 0.5, 0.85), "ring", "jeer", "book_laugh", 1.0, [], [["sign", 0.9], ["splash", 0.6]]],
	"ice_knife": [ICE, "needle", "fling", "book_shards", 1.0, [["orb", 0.8]], [["splash", 1.6], ["patch", 1.5]]],
	"inflict_wounds": [Color(0.65, 0.10, 0.20), "splinter", "tempt", "book_wound", 1.0, [["arc", 1]], [["slashes"], ["sink", 6]]],
	"jump": [Color(0.7, 1.0, 0.4), "ring", "bid", "book_spring", 1.0, [["thread"]], [["ring", 0.9], ["rise", 4]]],
	"mage_armor": [Color(0.5, 0.75, 1.0), "ring", "ward", "book_shell", 1.0, [], [["shell"], ["sign", 0.7]]],
	"sanctuary": [PALE, "feather", "bid", "book_peace", 1.0, [["thread"]], [["shell"], ["pillar", 0.7]]],
	"sleep": [Color(0.65, 0.6, 1.0), "star", "sow", "book_sleep", 1.0, [["orb", 0.5]], [["splash", 1.5], ["ring", 1.5]]],
	"thunderwave": [BOOM, "ring", "unleash", "surge_thunder", 1.15, [["front", 4.5, 4.5]], [["ring", 4.5]]],

	"acid_arrow": [ACID, "needle", "loose", "surge_acid", 1.0, [["orb", 0.6]], [["splash", 0.8], ["patch", 0.6]]],
	"aid": [GOLD, "star", "raise", "book_aid", 1.0, [["thread"]], [["rise", 8], ["sign", 0.7]]],
	"barkskin": [Color(0.62, 0.47, 0.27), "leaf", "lay", "book_wood", 0.8, [["thread"]], [["rise", 7], ["shell"]]],
	"blindness": [Color(0.42, 0.34, 0.60), "splinter", "curse", "book_dusk", 1.0, [["ray"]], [["sign", 0.8], ["sink", 5]]],
	"blur": [Color(0.72, 0.72, 0.92), "ring", "sweep", "book_blur", 1.0, [], [["shell"], ["rise", 3]]],
	"find_steed": [Color(1.0, 0.86, 0.5), "feather", "summon", "pet_gallop", 1.0, [["thread"]], [["pillar", 0.9], ["ring", 1.6], ["rise", 8]]],
	"enhance_ability": [Color(0.95, 0.8, 0.45), "leaf", "bid", "book_lead", 0.8, [["thread"]], [["rise", 6], ["sign", 0.8]]],
	"enlarge": [Color(0.8, 0.6, 1.0), "splinter", "heave", "kin_grow", 1.0, [["ray"]], [["ring", 1.6], ["sign", 0.8]]],
	"flame_blade": [FIRE, "tongue", "draw_blade", "surge_fire", 1.15, [], [["ring", 0.8], ["rise", 4]]],
	"flaming_sphere": [FIRE, "tongue", "summon", "book_roll", 1.0, [["thread"]], [["splash", 1.4]]],
	"gust_of_wind": [AIR, "ring", "press", "book_wind", 1.1, [["front", 18.0, 3.0]], []],
	"heat_metal": [Color(1.0, 0.36, 0.10), "tongue", "clench", "book_iron", 1.0, [["thread"]], [["rise", 7], ["sign", 0.7]]],
	"lesser_restoration": [Color(0.8, 1.0, 0.9), "drop", "lay", "surge_spring", 1.2, [], [["pillar", 0.5], ["rise", 6]]],
	"magic_weapon": [Color(0.5, 0.7, 1.0), "star", "salute", "book_aim", 0.8, [["thread"]], [["splash", 0.5], ["sign", 0.6]]],
	"mind_spike": [Color(0.95, 0.35, 0.8), "needle", "point", "surge_psychic", 1.1, [["ray"]], [["sign", 0.7], ["splash", 0.4]]],
	"mirror_image": [Color(0.7, 0.85, 1.0), "splinter", "sweep", "book_glass", 1.0, [], [["splash", 1.2]]],
	"moonbeam": [Color(0.8, 0.88, 1.0), "needle", "raise", "book_moon", 1.0, [], [["pillar", 1.5], ["ring", 1.5]]],
	"phantasmal_force": [Color(0.55, 0.32, 0.72), "splinter", "tempt", "book_ghost", 1.0, [["thread"]], [["sink", 9], ["sign", 0.9]]],
	"prayer_of_healing": [GOLD, "star", "breathe", "book_prayer", 1.0, [], [["pillar", 0.5], ["rise", 6], ["ring", 1.2]]],
	"protection_from_poison": [Color(0.55, 0.95, 0.65), "drop", "lay", "book_shell", 1.25, [["thread"]], [["shell"], ["rise", 4]]],
	"shatter": [BOOM, "splinter", "clench", "book_crack", 1.0, [["orb", 0.4]], [["cracks", 3.0], ["splash", 3.0]]],
	"silence": [Color(0.55, 0.6, 0.75), "ring", "smother", "trail_hush", 0.85, [["thread"]], [["ring", 6.0]]],
	"spiritual_weapon": [Color(0.75, 0.85, 1.0), "star", "summon", "book_hammer", 1.0, [["thread"]], [["splash", 0.8]]],
	"warding_bond": [Color(1.0, 0.85, 0.6), "ring", "bid", "book_bond", 1.0, [["thread"]], [["shell"], ["sign", 0.7]]],
	"web": [PALE, "needle", "fling", "book_web", 1.0, [["orb", 0.5]], [["splash", 2.4]]],

	"beacon_of_hope": [Color(1.0, 0.92, 0.62), "tongue", "raise", "book_hope", 1.0, [["thread"]], [["pillar", 0.4], ["rise", 5]]],
	"bestow_curse": [Color(0.62, 0.28, 0.75), "ring", "curse", "book_hex", 0.75, [["arc", 1]], [["sign", 1.1], ["sink", 8]]],
	"blink": [Color(0.7, 0.6, 1.0), "splinter", "unleash", "book_blink", 1.0, [], [["ring", 1.1], ["splash", 0.9]]],
	"animate_dead": [Color(0.62, 0.9, 0.5), "splinter", "plant", "pet_unearth", 1.0, [["thread"]], [["cracks", 1.3], ["sink", 12], ["ring", 1.3]]],
	"conjure_animals": [Color(0.6, 1.0, 0.7), "feather", "summon", "book_pack", 1.0, [["thread"]], [["splash", 2.0], ["ring", 4.5]]],
	"fly": [PALE, "feather", "raise", "book_wings", 1.0, [["thread"]], [["rise", 8], ["ring", 1.0]]],
	"lightning_bolt": [SPARK, "jag", "launch", "book_flash", 1.0, [["arc", 5]], []],
	"mass_healing_word": [Color(0.7, 1.0, 0.7), "star", "raise", "book_prayer", 1.25, [["thread"]], [["rise", 6]]],
	"protection_from_energy": [PALE, "ring", "ward", "book_shell", 0.8, [], [["shell"], ["splash", 0.6]]],
	"sleet_storm": [ICE, "needle", "summon", "book_storm", 1.0, [["orb", 0.5]], [["ring", 6.0]]],
	"slow": [Color(0.55, 0.62, 0.85), "ring", "smother", "book_clock", 1.0, [["thread"]], [["sign", 0.9], ["ring", 0.9]]],
	"spirit_guardians": [Color(1.0, 0.95, 0.75), "feather", "unleash", "book_choir", 1.0, [], [["ring", 4.5], ["pillar", 0.8]]],
	"stinking_cloud": [Color(0.62, 0.70, 0.22), "drop", "fling", "book_stench", 1.0, [["orb", 0.6]], [["ring", 6.0]]],
	"vampiric_touch": [Color(0.80, 0.08, 0.20), "drop", "tempt", "book_drain", 1.0, [["back"]], [["sink", 5]]],
	"wind_wall": [AIR, "ring", "heave", "book_wind", 0.85, [["thread"]], [["ring", 2.0]]],
}
const SPEED := 26.0 # of what flies

static var _shapes: Dictionary = {}
static var _signs: Dictionary = {}


static func tone(id: String, pick := "") -> Color:
	return ELEMENTS.get(pick, SHOWS[id][0])


## Bright enough on a dark stage whatever the tone is.
static func light(id: String, pick := "") -> Color:
	var color := tone(id, pick)
	return color.lightened(clampf(0.75 - color.get_luminance(), 0.0, 0.5))


static func shape(name: String) -> Mesh:
	if name not in ["leaf", "feather", "star"]:
		return Surge._mesh(name)
	if not _shapes.has(name):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		var rim: Array[Vector3] = []
		match name:
			"leaf":
				rim = [Vector3(0, 0, 0), Vector3(0.26, 0.35, 0.05), Vector3(0.2, 0.7, 0.05), Vector3(0, 1.1, 0), Vector3(-0.2, 0.7, 0.05), Vector3(-0.26, 0.35, 0.05)]
			"feather":
				rim = [Vector3(0, 0, 0), Vector3(0.13, 0.3, 0.02), Vector3(0.19, 0.8, 0.06), Vector3(0.05, 1.35, 0.14), Vector3(-0.1, 0.8, 0.06), Vector3(-0.07, 0.3, 0.02)]
			"star":
				for i in 8:
					rim.append(Vector3(sin(TAU * i / 8.0), cos(TAU * i / 8.0), 0) * (0.55 if i % 2 == 0 else 0.16))
		for i in range(1, rim.size() - 1):
			for corner: Vector3 in [rim[0], rim[i], rim[i + 1]]:
				tool.add_vertex(corner)
		if name == "star": # seen from the side as well
			for i in range(1, rim.size() - 1):
				for corner: Vector3 in [rim[0], rim[i], rim[i + 1]]:
					tool.add_vertex(Vector3(0, corner.y, corner.x))
		_shapes[name] = tool.commit()
	return _shapes[name]


static func pieces(name: String, places: Array[Transform3D], color: Color, strength := 0.9) -> MultiMeshInstance3D:
	var swarm := Wild._many(shape(name), places, [color, color.lightened(0.45), color.lightened(0.2)])
	var mat := Wind._paint(Color(1, 1, 1, strength))
	mat.vertex_color_use_as_albedo = true
	swarm.material_override = mat
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return swarm


## Flat strokes about a metre across, facing +Z; school: with its frame around.
static func sign_mesh(id: String, school := "") -> Mesh:
	var key := id + ":" + school
	if not _signs.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.BACK)
		for stroke: PackedVector2Array in Glyphs.strokes(id) + (Glyphs.frame(school) if school != "" else []):
			for i in stroke.size() - 1:
				var along := (stroke[i + 1] - stroke[i]).normalized() * 0.03
				var wide := Vector2(-along.y, along.x)
				var a := stroke[i] - along
				var b := stroke[i + 1] + along
				for corner: Vector2 in [a - wide, a + wide, b + wide, a - wide, b + wide, b - wide]:
					tool.add_vertex(Vector3(corner.x, corner.y, 0))
		_signs[key] = tool.commit()
	return _signs[key]


static func emblem(id: String, size: float, color: Color, school := "", through := false) -> MeshInstance3D:
	var paint := Wind._paint(color)
	paint.no_depth_test = through
	var node := Wind._shape(sign_mesh(id, school), paint)
	node.scale = Vector3.ONE * size
	return node


static func _torus(radius: float, thick: float, color: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.outer_radius = radius
	mesh.inner_radius = radius - thick
	mesh.rings = 48
	mesh.ring_segments = 4
	return Wind._shape(mesh, Wind._paint(color))


static func _ends(place: Node3D, tween: Tween) -> void:
	tween.chain().tween_callback(place.queue_free)


# --- at the hands ----------------------------------------------------------------------

## The sign of the spell inside the frame of its school opens before the hands and goes out.
static func release(at: Vector3, dir: Vector3, id: String, school: String, size: float, bright: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at
	place.basis = Basis.looking_at(-dir if dir.length() > 0.1 else Vector3.BACK, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	var color := light(id, pick)
	var mark := emblem(id, 1.0, Color(color.lightened(0.35), 0.95))
	var rim := Wind._shape(sign_mesh_of_frame(school), Wind._paint(Color(color, 0.8 if bright else 0.5)))
	place.add_child(mark)
	place.add_child(rim)
	place.scale = Vector3.ONE * size * 0.35
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3.ONE * size, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(rim, "rotation:z", 0.9, 0.55)
		for node: MeshInstance3D in [mark, rim]:
			tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.28).set_delay(0.27)
		_ends(place, tween))
	return place


static func sign_mesh_of_frame(school: String) -> Mesh:
	var key := "frame:" + school
	if not _signs.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.BACK)
		for stroke: PackedVector2Array in Glyphs.frame(school):
			for i in stroke.size() - 1:
				var along := (stroke[i + 1] - stroke[i]).normalized() * 0.02
				var wide := Vector2(-along.y, along.x)
				for corner: Vector2 in [stroke[i] - along - wide, stroke[i] - along + wide, stroke[i + 1] + along + wide, stroke[i] - along - wide, stroke[i + 1] + along + wide, stroke[i + 1] + along - wide]:
					tool.add_vertex(Vector3(corner.x, corner.y, 0))
		_signs[key] = tool.commit()
	return _signs[key]


# --- between the hand and the goal ------------------------------------------------------

static func flight(from: Vector3, to: Vector3) -> float:
	return clampf(from.distance_to(to) / SPEED, 0.05, 0.7)


## A clot of pieces that flies and trails them behind.
static func orb(from: Vector3, to: Vector3, id: String, size: float, bright: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	var color := light(id, pick)
	place.add_child(Surge._core(Color(color.lightened(0.5), 0.95 if bright else 0.7), 0.1 * size))
	place.add_child(Surge._core(Color(color, 0.4 if bright else 0.22), 0.2 * size))
	var places: Array[Transform3D] = []
	for i in 10:
		var k := i / 9.0
		var turn := i * 2.4
		places.append(Transform3D((Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.UP, turn)).scaled_local(Vector3.ONE * size * lerpf(0.34, 0.12, k)),
			Vector3(cos(turn) * 0.14 * size, sin(turn) * 0.14 * size, 0.1 + k * 1.2 * size)))
	place.add_child(pieces(SHOWS[id][1], places, color))
	place.position = from
	if from.distance_to(to) > 0.05:
		var dir := (to - from).normalized()
		place.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		tween.tween_property(place, "position", to, flight(from, to))
		tween.tween_callback(place.queue_free))
	return place


static func _rod(from: Vector3, to: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.35
	mesh.height = maxf(0.1, from.distance_to(to))
	mesh.radial_segments = 6
	mesh.rings = 1
	var node := Wind._shape(mesh, Wind._paint(color))
	var dir := (to - from).normalized() if from.distance_to(to) > 0.05 else Vector3.FORWARD
	node.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)) if dir.y > -0.99 else Basis(Vector3.RIGHT, PI), from.lerp(to, 0.5))
	return node


## A straight ray at once along the whole way, with the pieces of the spell around it.
static func ray(from: Vector3, to: Vector3, id: String, bright: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	var color := light(id, pick)
	var parts: Array = [_rod(from, to, 0.035, Color(color.lightened(0.6), 0.95)), _rod(from, to, 0.10, Color(color, 0.35 if bright else 0.18))]
	var places: Array[Transform3D] = []
	var count := clampi(int(from.distance_to(to) * 1.6), 4, 40)
	var dir := (to - from).normalized() if from.distance_to(to) > 0.05 else Vector3.FORWARD
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else Vector3.RIGHT
	for i in count:
		var k := (i + 0.6) / count
		var out := side.rotated(dir, i * 1.9)
		places.append(Transform3D(Basis(Quaternion(Vector3.UP, (dir + out * 0.8).normalized())).scaled_local(Vector3.ONE * 0.16), from.lerp(to, k) + out * 0.06))
	parts.append(pieces(SHOWS[id][1], places, color))
	for part: Node3D in parts:
		place.add_child(part)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for part: GeometryInstance3D in parts:
			tween.tween_property(part.material_override, "albedo_color:a", 0.0, 0.34).set_delay(0.12)
		_ends(place, tween))
	return place


## A discharge: broken lines that jump twice before they go out.
static func arc(from: Vector3, to: Vector3, id: String, many: int, bright: bool) -> Node3D:
	var place := Node3D.new()
	var color := light(id)
	var dir := (to - from).normalized() if from.distance_to(to) > 0.05 else Vector3.FORWARD
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else Vector3.RIGHT
	var steps := clampi(int(from.distance_to(to) / 0.45), 4, 60)
	var dice := RandomNumberGenerator.new()
	dice.seed = int(from.x * 100) + int(to.z * 10)
	for flash in 2:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for line in many:
			var before := from
			for i in range(1, steps + 1):
				var k := float(i) / steps
				var wild := 0.34 * sin(PI * k) * (0.5 + 0.5 * line / float(maxi(1, many)))
				var next := from.lerp(to, k) + (side.rotated(dir, dice.randf() * TAU) * wild if i < steps else Vector3.ZERO)
				var thick := 0.045 if line == 0 else 0.018
				for wide: Vector3 in [side * thick, Vector3.UP * thick]:
					for corner: Vector3 in [before - wide, before + wide, next + wide, before - wide, next + wide, next - wide]:
						tool.add_vertex(corner)
				before = next
		var node := Wind._shape(tool.commit(), Wind._paint(Color(color.lightened(0.55 if flash == 0 else 0.25), 0.98 if bright else 0.65)))
		node.visible = flash == 0
		place.add_child(node)
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		tween.tween_interval(0.09)
		tween.tween_callback(func() -> void:
			(place.get_child(0) as Node3D).hide()
			(place.get_child(1) as Node3D).show())
		tween.tween_property((place.get_child(1) as MeshInstance3D).material_override, "albedo_color:a", 0.0, 0.26)
		tween.tween_callback(place.queue_free))
	return place


## A thin line of light that hangs between the caster and whoever is touched, and lifts off.
static func thread(from: Vector3, to: Vector3, id: String, pick := "") -> Node3D:
	var place := Node3D.new()
	var color := light(id, pick)
	var places: Array[Transform3D] = []
	var count := clampi(int(from.distance_to(to) * 3.0), 6, 60)
	for i in count:
		var k := (i + 0.5) / count
		places.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (0.05 + 0.06 * sin(PI * k))), from.lerp(to, k) + Vector3(0, 0.45 * sin(PI * k), 0)))
	var beads := pieces("star", places, color, 0.95)
	place.add_child(beads)
	beads.multimesh.visible_instance_count = 0
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		tween.tween_property(beads.multimesh, "visible_instance_count", count, 0.22)
		tween.tween_property(beads.material_override, "albedo_color:a", 0.0, 0.35)
		tween.parallel().tween_property(beads, "position:y", 0.25, 0.35)
		tween.tween_callback(place.queue_free))
	return place


## Life drawn the other way: drops run from the victim into the hand.
static func back(from: Vector3, to: Vector3, id: String) -> Node3D:
	var place := Node3D.new()
	for i in 7:
		var places: Array[Transform3D] = [Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.22), Vector3.ZERO)]
		var drop := pieces("drop", places, light(id))
		drop.position = to
		place.add_child(drop)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in place.get_child_count():
			var drop: Node3D = place.get_child(i)
			var aside := Vector3(sin(i * 2.4), cos(i * 1.7), cos(i * 2.4)) * 0.3
			var fly := func(k: float) -> void: drop.position = to.lerp(from, k) + aside * sin(PI * k)
			tween.tween_method(fly, 0.0, 1.0, 0.45).set_delay(0.05 * i).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_ends(place, tween))
	return place


## Five tongues of different colours over the whole cone.
static func fan(tip: Vector3, dir: Vector3, length: float, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.position = tip
	place.rotation.y = Surge._yaw_of(dir)
	var tones := [Color(1.0, 0.35, 0.35), Color(1.0, 0.75, 0.25), Color(0.5, 1.0, 0.45), Color(0.35, 0.8, 1.0), Color(0.8, 0.45, 1.0)]
	for i in tones.size():
		var places: Array[Transform3D] = []
		for k in 16:
			var far := (k + 1) / 16.0
			var turn := lerpf(-Surge.HALF, Surge.HALF, (i + 0.5) / tones.size()) + 0.06 * sin(k * 2.0)
			var at := Vector3(sin(turn), 0.10 * sin(k * 1.7 + i) - 0.12 * far, -cos(turn)) * far * length
			places.append(Transform3D(Basis(Quaternion(Vector3.UP, at.normalized())).scaled_local(Vector3.ONE * (0.12 + 0.34 * far)), at))
		var strip := pieces("splinter", places, tones[i], 0.9 if bright else 0.55)
		strip.scale = Vector3.ONE * 0.1
		place.add_child(strip)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in place.get_child_count():
			var strip: MultiMeshInstance3D = place.get_child(i)
			tween.tween_property(strip, "scale", Vector3.ONE, 0.26).set_delay(0.035 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(strip.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.3 + 0.035 * i)
		_ends(place, tween))
	return place


## A wall of pressed air that runs forward from the hands.
static func front(at: Vector3, dir: Vector3, length: float, width: float, id: String, bright: bool) -> Node3D:
	var place := Node3D.new()
	place.position = at
	place.rotation.y = Surge._yaw_of(dir)
	for i in 3:
		var wave := Wind._shape(Wind._arc(), Wind._paint(Color(light(id), 0.0)))
		wave.position = Vector3(0, 0.3 + 0.55 * i, 0)
		wave.scale = Vector3(width * 0.62, 1, width * 0.45)
		place.add_child(wave)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in 3:
			var wave: MeshInstance3D = place.get_child(i)
			var late := 0.05 * i
			tween.tween_property(wave, "position:z", -length + width * 0.45, 0.42).set_delay(late).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(wave.material_override, "albedo_color:a", 0.9 if bright else 0.55, 0.08).set_delay(late)
			tween.tween_property(wave.material_override, "albedo_color:a", 0.0, 0.25).set_delay(late + 0.25)
		_ends(place, tween))
	return place


# --- where it lands ------------------------------------------------------------------------

static func splash(at: Vector3, id: String, radius: float, bright: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at
	var color := light(id, pick)
	var glow := Surge._core(Color(color.lightened(0.3), 0.45 if bright else 0.16), radius * 0.6)
	place.add_child(glow)
	var places: Array[Transform3D] = []
	var count := clampi(int(12 + radius * 8), 14, 40)
	for i in count:
		var high := 1.0 - 2.0 * (i + 0.5) / count
		var turn := i * 2.39996
		var out := Vector3(cos(turn) * sqrt(1.0 - high * high), high, sin(turn) * sqrt(1.0 - high * high))
		var aim := Quaternion(Vector3.UP, out) if out.y > -0.99 else Quaternion(Vector3.RIGHT, PI)
		places.append(Transform3D(Basis(aim).scaled_local(Vector3.ONE * minf(0.6, radius * 0.42)), out * radius * 0.68))
	var bits := pieces(SHOWS[id][1], places, color)
	place.add_child(bits)
	place.scale = Vector3.ONE * 0.2
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(glow.material_override, "albedo_color:a", 0.0, 0.35)
		tween.tween_property(bits.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.22)
		_ends(place, tween))
	return place


## A ring on the floor that runs out to the edge of what the spell reaches.
static func ring(at: Vector3, id: String, radius: float, bright: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 0.09, 0)
	var paint := Wind._paint(Color(light(id, pick), 0.95 if bright else 0.6))
	if radius > 2.5: # an arc of that size would be a wall of colour on the floor
		var hoop := _torus(1.0, 0.16 / radius, light(id, pick))
		hoop.material_override = paint
		place.add_child(hoop)
	else:
		for i in 3:
			var piece := Wind._shape(Wind._arc(), paint)
			piece.rotation.y = TAU * i / 3.0
			place.add_child(piece)
	place.scale = Vector3(0.2, 1, 0.2)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3(radius, 1, radius), 0.32 + 0.04 * radius).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(place, "rotation:y", 0.8, 0.6)
		tween.tween_property(paint, "albedo_color:a", 0.0, 0.3).set_delay(0.3 + 0.04 * radius)
		_ends(place, tween))
	return place


## Pieces that rise around a body, or with down fall onto it.
static func rise(at: Vector3, id: String, count: int, down: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 1.6 if down else 0.15, 0)
	var places: Array[Transform3D] = []
	for i in count:
		var turn := TAU * i / count
		var basis := Basis.from_euler(Vector3(PI if down else 0.0, -turn, 0)).scaled_local(Vector3.ONE * (0.2 + 0.07 * (i % 3)))
		places.append(Transform3D(basis, Vector3(cos(turn), 0.32 * (i % 4), sin(turn)) * Vector3(0.5, 1, 0.5)))
	var bits := pieces(SHOWS[id][1], places, light(id, pick))
	place.add_child(bits)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "position:y", at.y + (0.1 if down else 1.35), 0.75).set_trans(Tween.TRANS_SINE)
		tween.tween_property(place, "rotation:y", -1.6 if down else 1.6, 0.8)
		tween.tween_property(bits.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.42)
		_ends(place, tween))
	return place


## A shell that closes around a body.
static func shell(at: Vector3, id: String, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at
	var paint := Wind._paint(Color(light(id, pick), 0.9))
	for row in 4:
		for i in 3:
			var piece := Wind._shape(Wind._arc(), paint)
			var out: float = [0.62, 0.74, 0.64, 0.38][row]
			piece.position.y = 0.2 + 0.55 * row
			piece.rotation.y = TAU * i / 3.0 + row * 0.5
			piece.scale = Vector3(out, 1, out)
			place.add_child(piece)
	place.scale = Vector3(1.7, 1, 1.7)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(place, "rotation:y", 1.4, 0.9)
		tween.tween_property(paint, "albedo_color:a", 0.0, 0.4).set_delay(0.5)
		_ends(place, tween))
	return place


static func pillar(at: Vector3, id: String, radius: float, bright: bool, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at
	var color := light(id, pick)
	var shaft := column(radius, 5.0, color, -1.4, 0.9 if bright else 0.5)
	place.add_child(shaft)
	place.scale = Vector3(0.2, 1, 0.2)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(shaft.material_override, "shader_parameter/strength", 0.0, 0.45).set_delay(0.4)
		_ends(place, tween))
	return place


static func column(radius: float, height: float, color: Color, speed: float, strength: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var paint := ShaderMaterial.new()
	paint.shader = GALE
	paint.set_shader_parameter("tint", color)
	paint.set_shader_parameter("speed", speed)
	paint.set_shader_parameter("lines", maxf(10.0, radius * 20.0))
	paint.set_shader_parameter("base", 0.16)
	paint.set_shader_parameter("strength", strength)
	var node := Wind._shape(mesh, paint)
	node.position.y = height / 2
	return node


## The sign of the spell over whoever it has reached.
static func brand(at: Vector3, id: String, size: float, pick := "") -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 2.35, 0)
	var mark := emblem(id, size, Color(light(id, pick), 0.98))
	(mark.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	(mark.material_override as StandardMaterial3D).billboard_keep_scale = true
	place.add_child(mark)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		tween.tween_property(place, "position:y", at.y + 1.75, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(mark.material_override, "albedo_color:a", 0.0, 0.35).set_delay(0.75)
		_ends(place, tween))
	return place


## What is left on the floor for a while: a puddle, frost, soot.
static func patch(at: Vector3, id: String, radius: float, soot := false) -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 0.03, 0)
	var places: Array[Transform3D] = []
	for i in 14:
		var far := sqrt((i + 0.5) / 14.0) * radius
		var turn := i * 2.39996
		places.append(Transform3D(Basis.from_euler(Vector3(0, turn, 0)).scaled_local(Vector3(0.9, 0.06, 0.9) * (0.5 + 0.4 * sin(i * 1.7))), Vector3(cos(turn) * far, 0, sin(turn) * far)))
	var spots := pieces("drop" if SHOWS[id][1] != "needle" or soot else "needle", places, Color(0.07, 0.05, 0.04) if soot else tone(id).darkened(0.1), 0.75)
	place.add_child(spots)
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		tween.tween_interval(3.0)
		tween.tween_property(spots.material_override, "albedo_color:a", 0.0, 1.6)
		tween.tween_callback(place.queue_free))
	return place


## Broken lines over the floor from the middle outward.
static func cracks(at: Vector3, id: String, radius: float) -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 0.06, 0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for line in 9:
		var turn := TAU * line / 9.0
		var before := Vector3.ZERO
		for i in range(1, 6):
			var wide := 0.05 * (1.0 - i / 6.0) + 0.01
			var next := Vector3(cos(turn), 0, sin(turn)).rotated(Vector3.UP, 0.22 * sin(i * 2.3 + line * 1.7)) * radius * i / 5.0
			var side := (next - before).normalized().cross(Vector3.UP) * wide
			for corner: Vector3 in [before - side, before + side, next + side, before - side, next + side, next - side]:
				tool.add_vertex(corner)
			before = next
	var lines := Wind._shape(tool.commit(), Wind._paint(Color(light(id), 0.95)))
	place.add_child(lines)
	place.scale = Vector3(0.1, 1, 0.1)
	place.ready.connect(func() -> void:
		var tween := place.create_tween()
		tween.tween_property(place, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(lines.material_override, "albedo_color", Color(0.05, 0.05, 0.06, 0.8), 0.35)
		tween.tween_interval(2.0)
		tween.tween_property(lines.material_override, "albedo_color:a", 0.0, 1.0)
		tween.tween_callback(place.queue_free))
	return place


## Three cuts that open on a body by themselves.
static func slashes(at: Vector3, id: String, from: Vector3) -> Node3D:
	var place := Node3D.new()
	place.position = at + Vector3(0, 1.15, 0)
	var way := Vector3(from.x - at.x, 0, from.z - at.z)
	place.rotation.y = atan2(way.x, way.z)
	for i in 3:
		var cut := Wind._shape(Wind._streak(), Wind._paint(Color(light(id), 0.95)))
		cut.position = Vector3(-0.22 + 0.22 * i, 0, 0.42)
		cut.basis = Basis(Vector3.BACK, -0.5) * Basis(Vector3.RIGHT, PI / 2)
		cut.scale = Vector3(0.07, 0.07, 0.01)
		place.add_child(cut)
	place.ready.connect(func() -> void:
		var tween := place.create_tween().set_parallel()
		for i in 3:
			var cut: MeshInstance3D = place.get_child(i)
			tween.tween_property(cut, "scale", Vector3(0.07, 0.07, 0.9), 0.12).set_delay(0.07 * i)
			tween.tween_property(cut.material_override, "albedo_color:a", 0.0, 0.35).set_delay(0.35 + 0.07 * i)
		_ends(place, tween))
	return place


# --- what stays where it was put --------------------------------------------------------------

## A place taken by a spell, standing on the floor at the origin and looking down -Z.
## clear: seen by the master or from inside.
static func zone(id: String, spell: Dictionary, radius: float, clear: bool, bright: bool) -> Node3D:
	var place := Node3D.new()
	var color := light(id)
	match id:
		"fog_cloud", "sleet_storm", "stinking_cloud":
			_mist(place, id, radius, clear)
		"web":
			_net(place, float(spell["square"]))
		"grease":
			_slick(place, float(spell["square"]))
		"silence":
			place.add_child(_edge(radius, Color(color, 0.5)))
			for i in 3: # rings that sink and never reach the floor with a sound
				var hoop := _torus(radius * (0.98 - 0.02 * i), 0.05, Color(color, 0.35))
				hoop.name = "Hoop%d" % i
				place.add_child(hoop)
		"wind_wall":
			for i in 2:
				place.add_child(_sheet(Vector2(float(spell["wall"]), 4.5), Vector3(0, 2.25, -0.18 + 0.36 * i), Vector3(0, PI / 2, 0), color, 1.5 - 0.4 * i, 46.0, 0.10))
			place.add_child(_strip(0.8, float(spell["wall"]), color))
		"gust_of_wind":
			var long := float(spell["length"])
			var wide := float(spell["width"])
			for side: float in [-0.5, 0.0, 0.5]:
				var sheet := _sheet(Vector2(1.9, long), Vector3(side * wide, 1.0, -long / 2), Vector3(-PI / 2, 0, PI / 2), color, 1.9, 9.0, 0.03)
				place.add_child(sheet)
			place.add_child(_sheet(Vector2(wide, long), Vector3(0, 0.12, -long / 2), Vector3(-PI / 2, 0, 0), color, 1.6, 12.0, 0.08))
		"spirit_guardians":
			place.add_child(_edge(radius, Color(color, 0.55)))
			for row in 2:
				var ghosts := Node3D.new()
				ghosts.name = "Round%d" % row
				for i in 4:
					var ghost := _spirit(color, 0.8 if bright else 0.5)
					var turn := TAU * i / 4.0 + row * 0.7
					ghost.position = Vector3(cos(turn), 0, sin(turn)) * radius * (0.9 if row == 0 else 0.52)
					ghost.rotation.y = -turn + (PI if row == 1 else 0.0)
					ghosts.add_child(ghost)
				place.add_child(ghosts)
		"moonbeam":
			place.add_child(column(radius, 9.0, color, -0.7, 0.95 if bright else 0.6))
			place.add_child(column(radius * 0.45, 9.0, Color.WHITE, -0.4, 0.55 if bright else 0.3))
			var disc := CylinderMesh.new()
			disc.top_radius = radius
			disc.bottom_radius = radius
			disc.height = 0.04
			var floor_light := Wind._shape(disc, Wind._paint(Color(color, 0.35 if bright else 0.2)))
			floor_light.position.y = 0.05
			place.add_child(floor_light)
		"flaming_sphere":
			var ball := Node3D.new()
			ball.name = "Ball"
			ball.position.y = 0.75
			ball.add_child(Surge._core(Color(1.0, 0.75, 0.3, 0.95), 0.5))
			ball.add_child(Surge._core(Color(FIRE, 0.45), 0.68))
			var places: Array[Transform3D] = []
			for i in 26:
				var high := 1.0 - 2.0 * (i + 0.5) / 26.0
				var turn := i * 2.39996
				var out := Vector3(cos(turn) * sqrt(1.0 - high * high), high, sin(turn) * sqrt(1.0 - high * high))
				places.append(Transform3D(Basis(Quaternion(Vector3.UP, out) if out.y > -0.99 else Quaternion(Vector3.RIGHT, PI)).scaled_local(Vector3.ONE * 0.3), out * 0.5))
			ball.add_child(pieces("tongue", places, FIRE))
			place.add_child(ball)
			place.add_child(_edge(radius, Color(FIRE, 0.4)))
		"spiritual_weapon":
			place.add_child(_hammer(color, bright))
		"conjure_animals":
			place.add_child(_edge(radius, Color(color, 0.4)))
	return place


static func _edge(radius: float, color: Color) -> MeshInstance3D:
	var rim := _torus(radius, 0.06, color)
	rim.position.y = 0.06
	return rim


static func _strip(width: float, length: float, color: Color) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	var node := Wind._shape(plane, Wind._paint(Color(color, 0.22)))
	node.position.y = 0.05
	return node


## A sheet of running streaks; they run along its height.
static func _sheet(size: Vector2, at: Vector3, turn: Vector3, color: Color, speed: float, lines: float, base: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var paint := ShaderMaterial.new()
	paint.shader = GALE
	paint.set_shader_parameter("tint", color)
	paint.set_shader_parameter("speed", -speed) # the picture of a quad begins at its top
	paint.set_shader_parameter("lines", lines)
	paint.set_shader_parameter("base", base)
	var node := Wind._shape(quad, paint)
	node.position = at
	node.rotation = turn
	return node


static func _mist(place: Node3D, id: String, radius: float, clear: bool) -> void:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 1.7
	ball.radial_segments = 36
	ball.rings = 18
	var paint := ShaderMaterial.new()
	paint.shader = MIST
	var color := tone(id).lerp(Color.WHITE, 0.6 if id == "sleet_storm" else 0.0)
	paint.set_shader_parameter("tint", color)
	paint.set_shader_parameter("deep", color.darkened(0.28))
	paint.set_shader_parameter("clear", 1.0 if clear else 0.0)
	paint.set_shader_parameter("pace", {"fog_cloud": 0.6, "sleet_storm": 5.0, "stinking_cloud": 1.6}[id])
	var node := Wind._shape(ball, paint)
	node.name = "Mist"
	node.position.y = 1.0
	place.add_child(node)
	place.add_child(_edge(radius, Color(color, 0.6)))
	if id == "fog_cloud":
		return
	var fall := CPUParticles3D.new() # needles driven by the wind, or slow rotten bubbles
	fall.amount = 160 if id == "sleet_storm" else 40
	fall.lifetime = 0.9 if id == "sleet_storm" else 2.6
	fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fall.emission_sphere_radius = radius * 0.95
	fall.direction = Vector3(0.7, -1, 0.2) if id == "sleet_storm" else Vector3.UP
	fall.spread = 8.0 if id == "sleet_storm" else 40.0
	fall.gravity = Vector3.ZERO
	fall.initial_velocity_min = 6.0 if id == "sleet_storm" else 0.2
	fall.initial_velocity_max = 9.0 if id == "sleet_storm" else 0.7
	var bit := BoxMesh.new()
	bit.size = Vector3(0.03, 0.34, 0.03) if id == "sleet_storm" else Vector3(0.12, 0.12, 0.12)
	fall.mesh = bit
	fall.material_override = Wind._paint(Color(light(id).lightened(0.3), 0.75))
	if id == "sleet_storm":
		fall.particle_flag_align_y = true
	fall.position.y = 1.4
	place.add_child(fall)


## Threads from edge to edge at three heights, and more of them down to the floor.
static func _net(place: Node3D, size: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_LINES)
	var half := size / 2
	for layer in 3:
		var up := 0.12 + 0.55 * layer
		var rays := 12
		var hub := Vector3(0.4 * sin(layer * 2.0), up + 0.2, 0.4 * cos(layer * 2.0))
		var ends: Array[Vector3] = []
		for i in rays:
			var turn := TAU * i / rays + layer * 0.2
			var out := Vector3(cos(turn), 0, sin(turn))
			out *= half / maxf(absf(out.x), absf(out.z)) # to the edge of the square
			ends.append(Vector3(out.x, up + 0.35 * sin(i * 1.9), out.z))
			tool.add_vertex(hub)
			tool.add_vertex(ends[i])
			if layer > 0:
				tool.add_vertex(ends[i])
				tool.add_vertex(Vector3(out.x * 0.96, 0.02, out.z * 0.96))
		for hoop in 5:
			var k := (hoop + 1) / 5.5
			for i in rays:
				var a := hub.lerp(ends[i], k)
				var b := hub.lerp(ends[(i + 1) % rays], k)
				var middle := (a + b) / 2 - Vector3(0, 0.05, 0)
				for point: Vector3 in [a, middle, middle, b]:
					tool.add_vertex(point)
	place.add_child(Wind._shape(tool.commit(), Wind._paint(Color(0.93, 0.95, 0.98, 0.75))))
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * size
	var floor_net := Wind._shape(plane, Wind._paint(Color(0.9, 0.92, 0.96, 0.13)))
	floor_net.position.y = 0.04
	place.add_child(floor_net)


static func _slick(place: Node3D, size: float) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.20, 0.16, 0.07, 0.82)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.metallic = 0.3
	paint.roughness = 0.08
	var pool := CylinderMesh.new()
	pool.top_radius = 1.0
	pool.bottom_radius = 1.0
	pool.height = 0.02
	for i in 9: # nine overlapping puddles fill the square
		var spot := Wind._shape(pool, paint)
		var at := Vector3(i % 3 - 1, 0, i / 3 - 1) * size / 3.0
		spot.position = at * 0.93 + Vector3(0, 0.025 + 0.002 * i, 0)
		spot.scale = Vector3(size * (0.235 + 0.02 * sin(i * 2.1)), 1, size * (0.235 + 0.02 * cos(i * 1.7)))
		place.add_child(spot)
	var places: Array[Transform3D] = []
	for i in 10:
		places.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.35, 0.03, 0.12)), Vector3(sin(i * 2.4) * size * 0.42, 0.055, cos(i * 3.1) * size * 0.42)))
	place.add_child(pieces("drop", places, Color(0.9, 0.8, 0.5), 0.35))


static func _spirit(color: Color, strength: float) -> Node3D:
	var ghost := Node3D.new()
	var places: Array[Transform3D] = [Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 1.05, 1.5)), Vector3(0, 0.35, 0)),
		Transform3D(Basis(Vector3.BACK, 0.75).scaled_local(Vector3(0.8, 0.7, 0.8)), Vector3(-0.08, 1.15, 0)), Transform3D(Basis(Vector3.BACK, -0.75).scaled_local(Vector3(0.8, 0.7, 0.8)), Vector3(0.08, 1.15, 0))]
	ghost.add_child(pieces("feather", places, color, strength * 0.6))
	var head := Surge._core(Color(color.lightened(0.4), strength), 0.11)
	head.position.y = 1.62
	ghost.add_child(head)
	return ghost


static func _hammer(color: Color, bright: bool) -> Node3D:
	var arm := Node3D.new()
	arm.name = "Hammer"
	arm.position = Vector3(0.85, 1.35, 0.35) # beside the foe, not inside
	arm.scale = Vector3.ONE * 1.35
	var paint := Wind._paint(Color(color, 0.62 if bright else 0.45))
	for part: Array in [[Vector3(0.07, 1.1, 0.07), Vector3(0, 0, 0)], [Vector3(0.3, 0.3, 0.62), Vector3(0, 0.62, 0)], [Vector3(0.36, 0.36, 0.08), Vector3(0, 0.62, -0.33)], [Vector3(0.36, 0.36, 0.08), Vector3(0, 0.62, 0.33)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var node := Wind._shape(box, paint)
		node.position = part[1]
		arm.add_child(node)
	var mark := emblem("spiritual_weapon", 0.24, Color(1, 1, 1, 0.95))
	mark.position = Vector3(0.17, 0.62, 0)
	mark.rotation.y = PI / 2
	arm.add_child(mark)
	return arm


## A wolf made of light: the carved beast in a single paint. Returns [node, its motion].
static func ghost_wolf(color: Color) -> Array:
	var joints: Dictionary = Look.make("wolf", "")
	if joints.is_empty():
		var plain := Node3D.new()
		var places: Array[Transform3D] = [Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.5, 0.4))]
		plain.add_child(pieces("feather", places, color, 0.7))
		return [plain, null]
	var paint := Wind._paint(Color(color, 0.42))
	for mesh: Node in joints["root"].find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = paint
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var motion := BeastMotion.new()
	motion.setup("wolf", joints, true)
	return [joints["root"], motion]


# --- what a body wears -------------------------------------------------------------------------

## Pieces that circle a body: how many, how far, how high, how big.
static func orbit(name: String, color: Color, count: int, radius: float, height: float, size: float, strength := 0.9) -> Node3D:
	var places: Array[Transform3D] = []
	for i in count:
		var turn := TAU * i / count
		places.append(Transform3D(Basis.from_euler(Vector3(0, -turn + PI / 2, 0)).scaled_local(Vector3.ONE * size), Vector3(cos(turn) * radius, 0.05 * sin(i * 2.0), sin(turn) * radius)))
	var place := Node3D.new()
	place.position.y = height
	place.add_child(pieces(name, places, color, strength))
	return place


## Pieces that keep falling from over the head, or rising from the feet.
static func shower(color: Color, up: bool, drops := false) -> CPUParticles3D:
	var rain := CPUParticles3D.new()
	rain.amount = 14
	rain.lifetime = 1.1
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(0.32, 0.05, 0.32)
	rain.direction = Vector3.UP if up else Vector3.DOWN
	rain.spread = 6.0
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = 0.9
	rain.initial_velocity_max = 1.6
	var bit := BoxMesh.new()
	bit.size = Vector3(0.05, 0.05, 0.05) if drops else Vector3(0.02, 0.22, 0.02)
	rain.mesh = bit
	rain.material_override = Wind._paint(Color(color, 0.8))
	rain.position.y = 0.1 if up else 1.95
	return rain


## Two wings behind the shoulders; the view beats them.
static func wings(color: Color) -> Node3D:
	var place := Node3D.new()
	for side: float in [-1.0, 1.0]:
		var wing := Node3D.new()
		var places: Array[Transform3D] = []
		for i in 7:
			var k := i / 6.0
			places.append(Transform3D(Basis(Vector3.BACK, -side * lerpf(0.35, 1.75, k)).scaled_local(Vector3(1.1, lerpf(0.72, 0.95, sin(PI * (0.25 + 0.6 * k))), 1.1)), Vector3(side * 0.10, 0.06 * k, 0.02 * i)))
		wing.add_child(pieces("feather", places, color, 0.62))
		wing.name = "Left" if side < 0 else "Right"
		place.add_child(wing)
	return place


## A blade of fire, as long as a sword, pointing the way a held item does.
static func fire_blade() -> Node3D:
	var place := Node3D.new()
	var places: Array[Transform3D] = []
	for i in 9:
		var k := i / 8.0
		places.append(Transform3D(Basis(Vector3.UP, i * 1.3).scaled_local(Vector3(0.22, 0.34, 0.22) * lerpf(1.1, 0.6, k)), Vector3(0, 0.08 + 0.72 * k, 0)))
	place.add_child(pieces("tongue", places, FIRE, 0.85))
	var core := _rod(Vector3(0, 0.05, 0), Vector3(0, 0.95, 0), 0.02, Color(1.0, 0.92, 0.6, 0.95))
	place.add_child(core)
	return place


## A line of light between two who share their wounds; the view stretches it every frame.
static func bond(color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.03
	mesh.bottom_radius = 0.03
	mesh.height = 1.0
	mesh.radial_segments = 5
	mesh.rings = 1
	return Wind._shape(mesh, Wind._paint(Color(color, 0.8)))


static func stretch(node: Node3D, from: Vector3, to: Vector3) -> void:
	var long := maxf(0.05, from.distance_to(to))
	var dir := (to - from) / long if long > 0.05 else Vector3.UP
	node.transform = Transform3D((Basis(Quaternion(Vector3.UP, dir)) if dir.y > -0.99 else Basis(Vector3.RIGHT, PI)).scaled_local(Vector3(1, long, 1)), from.lerp(to, 0.5))


## What is wrong with the table; an empty list means it is sound.
static func faults(ids: Array, clips: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var seen := {}
	for id: String in ids:
		if not SHOWS.has(id):
			out.append(id + ": не нарисовано")
			continue
		var show: Array = SHOWS[id]
		if show[2] != "" and not clips.has(show[2]):
			out.append("%s: нет движения %s" % [id, show[2]])
		var likeness := str(show)
		if seen.has(likeness):
			out.append("%s выглядит как %s" % [id, seen[likeness]])
		seen[likeness] = id
	return out
