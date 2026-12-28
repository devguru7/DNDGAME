extends Node2D
## Whatever is sent flying in the flat picture: arrows, bolts, thrown blades, rays, vials; and the arrows left on the floor. The server has
## already decided it all and tells from where and to where it went: it goes that very way here, as fast as in the 3D window, with the fall
## of core/flight.gd. It goes from chest to chest (Token.chest); the higher above the floor, the further it is from its shadow. A body shows by itself what has come of a hit
## (gesture2d.gd); what ends in a wall, in the floor or in the air is shown here. All of it is in the picture, above the bodies; the shadows
## and what lies are under them.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Flight := preload("res://core/flight.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Items := preload("res://core/items.gd")
const Map := preload("res://core/map.gd")
const Quiver := preload("res://sim/quiver.gd")
const Abyss := preload("res://view/abyss.gd")
const HarpoonView := preload("res://view/harpoon_view.gd")
const Spellwork := preload("res://view/spellwork.gd")
const Surge := preload("res://view/surge.gd")
const Art := preload("res://view2d/art2d.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const STEEL := Color("f0ece0")
const FOES := Color("ff9a7a") # an arrow of theirs
const FIRE := Color("ff9030")
const WOOD := Color("c89a60")
const GOLD := Color("f0c850")
## The event that tells of it -> the shape, metres a second, the colour where nothing else says it, what of weapons/ it is.
const LOOKS := {
	"shot": ["arrow", 65.0, STEEL], "arrow": ["arrow", 65.0, STEEL], "hatchet": ["blade", 40.0, STEEL, "handaxe"], "dagger": ["blade", 40.0, STEEL, "dagger"],
	"bolt": ["ball", 40.0, FIRE], "wisp": ["ball", 40.0, Color("cce6ff")], "burst": ["ball", 40.0, FIRE], "orb": ["orb", 26.0, FIRE], "dart": ["ball", 34.0, FIRE],
	"fireball": ["orb", 40.0, FIRE], "flask": ["vial", 14.0, FIRE], "ray": ["ray", 0.0, FIRE], "grimoire": ["ball", 26.0, FIRE], "grim_again": ["ball", 26.0, FIRE],
	"missiles": ["ball", 40.0, Color("99bfff")], "give_back": ["blade", 40.0, STEEL, "dagger"],
	"harpoon": ["chain", 0.0, STEEL],
}
const ELEMENTS := {"bolt": "fire", "wisp": "radiant", "missiles": "force", "ray": "force", "burst": "fire", "orb": "fire", "dart": "fire", "fireball": "fire"} # where the event itself says none
const AT_ONCE := ["ray", "beam", "chain"] # it is there from end to end
const HARMS := {"ice_knife": "cold"} # what is seen of a spell whose harm is that of a blade
const LINK := 4.0 # pixels of a chain
const TIME := Vector2(0.06, 0.5) # seconds in the air, at the least and at the most
const RAY := 0.3 # seconds a ray is seen
const LEAP := 0.34 # from one leap of an orb to the next
const END := 0.5 # seconds the end of a flight is seen
const CHEST := 1.2 # what flies at this height over the floor is drawn where the middle of a body is that stands there
const SHADE := 5.0 # pixels its shadow is below then, at the least
const TOSS := 0.6 # metres a vial goes up on the way
const LENGTH := 11.0 # pixels of an arrow
const TAIL := 1.6 # metres seen behind what flies
const WITHIN := 0.2 # metres around the end a wall is looked for

var view: Node
## In the air: {"shape", "color", "from", "to", "near": the near range, INF for what does not fall, "gone", "time": seconds, "end": see _ends,
## "element": of fx/, "" for none, "radius": metres it bursts over where it ends, 0.0 for no burst, "thing": of weapons/}. "gone" is below
## zero while it waits.
var flying: Array[Dictionary] = []
## Where one has just ended: {"end", "shape", "color", "at": in the picture, "way", "left": seconds, "thing", "shown": whether effects2d.gd shows it}.
var ends: Array[Dictionary] = []

var _floor := Node2D.new()


func _init(game_view: Node) -> void:
	view = game_view
	z_index = 4 # over the bodies
	process_priority = 3
	_floor.draw.connect(_draw_floor)
	view.world2d.ground.add_child(_floor)
	view.world2d.ground.move_child(view.world2d.bodies, -1)
	view.world2d.ground.add_child(self)


# --- the way ---------------------------------------------------------------------------------------

## Where it is after this share of the way: a straight line that falls past its near range, as the server has it.
static func along(from: Vector3, to: Vector3, near: float, share: float) -> Vector3:
	var gone := from.distance_to(to + Vector3(0, Flight.drop(from.distance_to(to), near), 0))
	return from.lerp(to + Vector3(0, Flight.drop(gone, near), 0), share) - Vector3(0, Flight.drop(gone * share, near), 0)


## The same in the picture. The floor counts as going evenly from one end to the other, or it would jump over every edge.
static func seen(from: Vector3, to: Vector3, near: float, share: float) -> Vector2:
	var at := along(from, to, near, share)
	var height := at.y - lerpf(Map.height_at(from.x, from.z), Map.height_at(to.x, to.z), share)
	return World.spot(at) - Vector2(0, maxf(0.0, height - CHEST) * Token.RAISE + Token.chest() * clampf(height / CHEST, 0.0, 1.0)) + Token.MIDDLE


## What a shot that has met something solid there has met.
static func stopped(at: Vector3) -> String:
	return "floor" if absf(at.y - Map.height_at(at.x, at.z)) < 0.05 and Map.walkable(at.x, at.z) else "wall"


# --- what is told ----------------------------------------------------------------------------------

func tell(event: Dictionary) -> void:
	var kind: String = event["kind"]
	if not LOOKS.has(kind):
		return
	var data: Dictionary = event["data"]
	var look: Array = LOOKS[kind].duplicate()
	var from: Vector3 = data.get("from", Vector3.INF)
	var to: Vector3 = data.get("to", data.get("at", Vector3.INF))
	var thrower: Node3D = view.figures.get(data.get("actor", 0))
	var target: Node3D = view.figures.get(data.get("target", 0)) if data.get("target", 0) is int else null
	var near := INF
	var wait := 0.0
	var element: String = data.get("element", ELEMENTS.get(kind, ""))
	var radius := 0.0
	match kind:
		"shot":
			near = _near(Arms.left(thrower.kind, "bow") if thrower != null and C.HEROES.has(thrower.kind) else "")
		"arrow":
			look[2] = FOES
		"hatchet":
			near = _near("handaxe")
		"dagger":
			near = _near("thrown_dagger")
		"burst", "orb", "dart", "fireball":
			look[2] = Surge.tone(data.get("element", "fire"))
			wait = LEAP * int(data.get("leap", 0))
			radius = C.FIREBALL_RADIUS if kind == "fireball" else 0.0
		"ray":
			if data["kind"] != "rays":
				look = ["beam", 0.0, Abyss.tone(thrower.look if thrower != null else "bell")]
		"flask":
			element = Items.ALL[data["kind"]]["harm"]
			look[2] = Surge.tone(element)
		"grimoire", "grim_again":
			var id: String = data["spell"]
			if kind == "grimoire" and (Grimoire.ALL[id]["shape"] != "bolt" or Grimoire.ALL[id].get("touch", false)) or kind == "grim_again" and id != "produce_flame":
				return # the others: docs/2d/TASKS_2D.md, П7
			look[2] = Spellwork.light(id, data.get("pick", ""))
			element = HARMS.get(id, Grimoire.ALL[id].get("harm", ""))
			radius = Grimoire.ALL[id].get("radius", 0.0) if kind == "grimoire" else 0.0
			if Spellwork.SHOWS[id][5].any(func(step: Array) -> bool: return step[0] == "ray"):
				look = ["ray", 0.0, look[2]]
		"missiles":
			if target == null:
				return
			for i in data["faces"].size():
				_send(look, from + Vector3(0.35 * (i - 1), 0, 0.2 * (i % 2)), target.position + Vector3(0, CHEST, 0), INF, 0.05 * i, element)
			return
		"give_back":
			if not data["ranged"] or thrower == null or target == null:
				return
			from = thrower.position + Vector3(0, CHEST, 0)
			to = target.position + Vector3(0, CHEST, 0)
	if from.is_finite() and to.is_finite():
		_send(look, from, to, near, wait, element, radius)


## Only where the hand decides does anything fall.
func _near(arm: String) -> float:
	return Arms.ALL[arm].get("near", INF) if arm != "" and view._aiming.new_way() else INF


func _send(look: Array, from: Vector3, to: Vector3, near: float, wait: float, element := "", radius := 0.0) -> void:
	var time := RAY if look[1] == 0.0 else clampf(from.distance_to(to) / float(look[1]), TIME.x, TIME.y)
	flying.append({"shape": look[0], "color": look[2], "from": from, "to": to, "near": near, "gone": -wait, "time": time, "end": _ends(from, to), "element": element, "radius": radius, "thing": look[3] if look.size() > 3 else ""})
	if look[1] == 0.0:
		_finish(flying[-1]) # a ray is there at once


## What it ends in: "wall", "floor", "body" of somebody the player sees, "air".
func _ends(from: Vector3, to: Vector3) -> String:
	var way := (to - from).normalized() * WITHIN
	var hit: Dictionary = view.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(to - way, to + way, C.SOLID)) if way != Vector3.ZERO else {}
	if not hit.is_empty():
		return stopped(hit["position"])
	for figure: Node3D in view.figures.values():
		if figure.visible and Vector2(figure.position.x - to.x, figure.position.z - to.z).length() < figure.radius + WITHIN and to.y > figure.position.y - WITHIN and to.y < figure.position.y + 3.5:
			return "body"
	return "air"


func _finish(one: Dictionary) -> void:
	var at := seen(one["from"], one["to"], one["near"], 1.0)
	var way := at - seen(one["from"], one["to"], one["near"], 0.95)
	ends.append({"end": one["end"], "shape": one["shape"], "color": one["color"], "at": at, "way": way.normalized(), "left": END, "thing": one["thing"], "shown": view.effects.lands(one, at)})


func _process(delta: float) -> void:
	for one in ends:
		one["left"] -= delta
	ends = ends.filter(func(one: Dictionary) -> bool: return one["left"] > 0.0)
	for one in flying:
		one["gone"] += delta
		if one["gone"] >= one["time"] and one["shape"] not in AT_ONCE:
			_finish(one)
	flying = flying.filter(func(one: Dictionary) -> bool: return one["gone"] < one["time"])
	queue_redraw()
	_floor.queue_redraw()


# --- the picture -----------------------------------------------------------------------------------

func _draw() -> void:
	for one in flying:
		if one["gone"] >= 0.0:
			_draw_one(one)
	for one in ends:
		_draw_end(one)


## Where it is now, with its toss.
func _at(one: Dictionary, share: float) -> Vector2:
	share = clampf(share, 0.0, 1.0)
	return seen(one["from"], one["to"], one["near"], share) - Vector2(0, sin(share * PI) * TOSS * World.METRE if one["shape"] == "vial" else 0.0)


func _draw_one(one: Dictionary) -> void:
	var share: float = one["gone"] / one["time"]
	var color: Color = one["color"]
	if one["shape"] in AT_ONCE:
		var points := PackedVector2Array([_at(one, 0.0), _at(one, 1.0)])
		var left := 1.0 - share
		if one["shape"] == "chain":
			_draw_chain(points[0], points[1], color, left)
			return
		draw_polyline(points, Color(color, 0.45 * left), 5.0)
		draw_polyline(points, Color(Token.INK if one["shape"] == "beam" else color.lightened(0.6), left), 3.0 if one["shape"] == "beam" else 1.0)
		if one["shape"] == "beam": # it has a dark heart
			for side: float in [-2.0, 2.0]:
				var beside := (points[1] - points[0]).normalized().orthogonal() * side
				draw_line(points[0] + beside, points[1] + beside, Color(color, left), 1.0)
		return
	var at := _at(one, share)
	var behind := _at(one, share - TAIL / maxf(0.1, one["from"].distance_to(one["to"])))
	var way := (_at(one, share + 0.02) - _at(one, share - 0.02)).normalized()
	match one["shape"]:
		"arrow":
			draw_line(behind, at, Color(color, 0.35), 1.0)
			draw_arrow(self, at, way, color, WOOD)
		"blade": # it turns over and over
			var blade := Art.picture("weapons/" + one["thing"])
			if blade != null:
				draw_line(behind, at, Color(color, 0.35), 1.0)
				draw_set_transform(at.round(), way.angle() + one["gone"] * 30.0)
				draw_texture(blade, -blade.get_size() / 2.0)
				draw_set_transform(Vector2.ZERO)
				return
			var turn := Vector2.from_angle(way.angle() + one["gone"] * 30.0) * 4.0
			draw_line(behind, at, Color(color, 0.35), 1.0)
			draw_line(at - turn * 1.3, at + turn * 1.3, Token.INK, 4.0)
			draw_line(at - turn, at, WOOD, 2.0)
			draw_line(at, at + turn, color, 2.0)
		"vial":
			draw_circle(at, 3.5, Token.INK)
			draw_circle(at, 2.5, color)
		_:
			var strip := Art.strip("fx/%s_bolt" % one["element"])
			if not strip.is_empty():
				var frame: Vector2 = strip["frame"]
				draw_set_transform(at.round(), way.angle())
				draw_texture_rect_region(strip["picture"], Rect2(-frame / 2.0, frame), Rect2(Vector2(frame.x * Art.frame_at(strip, fmod(one["gone"], strip["begins"][-1])), 0), frame))
				draw_set_transform(Vector2.ZERO)
				return
			var size := 4.0 if one["shape"] == "orb" else 2.5
			draw_line(behind, at, Color(color, 0.4), size * 1.6)
			draw_line(behind.lerp(at, 0.5), at, Color(color, 0.7), size)
			draw_circle(at, size + 1.0, color)
			draw_circle(at, size - 1.0, color.lightened(0.7))


## Link by link, with the harpoon at its end.
func _draw_chain(from: Vector2, to: Vector2, color: Color, left: float) -> void:
	if from.distance_to(to) < 1.0:
		return
	var way := from.direction_to(to)
	draw_line(from, to, Color(Token.INK, left), 4.0)
	draw_dashed_line(from, to, Color(color, left), 2.0, LINK)
	for part: Array in [[2.0, Token.INK], [0.0, HarpoonView.STRIP]]:
		var size: float = 5.0 + part[0]
		draw_colored_polygon(PackedVector2Array([to + way * size, to - way * size + way.orthogonal() * size, to - way * size * 0.3, to - way * size - way.orthogonal() * size]), Color(part[1], left))


## An arrow with its point there.
static func draw_arrow(on: Node2D, at: Vector2, way: Vector2, head: Color, shaft: Color) -> void:
	var sheet := Art.picture("weapons/arrow")
	if sheet != null:
		var part := Rect2(Art.used(sheet))
		on.draw_set_transform(at, way.angle())
		on.draw_texture_rect_region(sheet, Rect2(Vector2(-part.size.x, -part.size.y / 2.0), part.size), part, Color(1, 1, 1, shaft.a))
		on.draw_set_transform(Vector2.ZERO)
		return
	var tail := at - way * LENGTH
	on.draw_line(tail, at, Token.INK, 3.0)
	on.draw_line(tail, at - way * 3.0, shaft, 1.0)
	on.draw_line(at - way * 3.0, at, head, 2.0)
	for side: float in [-1.0, 1.0]:
		on.draw_line(tail, tail - way * 2.0 + way.orthogonal() * 2.0 * side, STEEL, 1.0)


## What has come to a stop, with its point there.
func _draw_stuck(one: Dictionary, shaft: Color) -> void:
	var blade := Art.picture("weapons/" + one["thing"]) if one["thing"] != "" else null
	if blade == null:
		draw_arrow(self, one["at"], one["way"], one["color"], shaft)
		return
	draw_set_transform(one["at"], one["way"].angle())
	draw_texture(blade, -blade.get_size() * Vector2(1.0, 0.5), Color(1, 1, 1, shaft.a))
	draw_set_transform(Vector2.ZERO)


func _draw_end(one: Dictionary) -> void:
	var at: Vector2 = one["at"]
	var way: Vector2 = one["way"]
	var color: Color = one["color"]
	var gone: float = 1.0 - one["left"] / END
	var left := 1.0 - gone
	var glows: bool = one["shape"] not in ["arrow", "blade", "chain"]
	if one["shown"]: # by the strip
		glows = false
	if one["shape"] == "vial" and not one["shown"] or glows and one["end"] != "air": # it bursts
		draw_arc(at, (12.0 if one["shape"] in ["vial", "orb"] else 6.0) * ease(gone, 0.4) + 1.0, 0.0, TAU, 20, Color(color, left), 2.0)
	match one["end"]:
		"wall": # it is thrown back in pieces
			if one["shape"] in ["arrow", "blade"]:
				_draw_stuck(one, Color(WOOD, left))
			for i in 5:
				var chip := (-way).rotated((i - 2) * 0.45) * (3.0 + (6.0 + 2.0 * (i % 2)) * ease(gone, 0.4))
				draw_rect(Rect2((at + chip).floor(), Vector2.ONE * 2.0), Color(Token.PALE if i % 2 == 0 else Token.DEAD, left))
		"floor": # it stays there, and the dust goes round
			if one["shape"] in ["arrow", "blade"]:
				_draw_stuck(one, WOOD)
			draw_set_transform(at, 0.0, Vector2(1.0, 0.6))
			draw_arc(Vector2.ZERO, 3.0 + 7.0 * ease(gone, 0.4), 0.0, TAU, 20, Color(Token.PALE, 0.6 * left), 1.0)
			draw_set_transform(Vector2.ZERO)
		"air": # it is gone out of sight
			draw_line(at - way * 6.0 * left, at, Color(color, 0.5 * left), 1.0)


func _draw_floor() -> void:
	for one in flying:
		if one["gone"] < 0.0 or one["shape"] in AT_ONCE:
			continue
		var at := along(one["from"], one["to"], one["near"], one["gone"] / one["time"])
		if Map.walkable(at.x, at.z): # there is no shadow over the water
			var high := clampf((at.y - Map.height_at(at.x, at.z)) / CHEST, 0.0, 1.0)
			_floor.draw_set_transform(World.spot(at) + Token.MIDDLE + Vector2(0, maxf(0.0, SHADE - Token.chest()) * high), 0.0, Vector2(1.0, 0.6))
			_floor.draw_circle(Vector2.ZERO, 3.0, Color(Token.INK, 0.45))
	_floor.draw_set_transform(Vector2.ZERO)
	var snap: Dictionary = view.client.snap
	var mine: bool = Quiver.archer(view._my_state().get("kind", ""))
	for heap: Dictionary in Quiver.unpacked(snap):
		_draw_heap(World.whole(World.spot(heap["at"])) + Token.MIDDLE, heap, mine)


## The more of them, the wider the heap, up to three. Whoever can shoot with them sees them glint.
func _draw_heap(at: Vector2, heap: Dictionary, glints: bool) -> void:
	if glints:
		_floor.draw_arc(at, 7.0, 0.0, TAU, 20, Color(GOLD, 0.55), 1.0)
	for i in mini(heap["n"], 3):
		var way := Vector2.from_angle(fposmod(heap["id"] * 2.4, TAU) + i * 0.7)
		draw_arrow(_floor, at + way * LENGTH / 2.0, way, STEEL, WOOD)
