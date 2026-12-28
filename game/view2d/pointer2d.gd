extends Node
## What the pointer of the mouse means in the flat picture. The hero turns to it by himself, and whatever is aimed goes to what lies
## under it: the uppermost figure, the arrow of a foe past the edge (far2d.gd), else the floor. A blow and a shot go at the height of the
## chest, where whoever stands is drawn over his own feet (Token.chest), so they pass right under the pointer; what acts at a place
## acts on the floor under it. It says no more than the crosshair of
## the 3D window does: nobody is under it whom the hero's eyes would not find there. view/aiming.gd asks here instead of its camera, and
## the server decides as ever.

const C := preload("res://core/config.gd")
const Flight := preload("res://core/flight.gd")
const Forms := preload("res://core/forms.gd")
const Hand := preload("res://core/hand.gd")
const Landing := preload("res://core/landing.gd")
const Map := preload("res://core/map.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const CHEST := 1.2 # metres over the floor a blow or a shot at nobody goes to
const AHEAD := 5.0 # metres before the hero it goes to while the pointer says nothing
const LEAST := 0.3 # metres to what is pointed at: nearer than this there is no telling which way it is
const BURIED := 0.3 # metres a lock may be within its wall and still be seen
const SWEEP := 8.0 # degrees of the look, as core/hand.gd counts them for a stroke, in one metre the pointer goes over the floor

var view: Node
var at := Vector2.INF # where it is in the window, once it has moved
## What is under it now: "target", "ally": of whom, 0 for nobody; "floor": the place on the floor; "aim": the point a command
## sends, on the body or over the floor; "led": where a blow or a shot is to pass, never behind the hero; "level": that place, whoever stands beside it.
var found: Dictionary = {}

var frozen := false # the mouse chooses something else, and he goes on looking there
var keeps := 0 # a small game is on about this foe: the hero goes on looking at him, wherever the pointer is
var bent := Callable() # a gesture leads the place itself: takes where the mouse is, gives where it points
var _busy := false # a panel is under it, and what the mouse did there was for the panel


func _init(game_view: Node) -> void:
	view = game_view


## Before the panels take it: the pointer is somewhere even when it is over one of them.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse and not frozen:
		at = event.position if not bent.is_valid() else bent.call(event.position)
		_busy = true # until no panel has kept it, see passed()


## No panel has kept what the mouse did last.
func passed() -> void:
	_busy = false


## It has just come from a panel to the hero, and has not moved yet: another panel may still lie under it.
func handed() -> void:
	_busy = view.get_viewport().gui_get_hovered_control() != null


## The place for a mark: whoever is pointed at, one far away by his arrow too, else the floor there.
func spot(at_screen: Vector2) -> Vector3:
	if leads():
		look()
		if found.get("target", 0) != 0:
			return view.figures[found["target"]].position
	return view.world2d.to_world(at_screen)


## Whether the hero is led by it.
func leads() -> bool:
	return at.is_finite() and not _busy and view._has_mouse() and view._controls_body()


## Every frame, and again at a press: finds what is under the pointer and turns the hero to it. The hero himself is no way to turn.
func look() -> void:
	var me: Node3D = view.figures.get(view._my_id())
	if me == null or me.data.is_empty():
		found = {}
		return
	var spot := _floor(me) if leads() else _before(me)
	found = {"target": 0, "ally": 0, "floor": spot, "aim": spot + Vector3(0, CHEST, 0)}
	found["level"] = _place(me, Token.chest()) if leads() else spot
	found["led"] = found["level"] + Vector3(0, CHEST, 0)
	var on_me := not leads()
	if leads():
		_figures(me)
		on_me = found["target"] == 0 and me.token.covers(view.world2d.on_ground(at))
	var way := Vector2(found["led"].x - me.position.x, found["led"].z - me.position.z)
	if keeps != 0:
		if view._games.busy() and view.figures.has(keeps):
			way = Vector2(view.figures[keeps].position.x - me.position.x, view.figures[keeps].position.z - me.position.z)
		else:
			keeps = 0
	if (not on_me or keeps != 0) and way.length() > LEAST:
		view._yaw = atan2(-way.x, -way.y)
	else:
		found["led"] = _before(me) + Vector3(0, CHEST, 0)


## Whether a thing this wide lies under the pointer, in the sight of the hero.
func is_on(thing: Vector3, wide: float) -> bool:
	if found.is_empty() or not leads() or Vector2(thing.x - found["level"].x, thing.z - found["level"].z).length() >= wide:
		return false
	var hit := _ray(_eye(), thing)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(thing) < BURIED


## A movement of the mouse as a stroke, for Aiming.sway: to the right hand of the hero, and towards him, which is down from above. So a
## stroke is the same whichever way he looks, and at the edge of the window only the way out of it is closed: that is a thrust anyway.
func sweep(moved: Vector2) -> Vector2:
	var over: Vector2 = view.world2d.over_floor(moved)
	var yaw: float = view._yaw
	return Vector2(over.dot(Vector2(cos(yaw), -sin(yaw))), -over.dot(Vector2(-sin(yaw), -cos(yaw)))) * deg_to_rad(SWEEP)


## Where on this body the hero's eyes get to: its middle, else what is seen of it over a rail or under a beam; INF for nothing at all.
func sees(figure: Node3D) -> Vector3:
	var body := Flight.body(0, figure.kind, figure.position, figure.data["prone"]) if C.MONSTERS.has(figure.kind) \
		else Flight.figure(0, figure.position + Vector3(0, 0.1, 0), Forms.height(figure.data) - 0.2, figure.data["prone"], 0.0)
	var low: Vector3 = body["low"]
	var high: Vector3 = body["high"]
	for point: Vector3 in [low.lerp(high, 0.5), high, high + Vector3(0, body["radius"] * 0.7, 0), low]:
		if Landing.clear(view.get_world_3d().direct_space_state, _eye(), point):
			return point
	return Vector3.INF


## The foe and the friend under the pointer: each kind has its uppermost one, for a key knows by itself which of the two it is for.
func _figures(me: Node3D) -> void:
	var place: Vector2 = view.world2d.on_ground(at)
	var foe := _uppermost(view._aiming.foes(me), place)
	var chest := sees(view.figures[foe]) if foe != 0 else Vector3.INF
	if chest.is_finite():
		var part: Vector2 = view.figures[foe].token.part(place)
		found.merge({"target": foe, "aim": chest + Vector3(part.x, 0, part.y)}, true)
	elif foe != 0 and view.figures[foe].token.visible:
		found["hidden"] = true # drawn, and behind a wall
	var friend := _uppermost(view._aiming.friends(), place)
	if friend != 0 and sees(view.figures[friend]).is_finite():
		found["ally"] = friend
	if found["target"] == 0 and found["ally"] == 0:
		foe = view.far.under(at)
		chest = sees(view.figures[foe]) if view.figures.has(foe) else Vector3.INF
		if chest.is_finite():
			var way := Vector3(found["floor"].x - me.position.x, 0, found["floor"].z - me.position.z).normalized()
			var there := me.position + way * Vector2(chest.x - me.position.x, chest.z - me.position.z).length()
			found.merge({"target": foe, "aim": Vector3(there.x, chest.y, there.z)}, true)
	found["led"] = found["aim"] if found["target"] != 0 else _beside(me)


func _uppermost(ids: Array, place: Vector2) -> int:
	var best := 0
	for id: int in ids:
		var token: Node2D = view.figures[id].token
		if token.covers(place) and (best == 0 or token.is_over(view.figures[best].token)):
			best = id
	return best


## What passes under the pointer; close beside a foe, at the height of that foe, wherever the floor itself is: at the edge of the gallery
## a shot that passes close is still forgiven on both sides. And as far aside of him as it is from where his middle is drawn.
func _beside(me: Node3D) -> Vector3:
	var point: Vector3 = found["led"]
	var least := Hand.BESIDE
	for id: int in view._aiming.foes(me):
		var foe: Node3D = view.figures[id]
		var place := _place(me, foe.token.lift())
		var gap: float = Vector2(foe.position.x - place.x, foe.position.z - place.z).length() - foe.radius
		if gap < least:
			var chest := sees(foe)
			if chest.is_finite():
				least = gap
				point = Vector3(place.x, chest.y, place.z)
	return point


## The place of the floor under it, as far from the hero as it is from where he is drawn: a body is drawn at a whole pixel, and a still
## mouse does not make him tremble as he walks.
func _floor(me: Node3D) -> Vector3:
	return _place(me, 0.0)


## The same place when what is under the pointer is drawn so many pixels over the floor.
func _place(me: Node3D, lift: float) -> Vector3:
	var off: Vector2 = (view.world2d.on_ground(at) + Vector2(0, lift) - World.whole(World.spot(me.position)) - Token.MIDDLE) / World.METRE
	var spot := me.position + Vector3(off.x, 0, off.y)
	return Vector3(spot.x, Map.height_at(spot.x, spot.z), spot.z)


## Before the hero, on the floor there.
func _before(me: Node3D) -> Vector3:
	var spot: Vector3 = me.position + view._aiming.way() * AHEAD
	return Vector3(spot.x, Map.height_at(spot.x, spot.z), spot.z)


func _eye() -> Vector3:
	var me: Node3D = view.figures[view._my_id()]
	return me.position + Vector3(0, Forms.eyes(me.data), 0)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return view.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, C.SOLID))
