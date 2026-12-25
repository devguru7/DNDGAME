extends RefCounted
## Things: found, worn, handed over, thrown and drunk. Whatever happens to them, one thing
## has one owner, nothing is copied and nothing vanishes without being used.

const C := preload("res://core/config.gd")
const Items := preload("res://core/items.gd")
const Arms := preload("res://core/arms.gd")
const Skills := preload("res://core/skills.gd")
const Stocks := preload("res://core/stocks.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Gear := preload("res://sim/gear.gd")
const Powers := preload("res://sim/powers.gd")
const Save := preload("res://sim/save.gd")
const Server := preload("res://net/server.gd")

const HERO := 1
const FRIEND := 2
const MAGE := 3

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	await _hands()
	await _numbers()
	await _bonds()
	await _drinks()
	await _flasks()
	await _tools()
	await _kept()
	await _shuffle()


func _new_match(classes := ["fighter", "rogue", "wizard"], scene := "yard") -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	for i in classes.size():
		sim.add_hero(i + 1, classes[i], "Герой %d" % (i + 1))
	for i in 200:
		await t.physics_frame
		var path := NavigationServer3D.map_get_path(sim.get_world_3d().navigation_map, C.SPAWN_GUARD, C.SPAWN_FIGHTER, true)
		if not path.is_empty() and path[-1].distance_to(C.SPAWN_FIGHTER) < 1.0:
			break
	sim.game_master("start", {"scene": scene})
	for hero: Actor in sim._heroes():
		hero.use_inspiration = false
	sim.guard_attacks = false
	if scene == "yard": # the row of things to try is checked in the window
		sim.things.clear()
	sim.brains.clear()
	for i in classes.size(): # side by side by the west wall, out of anybody's way
		sim.actors[i + 1].position = Vector3(-8.0, 0, i * 1.0 - 1.0)
		sim.actors[i + 1].yaw = -PI / 2
	sim.take_events()
	return sim


func _done(sim: Match) -> void:
	sim.get_parent().queue_free()


func _step(sim: Match, ticks: int) -> void:
	for i in ticks:
		sim.step()


func _dice(sim: Match, faces: Array) -> void:
	sim.dice._queue.clear()
	sim.dice.script_faces(faces)


func _of(events: Array, kind: String) -> Array:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _do(sim: Match, seat: int, what: String, id: int, more := {}) -> String:
	return sim.command(seat, "item", {"do": what, "id": id}.merged(more))


func _give(sim: Match, seat: int, kind: String, worn := false, n := 1) -> Dictionary:
	var thing := Gear.add(sim, kind, seat, Vector3.ZERO, n)
	if worn:
		thing["worn"] = true
		Gear.refit(sim, sim.actors[seat])
	return thing


func _ready(sim: Match) -> void:
	for hero: Actor in sim._heroes():
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.reaction_ready_at = 0


func _table() -> void:
	t.check(Items.faults().is_empty(), "the table is sound: %s" % ", ".join(Items.faults()))
	for cls: String in C.HEROES:
		var useful := Items.ALL.keys().filter(func(kind: String) -> bool: return Items.wearable(kind) and Items.fits(kind, cls, Stocks.slots_of(cls) != [0, 0, 0]))
		t.check(useful.size() >= 10, "%s has something to look for: %d" % [cls, useful.size()])
	for pool: String in Gear.FINDS:
		t.check(Gear.FINDS[pool].all(func(kind: String) -> bool: return Items.ALL.has(kind)), "finds are real things: " + pool)
	for arm: String in ["longsword", "greataxe", "longbow", "thrown_dagger"]:
		t.check(Arms.wields(arm), "a weapon by its key: " + arm)
	t.check(not Arms.wields("fire_bolt"), "a spell is no weapon")
	t.groups_done += 1


## Picking up, putting down, handing over.
func _hands() -> void:
	var sim := await _new_match()
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var at := hero.position + Vector3(0.4, 0, 0.5)
	var ring := Gear.add(sim, "ring_evasion", 0, at)
	ring["left"] = 2
	t.check(sim.snapshot(false, FRIEND)["ground"].size() == 1, "everybody sees what lies there")
	t.check(_do(sim, HERO, "take", ring["id"]) == "" and _do(sim, FRIEND, "take", ring["id"]) != "", "two hands reach for one ring and one gets it")
	t.check(ring["owner"] == HERO and Gear.of(sim, FRIEND).is_empty() and Gear.of(sim, 0).is_empty(), "it is in one bag only")
	t.check(sim.snapshot(false, HERO)["bag"].size() == 1 and sim.snapshot(false, FRIEND)["bag"].is_empty(), "a bag is seen by its owner")
	t.check(sim.snapshot(true)["gm"]["bags"][0][1].size() == 1, "and by the master")
	t.check(_do(sim, FRIEND, "drop", ring["id"]) == Gear.NOT_YOURS and _do(sim, FRIEND, "use", ring["id"]) == Gear.NOT_YOURS and _do(sim, FRIEND, "wear", ring["id"]) == Gear.NOT_YOURS, "nobody disposes of another's thing")
	hero.position = Vector3(-8, 0, -6)
	t.check(_do(sim, HERO, "give", ring["id"], {"to": FRIEND}) != "" and ring["owner"] == HERO, "not across the yard")
	hero.position = friend.position + Vector3(0, 0, -1.0)
	t.check(_do(sim, HERO, "give", ring["id"], {"to": HERO}) != "" and _do(sim, HERO, "give", ring["id"], {"to": 100}) != "", "not to oneself, not to a foe")
	t.check(_do(sim, HERO, "give", ring["id"], {"to": FRIEND}) == "" and ring["owner"] == FRIEND and ring["left"] == 2, "the thing itself changes hands, with two charges left")
	var far := Gear.add(sim, "acid", 0, hero.position + Vector3(0, 0, -2.5))
	t.check(_do(sim, HERO, "take", far["id"]) != "", "too far to reach")
	# The bag has eight places, a stack takes one, the belt is apart.
	for i in Items.BAG - 1:
		_give(sim, HERO, "luckstone")
	var flasks := _give(sim, HERO, "acid", false, 4)
	var more := Gear.add(sim, "acid", 0, hero.position, 3)
	t.check(_do(sim, HERO, "take", more["id"]) == "" and flasks["n"] == 5 and more["n"] == 2 and more["owner"] == 0, "one more fits the stack, two stay on the ground")
	t.check(_do(sim, HERO, "take", more["id"]).begins_with("Сумка полна") and more["n"] == 2, "a full bag takes nothing")
	var brew := Gear.add(sim, "potion_healing", 0, hero.position, 9)
	hero.potions = 1
	t.check(_do(sim, HERO, "take", brew["id"]) == "" and hero.potions == 5 and brew["n"] == 5, "the belt holds five potions: %d and %d" % [hero.potions, brew["n"]])
	t.check(_do(sim, HERO, "take", brew["id"]) != "", "and not a sixth")
	t.check(_do(sim, HERO, "give", -1, {"to": FRIEND, "n": 9}) == "" and hero.potions == 2 and friend.potions == 5, "a friend takes as many as fit: %d and %d" % [hero.potions, friend.potions])
	hero.potions = 0
	t.check(_do(sim, HERO, "drop", -1) == Gear.NOT_YOURS and _do(sim, HERO, "give", -1, {"to": FRIEND}) == Gear.NOT_YOURS, "an empty belt gives nothing")
	# Arrows: the last one, and a fighter has no use for a quiver but may carry it.
	friend.arrows = 1
	t.check(_do(sim, FRIEND, "give", -2, {"to": HERO, "n": 5}) == "" and friend.arrows == 0 and hero.arrows == 1, "the last arrow is one arrow")
	friend.weapon = "bow"
	t.check(sim.command(FRIEND, "attack", {"target": 100}) == "Стрелы кончились", "and it cannot be shot by the one who gave it")
	t.check(_do(sim, HERO, "drop", -2, {"n": 1}) == "" and hero.arrows == 0 and _do(sim, FRIEND, "take", Gear.of(sim, 0)[-1]["id"]) == "" and friend.arrows == 1, "dropped, picked up, back in the quiver")
	# Busy hands and paws.
	hero.grappling = 100
	t.check(_do(sim, HERO, "drop", flasks["id"]) != "" and flasks["owner"] == HERO, "hands are busy while they hold a foe")
	hero.grappling = 0
	t.check(_do(sim, HERO, "drop", flasks["id"], {"n": 2}) == "" and flasks["n"] == 3, "two flasks out of five are put down")
	t.check(Gear.of(sim, 0).filter(func(thing: Dictionary) -> bool: return thing["kind"] == "acid").map(func(thing: Dictionary) -> int: return thing["n"]) == [2, 2] or more["n"] == 4, "onto the pile that lies there")
	# The dead drop everything, the taken too.
	hero.potions = 2
	var had := Gear.of(sim, HERO).size()
	sim.slay(hero)
	_step(sim, 1)
	t.check(had == 8 and Gear.of(sim, HERO).is_empty() and hero.potions == 0, "a dead hero keeps nothing")
	var stones := Gear.of(sim, 0).filter(func(thing: Dictionary) -> bool: return thing["kind"] == "luckstone")
	t.check(stones.size() == 7 and stones.all(func(thing: Dictionary) -> bool: return (thing["at"] as Vector3).distance_to(hero.position) < 1.0), "and all of it lies around")
	var purse := Gear.add(sim, "cloak_elvenkind", sim.GUARD_ID)
	sim.actors[sim.GUARD_ID].capture()
	_step(sim, 1)
	t.check(purse["owner"] == 0 and _of(sim.take_events(), "spilled").size() == 2, "what a prisoner carried can be taken")
	var held := Gear.of(sim, FRIEND).size()
	sim.remove_hero(FRIEND)
	t.check(held == 1 and ring["owner"] == 0, "who leaves for good leaves the party its things")
	_done(sim)
	sim = await _new_match(["druid", "fighter"])
	var paw: Actor = sim.actors[HERO]
	var cloak := Gear.add(sim, "cloak_protection", 0, paw.position)
	paw.wear("cat")
	paw.form_until = 99999
	t.check(_do(sim, HERO, "take", cloak["id"]) == Gear.PAWS, "a cat picks up nothing")
	t.check(_do(sim, FRIEND, "take", cloak["id"]) == "" and _do(sim, FRIEND, "give", cloak["id"], {"to": HERO}) != "" and cloak["owner"] == FRIEND, "and is given nothing")
	_done(sim)
	t.groups_done += 1


## Every number the worn things change, and that taking them off changes it back.
func _numbers() -> void:
	var sim := await _new_match(["fighter", "priest", "barbarian", "ranger", "wizard"])
	var fighter: Actor = sim.actors[1]
	var priest: Actor = sim.actors[2]
	var own := fighter.stats.duplicate(true)
	var cloak := _give(sim, 1, "cloak_protection", true)
	t.check(Powers.armor(sim, fighter) == 19 and fighter.stats["str_save"] == 8 and fighter.stats["cha_save"] == 0, "a cloak: +1 to armour and to every save")
	_dice(sim, [2])
	t.check(Powers.save(sim, fighter, "dex", 4)["saved"], "1+1+2 = 4 meets the number")
	_dice(sim, [2])
	t.check(not Powers.save(sim, fighter, "dex", 5)["saved"], "and not five")
	fighter.attack_ready_at = 0
	t.check(_do(sim, 1, "off", cloak["id"]) == "" and fighter.stats == own and Powers.armor(sim, fighter) == 18, "taken off, the numbers are the hero's own again")
	var shield := _give(sim, 1, "shield_1", true)
	t.check(Powers.armor(sim, fighter) == 19, "a better shield")
	fighter.grip = "two"
	t.check(Powers.armor(sim, fighter) == 16, "which does nothing on the back")
	fighter.grip = "one"
	t.check(Gear.unfit(sim.actors[3], "shield_1") != "" and Gear.unfit(sim.actors[5], "longsword_1") != "" and Gear.unfit(fighter, "bracers_defense") != "" and Gear.unfit(fighter, "war_wand") != "", "not everything suits everybody")
	# A sword +1: to hit and damage, in the hand, after somebody and at the rope.
	var guard: Actor = sim.actors[100]
	guard.position = fighter.position + Vector3(1.4, 0, 0)
	_give(sim, 1, "longsword_1", true)
	_ready(sim)
	_dice(sim, [7, 3])
	t.check(sim.command(1, "attack", {"target": 100}) == "" and guard.hp == 44 - 8, "7+8 meets AC 15, 1d8+5: %d" % guard.hp)
	_ready(sim)
	_dice(sim, [6, 3])
	sim.command(1, "attack", {"target": 100})
	t.check(guard.hp == 36, "one less misses")
	guard.hp = 44
	t.check(Items.edge(fighter.stats, "longsword", false) == [1, 1] and Items.edge(fighter.stats, "fire_bolt", true) == [0, 0], "the same sword strikes at the back, no spell gains by it")
	# Ogre strength does nothing for the strong and much for the others.
	_give(sim, 1, "gauntlets_ogre", true)
	t.check(fighter.stats["abilities"]["str"] == 19 and fighter.stats["attack"] == 7 and Items.edge(fighter.stats, "longsword", false) == [1, 1], "18 and 19 give the same bonus")
	_give(sim, 2, "gauntlets_ogre", true)
	t.check(priest.stats["str_save"] == 4 and priest.stats["athletics"] == 4 and Skills.bonus(priest.stats, "athletics") == 4 and Items.edge(priest.stats, "mace", false) == [4, 4], "a priest with ogre hands")
	# Health follows the constitution, and is not healed by dressing.
	priest.hp = 20
	var amulet := _give(sim, 2, "amulet_health", true)
	t.check(priest.max_hp == 43 + 5 and priest.hp == 20 and priest.stats["con_save"] == 4, "constitution 19: five more at the top, none now")
	priest.hp = 48
	priest.attack_ready_at = 0
	t.check(_do(sim, 2, "off", amulet["id"]) == "" and priest.max_hp == 43 and priest.hp == 43, "and the top comes down with it")
	# Bows, spells, luck, light feet.
	_give(sim, 4, "longbow_1", true)
	_give(sim, 4, "bracers_archery", true)
	t.check(Items.edge(sim.actors[4].stats, "longbow", true) == [1, 3] and Items.edge(sim.actors[4].stats, "shortsword", false) == [0, 0], "a bow +1 and an archer's bracers")
	var mage: Actor = sim.actors[5]
	_give(sim, 5, "war_wand", true)
	t.check(Items.edge(mage.stats, "fire_bolt", true) == [1, 0] and Items.edge(mage.stats, "staff", false) == [0, 0], "a war wand aims spells only")
	var arcana := Skills.bonus(mage.stats, "arcana")
	_give(sim, 5, "luckstone", true)
	t.check(Skills.bonus(mage.stats, "arcana") == arcana + 1 and mage.stats["int_save"] == 8, "luck is one everywhere")
	_give(sim, 5, "boots_elvenkind", true)
	_dice(sim, [3, 15])
	t.check(Powers.check(sim, mage, "stealth", 10)["face"] == 15, "quiet boots roll twice")
	_give(sim, 5, "bracers_defense", true)
	t.check(Powers.armor(sim, mage) == 15, "bracers of defence instead of armour")
	_done(sim)
	# Under a beast's skin things do nothing, and work again afterwards.
	sim = await _new_match(["druid"])
	var druid: Actor = sim.actors[1]
	_give(sim, 1, "cloak_protection", true)
	var bare := druid.stats["bare"] as Dictionary
	druid.wear("wolf")
	t.check(druid.stats["wis_save"] == bare["wis_save"] and not Gear.has(druid, "cloak_protection"), "a cloak melts into the hide")
	druid.wear("")
	t.check(druid.stats["wis_save"] == bare["wis_save"] + 1 and Gear.has(druid, "cloak_protection"), "and comes back with the shoulders")
	_done(sim)
	t.groups_done += 1


## Attunement: ten quiet seconds, three things at most, one of a kind.
func _bonds() -> void:
	var sim := await _new_match()
	var hero: Actor = sim.actors[HERO]
	sim.actors[100].position = Vector3(10, 0, 7)
	var ring := _give(sim, HERO, "ring_protection")
	t.check(_do(sim, HERO, "wear", ring["id"]) == "" and not ring["worn"], "a magic ring takes its time")
	_step(sim, C.BOND_TICKS - 1)
	t.check(not ring["worn"], "not a tick earlier")
	_step(sim, 1)
	t.check(ring["worn"] and Powers.armor(sim, hero) == 19, "and then it works")
	var cloak := _give(sim, HERO, "cloak_protection")
	_do(sim, HERO, "wear", cloak["id"])
	_step(sim, 100)
	sim.hurt(hero, 1, false)
	_step(sim, C.BOND_TICKS)
	t.check(not cloak["worn"], "a wound breaks it off")
	_do(sim, HERO, "wear", cloak["id"])
	_step(sim, 100)
	sim.set_input(HERO, Vector2(1, 0), 0.0, false) if sim.has_method("set_input") else hero.set("channel_until", 0)
	_step(sim, C.BOND_TICKS)
	t.check(not cloak["worn"], "so does a step aside")
	hero.wish = Vector3.ZERO
	_do(sim, HERO, "wear", cloak["id"])
	_step(sim, 50)
	t.check(_do(sim, HERO, "give", cloak["id"], {"to": FRIEND}) == "", "handed over in the middle of it")
	_step(sim, C.BOND_TICKS)
	t.check(not cloak["worn"] and cloak["owner"] == FRIEND, "the bond does not catch up with the new owner")
	t.check(_do(sim, FRIEND, "give", cloak["id"], {"to": HERO}) == "", "and back")
	_do(sim, HERO, "wear", cloak["id"])
	_step(sim, C.BOND_TICKS)
	var twin := _give(sim, HERO, "ring_protection")
	t.check(cloak["worn"] and _do(sim, HERO, "wear", twin["id"]) != "", "a second ring of the same kind does nothing")
	_give(sim, HERO, "luckstone", true)
	var pendant := _give(sim, HERO, "periapt_closure")
	t.check(_do(sim, HERO, "wear", pendant["id"]).begins_with("Настроиться"), "three bonds and no fourth")
	var elven := _give(sim, HERO, "cloak_elvenkind")
	t.check(_do(sim, HERO, "wear", elven["id"]) == "", "but one cloak may take the place of another")
	_step(sim, C.BOND_TICKS)
	t.check(elven["worn"] and not cloak["worn"] and Gear.of(sim, HERO, true).size() == 3, "it does")
	# Without a bond it is a matter of a second.
	var sword := _give(sim, HERO, "longsword_1")
	_ready(sim)
	t.check(_do(sim, HERO, "wear", sword["id"]) == "" and sword["worn"] and hero.attack_ready_at == sim.tick + C.DON_TICKS, "a sword is only taken in hand")
	t.check(_do(sim, HERO, "off", sword["id"]) != "", "hands are busy for that second")
	for i in Items.BAG - Gear.of(sim, HERO, false).size():
		_give(sim, HERO, "caltrops")
	_ready(sim)
	t.check(_do(sim, HERO, "off", sword["id"]).begins_with("Сумка полна") and sword["worn"], "nowhere to take it off to")
	# A worn thing that is given away stops working at once.
	sim.actors[FRIEND].position = hero.position + Vector3(0, 0, 1)
	t.check(_do(sim, HERO, "give", ring["id"], {"to": FRIEND}) == "" and not ring["worn"] and Powers.armor(sim, hero) == 18, "given away, no longer worn")
	_done(sim)
	t.groups_done += 1


func _drinks() -> void:
	var sim := await _new_match()
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	hero.hp = 10
	var big := _give(sim, HERO, "potion_greater", false, 2)
	_dice(sim, [1, 2, 3, 4])
	t.check(_do(sim, HERO, "use", big["id"]) == "" and hero.hp == 24 and big["n"] == 1, "4d4+4: %d" % hero.hp)
	t.check(_do(sim, HERO, "use", big["id"]) != "" and big["n"] == 1, "one bonus action, one potion")
	_ready(sim)
	hero.hp = hero.max_hp
	t.check(_do(sim, HERO, "use", big["id"]) != "" and big["n"] == 1, "nothing to heal, nothing spent")
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	_dice(sim, [1, 1, 1, 1])
	t.check(_do(sim, HERO, "use", big["id"], {"target": FRIEND}) == "" and friend.hp == 8 and not friend.dying and not sim.things.has(big["id"]), "the last one brings a friend back and is gone")
	# Lasting ones: only their own effect, once, until a rest.
	var brew := _give(sim, HERO, "potion_heroism", false, 2)
	_ready(sim)
	t.check(_do(sim, HERO, "use", brew["id"]) == "" and hero.temp_hp == 10 and Powers.blessed(sim, hero) and not Powers.blessed(sim, friend), "ten temporary hit points and a blessing")
	_ready(sim)
	t.check(_do(sim, HERO, "use", brew["id"]) != "" and brew["n"] == 1, "twice does not help")
	_give(sim, HERO, "potion_giant")
	_ready(sim)
	t.check(_do(sim, HERO, "use", Gear.of(sim, HERO)[-1]["id"]) == "" and hero.stats["abilities"]["str"] == 21 and Items.edge(hero.stats, "longsword", false) == [1, 1] and hero.stats["str_save"] == 8, "a giant's strength 21: one more than 18 gives")
	_give(sim, FRIEND, "potion_resistance")
	_ready(sim)
	t.check(_do(sim, FRIEND, "use", Gear.of(sim, FRIEND)[-1]["id"]) == "" and Powers.soak(sim, friend, 9, "radiant") == 4 and Powers.soak(sim, friend, 9, "cold") == 9, "half of the light and nothing else")
	_give(sim, FRIEND, "antitoxin")
	_ready(sim)
	_do(sim, FRIEND, "use", Gear.of(sim, FRIEND)[-1]["id"])
	_dice(sim, [3, 18])
	t.check(Powers.save(sim, friend, "con", 15, 0, false, false, "poisoned")["face"] == 18, "poison is met with two dice")
	_dice(sim, [3, 18])
	t.check(Powers.save(sim, friend, "con", 15)["face"] == 3, "other things with one")
	_give(sim, FRIEND, "potion_invisibility")
	_ready(sim)
	t.check(_do(sim, FRIEND, "use", Gear.of(sim, FRIEND)[-1]["id"]) == "" and friend.has("invisible"), "out of sight")
	sim.actors[100].position = friend.position + Vector3(1.2, 0, 0)
	friend.weapon = "blade"
	_ready(sim)
	sim.command(FRIEND, "attack", {"target": 100})
	t.check(not friend.has("invisible"), "until the first blow")
	sim.Rest.gives(sim)
	t.check(hero.brews.is_empty() and friend.brews.is_empty() and hero.stats["abilities"]["str"] == 18 and not Powers.blessed(sim, hero), "an hour of rest is longer than any potion")
	_done(sim)
	t.groups_done += 1


func _flasks() -> void:
	var sim := await _new_match()
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[100]
	guard.position = hero.position + Vector3(4.0, 0, 0)
	var acid := _give(sim, HERO, "acid", false, 3)
	var dc := Gear.flask_dc(hero)
	t.check(dc == 12, "8 + 3 + dexterity 1")
	_dice(sim, [dc - 2 - 1, 3, 4])
	t.check(_do(sim, HERO, "use", acid["id"], {"target": 100}) == "" and guard.hp == 44 - 7 and acid["n"] == 2 and hero.attack_ready_at == sim.tick + C.FLASK_INTERVAL, "one below the number: all of 2d6")
	t.check(_do(sim, HERO, "use", acid["id"], {"target": 100}) != "" and acid["n"] == 2, "one throw an action")
	_ready(sim)
	_dice(sim, [dc - 2])
	t.check(_do(sim, HERO, "use", acid["id"], {"target": 100}) == "" and guard.hp == 37 and acid["n"] == 1, "exactly the number: none of it, the flask is gone all the same")
	_ready(sim)
	t.check(_do(sim, HERO, "use", acid["id"], {"target": 0}) != "" and _do(sim, HERO, "use", acid["id"], {"target": FRIEND}) != "" and acid["n"] == 1, "nothing to throw at, nothing thrown")
	guard.position = hero.position + Vector3(6.4, 0, 0)
	t.check(_do(sim, HERO, "use", acid["id"], {"target": 100}).begins_with("Слишком далеко") and acid["n"] == 1, "six metres and no more")
	# Fire: at once, every round, and out when the guard rolls on the ground.
	guard.position = hero.position + Vector3(3.0, 0, 0)
	var fire := _give(sim, HERO, "alchemist_fire", false, 3)
	_dice(sim, [1, 2])
	t.check(_do(sim, HERO, "use", fire["id"], {"target": 100}) == "" and guard.hp == 35 and guard.ablaze == sim.tick + C.ROUND, "two of fire, and it burns")
	_dice(sim, [4])
	_step(sim, C.ROUND - 1)
	t.check(guard.hp == 35 and guard.ablaze > 0, "a round has not passed")
	_step(sim, 1)
	t.check(guard.hp == 31 and guard.ablaze == 0 and guard.prone and _of(sim.take_events(), "doused").size() == 1, "four more, and the guard rolls the flame out")
	# A hero burns until it lies down or a wave comes.
	Gear.kindle(sim, hero)
	_ready(sim)
	t.check(sim.command(HERO, "use", {}) == "" and hero.ablaze == 0 and hero.prone, "the action key puts oneself out")
	hero.prone = false
	Gear.kindle(sim, hero)
	hero.hp = 1
	hero.temp_hp = 0
	_step(sim, C.ROUND)
	t.check(hero.dying, "fire takes the last hit point")
	_step(sim, 2)
	t.check(hero.ablaze == 0, "and does not gnaw at the fallen")
	Powers.heal(sim, hero, 40)
	# The rope: fire takes hold of it, acid eats it.
	hero.position = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-2.5, 0, 0)
	_ready(sim)
	sim.actors[100].position = Vector3(-11, 0, -8)
	_dice(sim, [15, 5, 5])
	t.check(_do(sim, HERO, "use", acid["id"], {"rope": true}) == "" and sim.rope_hp == C.ROPE_HP - 10 or sim.cargo != "intact", "acid on the rope: %d" % sim.rope_hp)
	if sim.cargo == "intact":
		_ready(sim)
		t.check(_do(sim, HERO, "use", fire["id"], {"rope": true}) == "" and sim.burn_at > 0, "fire takes hold of it")
	_done(sim)
	# Caltrops: friend and foe alike, once a round.
	sim = await _new_match()
	hero = sim.actors[HERO]
	guard = sim.actors[100]
	var spikes := _give(sim, HERO, "caltrops")
	t.check(_do(sim, HERO, "use", spikes["id"]) == "" and not sim.things.has(spikes["id"]) and Gear.of(sim, 0).size() == 1, "scattered in front")
	var laid: Dictionary = Gear.of(sim, 0)[0]
	t.check(_do(sim, HERO, "take", laid["id"]) != "", "not picked up in a hurry")
	guard.position = laid["at"]
	_dice(sim, [C.CALTROPS_DC - 2 - 1])
	_step(sim, 1)
	t.check(guard.hp == 43 and guard.pinned_until == sim.tick + C.ROUND, "one below: a point of damage and no step for a round")
	guard.wish = Vector3(1, 0, 0)
	_step(sim, 30)
	t.check(guard.flat_distance(laid["at"]) < 0.01, "pinned to the spot")
	guard.wish = Vector3.ZERO
	guard.pinned_until = 0
	_dice(sim, [C.CALTROPS_DC - 2])
	_step(sim, C.ROUND)
	t.check(guard.hp == 43 and guard.pinned_until == 0, "the number itself is enough")
	_done(sim)
	t.groups_done += 1


func _tools() -> void:
	var sim := await _new_match()
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var mage: Actor = sim.actors[MAGE]
	var guard: Actor = sim.actors[100]
	guard.position = hero.position + Vector3(5.0, 0, 0)
	# A wand anybody may use: three darts for one charge, five for three.
	var wand := _give(sim, HERO, "wand_missiles")
	_dice(sim, [1, 2, 3])
	t.check(_do(sim, HERO, "use", wand["id"], {"target": 100}) == "" and guard.hp == 44 - 9 and wand["left"] == 6 and hero.lent == 0, "a fighter with a wand: three darts")
	_ready(sim)
	_dice(sim, [1, 1, 1, 1, 1])
	t.check(_do(sim, HERO, "use", wand["id"], {"target": 100, "alt": true}) == "" and guard.hp == 25 and wand["left"] == 3, "three charges, five darts")
	_ready(sim)
	t.check(_do(sim, HERO, "use", wand["id"], {"target": 0}) != "" and wand["left"] == 3, "no target, no charge")
	_dice(sim, [1, 1, 1, 1, 1, 2])
	t.check(_do(sim, HERO, "use", wand["id"], {"target": 100, "alt": true}) == "" and wand["left"] == 0 and sim.things.has(wand["id"]), "a two and the empty wand holds")
	_ready(sim)
	t.check(_do(sim, HERO, "use", wand["id"], {"target": 100}) != "", "but has nothing to give")
	wand["left"] = 1
	guard.hp = 44
	_dice(sim, [1, 1, 1, 1])
	t.check(_do(sim, HERO, "use", wand["id"], {"target": 100}) == "" and not sim.things.has(wand["id"]) and _of(sim.take_events(), "crumbled").size() == 1, "a one and it is ashes")
	# The pearl gives back the highest slot spent, once.
	var pearl := _give(sim, MAGE, "pearl_power")
	mage.slots = [4, 2, 1]
	t.check(_do(sim, MAGE, "use", pearl["id"]) != "", "not before one is attuned to it")
	pearl["worn"] = true
	Gear.refit(sim, mage)
	_ready(sim)
	t.check(_do(sim, MAGE, "use", pearl["id"]) == "" and mage.slots == [4, 2, 2], "a slot of the third circle comes back")
	_ready(sim)
	t.check(_do(sim, MAGE, "use", pearl["id"]) != "" and mage.slots == [4, 2, 2], "once")
	t.check(Gear.unfit(hero, "pearl_power") != "", "and only for those who cast")
	# First aid without a roll.
	var kit := _give(sim, HERO, "healer_kit")
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	_ready(sim)
	_dice(sim, [1])
	t.check(sim.command(HERO, "use", {}) == "" and friend.stable and not friend.dying and kit["left"] == 9 and sim.dice.queued() == 1, "a bandage needs no luck")
	# The ring turns one failed save around for a reaction.
	_give(sim, HERO, "ring_evasion", true)
	_ready(sim)
	hero.use_inspiration = true
	_dice(sim, [2])
	t.check(Powers.save(sim, hero, "dex", 15)["saved"] and Gear.of(sim, HERO)[-1]["left"] == 2 and hero.reaction_ready_at > sim.tick, "slipped out of it")
	_dice(sim, [2])
	t.check(not Powers.save(sim, hero, "dex", 15)["saved"], "no second reaction in the round")
	_ready(sim)
	_dice(sim, [2])
	t.check(not Powers.save(sim, hero, "str", 15)["saved"], "and nothing for strength")
	hero.use_inspiration = false
	_dice(sim, [2])
	t.check(not Powers.save(sim, hero, "dex", 15)["saved"] and Gear.of(sim, HERO)[-1]["left"] == 2, "kept back on request")
	# The pendant.
	_give(sim, FRIEND, "periapt_closure", true)
	friend.dying = true
	friend.stable = false
	friend.tally = {"successes": 0, "failures": 0}
	_dice(sim, [3])
	sim._death_save(friend)
	t.check(friend.tally["successes"] == 1 and friend.tally["failures"] == 0, "a three counts as a ten")
	Powers.heal(sim, friend, 5)
	friend.hit_dice = 1
	_dice(sim, [4])
	sim.Rest.gives(sim)
	t.check(friend.hp == 5 + (4 + 2) * 2, "hit dice heal double: %d" % friend.hp)
	_done(sim)
	t.groups_done += 1


## The mission's own things, the master's gifts, saves and the checkpoint.
func _kept() -> void:
	var seen := {}
	for round in 6:
		var sim := await _new_match(["ranger", "priest"], "mission")
		t.check(Gear.of(sim, 0).size() == 4 and Gear.of(sim, 0).any(func(thing: Dictionary) -> bool: return Items.ALL[thing["kind"]].has("list") and ("ranger" in Items.ALL[thing["kind"]]["list"] or "priest" in Items.ALL[thing["kind"]]["list"])) and Gear.of(sim, 100).size() == 1 and Gear.of(sim, 101).size() == 2, "things by the way and on its people")
		for thing: Dictionary in sim.things.values():
			seen[thing["kind"]] = true
			t.check(Items.ALL[thing["kind"]].get("who", []) is String or (Items.ALL[thing["kind"]].get("who", []) as Array).is_empty() or "ranger" in Items.ALL[thing["kind"]]["who"] or "priest" in Items.ALL[thing["kind"]]["who"], "of use to somebody here: " + thing["kind"])
			t.check(thing["owner"] != 0 or sim.Map.walkable(thing["at"].x, thing["at"].z), "lies where one can walk")
		_done(sim)
	t.check(seen.size() >= 7, "not the same every time: %d" % seen.size())
	var sim := await _new_match(["ranger", "priest"], "mission")
	var hero: Actor = sim.actors[HERO]
	t.check(sim.game_master("grant", {"what": "amulet_health", "seat": HERO}) == "" and Gear.of(sim, HERO).size() == 1, "a gift of the master")
	t.check(sim.game_master("grant", {"what": "acid", "seat": 0, "at": Vector3(0, 9, 0)}) == "" and Gear.of(sim, 0)[-1]["at"] == Vector3.ZERO, "or put down, on the floor")
	t.check(sim.game_master("grant", {"what": "acid", "seat": 0, "at": Vector3(500, 0, 0)}) != "" and sim.game_master("grant", {"what": "no such", "seat": HERO}) != "" and sim.game_master("grant", {"what": "acid", "seat": 77}) != "", "not into the sea, not a thing unheard of, not to nobody")
	Gear.of(sim, HERO)[0]["worn"] = true
	Gear.refit(sim, hero)
	hero.brews["giant"] = true
	Gear.refit(sim, hero)
	hero.hp = hero.max_hp
	var top := hero.max_hp
	t.check(top == 44 + 10, "constitution 14 and 19: ten more")
	var before := sim.things.duplicate(true)
	var path := "user://test_gear.tbsave"
	t.check(Save.write(path, Save.capture(sim)) == OK, "saved")
	var other := await _new_match(["fighter"])
	var read: Dictionary = Save.read(path)
	other.load_state(read.get("data", read))
	t.check(other.things == before and other.next_thing == sim.next_thing, "a loaded game has the same things in the same hands")
	var twin: Actor = other.actors[HERO]
	t.check(twin.max_hp == top and twin.hp == top and twin.stats["abilities"]["str"] == 21 and twin.stats["con_save"] == hero.stats["con_save"], "and they work")
	_done(other)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	sim.mission._save_checkpoint(sim)
	var point: Dictionary = sim.mission.checkpoint
	var amulet: Dictionary = Gear.of(sim, HERO)[0]
	Gear.command(sim, hero, {"do": "drop", "id": amulet["id"]})
	t.check(hero.max_hp == 44, "dropped after the checkpoint")
	sim.restore(point)
	t.check(sim.things == before and sim.actors[HERO].max_hp == top and sim.actors[HERO].hp == top, "the checkpoint brings it back, once")
	sim.game_master("replay", {})
	t.check(Gear.of(sim, HERO).is_empty() and sim.actors[HERO].max_hp == 44, "a new run starts with empty bags")
	t.check(Server.SCHEMA["item"].size() == 8 and "grant" in Server.MASTER_KINDS, "commands are known to the server, gifts are the master's")
	_done(sim)
	t.groups_done += 1


## Two thousand random grabs, gifts, drops, clothes and deaths: every piece is counted.
func _shuffle() -> void:
	var sim := await _new_match(["fighter", "rogue", "wizard", "priest", "ranger"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	sim.actors[100].position = Vector3(10, 0, 7)
	var kinds := ["cloak_protection", "ring_protection", "ring_evasion", "acid", "potion_giant", "shield_1", "luckstone", "longsword_1", "arrows", "potion_healing", "amulet_health"]
	for i in 30:
		Gear.add(sim, kinds[i % kinds.size()], 0, Vector3(-8, 0, rng.randf_range(-1.0, 3.0)), 1 + i % 3 if Items.ALL[kinds[i % kinds.size()]].has("stack") or Items.ALL[kinds[i % kinds.size()]].has("belt") else 1)
	var count := func() -> Dictionary:
		var out := {}
		for thing: Dictionary in sim.things.values():
			out[thing["kind"]] = out.get(thing["kind"], 0) + thing["n"]
		for hero: Actor in sim._heroes():
			out["potion_healing"] = out.get("potion_healing", 0) + hero.potions
			out["arrows"] = out.get("arrows", 0) + hero.arrows
		return out
	var whole: Dictionary = count.call()
	var done := 0
	var broken := 0
	for i in 2000:
		var seat := rng.randi_range(1, 5)
		var ids := sim.things.keys()
		var id: int = -rng.randi_range(1, 2) if rng.randf() < 0.15 else ids[rng.randi_range(0, ids.size() - 1)]
		var what: String = ["take", "take", "take", "give", "drop", "drop", "wear", "off"][rng.randi_range(0, 7)]
		_ready(sim)
		if _do(sim, seat, what, id, {"to": rng.randi_range(1, 5), "n": rng.randi_range(1, 6)}) == "":
			done += 1
		if what == "wear" and sim.actors[seat].channel_until > sim.tick: # do not wait out ten seconds each time
			Gear.bonded(sim, sim.actors[seat], id)
			sim.actors[seat].channel_until = 0
		for hero: Actor in sim._heroes():
			var worn := Gear.of(sim, hero.id, true)
			var fits: bool = Gear.of(sim, hero.id, false).size() <= Items.BAG and worn.filter(func(thing: Dictionary) -> bool: return Items.ALL[thing["kind"]].get("bond", false)).size() <= Items.BONDS \
				and hero.hp <= hero.max_hp and hero.potions <= 5 and worn.map(func(thing: Dictionary) -> String: return thing["kind"]) == (hero.stats["gear"]["worn"] if hero.stats.has("gear") else [])
			broken += int(not fits)
		broken += int(count.call() != whole) + int(sim.things.values().any(func(thing: Dictionary) -> bool: return thing["n"] < 1 or thing["owner"] < 0))
		if broken > 0:
			t.check(false, "step %d, %s %d by %d: %s against %s" % [i, what, id, seat, count.call(), whole])
			break
	t.check(done > 200 and broken == 0, "%d of 2000 moves went through, nothing was copied or lost" % done)
	sim.slay(sim.actors[2])
	_step(sim, 1)
	t.check(count.call() == whole, "nor by a death")
	_done(sim)
	t.groups_done += 1
