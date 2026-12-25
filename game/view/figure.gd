extends Node3D
## A jointed figurine of painted wood. Presentation only: it follows the server state.
## The carved models come from look.gd; the boxes below stay as the safe fallback.

const C := preload("res://core/config.gd")
const Conditions := preload("res://core/conditions.gd")
const Arena := preload("res://sim/arena.gd")
const Look := preload("res://view/look.gd")
const Guise := preload("res://core/guise.gd")
const Kin := preload("res://core/kin.gd")
const Physique := preload("res://view/physique.gd")
const Motion := preload("res://view/motion.gd")
const BeastMotion := preload("res://view/beast_motion.gd")
const BirdMotion := preload("res://view/bird_motion.gd")
const Pets := preload("res://core/pets.gd")
const Forms := preload("res://core/forms.gd")
const Wild := preload("res://view/wild.gd")
const WillMarks := preload("res://view/will_marks.gd")
const SenseMark := preload("res://view/sense_mark.gd")
const HandView := preload("res://view/hand_view.gd")
const OPEN := Color(1.0, 0.8, 0.2, 0.55) # laid over a body that is open to a critical blow
const Wind := preload("res://view/wind.gd")
const Trail := preload("res://view/trail.gd")
const Oath := preload("res://view/oath.gd")
const Surge := preload("res://view/surge.gd")
const Abyss := preload("res://view/abyss.gd")
const Monk := preload("res://sim/monk.gd") # only for the order of the blows

const PAINT := {"fighter": Color(0.62, 0.20, 0.16), "wizard": Color(0.17, 0.30, 0.62), "guard": Color(0.33, 0.36, 0.34),
	"rogue": Color(0.28, 0.20, 0.34), "barbarian": Color(0.55, 0.40, 0.28), "bard": Color(0.18, 0.44, 0.37), "priest": Color(0.82, 0.76, 0.60), "druid": Color(0.26, 0.40, 0.24), "monk": Color(0.50, 0.55, 0.57), "sorcerer": Color(0.45, 0.24, 0.34), "warlock": Color(0.22, 0.24, 0.36), "ranger": Color(0.36, 0.40, 0.24), "paladin": Color(0.72, 0.68, 0.58),
	"lookout": Color(0.24, 0.36, 0.22), "keeper": Color(0.10, 0.27, 0.30), "mechanic": Color(0.45, 0.33, 0.22), "zombie": Color(0.42, 0.48, 0.38), "skeleton": Color(0.82, 0.76, 0.6)}
const SHIELDS: Array[String] = ["fighter", "priest", "druid", "paladin"] # the left arm carries one
const MUZZLE := {"wolf": Vector3(0, -0.2, -0.12), "bear": Vector3(0, -0.2, -0.16), "cat": Vector3(0, -0.09, -0.12)} # out of the crosshair
const SIZE := {"guard": 1.12, "keeper": 1.75}
const SKIN := Color(0.78, 0.60, 0.43)
const STEEL := Color(0.62, 0.66, 0.70)

var kind := ""
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var data: Dictionary = {}
var own := false
var predicted := false # the local predictor places this figure instead
var led := false # the view calls trail() itself, before it reckons what is aimed at: the promise is about the foe as it is drawn, not a frame ago
var solid := true # the server has a body here

var look := "" # the outfit, chosen by the player and stored by the server
var origin := "" # species and branch, "elf:wood"; "" is a human
var guise := "" # face, hair and colours, see core/guise.gd
var kin := ""
var form := "" # the beast a druid is now; a change of it needs a new figure
var on_map := true # false on the turntable of the wardrobe
var focus := false # aiming or preparing a spell
var busy := false # hands at a lock, a mirror or a rope
var _leg_out := false
var calm := false # Patient Defense: waiting for the blow
var backs := false # a foe on its way out of reach: there will be no blow after it
var glowing := false # marked by a starry wisp
var hunted := false # carries the player's own mark, not just somebody's

var cursed := "" # the patron whose curse it bears, "" for none
var cursed_own := false

var _collider: CollisionShape3D

var _body := Node3D.new()
var _size := 1.0 # what the whole figure is multiplied by
var _motion: RefCounted = Motion.new() # or BeastMotion, which answers to the same calls
var _joints: Dictionary = {}
var _label := Label3D.new()
var _will: WillMarks # of a boss, in the new way
var _senses: SenseMark # of a foe, in the new way
var _flinch := 0.0
var _windup := 0.0
var _swings := 0
var _lens: Node3D
var _first_person := false
var _hidden := false
var _near := false
var _large := false
var _stone: StandardMaterial3D # petrified, barked or red-hot: laid over everything
var _coat := Color(0, 0, 0, 0)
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
var _frozen := false
var _faint := 0.0
var _air := Vector3.INF # where the bird is drawn now
var _getting_up := 0.0 # seconds a raised body still needs to stand
var _back_shield: Node3D # where the shield hangs while both hands hold the sword
var _die: MeshInstance3D # the bard's gift floats by the shoulder until it is thrown
var _dream: Node3D # splinters of the hypnotic pattern before the eyes
var _fetters: Node3D # roots around the shins
var _vines: Node3D # an ensnaring strike still holding
var _sign: Node3D # a hunter's mark over the head
var _sign_own := false
var _calm: Node3D # two slow arcs around one who only defends
var _stars: Node3D # they circle over a stunned head
var _glow: Node3D # the light that lies on a hallowed blade
var _flames: Node3D # a searing smite still burning
var _aura: MeshInstance3D # where the paladin's protection ends
var _palms: Array[Node3D] = [] # what a sorcerer holds over the open hands
var _element := ""
var _power := 0.0
var _smoke: Node3D # a dragon's breath at the lips, not let out yet
var _smoke_of := ""
var _curse: Node3D # the patron's sign over whoever bears a curse
var _curse_of := ""
var _circle: Node3D # the rite of a warlock, on the floor
var _wisp: MeshInstance3D # the little star that shows where a marked one is


func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color, emission := 0.0) -> MeshInstance3D:
	var node := Arena.box_mesh(size, color, at, emission)
	parent.add_child(node)
	return node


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
	var shape: Dictionary = Pets.body(kind, look) if follows else Kin.body(kin) if form == "" else Forms.body(form)
	if not own and solid and not follows: # everybody walks through a dog
		# Others block the predicted body here the way they do on the server.
		var body := StaticBody3D.new()
		body.collision_layer = C.LAYER_ACTOR | (C.LAYER_SMALL if Kin.small(kin) else 0)
		body.collision_mask = 0
		_collider = CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(C.MONSTERS.get(kind, shape).get("radius", C.ACTOR_RADIUS))
		capsule.height = shape["height"]
		_collider.shape = capsule
		_collider.position = Vector3(0, float(shape["height"]) / 2, 0)
		body.add_child(_collider)
		add_child(body)
	var scale_up: float = SIZE.get(kind, 1.0)
	_size = scale_up * (Physique.scale_of(kin) if kin != "" else 1.0)
	add_child(_body)
	_body.scale = Vector3.ONE * _size
	_joints = Look.make(kind if form == "" or follows else form, look)
	var carved := not _joints.is_empty()
	if carved:
		_body.add_child(_joints["root"])
		_lens = _joints.get("Lens")
	elif form != "":
		_plain_beast(shape if not Pets.winged(kind, look) else Pets.body("familiar", "cat"))
	else:
		_plain()
		if kin != "": # boxes keep the proportions of a human
			_size = scale_up * float(shape["height"]) / Forms.TALL
			_body.scale = Vector3.ONE * _size
	if Pets.winged(kind, look) and carved:
		_motion = BirdMotion.new()
	elif form != "":
		_motion = BeastMotion.new()
	elif carved and C.HEROES.has(kind) and (kin != "" or guise != ""):
		Physique.fit(_joints, kin, Kin.split(origin)[1], Guise.read(guise), kind + ":" + look)
		_motion.long_legs = Physique.build(kin)["legs"]
		_motion.neck = Physique.build(kin)["neck"]
	_motion.setup(kind if form == "" else form, _joints, carved)
	if kind == "fighter":
		_back_shield = Node3D.new()
		for part: Node in (_joints["LeftItem"].get_children() if carved else []):
			_back_shield.add_child(part.duplicate())
		_back_shield.position = Vector3(0, 0.3, 0.36)
		_back_shield.rotation = Vector3(0, PI, 0)
		_back_shield.visible = false
		_joints["Torso"].add_child(_back_shield)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, (float(shape["height"]) + (0.6 if form != "" else 0.35 + 0.25 * _size / scale_up) if kind != "keeper" else 2.3) * scale_up, 0)
	_label.font_size = 28 if not follows or kind == "hound" else 20 # the names of friends and foes come first
	_label.outline_size = 10
	_label.fixed_size = true # readable at any distance
	_label.pixel_size = 0.0009
	add_child(_label)


func is_carved() -> bool:
	return _motion.jointed


func _joint(name: String, parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	_joints[name] = node
	return node


## The figure of boxes: seven joints that move, the rest are empty places.
func _plain() -> void:
	var paint: Color = PAINT[kind]
	var hips := _joint("Hips", _body, Vector3(0, 0.8, 0))
	var torso := _joint("Torso", hips, Vector3(0, 0.15, 0))
	_joint("Head", torso, Vector3(0, 0.5, 0))
	for side: Array in [["Left", -1.0], ["Right", 1.0]]:
		var leg := _joint(side[0] + "Leg", hips, Vector3(0.14 * side[1], -0.04, 0))
		_joint(side[0] + "Foot", _joint(side[0] + "Shin", leg, Vector3.ZERO), Vector3.ZERO)
		_part(leg, Vector3(0.2, 0.75, 0.22), Vector3(0, -0.375, 0), paint.darkened(0.45))
		var arm := _joint(side[0] + "Arm", torso, Vector3(0.36 * side[1], 0.43, 0))
		_joint(side[0] + "Forearm", arm, Vector3.ZERO)
		_part(arm, Vector3(0.15, 0.62, 0.17), Vector3(0, -0.28, 0), paint.lightened(0.12))
	var trunk := Node3D.new() # keeps the measurements below counted from the floor
	trunk.name = "TorsoShape"
	trunk.position = Vector3(0, -0.95, 0)
	torso.add_child(trunk)
	var arm_left: Node3D = _joints["LeftArm"]
	var arm_right: Node3D = _joints["RightArm"]
	_part(trunk, Vector3(0.54, 0.68, 0.34), Vector3(0, 1.09, 0), paint)
	_part(trunk, Vector3(0.3, 0.3, 0.3), Vector3(0, 1.6, 0), SKIN)
	_part(trunk, Vector3(0.56, 0.08, 0.36), Vector3(0, 0.82, 0), Arena.BRASS)
	match kind:
		"fighter":
			_part(arm_left, Vector3(0.1, 0.78, 0.62), Vector3(-0.13, -0.42, -0.12), Arena.BRASS)
			_part(arm_right, Vector3(0.07, 0.07, 0.95), Vector3(0, -0.56, -0.45), STEEL)
			_part(trunk, Vector3(0.34, 0.14, 0.34), Vector3(0, 1.78, 0), STEEL)
		"barbarian":
			_part(trunk, Vector3(0.72, 0.18, 0.44), Vector3(0, 1.4, 0), paint.darkened(0.45))
			_part(arm_right, Vector3(0.06, 0.06, 1.3), Vector3(0, -0.56, -0.4), Arena.WOOD)
			_part(arm_right, Vector3(0.05, 0.46, 0.26), Vector3(0, -0.6, -0.9), STEEL)
		"bard":
			var lute := _part(trunk, Vector3(0.3, 0.28, 0.12), Vector3(0.06, 1.0, -0.26), Color(0.8, 0.58, 0.32))
			lute.rotation.z = -0.25
			_part(lute, Vector3(0.5, 0.05, 0.04), Vector3(-0.38, 0.02, 0), Arena.WOOD)
			_part(trunk, Vector3(0.5, 0.05, 0.46), Vector3(0, 1.77, 0), paint.darkened(0.3))
		"wizard":
			_part(trunk, Vector3(0.62, 0.5, 0.44), Vector3(0, 0.62, 0), paint.darkened(0.15))
			_part(trunk, Vector3(0.56, 0.05, 0.56), Vector3(0, 1.77, 0), paint.darkened(0.3))
			_part(trunk, Vector3(0.24, 0.34, 0.24), Vector3(0, 1.95, 0), paint.darkened(0.3))
			_part(arm_right, Vector3(0.06, 1.55, 0.06), Vector3(0.1, -0.35, -0.18), Arena.WOOD)
			_part(arm_right, Vector3(0.16, 0.16, 0.16), Vector3(0.1, 0.48, -0.18), Color(0.55, 0.85, 1.0), 2.5)
		"guard":
			_part(trunk, Vector3(0.64, 0.16, 0.42), Vector3(0, 1.42, 0), STEEL.darkened(0.35))
			_part(trunk, Vector3(0.34, 0.2, 0.34), Vector3(0, 1.78, 0), Color(0.18, 0.2, 0.22))
			_part(trunk, Vector3(0.18, 0.04, 0.02), Vector3(0, 1.62, -0.16), Color(1.0, 0.55, 0.2), 2.0)
			_part(arm_right, Vector3(0.08, 0.08, 1.15), Vector3(0, -0.56, -0.5), Arena.WOOD)
			_part(arm_right, Vector3(0.28, 0.28, 0.28), Vector3(0, -0.56, -1.08), STEEL.darkened(0.2))
		"lookout":
			_part(trunk, Vector3(0.38, 0.22, 0.4), Vector3(0, 1.78, 0.03), paint.darkened(0.35))
			_part(trunk, Vector3(0.14, 0.55, 0.12), Vector3(0.16, 1.3, 0.24), Arena.WOOD.darkened(0.3))
			for limb: Array in [[0.32, 0.35], [-0.32, -0.35]]:
				var piece := _part(arm_left, Vector3(0.05, 0.62, 0.05), Vector3(0, -0.56 + limb[0] * 0.9, -0.2), Arena.WOOD)
				piece.rotation.x = limb[1]
		"keeper":
			_part(trunk, Vector3(0.72, 0.2, 0.48), Vector3(0, 1.4, 0), Arena.BRASS.darkened(0.3))
			_part(trunk, Vector3(0.36, 0.36, 0.36), Vector3(0, 1.66, 0), STEEL.darkened(0.45))
			_lens = _part(trunk, Vector3(0.24, 0.24, 0.06), Vector3(0, 1.66, -0.2), Color(0.75, 0.95, 1.0), 2.5)
			_part(trunk, Vector3(0.2, 0.24, 0.1), Vector3(0, 1.1, -0.22), Color(1.0, 0.8, 0.4), 1.5)
			_part(arm_right, Vector3(0.1, 0.1, 1.2), Vector3(0, -0.56, -0.55), STEEL.darkened(0.3))
			_part(arm_right, Vector3(0.75, 0.12, 0.12), Vector3(0, -0.56, -1.12), STEEL.darkened(0.3))
			for side: float in [-0.33, 0.33]:
				_part(arm_right, Vector3(0.12, 0.12, 0.3), Vector3(side, -0.56, -0.98), STEEL.darkened(0.3))
		"warlock":
			_part(trunk, Vector3(0.6, 0.5, 0.42), Vector3(0, 0.6, 0), paint.darkened(0.2))
			_part(trunk, Vector3(0.4, 0.26, 0.4), Vector3(0, 1.78, 0.03), paint.darkened(0.4))
			_part(_joint("LeftItem", arm_left, Vector3(0, -0.56, 0)), Vector3(0.12, 0.16, 0.12), Vector3(0, -0.14, 0), Arena.BRASS)
			_part(_joint("OffItem", arm_left, Vector3(0, -0.56, 0)), Vector3(0.32, 0.04, 0.26), Vector3(0, 0.04, -0.06), Color(0.25, 0.2, 0.3))
			_part(_joint("RightItem", arm_right, Vector3(0, -0.56, 0)), Vector3(0.06, 0.05, 0.85), Vector3(0, 0, -0.4), Color(0.4, 0.35, 0.6), 0.6)
		"sorcerer":
			_part(trunk, Vector3(0.58, 0.44, 0.4), Vector3(0, 0.64, 0), paint.darkened(0.2))
			_part(trunk, Vector3(0.34, 0.16, 0.36), Vector3(0, 1.79, 0.02), paint.lightened(0.35))
			for hand: Array in [["LeftItem", arm_left], ["RightItem", arm_right]]: # the magic hangs on these
				_joint(hand[0], hand[1], Vector3(0, -0.56, 0))
		"ranger":
			_part(trunk, Vector3(0.38, 0.22, 0.4), Vector3(0, 1.76, 0.03), paint.darkened(0.25))
			_part(trunk, Vector3(0.6, 0.1, 0.4), Vector3(0, 1.4, 0), Arena.WOOD)
			_part(trunk, Vector3(0.14, 0.62, 0.14), Vector3(0, 1.25, 0.25), Arena.WOOD.darkened(0.25)).rotation.z = 0.5
			var longbow := _joint("LeftItem", arm_left, Vector3.ZERO)
			for limb: Array in [[0.38, 0.22], [-0.38, -0.22]]:
				_part(longbow, Vector3(0.05, 0.8, 0.05), Vector3(0, -0.56 + limb[0], -0.24), Arena.WOOD).rotation.x = limb[1]
			for hand: Array in [["RightItem", arm_right, 0.62], ["OffItem", arm_left, 0.5]]:
				var edge := _joint(hand[0], hand[1], Vector3.ZERO)
				_part(edge, Vector3(0.05, 0.07, hand[2]), Vector3(0, -0.56, -float(hand[2]) / 2 - 0.05), STEEL)
				_part(edge, Vector3(0.18, 0.06, 0.05), Vector3(0, -0.56, -0.05), Arena.BRASS)
		"rogue":
			_part(trunk, Vector3(0.36, 0.2, 0.38), Vector3(0, 1.76, 0.03), paint.darkened(0.3))
			# The quiver across the back is how a rogue is told apart.
			var quiver := _part(trunk, Vector3(0.14, 0.66, 0.14), Vector3(0.04, 1.18, 0.25), Arena.WOOD.darkened(0.25))
			quiver.rotation.z = -0.6
			for shaft: float in [-0.04, 0.04]:
				_part(quiver, Vector3(0.02, 0.2, 0.02), Vector3(shaft, 0.4, 0), Color(0.9, 0.85, 0.7))
			var bow := _joint("LeftItem", arm_left, Vector3.ZERO)
			_part(bow, Vector3(0.05, 0.05, 0.3), Vector3(0, -0.56, -0.14), Arena.WOOD)
			for limb: Array in [[0.3, 0.3], [-0.3, -0.3]]:
				var piece := _part(bow, Vector3(0.05, 0.56, 0.05), Vector3(0, -0.56 + limb[0], -0.24), Arena.WOOD)
				piece.rotation.x = limb[1]
			_part(bow, Vector3(0.012, 1.1, 0.012), Vector3(0, -0.56, -0.16), Color(0.85, 0.85, 0.8))
			var blade := _joint("RightItem", arm_right, Vector3.ZERO)
			_part(blade, Vector3(0.06, 0.05, 0.55), Vector3(0, -0.56, -0.3), STEEL)
			_part(blade, Vector3(0.2, 0.06, 0.05), Vector3(0, -0.56, -0.05), Arena.BRASS)
		"priest":
			_part(trunk, Vector3(0.6, 0.46, 0.42), Vector3(0, 0.62, 0), paint.darkened(0.12))
			_part(trunk, Vector3(0.34, 0.12, 0.34), Vector3(0, 1.79, 0), paint.darkened(0.25))
			# A lantern at the hip and a shield with the emblem.
			_part(trunk, Vector3(0.14, 0.2, 0.14), Vector3(0.34, 0.74, -0.1), Color(1.0, 0.82, 0.4), 2.0)
			_part(trunk, Vector3(0.18, 0.03, 0.18), Vector3(0.34, 0.86, -0.1), Arena.BRASS)
			_part(arm_left, Vector3(0.08, 0.6, 0.5), Vector3(-0.11, -0.45, -0.1), STEEL)
			_part(arm_left, Vector3(0.02, 0.22, 0.22), Vector3(-0.16, -0.45, -0.1), Color(1.0, 0.82, 0.4), 1.0)
			var mace := _joint("RightItem", arm_right, Vector3.ZERO)
			_part(mace, Vector3(0.06, 0.06, 0.6), Vector3(0, -0.56, -0.28), Arena.WOOD)
			_part(mace, Vector3(0.18, 0.18, 0.18), Vector3(0, -0.56, -0.62), STEEL.darkened(0.2))
		"mechanic":
			_part(trunk, Vector3(0.44, 0.7, 0.05), Vector3(0, 0.95, -0.2), Arena.WOOD.darkened(0.4))
			_part(trunk, Vector3(0.36, 0.12, 0.36), Vector3(0, 1.78, 0), paint.darkened(0.4))
			_part(arm_right, Vector3(0.22, 0.22, 0.06), Vector3(0, -0.56, -0.12), Arena.BRASS)


## Four legs, a trunk and a head of boxes, with the joints the motion asks for.
func _plain_beast(shape: Dictionary) -> void:
	var tall: float = shape["height"]
	var fur := Color(0.40, 0.34, 0.28)
	var hips := _joint("Hips", _body, Vector3(0, tall * 0.62, 0))
	var torso := _joint("Torso", hips, Vector3.ZERO)
	_part(hips, Vector3(tall * 0.28, tall * 0.34, tall * 0.55), Vector3(0, 0, tall * 0.26), fur)
	_part(torso, Vector3(tall * 0.32, tall * 0.4, tall * 0.55), Vector3(0, 0, -tall * 0.24), fur.darkened(0.15))
	var head := _joint("Head", torso, Vector3(0, tall * 0.12, -tall * 0.45))
	_part(head, Vector3(tall * 0.24, tall * 0.22, tall * 0.4), Vector3(0, tall * 0.08, -tall * 0.2), fur.lightened(0.1))
	_part(_joint("Jaw", head, Vector3(0, 0, -tall * 0.2)), Vector3(tall * 0.14, tall * 0.05, tall * 0.2), Vector3(0, -tall * 0.05, -tall * 0.08), fur.darkened(0.3))
	_part(_joint("Tail", hips, Vector3(0, tall * 0.08, tall * 0.5)), Vector3(tall * 0.08, tall * 0.08, tall * 0.4), Vector3(0, 0, tall * 0.18), fur)
	for side: Array in [["Left", -1.0], ["Right", 1.0]]:
		for leg: Array in [["Arm", "Forearm", "Hand", torso, -0.4, 0.05], ["Leg", "Shin", "Foot", hips, 0.4, -0.05]]:
			var upper := _joint(side[0] + leg[0], leg[3], Vector3(tall * 0.13 * side[1], -tall * 0.06, tall * leg[4]))
			_part(upper, Vector3(tall * 0.1, tall * 0.28, tall * 0.12), Vector3(0, -tall * 0.13, 0), fur)
			var lower := _joint(side[0] + leg[1], upper, Vector3(0, -tall * 0.26, tall * leg[5]))
			_part(lower, Vector3(tall * 0.08, tall * 0.24, tall * 0.09), Vector3(0, -tall * 0.12, 0), fur.darkened(0.1))
			_part(_joint(side[0] + leg[2], lower, Vector3(0, -tall * 0.24, 0)), Vector3(tall * 0.1, tall * 0.06, tall * 0.16), Vector3(0, -tall * 0.03, -tall * 0.04), fur.darkened(0.3))


func apply(state: Dictionary) -> void:
	data = state
	target_pos = state["pos"]
	target_yaw = state["yaw"]
	_grow(state.get("large", 0) > 0)
	if _collider != null:
		_collider.disabled = state["dead"] or state.get("captured", false) or predicted or state.get("falling", false)
	if kind == "ranger":
		var bow: bool = state.get("weapon", "bow") == "bow"
		_show("LeftItem", bow)
		_show("Stowed", bow)
		_show("RightItem", not bow)
		_show("OffItem", not bow)
		_show("BackItem", not bow)
	elif kind == "rogue":
		var archer: bool = state.get("weapon", "bow") == "bow"
		_show("LeftItem", archer)
		_show("Stowed", archer)
		_show("RightItem", not archer)
		_show("BackItem", not archer)
	elif kind == "warlock":
		var way: String = state.get("weapon", "beam")
		var reads: bool = way in ["flame", "mock"]
		_show("RightItem", way == "blade")
		_show("OffItem", reads)
		_show("LeftItem", not reads)
		_show("Stowed", not reads and "tome" in state.get("pact", {}).get("gifts", []))
	elif kind == "fighter":
		var two: bool = state.get("grip", "") == "two"
		_show("LeftItem", not two)
		_show("Shield", not two)
		_back_shield.visible = two and not _first_person
	elif kind == "priest":
		_show("RightItem", state.get("react", "") == "on")
		_show("Stowed", state.get("react", "") != "on")
	var ailing := Conditions.present(state)
	_fade(state.get("hidden", false) or "invisible" in ailing)
	_cover(OPEN if open else Color(0.52, 0.53, 0.52, 0.86) if "petrified" in ailing else coat)
	_frozen = "petrified" in ailing or "paralyzed" in ailing
	_motion.dazed = Conditions.helpless(state) != "" and not _frozen
	_motion.angry = kind == "barbarian" and state.get("rage", 0) > 0
	_show_gifts(state)
	var status := ""
	if state.get("captured", false):
		status = " · взят живым"
	elif state["dead"]:
		status = " · пал"
	elif state["dying"]:
		status = " · умирает"
	elif state["stable"]:
		status = " · без сознания"
	elif open:
		status = " · ОТКРЫТ"
	elif not Conditions.present(state).is_empty():
		status = " · " + ", ".join(Array(Conditions.present(state)).slice(0, 2).map(func(ailment: String) -> String: return Conditions.title(state, ailment)))
	elif state.get("hidden", false):
		status = " · скрыт"
	elif form != "" and not Pets.is_pet(kind):
		status = " · " + str(Forms.body(form)["name"]).to_lower()
	elif state.get("rage", 0) > 0:
		status = " · в ярости"
	_label.text = "" if own else "%s\n%d/%d HP%s" % [state["name"], state["hp"], state["max_hp"], status]
	if kind == "familiar" and not own and state["hp"] == state["max_hp"] and status == "": # nobody counts the feathers of a whole bird
		_label.text = state["name"]
	_show_senses("backs" if backs else state.get("senses", ""))
	_label.modulate = Color(OPEN, 1.0) if open else Color(1.0, 0.72, 0.5) if C.MONSTERS.has(kind) else Color(0.85, 0.95, 1.0)


## What a foe knows of the heroes, or that it backs away, over its name: a word of view/sense_mark.gd or "".
func _show_senses(senses: String) -> void:
	if senses != "" and _senses == null:
		_senses = SenseMark.new()
		_senses.setup(_label)
	if _senses != null:
		_senses.follow("" if own else senses)


## The marks under the name of a boss that stands. left: how often its will may still turn a save.
func show_will(boss: bool, left: int) -> void:
	var seen: bool = boss and not own and not data["dead"] and not data.get("captured", false)
	if seen and _will == null:
		_will = WillMarks.new()
		_will.setup(_label)
	if _will != null:
		_will.visible = seen
		_will.follow(left)


func _cover(color: Color) -> void:
	if color == _coat:
		return
	_coat = color
	_stone = null
	if color.a > 0.0:
		_stone = StandardMaterial3D.new()
		_stone.albedo_color = color
		_stone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for mesh: Node in _body.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = _stone


## Eight flat sides: the die of the bard and the splinters of the pattern.
static func _gem(size: float, color: Color) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for i in 4:
		for tip: Vector3 in [Vector3.UP, Vector3.DOWN]:
			var corners := [tip * 1.25, around[(i + 1) % 4], around[i]] if tip == Vector3.UP else [tip * 1.25, around[i], around[(i + 1) % 4]]
			tool.set_normal((corners[0] + corners[1] + corners[2]).normalized())
			for corner: Vector3 in corners:
				tool.add_vertex(corner * size)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = Arena.material(color, 0.7)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Where the things that float around a head are.
func set_open(on: bool) -> void:
	if on != open:
		open = on
		apply(data)


func _crown() -> float:
	return Physique.crown(kin) - 0.16 if form == "" else float(Forms.body(form)["height"]) + 0.12


func dreaming() -> bool:
	return _dream != null and _dream.visible


func _show_gifts(state: Dictionary) -> void:
	var holds: bool = state.get("bardic", 0) > 0 and state["hp"] > 0
	if holds and _die == null:
		_die = _gem(0.085, Color(1.0, 0.78, 0.25))
		_die.position = Vector3(-0.5 if own else 0.44, _crown(), 0.05) # the own one keeps clear of the crosshair
		_body.add_child(_die)
	if _die != null:
		_die.visible = holds and not _first_person
	var dreams: bool = state["hp"] > 0 and Conditions.spellbound(state, "hypnotic")
	if dreams and _dream == null:
		_dream = Node3D.new()
		for i in 3:
			var splinter := _gem(0.06, [Color(0.95, 0.4, 0.75), Color(0.35, 0.75, 1.0), Color(1.0, 0.85, 0.35)][i])
			splinter.position = Vector3(0.36, 0, 0).rotated(Vector3.UP, TAU * i / 3.0)
			_dream.add_child(splinter)
		_dream.position = Vector3(0, _crown(), 0)
		_body.add_child(_dream)
	if _dream != null:
		_dream.visible = dreams
	var held: bool = Conditions.spellbound(state, "entangle") and not state["dead"]
	if held and _fetters == null:
		_fetters = Wild.fetters(float(C.MONSTERS.get(kind, Forms.body(form)).get("radius", C.ACTOR_RADIUS)))
		add_child(_fetters)
	if _fetters != null:
		_fetters.visible = held
	var bound: bool = Conditions.spellbound(state, "ensnare") and not state["dead"]
	if bound and _vines == null:
		_vines = Trail.bonds(float(C.MONSTERS.get(kind, Forms.body(form)).get("radius", C.ACTOR_RADIUS)), 1.8 * _body.scale.y if form == "" else float(Forms.body(form)["height"]))
		add_child(_vines)
	if _vines != null:
		_vines.visible = bound
	var marked: bool = not state.get("marked", []).is_empty() and not state["dead"] and not state.get("captured", false)
	if marked and (_sign == null or _sign_own != hunted):
		if _sign != null:
			_sign.queue_free()
		_sign = Trail.sign(hunted)
		_sign_own = hunted
		add_child(_sign)
	if _sign != null:
		_sign.visible = marked
	var bears: String = "" if state["dead"] or state.get("captured", false) or cursed == "" else cursed + (" own" if cursed_own else "")
	if bears != _curse_of:
		_curse_of = bears
		if _curse != null:
			_curse.queue_free()
			_curse = null
		if bears != "":
			_curse = Abyss.curse(cursed, cursed_own)
			add_child(_curse)
	var praying: bool = state.get("pact", {}).get("rite", 0) > 0 and state["hp"] > 0
	if praying and _circle == null:
		_circle = Abyss.circle(look)
		_circle.position.y = 0.05
		add_child(_circle)
	if _circle != null:
		_circle.visible = praying
	var stunned: bool = state["hp"] > 0 and "stunned" in Conditions.present(state)
	if stunned and _stars == null:
		_stars = Node3D.new()
		for i in 4:
			var spark := _gem(0.055, Color(1.0, 0.85, 0.3))
			spark.position = Vector3(0.32, 0.03 * (i % 2), 0).rotated(Vector3.UP, TAU * i / 4.0)
			_stars.add_child(spark)
		_stars.position = Vector3(0, _crown() + 0.12, 0)
		_body.add_child(_stars)
	if _stars != null:
		_stars.visible = stunned and not _first_person
	var hallowed: bool = state.get("blade", 0) > 0 and not state["dead"]
	if hallowed and _glow == null and _joints.has("RightItem"):
		_glow = Oath.glow()
		_joints["RightItem"].add_child(_glow)
	if _glow != null:
		_glow.visible = hallowed
	var burns: bool = state.get("searing", false) and state["hp"] > 0
	if burns and _flames == null:
		_flames = Oath.flames(float(C.MONSTERS.get(kind, Forms.body(form)).get("radius", C.ACTOR_RADIUS)))
		add_child(_flames)
	if _flames != null:
		_flames.visible = burns and not _first_person
	var guards: bool = kind == "paladin" and on_map and state["hp"] > 0 and not state["dead"] and not state.get("captured", false) and Conditions.helpless(state) == ""
	if guards and _aura == null:
		_aura = Oath.ring(C.AURA_RADIUS)
		_aura.position.y = 0.04
		add_child(_aura)
	if _aura != null:
		_aura.visible = guards
	_show_magic(state)
	if glowing and _wisp == null:
		_wisp = _gem(0.07, Color(0.85, 0.93, 1.0))
		(_wisp.material_override as StandardMaterial3D).emission_energy_multiplier = 2.5
		_wisp.position = Vector3(0.3, _crown() + 0.2, 0)
		_body.add_child(_wisp)
	if _wisp != null:
		_wisp.visible = glowing and not state["dead"]


## The element over the palms of a sorcerer, a golden ring round it while a changed spell is
## ready, and the smoke at the lips of whoever holds a dragon's breath.
func _show_magic(state: Dictionary) -> void:
	var magic: Dictionary = state.get("sorcery", {})
	if not magic.is_empty() and _joints.has("LeftItem") and _joints.has("RightItem"):
		if _element != magic["element"]:
			_element = magic["element"]
			for old in _palms:
				old.queue_free()
			_palms.clear()
			for hand: String in ["LeftItem", "RightItem"]:
				var light := Surge.palm(_element)
				light.position = Vector3(0, 0.0, -0.17) # before the palm, so above it when the forearm is level
				_joints[hand].add_child(light)
				_palms.append(light)
			_faint = -1.0 # the new pieces are painted like the rest
			_repaint()
		for light in _palms:
			light.get_node("Craft").visible = not (magic["craft"] as Array).is_empty()
	var held := str(state.get("breath", "")) if state["hp"] > 0 else ""
	if held != _smoke_of:
		_smoke_of = held
		if _smoke != null:
			_smoke.queue_free()
			_smoke = null
		if held != "":
			_smoke = Surge.smoke(held)
			if form == "":
				_smoke.position = Vector3(0, 0.13, -0.2)
				_joints["Head"].add_child(_smoke)
			else:
				_smoke.position = Vector3(0, float(Forms.body(form)["height"]) * 0.8, -float(Forms.body(form)["height"]) * 0.7)
				_body.add_child(_smoke)
			_smoke.visible = not _first_person


## How strongly the magic burns over the hands: a spark at rest, full while a spell is made.
func _burn(delta: float, down: bool) -> void:
	if not _palms.is_empty():
		var magic: Dictionary = data["sorcery"]
		var want := 0.0 if down or busy else 1.35 if _motion.playing() in ["unleash", "launch", "press"] else 1.15 if focus else 0.95 if magic["innate"] > 0 else 0.62
		_power = move_toward(_power, want, delta * (5.0 if want > _power else 2.2))
		var clock := Time.get_ticks_msec() * 0.001
		for i in _palms.size():
			var light := _palms[i]
			light.visible = _power > 0.02
			light.scale = Vector3.ONE * maxf(_power, 0.02) * (1.0 + 0.06 * sin(clock * 7.0 + i))
			(light.get_node("Motes") as Node3D).rotation.y = clock * (2.2 + _power) * (1.0 if i == 0 else -1.0)
			(light.get_node("Craft") as Node3D).rotation = Vector3(0.5 * sin(clock * 1.3), clock * -1.6, 0.5 * cos(clock * 1.3))
	if _smoke != null and _smoke.visible:
		Surge.drift(_smoke, Time.get_ticks_msec() * 0.001)


## A hidden hero is drawn faintly: the team sees them, the monsters do not. So is anyone
## who stands between the camera and the player's own hero.
## The giant in the blood: the body follows within a second, what others bump into at once.
func _grow(large: bool) -> void:
	if kin == "" or form != "" or large == _large:
		return
	_large = large
	_size = Physique.scale_of(kin, large) if is_carved() else float(Kin.body(kin, large)["height"]) / Forms.TALL
	var shape := Kin.body(kin, large)
	_label.position.y = float(shape["height"]) + 0.6
	if _collider != null:
		var capsule := _collider.shape as CapsuleShape3D
		capsule.height = shape["height"]
		capsule.radius = shape["radius"]
		_collider.position.y = float(shape["height"]) / 2


func _fade(hidden: bool) -> void:
	_hidden = hidden
	_repaint()


func set_near(on: bool) -> void:
	if on != _near:
		_near = on
		_repaint()


func _repaint() -> void:
	var faint := maxf(ghostly, 0.8 if _near else (0.65 if _hidden else 0.0))
	if faint == _faint:
		return
	_faint = faint
	for mesh: Node in _body.find_children("*", "GeometryInstance3D", true, false):
		(mesh as GeometryInstance3D).transparency = faint


func _show(joint: String, on: bool) -> void:
	if _joints.has(joint):
		(_joints[joint] as Node3D).visible = on


## From the eyes a kick would be invisible: the leg appears for as long as it is up.
func _show_leg(on: bool) -> void:
	_leg_out = on
	for name: String in ["RightLeg", "RightShin", "RightFoot"]:
		if _joints.has(name):
			for child: Node in _joints[name].get_children():
				if child is VisualInstance3D or str(child.name).ends_with("Shape"):
					(child as Node3D).visible = on or not _first_person


## Seen from the eyes: only the forearms and what they hold stay.
func set_first_person(on: bool) -> void:
	if on == _first_person:
		return
	_first_person = on
	_motion.first_person = on
	for name: String in _joints:
		if name == "root" or name.ends_with("Forearm") or name.ends_with("Item") and name != "BackItem" or name in ["Leaf", "Page", "Rune", "LeftHand", "RightHand"] or form != "" and name in ["Snout", "Jaw"]:
			continue
		for child: Node in _joints[name].get_children():
			if child is VisualInstance3D or str(child.name).ends_with("Shape"):
				if not is_carved() and name.ends_with("Arm"):
					continue # the plain figure has no separate forearms
				(child as Node3D).visible = not on
	_label.visible = not on
	if _smoke != null:
		_smoke.visible = not on
	if form != "": # the end of the own muzzle low in the view and whatever paw is lifted
		if _joints.has("Snout"):
			var snout: Node3D = _joints["Snout"]
			snout.position += MUZZLE[form] * (1.0 if on else -1.0)
			snout.scale = Vector3.ONE * (0.75 if on else 1.0)
		return
	# Smaller and farther from the eyes: hands at the edges, the view in the middle.
	for side: Array in [["Left", -1.0], ["Right", 1.0]]:
		var arm: Node3D = _joints[side[0] + "Arm"]
		var out := 0.46 if side[1] > 0 or kind not in SHIELDS else 0.62
		var high := 0.36 if side[1] > 0 else 0.30
		if side[1] < 0 and kind == "wizard": # the open pages stay above the lines of the interface
			out = 0.35
			high = 0.44
		if kind == "bard": # both hands stay at the strings
			out = 0.3
			high = 0.47 if side[1] < 0 else 0.4
		arm.position = Vector3(out * side[1], high, -0.42) if on else Vector3(0.36 * side[1], 0.43, 0)
		arm.scale = Vector3.ONE * ((0.6 if side[1] > 0 or kind == "bard" else 0.5) if on else 1.0)


## Something a spell hangs on a joint: "RightItem", "Head", … Falls back to the body.
func wear(joint: String, thing: Node3D) -> void:
	(_joints[joint] if _joints.has(joint) else _body).add_child(thing)


func set_ghostly(how: float) -> void:
	ghostly = how
	_repaint()


## Both hands come forward to shape a spell; a priest lifts the open hand.
func cast(clip := "") -> void:
	for echo in echoes:
		echo.cast(clip)
	if form != "":
		_motion.play("bark" if form == "hound" or _motion is BirdMotion else "howl")
		return
	if clip != "":
		_motion.play(clip)
		return
	_motion.play({"priest": "raise", "bard": "sweep", "monk": "breathe", "paladin": "raise", "ranger": "point", "sorcerer": "launch", "warlock": "curse", "fighter": "point", "barbarian": "point", "rogue": "point"}.get(kind, "cast"))


## A short tune: for a friend, or under a whispered word.
func strum() -> void:
	_motion.play("strum" if form == "" else "howl")


## The shield or the empty hand comes up: a reaction.
func defend() -> void:
	_motion.play("flinch" if form != "" else "guard" if kind in SHIELDS else "parry" if kind == "monk" else "ward")


## The shield or the weapon goes up to meet a blow.
func block() -> void:
	_motion.play("flinch" if form != "" else "guard" if kind in SHIELDS else "parry")


## The shield goes forward with the whole body behind it.
func shove() -> void:
	_motion.play("nod" if form != "" else "bash" if kind in ["fighter", "priest", "paladin"] else ("heave" if kind == "barbarian" else "thrust"))


func roar() -> void:
	_motion.play("roar" if form == "" else "howl")


## Where the magic of the hand that threw last is; `otherwise` when there is none.
func palm_at(otherwise: Vector3) -> Vector3:
	return _palms[_swings % 2].global_position if not _palms.is_empty() and _palms[0].is_inside_tree() else otherwise


## Where the open hand of a warlock is; `otherwise` for a figure without that joint.
func hand_at(otherwise: Vector3) -> Vector3:
	return _joints["RightItem"].global_position if _joints.has("RightItem") and _joints["RightItem"].is_inside_tree() else otherwise


## A dragon's breath: the whole body leans into it. Empty hands go back like wings.
func exhale() -> void:
	_windup = 0.0
	_motion.play(("bark" if form == "hound" else "howl") if form != "" else "exhale_wide" if kind == "sorcerer" else "exhale")


## The dead do not spring up: first the back, then the head.
func rise(seconds: float) -> void:
	_getting_up = seconds
	_body.rotation.x = PI / 2
	_body.position.y = 0.27 * _body.scale.x


## A new body shakes itself.
func arrive() -> void:
	if form != "":
		_motion.play("arrive")


## A small axe from the belt, thrown with the free hand.
func hurl() -> void:
	_motion.play("hurl")


## A gesture of someone who speaks.
func answer() -> void:
	if _motion.playing() == "" and _windup <= 0.0:
		_motion.play("nod" if kind in ["fighter", "priest", "paladin"] or form != "" else "answer") # a shield would hide the face


func glide() -> void:
	_motion.play("glide")


## move: the blow the server names, a monk's fist, palm or foot. stroke: where it comes from in the
## new way of fighting, a key of STROKES in core/hand.gd; "" for the turns the arm takes by itself.
func swing(move := "", stroke := "") -> void:
	for echo in echoes:
		echo.swing(move, stroke)
	_windup = 0.0
	_swings += 1
	if kind == "monk":
		if move == "": # pressed here, the answer is still on its way
			move = Monk.MOVES[int(data.get("combo", 0)) % Monk.MOVES.size()][0]
		_motion.play(move)
		if move == "kick" and _first_person:
			_show_leg(true)
		return
	if form == "bear" and stroke in ["left", "right"]: # the paw of that side
		_motion.play("claw" if stroke == "right" else "claw_left")
		return
	if form != "":
		_motion.play({"wolf": "bite", "cat": "scratch", "hound": "bite", "rat": "bite", "owl": "bark", "raven": "bark", "hawk": "bark"}.get(form, "claw" if _swings % 2 == 1 else "claw_left"))
		return
	var clip := "slash" if _swings % 2 == 1 else "backslash"
	match kind:
		"wizard", "druid":
			clip = "staff"
		"sorcerer":
			clip = "fling" if _swings % 2 == 1 else "fling_left"
		"rogue":
			clip = "shoot" if data.get("weapon", "") == "bow" else ("thrust" if _swings % 2 == 1 else "backslash")
		"lookout":
			clip = "shoot"
		"guard", "keeper":
			clip = "smash"
		"zombie":
			clip = "slam"
		"skeleton":
			clip = "shoot" if move == "shoot" else clip
		"priest":
			clip = "smash" if data.get("react", "") == "on" else "raise"
		"bard":
			clip = "jeer"
		"warlock": # beams are named by the server, the book is read, the blade is swung
			clip = move if move in ["beam", "ray"] else {"flame": "curse", "mock": "tempt"}.get(data.get("weapon", ""), clip)
		"ranger": # the server names the blade; the bow has nothing to name
			clip = {"straight": "stab", "curved": "reap"}.get(move, "loose")
		"barbarian":
			clip = "chop" if _swings % 2 == 1 else "mow"
	if stroke != "":
		_motion.play(HandView.clip(stroke, kind, move), move == "straight") # the straight sword is in the ranger's other hand
	else:
		_motion.play(clip)


## A confirmed smite: a blow from above, or from where the player led it, and the light runs along the blade.
func smite(what: String, stroke := "") -> void:
	_windup = 0.0
	_motion.play("judge" if stroke == "" else HandView.clip(stroke, kind))
	if _joints.has("RightItem"):
		var light := Oath.gleam(what)
		_joints["RightItem"].add_child(light)
		if light.is_inside_tree():
			Oath.run(light)


func flinch() -> void:
	_flinch = 0.25
	_motion.hit()


## The keeper's second phase is read off its cracked lens.
func set_cracked(cracked: bool) -> void:
	if _lens == null:
		return
	var glow := Arena.material(Color(1.0, 0.35, 0.15) if cracked else Color(0.75, 0.95, 1.0), 2.5)
	for mesh: Node in [_lens] + _lens.get_children():
		if mesh is MeshInstance3D:
			(mesh as MeshInstance3D).material_override = glow if cracked or not is_carved() else null
	_lens.rotation.z = 0.6 if cracked else 0.0


func windup(seconds: float) -> void:
	_windup = seconds


func keep_up(seconds: float) -> void:
	_windup = maxf(_windup, seconds)


## After the last snapshot.
func trail(delta: float) -> void:
	var falling: bool = data.get("falling", false)
	if falling:
		position = position.lerp(target_pos, 1.0 - exp(-delta * 2.5)) # seen dropping away
	elif position.distance_to(target_pos) > C.TELEPORT:
		position = target_pos # teleports and new epochs are not interpolated
	position = position.lerp(target_pos, 1.0 - exp(-delta * 20.0) if not falling else 0.0)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-delta * 20.0))


func _process(delta: float) -> void:
	if data.is_empty():
		return
	var falling: bool = data.get("falling", false)
	if not predicted and not led:
		trail(delta)
	if is_instance_valid(steed):
		steed.position = position
		steed.rotation.y = rotation.y
	var down: bool = data["dead"] or data["prone"] or data.get("captured", false)
	var lies := down and not _first_person
	if not is_equal_approx(_body.scale.x, _size * shrunk):
		_body.scale = Vector3.ONE * lerpf(_body.scale.x, _size * shrunk, 1.0 - exp(-delta * 5.0))
	if form == "":
		_getting_up = maxf(0.0, _getting_up - delta)
		_body.rotation.x = lerp_angle(_body.rotation.x, PI / 2 if lies or _getting_up > 0.9 else 0.0, 1.0 - exp(-delta * (12.0 if _getting_up <= 0.0 else 2.6)))
		_body.rotation.z = _body.rotation.z + delta * 6.0 if falling and not _first_person else 0.0
		_body.position.y = lift + hop if hop != 0.0 and not down else lerpf(_body.position.y, 0.27 * _body.scale.x if down or _getting_up > 0.9 else lift + saddle, 1.0 - exp(-delta * (12.0 if down else 5.0)))
	else: # a beast lies on its side
		_body.rotation.z = _body.rotation.z + delta * 6.0 if falling and not _first_person else lerp_angle(_body.rotation.z, PI / 2 if lies else 0.0, 1.0 - exp(-delta * 12.0))
		var height: float = Forms.body(form)["height"]
		_body.position.x = lerpf(_body.position.x, height * 0.6 if lies else 0.0, 1.0 - exp(-delta * 12.0))
		_body.position.y = lerpf(_body.position.y, height * 0.19 if lies else lift, 1.0 - exp(-delta * 12.0))
	if _die != null and _die.visible:
		_die.rotation.y += delta * 2.0
		_die.position.y = _crown() + 0.03 * sin(Time.get_ticks_msec() * 0.003)
	if _leg_out and _motion.playing() != "kick":
		_show_leg(false)
	if _sign != null and _sign.visible: # it hangs above the name and slowly turns
		_sign.position = Vector3(0, (_label.position.y if not lies else 1.0) + 0.42 + 0.05 * sin(Time.get_ticks_msec() * 0.004), 0)
		_sign.rotation.y += delta * 1.5
	if _curse != null: # it turns to nobody in particular, beside the hunter's mark when both are there
		var aside := -0.3 if _sign != null and _sign.visible else 0.0
		_curse.position = Vector3(aside, (_label.position.y if not lies else 1.0) + 0.5 + 0.04 * sin(Time.get_ticks_msec() * 0.003), 0)
		var watcher := get_viewport().get_camera_3d() if is_inside_tree() else null
		if watcher != null: # the sign always faces the one who looks
			var way := watcher.global_position - global_position
			_curse.rotation.y = atan2(way.x, way.z) - rotation.y
	if _circle != null and _circle.visible:
		_circle.rotation.y = -rotation.y + Time.get_ticks_msec() * 0.0004
	if _stars != null and _stars.visible:
		_stars.rotation.y += delta * 4.0
	if calm and _calm == null:
		_calm = Wind.guard_arcs()
		add_child(_calm)
	if _calm != null:
		_calm.visible = calm and not data["dead"]
		_calm.rotation.y -= delta * 1.6
	if _flames != null and _flames.visible:
		Oath.flicker(_flames)
	if _aura != null and _aura.visible:
		_aura.rotation.y = -rotation.y + Time.get_ticks_msec() * 0.00012 # it turns slowly, not with the hero
	if dreaming():
		_dream.rotation.y += delta * 2.6
		for splinter: Node3D in _dream.get_children():
			splinter.rotation.y -= delta * 5.0
	_burn(delta, down)
	_flinch = maxf(0.0, _flinch - delta)
	_windup = maxf(0.0, _windup - delta)
	_body.position.z = 0.18 * (_flinch / 0.25)
	var hold := ""
	if down:
		hold = "down"
	elif _windup > 0.0: # raised weapon: the readable warning before a hit
		hold = "draw" if kind == "lookout" else "windup"
	elif busy:
		hold = "work"
	elif data.get("grappling", 0) != 0:
		hold = "grip"
	elif data.get("grip", "") == "two":
		hold = "two"
	elif kind == "barbarian" and not _first_person:
		hold = "haft"
	elif calm or backs:
		hold = "calm"
	elif data.get("hidden", false) and (kind in ["rogue", "ranger"] or form != ""):
		hold = "sneak"
	if _frozen and not down:
		return # not a muscle moves
	_motion.on_map = on_map and not falling
	_motion.focus = focus
	if _motion is BirdMotion:
		_fly(delta, down)
		_motion.aloft = aloft and not down
		_motion.step(delta, _air, _body.global_rotation.y, hold, _body.scale.x)
		return
	if _motion is Motion:
		_motion.riding = saddle > 0.0
	_motion.step(delta, position, rotation.y, hold, _body.scale.x)


func away_from_perch() -> float:
	return 0.0 if _air == Vector3.INF or perch == Vector3.INF else _air.distance_to(perch)


## Where the eyes are drawn: a bird is not where the server counts it.
func eyes_at(height: float) -> Vector3:
	return _air + Vector3(0, 0.33, 0) if _motion is BirdMotion and _air != Vector3.INF else position + Vector3(0, height, 0)


## A bird is drawn where it sits or circles; its name goes with it.
func _fly(delta: float, down: bool) -> void:
	var goal := position if down or perch == Vector3.INF else perch
	if _air == Vector3.INF or _air.distance_to(goal) > 8.0:
		_air = goal
	var before := _air
	_air = _air.lerp(goal, 1.0 - exp(-delta * 7.0))
	var way := _air - before
	var turn := perch_yaw
	if Vector2(way.x, way.z).length() > delta * 1.2: # it looks where it flies
		turn = atan2(-way.x, -way.z)
	_body.global_position = _air
	_body.rotation.y = lerp_angle(_body.rotation.y, turn - rotation.y, 1.0 - exp(-delta * 9.0))
	_label.position = _body.position + Vector3(0, 0.62, 0)
