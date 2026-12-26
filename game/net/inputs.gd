extends RefCounted
## The steps of one player on their way to the world: one is taken each tick, so the sender's prediction and the server agree
## step for step. A few may wait, and on a lossy link one that waits is of use: it fills the gap of a lost datagram.
## But what always waits is only lag, left behind by a hitch: it is thrown away, one step at a time.

const LIMIT := 4 # more is not kept: the oldest go
## For how many ticks on end so many have to lie over before one of them is thrown away: the more, the sooner. A single one
## is kept for much longer than the usual time between two losses in a hundred (50 ticks): were it thrown away, the next loss
## would stop the hero for a tick and the one after it would wait again.
## A step of a walk that is thrown away puts the hero back by a step in the picture of the player, and just before he stops that
## is seen. So on the walk the last one stays for as long as it lasts, and a step of whoever stands is thrown away sooner: it costs nothing.
const PATIENCE := [0, 1 << 30, 60, 20]
const STANDING := [0, 240, 10, 6]

var _list: Array = [] # [number, move, yaw, running], the oldest first
var _over := [0, 0, 0, 0] # for how many ticks on end at least so many have lain over


func add(item: Array) -> void:
	_list.append(item)
	while _list.size() > LIMIT:
		_list.pop_front()


## The step of this tick, [] when none has come. rolling: a roll carries the body on whatever the keys say, so none is thrown away
## before its end: the own picture has already made it with every one of them.
func take(rolling := false) -> Array:
	if _list.is_empty():
		_over.fill(0)
		return []
	var item: Array = _list.pop_front()
	var patience: Array = PATIENCE if item[1] != Vector2.ZERO or lead() else STANDING
	var late := false
	for many in range(1, LIMIT):
		_over[many] = _over[many] + 1 if _list.size() >= many else 0
		late = late or _over[many] >= patience[many]
	if late and not rolling:
		item = _list.pop_front()
		_over.fill(0)
	return item


func clear() -> void:
	_list.clear()
	_over.fill(0)


func size() -> int:
	return _list.size()


## Whether those that wait lead anywhere.
func lead() -> bool:
	return _list.any(func(item: Array) -> bool: return item[1] != Vector2.ZERO)


## How many of those that wait were sent before a command: number is that of the last step sent before it.
func before(number: int) -> int:
	return _list.filter(func(item: Array) -> bool: return item[0] <= number).size()
