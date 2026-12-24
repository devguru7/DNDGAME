extends RefCounted
## Stage D: the four classes, reactions, falling, hiding, the master's improvisation and
## a mission that no single class is needed for.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Map := preload("res://core/map.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Powers := preload("res://sim/powers.gd")

const FREE := Vector3(0, 0, 6) # open deck in the courtyard, away from the crate

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	await _fighter()
	await _wizard()
	await _rogue()
	await _priest()
	await _leaving_reach()
	await _falling()
	await _hiding()
	await _master_tools()
	await _any_party()


## Heroes get seats 1, 2, 3… in the order given. Monsters stand still.
func _party(classes: Array, scene: String = "yard") -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	for i in classes.size():
		sim.add_hero(i + 1, classes[i])
	var map := sim.get_world_3d().navigation_map
	for i in 200:
		await t.physics_frame
		if not NavigationServer3D.map_get_path(map, C.SPAWN_GUARD, C.SPAWN_FIGHTER, true).is_empty():
			break
	sim.game_master("start", {"scene": scene})
	sim.brains.clear()
	sim.take_events()
	return sim


func _done(sim: Match) -> void:
	sim.get_parent().queue_free()


func _steps(sim: Match, count: int) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for i in count:
		sim.step()
		seen.append_array(sim.take_events())
	return seen


func _of(list: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return list.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _put(sim: Match, id: int, point: Vector3, towards: Variant = null) -> Actor:
	var actor: Actor = sim.actors[id]
	actor.position = Vector3(point.x, Map.height_at(point.x, point.z), point.z)
	if towards != null:
		actor.face_towards(towards)
	return actor


## Exactly these faces come next; leftovers of an earlier roll are dropped.
func _dice(sim: Match, faces: Array) -> void:
	sim.dice._queue.clear()
	sim.dice.script_faces(faces)


## Holds a direction, one input per tick, the way a held key arrives.
func _drive(sim: Match, id: int, move: Vector2, ticks: int, running: bool = false) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	for i in ticks:
		sim.set_input(id, move, atan2(-move.x, -move.y), running)
		seen.append_array(_steps(sim, 1))
	return seen


## A press of 1, 2 or 3.
func _skill(sim: Match, id: int, n: int, target: int = 0, aim: Vector3 = Vector3.ZERO, alt: bool = false) -> String:
	return sim.command(id, "skill", {"n": n, "alt": alt, "target": target, "aim": aim})


func _ready_again(actor: Actor) -> void:
	actor.attack_ready_at = 0
	actor.bonus_ready_at = 0
	actor.reaction_ready_at = 0
	actor.slot_lock_until = 0


func _strike(sim: Match, source: Actor, target: Actor) -> Dictionary:
	sim.take_events()
	sim.Blows.strike(sim, source, target, "Удар стража", 1, 8, 3, false)
	var events := sim.take_events()
	var data: Dictionary = _of(events, "attack")[0]["data"]
	data["reactions"] = _of(events, "reaction").size()
	return data


func _fighter() -> void:
	var sim: Match = await _party(["fighter", "wizard"])
	var fighter := _put(sim, 1, FREE)
	var guard: Actor = sim.actors[100]
	t.check(fighter.winds == 3 and fighter.surges == 1, "the fighter starts with three second winds and one surge")
	t.check(_skill(sim, 1, 2) != "", "second wind is not wasted on a whole fighter")
	fighter.hp = 20
	_dice(sim, [6])
	t.check(_skill(sim, 1, 2) == "" and fighter.hp == 31 and fighter.winds == 2, "second wind heals 1d10+5")
	t.check(_skill(sim, 1, 2) != "" and fighter.winds == 2, "the bonus action has to recover")
	t.check(fighter.disengage_until > sim.tick, "the step back provokes nobody")

	_put(sim, 100, FREE + Vector3(1.2, 0, 0))
	fighter.face_towards(guard.position)
	t.check(_skill(sim, 1, 3) == "" and fighter.surges == 0, "action surge")
	t.check(_skill(sim, 1, 3) != "", "only once")
	_dice(sim, [1])
	sim.command(1, "attack", {"target": 100})
	t.check(fighter.attack_ready_at == sim.tick + C.SURGE_INTERVAL, "the surge swing recovers quickly")
	t.check(sim.command(1, "attack", {"target": 100}) != "", "but swings never happen at once")

	# Protection: the ally beside the fighter makes the guard roll twice and keep the worse.
	var wizard := _put(sim, 2, FREE + Vector3(0, 0, 1.0))
	wizard.react = "off"
	_put(sim, 100, FREE + Vector3(0, 0, 2.2))
	_dice(sim, [18, 2])
	var blow := _strike(sim, guard, wizard)
	t.check(blow["dis"] and blow["face"] == 2 and not blow["hit"] and blow["reactions"] == 1, "the shield beside an ally: disadvantage")
	_dice(sim, [9, 4])
	blow = _strike(sim, guard, wizard)
	t.check(not blow["dis"] and blow["hit"], "the reaction is spent until it recovers")
	t.check(sim.command(1, "react", {"mode": "attack"}) == "" and sim.command(1, "react", {"mode": "save"}) != "", "only the class's own reaction settings")
	_done(sim)
	t.groups_done += 1


func _wizard() -> void:
	var sim: Match = await _party(["wizard", "fighter"])
	var wizard := _put(sim, 1, FREE)
	var fighter := _put(sim, 2, Vector3(-9, 0, -7))
	var guard: Actor = sim.actors[100]
	t.check(wizard.slots == [4, 3, 2], "4/3/2 spell slots")

	# Shield, "only if it saves": guard +5 against AC 13, then 18.
	_dice(sim, [10])
	var blow := _strike(sim, guard, wizard)
	t.check(not blow["hit"] and blow["ac"] == 18 and wizard.slots[0] == 3 and blow["reactions"] == 1, "Shield turns 15 aside")
	_dice(sim, [12, 1])
	blow = _strike(sim, guard, wizard)
	t.check(not blow["hit"] and wizard.slots[0] == 3, "and lasts without a second slot")
	wizard.shield_until = 0
	wizard.reaction_ready_at = 0
	_dice(sim, [15, 1])
	blow = _strike(sim, guard, wizard)
	t.check(blow["hit"] and wizard.slots[0] == 3, "a blow that Shield would not stop keeps the slot")
	sim.command(1, "react", {"mode": "first"})
	_dice(sim, [15, 1])
	blow = _strike(sim, guard, wizard)
	t.check(blow["hit"] and wizard.slots[0] == 2 and wizard.shield_until > sim.tick, "unless asked to use it on the first hit")

	wizard.hp = wizard.max_hp
	wizard.shield_until = 0
	_ready_again(wizard)
	# Fireball: one damage roll, separate saves; the ally in range is not spared.
	_put(sim, 100, Vector3(2, 0, 6))
	_put(sim, 2, Vector3(4, 0, 6))
	fighter.hp = 49
	_dice(sim, [3, 3, 3, 3, 3, 3, 3, 3, 20, 1, 20]) # the caster saves, the fighter fails, the guard saves
	t.check(_skill(sim, 1, 1, 0, Vector3(3, 0, 6)) == "" and wizard.slots[2] == 1, "Fireball costs a third circle slot")
	t.check(fighter.hp == 49 - 24 and guard.hp == 44 - 12, "one roll of 8d6, half on a save: %d %d" % [fighter.hp, guard.hp])
	t.check(_skill(sim, 1, 2, 0, FREE + Vector3(-3, 0, 0)) != "", "no second slot right away")
	_steps(sim, C.SLOT_LOCK_TICKS)
	sim.friendly_fire = false
	_dice(sim, [1, 1, 1, 1, 1, 1, 1, 1, 20, 20])
	t.check(_skill(sim, 1, 1, 0, Vector3(3, 0, 6)) == "" and fighter.hp == 25, "friendly fire can be switched off before a fight")
	_ready_again(wizard)
	t.check(_skill(sim, 1, 1, 0, Vector3(3, 0, 6)) != "", "no third circle slot left")

	# Misty Step.
	_put(sim, 1, FREE)
	t.check(_skill(sim, 1, 2, 0, Vector3(-10.5, 0, 6)) != "", "Misty Step reaches 9 m only")
	t.check(_skill(sim, 1, 2, 0, FREE + Vector3(-5, 0, 0)) == "" and wizard.position.distance_to(FREE + Vector3(-5, 0, 0)) < 0.6 and wizard.slots[1] == 2, "Misty Step")
	_ready_again(wizard)
	_put(sim, 1, Vector3(-4, 0, 6))
	var into_wall := _skill(sim, 1, 2, 0, Vector3(-4, 0, 9.4))
	t.check(into_wall != "" or Map.walkable(wizard.position.x, wizard.position.z), "never inside a wall")

	# Ice strip: half speed inside, and concentration.
	_ready_again(wizard)
	_put(sim, 1, Vector3(-6, 0, 6), Vector3(6, 0, 6))
	_put(sim, 2, Vector3(-3, 0, 6))
	t.check(_skill(sim, 1, 3) == "" and wizard.conc.get("kind", "") == "ice", "ice strip")
	t.check(sim.snapshot(false, 2)["mission"]["hazards"].any(func(h: Dictionary) -> bool: return h["kind"] == "ice"), "everyone sees the ice")
	sim.set_input(2, Vector2(1, 0), -PI / 2, false)
	var from := fighter.position.x
	_steps(sim, 6)
	t.check(absf((fighter.position.x - from) - C.WALK_SPEED * 0.5 * 6 / C.TPS) < 0.05, "half speed on ice: %.2f m" % (fighter.position.x - from))
	sim.set_input(2, Vector2.ZERO, 0.0, false)
	sim.take_events()
	wizard.hp = wizard.max_hp
	_dice(sim, [1])
	sim.hurt(wizard, 25, false)
	var lost: Array = _of(sim.take_events(), "concentration")
	t.check(lost.size() == 1 and lost[0]["data"]["dc"] == 12 and wizard.conc.is_empty(), "25 damage: Constitution DC 12 or the spell ends")

	# Fire catches the rope.
	wizard.hp = wizard.max_hp
	_ready_again(wizard)
	wizard.slots = [4, 3, 2]
	sim.friendly_fire = true
	_put(sim, 1, Vector3(1.5, 0, 6))
	_put(sim, 2, Vector3(-9, 0, -7))
	_dice(sim, [1, 1, 1, 1, 1, 1, 1, 1, 20, 4])
	t.check(_skill(sim, 1, 1, 0, C.ROPE_POINT) == "", "Fireball at the winch")
	var events := sim.take_events()
	t.check(_of(events, "burning").size() == 1, "the rope catches fire")
	events = _steps(sim, C.BURN_TICKS * 2) # 1d4 now and every 6 s: at most two burns for 2 HP
	t.check(_of(events, "rope_cut").size() == 1 and sim.cargo != "intact", "and burns through")
	_done(sim)
	t.groups_done += 1


func _rogue() -> void:
	var sim: Match = await _party(["rogue", "fighter"])
	var rogue := _put(sim, 1, FREE)
	var fighter := _put(sim, 2, Vector3(-9, 0, -7))
	var guard: Actor = sim.actors[100]
	_put(sim, 100, FREE + Vector3(6, 0, 0))
	rogue.face_towards(guard.position)

	_dice(sim, [15, 4])
	t.check(sim.command(1, "attack", {"target": 100}) == "" and rogue.arrows == 99 and guard.hp == 44 - 8, "short bow 1d6+4: %d" % guard.hp)
	_ready_again(rogue)
	_put(sim, 2, guard.position + Vector3(0, 0, 1.2))
	_dice(sim, [15, 1, 4, 2, 2, 2]) # the mark from the first shot: advantage
	sim.command(1, "attack", {"target": 100})
	t.check(guard.hp == 36 - 14, "an ally beside the target: sneak attack +3d6: %d" % guard.hp)
	t.check(rogue.vex_target == 100, "a hit marks the target")
	_ready_again(rogue)
	_dice(sim, [2, 15, 1])
	sim.command(1, "attack", {"target": 100})
	t.check(guard.hp == 22 - 5, "the mark gives advantage, sneak attack waits its 6 s: %d" % guard.hp)
	rogue.arrows = 0
	_ready_again(rogue)
	t.check(sim.command(1, "attack", {"target": 100}) != "", "no arrows, no shot")
	rogue.arrows = 100
	t.check(sim.command(1, "attack", {"rope": true}) != "" and rogue.arrows == 100, "an arrow does not cut a rope")

	t.check(_skill(sim, 1, 1) == "" and rogue.weapon == "sword", "swap to the short sword")
	t.check(sim.command(1, "attack", {"target": 100}) != "", "the swap takes a moment")
	_ready_again(rogue)

	# Disengage and Dash.
	t.check(_skill(sim, 1, 2) == "" and rogue.disengage_until > sim.tick, "disengage")
	t.check(_skill(sim, 1, 2, 0, Vector3.ZERO, true) != "", "one bonus action at a time")
	_ready_again(rogue)
	t.check(_skill(sim, 1, 2, 0, Vector3.ZERO, true) == "" and rogue.dash_until > sim.tick, "dash")
	_put(sim, 1, Vector3(-8, 0, 6))
	sim.set_input(1, Vector2(1, 0), -PI / 2, true)
	var from := rogue.position.x
	_steps(sim, 6)
	t.check(absf((rogue.position.x - from) - C.WALK_SPEED * 2.0 * 6 / C.TPS) < 0.05, "dash doubles the walk and does not add to running: %.2f" % (rogue.position.x - from))
	sim.set_input(1, Vector2.ZERO, 0.0, false)
	rogue.dash_until = 0

	# Uncanny Dodge halves one blow.
	rogue.react = "dodge"
	_put(sim, 1, FREE)
	_put(sim, 2, Vector3(-9, 0, -7))
	_put(sim, 100, FREE + Vector3(1.2, 0, 0))
	_dice(sim, [15, 8])
	var blow := _strike(sim, guard, rogue)
	t.check(blow["dodged"] and blow["damage"] == 5 and rogue.hp == 38 - 5, "uncanny dodge: %d" % rogue.hp)
	_dice(sim, [15, 8])
	blow = _strike(sim, guard, rogue)
	t.check(not blow.has("dodged") and blow["damage"] == 11, "the reaction is spent")
	_done(sim)
	t.groups_done += 1


func _priest() -> void:
	var sim: Match = await _party(["priest", "fighter", "priest"])
	var priest := _put(sim, 1, FREE)
	var fighter := _put(sim, 2, FREE + Vector3(0, 0, -2))
	var second := _put(sim, 3, FREE + Vector3(-2, 0, 0))
	var guard: Actor = sim.actors[100]
	_put(sim, 100, FREE + Vector3(5, 0, 0))

	_dice(sim, [2, 5, 6])
	t.check(sim.command(1, "attack", {"target": 100}) == "" and guard.hp == 33, "Sacred Flame: a failed Dexterity save takes 2d8: %d" % guard.hp)
	_ready_again(priest)
	_dice(sim, [14])
	sim.command(1, "attack", {"target": 100})
	t.check(guard.hp == 33, "a successful save takes nothing")
	_ready_again(priest)
	t.check(sim.command(1, "attack", {"target": 0}) != "", "Sacred Flame needs a creature")

	sim.hurt(fighter, 60, false)
	t.check(fighter.dying and fighter.hp == 0, "the fighter is down")
	_dice(sim, [2, 3])
	t.check(_skill(sim, 1, 1, 2) == "" and fighter.hp == 9 and not fighter.dying and fighter.prone and priest.slots[0] == 3, "Healing Word brings an ally back: %d" % fighter.hp)
	_ready_again(priest)
	_dice(sim, [1, 1, 1, 1, 1, 1])
	t.check(_skill(sim, 1, 1, 2, Vector3.ZERO, true) == "" and priest.slots[2] == 1 and fighter.hp == 9 + 10, "a higher circle heals more: 6d4+4")

	_ready_again(priest)
	sim.take_events()
	t.check(_skill(sim, 1, 2, 2) == "" and priest.conc["kind"] == "bless" and priest.conc["targets"] == [2, 1, 3], "Bless takes three: %s" % [priest.conc.get("targets")])
	_ready_again(second)
	_skill(sim, 3, 2, 2)
	_put(sim, 100, fighter.position + Vector3(1.2, 0, 0))
	fighter.prone = false
	_dice(sim, [9, 3, 4])
	var blow := _strike(sim, fighter, guard)
	t.check(blow["bless"] == 3 and blow["bonus"] == 10, "two blessings still add one d4: %s" % blow["bonus"])

	# A new concentration spell ends the old one for the whole group.
	_ready_again(second)
	Powers.end_concentration(sim, second, "test")
	_ready_again(priest)
	t.check(_skill(sim, 1, 3, 2) == "" and priest.conc["kind"] == "faith" and not Powers.blessed(sim, second), "Shield of Faith replaces Bless")
	t.check(Powers.armor(sim, fighter) == 20, "+2 AC")
	_dice(sim, [2])
	sim.hurt(priest, 30, false)
	t.check(priest.conc.is_empty() and Powers.armor(sim, fighter) == 18, "a failed Constitution save ends it")
	t.check(sim.command(1, "drop", {}) != "", "nothing left to drop")

	# The mace is drawn with R and put away to cast.
	t.check(sim.command(1, "react", {"mode": "on"}) == "" and priest.react == "on", "mace in hand")
	_ready_again(priest)
	_put(sim, 100, priest.position + Vector3(5, 0, 0))
	_dice(sim, [20])
	sim.command(1, "attack", {"target": 100})
	t.check(priest.react == "off" and priest.attack_ready_at == sim.tick + C.PRIEST_INTERVAL + C.SWAP_TICKS, "casting stows the mace")

	# First aid by anyone beside a dying companion.
	sim.hurt(second, 50, false)
	_put(sim, 2, second.position + Vector3(1.0, 0, 0))
	fighter.attack_ready_at = 0
	_dice(sim, [12])
	t.check(sim.command(2, "use", {}) == "" and second.stable and not second.dying and second.hp == 0, "first aid stabilises: Medicine DC 10")
	_done(sim)
	t.groups_done += 1


func _leaving_reach() -> void:
	var sim: Match = await _party(["rogue", "fighter"])
	var rogue := _put(sim, 1, FREE)
	_put(sim, 2, Vector3(-9, 0, -7))
	var guard: Actor = sim.actors[100]
	_put(sim, 100, FREE + Vector3(1.2, 0, 0))
	guard.face_towards(rogue.position)
	rogue.react = "off"
	_dice(sim, [2])
	var events := _drive(sim, 1, Vector2(-1, 0), 8)
	t.check(_of(events, "reaction").size() == 1 and _of(events, "attack").size() == 1, "walking away draws one strike")
	t.check(rogue.position.x < FREE.x - 0.7, "a miss does not stop the runner")

	_put(sim, 1, FREE)
	guard.reaction_ready_at = 0
	rogue.disengage_until = sim.tick + 90
	t.check(_of(_drive(sim, 1, Vector2(-1, 0), 8), "attack").is_empty(), "disengaging draws none")
	rogue.disengage_until = 0

	_put(sim, 1, FREE)
	sim.set_input(1, Vector2.ZERO, PI / 2, false)
	sim._push(rogue, Vector3(-2, 0, 0))
	t.check(_of(_steps(sim, 2), "attack").is_empty(), "neither does being thrown back")

	# A strike that drops the runner stops them where they were.
	_put(sim, 1, FREE)
	rogue.hp = 3
	_dice(sim, [19, 8])
	_drive(sim, 1, Vector2(-1, 0), 8)
	t.check(rogue.hp == 0 and rogue.flat_distance(guard.position) <= C.REACH + C.ACTOR_RADIUS + 0.01, "a dropped hero never leaves the reach")

	# Heroes strike back the same way.
	var fighter := _put(sim, 2, FREE)
	_put(sim, 1, Vector3(-9, 0, -7))
	_put(sim, 100, FREE + Vector3(1.2, 0, 0))
	guard.reaction_ready_at = sim.tick + 1000
	_dice(sim, [2])
	sim.set_input(2, Vector2.ZERO, 0.0, false)
	guard.wish = Vector3(1, 0, 0)
	sim.take_events()
	sim.gm_body = 100
	sim.set_input(100, Vector2(1, 0), -PI / 2, false)
	var strikes := _of(_steps(sim, 8), "attack")
	t.check(strikes.size() == 1 and strikes[0]["data"]["actor"] == 2, "the fighter strikes a monster that walks away")

	# The rogue's blade: sneak attack on someone else's move, out of its own 6 s, and one
	# reaction for dodging and striking alike.
	var blade := _put(sim, 1, FREE)
	blade.hp = 38
	blade.dying = false
	blade.prone = false
	blade.react = "all"
	blade.weapon = "sword"
	blade.sneak_ready_at = sim.tick + 1000
	fighter.react = "off"
	sim.gm_body = 100
	for spent: bool in [true, false]:
		_put(sim, 2, FREE + Vector3(2.4, 0, 1.0))
		_put(sim, 100, FREE + Vector3(1.2, 0, 0))
		blade.reaction_ready_at = sim.tick + 1000 if spent else 0
		_dice(sim, [15, 3, 2, 2, 2])
		sim.take_events()
		sim.set_input(100, Vector2(1, 0), -PI / 2, false)
		var seen := _of(_steps(sim, 8), "attack")
		if spent:
			t.check(seen.is_empty(), "a spent reaction strikes nobody")
		else:
			t.check(seen.size() == 1 and seen[0]["data"].has("sneak") and seen[0]["data"]["damage"] == 13, "the rogue's strike after a leaver is a sneak attack: %s" % [seen])
	_done(sim)

	# The short bow: full accuracy up to 24 m, disadvantage up to 96 m, nothing beyond.
	sim = await _party(["rogue"])
	var archer: Actor = sim.actors[1]
	var mark: Actor = sim.actors[100]
	archer.position = Vector3(0, 40, 0) # above every wall
	for distance: float in [23.0, 25.0]:
		mark.position = archer.position + Vector3(distance, 0, 0)
		mark.hp = 44
		archer.vex_target = 0
		_ready_again(archer)
		_dice(sim, [18, 2, 4] if distance > Arms.ALL["shortbow"]["near"] else [18, 4])
		t.check(sim.command(1, "attack", {"target": 100}) == "", "a shot at %.0f m" % distance)
		t.check(mark.hp == (44 if distance > Arms.ALL["shortbow"]["near"] else 36), "disadvantage beyond 24 m only: %.0f m left %d HP" % [distance, mark.hp])
	mark.position = archer.position + Vector3(97, 0, 0)
	_ready_again(archer)
	var arrows := archer.arrows
	t.check(sim.command(1, "attack", {"target": 100}) != "" and archer.arrows == arrows, "no shot beyond 96 m")
	_done(sim)
	t.groups_done += 1


func _falling() -> void:
	var sim: Match = await _party(["fighter", "wizard"], "mission")
	sim.mission.stage = "gallery"
	var fighter := _put(sim, 1, Map.ring_point(127.0))
	_put(sim, 2, Map.ring_point(200.0))
	var outward := Vector2(cos(deg_to_rad(127.0)), sin(deg_to_rad(127.0)))
	_dice(sim, [4])
	var events: Array[Dictionary] = []
	for i in 60:
		events.append_array(_drive(sim, 1, outward, 1))
		if fighter.falling_until > 0:
			break
	t.check(_of(events, "fall").size() == 1 and fighter.falling_until > 0 and not fighter.can_act(), "over the broken edge")
	t.check(sim.phase == "running", "a falling hero is not a defeat")
	sim.set_input(1, Vector2.ZERO, 0.0, false)
	events = _steps(sim, C.FALL_TICKS)
	t.check(_of(events, "recover").size() == 1 and fighter.falling_until == 0 and fighter.hp == 49 - 4, "back after 3 s with 1d6 damage: %d" % fighter.hp)
	t.check(fighter.position.distance_to(Map.ring_point(180.0)) < 2.0 and fighter.prone, "at the top of the stairs, on the ground")

	# The rail holds everywhere else.
	fighter.prone = false
	_put(sim, 1, Map.ring_point(160.0))
	_drive(sim, 1, Vector2(cos(deg_to_rad(160.0)), sin(deg_to_rad(160.0))), 45, true)
	t.check(fighter.falling_until == 0 and Map.walkable(fighter.position.x, fighter.position.z), "the whole rail holds")
	# Every broken section drops, the one above the ramp side too, and nobody can stand
	# on air just past the edge.
	for segment: int in Map.RAIL_GAPS:
		var degrees := (segment + 0.5) * 7.5
		fighter.falling_until = 0
		fighter.prone = false
		fighter.collision_layer = C.LAYER_ACTOR
		_put(sim, 1, Map.ring_point(degrees, 12.6))
		sim._push(fighter, Vector3(cos(deg_to_rad(degrees)), 0, sin(deg_to_rad(degrees))) * 0.6)
		t.check(fighter.falling_until > 0, "the gap at %.0f degrees drops" % degrees)
	fighter.falling_until = 0
	fighter.prone = false
	fighter.collision_layer = C.LAYER_ACTOR
	# A push through a gap falls too.
	_put(sim, 1, Map.ring_point(127.0, 12.0))
	sim._push(fighter, Vector3(cos(deg_to_rad(127.0)), 0, sin(deg_to_rad(127.0))) * C.WAVE_PUSH)
	t.check(fighter.falling_until > 0, "a wave can push a hero off")
	_done(sim)
	t.groups_done += 1


func _hiding() -> void:
	var sim: Match = await _party(["rogue", "fighter"])
	var rogue := _put(sim, 1, FREE)
	_put(sim, 2, Vector3(-9, 0, -7))
	var guard: Actor = sim.actors[100]
	_put(sim, 100, Vector3(8, 0, 6))
	t.check(_skill(sim, 1, 3) != "" and rogue.hidden == 0, "no hiding in plain sight")
	_put(sim, 1, Vector3(-20, 0, 0)) # behind the courtyard wall, on the pier
	_put(sim, 100, Vector3(-9, 0, 6))
	t.check(Powers.seen_by_foe(sim, rogue) == false, "the wall covers the rogue")
	_dice(sim, [4])
	t.check(_skill(sim, 1, 3) == "" and rogue.hidden == 0, "Stealth 14 fails DC 15")
	rogue.bonus_ready_at = 0
	_dice(sim, [9])
	t.check(_skill(sim, 1, 3) == "" and rogue.hidden == 19, "Stealth 19 is remembered")

	var brain: RefCounted = (load("res://sim/brain.gd") as Script).new()
	_put(sim, 1, FREE)
	brain.choose_target(sim, guard, sim.tick)
	_put(sim, 100, FREE + Vector3(6, 0, 0))
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id != 1, "a hidden rogue is not picked as a target")
	brain.notice(sim, guard, sim.tick)
	t.check(rogue.hidden == 19, "passive Perception 13 does not see Stealth 19")
	brain.search_until = sim.tick + 90
	_dice(sim, [15])
	brain.notice(sim, guard, sim.tick)
	t.check(rogue.hidden == 19, "a search of 18 misses 19")
	_dice(sim, [20])
	brain.notice(sim, guard, sim.tick)
	t.check(rogue.hidden == 19 and sim.dice.queued() == 1, "one roll per search")
	rogue.hide_serial += 1
	_dice(sim, [16])
	brain.notice(sim, guard, sim.tick)
	t.check(rogue.hidden == 0, "a search of 19 finds")

	rogue.hidden = 19
	_put(sim, 100, FREE + Vector3(1.5, 0, 0))
	brain.notice(sim, guard, sim.tick)
	t.check(rogue.hidden == 0, "nobody hides an arm's length away in the open")

	rogue.hidden = 19
	sim.set_input(1, Vector2(-1, 0), PI / 2, true)
	_steps(sim, 2)
	t.check(rogue.hidden == 0, "running is heard")
	sim.set_input(1, Vector2.ZERO, 0.0, false)

	rogue.hidden = 19
	_put(sim, 1, FREE)
	_put(sim, 100, FREE + Vector3(6, 0, 0))
	sim.take_events()
	_dice(sim, [3, 15, 4, 2, 2, 2])
	sim.command(1, "attack", {"target": 100})
	var shot: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
	t.check(shot["adv"] and shot.has("sneak") and rogue.hidden == 0, "the first shot from hiding has advantage and gives it away")
	_done(sim)
	t.groups_done += 1


func _master_tools() -> void:
	var sim: Match = await _party(["fighter", "wizard"], "mission")
	var fighter := _put(sim, 1, FREE)
	_put(sim, 2, FREE + Vector3(-2, 0, 0))
	var guard: Actor = sim.actors[100]

	# Heroic inspiration: the failed d20 is rolled again and the second face stays.
	t.check(sim.game_master("inspire", {"seat": 1}) == "" and fighter.inspiration, "inspiration")
	t.check(sim.game_master("inspire", {"seat": 1}) != "", "no second one")
	_put(sim, 100, FREE + Vector3(1.2, 0, 0))
	_dice(sim, [2, 17, 5])
	var blow := _strike(sim, fighter, guard)
	t.check(blow["face"] == 17 and blow["hit"] and not fighter.inspiration, "a miss is rerolled")
	sim.game_master("inspire", {"seat": 1})
	sim.command(1, "insp", {"value": false})
	_dice(sim, [2])
	blow = _strike(sim, fighter, guard)
	t.check(not blow["hit"] and fighter.inspiration, "a hero may keep it for later")

	# A roll the master asks for.
	t.check(sim.game_master("roll", {"seat": 2}) == "", "the master asks for a check")
	var card: Dictionary = sim.proposals.pending()[0]
	_dice(sim, [10])
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "arcana", "dc": 15, "mode": 0, "win": "hint", "lose": "slow_hero", "note": "Линза поёт на ветру"}) == "", "the card is rolled")
	t.check(sim.game_master("apply", {"pid": card["id"]}) == "", "and applied")
	_steps(sim, 1)
	t.check(sim.mission.clues.has("Линза поёт на ветру"), "the hint goes to the journal")

	sim.game_master("roll", {"seat": 2})
	card = sim.proposals.pending()[0]
	t.check(sim.game_master("allow", {"pid": card["id"], "win": "open_door", "note": ""}) == "", "open a passage")
	_steps(sim, 1)
	t.check(sim.mission.gate_open, "the wicket is open")

	# Health by hand, only with a reason.
	t.check(sim.game_master("adjust", {"id": 1, "delta": -5, "reason": "  "}) != "" and fighter.hp == 49, "no edit without a reason")
	t.check(sim.game_master("adjust", {"id": 1, "delta": -5, "reason": "ушиб"}) == "" and fighter.hp == 44, "edit")
	t.check(sim.game_master("adjust", {"id": 1, "delta": 5, "reason": "ошибка"}) == "" and fighter.hp == 49, "and take back")

	# Reinforcements, up to eight monsters.
	for place in 6:
		sim.game_master("spawn", {"what": "guard", "place": place})
	var active := sim.actors.values().filter(func(actor: Actor) -> bool: return not actor.is_hero())
	t.check(active.size() == 8, "up to eight monsters: %d" % active.size())
	t.check(sim.game_master("spawn", {"what": "guard", "place": 6}) != "", "a ninth is refused")
	t.check(sim.game_master("spawn", {"what": "keeper", "place": 0}) != "", "only ordinary fighters")
	t.check(sim.game_master("order", {"id": 100, "order": "retreat"}) == "" and guard.order == "retreat", "order to fall back")
	t.check(sim.game_master("order", {"id": 100, "order": "guard"}) == "" and guard.order == "guard", "order to hold a point")
	t.check(sim.game_master("friendly", {"value": false}) != "", "friendly fire is settled before the fight")

	# The checkpoint keeps what the heroes have spent.
	fighter.winds = 1
	sim.game_master("countdown", {})
	fighter.winds = 0
	sim.game_master("checkpoint", {})
	t.check(sim.actors[1].winds == 1 and sim.actors.values().any(func(actor: Actor) -> bool: return actor.id >= sim.SPAWNED_ID), "the checkpoint keeps resources and reinforcements")
	_done(sim)
	t.groups_done += 1


## Any three classes can finish the mission: locks open for everybody.
func _any_party() -> void:
	var all := C.HEROES.keys()
	for missing: String in all:
		var classes := all.filter(func(kind: String) -> bool: return kind != missing)
		var sim: Match = await _party(classes, "mission")
		sim.game_master("countdown", {})
		sim.brains.clear()
		var place := 1
		for mirror: String in ["mirror_south", "mirror_north"]:
			sim.brains.clear() # the reinforcement of the second phase stands still too
			var handle: Vector3 = Map.MIRRORS[mirror]["handle"]
			var hero := _put(sim, place, handle + Vector3(0, 0, -1.0 if handle.z > 0 else 1.0), handle)
			_dice(sim, [20])
			t.check(sim.command(place, "use", {}) == "", "without a %s the %s picks a lock" % [missing, hero.kind])
			_steps(sim, C.LOCK_TICKS + 1)
			sim.command(place, "use", {})
			_steps(sim, C.TURN_TICKS + 1)
			place += 1
		t.check(sim.result == "mirrors", "the ship is saved without a %s: %s" % [missing, sim.result])
		_done(sim)
	var five: Match = await _party(["rogue", "rogue", "rogue", "rogue", "rogue"])
	t.check(five.actors.size() == 6, "every seat may take the same class")
	_done(five)
	t.groups_done += 1
