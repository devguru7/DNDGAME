extends "res://tests/test_grimoire.gd"
## Who comes when called: a familiar, a steed, the raised dead. How they are called and what
## it costs, what they do when told, how one rides, and how each of them leaves.

const Pets := preload("res://sim/pets.gd")
const Kin := preload("res://core/kin.gd")
const Reach := preload("res://core/reach.gd")
const BIRD := 61
const STEED := 71
const FIRST_DEAD := 210


func run(tree: SceneTree) -> void:
	t = tree
	_creatures()
	await _familiar_comes()
	await _familiar_helps()
	await _familiar_touches()
	await _steed_comes()
	await _saddle()
	await _thrown()
	await _reins()
	await _off_by_the_wall()
	await _gifts()
	await _dead_rise()
	await _dead_obey()
	await _dead_last()
	await _kept_with_them()


func _creatures() -> void:
	t.check(Following.faults().is_empty(), "the tables are sound: %s" % ", ".join(Following.faults()))
	# From the stat blocks: AC, hit points, attack and dice.
	for row: Array in [["familiar", "owl", 11, 1], ["familiar", "raven", 12, 2], ["familiar", "hawk", 13, 1], ["familiar", "cat", 12, 2], ["familiar", "rat", 10, 1],
			["zombie", "guard", 8, 15], ["skeleton", "", 14, 13], ["hound", "trail", 12, 5]]:
		var data := Following.stats(row[0], row[1])
		t.check(data["ac"] == row[2] and data["max_hp"] == row[3], "%s %s by its stat block" % [row[0], row[1]])
	for circle: int in [2, 3, 5]:
		var steed := Following.stats("steed", "fey", circle)
		t.check(steed["ac"] == 10 + circle and steed["max_hp"] == 5 + 10 * circle and steed["dice"] == [1, 8, circle], "a steed of circle %d" % circle)
	t.check(Following.stats("zombie", "")["dice"] == [1, 8, 1] and Following.stats("skeleton", "")["dice"] == [1, 6, 3], "their blows too")
	t.check(G.picks("find_familiar").size() == 5 and G.picks("find_steed").size() == 3 and G.picks("animate_dead").is_empty(), "what one chooses from")
	# Ritual Adept: the ritual takes no place among the four.
	var four := ["mage_armor", "sleep", "web", "lightning_bolt"]
	t.check(G.refusal("wizard", four, "find_familiar") == "" and G.refusal("wizard", four + ["find_familiar"], "fly") != "" and G.refusal("wizard", ["find_familiar", "mage_armor", "sleep", "web"], "fly") == "",
		"a ritual is read from the book")
	t.check("find_steed" in G.ready("paladin", []) and G.refusal("paladin", [], "find_steed").contains("всегда") and G.refusal("priest", [], "find_familiar") != "", "who knows what")
	t.groups_done += 1


func _pet(sim: Match, id: int) -> Actor:
	return sim.actors.get(id)


func _alarm(sim: Match, yes: bool) -> void:
	if not sim.brains.has(GUARD):
		sim.brains[GUARD] = sim.Brain.new()
	sim.brains[GUARD].target_id = HERO if yes else 0
	sim.brains[GUARD].search_until = 0
	if not yes:
		sim.brains.erase(GUARD)


# --- the familiar ------------------------------------------------------------------------

func _familiar_comes() -> void:
	var sim := await _with("wizard", ["find_familiar", "shocking_grasp"], 12.0)
	var hero: Actor = sim.actors[HERO]
	var before := hero.slots.duplicate()
	_alarm(sim, true)
	t.check(_cast(sim, "find_familiar").contains("покой") and not sim.actors.has(BIRD), "an hour of ritual is not for a fight")
	_alarm(sim, false)
	t.check(_cast(sim, "find_familiar") == "" and hero.slots == before and hero.sealed, "a ritual takes no slot")
	var bird := _pet(sim, BIRD)
	t.check(bird != null and bird.kind == "familiar" and bird.look == "owl" and bird.owner_id == HERO and bird.hp == 1 and not bird.is_hero() and not bird.is_foe(), "the first form is an owl")
	t.check(bird.collision_layer == 0 and hero.attack_ready_at > sim.tick and bird.state()["form"] == "owl", "it blocks nobody and has a figure")
	t.check(_of(sim.events, "pet_come").size() == 1 and _of(sim.events, "pet_come")[0]["data"]["pets"] == [BIRD], "everybody hears of it once")
	_step(sim, 90)
	t.check(bird.position.distance_to(hero.position) < 1.2, "a bird sits by its master: %.2f" % bird.position.distance_to(hero.position))
	# Another form: only in peace, only at one's own feet, and never two.
	_ready(sim)
	t.check(_cast(sim, "find_familiar", {"pick": "cat", "aim": hero.position}) == "" and _pet(sim, BIRD).look == "cat" and Pets.owned(sim, HERO).size() == 1, "the spirit takes another shape")
	_ready(sim)
	_alarm(sim, true)
	t.check(_cast(sim, "find_familiar", {"pick": "rat", "aim": hero.position}) == "" and _pet(sim, BIRD).look == "cat", "in a fight the same press only calls it to heel")
	_alarm(sim, false)
	# Sent somewhere, it goes there and waits.
	var there := Vector3(-4.0, 0, 3.0)
	t.check(_cast(sim, "find_familiar", {"pick": "cat", "aim": there}) == "" and _pet(sim, BIRD).order == "stay", "go there")
	_step(sim, 240)
	t.check(_pet(sim, BIRD).flat_distance(there) < 0.7, "and there it is: %.2f" % _pet(sim, BIRD).flat_distance(there))
	t.check(_cast(sim, "find_familiar", {"pick": "cat", "aim": Vector3(-60, 0, 0)}) != "", "not into the sea")
	# Between the worlds and back.
	_ready(sim)
	_pet(sim, BIRD).hp = 1
	t.check(_cast(sim, "find_familiar", {"pick": "cat", "target": BIRD}) == "" and not sim.actors.has(BIRD) and hero.pocket == "cat", "put away")
	t.check(_cast(sim, "find_familiar", {"pick": "cat"}) != "", "each way is an action")
	_ready(sim)
	_alarm(sim, true)
	t.check(_cast(sim, "find_familiar", {"pick": "owl"}) == "" and _pet(sim, BIRD).look == "cat" and _pet(sim, BIRD).hp == 1 and hero.pocket == "", "it comes back the same, even in a fight")
	# Wounds.
	sim.hurt(_pet(sim, BIRD), 1, false)
	_step(sim, 1)
	t.check(not sim.actors.has(BIRD) and _of(sim.events, "pet_gone").size() == 2 and Pets.owned(sim, HERO).is_empty(), "no wounded familiar: it is gone")
	_ready(sim)
	t.check(_cast(sim, "find_familiar").contains("покой"), "and to call it again one needs peace")
	# Silence and a beast's body stop the words.
	_done(sim)
	t.groups_done += 1


func _familiar_helps() -> void:
	var sim := await _with("wizard", ["find_familiar", "ray_of_frost"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var friend: Actor = sim.actors[FRIEND]
	_cast(sim, "find_familiar", {"pick": "raven"})
	var bird := _pet(sim, BIRD)
	_ready(sim)
	t.check(_cast(sim, "find_familiar", {"target": GUARD, "aim": guard.position, "pick": "raven"}) == "" and bird.order == "attack" and bird.quarry == GUARD and hero.bonus_ready_at <= sim.tick and hero.attack_ready_at <= sim.tick,
		"to hinder a foe costs the wizard nothing")
	_step(sim, C.ROUND + 20)
	t.check(bird.helping_until > sim.tick and guard.hp == guard.max_hp and _of(sim.events, "attack").is_empty(), "it is in his face and does not strike")
	t.check(_of(sim.events, "pet_help").size() >= 1, "and one can see it")
	friend.position = guard.position + Vector3(0, 0, 1.4)
	t.check(sim.Blows.foreseen(sim, friend, guard, {}).advantage and bird.helping_until > sim.tick, "a look at the blow to come does not spend it")
	_dice(sim, [3, 18, 4])
	sim.Blows.strike(sim, friend, guard, "Меч", 1, 8, 0, false)
	t.check(_told(sim)["adv"], "the next blow of a friend is truer")
	_dice(sim, [3, 18, 4])
	sim.Blows.strike(sim, friend, guard, "Меч", 1, 8, 0, false)
	t.check(not _told(sim)["adv"], "only the next one")
	bird.helping_until = 0
	_step(sim, C.ROUND - 10)
	var early := bird.helping_until
	_step(sim, 40)
	t.check(early == 0 or bird.helping_until - early >= C.ROUND, "once a round")
	# The foes do not turn from a hero to a bird, but may when it is alone.
	var brain: RefCounted = sim.Brain.new()
	hero.position = guard.position + Vector3(-6.0, 0, 0)
	friend.position = Vector3(-60, 0, 0)
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == HERO, "a hero six metres away matters more than a bird in the face: %d" % brain.target_id)
	# Through its eyes.
	_ready(sim)
	t.check(_cast(sim, "find_familiar", {"alt": true, "pick": "raven"}) == "" and hero.eyes_until == sim.tick + C.ROUND and hero.bonus_ready_at > sim.tick, "a look through its eyes is a bonus action")
	t.check(_cast(sim, "find_familiar", {"alt": true, "pick": "raven"}) != "", "not twice at once")
	_ready(sim)
	hero.position = bird.position + Vector3(-30.2, 0, 0)
	t.check(_cast(sim, "find_familiar", {"alt": true, "pick": "raven"}).contains("далеко") and _cast(sim, "find_familiar", {"target": GUARD, "pick": "raven"}).contains("далеко"), "thirty metres and no more")
	hero.position = bird.position + Vector3(-29.9, 0, 0)
	hero.position.y = bird.position.y
	t.check(_cast(sim, "find_familiar", {"alt": true, "pick": "raven"}) == "", "a little nearer it hears")
	_done(sim)
	t.groups_done += 1


func _familiar_touches() -> void:
	var sim := await _with("wizard", ["find_familiar", "shocking_grasp", "true_strike", "mage_armor", "jump"], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var friend: Actor = sim.actors[FRIEND]
	var at := {"target": GUARD, "aim": guard.position}
	t.check(_cast(sim, "shocking_grasp", at).contains("коснуться"), "nobody touches from nine metres")
	_cast(sim, "find_familiar")
	var bird := _pet(sim, BIRD)
	_ready(sim)
	t.check(_cast(sim, "shocking_grasp", at).contains("коснуться"), "nor does an owl on the shoulder")
	bird.order = "stay"
	bird.position = guard.position + Vector3(-1.4, 0, 0)
	bird.goal = bird.position
	_dice(sim, [15, 5, 5])
	t.check(_cast(sim, "shocking_grasp", at) == "" and guard.hp == guard.max_hp - 10, "an owl beside him does: %d" % guard.hp)
	var told: Dictionary = _of(sim.events, "grimoire")[-1]["data"]
	t.check(told.get("via", 0) == BIRD and (told["from"] as Vector3).distance_to(bird.eye()) < 0.01 and bird.reaction_ready_at == sim.tick + C.ROUND, "the spark leaves its wings, and that is its reaction")
	t.check(not _told(sim)["dis"] and _told(sim)["bonus"] == 7, "with the wizard's own skill")
	_ready(sim)
	t.check(_cast(sim, "shocking_grasp", at).contains("коснуться"), "one touch a round")
	bird.reaction_ready_at = 0
	t.check(_cast(sim, "true_strike", at).contains("коснуться"), "a staff is not lent to an owl")
	# A gift to a friend, and by one's own hand when the friend is near.
	friend.position = bird.position + Vector3(0, 0, 1.2)
	t.check(_cast(sim, "jump", {"target": FRIEND, "aim": friend.position}) == "" and not Magic.on(sim, FRIEND, "jump").is_empty() and bird.reaction_ready_at > sim.tick, "a gift is carried too")
	_ready(sim)
	bird.reaction_ready_at = 0
	guard.position = hero.position + Vector3(1.5, 0, 0)
	bird.position = guard.position + Vector3(0.5, 0, 0)
	_dice(sim, [15, 1, 1])
	t.check(_cast(sim, "shocking_grasp", at) == "" and bird.reaction_ready_at == 0, "what is within reach is touched by hand")
	# A wall, a floor and a stunned bird.
	_ready(sim)
	hero.position = guard.position + Vector3(-9.0, 0, 0)
	Ailments.afflict(sim, bird, "incapacitated", GUARD, 600)
	t.check(_cast(sim, "shocking_grasp", at).contains("коснуться"), "a dazed one carries nothing")
	_done(sim)
	t.groups_done += 1


# --- the steed -----------------------------------------------------------------------------

func _steed_comes() -> void:
	var sim := await _with("paladin", [], 9.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var here := hero.position + Vector3(3.0, 0, 0)
	_alarm(sim, true)
	var before := hero.slots.duplicate()
	t.check(_cast(sim, "find_steed", {"aim": here}) == "" and hero.slots == before and not hero.steed_free, "once a day it comes for nothing, and in a fight as well")
	var steed := _pet(sim, STEED)
	t.check(steed != null and steed.look == "celestial" and steed.hp == 25 and steed.stats["ac"] == 12 and steed.position.distance_to(here) < 0.1, "a celestial horse of the second circle, where it was called")
	# It strikes by itself when told: the paladin's spell attack.
	_ready(sim)
	t.check(_cast(sim, "find_steed", {"target": GUARD, "aim": guard.position}) == "" and hero.attack_ready_at <= sim.tick and steed.quarry == GUARD, "take him")
	_dice(sim, [15, 6])
	for i in 200:
		sim.step()
		if not _of(sim.events, "attack").is_empty():
			break
	var blow := _told(sim)
	t.check(blow.get("weapon", "") == "Удар копытом" and blow["bonus"] == 3 + sim.Skills.modifier(int(hero.stats["abilities"]["cha"])) and guard.hp == guard.max_hp - 8, "1d8 and the circle: %s" % [blow])
	# Another one replaces nothing while it lives, and a slot calls it after its death.
	sim.hurt(steed, 25, false)
	_step(sim, 1)
	t.check(not sim.actors.has(STEED), "without its last hit point it is gone")
	_ready(sim)
	t.check(_cast(sim, "find_steed", {"aim": here, "pick": "fiend"}) == "" and hero.slots[1] == before[1] - 1 and _pet(sim, STEED).look == "fiend", "then it takes a slot and may be another")
	_pet(sim, STEED).position = Vector3(-60, 0, 0)
	sim._remove(STEED)
	hero.slots = [4, 0, 0]
	_ready(sim)
	t.check(_cast(sim, "find_steed", {"aim": here}) != "" and not sim.actors.has(STEED), "no slot, no steed")
	hero.steed_free = true
	t.check(_cast(sim, "find_steed", {"aim": hero.position + Vector3(9.5, 0, 0)}).contains("далеко") and hero.steed_free, "nine metres")
	t.check(_cast(sim, "find_steed", {"aim": Vector3(-8.0, 0, -8.6)}) != "" or _pet(sim, STEED).position.z > -8.2, "not inside a wall")
	_done(sim)
	t.groups_done += 1


func _ride(sim: Match) -> Actor:
	var hero: Actor = sim.actors[HERO]
	hero.steed_free = true
	_cast(sim, "find_steed", {"aim": hero.position + Vector3(1.2, 0, 0)})
	_ready(sim)
	sim.command(HERO, "use", {})
	_step(sim, C.STAND_UP_TICKS + 1)
	sim.take_events()
	return _pet(sim, STEED)


func _saddle() -> void:
	var sim := await _with("paladin", [], 14.0)
	var hero: Actor = sim.actors[HERO]
	var tall := hero.tall
	_cast(sim, "find_steed", {"aim": hero.position + Vector3(1.2, 0, 0)})
	var steed := _pet(sim, STEED)
	_ready(sim)
	t.check(sim.command(HERO, "use", {}) == "" and hero.channel_kind == "mount" and hero.mount == 0, "it takes half the pace of a round")
	_step(sim, 5)
	hero.wish = Vector3(0, 0, 1)
	hero.input_until = sim.tick + 5
	_step(sim, 2)
	t.check(hero.channel_until == 0 and hero.mount == 0, "a step aside breaks it off")
	hero.wish = Vector3.ZERO
	sim.command(HERO, "use", {})
	_step(sim, C.STAND_UP_TICKS + 1)
	t.check(hero.mount == STEED and steed.rider == HERO and hero.position == steed.position and is_equal_approx(hero.tall, tall + Following.SADDLE) and is_equal_approx(hero.radius, 0.5), "in the saddle: higher and wider")
	# The pace: a trot without the run key, twice the hero's run with it.
	for row: Array in [[false, C.WALK_SPEED * Following.TROT], [true, C.RUN_SPEED * 2.0]]:
		hero.position = Vector3(-8.0, 0, 3.0)
		var from := hero.position
		for i in 15:
			hero.wish = Vector3(1, 0, 0)
			hero.running = row[0]
			hero.input_until = sim.tick + 3
			sim.step()
		var pace := hero.position.distance_to(from) * 2.0
		t.check(absf(pace - float(row[1])) < 0.1 and steed.position == hero.position, "%.1f m/s, the steed under the rider" % pace)
	hero.wish = Vector3.ZERO
	t.check(_cast(sim, "find_steed", {"target": GUARD}).contains("спешьтесь"), "under the saddle it obeys the reins")
	# Foes aim at the rider, waves hit both.
	var brain: RefCounted = sim.Brain.new()
	var guard: Actor = sim.actors[GUARD]
	guard.position = hero.position + Vector3(4, 0, 0)
	sim.actors[FRIEND].position = Vector3(-60, 0, 0)
	brain.choose_target(sim, guard, sim.tick)
	t.check(brain.target_id == HERO, "a foe chooses the rider")
	t.check(sim.command(HERO, "use", {}) == "" and hero.channel_kind == "dismount", "the same key lets one down")
	_step(sim, C.STAND_UP_TICKS + 1)
	t.check(hero.mount == 0 and steed.rider == 0 and hero.tall == tall and hero.radius < 0.5 and hero.position.distance_to(steed.position) > 0.8 and not hero.prone, "down on the feet, beside it")
	# Bigger than a man there is no saddle; a stranger's steed is not one's own.
	hero.large_until = sim.tick + 900
	hero.position = steed.position + Vector3(-1.2, 0, 0)
	t.check(sim.command(HERO, "use", {}).contains("великану"), "a giant does not ride a horse")
	hero.large_until = 0
	hero.position = Vector3(-20, 0, 0)
	sim.actors[FRIEND].position = steed.position + Vector3(1.2, 0, 0)
	sim.command(FRIEND, "use", {})
	_step(sim, C.STAND_UP_TICKS + 1)
	t.check(sim.actors[FRIEND].mount == 0, "it carries its master only")
	# From the pier to the top of the tower: every passage lets a rider through.
	hero.position = steed.position + Vector3(-1.2, 0, 0)
	sim.command(HERO, "use", {})
	_step(sim, C.STAND_UP_TICKS + 1)
	guard.position = Vector3(-24, 0, 6)
	var legs: RefCounted = sim.Brain.new()
	var top := Map.GALLERY + Vector3(-10.75, 0, 0)
	for goal: Vector3 in [Map.PIER_SPAWN, top]:
		for i in 1500:
			hero.wish = Vector3.ZERO
			legs.steer(sim, hero, goal, sim.tick)
			hero.input_until = sim.tick + 3
			sim.step()
			if hero.flat_distance(goal) < 0.6:
				break
		t.check(hero.flat_distance(goal) < 1.2 and hero.mount == STEED, "a rider gets to %s: %s" % [goal, hero.position])
	_done(sim)
	t.groups_done += 1


func _thrown() -> void:
	var sim := await _with("paladin", [], 14.0)
	var hero: Actor = sim.actors[HERO]
	var steed := _ride(sim)
	t.check(hero.mount == STEED, "in the saddle again")
	var bonus := int(hero.stats["dex_save"]) + Powers.Paladin.aura(sim, hero)
	# A shove: a Dexterity save of ten.
	_dice(sim, [10 - bonus])
	sim._push(hero, Vector3(0, 0, 1.5))
	t.check(hero.mount == STEED and _of(sim.events, "saddle")[-1]["data"]["what"] == "held", "ten keeps the seat")
	_step(sim, 1)
	t.check(steed.position == hero.position, "and the steed goes where it was shoved")
	_dice(sim, [9 - bonus])
	sim._push(hero, Vector3(0, 0, 1.5))
	t.check(hero.mount == 0 and hero.prone and steed.rider == 0 and steed.hp == 25, "nine does not")
	# Tripped in the saddle.
	steed = _again_up(sim)
	_dice(sim, [20])
	hero.fall_out()
	_step(sim, 1)
	t.check(hero.mount == STEED and not hero.prone, "caught by the mane")
	_dice(sim, [2])
	steed.fall_out()
	_step(sim, 1)
	t.check(hero.mount == 0 and hero.prone and not steed.prone, "the steed stumbles, the rider falls")
	# The steed dies under the rider: he comes down on his feet or not.
	steed = _again_up(sim)
	_dice(sim, [20])
	sim.hurt(steed, 99, false)
	t.check(hero.mount == 0 and not hero.prone and hero.hp == hero.max_hp and is_equal_approx(hero.eyes, Kin.body("")["eyes"]), "on his feet")
	_step(sim, 1)
	t.check(not sim.actors.has(STEED), "and it is gone")
	# The master falls: the steed stays by him; the master dies: it leaves.
	steed = _again_up(sim)
	sim.hurt(hero, hero.hp, false)
	hero.next_death_save = sim.tick + 9999
	_step(sim, 1)
	t.check(hero.mount == 0 and steed.rider == 0 and sim.actors.has(STEED), "a fainting rider slides down")
	var guard: Actor = sim.actors[GUARD]
	guard.position = hero.position + Vector3(2.5, 0, 0)
	sim.take_events()
	_step(sim, 120)
	t.check(_of(sim.events, "attack").any(func(event: Dictionary) -> bool: return event["data"]["actor"] == STEED), "it guards the fallen by itself")
	sim._die(hero)
	_step(sim, 2)
	t.check(not sim.actors.has(STEED), "with his death it goes")
	_done(sim)
	t.groups_done += 1


## Hiding, a beast's shape and a bigger body do not go with a saddle: the reason is said, nothing
## is paid, and on the ground the same key works.
func _reins() -> void:
	var sim := await _with("paladin", [], 14.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_ride(sim)
	guard.position = Vector3(31, 4, 0) # nobody sees the rider
	t.check(hero.mount == STEED and not Powers.seen_by_foe(sim, hero), "in the saddle, out of sight")
	# Hiding: the gift of a halfling and the crate in the yard.
	hero.kin = "halfling"
	hero.measure()
	var said := sim.command(HERO, "kin", {"id": "hide"})
	t.check(said == Following.reins(hero.mount, "hide") and said != "" and hero.hidden == 0 and hero.attack_ready_at <= sim.tick and _of(sim.events, "hide").is_empty(), "a rider does not hide: «%s»" % said)
	hero.position = Vector3(-3, 0, 0.5) + Vector3(0, 0, 1.6)
	_step(sim, 1)
	t.check(sim.Situations.refusal(sim, hero, "crates") == said and "crates" not in sim.Situations.options(sim, hero), "nor behind a crate: «%s»" % sim.Situations.refusal(sim, hero, "crates"))
	# A friend leads the party past the watch: whoever rides is not hidden with it and hears why.
	sim.take_events()
	sim.Situations._succeed(sim, sim.actors[FRIEND], "patrol", null, [sim.actors[FRIEND], hero], 17)
	var apart := _of(sim.events, "saddle")
	t.check(sim.actors[FRIEND].hidden == 17 and hero.hidden == 0 and apart.size() == 1 and apart[0]["data"]["why"] == said and apart[0].get("only", []) == [HERO], "past the watch: the walker is hidden, the rider is told: %s" % [apart])
	# Growing: a goliath's own gift, once a day, and the spell of a friend.
	hero.kin = "goliath"
	hero.line = "stone"
	hero.measure()
	hero.position = Vector3(-8.0, 0, 3.0)
	_step(sim, 1)
	_ready(sim)
	sim.take_events()
	said = sim.command(HERO, "kin", {"id": "large"})
	t.check(said == Following.reins(hero.mount, "large") and said != "" and hero.large_until == 0 and hero.bonus_ready_at <= sim.tick and sim.Kindred.left(hero, "large") == 1, "a rider does not grow, and the gift is kept: «%s»" % said)
	_step(sim, 2)
	t.check(hero.mount == STEED and _of(sim.events, "saddle").is_empty(), "and stays in the saddle")
	sim.add_hero(3, "wizard")
	var mage: Actor = sim.actors[3]
	mage.studied.assign(["enlarge"])
	mage.position = hero.position + Vector3(0, 0, 3.0)
	mage.yaw = 0.0
	_ready(sim)
	mage.attack_ready_at = 0
	var slots := mage.slots.duplicate()
	said = _cast(sim, "enlarge", {"target": HERO, "aim": hero.at_height(1.0)}, 3)
	t.check(said == Following.reins(hero.mount, "large") and hero.large_until == 0 and mage.slots == slots and sim.charms.is_empty(), "the spell is not spent on a rider: «%s»" % said)
	# A beast's shape: no druid has a steed yet, but whoever sits in a saddle keeps the own body.
	hero.shape = "wolf"
	hero.shapes = 1
	said = sim.Druid.shift(sim, hero)
	t.check(said == Following.reins(hero.mount, "shape") and said != "" and hero.form == "" and hero.shapes == 1, "a rider does not turn into a beast: «%s»" % said)
	# On the ground all three work.
	sim.command(HERO, "use", {})
	_step(sim, C.STAND_UP_TICKS + 1)
	_ready(sim)
	hero.kin = "halfling"
	hero.line = ""
	hero.measure()
	guard.position = Vector3(31, 4, 0)
	said = sim.command(HERO, "kin", {"id": "hide"})
	t.check(hero.mount == 0 and said == "", "on foot one may hide: «%s»" % said)
	hero.hidden = 0
	hero.kin = "goliath"
	hero.line = "stone"
	hero.measure()
	_ready(sim)
	hero.position = Vector3(-8.0, 0, 5.0)
	t.check(sim.command(HERO, "kin", {"id": "large"}) == "" and hero.large_until > sim.tick, "and grow")
	# Whoever has no way into the saddle hears why at once, and also when it happens on the way up.
	var steed := _pet(sim, STEED)
	for row: Array in [["a giant", func() -> void: hero.large_until = sim.tick + 900], ["lying down", func() -> void: hero.prone = true], ["held", func() -> void: hero.grappled_by = GUARD], ["holding", func() -> void: hero.grappling = GUARD]]:
		hero.large_until = 0
		hero.measure()
		hero.position = steed.position + Vector3(-1.2, 0, 0)
		_ready(sim)
		t.check(sim.command(HERO, "use", {}) == "" and hero.channel_kind == "mount", "%s: on the way up" % row[0])
		row[1].call()
		var why := Following.no_seat(hero.state())
		sim.take_events()
		Pets.climbed(sim, hero)
		var told := _of(sim.events, "saddle")
		t.check(why != "" and hero.mount == 0 and told.size() == 1 and told[0]["data"].get("why", "") == why, "%s: too late, and it is said: «%s»" % [row[0], why])
		hero.channel_until = 0
		t.check(sim.command(HERO, "use", {}) == why, "%s: refused with the same words" % row[0])
		hero.prone = false
		hero.grappled_by = 0
		hero.grappling = 0
	_done(sim)
	t.groups_done += 1


## Down from the saddle beside every wall, and never into it; a steed that dies throws once.
func _off_by_the_wall() -> void:
	var sim := await _with("paladin", [], 14.0)
	var hero: Actor = sim.actors[HERO]
	sim.actors[GUARD].position = Vector3(31, 4, 0)
	sim.actors[FRIEND].position = Vector3(31, 4, 3)
	var steed := _ride(sim)
	var space := sim.get_world_3d().direct_space_state
	var tight := 0
	var bad: Array = []
	for x in range(-64, 65, 3):
		for z in range(-28, 29, 3):
			var at := Vector3(x * 0.5, 0, z * 0.5)
			at.y = Map.height_at(at.x, at.z)
			if not Map.walkable(at.x, at.z) or not sim.Landing.room(space, at, 0.5, [], C.LAYER_WORLD, Kin.body("")["height"] + Following.SADDLE):
				continue
			var free := 0
			for turn in 4:
				var side: Vector3 = at + Vector3.FORWARD.rotated(Vector3.UP, turn * PI / 2)
				free += 1 if Map.walkable(side.x, side.z) and sim.Landing.room(space, side, C.ACTOR_RADIUS, [], C.LAYER_WORLD) else 0
			if free == 4: # an open place tells nothing
				continue
			tight += 1
			hero.position = at
			hero.yaw = (x + z) * 0.7
			hero.mount = STEED
			steed.rider = HERO
			steed.position = at
			hero.measure()
			Pets.unseat(sim, hero, false)
			if hero.mount != 0 or not Map.walkable(hero.position.x, hero.position.z) or absf(hero.position.y - at.y) > 0.6 or hero.flat_distance(at) > 1.25 \
					or not sim.Landing.room(space, hero.position, hero.radius, [], C.LAYER_WORLD) or not sim.line_clear(at + Vector3(0, 1.2, 0), hero.position + Vector3(0, 0.6, 0)):
				bad.append(at)
	t.check(tight > 40 and bad.is_empty(), "beside %d walls and edges one gets down onto free ground, not at %s" % [tight, bad])
	# One death, one throw, one saving throw: whatever else hits the steed in the same moment.
	for row: Array in [[2, "thrown"], [20, "down"]]:
		for tripped: bool in [false, true]:
			steed = _again_up(sim)
			sim.take_events()
			_dice(sim, [row[0]])
			if tripped:
				steed.fall_out()
			sim.hurt(steed, 99, false)
			sim._push(steed, Vector3(0, 0, 1.5))
			_step(sim, 3)
			var parted := _of(sim.events, "saddle").filter(func(event: Dictionary) -> bool: return event["data"]["what"] in ["thrown", "down"])
			var rolls := _of(sim.events, "saddle").filter(func(event: Dictionary) -> bool: return event["data"].has("face") and event["data"]["what"] != "down")
			t.check(parted.size() == 1 and parted[0]["data"]["what"] == row[1] and rolls.size() == 1 and hero.prone == (row[1] == "thrown") and hero.mount == 0 and hero.hp == hero.max_hp,
				"the steed dies under him%s: %s, once: %s" % [", stumbling" if tripped else "", row[1], _of(sim.events, "saddle").map(func(event: Dictionary) -> String: return event["data"]["what"])])
	_done(sim)
	t.groups_done += 1


func _again_up(sim: Match) -> Actor:
	var hero: Actor = sim.actors[HERO]
	hero.prone = false
	hero.stands_at = 0
	hero.hp = hero.max_hp
	hero.solid()
	_ready(sim)
	if sim.actors.has(STEED):
		sim._remove(STEED)
	hero.position = Vector3(-8.0, 0, 0.5)
	hero.wish = Vector3.ZERO
	return _ride(sim)


func _gifts() -> void:
	var sim := await _with("paladin", [], 14.0)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	# Celestial: the worst wound beside it.
	_cast(sim, "find_steed", {"aim": hero.position + Vector3(1.2, 0, 0)})
	var steed := _pet(sim, STEED)
	_ready(sim)
	t.check(_cast(sim, "find_steed", {"alt": true}).contains("Лечить некого") and not hero.steed_gift, "nobody is hurt, nothing is spent")
	friend.position = steed.position + Vector3(0, 0, 1.4)
	t.check(_cast(sim, "find_steed", {"alt": true, "target": FRIEND}).contains("и так без ран") and not hero.steed_gift, "the one pointed at is whole")
	steed.hp = 3
	t.check(_cast(sim, "find_steed", {"alt": true, "target": STEED}).contains("Лечить некого") and not hero.steed_gift, "it does not heal itself")
	steed.hp = steed.max_hp
	friend.hp = 20
	friend.position.y = steed.position.y + Reach.RISE + 0.1
	t.check(_cast(sim, "find_steed", {"alt": true, "target": FRIEND}).contains("Лечить некого") and _cast(sim, "find_steed", {"alt": true}).contains("Лечить некого") and not hero.steed_gift, "nor somebody on a ledge above")
	hero.position = steed.position + Vector3(-1.2, 0, 0)
	hero.hp = hero.max_hp - 2
	t.check(Pets.patient(steed.state(), 0, sim.bodies())["id"] == HERO, "who is hurt worse but out of reach does not stand in the way")
	hero.hp = hero.max_hp
	friend.position.y = steed.position.y
	friend.dead = true
	t.check(_cast(sim, "find_steed", {"alt": true, "target": FRIEND}).contains("Лечить некого") and not hero.steed_gift, "nor the dead")
	friend.dead = false
	friend.captured = true
	t.check(_cast(sim, "find_steed", {"alt": true, "target": FRIEND}).contains("Лечить некого") and not hero.steed_gift, "nor a captive")
	friend.captured = false
	_dice(sim, [5, 6])
	t.check(_cast(sim, "find_steed", {"alt": true}) == "" and friend.hp == 33 and hero.steed_gift and hero.attack_ready_at <= sim.tick, "2d8 and the circle: %d" % friend.hp)
	t.check(_cast(sim, "find_steed", {"alt": true}).contains("долгого отдыха"), "once a day")
	# The bond of life: a spell that heals the paladin heals the steed beside him.
	steed.hp = 10
	hero.hp = 10
	Pets.bond(sim, hero, 7)
	t.check(steed.hp == 17, "the same number")
	hero.position = steed.position + Vector3(-3.0, 0, 0)
	Pets.bond(sim, hero, 7)
	t.check(steed.hp == 17, "not from three metres")
	hero.refill()
	t.check(not hero.steed_gift and hero.steed_free, "a long rest brings both back")
	# Fey: both through the world.
	sim._remove(STEED)
	hero.position = Vector3(-8.0, 0, 0.5)
	friend.position = Vector3(-8.0, 0, 6.0)
	hero.steed_free = true
	_ready(sim)
	_cast(sim, "find_steed", {"aim": hero.position + Vector3(1.2, 0, 0), "pick": "fey"})
	_ready(sim)
	sim.command(HERO, "use", {})
	_step(sim, C.STAND_UP_TICKS + 1)
	var from := hero.position
	t.check(_cast(sim, "find_steed", {"alt": true, "aim": from + Vector3(18.5, 0, 0)}) != "" and hero.position == from, "eighteen metres and no more")
	t.check(_cast(sim, "find_steed", {"alt": true, "aim": from + Vector3(12.0, 0, 0)}) == "" and hero.position.distance_to(from) > 10.5 and _pet(sim, STEED).position == hero.position and hero.mount == STEED, "rider and all: %.1f" % hero.position.distance_to(from))
	# Fiend: a glare.
	hero.refill()
	sim._remove(STEED)
	hero.mount = 0
	hero.measure()
	hero.position = Vector3(-8.0, 0, 0.5)
	guard.position = hero.position + Vector3(8, 0, 0)
	_ready(sim)
	_cast(sim, "find_steed", {"aim": hero.position + Vector3(1.2, 0, 0), "pick": "fiend"})
	t.check(_cast(sim, "find_steed", {"alt": true}).contains("врага") and not hero.steed_gift, "a glare wants a foe")
	_dice(sim, [2])
	t.check(_cast(sim, "find_steed", {"alt": true, "target": GUARD}) == "" and guard.has("frightened") and hero.steed_gift, "and he is afraid")
	_step(sim, C.ROUND + 2)
	t.check(not guard.has("frightened"), "for a round")
	_done(sim)
	t.groups_done += 1


# --- the raised ------------------------------------------------------------------------------

func _dead_rise() -> void:
	var sim := await _with("priest", ["animate_dead"], 2.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	sim.game_master("spawn", {"what": "lookout", "place": 0}) # so that the yard is not won yet
	sim.brains.clear()
	t.check(_cast(sim, "animate_dead", {"aim": guard.position}).contains("ни тела"), "the living are not raised")
	guard.set_dead()
	_alarm(sim, true)
	sim.actors[110].hp = 5
	sim.brains[110] = sim.brains[GUARD]
	t.check(_cast(sim, "animate_dead", {"aim": guard.position}).contains("покой"), "a minute of quiet")
	sim.brains.clear()
	var before := int(hero.slots[2])
	hero.position = guard.position + Vector3(-3.1, 0, 0)
	t.check(_cast(sim, "animate_dead", {"aim": guard.position}).contains("ни тела") and hero.slots[2] == before, "three metres")
	hero.position = guard.position + Vector3(-2.9, 0, 0)
	t.check(_cast(sim, "animate_dead", {"aim": guard.position}) == "" and hero.slots[2] == before - 1, "a slot of the third circle")
	var dead := _pet(sim, FIRST_DEAD)
	t.check(dead != null and dead.kind == "zombie" and dead.look == "guard" and dead.hp == 15 and guard.risen and dead.position == guard.position and guard.state().get("risen", false), "the guard gets up, a zombie")
	_ready(sim)
	hero.slot_lock_until = 0
	t.check(_cast(sim, "animate_dead", {"aim": guard.position}) == "" and Pets.owned(sim, HERO).size() == 1 and hero.slots[2] == before - 1, "the same body is not raised twice: that was an order")
	# Bones by the wall.
	hero.position = Following.BONES[0] + Vector3(1.5, 0, 0)
	_ready(sim)
	hero.slot_lock_until = 0
	hero.slots[2] = 2
	t.check(_cast(sim, "animate_dead", {"aim": Following.BONES[0]}) == "" and sim.bones == [0] and _pet(sim, FIRST_DEAD + 1).kind == "skeleton" and _pet(sim, FIRST_DEAD + 1).hp == 13, "bones become a skeleton")
	for place: Vector3 in Following.BONES:
		t.check(Map.walkable(place.x, place.z), "the bones lie where one can walk: %s" % place)
	_done(sim)
	t.groups_done += 1


func _horde(sim: Match, kind: String, at: Vector3) -> Actor:
	var pet := Pets.make(sim, sim.actors[HERO], kind, "guard" if kind == "zombie" else "")
	pet.position = at
	pet.goal = at
	pet.order = "stay"
	return pet


func _dead_obey() -> void:
	var sim := await _with("priest", ["animate_dead"], 12.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	guard.max_hp = 200
	guard.hp = 200
	var zombie := _horde(sim, "zombie", hero.position + Vector3(2, 0, 1))
	var bones := _horde(sim, "skeleton", hero.position + Vector3(2, 0, -1))
	t.check(_cast(sim, "animate_dead", {"target": GUARD, "aim": guard.position}) == "" and zombie.order == "attack" and bones.order == "attack" and hero.bonus_ready_at == sim.tick + C.BONUS_TICKS, "one word, a bonus action, both go")
	t.check(_cast(sim, "animate_dead", {"aim": hero.position}) != "" and zombie.order == "attack", "the next word waits for the next bonus action")
	_step(sim, 40)
	t.check(not _of(sim.events, "shot").is_empty() and _told(sim).get("weapon", "") == "Короткий лук" and _told(sim)["actor"] == bones.id, "the skeleton shoots from afar")
	_step(sim, 200)
	t.check(_of(sim.events, "attack").any(func(event: Dictionary) -> bool: return event["data"]["actor"] == zombie.id and event["data"]["weapon"] == "Удар мертвеца"), "the zombie walks up and strikes")
	# To heel: they only guard themselves.
	_ready(sim)
	t.check(_cast(sim, "animate_dead", {"aim": hero.position}) == "" and zombie.order == "heel" and bones.order == "heel", "back")
	_dice(sim, [15, 4, 1, 1])
	sim.Blows.strike(sim, guard, zombie, "Алебарда", 1, 10, 0, false)
	t.check(_told(sim)["dis"], "who is told nothing dodges")
	zombie.order = "stay"
	_dice(sim, [15, 4, 1, 1])
	sim.Blows.strike(sim, guard, zombie, "Алебарда", 1, 10, 0, false)
	t.check(not _told(sim)["dis"], "on guard they do not")
	# On guard: whoever comes near is met.
	zombie.hp = 15
	guard.position = Vector3(6, 0, 6)
	zombie.position = Vector3(0, 0, 0)
	zombie.goal = zombie.position
	bones.order = "heel"
	sim.take_events()
	_step(sim, 60)
	t.check(_of(sim.events, "attack").is_empty() and zombie.flat_distance(zombie.goal) < 0.5, "the guarded place is quiet")
	guard.position = Vector3(3.0, 0, 0)
	_step(sim, 150)
	t.check(_of(sim.events, "attack").any(func(event: Dictionary) -> bool: return event["data"]["actor"] == zombie.id), "a foe three metres away is not")
	# Eighteen metres for a word.
	_ready(sim)
	hero.position = zombie.position + Vector3(-18.3, 0, 0)
	bones.position = Vector3(-60, 0, 0)
	t.check(_cast(sim, "animate_dead", {"target": GUARD, "aim": guard.position}).contains("далеко") and hero.bonus_ready_at <= sim.tick, "too far to be heard, and nothing is spent")
	_done(sim)
	t.groups_done += 1


func _dead_last() -> void:
	var sim := await _with("priest", ["animate_dead"], 12.0)
	var hero: Actor = sim.actors[HERO]
	var zombie := _horde(sim, "zombie", hero.position + Vector3(2, 0, 1))
	# Undead Fortitude: five and the damage, not from light and not from a critical hit.
	zombie.hp = 5
	_dice(sim, [7])
	zombie.struck_by = "slashing"
	sim.hurt(zombie, 5, false)
	t.check(zombie.hp == 1 and _of(sim.events, "fortitude")[-1]["data"]["dc"] == 10, "seven and three make ten: one hit point is left")
	_dice(sim, [2])
	sim.hurt(zombie, 1, false)
	t.check(zombie.dead and zombie.hp == 0, "five against six: down")
	_step(sim, Pets.ROT + 1)
	t.check(not sim.actors.has(zombie.id), "and then dust")
	for row: Array in [["radiant", false], ["slashing", true]]:
		zombie = _horde(sim, "zombie", hero.position + Vector3(2, 0, 1))
		_dice(sim, [20])
		zombie.struck_by = row[0]
		sim.hurt(zombie, 15, row[1])
		t.check(zombie.dead, "%s, critical %s: no second chance" % row)
	var bones := _horde(sim, "skeleton", hero.position + Vector3(2, 0, -1))
	t.check(Powers.soak(sim, bones, 5, "bludgeoning") == 10 and Powers.soak(sim, bones, 5, "poison") == 0 and bones.struck_by == "poison", "bones break under a hammer and fear no poison")
	Ailments.afflict(sim, bones, "poisoned", GUARD, 600)
	t.check(not bones.has("poisoned"), "nor sickness")
	# No more than the limit.
	for i in Following.HORDE:
		if Pets.owned(sim, HERO, "animate_dead").size() < Following.HORDE:
			_horde(sim, "skeleton", hero.position + Vector3(2, 0, i * 0.3))
	hero.position = Following.BONES[1] + Vector3(-1.2, 0, 0)
	t.check(Pets.owned(sim, HERO).size() == Following.HORDE and _cast(sim, "animate_dead", {"aim": Following.BONES[1]}).contains("не удержать") and hero.slots[2] == 2, "eight are enough")
	# They leave with the player.
	sim.remove_hero(HERO)
	t.check(sim.minds.is_empty() and not sim.actors.has(FIRST_DEAD), "nobody stays without a master")
	_done(sim)
	t.groups_done += 1


# --- saved, restored --------------------------------------------------------------------------

func _kept_with_them() -> void:
	var sim := await _new_match(["paladin", "wizard", "priest", "ranger"])
	var hero: Actor = sim.actors[HERO]
	var steed := _ride(sim)
	sim.actors[2].studied.assign(["find_familiar"])
	_cast(sim, "find_familiar", {"pick": "hawk"}, 2)
	var bones := Pets.make(sim, sim.actors[3], "skeleton", "")
	bones.position = Vector3(0, 0, 0)
	bones.goal = Vector3(0, 0, 3)
	bones.order = "stay"
	sim.bones = [1]
	steed.hp = 7
	hero.steed_gift = true
	t.check(hero.mount == STEED and sim.actors.has(62) and sim.actors.has(230), "the whole menagerie")
	var other := await _new_match(["fighter"])
	other.load_state(bytes_to_var(var_to_bytes(Save.capture(sim))))
	var again: Actor = other.actors[HERO]
	t.check(again.mount == STEED and other.actors[STEED].rider == HERO and other.actors[STEED].hp == 7 and is_equal_approx(again.tall, hero.tall) and again.steed_gift, "a rider is loaded in the saddle")
	t.check(other.actors[62].look == "hawk" and other.actors[230].kind == "skeleton" and other.actors[230].goal == Vector3(0, 0, 3) and other.actors[230].order == "stay" and other.bones == [1] and other.actors.has(C.HOUND_ID + 4), "with everybody else")
	other.paused = false
	_step(other, 90)
	t.check(other.actors[230].flat_distance(Vector3(0, 0, 3)) < 1.6, "who goes on with what was told")
	t.check(Save.capture(other)["bodies"].size() == Save.capture(sim)["bodies"].size(), "nobody twice")
	# The checkpoint: they stand by their masters, whole or as they were.
	sim.mission._save_checkpoint(sim)
	var point: Dictionary = bytes_to_var(var_to_bytes(sim.mission.checkpoint))
	sim.restore(point)
	hero = sim.actors[HERO]
	t.check(hero.mount == 0 and sim.actors[STEED].rider == 0 and sim.actors[STEED].hp == 7 and hero.steed_gift and sim.actors[STEED].position.distance_to(hero.position) < 3.5, "the steed waits beside: %s" % sim.actors[STEED].position)
	t.check(sim.actors[62].look == "hawk" and sim.actors.has(230) and sim.bones == [1] and sim.minds.size() == 4, "and the rest: %s" % [sim.minds.keys()])
	_done(other)
	_done(sim)
	t.groups_done += 1
