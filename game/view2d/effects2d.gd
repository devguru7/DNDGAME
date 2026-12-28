extends Node2D
## The short strips of fx/ over the flat picture: what a blow meets with, what a spell bursts into, what is the matter with a body, and the small
## life of the place, dust, sparks, foam. It only listens to what the server tells and looks at the bodies; what lies on the floor is
## dangers2d.gd, what flies is flights2d.gd. A strip that has no file is not shown. With "fewer" in the settings the place itself is still and
## whatever lasts is told of once. Which picture belongs to what is in the tables here and nowhere else.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Map := preload("res://core/map.gd")
const Settings := preload("res://view/settings.gd")
const Surge := preload("res://view/surge.gd")
const Art := preload("res://view2d/art2d.gd")
const Places := preload("res://view2d/places2d.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const MOST := 48 # strips at one time: then the oldest goes
const MOST_FEWER := 20
const WORLD := ["dust", "step", "water_splash", "torch_sparks", "embers", "sea_foam"] # the life of the place: not with "fewer"
const EDGE := 0.9 # how much is seen of the edge of what bursts

## What is the matter with a body: the strip -> how to tell from its state, and whether it goes on as long as that does.
const STATES := {"burning": true, "poison": true, "stun": true, "sleep": true, "haste": false, "shield": false, "concentration": false}
const AILMENTS := {"poisoned": "poison", "stunned": "stun", "paralyzed": "stun", "unconscious": "sleep"}

## A spell of the book -> what is seen on those it is for.
const ON_BODY := {
	"bless": ["guidance", "divine_favor", "heroism", "aid", "enhance_ability", "magic_weapon", "beacon_of_hope", "fly", "enlarge", "lesser_restoration", "true_strike", "shillelagh"],
	"shield": ["resistance", "feather_fall", "mage_armor", "sanctuary", "barkskin", "blur", "mirror_image", "protection_from_poison", "protection_from_energy", "warding_bond"],
	"curse": ["bane", "bestow_curse", "slow", "blindness", "phantasmal_force"],
	"haste": ["expeditious_retreat", "jump"],
	"stun": ["hideous_laughter"],
	"teleport": ["blink"],
}
## The harm a burst has where the table of spells says none.
const HARMS := {"sleep": "psychic", "color_spray": "radiant"}

const STEEL := "steel_hit"
## What a blow of this arm sounds like to the eye; steel for the rest.
const HITS := {"greataxe": "heavy_hit", "mace": "heavy_hit", "staff": "wood_hit", "shillelagh": "wood_hit", "fist": "wood_hit"}
const HEAVY := ["guard", "keeper"] # foes with something heavy in their hands
const TOWARDS := 4.0 # pixels from the middle of a body towards whoever has struck it

const STEP := 26.0 # pixels between two steps that raise dust
const JUMP := 40.0 # more than this in one frame is no step
const SPARKS := Vector2(1.6, 4.5) # seconds between the sparks of one lamp, at the least and at the most
const FOAM := 0.5 # seconds from one to the next
const SHORE := 1.0 # metres from one place on the water's edge to the next
const FLAME := 10.0 # pixels over the place of a lamp

var view: Node
## {"name", "strip", "at": in the picture or, over a body, from its middle, "on": the figure or null, "gone": seconds, below zero while it waits,
## "size": how large its frame is drawn, "turn", "low": under the bodies, "stays": it goes round while it is told of again, "edge": a line on the floor, "tone"}.
var playing: Array[Dictionary] = []

var _low := Node2D.new()
var _known: Dictionary = {} # figure -> {"states": those it had, "at": in the picture, "walked": pixels, "conc"}
var _sparks: Array[float] = [] # seconds until the next, for every lamp
var _foam := 0.0
var _shore: PackedVector2Array = [] # in the picture
var _fewer := false


func _init(game_view: Node) -> void:
	view = game_view
	z_index = 5 # over the bodies and over what flies
	process_priority = 4 # after the bodies, the blows and the flights
	_low.draw.connect(func() -> void: _paint(_low, true))
	view.world2d.ground.add_child(_low)
	view.world2d.ground.move_child(_low, view.world2d.bodies.get_index())
	view.world2d.ground.add_child(self)
	for x in range(int(Map.BOUNDS_MIN.x), int(Map.BOUNDS_MAX.x) + 1, int(SHORE)):
		for z in range(int(Map.BOUNDS_MIN.z), int(Map.BOUNDS_MAX.z) + 1, int(SHORE)):
			if not Map.walkable(x, z) and [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)].any(func(way: Vector2) -> bool: return Map.walkable(x + way.x, z + way.y)):
				_shore.append(World.spot(Vector3(x, 0, z)) + Token.MIDDLE)


# --- showing ---------------------------------------------------------------------------------------

## Whether there is such a strip and it is wanted.
func play(name: String, at: Vector2, more := {}) -> bool:
	var strip := Art.strip("fx/" + name)
	if strip.is_empty() or _fewer and name in WORLD:
		return false
	while playing.size() >= (MOST_FEWER if _fewer else MOST):
		playing.pop_front()
	playing.append({"name": name, "strip": strip, "at": at, "on": null, "gone": 0.0, "size": strip["frame"], "turn": 0.0, "low": false, "stays": false,
		"edge": PackedVector2Array(), "tone": Color.WHITE}.merged(more, true))
	return true


## Over the middle of whoever has this number, and with it, when the player sees it.
func over(id: Variant, name: String, more := {}) -> bool:
	var figure := _seen(id)
	return figure != null and play(name, Vector2.ZERO, {"on": figure}.merged(more, true))


## The burst of this element over a circle of so many metres around this place; its edge stays for as long.
func burst(element: String, at: Vector3, radius: float, wait := 0.0) -> bool:
	var name := "fireball" if element == "fire" and radius == C.FIREBALL_RADIUS else element + "_burst"
	return play(name, Places.pixel(at), {"size": Vector2.ONE * radius * 2.0 * World.METRE, "gone": -wait, "tone": Surge.tone(element),
		"edge": Places.outline({"shape": "ring", "at": at, "radius": radius})})


## The same for a cone, a cube in front of somebody and a line: pieces of it as wide as the place is there.
func along(shape: String, element: String, from: Vector3, dir: Vector3, length: float, width: float) -> bool:
	var way := Vector3(dir.x, 0, dir.z).normalized()
	var mark := {"shape": shape, "at": from, "dir": way, "length": length, "width": width}
	var more := {"edge": Places.outline(mark), "tone": Surge.tone(element)}
	if shape == "cube":
		return play(element + "_burst", Places.pixel(from + way * length / 2.0), more.merged({"size": Vector2.ONE * maxf(length, width) * World.METRE}))
	var gone := width / 2.0 if shape == "line" else length * 0.2
	var shown := false
	while gone < length:
		var wide := width if shape == "line" else maxf(1.0, gone / length * width)
		shown = play(element + ("_hit" if wide <= 2.0 else "_burst"), Places.pixel(from + way * gone), more.merged({"size": Vector2.ONE * wide * World.METRE, "gone": -0.1 * gone / length})) or shown
		more = {}
		gone += maxf(wide * 0.8, length / 12.0)
	return shown


# --- what is told ----------------------------------------------------------------------------------

## late: seconds a blow is seen to land after it was told of, see impacts2d.gd.
func tell(event: Dictionary, late: float) -> void:
	var data: Dictionary = event["data"]
	match event["kind"]:
		"attack":
			_struck(data, late)
		"blocked":
			if data["kept"]:
				over(data["actor"], "parry" if data.get("counter", false) else "block", {"gone": -late})
		"heal", "lay":
			over(data["target"], "heal")
		"grim_heal":
			for row: Array in data["rows"]:
				over(row[0], "heal")
		"bless":
			for id: int in data["targets"]:
				over(id, "bless")
		"hex":
			over(data["target"], "curse")
		"conc_end":
			over(data["actor"], "concentration_break")
		"blast":
			for victim: Dictionary in data["victims"]:
				if data.has("element") and data["what"] != "Огненный шар": # that one covers them all
					over(victim["actor"], data["element"] + "_hit")
		"storm":
			burst("lightning", data["at"], C.BOLT_RADIUS)
		"grimoire":
			_cast(data)
		"misty":
			play("teleport", Places.pixel(data["from"]) - Vector2(0, Token.chest()))
			play("teleport", Places.pixel(data["to"]) - Vector2(0, Token.chest()), {"gone": -0.1})
		"grim_away":
			over(data["actor"], "teleport")
		"pet_come":
			for id: int in data["pets"]:
				over(id, "summon")
			if data["pets"].is_empty() or not data["pets"].any(func(id: int) -> bool: return view.figures.has(id)): # it is told of before it is seen
				play("summon", Places.pixel(data["at"]) - Vector2(0, Token.chest()))
		"pet_gone":
			play("teleport", Places.pixel(data["at"]) - Vector2(0, Token.chest()))
		"death":
			over(data["actor"], "death")
		"wave":
			for one: Dictionary in view.dangers.zones.values():
				if one["kind"] == "wave":
					var zone: Dictionary = one["zone"]
					for i in 6:
						play("water_splash", Places.pixel(zone["from"] + zone["dir"].normalized() * zone["length"] * (i + 0.5) / 6.0), {"gone": -0.04 * i})
		"loaded", "restored":
			_known.clear()


func _struck(data: Dictionary, late: float) -> void:
	var target := _seen(data["target"]) if data["target"] is int else null
	var source := _seen(data["actor"])
	if target == null or source == null or source._arm(data.get("move", ""), data.get("stroke", "")) == Vector2.ZERO: # a shot ends by itself: lands()
		if target != null and data.get("crit", false) and data["hit"]:
			over(data["target"], "crit")
		return
	var name := "miss"
	if data["hit"]:
		name = "crit" if data.get("crit", false) else "heavy_hit" if source.kind in HEAVY else STEEL
		if name == STEEL:
			for arm: String in HITS:
				if Arms.ALL[arm]["name"] == data.get("weapon", ""):
					name = HITS[arm]
	over(data["target"], name, {"at": (source.token.middle() - target.token.middle()).normalized() * TOWARDS, "gone": -late})


func _cast(data: Dictionary) -> void:
	var id: String = data["spell"]
	var spell: Dictionary = Grimoire.ALL[id]
	var element: String = HARMS.get(id, spell.get("harm", ""))
	match spell["shape"]:
		"burst":
			burst(element, data["at"], spell["radius"])
		"cone":
			along("cone", element, data["at"], data["dir"], spell["length"], spell["length"])
		"cube":
			along("cube", element, data["at"], data["dir"], spell["length"], spell["width"])
		"line":
			var to: Vector3 = data["at"] + data["dir"] * float(spell["length"])
			var wall: Dictionary = view._tome.ray(data["at"], to)
			along("line", element, data["at"], data["dir"], data["at"].distance_to(to if wall.is_empty() else wall["position"]), spell["width"])
		"mind", "metal":
			if element != "":
				for target: int in data["targets"]:
					over(target, element + "_hit")
	for name: String in ON_BODY:
		if id in ON_BODY[name]:
			for target: int in data["targets"] if not data["targets"].is_empty() else [data["actor"]]:
				over(target, name)


## What has flown has come to its end there: whether it is shown here. one: of flights2d.gd.
func lands(one: Dictionary, at: Vector2) -> bool:
	if one["end"] != "body" and one["shape"] != "vial" and not Map.walkable(one["to"].x, one["to"].z):
		play("water_splash", at)
	if one["radius"] > 0.0:
		return burst(one["element"], one["to"], one["radius"])
	if one["end"] == "air" and one["shape"] != "vial":
		return false
	if one["shape"] in ["arrow", "blade"]:
		return one["end"] == "body" and play("arrow_hit" if one["shape"] == "arrow" else STEEL, at)
	return one["element"] != "" and play(one["element"] + "_hit", at)


# --- every frame -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_fewer = Settings.read("fewer")
	var drawn := not playing.is_empty()
	for one in playing:
		one["gone"] += delta
		if _fewer:
			one["stays"] = false
		if one["stays"] and one["gone"] >= one["strip"]["begins"][-1]:
			one["gone"] = fmod(one["gone"], one["strip"]["begins"][-1])
	_follow()
	if not _fewer:
		_live(delta)
	playing = playing.filter(func(one: Dictionary) -> bool: return one["gone"] < one["strip"]["begins"][-1] and (one["on"] == null or is_instance_valid(one["on"]) and one["on"].visible))
	if drawn or not playing.is_empty():
		queue_redraw()
		_low.queue_redraw()


## What has begun and what has ended with every body, and where its feet raise dust.
func _follow() -> void:
	var before := _known
	_known = {}
	var tick: int = view.client.snap.get("tick", 0)
	for id: int in view.figures:
		var figure: Node3D = view.figures[id]
		if figure.data.is_empty():
			continue
		var at: Vector2 = figure.token.feet()
		var states := _states(figure.data, tick)
		var was: Dictionary = before.get(id, {"states": states, "at": at, "walked": 0.0, "conc": figure.data.get("conc", "")})
		for name: String in STATES:
			if figure.visible and states.has(name) and STATES[name] and not _fewer:
				if not playing.any(func(one: Dictionary) -> bool: return one["name"] == name and one["on"] == figure):
					play(name, Vector2.ZERO, {"on": figure, "stays": true})
			elif figure.visible and states.has(name) and (not was["states"].has(name) or name == "concentration" and was["conc"] != figure.data["conc"]):
				play(name, Vector2.ZERO, {"on": figure})
			elif was["states"].has(name) and not states.has(name):
				for one in playing:
					if one["name"] == name and one["on"] == figure:
						one["stays"] = false # it comes to its end
		var walked: float = was["walked"] + minf(at.distance_to(was["at"]), JUMP + 1.0)
		if at.distance_to(was["at"]) > JUMP or figure.hop > 0.05 or figure._winged:
			walked = 0.0
		if walked >= STEP:
			walked = 0.0
			if figure.visible and Map.walkable(figure.position.x, figure.position.z):
				play("step", at, {"low": true})
		_known[id] = {"states": states, "at": at, "walked": walked, "conc": figure.data.get("conc", "")}


## Which of STATES are true of it: the strip -> true.
static func _states(data: Dictionary, tick: int) -> Dictionary:
	var out := {}
	if data["hp"] <= 0 or data.get("dead", false):
		return out
	if data.get("ablaze", false) or data.get("searing", false):
		out["burning"] = true
	for ailment: Array in data.get("ailments", []):
		if AILMENTS.has(ailment[0]):
			out[AILMENTS[ailment[0]]] = true
	for name: String in ["haste", "shield"]:
		if int(data.get(name, 0)) > tick:
			out[name] = true
	if data.get("conc", "") != "":
		out["concentration"] = true
	return out


## Sparks of the lamps, embers over what burns, foam along the water: only where the player looks.
func _live(delta: float) -> void:
	var half := Vector2(World.PICTURE) / 2.0
	var middle: Vector2 = half - view.world2d.ground.position
	var room := Rect2(middle - half, World.PICTURE).grow(16.0)
	if view.torches != null:
		var lamps: Array[Sprite2D] = view.torches.pools
		while _sparks.size() < lamps.size():
			_sparks.append(randf_range(0.0, SPARKS.y))
		for i in lamps.size():
			_sparks[i] -= delta
			if _sparks[i] <= 0.0:
				_sparks[i] = randf_range(SPARKS.x, SPARKS.y)
				if room.has_point(lamps[i].position):
					play("torch_sparks", lamps[i].position - Vector2(0, FLAME))
	_foam -= delta
	if _foam > 0.0:
		return
	_foam = FOAM
	var near := Array(_shore).filter(func(at: Vector2) -> bool: return room.has_point(at))
	if not near.is_empty():
		play("sea_foam", near.pick_random(), {"low": true})
	if view.client.snap.get("burning", false):
		play("embers", Places.pixel(C.ROPE_POINT) - Vector2(0, Token.chest()))
	for one: Dictionary in view.dangers.zones.values():
		if one.get("kind", "") == "flaming_sphere":
			play("embers", Places.pixel(one["zone"]["from"]) - Vector2(0, FLAME))


# --- the picture -----------------------------------------------------------------------------------

func _draw() -> void:
	_paint(self, false)


func _paint(on: Node2D, low: bool) -> void:
	for one in playing:
		if one["gone"] < 0.0:
			continue
		if low and not one["edge"].is_empty(): # under the bodies, whatever the burst covers
			var edge: PackedVector2Array = one["edge"]
			on.draw_polyline(edge + PackedVector2Array([edge[0]]), Color(one["tone"], EDGE), 1.0)
		if one["low"] != low:
			continue
		var strip: Dictionary = one["strip"]
		var at: Vector2 = one["at"] + (one["on"].token.middle() if one["on"] != null else Vector2.ZERO)
		var frame: Vector2 = strip["frame"]
		on.draw_set_transform(at.round(), one["turn"])
		on.draw_texture_rect_region(strip["picture"], Rect2((-one["size"] / 2.0).round(), one["size"]), Rect2(Vector2(frame.x * Art.frame_at(strip, one["gone"]), 0), frame))
	on.draw_set_transform(Vector2.ZERO)


## This body, when the player sees it.
func _seen(id: Variant) -> Node3D:
	var figure: Node3D = view.figures.get(id) if id is int else null
	return figure if figure != null and figure.visible else null
