extends Node2D
## The lighthouse seen from above: water, planks, stone brighter the higher it lies, steps, walls, rails with their holes. Painted once,
## pixel by pixel, from core/blocks.gd, and from then on it is one still picture. For now plain fills: a tile of docs/2d/ART.md would
## come in place of _slabs() or _boards(). What moves or changes during a game (the wicket itself, cargo, mirrors) is not painted here.

const Map := preload("res://core/map.gd")
const Blocks := preload("res://core/blocks.gd")
const World := preload("res://view2d/world2d.gd")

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

var _corner := Vector2i(World.spot(Map.BOUNDS_MIN - Vector3.ONE * MARGIN)) # the pixel of the world in the corner of the picture
var _image: Image
var _solids := {} # [kind, pixels of the face] -> its rows


func _init() -> void:
	var size := Vector2i(World.spot(Map.BOUNDS_MAX + Vector3.ONE * MARGIN)) - _corner
	_image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	_paint()
	_solids.clear()
	var sea := Sprite2D.new()
	sea.texture = ImageTexture.create_from_image(_waves())
	sea.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sea.region_enabled = true
	sea.region_rect = Rect2(_corner - World.PICTURE, size + World.PICTURE * 2) # further than the camera sees from any place on the map
	sea.centered = false
	sea.position = sea.region_rect.position
	add_child(sea)
	var land := Sprite2D.new()
	land.name = "Land"
	land.texture = ImageTexture.create_from_image(_image)
	land.centered = false
	land.position = _corner
	add_child(land)
	_image = null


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
	var slabs := {0.0: _slabs(0.0), Map.GALLERY.y: _slabs(Map.GALLERY.y)}
	var boards := _boards()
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
		_fill(rows, SLOPE, DROP)
	for one: Array in floors + treads:
		_fill(one[0], SLOPE, DROP + int(one[1] + WALL_THICK * World.METRE))
	for ring: Array in TOWER:
		_fill(_rows(_circle(Map.GALLERY, ring[0])), ring[1])
	for one: Array in floors:
		_lay(one[0], one[2])
	for one: Array in treads:
		_bars(one[0][0], step(one[1]), one[0][0].size.x)
	_fill(broken, WARNING)
	_bars(_box(Blocks.DOOR)[0], PLANKS, 4) # the sill: the way through is there, open or not
	for key: Array in _solids:
		_raise(_solids[key], TOPS[key[0]], FACES[key[0]], key[1])


## What stands in the way is gathered first and raised together, or every joint of two walls would have an outline across it.
func _stand(kind: int, height: float, rows: Array[Rect2i]) -> void:
	var deep := rows[-1].end.y - rows[0].position.y
	var key := [kind, FACE if height > TALL and deep >= FACE * 2 else LOW_FACE]
	if not _solids.has(key):
		_solids[key] = [] as Array[Rect2i]
	_solids[key] += rows


## Light on top, a dark face to the south, an outline around: all of it within the place it really takes.
func _raise(rows: Array[Rect2i], top: Color, face: Color, tall: int) -> void:
	var place := rows[0]
	for row in rows:
		place = place.merge(row)
	var whole := Rect2i(Vector2i.ZERO, place.size)
	var shape := Image.create_empty(place.size.x, place.size.y, false, Image.FORMAT_RGBA8)
	for row in rows:
		shape.fill_rect(Rect2i(row.position - place.position, row.size), top)
	var painted: Image = shape.duplicate()
	var around := Image.create_empty(place.size.x, place.size.y, false, Image.FORMAT_RGBA8)
	for shift: Array in [[Vector2i(0, -1 - tall), face], [Vector2i(0, -1), INK], [Vector2i(0, 1), INK], [Vector2i(-1, 0), INK], [Vector2i(1, 0), INK]]:
		around.fill(shift[1]) # all but the same shape moved aside: what of the shape it covers is the border on that side
		for row in rows:
			around.fill_rect(Rect2i(row.position - place.position + shift[0], row.size), Color.TRANSPARENT)
		painted.blit_rect_mask(around, around, whole, Vector2i.ZERO)
	_image.blit_rect_mask(painted, shape, whole, place.position)


func _fill(rows: Array[Rect2i], color: Color, down := 0) -> void:
	for row in rows:
		_image.fill_rect(Rect2i(row.position, row.size + Vector2i(0, down)), color)


## A dark line down the left side of the place and again after every so many pixels.
func _bars(place: Rect2i, colors: Array, every: int) -> void:
	_image.fill_rect(place, colors[0])
	for x in range(place.position.x, place.end.x, every):
		_image.fill_rect(Rect2i(x, place.position.y, 1, place.size.y), colors[1])


## Covers the rows with a tile that starts at a whole metre of the world, so the pattern goes on from floor to floor.
func _lay(rows: Array[Rect2i], tile: Image) -> void:
	var size := tile.get_size()
	for row in rows:
		var at := row.position
		while at.y < row.end.y:
			var from := Vector2i(posmod(at.x + _corner.x, size.x), posmod(at.y + _corner.y, size.y))
			var part := (size - from).min(row.end - at)
			_image.blit_rect(tile, Rect2i(from, part), at)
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
