extends RefCounted
## Where a Misty Step would end. The server decides with it and the client draws the same
## point before the slot is spent, so nobody lands on a spot they were not shown.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")

const HAIR := 0.0001


static func clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, C.SOLID)).is_empty()


## Whether a body of this radius fits without overlapping walls or anyone.
static func room(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float, exclude: Array[RID], mask := C.LAYER_WORLD | C.LAYER_ACTOR, tall := 1.8) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = radius * 0.95
	shape.height = maxf(tall - 0.1, shape.radius * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, tall / 2 + 0.05, 0))
	query.collision_mask = mask
	query.exclude = exclude
	return space.intersect_shape(query, 1).is_empty()


## Why this hero may not go to a free spot, or "".
static func forbids(from: Vector3, goal: Vector3, fears: Array, blinded: bool) -> String:
	if blinded:
		return "Нужно видеть, куда шагнуть"
	for point: Vector3 in fears:
		if goal.distance_to(point) < from.distance_to(point) - 0.05:
			return "Страх не пускает ближе"
	return ""


## {"goal": point} or {"reason": text}. aim is a point on the ground the player looks at.
static func find(space: PhysicsDirectSpaceState3D, from: Vector3, radius: float, exclude: Array[RID], aim: Vector3, exact := false, eyes := 1.5, tall := 1.8, reach := C.MISTY_RANGE) -> Dictionary:
	var flat := Vector3(aim.x - from.x, 0, aim.z - from.z)
	if flat.length() > reach + HAIR:
		return {"reason": "Туманный шаг — не дальше 9 м" if reach == C.MISTY_RANGE else "Слишком далеко: до %d м" % roundi(reach)}
	for back: float in ([0.0] if exact else [0.0, 0.5, 1.0]):
		var goal := from + flat.limit_length(maxf(0.0, flat.length() - back))
		goal.y = Map.height_at(goal.x, goal.z)
		# On a slope the way is longer than its flat projection.
		if from.distance_to(goal) > reach + HAIR:
			continue
		if absf(goal.y - aim.y) > 1.2 or not Map.walkable(goal.x, goal.z):
			continue
		if clear(space, from + Vector3(0, eyes, 0), goal + Vector3(0, 1.0, 0)) and room(space, goal, radius, exclude, C.LAYER_WORLD | C.LAYER_ACTOR, tall):
			return {"goal": goal}
	return {"reason": "Нет видимого свободного места"}
