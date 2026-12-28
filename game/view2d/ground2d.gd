extends Node2D
## The lighthouse seen from above: water, planks, stone brighter the higher it lies, steps, walls, rails with their holes. Painted once,
## pixel by pixel, from core/blocks.gd, and from then on it is one still picture. With the tiles of docs/2d/ART.md where there are any, else with
## plain fills. What moves or changes during a game (the wicket itself, cargo, mirrors) is not painted here, see props2d.gd.

const Map := preload("res://core/map.gd")
const Blocks := preload("res://core/blocks.gd")
const Art := preload("res://view2d/art2d.gd")
const World := preload("res://view2d/world2d.gd")
const Shore := preload("res://view2d/shore2d.gd")
const SEA := preload("res://view2d/sea2d.gdshader")

const INK := Color("14121c") # the outline of whatever stands in the way
const SLOPE := Color("26242e") # the side of the rock and of the piles, going down to the water
const LOW := [Color("5b6070"), Color("4b4f5e")] # stone at the height of the yard and the joints in it
const HIGH := [Color("9a9fab"), Color("858a97")] # at the height of the gallery
const PLANKS := [Color("855c38"), Color("6a4629")]
const WARNING := Color("e8823a") # the edge with no rail
const WATER := [Color("16324f"), Color("234a70")] # and the waves on it
const RAIL := -1 # next to the kinds of core/blocks.gd
const TOPS := {Blocks.WALL: Color("d3d7df"), Blocks.TIMBER: Color("c89a60"), RAIL: Color("e8c08a")}
const FACES := {Blocks.WALL: Color("3a3a4a"), Blocks.TIMBER: Color("4a2c22"), RAIL: Color("4a2c22")}
const TOWER := [[Map.GALLERY_INNER, INK], [Map.TOWER_FOOT, SLOPE], [Map.TOWER_TOP, Color("3a3a4a")], [2.0, Color("b98a54")], [1.4, Color("f0c850")]] # from the rail inwards: the drop, the wall going up, the lamp

const MARGIN := 2.0 # metres of the picture around the walkable part: for the walls and the rock under them
const TALL := 1.3 # a wall higher than this shows more of its face
const FACE := 4 # pixels of it
const LOW_FACE := 1
const DROP := 4 # pixels of the rock seen under a wall, and one more for every metre of height
const WALL_THICK := 0.5
const EDGE := 0.15 # metres of the warning

const SIDE := 16 # pixels of a tile
const PALER := [Color("c3c7cf"), 0.3] # what a tile goes over to at the height of the gallery, and how far: the higher the brighter
const FACE_FROM := 6 # the row of the tile "ledge" where its side begins

var land: Image

var _plain := false # as if there were no tiles
var _corner := Vector2i(World.spot(Map.BOUNDS_MIN - Vector3.ONE * MARGIN)) # the pixel of the world in the corner of the picture
var _image: Image
var _kinds: Image # what every pixel of it is, in the words of shore2d.gd
var _walls: Array[Rect2i] = []
var _solids := {} # [kind, pixels of the face] -> its rows


func _init(plain := false) -> void:
	_plain = plain
	var size := Vector2i(World.spot(Map.BOUNDS_MAX + Vector3.ONE * MARGIN)) - _corner
	_image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	_kinds = Image.create_empty(size.x, size.y, false, Image.FORMAT_L8)
	_paint()
	_solids.clear()
	var sea := Sprite2D.new()
	sea.texture = ImageTexture.create_from_image(_waves())
	sea.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sea.region_enabled = true
	sea.region_rect = Rect2(_corner - World.PICTURE, size + World.PICTURE * 2) # further than the camera sees from any place on the map
	sea.centered = false
	sea.position = sea.region_rect.position
	var water := Art.picture("tiles/water") if not _plain else null
	if water != null:
		sea.texture = water
		sea.material = ShaderMaterial.new()
		sea.material.shader = SEA
	add_child(sea)
	var picture := Sprite2D.new()
	picture.name = "Land"
	picture.texture = ImageTexture.create_from_image(_image)
	picture.centered = false
	picture.position = _corner
	add_child(picture)
	land = _image
	_image = null
	if not _plain and Art.picture("tiles/stone_edge") != null:
		add_child(Shore.new(_kinds, _walls, _corner, func(color: Color) -> Color: return paler(color, Map.GALLERY.y), func(at: Vector2i) -> bool: return land.get_pixelv(at).is_equal_approx(INK)))
	_kinds = null


## The pixel of the world in the corner of land.
func corner() -> Vector2i:
	return _corner


## Stone and the joints in it at this height.
static func stone(height: float) -> Array:
	var k := height / Map.GALLERY.y
	return [LOW[0].lerp(HIGH[0], k), LOW[1].lerp(HIGH[1], k)]


## A tread at this height and the drop to the one below it.
static func step(height: float) -> Array:
	var colors := stone(height)
	return [colors[0], colors[1].darkened(0.3)]


func _paint() -> void:
	var floors: Array = [] # [rows, height, tile]
	var treads: Array = [] # [rows, height]
	var slabs := {0.0: _tiles("stone", 0.0, _slabs(0.0)), Map.GALLERY.y: _tiles("stone_high", Map.GALLERY.y, _slabs(Map.GALLERY.y))}
	var boards := _tiles("planks", 0.0, _boards())
	var side := _sides("ledge", FACE_FROM)
	for b: Array in Blocks.ALL:
		match b[6]:
			Blocks.STONE:
				floors.append([_box(b), b[5], slabs[b[5]]])
			Blocks.PLANKS:
				floors.append([_box(b), b[5], boards])
			Blocks.STEPS:
				for i in Blocks.TREADS:
					var height := lerpf(b[4], b[5], (i + 0.5) / Blocks.TREADS)
					var tread := _box([lerpf(b[0], b[1], float(i) / Blocks.TREADS), lerpf(b[0], b[1], (i + 1.0) / Blocks.TREADS), b[2], b[3]])
					treads.append([tread, height])
			_:
				_stand(b[6], b[5] - b[4], _box(b))
				if b[6] == Blocks.WALL:
					_walls += _box(b)
	var broken: Array[Rect2i] = []
	for i in Blocks.PIECES:
		var deck := Blocks.deck(i)
		floors.append([_rows(deck), Map.GALLERY.y, slabs[Map.GALLERY.y]])
		for rail: Dictionary in Blocks.rails(i):
			if rail["broken"]:
				var k := EDGE / (Map.GALLERY_OUTER - Map.GALLERY_INNER)
				broken += _rows([deck[1].lerp(deck[0], k), deck[1], deck[2], deck[2].lerp(deck[3], k)])
			else:
				_stand(RAIL, Blocks.RAIL_HEIGHT, _rows(_rail(rail)))
	for degrees: float in Map.COLUMN_ANGLES:
		_stand(Blocks.WALL, Map.COLUMN_HEIGHT, _rows(_circle(Map.ring_point(degrees), Map.COLUMN_RADIUS)))

	for rows: Array in _solids.values():
		_lay(_down(rows, DROP), side)
	for one: Array in floors + treads:
		_lay(_down(one[0], DROP + int(one[1] + WALL_THICK * World.METRE)), side)
	_note(_image, Shore.SIDE)
	for ring: Array in TOWER:
		var rows := _rows(_circle(Map.GALLERY, ring[0]))
		if ring[1] == SLOPE:
			_lay(rows, _sides("tower", 0))
		else:
			_fill(rows, ring[1])
		_mark(rows, Shore.OTHER)
	for one: Array in floors:
		_lay(one[0], one[2])
		_mark(one[0], Shore.PLANKS if one[2] == boards else Shore.STONE if one[1] == 0.0 else Shore.HIGH)
	for one: Array in treads:
		_mark(one[0], Shore.STEPS)
		var tread := _tiles("stairs", one[1], null)
		if tread.is_empty():
			_bars(one[0][0], step(one[1]), one[0][0].size.x)
		else:
			tread[0].rotate_90(CLOCKWISE) # it climbs to the east
			_lay(one[0], tread)
	_fill(broken, WARNING)
	_mark(broken, Shore.RAIL)
	_mark(_box(Blocks.DOOR), Shore.OTHER)
	_bars(_box(Blocks.DOOR)[0], PLANKS, 4) # the sill: the way through is there, open or not
	for key: Array in _solids:
		_raise(_solids[key], key[0], key[1])
		_mark(_solids[key], {Blocks.WALL: Shore.WALL, Blocks.TIMBER: Shore.TIMBER}.get(key[0], Shore.RAIL))


func _mark(rows: Array, kind: int) -> void:
	for row: Rect2i in rows:
		_kinds.fill_rect(row, Color8(kind, kind, kind))


## Whatever is painted by now is of this kind.
func _note(painted: Image, kind: int) -> void:
	var one := Image.create_empty(_kinds.get_width(), _kinds.get_height(), false, Image.FORMAT_L8)
	one.fill(Color8(kind, kind, kind))
	_kinds.blit_rect_mask(one, painted, Rect2i(Vector2i.ZERO, one.get_size()), Vector2i.ZERO)


## What stands in the way is gathered first and raised together, or every joint of two walls would have an outline across it.
func _stand(kind: int, height: float, rows: Array[Rect2i]) -> void:
	var deep := rows[-1].end.y - rows[0].position.y
	var key := [kind, FACE if height > TALL and deep >= FACE * 2 else LOW_FACE]
	if not _solids.has(key):
		_solids[key] = [] as Array[Rect2i]
	_solids[key] += rows


## Light on top, a dark face to the south, an outline around: all of it within the place it really takes.
func _raise(rows: Array[Rect2i], kind: int, tall: int) -> void:
	var place := rows[0]
	for row in rows:
		place = place.merge(row)
	var whole := Rect2i(Vector2i.ZERO, place.size)
	var shape := Image.create_empty(place.size.x, place.size.y, false, Image.FORMAT_RGBA8)
	for row in rows:
		shape.fill_rect(Rect2i(row.position - place.position, row.size), TOPS[kind])
	var painted: Image = shape.duplicate()
	var sides: Image = null
	if kind == Blocks.WALL and not _plain and Art.picture("tiles/wall_top") != null:
		_lay(rows, Art.tiles("wall_top"), painted, place.position)
		sides = Image.create_empty(place.size.x, place.size.y, false, Image.FORMAT_RGBA8)
		_lay(rows, _tiles("wall_side", 0.0, _tile(SIDE, SIDE, [FACES[kind]], [])), sides, place.position)
	var around := Image.create_empty(place.size.x, place.size.y, false, Image.FORMAT_RGBA8)
	for shift: Array in [[Vector2i(0, -1 - tall), FACES[kind]], [Vector2i(0, -1), INK], [Vector2i(0, 1), INK], [Vector2i(-1, 0), INK], [Vector2i(1, 0), INK]]:
		around.fill(shift[1]) # all but the same shape moved aside: what of the shape it covers is the border on that side
		for row in rows:
			around.fill_rect(Rect2i(row.position - place.position + shift[0], row.size), Color.TRANSPARENT)
		painted.blit_rect_mask(sides if sides != null and shift[1] == FACES[kind] else around, around, whole, Vector2i.ZERO)
	_image.blit_rect_mask(painted, shape, whole, place.position)


func _fill(rows: Array[Rect2i], color: Color) -> void:
	for row in rows:
		_image.fill_rect(row, color)


## The same rows and so many pixels under each.
static func _down(rows: Array, pixels: int) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for row: Rect2i in rows:
		out.append(Rect2i(row.position, row.size + Vector2i(0, pixels)))
	return out


## The variants of this tile for a floor of this height, or the plain one there is without them.
func _tiles(name: String, height: float, otherwise: Image) -> Array[Image]:
	var out: Array[Image] = []
	if not _plain:
		out = Art.tiles(name)
	for tile in out:
		for x in tile.get_width():
			for y in tile.get_height():
				tile.set_pixel(x, y, paler(tile.get_pixel(x, y), height))
	if out.is_empty() and otherwise != null:
		out.append(otherwise)
	return out


static func paler(color: Color, height: float) -> Color:
	return Color.from_rgba8(color.r8, color.g8, color.b8).lerp(PALER[0], PALER[1] * height / Map.GALLERY.y)


## What goes down to the water: the lower part of a tile, without the edge on top of it.
func _sides(name: String, from: int) -> Array[Image]:
	var out := _tiles(name, 0.0, _tile(SIDE, SIDE, [SLOPE], []))
	for i in out.size():
		out[i] = out[i].get_region(Rect2i(0, from if out[i].get_height() > from else 0, SIDE, SIDE - from))
	return out


## Which of so many variants lies in this cell: a tile twice as often as each of the others, and the same for every player, for it goes by the place alone.
static func variant(cell: Vector2i, many: int) -> int:
	return maxi(0, posmod((cell.x * 73856093) ^ (cell.y * 19349663) ^ ((cell.x + cell.y) * 83492791 >> 7), many + 1) - 1)


## A dark line down the left side of the place and again after every so many pixels.
func _bars(place: Rect2i, colors: Array, every: int) -> void:
	_image.fill_rect(place, colors[0])
	for x in range(place.position.x, place.end.x, every):
		_image.fill_rect(Rect2i(x, place.position.y, 1, place.size.y), colors[1])


## Covers the rows with tiles that start at a whole metre of the world, so the pattern goes on from floor to floor. All of them are of one size.
## into: another picture instead of the whole one, whose corner is at this pixel of it.
func _lay(rows: Array[Rect2i], tiles: Array[Image], into := _image, corner_at := Vector2i.ZERO) -> void:
	var size := tiles[0].get_size()
	for row in rows:
		var at := row.position
		while at.y < row.end.y:
			var from := Vector2i(posmod(at.x + _corner.x, size.x), posmod(at.y + _corner.y, size.y))
			var part := (size - from).min(row.end - at)
			into.blit_rect(tiles[variant((at + _corner - from) / size, tiles.size())], Rect2i(from, part), at - corner_at)
			at.x += part.x
			if at.x >= row.end.x:
				at = Vector2i(row.position.x, at.y + part.y)


static func _tile(width: int, height: int, colors: Array, marks: Array) -> Image:
	var tile := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	tile.fill(colors[0])
	for mark: Rect2i in marks:
		tile.fill_rect(mark, colors[1])
	return tile


## Slabs of a metre, every other row moved by half.
static func _slabs(height: float) -> Image:
	return _tile(16, 32, stone(height), [Rect2i(0, 0, 16, 1), Rect2i(0, 0, 1, 16), Rect2i(0, 16, 16, 1), Rect2i(8, 16, 1, 16)])


static func _boards() -> Image:
	return _tile(64, 16, PLANKS, [Rect2i(0, 0, 64, 1), Rect2i(0, 8, 64, 1), Rect2i(20, 0, 1, 8), Rect2i(52, 8, 1, 8)])


static func _waves() -> Image:
	return _tile(64, 48, WATER, [Rect2i(6, 5, 7, 1), Rect2i(38, 13, 9, 1), Rect2i(20, 24, 6, 1), Rect2i(52, 32, 8, 1), Rect2i(9, 41, 9, 1)])


static func _circle(at: Vector3, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 64:
		out.append(Vector2(at.x, at.z) + Vector2.from_angle(TAU * i / 64) * radius)
	return out


static func _rail(rail: Dictionary) -> PackedVector2Array:
	var along: Vector2 = Vector2.from_angle(PI / 2 - rail["turn"]) * rail["half"]
	var across: Vector2 = Vector2.from_angle(-rail["turn"]) * Blocks.RAIL_HALF
	var at := Vector2(rail["at"].x, rail["at"].z)
	return [at - along - across, at + along - across, at + along + across, at - along + across]


func _box(b: Array) -> Array[Rect2i]:
	var from := Vector2i((Vector2(b[0], b[2]) * World.METRE).round()) - _corner
	return [Rect2i(from, Vector2i((Vector2(b[1], b[3]) * World.METRE).round()) - _corner - from)]


## A convex shape on the ground, in metres, as rows of pixels: those whose middle is inside.
func _rows(corners: PackedVector2Array) -> Array[Rect2i]:
	var points: Array[Vector2] = []
	for corner in corners:
		points.append(World.spot(Vector3(corner.x, 0, corner.y)) - Vector2(_corner) - Vector2(0.5, 0.5))
	var first := INF
	var last := -INF
	for point in points:
		first = minf(first, point.y)
		last = maxf(last, point.y)
	var out: Array[Rect2i] = []
	for y in range(ceili(first), floori(last) + 1):
		var from := INF
		var to := -INF
		for i in points.size():
			var a := points[i]
			var b := points[(i + 1) % points.size()]
			if (a.y <= y) == (b.y <= y) and a.y != y:
				continue
			var x := a.x if a.y == b.y else lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
			from = minf(from, x)
			to = maxf(to, x)
		if floori(to) >= ceili(from):
			out.append(Rect2i(ceili(from), y, floori(to) - ceili(from) + 1, 1))
	return out
