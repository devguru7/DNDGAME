extends RefCounted
## What the lighthouse is built of: every floor, wall, step and rail, once. The arena (sim/arena.gd) makes bodies of it and the flat
## picture (view2d/ground2d.gd) paints it, so a wall is seen exactly where it stops a body.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")

## The first three are walked on, the other two stand in the way. A flight of STEPS climbs from the first height of its row to the second.
enum {STONE, PLANKS, STEPS, WALL, TIMBER}

const HX := C.ARENA_HALF_X
const HZ := C.ARENA_HALF_Z
const WALL_TOP := 5.4 # side walls of the stairs and the ramp
const TREADS := 12 # in every flight

## From x, to x, from z, to z, bottom, top, what it is.
const ALL := [
	# The yard. North wall with the wicket, south wall low, west wall with the gate, east wall with the stairs.
	[-HX, HX, -HZ, HZ, -1.0, 0.0, STONE],
	[-HX - 0.5, Map.WICKET_X - Map.WICKET_HALF, -HZ - 0.5, -HZ, 0.0, 2.4, WALL],
	[Map.WICKET_X + Map.WICKET_HALF, HX + 0.5, -HZ - 0.5, -HZ, 0.0, 2.4, WALL],
	[-HX - 0.5, HX + 0.5, HZ, HZ + 0.5, 0.0, 0.9, WALL],
	[-HX - 0.5, -HX, -HZ, -Map.GATE_HALF, 0.0, 2.4, WALL],
	[HX, HX + 0.5, -HZ, -Map.STAIRS_HALF, 0.0, 2.4, WALL],
	[-HX - 0.5, -HX, Map.GATE_HALF, HZ, 0.0, 2.4, WALL],
	[HX, HX + 0.5, Map.STAIRS_HALF, HZ, 0.0, 2.4, WALL],
	# The crate to hide behind and the winch post behind the weak rope.
	[C.CRATE_CENTER.x - C.CRATE_SIZE.x / 2, C.CRATE_CENTER.x + C.CRATE_SIZE.x / 2, C.CRATE_CENTER.z - C.CRATE_SIZE.z / 2, C.CRATE_CENTER.z + C.CRATE_SIZE.z / 2, 0.0, C.CRATE_SIZE.y, TIMBER],
	[C.ROPE_POINT.x - 0.2, C.ROPE_POINT.x + 0.2, C.ROPE_POINT.z - 1.0, C.ROPE_POINT.z - 0.6, 0.0, C.CARGO_HEIGHT + 1.2, TIMBER],
	# The pier and its fence.
	[Map.PIER_WEST, -HX, -Map.PIER_HALF, Map.PIER_HALF, -0.5, 0.0, PLANKS],
	[Map.PIER_WEST - 0.5, -HX - 0.5, -Map.PIER_HALF - 0.5, -Map.PIER_HALF, 0.0, 1.0, TIMBER],
	[Map.PIER_WEST - 0.5, -HX - 0.5, Map.PIER_HALF, Map.PIER_HALF + 0.5, 0.0, 1.0, TIMBER],
	[Map.PIER_WEST - 0.5, Map.PIER_WEST, -Map.PIER_HALF, Map.PIER_HALF, 0.0, 1.0, TIMBER],
	# The stairs to the gallery, their landing and side walls.
	[Map.STAIRS_FROM, Map.STAIRS_TO, -Map.STAIRS_HALF, Map.STAIRS_HALF, 0.0, Map.GALLERY.y, STEPS],
	[Map.STAIRS_TO, Map.STAIRS_TO + 0.6, -Map.STAIRS_HALF, Map.STAIRS_HALF, 3.4, Map.GALLERY.y, STONE],
	[Map.STAIRS_FROM + 0.5, Map.STAIRS_TO + 0.6, -Map.STAIRS_HALF - 0.5, -Map.STAIRS_HALF, 0.0, WALL_TOP, WALL],
	[Map.STAIRS_FROM + 0.5, Map.STAIRS_TO + 0.6, Map.STAIRS_HALF, Map.STAIRS_HALF + 0.5, 0.0, WALL_TOP, WALL],
	# The passage from the wicket.
	[Map.WICKET_X - Map.WICKET_HALF, Map.WICKET_X + Map.WICKET_HALF, Map.CORRIDOR_NEAR, -HZ, -0.5, 0.0, STONE],
	[Map.WICKET_X - Map.WICKET_HALF - 0.5, Map.WICKET_X - Map.WICKET_HALF, Map.CORRIDOR_NEAR, -HZ - 0.5, 0.0, 2.4, WALL],
	[Map.WICKET_X + Map.WICKET_HALF, Map.WICKET_X + Map.WICKET_HALF + 0.5, Map.CORRIDOR_NEAR, -HZ - 0.5, 0.0, 2.4, WALL],
	# The corridor: level, the long ramp, level again; then its walls.
	[Map.CORRIDOR_WEST, Map.RAMP_FROM, Map.CORRIDOR_FAR, Map.CORRIDOR_NEAR, -0.5, 0.0, STONE],
	[Map.RAMP_FROM, Map.RAMP_TO, Map.CORRIDOR_FAR, Map.CORRIDOR_NEAR, 0.0, Map.GALLERY.y, STEPS],
	[Map.RAMP_TO, 28.0, Map.CORRIDOR_FAR, Map.CORRIDOR_NEAR, 3.4, Map.GALLERY.y, STONE],
	[Map.CORRIDOR_WEST - 0.5, Map.WICKET_X - Map.WICKET_HALF, Map.CORRIDOR_NEAR, Map.CORRIDOR_NEAR + 0.5, 0.0, 2.4, WALL],
	[Map.WICKET_X + Map.WICKET_HALF, 23.2, Map.CORRIDOR_NEAR, Map.CORRIDOR_NEAR + 0.5, 0.0, WALL_TOP, WALL],
	[Map.CORRIDOR_WEST - 0.5, 28.5, Map.CORRIDOR_FAR - 0.5, Map.CORRIDOR_FAR, 0.0, WALL_TOP, WALL],
	[Map.CORRIDOR_WEST - 0.5, Map.CORRIDOR_WEST, Map.CORRIDOR_FAR, Map.CORRIDOR_NEAR, 0.0, 2.4, WALL],
	[28.0, 28.5, Map.CORRIDOR_FAR, -12.3, 3.4, WALL_TOP, WALL],
]

const DOOR := [Map.WICKET_X - Map.WICKET_HALF, Map.WICKET_X + Map.WICKET_HALF, -HZ - 0.4, -HZ - 0.1, 0.0, 2.2] # of the wicket: may stand open

# The gallery is a ring of straight pieces, each with a rail on both sides.
const PIECES := 48
const RAIL_HALF := 0.15 # of its thickness
const RAIL_HEIGHT := 1.2


## The corners of one piece of the gallery floor.
static func deck(i: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: Array in [[i, Map.GALLERY_INNER], [i, Map.GALLERY_OUTER], [i + 1, Map.GALLERY_OUTER], [i + 1, Map.GALLERY_INNER]]:
		out.append(Vector2(Map.GALLERY.x + cos(TAU * corner[0] / PIECES) * corner[1], Map.GALLERY.z + sin(TAU * corner[0] / PIECES) * corner[1]))
	return out


## The rails of one piece: the foot of the middle, which way it is turned, half its length. A broken one lets a body through, to fall.
## There is none where the stairs and the corridor come in.
static func rails(i: int) -> Array:
	var out: Array = []
	var middle := TAU * (i + 0.5) / PIECES
	for radius: float in [Map.GALLERY_INNER - RAIL_HALF, Map.GALLERY_OUTER + RAIL_HALF]:
		var at := Map.ring_point(rad_to_deg(middle), radius)
		var outer := radius > Map.GALLERY_INNER
		var at_stairs := at.x < 19.5 and absf(at.z) < Map.STAIRS_HALF
		var at_ramp := at.x < 28.2 and at.z < Map.CORRIDOR_NEAR + 0.4
		if outer and (at_stairs or at_ramp):
			continue
		out.append({"at": at, "turn": -middle, "half": TAU * radius / PIECES / 2 + 0.05, "broken": outer and i in Map.RAIL_GAPS})
	return out
