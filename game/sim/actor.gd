extends CharacterBody3D
## Authoritative body of a hero or a monster. Only the server changes it.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Map := preload("res://core/map.gd")
const Conditions := preload("res://core/conditions.gd")
const Forms := preload("res://core/forms.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Pact := preload("res://core/pact.gd")
const Kin := preload("res://core/kin.gd")
const Kindred := preload("res://sim/kindred.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Pets := preload("res://core/pets.gd")
const Stocks := preload("res://core/stocks.gd")
const Combat := preload("res://core/combat.gd")
const Ways := preload("res://core/ways.gd")
const Footing := preload("res://core/footing.gd")
const Breath := preload("res://sim/breath.gd")

var id := 0
var kind := "fighter"
var look := "" # the outfit, appearance only
var guise := "" # face, hair and colours, see core/guise.gd
var bio := "" # what the player tells the table about the hero
var seat := -1
var stats: Dictionary = {}
var hp := 1
var max_hp := 1
var yaw := 0.0
var moving := false
var radius := C.ACTOR_RADIUS
var base_speed := C.WALK_SPEED
var tall := Forms.TALL
var eyes := Forms.EYES
var kin := "" # the species and the branch of it, see core/kin.gd
var line := ""

# Every deadline is an absolute simulation tick: ready when tick >= value.
# The clocks of the action, the bonus action and the reaction are moved by sim/tempo.gd alone.
var attack_ready_at := 0
var dodge_ready_at := 0
var dodge_until := 0
var dodge_dir := Vector3.ZERO
var windup_until := 0
var windup_target := 0
var channel_until := 0
var channel_kind := "" # "cut", "pick:<brace>" or "turn:<mirror>"
var captured := false # taken alive: out of the fight but not dead
var mercy := false # this hero's melee hits spare instead of killing
var focus := false # a weapon or a book is raised; nothing depends on it
var order := "" # the game master's standing order to a monster
var prone := false
var stands_at := 0
var block_side := "" # where that block went, a key of SIDES in core/hand.gd
var riposte := 0 # the foe a counter block has opened to this hero, and until when the next blow at it is perfect
var riposte_until := 0
var block_at := 0.0 # a block was raised, in ticks as the player saw them, and when the next one may be: sim/block.gd
var block_ready_at := 0
var rolled_at := 0.0 # the moment the last roll was asked for, see sim/roll.gd
var fresh_at := 0 # the tick the breath is whole again at
var winded := false # out of breath: walks until some of it is back, see sim/breath.gd
var dash_short := false # the dash below is that of a bonus action
var gait := "" # what a run costs now, a word of sim/breath.gd; recomputed by the server every tick
var ran := false # the last step was made by the run key
var loud_until := 0 # a blow or the words of a spell are still in the air: sim/senses.gd
var run_up: Array = [] # a run straight on, in the new way: [from, to, the tick of the last step], see sim/charge.gd
var rolls := 0 # so many steps aside so far: the player's screen knows by it which of its own have begun
var open_until := 0 # has just struck: a perfect blow is critical, see core/hand.gd
var hand_at := Vector3.ZERO # where the player points the blow, over the floor
var stroke := "thrust" # where it comes from, a key of STROKES in core/hand.gd
var moment := 0 # the tick the player saw when they pressed: how the hands trembled then, see core/flight.gd
var steady_until := 0 # just got up: no shove throws this one down, see core/footing.gd
var will_used := 0 # so many failed saves a boss has turned in this scene, see sim/will.gd
var daze_at := 0 # when a boss may be stunned again
var sapped_until := 0
var sap_at := 0 # when a sword may spoil its next attack again, in the new way: core/hand.gd
var dying := false
var stable := false
var dead := false
var next_death_save := 0
var tally := {"successes": 0, "failures": 0}
var buffered: Dictionary = {}
var past: Array = [] # where a foe has just stood: [tick, position], see sim/past.gd

# Class resources and short-lived states.
var bonus_ready_at := 0
var reaction_ready_at := 0
# The turn of a hero in the new way of fighting, see core/turns.gd; sim/tempo.gd alone reads and moves these too.
var hands_at := 0 # when the next blow may begin
var blows := 0 # what is left of an Attack action
var blows_until := 0
var shoved := false # one of the blows of this Attack action was a shove
var extra_until := 0 # one more action, of the surge
var slot_lock_until := 0
var react := "" # the chosen reaction mode
var ways := Ways.fresh() # hero: dice or hands for each sort of deeds, see core/ways.gd
var deed := Ways.HANDS # and how the one it is about was begun
var dealt: Dictionary = {} # hero: slot -> the card to be played next, see sim/games.gd
var bags: Dictionary = {} # and what is still in the bag of every slot
var deals := 0
var met: Dictionary = {} # the cards this player knows
var favourites: Dictionary = {} # slot -> the favourite card
var once := false # the next deed goes the other way, see sim/way.gd
var feel := "plain" # how strict the small games are for this player, core/games/ease.gd
var slips := 0 # games gone wrong running
var jolted_until := 0 # struck a moment ago: the hand is not steady
var grade := "" # how well the small game of the last deed went, "" without one
var guards := {} # of a foe that has raised its arm: number of a hero -> whether he meets this blow by the dice, see sim/guard.gd
var asks := true # in the new way of fighting the player answers by hand, and the mode above is only for what cannot be asked
var slots: Array = [0, 0, 0]
var winds := 0 # fighter: second wind charges
var surges := 0 # fighter: action surge
var surge_swings := 0
var surge_until := 0
var arrows := 0
var splinters := false # the last arrow that has struck somebody was whole: the next one breaks
var weapon := "" # rogue: "bow" or "sword"
var shield_until := 0
var sneak_ready_at := 0
var vex_target := 0
var vex_until := 0
var hidden := 0 # the Stealth total that must be beaten, 0 when in the open
var hide_serial := 0
var conc: Dictionary = {} # {"kind", "until", "targets", "zone"}
var dash_until := 0
var disengage_until := 0
var aided_by := 0 # who has helped: sim/help.gd
var aided_until := 0 # a hero: the next blow has advantage; a foe: the next blow of anybody but that one at it has
var eluding_until := 0 # keeps out of the way and does nothing else: sim/stance.gd
var slow_until := 0
var slowed := false # recomputed by the server every tick
var falling_until := 0
var inspiration := false
var use_inspiration := true
var grip := "" # fighter: "" sword and shield, "two" the sword in both hands
var trick := "" # rogue: what a sneak attack trades one die for
var grappling := 0 # whom this hero holds
var grappled_by := 0
var escape_at := 0
var wrest_off := 0 # sim/wrest.gd: the hands drop at this tick unless the key goes down again
var wrest_spurred := false
var ailments: Array[Dictionary] = [] # {"kind", "source", "until"}, see sim/ailments.gd
var exhaustion := 0
var temp_hp := 0 # lost first, never added up
var sparks := 0 # priest and paladin: Channel Divinity
var potions := 0
var hit_dice := 0
var recovered := false # wizard: Arcane Recovery already used
var rages := 0 # barbarian
var rage_until := 0
var rage_ends := 0 # however often it is prolonged
var reckless := false # chosen for the next blows
var reckless_until := 0 # both sides have advantage
var frenzy_at := 0 # once a round
var cleave_at := 0
var hatchets := 0
var verses := 0 # bard: Bardic Inspiration left to give
var bardic_until := 0 # anybody: holds a die given by a bard
var shapes := 0 # druid: Wild Shape
var shape := "" # the beast chosen for the next change
var form := "" # the beast worn now
var form_until := 0
var claw_at := 0 # until when the second blow of a pair still belongs to the first
var trip_at := 0
var stray := false # a cat nobody saw changing: no foe pays it any mind
var lit_until := 0 # anybody: glows with a starry wisp and cannot be invisible
var poise := 0 # monk: focus points
var renewed := false # Uncanny Metabolism already used
var style := "" # what a flurry does to those it hits
var stunning := false # the next blow that lands tries to stun
var stun_at := 0
var flurry: Dictionary = {} # {"left", "at", "target", "hits", "paid"} while one is under way
var combo := 0 # which limb strikes next
var daggers := 0
var patient_until := 0 # Patient Defense: attacks have disadvantage
var shaken_until := 0 # anybody: the next attack against has advantage
var smite := "" # paladin: which smite the next blow would carry
var smiting := false # held ready
var smite_free := false # the oath's own Divine Smite, without a slot
var lay := 0 # Lay On Hands: hit points left in the pool
var portion := 0 # and what one touch gives
var blade_until := 0 # Sacred Weapon
var sense_until := 0 # Divine Sense
var marks := 0 # ranger: castings of Hunter's Mark without a slot
var prey := "" # which of Hunter's Prey was chosen at the last rest
var prey_used := false # and whether it has already served, so it stays until the next one
var prey_at := 0
var snaring := false # Ensnaring Strike held ready
var nick_at := 0
var offhand: Dictionary = {} # {"at", "target"}: the second blade on its way
var owner_id := 0 # whoever follows a hero, see core/pets.gd: whose it is
var quarry := 0 # whom it was sent at
var goal := Vector3.ZERO # where it was told to wait
var circle := 2 # steed: the circle of the spell that called it
var rider := 0 # steed: who sits on it
var helping_until := 0 # familiar: it is in its quarry's way
var struck_by := "" # what kind of harm came last; the raised fear light
var risen := false # a dead foe: somebody has raised the body
var mount := 0 # hero: the steed under the saddle
var steed_free := false # paladin: the steed comes without a slot once
var steed_gift := false # and has already given its gift
var eyes_until := 0 # wizard: looks through the eyes of the familiar
var pocket := "" # the form of a familiar put away between the worlds
var pocket_hp := 0
var stride_until := 0 # anybody: Longstrider
var haste_until := 0 # anybody: Haste, of a spell or a potion
var haste_by := 0 # whose concentration holds it, 0 for a potion
var haste_next := 0 # when the extra attack comes again
var heels_until := 0 # hero: the boots of speed
var died_at := 0 # hero: Revivify asks how long ago
var lamed_until := 0 # anybody: an arrow in the leg, the mastery of the longbow
var trodden := 0.0 # anybody: metres walked over thorns since the last prick
var points := 0 # sorcerer: sorcery points
var restored := false # Sorcerous Restoration already used
var innates := 0
var innate_until := 0
var element := "" # what the magic is made of now
var known: Array[String] = [] # the two options of Metamagic
var craft: Array[String] = [] # those held ready for the next spell
var crafted := false # one has served, so the choice is made
var gifts: Array[String] = [] # warlock: the five invocations
var pledged := false # the first blow or spell has sealed them
var cunning := false # Magical Cunning already used
var rite: Dictionary = {} # {"until", ...} while it goes on
var beams: Dictionary = {} # {"left", "goal", "at", ...}: those of a volley still to come
var repel := true # beams throw back
var wound := "" # what kind of harm the blade of the pact does
var forged := false # the blade has been called
var hexing := "" # the ability the next curse hampers
var dooming := false # Eldritch Smite held ready
var doom_at := 0
var gloom: Array = [] # anybody: the balls of darkness of this match, one list for all
var searing: Dictionary = {} # anybody: {"source", "circle", "next", "until"} while a searing smite burns
var flee_until := 0 # driven off, no will of its own
var flee_to := Vector3.ZERO
var kin_used: Dictionary = {} # how often each gift was used since the last long rest
var kin_ready := false # a gift that goes off by itself is allowed to
var large_until := 0 # goliath: twice the size
var savage_at := 0
var tremor_until := 0 # dwarf: listening to the stone
var chilled_until := 0 # anybody: wounds do not close after a chill touch
var mirage: Dictionary = {} # forest gnome: {"at", "until", "wise"} while a false sound goes on
var brews: Dictionary = {} # what was drunk and still works, core/items.gd BREWS
var ablaze := 0 # anybody: the tick the fire bites next, 0 when not burning
var pinned_until := 0 # anybody: stepped on a caltrop
var lent := 0 # the circle of a spell cast for free, only while it is being cast
var studied: Array[String] = [] # the spells of the book this hero has prepared
var shut: Array[String] = [] # class spells the wizard has put away, his leaves and whether a short rest lets him change one: sim/book.gd
var leaves: Array = []
var recall := false
var sealed := false # the first of them was cast, so the choice is made
var prayed := false # Prayer of Healing helps once until a long rest
var away_until := 0 # anybody: blinked out of this world
var feathered := false # a word has made the fall soft
var leaping := false # this dodge is a leap of nine metres
var mired := false # the ground or a spell halves the pace; these three are renewed every tick
var flying := false
var springy := false # the leap is ready
var clock := 0 # the last tick this body moved, for the timed speed changes

var _capsule := CollisionShape3D.new()
var fears: Array[Vector3] = [] # where the sources of fear stand, renewed every tick

# Intent for this tick, filled by a player, the game master or the AI.
var wish := Vector3.ZERO
var running := false
var input_until := 0


func setup(actor_id: int, actor_kind: String, data: Dictionary, at: Vector3, combat := Combat.OLD) -> void:
	id = actor_id
	kind = actor_kind
	stats = data
	max_hp = int(data["max_hp"])
	hp = max_hp
	position = at
	var body: Dictionary = data if Pets.is_pet(kind) else C.MONSTERS.get(kind, {})
	studied.assign(Grimoire.FIRST.get(kind, []))
	kin = data.get("kin", "")
	line = data.get("line", "")
	radius = float(body.get("radius", C.ACTOR_RADIUS))
	base_speed = float(body.get("speed", C.WALK_SPEED))
	tall = float(body.get("height", Forms.TALL))
	eyes = float(body.get("eyes", Forms.EYES))
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	if is_hero():
		react = C.REACTIONS[kind][0][0]
		if kind == "rogue":
			weapon = "bow"
		if kind == "druid":
			shape = Forms.ORDER[0]
		if kind == "monk":
			style = C.STYLES[0][0]
		if kind == "paladin":
			smite = C.SMITES.keys()[0]
			portion = C.PORTIONS[0]
		if kind == "ranger":
			weapon = "bow"
			prey = C.PREY[0][0]
		if kind == "sorcerer":
			element = Sorcery.ELEMENTS.keys()[0]
			known.assign(["careful", "quickened"])
		if kind == "warlock":
			weapon = "beam"
			gifts.assign(Pact.FIRST)
			wound = Pact.HARMS.keys()[0]
			hexing = Pact.ABILITIES.keys()[0]
		refill(combat)
	_capsule.shape = CapsuleShape3D.new()
	add_child(_capsule)
	measure()
	solid()


## Puts on a beast's body, or the own one for "". Health, clocks and spells stay.
func wear(beast: String) -> void:
	form = beast if Forms.ALL.has(beast) else ""
	var own: Dictionary = stats.get("own", stats)
	stats = own if form == "" else Forms.worn(own.get("bare", own), form) # what was worn melts into the hide
	if form != "":
		stats["own"] = own
	if form != "":
		large_until = 0
	measure()
	solid()


## The size and the pace of a hero: the beast's, or the species with what the class adds.
func measure() -> void:
	if is_hero():
		var body: Dictionary = Forms.ALL[form] if form != "" else Kin.body(kin, large_until > 0)
		radius = body["radius"]
		tall = body["height"]
		eyes = body["eyes"]
		var feet := Kin.feet(kin, line) + (Kin.LARGE["feet"] as int if large_until > 0 else 0) + (2 if kind in ["barbarian", "monk"] else 0)
		base_speed = C.WALK_SPEED * (float(body["speed"]) if form != "" else 1.0 + feet / 6.0)
		if mount != 0:
			radius = Pets.STEED["radius"]
			tall += Pets.SADDLE
			eyes += Pets.SADDLE
			base_speed = C.WALK_SPEED * float(Pets.STEED["speed"])
	var capsule := _capsule.shape as CapsuleShape3D
	capsule.radius = minf(capsule.radius, tall / 2) # the engine keeps the height above two radii
	capsule.height = tall
	capsule.radius = radius
	_capsule.position = Vector3(0, tall / 2, 0)


## A halfling goes through anybody bigger than itself.
func nimble() -> bool:
	return kin == "halfling" and form == "" and grappled_by == 0


## Who this body stops and who stops it, while it is up and about.
func solid() -> void:
	if Pets.is_pet(kind): # they slip past legs and block no stairs
		collision_layer = 0
		collision_mask = C.LAYER_WORLD
		return
	collision_layer = C.LAYER_ACTOR | (C.LAYER_SMALL if Kin.small(kin) and form == "" else 0)
	collision_mask = C.LAYER_WORLD | (C.LAYER_SMALL if kin == "halfling" and form == "" else C.LAYER_ACTOR)


## Everything a hero spends, as after a long rest: core/stocks.gd and what the species has. combat: the way of fighting.
func refill(combat := Combat.OLD) -> void:
	for field: String in Stocks.of(kind):
		set(field, Stocks.full(kind, field, combat))
	Kindred.refresh(self)


## What a short rest gives back of it.
func catch_breath(combat: String) -> void:
	var lines := Stocks.of(kind)
	for field: String in lines:
		var once: String = lines[field].get("once", "")
		var after: Variant = Stocks.rested(kind, field, get(field), combat)
		if after == get(field) or once != "" and get(once):
			continue
		set(field, after)
		if once != "":
			set(once, true)


func is_hero() -> bool:
	return C.HEROES.has(kind)


## Three kinds of bodies: heroes, their foes, and beasts that follow a hero.
func is_foe() -> bool:
	return C.MONSTERS.has(kind)


## The numbers of what a monster can do, from C.MONSTERS; empty for everybody else.
func move(id: String) -> Dictionary:
	return stats.get("moves", {}).get(id, {})


## Still a party to the fight: may be struck, helped and counted, even when helpless.
func in_fight() -> bool:
	return not dead and not captured and hp > 0 and not gone()


## Out of everybody's reach for a moment: falling into the sea or blinked away.
func gone() -> bool:
	return falling_until > 0 or away_until > clock


func can_act() -> bool:
	return in_fight() and not under("no_act")


## Whether this body has a condition, whatever brought it.
func has(condition: String) -> bool:
	match condition:
		"prone":
			return prone
		"grappled":
			return grappled_by != 0
		"exhaustion":
			return exhaustion > 0
		"unconscious":
			if hp <= 0 or captured:
				return true
		"poisoned":
			if has("petrified"):
				return false
		"invisible":
			if lit_until > clock:
				return false
	for entry: Dictionary in ailments:
		if entry["kind"] == condition:
			return true
	return false


## Whether magical darkness hides the other body from this one. The Devil's Sight pierces
## darkness, not fog: those balls carry a third element.
func dark_to(other: Node3D) -> bool:
	if gloom.is_empty() or other == self:
		return false
	var there: Vector3 = other.eye()
	if kind == "warlock" and "sight" in gifts and eye().distance_to(there) <= C.DEVIL_SIGHT:
		return Pact.veiled(eye(), there, gloom.filter(func(ball: Array) -> bool: return ball.size() > 2))
	return Pact.veiled(eye(), there, gloom)


## Whether any of its conditions brings this rule (see core/conditions.gd).
func under(rule: String) -> bool:
	if prone and Conditions.brings("prone", rule) or grappled_by != 0 and Conditions.brings("grappled", rule) \
			or (hp <= 0 or captured) and Conditions.brings("unconscious", rule):
		return true
	for entry: Dictionary in ailments:
		if Conditions.entry_brings(entry, rule) and has(entry["kind"]):
			return true
	return false


func eye() -> Vector3:
	return position + Vector3(0, eyes, 0)


## A point of the body given by its height on a standing hero.
func at_height(height: float) -> Vector3:
	return position + Vector3(0, height * tall / Forms.TALL, 0)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func flat_distance(point: Vector3) -> float:
	return Vector2(position.x - point.x, position.z - point.z).length()


func face_towards(point: Vector3) -> void:
	var to := point - position
	if Vector2(to.x, to.z).length() > 0.01:
		yaw = atan2(-to.x, -to.z)


## On the feet again after lying, and firmly for a while.
func get_up(tick: int) -> void:
	prone = false
	stands_at = 0
	steady_until = tick + C.STEADY_TICKS


func fall_out() -> void:
	prone = true
	wish = Vector3.ZERO
	moving = false
	windup_until = 0
	channel_until = 0
	dodge_until = 0
	dash_until = 0
	disengage_until = 0
	surge_swings = 0
	flurry = {}
	offhand = {}
	beams = {}
	rite = {}
	hidden = 0
	if hp <= 0 or captured:
		patient_until = 0
		eluding_until = 0
		smiting = false
		snaring = false
		dooming = false
		rage_until = 0
		reckless_until = 0
	buffered = {}


## Alive, unconscious and no longer a party to the fight.
func capture() -> void:
	captured = true
	hp = 1
	fall_out()
	collision_layer = 0
	collision_mask = C.LAYER_WORLD


## Dead bodies stop blocking the living.
func set_dead() -> void:
	dead = true
	dying = false
	stable = false
	hp = 0
	fall_out()
	ailments.clear()
	temp_hp = 0
	ablaze = 0
	collision_layer = 0
	collision_mask = C.LAYER_WORLD


## Revivify: back with one hit point, lying where the hero fell.
func rise() -> void:
	dead = false
	hp = 1
	tally = {"successes": 0, "failures": 0}
	stands_at = 0
	solid()


func move_tick(tick: int) -> void:
	moving = false
	ran = false
	clock = tick
	Breath.recover(self, tick)
	if not can_act():
		return
	var feet := (2 if stride_until > tick else 0) - (2 if lamed_until > tick else 0) - exhaustion # in fives
	var pace := maxf(0.0, base_speed + C.WALK_SPEED * Conditions.SLOWER * feet)
	if haste_until > tick or heels_until > tick or flying: # they do not add up
		pace *= 2.0
	var fast := Breath.runs(self, tick)
	var speed := pace * (Breath.run_pace(self) if fast else 1.0)
	if (mount != 0 or kind == "steed") and not fast:
		speed *= Pets.TROT / float(Pets.STEED["speed"])
	if dash_until > tick:
		speed = pace * Breath.dash_pace(self) # does not add up with running
	var direction := wish
	if prone:
		speed = pace * 0.5 if stands_at == 0 else 0.0
	if windup_until > tick or pinned_until > tick or under("still"):
		speed = 0.0
	if dodge_until >= tick: # exactly DODGE_TICKS steps after the press
		direction = dodge_dir
		speed = C.LEAP_DISTANCE / (float(C.LEAP_TICKS) / C.TPS) if leaping else C.DODGE_DISTANCE / (float(C.DODGE_TICKS) / C.TPS)
	elif slowed or grappling != 0:
		speed *= 0.5
	if not fears.is_empty() and flee_until <= tick: # terror itself runs any way that leads out
		direction = _shy(direction)
	velocity = direction * speed
	if velocity.length() < 0.01:
		if nimble():
			_step_aside()
		return
	moving = true
	ran = fast or running and dash_until > tick
	Breath.take(self, tick, fast and not prone and dash_until <= tick and dodge_until < tick)
	slide(velocity / C.TPS)


## One may run between somebody's legs, not stand there: a halfling who stops is let out.
func _step_aside() -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _capsule.shape
	query.transform = Transform3D(Basis.IDENTITY, position + _capsule.position)
	query.collision_mask = C.LAYER_ACTOR
	query.exclude = [get_rid()]
	var away := Vector3.ZERO
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 4):
		var from: Vector3 = position - (hit["collider"] as Node3D).global_position
		from.y = 0.0
		away += from.normalized() if from.length() > 0.02 else forward()
	if away.length() > 0.01:
		slide(away.normalized() * C.WALK_SPEED / C.TPS)


## One may go round what one fears, never nearer to it. Between two fears: stand still.
func _shy(direction: Vector3) -> Vector3:
	for i in 2:
		for point in fears:
			direction -= _nearer(direction, point)
	for point in fears:
		if _nearer(direction, point).length() > 0.01:
			return Vector3.ZERO
	return direction


## The part of a direction that leads straight to a point.
func _nearer(direction: Vector3, point: Vector3) -> Vector3:
	var to := Vector3(point.x - position.x, 0, point.z - position.z).normalized()
	return to * maxf(0.0, direction.dot(to))


## Fixed-step sliding, independent of the frame rate of the process. The engine learns where
## the other bodies went only on its next step, so two runners may overlap for a tick; they
## are then parted a little at a time, never by a jump longer than the step itself.
func slide(motion: Vector3) -> void:
	var from := position
	var longest := motion.length() + 0.01
	for i in 3:
		var collision := move_and_collide(motion)
		if collision == null:
			break
		motion = collision.get_remainder().slide(collision.get_normal())
		motion.y = 0.0
	var gone := Vector3(position.x - from.x, 0, position.z - from.z)
	if gone.length() > longest:
		position = from + gone.limit_length(longest)
	position.y = Map.height_at(position.x, position.z)
	if flying and position.y < from.y - 1.5: # wings do not carry anybody off the gallery by mistake
		position = from


## When this body may do what, as core/turns.gd reckons it.
func clocks() -> Dictionary:
	var out := {"attack_ready": attack_ready_at, "bonus_ready": bonus_ready_at, "reaction_ready": reaction_ready_at}
	if hands_at > 0:
		out["hands"] = hands_at
	if blows > 0:
		out.merge({"blows": blows, "blows_until": blows_until})
		if shoved:
			out["shoved"] = true
	if extra_until > 0:
		out["extra"] = extra_until
	return out


func state() -> Dictionary:
	var out := clocks().merged({
		"id": id, "kind": kind, "look": look, "seat": seat, "name": stats["name"], "pos": position, "yaw": yaw,
		"hp": hp, "max_hp": max_hp, "moving": moving, "prone": prone, "dying": dying,
		"stable": stable, "dead": dead, "windup": windup_until,
		"dodge_ready": dodge_ready_at, "channel": channel_until, "title": stats.get("title", stats["name"]),
		"dodge_until": dodge_until, "dodge_dir": dodge_dir, "rolls": rolls, "fresh": fresh_at, "stands_at": stands_at,
		"captured": captured, "channel_kind": channel_kind if channel_until > 0 else "", "mercy": mercy, "focus": focus,
		"react": react, "asks": asks, "ways": ways.duplicate(), "once": once, "feel": feel, "slots": slots.duplicate(), "winds": winds, "surges": surges, "surge_swings": surge_swings,
		"arrows": arrows, "weapon": weapon,
		"slot_lock": slot_lock_until, "shield": shield_until, "hidden": hidden > 0, "conc": conc.get("kind", ""),
		"dash": dash_until, "disengage": disengage_until, "slowed": slowed, "falling": falling_until > 0, "away": away_until, "flying": flying, "springy": springy, "leaping": leaping,
		"inspiration": inspiration, "use_inspiration": use_inspiration, "grip": grip, "trick": trick,
		"grappling": grappling, "grappled": grappled_by, "ailments": ailments.map(func(entry: Dictionary) -> Array: return [entry["kind"], entry["until"], entry["source"], entry.get("spell", "")]),
		"exhaustion": exhaustion, "temp_hp": temp_hp, "fears": fears.duplicate(), "sparks": sparks, "potions": potions, "hit_dice": hit_dice,
		"rages": rages, "rage": rage_until, "reckless": reckless, "reckless_until": reckless_until, "hatchets": hatchets,
		"verses": verses, "bardic": bardic_until, "flees": flee_until, "sapped": sapped_until,
		"shapes": shapes, "shape": shape, "form": Pets.form(kind, look) if Pets.is_pet(kind) else form, "stray": stray, "lit": lit_until,
		"poise": poise, "renewed": renewed, "style": style, "stunning": stunning, "daggers": daggers, "combo": combo, "patient": patient_until, "shaken": shaken_until,
		"smite": smite, "smiting": smiting, "smite_free": smite_free, "lay": lay, "portion": portion, "blade": blade_until, "sense": sense_until, "searing": not searing.is_empty(),
		"marks": marks, "prey": prey, "prey_used": prey_used, "snaring": snaring, "stride": stride_until, "haste": haste_until, "heels": heels_until, "died": died_at if dead else 0, "lamed": lamed_until, "pinned": pinned_until, "ablaze": ablaze > 0, "brews": brews.keys(), "owner": owner_id, "order": order if Pets.is_pet(kind) else "", "mount": mount,
	})
	if Pets.is_pet(kind):
		out.merge({"rider": rider, "quarry": quarry, "helping": helping_until})
	if risen:
		out["risen"] = true
	if windup_until > 0 and windup_target != 0: # whom the raised arm is for
		out["aims"] = windup_target
	if aided_until > 0:
		out["aided"] = aided_until
		out["aider"] = aided_by
	if eluding_until > 0:
		out["eluding"] = eluding_until
	if open_until > 0:
		out["open"] = open_until
	if windup_until > 0 and kind in C.MONSTERS and stroke != "thrust": # the side the raised arm will come from
		out["side"] = stroke
	if riposte != 0:
		out["riposte"] = riposte
	if gait != Breath.EVER:
		out["gait"] = gait
		if winded:
			out["winded"] = true
		if dash_short:
			out["dash_short"] = true
	if Footing.long_enough(run_up, clock):
		out["run_up"] = run_up
	if steady_until > 0:
		out["steady"] = steady_until
	if sap_at > 0:
		out["sap_at"] = sap_at
	if will_used > 0:
		out["will_used"] = will_used
	if daze_at > 0:
		out["daze_at"] = daze_at
	if kind == "wizard":
		out.merge({"eyes": eyes_until, "pocket": pocket})
	if kind == "paladin":
		out.merge({"steed_free": steed_free, "steed_gift": steed_gift})
	if large_until > 0 or kin != "": # by blood or by a spell
		out["large"] = large_until
	if kin != "":
		out.merge({"kin": kin, "line": line, "blood": {"used": kin_used.duplicate(), "ready": kin_ready, "tremor": tremor_until}})
	if kind == "sorcerer":
		out["sorcery"] = {"points": points, "innates": innates, "innate": innate_until, "element": element, "known": known.duplicate(), "craft": craft.duplicate(), "crafted": crafted}
	if kind == "warlock":
		out["pact"] = {"gifts": gifts.duplicate(), "pledged": pledged, "cunning": cunning, "rite": rite.get("until", 0), "beams": beams.get("left", 0), "volley": beams.get("kind", ""),
			"repel": repel, "wound": wound, "forged": forged, "hexing": hexing, "dooming": dooming, "ability": conc.get("ability", ""), "cursed": conc["targets"][0] if conc.get("kind", "") == "hex" else 0}
	return out
