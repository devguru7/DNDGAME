extends RefCounted
## What the things of core/items.gd look like on the ground and in the air. Small shapes
## with a clear outline: a bottle, a blade, a bundle, an open box.

const Arena := preload("res://sim/arena.gd")

const STEEL := Color(0.72, 0.78, 0.84)
const WOOD := Color(0.36, 0.23, 0.13)
const BRASS := Color(0.85, 0.64, 0.28)
const CORK := Color(0.62, 0.46, 0.3)
const LEATHER := Color(0.4, 0.26, 0.16)
## kind: [shape, colour]
const LOOKS := {
	"cloak_protection": ["cloth", Color(0.22, 0.34, 0.62)], "cloak_elvenkind": ["cloth", Color(0.25, 0.42, 0.33)],
	"ring_protection": ["box", Color(0.4, 0.7, 1.0)], "ring_evasion": ["box", Color(0.6, 1.0, 0.75)], "amulet_health": ["box", Color(1.0, 0.35, 0.35)],
	"periapt_closure": ["box", Color(1.0, 0.6, 0.8)], "luckstone": ["box", Color(0.75, 0.95, 0.5)], "pearl_power": ["box", Color(0.95, 0.95, 1.0)],
	"headband_intellect": ["box", Color(0.7, 0.55, 1.0)],
	"boots_elvenkind": ["pair", Color(0.3, 0.44, 0.32)], "gauntlets_ogre": ["pair", Color(0.6, 0.5, 0.42)], "bracers_defense": ["pair", BRASS], "bracers_archery": ["pair", LEATHER],
	"war_wand": ["rod", Color(1.0, 0.6, 0.25)], "wand_missiles": ["rod", Color(0.55, 0.65, 1.0)],
	"shield_1": ["shield", STEEL], "longsword_1": ["blade", 0.85], "shortsword_1": ["blade", 0.55], "dagger_1": ["blade", 0.3], "mace_1": ["mace", STEEL], "greataxe_1": ["axe", STEEL],
	"shortbow_1": ["bow", 0.9], "longbow_1": ["bow", 1.4],
	"potion_healing": ["bottle", Color(0.9, 0.15, 0.2)], "potion_greater": ["bottle", Color(1.0, 0.25, 0.35)], "potion_heroism": ["bottle", Color(0.3, 0.55, 1.0)],
	"potion_giant": ["bottle", Color(0.8, 0.7, 0.5)], "potion_invisibility": ["bottle", Color(0.8, 0.9, 1.0, 0.4)], "potion_resistance": ["bottle", Color(1.0, 0.95, 0.6)], "antitoxin": ["bottle", Color(0.5, 0.8, 0.4)],
	"acid": ["flask", Color(0.6, 1.0, 0.2)], "alchemist_fire": ["flask", Color(1.0, 0.45, 0.1)],
	"potion_speed": ["bottle", Color(1.0, 0.85, 0.2)], "boots_speed": ["pair", Color(0.75, 0.3, 0.16)],
	"scroll_missiles": ["scroll", Color(0.55, 0.65, 1.0)], "scroll_cure": ["scroll", Color(0.45, 1.0, 0.55)], "scroll_bless": ["scroll", Color(1.0, 0.9, 0.5)],
	"scroll_misty": ["scroll", Color(0.7, 0.9, 1.0)], "scroll_fireball": ["scroll", Color(1.0, 0.45, 0.15)], "scroll_haste": ["scroll", Color(1.0, 0.85, 0.2)], "scroll_revivify": ["scroll", Color(1.0, 0.6, 0.75)],
	"arrows": ["arrows", WOOD], "caltrops": ["sack", Color(0.35, 0.33, 0.3)], "healer_kit": ["satchel", Color(0.75, 0.2, 0.18)],
}


static func _part(parent: Node3D, mesh: Mesh, color: Color, at: Vector3, turn := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Arena.material(color, glow)
	if color in [STEEL, BRASS]:
		(node.material_override as StandardMaterial3D).metallic = 0.7
		(node.material_override as StandardMaterial3D).roughness = 0.35
	node.position = at
	node.rotation = turn
	parent.add_child(node)
	return node


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _tube(low: float, top: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = low
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh


static func _ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


## The thing with its middle over the floor. In the air a flask keeps the same shape.
static func build(kind: String) -> Node3D:
	var out := Node3D.new()
	var look: Array = LOOKS.get(kind, ["sack", LEATHER])
	var flat := PI / 2
	match look[0]:
		"bottle":
			_part(out, _tube(0.055, 0.05, 0.13), look[1], Vector3(0, 0.065, 0), Vector3.ZERO, 0.5)
			_part(out, _tube(0.05, 0.02, 0.05), look[1], Vector3(0, 0.155, 0), Vector3.ZERO, 0.3)
			_part(out, _tube(0.022, 0.022, 0.05), CORK, Vector3(0, 0.2, 0))
		"flask":
			_part(out, _ball(0.08), look[1], Vector3(0, 0.08, 0), Vector3.ZERO, 0.9)
			_part(out, _tube(0.025, 0.02, 0.08), look[1], Vector3(0, 0.18, 0), Vector3.ZERO, 0.4)
			_part(out, _tube(0.024, 0.024, 0.04), CORK, Vector3(0, 0.23, 0))
		"blade":
			var length: float = look[1]
			_part(out, _box(Vector3(0.045, 0.012, length)), STEEL, Vector3(0, 0.03, -length / 2), Vector3.ZERO, 0.12)
			_part(out, _box(Vector3(0.16 if length > 0.4 else 0.1, 0.03, 0.03)), BRASS, Vector3(0, 0.03, 0))
			_part(out, _tube(0.016, 0.016, 0.16), LEATHER, Vector3(0, 0.03, 0.09), Vector3(flat, 0, 0))
			_part(out, _ball(0.026), BRASS, Vector3(0, 0.03, 0.18))
		"mace":
			_part(out, _tube(0.018, 0.018, 0.55), WOOD, Vector3(0, 0.05, 0.1), Vector3(flat, 0, 0))
			_part(out, _ball(0.07), STEEL, Vector3(0, 0.07, -0.2), Vector3.ZERO, 0.12)
			for i in 4:
				_part(out, _box(Vector3(0.015, 0.19, 0.11)), STEEL, Vector3(0, 0.07, -0.2), Vector3(0, 0, PI * i / 4))
		"axe":
			_part(out, _tube(0.02, 0.02, 1.1), WOOD, Vector3(0, 0.04, 0), Vector3(flat, 0, 0))
			for side in [-1.0, 1.0]:
				var head := PrismMesh.new()
				head.size = Vector3(0.3, 0.2, 0.025)
				_part(out, head, STEEL, Vector3(0.1 * side, 0.045, -0.42), Vector3(flat, flat * side, 0), 0.12)
		"bow":
			var span: float = look[1]
			for side in [-1.0, 1.0]:
				_part(out, _tube(0.018, 0.009, span / 2), WOOD, Vector3(0.05, 0.03, span / 4 * side), Vector3(flat * side, 0.22 * side, 0))
			_part(out, _tube(0.003, 0.003, span * 0.97), Color(0.9, 0.88, 0.8), Vector3(0.1, 0.03, 0), Vector3(flat, 0, 0))
			_part(out, _tube(0.024, 0.024, 0.12), BRASS, Vector3(0, 0.03, 0), Vector3(flat, 0, 0))
		"shield":
			_part(out, _tube(0.3, 0.26, 0.035), look[1], Vector3(0, 0.03, 0), Vector3.ZERO, 0.08)
			_part(out, _tube(0.31, 0.31, 0.02), BRASS, Vector3(0, 0.02, 0))
			_part(out, _ball(0.07), BRASS, Vector3(0, 0.045, 0))
		"cloth":
			_part(out, _box(Vector3(0.42, 0.06, 0.3)), look[1], Vector3(0, 0.035, 0))
			_part(out, _box(Vector3(0.36, 0.05, 0.24)), (look[1] as Color).lightened(0.12), Vector3(0.02, 0.085, 0.01), Vector3(0, 0.12, 0))
			_part(out, _ball(0.03), BRASS, Vector3(0.1, 0.12, 0.05), Vector3.ZERO, 0.4)
		"box":
			_part(out, _box(Vector3(0.18, 0.07, 0.14)), WOOD, Vector3(0, 0.035, 0))
			_part(out, _box(Vector3(0.18, 0.02, 0.14)), WOOD.lightened(0.1), Vector3(0, 0.13, 0.1), Vector3(1.2, 0, 0))
			_part(out, _ball(0.032), look[1], Vector3(0, 0.09, 0), Vector3.ZERO, 1.4)
		"pair":
			for side in [-1.0, 1.0]:
				_part(out, _tube(0.055, 0.075, 0.2), look[1], Vector3(0.09 * side, 0.1, 0), Vector3(0, 0, 0.08 * side))
				_part(out, _box(Vector3(0.09, 0.05, 0.17)), (look[1] as Color).darkened(0.15), Vector3(0.09 * side, 0.026, -0.05))
		"rod":
			_part(out, _tube(0.014, 0.02, 0.42), WOOD, Vector3(0, 0.03, 0), Vector3(flat, 0, 0))
			_part(out, _ball(0.035), look[1], Vector3(0, 0.035, 0.22), Vector3.ZERO, 1.6)
		"arrows":
			for i in 5:
				_part(out, _tube(0.007, 0.007, 0.6), WOOD.lightened(0.2), Vector3(0.022 * (i - 2), 0.03 + 0.012 * (i % 2), 0), Vector3(flat, 0.03 * (i - 2), 0))
				_part(out, _box(Vector3(0.03, 0.002, 0.08)), Color(0.8, 0.25, 0.2), Vector3(0.022 * (i - 2), 0.035 + 0.012 * (i % 2), 0.26))
			_part(out, _box(Vector3(0.14, 0.05, 0.04)), LEATHER, Vector3(0, 0.035, 0))
		"scroll": # rolled at both ends, the sign of the spell glows between them
			var paper := Color(0.88, 0.8, 0.62)
			_part(out, _box(Vector3(0.22, 0.012, 0.2)), paper, Vector3(0, 0.02, 0))
			for side in [-1.0, 1.0]:
				_part(out, _tube(0.028, 0.028, 0.24), paper.darkened(0.12), Vector3(0, 0.032, 0.11 * side), Vector3(0, 0, flat))
				for end in [-1.0, 1.0]:
					_part(out, _ball(0.022), BRASS, Vector3(0.13 * end, 0.032, 0.11 * side))
			_part(out, _tube(0.05, 0.05, 0.004), look[1], Vector3(0, 0.03, 0), Vector3.ZERO, 1.5)
		"satchel":
			_part(out, _box(Vector3(0.3, 0.18, 0.13)), LEATHER, Vector3(0, 0.09, 0))
			_part(out, _box(Vector3(0.12, 0.035, 0.005)), look[1], Vector3(0, 0.1, 0.068), Vector3.ZERO, 0.4)
			_part(out, _box(Vector3(0.035, 0.12, 0.005)), look[1], Vector3(0, 0.1, 0.068), Vector3.ZERO, 0.4)
		_:
			_part(out, _ball(0.13), look[1], Vector3(0, 0.1, 0))
			_part(out, _tube(0.05, 0.02, 0.08), look[1], Vector3(0, 0.23, 0))
	return out


## Caltrops as they lie: four-pointed irons all over the square.
static func spikes() -> Node3D:
	var out := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = _tube(0.012, 0.001, 0.11)
	mesh.instance_count = 26 * 3
	for i in 26:
		var at := Vector3(sqrt(rng.randf()) * 0.85, 0.035, 0).rotated(Vector3.UP, rng.randf() * TAU)
		for k in 3:
			mesh.set_instance_transform(i * 3 + k, Transform3D(Basis.from_euler(Vector3(0.95 * k, TAU * k / 3.0 + i, 0)), at))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mesh
	node.material_override = Arena.material(STEEL)
	(node.material_override as StandardMaterial3D).metallic = 0.6
	out.add_child(node)
	return out
