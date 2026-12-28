extends "res://view/body.gd"
## A body in the flat picture. It goes and answers like the carved figure of view/figure.gd, for both inherit view/body.gd; there is
## nothing to see at the place itself. What is seen is token2d.gd in the world and nameplate2d.gd over it: they belong to this body,
## look at it every frame and go when it goes. Blows and blocks are drawn by gesture2d.gd; the gestures of spells are not shown yet: docs/2d/TASKS_2D.md, П7.

const Arms := preload("res://core/arms.gd")
const Reach := preload("res://core/reach.gd")
const World := preload("res://view2d/world2d.gd")
const Feel := preload("res://view2d/feel2d.gd")
const Token := preload("res://view2d/token2d.gd")
const Nameplate := preload("res://view2d/nameplate2d.gd")

var token: Token
var plate: Nameplate
var will := -1 # of a boss: how often it may still turn a save; -1 for everybody else

var _world: World
var _heading := 0.0 # of a bird
var _due := 0.0 # seconds until a blow it has been told of is seen to land
var _landing: Array[Callable] = [] # and what is to be shown then


func _init(world: World) -> void:
	_world = world


func build(actor_kind: String, outfit := "", beast := "", blood := "", chosen := "") -> void:
	super(actor_kind, outfit, beast, blood, chosen)
	_winged = Pets.winged(kind, look)
	token = Token.new(self)
	_world.bodies.add_child(token)
	plate = Nameplate.new(self, token, _world)
	_world.words.add_child(plate)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for picture: Variant in [token, plate]:
			if is_instance_valid(picture): # the whole world may have gone first
				picture.set_process(false) # it would look for its body once more
				picture.queue_free()


func is_carved() -> bool:
	return token != null and token.art != null


## Whatever has hurt it: a blow is told of at once, all the rest is seen by its hit points.
func apply(state: Dictionary) -> void:
	var before: int = data.get("hp", 0)
	super(state)
	if token != null and state["hp"] < before:
		when_it_lands(token.struck.flash)


func show_will(boss: bool, left: int) -> void:
	will = left if boss and not own and not data["dead"] and not data.get("captured", false) else -1


## The blow that is told of now will land in so many seconds, or with one that is on its way already: a crowd of them does not put off the first.
func expect(seconds: float) -> void:
	if _due <= 0.0:
		_due = seconds


func due() -> float:
	return _due


func when_it_lands(deed: Callable) -> void:
	if _due > 0.0:
		_landing.append(deed)
	else:
		deed.call()


func _land(delta: float) -> void:
	_due = maxf(0.0, _due - delta)
	if _due > 0.0 or _landing.is_empty():
		return
	var deeds := _landing
	_landing = []
	if visible: # nobody has seen it land
		for deed in deeds:
			deed.call()


func _process(delta: float) -> void:
	_land(delta)
	if data.is_empty():
		return
	if not predicted and not led:
		trail(delta)
	_lead_steed()
	if _winged:
		_heading = lerp_angle(_heading, _soar(delta), 1.0 - exp(-delta * 9.0))


## Where it is drawn and where it looks: for a bird not where the server has it.
func seen_at() -> Vector3:
	return _air if _winged and _air != Vector3.INF else global_position


func seen_yaw() -> float:
	return _heading if _winged else global_rotation.y


## Metres between the feet and the floor.
func above() -> float:
	return 0.0 if is_down() else maxf(0.0, lift + hop + saddle + seen_at().y - global_position.y)


# --- gestures ------------------------------------------------------------------------------------

func swing(move := "", stroke := "", falls := false) -> void:
	for echo in echoes:
		echo.swing(move, stroke, falls)
	var arm := _arm(move, stroke)
	if arm != Vector2.ZERO:
		token.gesture.swing(arm.x, arm.y, stroke)
	else:
		token.gesture.raised = 0.0
	token.motion.swing(move, token.gesture.stroke if arm != Vector2.ZERO else "", arm != Vector2.ZERO, own and predicted or falls)


## One's own has begun on the press, and only now it is known what is in it.
func smite(_what: String, stroke := "") -> void:
	if token.gesture.swinging <= 0.0:
		swing("", stroke)
	token.gesture.color = token.gesture.LIGHT


func falls_for() -> float:
	return token.motion.lead_of(data.get("side", ""))


func windup(seconds: float) -> void:
	var arm := _arm("", "")
	if arm != Vector2.ZERO:
		token.gesture.rise(arm.x, arm.y, seconds)
	token.motion.rise(seconds)


func keep_up(seconds: float) -> void:
	if token.gesture.raised > 0.0:
		token.gesture.raised = maxf(token.gesture.raised, seconds)
	token.motion.keep_up(seconds)


func cast(_clip := "") -> void:
	for echo in echoes:
		echo.cast()
	token.motion.cast()


func roll() -> void:
	token.motion.roll()


func flinch() -> void:
	when_it_lands(token.motion.struck)


func block() -> void:
	token.gesture.guard()
	token.motion.guard()


func defend() -> void:
	block()


func met(how: String, from: Vector3) -> void:
	when_it_lands(_met.bind(how, position - from))


## off: from where the blow has come from to here, as it was when it was told: it goes that way though the body has gone on since.
func _met(how: String, off: Vector3) -> void:
	token.gesture.met(how, position - off)
	if not Feel.FLY.has(how): # it has gone past
		return
	_still()
	if how == "hit":
		token.struck.flash()
		token.motion.struck()
	if not is_down():
		token.struck.fly(World.spot(off), Feel.FLY[how] * clampf(C.ACTOR_RADIUS / radius, Feel.FLY_LEAST, 1.0))


## The blow of this body meets somebody.
func hold() -> void:
	when_it_lands(_lands)


func _lands() -> void:
	token.motion.land()
	_still()


## The still frame of a blow, of whoever strikes and of whoever is struck.
func _still() -> void:
	if token.struck.stop():
		token.gesture.stop(Feel.STOP)
		token.motion.stop(Feel.STOP)


## Of a blow at arm's length: how many metres the blade gets and how many degrees to each side; ZERO when this is a shot or a spell. move, stroke:
## as for swing().
func _arm(move: String, stroke: String) -> Vector2:
	if C.MONSTERS.has(kind):
		var blow: Dictionary = C.MONSTERS[kind]["moves"]["attack"]
		return Vector2.ZERO if blow.has("stand") else Vector2(blow["length"], blow["angle"] / 2.0)
	var shoots: bool = move in ["shoot", "beam", "ray"]
	if stroke == "" and form == "" and C.HEROES.has(kind) and not shoots:
		match kind:
			"ranger": # only a blade has a name
				shoots = move == ""
			"priest": # the mace is out for whoever walks away
				shoots = data.get("react", "") != "on"
			_:
				shoots = Arms.ALL.get(Arms.left(kind, data.get("weapon", "")), {"far": 0.0}).has("far")
	return Vector2.ZERO if shoots else Vector2(C.REACH, Reach.ARC)
