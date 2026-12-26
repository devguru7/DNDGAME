extends RefCounted
## Where things are. Floors never overlap, so the height of the ground is a function
## of x and z: the server and the predicting client compute it identically.

# Courtyard 24 x 18 m around the origin (the first battle). Pier to the west.
const PIER_WEST := -26.0
const PIER_HALF := 4.0
const GATE_HALF := 2.5 # opening in the west wall
# Wide stairs leave the courtyard through the east wall and climb to the gallery.
const STAIRS_FROM := 12.0
const STAIRS_TO := 18.0
const STAIRS_HALF := 2.25
# Side route: a wicket in the north wall, then a corridor with a long ramp.
const WICKET_X := 5.5
const WICKET_HALF := 1.0
const WICKET_BACK := Vector3(5.5, 1.0, -9.75) # the bolt on the inner side needs no key
const HATCH_HALF := 0.35 # the cat's hole at the foot of the wicket
const HATCH_TOP := 0.5
const CORRIDOR_NEAR := -10.5
const CORRIDOR_FAR := -13.5
const CORRIDOR_WEST := 4.0
const RAMP_FROM := 10.0
const RAMP_TO := 22.0
# Ring gallery around the lighthouse tower.
const GALLERY := Vector3(31.0, 4.0, 0.0)
const GALLERY_INNER := 8.5
const GALLERY_OUTER := 13.0
const GALLERY_MIDDLE := 10.75
const TOWER_FOOT := 6.5 # its radius below and above; between it and the gallery there is a drop
const TOWER_TOP := 5.0
const COLUMN_ANGLES := [45.0, 135.0, 225.0, 315.0]
const COLUMN_RADIUS := 0.5
const COLUMN_HEIGHT := 3.0
# Outer rail sections (of 48) that are broken: whoever steps or is pushed there falls.
const RAIL_GAPS := [16, 17, 40, 41]
const SAFE_DEGREES := 180.0 # a fallen creature climbs back up by the stairs

const BOUNDS_MIN := Vector3(-26, 0, -14)
const BOUNDS_MAX := Vector3(44, 8, 13)

const MECHANIC := Vector3(-17.0, 0.0, -2.8)
const PIER_SPAWN := Vector3(-23.0, 0.0, 0.0)
const YARD_LINE := -11.0 # crossing it from the pier enters the courtyard
const BRACES := {
	"wicket": {"point": Vector3(5.5, 1.0, -8.75), "name": "скоба калитки"},
	"mirror_south": {"point": Vector3(31.0, 5.0, 11.6), "name": "скоба южного зеркала"},
	"mirror_north": {"point": Vector3(31.0, 5.0, -11.6), "name": "скоба северного зеркала"},
}
const MIRRORS := {
	"mirror_south": {"handle": Vector3(31.0, 4.0, 11.6), "name": "южное зеркало"},
	"mirror_north": {"handle": Vector3(31.0, 4.0, -11.6), "name": "северное зеркало"},
}
const KEEPER_SPAWN := Vector3(41.75, 4.0, 0.0)
const REINFORCEMENT := Vector3(35.5, 4.0, 9.7)
const LOOKOUT_SPAWN := Vector3(8.0, 0.0, -6.0)
const YARD_POSTS := [Vector3(8, 0, -6), Vector3(9, 0, 6), Vector3(0, 0, -7.5), Vector3(10, 0, 0),
	Vector3(-1, 0, 7), Vector3(3, 0, -7), Vector3(-8, 0, 6)]


static func ring_point(degrees: float, radius: float = GALLERY_MIDDLE) -> Vector3:
	var angle := deg_to_rad(degrees)
	return Vector3(GALLERY.x + cos(angle) * radius, GALLERY.y, GALLERY.z + sin(angle) * radius)


## Where the game master may bring in reinforcements.
static func spawn_places() -> Array:
	return [["Двор, восток", Vector3(9, 0, 2)], ["Двор, север", Vector3(2, 0, -7)], ["Двор, юг", Vector3(0, 0, 7)],
		["Причал", Vector3(-20, 0, 1.5)], ["Галерея, юг", ring_point(105.0)], ["Галерея, север", ring_point(240.0)],
		["Галерея, восток", ring_point(10.0)]]


static func posts(on_gallery: bool) -> Array:
	if not on_gallery:
		return YARD_POSTS
	var out: Array = []
	for i in 12:
		out.append(ring_point(i * 30.0 + 15.0, 11.6))
	return out


static func ramp_height(x: float, from: float, to: float) -> float:
	return clampf((x - from) / (to - from), 0.0, 1.0) * GALLERY.y


static func height_at(x: float, z: float) -> float:
	if x > STAIRS_FROM and x <= STAIRS_TO + 0.5 and absf(z) <= STAIRS_HALF:
		return ramp_height(x, STAIRS_FROM, STAIRS_TO)
	if x > 17.5 and Vector2(x - GALLERY.x, z - GALLERY.z).length() <= GALLERY_OUTER + 0.1:
		return GALLERY.y
	if z < -9.75 and x > CORRIDOR_WEST and x <= 28.5: # past the ramp there is only the drop
		return ramp_height(x, RAMP_FROM, RAMP_TO)
	return 0.0


## Everything but the planks of the pier is laid in stone.
static func stone(x: float, z: float) -> bool:
	return x > -12.5 and walkable(x, z)


## True where a body may legitimately stand. Used to catch holes in the walls.
static func walkable(x: float, z: float) -> bool:
	if absf(x) <= 12.0 and absf(z) <= 9.0:
		return true
	if x >= PIER_WEST and x <= -12.0 and absf(z) <= PIER_HALF:
		return true
	if x >= -12.5 and x <= -11.5 and absf(z) <= GATE_HALF:
		return true
	if x >= STAIRS_FROM - 0.5 and x <= STAIRS_TO + 0.6 and absf(z) <= STAIRS_HALF:
		return true
	var from_tower := Vector2(x - GALLERY.x, z - GALLERY.z).length()
	if from_tower >= GALLERY_INNER and from_tower <= GALLERY_OUTER + 0.1:
		return true
	if x >= CORRIDOR_WEST and x <= 28.1 and z <= CORRIDOR_NEAR + 0.1 and z >= CORRIDOR_FAR:
		return true
	return absf(x - WICKET_X) <= WICKET_HALF and z < -8.5 and z > CORRIDOR_NEAR - 0.1
