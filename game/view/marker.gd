extends Node3D
## Shows where an ability will land while its key is held, before anything is spent.

const C := preload("res://core/config.gd")
const Arena := preload("res://sim/arena.gd")

const GOOD := Color(0.5, 0.9, 1.0)
const BAD := Color(1.0, 0.3, 0.2)

var _parts: Array[MeshInstance3D] = []
var _used := 0
## The same shapes for the flat picture, view2d/places2d.gd: {"shape": "ring", "cone" or "strip", "at", "color", "filled", "radius" or "dir", "length", "width"}.
var marks: Array[Dictionary] = []


func begin() -> void:
	_used = 0
	marks.clear()


func finish() -> void:
	for i in _parts.size():
		_parts[i].visible = i < _used


func _part(mesh: PrimitiveMesh, color: Color, alpha: float) -> MeshInstance3D:
	if _used == _parts.size():
		var node := MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_parts.append(node)
	var part := _parts[_used]
	_used += 1
	if part.mesh == null or part.mesh.get_class() != mesh.get_class():
		part.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		part.material_override = mat
	(part.material_override as StandardMaterial3D).albedo_color = Color(color, alpha)
	part.basis = Basis.IDENTITY
	return part


func ring(at: Vector3, radius: float, color: Color) -> void:
	var part := _part(TorusMesh.new(), color, 0.85)
	var torus := part.mesh as TorusMesh
	if radius < torus.outer_radius: # the two must never meet, not even between these lines
		torus.inner_radius = radius - 0.07
		torus.outer_radius = radius
	else:
		torus.outer_radius = radius
		torus.inner_radius = radius - 0.07
	part.position = at + Vector3(0, 0.07, 0)
	marks.append({"shape": "ring", "at": at, "radius": radius, "color": color, "filled": radius > 1.0})


func ball(at: Vector3, radius: float, color: Color) -> void:
	var part := _part(SphereMesh.new(), color, 0.14)
	(part.mesh as SphereMesh).radius = radius
	(part.mesh as SphereMesh).height = radius * 2.0
	part.position = at
	marks.append({"shape": "ring", "at": at, "radius": radius, "color": color, "filled": true})


## A breath from the mouth outward: as wide at the end as it is long.
func cone(tip: Vector3, dir: Vector3, length: float, color: Color) -> void:
	var part := _part(PrismMesh.new(), color, 0.35)
	(part.mesh as PrismMesh).size = Vector3(length, length, 0.03)
	part.basis = Basis((-dir).cross(Vector3.UP), -dir, Vector3.UP)
	part.position = tip + dir * length / 2.0 + Vector3(0, 0.09, 0)
	marks.append({"shape": "cone", "at": tip, "dir": dir, "length": length, "width": length, "color": color, "filled": true})


func strip(from: Vector3, dir: Vector3, length: float, width: float, color: Color) -> void:
	var part := _part(BoxMesh.new(), color, 0.35)
	(part.mesh as BoxMesh).size = Vector3(length, 0.03, width)
	part.position = from + dir * length / 2.0 + Vector3(0, 0.09, 0)
	part.rotation = Vector3(0, atan2(-dir.z, dir.x), 0)
	marks.append({"shape": "strip", "at": from, "dir": dir, "length": length, "width": width, "color": color, "filled": true})
