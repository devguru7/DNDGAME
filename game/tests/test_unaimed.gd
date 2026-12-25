extends "res://tests/test_their_arrows.gd"
## The new way of fighting: a foe, and whoever follows a hero, throws no d20. Whoever is still there is struck, and
## the chance the rules would give the blow is the part of its damage.

const HandView := preload("res://view/hand_view.gd")
const Rules := preload("res://core/rules.gd")
const Reactions := preload("res://sim/reactions.gd")

const PLUS := 5 # to hit, the guard and the lookout alike
## AC -> percent of the damage: as it is, with advantage, with disadvantage, behind half cover, behind three quarters.
const PARTS := {12: [70.0, 91.0, 49.0, 60.0, 45.0], 16: [50.0, 75.0, 25.0, 40.0, 25.0], 19: [35.0, 57.75, 12.25, 25.0, 10.0]}


func run(tree: SceneTree) -> void:
	t = tree
	_formula()
	_words_of_it()
	await _parts()
	await _step_away()
	await _answers()
	await _glass()
	await _after_it()
	await _followers()
	await _others()


func _formula() -> void:
	for ac: int in PARTS:
		var row: Array = PARTS[ac]
		var got := [Hand.chance(PLUS, ac, false, false), Hand.chance(PLUS, ac, true, false), Hand.chance(PLUS, ac, false, true), Hand.chance(PLUS, ac + 2, false, false), Hand.chance(PLUS, ac + 5, false, false)]
		for i in 5:
			t.check(absf(got[i] * 100.0 - row[i]) < 0.001, "AC %d, case %d: %s" % [ac, i, got[i]])
		t.check(Hand.chance(PLUS, ac, true, true) == got[0], "both cancel each other")
		# The same as every face of the d20 would give, one with twenty, two with four hundred.
		var hits := 0
		var better := 0
		for one in range(1, 21):
			hits += int(Rules.attack_hits(one, PLUS, ac))
			for two in range(1, 21):
				better += int(Rules.attack_hits(maxi(one, two), PLUS, ac))
		t.check(is_equal_approx(hits / 20.0, got[0]) and is_equal_approx(better / 400.0, got[1]), "AC %d: the chance of the rules" % ac)
	for case: Array in [[-10, 0.95], [6, 0.95], [7, 0.95], [8, 0.9], [25, 0.05], [26, 0.05], [40, 0.05]]:
		t.check(is_equal_approx(Hand.chance(PLUS, case[0], false, false), case[1]), "AC %d: never surely and never in vain" % case[0])
	for case: Array in [[0, 0.95, 0], [1, 0.05, 1], [10, 0.35, 4], [10, 0.34, 3], [9, 0.05, 1], [11, 1.0, 11]]:
		t.check(Hand.weighed(case[0], case[1]) == case[2], "%d by %s" % case.slice(0, 2))
	t.groups_done += 1


func _words_of_it() -> void:
	var blow := {"hit": true, "crit": false, "chance": 45, "ac": 17, "adv": false, "dis": false}
	t.check(HandView.weighed(blow) == "сила удара 45% · КД 17", HandView.weighed(blow))
	t.check(HandView.weighed(blow.merged({"dis": true}, true)).ends_with(" · помеха") and HandView.weighed(blow.merged({"adv": true}, true)).ends_with(" · преимущество") \
		and HandView.weighed(blow.merged({"adv": true, "dis": true}, true)) == HandView.weighed(blow) and HandView.weighed(blow.merged({"crit": true}, true)).begins_with("крит · "), "why it is so")
	t.check(HandView.weighed(blow.merged({"hit": false}, true)) == "мимо", "into a reflection")
	for cls: String in C.REACTIONS:
		for way: Array in C.REACTIONS[cls]:
			t.check(HandView.answer(way, false) == way[1] and (HandView.answer(way, true) != way[1]) == (way[0] == "save"), "%s, %s: '%s'" % [cls, way[0], HandView.answer(way, true)])
	t.groups_done += 1


## A blow with nothing but the die of the weapon thrown: what it told. set_up: after everybody is fresh.
func _struck(sim: Match, foe: Actor, hero: Actor, faces: Array, set_up := Callable()) -> Dictionary:
	hero.hp = hero.max_hp
	hero.prone = false
	hero.dying = false
	hero.reaction_ready_at = 0
	hero.shield_until = 0
	if set_up.is_valid():
		set_up.call()
	_dice(sim, faces)
	sim.take_events()
	var move := foe.move("attack")
	sim.Blows.strike(sim, foe, hero, move["name"], move["dice"][0], move["dice"][1], move["dice"][2], Threats.shoots(foe))
	_last = sim.take_events()
	return _of(_last, "attack")[0]["data"]


var _last: Array[Dictionary] = []


## The guard's arm and the lookout's arrow, each begun and come true, against every armor and state of the table.
func _parts() -> void:
	var sim := await _post()
	var hero: Actor = sim.actors[1]
	hero.max_hp = 200
	hero.stats = hero.stats.duplicate(true)
	var guard: Actor = sim.actors[GUARD]
	var low := await _wall(sim, 1.05)
	var high := await _wall(sim, 1.3)
	for shoots: bool in [false, true]:
		for ac: int in PARTS:
			hero.stats["ac"] = ac
			for i in 5:
				var body := _again(sim, Vector3(0, 0, -1.4 if not shoots else -10.0))
				sim.actors[2].hp = sim.actors[2].max_hp
				if not shoots:
					body.position = SKY + FAR
					body = guard
					body.position = SKY
					body.yaw = 0.0
					body.attack_ready_at = 0
				else:
					guard.position = SKY + FAR
				hero.reckless_until = sim.tick + 9999 if i == 1 else 0
				body.sapped_until = sim.tick + 9999 if i == 2 else 0
				low.position = hero.position + Vector3(0, 0, 0.3 if i == 3 else 90.0)
				high.position = hero.position + Vector3(0, 0, 0.3 if i == 4 else 90.0)
				await t.physics_frame
				await t.physics_frame
				_dice(sim, [6, 4])
				if shoots:
					Threats.start_aim(sim, body, hero)
				else:
					Threats.start_swing(sim, body, hero)
				sim.tick = body.windup_until
				sim.take_events()
				Threats.step(sim, [body.id])
				var told: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
				var part: float = PARTS[ac][i]
				var name := "%s, AC %d, case %d" % [body.kind, ac, i]
				t.check(told["damage"] == maxi(1, roundi(9 * part / 100.0)) and hero.hp == 200 - told["damage"], "%s: %.2f%% of 9: %s" % [name, part, told])
				t.check(told["hit"] and not told["crit"] and not told.has("face") and told["chance"] == roundi(part) and sim.dice.queued() == 1, "%s: nothing is thrown but the die of the weapon: %s" % [name, told])
				t.check(told["cover"] == [0, 0, 0, 2, 5][i] and told["ac"] == ac + told["cover"] and int(told["adv"]) - int(told["dis"]) == [0, 1, -1, 0, 0][i], "%s: and says why: %s" % [name, told])
	low.free()
	high.free()
	# The might of the keeper is in the damage before it is weighed; a curse without its die.
	hero.stats["ac"] = 16
	hero.reckless_until = 0
	guard.position = SKY
	hero.position = SKY + Vector3(0, 0, -1.4)
	guard.stats = guard.stats.duplicate(true)
	guard.stats["might"] = 70
	t.check(_struck(sim, guard, hero, [7])["damage"] == 4, "70% of ten, and half of it")
	guard.stats.erase("might")
	sim.charms.append({"id": "bane", "by": 2, "n": 1, "until": sim.tick + 99999, "targets": [GUARD], "at": Vector3.ZERO, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0})
	var cursed := _struck(sim, guard, hero, [7, 7])
	t.check(cursed["chance"] == 38 and cursed["damage"] == 4 and sim.dice.queued() == 1, "a bane is two and a half off the bonus: %s" % cursed)
	sim.charms.clear()
	# What the rules take from the damage they take from the whole of it.
	guard.ailments.clear()
	hero.brews["resist_bludgeoning"] = sim.tick + 9999
	t.check(_struck(sim, guard, hero, [8])["damage"] == 3, "half of eleven, and half of that")
	_done(sim)
	t.groups_done += 1


## A wall across the way, so high from the feet of whoever stands behind it.
func _wall(sim: Match, high: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, high, 0.05)
	shape.position.y = high / 2
	wall.add_child(shape)
	wall.collision_layer = C.LAYER_WORLD
	sim.get_parent().add_child(wall)
	return wall


## Whoever has got away in time takes nothing at all, and spends nothing on it.
func _step_away() -> void:
	for mode: String in [Combat.NEW, Combat.OLD]:
		var sim := await _post(mode)
		sim.spawn_keeper()
		sim.brains.clear()
		var keeper: Actor = sim.actors.values().filter(func(body: Actor) -> bool: return body.kind == "keeper")[0]
		var wizard: Actor = sim.actors[2]
		wizard.react = "first"
		for body: Actor in [sim.actors[GUARD], sim.actors[OTHER], keeper]:
			for away: bool in [false, true]:
				for id: int in [GUARD, OTHER, keeper.id]:
					sim.actors[id].position = SKY + FAR
				_again(sim, Vector3(60, 0, 0))
				body.position = SKY
				body.yaw = 0.0
				body.attack_ready_at = 0
				wizard.position = SKY + Vector3(0, 0, -1.4 if body.kind != "lookout" else -8.0)
				wizard.reaction_ready_at = 0
				wizard.shield_until = 0
				wizard.slots = [4, 3, 2]
				wizard.conc = {"kind": "faith", "targets": [], "until": sim.tick + 99999}
				if Threats.shoots(body):
					Threats.start_aim(sim, body, wizard)
				else:
					Threats.start_swing(sim, body, wizard)
				sim.tick = body.windup_until
				if away:
					wizard.position += Vector3(4.5, 0, 0)
				_dice(sim, [15, 6, 6, 15, 15, 15])
				sim.take_events()
				Threats.step(sim, [body.id])
				var events := sim.take_events()
				var name := "%s: %s, away: %s" % [mode, body.kind, away]
				t.check(_of(events, "attack").size() == int(not away) and (wizard.hp < wizard.max_hp) != away, "%s: %s" % [name, events])
				t.check(_of(events, "concentration").size() == int(not away) and (wizard.reaction_ready_at > sim.tick) != away and (wizard.slots[0] == 4) == away, "%s: nor does it cost a thing" % name)
				t.check(away or _of(events, "attack")[0]["data"].has("face") == (mode == Combat.OLD), "%s: a d20 only in the old way" % name)
		_done(sim)
	t.groups_done += 1


## What a reaction does to a blow that is not thrown for.
func _answers() -> void:
	var sim: Match = await _duel("wizard")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.stats = hero.stats.duplicate(true)
	hero.stats["ac"] = 16
	# The Shield: five more armor for this blow and the round. The careful setting keeps it for a blow that may fell.
	for case: Array in [["save", 32, false], ["save", 7, false], ["save", 6, true], ["first", 32, true], ["off", 1, false]]:
		var told := _struck(sim, guard, hero, [7], func() -> void:
			hero.react = case[0]
			hero.slots = [4, 3, 2]
			hero.max_hp = maxi(hero.max_hp, 32)
			hero.hp = case[1])
		var up: bool = case[2]
		t.check((hero.shield_until > sim.tick) == up and hero.slots[0] == (3 if up else 4) and told["ac"] == (21 if up else 16) and told["chance"] == (25 if up else 50) and told["damage"] == (3 if up else 5), "%s with %d health: raised %s: %s" % (case + [told]))
	hero.react = "save"
	hero.slots = [4, 3, 2]
	t.check(_struck(sim, guard, hero, [7], func() -> void:
		hero.hp = 6
		hero.temp_hp = 1)["ac"] == 16, "borrowed health counts")
	hero.temp_hp = 0
	guard.stats = guard.stats.duplicate(true)
	guard.stats["might"] = 70
	t.check(_struck(sim, guard, hero, [7], func() -> void: hero.hp = 5)["ac"] == 16 and _struck(sim, guard, hero, [7], func() -> void: hero.hp = 4)["ac"] == 21, "and so does the might of whoever strikes")
	guard.stats.erase("might")
	hero.slots = [4, 3, 2]
	hero.stats["ac"] = 40
	t.check(_struck(sim, guard, hero, [7], func() -> void: hero.hp = 1)["ac"] == 40 and hero.slots[0] == 4, "nor is it spent where it changes nothing")
	_done(sim)
	# The rogue halves the wound, a fighter beside spoils the blow, a monk takes it away and gives it back.
	for case: Array in [["rogue", "dodge", [7], 3], ["monk", "deflect", [8, 1], maxi(0, roundi((11 - 1 - C.DEFLECT) * 0.5))]]:
		sim = await _duel(case[0])
		hero = sim.actors[1]
		hero.stats = hero.stats.duplicate(true)
		hero.stats["ac"] = 16
		var told := _struck(sim, sim.actors[GUARD], hero, case[2], func() -> void: hero.react = case[1])
		t.check(told["damage"] == case[3] and told["chance"] == 50 and told["hit"] and hero.reaction_ready_at > sim.tick and told.has("dodged" if case[0] == "rogue" else "deflected"), "%s answers the damage, not the chance: %s" % [case[0], told])
		if case[0] == "monk":
			# A keeper's anchor is more than the hand can hold: what is left of the whole is weighed.
			told = _struck(sim, sim.actors[GUARD], hero, [8, 8, 1], func() -> void:
				hero.max_hp = 90
				hero.hp = 90
				sim.actors[GUARD].stats = sim.actors[GUARD].stats.duplicate(true)
				sim.actors[GUARD].stats["moves"]["attack"]["dice"] = [2, 8, 13])
			t.check(told["deflected"] == 1 + C.DEFLECT and told["damage"] == roundi((29 - 1 - C.DEFLECT) * 0.5), "after the hand of the monk: %s" % told)
			hero.poise = 3
			told = _struck(sim, sim.actors[GUARD], hero, [1, 1, 10, 2, 4, 4], func() -> void:
				hero.react = "all"
				sim.actors[GUARD].stats["moves"]["attack"]["dice"] = [1, 8, 3])
			t.check(told["damage"] == 0 and _of(_last, "give_back").size() == 1 and hero.poise == 2, "nothing left: it goes back: %s" % [_last])
		_done(sim)
	sim = await _duel("bard")
	hero = sim.actors[1]
	guard = sim.actors[GUARD]
	sim.add_hero(2, "fighter")
	var friend: Actor = _put(sim, 2, FREE + Vector3(0, 0, 60))
	hero.stats = hero.stats.duplicate(true)
	hero.stats["ac"] = 16
	# A word at the blow takes its die off the bonus, one at the damage off the whole damage.
	for case: Array in [["save", 38, [7, 6], 50, 5, 0], ["save", 6, [6, 7], 20, 2, 1], ["damage", 38, [7, 6], 50, 2, 1], ["off", 1, [7, 6], 50, 5, 0]]:
		var told := _struck(sim, guard, hero, case[2], func() -> void:
			hero.react = case[0]
			hero.verses = 3
			hero.hp = case[1])
		var words := _of(_last, "retort")
		t.check(told["chance"] == case[3] and told["damage"] == case[4] and words.size() == case[5] and hero.verses == 3 - case[5], "%s with %d health: %s" % [case[0], case[1], told])
		t.check(words.is_empty() or words[0]["data"]["damage"] == (case[0] == "damage") and words[0]["data"].has("weaker") == (case[0] == "save"), "and the word is told as what it does: %s" % [words])
	hero.react = "off"
	friend.position = hero.position + Vector3(0, 0, 1)
	var told := _struck(sim, guard, hero, [7])
	t.check(told["dis"] and told["chance"] == 25 and told["damage"] == 3 and friend.reaction_ready_at > sim.tick, "behind a friend's shield: %s" % told)
	# Over a helpless friend the bard reckons with a critical blow: the worst of it is 19, three quarters come through.
	friend.stats = friend.stats.duplicate(true)
	friend.stats["ac"] = 16
	friend.max_hp = 90
	Ailments.afflict(sim, friend, "paralyzed", GUARD, 600)
	for health: int in [15, 14]:
		_struck(sim, guard, friend, [4, 1, 1], func() -> void:
			hero.react = "save"
			hero.verses = 3
			hero.reaction_ready_at = 0
			friend.hp = health)
		t.check(hero.verses == (3 if health == 15 else 2), "a word for a friend with %d health: %s" % [health, _last])
	_done(sim)
	t.groups_done += 1


## A reflection takes the whole blow, and nobody answers what has not come.
func _glass() -> void:
	var sim: Match = await _duel("wizard")
	var hero: Actor = sim.actors[1]
	hero.react = "first"
	_charm(sim, "mirror_image", 3)
	var told := _struck(sim, sim.actors[GUARD], hero, [1, 1, 6, 8])
	t.check(not told["hit"] and told["glass"] == 2 and not told.has("damage") and hero.hp == hero.max_hp and hero.slots[0] == 4 and hero.reaction_ready_at == 0, "into the glass: %s" % told)
	told = _struck(sim, sim.actors[GUARD], hero, [1, 1, 8], func() -> void: hero.react = "off")
	t.check(told["hit"] and not told.has("glass") and hero.hp < hero.max_hp, "past it: %s" % told)
	_done(sim)
	t.groups_done += 1


## What hangs on being struck hangs on not having got away.
func _after_it() -> void:
	var sim: Match = await _duel("priest")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.stats = hero.stats.duplicate(true)
	hero.stats["ac"] = 19
	_struck(sim, guard, hero, [1, 2, 15], func() -> void:
		hero.conc = {"kind": "bless", "targets": [1], "until": sim.tick + 99999}
		hero.hidden = 12
		hero.channel_until = sim.tick + 50)
	t.check(_of(_last, "concentration").size() == 1 and _of(_last, "concentration")[0]["data"]["dc"] == 10 and hero.hidden == 0 and hero.channel_until == 0, "the least wound shakes a spell, breaks off work and gives the hidden away: %s" % [_last])
	# At arm's length of the helpless: critical, as in the rules, and two failures of the dying.
	hero.conc = {}
	var told := _struck(sim, guard, hero, [4, 4], func() -> void:
		hero.fall_out()
		hero.hp = 0
		hero.dying = true
		hero.tally = {"successes": 0, "failures": 0})
	t.check(told["crit"] and told["faces"].size() == 2 and told["adv"] and told["chance"] == 58 and told["damage"] == 6 and hero.tally["failures"] == 2, "a blow at the fallen: %s, %s" % [told, hero.tally])
	_done(sim)
	sim = await _post()
	hero = sim.actors[1]
	hero.max_hp = 90
	hero.position = SKY + Vector3(0, 0, -10)
	told = _struck(sim, sim.actors[OTHER], hero, [4, 4], func() -> void: hero.ailments = [])
	var whole: int = told["damage"]
	told = _struck(sim, sim.actors[OTHER], hero, [4, 4], func() -> void: Ailments.afflict(sim, hero, "paralyzed", OTHER, 600))
	t.check(told["hit"] and not told["crit"] and told["faces"].size() == 1 and told["damage"] > whole, "an arrow from afar at the helpless is no critical one, only surer: %s" % told)
	# What a strengthless arm lacks is lacking in the whole blow: ten less eight, and a quarter of that.
	hero.ailments.clear()
	hero.stats = hero.stats.duplicate(true)
	hero.stats["ac"] = 16
	var guard_too: Actor = sim.actors[GUARD]
	guard_too.position = SKY + Vector3(0, 0, -11.2)
	sim.actors[2].conc = {"kind": "enfeeble", "targets": [GUARD], "until": sim.tick + 999}
	told = _struck(sim, guard_too, hero, [7, 8])
	t.check(told["dis"] and told["damage"] == 1, "an arm without strength: %s" % told)
	_done(sim)
	t.groups_done += 1


## The dead, the steed and the hound strike the same way; the hound's teeth do not keep a foe down for good.
func _followers() -> void:
	for mode: String in [Combat.NEW, Combat.OLD]:
		var sim := await _post(mode)
		var guard: Actor = sim.actors[GUARD]
		var new := mode == Combat.NEW
		var hero: Actor = sim.actors[1]
		sim.minds.clear()
		var mind: RefCounted = sim.Hound.new()
		for kind: String in ["skeleton", "zombie", "steed", "hound"]:
			var pet: Actor = Following.make(sim, hero, kind, "celestial" if kind == "steed" else "")
			sim.minds.clear()
			pet.position = SKY
			for far: bool in [false, true]:
				if far and kind != "skeleton":
					continue
				_again(sim, FAR).position = SKY + FAR
				guard.position = SKY + Vector3(0, 0, -20.0 if far else -1.2)
				guard.max_hp = 999
				guard.hp = 999
				guard.prone = false
				guard.steady_until = 0
				pet.attack_ready_at = 0
				_dice(sim, [4] if new else [15, 4, 4])
				mind._close(sim, pet, guard, sim.tick)
				var blows := _of(sim.take_events(), "attack")
				var told: Dictionary = blows[0]["data"] if blows.size() == 1 else {}
				t.check(told.get("hit", false) and told.has("face") != new and told.has("chance") == new, "%s: %s, far %s: %s" % [mode, kind, far, told])
				if new and not told.is_empty():
					var plus: int = _bond(sim, hero) if kind == "steed" else pet.stats["attack"]
					var whole: int = 4 + told["damage_bonus"]
					t.check(told["chance"] == roundi((21 + plus - 15) * 5) and told["damage"] == roundi(whole * told["chance"] / 100.0), "%s: by its own bonus %d: %s" % [kind, plus, told])
			if kind == "hound":
				t.check(guard.prone, "%s: the teeth throw down" % mode)
				guard.prone = false
				for firm: int in [30, 0]:
					guard.steady_until = sim.tick + firm
					pet.attack_ready_at = 0
					_dice(sim, [4] if new else [15, 4])
					mind._close(sim, pet, guard, sim.tick)
					t.check(guard.prone == (firm == 0 or not new), "%s: again, firm for %d ticks: %s" % [mode, firm, guard.prone])
					guard.prone = false
			pet.position = SKY + FAR * 2
		_done(sim)
	t.groups_done += 1


func _bond(sim: Match, hero: Actor) -> int:
	return sim.Scrolls.skill_of(hero) + sim.Skills.PROFICIENCY


## A foe's blow at whoever walks away, the master's blow with a foe's body, a hero's own chase; and the wave and the
## light: in the new way nobody throws against them either (sim/zone.gd).
func _others() -> void:
	for mode: String in [Combat.NEW, Combat.OLD]:
		var sim := await _post(mode)
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		var new := mode == Combat.NEW
		sim.spawn_keeper()
		sim.brains.clear()
		var keeper: Actor = sim.actors.values().filter(func(body: Actor) -> bool: return body.kind == "keeper")[0]
		_again(sim, Vector3(0, 0, -1.2))
		sim.actors[OTHER].position = SKY + FAR
		keeper.position = SKY + FAR
		guard.position = SKY
		for by: Array in [[guard, hero, not new], [hero, guard, not new]]:
			by[0].reaction_ready_at = 0
			_dice(sim, [15, 4, 4])
			sim.take_events()
			Reactions.strike_leaving(sim, by[0], by[1])
			t.check(_of(sim.take_events(), "attack")[0]["data"].has("face") == by[2], "%s: %s after whoever leaves" % [mode, by[0].kind])
		hero.hp = hero.max_hp
		guard.yaw = 0.0
		guard.attack_ready_at = 0
		t.check(Threats.by_hand(sim, guard) == "", "the master's hand")
		sim.tick = guard.windup_until
		_dice(sim, [15, 4, 4])
		sim.take_events()
		Threats.step(sim, [GUARD])
		t.check(_of(sim.take_events(), "attack")[0]["data"].has("face") != new, "%s: strikes as the guard does" % mode)
		guard.position = SKY + FAR
		keeper.position = SKY
		hero.position = SKY + Vector3(0, 0, -6)
		for good: bool in [false, true]:
			for light: bool in [false, true]:
				hero.max_hp = 99
				hero.hp = 99
				var throw: Array = [4, 4, 4].slice(0, C.BEAM_DICE[0] if light else 3) + [20 if good else 2]
				_dice(sim, throw)
				sim.take_events()
				if light:
					Threats._beam(sim, [hero])
				else:
					Threats._wave(sim, keeper, {"dir": Vector3(0, 0, -1), "from": SKY}, [hero])
				var row: Dictionary = _of(sim.take_events(), "beam" if light else "wave")[0]["data"]["victims"][0]
				if new:
					t.check(row["part"] > 0 and row["part"] < 100 and not row.has("face") and sim.dice.queued() == 1, "%s: no throw of the hero, light %s: %s" % [mode, light, row])
				else:
					t.check(row["saved"] == good and row["face"] > 0, "%s: the hero's own throw, light %s: %s" % [mode, light, row])
		_done(sim)
	t.groups_done += 1
