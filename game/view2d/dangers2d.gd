extends Node2D
## What is about to strike, on the floor of the flat picture: a sector for an arm, a circle for a leap and the crate, a strip for an arrow, a
## harpoon, a wave and the light. Whoever stands in it with the middle of the body is struck; how far it reaches is danger_shape2d.gd. It
## fills from its source, and is full when the blow comes: on a slow line a little sooner, as the strip of the block is (view/block_bar.gd). The
## edge is in dashes while it still follows somebody, and whole once it stays. Nothing here is decided: the snapshot says what is on its
## way, and what is no longer in it is gone at once.
## What spells have spread over the floor, ice, roots, a web, a fog, has its edge here and is filled with the strip of fx/ that belongs to it.

const C := preload("res://core/config.gd")
const Forms := preload("res://core/forms.gd")
const Grimoire := preload("res://core/grimoire.gd")
const HarpoonView := preload("res://view/harpoon_view.gd")
const Settings := preload("res://view/settings.gd")
const Art := preload("res://view2d/art2d.gd")
const Shape := preload("res://view2d/danger_shape2d.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const RED := Color("ff5a2e")
## What warns, as in C.MONSTERS ("swing" is a blow without a word there) -> its shape, its colour, what it is called at the edge of the window.
const LOOKS := {
	"swing": ["fan", RED, "Удар"], "sector": ["fan", RED, "Якорь"], "leap": ["ring", RED, "Прыжок"], "aim": ["flight", Color("ff3c32"), "Стрела"],
	"harpoon": ["flight", HarpoonView.STRIP, "Гарпун"], "wave": ["strip", Color("33bfff"), "Волна"], "beam": ["strip", Color("ffeb73"), "Луч"], "cargo": ["ring", RED, "Груз"],
}
const SPREAD := {"ice": ["strip", Color("b3ebff")], "roots": ["strip", Color("5ac878")], "thorns": ["ring", Color("5ac878")], "cloud": ["ring", Color("99bfff")], "gloom": ["ring", Color("8a6ad0")],
	"fog_cloud": ["ring", Color("c3c7cf")], "stinking_cloud": ["ring", Color("b8c84a")], "sleet_storm": ["ring", Color("b3ebff")], "silence": ["ring", Color("b08ad8")],
	"web": ["strip", Color("e8e6dc")], "grease": ["strip", Color("b98a54")], "wind_wall": ["strip", Color("cce6ff")], "gust_of_wind": ["strip", Color("cce6ff")],
	"spirit_guardians": ["ring", Color("f0c850")], "moonbeam": ["ring", Color("cce6ff")], "flaming_sphere": ["ring", Color("ff9030")], "conjure_animals": ["ring", Color("9ad07a")]}
## The strip of fx/ that covers it, and how much of it is seen; the rest have their edge alone.
const COVERS := {"ice": ["ice", 0.8], "roots": ["roots", 0.8], "thorns": ["thorns", 0.8], "gloom": ["silence", 0.8], "fog_cloud": ["fog", 1.0], "stinking_cloud": ["fog", 1.0],
	"sleet_storm": ["ice", 0.7], "silence": ["silence", 0.8], "web": ["web", 0.8], "grease": ["grease", 0.8], "flaming_sphere": ["fire", 1.0]}
const WALL := 0.8 # metres from one side of a wall of wind to the other, as Grimoire.covers has it
const BEAM_SPARE := 0.5 # metres the light reaches past both its ends, as Threats.in_light has it
const LEAP_EYE := 1.0 # what a leap comes down on is seen from here over the floor, as Leap.found has it
const SLOW := 2.0 # what lies on the floor stirs so many times slower than its strip says
const DASH := 4.0 # pixels
const AWAY := 0.35 # how much is seen of a blow that is for somebody else

var view: Node
## Id -> {"kind", "owner": whose, 0 for nobody's, "for": whom it is meant for or 0, "zone": see Shape, "area": polygons in metres, "until": tick, INF for what only lies
## there, "begun": the tick it was seen first, "share": of the time that is gone, "locked", "mine": the hero stands in it, "elsewhere": it can strike
## only somebody else}.
var zones: Dictionary = {}
## Foe -> [the word, the colour] of a danger to the player's own hero: view2d/far2d.gd points at it when the foe is past the edge of the window.
var called: Dictionary = {}


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the bodies
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED # for what covers the floor
	view.world2d.ground.add_child(self)
	view.world2d.ground.move_child(view.world2d.bodies, -1)


## Whether whoever stands there with this one's middle would be struck.
func finds(id: String, at: Vector3) -> bool:
	return zones[id]["area"].any(func(part: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(Shape.flat(at), part))


func _process(_delta: float) -> void:
	var before := zones
	var tick: float = view._blow_tick()
	var me: Node3D = view.figures.get(view._my_id())
	var alive: bool = not view.master and me != null and not me.data.is_empty() and me.data["hp"] > 0
	var who: Dictionary = Forms.of(me.data).merged({"prone": me.data["prone"]}) if alive else {"radius": C.ACTOR_RADIUS, "height": Forms.TALL, "eyes": Forms.EYES}
	zones = _coming(view.client.snap)
	called = {}
	for id: String in zones:
		var one: Dictionary = zones[id]
		var was: Dictionary = before.get(id, {})
		var made := [one["zone"], who]
		var same: bool = was.get("made", []) == made
		one["made"] = made
		one["area"] = was["area"] if same else Shape.of(view.get_world_3d().direct_space_state, one["zone"], who)
		var goes_on: bool = was.get("until", -1.0) == one["until"]
		one["begun"] = was["begun"] if goes_on else minf(tick, one["until"])
		one["share"] = clampf((tick - one["begun"]) / maxf(one["until"] - one["begun"], 0.01), 0.0, 1.0) if is_finite(one["until"]) else 0.0
		if goes_on: # a snapshot that is late takes the clock of the screen back a little, but not this
			one["share"] = maxf(one["share"], was["share"])
		one["mine"] = alive and not one["elsewhere"] and finds(id, me.position)
		if one["owner"] != 0 and alive and (one["mine"] or one["for"] == view._my_id()):
			called[one["owner"]] = [name_of(one["kind"], one["owner"]), LOOKS[one["kind"]][1]]
	if not zones.is_empty() or not before.is_empty():
		queue_redraw()


## A guard throws its chain where the keeper throws a harpoon.
func name_of(kind: String, owner: int) -> String:
	return HarpoonView.word(view.figures[owner].kind).capitalize() if kind == "harpoon" and view.figures.has(owner) else str(LOOKS[kind][2])


# --- what is on its way ----------------------------------------------------------------------------

func _coming(snap: Dictionary) -> Dictionary:
	var out := {}
	var busy := {} # foes whose raised arm is told of by a shape of its own
	for hazard: Dictionary in snap.get("mission", {}).get("hazards", []):
		var kind: String = hazard["kind"]
		var lies: bool = SPREAD.has(kind)
		if not lies:
			busy[hazard["owner"]] = true
		out["%s %d" % [kind, hazard["id"]]] = {"kind": kind, "owner": 0 if lies else hazard["owner"], "for": 0 if lies else hazard["target"], "until": INF if lies else float(hazard["until"]),
			"locked": hazard["locked"], "elsewhere": false, "zone": _zone(kind, hazard)}
	for charm: Dictionary in view._tome.charms():
		if SPREAD.has(charm["id"]) and charm["at"].is_finite():
			out["%s %d" % [charm["id"], charm["n"]]] = {"kind": charm["id"], "owner": 0, "for": 0, "until": INF, "locked": true, "elsewhere": false, "zone": _zone(charm["id"], _spread(charm))}
	for id: int in view.figures:
		var foe: Node3D = view.figures[id]
		var data: Dictionary = foe.data
		if not C.MONSTERS.has(foe.kind) or data.is_empty() or data["windup"] <= 0 or busy.has(id) or not foe.visible or foe.is_down():
			continue
		var move: Dictionary = C.MONSTERS[foe.kind]["moves"]["attack"]
		if move.has("warns"):
			continue
		var victim: int = data.get("aims", 0)
		if victim != 0 and victim == view._my_state().get("mount", 0): # the two are struck as one
			victim = view._my_id()
		out["swing %d" % id] = {"kind": "swing", "owner": id, "for": victim, "until": float(data["windup"]), "locked": true, "elsewhere": victim != view._my_id(),
			"zone": _zone("swing", {"from": data["pos"], "dir": Vector3(-sin(data["yaw"]), 0, -cos(data["yaw"])), "length": move["length"], "width": move["angle"], "owner": id})}
	if snap.get("cargo", "") in ["released", "falling"]:
		out["cargo"] = {"kind": "cargo", "owner": 0, "for": 0, "until": float(snap["cargo_hit_at"]), "locked": true, "elsewhere": false,
			"zone": _zone("cargo", {"from": C.CARGO_CENTER, "dir": Vector3.RIGHT, "length": C.CARGO_RADIUS, "width": C.CARGO_RADIUS, "owner": 0})}
	return out


## Where a spell of the book lies, as sim/grimoire.gd has it: covers().
func _spread(charm: Dictionary) -> Dictionary:
	var spell: Dictionary = Grimoire.ALL[charm["id"]]
	var out := {"from": charm["at"], "dir": charm["dir"], "length": charm["radius"], "width": charm["radius"]}
	if spell["shape"] == "aura" and view.figures.has(charm["by"]):
		out["from"] = view.figures[charm["by"]].position
	if spell.has("square") or spell.has("wall"):
		out["length"] = float(spell.get("square", spell.get("wall")))
		out["width"] = float(spell.get("square", WALL))
		out["from"] -= charm["dir"] * out["length"] / 2.0
	elif spell.has("length"):
		out["length"] = float(spell["length"])
		out["width"] = float(spell["width"])
	return out


## As the server looks for whom it finds, see Threats.found.
func _zone(kind: String, told: Dictionary) -> Dictionary:
	var from: Vector3 = told["from"]
	var shape: String = LOOKS[kind][0] if LOOKS.has(kind) else SPREAD[kind][0]
	var out := {"shape": shape, "from": from, "dir": told["dir"], "length": float(told["length"]), "width": float(told["width"]), "eye": Vector3.INF, "one_floor": kind in ["swing", "sector", "leap", "wave", "beam"]}
	var foe: Node3D = view.figures.get(told.get("owner", 0))
	match kind:
		"swing", "sector", "wave", "aim", "harpoon":
			out["eye"] = (foe.data["pos"] if foe != null else from) + Vector3(0, Forms.EYES, 0)
		"leap":
			out["eye"] = from + Vector3(0, LEAP_EYE, 0)
		"beam":
			out["back"] = BEAM_SPARE
			out["length"] += BEAM_SPARE
	if kind == "wave":
		out["stout"] = 0.5
	if shape == "flight":
		out["flies"] = told.get("flies", Vector3.INF)
		# Whoever stands beside the very end of its way is met too, but not behind the wall it has stopped at.
		out["round"] = out["flies"].is_finite() and foe != null and out["length"] > C.MONSTERS[foe.kind]["moves"]["attack" if kind == "aim" else kind]["length"] - 0.01
	return out


# --- the picture -----------------------------------------------------------------------------------

func _pixels(line: PackedVector2Array) -> PackedVector2Array:
	return Transform2D(0.0, Vector2.ONE * World.METRE, 0.0, Token.MIDDLE) * line


func _draw() -> void:
	for id: String in zones: # the edges over all that is filled: several lie over each other
		_draw_area(zones[id])
	for id: String in zones:
		_draw_edge(zones[id])


func _draw_area(one: Dictionary) -> void:
	var color: Color = LOOKS[one["kind"]][1] if LOOKS.has(one["kind"]) else SPREAD[one["kind"]][1]
	var seen := AWAY if one["elsewhere"] and not view.master else 1.0
	for part: PackedVector2Array in one["area"]:
		_paint(part, Color(color, (0.2 if LOOKS.has(one["kind"]) else 0.1) * seen))
		if COVERS.has(one["kind"]):
			_cover(part, COVERS[one["kind"]])
		if one["share"] <= 0.0:
			continue
		var gone := Shape.filled(one["zone"], one["made"][1], one["share"])
		for full in Shape.cut(part, gone[0]):
			_paint(full, Color(color, 0.4 * seen))
		for line in Geometry2D.intersect_polyline_with_polygon(gone[1], part):
			draw_polyline(_pixels(line), Color(color.lightened(0.5), seen), 2.0)


func _paint(part: PackedVector2Array, color: Color) -> void:
	var corners := Geometry2D.triangulate_polygon(part)
	if not corners.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), corners, _pixels(part), PackedColorArray([color]))


## With the strip of its kind, again and again; a tile has the same place on the floor whatever lies there.
func _cover(part: PackedVector2Array, cover: Array) -> void:
	var tiles := Art.frames("fx/" + cover[0])
	var corners := Geometry2D.triangulate_polygon(part)
	if tiles.is_empty() or corners.is_empty():
		return
	var strip := Art.strip("fx/" + cover[0])
	var now := 0 if Settings.read("fewer") else Art.frame_at(strip, fmod(Time.get_ticks_msec() * 0.001 / SLOW, strip["begins"][-1]))
	var places := _pixels(part)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), corners, places, PackedColorArray([Color(1, 1, 1, cover[1])]), Transform2D(0.0, Vector2.ONE / strip["frame"], 0.0, Vector2.ZERO) * places,
		PackedInt32Array(), PackedFloat32Array(), tiles[now].get_rid())


func _draw_edge(one: Dictionary) -> void:
	var color: Color = LOOKS[one["kind"]][1] if LOOKS.has(one["kind"]) else SPREAD[one["kind"]][1]
	var seen := AWAY if one["elsewhere"] and not view.master else 1.0
	var owner_at: Variant = view.figures[one["owner"]].token.feet() if view.figures.has(one["owner"]) else null
	if one["kind"] == "leap" and owner_at != null: # who will come down there
		draw_dashed_line(owner_at, _pixels(PackedVector2Array([Shape.flat(one["zone"]["from"])]))[0], Color(color, 0.8), 1.0, 4.0)
	if one["zone"]["shape"] == "flight" and owner_at != null: # over the heads too, where it harms nobody
		draw_dashed_line(owner_at, _pixels(PackedVector2Array([Shape.end(one["zone"])]))[0], Color(color, 0.7), 1.0, 3.0)
	if one["elsewhere"] and view.figures.has(one["for"]) and owner_at != null: # and whom it is for
		draw_dashed_line(owner_at, view.figures[one["for"]].token.feet(), Color(color, 0.7), 1.0, 3.0)
	for part: PackedVector2Array in one["area"]:
		var line := _pixels(part + PackedVector2Array([part[0]]))
		if one["locked"]:
			draw_polyline(line, Color(Token.INK, 0.7 * seen), 4.0 if one["mine"] else 3.0)
			draw_polyline(line, Color(color.lightened(0.6) if one["mine"] else color, seen), 2.0 if one["mine"] else 1.0)
		else:
			_dashes(line, Color(color.lightened(0.6) if one["mine"] else color, seen), 2.0 if one["mine"] else 1.0)


## Along the whole edge, whatever its corners.
func _dashes(line: PackedVector2Array, color: Color, wide: float) -> void:
	var gone := 0.0
	for i in line.size() - 1:
		var left := line[i].distance_to(line[i + 1])
		var way := line[i].direction_to(line[i + 1])
		var at := line[i]
		while left > 0.01:
			var part := minf(left, DASH - fmod(gone, DASH))
			if int(gone / DASH) % 2 == 0:
				draw_line(at, at + way * part, color, wide)
			at += way * part
			gone += part + 0.0001
			left -= part
