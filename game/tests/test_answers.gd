extends "res://tests/test_their_arrows.gd"
## The new way of fighting: the player answers with a reaction by hand. Every reaction by a real blow, pressed in its moment and
## not; what is promised before is what is told after; whom the fight does not wait for; what a question must not give away.

const Answers := preload("res://sim/answers.gd")
const Reactions := preload("res://sim/reactions.gd")
const Kindred := preload("res://sim/kindred.gd")
const Gear := preload("res://sim/gear.gd")
const Save := preload("res://sim/save.gd")

const FRIEND := 2
const THIRD := 3
const MOMENT := 18 # ticks: 0.6 s
## class, species: [the word, what is asked after the wound, the blow it is about ("" for that of the guard at the hero)]
const CASES := [
	["fighter", "", "protect", "friend"], ["wizard", "", "shield", ""], ["sorcerer", "", "shield", ""], ["rogue", "", "dodge", ""], ["bard", "", "cut_damage", ""], ["bard", "", "cut_damage", "friend"],
	["monk", "", "deflect", ""], ["paladin", "goliath:stone", "endure", ""], ["paladin", "goliath:stone", "endure", "wave"], ["paladin", "goliath:stone", "endure", "beam"],
	["warlock", "", "rebuke", ""], ["warlock", "", "rebuke", "wave"], ["paladin", "goliath:storm", "kin_answer", ""], ["wizard", "tiefling:infernal", "kin_answer", "wave"],
	["priest", "ring", "evade", "wave"], ["fighter", "ring", "evade", "beam"], ["rogue", "ring", "evade", "cargo"],
	["priest", "bardic", "bardic", "wave"], ["fighter", "bardic", "bardic", "beam"], ["rogue", "bardic", "bardic", "cargo"], ["wizard", "inspire", "inspire", "wave"], ["monk", "inspire", "inspire", "beam"], ["druid", "inspire", "inspire", "cargo"],
	 ["rogue", "", "dodge", "arrow"], ["wizard", "", "shield", "arrow"], ["wizard", "", "shield", "chase"], ["monk", "", "deflect", "chase"],
]
## What a reaction says of itself; the ring, the die of a bard and inspiration have events of their own.
const SAYS := {"protect": "прикрывает щитом", "shield": "накрывается «Щитом»", "dodge": "уклоняется", "deflect": "отводит удар", "cut_damage": "сбивает острым словом", "endure": "терпит, как камень"}


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	await _every()
	await _in_vain()
	await _twice()
	await _rules()
	await _nobody_waits()
	await _saved()
	await _secrets()
	await _runs_away()
	await _several()
	await _without()


## Everything a setting of R may answer with is asked about, or goes by itself for a reason that is written down.
func _table() -> void:
	t.check(Hand.ASK_TICKS == MOMENT, "0.6 s")
	var words: Array = C.REACTIONS_ANY.keys()
	for cls: String in C.REACTIONS:
		for way: Array in C.REACTIONS[cls]:
			words.append_array(way[2])
		t.check(Hand.ways(cls).slice(1) == C.REACTIONS[cls] and Hand.ways(cls)[0][0] == Hand.ASK, "%s: asked first, then the settings of the old way" % cls)
	for word: String in words:
		t.check(int(Hand.ASKED.has(word)) + int(Hand.ASKED_AFTER.has(word)) + int(word in Hand.UNASKED) + int(word == "cut_save") == 1, "%s: it is known when it is asked about" % word)
		t.check(word in Hand.UNASKED or word == "cut_save" or CASES.any(func(case: Array) -> bool: return case[2] == word) or word == "give_back" or word == "leaving", "%s: it is tried below, the last one in test_chase" % word)
	t.groups_done += 1


## The hero of this class, the guard before them, a friend beside with nothing to answer with; the keeper far off.
func _scene(cls: String, species := "") -> Match:
	var sim: Match = await _party([cls, "priest"])
	sim.combat = Combat.NEW
	sim.spawn_keeper()
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	if species == "ring":
		var ring := Gear.add(sim, "ring_evasion", 1)
		ring["worn"] = true
		Gear.refit(sim, hero)
	elif species in Hand.NO_REACTION:
		_gives(sim, species)
	elif species != "":
		hero.kin = species.get_slice(":", 0)
		hero.line = species.get_slice(":", 1)
	hero.kin_ready = true
	return sim


## Everybody fresh and in place, and the blow begun: [who strikes, null for the lantern, the tick it comes at].
func _begin(sim: Match, blow: String) -> Array:
	var hero: Actor = sim.actors[1]
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	var keeper: Actor = sim.actors[sim.KEEPER_ID]
	var lookout: Actor = sim.actors[OTHER]
	sim.hazards.clear()
	sim.held.clear()
	sim.replies.clear()
	for body: Actor in [guard, keeper, lookout]:
		body.position = SKY + FAR * (body.id - 90)
		body.max_hp = 999
		body.hp = 999
		body.attack_ready_at = 0
		body.reaction_ready_at = 0
		body.windup_until = 0
		body.yaw = 0.0
		body.ailments.clear()
	for body: Actor in [hero, friend]:
		body.max_hp = 200
		body.hp = 200
		body.reaction_ready_at = 0
		body.shield_until = 0
		body.prone = false
		body.slots = [4, 3, 2]
		body.verses = 4
		body.poise = 5
		body.kin_used = {}
		body.kin_ready = true
	hero.position = FREE if blow == "wave" else SKY # a wave pushes, and up there is nothing under the feet
	friend.position = SKY + (Vector3(1.2, 0, 0) if blow == "friend" else FAR * 3)
	for thing: Dictionary in Gear.of(sim, 1):
		if thing["kind"] == "ring_evasion":
			thing["left"] = 3
	_gives(sim, sim.get_meta("help", ""))
	if blow == "cargo":
		hero.position = C.CARGO_CENTER
		sim.cargo = "intact"
		sim.settle_at = 0
		sim.break_rope("рука")
		return [null, sim.cargo_hit_at]
	var by: Actor = {"wave": keeper, "arrow": lookout}.get(blow, guard)
	var at := friend if blow == "friend" else hero
	if blow == "beam":
		hero.position = Map.GALLERY + Vector3(Map.GALLERY_INNER + 1.5, 0, 0)
		Threats.start_beam(sim, 0)
		sim.hazards[0].merge({"dir": Vector3(1, 0, 0), "from": Map.GALLERY + Vector3(Map.GALLERY_INNER, 0, 0)}, true)
		return [null, sim.hazards[0]["until"]]
	by.position = at.position + Vector3(0, 0, 1.4 if blow in ["", "friend", "chase"] else 6.0 if blow == "arrow" else -5.0)
	by.face_towards(at.position)
	hero.face_towards(by.position)
	match blow:
		"wave":
			Threats.start_wave(sim, by, by.forward(), 0)
		"arrow":
			Threats.start_aim(sim, by, hero)
		"chase":
			return [by, sim.tick + 1]
		_:
			Threats.start_swing(sim, by, at)
	return [by, by.windup_until]


## The help that takes no reaction, in the hands of the hero.
func _gives(sim: Match, what: String) -> void:
	sim.set_meta("help", what)
	sim.actors[1].bardic_until = sim.tick + 9999 if what == "bardic" else 0
	sim.actors[1].inspiration = what == "inspire"


## The blow comes in its tick.
func _comes(sim: Match, begun: Array, blow: String, faces: Array = [2, 6, 6, 6, 2, 6, 6, 6]) -> Array[Dictionary]:
	sim.tick = begun[1]
	_dice(sim, faces)
	sim.take_events()
	if blow == "chase":
		var before := {}
		for id: int in sim.actors:
			before[id] = sim.actors[id].position
		sim.actors[1].position += Vector3(0, 0, -4)
		sim.actors[1].moving = true
		Reactions.step(sim, before)
		sim.actors[1].moving = false
	elif blow == "cargo":
		sim._cargo_impact()
	else:
		Threats.step(sim, sim.actors.keys())
	return sim.take_events()


func _tick(sim: Match, count := 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in count:
		sim.tick += 1
		Threats.step(sim, sim.actors.keys())
		out.append_array(sim.take_events())
	return out


## Whether anything has been done to anybody.
func _landed(events: Array[Dictionary]) -> bool:
	return events.any(func(event: Dictionary) -> bool: return event["kind"] in ["attack", "wave", "beam", "cargo_hit"])


func _reacted(events: Array[Dictionary]) -> int:
	return _of(events, "reaction").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == 1).size() + _of(events, "evaded").size() + _of(events, "helped").size()


func _spent(hero: Actor, sim: Match) -> Array:
	return [hero.slots.duplicate(), hero.verses, hero.kin_used.duplicate(), hero.reaction_ready_at, hero.bardic_until > 0, hero.inspiration, Gear.of(sim, 1).map(func(thing: Dictionary) -> int: return thing.get("left", 0))]


## Every reaction, pressed at the beginning of its moment, at its last tick, too late and not at all.
func _every() -> void:
	for case: Array in CASES:
		var what: String = case[2]
		var blow: String = case[3]
		var sim := await _scene(case[0], case[1])
		var hero: Actor = sim.actors[1]
		var plain := -1 # what the blow does when nobody answers
		for press: int in [-1, 0, MOMENT - 1, MOMENT]:
			var name := "%s %s, %s of %s, pressed %d" % [case[0], case[1], what, blow, press]
			var begun := _begin(sim, blow)
			var victim: Actor = sim.actors[FRIEND] if blow == "friend" else hero
			var purse := _spent(hero, sim)
			t.check(sim.command(1, "answer", {"id": sim.next_ask}) != "" and Answers.foretells(sim, hero).is_empty(), "%s: before the blow there is nothing to answer" % name)
			var seen := _comes(sim, begun, blow)
			var ask := Answers.foretells(sim, hero)
			if Hand.ASKED_AFTER.has(what):
				# The first moment may be somebody else's word: the wizard's Shield does not stop a wave.
				t.check(_landed(seen) and ask.get("what", "") == what and ask["after"] and ask["until"] == sim.tick + MOMENT and sim.held.is_empty(), "%s: the wound first, then the question: %s" % [name, ask])
				var hp: int = begun[0].hp
				purse = _spent(hero, sim)
				if press >= 0:
					_tick(sim, press)
					_dice(sim, [2, 6, 6, 6, 6, 6])
					t.check((sim.command(1, "answer", {"id": ask["id"]}) == "") == (press < MOMENT), "%s: accepted in time" % name)
					seen = sim.take_events()
				seen.append_array(_tick(sim, MOMENT + 2))
				var yes := press >= 0 and press < MOMENT
				t.check((_reacted(seen) == 1) == yes and (begun[0].hp < hp) == yes and (_spent(hero, sim) == purse) != yes, "%s: answered and paid for, or neither: %s" % [name, seen])
				t.check(Answers.foretells(sim, hero).is_empty() and sim.replies.is_empty(), "%s: the moment is over" % name)
				continue
			t.check(not _landed(seen) and victim.hp == 200 and _spent(hero, sim) == purse, "%s: the blow waits: %s" % [name, seen])
			t.check(ask.get("what", "") == what and not ask["after"] and ask["until"] == sim.tick + MOMENT and ask["for"] == victim.id and ask["source"] == (begun[0].id if begun[0] != null else 0), "%s: and it is said what R would do: %s" % [name, ask])
			t.check(ask.has("now") == (what in ["protect", "shield"] + Hand.HELPS), "%s: with the numbers it changes" % name)
			seen = []
			if press == 0:
				t.check(sim.command(1, "answer", {"id": ask["id"] + 1}) != "" and sim.command(1, "answer", {"id": 0}) != "", "%s: another question is not this one" % name)
			if press >= 0:
				seen = _tick(sim, press)
				if press < MOMENT:
					t.check(not _landed(seen) and sim.command(1, "answer", {"id": ask["id"]}) == "", "%s: accepted" % name)
					t.check(Answers.foretells(sim, hero).is_empty() and sim.command(1, "answer", {"id": ask["id"]}) != "", "%s: once" % name)
					seen = _tick(sim)
				else:
					t.check(sim.command(1, "answer", {"id": ask["id"]}) != "", "%s: too late" % name)
			else:
				t.check(not _landed(_tick(sim, MOMENT - 1)), "%s: nobody has pressed, it still waits" % name)
				seen = _tick(sim)
			var pressed := press >= 0 and press < MOMENT
			t.check(_landed(seen) and sim.held.is_empty() and sim.landing.is_empty() and (begun[0] == null or begun[0].windup_until == 0), "%s: it lands, and it is over: %s" % [name, seen])
			t.check((_reacted(seen) == 1) == pressed and (_spent(hero, sim) != purse) == pressed, "%s: answered and paid for, or neither: %s" % [name, seen])
			t.check(not pressed or not SAYS.has(what) or _of(seen, "reaction").any(func(event: Dictionary) -> bool: return event["data"]["what"] == SAYS[what] and event["data"]["actor"] == 1), "%s: by what was asked" % name)
			var lost := 200 - victim.hp
			if press == -1:
				plain = lost
			t.check(lost < plain if pressed else lost == plain and plain > 0, "%s: %d instead of %d" % [name, lost, plain])
			if ask.has("now"):
				var zone := Hand.PLACES.has(blow)
				var told: Dictionary = _of(seen, {"cargo": "cargo_hit"}.get(blow, blow) if zone else "attack")[0]["data"]
				var came: int = told["victims"][0]["part"] if zone else told["chance"]
				t.check(ask["then"] < ask["now"] and ask["kind"] == (blow if zone else ask["kind"]) and lost == Hand.taken(told["total"], came / 100.0) if zone else true, "%s: %d of %s" % [name, lost, told])
				if what in Hand.NO_REACTION:
					var said := _of(seen, "helped").map(func(event: Dictionary) -> Array: return [event["data"]["what"], event["data"]["now"], event["data"]["then"]])
					t.check(said == ([[what, ask["now"], ask["then"]]] if pressed else []) and hero.reaction_ready_at == 0, "%s: no reaction is taken by it: %s" % [name, said])
				t.check(came == (ask["then"] if pressed else ask["now"]), "%s: as much comes through as was said: %s, %s" % [name, ask, came])
		_done(sim)
	t.groups_done += 1


## Nobody is asked about what would not help, and the answer is the one that was asked for.
func _in_vain() -> void:
	for case: Array in [["bard", "", "wave"], ["wizard", "", "wave"], ["rogue", "", "beam"], ["monk", "", "wave"], ["fighter", "", ""], ["priest", "ring", ""], ["priest", "ring", "arrow"], ["druid", "", ""]]:
		var sim := await _scene(case[0], case[1])
		var seen := _comes(sim, _begin(sim, case[2]), case[2])
		t.check(_landed(seen) and sim.held.is_empty() and sim.replies.is_empty(), "%s: struck at once: %s" % [case, seen])
		_done(sim)
	# Kept back with H, out of time, of no help to whoever cannot move: neither asked nor spent.
	for help: String in Hand.HELPS:
		for how: String in ["", "kept", "limp", "sure", "tired"]:
			var one := await _scene("fighter", "ring" if help == "evade" else help)
			var hero: Actor = one.actors[1]
			var begun := _begin(one, "wave")
			match how:
				"kept":
					hero.use_inspiration = false
				"limp":
					Ailments.afflict(one, hero, "paralyzed", 0, 999)
				"sure":
					hero.stats["dex_save"] = 30
				"tired": # the reaction is spent: only the ring needs it
					hero.reaction_ready_at = begun[1] + 100
			var purse := _spent(hero, one)
			var seen := _comes(one, begun, "wave")
			var asked: bool = how == "" or how == "tired" and help != "evade"
			t.check(Answers.foretells(one, hero).get("what", "") == (help if asked else "") and _landed(seen) != asked and _spent(hero, one) == purse, "%s, %s: asked %s, nothing spent: %s" % [help, how, asked, seen])
			_done(one)
	# The player is asked and says nothing: nothing is used, though the hero falls. Gone in the middle of it: not used, not waited for.
	for how: String in ["silent", "taken", "dead"]:
		var one := await _scene("fighter", "inspire")
		var hero: Actor = one.actors[1]
		_comes(one, _begin(one, "wave"), "wave")
		var ask := Answers.foretells(one, hero)
		hero.hp = Hand.taken(2 + 6 + 6 + one.actors[one.KEEPER_ID].move("wave")["dice"][2], ask["now"] / 100.0) if how == "silent" else 200 # with it the hero would stand
		if how == "taken":
			t.check(one.command(1, "answer", {"id": ask["id"]}) == "", "yes")
			hero.inspiration = false
		elif how == "dead":
			hero.set_dead()
		var seen := _tick(one, MOMENT if how == "silent" else 1)
		t.check(one.held.is_empty() and _landed(seen) and _of(seen, "helped").is_empty() and hero.inspiration == (how != "taken"), "%s: nothing is used: %s" % [how, seen])
		t.check(how != "silent" or hero.hp == 0, "%s: down" % how)
		t.check(how != "taken" or _of(seen, "wave")[0]["data"]["victims"][0]["part"] == ask["now"], "%s: as it came" % how)
		_done(one)
	# All three at once: one question, the ring first; then the die, then inspiration.
	var many := await _scene("fighter", "ring")
	for left: Array in [["evade", 0], ["bardic", 9999], ["inspire", 9999]]:
		_begin(many, "wave")
		many.actors[1].bardic_until = many.tick + 9999 if left[0] != "inspire" else 0
		many.actors[1].inspiration = true
		many.actors[1].reaction_ready_at = many.tick + left[1]
		_comes(many, [many.actors[many.KEEPER_ID], many.actors[many.KEEPER_ID].windup_until], "wave")
		t.check(Answers.foretells(many, many.actors[1]).get("what", "") == left[0], "%s is asked about first: %s" % [left[0], Answers.foretells(many, many.actors[1])])
		t.check(many.command(1, "answer", {"id": Answers.foretells(many, many.actors[1])["id"]}) == "", "yes")
		var once := _tick(many)
		t.check(_reacted(once) == 1 and many.actors[1].inspiration == (left[0] != "inspire") and (many.actors[1].bardic_until > 0) == (left[0] == "evade"), "one help for one blow: %s" % [once])
	_done(many)
	# Armor so heavy that the Shield changes nothing: the stone is offered instead, and the Shield stays unspent.
	var sim := await _scene("wizard", "goliath:stone")
	var hero: Actor = sim.actors[1]
	hero.stats = hero.stats.duplicate(true)
	hero.stats["ac"] = 40
	_comes(sim, _begin(sim, ""), "")
	t.check(Answers.foretells(sim, hero).get("what", "") == "endure", "the Shield would not help: %s" % Answers.foretells(sim, hero))
	sim.command(1, "answer", {"id": Answers.foretells(sim, hero)["id"]})
	var seen := _tick(sim)
	t.check(hero.slots == [4, 3, 2] and _of(seen, "reaction").size() == 1 and _of(seen, "reaction")[0]["data"]["what"] == SAYS["endure"], "that and no other: %s" % [seen])
	_done(sim)
	# One sweep over two friends: the shield goes to the one who was named, though the other is struck first.
	sim = await _scene("fighter")
	var other: Actor = sim.add_hero(THIRD, "wizard")
	other.asks = false
	other.react = "off"
	var first: Actor = sim.actors[FRIEND]
	var keeper: Actor = sim.actors[sim.KEEPER_ID]
	_begin(sim, "friend")
	sim.actors[GUARD].windup_until = 0
	sim.actors[GUARD].position = SKY + FAR * 9
	Ailments.afflict(sim, first, "invisible", 0, 9999) # struck blindly as it is, a shield adds nothing
	other.max_hp = 200
	other.hp = 200
	other.position = first.position + Vector3(0.3, 0, 0)
	keeper.position = first.position + Vector3(0, 0, 1.4)
	keeper.face_towards(first.position)
	Threats.start_swing(sim, keeper, first)
	_comes(sim, [keeper, keeper.windup_until], "")
	var ask := Answers.foretells(sim, sim.actors[1])
	t.check(sim.held[0]["victims"] == [1, FRIEND, THIRD] and ask["for"] == THIRD, "all are struck, and one can be helped: %s, %s" % [sim.held[0]["victims"], ask])
	sim.command(1, "answer", {"id": ask["id"]})
	var spoiled := _of(_tick(sim), "attack")
	t.check(spoiled.size() == 3 and spoiled[2]["data"]["target"] == THIRD and spoiled[2]["data"]["dis"] and spoiled[2]["data"]["chance"] == ask["then"], "%s" % [spoiled])
	_done(sim)
	t.groups_done += 1


## The monk catches with one press and throws back with another; the second is not a second reaction.
func _twice() -> void:
	var sim := await _scene("monk")
	var hero: Actor = sim.actors[1]
	for back: bool in [false, true]:
		var begun := _begin(sim, "")
		sim.actors[GUARD].stats = sim.actors[GUARD].stats.duplicate(true)
		sim.actors[GUARD].stats["moves"]["attack"]["dice"] = [1, 4, 0]
		_comes(sim, begun, "", [1, 10, 2, 6, 6])
		sim.command(1, "answer", {"id": Answers.foretells(sim, hero)["id"]})
		var seen := _tick(sim)
		var ask := Answers.foretells(sim, hero)
		t.check(_of(seen, "reaction").size() == 1 and _of(seen, "give_back").is_empty() and ask.get("what", "") == "give_back", "caught, and asked whether to throw it back: %s" % ask)
		if back:
			t.check(sim.command(1, "answer", {"id": ask["id"]}) == "", "thrown")
			seen = sim.take_events()
		seen = seen if back else _tick(sim, MOMENT)
		t.check(_of(seen, "give_back").size() == int(back) and hero.poise == 5 - int(back) and (sim.actors[GUARD].hp < 999) == back, "back %s: %s" % [back, seen])
	# The Shield was not wanted, the wound is answered with fire.
	_done(sim)
	sim = await _scene("wizard", "tiefling:infernal")
	hero = sim.actors[1]
	_comes(sim, _begin(sim, ""), "")
	t.check(Answers.foretells(sim, hero)["what"] == "shield", "the Shield first")
	_tick(sim, MOMENT)
	t.check(Answers.foretells(sim, hero).get("what", "") == "kin_answer" and sim.command(1, "answer", {"id": Answers.foretells(sim, hero)["id"]}) == "" and hero.reaction_ready_at > sim.tick, "then the fire for the wound")
	# Of two answers to one wound the one of the class.
	_done(sim)
	sim = await _scene("warlock", "goliath:storm")
	hero = sim.actors[1]
	_comes(sim, _begin(sim, ""), "")
	t.check(sim.replies.size() == 1 and Answers.foretells(sim, hero)["what"] == "rebuke", "one question about one wound: %s" % [sim.replies])
	# Whoever has run out of reach is not answered any more.
	sim.actors[GUARD].position = SKY + FAR
	var ask := Answers.foretells(sim, hero)
	t.check(sim.command(1, "answer", {"id": ask["id"]}) != "" and hero.reaction_ready_at <= sim.tick and hero.slots[2] == 2, "too far: nothing is spent")
	for how: String in ["dead", "stunned", "removed"]: # nobody left to answer, or nobody to do it
		_comes(sim, _begin(sim, "arrow"), "arrow")
		ask = Answers.foretells(sim, hero)
		match how:
			"dead":
				sim.actors[OTHER].hp = 0
			"stunned":
				Ailments.afflict(sim, hero, "stunned", GUARD, 60)
			"removed":
				sim._remove(OTHER)
		t.check(ask.get("what", "") == "rebuke" and Answers.foretells(sim, hero).is_empty() and sim.command(1, "answer", {"id": ask["id"]}) != "" and hero.slots[2] == 2, "%s: the question is gone with it" % how)
		hero.ailments.clear()
	_done(sim)
	t.groups_done += 1


## R held down: every rule of every class answers by itself at once, as it did before there were questions.
func _rules() -> void:
	for cls: String in C.REACTIONS:
		var sim := await _scene(cls)
		var hero: Actor = sim.actors[1]
		t.check(hero.asks and sim.snapshot(false, 1)["actors"][0]["asks"], "%s: asked from the start" % cls)
		for way: Array in Hand.ways(cls):
			hero.hp = 200
			t.check(sim.command(1, "react", {"mode": way[0]}) == "" and hero.asks == (way[0] == Hand.ASK), "%s: %s" % [cls, way[0]])
			var blow := "friend" if cls == "fighter" else ""
			var begun := _begin(sim, blow)
			(sim.actors[FRIEND] if cls == "fighter" else hero).hp = 5 # the careful ones answer what may bring down
			(sim.actors[FRIEND] if cls == "fighter" else hero).max_hp = 200
			var seen := _comes(sim, begun, blow)
			if way[0] == Hand.ASK:
				t.check(_landed(seen) == (cls not in ["fighter", "wizard", "sorcerer", "rogue", "bard", "monk"]), "%s: asked if there is what to answer with" % cls)
				_tick(sim, MOMENT * 2)
				continue
			var answers: bool = way[2].any(func(word: String) -> bool: return word in ["protect", "shield", "dodge", "cut_save", "cut_damage", "deflect", "rebuke"])
			t.check(_landed(seen) and sim.held.is_empty() and sim.replies.is_empty() and sim.snapshot(false, 1)["ask"].is_empty(), "%s, %s: nothing is asked and nothing waits" % [cls, way[0]])
			t.check((_reacted(seen) == 1) == answers or cls == "warlock" and hero.hp <= 0, "%s, %s: it answers by itself: %s" % [cls, way[0], seen])
		t.check(sim.command(1, "react", {"mode": "nonsense"}) == "Такой настройки нет", "no such rule")
		t.check(sim.command(1, "react", {"mode": Hand.ASK}) == "" and hero.react == C.REACTIONS[cls][0][0], "%s: asked again, and the first rule stands in for whoever is away" % cls)
		_done(sim)
	# What has no choice in it goes by itself also in the middle of a blow.
	var sim := await _scene("wizard")
	var hero: Actor = sim.actors[1]
	sim.landing = {"asked": {}}
	t.check(Reactions.agrees(sim, hero, "feather") and Reactions.agrees(sim, hero, "soft_landing") and not Reactions.agrees(sim, hero, "shield") and not Reactions.agrees(sim, hero, "endure"), "a fall is not asked about")
	sim.landing = {}
	t.check(Reactions.agrees(sim, hero, "endure") and Reactions.agrees(sim, hero, "evade"), "outside a blow of a foe there is nobody to wait for: by the setting")
	_done(sim)
	t.groups_done += 1


## The fight does not hang on anybody.
func _nobody_waits() -> void:
	var sim := await _scene("wizard")
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	# Nobody at the table: at once, by the rule of the class; gone in the middle of the moment: in the next tick.
	sim.away = [1]
	hero.react = "first"
	var seen := _comes(sim, _begin(sim, ""), "")
	t.check(_landed(seen) and _reacted(seen) == 1 and sim.snapshot(false, 1)["ask"].is_empty(), "away: the rule answers at once: %s" % [seen])
	sim.away = []
	_comes(sim, _begin(sim, ""), "")
	t.check(sim.held.size() == 1 and _tick(sim, 5).is_empty(), "back: asked")
	sim.away = [1]
	seen = _tick(sim)
	t.check(_landed(seen) and _reacted(seen) == 1 and sim.held.is_empty(), "lost in the middle of it: %s" % [seen])
	sim.away = []
	# Led by the master: the same moment, and the body cannot do anything else in it.
	var begun := _begin(sim, "")
	guard.windup_until = 0
	guard.attack_ready_at = 0
	sim.gm_body = GUARD
	t.check(sim.command(GUARD, "attack", {}) == "", "the master strikes")
	begun[1] = guard.windup_until
	_comes(sim, begun, "")
	guard.attack_ready_at = 0
	t.check(sim.held.size() == 1 and sim.command(GUARD, "attack", {}) != "" and guard.windup_until == sim.tick + MOMENT, "the arm stays up")
	t.check(sim.game_master("release", {}) == "" and _landed(_tick(sim, MOMENT)), "let go of in the middle: it lands")
	# On pause nothing runs out, and nothing is answered.
	_comes(sim, _begin(sim, ""), "")
	var ask := Answers.foretells(sim, hero)
	sim.game_master("pause", {})
	for i in 60:
		sim.step()
	t.check(sim.held.size() == 1 and sim.command(1, "answer", {"id": ask["id"]}) == "Пауза" and Answers.foretells(sim, hero) == ask, "the pause keeps it")
	sim.game_master("pause", {})
	t.check(sim.command(1, "answer", {"id": ask["id"]}) == "" and _reacted(_tick(sim)) == 1, "and it goes on after")
	# The attack is gone with whoever deals it, as before: down, stunned, or the arm knocked aside.
	for how: String in ["dead", "stunned", "interrupted", "removed"]:
		begun = _begin(sim, "" if how != "removed" else "arrow")
		_comes(sim, begun, "")
		t.check(sim.held.size() == 1, "%s: it waits" % how)
		match how:
			"dead":
				begun[0].hp = 0
			"stunned":
				Ailments.afflict(sim, guard, "stunned", 1, 60)
			"interrupted":
				guard.windup_until = 0
			"removed":
				sim._remove(OTHER)
		seen = _tick(sim, MOMENT + 2)
		t.check(not _landed(seen) and sim.held.is_empty() and hero.hp == 200 and Answers.foretells(sim, hero).is_empty(), "%s: no blow: %s" % [how, seen])
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.brains.clear()
	# Whoever cannot answer any more is not waited for: stunned meanwhile, dead, or out of the game.
	for how: String in ["stunned", "dead", "removed"]:
		_comes(sim, _begin(sim, ""), "")
		match how:
			"stunned":
				Ailments.afflict(sim, hero, "stunned", GUARD, 60)
			"dead":
				hero.set_dead()
			"removed":
				sim.remove_hero(1)
		seen = _tick(sim)
		t.check(sim.held.is_empty() and _of(seen, "attack").size() == int(how == "stunned"), "%s: over at once: %s" % [how, seen])
		hero.ailments.clear()
	_done(sim)
	# Blows that do nothing, and the end of the scene.
	sim = await _scene("wizard")
	hero = sim.actors[1]
	sim.guard_attacks = false
	_comes(sim, _begin(sim, ""), "")
	t.check(sim.held.is_empty(), "a harmless blow is not asked about")
	sim.guard_attacks = true
	for how: String in ["finish", "replay"]:
		_comes(sim, _begin(sim, ""), "")
		t.check(sim.held.size() == 1, "it waits")
		if how == "finish":
			sim.finish("victory")
		else:
			sim.game_master("replay", {})
		t.check(sim.held.is_empty() and sim.replies.is_empty(), "%s: nothing is left of it" % how)
		sim.phase = "running"
	_done(sim)
	# The clock of the match itself, with nobody pressing: struck 0.6 s after the arm is down, and the foe goes on.
	sim = await _scene("wizard")
	hero = sim.actors[1]
	begun = _begin(sim, "")
	hero.position = FREE
	guard = sim.actors[GUARD]
	guard.position = FREE + Vector3(1.4, 0, 0)
	guard.face_towards(hero.position)
	var whole: int = guard.windup_until - sim.tick
	sim.take_events()
	seen = _steps(sim, whole + MOMENT - 1)
	t.check(_of(seen, "attack").is_empty(), "not yet")
	t.check(_of(_steps(sim, 1), "attack").size() == 1 and guard.windup_until == 0 and guard.open_until > sim.tick, "then it lands, and the guard is open")
	_done(sim)
	t.groups_done += 1


## A game saved in the middle of the moment goes on from there.
func _saved() -> void:
	var sim := await _scene("wizard", "tiefling:infernal")
	for blow: String in ["", "arrow", "wave"]:
		for press: bool in [false, true]:
			_comes(sim, _begin(sim, blow), blow)
			_tick(sim, 4)
			var path := OS.get_user_data_dir().path_join("answers-%d.tbsave" % OS.get_process_id())
			t.check(Save.write(path, Save.capture(sim)) == OK, "written")
			var other := await _party(["fighter"])
			other.load_state(Save.read(path)["data"])
			DirAccess.remove_absolute(path)
			DirAccess.remove_absolute(path + ".bak")
			var hero: Actor = other.actors[1]
			var ask := Answers.foretells(other, hero)
			var after := blow == "wave" # the wave has hurt already
			t.check(ask == Answers.foretells(sim, sim.actors[1]) and ask["after"] == after, "%s: the same question: %s" % [blow, ask])
			other.paused = false
			other.take_events()
			if press:
				t.check(other.command(1, "answer", {"id": ask["id"]}) == "", "%s: may be answered" % blow)
			var seen := other.take_events()
			seen.append_array(_tick(other, MOMENT - 4))
			t.check(_landed(seen) != after and _reacted(seen) == int(press) and other.held.is_empty() and other.replies.is_empty() == (press or after), "%s, pressed %s: it goes on: %s" % [blow, press, seen])
			_done(other)
	_done(sim)
	# The part that has come and what was promised are saved with it, whatever becomes of the hero meanwhile.
	sim = await _scene("fighter", "inspire")
	_comes(sim, _begin(sim, "wave"), "wave")
	var ask := Answers.foretells(sim, sim.actors[1])
	var state: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	for press: bool in [false, true]:
		var other := await _party(["fighter"])
		other.load_state(state.duplicate(true))
		other.paused = false
		other.take_events()
		other.actors[1].stats["dex_save"] = -5
		t.check(Answers.foretells(other, other.actors[1]) == ask and (not press or other.command(1, "answer", {"id": ask["id"]}) == ""), "the same question after a load")
		var row: Dictionary = _of(_tick(other, MOMENT), "wave")[0]["data"]["victims"][0]
		t.check(row["part"] == ask["then" if press else "now"] and other.actors[1].inspiration != press, "pressed %s: as it was said before the save: %s, %s" % [press, ask, row])
		_done(other)
	_done(sim)
	t.groups_done += 1


## A question says that a blow has come and nothing the hero could not know.
func _secrets() -> void:
	for cls: String in ["wizard", "rogue", "fighter", "bard"]:
		for hides: String in ["", "invisible", "hidden"]:
			var sim := await _scene(cls)
			var hero: Actor = sim.actors[1]
			var guard: Actor = sim.actors[GUARD]
			var begun := _begin(sim, "friend" if cls == "fighter" else "")
			if hides == "invisible":
				Ailments.afflict(sim, guard, "invisible", 0, 9999)
			elif hides == "hidden":
				guard.hidden = 20
			_comes(sim, begun, "")
			var ask: Dictionary = sim.snapshot(false, 1)["ask"]
			if hides == "":
				t.check(ask["source"] == GUARD, "%s: who strikes, when it is seen" % cls)
			elif cls == "wizard" or hides == "hidden":
				t.check(ask["source"] == 0 and not ask.has("now") and not str(GUARD) in str(ask), "%s, %s: neither who nor how strong: %s" % [cls, hides, ask])
			else:
				t.check(ask.is_empty() and sim.held.is_empty(), "%s, %s: this answer needs eyes: %s" % [cls, hides, ask])
			t.check(not sim.snapshot(false, FRIEND).get("ask", {}).has("id") and not sim.snapshot(true, 0).has("ask"), "%s, %s: nobody else is told" % [cls, hides])
			_done(sim)
	# Not a die is thrown before the answer, so there is nothing to give away.
	var sim := await _scene("priest", "ring")
	for good: bool in [false, true]:
		var hero: Actor = sim.actors[1]
		hero.stats["dex_save"] = 30 if good else 0 # a sure save, or not
		_comes(sim, _begin(sim, "wave"), "wave", [6, 6, 6, 1])
		var ask := Answers.foretells(sim, hero)
		t.check(ask.is_empty() == good, "asked only where it helps: %s" % ask)
		if good: # it has come at once
			t.check(hero.reaction_ready_at == 0 and _of_ring(sim) == 3 and hero.hp < 200 and sim.held.is_empty(), "the ring is kept")
			continue
		t.check(sim.dice.queued() == 4, "the wave has thrown nothing")
		sim.command(1, "answer", {"id": ask["id"]})
		var seen := _tick(sim)
		t.check(_of(seen, "evaded").size() == 1 and hero.reaction_ready_at > sim.tick and _of_ring(sim) == 2 and _of(seen, "wave")[0]["data"]["victims"][0]["part"] == 50 and sim.dice.queued() == 1, "a half, as was promised: %s" % [seen])
	_done(sim)
	t.groups_done += 1


func _of_ring(sim: Match) -> int:
	return Gear.of(sim, 1).filter(func(thing: Dictionary) -> bool: return thing["kind"] == "ring_evasion")[0]["left"]


## The blow has found its victim: running after it does not help, nor does a wall; and it is no stronger for it either.
func _runs_away() -> void:
	var sim := await _scene("wizard")
	var hero: Actor = sim.actors[1]
	for blow: String in ["", "arrow", "chase", "down"]:
		var struck: Array = []
		for runs: bool in [false, true]:
			var begun := _begin(sim, "" if blow == "down" else blow)
			hero.prone = blow == "down" # close by that is an advantage, further off the other way round
			_comes(sim, begun, blow)
			var ask := Answers.foretells(sim, hero)
			_tick(sim, 3)
			if runs:
				hero.position += Vector3(4, 0, -3)
			var there := hero.position
			var seen := _tick(sim, MOMENT)
			var told: Dictionary = _of(seen, "attack")[0]["data"]
			t.check(told["chance"] == ask["now"] and hero.position == there, "%s, runs %s: struck as it was said, and left where they are" % [blow, runs])
			struck.append(told["damage"])
		t.check(struck[0] == struck[1] and struck[0] > 0, "%s: %s" % [blow, struck])
	_done(sim)
	t.groups_done += 1


## A sweep over two, two foes at once, one reaction in a round.
func _several() -> void:
	var sim := await _scene("wizard")
	sim.add_hero(THIRD, "fighter")
	var wizard: Actor = sim.actors[1]
	var fighter: Actor = sim.actors[THIRD]
	var guard: Actor = sim.actors[GUARD]
	for who: Array in [[], [1], [THIRD], [1, THIRD]]:
		var begun := _begin(sim, "")
		fighter.position = SKY + Vector3(1.2, 0, 0)
		fighter.reaction_ready_at = 0
		_comes(sim, begun, "")
		var asks := [Answers.foretells(sim, wizard), Answers.foretells(sim, fighter)]
		t.check(asks[0]["what"] == "shield" and asks[1]["what"] == "protect" and asks[0]["id"] == asks[1]["id"] and asks[1]["for"] == 1, "both are asked about one blow: %s" % [asks])
		for id: int in who:
			t.check(sim.command(id, "answer", {"id": asks[0]["id"]}) == "", "yes")
		var early := _tick(sim)
		t.check(_landed(early) == (who.size() == 2), "%s: all have answered, or the rest is waited for" % [who])
		var seen := early + _tick(sim, MOMENT)
		t.check((wizard.shield_until > sim.tick - MOMENT) == (1 in who) and (fighter.reaction_ready_at > sim.tick) == (THIRD in who) and _of(seen, "attack").size() == 1 and _of(seen, "attack")[0]["data"]["dis"] == (THIRD in who), "%s: whoever said yes: %s" % [who, seen])
	# Whoever runs on past the same foe is not struck twice.
	var leaving := _begin(sim, "chase")
	fighter.position = SKY + FAR
	_comes(sim, leaving, "chase")
	wizard.position = SKY
	_comes(sim, [guard, sim.tick + 1], "chase")
	t.check(sim.held.size() == 1 and _of(_tick(sim, MOMENT), "attack").size() == 1, "one blow, %d held" % sim.held.size())
	# Two foes in one tick, one Shield: the second blow meets it too, but is not asked about and is not waited for.
	var second: Actor = sim.actors[OTHER]
	second.kind = "guard"
	second.stats = guard.stats
	for press: bool in [false, true]:
		var begun := _begin(sim, "")
		fighter.position = SKY + FAR
		second.position = SKY + Vector3(1.4, 0, 0)
		second.face_towards(wizard.position)
		Threats.start_swing(sim, second, wizard)
		_comes(sim, begun, "")
		t.check(sim.held.size() == 2, "both wait")
		var first := Answers.foretells(sim, wizard)
		if press:
			sim.command(1, "answer", {"id": first["id"]})
			t.check(Answers.foretells(sim, wizard).is_empty(), "one answer is on its way, no other question")
			var seen := _tick(sim)
			t.check(_of(seen, "attack").size() == 2 and _reacted(seen) == 1 and wizard.slots[0] == 3, "both land at once, one reaction: %s" % [seen])
		else:
			t.check(_of(_tick(sim, MOMENT), "attack").size() == 2, "unanswered they land together, not one after the other")
	_done(sim)
	t.groups_done += 1


## In the old way nothing waits and nothing is asked, whatever is left from another game.
func _without() -> void:
	var sim := await _scene("wizard")
	sim.combat = Combat.OLD
	var hero: Actor = sim.actors[1]
	hero.react = "first"
	t.check(hero.asks and sim.command(1, "answer", {"id": 1}) == "Отвечать по подсказке можно только в новом бою" and sim.command(1, "react", {"mode": Hand.ASK}) == "Такой настройки нет", "no such thing")
	for blow: String in ["", "arrow", "chase", "wave"]:
		var seen := _comes(sim, _begin(sim, blow), blow, [15, 15, 6, 6, 6, 6])
		t.check(_landed(seen) and sim.held.is_empty() and sim.replies.is_empty() and not sim.snapshot(false, 1).has("ask"), "%s: at once: %s" % [blow, seen])
		t.check((_reacted(seen) == 1) == (blow != "wave"), "%s: and the setting answers" % blow)
	t.check(sim.command(1, "react", {"mode": "save"}) == "" and hero.react == "save" and hero.asks, "the setting of the old way does not touch the new one")
	_done(sim)
	t.groups_done += 1
