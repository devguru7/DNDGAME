extends Node3D
## One body of the game as the client knows it, however it is drawn: what the server and the rest of view/ say about it, how it goes
## after the snapshots, what it is called. A picture inherits this: figure.gd is the carved 3D one, view2d/actor2d.gd the flat one.
## The gestures at the end do nothing by themselves: a picture shows those it can.

const FELL := 700 # ms the blow of an arm that has fallen is waited for
const C := preload("res://core/config.gd")
const Conditions := preload("res://core/conditions.gd")
const Kin := preload("res://core/kin.gd")
const Pets := preload("res://core/pets.gd")
const Forms := preload("res://core/forms.gd")

const OPEN := Color(1.0, 0.8, 0.2, 0.55) # laid over a body that is open to a critical blow

var fell := 0 # the tick of the blow whose arm the screen has let fall by itself, below nought once the server has told of it
var fell_at := 0 # ms
var kind := ""
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var data: Dictionary = {}
var own := false
var nameless := false # a reflection: it has no name of its own
var only_name := false # its hit points are nobody's business
var predicted := false # the local predictor places this figure instead
var led := false # the view calls trail() itself, before it reckons what is aimed at: the promise is about the foe as it is drawn, not a frame ago
var solid := true # the server has a body here
var radius := C.ACTOR_RADIUS

var look := "" # the outfit, chosen by the player and stored by the server
var origin := "" # species and branch, "elf:wood"; "" is a human
var guise := "" # face, hair and colours, see core/guise.gd
var kin := ""
var form := "" # the beast a druid is now; a change of it needs a new figure
var on_map := true # false on the turntable of the wardrobe
var focus := false # aiming or preparing a spell
var busy := false # hands at a lock, a mirror or a rope
var calm := false # Patient Defense: waiting for the blow
var backs := false # a foe on its way out of reach: there will be no blow after it
var glowing := false # marked by a starry wisp
var hunted := false # carries the player's own mark, not just somebody's
var cursed := "" # the patron whose curse it bears, "" for none
var cursed_own := false
var coat := Color(0, 0, 0, 0) # what a spell has covered the body with, see grimoire_view.gd
var open := false # has just struck, and a perfect blow at it is critical: see core/hand.gd
var ghostly := 0.0 # how much of a phantom it is: a reflection, not a body
var lift := 0.0 # metres above the floor
var hop := 0.0 # in a leap: above the floor, or down in a crouch, see leap_view.gd
var saddle := 0.0 # and above that, on the back of a steed
var steed: Node3D # whoever is under the saddle: it goes where this one goes
var perch := Vector3.INF # a bird: where in the world it is drawn, not where the server has it
var perch_yaw := 0.0
var aloft := false # the bird uses its wings
var shrunk := 1.0 # an enemy made smaller
var echoes: Array[Node3D] = [] # reflections that repeat every movement

var _collider: CollisionShape3D
var _large := false
var _winged := false # drawn as a bird
var _air := Vector3.INF # where the bird is drawn now


## The outfit a figure really has for what the server says.
static func look_of(actor_kind: String, outfit: String) -> String:
	return C.look_or_default("ranger", outfit) if actor_kind == "hound" else outfit if Pets.is_pet(actor_kind) else C.look_or_default(actor_kind, outfit)


func build(actor_kind: String, outfit := "", beast := "", blood := "", chosen := "") -> void:
	kind = actor_kind
	guise = chosen
	origin = blood
	var follows := Pets.is_pet(kind)
	look = look_of(kind, outfit)
	form = Pets.form(kind, look) if follows else beast if Forms.ALL.has(beast) else ""
	kin = Kin.split(origin)[0] if form == "" else ""
	var shape := _shape()
	radius = float(C.MONSTERS.get(kind, shape).get("radius", C.ACTOR_RADIUS))
	if own or not solid or follows: # everybody walks through a dog
		return
	# Others block the predicted body here the way they do on the server.
	var body := StaticBody3D.new()
	body.collision_layer = C.LAYER_ACTOR | (C.LAYER_SMALL if Kin.small(kin) else 0)
	body.collision_mask = 0
	_collider = CollisionShape3D.new()
	_collider.shape = CapsuleShape3D.new()
	_fit(shape)
	body.add_child(_collider)
	add_child(body)


## The measures of the body from core/.
func _shape() -> Dictionary:
	return Pets.body(kind, look) if Pets.is_pet(kind) else Kin.body(kin, _large) if form == "" else Forms.body(form)


func _fit(shape: Dictionary) -> void:
	var capsule := _collider.shape as CapsuleShape3D
	capsule.height = shape["height"]
	capsule.radius = radius
	_collider.position = Vector3(0, float(shape["height"]) / 2, 0)


func apply(state: Dictionary) -> void:
	data = state
	target_pos = state["pos"]
	target_yaw = state["yaw"]
	_grow(state.get("large", 0) > 0)
	if _collider != null:
		_collider.disabled = state["dead"] or state.get("captured", false) or predicted or state.get("falling", false)


## The giant in the blood: what others bump into grows at once. True when the size is another one now.
func _grow(large: bool) -> bool:
	if kin == "" or form != "" or large == _large:
		return false
	_large = large
	radius = _shape()["radius"]
	if _collider != null:
		_fit(_shape())
	return true


func set_open(on: bool) -> void:
	if on != open:
		open = on
		apply(data)


## After the last snapshot.
func trail(delta: float) -> void:
	var falling: bool = data.get("falling", false)
	if falling:
		position = position.lerp(target_pos, 1.0 - exp(-delta * 2.5)) # seen dropping away
	elif position.distance_to(target_pos) > C.TELEPORT:
		position = target_pos # teleports and new epochs are not interpolated
	position = position.lerp(target_pos, 1.0 - exp(-delta * 20.0) if not falling else 0.0)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-delta * 20.0))


func _lead_steed() -> void:
	if is_instance_valid(steed):
		steed.position = position
		steed.rotation.y = rotation.y


## A bird goes to where it sits or circles, and looks where it flies: returns that way.
func _soar(delta: float) -> float:
	var goal := position if is_down() or perch == Vector3.INF else perch
	if _air == Vector3.INF or _air.distance_to(goal) > 8.0:
		_air = goal
	var before := _air
	_air = _air.lerp(goal, 1.0 - exp(-delta * 7.0))
	var way := _air - before
	return atan2(-way.x, -way.z) if Vector2(way.x, way.z).length() > delta * 1.2 else perch_yaw


func away_from_perch() -> float:
	return 0.0 if _air == Vector3.INF or perch == Vector3.INF else _air.distance_to(perch)


## Where the eyes are drawn: a bird is not where the server counts it.
func eyes_at(height: float) -> Vector3:
	return _air + Vector3(0, 0.33, 0) if _winged and _air != Vector3.INF else position + Vector3(0, height, 0)


func is_down() -> bool:
	return data["dead"] or data["prone"] or data.get("captured", false)


## The team sees a hidden hero, though faintly; the monsters do not.
func is_faint() -> bool:
	return data.get("hidden", false) or "invisible" in Conditions.present(data)


## In the hypnotic pattern: a friend may shake it awake.
func dreaming() -> bool:
	return data.get("hp", 0) > 0 and Conditions.spellbound(data, "hypnotic")


## The words over it: the name, the hit points, what is wrong with it. "" over one's own hero and over a reflection.
func title() -> String:
	if own or nameless:
		return ""
	var status := _status()
	if only_name or kind == "familiar" and data["hp"] == data["max_hp"] and status == "": # nobody counts the feathers of a whole bird
		return data["name"]
	return "%s\n%d/%d HP%s" % [data["name"], data["hp"], data["max_hp"], status]


func title_color() -> Color:
	return Color(OPEN, 1.0) if open else Color(1.0, 0.72, 0.5) if C.MONSTERS.has(kind) else Color(0.85, 0.95, 1.0)


func _status() -> String:
	if data.get("captured", false):
		return " · взят живым"
	if data["dead"]:
		return " · пал"
	if data["dying"]:
		return " · умирает"
	if data["stable"]:
		return " · без сознания"
	if open:
		return " · ОТКРЫТ"
	var ailing := Conditions.present(data)
	if not ailing.is_empty():
		return " · " + ", ".join(Array(ailing).slice(0, 2).map(func(ailment: String) -> String: return Conditions.title(data, ailment)))
	if data.get("hidden", false):
		return " · скрыт"
	if form != "" and not Pets.is_pet(kind):
		return " · " + str(Forms.body(form)["name"]).to_lower()
	return " · в ярости" if data.get("rage", 0) > 0 else ""


## What a foe knows of the heroes, or that it backs away: a word of view/sense_mark.gd or "".
func senses() -> String:
	return "" if own or nameless else "backs" if backs else str(data.get("senses", ""))


## Metres from the feet to the name.
func name_height() -> float:
	return Forms.height(data) + 0.6


# --- what a picture may show or leave out ---------------------------------------------------------

## A real picture or a stand-in for it.
func is_carved() -> bool:
	return false


## The marks of a boss that stands. left: how often its will may still turn a save.
func show_will(_boss: bool, _left: int) -> void:
	pass


## In the way of the 3D camera.
func set_near(_on: bool) -> void:
	pass


func set_first_person(_on: bool) -> void:
	pass


func set_ghostly(how: float) -> void:
	ghostly = how


func set_cracked(_cracked: bool) -> void:
	pass


## Something a spell hangs on a part of the body: "RightItem", "Head", …
func wear(_joint: String, thing: Node3D) -> void:
	add_child(thing)


## Where the magic of the hand that threw last is; `otherwise` when there is none.
func palm_at(otherwise: Vector3) -> Vector3:
	return otherwise


## Where the open hand of a warlock is.
func hand_at(otherwise: Vector3) -> Vector3:
	return otherwise


func cast(_clip := "") -> void:
	pass


func strum() -> void:
	pass


func defend() -> void:
	pass


func block() -> void:
	pass


func shove() -> void:
	pass


func roar() -> void:
	pass


func exhale() -> void:
	pass


func rise(_seconds: float) -> void:
	pass


func arrive() -> void:
	pass


func hurl() -> void:
	pass


func answer() -> void:
	pass


func glide() -> void:
	pass


## Whether the arm has come down a moment ago before the server has told of the blow.
func fallen() -> bool:
	return fell != 0 and Time.get_ticks_msec() - fell_at < FELL


## The server tells of the blow now. True: it has been seen already.
func told() -> bool:
	if fell <= 0 or not fallen():
		return false
	fell = -fell
	return true


## How many seconds before a blow lands the arm has to start.
func falls_for() -> float:
	return 0.0


func swing(_move := "", _stroke := "", _falls := false) -> void:
	pass


func smite(_what: String, _stroke := "") -> void:
	pass


func flinch() -> void:
	pass


## What has come of a blow at this body: "hit", "miss", "armor" or "block"; from: where it came from.
func met(_how: String, _from: Vector3) -> void:
	pass


func windup(_seconds: float) -> void:
	pass


func keep_up(_seconds: float) -> void:
	pass


## A steed that keeps its head out of the eyes of its rider.
func bow(_on: bool) -> void:
	pass
