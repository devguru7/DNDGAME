extends Node2D
## How a body looks in the flat picture: a disc in the colour of the class with its letter, a square one with a red ring for a foe; a
## wedge where it looks, its shadow on the floor and its hit points over it. A picture named as docs/2d/ART.md says takes the place
## of the disc. It only looks at its body (actor2d.gd) once everybody has moved, and draws anew only when something has changed.

const Body := preload("res://view/body.gd")
const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Art := preload("res://view2d/art2d.gd")
const World := preload("res://view2d/world2d.gd")
const Gesture := preload("res://view2d/gesture2d.gd")
const Motion := preload("res://view2d/motion2d.gd")
const Struck := preload("res://view2d/struck2d.gd")
const WHITE := preload("res://view2d/white2d.gdshader")

const INK := Color("14121c")
const PALE := Color("f0ece0")
const OWN := Color("f0c850") # the ring of the player's own hero
const FOE := Color("c4463e")
const FRIEND := Color("5ac878")
const DEAD := Color("5b6070")
## The letters and the colour of every kind. Two letters where one would be said of several.
const LOOKS := {"fighter": ["ВО", Color("c4463e")], "wizard": ["ВЛ", Color("2c5f8a")], "rogue": ["ПЛ", Color("5a2f7a")],
	"priest": ["Ж", Color("f0ece0")], "barbarian": ["ВА", Color("e8823a")], "bard": ["Б", Color("b98a54")], "druid": ["Д", Color("2f5d3a")],
	"monk": ["М", Color("f0c850")], "paladin": ["ПА", Color("aadceb")], "ranger": ["С", Color("5ac878")], "sorcerer": ["Ч", Color("d278dc")],
	"warlock": ["К", Color("3a3a4a")],
	"guard": ["С", Color("5b6070")], "lookout": ["Д", Color("855c38")], "keeper": ["СМ", Color("16324f")],
	"hound": ["П", Color("855c38")], "familiar": ["Ф", Color("8a8f9c")], "steed": ["Л", Color("f4d7b0")], "zombie": ["З", Color("2f5d3a")],
	"skeleton": ["С", Color("c3c7cf")], "mechanic": ["М", Color("855c38")]}
const GLYPHS := { # five by seven pixels: letters of a font are not legible at this size
	"А": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"Б": ["#####", "#....", "#....", "####.", "#...#", "#...#", "####."],
	"В": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
	"Д": [".###.", ".#.#.", ".#.#.", ".#.#.", ".#.#.", "#####", "#...#"],
	"Ж": ["#.#.#", "#.#.#", "#.#.#", ".###.", "#.#.#", "#.#.#", "#.#.#"],
	"З": [".###.", "#...#", "....#", "..##.", "....#", "#...#", ".###."],
	"К": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
	"Л": ["..###", ".#..#", ".#..#", ".#..#", ".#..#", "#...#", "#...#"],
	"М": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
	"О": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"П": ["#####", "#...#", "#...#", "#...#", "#...#", "#...#", "#...#"],
	"С": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
	"Ф": [".###.", "#.#.#", "#.#.#", "#.#.#", ".###.", "..#..", "..#.."],
	"Ч": ["#...#", "#...#", "#...#", ".####", "....#", "....#", "....#"],
}
const LETTER := 6 # pixels from one letter to the next

const SIZE := 20.0 # pixels of the disc in one metre of the body: a quarter more than the floor takes, or the letters have no room
const LEAST := 5.0
const RING := 2.0 # pixels from the disc to the ring around it
const NOSE := 7.0 # pixels the wedge goes out
const RAISE := 8.0 # pixels up for a metre above the floor: seen from above it is less than a metre aside
const SEAT := 6.0 # and so many more up on the back of a steed that has a picture: it is higher in it than for the rules
const ALLY := 0.45 # how much is seen of the ring under a friend
const FAINT := 0.65 # of whoever hides, as in 3D
const BAR := Vector2(16, 2) # pixels of the hit points
const STEP := 0.18 # seconds of a frame of the walk
const HAND := 5.0 # pixels from the middle to the handle of a weapon
const CHEST := 0.45 # of the height of a picture from the feet to the middle of whoever stands in it: that is what one points at
const TALL := 32 # pixels of the picture of a hero
const LIES := 6.0 # pixels whoever has fallen lies lower than he stood
const STRING := 12.0 # pixels from the grip of a bow back to the middle of the trail of its shot
const MIDDLE := Vector2(0.5, 0.5) # of the pixel the body stands at: everything is drawn around it

static var _white: ShaderMaterial # one for all

var body: Node3D # actor2d.gd
var art: Texture2D
var top := 0.0 # pixels from the spot up to where the name begins

var gesture := Gesture.new()
var struck := Struck.new() # it is drawn aside of its place for a moment: nothing below goes by that
var motion: Motion
var _name := "" # of its standing picture
var _tall := 0 # pixels of it from the feet up: a beast does not fill its picture
var _beast := false
var _weapon: Texture2D
var _was: Array = [] # what is drawn now
var _left := false # a picture looks right by itself
var _sunk := 1.0 # whoever falls off the edge grows small
var _walked := 0.0
var _shade := Node2D.new()
var _gaze := Node2D.new()
var _shape := Node2D.new()
var _blade := Sprite2D.new()
var _trail := Sprite2D.new() # the way of the weapon, by frames
var _health := Node2D.new()


func _init(owner_body: Node3D) -> void:
	body = owner_body
	process_priority = 1 # after the bodies have moved
	visible = false # until it is known where
	motion = Motion.new(body)
	_name = motion.who + motion.tall if Art.picture(motion.who + motion.tall) != null else motion.who
	art = Art.picture(_name)
	_beast = body.form != ""
	if art != null:
		_tall = art.get_height() - (Art.used(art).position.y if _beast else 0)
	for part: Array in [[_shade, _draw_shade], [_gaze, _draw_gaze], [_trail, Callable()], [_blade, Callable()], [_shape, _draw_shape], [_health, _draw_health]]:
		add_child(part[0])
		if part[1].is_valid():
			part[0].draw.connect(part[1])
	_blade.centered = false
	_trail.region_enabled = true
	if _white == null:
		_white = ShaderMaterial.new()
		_white.shader = WHITE
	gesture.z_index = 1 # over whoever stands beside
	add_child(gesture)


## How far over their places on the floor the middles of those who stand are drawn: whatever is aimed or flies goes there. 0 for discs, for
## the middle of a disc is its place.
static func chest() -> float:
	return roundf(TALL * CHEST) if Art.has_people() else 0.0


func is_foe() -> bool:
	return C.MONSTERS.has(body.kind)


## The place of the body on the ground of the picture: whoever is in the air is drawn higher than his place on the floor.
func feet() -> Vector2:
	return World.whole(World.spot(body.seen_at())) - Vector2(0, _up()) + MIDDLE


## Pixels from the floor up to the feet.
func _up() -> float:
	return roundf(body.above() * RAISE) + (SEAT if body.saddle > 0.0 and body.steed != null and body.steed.token.art != null else 0.0)


## The middle of the body as it is drawn: that of the disc, or the chest of a picture that stands on its feet.
func middle() -> Vector2:
	return feet() - Vector2(0, lift())


## From the feet up to the middle. Whoever has no picture among those who have is a disc as high as they are, or what is under the pointer would lie
## elsewhere from him than from everybody else.
func lift() -> float:
	if body.is_down():
		return 0.0
	return roundf(_tall * CHEST * _size()) if art != null else chest() if is_foe() or C.HEROES.has(body.kind) else 0.0


## From the middle to the edge of the body as it is drawn, aside and up: a picture is taller than it is wide.
func half() -> Vector2:
	return Vector2(_radius(), lift() / _size() if _upright() else _radius()) * _size()


## Whether this place on the ground of the picture is on the body as it is drawn, its ring included.
func covers(at: Vector2) -> bool:
	return _share(at, wide()) <= 1.0


## Which part of the body this place is on: metres to the right and down from its middle. It is drawn wider than it is, so its edge in the
## picture is its edge in the world; and whoever stands is as easy to miss over the head as beside the shoulder.
func part(at: Vector2) -> Vector2:
	return ((at - middle()) / half()).normalized() * _share(at, half()) * body.radius


## Where a place that is so many metres aside of the middle, that way over the floor, is drawn from it, in pixels of the picture: part() the
## other way about. Within the body as part() has it, past its ring as the floor is.
func drawn(metres: float, way: Vector2) -> Vector2:
	var share: float = metres / body.radius
	return way * half() * share if share <= _rim() else way * maxf(1.0 / (way / wide()).length(), metres * World.METRE)


## From the middle to the edge that lies so far aside and up from it, 1.0 at that edge.
func _share(at: Vector2, edge: Vector2) -> float:
	var off := ((at - middle()) / edge).abs()
	return maxf(off.x, off.y) if is_foe() and not _upright() else off.length()


## From its middle to the edge of its ring, which belongs to it too.
func wide() -> Vector2:
	return half() * _rim()


func _rim() -> float:
	return 1.0 + RING / _radius()


## The bar of the hit points goes pale with the name.
func fade_health(seen: float) -> void:
	_health.modulate.a = seen


func _upright() -> bool:
	return art != null and not body.is_down()


func _size() -> float:
	return body.shrunk * _sunk


## Whether it is drawn over that one.
func is_over(other: Node2D) -> bool:
	return z_index > other.z_index or z_index == other.z_index and position.y > other.position.y


func _process(delta: float) -> void:
	visible = body.is_visible_in_tree() and not body.data.is_empty()
	if not visible:
		struck.clear()
		return
	var down: bool = body.is_down()
	var up := _up()
	var place := World.whole(World.spot(body.seen_at()))
	position = place + Vector2(0, 1 if body.saddle > 0.0 else 0) # the rider is in front of the steed
	struck.step(delta, place, not body.own and body.saddle <= 0.0 and body.data.get("rider", 0) == 0) # the two of a pair keep together
	z_index = -1 if down else 0
	_sunk = move_toward(_sunk, 0.3 if body.data.get("falling", false) else 1.0, delta * 1.5)
	var yaw: float = body.seen_yaw()
	if absf(sin(yaw)) > 0.1:
		_left = sin(yaw) > 0.0
	motion.step(delta, _left)
	gesture.drawn = motion.shows_arm() if gesture.swinging <= 0.0 else motion.shows_blade()
	var size: float = body.shrunk * _sunk
	for part: Node2D in [_shape, _gaze, _blade, _trail]:
		part.position = struck.aside - Vector2(0, up)
		part.scale = Vector2.ONE * size
		part.modulate.a = 1.0 - maxf(body.ghostly, FAINT if body.is_faint() else 0.0)
	_shape.rotation = -PI / 2 if down and motion.strip.is_empty() else 0.0
	_gaze.position += MIDDLE
	gesture.position = _gaze.position - Vector2(0, lift())
	if art == null:
		_shape.position.y -= lift()
	gesture.modulate.a = _gaze.modulate.a
	_gaze.visible = not down
	_gaze.rotation = -yaw - PI / 2
	_shape.material = _white if struck.white else null
	_shade.position = struck.aside
	_shade.scale = Vector2.ONE * size
	_shade.modulate.a = _shape.modulate.a
	_arm(yaw, down)
	_sweep(yaw)
	_walked = _walked + delta if body.data.get("moving", false) and not down else 0.0
	var share := clampf(float(body.data["hp"]) / maxf(1.0, body.data["max_hp"]), 0.0, 1.0)
	_health.visible = not body.nameless and not body.only_name and not body.data["dead"] and not body.data.get("captured", false)
	top = (_radius() + RING if art == null or down else float(_tall)) * size + up + 2 + (lift() if art == null else 0.0)
	_health.position = Vector2(0, -top - BAR.y)
	if _health.visible:
		top += BAR.y + 3
	var now := [_radius(), body.coat, body.open, body.data["dead"], down, _left, int(_walked / STEP) % 2, motion.deed, motion.frame, ceili(share * BAR.x)]
	if now != _was:
		_was = now
		for part: Node2D in [_shade, _gaze, _shape, _health]:
			part.queue_redraw()


func _radius() -> float:
	return maxf(LEAST, roundf(body.radius * SIZE)) + 0.5


func _ring_color() -> Color:
	return FOE if is_foe() else OWN if body.own else PALE


## The colour under a spell that lies on the whole body, and of the dead.
func _tinted(color: Color) -> Color:
	if body.data["dead"]:
		return color.lerp(DEAD, 0.8)
	var over: Color = Body.OPEN if body.open else Color(0.52, 0.53, 0.52, 0.86) if "petrified" in Body.Conditions.present(body.data) else body.coat
	return color.lerp(Color(over, color.a), over.a)


func _draw_shade() -> void:
	var r := _radius()
	_shade.draw_set_transform(MIDDLE + Vector2(0, r * 0.45 if art == null else 0.0), 0.0, Vector2(1, 0.7))
	if art != null and not is_foe() and not body.own: # an ally: a thin ring, the floor is seen through it
		_shade.draw_arc(Vector2.ZERO, r + 1, 0.0, TAU, 32, Color(PALE, ALLY), 1.0)
		return
	if art != null: # nothing else would tell whose it is
		_shade.draw_circle(Vector2.ZERO, r + 2, _ring_color())
	_shade.draw_circle(Vector2.ZERO, r + 1, Color(INK, 0.5))


func _draw_gaze() -> void:
	var r := _radius()
	for part: Array in [[2.0, INK], [0.0, _ring_color()]]:
		_gaze.draw_colored_polygon(PackedVector2Array([Vector2(r + NOSE + part[0], 0), Vector2(r - 1, -4 - part[0]), Vector2(r - 1, 4 + part[0])]), part[1])


func _draw_shape() -> void:
	if art != null:
		var moves := not motion.strip.is_empty()
		_shape.draw_set_transform(Vector2(0, _settled() if moves else art.get_width() / 4.0 - 4 if body.is_down() else 0.0), 0.0, Vector2(-1 if _left else 1, 1))
		for layer in layers():
			_shape.draw_texture_rect_region(layer[0], layer[1], layer[2], _tinted(Color.WHITE))
		return
	var r := _radius()
	if is_foe() or body.own:
		_disc(r + RING, _ring_color())
		_disc(r + RING - 1, INK)
	else:
		_disc(r + 1, INK)
	var paint := _tinted(LOOKS[body.kind][1])
	_disc(r, paint)
	var letters: String = LOOKS[body.kind][0]
	var color := INK if paint.get_luminance() > 0.5 else PALE
	var times := 2 if r > 13.0 else 1 # there is room in a boss
	for i in letters.length():
		var glyph: Array = GLYPHS[letters[i]]
		var corner := Vector2(i * LETTER - (letters.length() - 1) * LETTER / 2.0 - 2, -3) * times + (Vector2.ZERO if times == 1 else -MIDDLE)
		for y in glyph.size():
			for x in (glyph[y] as String).length():
				if glyph[y][x] == "#":
					_shape.draw_rect(Rect2(corner + Vector2(x, y) * times, Vector2.ONE * times), color)
	if body.data["dead"]:
		for way: float in [-1.0, 1.0]:
			_shape.draw_line(MIDDLE + Vector2(-r, -r * way) * 0.8, MIDDLE + Vector2(r, r * way) * 0.8, INK, 2.0)


## What the body is drawn of, one over the other, looking to the right: [a picture, where it goes from the feet, which part of it]. The frame itself, its skin
## in the colour of its people, and the head of that people where the frame has one; the human one is in the frame.
func layers() -> Array[Array]:
	var strip := motion.strip
	var moves := not strip.is_empty()
	var sheet: Texture2D = strip["picture"] if moves else art
	var one: Vector2 = strip["frame"] if moves else Vector2(art.get_width() / 2.0, art.get_height())
	var number: int = motion.frame if moves else int(_walked / STEP) % 2
	var place := Rect2(Vector2(-one.x / 2, -one.y), one)
	var part := Rect2(Vector2(one.x * number, 0), one)
	var out: Array[Array] = [[sheet, place, part]]
	if is_foe() or body.kin == "":
		return out
	var skin := Art.skin(motion.sheet if moves else _name, body.kin)
	if skin != null:
		out.append([skin, place, part])
	var head := Art.picture("heads/%s_%s" % [body.kind, body.kin])
	var spots: Array = strip["head"] if moves else Art.anchors(body.kind, motion.tall if _name.ends_with(motion.tall) else "")
	if head != null and number < spots.size() and spots[number] != null:
		out.append([head, Rect2(place.position + spots[number] - Art.HEAD, head.get_size()), Rect2(Vector2.ZERO, head.get_size())])
	return out


## Round for the friends, square for the foes: the colour alone would not do.
func _disc(r: float, color: Color) -> void:
	if is_foe():
		_shape.draw_rect(Rect2(MIDDLE - Vector2.ONE * r, Vector2.ONE * r * 2), color)
	else:
		_shape.draw_circle(MIDDLE, r, color)


func _draw_health() -> void:
	_health.draw_rect(Rect2(-BAR.x / 2 - 1, -1, BAR.x + 2, BAR.y + 2), INK)
	_health.draw_rect(Rect2(-BAR.x / 2, 0, _was[-1], BAR.y), FOE if is_foe() else FRIEND)


## Whether the picture is that of somebody who lies.
func lies() -> bool:
	return motion.deed == "fall" or _shape.rotation != 0.0


## Whoever lies does so around his place, and not above it.
func _settled() -> float:
	return roundf(LIES * minf(1.0, float(motion.frame) / motion.strip["hit"])) if motion.deed == "fall" else 0.0


## The picture of what is in the hand, if there is one, points where the body looks, or where the frame of the blow has it. It is held where the frame has the
## hand, or beside the middle of a standing picture.
func _arm(yaw: float, down: bool) -> void:
	var name: String = motion.held if motion.held != "" else motion.HOLDS.get(body.kind, "") if not C.HEROES.has(body.kind) else "" if _beast else Arms.left(body.kind, body.data.get("weapon", ""))
	_weapon = Art.picture("weapons/" + name) if art != null and name != "" else null
	_blade.visible = _weapon != null and not down and (not is_foe() or not motion.strip.is_empty())
	if not _blade.visible:
		return
	_blade.texture = _weapon
	_blade.rotation = -yaw - PI / 2 + deg_to_rad(motion.turn()) * (-1.0 if _left else 1.0)
	_blade.flip_v = _left
	var grip := Art.grip(_weapon)
	var held := not motion.strip.is_empty()
	_blade.offset = Vector2((-0.5 if held else HAND) - grip.x, -(_weapon.get_height() - 1.0 - grip.y if _left else grip.y) - 0.5)
	if held:
		_blade.position += _hand() * _blade.scale
	else:
		_blade.position.y -= lift()


func _hand() -> Vector2:
	return motion.hand() * Vector2(-1 if _left else 1, 1)


## The trail turns with the look around the middle of the frame of the body, a shot around the bow. It goes before whoever is struck, and behind the
## body itself when it goes up from it.
func _sweep(yaw: float) -> void:
	_trail.visible = motion.shows_blade() and motion.trail_frame >= 0 and not body.is_down()
	if not _trail.visible:
		return
	var one: Vector2 = motion.trail["frame"]
	var way := Vector2.from_angle(-yaw - PI / 2)
	_trail.texture = motion.trail["picture"]
	_trail.region_rect = Rect2(Vector2(one.x * motion.trail_frame, 0), one)
	_trail.flip_v = motion.trail_back
	_trail.rotation = way.angle()
	_trail.z_index = 1 if way.y > -0.5 else 0
	if motion.deed == "shoot":
		_trail.position += (_hand() - way * STRING) * _trail.scale
	else:
		_trail.position.y -= (motion.strip["frame"].y if not motion.strip.is_empty() else art.get_height() * 1.5) / 2.0 * _trail.scale.y if art != null else 0.0
