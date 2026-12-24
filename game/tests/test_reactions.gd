extends "res://tests/test_heroes.gd"
## Reactions: what every class does out of its turn in every setting of R, by real blows and real steps;
## the question "to react or not" is asked in one place; which monster strikes at whoever leaves is
## read from its row in C.MONSTERS.

const Reactions := preload("res://sim/reactions.gd")

const GUARD := 100
const FRIEND := 2
## class: setting: [strikes at whoever leaves, what it does about a blow that just lands]
const WAYS := {
	"fighter": {"all": [true, "прикрывает щитом"], "protect": [false, "прикрывает щитом"], "attack": [true, ""], "off": [false, ""]},
	"wizard": {"save": [false, "накрывается «Щитом»"], "first": [false, "накрывается «Щитом»"], "off": [false, ""]},
	"rogue": {"all": [true, "уклоняется"], "dodge": [false, "уклоняется"], "attack": [true, ""], "off": [false, ""]},
	"priest": {"off": [false, ""], "on": [true, ""]},
	"barbarian": {"all": [true, ""], "off": [false, ""]},
	"bard": {"save": [false, "сбивает острым словом"], "damage": [false, "сбивает острым словом"], "attack": [true, ""], "off": [false, ""]},
	"druid": {"all": [true, ""], "off": [false, ""]},
	"monk": {"all": [true, "отводит удар"], "deflect": [false, "отводит удар"], "attack": [true, ""], "off": [false, ""]},
	"paladin": {"all": [true, ""], "off": [false, ""]},
	"ranger": {"all": [true, ""], "off": [false, ""]},
	"sorcerer": {"save": [false, "накрывается «Щитом»"], "first": [false, "накрывается «Щитом»"], "off": [false, ""]},
	"warlock": {"low": [false, "возвращает боль пламенем"], "first": [false, "возвращает боль пламенем"], "attack": [true, ""], "off": [false, ""]},
}
## Another weapon is drawn: nothing to strike with at whoever leaves.
const DRAWN := {"rogue": ["sword", "bow"], "ranger": ["sword", "bow"], "warlock": ["blade", "beam", "flame", "mock"]}


func run(tree: SceneTree) -> void:
	t = tree
	await _settings()
	await _monsters()
	await _edges()
	_one_place()


func _settings() -> void:
	for cls: String in WAYS:
		t.check(C.REACTIONS[cls].map(func(way: Array) -> String: return way[0]) == WAYS[cls].keys(), "%s: the settings are those of the table above" % cls)
		var sim := await _party([cls, "paladin"])
		var hero: Actor = sim.actors[1]
		var guard: Actor = sim.actors[GUARD]
		sim.actors[FRIEND].react = "off"
		for mode: String in WAYS[cls]:
			for weapon: String in DRAWN.get(cls, [hero.weapon]):
				_fresh(sim, hero, mode, weapon)
				var strikes: bool = WAYS[cls][mode][0] and weapon == DRAWN.get(cls, [weapon])[0]
				t.check(Reactions.guards_reach(sim, hero) == strikes and _said(_leaves(sim, guard)) == (["бьёт уходящего"] if strikes else []), "%s, %s, %s: whoever leaves" % [cls, mode, weapon])
			_fresh(sim, hero, mode, hero.weapon)
			var victim: Actor = sim.actors[FRIEND] if cls == "fighter" else hero
			var face := Powers.armor(sim, victim) - int(guard.stats["attack"])
			_dice(sim, [face, face, 6, 6, 6, 6, 6, 6])
			var before := [hero.slots.duplicate(), hero.verses, hero.poise]
			sim.Blows.strike(sim, guard, victim, "Удар стража", 1, 8, 3, false)
			var said := _said(sim.take_events())
			t.check(said == ([] if WAYS[cls][mode][1] == "" else [WAYS[cls][mode][1]]), "%s, %s: a blow that just lands: %s" % [cls, mode, said])
			t.check((hero.reaction_ready_at == sim.tick + C.REACTION_TICKS) == not said.is_empty() and (not said.is_empty() or before == [hero.slots, hero.verses, hero.poise]), "%s, %s: paid for if done, and only then" % [cls, mode])
			# Nothing to answer with: whatever the setting is, it is silent and nothing is spent.
			hero.reaction_ready_at = sim.tick + 1
			hero.shield_until = 0
			before = [hero.slots.duplicate(), hero.verses, hero.poise]
			_dice(sim, [face, face, 6, 6, 6, 6, 6, 6])
			sim.Blows.strike(sim, guard, victim, "Удар стража", 1, 8, 3, false)
			t.check(_said(sim.take_events()).is_empty() and before == [hero.slots, hero.verses, hero.poise] and not Reactions.guards_reach(sim, hero), "%s, %s: one reaction in a round" % [cls, mode])
		_done(sim)
	t.groups_done += 1


func _fresh(sim: Match, hero: Actor, mode: String, weapon: String) -> void:
	hero.react = mode
	hero.weapon = weapon
	hero.reaction_ready_at = 0
	hero.shield_until = 0
	hero.dying = false
	hero.prone = false
	hero.hp = hero.max_hp / 2 # low enough for the rebuke
	hero.position = Vector3(FREE.x, 0, FREE.z)
	sim.actors[FRIEND].hp = sim.actors[FRIEND].max_hp
	sim.actors[FRIEND].position = hero.position + Vector3(0, 0, 1.0)
	var guard: Actor = sim.actors[GUARD]
	guard.hp = guard.max_hp
	guard.reaction_ready_at = sim.tick + 1000
	guard.position = hero.position + Vector3(1.2, 0, 0)
	sim.take_events()


## One tick in which this body has walked four metres off to the side.
func _leaves(sim: Match, body: Actor) -> Array[Dictionary]:
	var before := {}
	for id: int in sim.actors:
		before[id] = sim.actors[id].position
	body.position += Vector3(4, 0, 0)
	body.moving = true
	_dice(sim, [2, 2])
	Reactions.step(sim, before)
	body.moving = false
	return sim.take_events()


func _said(events: Array[Dictionary]) -> Array:
	return _of(events, "reaction").map(func(event: Dictionary) -> String: return event["data"]["what"])


## A shooter lets people go, an arm does not: the row of the monster says which it is, not its name.
func _monsters() -> void:
	var sim := await _party(["paladin"])
	sim.game_master("spawn", {"what": "lookout", "place": 1})
	sim.spawn_keeper()
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	hero.react = "off"
	for kind: String in C.MONSTERS:
		var bodies: Array = sim.actors.values().filter(func(actor: Actor) -> bool: return actor.kind == kind)
		if bodies.is_empty():
			t.check(false, "%s: there is one in the match" % kind)
			continue
		var foe: Actor = bodies[0]
		var row: Dictionary = foe.stats["moves"]
		for shoots: bool in [kind == "lookout", kind != "lookout"]:
			foe.stats["moves"] = row.duplicate(true)
			foe.stats["moves"]["attack"]["warns"] = "aim" if shoots else "sector"
			for other: Actor in sim.actors.values():
				other.position = Vector3(-60, 40, other.id * 5)
			foe.position = Vector3(0, 40, 0)
			hero.position = foe.position + Vector3(1.2, 0, 0)
			foe.reaction_ready_at = 0
			sim.take_events()
			var seen := _leaves(sim, hero)
			t.check(_said(seen) == ([] if shoots else ["бьёт уходящего"]) and _of(seen, "attack").all(func(event: Dictionary) -> bool: return event["data"]["actor"] == foe.id), "%s, %s: whoever leaves it" % [kind, "with a bow" if shoots else "with an arm"])
		foe.stats["moves"] = row
	_done(sim)
	t.groups_done += 1


## What holds a reaction back though the setting is for it, and what answers though the setting is off.
func _edges() -> void:
	var sim := await _party(["wizard", "fighter"])
	var wizard: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	# The careful Shield: five more would leave the blow just landing, or just missing.
	var armor := Powers.armor(sim, wizard)
	for short: int in [0, 1]:
		_fresh(sim, wizard, "save", wizard.weapon)
		t.check(Reactions.shield(sim, wizard, 10, armor + C.SHIELD_AC - short, armor) == (short == 1), "a blow over the armor by %d" % (C.SHIELD_AC - short))
	_fresh(sim, wizard, "save", wizard.weapon)
	t.check(not Reactions.shield(sim, wizard, 20, armor, armor) and wizard.reaction_ready_at == 0, "no Shield stops a twenty")
	# The endurance of a goliath has a switch of its own.
	wizard.line = "stone"
	wizard.react = "off"
	for on: bool in [false, true]:
		wizard.kin_ready = on
		wizard.hp = wizard.max_hp
		_dice(sim, [3])
		sim.hurt(wizard, 10, false)
		t.check(_said(sim.take_events()) == (["терпит, как камень"] if on else []), "the setting is off, the gift is %s" % ("on" if on else "off"))
	# Somebody lying on the ground, and somebody behind a wall.
	var fighter: Actor = sim.actors[2]
	for case: String in ["", "lying", "wall"]:
		_fresh(sim, fighter, "all", fighter.weapon)
		fighter.prone = case == "lying"
		if case == "wall":
			fighter.position = Vector3(-12.6, 0, 5)
			guard.position = Vector3(-11.4, 0, 5)
		t.check(sim.line_clear(fighter.eye(), guard.eye()) == (case != "wall"), "%s: what stands between them" % case)
		t.check(_said(_leaves(sim, guard)) == (["бьёт уходящего"] if case == "" else []), "whoever leaves the fighter, %s" % (case if case != "" else "plainly"))
	_done(sim)
	t.groups_done += 1


## The setting is read in sim/reactions.gd alone, so the question to the player will have one door.
## Others may only set it, keep it or show it; the mace of the priest is a thing in the hand.
func _one_place() -> void:
	var reads := RegEx.create_from_string("\\.react\\b(?! = )")
	var known := {"reactions.gd": 1, "mission.gd": 1, "strikes.gd": 1}
	var words: Array = C.REACTIONS_ANY.keys()
	for cls: String in C.REACTIONS:
		for way: Array in C.REACTIONS[cls]:
			words.append_array(way[2])
	var asked := {}
	for file in DirAccess.get_files_at("res://sim"):
		if file.get_extension() != "gd":
			continue
		var text := FileAccess.get_file_as_string("res://sim/" + file)
		if file != "reactions.gd":
			t.check(reads.search_all(text).size() == known.get(file, 0), "%s does not decide by itself whether to react" % file)
			t.check(not text.contains("emit(\"reaction\""), "%s does not take the reaction past sim/reactions.gd" % file)
		for found in RegEx.create_from_string("agrees\\(m, \\w+, \"(\\w+)\"").search_all(text):
			asked[found.get_string(1)] = true
	for word: String in words:
		t.check(asked.has(word) or asked.has(word.get_slice("_", 0) + "_"), "%s: somebody asks about it" % word)
	t.check(asked.keys().all(func(word: String) -> bool: return word in words or word == "cut_"), "nobody asks about what no setting knows: %s" % [asked.keys()])
	t.groups_done += 1
