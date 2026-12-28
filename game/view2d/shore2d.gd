extends Sprite2D
## What lies over the map as ground2d.gd paints it and changes nothing of it: the edge of a floor over the water and the foam under it, the shade at the foot of a wall,
## the corners of the walls, and here and there a puddle, a crack, weed, footprints, bones. One still picture, the same for every player: all of it goes by the
## place alone. Whatever has no tile (docs/2d/ART.md) is not there.

const Art := preload("res://view2d/art2d.gd")

enum {WATER, SIDE, STONE, PLANKS, HIGH, STEPS, WALL, TIMBER, RAIL, OTHER} # what a pixel of the map is
const FLOORS := [STONE, PLANKS, HIGH, STEPS]

const CELL := 16 # pixels of a metre
const EDGES := {STONE: "stone_edge", WALL: "stone_edge", HIGH: "stone_edge", RAIL: "stone_edge", PLANKS: "planks_edge", TIMBER: "planks_edge"} # whatever stands at the edge has it too
const PALE := [HIGH, RAIL]
const EDGE_FROM := 4 # the row of an edge where the floor is over
const FOAM_FROM := 4 # and of the foam where the side is
const SHADE := 0.55 # how much of a shade is seen
const WALL_THICK := 8 # pixels
## What may lie in a cell of a metre that is all of one floor, and how much of it is seen: nobody is to take it for a thing.
const MARKS := {"puddle": [[STONE], 0.7], "crack": [[STONE, HIGH], 0.8], "seaweed": [[STONE, PLANKS], 0.75], "footprints": [[STONE, PLANKS], 0.45], "bones": [[STONE], 0.6]}
const RARE := 22 # one cell of so many has one

static var _done: Dictionary = {} # the map -> the picture: it is the same in every game

var _kinds: Image
var _ink: Callable
var _out: Image


## kinds: what every pixel is, one byte each. walls: the places of the walls, in pixels of it. corner: the pixel of the world in the corner. pale: how a colour
## looks at the height of the gallery. outlined: whether this pixel is an outline.
func _init(kinds: Image, walls: Array[Rect2i], corner: Vector2i, pale: Callable, outlined: Callable) -> void:
	name = "Shore"
	centered = false
	position = corner
	var key := kinds.get_data()
	if not _done.has(key):
		_done.clear()
		_kinds = kinds
		_ink = outlined
		_out = Image.create_empty(kinds.get_width(), kinds.get_height(), false, Image.FORMAT_RGBA8)
		_hems(key, corner, pale)
		_corners(walls)
		for y in range(posmod(-corner.y, CELL), _out.get_height() - CELL, CELL):
			for x in range(posmod(-corner.x, CELL), _out.get_width() - CELL, CELL):
				_mark(Vector2i(x, y), (Vector2i(x, y) + corner) / CELL)
		_done[key] = ImageTexture.create_from_image(_out)
		_kinds = null
		_out = null
	texture = _done[key]


static func _tile(tile: String) -> Image:
	return Art.pixels(Art.picture("tiles/" + tile)) if Art.picture("tiles/" + tile) != null else null


## Everything that goes along a border: found by looking at every pixel and the one below or beside it.
func _hems(kinds: PackedByteArray, corner: Vector2i, pale: Callable) -> void:
	var edges := {}
	for kind: int in EDGES:
		edges[kind] = _tile(EDGES[kind])
		if kind in PALE and edges[kind] != null:
			for x in CELL:
				for y in CELL:
					var color: Color = edges[kind].get_pixel(x, y)
					edges[kind].set_pixel(x, y, Color(pale.call(color), color.a))
	var foam := _tile("water_edge")
	var top := _tile("shade_top")
	var side := _tile("shade_side")
	var wide := _out.get_width()
	for y in _out.get_height() - 1:
		for x in wide - 1:
			var here := kinds[y * wide + x]
			var below := kinds[(y + 1) * wide + x]
			var beside := kinds[y * wide + x + 1]
			if here == below and here == beside:
				continue
			var across := posmod(x + corner.x, CELL)
			if below == SIDE and edges.get(here) != null:
				_drop(edges[here], across, EDGE_FROM, Vector2i(x, y + 1), [SIDE], 1.0)
			elif here == SIDE and below == WATER and foam != null:
				_drop(foam, across, FOAM_FROM, Vector2i(x, y + 1), [WATER], 1.0)
			elif here == WALL and below in FLOORS and top != null:
				_drop(top, across, 0, Vector2i(x, y + 1), FLOORS, SHADE)
			if here == WALL and beside in FLOORS and side != null:
				var row := posmod(y + corner.y, CELL)
				for i in mini(CELL, wide - x - 1):
					_dot(side.get_pixel(i, row), Vector2i(x + 1 + i, y), FLOORS, SHADE)


## A column of a tile from this row on, downwards from here, for as long as the map is one of these.
func _drop(tile: Image, column: int, from: int, at: Vector2i, on: Array, seen: float) -> void:
	for i in CELL - from:
		if at.y + i >= _out.get_height() or _kinds.get_pixel(at.x, at.y + i).r8 not in on:
			return
		_dot(tile.get_pixel(column, from + i), at + Vector2i(0, i), on, seen)


func _dot(color: Color, at: Vector2i, on: Array, seen: float) -> void:
	if color.a > 0.0 and _kinds.get_pixelv(at).r8 in on and _out.get_pixelv(at).a < seen:
		_out.set_pixelv(at, Color(color, seen))


## Where one wall ends and another goes on from it to the side: the tile has the one that goes to the left and down, the others are its reflections.
func _corners(walls: Array[Rect2i]) -> void:
	var tile := _tile("wall_corner")
	if tile == null:
		return
	var is_wall := func(at: Vector2i) -> bool: return Rect2i(Vector2i.ZERO, _kinds.get_size()).has_point(at) and _kinds.get_pixelv(at).r8 == WALL
	for wall in walls:
		for at: Vector2i in [wall.position, wall.end - Vector2i.ONE * WALL_THICK, Vector2i(wall.position.x, wall.end.y - WALL_THICK), Vector2i(wall.end.x - WALL_THICK, wall.position.y)]:
			var middle := at + Vector2i.ONE * (WALL_THICK / 2)
			var left: bool = is_wall.call(middle - Vector2i(WALL_THICK, 0))
			var up: bool = is_wall.call(middle - Vector2i(0, WALL_THICK))
			if left == is_wall.call(middle + Vector2i(WALL_THICK, 0)) or up == is_wall.call(middle + Vector2i(0, WALL_THICK)):
				continue
			for x in WALL_THICK:
				for y in WALL_THICK:
					if not _ink.call(at + Vector2i(x, y)):
						_dot(tile.get_pixel(WALL_THICK + x if left else CELL - 1 - x, WALL_THICK - 1 - y if up else y), at + Vector2i(x, y), [WALL], 1.0)


func _mark(at: Vector2i, cell: Vector2i) -> void:
	var lot := posmod(rand_from_seed(cell.x * 73856093 ^ cell.y * 19349663)[0], RARE * MARKS.size())
	if lot >= MARKS.size():
		return
	var what: String = MARKS.keys()[lot]
	var tile := _tile(what)
	var on: int = _kinds.get_pixelv(at).r8
	if tile == null or on not in MARKS[what][0]:
		return
	for x in CELL:
		for y in CELL:
			if _kinds.get_pixel(at.x + x, at.y + y).r8 != on:
				return
	for x in CELL:
		for y in CELL:
			_dot(tile.get_pixel(x, y), at + Vector2i(x, y), [on], MARKS[what][1])
