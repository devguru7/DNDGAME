extends Node3D
## Moves the player's own body at once, using the same movement code as the server, and
## reconciles with each snapshot by replaying the inputs the server has not seen yet.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Breath := preload("res://sim/breath.gd")

const SNAP_DISTANCE := 1.5

var body: Actor
var _history: Array[Dictionary] = []
var _previous := Vector3.ZERO
var _current := Vector3.ZERO
var _offset := Vector3.ZERO
var _tick := 0
var _seq := 0 # the last input applied
var _rolls: Array[Dictionary] = [] # steps aside the server has not told of yet: "from" which input, "dir", "ticks", "nth" of this body
var _told := 0 # and how many it has told of
var _dash_paid := false
var _dash_from := 0 # the input a dash begins with, until the server tells of it; 0 for none


func active() -> bool:
	return body != null


func clear() -> void:
	if body != null:
		remove_child(body)
		body.queue_free()
		body = null
	_history.clear()
	_rolls.clear()
	_dash_from = 0
	_offset = Vector3.ZERO


func _create(state: Dictionary) -> void:
	body = Actor.new()
	body.setup(state["id"], state["kind"], {"max_hp": state["max_hp"], "name": state["name"], "kin": state.get("kin", ""), "line": state.get("line", "")}, state["pos"])
	body.collision_layer = 0 # it only collides with others, nothing collides with it
	body.yaw = state["yaw"]
	add_child(body)
	_previous = state["pos"]
	_current = state["pos"]


func _copy(state: Dictionary) -> void:
	if body.form != state["form"] or body.large_until != state.get("large", 0): # another size and another pace from this tick on
		body.large_until = state.get("large", 0)
		body.wear(state["form"])
		body.collision_layer = 0
	if body.mount != state["mount"]:
		body.mount = state["mount"]
		body.measure()
	body.position = state["pos"]
	body.hp = state["hp"]
	body.dead = state["dead"]
	body.captured = state.get("captured", false)
	body.prone = state["prone"]
	body.stands_at = state["stands_at"]
	body.windup_until = state["windup"]
	body.dodge_until = state["dodge_until"]
	body.dodge_dir = state["dodge_dir"]
	body.dash_until = state["dash"]
	body.fresh_at = state["fresh"]
	body.gait = state.get("gait", Breath.EVER)
	body.winded = state.get("winded", false)
	body.dash_short = state.get("dash_short", false)
	body.slowed = state["slowed"]
	body.grappling = state["grappling"]
	body.grappled_by = state["grappled"]
	body.exhaustion = state["exhaustion"]
	body.stride_until = state["stride"]
	body.lamed_until = state["lamed"]
	body.haste_until = state["haste"]
	body.heels_until = state["heels"]
	body.pinned_until = state["pinned"]
	body.away_until = state["away"]
	body.flying = state["flying"]
	body.springy = state["springy"]
	body.leaping = state["leaping"]
	body.fears.assign(state["fears"])
	body.ailments.assign((state["ailments"] as Array).map(func(entry: Array) -> Dictionary: return {"kind": entry[0], "until": entry[1], "source": entry[2], "spell": entry[3]}))
	body.falling_until = 1 if state["falling"] else 0


func _apply(input: Dictionary, tick: int) -> void:
	if body.stands_at > 0 and tick >= body.stands_at:
		body.prone = false
		body.stands_at = 0
	if body.windup_until <= tick:
		body.yaw = input["yaw"]
	var move: Vector2 = input["move"]
	body.wish = Vector3(move.x, 0, move.y)
	body.running = input["run"]
	_seq = input["seq"]
	for roll in _rolls: # the later one is over the earlier
		if _seq == roll["from"] and body.gait != Breath.EVER:
			body.fresh_at = Hand.spent(body.fresh_at, tick - 1, Hand.ROLL_BREATH)
		if input["seq"] >= roll["from"] and input["seq"] < roll["from"] + roll["ticks"]:
			body.dodge_until = tick
			body.dodge_dir = roll["dir"]
			body.leaping = roll["ticks"] == C.LEAP_TICKS
	if _dash_from > 0 and input["seq"] >= _dash_from:
		if _seq == _dash_from and not _dash_paid:
			body.fresh_at = Hand.spent(body.fresh_at, tick - 1, Hand.DASH_BREATH)
		body.dash_until = maxi(body.dash_until, tick + 1)
		body.dash_short = false
	body.move_tick(tick)


## One local tick, right after the input has been sent.
func push(seq: int, move: Vector2, yaw: float, running: bool) -> void:
	if body == null or seq == 0:
		return
	var input := {"seq": seq, "move": move, "yaw": yaw, "run": running}
	_history.append(input)
	while _history.size() > 90:
		_history.pop_front()
	_tick += 1
	_previous = body.position
	_apply(input, _tick)
	_current = body.position


## The tick of the server in which what is pressed now will be done: right after the last step sent, however long that takes
## to get there and however many wait before it.
func comes_at() -> int:
	return _tick


func start_dodge(next_seq: int, direction: Vector3) -> void:
	_rolls.append({"from": next_seq, "dir": direction, "ticks": C.LEAP_TICKS if body != null and body.springy else C.DODGE_TICKS, "nth": _told + _rolls.size() + 1})


## paid: it grows out of a roll, which has taken the breath.
func start_dash(next_seq: int, paid := false) -> void:
	_dash_from = next_seq
	_dash_paid = paid


## The tick the breath will be whole again at, with the rolls the server has not told of yet: reckoned at comes_at().
func fresh() -> int:
	return body.fresh_at + _rolls.filter(func(roll: Dictionary) -> bool: return roll["from"] > _seq).size() * Hand.ROLL_BREATH


## For how many ticks the run key does nothing yet.
func run_left() -> float:
	return Hand.run_left(body.fresh_at, _tick, body.winded, body.dash_until) if body.gait == Breath.HARD else 0.0


## The steps aside begun here that the server has not told of yet.
func pending() -> int:
	return _rolls.size()


## state: own actor from the snapshot; acknowledged: last input the server has applied.
func reconcile(state: Dictionary, snapshot_tick: int, acknowledged: int) -> void:
	if body == null:
		_create(state)
	var before := body.position
	while not _history.is_empty() and _history[0]["seq"] <= acknowledged:
		_history.pop_front()
	_copy(state)
	_told = state["rolls"]
	_rolls = _rolls.filter(func(roll: Dictionary) -> bool: return roll["nth"] > _told and acknowledged < roll["from"] + roll["ticks"])
	if state["dash"] > snapshot_tick or acknowledged >= _dash_from + C.DODGE_TICKS: # it runs, or was refused
		_dash_from = 0
	_tick = snapshot_tick
	for input in _history:
		_tick += 1
		_apply(input, _tick)
	var difference := before - body.position
	# Small disagreements are smoothed away; shoves and teleports are shown at once.
	_offset += difference
	_previous -= difference
	_current = body.position
	if _offset.length() > SNAP_DISTANCE:
		_offset = Vector3.ZERO
		_previous = _current


## Position to draw, between the last two predicted ticks.
func visual(fraction: float, delta: float) -> Vector3:
	_offset *= exp(-delta * 10.0)
	return _previous.lerp(_current, clampf(fraction, 0.0, 1.0)) + _offset
