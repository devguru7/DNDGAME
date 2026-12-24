extends RefCounted
## What the player's hero is aimed at: the body, the rope or the brace under the crosshair, what
## a blade finds by itself beside it, and whom a touch or a potion is for. Only a hint and the
## words of a command: the server checks reach and line of fire again, by the same core/reach.gd.
## What to do with it and which key does it is controls.gd's.

const C := preload("res://core/config.gd")
const Abilities := preload("res://core/abilities.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Cover := preload("res://core/cover.gd")
const Forms := preload("res://core/forms.gd")
const Hand := preload("res://core/hand.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")

var view: Node
var _sway: Array = [] # the last movements of the mouse: [msec, degrees over the screen]


func setup(game_view: Node) -> void:
	view = game_view


## {"target": a foe, "ally", "rope", "brace", "aim": the point, "blocked": a wall is before it,
## "cover": what it gives, once somebody is aimed at. In the new way of fighting, for a blow at
## arm's length: "struck": whom it is for, "at": the point
## it goes to, "off": degrees aside from the middle of the body; and only of a foe the hero sees "zone":
## its borders (Hand.zone), "tilt": 1 with advantage, -1 with disadvantage, "clean": how it lands, "" past the zone}.
func look() -> Dictionary:
	var aim := {"target": 0, "ally": 0, "rope": false, "brace": "", "aim": Vector3.ZERO, "blocked": false}
	var me: Node = view.figures.get(view._my_id())
	if me == null or view.master:
		return aim
	var origin: Vector3 = view._camera.global_position
	var direction: Vector3 = -view._camera.global_basis.z
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	# Both cameras reach equally far: distances count from the hero, not from the lens.
	var behind := origin.distance_to(me.position + Vector3(0, Forms.eyes(me.data) + 0.1, 0))
	var beast: String = me.data.get("form", "")
	var sight := float(Arms.ALL["shortbow"]["far"]) + behind
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * sight, C.SOLID))
	aim["aim"] = origin + direction * (40.0 + behind) if wall.is_empty() else wall["position"]
	var end := origin + direction * (sight if wall.is_empty() else origin.distance_to(wall["position"]) + 0.3)
	var goal := Vector3.ZERO
	var nearest := INF
	for id: int in view.figures:
		var figure: Node = view.figures[id]
		if not view._is_foe(figure) or not figure.visible and me.position.distance_to(figure.position) > C.EARSHOT: # in magical darkness only the nearest are heard
			continue
		var body: Dictionary = C.MONSTERS[figure.data["kind"]]
		var top: float = 3.0 if figure.data["kind"] == "keeper" else 1.8
		var near := Geometry3D.get_closest_points_between_segments(origin, end, figure.position + Vector3(0, 0.3, 0), figure.position + Vector3(0, top, 0))
		if near[0].distance_to(near[1]) < float(body["radius"]) + 0.15 and origin.distance_to(near[0]) < nearest:
			nearest = origin.distance_to(near[0])
			aim["target"] = id
			goal = figure.position + Vector3(0, 1.5, 0)
	var closest := INF
	for id: int in view.figures:
		var figure: Node = view.figures[id]
		if id == view._my_id() or C.MONSTERS.has(figure.data.get("kind", "")) or figure.data["dead"] or view._pets.underfoot(figure):
			continue
		var low: bool = figure.data["prone"]
		var small: bool = figure.kind == "familiar" # looked straight at, or it is not meant
		var near := Geometry3D.get_closest_points_between_segments(origin, end, figure.position + Vector3(0, 0.2, 0), figure.position + Vector3(0, 0.4 if low else Forms.height(figure.data), 0))
		if small:
			var middle: Vector3 = figure.eyes_at(0.2)
			near = PackedVector3Array([Geometry3D.get_closest_point_to_segment(middle, origin, end), middle])
		if near[0].distance_to(near[1]) < (0.3 if small else 1.0 if low else 0.6) and origin.distance_to(near[0]) < closest:
			closest = origin.distance_to(near[0])
			aim["ally"] = id
	var mission: Dictionary = view.client.snap.get("mission", {})
	var braces: Dictionary = mission.get("braces", {})
	var rope_there: bool = view.client.snap.get("cargo", "") == "intact"
	var arm := Arms.left(me.data["kind"], me.data["weapon"]) if beast == "" else ""
	var picks: bool = me.data["kind"] == "ranger" # between blade and bow, by the distance
	var spoken: bool = arm != "" and Arms.ALL[arm].has("save") # holy light and words ignore cover and hemp
	var hemp: bool = Forms.ALL[beast]["harm"] == "slashing" if beast != "" else not spoken and Arms.ALL[arm]["harm"] != "bludgeoning" # fists and a bite in passing cannot hurt it either
	if aim["target"] == 0 and rope_there and hemp and Geometry3D.get_closest_point_to_segment(C.ROPE_POINT, origin, end).distance_to(C.ROPE_POINT) < 0.55:
		aim["rope"] = true
		goal = C.ROPE_POINT
	if aim["target"] == 0 and not aim["rope"]:
		for id: String in braces:
			var point: Vector3 = Map.BRACES[id]["point"]
			if braces[id] > 0 and Geometry3D.get_closest_point_to_segment(point, origin, end).distance_to(point) < 0.45:
				aim["brace"] = id
				goal = point
	# A blade also finds by itself what it reaches in front of the hero.
	var blade: bool = beast != "" or picks or not Arms.ALL[arm].has("far")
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
	if new_way() and aim["target"] != 0:
		var struck: int = aim["target"] if _by_hand(me, view.figures[aim["target"]]) else 0
		if struck == 0 and blade and not picks: # somebody far away stands behind the one at hand
			struck = foe_near(me.position)
		if struck != 0:
			aim["struck"] = struck
			aim["blocked"] = false
			aim.merge(_pointed(me, view.figures[struck]))
		if struck != 0 or blade and not picks: # nothing to hide behind from a blade but a wall
			aim["cover"] = 0
	return aim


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
	if not new_way() or view.master or me.is_empty():
		return ""
	# With nobody at hand a ranger shoots, whichever weapon was the last.
	if not aim.has("struck") and me["form"] == "" and (me["kind"] == "ranger" or Arms.ALL[Arms.left(me["kind"], me["weapon"])].has("far")):
		return ""
	var sum := Vector2.ZERO
	for step: Array in _sway:
		if Time.get_ticks_msec() - step[0] <= Hand.SWAY_MSEC:
			sum += step[1]
	return Hand.stroke(sum)


func new_way() -> bool:
	return view.client.snap.get("combat", Combat.OLD) == Combat.NEW


## Whether the left button would now be a blow at arm's length at this foe: the server chooses the same way.
func _by_hand(me: Node, foe: Node) -> bool:
	if me.data["form"] == "" and me.data["kind"] == "druid": # the staff only under its spell, and all around
		return not view._tome.mine("shillelagh").is_empty() and _lands(me.data["pos"], view._eye_at(me.data), foe, Reach.AROUND)
	if me.data["form"] == "" and me.data["kind"] != "ranger" and Arms.ALL[Arms.left(me.data["kind"], me.data["weapon"])].has("far"):
		return false
	return _lands(me.data["pos"], view._eye_at(me.data), foe)


## The crosshair is a line over the floor, beside the hero's own: the blow goes to where it passes
## this foe, however high or low the player looks.
func _pointed(me: Node, foe: Node) -> Dictionary:
	var from: Vector3 = view._camera.global_position
	var there := from + way() * maxf((foe.position - from).dot(way()), 0.0)
	var at := Vector3(there.x, foe.position.y + 1.0, there.z)
	var off := Hand.aside(me.position, Hand.line(me.position, way(), at), foe.position)
	var out := {"at": at, "off": off}
	var told: Array = view.client.snap.get("hand", {}).get(foe.data["id"], []) # nothing of whom the hero does not see
	if not told.is_empty():
		var wide := Hand.half(me.position, foe.position, view._tome._body(foe))
		var dex := int(C.MONSTERS[foe.kind]["dex_save"])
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
	if state["kind"] != "ranger" or not at_blades(state, aim):
		return ""
	return "curved" if aim["rope"] or int(state["combo"]) % 2 == 1 else "straight"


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
