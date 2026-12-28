extends Node2D
## What a blow does to the flat picture around the bodies: the picture shakes and dust rises from the floor; and whoever has struck stops for a
## moment with whoever is struck. What it does to that body is struck2d.gd, how much of everything is feel2d.gd. It only listens to
## what the server tells and looks at the bodies. Of whoever the player does not see there is nothing here either.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Feel := preload("res://view2d/feel2d.gd")
const Settings := preload("res://view/settings.gd")
const Art := preload("res://view2d/art2d.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

const HIGH := 0.3 # metres over the floor one has to have been in a leap, to come down from it
const LOW := 0.05 # and it is down again
const TIP := 0.85 # of the length of a blade: where it meets the floor
const AGAIN := 0.35 # seconds from one roll of a body to the next: a snapshot may tell of the same one once more

var view: Node
var shaken := 0.0 # how strongly, now
## Where dust is: {"kind": a word of Feel.DUST, "at": in the picture, "turn", "left": seconds}.
var clouds: Array[Dictionary] = []

var _late := 0.0 # seconds the blow that is told of now is seen to land after it
var _coming: Array[Array] = [] # shakes that wait for theirs: [seconds, strength]
var _jerk := 0.0 # seconds until the next
var _turn := 0.0 # which way it was
var _shift := Vector2.ZERO
var _known: Dictionary = {} # figure -> {"up": whether it is in a leap, "roll": whether in one or how many there were, "wait": seconds}


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 3 # after the bodies
	view.world2d.ground.add_child(self)
	view.world2d.ground.move_child(self, 1) # right on the floor, under every danger


## The strongest one counts: a crowd of blows shakes no more than the hardest of them. The game asks only when the player wants it.
func shake(strength: float) -> void:
	if _late > 0.0:
		_coming.append([_late, strength])
	else:
		shaken = clampf(strength, shaken, 1.0)


## Seconds the blow that was told of last is seen to land after that.
func late() -> float:
	return _late


func tell(event: Dictionary) -> void:
	var data: Dictionary = event["data"]
	_late = 0.0
	match event["kind"]:
		"attack", "blocked", "whiff":
			_land(event["kind"], data)
		"windup", "aim", "leap", "wave_warning", "harpoon_warning":
			if view.figures.has(data["actor"]):
				view.figures[data["actor"]].token.motion.special = {"wave_warning": "wave", "harpoon_warning": "harpoon"}.get(event["kind"], "")
	match event["kind"]:
		"attack":
			var target: Node3D = _seen(data["target"])
			if data["hit"] and target != null:
				_meets(_seen(data["actor"]), data.get("move", ""), data.get("stroke", ""))
				if data["target"] != view._my_id(): # that one is in game_view.gd
					view._jolt(target.position, Feel.SHAKES["mine" if data["actor"] == view._my_id() else "others"])
		"blocked":
			var hero: Node3D = _seen(data["actor"])
			if data["kept"] and hero != null:
				_meets(_seen(data["source"]), "", "")
				view._jolt(hero.position, Feel.SHAKES["block" if data["actor"] == view._my_id() else "others"])
		"whiff":
			var actor: Node3D = _seen(data["actor"])
			if actor != null and not data.get("met", false) and data.get("stroke", "") in ["", "over"]: # one from the side goes through the air
				var arm: Vector2 = actor._arm(data.get("move", ""), data.get("stroke", ""))
				if arm != Vector2.ZERO:
					var yaw: float = actor.seen_yaw()
					var at := actor.position + Vector3(-sin(yaw), 0, -cos(yaw)) * arm.x * TIP
					if absf(Map.height_at(at.x, at.z) - Map.height_at(actor.position.x, actor.position.z)) < 0.5:
						dust("blow", at)
		"cargo_hit":
			dust("cargo", C.CARGO_CENTER)


## Both of the two wait for the frame of the strip that lands, so all the rest of this event waits with them.
func _land(kind: String, data: Dictionary) -> void:
	var source: Node3D = _seen(data["source" if kind == "blocked" else "actor"])
	if source == null:
		return
	var own: bool = source.own and source.predicted and not data.get("series", false)
	if kind == "whiff":
		if own:
			source.token.motion.answered()
		return
	if source._arm(data.get("move", ""), data.get("stroke", "")) == Vector2.ZERO:
		return
	_late = source.token.motion.contact(data.get("move", ""), data.get("stroke", ""), own)
	source.expect(_late)
	var target: Node3D = _seen(data["actor" if kind == "blocked" else "target"])
	if target != null:
		target.expect(_late)


func dust(kind: String, at: Vector3) -> void:
	if not Map.walkable(at.x, at.z): # there is none over the water
		return
	if clouds.size() >= Feel.DUST_MOST:
		clouds.pop_front()
	clouds.append({"kind": kind, "at": World.whole(World.spot(at)) + Token.MIDDLE, "turn": at.x * 5.0 + at.z * 3.0, "left": Feel.DUST_LASTS})


## This body, when the player sees it.
func _seen(id: Variant) -> Node3D:
	var figure: Node3D = view.figures.get(id) if id is int else null
	return figure if figure != null and figure.visible else null


## The blade of whoever has struck waits on the body it has met; a shot has left the hands long ago.
func _meets(source: Node3D, move: String, stroke: String) -> void:
	if source != null and source._arm(move, stroke) != Vector2.ZERO:
		source.hold()


func _process(delta: float) -> void:
	_late = 0.0
	_follow(delta)
	for one in _coming:
		one[0] -= delta
		if one[0] <= 0.0:
			shake(one[1])
	_coming = _coming.filter(func(one: Array) -> bool: return one[0] > 0.0)
	shaken = maxf(0.0, shaken - delta * Feel.SHAKE_FADES)
	_jerk -= delta
	var far := minf(roundf(shaken * Feel.SHAKE), Feel.SHAKE_MOST) if Settings.read("shake") else 0.0
	if far == 0.0:
		_shift = Vector2.ZERO
		_jerk = 0.0
	elif _jerk <= 0.0:
		_jerk = Feel.SHAKE_STEP
		_turn = fposmod(_turn + 2.4, TAU) # never the same way twice running
		_shift = (Vector2.from_angle(_turn) * far).round()
	view.world2d.shake(_shift)
	if not clouds.is_empty():
		for cloud in clouds:
			cloud["left"] -= delta
		clouds = clouds.filter(func(cloud: Dictionary) -> bool: return cloud["left"] > 0.0)
		queue_redraw() # and once more when it is over


## Who has begun to roll and who has come down from a leap.
func _follow(delta: float) -> void:
	var before := _known
	_known = {}
	for id: int in view.figures:
		var figure: Node3D = view.figures[id]
		if figure.data.is_empty():
			continue
		var own: bool = id == view._my_id() and view._predictor.active()
		var roll: Variant = view._predictor.body.dodge_until >= view._predictor.comes_at() if own else int(figure.data.get("rolls", 0))
		var was: Dictionary = before.get(id, {"up": false, "roll": roll, "wait": 0.0})
		var wait: float = was["wait"] - delta
		var same: bool = typeof(roll) == typeof(was["roll"]) # or the hero has only just come into the player's hands
		if same and (roll and not was["roll"] if own else roll > was["roll"]) and wait <= 0.0:
			wait = AGAIN
			figure.roll()
			if figure.visible:
				dust("roll", figure.position)
		var up: bool = figure.hop > (LOW if was["up"] else HIGH)
		if was["up"] and not up and figure.visible:
			dust("leap", figure.position)
			view._jolt(figure.position, Feel.SHAKES["leap"])
		_known[id] = {"up": up, "roll": roll, "wait": wait}


func _draw() -> void:
	var strip := Art.strip("fx/dust")
	for cloud in clouds:
		var gone: float = 1.0 - cloud["left"] / Feel.DUST_LASTS
		if not strip.is_empty():
			var puffs: int = maxi(1, int(Feel.DUST[cloud["kind"]][0]) / 3)
			var frame: Vector2 = strip["frame"]
			for i in puffs:
				var off := Vector2.from_angle(cloud["turn"] + TAU * i / puffs) * Vector2(1.0, 0.7) * float(Feel.DUST[cloud["kind"]][1]) * ease(gone, 0.4) * (0.0 if puffs == 1 else 1.0)
				draw_texture_rect_region(strip["picture"], Rect2((cloud["at"] + off - frame / 2.0).round(), frame), Rect2(Vector2(frame.x * Art.frame_at(strip, gone * strip["begins"][-1]), 0), frame))
			continue
		var pieces: int = Feel.DUST[cloud["kind"]][0]
		for i in pieces:
			var way := Vector2.from_angle(cloud["turn"] + TAU * i / pieces) * Vector2(1.0, 0.7)
			var at: Vector2 = cloud["at"] + way * float(Feel.DUST[cloud["kind"]][1]) * ease(gone, 0.4) * (1.0 if i % 2 == 0 else 0.7)
			draw_rect(Rect2(at.floor() - Vector2.ONE, Vector2.ONE * (3.0 if gone < 0.5 else 2.0)), Color(Token.PALE if i % 3 != 0 else Token.DEAD, Feel.DUST_SEEN * (1.0 - gone)))
