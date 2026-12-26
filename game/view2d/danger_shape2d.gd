extends RefCounted
## Where on the floor a danger finds whoever stands: the polygons dangers2d.gd draws. They are for the middle of a body: with it inside one is
## struck, with it outside one is not, so what the server adds for the size of a body is added here for `who`, see Forms.of. The rules are those of
## `found` in sim/threats.gd (and Zone.under_cargo, Leap.found, Flight.arrow): how far, how wide, on which floor, past no wall, and under or over
## which heads an arrow goes. Everything is in metres of the floor, Vector2(x, z).
## A zone is {"shape", "from", "dir", "length", "width", "eye": what it looks from, INF when no wall stops it, "one_floor": whether another floor is out of it}:
##   fan: from the feet of whoever strikes, width degrees of the whole arc;
##   ring: from is its middle, width the way to its edge;
##   strip: "back": metres it begins before `from`, "stout": the part of the size of a body that is added to its half;
##   flight: "flies": where the arrow goes, INF for one without a height, "round": whether it reaches past its end as far as aside.

const C := preload("res://core/config.gd")
const Flight := preload("res://core/flight.gd")
const Landing := preload("res://core/landing.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")

const STEP := 0.25 # metres from one point of an outline to the next
const ROUND := 48 # corners of a ring
const SLICE := 0.5 # and from one slice of a flight
const JUMP := 0.04 # metres its edge may go aside from one to the next without another between them
const HALVES := 6 # how often the edge of a shadow is looked for between two points
const FAR := 100.0 # more than the map


static func flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## What is dangerous of it. who: {"radius", "height", "eyes"}.
static func of(space: PhysicsDirectSpaceState3D, zone: Dictionary, who: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for part: PackedVector2Array in _low(space, zone, who) if zone["shape"] == "flight" else [_pulled(space, zone, _outline(zone, who), who)]:
		out.append_array(cut(part, _square(FAR))) # without what lies over itself
	return out


static func cut(shape: PackedVector2Array, part: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for one in Geometry2D.intersect_polygons(shape, part):
		if one.size() > 2 and not Geometry2D.is_polygon_clockwise(one):
			out.append(one)
	return out


## From the source to its other end, or from the middle to its edge.
static func far(zone: Dictionary, who: Dictionary) -> float:
	match zone["shape"]:
		"fan":
			return zone["length"] + who["radius"]
		"ring":
			return zone["width"]
		"flight":
			return _end(zone) + (zone["width"] / 2 if zone["round"] else 0.0)
	return zone["length"]


## What is filled of it when this share of the time is gone: [the polygon, the line where it ends].
static func filled(zone: Dictionary, who: Dictionary, share: float) -> Array[PackedVector2Array]:
	var from := flat(zone["from"])
	var gone := far(zone, who) * share
	if zone["shape"] in ["fan", "ring"]:
		var around := _circle(from, gone)
		return [around, around + PackedVector2Array([around[0]])]
	var way := flat(zone["dir"]).normalized()
	var aside := way.orthogonal() * FAR
	var line := PackedVector2Array([from + way * gone - aside, from + way * gone + aside])
	return [PackedVector2Array([from - way * FAR - aside, line[0], line[1], from - way * FAR + aside]), line]


## Where on the floor a flight ends.
static func end(zone: Dictionary) -> Vector2:
	return flat(zone["from"]) + flat(zone["dir"]).normalized() * _end(zone)


# --- the shapes ------------------------------------------------------------------------------------

static func _outline(zone: Dictionary, who: Dictionary) -> PackedVector2Array:
	var from := flat(zone["from"])
	var way := flat(zone["dir"]).normalized()
	match zone["shape"]:
		"fan":
			var out := PackedVector2Array([from])
			var arc := deg_to_rad(zone["width"])
			var steps := ceili(far(zone, who) * arc / STEP)
			for i in steps + 1:
				out.append(from + way.rotated(arc * (float(i) / steps - 0.5)) * far(zone, who))
			return out
		"ring":
			return _circle(from, zone["width"])
	var half: float = zone["width"] / 2 + zone.get("stout", 0.0) * who["radius"]
	var back: Vector2 = from - way * zone.get("back", 0.0)
	var last := from + way * far(zone, who)
	var side := way.orthogonal() * half
	var corners := [back - side, last - side, last + side, back + side]
	var out := PackedVector2Array()
	for i in 4:
		var next: Vector2 = corners[(i + 1) % 4]
		var steps := maxi(1, ceili(corners[i].distance_to(next) / STEP))
		for j in steps:
			out.append((corners[i] as Vector2).lerp(next, float(j) / steps))
	return out


static func _circle(at: Vector2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in ROUND:
		out.append(at + Vector2.from_angle(TAU * i / ROUND) * radius)
	return out


static func _square(half: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])


## Metres of the floor under the whole flight.
static func _end(zone: Dictionary) -> float:
	return zone["length"] * (flat(zone["flies"]).length() if zone["flies"].is_finite() else 1.0)


## The parts of the strip where an arrow meets a body and does not go over its head or under its feet, as Flight.figure has it, and where
## whoever shoots sees them. Slice by slice: from the gallery the floor right below is out of sight, and further off it is not.
static func _low(space: PhysicsDirectSpaceState3D, zone: Dictionary, who: Dictionary) -> Array[PackedVector2Array]:
	var gone := _end(zone)
	var slices: Array = [] # [metres from the source, half of the strip to the left, to the right]
	var steps := maxi(1, ceili(gone / SLICE))
	for i in steps + 1:
		var next := _slice(space, zone, who, gone * i / steps)
		if i > 0:
			_between(space, zone, who, slices, next, HALVES)
		slices.append(next)
	var from := flat(zone["from"])
	var way := flat(zone["dir"]).normalized()
	var out: Array[PackedVector2Array] = []
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in slices.size():
		var slice: Array = slices[i]
		var at := from + way * float(slice[0])
		var is_open: bool = slice[1] + slice[2] > 0.0
		if is_open:
			left.append(at + way.orthogonal() * slice[1])
			right.append(at - way.orthogonal() * slice[2])
		if not is_open or i == slices.size() - 1:
			if is_open and zone["round"]:
				for j in range(1, 12):
					var turn := PI * (0.5 - j / 12.0)
					left.append(at + way.rotated(-turn) * (slice[1] if turn > 0.0 else slice[2]))
			if left.size() > 1:
				right.reverse()
				out.append(left + right)
			left = PackedVector2Array()
			right = PackedVector2Array()
	return out


## The edge of a shadow or of a floor is somewhere between the last slice and this one: as many more as it takes to follow it.
static func _between(space: PhysicsDirectSpaceState3D, zone: Dictionary, who: Dictionary, slices: Array, next: Array, times: int) -> void:
	if times == 0 or not _differ(slices[-1], next):
		return
	var middle := _slice(space, zone, who, (slices[-1][0] + next[0]) / 2)
	_between(space, zone, who, slices, middle, times - 1)
	slices.append(middle)
	_between(space, zone, who, slices, next, times - 1)


static func _differ(one: Array, other: Array) -> bool:
	return absf(one[1] - other[1]) > JUMP or absf(one[2] - other[2]) > JUMP


static func _slice(space: PhysicsDirectSpaceState3D, zone: Dictionary, who: Dictionary, gone: float) -> Array:
	var flies: Vector3 = zone["flies"]
	var way := flat(zone["dir"]).normalized()
	var at := flat(zone["from"]) + way * gone
	var half: float = zone["width"] / 2
	var high := INF
	if flies.is_finite():
		var over := flat(flies).length()
		var foot := Map.height_at(at.x, at.y)
		var tall: float = Flight.LYING if who.get("prone", false) else who["height"]
		high = zone["eye"].y + flies.y / over * gone
		var gap := maxf(0.0, maxf(high - foot - tall, foot - high)) * over
		half = sqrt(maxf(0.0, half * half - gap * gap))
		high = clampf(high, foot, foot + tall)
	var out := [gone, 0.0, 0.0]
	for side: int in 2 if half > 0.0 else 0:
		var aside := way.orthogonal() * (half if side == 0 else -half)
		var share := 1.0
		if not _met(space, zone, who, at, aside, high):
			var other := 1.0
			share = 0.0
			for i in HALVES:
				var middle := (share + other) / 2
				if _met(space, zone, who, at, aside * middle, high):
					share = middle
				else:
					other = middle
		out[side + 1] = half * share
	return out


## Whether nothing is between the eyes there and here, nor between this place and what flies past it.
static func _met(space: PhysicsDirectSpaceState3D, zone: Dictionary, who: Dictionary, line: Vector2, aside: Vector2, high: float) -> bool:
	var at := line + aside
	return Landing.clear(space, zone["eye"], Vector3(at.x, Map.height_at(at.x, at.y) + float(who["eyes"]), at.y)) \
		and (high == INF or Landing.clear(space, Vector3(line.x, high, line.y), Vector3(at.x, high, at.y)))


# --- what is in the way ----------------------------------------------------------------------------

## The outline drawn in to wherever a wall or the edge of the floor stops it, as seen from its source.
static func _pulled(space: PhysicsDirectSpaceState3D, zone: Dictionary, outline: PackedVector2Array, who: Dictionary) -> PackedVector2Array:
	if not zone["eye"].is_finite() and not zone["one_floor"]:
		return outline
	var middle := flat(zone["eye"] if zone["eye"].is_finite() else zone["from"])
	var out := PackedVector2Array()
	var was := 1.0
	for i in outline.size() + 1:
		var at := outline[i % outline.size()]
		var share := _free(space, zone, middle, at, who)
		if i > 0 and (share < 1.0) != (was < 1.0): # the edge of a shadow is somewhere between the two
			var ends := [outline[i - 1], at]
			var shares := [was, share]
			for j in HALVES:
				var between: Vector2 = ends[0].lerp(ends[1], 0.5)
				var here := _free(space, zone, middle, between, who)
				var side := 0 if (here < 1.0) == (was < 1.0) else 1
				ends[side] = between
				shares[side] = here
			for side: int in 2:
				out.append(middle.lerp(ends[side], shares[side]))
		out.append(middle.lerp(at, share))
		was = share
	return out


## Which part of the way from the middle to there is free.
static func _free(space: PhysicsDirectSpaceState3D, zone: Dictionary, middle: Vector2, at: Vector2, who: Dictionary) -> float:
	var share := 1.0
	var floor_at: float = zone["from"].y
	if zone["one_floor"] and not Reach.level(Map.height_at(at.x, at.y), floor_at):
		var other := 1.0
		share = 0.0
		for i in 8:
			var half := (share + other) / 2
			var there := middle.lerp(at, half)
			if Reach.level(Map.height_at(there.x, there.y), floor_at):
				share = half
			else:
				other = half
	var to := middle.lerp(at, share)
	if not zone["eye"].is_finite() or to.distance_to(middle) < 0.01:
		return share
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(zone["eye"], Vector3(to.x, Map.height_at(to.x, to.y) + float(who["eyes"]), to.y), C.SOLID))
	return share if hit.is_empty() else flat(hit["position"]).distance_to(middle) / at.distance_to(middle)
