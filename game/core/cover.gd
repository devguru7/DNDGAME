extends RefCounted
## Partial cover: +2 AC and Dexterity saves behind half of an obstacle or another
## creature, +5 behind three quarters. Whole cover is a blocked line and is checked first.
## The server decides with it and the client shows the same number under the crosshair.

const C := preload("res://core/config.gd")

const HALF := 2
const MOST := 5
const HEIGHTS := [0.35, 0.8, 1.5]


## foot is where the target stands; scale is its size (a large body shows more).
static func behind(space: PhysicsDirectSpaceState3D, from: Vector3, foot: Vector3, scale := 1.0) -> int:
	var flat := Vector3(foot.x - from.x, 0, foot.z - from.z)
	if flat.length() < 0.05:
		return 0
	var side := flat.normalized().cross(Vector3.UP) * 0.28 * scale
	var points: Array[Vector3] = [foot + Vector3(0, 1.15 * scale, 0) + side, foot + Vector3(0, 1.15 * scale, 0) - side]
	for height: float in HEIGHTS:
		points.append(foot + Vector3(0, height * scale, 0))
	var hidden := 0
	for point in points:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, point, C.SOLID)).is_empty():
			hidden += 1
	return MOST if hidden >= 3 else (HALF if hidden == 2 else 0)


## bodies: [[position, radius, height], ...] of everyone else who stands upright.
static func between(from: Vector3, to: Vector3, bodies: Array) -> bool:
	for body: Array in bodies:
		var near := Geometry3D.get_closest_points_between_segments(from, to, body[0] + Vector3(0, minf(0.3, float(body[2]) / 2), 0), body[0] + Vector3(0, float(body[2]) - 0.1, 0))
		if near[0].distance_to(near[1]) < float(body[1]) * 0.8 and near[0].distance_to(from) > 0.3 and near[0].distance_to(to) > 0.3:
			return true
	return false
