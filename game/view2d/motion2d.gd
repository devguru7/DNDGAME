extends RefCounted
## Which picture of a strip a body shows now (docs/2d/ART.md): it stands, walks, raises its arm, strikes, is struck, rolls, leaps, falls; and the
## trail of its weapon. A part of token2d.gd, which draws what is chosen here; actor2d.gd says what has happened. Whoever has no strip for a thing goes
## on as if nothing had happened, and is shown as before there were any.
##
## The picture never changes when a blow lands, that is the server's. Of somebody else the player hears only as it lands: then the strip begins shortly
## before its blow, and whatever shows the blow waits for that frame, Feel.LATE at the most. One's own begins on the press; if the answer is
## late, the arm waits for it as long.

const C := preload("res://core/config.gd")
const Pets := preload("res://core/pets.gd")
const Arms := preload("res://core/arms.gd")
const Art := preload("res://view2d/art2d.gd")
const Feel := preload("res://view2d/feel2d.gd")
const Gesture := preload("res://view2d/gesture2d.gd")

const SIDES := {"left": "right", "right": "left"}
const LOOSED := ["shoot", "cast"] # nothing meets anybody at these: something leaves the hands
const BLOWS := ["left", "right", "over", "thrust", "punch", "palm", "kick", "shoot", "cast", "harpoon", "wave", "attack"]
const HOLDS := {"guard": "mace", "keeper": "keeper_anchor", "skeleton": "shortsword"} # what whoever is no hero has in his hand, as the trails are named
## How many degrees the weapon is turned from where the body looks, frame by frame: the way of the clock, for one who looks to the right. The number
## says which of them is the frame of the blow. Whatever is not here holds it straight.
const TURNS := {"left": [4, [-58, -126, -81, -37, 0, 47, 65]], "right": [4, [58, 126, 81, 37, 0, -47, -65]],
	"over": [4, [-60, -110, -90, -40, 12, 35, 20]], "guard": [1, [-45, -70, -60]], "windup": [2, [-60, -100, -120, -120]], "leap": [4, [-60, -90, -120, -60, 20]]}
const SCANT := 0.5 # the share of a short warning that the arm may go up for: then it stays there
const APART := 0.7 # seconds in which a shot is told of twice, as it is loosed and as it lands
const LOOSE := 0.03 # seconds before its blow a strip begins for something that has already left the hands

var body: Node3D # actor2d.gd
var who := "" # what the names of all its pictures begin with
var tall := "" # and what they end with, for a people of another height
var strip: Dictionary = {} # {}: the standing picture
var sheet := "" # its name
var frame := 0
var deed := "" # what the strip is of: a word of ART.md
var held := "" # what is in its hand for this blow, a name of weapons/; "" for what it always has
var special := "" # what the arm of a foe is raised for, when it is no common blow
var trail: Dictionary = {}
var trail_frame := 0
var trail_back := false # from the right: the trail from the left, reflected

var _left := false # which way the picture looks
var _at := 0.0 # seconds from the beginning of the deed
var _run := randf() # and of standing and walking; or everybody would breathe together
var _trailed := 0.0 # seconds from the beginning of the trail, less than none before it
var _stop := 0.0 # seconds of the still frame left
var _waits := 0.0 # seconds the own arm may still wait for the answer
var _raised := 0.0 # seconds the arm is still up
var _risen := 0.0 # it has been up for
var _warned := 0.0 # and is to be up for in all
var _loosed := INF # seconds since something has left the hands
var _known := false


func _init(owner_body: Node3D) -> void:
	body = owner_body
	who = Art.of(body)
	tall = Art.height(body.kin) if body.form == "" else ""


## The strip of this deed for this body, {} when there is none.
func _strip(name: String) -> Dictionary:
	return Art.deed(who, name, tall)[0]


# --- what has happened --------------------------------------------------------------------------

## near: whether it is a blow at arm's length. stroke: a key of Hand.STROKES. own: it begins with the press, not with the answer.
func swing(move: String, stroke: String, near: bool, own: bool) -> void:
	_raised = 0.0
	if deed in ["leap", "fall"] or not near and _loosed < APART:
		special = ""
		return
	var name := _blow(move, stroke, near)
	var weapon := _weapon(move, near)
	held = weapon if near and Art.picture("weapons/" + weapon) != null else ""
	special = ""
	_begin(name)
	_find_trail(weapon, stroke, near)
	if not near:
		_loosed = 0.0
	var comes := _lead()
	_waits = Feel.LATE if own and near and deed == name else 0.0
	var gone := 0.0 if own else comes - _late(name, comes)
	if deed == name:
		_at = gone
	if not trail.is_empty():
		_trailed = gone + Art.lead(trail) - comes


## How long after it is told a blow of this body will be seen to land.
func contact(move: String, stroke: String, own: bool) -> float:
	if own or body.fallen(): # it has begun with the press, or as its strip ran out
		_waits = 0.0
		return clampf(_short(), 0.0, Feel.LATE)
	if deed in ["leap", "fall"]:
		return 0.0
	var name := _blow(move, stroke, true)
	var body_strip := _strip(name)
	var seen := body_strip if not body_strip.is_empty() else _trail_of(_weapon(move, true), stroke, true)
	return 0.0 if seen.is_empty() else _late(name, Art.lead(seen))


## Seconds from the beginning of a blow of this body from that side to the frame it lands in.
func lead_of(stroke: String) -> float:
	var one := _strip(_blow("", stroke, true))
	return Art.lead(one) if not one.is_empty() else 0.0


## Nobody has been met: the arm need not wait.
func answered() -> void:
	_waits = 0.0


func cast() -> void:
	if _raised > 0.0 or _loosed < APART or deed in BLOWS or deed in ["leap", "fall", "roll"]:
		return
	_begin("cast")
	_loosed = 0.0
	if deed == "cast":
		_at = Art.lead(strip) - LOOSE


func rise(seconds: float) -> void:
	_raised = seconds + Gesture.STAYS
	_warned = seconds
	_risen = 0.0


func keep_up(seconds: float) -> void:
	if _raised > 0.0:
		_raised = maxf(_raised, seconds)


func guard() -> void:
	if deed not in ["leap", "fall", "roll"]:
		_begin("guard")


func roll() -> void:
	if deed != "fall":
		_begin("roll")


## Whoever strikes, leaps or threatens goes on with it: that is what everybody has to see.
func struck() -> void:
	if _raised <= 0.0 and deed not in BLOWS and deed not in ["leap", "fall", "roll"]:
		_begin("hit")


## The still frame.
func stop(seconds: float) -> void:
	_stop = seconds


## The blow of this body is shown to land now: whatever is left of the way there, the arm is there. It is much only where the window is slow.
func land() -> void:
	var short := maxf(0.0, _short())
	_at += short
	_trailed += short
	_seen()


# --- what is seen ---------------------------------------------------------------------------------

## Whether the pictures themselves show the arm that is raised, and the way of the blade.
func shows_arm() -> bool:
	return deed == "windup"


func shows_blade() -> bool:
	return not trail.is_empty()


## Where the hand is in this frame, in pixels from the feet of a picture that looks to the right.
func hand() -> Vector2:
	return strip["hand"][frame] + Vector2(0.5, 0.5) - Vector2(strip["frame"].x / 2.0, strip["frame"].y)


func turn() -> float:
	if not TURNS.has(deed) or strip.is_empty():
		return 0.0
	var turns: Array = TURNS[deed]
	return turns[1][clampi(frame - strip["hit"] + turns[0], 0, turns[1].size() - 1)]


## Every frame. looks_left: the picture is reflected.
func step(delta: float, looks_left: bool) -> void:
	_left = looks_left
	_raised = maxf(0.0, _raised - delta) # what is still to come does not wait
	_risen += delta
	_loosed += delta
	if _stop > 0.0:
		_stop -= delta
		return
	_run += delta
	_follow(delta)
	if deed in BLOWS and _waits > 0.0 and _at < Art.lead(strip) and _at + delta >= Art.lead(strip):
		_at = Art.lead(strip) # the arm has got there before the answer
	elif deed in BLOWS and _waits > 0.0 and _at == Art.lead(strip):
		_waits -= delta
		_seen()
		return
	else:
		_at += delta
	_trailed += delta
	if not trail.is_empty() and _trailed >= trail["begins"][-1]:
		trail = {}
	if deed not in ["", "idle", "walk", "windup", "fall", "leap"] and _at >= strip["begins"][-1]:
		_end()
	_seen()


## What the body itself says: it lies, is in the air, stands.
func _follow(delta: float) -> void:
	var down: bool = body.is_down()
	if down and deed != "fall":
		trail = {}
		_begin("fall")
		if not _known: # it has lain here before anybody looked
			_at = INF
	elif not down and deed == "fall":
		_end()
	_known = true
	if down:
		return
	var air := _strip("leap")
	if air.is_empty():
		return
	if body.hop < 0.0:
		if deed != "leap":
			_begin("leap")
		_at = 0.0
	elif body.hop > 0.0:
		if deed != "leap":
			_begin("leap")
		_at = clampf(_at, air["begins"][1], Art.lead(air) - delta - 0.001)
	elif deed == "leap":
		_at = maxf(_at, Art.lead(air))
		if _at >= air["begins"][-1]:
			_end()


func _seen() -> void:
	if not trail.is_empty():
		trail_frame = Art.frame_at(trail, _trailed) if _trailed >= 0.0 else -1
	if deed in ["", "idle", "walk", "windup"]:
		deed = "windup" if _raised > 0.0 and not _strip("windup").is_empty() else "walk" if body.data.get("moving", false) or Pets.winged(body.kind, body.look) else "idle"
		_take(deed)
		if strip.is_empty():
			frame = 0
			deed = ""
		elif deed == "windup":
			frame = _up()
		else:
			frame = Art.frame_at(strip, fmod(_run, strip["begins"][-1]))
		return
	frame = Art.frame_at(strip, _at)


## The arm goes up once and then waits, the last two frames in turn, for as long as the warning is.
func _up() -> int:
	var begins: PackedFloat32Array = strip["begins"]
	var loops := maxi(0, begins.size() - 3)
	var pace := minf(1.0, _warned * SCANT / maxf(0.001, begins[loops]))
	var gone := _risen / maxf(0.001, pace)
	return Art.frame_at(strip, gone if gone < begins[loops] else begins[loops] + fmod(gone - begins[loops], begins[-1] - begins[loops]))


func _begin(name: String) -> void:
	if _strip(name).is_empty():
		if deed in BLOWS: # or the last one would go on with the trail of this one
			_end()
		return
	deed = name
	_take(name)
	frame = 0
	_at = 0.0
	if name not in BLOWS:
		trail = {}
		held = ""


func _take(name: String) -> void:
	var found := Art.deed(who, name, tall)
	strip = found[0]
	sheet = found[1]


func _end() -> void:
	deed = ""
	strip = {}
	frame = 0
	held = ""
	_waits = 0.0


# --- which one ------------------------------------------------------------------------------------

## Where the blade goes is told from where the body looks. In a picture that is reflected its left is on the other side.
func _blow(move: String, stroke: String, near: bool) -> String:
	if special != "":
		return special
	if move in ["punch", "palm", "kick"]:
		return move
	if not near:
		return "shoot" if body.kind == "lookout" or Arms.looses(Arms.left(body.kind, body.data.get("weapon", ""))) else "cast"
	if body.form != "" or Pets.is_pet(body.kind):
		return "attack"
	if body.kind == "monk":
		return "punch"
	if SIDES.has(stroke):
		var name: String = SIDES[stroke] if _left else stroke
		return name if not _strip(name).is_empty() else SIDES[name]
	if stroke != "" and C.MONSTERS.has(body.kind) and _strip(stroke).is_empty() and not _strip("left").is_empty(): # the keeper has no strip for a blow from above
		return "left"
	return stroke if stroke != "" else "left"


## What it is done with, as weapons/ and swings/ name it.
func _weapon(move: String, near: bool) -> String:
	if body.kind == "skeleton" and not near:
		return "shortbow"
	if HOLDS.has(body.kind) or body.form != "":
		return HOLDS.get(body.kind, "")
	if body.kind == "monk":
		return "fist_" + (move if move != "" else "punch")
	var key := Arms.left(body.kind, body.data.get("weapon", ""))
	if near and (not Arms.wields(key) or Arms.looses(key)):
		key = Arms.GUARD.get(body.kind, "")
	return key


func _trail_of(weapon: String, stroke: String, near: bool) -> Dictionary:
	if special != "":
		return {}
	if weapon.begins_with("fist_"):
		return Art.strip("swings/" + weapon)
	if not near:
		return Art.strip("swings/" + weapon + "_shot")
	var found := Art.strip("swings/%s_%s" % [weapon, "left" if SIDES.has(stroke) or stroke == "" else stroke])
	return found if not found.is_empty() else Art.strip("swings/%s_left" % weapon)


func _find_trail(weapon: String, stroke: String, near: bool) -> void:
	trail = _trail_of(weapon, stroke, near)
	trail_back = stroke == "right"
	trail_frame = -1


## Seconds from the beginning of this blow to the frame it lands in.
func _lead() -> float:
	return Art.lead(strip) if deed in BLOWS else Art.lead(trail) if not trail.is_empty() else 0.0


## And how many are left.
func _short() -> float:
	return Art.lead(strip) - _at if deed in BLOWS else Art.lead(trail) - _trailed if not trail.is_empty() else 0.0


func _late(name: String, lead: float) -> float:
	return minf(lead, LOOSE if name in LOOSED else Feel.LATE)
