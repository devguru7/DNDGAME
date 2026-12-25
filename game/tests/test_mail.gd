extends "res://tests/test_senses.gd"
## The new way of fighting: heavy armour is heard. Its walk is caught from six metres and not from four, and it hinders every
## check of Stealth, whoever asks for it; the reason is in the event, in the snapshot and on the master's card. What takes the
## noise away, and what does not. In the old way it steals along like a shirt.

const Items := preload("res://core/items.gd")
const Mail := preload("res://sim/mail.gd")
const Skills := preload("res://core/skills.gd")

const CLAD := ["fighter", "paladin"]


func run(tree: SceneTree) -> void:
	t = tree
	await _classes()
	await _things()
	await _told()


## [the die that has counted, dice thrown] of a Stealth check with a good and a bad face waiting.
func _sneaks(sim: Match, who: Actor) -> Array:
	who.use_inspiration = false
	_dice(sim, [17, 3])
	var roll: Dictionary = Powers.check(sim, who, "stealth", 5)
	return [roll["face"], 2 - sim.dice.queued(), roll["why"].get("mail", "")]


func _classes() -> void:
	var all: Array = C.HEROES.keys()
	for i in 3:
		var sim := await _yard(all.slice(i * 4, i * 4 + 4))
		var guard: Actor = sim.actors[GUARD]
		for hero: Actor in sim._heroes():
			var clad := hero.kind in CLAD
			hero.moving = true
			for combat: String in [Combat.OLD, Combat.NEW]:
				sim.combat = combat
				t.check(_sneaks(sim, hero) == ([3, 2, "кольчуга"] if clad and combat == Combat.NEW else [17, 1, ""]), "%s, %s: a Stealth check" % [hero.kind, combat])
			_dice(sim, [17, 3])
			t.check(Powers.check(sim, hero, "acrobatics", 5)["why"].is_empty() and sim.dice.queued() == 1, "%s: any other check is as it was" % hero.kind)
			for step: float in [-0.05, 0.05]:
				_put(sim, hero.id, guard.position - Vector3((6.0 if clad else 4.0) + step, 0, 0))
				t.check(Senses.hears(sim, guard, hero) == (step < 0.0), "%s walks %.2f m behind it" % [hero.kind, guard.position.x - hero.position.x])
			hero.moving = false
			t.check(Senses.noise(sim, hero) == HandRules.NOISES["still"], "%s: standing still nothing rattles" % hero.kind)
			hero.loud_until = sim.tick + 1
			t.check(Senses.noise(sim, hero) == HandRules.NOISES["loud"], "%s: a blow is as loud as any" % hero.kind)
			hero.loud_until = 0
			hero.hidden = 20
			hero.moving = true
			t.check(Senses.noise(sim, hero) == 0.0, "%s: whoever hides is not heard" % hero.kind)
			hero.hidden = 0
			_put(sim, hero.id, Vector3(-10, 0, -8 + hero.id))
		_done(sim)
	t.groups_done += 1


func _things() -> void:
	var sim := await _yard(["fighter", "ranger"])
	var hero: Actor = sim.actors[1]
	hero.moving = true
	var own: Dictionary = hero.stats
	for kind: String in Items.ALL:
		if not Items.wearable(kind):
			continue
		hero.stats = Items.fitted(own, [kind])
		var soft := kind == "boots_elvenkind"
		t.check(Mail.rattles(sim, hero) == ("" if soft else "кольчуга") and Senses.noise(sim, hero) == (4.0 if soft else 6.0), "%s: %.1f m" % [kind, Senses.noise(sim, hero)])
		if kind in ["boots_elvenkind", "cloak_elvenkind"]: # advantage alone, and advantage against the armour
			_dice(sim, [3, 17])
			var roll: Dictionary = Powers.check(sim, hero, "stealth", 1)
			t.check([roll["face"], sim.dice.queued()] == ([17, 0] if soft else [3, 1]), "%s: %s" % [kind, roll])
	hero.stats = own
	hero.wear("wolf")
	t.check(Mail.rattles(sim, hero) == "" and _sneaks(sim, hero)[0] == 17, "a beast wears no armour")
	hero.wear("")
	var ranger: Actor = sim.actors[2]
	ranger.conc = {"kind": "trackless", "targets": [2], "until": sim.tick + 9999}
	for near: bool in [true, false]:
		_put(sim, 2, hero.position + Vector3(0, 0, C.TRACKLESS_RADIUS + (-0.1 if near else 0.1)))
		t.check(Mail.rattles(sim, hero) == ("" if near else "кольчуга") and Senses.noise(sim, hero) == (4.0 if near else 6.0), "the ranger's soft step, near: %s" % near)
	_done(sim)
	t.groups_done += 1


## Every way to a Stealth check says why it was hindered.
func _told() -> void:
	for combat: String in [Combat.NEW, Combat.OLD]:
		var word := "кольчуга" if combat == Combat.NEW else ""
		var sim := await _yard(["fighter"], combat)
		var hero: Actor = sim.actors[1]
		hero.use_inspiration = false
		sim.take_events()
		t.check(sim.snapshot(false, 1).get("mail", "") == word, "%s: the screen knows beforehand" % combat)
		_put(sim, 1, Vector3(-20, 0, 0)) # behind the wall
		_put(sim, GUARD, Vector3(-9, 0, 6), LOOK)
		hero.kin = "halfling"
		_dice(sim, [17, 3])
		var why := sim.command(1, "kin", {"id": "hide"})
		t.check(why == "", "the gift of the halflings: " + why)
		var hid: Dictionary = _of(sim.take_events(), "hide")[0]["data"]
		t.check(hid.get("mail", "") == word and hid["success"] == (word == "") and hid.has("mail") == (word != ""), "%s: %s" % [combat, hid])
		hero.hidden = 0
		sim.hands_off = true
		_put(sim, 1, Vector3(-4.5, 0, 0.5))
		_dice(sim, [17, 3])
		Situations.resolve(sim, hero, "crates", {})
		t.check(_of(sim.take_events(), "check")[0]["data"].get("mail", "") == word, "%s: behind the crate" % combat)
		hero.hidden = 0
		sim.proposals.add_situation(sim, hero, "crates")
		t.check(sim.proposals.pending()[0].get("mail", "") == word, "%s: on the master's card" % combat)
		sim.game_master("reject", {"pid": sim.proposals.pending()[0]["id"], "note": ""})
		t.check(sim.game_master("roll", {"seat": 1}) == "", "the master asks for a roll")
		sim.take_events()
		_dice(sim, [17, 3])
		t.check(sim.game_master("check", {"pid": sim.proposals.pending()[0]["id"], "skill": "stealth", "dc": 15, "mode": 0, "hidden": false, "win": "none", "lose": "none", "note": ""}) == "", "of Stealth")
		t.check(_of(sim.take_events(), "proposal_roll")[0]["data"].get("mail", "") == word, "%s: and it is told too" % combat)
		_done(sim)
	t.check(Skills.rattle("кольчуга") == " · помеха: кольчуга гремит" and Skills.rattle("") == "", "the words")
	t.groups_done += 1
