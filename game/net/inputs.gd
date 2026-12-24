extends RefCounted
## The steps of one player on their way to the world: one is taken each tick, so the sender's prediction and the server agree
## step for step. A few may wait, and on a lossy link one that waits is of use: it fills the gap of a lost datagram.
## But what always waits is only lag, left behind by a hitch: it is thrown away, one step at a time.

const LIMIT := 4 # more is not kept: the oldest go
## For how many ticks on end so many have to lie over before one of them is thrown away: the more, the sooner. A single one
## is kept for much longer than the usual time between two losses in a hundred (50 ticks): were it thrown away, the next loss
## would stop the hero for a tick and the one after it would wait again.
const PATIENCE := [0, 240, 60, 20]

var _list: Array = [] # [number, move, yaw, running], the oldest first
var _least := LIMIT # that ever lay over since the last gap
var _ticks := 0


func add(item: Array) -> void:
	_list.append(item)
	while _list.size() > LIMIT:
		_list.pop_front()


## The step of this tick, [] when none has come.
func take() -> Array:
	if _list.is_empty():
		_begin()
		return []
	var item: Array = _list.pop_front()
	_ticks += 1
	_least = mini(_least, _list.size())
	if _least == 0:
		_begin()
	elif _ticks >= PATIENCE[_least]:
		item = _list.pop_front()
		_begin()
	return item


func _begin() -> void:
	_least = LIMIT
	_ticks = 0


func clear() -> void:
	_list.clear()
	_begin()


func size() -> int:
	return _list.size()


## Whether those that wait lead anywhere.
func lead() -> bool:
	return _list.any(func(item: Array) -> bool: return item[1] != Vector2.ZERO)


## How many of those that wait were sent before a command: number is that of the last step sent before it.
func before(number: int) -> int:
	return _list.filter(func(item: Array) -> bool: return item[0] <= number).size()
