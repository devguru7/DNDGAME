extends RefCounted
## What a blow does for a moment to the picture of one body (token2d.gd): it stops, goes white, is thrown aside and comes back. Its place in
## the world and what the pointer finds stay as they are, only what is drawn goes aside. The numbers are in feel2d.gd.

const Feel := preload("res://view2d/feel2d.gd")
const Settings := preload("res://view/settings.gd")

var aside := Vector2.ZERO # whole pixels from its place to where it is drawn
var white := false

var _stop := 0.0 # seconds left
var _rest := 0.0 # until it may stop again
var _flash := 0.0
var _apart := 0.0 # until it may flash again
var _fly := 0.0
var _far := 0.0
var _way := Vector2.ZERO
var _begun := Vector2.INF # its place when it was struck
var _place := Vector2.INF # and a frame ago
var _lag := Vector2.ZERO # what the still frame has left it behind


## Whether it stops: not again so soon.
func stop() -> bool:
	if _rest > 0.0:
		return false
	_stop = Feel.STOP
	_rest = Feel.STOP_APART
	return true


func flash() -> void:
	if _apart <= 0.0:
		_flash = Feel.FLASH
		_apart = Feel.FLASH_APART


## way: from whoever has struck it. A blow at one that is still in the air adds nothing.
func fly(way: Vector2, far: float) -> void:
	if _fly > 0.0 or way.length() < 0.1:
		return
	_way = way.normalized()
	_far = far
	_fly = Feel.FLY_TIME
	_begun = _place


func clear() -> void:
	_stop = 0.0
	_flash = 0.0
	_fly = 0.0
	_lag = Vector2.ZERO
	_place = Vector2.INF
	aside = Vector2.ZERO
	white = false


## Every frame. place: where it stands, in whole pixels of the ground; waits: whether it may be left behind its place.
func step(delta: float, place: Vector2, waits: bool) -> void:
	_rest -= delta
	_apart -= delta
	if _stop > 0.0:
		_stop -= delta
		if waits and _place.is_finite():
			_lag = (_lag + _place - place).limit_length(Feel.STOP_LAG)
	else:
		_flash = maxf(0.0, _flash - delta)
		_fly = maxf(0.0, _fly - delta)
		_lag = _lag.move_toward(Vector2.ZERO, delta * Feel.STOP_BACK)
	white = _flash > 0.0 and Settings.read("flashes")
	_place = place
	aside = (_lag + _thrown()).round()


## What the server has moved it that way by itself is taken off, or a push would be shown twice.
func _thrown() -> Vector2:
	if _fly <= 0.0:
		return Vector2.ZERO
	var gone := sin(PI * sqrt(1.0 - _fly / Feel.FLY_TIME)) # out at once, back at leisure
	var moved := maxf(0.0, (_place - _begun).dot(_way)) if _begun.is_finite() else 0.0
	return _way * maxf(0.0, _far * gone - moved)
