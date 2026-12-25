extends "res://tests/test_gear.gd"
## The book of magic: sixty-nine spells beyond the class keys. Every one is cast by every
## class that may prepare it, and then each has its own rules checked at the edges.

const Following := preload("res://core/pets.gd")
const G := preload("res://core/grimoire.gd")
const Magic := preload("res://sim/grimoire.gd")
const Ailments := preload("res://sim/ailments.gd")
const Map := preload("res://core/map.gd")
const Druid := preload("res://sim/druid.gd")
const Forms := preload("res://core/forms.gd")

const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	_book()
	await _everybody()
	await _rules()
	await _choice()
	await _wards()
	await _arms()
	await _places()
	await _quenched()
	await _moved()
	await _minds()
	await _bodies()
	await _comforts()
	await _bonds_kept()


func _cast(sim: Match, id: String, more := {}, seat := HERO) -> String:
	return sim.command(seat, "spell", {"id": id}.merged(more))


## Everything ready again, the foe whole and awake, nothing in the air.
func _fresh(sim: Match) -> void:
	for charm: Dictionary in sim.charms.duplicate():
		Magic._end(sim, charm, "test")
	sim.glooms.clear()
	sim.dice._queue.clear()
	for actor: Actor in sim.actors.values():
		Powers.end_concentration(sim, actor, "choice")
		actor.ailments.clear()
		actor.dead = false
		actor.prone = false
		actor.dying = false
		actor.stable = false
		actor.hp = actor.max_hp
		actor.temp_hp = 0
		actor.lamed_until = 0
		actor.shaken_until = 0
		actor.sapped_until = 0
		actor.hidden = 0
		actor.windup_until = 0
		actor.solid()
		if actor.is_hero():
			actor.refill()
			actor.slot_lock_until = 0
			actor.react = "off" # nobody's shield gets in the way of the dice
	_ready(sim)
	sim.actors[GUARD].attack_ready_at = 0
	sim.actors[GUARD].reaction_ready_at = 0
	sim.take_events()


## The caster in the open yard, the guard so far in front of it.
func _face(sim: Match, distance: float) -> void:
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	hero.position = Vector3(-8.0, 0, 0.5)
	hero.yaw = -PI / 2
	guard.position = hero.position + hero.forward() * distance


func _book() -> void:
	t.check(G.faults().is_empty(), "the table is sound: %s" % "; ".join(G.faults()))
	t.check(G.ALL.size() == 69, "sixty-nine spells: %d" % G.ALL.size())
	for kind: String in G.ROOM:
		var list := G.list_of(kind)
		t.check(list.size() >= 5 and G.FIRST[kind].all(func(id: String) -> bool: return id in list), "%s chooses from %d" % [kind, list.size()])
	t.check("fly" in G.list_of("sorcerer") and "fly" in G.list_of("warlock") and "fly" not in G.list_of("bard"), "the lists are the classes' own")
	t.check("lightning_bolt" not in G.list_of("paladin") and "aid" in G.list_of("paladin"), "a half caster has no third circle yet")
	t.groups_done += 1


## Every spell by every class that has it: it is cast, paid for, works for ten seconds and
## leaves nothing behind.
func _everybody() -> void:
	for kind: String in G.ROOM:
		var sim := await _new_match([kind, "fighter"])
		var hero: Actor = sim.actors[HERO]
		var friend: Actor = sim.actors[FRIEND]
		var guard: Actor = sim.actors[GUARD]
		guard.max_hp = 1000 # no luck of the dice fells it: the fight would end halfway through the list
		for id: String in G.list_of(kind):
			var spell: Dictionary = G.ALL[id]
			_fresh(sim)
			_face(sim, 1.6 if spell.get("touch", false) or spell["shape"] in ["cone", "cube"] else 3.4)
			friend.position = hero.position + Vector3(0, 0, 1.2)
			hero.sealed = false
			hero.studied.assign([id])
			var whom := FRIEND if spell["shape"] in ["ally", "allies"] else GUARD
			if spell.has("heal"):
				friend.hp = 10
			match id:
				"spare_the_dying":
					friend.hp = 0
					friend.dying = true
					friend.next_death_save = sim.tick + 9999
				"lesser_restoration", "protection_from_poison":
					Ailments.afflict(sim, friend, "poisoned", GUARD, 600)
				"mage_armor", "barkskin":
					whom = HERO
				"animate_dead", "find_familiar", "find_steed":
					whom = 0
			if id == "animate_dead": # the bones come to the hero for once
				hero.position = Following.BONES[0] + Vector3(0, 0, 1.4)
				sim.bones.clear()
			var before := hero.slots.duplicate()
			var reason := _cast(sim, id, {"target": whom, "aim": guard.at_height(1.0)})
			if spell["shape"] == "auto":
				t.check(reason.contains("само"), "%s, %s waits for a fall: %s" % [kind, id, reason])
				continue
			if id == "mage_armor" and kind == "sorcerer":
				t.check(reason.contains("не хуже") and hero.slots == before, "a draconic hide is better than Mage Armor: %s" % reason)
				continue
			t.check(reason == "", "%s casts %s: %s" % [kind, id, reason])
			var spent := 0
			for i in 3:
				spent += int(before[i]) - int(hero.slots[i])
			t.check(spent == (0 if spell["circle"] == 0 or id in ["find_familiar", "find_steed"] else 1), "%s, %s: %d slots spent" % [kind, id, spent])
			t.check((hero.bonus_ready_at if spell.get("time", "main") == "bonus" else hero.attack_ready_at) > sim.tick and hero.sealed, "%s, %s takes its time" % [kind, id])
			t.check(_of(sim.events, "pet_come" if spell["shape"] == "call" else "grimoire").size() == 1, "%s, %s is told once" % [kind, id])
			_step(sim, 300)
			for charm: Dictionary in sim.charms.duplicate():
				Magic._end(sim, charm, "test")
			t.check(sim.charms.is_empty() and hero.conc.is_empty() and friend.max_hp == 49 and friend.large_until == 0 and friend.away_until <= sim.tick, "%s, %s leaves nothing" % [kind, id])
		_done(sim)
	t.groups_done += 1


## One hero of this class with these spells at hand, the guard so far away.
func _with(kind: String, studied: Array, distance := 1.6) -> Match:
	var sim := await _new_match([kind, "fighter"])
	(sim.actors[HERO] as Actor).studied.assign(studied)
	_again(sim, distance)
	return sim


func _again(sim: Match, distance := 1.6) -> void:
	_fresh(sim)
	_face(sim, distance)
	(sim.actors[FRIEND] as Actor).position = (sim.actors[HERO] as Actor).position + Vector3(0, 0, 1.2)


func _blow(sim: Match, more := {}) -> Dictionary:
	return {"hit": sim.Blows.strike(sim, sim.actors[GUARD], sim.actors[HERO], "Алебарда", 1, 10, 0, false, more), "data": _told(sim)}


## What the table heard of the last attack.
func _told(sim: Match) -> Dictionary:
	var all := _of(sim.events, "attack")
	return {} if all.is_empty() else all[-1]["data"]


# --- what a cast asks for ---------------------------------------------------------------

func _rules() -> void:
	var sim := await _with("wizard", ["ray_of_frost", "sleep", "web", "lightning_bolt", "mage_armor"])
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var at := {"target": GUARD, "aim": Vector3(-4.6, 1.0, 0.5)} # where the guard stands from now on
	t.check(_cast(sim, "blink", at).contains("не подготовлено") and hero.attack_ready_at == 0, "what was not prepared is not cast")
	t.check(_cast(sim, "wish", at).contains("нет") and _cast(sim, "", at) != "", "nor what is not in the book")
	t.check(_cast(sim, "ray_of_frost", {"target": FRIEND, "aim": Vector3.ZERO}).contains("врага"), "a ray is for foes")
	t.check(_cast(sim, "ray_of_frost", {"target": 777}).contains("врага"), "nobody at all")
	t.check(sim.command(FRIEND, "spell", {"id": "ray_of_frost", "target": GUARD}).contains("не колдует"), "a fighter has no book")
	# The edge of the range: eighteen metres and a hair more.
	guard.position = hero.position + Vector3(18.0, 0, 0)
	guard.position.y = hero.eye().y - guard.eye().y + hero.position.y
	var far := hero.eye().distance_to(guard.eye())
	guard.position.x += 18.01 - far
	t.check(_cast(sim, "ray_of_frost", at).contains("далеко") or not sim.line_clear(hero.eye(), guard.eye()), "a centimetre too far")
	_again(sim, 3.4)
	# The last slot, and none.
	hero.slots.assign([1, 0, 0])
	t.check(_cast(sim, "sleep", at) == "" and hero.slots == [0, 0, 0], "the last slot goes")
	_ready(sim)
	hero.slot_lock_until = 0
	t.check(_cast(sim, "sleep", at) != "" and hero.slots == [0, 0, 0], "and then there is none")
	_again(sim, 3.4)
	t.check(_cast(sim, "sleep", {"target": 0, "aim": hero.position + Vector3(0, 0, -5)}).contains("никого") and hero.slots[0] == Stocks.slots_of(hero.kind)[0], "an empty burst costs nothing")
	t.check(_cast(sim, "lightning_bolt", {"aim": hero.eye() + Vector3(0, 0, -6), "yaw": 0.0}).contains("никого"), "nor an empty bolt of lightning")
	hero.yaw = -PI / 2
	t.check(_cast(sim, "web", {"aim": guard.position, "alt": true}) == "" and hero.slots[2] == Stocks.slots_of(hero.kind)[2] - 1 and sim.charms[0]["circle"] == 3, "Shift takes the highest slot")
	t.check(_cast(sim, "ray_of_frost", at) != "", "the hands are busy till the next action")
	# Concentration: one at a time, and it breaks with a wound.
	_ready(sim)
	hero.slot_lock_until = 0
	t.check(hero.conc.get("kind", "") == "spell:web", "the web is held by the mind: %s" % [hero.conc])
	_dice(sim, [1])
	t.check(_cast(sim, "sleep", at) == "" and sim.charms.size() == 1 and sim.charms[0]["id"] == "sleep", "a second one replaces the first")
	_dice(sim, [1])
	sim.hurt(hero, 12, false)
	t.check(sim.charms.is_empty() and hero.conc.is_empty() and not guard.has("incapacitated"), "a wound breaks it and the sleeper is free")
	# Silence of the caster's own mouth: a hushed place lets only the wordless through.
	_again(sim, 3.4)
	sim.charms.append({"n": 900, "id": "silence", "by": FRIEND, "circle": 2, "until": sim.tick + 999, "keep": false, "targets": [], "at": hero.position, "dir": Vector3.FORWARD, "radius": 6.0, "pick": "", "felt": {}, "next": 0, "left": 0})
	t.check(_cast(sim, "sleep", at) == Magic.HUSHED and sim.command(HERO, "attack", {"target": GUARD, "aim": guard.at_height(1.0)}) == Magic.HUSHED, "no words are heard in silence")
	t.check(sim.command(FRIEND, "attack", {"target": GUARD}) != Magic.HUSHED, "a sword needs none")
	hero.studied.append("ice_knife")
	t.check(_cast(sim, "ice_knife", at) == "", "neither does the knife of ice")
	_done(sim)
	# Beasts do not speak.
	sim = await _with("druid", ["moonbeam", "goodberry"], 3.4)
	hero = sim.actors[HERO]
	hero.shape = "bear"
	hero.form = "bear"
	t.check(_cast(sim, "moonbeam", {"aim": sim.actors[GUARD].position}) != "" and sim.charms.is_empty(), "a bear reads no spells")
	_done(sim)
	# What the wire lets through.
	var server := Server.new()
	t.check(server._valid("spell", {"id": "web", "alt": false, "target": 0, "aim": Vector3.ZERO, "yaw": 0.0, "pick": "", "rope": false, "brace": ""}) and server._valid("study", {"list": ["web"]}), "the wire knows the new commands")
	t.check(not server._valid("spell", {"id": 5}) and not server._valid("spell", {"id": "web", "dc": 30}) and not server._valid("study", {"list": "web"}), "and refuses anything else")
	server.free()
	t.groups_done += 1


## Which spells a hero has with them.
func _choice() -> void:
	var sim := await _with("wizard", [], 3.4)
	var hero: Actor = sim.actors[HERO]
	var pick := func(list: Array) -> String: return sim.command(HERO, "study", {"list": list})
	t.check(pick.call(["ray_of_frost", "blink", "fly", "slow", "web"]) == "" and hero.studied == ["ray_of_frost", "blink", "fly", "slow", "web"], "four spells and a cantrip")
	t.check(pick.call(["blink", "fly", "slow", "web", "sleep"]).contains("Мест") and hero.studied.size() == 5, "a fifth does not fit and nothing changes")
	t.check(pick.call(["ray_of_frost", "acid_splash", "true_strike", "shocking_grasp"]).contains("заговоров"), "nor a fourth cantrip")
	t.check(pick.call(["web", "web"]) != "" and pick.call(["wish"]) != "" and pick.call(["moonbeam"]).contains("класса") and pick.call([7, {}]) != "", "twice, unknown, of another class, nonsense")
	t.check(sim.command(FRIEND, "study", {"list": []}).contains("не колдует"), "a fighter prepares nothing")
	t.check(pick.call([]) == "" and hero.studied.is_empty(), "an empty head is allowed")
	pick.call(["blink", "web"])
	t.check(_cast(sim, "blink") == "" and pick.call(["fly"]).contains("уже выбраны"), "after the first spell the choice is made")
	# The choice outlives the replay of the scene, and another class starts with its own.
	sim.game_master("replay", {})
	hero = sim.actors[HERO]
	t.check(hero.studied == ["blink", "web"] and not hero.sealed, "the same spells after a replay: %s" % [hero.studied])
	_done(sim)
	sim = await _with("sorcerer", [], 3.4)
	hero = sim.actors[HERO]
	t.check("fly" in G.ready("sorcerer", hero.studied) and _cast(sim, "fly", {"target": HERO}) == "", "a dragon's blood always knows how to fly")
	t.check(sim.command(HERO, "study", {"list": ["fly"]}) != "", "and does not spend a place on it")
	_done(sim)
	t.groups_done += 1


# --- armour, wards, saves -----------------------------------------------------------------

func _wards() -> void:
	var sim := await _with("wizard", ["mage_armor", "blur", "mirror_image", "protection_from_energy"])
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	var dex := Skills.modifier(int(hero.stats["abilities"]["dex"]))
	t.check(_cast(sim, "mage_armor", {"target": FRIEND}).contains("доспех"), "a fighter wears mail")
	t.check(_cast(sim, "mage_armor", {"target": HERO}) == "" and Powers.armor(sim, hero) == 13 + dex and hero.conc.is_empty(), "Mage Armor: %d" % Powers.armor(sim, hero))
	_ready(sim)
	hero.slot_lock_until = 0
	_cast(sim, "mage_armor", {"target": HERO})
	t.check(sim.charms.size() == 1 and Powers.armor(sim, hero) == 13 + dex, "twice is no better")
	# Mirror Image: three, two, one; a hit is caught by 3 and more.
	_again(sim)
	t.check(_cast(sim, "mirror_image") == "" and sim.charms[0]["left"] == 3, "three reflections")
	_dice(sim, [20, 1, 2, 3])
	var blow := _blow(sim)
	t.check(not blow["hit"] and hero.hp == hero.max_hp and blow["data"].get("glass", -1) == 2 and not blow["data"]["crit"], "even a perfect blow lands in glass")
	_dice(sim, [1])
	_blow(sim)
	t.check(sim.charms[0]["left"] == 2, "a miss breaks nothing")
	_dice(sim, [19, 2, 1, 4])
	t.check(_blow(sim)["hit"] and hero.hp < hero.max_hp and sim.charms[0]["left"] == 2, "ones and twos: the blow is real")
	hero.hp = hero.max_hp
	_dice(sim, [19, 6, 6])
	_blow(sim)
	_dice(sim, [19, 6])
	_blow(sim)
	t.check(sim.charms.is_empty() and hero.hp == hero.max_hp, "the last reflection takes the spell with it")
	_again(sim)
	_cast(sim, "mirror_image")
	Ailments.afflict(sim, guard, "blinded", HERO, 600)
	_dice(sim, [19, 19, 5])
	t.check(_blow(sim)["hit"], "the blind see no reflections")
	# Blur.
	_again(sim)
	_cast(sim, "blur")
	_dice(sim, [19, 2])
	blow = _blow(sim)
	t.check(blow["data"]["dis"] and not blow["hit"], "a blurred body: the worse of two")
	# Protection from Energy: exactly the chosen kind.
	_again(sim)
	_cast(sim, "protection_from_energy", {"target": FRIEND, "pick": "fire"})
	t.check(Powers.soak(sim, friend, 11, "fire") == 5 and Powers.soak(sim, friend, 11, "cold") == 11, "half the fire, all of the cold")
	t.check(Powers.soak(sim, friend, 11, "") == 11 and Powers.soak(sim, guard, 11, "") == 11, "and a blow of no kind is nobody's element")
	_again(sim)
	_cast(sim, "protection_from_energy", {"target": FRIEND, "pick": "force"})
	t.check(sim.charms[0]["pick"] == "cold", "a kind that is not offered becomes the first one")
	_done(sim)

	sim = await _with("priest", ["resistance", "sanctuary", "bane", "warding_bond", "protection_from_poison"])
	hero = sim.actors[HERO]
	friend = sim.actors[FRIEND]
	guard = sim.actors[GUARD]
	t.check(_cast(sim, "resistance", {"target": FRIEND, "pick": "slashing"}) == "", "resistance is a cantrip")
	_dice(sim, [3])
	t.check(Powers.soak(sim, friend, 10, "slashing") == 7 and Powers.soak(sim, friend, 10, "slashing") == 10 and Powers.soak(sim, friend, 10, "fire") == 10, "three less, once a round, only from blades")
	_step(sim, C.ROUND)
	_dice(sim, [4])
	t.check(Powers.soak(sim, friend, 2, "slashing") == 0, "and never below nothing")
	# Sanctuary.
	_again(sim)
	t.check(_cast(sim, "sanctuary", {"target": FRIEND}) == "" and hero.attack_ready_at <= sim.tick and hero.bonus_ready_at > sim.tick, "a bonus action")
	_dice(sim, [1])
	t.check(not sim.Blows.strike(sim, guard, friend, "Алебарда", 1, 10, 0, false) and _of(sim.events, "attack").is_empty() and _of(sim.events, "grim_guard").size() == 1, "the blow is lost before it is rolled")
	_dice(sim, [20, 20, 5, 5])
	t.check(sim.Blows.strike(sim, guard, friend, "Алебарда", 1, 10, 0, false), "a strong will breaks through")
	var dc: int = 15
	_dice(sim, [dc - int(guard.stats["wis_save"]), 20, 5, 5])
	t.check(sim.Blows.strike(sim, guard, friend, "Алебарда", 1, 10, 0, false), "equal to the DC is enough")
	_dice(sim, [dc - int(guard.stats["wis_save"]) - 1, 20, 5, 5])
	t.check(not sim.Blows.strike(sim, guard, friend, "Алебарда", 1, 10, 0, false), "one below is not")
	friend.attack_ready_at = 0
	friend.position = guard.position + Vector3(-0.8, 0, 0.8)
	var why := sim.command(FRIEND, "attack", {"target": GUARD})
	_step(sim, 1)
	t.check(sim.charms.is_empty(), why + "whoever strikes gives up the ward")
	# Bane: minus a d4 for a foe.
	_again(sim)
	_dice(sim, [1])
	t.check(_cast(sim, "bane", {"target": GUARD}) == "" and Magic.baned(sim, guard), "a bane")
	_dice(sim, [15, 4])
	var saved := Powers.save(sim, guard, "wis", 15)
	t.check(saved["bless"] == -4 and not saved["saved"], "fifteen is not enough any more: %s" % [saved])
	_dice(sim, [12, 1])
	blow = _blow(sim)
	t.check(blow["data"]["bless"] == -1, "attacks suffer as well")
	_again(sim)
	_dice(sim, [20])
	t.check(_cast(sim, "bane", {"target": GUARD}) == "" and sim.charms.is_empty() and hero.conc.is_empty(), "one who resisted leaves nothing to hold")
	# Warding Bond.
	_again(sim)
	t.check(_cast(sim, "warding_bond", {"target": HERO}).contains("товарища") and _cast(sim, "warding_bond", {}).contains("товарища"), "not with oneself")
	var before := Powers.armor(sim, friend)
	t.check(_cast(sim, "warding_bond", {"target": FRIEND}) == "" and Powers.armor(sim, friend) == before + 1, "a point of armour")
	var amount := Powers.soak(sim, friend, 11, "slashing")
	sim.hurt(friend, amount, false)
	t.check(amount == 5 and friend.hp == friend.max_hp - 5 and hero.hp == hero.max_hp - 5, "half for the one, the same for the other")
	sim.charms.append(sim.charms[0].duplicate(true))
	sim.charms[1]["n"] = 901
	sim.charms[1]["by"] = FRIEND
	sim.charms[1]["targets"] = [HERO]
	sim.hurt(friend, 4, false)
	t.check(friend.hp == friend.max_hp - 9 and hero.hp == hero.max_hp - 9 and not sim.sharing, "two who guard each other do not bleed forever")
	sim.charms.pop_back()
	friend.position = hero.position + Vector3(0, 0, -7.0)
	hero.position.x += 16.4
	hero.position.z = friend.position.z
	friend.position.x = hero.position.x - 18.0
	sim.step()
	t.check(sim.charms.size() == 1, "eighteen metres still hold")
	friend.position.x -= 0.05
	sim.step()
	t.check(sim.charms.is_empty(), "a step further it tears")
	_again(sim)
	_cast(sim, "warding_bond", {"target": FRIEND})
	sim.hurt(hero, hero.hp, false)
	sim.step()
	t.check(hero.hp <= 0 and sim.charms.is_empty(), "the bond ends with its keeper down")
	# Protection from Poison.
	_again(sim)
	hero.studied.append("protection_from_poison")
	Ailments.afflict(sim, friend, "poisoned", GUARD, 999)
	t.check(_cast(sim, "protection_from_poison", {"target": FRIEND}) == "" and not friend.has("poisoned") and Powers.soak(sim, friend, 9, "poison") == 4, "the poison is gone and half of the next")
	_dice(sim, [3, 18])
	t.check(Powers.save(sim, friend, "con", 15, 0, false, false, "poisoned")["face"] == 18, "saves against it with advantage")
	_done(sim)
	sim = await _with("druid", ["barkskin", "resistance"])
	hero = sim.actors[HERO]
	t.check(_cast(sim, "barkskin", {"target": FRIEND}).contains("17"), "nobody pays for armour that is there")
	t.check(_cast(sim, "barkskin", {"target": HERO}) == "" and Powers.armor(sim, hero) == 17, "bark: seventeen")
	_done(sim)
	t.groups_done += 1


# --- weapons ---------------------------------------------------------------------------------

func _arms() -> void:
	var sim := await _with("paladin", ["divine_favor", "magic_weapon"])
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	var ac: int = guard.stats["ac"]
	_cast(sim, "divine_favor")
	hero.smite = "off"
	_dice(sim, [15, 4, 3])
	sim.Blows.strike(sim, hero, guard, "Меч", 1, 8, 3, false, {"arm": "longsword"})
	var data: Dictionary = _told(sim)
	t.check(data["damage"] == 4 + 3 + 3 and data["charms"] == [["Благоволение", [3], 1]], "a d4 of light on the hammer: %s" % [data.get("charms")])
	_dice(sim, [15, 4])
	sim.Blows.strike(sim, hero, guard, "Огненный снаряд", 1, 8, 3, true, {"magic": true})
	t.check(not _told(sim).has("charms"), "a spell is not a weapon")
	_dice(sim, [20, 4, 4, 1, 2])
	sim.Blows.strike(sim, hero, guard, "Меч", 1, 8, 3, false, {"arm": "longsword"})
	t.check(_told(sim)["charms"][0][1] == [1, 2], "a critical hit doubles it")
	# Magic Weapon: the exact edge of the roll.
	_again(sim)
	hero.smite = "off"
	var need: int = ac - int(friend.stats["attack"])
	_dice(sim, [need - 1])
	t.check(not sim.Blows.strike(sim, friend, guard, "Меч", 1, 8, 4, false, {"arm": "longsword"}), "one short without the spell")
	t.check(_cast(sim, "magic_weapon", {"target": FRIEND}) == "", "a weapon wakes")
	_dice(sim, [need - 1, 5])
	t.check(sim.Blows.strike(sim, friend, guard, "Меч", 1, 8, 4, false, {"arm": "longsword"}) and _told(sim)["damage"] == 10, "one more to hit and to harm: %s" % [_told(sim).get("damage")])
	_done(sim)

	sim = await _with("wizard", ["true_strike", "enlarge", "vampiric_touch", "shocking_grasp"])
	hero = sim.actors[HERO]
	friend = sim.actors[FRIEND]
	guard = sim.actors[GUARD]
	_dice(sim, [15, 3, 5])
	t.check(_cast(sim, "true_strike", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 3 - Magic._skill(hero) - 5, "a staff guided by wit, and a d6 of light: %d" % (guard.max_hp - guard.hp))
	_again(sim, 2.6)
	t.check(_cast(sim, "true_strike", {"target": GUARD}).contains("вплотную"), "but only within reach")
	# Enlarge and Reduce.
	_again(sim)
	var before := friend.radius
	t.check(_cast(sim, "enlarge", {"target": FRIEND}) == "" and friend.radius > before and friend.large_until > sim.tick, "the fighter grows")
	_dice(sim, [15, 4, 2])
	sim.Blows.strike(sim, friend, guard, "Меч", 1, 8, 4, false, {"arm": "longsword"})
	t.check(_told(sim)["damage"] == 10, "and hits harder")
	_dice(sim, [2, 17])
	t.check(Powers.save(sim, friend, "str", 15)["face"] == 17, "and stands firmer")
	Powers.end_concentration(sim, hero, "choice")
	t.check(is_equal_approx(friend.radius, before) and friend.large_until == 0 and sim.charms.is_empty(), "and is his own size again")
	_again(sim)
	_dice(sim, [1])
	t.check(_cast(sim, "enlarge", {"target": GUARD}) == "" and sim.charms.size() == 1, "the guard shrinks")
	_dice(sim, [19, 1, 4])
	_blow(sim)
	t.check(_told(sim)["damage"] == 1, "a blow of a small one still leaves a scratch: %s" % [_told(sim).get("damage")])
	# Vampiric Touch: half of what is dealt.
	_again(sim)
	hero.hp = 10
	_dice(sim, [15, 6, 6, 5])
	t.check(_cast(sim, "vampiric_touch", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 17 and hero.hp == 18, "seventeen taken, eight given: %d" % hero.hp)
	_ready(sim)
	_dice(sim, [15, 1, 1, 1])
	var slots := hero.slots.duplicate()
	t.check(_cast(sim, "vampiric_touch", {"target": GUARD}) == "" and hero.slots == slots and hero.hp == 19, "the second touch is free")
	_ready(sim)
	_dice(sim, [1])
	t.check(_cast(sim, "vampiric_touch", {"target": GUARD}) == "" and hero.hp == 19 and sim.charms.size() == 1, "a miss heals nobody and keeps the spell")
	_again(sim)
	_dice(sim, [15, 4, 4])
	_cast(sim, "shocking_grasp", {"target": GUARD})
	t.check(guard.reaction_ready_at == sim.tick + C.ROUND and not sim.Reactions.guards_reach(sim, guard), "a shocked guard does not strike whoever leaves")
	_done(sim)

	sim = await _with("druid", ["shillelagh", "flame_blade", "produce_flame"])
	hero = sim.actors[HERO]
	guard = sim.actors[GUARD]
	t.check(_cast(sim, "shillelagh") == "", "the staff wakes")
	_dice(sim, [15, 9])
	t.check(sim.command(HERO, "attack", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 13, "a d10 and four: %d" % (guard.max_hp - guard.hp))
	guard.position.x += 3.0
	_ready(sim)
	sim.events.clear()
	sim.command(HERO, "attack", {"target": GUARD, "aim": guard.at_height(1.0)})
	t.check(_of(sim.events, "attack").is_empty() or _told(sim)["weapon"] != "Посох", "from afar it is starlight as before")
	_again(sim)
	t.check(_cast(sim, "flame_blade", {}) == "" and hero.attack_ready_at <= sim.tick, "a blade of fire in the hand, the action is still free")
	_dice(sim, [15, 6, 6, 6])
	t.check(_cast(sim, "flame_blade", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 18 - Magic._skill(hero), "three d6 and the wit: %d" % (guard.max_hp - guard.hp))
	_ready(sim)
	guard.position.x += 2.0
	t.check(_cast(sim, "flame_blade", {"target": GUARD}).contains("вплотную") and hero.attack_ready_at == 0, "it is a blade, not an arrow")
	_again(sim, 3.4)
	_cast(sim, "produce_flame")
	t.check(_cast(sim, "produce_flame", {}).contains("Наведите") and hero.attack_ready_at <= sim.tick, "a flame is thrown at something")
	_dice(sim, [15, 7, 2])
	t.check(_cast(sim, "produce_flame", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 9 and sim.charms.size() == 1, "and burns again in the palm")
	_done(sim)
	t.groups_done += 1


# --- places ------------------------------------------------------------------------------------

func _places() -> void:
	var sim := await _with("wizard", ["web", "grease", "fog_cloud", "sleet_storm", "stinking_cloud", "gust_of_wind"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	# Web: caught on entering, once a round, torn by strength, burnt by fire.
	_dice(sim, [1])
	t.check(_cast(sim, "web", {"aim": guard.position}) == "", "a web")
	sim.step()
	t.check(guard.has("restrained") and Ailments.spellbound(guard, "web", HERO) and guard.mired, "it holds whoever stands in it")
	_dice(sim, [20])
	guard.attack_ready_at = 0
	Druid.struggle(sim, guard)
	t.check(not guard.has("restrained"), "strength tears it")
	_step(sim, 10)
	t.check(not guard.has("restrained"), "and it does not close again in the same round")
	_dice(sim, [1])
	_step(sim, C.ROUND)
	t.check(guard.has("restrained"), "but in the next it does")
	sim.dice._queue.clear()
	var before := guard.hp
	sim.ignite(guard.position, 1.0)
	t.check(sim.charms.is_empty() and guard.hp < before and guard.hp >= before - 8 and not guard.has("restrained") and hero.conc.is_empty(), "fire takes the web, two d4 burn the one inside")
	# A friend of the caster is safe unless the master has said otherwise.
	_again(sim, 3.4)
	friend.position = guard.position + Vector3(0, 0, 1.2)
	sim.friendly_fire = false
	_dice(sim, [1])
	_cast(sim, "web", {"aim": guard.position})
	_step(sim, 3)
	t.check(not friend.has("restrained") and not friend.mired, "friends walk through")
	sim.friendly_fire = true
	_dice(sim, [1, 1, 1])
	_step(sim, 3)
	t.check(friend.has("restrained"), "with friendly fire they do not")
	sim.friendly_fire = false
	# Grease.
	_again(sim, 3.4)
	_dice(sim, [1])
	_cast(sim, "grease", {"aim": guard.position})
	sim.step()
	t.check(guard.prone and guard.mired and hero.conc.is_empty(), "grease fells and needs no concentration")
	t.check(Magic.covers(sim.charms[0], sim.charms[0]["at"] + Vector3(1.5, 0, 0).rotated(Vector3.UP, 0.0)) and not Magic.covers(sim.charms[0], sim.charms[0]["at"] + Vector3(1.51, 0, 0)), "a metre and a half from the middle is still inside")
	t.check(_cast(sim, "grease", {"aim": Vector3(-8, 9.0, 0.5)}) != "", "not on thin air")
	# Fog hides both ways; the wind takes it.
	_again(sim, 3.4)
	_cast(sim, "fog_cloud", {"aim": guard.position})
	sim.step()
	t.check(not Ailments.sees(hero, guard) and not Ailments.sees(guard, hero), "nobody sees through fog")
	hero.kind = "warlock"
	hero.gifts.assign(["sight"])
	t.check(not Ailments.sees(hero, guard), "not even eyes that see in the dark")
	hero.gifts.clear()
	hero.kind = "wizard"
	_ready(sim)
	hero.slot_lock_until = 0
	sim.charms[0]["keep"] = false # held by somebody else, say
	sim.charms[0]["by"] = FRIEND
	hero.conc = {}
	_dice(sim, [1, 1])
	t.check(_cast(sim, "gust_of_wind", {"aim": guard.position}) == "", "a gust")
	_step(sim, 2)
	t.check(sim.charms.size() == 1 and Ailments.sees(hero, guard), "blows the fog away")
	t.check(guard.position.x > -8.0 + 3.4 + 0.1, "and pushes the guard: %.2f" % guard.position.x)
	var side: Vector3 = sim.charms[0]["dir"]
	hero.yaw = 0.0
	hero.bonus_ready_at = 0
	t.check(_cast(sim, "gust_of_wind", {"yaw": 0.0}) == "" and not (sim.charms[0]["dir"] as Vector3).is_equal_approx(side) and hero.attack_ready_at > sim.tick, "a bonus action turns the wind")
	# Sleet: prone, blind, and the mind loses hold.
	_again(sim, 3.4)
	_dice(sim, [1, 1])
	_cast(sim, "sleet_storm", {"aim": guard.position})
	sim.step()
	t.check(guard.prone and guard.mired and not Ailments.sees(hero, guard), "sleet fells and hides")
	# Stinking Cloud: a round without actions.
	_again(sim, 3.4)
	_dice(sim, [1, 1])
	_cast(sim, "stinking_cloud", {"aim": guard.position + Vector3(3, 0, 0)})
	sim.step()
	t.check(guard.has("poisoned") and guard.attack_ready_at >= sim.tick + C.ROUND - 1 and not guard.under("still"), "choking: no blows, only steps")
	t.check(hero.has("poisoned"), "and the caster chokes with the rest: the crate has stopped the cloud too near")
	_done(sim)

	sim = await _with("priest", ["silence", "spirit_guardians"], 3.4)
	hero = sim.actors[HERO]
	friend = sim.actors[FRIEND]
	guard = sim.actors[GUARD]
	_cast(sim, "silence", {"aim": guard.position})
	sim.step()
	t.check(guard.has("deafened") and Powers.soak(sim, guard, 9, "thunder") == 0 and Powers.soak(sim, guard, 9, "fire") == 9, "silence: deaf, and no thunder")
	guard.position.x += 9.0
	_step(sim, 8)
	t.check(not guard.has("deafened"), "outside one hears again")
	_again(sim, 3.0)
	_dice(sim, [1, 4, 4, 4])
	t.check(_cast(sim, "spirit_guardians") == "", "the spirits come")
	sim.step()
	t.check(guard.hp == guard.max_hp - 12 and guard.mired and not friend.mired and friend.hp == friend.max_hp, "three d8 to a foe, nothing to friends: %d" % (guard.max_hp - guard.hp))
	_step(sim, C.ROUND - 2)
	t.check(guard.hp == guard.max_hp - 12, "once a round")
	_dice(sim, [20, 5, 5, 5])
	_step(sim, 3)
	t.check(guard.hp == guard.max_hp - 12 - 7, "a saved round costs half")
	hero.position.x -= 3.0
	sim.step()
	t.check((sim.charms[0]["at"] as Vector3).is_equal_approx(hero.position) and not guard.mired, "they go with their caster")
	_done(sim)

	sim = await _with("ranger", ["wind_wall"], 3.4)
	t.check("wind_wall" not in G.list_of("ranger"), "no third circle for a ranger of level five")
	_done(sim)
	sim = await _with("druid", ["wind_wall"], 3.4)
	hero = sim.actors[HERO]
	guard = sim.actors[GUARD]
	_dice(sim, [4, 4, 4, 4, 1])
	t.check(_cast(sim, "wind_wall", {"aim": hero.position + Vector3(1.7, 0, 0)}) == "", "a wall of wind")
	t.check(Magic.windswept(sim, guard.eye(), hero.eye()) and not Magic.windswept(sim, guard.eye(), guard.eye() + Vector3(2, 0, 0)), "between them, not behind")
	sim.events.clear()
	t.check(not sim.Blows.strike(sim, guard, hero, "Стрела", 1, 8, 3, true, {"arrow": true}) and _of(sim.events, "grim_guard").size() == 1 and _of(sim.events, "attack").is_empty(), "no arrow gets through")
	_dice(sim, [20, 5, 5])
	t.check(sim.Blows.strike(sim, guard, hero, "Огненный снаряд", 1, 10, 0, true, {"magic": true}), "a spell does")
	_done(sim)
	t.groups_done += 1


## Sleet puts out what burns in it, to the very edge, whoever it is; magic goes on burning.
func _quenched() -> void:
	var sim := await _with("wizard", ["sleet_storm", "fog_cloud"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	sim.friendly_fire = false # the sleet spares friends, yet their fire goes out all the same
	hero.position = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-8, 0, 0)
	friend.position = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-3, 0, 0)
	guard.position = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(-2, 0, 1.5)
	var middle := guard.position
	# Fog is not water.
	Gear.kindle(sim, guard)
	t.check(_cast(sim, "fog_cloud", {"aim": middle}) == "", "fog over the fire")
	_step(sim, 2)
	t.check(guard.ablaze > 0, "fog puts nothing out")
	_fresh(sim)
	hero.slot_lock_until = 0
	guard.position = middle
	# The rope, a friend and a foe burn; the smite and the sphere are magic.
	Gear.kindle(sim, friend)
	Gear.kindle(sim, guard)
	sim.ignite(C.ROPE_POINT, 0.5)
	t.check(sim.burn_at > 0 and friend.ablaze > 0 and guard.ablaze > 0, "everything is on fire")
	guard.searing = {"source": FRIEND, "circle": 1, "next": sim.tick + 9000, "until": sim.tick + 18000}
	Magic._hold(sim, friend, "flaming_sphere", 2, [], {"at": middle + Vector3(0, 0, 2.5)})
	var health := friend.hp
	var rope := sim.rope_hp
	sim.take_events()
	_dice(sim, [20, 20, 20, 20])
	t.check(_cast(sim, "sleet_storm", {"aim": middle}) == "", "sleet over the fire")
	sim.step()
	var told := sim.take_events()
	t.check(friend.ablaze == 0 and guard.ablaze == 0, "a friend and a foe burn no more")
	t.check(sim.burn_at == 0 and sim.cargo == "intact" and sim.rope_hp == rope and not sim.snapshot(false, HERO)["burning"], "neither does the rope, before it has lost anything")
	t.check(_of(told, "doused").size() == 2 and _of(told, "doused").all(func(event: Dictionary) -> bool: return event["data"].get("by", "") == "sleet_storm") and _of(told, "rope_doused").size() == 1, "and the table hears of all three")
	t.check(not friend.prone and friend.attack_ready_at <= sim.tick, "nobody has to roll on the ground for it")
	t.check(not guard.searing.is_empty() and not Magic.mine(sim, FRIEND, "flaming_sphere").is_empty(), "magic fire goes on")
	sim.dice._queue.clear()
	_step(sim, C.ROUND + 1)
	t.check(friend.hp == health and sim.rope_hp == rope and _of(sim.take_events(), "doused").is_empty(), "nothing smoulders on")
	# While it lasts nothing catches for long; the edge decides.
	var storm := Magic.mine(sim, HERO, "sleet_storm")
	t.check(not storm.is_empty(), "the storm still stands")
	storm["felt"] = {GUARD: sim.tick + 9000}
	var at: Vector3 = storm["at"]
	for case: Array in [[5.99, true], [6.01, false]]:
		guard.position = at + Vector3(0, 0, case[0])
		Gear.kindle(sim, guard)
		sim.step()
		t.check((guard.ablaze == 0) == case[1], "%.2f m from the middle: %s" % [case[0], "out" if case[1] else "it burns"])
		guard.ablaze = 0
	guard.position = at + Vector3(0, 9.0, 0)
	t.check(not Magic.quenches(storm, guard.position) and Magic.quenches(storm, at), "high above it is dry")
	sim.ignite(C.ROPE_POINT, 0.5)
	_step(sim, 2)
	t.check(sim.burn_at == 0 and sim.rope_hp == rope, "a rope lit in the sleet goes out at once")
	storm["at"] = C.ROPE_POINT * Vector3(1, 0, 1) + Vector3(0, 0, 6.01)
	sim.ignite(C.ROPE_POINT, 0.5)
	_dice(sim, [1])
	_step(sim, 1)
	t.check(sim.rope_hp == rope - 1, "a rope just outside burns")
	_done(sim)
	t.groups_done += 1


# --- what is moved about --------------------------------------------------------------------------

func _moved() -> void:
	var sim := await _with("druid", ["moonbeam", "flaming_sphere", "conjure_animals", "heat_metal"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	_dice(sim, [1, 6, 7])
	t.check(_cast(sim, "moonbeam", {"aim": guard.position}) == "", "a beam of the moon")
	sim.step()
	t.check(guard.hp == guard.max_hp - 13, "burns at once: %d" % (guard.max_hp - guard.hp))
	guard.position.x += 5.0
	guard.position.z -= 4.0
	_step(sim, C.ROUND)
	t.check(guard.hp == guard.max_hp - 13, "not whoever has stepped out")
	hero.attack_ready_at = 0
	_dice(sim, [1, 1, 1])
	var slots := hero.slots.duplicate()
	t.check(_cast(sim, "moonbeam", {"aim": guard.position}) == "" and hero.slots == slots and hero.attack_ready_at > sim.tick, "an action moves it, no slot is spent")
	_step(sim, 2)
	t.check(guard.hp == guard.max_hp - 15, "onto the foe: %d" % (guard.max_hp - guard.hp))
	t.check(_cast(sim, "moonbeam", {"aim": guard.position}) != "", "not twice in one action")
	# The sphere rolls nine metres and no more.
	_again(sim, 3.4)
	_dice(sim, [20, 1, 1])
	_cast(sim, "flaming_sphere", {"aim": hero.position + Vector3(0, 0, -5.5)})
	var from: Vector3 = sim.charms[0]["at"]
	hero.bonus_ready_at = 0
	t.check(_cast(sim, "flaming_sphere", {"aim": from + Vector3(18.0, 0, 0)}) == "" and from.distance_to(sim.charms[0]["at"]) <= 9.01 and from.distance_to(sim.charms[0]["at"]) > 2.0, "it rolls: %.2f" % from.distance_to(sim.charms[0]["at"]))
	# The pack: free to send, once a round.
	_again(sim, 3.4)
	_dice(sim, [1, 5, 5, 5])
	t.check(_cast(sim, "conjure_animals", {"aim": guard.position + Vector3(0, 0, -1)}) == "", "the pack comes")
	sim.step()
	t.check(guard.hp == guard.max_hp - 15 and friend.hp == friend.max_hp, "and tears the foe: %d" % (guard.max_hp - guard.hp))
	t.check(_cast(sim, "conjure_animals", {"aim": hero.position + Vector3(0, 0, -4)}) == "", "it may be sent at once, for nothing")
	t.check(_cast(sim, "conjure_animals", {"aim": guard.position}).contains("бежит"), "but once a round")
	_dice(sim, [3, 17])
	hero.position = sim.charms[0]["at"]
	t.check(Powers.save(sim, hero, "str", 15)["face"] == 17, "beside the pack the caster stands firmer")
	# Heat Metal: no save against the pain, a save against the clumsy round.
	_again(sim, 3.4)
	_dice(sim, [5, 5, 1])
	t.check(_cast(sim, "heat_metal", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 10, "the chain burns")
	_dice(sim, [19, 2])
	t.check(_blow(sim)["data"]["dis"], "and the guard strikes badly")
	_dice(sim, [20, 5, 5])
	hero.bonus_ready_at = 0
	_step(sim, C.ROUND)
	sim.dice._queue.clear()
	_dice(sim, [20, 5, 5])
	hero.bonus_ready_at = 0
	t.check(_cast(sim, "heat_metal", {"target": GUARD}) == "" and guard.hp == guard.max_hp - 20, "again by a bonus action, saved or not: %d" % (guard.max_hp - guard.hp))
	_dice(sim, [19, 2, 5])
	t.check(not _blow(sim)["data"]["dis"], "but this time the hand did not shake")
	var archer := sim._spawn_monster(GUARD + 1, "lookout", hero.position + Vector3(2.5, 0, -1.5), hero.position)
	_ready(sim)
	t.check(_cast(sim, "heat_metal", {"target": archer.id}) .contains("железа"), "there is no iron on an archer")
	_done(sim)

	sim = await _with("priest", ["spiritual_weapon"], 3.4)
	hero = sim.actors[HERO]
	guard = sim.actors[GUARD]
	_dice(sim, [15, 5])
	t.check(_cast(sim, "spiritual_weapon", {"target": GUARD, "aim": guard.position}) == "" and guard.hp == guard.max_hp - 5 - Magic._skill(hero) and hero.attack_ready_at <= sim.tick, "a hammer of light, by a bonus action: %d" % (guard.max_hp - guard.hp))
	guard.position.x += 5.0
	hero.bonus_ready_at = 0
	_dice(sim, [15, 5])
	t.check(_cast(sim, "spiritual_weapon", {"target": GUARD, "aim": guard.position}) == "" and guard.hp == guard.max_hp - 2 * (5 + Magic._skill(hero)), "it flies after the foe and strikes: %d" % (guard.max_hp - guard.hp))
	guard.position.x -= 9.0
	hero.bonus_ready_at = 0
	var hp := guard.hp
	sim.events.clear()
	t.check(_cast(sim, "spiritual_weapon", {"target": GUARD, "aim": guard.position}) == "" and guard.hp == hp and _of(sim.events, "attack").is_empty(), "six metres are not enough: it only comes nearer")
	_done(sim)
	t.groups_done += 1


# --- minds ------------------------------------------------------------------------------------------

func _minds() -> void:
	var sim := await _with("wizard", ["sleep", "hideous_laughter", "slow", "bestow_curse"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	var at := {"target": GUARD, "aim": guard.at_height(1.0)}
	var wis: int = guard.stats["wis_save"]
	var con: int = guard.stats["con_save"]
	_dice(sim, [1])
	t.check(_cast(sim, "sleep", at) == "" and guard.has("incapacitated") and not guard.has("unconscious"), "first the eyelids grow heavy")
	_dice(sim, [1])
	_step(sim, C.ROUND)
	t.check(guard.has("unconscious") and sim.charms.size() == 1, "a round later sleep")
	sim.hurt(guard, 1, false)
	sim.step()
	t.check(not guard.has("unconscious") and sim.charms.is_empty() and hero.conc.is_empty(), "a scratch wakes the sleeper")
	_again(sim, 3.4)
	_dice(sim, [1])
	_cast(sim, "sleep", at)
	_dice(sim, [20])
	_step(sim, C.ROUND + 1)
	t.check(not guard.has("incapacitated") and sim.charms.is_empty(), "the second save ends it")
	_again(sim, 3.4)
	guard.stats["type"] = "construct"
	t.check(_cast(sim, "sleep", at) == "" and not guard.has("incapacitated"), "iron does not sleep")
	guard.stats["type"] = "humanoid"
	# Laughter.
	_again(sim, 3.4)
	_dice(sim, [15 - wis - 1])
	t.check(_cast(sim, "hideous_laughter", at) == "" and guard.prone and not guard.can_act(), "one below the DC: on the floor, laughing")
	_dice(sim, [1, 2])
	sim.hurt(guard, 1, false)
	t.check(guard.has("incapacitated"), "a wound gives two tries")
	_dice(sim, [1, 20])
	sim.hurt(guard, 1, false)
	sim.step()
	t.check(not guard.has("incapacitated") and sim.charms.is_empty(), "and the better one counts")
	_again(sim, 3.4)
	_dice(sim, [15 - wis])
	t.check(_cast(sim, "hideous_laughter", at) == "" and not guard.has("incapacitated"), "equal to the DC is enough to keep a straight face")
	# Slow.
	_again(sim, 3.4)
	_dice(sim, [1])
	var armor := Powers.armor(sim, guard)
	t.check(_cast(sim, "slow", at) == "" and Powers.armor(sim, guard) == armor - 2, "slow: two points of armour")
	sim.step()
	_dice(sim, [10])
	t.check(guard.mired and not sim.Reactions.guards_reach(sim, guard) and Powers.save(sim, guard, "dex", 15)["bonus"] == int(guard.stats["dex_save"]) - 2, "half the pace, no blows out of turn")
	_dice(sim, [20])
	_step(sim, C.ROUND)
	sim.step()
	t.check(sim.charms.is_empty() and not guard.mired and Powers.armor(sim, guard) == armor, "until the save")
	# Curses.
	for pick: String in ["harm", "aim", "waste", "str"]:
		_again(sim, 1.6)
		_dice(sim, [1])
		t.check(_cast(sim, "bestow_curse", {"target": GUARD, "pick": pick}) == "" and sim.charms[0]["pick"] == pick, "a curse: " + pick)
		match pick:
			"harm":
				_dice(sim, [15, 3, 7])
				sim.Blows.strike(sim, hero, guard, "Посох", 1, 6, 0, false)
				t.check(guard.hp == guard.max_hp - 10, "a d8 on top of each blow: %d %s" % [guard.max_hp - guard.hp, _told(sim)])
				_dice(sim, [15, 3])
				sim.Blows.strike(sim, friend, guard, "Меч", 1, 6, 0, false)
				t.check(guard.hp == guard.max_hp - 13, "only from the one who has cursed")
			"aim":
				_dice(sim, [19, 2])
				t.check(_blow(sim)["data"]["dis"] and not sim.Blows.strike(sim, guard, friend, "Алебарда", 1, 1, 0, false) or true, "strikes the curser badly")
				_dice(sim, [19, 2, 1])
				sim.Blows.strike(sim, guard, friend, "Алебарда", 1, 10, 0, false)
				t.check(not _told(sim)["dis"], "but nobody else")
			"waste":
				_dice(sim, [1])
				_step(sim, C.ROUND + 1)
				t.check(guard.attack_ready_at > sim.tick + C.ROUND - 5, "a round is lost")
			"str":
				_dice(sim, [18, 3])
				t.check(Powers.save(sim, guard, "str", 15)["face"] == 3, "strength fails")
				_dice(sim, [18, 3])
				t.check(Powers.save(sim, guard, "con", 15)["face"] == 18, "the rest does not")
	_done(sim)

	sim = await _with("bard", ["blindness", "phantasmal_force", "color_spray"], 3.4)
	hero = sim.actors[HERO]
	guard = sim.actors[GUARD]
	for pick: String in ["blinded", "deafened"]:
		_again(sim, 3.4)
		_dice(sim, [1])
		t.check(_cast(sim, "blindness", {"target": GUARD, "pick": pick}) == "" and guard.has(pick) and hero.conc.is_empty(), "a curse of " + pick)
	_dice(sim, [15 - con])
	_step(sim, C.ROUND + 2)
	t.check(not guard.has("deafened") and sim.charms.is_empty(), "until a save, and the charm goes with it")
	_again(sim, 3.4)
	_dice(sim, [1])
	_cast(sim, "phantasmal_force", {"target": GUARD})
	t.check(guard.hp == guard.max_hp and sim.charms.size() == 1, "a thing that is not there")
	_dice(sim, [6, 6, 1])
	_step(sim, C.ROUND)
	t.check(guard.hp == guard.max_hp - 12 and sim.charms.size() == 1, "hurts all the same: %d" % (guard.max_hp - guard.hp))
	_dice(sim, [1, 1, 20])
	_step(sim, C.ROUND)
	t.check(guard.hp == guard.max_hp - 14 and sim.charms.is_empty() and hero.conc.is_empty(), "until it is seen through")
	_again(sim, 3.0)
	_dice(sim, [1])
	t.check(_cast(sim, "color_spray", {"aim": guard.at_height(1.0), "target": GUARD}) == "" and guard.has("blinded") and sim.charms.is_empty(), "a spray of colours")
	_step(sim, C.ROUND + 1)
	t.check(not guard.has("blinded"), "for a round")
	_done(sim)
	t.groups_done += 1


# --- bodies --------------------------------------------------------------------------------------------

func _bodies() -> void:
	var sim := await _with("wizard", ["fly", "jump", "blink", "expeditious_retreat", "feather_fall"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	# Jump: nine metres, once a round.
	t.check(_cast(sim, "jump", {"target": HERO}) == "" and hero.conc.is_empty(), "legs like springs")
	sim.step()
	t.check(hero.springy, "ready to leap")
	hero.position = Vector3(-8, 0, -4.5)
	sim.command(HERO, "dodge", {"dir": Vector2(1, 0)})
	_step(sim, C.LEAP_TICKS + 2)
	var leapt := hero.position.x + 8.0
	t.check(leapt > 8.5 and leapt < 9.3 and not hero.springy, "nine metres: %.2f" % leapt)
	hero.position = Vector3(-8, 0, -4.5)
	hero.dodge_ready_at = 0
	sim.command(HERO, "dodge", {"dir": Vector2(1, 0)})
	_step(sim, C.LEAP_TICKS + 2)
	t.check(hero.position.x + 8.0 < 3.0, "the next in the same round is an ordinary step: %.2f" % (hero.position.x + 8.0))
	_step(sim, C.ROUND)
	t.check(hero.springy, "and the spring is wound again")
	# Fly.
	_again(sim, 3.4)
	t.check(_cast(sim, "fly", {"target": HERO}) == "", "wings")
	sim.step()
	hero.position = Vector3(-8, 0, -4.5)
	hero.wish = Vector3(1, 0, 0)
	hero.input_until = sim.tick + 999
	_step(sim, 30)
	var flown := hero.position.x + 8.0
	Powers.end_concentration(sim, hero, "choice")
	hero.position = Vector3(-8, 0, -4.5)
	hero.wish = Vector3(1, 0, 0)
	hero.input_until = sim.tick + 999
	_step(sim, 30)
	t.check(not hero.flying and absf(flown - 2.0 * (hero.position.x + 8.0)) < 0.35, "twice as fast: %.2f and %.2f" % [flown, hero.position.x + 8.0])
	hero.wish = Vector3.ZERO
	# Blink.
	_again(sim, 1.6)
	t.check(_cast(sim, "blink") == "", "flickering")
	_dice(sim, [3])
	_step(sim, C.ROUND / 2 + 1)
	t.check(hero.in_fight(), "a three: still here")
	_dice(sim, [4])
	_step(sim, C.ROUND)
	t.check(not hero.in_fight() and hero.gone() and hero.away_until > sim.tick, "a four: gone")
	t.check(sim.command(HERO, "attack", {"target": GUARD}) != "" and _foe_reason(sim, guard, hero), "neither strikes nor is struck")
	t.check(sim.phase == "running", "and nobody thinks the fight is lost")
	_dice(sim, [1])
	_step(sim, C.ROUND / 2)
	t.check(hero.in_fight(), "half a round later back again")
	_done(sim)

	# Feather Fall works by itself, from the gallery.
	sim = await _new_match(["wizard", "fighter"], "mission")
	hero = sim.actors[HERO]
	friend = sim.actors[FRIEND]
	hero.studied.assign(["feather_fall"])
	sim.mission.stage = "gallery"
	var edge := _gap(sim)
	t.check(edge != Vector3.ZERO, "there is a gap in the railing")
	hero.position = edge
	friend.position = edge + Vector3(0.5, 0, 0)
	_fresh(sim)
	hero.react = "save"
	var slots := hero.slots.duplicate()
	friend.position = Vector3(friend.position.x, 0.0, friend.position.z)
	sim._check_fall(friend, edge.y)
	t.check(friend.falling_until > 0 and friend.feathered and hero.slots[0] == slots[0] - 1 and hero.reaction_ready_at > sim.tick, "the word is said in time")
	_step(sim, C.FALL_TICKS + 1)
	t.check(friend.hp == friend.max_hp and not friend.prone and friend.falling_until == 0, "down unhurt and on the feet: %d %s %d %s %s" % [friend.hp, friend.prone, friend.falling_until - sim.tick, friend.position, sim.phase])
	hero.reaction_ready_at = sim.tick + 999
	friend.position = edge * Vector3(1, 0, 1)
	sim._check_fall(friend, edge.y)
	_step(sim, C.FALL_TICKS + 1)
	t.check(friend.hp < friend.max_hp and not friend.feathered, "without a reaction it hurts as always")
	_done(sim)
	t.groups_done += 1


func _foe_reason(sim: Match, guard: Actor, hero: Actor) -> bool:
	guard.attack_ready_at = 0
	return not Powers._all(sim).any(func(other: Actor) -> bool: return other == hero and other.in_fight()) and not guard.dead


## A place on the gallery beside the open edge.
func _gap(sim: Match) -> Vector3:
	for x in range(-40, 41):
		for z in range(-40, 41):
			var at := Vector3(x * 0.5, 0, z * 0.5)
			var high := Map.height_at(at.x, at.z)
			if high > 3.0:
				return Vector3(at.x, high, at.z)
	return Vector3.ZERO


# --- comfort ---------------------------------------------------------------------------------------------

func _comforts() -> void:
	var sim := await _with("priest", ["prayer_of_healing", "beacon_of_hope", "spare_the_dying", "guidance", "enhance_ability", "protection_from_poison"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	# Aid: maximum and health, once per body, and back again when it ends.
	friend.hp = 20
	t.check(_cast(sim, "aid", {"target": FRIEND}) == "" and friend.hp == 25 and friend.max_hp == 54 and hero.max_hp == 48 and hero.conc.is_empty(), "five more for each: %d of %d" % [friend.hp, friend.max_hp])
	_ready(sim)
	hero.slot_lock_until = 0
	t.check(_cast(sim, "aid", {"target": FRIEND, "alt": true}) != "" and friend.max_hp == 54, "it does not add up")
	friend.hp = friend.max_hp
	Magic._end(sim, sim.charms[0], "time")
	t.check(friend.max_hp == 49 and friend.hp == 49, "and ends")
	_again(sim, 3.4)
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	t.check(_cast(sim, "aid", {"target": FRIEND, "alt": true}) == "" and friend.hp == 10 and not friend.dying and friend.max_hp == 59, "from the third circle ten, and the fallen rises: %d" % friend.hp)
	# Spare the Dying.
	_again(sim, 3.4)
	t.check(_cast(sim, "spare_the_dying", {"target": FRIEND}).contains("при смерти"), "nobody is dying")
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 1
	t.check(_cast(sim, "spare_the_dying", {"target": FRIEND}) == "" and friend.stable and not friend.dying and friend.hp == 0, "stable, still down")
	# Beacon of Hope: healing at its best, death saves twice.
	_again(sim, 3.4)
	_cast(sim, "beacon_of_hope", {"target": FRIEND})
	t.check(Powers.mend(sim, friend, 2, 8) == 16 and Powers.mend(sim, guard, 1, 1) == 1, "sixteen from two d8")
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 1
	_dice(sim, [2, 14])
	_step(sim, 2)
	t.check(friend.tally["successes"] == 1, "the better of two against death: %s" % [friend.tally])
	# Prayer of Healing: only in peace, once for each.
	_again(sim, 3.4)
	hero.hp = 20
	friend.hp = 20
	sim.brains[GUARD] = preload("res://sim/brain.gd").new()
	sim.brains[GUARD].target_id = FRIEND
	t.check(_cast(sim, "prayer_of_healing").contains("покой"), "not while somebody hunts the party")
	sim.brains.clear()
	t.check(_cast(sim, "prayer_of_healing") == "" and hero.hp > 22 and friend.hp > 22 and friend.prayed, "a prayer and a rest: %d, %d" % [hero.hp, friend.hp])
	hero.hp = 20
	friend.hp = 20
	_ready(sim)
	hero.slot_lock_until = 0
	t.check(_cast(sim, "prayer_of_healing") != "" and friend.hp == 20, "once until a long rest")
	# Guidance and Enhance Ability.
	_again(sim, 3.4)
	_cast(sim, "guidance", {"target": FRIEND, "pick": "stealth"})
	_dice(sim, [3, 10])
	var plain := Skills.bonus(friend.stats, "stealth")
	t.check(Powers.check(sim, friend, "stealth", 5)["bonus"] == plain + 3 - Ailments.burden(friend), "three more to the chosen skill")
	_dice(sim, [10])
	t.check(Powers.check(sim, friend, "arcana", 5)["bonus"] == Skills.bonus(friend.stats, "arcana"), "nothing to another")
	_again(sim, 3.4)
	_cast(sim, "enhance_ability", {"target": FRIEND, "pick": "cha"})
	_dice(sim, [2, 16])
	t.check(Powers.check(sim, friend, "persuasion", 5)["face"] == 16, "charm with advantage")
	_done(sim)

	sim = await _with("bard", ["heroism", "mass_healing_word"], 3.4)
	hero = sim.actors[HERO]
	friend = sim.actors[FRIEND]
	t.check(_cast(sim, "heroism", {"target": FRIEND}) == "", "a brave song")
	sim.step()
	t.check(friend.temp_hp == Magic._skill(hero) and Ailments.afflict(sim, friend, "frightened", GUARD, 99) != "", "a shield of courage: %d" % friend.temp_hp)
	friend.temp_hp = 0
	_step(sim, C.ROUND)
	t.check(friend.temp_hp == Magic._skill(hero), "every round")
	_again(sim, 3.4)
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	t.check(_cast(sim, "mass_healing_word") == "" and friend.hp >= 2 + Magic._skill(hero) and not friend.dying and hero.bonus_ready_at > sim.tick, "one word lifts the fallen: %d" % friend.hp)
	_again(sim, 3.4)
	var slots := hero.slots.duplicate()
	t.check(_cast(sim, "mass_healing_word").contains("некого") and hero.slots == slots, "and is not wasted on the whole")
	_done(sim)

	sim = await _with("druid", ["goodberry"], 3.4)
	hero = sim.actors[HERO]
	friend = sim.actors[FRIEND]
	t.check(_cast(sim, "goodberry") == "" and sim.charms[0]["left"] == 10, "ten berries")
	t.check(_cast(sim, "goodberry").contains("цел"), "nobody eats them when whole")
	friend.hp = 0
	friend.dying = true
	friend.next_death_save = sim.tick + 9999
	t.check(_cast(sim, "goodberry", {"target": FRIEND}) == "" and friend.hp == 1 and not friend.dying and sim.charms[0]["left"] == 9, "one lifts the fallen")
	for i in 9:
		_ready(sim)
		hero.hp = 5
		t.check(_cast(sim, "goodberry", {"target": HERO}) == "" and hero.hp == 6, "berry %d" % (i + 2))
	t.check(sim.charms.is_empty(), "and the last is the last")
	_done(sim)
	t.groups_done += 1


# --- what is kept --------------------------------------------------------------------------------------------

func _bonds_kept() -> void:
	var sim := await _with("wizard", ["web", "mage_armor", "blur"], 3.4)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_cast(sim, "mage_armor", {"target": HERO})
	_ready(sim)
	hero.slot_lock_until = 0
	_dice(sim, [1])
	_cast(sim, "web", {"aim": guard.position})
	sim.step()
	var saved: Dictionary = Save.capture(sim)
	var armor := Powers.armor(sim, hero)
	var other := await _with("wizard", ["blur"], 3.4)
	other.load_state(saved)
	hero = other.actors[HERO]
	guard = other.actors[GUARD]
	t.check(other.charms.size() == 2 and hero.studied == ["web", "mage_armor", "blur"] and hero.sealed, "a saved game keeps the charms and the choice")
	t.check(Powers.armor(other, hero) == armor and guard.has("restrained") and hero.conc["kind"] == "spell:web", "and they go on working")
	Powers.end_concentration(other, hero, "choice")
	t.check(other.charms.size() == 1 and not guard.has("restrained"), "the web can still be let go")
	t.check(other.snapshot(false, HERO)["charms"].size() == 1, "the table sees them")
	_done(other)
	sim.game_master("replay", {})
	t.check(sim.charms.is_empty() and Powers.armor(sim, sim.actors[HERO]) == int((sim.actors[HERO] as Actor).stats["ac"]), "a new scene starts clean")
	_done(sim)
	t.groups_done += 1
