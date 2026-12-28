extends SceneTree
## Whole missions played by simple bots against living enemies, from the room to the end.
## godot --headless --path game --script res://tests/sessions.gd -- party=fighter,wizard goal=keeper seed=3
## The bots walk, strike, heal, pick locks and turn mirrors, but never dodge a warning:
## the outcome says that the mission can be finished, not that it is balanced.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Match := preload("res://sim/match.gd")
const Tempo := preload("res://sim/tempo.gd")
const Actor := preload("res://sim/actor.gd")
const Kin := preload("res://core/kin.gd")
const Conditions := preload("res://core/conditions.gd")
const Situations := preload("res://sim/situations.gd")
const Gear := preload("res://sim/gear.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Pets := preload("res://sim/pets.gd")
const Following := preload("res://core/pets.gd")
const Quiver := preload("res://sim/quiver.gd")
const Charms := preload("res://sim/grimoire.gd")
const Items := preload("res://core/items.gd")
const Finale := preload("res://core/finale.gd")
const Stocks := preload("res://core/stocks.gd")
const Hands := preload("res://tests/hands.gd")

const REACH := {"fighter": 1.5, "barbarian": 1.5, "monk": 1.5, "rogue": 14.0, "wizard": 14.0, "priest": 13.0, "bard": 13.0, "druid": 13.0, "paladin": 1.5, "ranger": 16.0, "sorcerer": 14.0, "warlock": 16.0}
const HEALS := {"priest": 1, "bard": 4, "druid": 4, "paladin": 2, "ranger": 4} # the key of the healing word or touch; the ranger holds Shift
const FASTER := 20
const LIMIT := 30 * 60 * 9 # nine minutes of play

var sim: Match
var options := {"party": "fighter,wizard", "seed": "1", "goal": "mirrors", "kin": "", "curious": "", "loot": "", "book": "", "odds": "party", "combat": "new", "level": "sure", "way": "hands", "from": ""} # from=finale: the yard is already won and everybody is rested # goal: or keeper, alive, wait; kin: "any" or a list like elf-wood,dwarf; curious=1: they look into the situations on the way; loot=1: they gather things and use them; book=1: they prepare spells at random and cast them all; odds=before: the finale with its old numbers
var failures := 0
var checks := 0
var paths: Dictionary = {}
var stuck: Dictionary = {}
var outside := 0
var fastest := 0.0 # m/s above the hero's own running speed, walking heroes
var marks: Dictionary = {} # stage -> tick it began
var seen: Dictionary = {}
var given: Dictionary = {} # gift of a species -> times
var kins := PackedStringArray()
var read: Dictionary = {} # spell of the grimoire -> times
var asked: Dictionary = {} # "hero situation" -> true
var visits: Dictionary = {} # hero id -> places still to see at this stage
var toured := ""
var deeds: Dictionary = {} # situation -> [successes, failures]
var dice := RandomNumberGenerator.new()
var hands: Hands
var swings := [0, 0, 0] # of the heroes, those that met, the sum of their shares
var dealt := 0 # and of the heroes'
var taken := 0 # damage of the foes' blows
var fewest: Dictionary = {} # archer -> how few arrows there were, in the new way


func _initialize() -> void:
	_run()


func _check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", text)


func _run() -> void:
	
	for argument in OS.get_cmdline_user_args():
		options[argument.get_slice("=", 0)] = argument.get_slice("=", 1)
	Finale.used = options["odds"]
	await process_frame
	Engine.physics_ticks_per_second = C.TPS * FASTER # with the time scale a step still lasts 1/30 s
	Engine.time_scale = FASTER
	Engine.max_physics_steps_per_frame = 64
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(world)
	sim = Match.new()
	world.add_child(sim)
	dice.seed = int(options["seed"])
	hands = Hands.new(options["level"], int(options["seed"]))
	sim.dice._rng.seed = int(options["seed"])
	var party: PackedStringArray = (options["party"] as String).split(",")
	for i in party.size():
		kins.append(_origin(i))
		sim.add_hero(i + 1, party[i], "Герой %d" % (i + 1), "", kins[i])
	for i in 200:
		await physics_frame
		if not _route(C.SPAWN_GUARD, C.SPAWN_FIGHTER).is_empty():
			break
	_check(sim.game_master("combat", {"value": options["combat"]}) == "", "the way of fighting")
	for hero: Actor in _heroes():
		sim.command(hero.id, "ways", {"sort": "all", "way": options["way"]})
		sim.command(hero.id, "ways", {"sort": "check", "way": "dice"}) # nobody is there to play
	_check(sim.game_master("start", {"scene": "mission"}) == "", "the mission starts from the room")
	if options["from"] == "finale":
		for body: Actor in sim.actors.values():
			if body.is_foe():
				body.set_dead()
			elif body.is_hero():
				body.position = Map.ring_point(145.0 + body.id * 12.0, 9.8)
		sim.mission.stage = "gallery"
	if options["goal"] == "alive":
		for hero: Actor in _heroes():
			hero.mercy = true
	if options["book"] != "":
		for hero: Actor in _heroes():
			var list: Array = []
			var able := Grimoire.list_of(hero.kind)
			for i in able.size() * 3:
				var id: String = able[dice.randi() % able.size()] if not able.is_empty() else ""
				if id != "" and id not in list and Grimoire.refusal(hero.kind, list, id) == "":
					list.append(id)
			if not able.is_empty():
				_check(sim.command(hero.id, "study", {"list": list}) == "" and hero.studied.size() == list.size(), "%s prepares %s" % [hero.kind, list])
	# The master takes the guard for five seconds in the middle of the fight.
	var lent := 0
	var tick := 0
	while sim.phase == "running" and tick < LIMIT:
		tick += 1
		await physics_frame # bodies learn where the others moved only here
		var guard: Actor = sim.actors.get(100)
		if lent == 0 and sim.mission.stage == "yard" and guard != null and guard.can_act() and guard.hp < guard.max_hp:
			var before := [guard.hp, guard.position, guard.attack_ready_at]
			_check(sim.game_master("take", {"id": 100}) == "" and [guard.hp, guard.position, guard.attack_ready_at] == before, "taking the guard resets nothing")
			lent = tick
		elif lent > 0 and tick == lent + 150:
			sim.game_master("release", {})
			_check(sim.gm_body == 0, "the guard goes back to the AI")
		if sim.mission.stage in ["yard", "gallery"] and not _standing().is_empty() and _standing().all(func(hero: Actor) -> bool: return hero.position.y > 3.8):
			_check(sim.game_master("countdown", {}) == "", "the master starts the countdown")
		var was := {}
		var was_flying := {}
		for hero: Actor in _heroes():
			was[hero.id] = hero.position
			if hero.flying:
				was_flying[hero.id] = true
			if sim.combat == Combat.NEW and hero.can_act():
				hands.guard(sim, hero)
			_play(hero)
			if sim.combat == Combat.NEW and Quiver.archer(hero.kind):
				fewest[hero.id] = mini(fewest.get(hero.id, hero.arrows), hero.arrows)
		sim.step()
		if not marks.has(sim.mission.stage):
			marks[sim.mission.stage] = tick
		var thrown := false
		var names: Array = []
		for event: Dictionary in sim.take_events():
			seen[event["kind"]] = seen.get(event["kind"], 0) + 1
			names.append(event["kind"])
			_count(event)
			if event["kind"] == "deed":
				deeds.get_or_add(event["data"]["id"], [0, 0])[0 if event["data"]["success"] else 1] += 1
			thrown = thrown or event["kind"] in ["wave", "hauled", "fall", "recover", "misty", "deed", "grim_touch", "wild_shape", "saddle", "pet_gift"] or event["kind"] == "grimoire" and event["data"]["spell"] == "thunderwave" # hauled: by the harpoon; grim_touch: thrown by a gust; wild_shape: a larger body steps off the wall; recover: back up the stairs after a fall; misty: a leap through the air; saddle: onto the horse where it stands
		for hero: Actor in _heroes():
			if was.has(hero.id) and hero.can_act() and not thrown and hero.dodge_until < sim.tick - 1: # a roll is a leap
				var step := hero.flat_distance(was[hero.id])
				var run := Hand.RUN if sim.combat == Combat.NEW else C.RUN_SPEED / C.WALK_SPEED
				var pace := (1.5 if hero.dash_short else 2.0) if hero.dash_until >= sim.tick else run # a dash doubles the walk, that of a bonus action in the new way is shorter
				var longer := C.WALK_SPEED * Conditions.SLOWER * 2.0 if hero.stride_until >= sim.tick else 0.0 # Longstrider
				if hero.flying or was_flying.has(hero.id) or hero.haste_until >= sim.tick or hero.heels_until >= sim.tick: # Fly and Haste double it too, once
					pace *= 2.0
				if hero.mount != 0: # a gallop is twice a man's run
					pace = maxf(run * 2.0, pace)
				var above := step * 30.0 - (hero.base_speed + longer) * pace
				if above > 0.35 and fastest < 0.35:
					print("  9 jump of ", step, " m by ", hero.id, " ", hero.kind, " at tick ", tick, " ", sim.mission.stage, " from ", was[hero.id], " to ", hero.position, " · ", names)
				fastest = maxf(fastest, above)
		for body: Actor in sim.actors.values():
			if not Map.walkable(body.position.x, body.position.z) and body.falling_until == 0:
				outside += 1
	var up := _standing().size()
	_check(sim.phase == "ended" and sim.result != "", "the mission ends by itself, stage %s" % sim.mission.stage)
	_check(seen.get("result", 0) == 1, "exactly one result: %d" % seen.get("result", 0))
	_check(outside == 0, "nobody leaves the floor: %d body-ticks" % outside)
	# Bodies that touch are parted by up to a centimetre in a tick, on top of their own step.
	_check(fastest < 0.35, "nobody runs faster than allowed: %.2f m/s above" % fastest)
	var result := sim.result
	if not sim.mission.checkpoint.is_empty():
		for i in 3:
			_check(sim.game_master("checkpoint", {}) == "" and sim.phase == "running" and sim.hazards.is_empty() and sim.mission.turned.is_empty(), "attempt %d from the checkpoint is clean" % (i + 1))
			for step in 60:
				await physics_frame
				sim.step()
			sim.take_events()
	_check(sim.game_master("lobby", {}) == "" and sim.phase == "lobby", "back to the room")
	if failures > 0:
		for body: Actor in sim.actors.values():
			print("  ", body.id, " ", body.kind, " hp ", body.hp, " at ", body.position, " path ", paths.get(body.id, {}))
	print("SESSION party=%s goal=%s seed=%s odds=%s result=%s time=%d:%02d standing=%d/%d finale=%ds over=%.2fm/s attacks=%d deaths=%d saves=%d checks=%d failures=%d" % [options["party"], options["goal"], options["seed"], options["odds"], result,
		tick / 1800, tick / 30 % 60, up, party.size(), (tick - marks.get("finale", tick)) / 30, fastest, seen.get("attack", 0), seen.get("death", 0), seen.get("death_save", 0), checks, failures])
	print("HANDS way=%s level=%s combat=%s swings=%d hits=%d share=%d came=%d left=%d taken=%d dealt=%d" % [options["way"], options["level"], options["combat"], swings[0], swings[1], swings[2] / maxi(1, swings[1]), hands.came, hands.left, taken, dealt])
	for id: int in fewest:
		print("ARROWS %s fewest=%d" % [party[id - 1], fewest[id]])
	if not given.is_empty():
		print("GIFTS ", JSON.stringify(given), " ", " ".join(kins))
	if options["loot"] != "":
		var used := {}
		for kind: String in ["took", "gave", "donned", "drank", "flask", "kindled", "scorched", "scattered", "snagged", "pearl", "crumbled", "evaded", "doused", "spilled", "scroll_read", "deciphered", "hasted", "slowed_down", "revived", "heels"]:
			if seen.has(kind):
				used[kind] = seen[kind]
		print("THINGS ", JSON.stringify(used))
	if not read.is_empty():
		print("BOOK ", JSON.stringify(read))
	if not deeds.is_empty():
		print("DEEDS ", JSON.stringify(deeds))
	world.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


## Things: gathered when nobody fights, put on, and the rest used up in the fight.
func _gather(hero: Actor, now: bool) -> bool:
	if hero.form != "" or sim.mission.stage == "finale" and options["goal"] == "wait":
		return false
	if hero.ablaze > 0:
		if now:
			sim.command(hero.id, "use", {})
		return false
	var fight: bool = sim.actors.values().any(func(other: Actor) -> bool: return other.is_foe() and other.can_act() and other.hidden == 0 and hero.position.distance_to(other.position) < 11.0)
	if not fight:
		var best: Dictionary = {}
		for thing: Dictionary in Gear.of(sim, 0):
			if not thing.has("spread") and not asked.has("%d thing %d" % [hero.id, thing["id"]]) and absf(thing["at"].y - hero.position.y) < 1.0 and hero.position.distance_to(thing["at"]) < 12.0 \
					and (best.is_empty() or hero.position.distance_to(thing["at"]) < hero.position.distance_to(best["at"])):
				best = thing
		if not best.is_empty():
			if hero.flat_distance(best["at"]) > C.REACH - 0.3:
				if sim.tick > int(visits.get_or_add("%d walk %d" % [hero.id, best["id"]], sim.tick + 12 * C.TPS)):
					asked["%d thing %d" % [hero.id, best["id"]]] = true # no way there
				_go(hero, best["at"])
			elif now:
				asked["%d thing %d" % [hero.id, best["id"]]] = true
				sim.command(hero.id, "item", {"do": "take", "id": best["id"]})
			return true
		for thing: Dictionary in Gear.of(sim, hero.id, false):
			var key := "%d wear %d" % [hero.id, thing["id"]]
			var strange: bool = Items.ALL[thing["kind"]].has("list") and not Items.fits(thing["kind"], hero.kind, false)
			if now and (Items.ALL[thing["kind"]].has("slot") or strange) and not asked.has(key):
				asked[key] = true
				if not strange and sim.command(hero.id, "item", {"do": "wear", "id": thing["id"]}) == "":
					return true
				for other: Actor in _standing(): # of no use here: to somebody else
					if other != hero and Items.fits(thing["kind"], other.kind, Stocks.slots_of(other.kind) != [0, 0, 0]) and sim.command(hero.id, "item", {"do": "give", "id": thing["id"], "to": other.id, "n": 1}) == "":
						return true
		return false
	for thing: Dictionary in Gear.of(sim, hero.id): # a flask in hand waits for the arm to be ready
		if Items.ALL[thing["kind"]].get("use", "") in ["throw", "missiles"] and (thing["left"] > 0 or Items.ALL[thing["kind"]]["use"] == "throw"):
			for other: Actor in sim.actors.values():
				if other.is_foe() and other.can_act() and hero.position.distance_to(other.position) < C.FLASK_RANGE - 0.8 and sim.line_clear(hero.eye(), other.eye()):
					_face(hero, other.position)
					if Tempo.button_left(sim, hero) == 0:
						sim.command(hero.id, "item", {"do": "use", "id": thing["id"], "target": other.id, "aim": other.position})
					return true
	for thing: Dictionary in Gear.of(sim, hero.id): # the same with a scroll one can read
		var facts: Dictionary = Items.ALL[thing["kind"]]
		if hero.kind not in facts.get("list", []) or asked.has("%d read %d" % [hero.id, thing["id"]]):
			continue
		var foe: Actor = null
		for other: Actor in sim.actors.values():
			if other.is_foe() and other.can_act() and hero.position.distance_to(other.position) < 12.0 and sim.line_clear(hero.eye(), other.eye()):
				foe = other
		if foe == null and facts["spell"] in ["missiles", "fireball", "misty", "haste", "bless"]:
			continue
		if facts["spell"] == "revivify" and sim.Scrolls.fresh_dead(sim, hero) == null or facts["spell"] == "cure" and hero.hp > hero.max_hp - 10:
			continue
		if Tempo.button_left(sim, hero) == 0:
			var goal := foe.position + Vector3(0, 0.9, 0) if foe != null else hero.position
			if sim.command(hero.id, "item", {"do": "use", "id": thing["id"], "target": foe.id if foe != null and facts["spell"] == "missiles" else 0, "aim": goal}) != "":
				asked["%d read %d" % [hero.id, thing["id"]]] = true # not from here
				continue
		return true
	if now and dice.randf() < 0.5:
		for thing: Dictionary in Gear.of(sim, hero.id):
			if not Items.ALL[thing["kind"]].has("use"):
				continue
			var foe: Actor = null
			for other: Actor in sim.actors.values():
				if other.is_foe() and other.can_act() and hero.position.distance_to(other.position) < C.FLASK_RANGE:
					foe = other
			var aim := foe.position if foe != null else hero.position + hero.forward()
			if sim.command(hero.id, "item", {"do": "use", "id": thing["id"], "target": foe.id if foe != null and (Items.ALL[thing["kind"]]["use"] in ["throw", "missiles"] or Items.ALL[thing["kind"]].get("spell", "") == "missiles") else 0, "aim": aim}) == "":
				return true
	return false


## Whatever the place offers is tried once; in quiet moments the bots go and look for more.
func _wonder(hero: Actor, now: bool) -> bool:
	if now:
		for id: String in Situations.options(sim, hero):
			if not asked.has("%d %s" % [hero.id, id]):
				asked["%d %s" % [hero.id, id]] = true
				if sim.command(hero.id, "try", {"id": id}) == "":
					return true
	if toured != sim.mission.stage:
		toured = sim.mission.stage
		visits.clear()
		for one: Actor in _heroes():
			var places: Array = []
			for id: String in Situations.S.ALL:
				var entry: Dictionary = Situations.S.ALL[id]
				var spot: Vector3 = entry["at"][0] if entry.has("at") else Map.MECHANIC + Vector3(0, 0, 1.4)
				if not entry.has("built") and (entry.has("at") or entry["who"] == "mechanic") and (not entry.has("stages") or toured in entry["stages"]) \
						and {"pier": spot.x < -12.0, "yard": spot.x > -12.0 and spot.y < 1.0, "gallery": spot.y > 3.0}.get(toured, false):
					places.append(spot)
			for i in places.size(): # the bots' own dice, not the engine's
				var other := dice.randi() % places.size()
				var kept: Vector3 = places[i]
				places[i] = places[other]
				places[other] = kept
			visits[one.id] = [places.slice(0, 4), sim.tick + 40 * C.TPS]
	var plan: Array = visits.get(hero.id, [[], 0])
	if plan[0].is_empty() or sim.tick > plan[1] or sim.brains.values().any(func(brain: RefCounted) -> bool: return brain.target_id != 0):
		return false
	if hero.position.distance_to(plan[0][0]) < 0.8:
		plan[0].pop_front()
		return true
	_go(hero, plan[0][0])
	return true


## The way of an archer to the nearest arrows on this floor.
func _pick_up(hero: Actor) -> bool:
	var best := Vector3.INF
	for heap: Dictionary in Quiver.heaps(sim) if hero.arrows < 20 else []:
		if absf(heap["at"].y - hero.position.y) < 1.0 and hero.position.distance_to(heap["at"]) < minf(15.0, hero.position.distance_to(best)):
			best = heap["at"]
	if best.is_finite():
		_go(hero, best)
	return best.is_finite()


func _origin(place: int) -> String:
	if options["kin"] != "any":
		var named: PackedStringArray = (options["kin"] as String).split(",")
		return named[place % named.size()].replace("-", ":")
	var draw := RandomNumberGenerator.new() # its own: the dice of the mission stay the same with and without species
	draw.seed = hash("%s %s %d" % [options["party"], options["seed"], place])
	var kin: String = Kin.ALL.keys()[draw.randi() % Kin.ALL.size()]
	return Kin.join(kin, Kin.ALL[kin]["lines"].keys()[draw.randi() % Kin.ALL[kin]["lines"].size()])


## A command of this hero; what is pointed at a foe goes where the hand of this level puts it.
func _order(hero: Actor, kind: String, data: Dictionary) -> String:
	var foe: Actor = sim.actors.get(int(data.get("target", 0)))
	if sim.combat == Combat.NEW and foe != null and foe.is_foe() and data.has("aim") and options["level"] != "sure" and options["way"] == "hands":
		var at := foe.position + Vector3(0, 0.9 if kind == "skill" else 1.0, 0)
		if not sim.line_clear(hero.eye(), at): # over a crate, not into it
			at = foe.eye()
		data["aim"] = hands.point(sim, hero, foe, at)
	return sim.command(hero.id, kind, data)


## What the blows of the heroes came to, and what came through to them.
func _count(event: Dictionary) -> void:
	if event["kind"] != "attack":
		return
	var source: Actor = sim.actors.get(int(event["data"].get("actor", 0)))
	if source != null and source.is_hero():
		swings[0] += 1
		swings[1] += int(event["data"]["hit"])
		swings[2] += int(event["data"].get("share", 100)) if event["data"]["hit"] else 0
		dealt += int(event["data"].get("damage", 0))
	elif source != null and source.is_foe():
		taken += int(event["data"].get("damage", 0))


## Whether a ball of fire at this foe would find a friend as well: a player is asked about it before it flies.
func _friends_by(hero: Actor, foe: Actor) -> bool:
	return _standing().any(func(one: Actor) -> bool: return one != hero and one.flat_distance(foe.position) < C.FIREBALL_RADIUS + 1.0)


func _heroes() -> Array:
	return sim.actors.values().filter(func(one: Actor) -> bool: return one.is_hero())


func _standing() -> Array:
	return _heroes().filter(func(one: Actor) -> bool: return one.can_act())


func _route(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(sim.get_world_3d().navigation_map, from, to, true)


func _go(hero: Actor, goal: Vector3) -> void:
	var plan: Dictionary = paths.get(hero.id, {})
	if plan.is_empty() or plan["goal"].distance_to(goal) > 1.0 or sim.tick > plan["at"] + 45:
		plan = {"goal": goal, "at": sim.tick, "path": _route(hero.position, goal), "was": hero.position, "side": 0}
		if paths.has(hero.id) and hero.flat_distance(paths[hero.id]["was"]) < 0.3: # shoulder to shoulder with someone
			plan["side"] = 1 if dice.randf() < 0.5 else -1
		paths[hero.id] = plan
	var next := goal
	for point: Vector3 in plan["path"]:
		if hero.flat_distance(point) > 0.4 or point.distance_to(goal) < 0.4:
			next = point
			break
	while plan["path"].size() > 1 and hero.flat_distance(plan["path"][0]) < 0.45:
		plan["path"].remove_at(0)
	var way := Vector2(next.x - hero.position.x, next.z - hero.position.z).normalized()
	if plan["side"] != 0 and sim.tick < plan["at"] + 20:
		way = way.rotated(PI / 2 * plan["side"])
	sim.set_input(hero.id, way, atan2(-way.x, -way.y), true)


func _face(hero: Actor, point: Vector3) -> void:
	var to := point - hero.position
	sim.set_input(hero.id, Vector2.ZERO, atan2(-to.x, -to.z), false)


func _play(hero: Actor) -> void:
	if not hero.can_act():
		return
	if hero.prone:
		sim.command(hero.id, "stand", {})
		return
	if hero.channel_until > 0:
		_face(hero, hero.position + hero.forward())
		return
	var now := sim.tick % 15 == hero.id
	if now and (hero.has("restrained") or hero.grappled_by != 0) and hero.ablaze == 0: # torn out of a friend's web as out of a foe's
		sim.command(hero.id, "use", {})
	# Someone on the floor: words from afar, hands when close.
	for other: Actor in _heroes():
		if other.dying and (hero.kind in ["druid", "ranger"] and hero.slots.max() > 0 or hero.kind == "paladin" and hero.lay > 0) and hero.flat_distance(other.position) < 9.0: # a touch: come up, on two feet
			if hero.form != "":
				if now:
					_order(hero, "skill", {"n": 1, "alt": false, "target": 0, "aim": Vector3.ZERO})
			elif hero.flat_distance(other.position) > C.REACH - 0.2:
				_go(hero, other.position)
				return
		if other.dying and now:
			if HEALS.has(hero.kind) and _order(hero, "skill", {"n": HEALS[hero.kind], "alt": hero.kind == "ranger", "target": other.id, "aim": other.position}) == "":
				return
			if hero.position.distance_to(other.position) < C.REACH and _order(hero, "skill", {"n": 5, "alt": false, "target": other.id, "aim": Vector3.ZERO}) == "":
				return
	if now and hero.hp * 5 < hero.max_hp * 2:
		if hero.kind == "fighter" and _order(hero, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO}) == "":
			return
		_order(hero, "skill", {"n": 5, "alt": false, "target": 0, "aim": Vector3.ZERO})
	if sim.mission.stage == "finale" and options["goal"] == "wait":
		return # hands down: what happens without the heroes
	if sim.mission.stage == "finale" and options["goal"] == "mirrors" and _mirror(hero, now):
		return
	if options["loot"] != "" and _gather(hero, now):
		return
	if options["curious"] != "" and _wonder(hero, now):
		return
	var foe: Actor = null
	for other: Actor in sim.actors.values():
		if other.is_foe() and other.can_act() and absf(other.position.y - hero.position.y) < 3.0 and sim.mission.stage != "pier" \
				and (foe == null or hero.flat_distance(other.position) < hero.flat_distance(foe.position)):
			foe = other
	var dry := sim.combat == Combat.NEW and Quiver.archer(hero.kind) and hero.arrows <= 0
	if sim.combat == Combat.NEW and Quiver.archer(hero.kind) and (foe == null or dry and hero.flat_distance(foe.position) > 3.0) and _pick_up(hero):
		return
	if foe != null:
		if options["book"] != "" and hero.kind == "paladin" and sim.tick % 97 == 0 and hero.channel_until <= sim.tick and Pets.saddle(sim, hero) != "" and dice.randf() < (0.2 if hero.mount != 0 else 0.7): # into the saddle, and out of it some time later
			if sim.command(hero.id, "use", {}) == "":
				read["saddle"] = read.get("saddle", 0) + 1
				return
		if options["book"] != "" and sim.tick % 5 == hero.id % 5 and (Tempo.button_left(sim, hero) == 0 or sim.tick >= hero.bonus_ready_at) and _read(hero, foe):
			return
		if hero.kin != "" and sim.tick % 45 == hero.id:
			_gift(hero, foe)
		if hero.kind == "barbarian" and now and hero.flat_distance(foe.position) < 5.0:
			if hero.rage_until <= sim.tick:
				_order(hero, "skill", {"n": 2, "alt": false, "target": 0, "aim": Vector3.ZERO})
			if not hero.reckless:
				_order(hero, "skill", {"n": 3, "alt": false, "target": 0, "aim": Vector3.ZERO})
		if hero.kind == "monk" and now:
			_art(hero, foe)
		if hero.kind == "paladin" and now:
			_oath(hero, foe)
		if hero.kind == "ranger" and now:
			_hunt(hero, foe)
		if hero.flat_distance(foe.position) <= (REACH[hero.kind] if hero.form == "" and not dry else 1.5) + foe.radius * 0.5 and sim.line_clear(hero.eye(), foe.eye()):
			_face(hero, foe.position)
			var ready := Tempo.button_left(sim, hero) == 0
			if ready and hero.kind == "wizard" and hero.flat_distance(foe.position) > 7.0 and not _friends_by(hero, foe):
				_order(hero, "skill", {"n": 1, "alt": false, "target": foe.id, "aim": foe.position + Vector3(0, 0.9, 0)})
			elif ready and hero.kind == "sorcerer":
				_surge(hero, foe)
			elif ready and hero.kind == "warlock":
				_bargain(hero, foe)
			elif ready and hero.kind == "bard":
				_sing(hero, foe)
			elif ready and hero.kind == "druid":
				_wild(hero, foe)
			elif now and hero.kind == "fighter":
				_order(hero, "skill", {"n": 3, "alt": false, "target": foe.id, "aim": foe.position})
			if ready or hero.kind not in C.CASTERS: # an attack asked for early waits in a queue and would always come before the spells
				_order(hero, "attack", {"target": foe.id, "rope": false, "brace": "", "aim": foe.position + Vector3(0, 1, 0)})
		else:
			_go(hero, foe.position)
		return
	if hero.kind == "warlock" and now and hero.slots[2] < Stocks.slots_of("warlock")[2] and hero.rite.is_empty() and not hero.cunning:
		sim.command(hero.id, "gift", {"id": "rite"}) # nobody near: a minute for one slot
	if now and str(hero.conc.get("kind", "")).begins_with(Grimoire.MARK) and Grimoire.ALL[hero.conc["kind"].trim_prefix(Grimoire.MARK)]["shape"] == "zone":
		sim.command(hero.id, "drop", {}) # nobody to hold: do not leave it in the way
	if options["book"] != "" and _summon(hero, now):
		return
	match sim.mission.stage:
		"pier":
			_go(hero, Vector3(-8, 0, 1.0 * hero.id - 3.0))
		"finale":
			_face(hero, hero.position + hero.forward())
		_:
			_go(hero, Map.ring_point(145.0 + hero.id * 12.0, 9.8))


## The next spell of the book, whatever it is, where it may do something. Most fail for want
## of a slot or a target: the point is that a mission survives any of them.
func _read(hero: Actor, foe: Actor) -> bool:
	if hero.form != "" or not Grimoire.ROOM.has(hero.kind):
		return false
	var able := Grimoire.ready(hero.kind, hero.studied).filter(func(id: String) -> bool: return Grimoire.ALL[id]["shape"] != "auto")
	for turn in mini(able.size(), 3):
		var id: String = able[dice.randi() % able.size()]
		var spell: Dictionary = Grimoire.ALL[id]
		var going: Dictionary = Charms.mine(sim, hero.id, id)
		if not going.is_empty() and not spell.has("again") or spell.get("keep", false) and going.is_empty() and not hero.conc.is_empty() and dice.randf() < 0.8:
			continue
		var target := foe.id
		if spell["shape"] in ["ally", "allies"] or spell["shape"] == "any" and dice.randf() < 0.5:
			var friends := _heroes()
			target = friends[dice.randi() % friends.size()].id
		_face(hero, foe.position)
		var picks: Array = Grimoire.picks(id)
		if sim.command(hero.id, "spell", {"id": id, "alt": dice.randf() < 0.3, "target": target, "aim": foe.position + Vector3(0, 0.05 if spell.get("flat", false) else 0.9, 0), "yaw": atan2(hero.position.x - foe.position.x, hero.position.z - foe.position.z),
				"pick": picks[dice.randi() % picks.size()][0] if not picks.is_empty() else ""}) == "":
			read[id] = read.get(id, 0) + 1
			return true
	return false


## What takes quiet: a familiar in some shape, a body raised on the way.
func _summon(hero: Actor, now: bool) -> bool:
	var known := Grimoire.ready(hero.kind, hero.studied) if Grimoire.ROOM.has(hero.kind) else []
	if hero.form != "" or sim.mission.stage == "finale":
		return false
	if now and "find_familiar" in known and Pets.owned(sim, hero.id, "find_familiar").is_empty():
		if sim.command(hero.id, "spell", {"id": "find_familiar", "alt": false, "target": 0, "aim": hero.position, "yaw": 0.0, "pick": Following.FORMS.keys()[dice.randi() % 5]}) == "":
			read["find_familiar"] = read.get("find_familiar", 0) + 1
	if "animate_dead" not in known or hero.slots[2] <= 0:
		return false
	for other: Actor in sim.actors.values():
		if other.is_foe() and other.dead and not other.risen and other.stats.get("type", "") == "humanoid" and other.falling_until == 0 and hero.flat_distance(other.position) < 14.0 and absf(other.position.y - hero.position.y) < 1.0:
			if hero.flat_distance(other.position) > 2.0:
				_go(hero, other.position)
			elif now and sim.command(hero.id, "spell", {"id": "animate_dead", "alt": false, "target": 0, "aim": other.position, "yaw": 0.0, "pick": ""}) == "":
				read["animate_dead"] = read.get("animate_dead", 0) + 1
			return sim.tick % 1800 < 900 # no longer than half a minute: somebody may stand on it
	return false


## Whatever the blood gives, one gift after another, wherever it may help: a readiness is
## switched on, a leap goes towards the foe, everything else is pointed at him.
func _gift(hero: Actor, foe: Actor) -> void:
	var gifts := Kin.gifts(hero.kin, hero.line).filter(func(id: String) -> bool:
		return not (Kin.GIFTS[id].get("ready", false) and hero.kin_ready) and not (id == "large" and hero.large_until > sim.tick))
	if gifts.is_empty():
		return
	var id: String = gifts[(sim.tick / 45) % gifts.size()]
	var to := foe.position - hero.position
	var aim := foe.eye()
	if id in ["step", "jaunt"]:
		aim = hero.position + to * maxf(0.0, 1.0 - 1.5 / maxf(0.1, to.length()))
	elif id in ["faerie", "illusion"]:
		aim = foe.position + Vector3(0, 0.05, 0)
	if sim.command(hero.id, "kin", {"id": id, "target": hero.id if Kin.GIFTS[id]["aim"] == "ally" else foe.id, "aim": aim, "yaw": atan2(-to.x, -to.z)}) == "":
		given[id] = given.get(id, 0) + 1


## Every part of the monk's art in turn: a flurry with a new technique each time, a stunning
## blow whenever it may be tried, patience when hurt, daggers and a wind step on the way.
func _art(hero: Actor, foe: Actor) -> void:
	var press := func(key: int, alt: bool) -> bool:
		return _order(hero, "skill", {"n": key, "alt": alt, "target": foe.id, "aim": foe.position + Vector3(0, 1, 0)}) == ""
	var away := hero.flat_distance(foe.position)
	if hero.poise == 0 and not hero.renewed:
		press.call(3, true)
	if away <= REACH["monk"] + foe.radius * 0.5:
		if not hero.stunning and hero.poise > 0 and sim.tick >= hero.stun_at:
			press.call(3, false)
		if hero.hp * 3 < hero.max_hp and hero.poise > 0 and hero.patient_until <= sim.tick:
			press.call(2, true)
		elif press.call(1, false):
			press.call(1, true)
	elif away > 9.0:
		press.call(2, false)
	elif away < 6.0 and sim.line_clear(hero.eye(), foe.eye()):
		press.call(4, false)


## Every smite in turn, a hallowed blade, a word for the foe who is still coming, hands for
## whoever is hurt beside the paladin and the shield of faith for the first of the others.
func _oath(hero: Actor, foe: Actor) -> void:
	var press := func(key: int, alt: bool, target := 0) -> bool:
		return _order(hero, "skill", {"n": key, "alt": alt, "target": target, "aim": foe.position}) == ""
	var away := hero.flat_distance(foe.position)
	for other: Actor in _standing():
		if other.hp * 2 < other.max_hp and hero.lay > 0 and other.flat_distance(hero.position) < C.REACH and press.call(2, false, other.id):
			return
	if away < 6.0 and hero.blade_until <= sim.tick:
		press.call(3, false)
	if away <= REACH["paladin"] + foe.radius * 0.5:
		if not hero.smiting:
			press.call(1, true)
			press.call(1, false)
	elif away < 9.0 and not foe.prone and Tempo.button_left(sim, hero) == 0:
		press.call(4, false, foe.id)
	elif hero.conc.is_empty() and _standing().size() > 1:
		press.call(4, true, _standing().filter(func(one: Actor) -> bool: return one != hero)[0].id)


## The hound goes first, the mark follows the prey, vines wait on the string when nothing
## else is held; thorns under a foe still far from everybody, a bandage for the hound.
func _hunt(hero: Actor, foe: Actor) -> void:
	var press := func(key: int, alt: bool, target := 0) -> bool:
		return _order(hero, "skill", {"n": key, "alt": alt, "target": target, "aim": foe.position + Vector3(0, 0.05, 0)}) == ""
	var dog: Actor = sim.actors.get(C.HOUND_ID + hero.id)
	if dog != null and dog.hp <= 0 and not dog.dead and hero.flat_distance(dog.position) < C.REACH and sim.command(hero.id, "use", {}) == "":
		return
	if hero.hp * 2 < hero.max_hp and press.call(4, true, hero.id):
		return
	if hero.conc.is_empty() and hero.slots[1] > 0 and _standing().all(func(one: Actor) -> bool: return one.flat_distance(foe.position) > C.SPIKE_RADIUS + 1.0):
		press.call(3, false)
	elif hero.conc.is_empty() or hero.conc["kind"] == "mark" and foe.id not in hero.conc["targets"]:
		if not press.call(1, false, foe.id) and hero.conc.is_empty() and not hero.snaring:
			press.call(2, false)
	elif dog != null and dog.hp > 0 and dog.quarry != foe.id:
		press.call(4, false, foe.id)


## Beams from afar and the blade up close. Alone in the dark against the strongest, a curse
## for everybody else's prey; two humans are held for friends, the second slot goes into rays.
func _bargain(hero: Actor, foe: Actor) -> void:
	var press := func(key: int, alt: bool) -> bool:
		return _order(hero, "skill", {"n": key, "alt": alt, "target": foe.id, "aim": foe.eye()}) == ""
	var near := hero.flat_distance(foe.position) <= C.REACH + foe.radius
	sim.command(hero.id, "way", {"id": "blade" if near and "blade" in hero.gifts else "beam"})
	var held: String = hero.conc.get("kind", "")
	if held == "hex" and foe.id not in hero.conc["targets"]:
		press.call(1, false) # it goes from the fallen for nothing
	elif held == "" and hero.slots[2] > 0:
		var people: Array = sim.actors.values().filter(func(one: Actor) -> bool: return one.is_foe() and one.can_act() and one.stats["type"] == "humanoid")
		if _standing().size() == 1 and foe.kind == "keeper":
			press.call(2, false)
		elif _standing().size() > 1 and people.size() > 1 and foe in people:
			press.call(3, true)
		else:
			press.call(1, false)
	elif hero.slots[2] > 0 and held == "hex" and hero.beams.is_empty() and foe.kind == "keeper":
		press.call(3, false)


## The blood wakes for every fight; a careful ball when friends stand by the foe, terror for
## a pair of foes, the orb, the breath up close. Points become slots when those run out, and
## the element changes when it does nothing.
func _surge(hero: Actor, foe: Actor) -> void:
	var press := func(key: int, alt: bool, target := 0) -> bool:
		return _order(hero, "skill", {"n": key, "alt": alt, "target": target, "aim": foe.eye()}) == "" # the line that was just found clear: over a crate, not into it
	var away := hero.flat_distance(foe.position)
	var foes: Array = sim.actors.values().filter(func(one: Actor) -> bool: return one.is_foe() and one.can_act())
	if hero.innate_until <= sim.tick and hero.innates > 0 and (foes.size() > 1 or foe.kind == "keeper"):
		press.call(2, true)
	if hero.element in foe.stats.get("immune", []) + foe.stats.get("resist", []):
		press.call(1, true)
	if hero.slots[2] == 0 and hero.points >= 5:
		sim.command(hero.id, "font", {"circle": 3, "undo": false})
	if hero.conc.get("kind", "") == "breath" and away < C.BREATH_LENGTH - 0.5:
		press.call(2, false)
	elif hero.slots[2] > 0 and away < C.DREAD_LENGTH - 1.0 and hero.conc.is_empty() and foes.filter(func(one: Actor) -> bool: return one.flat_distance(foe.position) < 4.0).size() > 1:
		press.call(3, true)
	elif hero.slots[2] > 0 and away > 3.0:
		var near := _friends_by(hero, foe)
		if near and hero.points > 0 and hero.craft.is_empty() and "careful" in hero.known:
			press.call(4, false)
		if not near or "careful" in hero.craft:
			press.call(3, false)
	elif away < 6.0 and hero.conc.is_empty() and hero.slots[1] > 0:
		press.call(2, false, hero.id)
	else:
		press.call(1, false, foe.id)


## A die for a friend without one, the pattern over a group or before a lone bard, whispers
## to whoever comes near. Dreamers cannot act, so _play leaves them alone.
func _sing(hero: Actor, foe: Actor) -> void:
	for other: Actor in _standing():
		if other != hero and other.bardic_until <= sim.tick and _order(hero, "skill", {"n": 1, "alt": false, "target": other.id, "aim": Vector3.ZERO}) == "":
			break
	var crowd: Array = sim.actors.values().filter(func(one: Actor) -> bool: return one.is_foe() and one.can_act() and one.flat_distance(foe.position) < 4.0)
	if (crowd.size() > 1 or _standing().size() == 1) and foe.id not in hero.conc.get("targets", []) and _standing().all(func(one: Actor) -> bool: return one.flat_distance(foe.position) > 5.5):
		_order(hero, "skill", {"n": 3, "alt": false, "target": 0, "aim": foe.position})
	elif hero.flat_distance(foe.position) < 5.0:
		_order(hero, "skill", {"n": 2, "alt": false, "target": foe.id, "aim": foe.position})


## Lightning while nobody of the party is near the spot, roots before the foe comes, and
## teeth when it has come. The next beast is a different one, so all three get their turn.
func _wild(hero: Actor, foe: Actor) -> void:
	var away := hero.flat_distance(foe.position)
	var alone := _standing().all(func(one: Actor) -> bool: return one.flat_distance(foe.position) > 2.6)
	if hero.conc.get("kind", "") == "storm" or hero.form == "" and hero.slots[2] > 0 and hero.conc.is_empty():
		if alone and _order(hero, "skill", {"n": 3, "alt": false, "target": foe.id, "aim": foe.position + Vector3(0, 0.05, 0)}) == "":
			return
	if hero.form != "":
		return
	if away < 3.5 and hero.shapes > 0:
		if _order(hero, "skill", {"n": 1, "alt": false, "target": 0, "aim": Vector3.ZERO}) == "":
			_order(hero, "skill", {"n": 1, "alt": true, "target": 0, "aim": Vector3.ZERO})
	elif hero.conc.is_empty() and _standing().all(func(one: Actor) -> bool: return one.flat_distance(foe.position) > 4.8):
		_order(hero, "skill", {"n": 2, "alt": false, "target": foe.id, "aim": foe.position + Vector3(0, 0.05, 0)})
	elif hero.shapes > 0 and _heroes().any(func(one: Actor) -> bool: return one.hp > 0 and one.hp * 2 < one.max_hp and one.flat_distance(foe.position) < 3.0):
		_order(hero, "skill", {"n": 2, "alt": true, "target": 0, "aim": foe.position + Vector3(0, 0.9, 0)})


## The first two still standing work at the mirrors, one each; a lone hero does both.
func _mirror(hero: Actor, now: bool) -> bool:
	var left: Array = ["mirror_south", "mirror_north"].filter(func(id: String) -> bool: return not sim.mission.turned.has(id))
	var place := _standing().find(hero)
	if place >= left.size():
		return false
	var id: String = left[place]
	var handle: Vector3 = Map.MIRRORS[id]["handle"]
	var spot := handle + Vector3(0, 0, -1.0 if handle.z > 0 else 1.0)
	if hero.flat_distance(spot) > 0.5:
		_go(hero, spot)
		return true
	var point: Vector3 = Map.BRACES[id]["point"]
	_face(hero, point)
	if hero.form != "": # paws turn no handles
		if now:
			_order(hero, "skill", {"n": 1, "alt": false, "target": 0, "aim": Vector3.ZERO})
		return true
	var gentle: bool = HEALS.has(hero.kind) and hero.kind != "paladin"
	if sim.mission.braces[id] > 0:
		if gentle and now: # neither light nor laughter breaks iron: work the lock
			sim.command(hero.id, "use", {})
		elif not gentle:
			_order(hero, "attack", {"target": 0, "rope": false, "brace": id, "aim": point})
	elif now:
		sim.command(hero.id, "use", {})
	return true
