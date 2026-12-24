extends Node3D
## Authoritative simulation: time, movement, rules, dice, cargo, hazards and monsters.
## It knows nothing about sockets or screens; it takes commands and emits events.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Rules := preload("res://core/rules.gd")
const Arms := preload("res://core/arms.gd")
const Landing := preload("res://core/landing.gd")
const Cover := preload("res://core/cover.gd")
const Footing := preload("res://core/footing.gd")
const Finale := preload("res://core/finale.gd")
const Dice := preload("res://core/dice.gd")
const Arena := preload("res://sim/arena.gd")
const Actor := preload("res://sim/actor.gd")
const Brain := preload("res://sim/brain.gd")
const Mission := preload("res://sim/mission.gd")
const Proposals := preload("res://sim/proposals.gd")
const Situations := preload("res://sim/situations.gd")
const Skills := preload("res://core/skills.gd")
const Bard := preload("res://sim/bard.gd")
const Druid := preload("res://sim/druid.gd")
const Monk := preload("res://sim/monk.gd")
const Paladin := preload("res://sim/paladin.gd")
const Ranger := preload("res://sim/ranger.gd")
const Hound := preload("res://sim/hound.gd")
const Pets := preload("res://sim/pets.gd")
const Following := preload("res://core/pets.gd")
const Wonders := preload("res://sim/wonders.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Warlock := preload("res://sim/warlock.gd")
const Kindred := preload("res://sim/kindred.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Abilities := preload("res://core/abilities.gd")
const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")
const Ailments := preload("res://sim/ailments.gd")
const Powers := preload("res://sim/powers.gd")
const Save := preload("res://sim/save.gd")
const Gear := preload("res://sim/gear.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Items := preload("res://core/items.gd")

## The moment before the finale, the point worth keeping whatever happens next.
signal before_finale

const GUARD_ID := 100
const LOOKOUT_ID := 101
const KEEPER_ID := 102
const EXTRA_ID := 103
const SPAWNED_ID := 110 # monsters the game master brings in

var dice := Dice.new()
var actors: Dictionary = {}
var brains: Dictionary = {} # monster id -> Brain
var _legs := Brain.new() # carries off whoever flees without a mind, as in the practice yard
var mission := Mission.new()
var proposals := Proposals.new()
var arena: Arena
var events: Array[Dictionary] = []
var hazards: Array[Dictionary] = [] # warned attacks on their way: aim, sector, wave, beam

var tick := 0
var epoch := 1
var ctrl_ver := 1 # pause and new epoch: stale input of everyone is void
var guard_ver := 0 # a monster's body changed hands: only the master's input is void
var phase := "lobby"
var paused := false
var result := ""
var cargo := "intact"
var rope_hp := C.ROPE_HP
var cargo_hit_at := 0
var settle_at := 0
var things: Dictionary = {} # id -> what lies or is carried, see sim/gear.gd
var next_thing := 1
var toys: Array = [] # clockwork boxes of the rock gnomes: {"at", "by"}
var gm_body := 0 # the monster the game master controls, 0 for none

var minds: Dictionary = {} # id of a dog, a familiar, a steed or a raised body -> its mind
var bones: Array = [] # heaps already raised, numbers in Pets.BONES
var glooms: Array = [] # balls of magical darkness: [centre, radius]; the bodies share this list
var trails: Dictionary = {} # foe id -> where it has walked, for whoever reads tracks
var burn_at := 0 # the next tick the burning rope takes fire damage
var friendly_fire := true # chosen by the master before the fight
var charms: Array = [] # the spells of the book that last, see sim/grimoire.gd
var next_charm := 1
var sharing := false # a wound is being shared by a warding bond just now
var _chased := 0 # who runs away in the boots of speed while a blow follows
var hands_off := false # the master lets the situations go as planned, without a card
var _offered: Dictionary = {} # hero id -> [when and in what state it was asked, the offers]
var attended := false # somebody is at the master's place; the server says so
var placed: Array = [] # extra foes of the free fight: [kind, place]

# Scenario knobs used by automated checks.
var guard_spawn := C.SPAWN_GUARD
var guard_attacks := true # whether monsters' attacks do anything

var _next_event := 1
var _next_hazard := 1
var _seats: Dictionary = {} # seat -> {"cls", "name"}
var _effects: Array[Dictionary] = [] # approved consequences, applied at the next unpaused tick


func _ready() -> void:
	mission.reset()
	arena = Arena.new()
	add_child(arena)
	arena.build()
	arena.build_navigation()
	_spawn_scene()


# --- session -------------------------------------------------------------

func _spawn_monster(actor_id: int, actor_kind: String, at: Vector3, towards: Vector3, data: Dictionary = {}) -> Actor:
	var body := Actor.new()
	var stats: Dictionary = C.MONSTERS[actor_kind].duplicate()
	stats.merge(data, true)
	body.setup(actor_id, actor_kind, stats, at)
	body.face_towards(towards)
	actors[actor_id] = body
	body.gloom = glooms
	add_child(body)
	var brain := Brain.new()
	brain.home = at
	brains[actor_id] = brain
	return body


func _spawn_scene() -> void:
	_spawn_monster(GUARD_ID, "guard", guard_spawn, C.SPAWN_FIGHTER)
	if mission.active():
		_spawn_monster(LOOKOUT_ID, "lookout", Map.LOOKOUT_SPAWN, C.SPAWN_FIGHTER)
	else:
		for i in placed.size():
			_spawn_placed(i)


func _spawn_placed(index: int) -> Actor:
	var kind: String = placed[index][0]
	return _spawn_monster(SPAWNED_ID + index, kind, placed[index][1], C.SPAWN_FIGHTER, {"name": "%s %d" % [C.MONSTERS[kind]["name"], index + 2]})


func spawn_keeper() -> void:
	_remove(KEEPER_ID)
	var keeper := _spawn_monster(KEEPER_ID, "keeper", Map.KEEPER_SPAWN, Map.ring_point(180.0), mission.odds)
	brains[keeper.id].wave_at = tick + int(keeper.move("wave")["first"])
	Gear.equip(self, KEEPER_ID)


func spawn_reinforcement() -> void:
	if actors.has(EXTRA_ID):
		return
	_spawn_monster(EXTRA_ID, "lookout", Map.REINFORCEMENT, Map.ring_point(180.0), {"name": "Второй дозорный"})
	Gear.equip(self, EXTRA_ID)
	emit("reinforcement", {"actor": EXTRA_ID})


## A free place for a hero to appear. Everyone already standing there stays put: a seat
## may be filled again while the others are playing.
func _spawn_point(hero_class: String, place: int, body: Actor = null) -> Vector3:
	var middle := C.SPAWN_WIZARD if hero_class == "wizard" else C.SPAWN_FIGHTER
	middle += Vector3(0, 0, 2.2)
	var gap := 1.1
	var rows := [0.0, -1.2, 1.2, 2.4]
	var first := 0 # in the courtyard a row fills from its end, elsewhere everyone has a place
	if mission.stage in ["gallery", "finale"]:
		middle = Vector3(19.8, Map.GALLERY.y, 0)
		gap = 0.85
		rows = [0.0, -1.1, 1.1]
		first = place - 1
	elif mission.active():
		middle = Map.PIER_SPAWN
		gap = 1.2
		rows = [0.0, 1.3, -1.3]
		first = place - 1
	var best := middle
	var widest := -INF
	for row: float in rows:
		for i in 5:
			var point := middle + Vector3(row, 0, (posmod(first + i, 5) - 2) * gap)
			point.y = Map.height_at(point.x, point.z)
			if not Map.walkable(point.x, point.z) or not Landing.room(get_world_3d().direct_space_state, point, C.ACTOR_RADIUS, [], C.LAYER_WORLD):
				continue
			var space := INF
			for other: Actor in actors.values():
				if other != body and not other.dead and not (body != null and minds.has(other.id)): # those are placed after all the heroes
					space = minf(space, other.position.distance_to(point) - other.radius - C.ACTOR_RADIUS)
			if space >= 0.0:
				return point
			if space > widest:
				best = point
				widest = space
	return best


## origin: the species and its branch, "elf:wood"; an empty one is a hero without traits.
func add_hero(seat: int, hero_class: String, hero_name: String = "", look: String = "", origin: String = "", guise: String = "", bio: String = "") -> Actor:
	look = C.look_or_default(hero_class, look)
	var blood := Kin.split(origin)
	guise = Guise.clean(guise, blood[0], blood[1])
	bio = Guise.clean_bio(bio)
	var studied: Array = _seats[seat].get("studied", []) if _seats.get(seat, {}).get("cls", "") == hero_class else []
	_seats[seat] = {"cls": hero_class, "name": hero_name, "studied": studied, "look": look, "origin": Kin.join(blood[0], blood[1]), "guise": guise, "bio": bio}
	var hero := Actor.new()
	var data := Kin.fit(C.HEROES[hero_class], blood[0], blood[1])
	data["title"] = data["name"]
	if hero_name != "":
		data["name"] = hero_name
	hero.setup(seat, hero_class, data, _spawn_point(hero_class, seat))
	hero.seat = seat
	hero.look = look
	hero.guise = guise
	hero.bio = bio
	hero.face_towards(Map.GALLERY if mission.stage in ["gallery", "finale"] else C.CARGO_CENTER)
	if not studied.is_empty():
		hero.studied.assign(studied)
	actors[seat] = hero
	hero.gloom = glooms
	add_child(hero)
	emit("join", {"actor": seat, "name": hero.stats["name"]})
	if hero_class == "ranger":
		_whistle(hero)
	return hero


## The hound of a ranger, at its owner's side.
func _whistle(hero: Actor) -> void:
	Pets.make(self, hero, "hound", hero.look)
	_beside(hero)


## Puts everybody who follows a hero next to him, wherever the scene has just moved him to.
func _beside(hero: Actor) -> void:
	for pet: Actor in Pets.owned(self, hero.id):
		if pet.rider == 0:
			Pets.settle(self, pet, hero, hero.position)
			pet.order = "heel"


func _remove(actor_id: int) -> void:
	var actor: Actor = actors.get(actor_id)
	if actor != null:
		actors.erase(actor_id)
		brains.erase(actor_id)
		minds.erase(actor_id)
		remove_child(actor)
		actor.queue_free()


## Someone else takes up a saved hero: the body is called after its player.
func rename_hero(seat: int, hero_name: String) -> void:
	if hero_name != "" and actors.has(seat):
		_seats[seat]["name"] = hero_name
		actors[seat].stats["name"] = hero_name
		if actors[seat].stats.has("own"): # under a beast's skin
			actors[seat].stats["own"]["name"] = hero_name


## Clothes only, and only before the fight.
func set_look(seat: int, look: String, guise: Variant = null, bio: Variant = null) -> String:
	if not actors.has(seat) or not C.has_look(actors[seat].kind, look):
		return "Такого облика у этого класса нет"
	if phase != "lobby":
		return "Облик меняют в комнате ожидания"
	actors[seat].look = look
	_seats[seat]["look"] = look
	if guise is String:
		actors[seat].guise = Guise.clean(guise, actors[seat].kin, actors[seat].line)
		_seats[seat]["guise"] = actors[seat].guise
	if bio is String:
		actors[seat].bio = Guise.clean_bio(bio)
		_seats[seat]["bio"] = actors[seat].bio
	var hound := Ranger.hound_of(self, actors[seat])
	if hound != null:
		hound.look = look
		hound.stats["name"] = C.HOUND_NAMES[look]
	return ""


## What the snapshots leave out: it is long and almost never changes.
func faces() -> Dictionary:
	var out := {}
	for seat: int in _seats:
		out[seat] = {"guise": _seats[seat]["guise"], "bio": _seats[seat]["bio"]}
	return out


func remove_hero(seat: int) -> void:
	if actors.has(seat) and phase != "lobby":
		Gear.spill(self, actors[seat]) # the party keeps what one of them carried
	_seats.erase(seat)
	for id: int in minds.keys(): # the fallen too, not only those who still listen
		if (actors[id] as Actor).owner_id == seat:
			_remove(id)
	_remove(seat)


## Fresh bodies and an empty slate; no leftover timers, hazards or commands.
func _clear_world(next_phase: String) -> void:
	for actor_id: int in actors.keys():
		_remove(actor_id)
	epoch += 1
	ctrl_ver += 1
	tick = 0
	phase = next_phase
	paused = false
	result = ""
	cargo = "intact"
	rope_hp = C.ROPE_HP
	cargo_hit_at = 0
	settle_at = 0
	burn_at = 0
	trails.clear()
	glooms.clear()
	charms.clear()
	bones.clear()
	toys.clear()
	things.clear()
	next_thing = 1
	gm_body = 0
	hazards.clear()
	proposals.clear()
	_effects.clear()
	_offered.clear()


func _seat_heroes() -> void:
	var seats := _seats.keys()
	seats.sort()
	for seat: int in seats:
		add_hero(seat, _seats[seat]["cls"], _seats[seat]["name"], _seats[seat]["look"], _seats[seat]["origin"], _seats[seat]["guise"], _seats[seat]["bio"])


## A new epoch: the whole scene from its beginning.
func reset(next_phase: String) -> void:
	_clear_world(next_phase)
	if next_phase == "lobby":
		mission.scene = "yard"
	mission.checkpoint = {}
	mission.reset()
	arena.set_door(false)
	_spawn_scene()
	_seat_heroes()
	if phase == "running":
		if mission.active():
			Gear.furnish(self)
		else:
			Gear.rack(self)
	emit("phase", {"phase": phase})


## Back to the moment the finale began, heroes at the top of the stairs.
func restore(saved: Dictionary) -> void:
	_clear_world("running")
	mission.apply_checkpoint(saved)
	arena.set_door(mission.gate_open)
	cargo = saved["cargo"]
	rope_hp = saved["rope_hp"]
	var bodies: Array = saved["bodies"]
	for body: Dictionary in bodies:
		if body["kind"] in ["guard", "lookout"] and body["id"] != EXTRA_ID:
			var at: Vector3 = body["pos"]
			if body["id"] == GUARD_ID:
				at = guard_spawn
			elif body["id"] == LOOKOUT_ID:
				at = Map.LOOKOUT_SPAWN
			_spawn_monster(body["id"], body["kind"], at, C.SPAWN_FIGHTER, {"name": body["name"]})
	_seat_heroes()
	bones = saved.get("bones", []).duplicate()
	for body: Dictionary in bodies:
		if Following.is_pet(body["kind"]) and not actors.has(body["id"]) and actors.has(body.get("owner", 0)) and not body["dead"]:
			var owner: Actor = actors[body["owner"]]
			Pets.settle(self, Pets.make(self, owner, body["kind"], body["look"], body["circle"], body["id"]), owner, owner.position)
		elif body.get("risen", false) and actors.has(body["id"]):
			actors[body["id"]].risen = true
		var actor: Actor = actors.get(body["id"])
		if actor == null:
			continue
		actor.hp = int(body["hp"])
		actor.dying = body["dying"]
		actor.stable = body["stable"]
		actor.tally = (body["tally"] as Dictionary).duplicate()
		var kept: Dictionary = body["kept"]
		for field: String in kept:
			var value: Variant = kept[field]
			if value is Array: # assign keeps the element type, which a file does not
				(actor.get(field) as Array).assign(value)
			else:
				actor.set(field, value)
		if body["dead"]:
			actor.set_dead()
		elif body["captured"]:
			actor.capture()
		elif actor.hp <= 0:
			actor.fall_out()
			actor.next_death_save = C.DEATH_SAVE_TICKS
	things = saved.get("things", {}).duplicate(true)
	next_thing = int(saved.get("next_thing", 1))
	for hero: Actor in _heroes(): # things first: an amulet raises the limit, Aid does not come back
		Gear.refit(self, hero)
		hero.hp = mini(hero.hp, hero.max_hp)
	emit("phase", {"phase": phase})
	emit("restored", {})


## A saved game, always resumed on pause. The new epoch voids everything sent before.
func load_state(data: Dictionary) -> void:
	_clear_world("running")
	mission.reset()
	Save._give(mission, Save.MISSION_FIELDS, data["mission"])
	arena.set_door(mission.gate_open)
	_seats.clear()
	for body: Dictionary in data["bodies"]:
		var id: int = body["id"]
		var actor: Actor
		if C.HEROES.has(body["kind"]):
			actor = add_hero(id, body["kind"], body["name"], str(body.get("look", "")), str(body.get("origin", "")), str(body.get("guise", "")), str(body.get("bio", ""))) # an unknown look falls back to the first
		elif actors.has(id):
			actor = actors[id] # a dog comes with its owner
		elif Following.is_pet(body["kind"]):
			if not actors.has(body["fields"]["owner_id"]):
				continue
			actor = Pets.make(self, actors[body["fields"]["owner_id"]], body["kind"], str(body.get("look", "")), int(body["fields"].get("circle", 2)), id)
		else:
			var stats := {"name": body["name"], "max_hp": body["fields"]["max_hp"]}
			if id == KEEPER_ID: # a file from before the odds has none: that attempt ends as it began
				stats.merge(mission.odds)
			actor = _spawn_monster(id, body["kind"], body["pos"], C.SPAWN_FIGHTER, stats)
		Save._give(actor, Save.ACTOR_FIELDS, body["fields"])
		if actor.is_hero():
			actor.wear(actor.form) # and the size a gift has given
		actor.position = body["pos"]
		if actor.dead or actor.captured:
			actor.collision_layer = 0
			actor.collision_mask = C.LAYER_WORLD
		if body.has("brain"):
			Save._give(minds[id] if minds.has(id) else brains[id], Save.BRAIN_FIELDS, body["brain"])
	Save._give(self, Save.MATCH_FIELDS, data["match"])
	Save._give(proposals, Save.PROPOSAL_FIELDS, data["proposals"])
	_heroes().map(func(actor: Actor) -> void: Gear.refit(self, actor))
	dice.load_state(data["dice"])
	paused = true
	emit("phase", {"phase": phase})
	emit("loaded", {})
	emit("pause", {"paused": true})


func enter_courtyard() -> void:
	var place := 0
	for actor: Actor in _heroes():
		actor.position = Vector3(Map.YARD_LINE + 1.5, 0, (place - 2) * 1.0)
		actor.face_towards(Vector3.ZERO)
		place += 1
	_heroes().map(_beside)
	ctrl_ver += 1
	mission.stage = "yard"
	emit("stage", {"stage": mission.stage})


func _start_scene(scene: String) -> String:
	if scene not in ["yard", "mission"]:
		return "Неизвестная сцена"
	mission.scene = scene
	mission.checkpoint = {}
	mission.reset()
	if scene == "mission":
		for i in placed.size():
			_remove(SPAWNED_ID + i)
		placed.clear()
		if not actors.has(LOOKOUT_ID):
			_spawn_monster(LOOKOUT_ID, "lookout", Map.LOOKOUT_SPAWN, C.SPAWN_FIGHTER)
		for actor: Actor in actors.values():
			if actor.is_hero():
				actor.position = _spawn_point(actor.kind, actor.id, actor)
				actor.face_towards(Map.MECHANIC)
		_heroes().map(_beside)
		ctrl_ver += 1
		Gear.furnish(self)
	else:
		Gear.rack(self)
	phase = "running"
	emit("phase", {"phase": phase})
	if scene == "mission":
		emit("stage", {"stage": mission.stage})
	return ""


## "only" limits an event to the listed seats; the game master always receives it.
func emit(kind: String, data: Dictionary = {}, only: Variant = null) -> void:
	var guard: Actor = actors.get(GUARD_ID)
	data["guard_hp"] = guard.hp if guard != null else 0
	var event := {"id": _next_event, "tick": tick, "epoch": epoch, "kind": kind, "data": data}
	if only != null:
		event["only"] = only
	events.append(event)
	_next_event += 1


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


# --- geometry ------------------------------------------------------------

func line_clear(from: Vector3, to: Vector3) -> bool:
	return Landing.clear(get_world_3d().direct_space_state, from, to)


func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, C.SOLID))


func room_at(actor: Actor, at: Vector3) -> bool:
	return Landing.room(get_world_3d().direct_space_state, at, actor.radius, [actor.get_rid()], C.LAYER_WORLD | C.LAYER_ACTOR, actor.tall)


func in_reach(source: Actor, point: Vector3, radius: float) -> bool:
	return source.flat_distance(point) <= C.REACH + radius


func _level(source: Actor, height: float) -> bool:
	return absf(source.position.y - height) < 1.2


func _in_front(source: Actor, point: Vector3, degrees: float) -> bool:
	var to := Vector3(point.x - source.position.x, 0, point.z - source.position.z)
	return to.length() < 0.05 or rad_to_deg(source.forward().angle_to(to.normalized())) <= degrees


## Distance along and across a ray on the floor plan.
func along(from: Vector3, dir: Vector3, point: Vector3) -> Vector2:
	var to := Vector3(point.x - from.x, 0, point.z - from.z)
	var along := to.dot(dir)
	return Vector2(along, (to - dir * along).length())


## Everyone the foes fight against: the heroes and their beasts.
func _party() -> Array:
	return Powers._all(self).filter(func(actor: Actor) -> bool: return not actor.is_foe())


func _heroes() -> Array:
	var out: Array = []
	var ids := actors.keys()
	ids.sort()
	for actor_id: int in ids:
		if (actors[actor_id] as Actor).is_hero():
			out.append(actors[actor_id])
	return out


# --- commands --------------------------------------------------------------

func set_input(actor_id: int, move: Vector2, yaw: float, running: bool) -> void:
	var actor: Actor = actors.get(actor_id)
	if actor == null or paused or phase == "ended" or (not actor.is_hero() and actor_id != gm_body) or actor.flee_until > tick:
		return
	move = move.limit_length(1.0)
	actor.wish = Vector3(move.x, 0, move.y)
	if actor.windup_until <= tick:
		actor.yaw = wrapf(yaw, -PI, PI)
	actor.running = running
	actor.input_until = tick + 8


func _release() -> void:
	var body: Actor = actors.get(gm_body)
	if body != null:
		body.wish = Vector3.ZERO
		if brains.has(gm_body) and not mission.active():
			brains[gm_body].home = body.position # in the free fight it stays where it was left
	guard_ver += 1
	emit("ai_resume", {"actor": gm_body, "order": body.order if body != null else ""})
	gm_body = 0


## Returns "" when accepted, otherwise the reason shown to the sender.
func game_master(kind: String, data: Dictionary) -> String:
	match kind:
		"start":
			if phase != "lobby":
				return "Сцена уже идёт"
			return _start_scene(str(data.get("scene", "yard")))
		"pause":
			if phase != "running":
				return "Сцена не запущена"
			paused = not paused
			ctrl_ver += 1
			for actor: Actor in actors.values():
				actor.wish = Vector3.ZERO
				actor.buffered = {}
			emit("pause", {"paused": paused})
		"take":
			var id := int(data.get("id", GUARD_ID))
			var body: Actor = actors.get(id)
			if body == null or not body.is_foe() or not body.in_fight():
				return "Этот враг выбыл"
			if gm_body == id:
				return "Вы уже управляете"
			if gm_body != 0:
				_release()
			gm_body = id
			guard_ver += 1
			body.wish = Vector3.ZERO
			emit("gm_take", {"actor": id})
		"release":
			if gm_body == 0:
				return "Все враги и так у ИИ"
			_release()
		"order":
			var order := str(data.get("order", ""))
			if order not in ["", "hold", "guard", "retreat"]:
				return "Неизвестный приказ"
			var body: Actor = actors.get(int(data.get("id", gm_body if gm_body != 0 else GUARD_ID)))
			if body == null or not body.is_foe():
				return "Выберите врага"
			body.order = order
			if brains.has(body.id):
				brains[body.id].take_order(self, body, order)
			emit("order", {"actor": body.id, "order": order}, [])
		"release_cargo":
			if phase != "running":
				return "Сцена не запущена"
			if paused:
				return "Сначала снимите паузу"
			if not break_rope("мастер"):
				return "Груз уже освобождён"
		"allow", "reject", "check", "apply", "cancel":
			return proposals.judge(self, kind, data)
		"say", "stance", "persuade", "retry_talk", "skip", "countdown", "checkpoint", "lens", "rest":
			return mission.game_master(self, kind, data)
		"inspire":
			var hero: Actor = actors.get(int(data.get("seat", 0)))
			if hero == null or not hero.is_hero() or hero.dead:
				return "Выберите героя"
			if hero.inspiration:
				return "У героя уже есть вдохновение"
			hero.inspiration = true
			emit("inspired", {"actor": hero.id})
		"roll":
			if phase != "running":
				return "Сцена не запущена"
			return proposals.request(self, int(data.get("seat", 0)))
		"adjust":
			return _adjust(int(data.get("id", 0)), int(data.get("delta", 0)), str(data.get("reason", "")))
		"afflict", "cure":
			return Ailments.ruling(self, kind, data)
		"spawn":
			return _bring_in(str(data.get("what", "")), int(data.get("place", -1)), data.get("at", Vector3.INF))
		"grant":
			return Gear.grant(self, str(data.get("what", "")), int(data.get("seat", 0)), data.get("at", Vector3.INF))
		"clear":
			if phase != "lobby":
				return "Убрать расставленных можно только до боя"
			for i in placed.size():
				_remove(SPAWNED_ID + i)
			placed.clear()
		"hands_off":
			hands_off = bool(data.get("value", true))
			emit("hands_off", {"value": hands_off}, [])
		"friendly":
			if phase != "lobby":
				return "Это решают до боя"
			friendly_fire = bool(data.get("value", true))
		"replay":
			reset("running")
		"lobby":
			reset("lobby")
		_:
			return "Неизвестная команда"
	return ""


## A hand edit of health is always logged with its reason; another one undoes it.
func _adjust(actor_id: int, delta: int, reason: String) -> String:
	var actor: Actor = actors.get(actor_id)
	reason = Proposals.clean(reason)
	if phase != "running":
		return "Сцена не запущена"
	if actor == null or actor.dead or actor.captured:
		return "Выберите живую цель"
	if reason.is_empty():
		return "Напишите причину правки"
	if delta == 0 or absi(delta) > 100:
		return "Изменение от -100 до 100"
	emit("adjust", {"actor": actor_id, "delta": delta, "reason": reason})
	if delta > 0:
		Powers.heal(self, actor, delta)
	else:
		hurt(actor, -delta, false)
	return ""


## place is an index of Map.spawn_places(), or -2 for the point "at" the master looks at.
func _bring_in(what: String, place: int, at_point: Variant) -> String:
	var places := Map.spawn_places()
	var chosen: bool = place == -2 and at_point is Vector3 and (at_point as Vector3).is_finite()
	if what not in ["guard", "lookout"] or (not chosen and (place < 0 or place >= places.size())):
		return "Выберите противника и место"
	if phase == "ended":
		return "Сцена завершена"
	var active := 0
	for actor: Actor in actors.values():
		if actor.is_foe() and actor.in_fight():
			active += 1
	if active >= C.MONSTER_LIMIT:
		return "Больше %d врагов сразу нельзя" % C.MONSTER_LIMIT
	var id := SPAWNED_ID
	while actors.has(id):
		id += 1
	var at: Vector3 = at_point if chosen else places[place][1]
	if chosen:
		at.y = Map.height_at(at.x, at.z)
		if not Map.walkable(at.x, at.z) or not Landing.room(get_world_3d().direct_space_state, at, C.ACTOR_RADIUS, [], C.LAYER_WORLD):
			return "Здесь врагу не встать"
	if phase == "lobby": # part of the free fight from now on, replays included
		if absf(at.x) > C.ARENA_HALF_X or absf(at.z) > C.ARENA_HALF_Z:
			return "До боя врагов ставят во дворе"
		if at.distance_to(C.SPAWN_FIGHTER) < 3.0 or at.distance_to(C.SPAWN_WIZARD) < 3.0:
			return "Слишком близко к героям"
	for actor: Actor in actors.values():
		if actor.position.distance_to(at) < 0.9:
			return "Место занято"
	var body: Actor
	if phase == "lobby":
		placed.append([what, at])
		body = _spawn_placed(placed.size() - 1)
	else:
		body = _spawn_monster(id, what, at, C.SPAWN_FIGHTER, {"name": "%s %d" % [C.MONSTERS[what]["name"], id - SPAWNED_ID + 2]})
	emit("spawned", {"actor": body.id, "name": body.stats["name"]})
	return ""


func command(actor_id: int, kind: String, data: Dictionary) -> String:
	var actor: Actor = actors.get(actor_id)
	if actor == null:
		return "Герой не может действовать" if actor_id != 0 else "Вы никем не управляете"
	if not actor.can_act():
		return Ailments.reason(actor)
	if kind == "propose": # talking to the master is fine on pause
		if phase != "running" or not actor.is_hero():
			return "Сцена не запущена"
		return proposals.add(self, actor_id, str(data.get("about", "")), str(data.get("text", "")), str(data.get("spell", "")), int(data.get("target", 0)))
	if kind == "focus" and actor.is_hero(): # only a pose: the others see that a spell is coming
		actor.focus = bool(data.get("value", false))
		return ""
	if kind == "mercy" and actor.is_hero():
		actor.mercy = bool(data.get("value", false))
		return ""
	if kind == "react" and actor.is_hero():
		var mode := str(data.get("mode", ""))
		if not C.REACTIONS[actor.kind].any(func(entry: Array) -> bool: return entry[0] == mode):
			return "Такой настройки нет"
		actor.react = mode
		return ""
	if kind == "learn" and actor.is_hero(): # part of making the hero, so it may be done on pause
		match actor.kind:
			"sorcerer":
				return Sorcerer.learn(actor, str(data.get("craft", "")))
			"warlock":
				return Warlock.learn(actor, str(data.get("craft", "")))
		return "Умение чародея и колдуна"
	if kind == "study" and actor.is_hero(): # the same: chosen in the room or before the first spell
		var list: Variant = data.get("list", [])
		var refused: String = Grimoire.study(actor, list if list is Array else [])
		if refused == "" and _seats.has(actor_id):
			_seats[actor_id]["studied"] = actor.studied.duplicate()
		return refused
	if kind == "insp" and actor.is_hero():
		actor.use_inspiration = bool(data.get("value", true))
		return ""
	if paused:
		return "Пауза"
	if phase != "running":
		return "Сцена не запущена"
	if not actor.is_hero() and actor_id != gm_body:
		return "Этим врагом управляет ИИ"
	if actor.flee_until > tick:
		return "Страх гонит прочь" if actor.is_hero() else "Бежит прочь от страха"
	if kind in ["attack", "wave"] and not actor.is_hero() and Ailments.spellbound(actor, "suggestion"):
		return "Ему внушили уйти: он ни на кого не нападает"
	if kind in ["attack", "skill"] and actor.is_hero() and Grimoire.hushed(self, actor) and _speaks(actor, kind, data):
		return Grimoire.HUSHED
	match kind:
		"attack":
			return _swing(actor, data)
		"spell": # a spell of the book, by its name
			var turn: Variant = data.get("yaw")
			if turn is float and is_finite(turn):
				actor.yaw = wrapf(turn, -PI, PI)
			return Grimoire.cast(self, actor, str(data.get("id", "")), data)
		"shove":
			if actor.kind not in ["fighter", "barbarian"]:
				return "Умение воина и варвара"
			return shove(actor, int(data.get("target", 0)), bool(data.get("knock", false)))
		"skill":
			var chosen: Actor = actors.get(int(data.get("target", 0)))
			var aim: Variant = data.get("aim", Vector3.ZERO)
			var facing: Variant = data.get("yaw")
			if facing is float and is_finite(facing): # the square lies as it was shown, wherever the hero has turned since
				actor.yaw = wrapf(facing, -PI, PI)
			return Powers.skill(self, actor, int(data.get("n", 0)), bool(data.get("alt", false)), chosen,
				aim if aim is Vector3 and (aim as Vector3).is_finite() else actor.position)
		"smite": # a spoken smite names its kind; the key only turns the chosen one on and off
			return Paladin.ready_smite(self, actor, str(data.get("kind", ""))) if actor.kind == "paladin" else "Умение паладина"
		"way": # the blade or the book called by name; the key only goes through them
			return Warlock.take_up(self, actor, str(data.get("id", ""))) if actor.kind == "warlock" else "Умение колдуна"
		"gift": # a line of the warlock's panel
			return Warlock.use_gift(self, actor, str(data.get("id", ""))) if actor.kind == "warlock" else "Умение колдуна"
		"kin": # a gift of the species
			var whom: Actor = actors.get(int(data.get("target", 0)))
			var where: Variant = data.get("aim", Vector3.ZERO)
			var turned: Variant = data.get("yaw")
			if not actor.is_hero():
				return "Это могут герои"
			if turned is float and is_finite(turned):
				actor.yaw = wrapf(turned, -PI, PI)
			return Kindred.use(self, actor, str(data.get("id", "")), whom, where if where is Vector3 and (where as Vector3).is_finite() else actor.position)
		"font": # points into a slot, or back
			return Sorcerer.font(self, actor, int(data.get("circle", 0)), bool(data.get("undo", false))) if actor.kind == "sorcerer" else "Умение чародея"
		"pet": # a spoken word to whoever follows this hero; the keys say the same by turns
			var spot: Variant = data.get("at")
			return Pets.order(self, actor, Pets.owned(self, actor.id, str(data.get("spell", ""))), str(data.get("order", "")), actors.get(int(data.get("target", 0))),
				spot if spot is Vector3 and (spot as Vector3).is_finite() else Vector3.INF) if actor.is_hero() else "Это могут герои"
		"drop":
			if actor.conc.is_empty():
				return "Нечего отпускать"
			Powers.end_concentration(self, actor, "choice")
			return ""
		"dodge":
			return _dodge(actor, data.get("dir", Vector2.ZERO))
		"cut":
			return _start_cut(actor)
		"item":
			return Gear.command(self, actor, data)
		"use":
			if actor.ablaze > 0:
				return Gear.douse(self, actor)
			if Druid.bonds(actor) != "":
				return Druid.struggle(self, actor)
			if not actor.is_hero():
				return "Это могут герои"
			# A dying companion comes first, then the rope for whoever has a blade at it.
			var fallen: Actor = Powers.dying_beside(self, actor)
			if fallen != null and Warlock.fading(self, actor) == null:
				return Powers.first_aid(self, actor, fallen)
			fallen = Warlock.fading(self, actor)
			if fallen != null:
				return Warlock.spare(self, actor, fallen)
			var dreamer := Bard.dreamer_beside(self, actor)
			if dreamer != null:
				return Bard.shake(self, actor, dreamer)
			var hound: Actor = Ranger.hurt_hound(self, actor)
			if hound != null:
				return Ranger.tend(self, actor, hound)
			if actor.kind in C.BLADES and cargo == "intact" and in_reach(actor, C.ROPE_POINT, 0.2) and _level(actor, 0.0):
				return _start_cut(actor)
			var reason: String = mission.use(self, actor)
			if reason == Mission.NOTHING and actor.kind != "sorcerer" and Sorcerer.breath_of(self, actor) != null: # lent by a friend
				return Sorcerer.exhale(self, actor)
			if reason == Mission.NOTHING and Kindred.toy_beside(self, actor) != -1:
				return Kindred.wind(self, actor, Kindred.toy_beside(self, actor))
			if reason == Mission.NOTHING and Pets.saddle(self, actor) != "":
				return Pets.climb(self, actor)
			return Ranger.read_tracks(self, actor) if reason == Mission.NOTHING and actor.kind == "ranger" else reason
		"try":
			return Situations.begin(self, actor, str(data.get("id", ""))) if actor.is_hero() else "Это могут герои"
		"break":
			return _break_by_force(actor)
		"stand":
			if not actor.prone:
				return "Вы и так на ногах"
			if actor.under("still"):
				return "Вас что-то держит: сейчас не встать"
			stand_up(actor)
			return ""
		"wave":
			if actor.kind != "keeper":
				return "Это умение смотрителя"
			if tick < brains[actor_id].wave_at or hazard_of(actor_id, "wave") or actor.windup_until > tick:
				return "Волна ещё не готова"
			brains[actor_id].wave_at = tick + int(actor.move("wave")["every"])
			start_wave(actor, actor.forward(), 0)
			return ""
	return "Неизвестная команда"


const BOOK := ["flame", "mock"] # a warlock's spells out of the book, not yet like those of a priest and a bard: PROGRESS.md, 2


## Whether this key says words: only those are lost in a magical silence.
func _speaks(actor: Actor, kind: String, data: Dictionary) -> bool:
	if actor.form != "":
		return false
	if kind == "attack":
		return not Arms.wields(Arms.left(actor.kind, actor.weapon)) and actor.weapon not in BOOK
	return Abilities.ALL.get(Abilities.by_key(actor.kind, int(data.get("n", 0)), bool(data.get("alt", false))), {}).has("circle")


func stand_up(actor: Actor) -> void:
	if actor.prone and actor.stands_at == 0 and not actor.under("still"): # speed 0: no way up
		actor.stands_at = tick + C.STAND_UP_TICKS


func _dodge(actor: Actor, dir: Variant) -> String:
	if tick < actor.dodge_ready_at:
		return "Уход ещё не восстановился"
	if actor.prone:
		return "Лёжа нельзя уйти рывком"
	if actor.under("still"):
		return "Вас что-то держит: уйти нельзя"
	var planar: Vector2 = dir if dir is Vector2 and (dir as Vector2).is_finite() else Vector2.ZERO
	actor.dodge_dir = Vector3(planar.x, 0, planar.y).normalized() if planar.length() > 0.1 else -actor.forward()
	Powers.release(self, actor)
	actor.leaping = actor.springy
	if actor.leaping:
		Grimoire.on(self, actor.id, "jump")["felt"][actor.id] = tick + C.ROUND
		emit("grim_leap", {"actor": actor.id, "from": actor.position})
	actor.dodge_until = tick + (C.LEAP_TICKS if actor.leaping else C.DODGE_TICKS)
	actor.dodge_ready_at = tick + C.DODGE_COOLDOWN
	actor.channel_until = 0
	return ""


## An attack, and the one more that Haste gives each round.
func _swing(actor: Actor, data: Dictionary) -> String:
	var ready := tick >= actor.attack_ready_at
	var reason := _attack_command(actor, data)
	if ready and reason == "" and actor.is_hero():
		Scrolls.again(self, actor)
	return reason


func _attack_command(actor: Actor, data: Dictionary) -> String:
	if not actor.is_hero():
		if tick < actor.attack_ready_at or actor.windup_until > tick or actor.prone:
			return "Атака ещё не восстановилась"
		var move := actor.move("attack")
		var ahead := _hero_ahead(actor, move["by_hand"]["length"], move["by_hand"]["angle"])
		if move.get("warns", "") == "aim":
			start_aim(actor, ahead)
		else:
			start_swing(actor, ahead)
		return ""
	if tick < actor.attack_ready_at and actor.beams.is_empty() and not (actor.kind == "sorcerer" and Sorcerer.hastes(actor, "sorcerous_burst")):
		# One press shortly before recovery is remembered.
		if actor.attack_ready_at - tick <= C.INPUT_BUFFER_TICKS:
			actor.buffered = data.duplicate()
			return ""
		return "Атака ещё не восстановилась"
	var to_rope := bool(data.get("rope", false))
	var brace := str(data.get("brace", ""))
	if mission.braces.get(brace, 0) <= 0:
		brace = ""
	var target: Actor = actors.get(int(data.get("target", 0)))
	if target != null and (not target.is_foe() or not target.in_fight()):
		target = null
	if target != null and Ailments.charmed_by(actor, target):
		return Powers.CHARMED
	var aim: Variant = data.get("aim", Vector3.ZERO)
	var aim_point: Vector3 = aim if aim is Vector3 and (aim as Vector3).is_finite() else actor.eye() + actor.forward() * 5.0
	match actor.kind:
		"fighter":
			return _melee(actor, target, to_rope, brace, "longsword")
		"wizard":
			return _firebolt(actor, target, to_rope, brace, aim_point)
		"priest":
			return _sacred_flame(actor, target)
		"barbarian":
			return _melee(actor, target, to_rope, brace, "greataxe")
		"paladin":
			return _melee(actor, target, to_rope, brace, "longsword")
		"bard": # words for the living, the dagger for a lock
			return _melee(actor, null, false, brace, "dagger") if brace != "" else Bard.mock(self, actor, target)
		"druid":
			if actor.form == "" and target != null and not Grimoire.mine(self, actor.id, "shillelagh").is_empty() and in_reach(actor, target.position, target.radius) and _level(actor, target.position.y) and line_clear(actor.eye(), target.eye()):
				var charmed: Dictionary = Arms.ALL["shillelagh"]
				actor.attack_ready_at = tick + int(charmed["every"])
				actor.channel_until = 0
				_roll_attack(actor, target, charmed["name"], charmed["dice"][0], charmed["dice"][1], charmed["dice"][2], false, {"type": charmed["harm"], "arm": "shillelagh"})
				return ""
			return _wisp(actor, target, to_rope, brace, aim_point) if actor.form == "" else Druid.maul(self, actor, target, to_rope, brace)
		"monk":
			actor.attack_ready_at = tick + int(Arms.ALL["fist"]["every"])
			Monk.blow(self, actor, target, brace)
			return ""
		"ranger":
			return Ranger.attack(self, actor, target, to_rope, brace, aim_point)
		"sorcerer":
			return Sorcerer.attack(self, actor, target, to_rope, brace, aim_point)
		"warlock":
			return Warlock.attack(self, actor, target, to_rope, brace, aim_point) if actor.beams.is_empty() else Warlock.direct(self, actor, target, to_rope, brace, aim_point)
	if actor.weapon == "sword":
		return _melee(actor, target, false, brace, "shortsword")
	return _bow(actor, target, to_rope, brace, aim_point)


## One swing of a steel weapon; key: its line in core/arms.gd.
func _melee(actor: Actor, target: Actor, to_rope: bool, brace: String, key: String) -> String:
	var arm: Dictionary = Arms.ALL[key]
	var weapon: String = arm["name"]
	var count: int = arm["dice"][0]
	var sides := Arms.sides(key, actor.grip, actor.grappling)
	var bonus: int = arm["dice"][2]
	var interval: int = arm["every"]
	if actor.surge_swings > 0:
		actor.surge_swings -= 1
		interval = C.SURGE_INTERVAL # separate swings in quick succession, never at once
	actor.attack_ready_at = tick + interval
	actor.channel_until = 0
	if to_rope and Arms.cuts(key) and cargo == "intact" and in_reach(actor, C.ROPE_POINT, 0.2) and _level(actor, 0.0) and line_clear(actor.eye(), C.ROPE_POINT):
		_hit_rope(actor, weapon, count, sides, bonus, key)
		return ""
	if brace != "":
		var point: Vector3 = Map.BRACES[brace]["point"]
		if in_reach(actor, point, 0.2) and _level(actor, point.y - 1.0) and line_clear(actor.eye(), point):
			_hit_brace(actor, brace, weapon, count, sides, bonus, key)
			return ""
	if target != null and in_reach(actor, target.position, target.radius) and _level(actor, target.position.y) and _in_front(actor, target.position, 75.0) and line_clear(actor.eye(), target.eye()):
		var outcome := _roll_attack(actor, target, weapon, count, sides, bonus, false, {"type": arm["harm"], "arm": key, "sneak": actor.kind == "rogue", "vex": Arms.masters(key, "vex")})
		if outcome and Arms.masters(key, "sap") and target.in_fight():
			target.sapped_until = tick + C.SAP_TICKS
		if outcome and Arms.masters(key, "cleave") and tick >= actor.cleave_at:
			_cleave(actor, target, key)
		return ""
	emit("whiff", {"actor": actor.id})
	return ""


## One blow in reach that is not a swing of steel: a beast's, a monk's, a pair of blades'. 1: a foe was hit, 0: missed, struck a thing or the air.
func beast_blow(actor: Actor, target: Actor, to_rope: bool, brace: String, weapon: String, dice_set: Array, options: Dictionary) -> int:
	actor.channel_until = 0
	var key: String = options.get("arm", "")
	if to_rope and cargo == "intact" and in_reach(actor, C.ROPE_POINT, 0.2) and _level(actor, 0.0) and line_clear(actor.eye(), C.ROPE_POINT):
		_hit_rope(actor, weapon, dice_set[0], dice_set[1], dice_set[2], key)
		return 0
	if brace != "":
		var point: Vector3 = Map.BRACES[brace]["point"]
		if in_reach(actor, point, 0.2) and _level(actor, point.y - 1.0) and line_clear(actor.eye(), point):
			_hit_brace(actor, brace, weapon, dice_set[0], dice_set[1], dice_set[2], key)
			return 0
	if target != null and in_reach(actor, target.position, target.radius) and _level(actor, target.position.y) and _in_front(actor, target.position, 75.0) and line_clear(actor.eye(), target.eye()):
		return int(_roll_attack(actor, target, weapon, dice_set[0], dice_set[1], dice_set[2], false, options))
	emit("whiff", {"actor": actor.id, "move": options.get("move", ""), "series": options.get("series", false)})
	return 0


## The great axe goes on into a second foe beside the first, without the arm's strength.
func _cleave(actor: Actor, first: Actor, key: String) -> void:
	var arm: Dictionary = Arms.ALL[key]
	for id: int in actors:
		var other: Actor = actors[id]
		if other == first or not other.is_foe() or not other.in_fight() or Ailments.charmed_by(actor, other) or not in_reach(actor, other.position, other.radius) \
				or other.flat_distance(first.position) > C.REACH + other.radius + first.radius or not _level(actor, other.position.y) \
				or not line_clear(actor.eye(), other.eye()):
			continue
		actor.cleave_at = tick + C.RECKLESS_TICKS
		_roll_attack(actor, other, arm["name"] + " с размаха", arm["dice"][0], arm["dice"][1], 0, false, {"type": arm["harm"], "arm": key})
		return


## For the powers: one attack with everything that belongs to it.
func strike(source: Actor, target: Actor, weapon: String, count: int, sides: int, bonus: int, ranged: bool, options: Dictionary = {}) -> bool:
	return _roll_attack(source, target, weapon, count, sides, bonus, ranged, options)


func _firebolt(actor: Actor, target: Actor, to_rope: bool, brace: String, aim_point: Vector3) -> String:
	var arm: Dictionary = Arms.ALL["fire_bolt"]
	var goal := aim_point
	if to_rope:
		goal = C.ROPE_POINT
	elif brace != "":
		goal = Map.BRACES[brace]["point"]
	elif target != null:
		goal = target.eye()
	if actor.eye().distance_to(goal) > arm["far"]:
		return "Слишком далеко"
	actor.attack_ready_at = tick + int(arm["every"])
	var blocked := ray(actor.eye(), goal)
	var end: Vector3 = goal if blocked.is_empty() else blocked["position"]
	emit("bolt", {"actor": actor.id, "from": actor.eye(), "to": end})
	if not blocked.is_empty():
		actor.hidden = 0
		emit("wall", {"at": end})
		return ""
	if to_rope and cargo == "intact":
		_hit_rope(actor, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], "fire_bolt")
	elif brace != "":
		_hit_brace(actor, brace, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], "fire_bolt")
	elif target != null:
		_roll_attack(actor, target, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], true, {"type": arm["harm"], "arm": "fire_bolt"})
	actor.hidden = 0
	return ""


## Starry Wisp: light that sticks to a living target and gives away the unseen.
func _wisp(actor: Actor, target: Actor, to_rope: bool, brace: String, aim_point: Vector3) -> String:
	var arm: Dictionary = Arms.ALL["starry_wisp"]
	var goal := aim_point
	if to_rope:
		goal = C.ROPE_POINT
	elif brace != "":
		goal = Map.BRACES[brace]["point"]
	elif target != null:
		goal = target.eye()
	if actor.eye().distance_to(goal) > arm["far"]:
		return "Слишком далеко: до %d м" % arm["far"]
	actor.attack_ready_at = tick + int(arm["every"])
	actor.channel_until = 0
	var blocked := ray(actor.eye(), goal)
	var end: Vector3 = goal if blocked.is_empty() else blocked["position"]
	emit("wisp", {"actor": actor.id, "from": actor.eye(), "to": end})
	if not blocked.is_empty():
		emit("wall", {"at": end})
	elif to_rope and cargo == "intact":
		_hit_rope(actor, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], "starry_wisp")
	elif brace != "":
		_hit_brace(actor, brace, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], "starry_wisp")
	elif target != null and _roll_attack(actor, target, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], true, {"type": arm["harm"], "arm": "starry_wisp"}) and target.in_fight():
		target.lit_until = tick + C.WISP_TICKS
	actor.hidden = 0
	return ""


func _bow(actor: Actor, target: Actor, to_rope: bool, brace: String, aim_point: Vector3) -> String:
	if to_rope:
		return "Стрелой верёвку не перебить: подойдите и режьте (E)"
	if actor.arrows <= 0:
		return "Стрелы кончились"
	var arm: Dictionary = Arms.ALL["shortbow"]
	var goal := aim_point
	if brace != "":
		goal = Map.BRACES[brace]["point"]
	elif target != null:
		goal = target.eye()
	var distance := actor.eye().distance_to(goal)
	if distance > arm["far"]:
		return "Слишком далеко"
	actor.attack_ready_at = tick + int(arm["every"])
	actor.arrows -= 1
	actor.channel_until = 0
	var blocked := ray(actor.eye(), goal)
	var end: Vector3 = goal if blocked.is_empty() else blocked["position"]
	emit("shot", {"actor": actor.id, "from": actor.eye(), "to": end})
	if not blocked.is_empty():
		emit("wall", {"at": end})
	elif brace != "":
		_hit_brace(actor, brace, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], "shortbow")
	elif target != null:
		_roll_attack(actor, target, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], true, {"type": arm["harm"], "arm": "shortbow", "dis": distance > arm["near"], "sneak": true, "vex": Arms.masters("shortbow", "vex")})
	actor.hidden = 0
	return ""


## A saving throw instead of an attack roll; cover short of a full wall does not help.
func _sacred_flame(actor: Actor, target: Actor) -> String:
	var arm: Dictionary = Arms.ALL["sacred_flame"]
	if target == null:
		return "Наведите на врага"
	if actor.eye().distance_to(target.eye()) > arm["far"]:
		return "Слишком далеко: до %d м" % arm["far"]
	if not line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	if not Ailments.sees(actor, target):
		return Powers.UNSEEN
	actor.attack_ready_at = tick + int(arm["every"])
	if actor.react == "on": # the mace goes back to the belt to free a hand
		actor.react = "off"
		actor.attack_ready_at += C.SWAP_TICKS
		emit("stowed", {"actor": actor.id})
	actor.channel_until = 0
	actor.hidden = 0
	var roll := Powers.save(self, target, arm["save"], C.SPELL_DC)
	var amount := 0
	var faces: Array = []
	if not roll["saved"]:
		faces = dice.rolls(arm["dice"][0], arm["dice"][1])
		amount = Powers.soak(self, target, Rules.total(dice_array(faces)), arm["harm"])
	emit("flame", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.SPELL_DC,
		"saved": roll["saved"], "damage": amount, "faces": faces})
	hurt(target, amount, false)
	return ""


func dice_array(faces: Array) -> Array[int]:
	var out: Array[int] = []
	out.assign(faces)
	return out


func _hostile_adjacent(actor: Actor) -> bool:
	for other: Actor in actors.values():
		if other.is_foe() == actor.is_foe() or not other.can_act():
			continue
		if actor.flat_distance(other.position) <= C.REACH + other.radius and _level(actor, other.position.y) \
				and Ailments.sees(other, actor) and line_clear(other.eye(), actor.eye()):
			return true
	return false


func _ally_beside(source: Actor, target: Actor) -> bool:
	for other: Actor in actors.values():
		if other != source and other.is_foe() == source.is_foe() and other.can_act() and other.flat_distance(target.position) <= C.REACH + target.radius and absf(other.position.y - target.position.y) < 1.2:
			return true
	return false


## weapon: its name for the log. options: "arm", the key of core/arms.gd by which everything else
## knows it; "arrow" for a shot of somebody without one; "dis" extra disadvantage, "sneak", "vex",
## "reaction" for an opportunity attack.
func _roll_attack(source: Actor, target: Actor, weapon: String, count: int, sides: int, bonus: int, ranged: bool, options: Dictionary = {}) -> bool:
	var near := bool(options.get("near", source.flat_distance(target.position) <= C.REACH + target.radius))
	var arm: String = options.get("arm", "")
	if Grimoire.guard(self, source, target, Arms.looses(arm) or options.get("arrow", false)) != "":
		source.hidden = 0
		return false
	var states := Ailments.on_attack(self, source, target)
	var charmed := Grimoire.tilt(self, source, target)
	if source.kind == "barbarian":
		if source.reckless and not bool(options.get("reaction", false)):
			source.reckless_until = tick + C.RECKLESS_TICKS
		Powers.prolong(self, source)
	var advantage: bool = states[0] or bool(options.get("adv", false)) or (target.prone and near) or source.hidden > 0 or source.reckless_until > tick or target.reckless_until > tick
	var disadvantage: bool = states[1] or (target.prone and not near) or (ranged and _hostile_adjacent(source)) \
		or target.hidden > 0 or target.id == _chased or charmed[1] or bool(options.get("dis", false))
	if source.form == "wolf" and _ally_beside(source, target): # Pack Tactics
		advantage = true
	if Monk.evades(self, target) and Ailments.sees(target, source):
		disadvantage = true
	if Paladin.shone(self, target):
		advantage = true
	if Pets.helped(self, source, target):
		advantage = true
	if Pets.wary(target):
		disadvantage = true
	if Kindred.outlined(self, target) and Ailments.sees(source, target):
		advantage = true
	if not ranged and Kindred.enfeebled(self, source):
		disadvantage = true
	if target.shaken_until > tick:
		advantage = true
		target.shaken_until = 0
	if source.sapped_until > tick:
		disadvantage = true
		source.sapped_until = 0
	if source.vex_until > tick and source.vex_target == target.id:
		advantage = true
		source.vex_until = 0
	if source.is_foe() and not target.is_foe() and Powers.protect(self, source, target):
		disadvantage = true
	var face := Kindred.d20(self, source, advantage, disadvantage)
	var bless := Powers.bless_die(self, source)
	var edge := Items.edge(source.stats, arm, ranged)
	var honed := Grimoire.edge(self, source, arm)
	edge = [edge[0] + honed, edge[1] + honed]
	bonus += edge[1]
	var to_hit := int(options.get("to_hit", source.stats["attack"])) + bless - Ailments.burden(source) + edge[0]
	if Paladin.hallowed(self, source) and not ranged:
		to_hit += C.BLADE_BONUS
	var cover: int = Cover.behind(get_world_3d().direct_space_state, options["from"], target.position, target.tall / 1.8) if options.has("from") else cover_of(source, target, ranged)
	if cover == 2 and ranged and Gear.has(source, "war_wand") and not Arms.wields(arm): # half cover does not stop its owner's spells
		cover = 0
	var armor := Powers.armor(self, target) + cover
	if options.has("spell"):
		face = Sorcerer.seek(self, source, face, to_hit, armor)
	var last := Powers.rescue(self, source, face, to_hit, armor, true)
	face = last["face"]
	to_hit += last["extra"]
	var hit := Rules.attack_hits(face, to_hit, armor)
	if hit and target.is_hero() and Powers.shield(self, target, face, face + to_hit, armor):
		armor = Powers.armor(self, target) + cover
		hit = Rules.attack_hits(face, to_hit, armor)
	if hit and not target.is_foe() and face != 20:
		to_hit -= Bard.cut(self, source, face + to_hit - armor)
		hit = Rules.attack_hits(face, to_hit, armor)
	var glass := Grimoire.mirrored(self, source, target) if hit else -1
	hit = hit and glass == -1
	var critical := hit and (face == 20 or (near and target.under("felled")))
	var data := {
		"actor": source.id, "target": target.id, "weapon": weapon, "face": face, "bonus": to_hit, "bless": bless,
		"ac": armor, "hit": hit, "crit": critical, "adv": advantage, "dis": disadvantage, "cover": cover,
	}
	if glass != -1:
		data["glass"] = glass
	if options.has("move"):
		data["move"] = options["move"]
		data["series"] = options.get("series", false)
	var trick := ""
	var smite := {}
	var spared := false
	var total := 0
	if hit:
		var rolled := Rules.damage(dice, count, sides, bonus, critical)
		if Kindred.savage(self, source, "piercing" if options.get("blade", false) else str(options.get("type", source.move("attack").get("harm", ""))), options.has("spell")):
			var again := Rules.damage(dice, count, sides, bonus, critical)
			data["savage"] = [rolled["total"], again["total"]]
			if again["total"] > rolled["total"]:
				rolled = again
		if options.has("spell"):
			Sorcerer.temper(self, source, rolled, sides, options["spell"])
			options["rolled"] = rolled["faces"].slice(0, rolled["first"])
			data["first"] = rolled["first"]
		data["faces"] = rolled["faces"]
		data["damage_bonus"] = bonus
		data["sides"] = sides
		total = Finale.blow(source.stats, rolled["total"])
		if source.stats.get("might", 100) != 100:
			data["might"] = source.stats["might"]
		if Powers.raging(self, source):
			total += C.RAGE_BONUS
			data["damage_bonus"] += C.RAGE_BONUS
			if source.reckless_until > tick and tick >= source.frenzy_at: # Frenzy: the first foe hit in a round
				source.frenzy_at = tick + C.RECKLESS_TICKS
				data["frenzy"] = dice.rolls(C.RAGE_BONUS * (2 if critical else 1), 6)
				total += Rules.total(dice_array(data["frenzy"]))
		var reaction := bool(options.get("reaction", false))
		var has_advantage := advantage and not disadvantage
		var has_disadvantage := disadvantage and not advantage
		var eligible := bool(options.get("sneak", false)) and (reaction or tick >= source.sneak_ready_at)
		if eligible and (has_advantage or (not has_disadvantage and _ally_beside(source, target))):
			# A strike on someone else's move spends the reaction, not the main window.
			if not reaction:
				source.sneak_ready_at = tick + C.SNEAK_TICKS
			if source.trick != "" and target.hp > 0:
				trick = source.trick
			var pool := 3 if trick == "" else 2
			var extra := dice.rolls(pool * 2 if critical else pool, 6)
			data["sneak"] = extra
			total += Rules.total(extra)
		if not target.is_foe():
			total = maxi(0, total - Bard.cut(self, source, 0, "damage"))
		if target.is_hero() and Powers.dodges(self, source, target):
			total = Rules.half(total)
			data["dodged"] = true
		var harm: String = options.get("type", source.move("attack").get("harm", ""))
		var turned := Monk.deflect(self, source, target, total, harm)
		if turned > 0:
			data["deflected"] = turned
			total -= turned
		harm = Paladin.harm(self, source, target, total, harm)
		var hunt := Ranger.extra(self, source, target, critical)
		if hunt.has("colossus"):
			data["colossus"] = hunt["colossus"]
			total += Rules.total(hunt["colossus"])
		var left := Powers.soak(self, target, total, harm)
		if left != total:
			data["resisted" if left < total else "exposed"] = true
			total = left
		if not ranged and not reaction:
			smite = Paladin.smite(self, source, target, total, critical)
		if not smite.is_empty():
			data["smite"] = smite
			total += smite["damage"]
		var curse := Warlock.extra(self, source, target, critical, bool(options.get("blade", false)))
		if curse.has("doom"):
			data["doom"] = curse["doom"]
			total += Powers.soak(self, target, Rules.total(curse["doom"]), "force")
		if curse.has("hex"):
			data["hex"] = curse["hex"]
			total += Powers.soak(self, target, Rules.total(curse["hex"]), "necrotic")
		if hunt.has("mark"):
			data["mark"] = hunt["mark"]
			total += Powers.soak(self, target, Rules.total(hunt["mark"]), "force")
		var giant := Kindred.extra(self, source, critical)
		if not giant.is_empty():
			data["giant"] = giant
			total += Powers.soak(self, target, Rules.total(dice_array(giant["faces"])), giant["type"])
		for charm: Array in Grimoire.extra(self, source, target, critical, options):
			var gain := Powers.soak(self, target, Rules.total(dice_array(charm[1])), charm[2] if charm[2] != "" else harm) if charm[3] > 0 else -Rules.total(dice_array(charm[1]))
			data.get_or_add("charms", []).append([charm[0], charm[1], charm[3]])
			total = maxi(1 if total > 0 else 0, total + gain)
		total = Kindred.weaken(self, source, total)
		data["damage"] = total
		options["dealt"] = total
		if options.get("vex", false) and total > 0:
			source.vex_target = target.id
			source.vex_until = tick + C.VEX_TICKS
		# A melee blow chosen in advance can take a monster alive.
		spared = source.mercy and not ranged and target.is_foe() and total >= target.hp
		if spared:
			target.channel_until = 0
			Powers.end_concentration(self, target, "down")
			target.capture()
	source.hidden = 0
	source.stray = false
	Ailments.broke_cover(self, source)
	emit("attack", data)
	if spared:
		emit("captured", {"actor": target.id, "by": source.id})
		Warlock.reap(self, target)
		if source.kind == "warlock":
			Warlock._boon(self, source)
	elif hit:
		hurt(target, total, critical)
		if data.get("deflected", 0) > 0 and total == 0:
			Monk.give_back(self, target, source, ranged, options.get("type", source.move("attack").get("harm", "")))
		Paladin.seal(self, source, target, smite)
		if data.has("doom") and target.in_fight():
			target.fall_out()
			target.stands_at = 0
		if source.kind == "warlock" and target.is_foe() and not target.in_fight():
			Warlock._boon(self, source)
		if data.has("giant"):
			Kindred.after_hit(self, target, data["giant"]["line"])
		Kindred.answer(self, target, source)
		Warlock.rebuke(self, target, source)
		if not options.get("reaction", false):
			Ranger.bind(self, source, target)
		if trick != "":
			Powers.cunning_strike(self, source, target, trick)
	return hit


## Partial cover from walls and, for shots, from whoever stands in between.
func cover_of(source: Actor, target: Actor, ranged: bool) -> int:
	var value := Cover.behind(get_world_3d().direct_space_state, source.eye(), target.position, 1.5 if target.kind == "keeper" else target.tall / 1.8)
	if value == 0 and ranged:
		var others: Array = []
		for other: Actor in actors.values():
			if other != source and other != target and other.in_fight() and not other.prone:
				others.append([other.position, other.radius, other.tall])
		if Cover.between(source.eye(), target.at_height(1.2), others):
			value = Cover.HALF
	return value


func hurt(target: Actor, amount: int, critical: bool) -> void:
	if target.dead or amount <= 0:
		return
	target.channel_until = 0
	target.hidden = 0
	target.stray = false
	if brains.has(target.id):
		brains[target.id].wake()
	Ailments.struck(self, target)
	amount = Kindred.endure(self, target, amount)
	if amount <= 0:
		return
	Grimoire.stung(self, target, amount)
	var taken := amount
	if target.hp > 0: # temporary hit points go first; the blow still shakes concentration
		var buffer := mini(target.temp_hp, amount)
		target.temp_hp -= buffer
		amount -= buffer
	if amount > 0:
		_wound(target, amount, critical)
	Powers.concentration_damage(self, target, taken)


func _wound(target: Actor, amount: int, critical: bool) -> void:
	if Following.is_pet(target.kind):
		Pets.wounded(self, target, amount, critical)
		return
	if target.is_foe():
		target.hp = maxi(0, target.hp - amount)
		if target.hp == 0:
			target.set_dead()
			emit("death", {"actor": target.id})
			Warlock.reap(self, target)
		return
	if target.hp <= 0:
		if amount >= target.max_hp:
			_die(target)
			return
		target.stable = false
		target.dying = true
		target.tally["failures"] += 2 if critical else 1
		if int(target.tally["failures"]) >= 3:
			_die(target)
		elif target.next_death_save <= tick:
			target.next_death_save = tick + C.DEATH_SAVE_TICKS
		return
	match Rules.hero_damage_outcome(target.hp, target.max_hp, amount):
		"up":
			target.hp -= amount
		"dead":
			_die(target)
		"dying":
			if Kindred.relentless(self, target):
				target.hp = 1
				return
			target.hp = 0
			target.dying = true
			target.tally = {"successes": 0, "failures": 0}
			target.next_death_save = tick + C.DEATH_SAVE_TICKS
			target.fall_out()
			emit("down", {"actor": target.id})
			if target.form != "":
				Druid.leave(self, target, true)


func _die(actor: Actor) -> void:
	Powers.end_concentration(self, actor, "down")
	actor.set_dead()
	actor.died_at = tick
	emit("death", {"actor": actor.id})
	if actor.form != "":
		Druid.leave(self, actor, true)


## Killed outright, whatever is left: the sixth level of exhaustion.
func slay(actor: Actor) -> void:
	_die(actor)


## Helpless all of a sudden: whatever was being done is over.
func interrupt(actor: Actor) -> void:
	actor.windup_until = 0
	actor.channel_until = 0
	actor.dodge_until = 0
	actor.flee_until = 0
	actor.surge_swings = 0
	actor.flurry = {}
	actor.beams = {}
	actor.patient_until = 0
	actor.buffered = {}
	actor.wish = Vector3.ZERO
	actor.hidden = 0
	Powers.end_rage(self, actor)
	Powers.release(self, actor)
	Powers.end_concentration(self, actor, "down")


func shove(actor: Actor, target_id: int, knock: bool) -> String:
	if tick < actor.attack_ready_at:
		return "Атака ещё не восстановилась"
	var target: Actor = actors.get(target_id)
	if target == null or not target.is_foe() or not target.in_fight() or not in_reach(actor, target.position, target.radius) or not _level(actor, target.position.y) or not line_clear(actor.eye(), target.eye()):
		return "Нет цели рядом"
	if Ailments.charmed_by(actor, target):
		return Powers.CHARMED
	var firm := Footing.holds(target.prone, target.steady_until, tick) if knock else ""
	if firm != "":
		return firm
	actor.attack_ready_at = tick + C.SWORD_INTERVAL
	actor.channel_until = 0
	actor.face_towards(target.position)
	var use_strength := int(target.stats["str_save"]) >= int(target.stats["dex_save"])
	var roll := Powers.save(self, target, "str" if use_strength else "dex", C.FIST_DC)
	var saved: bool = roll["saved"]
	emit("shove", {
		"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.FIST_DC,
		"ability": "СИЛ" if use_strength else "ЛОВ", "saved": saved, "knock": knock,
	})
	if saved:
		return ""
	if knock:
		target.fall_out()
		target.stands_at = 0
	else:
		var away := Vector3(target.position.x - actor.position.x, 0, target.position.z - actor.position.z)
		if away.length() < 0.01:
			away = actor.forward()
		_push(target, away.normalized() * C.REACH)
	return ""


## Forced movement stops at the first obstacle; off a broken edge there is none.
func _push(target: Actor, motion: Vector3) -> void:
	if target.rider != 0:
		target = actors.get(target.rider, target)
	if not Pets.jolt(self, target):
		return
	var was := target.position.y
	target.move_and_collide(motion)
	target.position.y = Map.height_at(target.position.x, target.position.z)
	_check_fall(target, was)


func _check_fall(actor: Actor, was: float) -> void:
	if actor.falling_until > 0 or actor.dead or was < 3.0 or actor.position.y > was - 1.5:
		return
	Grimoire.feather(self, actor)
	Powers.end_concentration(self, actor, "down")
	actor.fall_out()
	actor.stands_at = 0
	actor.windup_until = 0
	actor.falling_until = tick + C.FALL_TICKS
	actor.position.y = -1.2
	actor.collision_layer = 0
	_drop_hazards(actor.id, "sector")
	emit("fall", {"actor": actor.id})


## Whoever fell climbs back up by the stairs, hurt and out of breath.
func _land(actor: Actor) -> void:
	actor.falling_until = 0
	if not actor.captured:
		actor.solid()
	for degrees: float in [180.0, 172.0, 188.0, 164.0, 196.0, 156.0, 204.0]:
		var spot := Map.ring_point(degrees)
		if room_at(actor, spot):
			actor.position = spot
			break
		actor.position = Map.ring_point(Map.SAFE_DEGREES)
	if actor.feathered: # the word has carried this one down unhurt and on its feet
		actor.feathered = false
		actor.prone = false
		emit("recover", {"actor": actor.id, "damage": 0})
		return
	var amount := Powers.soak(self, actor, Rules.total(dice.rolls(C.FALL_DICE[0], C.FALL_DICE[1])), "bludgeoning")
	amount = Monk.soft_landing(self, actor, amount)
	emit("recover", {"actor": actor.id, "damage": amount})
	hurt(actor, amount, false)


func _start_cut(actor: Actor) -> String:
	if actor.kind not in C.BLADES:
		return "Нужен клинок в руке"
	if cargo != "intact":
		return "Верёвка уже порвана"
	if not in_reach(actor, C.ROPE_POINT, 0.2) or not line_clear(actor.eye(), C.ROPE_POINT):
		return "Подойдите к верёвке"
	if actor.channel_until <= tick or actor.channel_kind != "cut":
		actor.channel_kind = "cut"
		actor.channel_until = tick + C.CUT_TICKS
		actor.wish = Vector3.ZERO
		emit("cutting", {"actor": actor.id})
	return ""


func _break_by_force(actor: Actor) -> String:
	if cargo != "intact":
		return "Верёвка уже порвана"
	if not in_reach(actor, C.ROPE_POINT, 0.2) or not line_clear(actor.eye(), C.ROPE_POINT):
		return "Подойдите к верёвке"
	if tick < actor.attack_ready_at:
		return "Подождите"
	actor.attack_ready_at = tick + C.SWORD_INTERVAL
	var roll := Powers.check(self, actor, "athletics", mission.rope_dc())
	emit("check", {"actor": actor.id, "skill": "Сила (Атлетика)", "face": roll["face"], "bonus": roll["bonus"], "dc": mission.rope_dc(), "success": roll["success"]})
	if roll["success"]:
		break_rope(str(actor.stats["name"]))
	return ""


## An attack on a thing: the state of the attacker weighs as in a fight. arm: the key of
## core/arms.gd; whatever has none goes the way the hero's left button does. Returns the damage.
func _hit_thing(actor: Actor, what: Dictionary, armor: int, weapon: String, count: int, sides: int, bonus: int, arm: String) -> int:
	var strong := actor.kind == "barbarian"
	if strong and actor.reckless:
		actor.reckless_until = tick + C.RECKLESS_TICKS
	var innate := arm == "fire_bolt" and actor.kind != "wizard" # the bolt of an infernal tiefling
	var ranged := Arms.shoots(arm) if arm != "" else _shoots(actor)
	var edge := Items.edge(actor.stats, arm, ranged)
	bonus += edge[1]
	var face := Kindred.d20(self, actor, actor.reckless_until > tick or actor.has("invisible"),
		actor.under("clumsy") or Ailments.scared(self, actor) or (ranged and _hostile_adjacent(actor)))
	var to_hit := (Kindred.skill(actor) if innate else int(actor.stats["attack"])) + Powers.bless_die(self, actor) - Ailments.burden(actor) + (C.BLADE_BONUS if Paladin.hallowed(self, actor) else 0) + (C.ARCHERY if arm == "longbow" else 0) + edge[0]
	var last := Powers.rescue(self, actor, face, to_hit, armor, true)
	face = last["face"]
	to_hit += last["extra"]
	var hit := Rules.attack_hits(face, to_hit, armor)
	var data := {"actor": actor.id, "weapon": weapon, "face": face, "bonus": to_hit, "ac": armor, "hit": hit, "crit": face == 20}
	data.merge(what)
	var amount := 0
	if hit:
		if strong and Powers.raging(self, actor):
			bonus += C.RAGE_BONUS
		var rolled := Rules.damage(dice, count, sides, bonus, face == 20)
		amount = rolled["total"]
		data.merge({"faces": rolled["faces"], "damage_bonus": bonus, "sides": sides, "damage": amount})
	Ailments.broke_cover(self, actor)
	emit("attack", data)
	return amount


func _hit_rope(actor: Actor, weapon: String, count: int, sides: int, bonus: int, arm := "") -> void:
	rope_hp = maxi(0, rope_hp - _hit_thing(actor, {"target": "rope"}, C.ROPE_AC, weapon, count, sides, bonus, arm))
	if rope_hp == 0:
		break_rope(str(actor.stats["name"]))


func _shoots(actor: Actor) -> bool:
	return actor.form == "" and (Arms.shoots(Arms.left(actor.kind, actor.weapon)) or actor.weapon in BOOK)


## Fire takes hold of the rope; it then loses 1d4 every few seconds.
func ignite(center: Vector3, radius: float) -> void:
	Grimoire.burn(self, center, radius)
	if cargo == "intact" and burn_at == 0 and center.distance_to(C.ROPE_POINT) <= radius and line_clear(center, C.ROPE_POINT):
		burn_at = tick + 1
		emit("burning", {})


func quench_rope(by: String) -> void:
	if burn_at > 0:
		burn_at = 0
		emit("rope_doused", {"by": by})


func _burn() -> void:
	if cargo != "intact":
		burn_at = 0
		return
	var amount := dice.roll(4)
	rope_hp = maxi(0, rope_hp - amount)
	emit("burn", {"damage": amount, "hp": rope_hp})
	if rope_hp == 0:
		burn_at = 0
		break_rope("огонь")
	else:
		burn_at = tick + C.BURN_TICKS


func _hit_brace(actor: Actor, id: String, weapon: String, count: int, sides: int, bonus: int, arm := "") -> void:
	var amount := _hit_thing(actor, {"target": "brace", "brace": id}, C.BRACE_AC, weapon, count, sides, bonus, arm)
	mission.damage_brace(self, id, amount, str(actor.stats["name"]))


## The single way the cargo starts falling, whoever caused it.
func break_rope(by: String) -> bool:
	if cargo != "intact":
		return false
	cargo = "released"
	rope_hp = 0
	cargo_hit_at = tick + C.CARGO_FALL_TICKS
	emit("rope_cut", {"by": by, "hit_at": cargo_hit_at})
	return true


func _cargo_impact() -> void:
	cargo = "landed"
	settle_at = tick + 15
	var rolled := Rules.damage(dice, 3, 6, 0, false)
	var full := int(rolled["total"])
	var victims: Array[Dictionary] = []
	var ids := actors.keys()
	ids.sort()
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if actor.dead or actor.captured or actor.position.y > 2.0 or actor.flat_distance(C.CARGO_CENTER) > C.CARGO_RADIUS:
			continue
		var roll := Powers.save(self, actor, "dex", C.CARGO_SAVE_DC)
		var amount := Rules.half(full) if roll["saved"] else full
		amount = Powers.soak(self, actor, amount, "bludgeoning")
		victims.append({"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "saved": roll["saved"], "damage": amount})
		hurt(actor, amount, false)
	emit("cargo_hit", {"faces": rolled["faces"], "total": full, "dc": C.CARGO_SAVE_DC, "victims": victims})


# --- monsters ----------------------------------------------------------------

## angle: the whole arc in degrees.
func _hero_ahead(body: Actor, reach: float, angle: float) -> Actor:
	var best: Actor = null
	for actor: Actor in _party():
		if actor.in_fight() and actor.hidden == 0 and not actor.stray and body.flat_distance(actor.position) <= reach and _in_front(body, actor.position, angle / 2):
			if best == null or body.flat_distance(actor.position) < body.flat_distance(best.position):
				best = actor
	return best


func _warn(hazard: Dictionary) -> void:
	hazard["id"] = _next_hazard
	_next_hazard += 1
	hazards.append(hazard)


func hazard_of(owner: int, kind: String) -> bool:
	return hazards.any(func(hazard: Dictionary) -> bool: return hazard["owner"] == owner and hazard["kind"] == kind)


func post_taken(id: int, spot: Vector3) -> bool:
	for other: int in brains:
		if other != id and actors[other].kind == "lookout" and actors[other].in_fight() and brains[other].post.distance_to(spot) < 1.0:
			return true
	return false


## Something loud happened there: the free monsters come to look.
func alert(point: Vector3) -> void:
	for id: int in brains:
		if id != gm_body and not actors[id].has("deafened"):
			brains[id].last_seen = point
			brains[id].search_until = tick + 8 * C.TPS
	emit("alert", {"at": point})


func open_door() -> void:
	arena.set_door(true)


## A melee wind-up. The keeper's anchor sweeps a whole marked sector. The numbers of every blow
## are in C.MONSTERS.
func start_swing(body: Actor, target: Actor) -> void:
	if tick < body.attack_ready_at or body.windup_until > tick or body.prone:
		return
	if target != null:
		body.face_towards(target.position)
	var move := body.move("attack")
	body.attack_ready_at = tick + int(body.stats["interval"])
	body.windup_until = tick + int(move["windup"])
	body.windup_target = target.id if target != null else 0
	if move.has("warns"):
		_warn({"kind": move["warns"], "owner": body.id, "from": body.position, "dir": body.forward(), "length": move["length"], "width": move["angle"], "until": body.windup_until})
	emit("windup", {"actor": body.id, "until": body.windup_until})


func _resolve_swing(body: Actor) -> void:
	body.windup_until = 0
	_drop_hazards(body.id, "sector")
	var move := body.move("attack")
	var dice_set: Array = move["dice"]
	var victims: Array = []
	if move.has("warns"):
		for actor: Actor in _party():
			if not actor.dead and not Ailments.charmed_by(body, actor) and body.flat_distance(actor.position) <= float(move["length"]) + actor.radius and _level(body, actor.position.y) and _in_front(body, actor.position, move["angle"] / 2) and line_clear(body.eye(), actor.eye()):
				victims.append(actor)
	else:
		var target: Actor = actors.get(body.windup_target)
		if target != null and not target.dead and not Ailments.charmed_by(body, target) and body.flat_distance(target.position) <= float(move["length"]) + target.radius and _level(body, target.position.y) and _in_front(body, target.position, move["angle"] / 2) and line_clear(body.eye(), target.eye()):
			victims.append(target)
	if victims.is_empty():
		emit("whiff", {"actor": body.id})
	for victim: Actor in victims:
		if guard_attacks:
			_roll_attack(body, victim, move["name"], dice_set[0], dice_set[1], dice_set[2], false)
	# A heavy blow tears an iron brace off at once.
	for id: String in Map.BRACES:
		var point: Vector3 = Map.BRACES[id]["point"]
		if mission.braces[id] > 0 and body.flat_distance(point) <= C.BRACE_BLOW["length"] and _level(body, point.y - 1.0) and _in_front(body, point, C.BRACE_BLOW["angle"] / 2) and line_clear(body.eye(), point):
			mission.break_brace(self, id, str(body.stats["name"]))


## The lookout leans out and shows where the arrow will go.
func start_aim(body: Actor, target: Actor) -> void:
	if tick < body.attack_ready_at or body.windup_until > tick or body.prone:
		return
	if target != null:
		body.face_towards(target.position)
	var move := body.move("attack")
	body.attack_ready_at = tick + int(body.stats["interval"])
	body.windup_until = tick + int(move["windup"])
	_warn({"kind": move["warns"], "owner": body.id, "from": body.position, "dir": body.forward(), "length": move["length"], "width": move["width"],
		"until": body.windup_until, "lock_at": body.windup_until - int(move["lock"]), "target": target.id if target != null else 0,
		"rise": (target.position.y - body.position.y) if target != null else 0.0})
	emit("aim", {"actor": body.id, "until": body.windup_until})


func _loose(body: Actor, hazard: Dictionary) -> void:
	body.windup_until = 0
	var from: Vector3 = body.position
	var dir: Vector3 = hazard["dir"]
	var move := body.move("attack")
	var victim: Actor = null
	var nearest: float = move["length"]
	for actor: Actor in _party():
		var at := along(from, dir, actor.position)
		if actor.in_fight() and at.x > 0.0 and at.x < nearest and at.y <= move["width"] / 2 and line_clear(body.eye(), actor.eye()):
			victim = actor
			nearest = at.x
	var to: Vector3 = victim.eye() if victim != null else body.eye() + dir * float(move["length"])
	var query := PhysicsRayQueryParameters3D.create(body.eye(), to, C.SOLID)
	var wall := get_world_3d().direct_space_state.intersect_ray(query)
	emit("arrow", {"actor": body.id, "from": body.eye(), "to": to if wall.is_empty() else wall["position"]})
	if victim != null and guard_attacks and not Ailments.charmed_by(body, victim):
		var dice_set: Array = move["dice"]
		_roll_attack(body, victim, move["name"], dice_set[0], dice_set[1], dice_set[2], true, {"arrow": true})


func start_wave(body: Actor, direction: Vector3, target: int) -> void:
	var dir := Vector3(direction.x, 0, direction.z).normalized()
	var move := body.move("wave")
	body.windup_until = tick + mission.wave_warning()
	body.windup_target = 0
	_warn({"kind": move["warns"], "owner": body.id, "from": body.position, "dir": dir, "length": move["length"], "width": move["width"],
		"until": body.windup_until, "lock_at": body.windup_until - int(move["lock"]), "target": target})
	emit("wave_warning", {"actor": body.id, "until": body.windup_until})


## One damage roll, separate saves. A column between keeper and hero protects.
func _area(victims: Array, total: int, dc: int, half_on_save: bool, covers := {}, type := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor: Actor in victims:
		var roll := Powers.save(self, actor, "dex", dc, covers.get(actor.id, 0))
		var amount := total if not roll["saved"] else (Rules.half(total) if half_on_save else 0)
		amount = Powers.soak(self, actor, amount, type)
		out.append({"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "saved": roll["saved"], "damage": amount})
		hurt(actor, amount, false)
	return out


func _break_wave(body: Actor, hazard: Dictionary) -> void:
	body.windup_until = 0
	var move := body.move("wave")
	var from: Vector3 = hazard["from"]
	var dir: Vector3 = hazard["dir"]
	var caught: Array = []
	for actor: Actor in _party():
		var at := along(from, dir, actor.position)
		if not actor.dead and at.x >= 0.0 and at.x <= move["length"] and at.y <= move["width"] / 2 + actor.radius * 0.5 and absf(actor.position.y - from.y) < 1.2 and line_clear(body.eye(), actor.eye()):
			caught.append(actor)
	var total := Kindred.weaken(self, body, Finale.blow(body.stats, Rules.total(dice.rolls(move["dice"][0], move["dice"][1])) + int(move["dice"][2])))
	if not guard_attacks:
		caught = []
	var covers := {}
	for actor: Actor in caught:
		covers[actor.id] = Cover.behind(get_world_3d().direct_space_state, body.eye(), actor.position, actor.tall / 1.8)
	var victims := _area(caught, total, move["dc"], true, covers, move["harm"])
	Gear.douse(self, body, "wave")
	for entry: Dictionary in victims:
		var actor: Actor = actors[entry["actor"]]
		Gear.douse(self, actor, "wave")
		if not entry["saved"] and not actor.dead:
			_push(actor, dir * float(move["push"]))
		if int(entry["damage"]) > 0:
			Kindred.answer(self, actor, body)
			Warlock.rebuke(self, actor, body)
	emit("wave", {"total": total, "dc": move["dc"], "victims": victims, "from": from, "dir": dir})


## The lantern turns towards one of the heroes and will flash along the floor.
func start_beam(number: int) -> void:
	var able := _heroes().filter(func(actor: Actor) -> bool: return actor.in_fight())
	var dir := Vector3(-1, 0, 0)
	if not able.is_empty():
		var chosen: Actor = able[number % able.size()]
		var to := Vector3(chosen.position.x - Map.GALLERY.x, 0, chosen.position.z - Map.GALLERY.z)
		if to.length() > 0.1:
			dir = to.normalized()
	_warn({"kind": "beam", "owner": 0, "from": Map.GALLERY + dir * Map.GALLERY_INNER, "dir": dir,
		"length": Map.GALLERY_OUTER - Map.GALLERY_INNER, "width": C.BEAM_WIDTH, "until": tick + mission.beam_lead})
	emit("beam_warning", {})


func _flash(hazard: Dictionary) -> void:
	var from: Vector3 = hazard["from"]
	var caught: Array = []
	for actor: Actor in _party():
		var at := along(from, hazard["dir"], actor.position)
		if not actor.dead and at.x >= -0.5 and at.x <= float(hazard["length"]) + 0.5 and at.y <= C.BEAM_WIDTH / 2 and absf(actor.position.y - from.y) < 1.2:
			caught.append(actor)
	var total := Rules.total(dice.rolls(C.BEAM_DICE[0], C.BEAM_DICE[1]))
	if not guard_attacks:
		caught = []
	emit("beam", {"total": total, "dc": C.BEAM_DC, "victims": _area(caught, total, C.BEAM_DC, false, {}, "radiant")})


func _drop_hazards(owner: int, kind: String) -> void:
	hazards = hazards.filter(func(hazard: Dictionary) -> bool: return hazard["owner"] != owner or hazard["kind"] != kind)


func _advance_hazards() -> void:
	var waiting: Array[Dictionary] = []
	var due: Array[Dictionary] = []
	for hazard: Dictionary in hazards:
		var body: Actor = actors.get(hazard["owner"])
		if hazard["owner"] != 0 and (body == null or not body.can_act() or body.windup_until == 0):
			continue # knocked out or interrupted: the attack is gone
		if hazard.has("lock_at") and tick < hazard["lock_at"]:
			var target: Actor = actors.get(hazard["target"])
			if target != null and target.in_fight():
				body.face_towards(target.position)
				hazard["dir"] = body.forward()
		if tick >= hazard["until"] and hazard["kind"] != "sector":
			due.append(hazard)
		else:
			waiting.append(hazard)
	hazards = waiting
	for hazard: Dictionary in due:
		match hazard["kind"]:
			"aim":
				_loose(actors[hazard["owner"]], hazard)
			"wave":
				_break_wave(actors[hazard["owner"]], hazard)
			"beam":
				_flash(hazard)


## An input gap: stand still until the next one arrives.
func idle(actor_id: int) -> void:
	var actor: Actor = actors.get(actor_id)
	if actor != null:
		actor.wish = Vector3.ZERO


func queue_effect(effect: Dictionary) -> void:
	_effects.append(effect)


func queued_effect(kind: String) -> bool:
	return _effects.any(func(effect: Dictionary) -> bool: return effect["effect"] == kind)


func nearest_foe(hero: Actor) -> Actor:
	var best: Actor = null
	for actor: Actor in actors.values():
		if not actor.is_foe() or not actor.in_fight():
			continue
		if best == null or hero.position.distance_to(actor.position) < hero.position.distance_to(best.position):
			best = actor
	return best


## Whoever is held comes along; being dragged provokes nobody.
func _drag(before: Dictionary) -> void:
	for hero: Actor in _heroes():
		var foe: Actor = actors.get(hero.grappling)
		if foe == null or not hero.moving:
			continue
		var motion: Vector3 = hero.position - before[hero.id]
		motion.y = 0.0
		var was := foe.position.y
		var gap := foe.flat_distance(hero.position)
		if gap > foe.radius + hero.radius + 0.35:
			foe.slide(Vector3(hero.position.x - foe.position.x, 0, hero.position.z - foe.position.z).normalized() * motion.length())
			_check_fall(foe, was)


func _apply_effects() -> void:
	var queued := _effects
	_effects = []
	for effect in queued:
		var hero: Actor = actors.get(effect["seat"])
		var foe: Actor = Proposals.target_of(self, effect) if hero != null else null
		match effect["effect"]:
			"hint":
				mission.learn(self, str(effect["note"]))
			"open_door":
				mission.gate_open = true
				open_door()
			"break_brace":
				var lock: String = nearest_brace(hero)
				if lock != "":
					mission.break_brace(self, lock, str(effect["by"]))
			"blast":
				if foe != null:
					var center := foe.position
					var amount := dice.roll(6)
					for other: Actor in actors.values():
						if not other.dead and not other.gone() and other.position.distance_to(center) <= 2.5:
							emit("harm", {"actor": other.id, "damage": amount})
							hurt(other, amount, false)
			"slow_foe":
				if foe != null:
					foe.slow_until = tick + 10 * C.TPS
			"blind_foe", "scare_foe", "bind_foe", "charm_foe":
				if foe != null and hero != null:
					var kind: String = {"blind_foe": "blinded", "scare_foe": "frightened", "bind_foe": "restrained", "charm_foe": "charmed"}[effect["effect"]]
					Ailments.afflict(self, foe, kind, hero.id, (6 if kind == "blinded" else 12) * C.TPS)
			"slow_hero":
				if hero != null:
					hero.slow_until = tick + 10 * C.TPS
			"move":
				var spot: Variant = place_near(str(effect["about"]), hero)
				if spot != null and hero.in_fight() and room_at(hero, spot):
					hero.position = spot
					ctrl_ver += 1
			"release_cargo":
				break_rope(str(effect["by"]))
			"prone_foe":
				if foe != null:
					foe.fall_out()
					foe.stands_at = 0
			"prone_hero":
				if hero != null and hero.in_fight():
					hero.fall_out()
					hero.stands_at = 0
			"damage_foe":
				if foe != null:
					_effect_damage(foe)
			"damage_hero":
				if hero != null:
					_effect_damage(hero)
			"surrender":
				if foe != null:
					give_up(foe)


## Lays down arms, whoever has asked for it: a hero or the master's card. The keeper giving up
## ends the story; in the free fight it is over only when nobody else is left to fight.
func give_up(foe: Actor) -> void:
	emit("surrender", {"actor": foe.id})
	foe.capture()
	if foe.kind == "keeper" or _yard_cleared():
		finish("surrender")


func nearest_brace(hero: Actor) -> String:
	var best := ""
	if hero == null:
		return best
	for id: String in Map.BRACES:
		var point: Vector3 = Map.BRACES[id]["point"]
		if mission.braces[id] > 0 and hero.position.distance_to(point) <= 8.0 and (best == "" or hero.position.distance_to(point) < hero.position.distance_to(Map.BRACES[best]["point"])):
			best = id
	return best


## A permitted spot next to the object of a proposal, or null.
func place_near(about: String, hero: Actor) -> Variant:
	match about:
		"rope":
			return Vector3(C.ROPE_POINT.x + 1.0, 0, C.ROPE_POINT.z)
		"mechanic":
			return Map.MECHANIC + Vector3(1.4, 0, 0.6)
		"mirror":
			var best: Vector3 = Map.MIRRORS["mirror_south"]["handle"]
			var other: Vector3 = Map.MIRRORS["mirror_north"]["handle"]
			if hero != null and hero.position.distance_to(other) < hero.position.distance_to(best):
				best = other
			return best + Vector3(-1.0, 0, -signf(best.z) * 0.6)
	return null


func _effect_damage(target: Actor) -> void:
	var amount := dice.roll(6)
	emit("harm", {"actor": target.id, "damage": amount})
	hurt(target, amount, false)


## One strike at whoever walks out of reach, before they cross the line.
func _opportunity_attacks(before: Dictionary) -> void:
	for attacker_id: int in before:
		var attacker: Actor = actors.get(attacker_id)
		if attacker == null or not Powers.guards_reach(self, attacker):
			continue
		for mover_id: int in before:
			var mover: Actor = actors.get(mover_id)
			if mover == null or mover.rider != 0 or mover.is_foe() == attacker.is_foe() or not mover.moving or not mover.in_fight() \
					or not Ailments.sees(attacker, mover) or Ailments.charmed_by(attacker, mover) or mover.hidden > 0 or mover.stray or mover.disengage_until > tick:
				continue
			var from: Vector3 = before[mover_id]
			var reach := C.REACH + mover.radius
			if attacker.flat_distance(from) > reach or attacker.flat_distance(mover.position) <= reach or not _level(attacker, from.y):
				continue
			var after := mover.position
			mover.position = from
			if not line_clear(attacker.eye(), mover.eye()):
				mover.position = after
				continue
			_strike_leaving(attacker, mover)
			if mover.in_fight():
				mover.position = after
			break


func _strike_leaving(attacker: Actor, mover: Actor) -> void:
	_chased = mover.id if mover.heels_until > tick else 0
	_chase(attacker, mover)
	_chased = 0


func _chase(attacker: Actor, mover: Actor) -> void:
	Powers.use_reaction(self, attacker, "бьёт уходящего", mover.id)
	attacker.face_towards(mover.position)
	if attacker.kind == "druid" and attacker.form != "":
		var beast: Dictionary = Druid.Forms.ALL[attacker.form]
		_roll_attack(attacker, mover, beast["weapon"] + " вдогонку", beast["dice"][0], beast["dice"][1], beast["dice"][2], false, {"type": beast["harm"]})
		return
	if not Arms.CHASE.has(attacker.kind): # a monster
		var dice_set: Array = attacker.move("attack")["dice"]
		_roll_attack(attacker, mover, "Удар вдогонку", dice_set[0], dice_set[1], dice_set[2], false)
		return
	var key: String = Arms.CHASE[attacker.kind]
	var arm: Dictionary = Arms.ALL[key]
	var weapon: String = arm["name"]
	# A smite is a bonus action, and those belong to one's own turn: hence "reaction".
	var options := {"type": arm["harm"], "arm": key, "reaction": true, "sneak": attacker.kind == "rogue", "vex": Arms.masters(key, "vex")}
	if arm.has("to_hit"):
		options["to_hit"] = arm["to_hit"]
	match attacker.kind:
		"warlock":
			options["type"] = attacker.wound
		"monk":
			weapon = Monk.MOVES[-1][1]
			options.merge({"move": Monk.MOVES[-1][0], "series": true})
	if not _roll_attack(attacker, mover, weapon + " вдогонку", arm["dice"][0], Arms.sides(key, attacker.grip, attacker.grappling), arm["dice"][2], false, options):
		return
	if Arms.masters(key, "sap") and mover.in_fight():
		mover.sapped_until = tick + C.SAP_TICKS
	if attacker.kind == "monk":
		Monk.landed(self, attacker, mover)


# --- clock -------------------------------------------------------------------

func step() -> void:
	if paused or phase == "ended":
		return
	tick += 1
	var ids := actors.keys()
	ids.sort()
	var before := {}
	Warlock.shade(self)
	Grimoire.step(self)
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		Powers.upkeep(self, actor)
		before[actor_id] = actor.position
		if actor.stands_at > 0 and tick >= actor.stands_at and actor.in_fight() and not actor.under("still"):
			actor.get_up(tick)
		if actor.input_until < tick and (actor.is_hero() or actor_id == gm_body) and actor.flee_until <= tick:
			actor.wish = Vector3.ZERO
		if actor.channel_until > tick and actor.wish.length() > 0.1:
			actor.channel_until = 0
		actor.move_tick(tick)
		if actor.hidden > 0 and actor.running and actor.moving:
			actor.hidden = 0 # running is louder than a whisper
			emit("found", {"actor": actor.id, "by": 0})
	Pets.carry(self)
	if phase != "running":
		return
	_drag(before)
	_opportunity_attacks(before)
	Ranger.tread(self, before)
	Ranger.leave_tracks(self)
	for actor_id: int in ids:
		var actor: Actor = actors.get(actor_id)
		if actor == null:
			continue
		if actor.falling_until > 0 and tick >= actor.falling_until:
			_land(actor)
		elif actor.moving:
			_check_fall(actor, (before[actor_id] as Vector3).y)
	if burn_at > 0 and tick >= burn_at:
		_burn()
	_apply_effects()
	if phase != "running":
		return

	for actor_id: int in ids:
		var actor: Actor = actors.get(actor_id)
		if actor != null and actor.kind in ["guard", "keeper"] and actor.windup_until > 0 and tick >= actor.windup_until and actor.can_act() and not hazard_of(actor_id, "wave"):
			_resolve_swing(actor)
	_advance_hazards()
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if not actor.buffered.is_empty() and tick >= actor.attack_ready_at and actor.can_act():
			var pending := actor.buffered
			actor.buffered = {}
			_swing(actor, pending)
		if not actor.flurry.is_empty():
			Monk.step(self, actor)

	if cargo == "released" and tick > cargo_hit_at - C.CARGO_FALL_TICKS:
		cargo = "falling"
	if cargo == "falling" and tick >= cargo_hit_at:
		_cargo_impact()
	if settle_at > 0 and tick >= settle_at:
		settle_at = 0
		emit("settled", {})

	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if actor.channel_until > 0 and tick >= actor.channel_until:
			actor.channel_until = 0
			if actor.can_act():
				if actor.channel_kind == "cut":
					if in_reach(actor, C.ROPE_POINT, 0.2):
						break_rope(str(actor.stats["name"]))
				elif actor.channel_kind in ["mount", "dismount"]:
					Pets.climbed(self, actor)
				else:
					mission.finish_channel(self, actor)
		if actor.dying and tick >= actor.next_death_save:
			_death_save(actor)

	Gear.step(self)
	Pets.step(self)
	mission.step(self)
	_check_outcome()
	if phase != "running":
		return
	for actor_id: int in ids:
		var actor: Actor = actors.get(actor_id)
		if actor == null or actor.is_hero() and actor.flee_until <= tick:
			continue
		if actor.flee_until > tick: # terror obeys nobody and needs no plans of its own
			(brains[actor_id] if brains.has(actor_id) else _legs).think(self, actor, tick)
		elif minds.has(actor_id):
			minds[actor_id].think(self, actor, tick)
		elif brains.has(actor_id) and actor_id != gm_body:
			brains[actor_id].think(self, actor, tick)


func _death_save(actor: Actor) -> void:
	var face := Kindred.d20(self, actor, not Grimoire.on(self, actor.id, "beacon_of_hope").is_empty(), false)
	var bless := Powers.bless_die(self, actor)
	bless += Paladin.aura(self, actor) - Ailments.burden(actor) # it is a saving throw as well
	if Gear.has(actor, "periapt_closure"):
		face = maxi(face, 10)
	if face != 20:
		var last := Powers.rescue(self, actor, face, bless, 10)
		face = last["face"]
		bless += last["extra"]
	# A blessing adds to the save but turns neither a 1 nor a 20 into something else.
	var outcome := Rules.death_save(actor.tally, face if face == 1 or face == 20 else clampi(face + bless, 2, 19))
	actor.next_death_save = tick + C.DEATH_SAVE_TICKS
	emit("death_save", {"actor": actor.id, "face": face, "outcome": outcome, "successes": actor.tally["successes"], "failures": actor.tally["failures"]})
	match outcome:
		"revived":
			actor.hp = 1
			actor.dying = false
			actor.tally = {"successes": 0, "failures": 0}
		"stable":
			actor.dying = false
			actor.stable = true
			actor.tally = {"successes": 0, "failures": 0}
		"dead":
			_die(actor)


func _check_outcome() -> void:
	mission.check_outcome(self)
	if phase != "running":
		return
	if _yard_cleared():
		finish("victory")
		return
	var heroes := 0
	var hopeful := 0
	for actor: Actor in actors.values():
		if actor.is_hero():
			heroes += 1
			if actor.in_fight() or actor.dying or actor.gone() and not actor.dead:
				hopeful += 1
	if heroes > 0 and hopeful == 0:
		finish("defeat")


## The free fight is won. Every foe counts: those set up beforehand and those the master
## brought in later. Whatever is still falling comes down first.
func _yard_cleared() -> bool:
	return not mission.active() and settle_at == 0 and cargo not in ["falling", "released"] \
		and actors.values().all(func(actor: Actor) -> bool: return not actor.is_foe() or actor.dead or actor.captured)


## Exactly one result per run.
func finish(outcome: String) -> void:
	if phase == "ended":
		return
	phase = "ended"
	result = outcome
	hazards.clear()
	var down: Array = []
	for actor: Actor in _heroes():
		if not actor.in_fight():
			down.append(actor.stats["name"])
	emit("result", {"result": outcome, "mission": mission.active(), "seconds": tick / C.TPS, "down": down, "clues": mission.clues.duplicate()})


# --- views -------------------------------------------------------------------

## Control version a participant has to quote with every input.
func ctl_for(for_master: bool) -> int:
	return ctrl_ver * 1000 + guard_ver if for_master else ctrl_ver


## Everybody's body as it is now. The same for every viewer, so the server asks once a tick.
func bodies() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var ids := actors.keys()
	ids.sort()
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		var entry := actor.state()
		entry["ac"] = Powers.armor(self, actor)
		entry["blessed"] = Powers.blessed(self, actor)
		entry["aura"] = Paladin.aura(self, actor)
		entry["shone"] = Paladin.shone(self, actor)
		if actor.stats.has("gear"):
			entry["worn"] = actor.stats["gear"]["worn"]
		entry["marked"] = Ranger.hunters(self, actor)
		entry["cursed"] = Warlock.cursed_by(self, actor)
		var lender := Sorcerer.breath_of(self, actor)
		if lender != null:
			entry["breath"] = lender.conc["element"]
		list.append(entry)
	return list


## What the place offers to one hero: [situation, bonus, helper]. Worked out five times a
## second, and at once when the hero has just asked, fallen or got up.
func _offers(hero: Actor) -> Array:
	var key := [(tick + hero.id * 2) / 6, proposals.open_of(hero.id).is_empty(), hero.can_act(), phase, mission.stage]
	var kept: Array = _offered.get(hero.id, [null, []])
	if kept[0] != key:
		kept = [key, []]
		for id: String in Situations.options(self, hero):
			var friend := Situations.helper(self, hero, id)
			kept[1].append([id, Skills.bonus(hero.stats, Situations.S.ALL[id]["skill"]), friend.id if friend != null else 0])
		_offered[hero.id] = kept
	return kept[1]


func snapshot(for_master: bool, seat: int = -1, list: Array[Dictionary] = bodies()) -> Dictionary:
	var ids := actors.keys()
	ids.sort()
	var warnings: Array[Dictionary] = []
	for hazard: Dictionary in hazards:
		warnings.append({"id": hazard["id"], "kind": hazard["kind"], "from": hazard["from"], "dir": hazard["dir"],
			"length": hazard["length"], "width": hazard["width"], "until": hazard["until"], "rise": hazard.get("rise", 0.0),
			"locked": tick >= int(hazard.get("lock_at", 0))})
	for actor_id: int in ids:
		var caster: Actor = actors[actor_id]
		if caster.conc.get("kind", "") == "ice":
			var zone: Dictionary = caster.conc["zone"]
			warnings.append({"id": -actor_id, "kind": "ice", "from": zone["from"], "dir": zone["dir"], "length": zone["length"],
				"width": C.ICE_WIDTH, "until": caster.conc["until"], "rise": 0.0, "locked": true})
		elif caster.conc.get("kind", "") == "entangle":
			var zone: Dictionary = caster.conc["zone"]
			warnings.append({"id": -actor_id, "kind": "roots", "from": zone["at"] - zone["dir"] * C.ENTANGLE_SIZE / 2, "dir": zone["dir"], "length": C.ENTANGLE_SIZE,
				"width": C.ENTANGLE_SIZE, "until": caster.conc["until"], "rise": 0.0, "locked": true})
		elif caster.conc.get("kind", "") == "spikes":
			warnings.append({"id": -actor_id, "kind": "thorns", "from": caster.conc["zone"]["at"], "dir": Vector3.FORWARD, "length": C.SPIKE_RADIUS,
				"width": C.SPIKE_RADIUS, "until": caster.conc["until"], "rise": 0.0, "locked": true})
		elif caster.conc.get("kind", "") == "darkness":
			warnings.append({"id": -actor_id, "kind": "gloom", "from": caster.conc["zone"]["at"], "dir": Vector3.FORWARD, "length": C.GLOOM_RADIUS,
				"width": C.GLOOM_RADIUS, "until": caster.conc["until"], "rise": 0.0, "locked": true})
		elif caster.conc.get("kind", "") == "storm":
			warnings.append({"id": -actor_id, "kind": "cloud", "from": caster.conc["zone"]["at"], "dir": Vector3.FORWARD, "length": C.STORM_RADIUS,
				"width": C.STORM_RADIUS, "until": caster.conc["until"], "rise": 0.0, "locked": true})
	var snap := {
		"epoch": epoch, "ctl": ctl_for(for_master), "tick": tick, "phase": phase, "paused": paused, "result": result,
		"cargo": cargo, "cargo_hit_at": cargo_hit_at, "actors": list, "friendly": friendly_fire,
		"burning": burn_at > 0, "toys": toys, "bones": bones, "ground": Gear.ground(self),
		"charms": charms.map(func(charm: Dictionary) -> Array: return [charm["n"], charm["id"], charm["by"], charm["until"], charm["targets"], charm["at"], charm["dir"], charm["radius"], charm["pick"], charm["left"]]),
		"mission": {"scene": mission.scene, "stage": mission.stage, "time_left": mission.time_left(tick),
			"gate": mission.gate_open, "braces": mission.braces.duplicate(), "turned": mission.turned.keys(),
			"key": mission.lock_key, "clues": mission.journal(self, 0 if for_master else seat), "deeds": mission.seen_deeds(0 if for_master else seat), "phase2": mission.phase2, "checkpoint": not mission.checkpoint.is_empty(),
			"hazards": warnings},
	}
	if for_master: # secrets are filtered on the server, not hidden on the client
		var intents := {}
		var orders := {}
		for id: int in brains:
			intents[id] = brains[id].intent
			orders[id] = actors[id].order
		snap["gm"] = {"body": gm_body, "intents": intents, "orders": orders, "stance": mission.stance, "talk": mission.talk, "hands_off": hands_off,
			"tried": mission.tried.duplicate(true),
			"bags": _heroes().map(func(hero: Actor) -> Array: return [hero.id, Gear.bag(self, hero.id)])}
		snap["proposals"] = proposals.pending()
	elif seat > 0:
		var mine := proposals.latest_of(seat)
		if actors.has(seat):
			snap["can"] = _offers(actors[seat])
			snap["bag"] = Gear.bag(self, seat)
			if Grimoire.G.ROOM.has(actors[seat].kind):
				snap["book"] = {"studied": actors[seat].studied, "sealed": actors[seat].sealed, "calm": Grimoire.calm(self),
					"prayed": _heroes().filter(func(hero: Actor) -> bool: return hero.prayed).map(func(hero: Actor) -> int: return hero.id)}
			snap["tried"] = mission.tried.keys().filter(func(id: String) -> bool: return seat in mission.tried[id])
		if actors.has(seat) and actors[seat].sense_until > tick: # nobody else feels what a paladin feels
			snap["sensed"] = Paladin.sensed(self, actors[seat])
		if actors.has(seat) and actors[seat].tremor_until > tick:
			snap["felt"] = Kindred.felt(self, actors[seat])
		if not mine.is_empty():
			snap["mine"] = {"text": mine["text"], "state": "open" if mine["state"] == "rolled" else mine["state"]}
	return snap
