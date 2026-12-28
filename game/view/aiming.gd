extends RefCounted
## What the player's hero is aimed at: the body, the rope or the brace under the crosshair, what
## a blade finds by itself beside it, and whom a touch or a potion is for. Only a hint and the
## words of a command: the server checks reach and line of fire again, by the same core/reach.gd.
## What to do with it and which key does it is controls.gd's.

const C := preload("res://core/config.gd")
const Abilities := preload("res://core/abilities.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Ways := preload("res://core/ways.gd")
const Cover := preload("res://core/cover.gd")
const Forms := preload("res://core/forms.gd")
const Flight := preload("res://core/flight.gd")
const Hand := preload("res://core/hand.gd")
const Landing := preload("res://core/landing.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")

var view: Node
var _sway: Array = [] # the last movements of the mouse: [msec, degrees over the screen]


func setup(game_view: Node) -> void:
	view = game_view


## {"target": a foe, "ally", "rope", "brace", "aim": the point, "blocked": a wall is before it,
## "cover": what it gives, once somebody is aimed at. In the new way of fighting, for a blow at
## arm's length: "struck": the foe it is for, or "thing": "rope" or the brace it is for, "" when the arm
## does not get to the one under the crosshair; "body": where that stands, "at": the point
## it goes to, "off": degrees aside from the middle of the body; and not of a foe the hero does not see "zone":
## its borders (Hand.zone), "tilt": 1 with advantage, -1 with disadvantage, "clean": how it lands, "" past the zone.
## In the new way, when the left button sends something flying, "shot": see _flight(), and always "from", "along"
## and "wall": the line of the crosshair and metres to what is solid on it, for the shots of the keys. "dry": nobody is at
## hand and there is no arrow left, the server refuses such a press.}
## In the flat picture there is no line of the crosshair, everything comes from view2d/pointer2d.gd: "floor" and "led" of its
## `found` stand for "from", "along" and "wall".
func look() -> Dictionary:
	var aim := {"target": 0, "ally": 0, "rope": false, "brace": "", "aim": Vector3.ZERO, "blocked": false}
	var me: Node = view.figures.get(view._my_id())
	if me == null or view.master:
		return aim
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var beast: String = me.data.get("form", "")
	var goal := Vector3.ZERO
	var at_thing: Callable = view.pointer.is_on if view.pointer != null else Callable() # whether a thing so wide is aimed at
	if view.pointer != null:
		if view.pointer.found.is_empty():
			return aim
		for word: String in ["target", "ally", "floor", "aim", "led"]:
			aim[word] = view.pointer.found[word]
	else:
		at_thing = _through_lens(aim, me, space)
	if aim["target"] != 0:
		goal = view.figures[aim["target"]].position + Vector3(0, 1.5, 0)
	elif view.pointer != null:
		aim["blocked"] = view.pointer.found.has("hidden")
	var mission: Dictionary = view.client.snap.get("mission", {})
	var braces: Dictionary = mission.get("braces", {})
	var rope_there: bool = view.client.snap.get("cargo", "") == "intact"
	var arm := Arms.left(me.data["kind"], me.data["weapon"]) if beast == "" else ""
	var picks: bool = me.data["kind"] == "ranger" # between blade and bow, by the distance
	var spoken: bool = arm != "" and Arms.ALL[arm].has("save") # holy light and words ignore cover and hemp
	var hemp: bool = Forms.ALL[beast]["harm"] == "slashing" if beast != "" else not spoken and Arms.ALL[arm]["harm"] != "bludgeoning" # fists and a bite in passing cannot hurt it either
	if aim["target"] == 0 and rope_there and hemp and at_thing.call(C.ROPE_POINT, 0.55):
		aim["rope"] = true
		goal = C.ROPE_POINT
	if aim["target"] == 0 and not aim["rope"]:
		for id: String in braces:
			var point: Vector3 = Map.BRACES[id]["point"]
			if braces[id] > 0 and at_thing.call(point, 0.45):
				aim["brace"] = id
				goal = point
	var pointed: bool = aim["rope"] or aim["brace"] != "" # else found below, by itself
	if pointed and aim.has("led"):
		aim["led"] = Vector3(view.pointer.found["level"].x, goal.y, view.pointer.found["level"].z)
	# A blade also finds by itself what it reaches in front of the hero.
	var directs: bool = new_way() and me.data.get("pact", {}).get("beams", 0) > 0 # the button points the next ray, whatever is in the hand
	var blade: bool = not directs and (beast != "" or picks or not Arms.ALL[arm].has("far"))
	if blade and aim["target"] == 0 and not aim["rope"] and aim["brace"] == "":
		var foe := foe_near(me.position)
		if foe != 0:
			aim["target"] = foe
			goal = view.figures[foe].position + Vector3(0, 1.5, 0)
		elif rope_there and hemp and Reach.rope(me.position):
			aim["rope"] = true
			goal = C.ROPE_POINT
		else:
			for id: String in braces:
				var point: Vector3 = Map.BRACES[id]["point"]
				if braces[id] > 0 and Reach.thing(me.position, point):
					aim["brace"] = id
					goal = point
	if goal != Vector3.ZERO:
		var eye: Vector3 = me.position + Vector3(0, Forms.eyes(me.data), 0)
		aim["blocked"] = not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)).is_empty()
		if view.figures.has(aim["target"]) and not aim["blocked"] and not spoken:
			var foe: Node3D = view.figures[aim["target"]]
			aim["cover"] = Cover.behind(space, eye, foe.position, 1.5 if foe.kind == "keeper" else 1.0)
			if aim["cover"] == 0 and (not at_blades(me.data, aim) if picks else Arms.shoots(arm)):
				var others: Array = []
				for id: int in view.figures:
					var other: Dictionary = view.figures[id].data
					if id != view._my_id() and id != aim["target"] and other["hp"] > 0 and not other["dead"] and not other["captured"] and not other["prone"]:
						others.append([view.figures[id].position, C.MONSTERS.get(other["kind"], Forms.of(other)).get("radius", C.ACTOR_RADIUS), Forms.height(other)])
				if Cover.between(eye, foe.position + Vector3(0, 1.2, 0), others):
					aim["cover"] = Cover.HALF
	if by_hand() and not directs and aim["target"] != 0:
		var struck: int = aim["target"] if _by_hand(me, view.figures[aim["target"]]) else 0
		if struck == 0 and blade and not picks: # somebody far away stands behind the one at hand
			struck = foe_near(me.position)
		if struck != 0:
			_strikes(aim, me, struck)
		if struck != 0 or blade and not picks: # nothing to hide behind from a blade but a wall
			aim["cover"] = 0
	elif by_hand() and not directs and (aim["rope"] or aim["brace"] != ""):
		_at_thing(aim, me, blade, pointed)
	if by_hand() and not aim.has("struck") and aim.get("thing", "") == "" and not view.client.snap.get("shot", {}).is_empty():
		_shoots(aim, me)
	if not aim.has("struck") and aim.get("thing", "") == "" and view._gear.dry(me.data) != "":
		aim["dry"] = true # the server refuses it, see Quiver.EMPTY
	return aim


## The crosshair of the 3D window: whom and what the line from the camera meets, into the words of look(). Returns whether a thing so wide
## lies on it.
func _through_lens(aim: Dictionary, me: Node, space: PhysicsDirectSpaceState3D) -> Callable:
	var origin: Vector3 = view._camera.global_position
	var direction: Vector3 = -view._camera.global_basis.z
	# Both cameras reach equally far: distances count from the hero, not from the lens.
	var behind := origin.distance_to(me.position + Vector3(0, Forms.eyes(me.data) + 0.1, 0))
	var sight := maxf(Arms.ALL["shortbow"]["far"], view.client.snap.get("shot", {}).get("far", 0.0)) + behind
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * sight, C.SOLID))
	aim["aim"] = origin + direction * (40.0 + behind) if wall.is_empty() else wall["position"]
	if new_way():
		aim.merge({"from": origin, "along": direction, "wall": 1e6 if wall.is_empty() else origin.distance_to(wall["position"])})
	var end := origin + direction * (sight if wall.is_empty() else origin.distance_to(wall["position"]) + 0.3)
	var nearest := INF
	for id: int in foes(me):
		var figure: Node = view.figures[id]
		var body: Dictionary = C.MONSTERS[figure.data["kind"]]
		var top: float = 3.0 if figure.data["kind"] == "keeper" else 1.8
		var near := Geometry3D.get_closest_points_between_segments(origin, end, figure.position + Vector3(0, 0.3, 0), figure.position + Vector3(0, top, 0))
		if near[0].distance_to(near[1]) < float(body["radius"]) + 0.15 and origin.distance_to(near[0]) < nearest:
			nearest = origin.distance_to(near[0])
			aim["target"] = id
	var closest := INF
	for id: int in friends():
		var figure: Node = view.figures[id]
		var low: bool = figure.data["prone"]
		var small: bool = figure.kind == "familiar" # looked straight at, or it is not meant
		var near := Geometry3D.get_closest_points_between_segments(origin, end, figure.position + Vector3(0, 0.2, 0), figure.position + Vector3(0, 0.4 if low else Forms.height(figure.data), 0))
		if small:
			var middle: Vector3 = figure.eyes_at(0.2)
			near = PackedVector3Array([Geometry3D.get_closest_point_to_segment(middle, origin, end), middle])
		if near[0].distance_to(near[1]) < (0.3 if small else 1.0 if low else 0.6) and origin.distance_to(near[0]) < closest:
			closest = origin.distance_to(near[0])
			aim["ally"] = id
	return func(point: Vector3, wide: float) -> bool: return Geometry3D.get_closest_point_to_segment(point, origin, end).distance_to(point) < wide


## Whom the player may point at as a foe: of those he does not see only the ones he hears.
func foes(me: Node) -> Array:
	return view.figures.keys().filter(func(id: int) -> bool:
		var figure: Node = view.figures[id]
		return view._is_foe(figure) and (figure.visible or me.position.distance_to(figure.position) <= C.EARSHOT)) # in magical darkness only the nearest are heard


## And as a friend.
func friends() -> Array:
	return view.figures.keys().filter(func(id: int) -> bool:
		var figure: Node = view.figures[id]
		return id != view._my_id() and not C.MONSTERS.has(figure.data.get("kind", "")) and not figure.data["dead"] and not view._pets.underfoot(figure))


## The left button sends something flying: what comes of it is in aim["shot"] and nowhere else, so that
## whatever else is aimed still knows what is under the crosshair.
func _shoots(aim: Dictionary, me: Node) -> void:
	var shot := _flight(view.client.snap["shot"], me, aim, way())
	var met: Variant = shot["by"] if shot["clean"] != "" else null
	if met is int and me.data["kind"] == "ranger" and _by_hand(me, view.figures[met]): # so near that it is the blades
		_strikes(aim, me, met)
		aim["cover"] = 0
		return
	if aim["rope"] and not met is int and Arms.looses(view.client.snap["shot"]["arm"]): # the server lets no arrow go at hemp
		aim["thing"] = ""
		return
	aim.erase("thing")
	aim["shot"] = shot
	aim["cover"] = 0 # it is what it looks like
	if met != null:
		aim["blocked"] = false


## The same for another key, of which the server has told this; aim: from look(), yaw: where the hero will look.
func foresee(told: Dictionary, aim: Dictionary, yaw: float) -> Dictionary:
	return _flight(told, view.figures[view._my_id()], aim, Vector3(-sin(yaw), 0, -cos(yaw)))


## The shot as the server would reckon it now, by the same core/flight.gd: what Flight.course says, and
## "point": what the player looks at, "tick": the moment of it, "near": the near range, "shakes": whether the hands tremble, "away": metres to
## that point, "far": it is out of range and refused, "body": the one it says that of (Flight.body), and when that one is seen "tilt", "zone": as
## for a blow at arm's length, in metres. "low": by how much an arrow falls on the way there.
func _flight(told: Dictionary, me: Node, aim: Dictionary, ahead: Vector3) -> Dictionary:
	var eye: Vector3 = me.position + Vector3(0, Forms.eyes(me.data), 0)
	var marks: Array = []
	for id: int in view.figures:
		var figure: Node = view.figures[id]
		if view._is_foe(figure) and figure.data["hp"] > 0 and id not in told["past"] and (figure.visible or me.position.distance_to(figure.position) <= C.EARSHOT):
			marks.append(Flight.body(id, figure.kind, figure.position, figure.data["prone"]).merged({"odds": told["odds"].get(id, [])}))
	for id: Variant in told["odds"]:
		if id is String:
			marks.append(Flight.thing(id, C.ROPE_POINT if id == "rope" else Map.BRACES[id]["point"]).merged({"odds": told["odds"][id]}))
	var point := _looked_at(eye, aim["from"], aim["along"], aim["wall"], marks, told, ahead) if view.pointer == null else _led_to(eye, aim, told)
	var tick := int(view._estimated_tick())
	var out := Flight.course(view.get_world_3d().direct_space_state, eye, Flight.way(eye, ahead, point, tick if told["shakes"] else -1), told["near"], told["far"], marks, me.data["kind"], told["seeks"],
		view._tome.charms().filter(func(charm: Dictionary) -> bool: return charm["id"] == "wind_wall") if Arms.looses(told["arm"]) else [])
	out.merge({"point": point, "tick": tick, "near": told["near"], "shakes": told["shakes"], "away": eye.distance_to(point), "far": eye.distance_to(point) > told["far"], "low": Flight.drop(eye.distance_to(point) if out["by"] == null else out["gone"], told["near"])})
	for mark: Dictionary in marks:
		if is_same(mark["id"], out["by"]):
			out["body"] = mark
			var odds: Array = mark["odds"]
			if not odds.is_empty():
				out["tilt"] = int(odds[1]) - int(odds[2] or out["long"])
				out["zone"] = Hand.zone(mark["radius"], Hand.drift(odds[0], odds[1], odds[2] or out["long"]), me.data["kind"], mark["dex"])
	return out


## The point under the crosshair: beside whoever it passes closest, since only there the way from the eyes
## and the look over the shoulder have to meet, else on the wall behind or as far as it flies. A falling arrow is led
## above the head, so the farther, the wider it is looked for.
func _looked_at(eye: Vector3, origin: Vector3, direction: Vector3, wall: float, marks: Array, told: Dictionary, look_way: Vector3) -> Vector3:
	var best := origin + direction * minf(wall, float(told["far"]) - origin.distance_to(eye))
	var least := INF
	for mark: Dictionary in marks:
		var close := Geometry3D.get_closest_points_between_segments(origin, origin + direction * minf(wall + 0.3, 1000.0), mark["low"], mark["high"])
		var over := maxf(close[0].distance_to(close[1]) - float(mark["radius"]), 0.0)
		var ahead := (close[0] - eye).dot(look_way)
		if ahead < 0.2 or over > Hand.BESIDE + Flight.drop(ahead, told["near"]):
			continue
		var worth := over * 1000.0 + ahead # whom it covers, the nearest of them
		if worth < least:
			least = worth
			best = close[0]
	return best


## The same in the flat picture, where nobody can aim higher or lower: an arrow is led above whatever is pointed at by as much as it falls
## on the way. Pointed at the floor it goes no further than it flies; at somebody out of range the player is told so.
func _led_to(eye: Vector3, aim: Dictionary, told: Dictionary) -> Vector3:
	var point: Vector3 = aim["led"]
	if aim["target"] == 0:
		point = eye + (point - eye).limit_length(float(told["far"]) - 0.1)
	return point + Vector3(0, Flight.drop(eye.distance_to(point), told["near"]), 0)


## The left button is for this foe, whatever is under the crosshair.
func _strikes(aim: Dictionary, me: Node, foe: int) -> void:
	aim["struck"] = foe
	aim["blocked"] = false
	aim.merge(_pointed(me, view.figures[foe]))


## The new way, a rope or a brace is aimed at. At arm's length the blade is for it; far away, behind a
## wall or too hard to cut it does not keep the blade from the foe at hand. What nobody has pointed at
## and the arm does not get to is not aimed at: the old way swings at it through a wall.
func _at_thing(aim: Dictionary, me: Node, blade: bool, pointed: bool) -> void:
	var thing: String = "rope" if aim["rope"] else aim["brace"]
	var spot: Vector3 = C.ROPE_POINT if aim["rope"] else Map.BRACES[thing]["point"]
	var state: Dictionary = me.data
	var beast: String = state["form"]
	var by_hand: bool = (not aim["rope"] or Forms.ALL[beast]["harm"] == "slashing") if beast != "" else Arms.at_thing(state["kind"], state["weapon"], aim["rope"]) != ""
	if by_hand and (Reach.rope(state["pos"]) if aim["rope"] else Reach.thing(state["pos"], spot)) and Reach.ahead(state["pos"], way(), spot) \
			and Landing.clear(view.get_world_3d().direct_space_state, view._eye_at(state), spot):
		aim["thing"] = thing
		aim["blocked"] = false
		aim.merge(_passes(me, spot, Hand.THING, 0, _forgiven(thing)))
		return
	var bow: bool = beast == "" and state["kind"] == "ranger" and not aim["rope"] # an arrow gets to a lock
	var foe := foe_near(me.position) if blade and not bow else 0
	if foe != 0:
		_strikes(aim, me, foe)
	elif not pointed:
		aim.merge({"rope": false, "brace": "", "blocked": false}, true)
	elif (by_hand or blade) and not bow:
		aim["thing"] = ""


## What a press of the left button is for, as the command says it.
static func wish(aim: Dictionary) -> Dictionary:
	if aim.has("shot"):
		var shot: Dictionary = aim["shot"]
		var met: bool = shot["by"] is int and shot["clean"] != ""
		return {"target": shot["by"] if met else 0, "rope": aim["rope"] and not met, "brace": "" if met else aim["brace"], "aim": shot["point"], "moment": shot["tick"]}
	var foe: bool = aim.has("struck")
	return {"target": aim.get("struck", aim["target"]), "rope": aim["rope"] and not foe, "brace": "" if foe else aim["brace"], "aim": aim.get("at", aim["aim"])}


## Where the hero looks, over the floor.
func way() -> Vector3:
	return Vector3(-sin(view._yaw), 0, -cos(view._yaw))


## The mouse has moved: so many radians of the look, to the right and down.
func sway(turn: Vector2) -> void:
	var now := Time.get_ticks_msec()
	_sway = _sway.filter(func(step: Array) -> bool: return now - step[0] <= Hand.SWAY_MSEC)
	_sway.append([now, turn * rad_to_deg(1.0)])


## Where a blow of the left button would come from right now, a key of Hand.STROKES; "" when it is no
## blow at arm's length, and always in the old way.
func stroke(aim: Dictionary) -> String:
	var me: Dictionary = view._my_state()
	if not by_hand() or view.master or me.is_empty() or aim.has("shot"):
		return ""
	# With nobody at hand a ranger shoots, whichever weapon was the last.
	if not aim.has("at") and me["form"] == "" and (me["kind"] == "ranger" or Arms.ALL[Arms.left(me["kind"], me["weapon"])].has("far")):
		return ""
	return swept()


## The side the mouse has just gone to.
func swept() -> String:
	return Hand.stroke(_swayed())


## The side a block raised now goes to, a key of Hand.SIDES or "".
func side() -> String:
	return Hand.side(_swayed())


func _swayed() -> Vector2:
	var sum := Vector2.ZERO
	for step: Array in _sway:
		if Time.get_ticks_msec() - step[0] <= Hand.SWAY_MSEC:
			sum += step[1]
	return sum


func new_way() -> bool:
	return view.client.snap.get("combat", Combat.OLD) == Combat.NEW


## Whether the hero of this window strikes by hand and not by the dice, see core/ways.gd. sort: of the deed. A body the master has taken
## strikes as every foe of the new way.
func by_hand(sort := "attack") -> bool:
	if not new_way():
		return false
	var state: Dictionary = view._my_state()
	return not state.has("ways") or Ways.now(state["ways"], view.client.snap["table"], state["once"], sort) == Ways.HANDS


## Whether the left button would now be a blow at arm's length at this foe: the server chooses the same way.
func _by_hand(me: Node, foe: Node) -> bool:
	if me.data["form"] == "" and me.data["kind"] == "druid": # the staff only under its spell, and all around
		return not view._tome.mine("shillelagh").is_empty() and _lands(me.data["pos"], view._eye_at(me.data), foe, Reach.AROUND)
	if me.data["form"] == "" and me.data["kind"] != "ranger" and Arms.ALL[Arms.left(me.data["kind"], me.data["weapon"])].has("far"):
		return false
	return _lands(me.data["pos"], view._eye_at(me.data), foe)


func _pointed(me: Node, foe: Node) -> Dictionary:
	return _passes(me, foe.position, view._tome._body(foe), int(C.MONSTERS[foe.kind]["dex_save"]), _forgiven(foe.data["id"]))


## How many degrees to each side of the look the arm gets to, when the left button would now be a blow at arm's length; 0.0 when it shoots or
## speaks. aim: from look().
func arm(aim: Dictionary) -> float:
	var me: Dictionary = view._my_state()
	if aim.has("shot") or me.is_empty():
		return 0.0
	if me["form"] != "":
		return Reach.ARC
	if me["kind"] == "druid": # see _by_hand
		return Reach.AROUND if view.figures.has(aim["target"]) and _by_hand(view.figures[view._my_id()], view.figures[aim["target"]]) else 0.0
	if aim.has("at"):
		return Reach.ARC
	if me["kind"] == "ranger":
		return Reach.ARC if not by_hand() and at_blades(me, wish(aim)) else 0.0
	return 0.0 if Arms.ALL[Arms.left(me["kind"], me["weapon"])].has("far") else Reach.ARC


## What the server forgives to a blow of the left button at this foe or thing, [] for whom the hero does not see. id: as in
## the snapshot, see Hand.foretells.
func _forgiven(id: Variant) -> Array:
	return view.client.snap.get("hand", {}).get(id, [])


## The blow of R at whoever leaves, in the words of look(), {} when the hero is not asked about one.
func chased() -> Dictionary:
	var ask: Dictionary = view.client.snap.get("ask", {})
	var me: Node = view.figures.get(view._my_id())
	if ask.get("what", "") != "leaving" or me == null or not view.figures.has(ask["source"]):
		return {}
	var foe: Node = view.figures[ask["source"]]
	return _passes(me, foe.position, view._tome._body(foe), int(C.MONSTERS[foe.kind]["dex_save"]), ask["hand"])


## The crosshair is a line over the floor, beside the hero's own: the blow goes to where it passes
## what stands there, however high or low the player looks. told: what is forgiven, see _forgiven.
func _passes(me: Node, body: Vector3, radius: float, dex: int, told: Array) -> Dictionary:
	var from: Vector3 = view._camera.global_position if view.pointer == null else me.position # the hero himself looks where it points
	var there := from + way() * maxf((body - from).dot(way()), 0.0)
	var at := Vector3(there.x, body.y + 1.0, there.z)
	var off := Hand.aside(me.position, Hand.line(me.position, way(), at), body)
	var out := {"body": body, "at": at, "off": off}
	if not told.is_empty():
		var wide := Hand.half(me.position, body, radius)
		out.merge({"tilt": told[1], "zone": Hand.zone(wide, told[0], me.data["kind"], dex), "clean": Hand.judge(off, wide, told[0], me.data["kind"], dex)})
	return out


## The closest living enemy a blow from here lands on, or 0: neither behind the back nor behind
## a wall. arc: Reach.AROUND for what turns to its target by itself. Where the hand decides, it is
## the one closest to the line of the blow instead.
func foe_near(from: Vector3, arc := Reach.ARC) -> int:
	var eye := from + Vector3(0, Forms.eyes(view._my_state()), 0)
	var best := 0
	var nearest := INF
	for id: int in view.figures:
		var figure: Node = view.figures[id]
		if not view._is_foe(figure) or not _lands(from, eye, figure, arc):
			continue
		var distance: float = Reach.flat(from, figure.position) - view._tome._body(figure)
		if new_way() and arc != Reach.AROUND:
			distance = _pointed(view.figures[view._my_id()], figure)["off"]
		if distance < nearest:
			best = id
			nearest = distance
	return best


## The question the server asks before a blow, with the same answer.
func _lands(from: Vector3, eye: Vector3, foe: Node, arc := Reach.ARC) -> bool:
	return Reach.strikes(view.get_world_3d().direct_space_state, from, eye, way(), foe.position, view._tome._eye(foe), view._tome._body(foe), C.REACH, arc)


## Which of the ranger's blades the server is about to use, or "" for the bow and for others.
func blade_now(aim: Dictionary) -> String:
	var state: Dictionary = view._my_state()
	if state["kind"] != "ranger" or not at_blades(state, wish(aim)):
		return ""
	return "curved" if wish(aim)["rope"] or int(state["combo"]) % 2 == 1 else "straight"


## Whether the ranger's blades get to what is aimed at: the server asks the same of core/reach.gd.
func at_blades(state: Dictionary, aim: Dictionary) -> bool:
	var at: Vector3 = state["pos"]
	if view.figures.has(aim["target"]):
		return _lands(at, view._eye_at(state), view.figures[aim["target"]])
	if aim["rope"]:
		return Reach.rope(at)
	return aim["brace"] != "" and Reach.thing(at, Map.BRACES[aim["brace"]]["point"])


## Whom this ability is for, by the way it is aimed in the table: what the key sends and the
## ring under a spoken word shows. 0: nobody, or the point and the look say it all.
func meant(id: String, aim: Dictionary) -> int:
	match Abilities.ALL[id]["aim"]:
		"foe", "foes":
			return aim["target"]
		"beside":
			return aim["target"] if aim["target"] != 0 else foe_near(view.figures[view._my_id()].position, Reach.AROUND)
		"ally", "friend", "allies":
			return aim["ally"]
		"touch":
			return touched(aim)
		"any":
			return aim["ally"] if aim["ally"] != 0 else aim["target"]
	return 0


## Whom a healing touch is for: the aimed companion, then one lying within reach, then the
## hero, and when the hero is whole, the worst wounded of those within reach.
func touched(aim: Dictionary) -> int:
	if aim["ally"] != 0:
		return aim["ally"]
	var near := lying()
	if near != 0:
		return near
	var mine: Dictionary = view._my_state()
	var best: int = view._my_id()
	if mine["hp"] >= mine["max_hp"]:
		var missing := 0
		for id: int in view.figures:
			var data: Dictionary = view.figures[id].data
			if id != view._my_id() and C.HEROES.has(data["kind"]) and data["hp"] > 0 and data["max_hp"] - data["hp"] > missing and Reach.near(mine["pos"], data["pos"]):
				missing = data["max_hp"] - data["hp"]
				best = id
	return best


## Whom a potion is for: a companion on the floor beside the hero, then the aimed one.
func thirsty(aim: Dictionary) -> int:
	var near := lying()
	return near if near != 0 else aim["ally"]


## A companion on the ground at arm's length, or 0.
func lying() -> int:
	var me: Dictionary = view._my_state()
	for id: int in view.figures:
		var other: Dictionary = view.figures[id].data
		if id != view._my_id() and C.HEROES.has(other["kind"]) and not other["dead"] and other["hp"] <= 0 and Reach.near(me["pos"], other["pos"]):
			return id
	return 0
