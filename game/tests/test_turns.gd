extends "res://tests/test_heroes.gd"
## The turn of a hero in the new way of fighting: how many blows each class has in it, what else there is, and that the
## server, the plates of the screen and the words of a refusal go by one reckoning (core/turns.gd).

const Combat := preload("res://core/combat.gd")
const Kin := preload("res://core/kin.gd")
const Turns := preload("res://core/turns.gd")
const Gear := preload("res://sim/gear.gd")
const Save := preload("res://sim/save.gd")
const Tempo := preload("res://sim/tempo.gd")
const GameView := preload("res://view/game_view.gd")
const TurnBar := preload("res://view/turn_bar.gd")
const GUARD := 100
const SPOT := Vector3(0, 0, 6)
## [class, what is in the hand or what it is turned into, blows in a turn when the left button is held]
const TURNS := [
	["fighter", "", 2], ["paladin", "", 2], ["barbarian", "", 2], ["monk", "", 2], ["ranger", "", 2], ["ranger", "sword", 3], # the light blade follows
	["rogue", "", 1], ["rogue", "sword", 1], ["wizard", "", 1], ["priest", "", 1], ["bard", "", 1], ["sorcerer", "", 1],
	["druid", "", 1], ["druid", "wolf", 1], ["druid", "bear", 2], ["druid", "cat", 1], ["warlock", "", 2], ["warlock", "blade", 2], # two beams of one blast
]
const ELSEWHERE := Vector3(-10, 0, -8)


func run(tree: SceneTree) -> void:
	t = tree
	await _held()
	await _old_way()
	await _surge()
	await _no_magic()
	await _whole()
	await _one_shove()
	await _wonder()
	await _haste()
	await _busy_hands()
	await _gifts()
	await _foes()
	await _kept()
	await _seen()


func _fight(kind: String, way := "", combat := Combat.NEW) -> Match:
	var sim: Match = await _party([kind])
	sim.combat = combat
	sim.tick = 1000
	for id: int in sim.actors:
		if id not in [1, GUARD]:
			sim.actors[id].position = ELSEWHERE
	var hero: Actor = sim.actors[1]
	if way in ["sword", "blade"]:
		hero.weapon = way
	elif way != "":
		hero.shape = way
		hero.form_until = 99999999
		hero.wear(way)
	hero.arrows = 100
	hero.react = "off"
	_again(sim)
	return sim


func _again(sim: Match) -> Actor:
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	_ready_again(hero)
	hero.buffered = {}
	hero.beams = {}
	hero.conc = {}
	hero.disengage_until = 0
	hero.eluding_until = 0
	hero.nick_at = 0
	hero.haste_next = 0
	guard.max_hp = 99999
	guard.hp = 99999
	_stay(sim)
	sim.take_events()
	return hero


## Nobody is moved by the blows, and the guard does not answer them.
func _stay(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	guard.position = SPOT + Vector3(1.2, 0, 0)
	guard.prone = false
	guard.reaction_ready_at = 99999999
	hero.position = SPOT if hero.form != "" or hero.weapon in ["sword", "blade"] or hero.kind in ["fighter", "barbarian", "paladin", "monk"] else SPOT - Vector3(5, 0, 0)
	hero.hp = hero.max_hp
	hero.face_towards(guard.position)


func _hit(sim: Match) -> String:
	return sim.command(1, "attack", {"target": GUARD, "aim": sim.actors[GUARD].position + Vector3(0, 1.0, 0), "moment": sim.tick})


## The left button held so long: the ticks a blow, an arrow or a beam came at.
func _hold(sim: Match, ticks: int) -> Array:
	var at: Array = []
	for i in ticks:
		_stay(sim)
		_hit(sim)
		for event: Dictionary in sim.take_events():
			if event["data"].get("actor", 0) == 1 and (event["kind"] in ["flame", "mock"] or event["data"].get("target", 0) == GUARD and event["data"].has("hit")):
				at.append(sim.tick)
		sim.step()
		for event: Dictionary in sim.take_events():
			if event["data"].get("actor", 0) == 1 and (event["kind"] in ["flame", "mock"] or event["data"].get("target", 0) == GUARD and event["data"].has("hit")):
				at.append(sim.tick)
	return at


func _held() -> void:
	for case: Array in TURNS:
		var name := "%s %s" % [case[0], case[1]]
		var sim := await _fight(case[0], case[1])
		var from := sim.tick
		var at := _hold(sim, C.ROUND * 3)
		for turn in 3:
			var mine := at.filter(func(tick: int) -> bool: return (tick - from) / C.ROUND == turn)
			t.check(mine.size() == case[2], "%s, turn %d: %d blows, not %d: %s" % [name, turn + 1, mine.size(), case[2], mine])
		_done(sim)
	t.groups_done += 1


## Without turns the pause of the weapon is all there is, as before.
func _old_way() -> void:
	var sim := await _fight("fighter", "", Combat.OLD)
	var hero: Actor = sim.actors[1]
	t.check(_hold(sim, C.ROUND - 1).size() == ceili((C.ROUND - 1.0) / C.SWORD_INTERVAL) and hero.hands_at == 0 and hero.blows == 0, "the old way: a blow for every pause of the sword")
	_again(sim)
	hero.surges = 1
	t.check(_hit(sim) == "" and hero.attack_ready_at == sim.tick + C.SWORD_INTERVAL and sim.command(1, "skill", {"n": 3}) == "" and hero.surge_swings == 2 and hero.attack_ready_at == sim.tick and hero.extra_until == 0, "the surge of the old way: quick swings")
	for clock: String in ["hands", "blows", "extra"]:
		t.check(not hero.state().has(clock), "nothing new in the snapshot of the old way: %s" % clock)
	_done(sim)
	t.groups_done += 1


## Action Surge: one more action, whatever it is spent on, and only one.
func _surge() -> void:
	var sim := await _fight("fighter")
	var hero := _again(sim)
	hero.surges = 1
	t.check(_hold(sim, C.SWORD_INTERVAL * 2).size() == 2 and _hit(sim).begins_with("Удары этого хода уже потрачены: ещё "), "two blows, and the turn is over: %s" % _hit(sim))
	t.check(sim.command(1, "skill", {"n": 3}) == "" and hero.surges == 0, "the surge")
	t.check(_hold(sim, C.SWORD_INTERVAL * 2).size() == 2 and _hit(sim) != "", "gives two more, not three")
	t.check(_hold(sim, C.ROUND - C.SWORD_INTERVAL * 4 - 1).is_empty(), "and nothing else until the turn is over")
	t.check(_hold(sim, C.ROUND).size() == 2, "the next turn is a plain one")
	_again(sim)
	hero.surges = 1
	t.check(_hit(sim) == "" and sim.command(1, "skill", {"n": 3}) == "" and _hit(sim) == "" and hero.hands_at == sim.tick + C.SWORD_INTERVAL and hero.surge_swings == 0, "at once after a blow, but at the pace of the sword from then on")
	# Used beforehand, it is not lost to the action that was there anyway.
	_again(sim)
	hero.surges = 1
	t.check(sim.command(1, "skill", {"n": 3}) == "" and _hold(sim, C.ROUND - 1).size() == 4, "used first: four blows as well")
	# On something else.
	_again(sim)
	hero.surges = 1
	t.check(_hit(sim) == "" and sim.command(1, "withdraw", {}) != "" and sim.command(1, "skill", {"n": 3}) == "" and sim.command(1, "withdraw", {}) == "" and hero.disengage_until > sim.tick, "a blow, the surge and away")
	t.check(sim.command(1, "elude", {}) != "", "but not a third action")
	# It is for this turn only.
	_again(sim)
	hero.surges = 1
	sim.command(1, "withdraw", {})
	sim.command(1, "skill", {"n": 3})
	hero.attack_ready_at += C.ROUND * 2
	sim.tick += C.ROUND - 1
	t.check(Tempo.main_ready(sim, hero), "the extra action waits for a turn")
	sim.tick += 1
	t.check(not Tempo.main_ready(sim, hero), "and no longer")
	_done(sim)
	t.groups_done += 1


## The one more action is not for a spell, whoever casts it: the blood of the fighter or a wand. Everything else is as before.
func _no_magic() -> void:
	var words := "Всплеск действий — не для магии, своё действие потрачено: ещё "
	var seen := {}
	for origin: String in ["elf:wood", "elf:drow", "gnome:forest", "tiefling:infernal", "tiefling:abyssal", "tiefling:chthonic", "dragonborn:red"]:
		var sim: Match = await _party([])
		sim.phase = "lobby"
		sim.add_hero(1, "fighter", "", "", origin)
		sim.phase = "running"
		sim.combat = Combat.NEW
		sim.tick = 1000
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		for gift: String in Kin.gifts(hero.kin, hero.line):
			var facts: Dictionary = Kin.GIFTS[gift]
			if facts["cost"] not in ["action", "attack"]:
				continue
			var name := "%s, %s" % [origin, gift]
			var use := func() -> String:
				return sim.command(1, "kin", {"id": gift, "target": GUARD if facts["aim"] == "foe" else 0, "aim": guard.position + Vector3(0, 1.0, 0)})
			var surged := func() -> void:
				_again(sim)
				hero.surges = 1
				hero.slot_lock_until = 0
			# The action is gone, the surge is there.
			surged.call()
			t.check(sim.command(1, "withdraw", {}) == "" and sim.command(1, "skill", {"n": 3}) == "", "%s: away, and the surge" % name)
			var before := [hero.clocks(), hero.kin_used.duplicate(true), hero.temp_hp, hero.conc.duplicate(true), guard.hp]
			var magic: bool = facts.get("magic", false)
			var said: String = use.call()
			var wait := Turns.left(hero.clocks(), Turns.MAGIC, sim.tick)
			seen[gift] = magic
			if not magic:
				t.check(said == "" and hero.extra_until == 0, "%s: a breath is a blow, not a spell: %s" % [name, said])
				continue
			t.check(said.begins_with(words) and wait == C.ROUND, "%s: %s" % [name, said])
			t.check([hero.clocks(), hero.kin_used, hero.temp_hp, hero.conc, guard.hp] == before, "%s: and it costs nothing" % name)
			t.check(TurnBar.read(hero.state(), sim.tick)[0].slice(1) == [true, 1.0, "· не магия"], "%s: the plate: %s" % [name, TurnBar.read(hero.state(), sim.tick)[0]])
			t.check(_hit(sim) == "" and hero.extra_until == 0 and hero.blows == 1, "%s: a blow is made with it" % name)
			# The action of the turn is there: it goes on the spell, the surge waits.
			surged.call()
			t.check(sim.command(1, "skill", {"n": 3}) == "", "%s: the surge first" % name)
			said = use.call()
			t.check(said == "" and hero.extra_until > sim.tick and hero.attack_ready_at == sim.tick + C.ROUND, "%s: the spell takes the plain action: %s" % [name, said])
			sim.tick += Turns.PAUSE
			t.check(use.call().begins_with(words) and _hit(sim) == "", "%s: and the other one is a blow again" % name)
		_done(sim)
	var spells := Kin.GIFTS.keys().filter(func(gift: String) -> bool: return Kin.GIFTS[gift]["cost"] == "action" and gift != "hide")
	t.check(spells.all(func(gift: String) -> bool: return seen.get(gift, false)) and seen["cone"] == false, "every spell of the blood was tried: %s" % seen)
	# Things: a wand casts, a flask is thrown.
	var sim := await _fight("fighter")
	var hero := _again(sim)
	hero.surges = 1
	var wand := Gear.add(sim, "wand_missiles", 1)
	var flask := Gear.add(sim, "acid", 1)
	sim.command(1, "withdraw", {})
	sim.command(1, "skill", {"n": 3})
	var charges: int = wand["left"]
	var said := sim.command(1, "item", {"do": "use", "id": wand["id"], "target": GUARD})
	t.check(said.begins_with(words) and wand["left"] == charges and hero.lent == 0, "a wand: %s" % said)
	t.check(sim.command(1, "item", {"do": "use", "id": flask["id"], "target": GUARD}) == "" and hero.extra_until == 0, "a flask is no magic")
	t.check(sim.command(1, "item", {"do": "use", "id": wand["id"], "target": GUARD}).begins_with("Действие этого хода уже потрачено: ещё "), "without the surge the words are the plain ones")
	_done(sim)
	t.groups_done += 1


## An action begun with a blow is an Attack action to its end; another one leaves no blows.
func _whole() -> void:
	var sim := await _fight("fighter")
	var hero := _again(sim)
	t.check(_hit(sim) == "" and hero.blows == 1, "the first of two")
	t.check(_hit(sim).begins_with("Руки ещё заняты: ещё "), "the second not at once: %s" % _hit(sim))
	sim.tick += C.SWORD_INTERVAL
	t.check(sim.command(1, "withdraw", {}).begins_with("Действие этого хода уже потрачено: ещё ") and hero.disengage_until == 0, "a whole action is not there any more")
	hero.hp = 5
	t.check(sim.command(1, "skill", {"n": 2}) == "" and sim.command(1, "skill", {"n": 2}).begins_with("Бонусное действие этого хода уже потрачено: ещё "), "one bonus action beside it")
	sim.tick += C.ROUND / 2
	t.check(_hit(sim) == "" and hero.blows == 0, "the second blow may wait")
	t.check(hero.attack_ready_at == 1000 + C.ROUND, "and does not put off the next turn")
	_again(sim)
	_hit(sim)
	sim.tick += C.ROUND
	t.check(Turns.blows(hero.clocks(), sim.tick) == 0 and _hit(sim) == "" and hero.blows == 1, "a blow not made is not saved up")
	_again(sim)
	t.check(sim.command(1, "withdraw", {}) == "" and _hit(sim).begins_with("Удары этого хода уже потрачены: ещё "), "nor is there a blow after another action")
	# A push and a grapple are blows of the same action.
	_again(sim)
	t.check(sim.command(1, "shove", {"target": GUARD}) == "" and hero.blows == 1, "a push is one of the two")
	_done(sim)
	t.groups_done += 1


## One shove in an action, whichever of its blows it is; the other one is a blow. The grapple has no such limit.
func _one_shove() -> void:
	for kind: String in ["fighter", "barbarian"]:
		var sim := await _fight(kind)
		var hero := _again(sim)
		var guard: Actor = sim.actors[GUARD]
		var shove := func(knock := false) -> String:
			_stay(sim)
			sim.dice._queue.clear()
			sim.dice.script_faces([1])
			return sim.command(1, "shove", {"target": GUARD, "knock": knock})
		var pause := func() -> void:
			sim.tick += maxi(hero.hands_at - sim.tick, 0)
			_stay(sim)
		# A shove and a blow, a blow and a shove.
		t.check(shove.call() == "" and hero.blows == 1 and hero.state()["shoved"], "%s: a shove" % kind)
		var clocks := hero.clocks()
		var stood := guard.position
		var words: String = sim.command(1, "shove", {"target": GUARD})
		t.check(words == Turns.shoved(clocks, sim.tick) and words.begins_with("Толчок — раз за действие"), "%s: at once after it: %s" % [kind, words])
		pause.call()
		stood = guard.position
		sim.take_events()
		for knock: bool in [false, true]:
			t.check(sim.command(1, "shove", {"target": GUARD, "knock": knock}) == words and sim.command(1, "skill", {"n": 1, "alt": knock, "target": GUARD}) == words, "%s: no second shove, down %s" % [kind, knock])
		t.check(hero.clocks() == clocks and guard.position == stood and not guard.prone and sim.take_events().is_empty(), "%s: and it costs nothing" % kind)
		t.check(_hit(sim) == "" and hero.blows == 0 and hero.attack_ready_at == clocks["attack_ready"], "%s: but the blow is there" % kind)
		pause.call()
		t.check(shove.call().begins_with("Удары этого хода уже потрачены: ещё "), "%s: the turn is over" % kind)
		sim.tick = hero.attack_ready_at
		t.check(_hit(sim) == "" and not hero.state().has("shoved"), "%s: the next turn, a blow first" % kind)
		pause.call()
		t.check(shove.call(true) == "" and guard.prone and hero.blows == 0, "%s: and a shove after it" % kind)
		# A blow not made is lost with its turn, and the shove of that turn is forgotten.
		_again(sim)
		t.check(shove.call() == "", "%s: a shove" % kind)
		sim.tick += C.ROUND
		t.check(shove.call() == "" and hero.blows == 1, "%s: the next turn has its own" % kind)
		if kind != "fighter":
			_done(sim)
			continue
		# The surge is another action with a shove of its own; the blow left of the first one goes first.
		_again(sim)
		hero.surges = 1
		t.check(shove.call() == "" and sim.command(1, "skill", {"n": 3}) == "" and shove.call() == words, "the surge does not make two shoves of one action")
		t.check(_hit(sim) == "" and hero.blows == 0, "the blow left")
		pause.call()
		t.check(shove.call() == "" and hero.extra_until == 0 and hero.blows == 1, "the shove of the second action")
		pause.call()
		t.check(shove.call() == words and _hit(sim) == "", "and a blow")
		# Something else done with the surge meanwhile does not give the first action another shove.
		_again(sim)
		hero.surges = 1
		t.check(shove.call() == "" and sim.command(1, "skill", {"n": 3}) == "" and sim.command(1, "withdraw", {}) == "", "a shove, the surge and away")
		pause.call()
		t.check(shove.call() == words and _hit(sim) == "", "still one shove")
		_again(sim)
		sim.Scrolls.quicken(sim, hero, C.ROUND * 9)
		t.check(shove.call() == "", "in haste")
		pause.call()
		t.check(_hit(sim) == "", "in haste, a blow")
		pause.call()
		t.check(hero.blows == 1 and shove.call() == words and _hit(sim) == "", "the blow of haste belongs to the same action")
		# A grapple is a blow as it was.
		_again(sim)
		hero.haste_until = 0
		hero.grip = "two"
		t.check(shove.call() == "", "a shove before the grapple")
		pause.call()
		t.check(sim.command(1, "skill", {"n": 4, "target": GUARD}) == "" and hero.blows == 0, "a shove and a grapple")
		# Half done, it is still half done after a load.
		_again(sim)
		hero.grip = ""
		shove.call()
		var kept := Save._take(hero, Save.ACTOR_FIELDS)
		hero.shoved = false
		Save._give(hero, Save.ACTOR_FIELDS, kept)
		t.check(hero.shoved, "saved and given back")
		sim.combat = Combat.OLD
		_again(sim)
		t.check(shove.call() == "" and not hero.shoved and not hero.state().has("shoved"), "the old way")
		sim.tick = hero.attack_ready_at
		t.check(shove.call() == "", "has no such limit")
		_done(sim)
	t.groups_done += 1


## A spell the master has let happen is an action too, and does not wait for one.
func _wonder() -> void:
	var sim := await _fight("wizard")
	sim.attended = true
	for early: bool in [false, true]:
		var mage := _again(sim)
		mage.slots.assign([4, 3, 2])
		if early:
			mage.attack_ready_at = sim.tick + 9
		t.check(sim.Wonders.cast(sim, mage, {"spell": "light"}) == "" and mage.attack_ready_at == sim.tick + C.ROUND, "a wonder takes the action, early %s: %d" % [early, mage.attack_ready_at - sim.tick])
	_done(sim)
	t.groups_done += 1


## Haste: one blow more, once in a round.
func _haste() -> void:
	for case: Array in [["fighter", 3], ["rogue", 2], ["wizard", 1]]:
		var sim := await _fight(case[0], "sword" if case[0] == "rogue" else "")
		_again(sim)
		sim.Scrolls.quicken(sim, sim.actors[1], C.ROUND * 9)
		var from := sim.tick
		var at := _hold(sim, C.ROUND * 2)
		for turn in 2:
			var mine := at.filter(func(tick: int) -> bool: return (tick - from) / C.ROUND == turn)
			t.check(mine.size() == case[1], "haste, %s, turn %d: %s" % [case[0], turn + 1, mine])
		_done(sim)
	t.groups_done += 1


## Putting something on takes the hands for a second, not the action of the turn.
func _busy_hands() -> void:
	var sim := await _fight("fighter")
	var hero := _again(sim)
	var blade := Gear.add(sim, "longsword_1", 1)
	t.check(sim.command(1, "item", {"do": "wear", "id": blade["id"]}) == "" and Tempo.main_left(sim, hero) == C.DON_TICKS and hero.attack_ready_at <= sim.tick, "busy for a second: %d" % Tempo.main_left(sim, hero))
	sim.tick += C.DON_TICKS
	t.check(sim.command(1, "withdraw", {}) == "", "and then the action is there")
	t.check(sim.command(1, "item", {"do": "off", "id": blade["id"]}) == "Руки ещё заняты", "not in the same moment")
	sim.tick += Turns.PAUSE
	t.check(sim.command(1, "item", {"do": "off", "id": blade["id"]}) == "", "but the rest of the turn is free for it")
	_done(sim)
	t.groups_done += 1


## Whatever gift is used, it takes one thing once: the spells the kinds share with the classes pay for themselves.
func _gifts() -> void:
	var tried := 0
	for origin: String in ["elf:high", "elf:wood", "elf:drow", "gnome:forest", "gnome:rock", "dwarf", "goliath:cloud", "halfling", "orc", "tiefling:infernal", "tiefling:abyssal", "tiefling:chthonic", "dragonborn:red", "dragonborn:blue"]:
		for kind: String in ["fighter", "wizard"]:
			var sim: Match = await _party([])
			sim.phase = "lobby"
			sim.add_hero(1, kind, "", "", origin)
			sim.phase = "running"
			sim.combat = Combat.NEW
			sim.tick = 1000
			var hero: Actor = sim.actors[1]
			for gift: String in Kin.gifts(hero.kin, hero.line):
				var cost: String = Kin.GIFTS[gift]["cost"]
				_again(sim)
				hero.slot_lock_until = 0
				var guard: Actor = sim.actors[GUARD]
				if sim.command(1, "kin", {"id": gift, "target": GUARD if Kin.GIFTS[gift]["aim"] == "foe" else 0, "aim": guard.position + Vector3(0, 1.0, 0) if Kin.GIFTS[gift]["aim"] != "place" or gift in ["faerie", "darkness", "illusion"] else hero.position + Vector3(2, 0, 0)}) != "":
					continue
				tried += 1
				var name := "%s, %s, %s" % [origin, kind, gift]
				t.check((hero.attack_ready_at == sim.tick + C.ROUND) == (cost in ["action", "attack"]), "%s: the action, if it is one" % name)
				t.check((hero.bonus_ready_at == sim.tick + C.ROUND) == (cost == "bonus"), "%s: the bonus action, if it is one" % name)
				t.check(hero.blows == (1 if cost == "attack" and kind == "fighter" else 0), "%s: a breath is one of the blows: %d" % [name, hero.blows])
			_done(sim)
	t.check(tried > 20, "gifts tried: %d" % tried)
	# Paid for twice, it would take the action of the surge as well.
	var folk: Match = await _party([])
	folk.phase = "lobby"
	folk.add_hero(1, "fighter", "", "", "elf:wood")
	folk.phase = "running"
	folk.combat = Combat.NEW
	folk.tick = 1000
	var elf := _again(folk)
	elf.surges = 1
	t.check(folk.command(1, "skill", {"n": 3}) == "" and folk.command(1, "kin", {"id": "stride", "target": 0, "aim": Vector3.ZERO}) == "" and elf.extra_until > folk.tick and elf.attack_ready_at == folk.tick + C.ROUND, "a gift leaves the action of the surge")
	_done(folk)
	t.groups_done += 1


## Foes and companions keep their own pace.
func _foes() -> void:
	for combat: String in [Combat.OLD, Combat.NEW]:
		var sim := await _fight("fighter", "", combat)
		var guard: Actor = sim.actors[GUARD]
		guard.attack_ready_at = 0
		Tempo.spend_main(sim, guard, C.GUARD_INTERVAL)
		t.check(guard.attack_ready_at == sim.tick + C.GUARD_INTERVAL and guard.hands_at == 0 and not Tempo.by_turns(sim, guard), "%s: the pace of the guard is its own" % combat)
		_done(sim)
	t.groups_done += 1


## A turn half done is still half done after a load.
func _kept() -> void:
	var sim := await _fight("fighter")
	var hero := _again(sim)
	hero.surges = 1
	sim.command(1, "skill", {"n": 3})
	_hit(sim)
	var was := hero.clocks()
	t.check(was.has("hands") and was.has("blows") and was.has("extra"), "all of it is in use: %s" % was)
	var kept := Save._take(hero, Save.ACTOR_FIELDS)
	_ready_again(hero)
	Save._give(hero, Save.ACTOR_FIELDS, kept)
	t.check(hero.clocks() == was, "saved and given back: %s" % hero.clocks())
	_done(sim)
	t.groups_done += 1


## The plates, the line of the keys and the server agree at every moment of a turn.
func _seen() -> void:
	for case: Array in [["fighter", "attack"], ["fighter", "withdraw"], ["wizard", "attack"], ["rogue", "attack"]]:
		var sim := await _fight(case[0])
		var hero := _again(sim)
		if case[1] == "attack":
			_hit(sim)
		else:
			sim.command(1, case[1], {})
		Tempo.spend_bonus(sim, hero)
		Tempo.spend_reaction(sim, hero)
		var from := sim.tick
		for wait: int in [0, 1, C.SURGE_INTERVAL, C.SWORD_INTERVAL - 1, C.SWORD_INTERVAL, 100, C.ROUND - 1, C.ROUND]:
			sim.tick = from + wait
			var state: Dictionary = sim.snapshot(false, 1)["actors"].filter(func(one: Dictionary) -> bool: return one["id"] == 1)[0]
			var name := "%s, %s, %d ticks after" % [case[0], case[1], wait]
			var plates := TurnBar.read(state, sim.tick)
			t.check(plates.map(func(plate: Array) -> String: return plate[0]) == [Turns.ACTION, Turns.BONUS, Turns.REACTION], "%s: three plates" % name)
			t.check(plates[0][1] == (Tempo.main_ready(sim, hero) or Turns.blows(hero.clocks(), sim.tick) > 0), "%s: the action: %s" % [name, plates[0]])
			t.check(plates[1][1] == Tempo.bonus_ready(sim, hero) and plates[2][1] == Tempo.reaction_ready(sim, hero), "%s: the other two: %s" % [name, plates])
			t.check((GameView.turn_wait(state, Turns.button(state), sim.tick) == "") == (Tempo.button_refusal(sim, hero) == ""), "%s: the left button: %s" % [name, Tempo.button_refusal(sim, hero)])
			if wait == C.ROUND - 1:
				t.check(plates[1][3] == "0.1 с" and Tempo.bonus_refusal(sim, hero).ends_with("ещё 0.1 с"), "%s: the same seconds: %s" % [name, plates[1]])
		_done(sim)
	t.check(TurnBar.read({"attack_ready": 0, "bonus_ready": 0, "reaction_ready": 0, "kind": "fighter", "weapon": "sword", "form": ""}, 5)[0][3] == "· ударов 2", "a fresh action says how many blows it is")
	t.groups_done += 1
