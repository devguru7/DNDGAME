extends Node3D
## Everything that changes on the map: locks, mirrors, the bell, the beam, the ship and
## the warnings painted on the floor. It only draws what the server reports.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Arena := preload("res://sim/arena.gd")
const Body := preload("res://view/body.gd")
const Figure := preload("res://view/figure.gd")
const Wild := preload("res://view/wild.gd")
const Trail := preload("res://view/trail.gd")
const HarpoonView := preload("res://view/harpoon_view.gd")

const SHIP_FAR := Vector3(52, -0.8, 52)
const SHIP_ROCKS := Vector3(52, -0.8, 27)
const SHIP_SAFE := Vector3(80, -0.8, 40)

var new_figure: Callable = func() -> Body: return Figure.new() # or that of game_view.gd
var _braces: Dictionary = {}
var _mirrors: Dictionary = {}
var _ship := Node3D.new()
var _beam := Node3D.new()
var _mechanic: Body
var _hazards: Dictionary = {} # id -> node
var _turned: Array = []


func _ready() -> void:
	for id: String in Map.BRACES:
		var lock := Node3D.new()
		lock.position = Map.BRACES[id]["point"]
		lock.add_child(Arena.box_mesh(Vector3(0.5, 0.12, 0.12), Color(0.55, 0.58, 0.62), Vector3.ZERO, 0.5))
		lock.add_child(Arena.box_mesh(Vector3(0.18, 0.22, 0.16), Color(1.0, 0.75, 0.3), Vector3(0, -0.12, 0), 0.8))
		add_child(lock)
		_braces[id] = lock
	for id: String in Map.MIRRORS:
		var handle: Vector3 = Map.MIRRORS[id]["handle"]
		var south := handle.z > 0
		var stand := Node3D.new()
		stand.position = handle + Vector3(0, 0, 1.0 if south else -1.0)
		add_child(stand)
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 1.6, 0)
		stand.add_child(pivot)
		pivot.add_child(Arena.box_mesh(Vector3(1.5, 1.8, 0.1), Arena.BRASS, Vector3.ZERO))
		var glass := Arena.box_mesh(Vector3(1.25, 1.55, 0.12), Color(0.6, 0.75, 0.85), Vector3.ZERO, 0.4)
		pivot.add_child(glass)
		stand.add_child(Arena.box_mesh(Vector3(0.2, 0.9, 0.2), Arena.WOOD, Vector3(0, 0.45, 0)))
		# The handle sits where heroes have to stand.
		add_child(Arena.box_mesh(Vector3(0.12, 0.9, 0.12), Arena.WOOD, handle + Vector3(0, 0.45, 0)))
		add_child(Arena.box_mesh(Vector3(0.6, 0.1, 0.1), Arena.BRASS, handle + Vector3(0, 0.95, 0)))
		_mirrors[id] = {"pivot": pivot, "glass": glass, "base": PI / 4 if south else -PI / 4}
		# Two landmarks to tell the mirrors apart: a bell and a torn sail.
		var mark := stand.position + Vector3(2.0, 0, 0.2 if south else -0.2)
		add_child(Arena.box_mesh(Vector3(0.15, 3.0, 0.15), Arena.WOOD, mark + Vector3(0, 1.5, 0)))
		if south:
			var bell := MeshInstance3D.new()
			var shape := CylinderMesh.new()
			shape.top_radius = 0.18
			shape.bottom_radius = 0.45
			shape.height = 0.7
			bell.mesh = shape
			bell.material_override = Arena.material(Arena.BRASS, 0.3)
			bell.position = mark + Vector3(0, 2.7, 0)
			add_child(bell)
		else:
			for strip: Array in [[0.2, 1.4], [0.55, 0.9], [0.9, 1.7]]:
				add_child(Arena.box_mesh(Vector3(0.3, strip[1], 0.03), Color(0.85, 0.8, 0.68), mark + Vector3(strip[0], 3.0 - strip[1] / 2, 0)))

	add_child(_ship)
	_ship.add_child(Arena.box_mesh(Vector3(9, 1.6, 2.8), Color(0.12, 0.09, 0.08), Vector3(0, 0.8, 0)))
	for x: float in [-2.5, 1.5]:
		_ship.add_child(Arena.box_mesh(Vector3(0.2, 6, 0.2), Color(0.12, 0.09, 0.08), Vector3(x, 4.4, 0)))
		_ship.add_child(Arena.box_mesh(Vector3(2.6, 2.6, 0.08), Color(0.72, 0.70, 0.62), Vector3(x, 5.0, 0.1)))
	_ship.add_child(Arena.box_mesh(Vector3(0.4, 0.4, 0.4), Color(1.0, 0.8, 0.4), Vector3(4.4, 2.1, 0), 3.0))
	_ship.position = SHIP_FAR

	_beam.position = Vector3(Map.GALLERY.x, 15.0, Map.GALLERY.z)
	add_child(_beam)
	var ray := Arena.box_mesh(Vector3(34, 0.7, 0.7), Color(1.0, 0.95, 0.7, 0.16), Vector3(19, 0, 0), 1.5)
	_beam.add_child(ray)

	_mechanic = new_figure.call()
	_mechanic.solid = false
	_mechanic.only_name = true
	_mechanic.build("mechanic")
	_mechanic.position = Map.MECHANIC
	add_child(_mechanic)
	_mechanic.apply({"name": "Механик", "pos": Map.MECHANIC, "yaw": PI / 2, "hp": 4, "max_hp": 4, "dead": false,
		"dying": false, "stable": false, "prone": false, "moving": false})


func mechanic() -> Body:
	return _mechanic


func apply(mission: Dictionary, phase: String, result: String, delta: float) -> void:
	var active: bool = mission.get("scene", "yard") == "mission"
	for id: String in _braces:
		_braces[id].visible = mission.get("braces", {}).get(id, 0) > 0
	_turned = mission.get("turned", [])
	for id: String in _mirrors:
		var entry: Dictionary = _mirrors[id]
		var done: bool = id in _turned
		var pivot: Node3D = entry["pivot"]
		pivot.rotation.y = lerp_angle(pivot.rotation.y, float(entry["base"]) if done else 0.0, 1.0 - exp(-delta * 4.0))
		(entry["glass"] as MeshInstance3D).material_override = Arena.material(Color(1.0, 0.85, 0.45) if done else Color(0.6, 0.75, 0.85), 1.2 if done else 0.4)
	_mechanic.visible = active

	var saved := result in ["mirrors", "slain", "captured", "lens", "surrender"]
	_ship.visible = active
	var goal := SHIP_FAR
	if result == "wreck":
		goal = SHIP_ROCKS
	elif saved:
		goal = SHIP_SAFE
	elif mission.get("stage", "") == "finale":
		goal = SHIP_FAR.lerp(SHIP_ROCKS, 1.0 - float(mission.get("time_left", 0)) / C.FINALE_TICKS)
	_ship.position = _ship.position.lerp(goal, 1.0 - exp(-delta * 1.5))
	_ship.rotation.z = lerpf(_ship.rotation.z, 0.3 if result == "wreck" else 0.0, delta)
	# The false light goes out once somebody puts an end to it.
	_beam.visible = active and not (phase == "ended" and saved)
	var aim := atan2(-(_ship.position.z - Map.GALLERY.z), _ship.position.x - Map.GALLERY.x)
	_beam.rotation.y = lerp_angle(_beam.rotation.y, aim, delta) if mission.get("stage", "") == "finale" else _beam.rotation.y + delta * 0.3
	_beam.rotation.z = -0.22
	_draw_hazards(mission.get("hazards", []))


func _clipped(from: Vector3, dir: Vector3, length: float) -> float:
	var start := from + Vector3(0, 1.0, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + dir * length, C.LAYER_WORLD))
	return length if hit.is_empty() else start.distance_to(hit["position"])


## The middle of the strip under an arrow, from the feet of the shooter on. Where that would sink into the floor it
## lies on the floor: the arrow is still over it.
static func strip(from: Vector3, way: Vector3, length: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var parts := maxi(1, ceili(length / 0.5))
	for i in parts + 1:
		var point := from + way * (length * i / parts)
		point.y = maxf(point.y, Map.height_at(point.x, point.z)) + 0.08
		out.append(point)
	return out


func _ribbon(middle: PackedVector3Array, side: Vector3) -> ArrayMesh:
	var points := PackedVector3Array()
	for point: Vector3 in middle:
		points.append_array([point - side, point + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func _fan(radius: float, degrees: float, steps := 12) -> ArrayMesh:
	var points := PackedVector3Array()
	for i in steps:
		var a := deg_to_rad(-degrees / 2 + degrees * i / steps)
		var b := deg_to_rad(-degrees / 2 + degrees * (i + 1) / steps)
		points.append_array(PackedVector3Array([Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * radius, Vector3(cos(b), 0, sin(b)) * radius]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _draw_hazards(list: Array) -> void:
	var seen: Array = []
	for hazard: Dictionary in list:
		var kind: String = hazard["kind"]
		if kind == "gloom": # it changes what may be seen, so warlock_view.gd draws it
			continue
		var id: String = "%s %d" % [kind, hazard["id"]] # one druid may change roots for a storm
		seen.append(id)
		var from: Vector3 = hazard["from"]
		var dir: Vector3 = hazard["dir"]
		if kind in ["roots", "cloud", "thorns"]:
			if not _hazards.has(id):
				_hazards[id] = Wild.roots(from + dir * float(hazard["length"]) / 2, dir) if kind == "roots" else Trail.thorns(from) if kind == "thorns" else Wild.cloud(from)
				add_child(_hazards[id])
			continue
		if not _hazards.has(id):
			var node := MeshInstance3D.new()
			if kind == "sector":
				node.mesh = _fan(hazard["length"], hazard["width"])
			elif kind == "leap":
				node.mesh = _fan(hazard["width"], 360.0, 32)
			else:
				node.mesh = BoxMesh.new()
			add_child(node)
			_hazards[id] = node
		var mark: MeshInstance3D = _hazards[id]
		var locked: bool = hazard["locked"]
		var color: Color = {"wave": Color(0.2, 0.75, 1.0), "beam": Color(1.0, 0.92, 0.45),
			"sector": Color(1.0, 0.35, 0.15), "aim": Color(1.0, 0.2, 0.15), "leap": Color(1.0, 0.25, 0.1), "harpoon": HarpoonView.STRIP, "ice": Color(0.7, 0.92, 1.0)}[kind]
		color.a = 0.55 if locked else 0.3
		var mat := Arena.material(color, 1.4 if locked else 0.7)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mark.material_override = mat
		var length: float = hazard["length"]
		var width: float = hazard["width"]
		mark.rotation = Vector3(0, atan2(-dir.z, dir.x), 0)
		if kind in ["sector", "leap"]:
			mark.position = from + Vector3(0, 0.08, 0)
			continue
		if hazard.has("climb"): # the new way: as wide as it is dangerous, as long as the arrow flies
			mark.transform = Transform3D.IDENTITY
			mark.mesh = _ribbon(strip(from, Vector3(dir.x, hazard["climb"], dir.z).normalized(), length), Vector3(-dir.z, 0, dir.x) * width / 2)
			continue
		if kind == "aim":
			length = _clipped(from, dir, length)
			width = 0.18 if locked else 0.1
			# Tilt towards a target standing higher or lower.
			mark.rotation.z = atan2(float(hazard["rise"]), maxf(length, 1.0))
		(mark.mesh as BoxMesh).size = Vector3(length, 0.03, width)
		mark.position = from + dir * (length / 2) + Vector3(0, 0.08 + (float(hazard["rise"]) / 2 if kind == "aim" else 0.0), 0)
	for id: String in _hazards.keys():
		if id not in seen:
			_hazards[id].queue_free()
			_hazards.erase(id)
