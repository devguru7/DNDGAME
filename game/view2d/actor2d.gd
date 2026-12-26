extends "res://view/body.gd"
## A body in the flat picture. It goes and answers like the carved figure of view/figure.gd, for both inherit view/body.gd; there is
## nothing to see at the place itself. What is seen is token2d.gd in the world and nameplate2d.gd over it: they belong to this body,
## look at it every frame and go when it goes. The gestures (blows, spells, blocks) are not shown yet: docs/2d/TASKS_2D.md, П4 and П7.

const World := preload("res://view2d/world2d.gd")
const Token := preload("res://view2d/token2d.gd")
const Nameplate := preload("res://view2d/nameplate2d.gd")

var token: Token
var plate: Nameplate
var will := -1 # of a boss: how often it may still turn a save; -1 for everybody else

var _world: World
var _heading := 0.0 # of a bird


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


func show_will(boss: bool, left: int) -> void:
	will = left if boss and not own and not data["dead"] and not data.get("captured", false) else -1


func _process(delta: float) -> void:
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
