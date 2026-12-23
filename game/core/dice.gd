extends RefCounted
## Server-owned dice. Tests may queue exact faces; a normal match never does.

var _rng := RandomNumberGenerator.new()
var _queue: Array[int] = []


func _init() -> void:
	_rng.randomize()


func script_faces(faces: Array) -> void:
	for face: Variant in faces:
		_queue.append(int(face))


## A loaded game continues the same sequence of rolls.
func save_state() -> Dictionary:
	return {"seed": _rng.seed, "state": _rng.state}


func load_state(saved: Dictionary) -> void:
	_rng.seed = saved["seed"] # setting the seed resets the state, so the order matters
	_rng.state = saved["state"]


func queued() -> int:
	return _queue.size()


func roll(sides: int) -> int:
	if not _queue.is_empty():
		return clampi(_queue.pop_front(), 1, sides)
	return _rng.randi_range(1, sides)


## A choice that is no roll of the dice: queued faces are left alone.
func pick(count: int) -> int:
	return _rng.randi_range(0, count - 1)


func rolls(count: int, sides: int) -> Array[int]:
	var out: Array[int] = []
	for i in count:
		out.append(roll(sides))
	return out
