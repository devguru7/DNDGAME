extends RefCounted
## Whether an arm gets there: how far, how high, how far aside, and whether a wall is between.
## The server decides with it and the screen promises by it, so a blade in the hint is a blade
## in the hand. Whoever needs another arm or another arc passes a number, not a formula.

const C := preload("res://core/config.gd")
const Landing := preload("res://core/landing.gd")

const RISE := 1.2 # metres up or down still within one floor: a step is, the gallery above is not
const ARC := 75.0 # degrees to each side of the look that a blow covers
const AROUND := 360.0 # for what turns to its target by itself: a shove, a flurry
## What is given over the arm itself and over the width of a body.
const SPARE := 0.2 # a rope, a lock, a friend under a spell
const EASY := 0.3 # what lies on the floor or is handed over: a thing, a flask, keys
const GRIP := 0.4 # a hold already taken stretches so far before it breaks
const HOOK := 1.0 # a lock or a handle hangs so high over the floor it is used from


static func flat(from: Vector3, to: Vector3) -> float:
	return Vector2(from.x - to.x, from.z - to.z).length()


## Heights of two feet on one floor.
static func level(height: float, other: float) -> bool:
	return absf(height - other) < RISE


## The distance alone, whatever the height. size: the width of the body there, or what is given.
static func within(from: Vector3, to: Vector3, size := 0.0, arm := C.REACH) -> bool:
	return flat(from, to) <= arm + size


## At hand: near enough and on the same floor. From foot to foot.
static func near(from: Vector3, to: Vector3, size := 0.0, arm := C.REACH) -> bool:
	return within(from, to, size, arm) and level(from.y, to.y)


## A lock, a handle or a bolt, by the point where it hangs.
static func thing(from: Vector3, point: Vector3, size := SPARE, arm := C.REACH) -> bool:
	return near(from, point - Vector3(0, HOOK, 0), size, arm)


## The weak place of the rope, from the floor of the courtyard.
static func rope(from: Vector3) -> bool:
	return near(from, Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z), SPARE)


## Whether it is in front of whoever looks along way; arc: degrees to each side.
static func ahead(from: Vector3, way: Vector3, to: Vector3, arc := ARC) -> bool:
	var there := Vector3(to.x - from.x, 0, to.z - from.z)
	return there.length() < 0.05 or rad_to_deg(way.angle_to(there.normalized())) <= arc


## The whole question of a blow: at hand, in front and no wall between the two pairs of eyes.
static func strikes(space: PhysicsDirectSpaceState3D, from: Vector3, eye: Vector3, way: Vector3, to: Vector3, goal: Vector3, size: float, arm := C.REACH, arc := ARC) -> bool:
	return near(from, to, size, arm) and ahead(from, way, to, arc) and Landing.clear(space, eye, goal)


## Something loose on the floor, or a friend's hand: seen from where one stands.
static func loose(space: PhysicsDirectSpaceState3D, from: Vector3, eye: Vector3, at: Vector3) -> bool:
	return near(from, at, EASY) and Landing.clear(space, eye, at + Vector3(0, 0.3, 0))
