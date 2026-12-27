extends "res://tests/test_grimoire.gd"
## The fire of one's own side in the new way: no d20 is thrown for a hero who stands in it, and the whole of it comes, whatever the
## saving throw of the rules would be. Whoever rolls is whole, and so is everybody when the master has said so. What lies on the
## ground waits half a second before it does anything to whoever has stepped in. Foes throw as before, and so does the old way.

const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const HandView := preload("res://view/hand_view.gd")
const Zone := preload("res://sim/zone.gd")

const OPEN := Vector3(-6, 0, 6) # of the courtyard, away from the crates
const SURE := 40 # a saving throw that cannot fail
const BLASTS := ["acid_splash", "burning_hands", "color_spray", "shatter", "thunderwave", "lightning_bolt"]
const GROUNDS := {"grease": "prone", "web": "restrained", "sleet_storm": "prone", "stinking_cloud": "poisoned", "moonbeam": "", "flaming_sphere": "", "gust_of_wind": ""}
const DEEDS := {"fireball": "wizard", "pattern": "bard", "entangle": "druid", "storm": "druid", "dread": "sorcerer", "exhale": "sorcerer", "breathe": "fighter", "faerie": "wizard"}


func run(tree: SceneTree) -> void:
	t = tree
	await _book_blasts()
	await _class_blasts()
	await _grounds()
	await _ring()
	await _thorns()
	_words()


func _sure(sim: Match) -> void:
	for actor: Actor in sim.actors.values():
		for ability: String in ["str", "dex", "con", "int", "wis", "cha"]:
			actor.stats[ability + "_save"] = SURE


## The rows of whoever stood in it, by number.
func _rows(sim: Match) -> Dictionary:
	var out := {}
	for event: Dictionary in sim.events:
		for row: Variant in event["data"].get("rows", event["data"].get("victims", [])):
			if row is Dictionary:
				out[row["actor"]] = row
	return out


## The friend by the side of the guard, both before the caster.
func _beside_foe(sim: Match, distance: float) -> void:
	_again(sim, distance)
	(sim.actors[HERO] as Actor).position = OPEN
	(sim.actors[GUARD] as Actor).position = OPEN + (sim.actors[HERO] as Actor).forward() * distance
	(sim.actors[FRIEND] as Actor).position = (sim.actors[GUARD] as Actor).position + Vector3(0, 0, 0.9)
	(sim.actors[FRIEND] as Actor).temp_hp = 200
	(sim.actors[GUARD] as Actor).temp_hp = 200
	for actor: Actor in sim.actors.values():
		t.rest(actor)
		actor.rolled_at = 0.0
		actor.dodge_until = 0
		actor.stands_at = 0


func _touched(friend: Actor, row: Dictionary) -> bool:
	return friend.temp_hp < 200 or not friend.ailments.is_empty() or not row.get("saved", true)


## One blast in five ways: stays, stays in the old way, rolls, spared by the master; and the foe always throws.
func _five(sim: Match, what: String, distance: float, blast: Callable) -> void:
	var friend: Actor = sim.actors[FRIEND]
	for how: String in ["stays", "old", "rolls", "spared"]:
		sim.combat = Combat.OLD if how == "old" else Combat.NEW
		sim.friendly_fire = how != "spared"
		_beside_foe(sim, distance)
		sim.dice._queue.clear()
		if how == "rolls":
			friend.rolled_at = float(sim.tick)
			friend.dodge_until = sim.tick + 5
		sim.take_events()
		var said: String = blast.call()
		t.check(said == "", "%s, %s: %s" % [what, how, said])
		var rows := _rows(sim)
		var row: Dictionary = rows.get(FRIEND, {})
		if how == "stays":
			t.check(row.get("whole", false) and not row["saved"] and row["face"] == 0 and _touched(friend, row), "%s takes the whole without a throw: %s" % [what, row])
			t.check(HandView.thrown(row) == "", "and the log says no dice")
		elif how == "old":
			t.check(not row.is_empty() and not row.get("whole", false) and row["saved"] and row["face"] > 0, "%s: the old way throws: %s" % [what, row])
		else:
			t.check(row.is_empty() and friend.temp_hp == 200 and friend.ailments.is_empty(), "%s: whoever %s is whole: %s" % [what, how, row])
		var foe: Dictionary = rows.get(GUARD, {})
		t.check(not foe.is_empty() and foe["face"] > 0 and foe["saved"] and not foe.get("whole", false), "%s: a foe throws, %s: %s" % [what, how, foe])
	sim.combat = Combat.NEW
	sim.friendly_fire = true


func _book_blasts() -> void:
	var sim := await _with("wizard", BLASTS)
	_sure(sim)
	sim.tick = maxi(sim.tick, 100)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	for id: String in BLASTS:
		await _five(sim, id, 1.6, func() -> String:
			hero.studied.assign([id])
			return _cast(sim, id, {"aim": guard.at_height(0.9), "target": GUARD}))
	_done(sim)
	t.groups_done += 1


func _class_blasts() -> void:
	for what: String in DEEDS:
		var sim := await _with(DEEDS[what], [], 6.0)
		_sure(sim)
		sim.tick = maxi(sim.tick, 100)
		var hero: Actor = sim.actors[HERO]
		var guard: Actor = sim.actors[GUARD]
		await _five(sim, what, 5.5 if what in ["fireball", "pattern", "entangle", "storm", "faerie"] else 2.5, func() -> String:
			var at := guard.position
			match what:
				"fireball":
					sim.Powers.explode(sim, hero, guard.at_height(0.9), 28, 15)
				"pattern":
					return sim.Bard.pattern(sim, hero, at + Vector3(0, 0.3, 0))
				"entangle":
					return sim.Druid._entangle(sim, hero, at)
				"storm":
					sim.Druid._strike(sim, hero, at + Vector3(0, 0, 0.45))
				"dread":
					return sim.Sorcerer._dread(sim, hero)
				"exhale":
					sim.Powers._concentrate(sim, hero, {"kind": "breath", "until": sim.tick + 900, "targets": [HERO], "circle": 2, "element": "fire"})
					return sim.Sorcerer.exhale(sim, hero)
				"breathe":
					hero.line = "red"
					return sim.Kindred._breathe(sim, hero, "cone")
				"faerie":
					return sim.Kindred._faerie(sim, hero, at + Vector3(0, 0.3, 0))
			return "")
		_done(sim)
	t.groups_done += 1


## Half a second to step out; then the whole of it, and again only a round later. Stepping in once more begins the half a second anew.
func _grounds() -> void:
	var sim := await _with("wizard", GROUNDS.keys(), 3.4)
	sim.combat = Combat.NEW
	_sure(sim)
	sim.tick = maxi(sim.tick, 100)
	var friend: Actor = sim.actors[FRIEND]
	var guard: Actor = sim.actors[GUARD]
	for id: String in GROUNDS:
		for steps_out: bool in [false, true]:
			_beside_foe(sim, 3.4)
			sim.actors[HERO].studied.assign([id])
			var said := _cast(sim, id, {"aim": guard.position, "target": 0})
			t.check(said == "" and sim.charms.size() == 1, "%s lies: %s" % [id, said])
			if sim.charms.is_empty():
				continue
			var charm: Dictionary = sim.charms[0]
			if not Magic.covers(charm, friend.position, 0.0):
				friend.position = (charm["at"] as Vector3) + (charm["dir"] as Vector3) * (1.0 if id == "gust_of_wind" else 0.0)
			var place := friend.position
			sim.take_events()
			_step(sim, HandRules.LEAVE_TICKS)
			t.check(friend.temp_hp == 200 and friend.ailments.is_empty() and not friend.prone, "%s: nothing in the first half a second" % id)
			if steps_out:
				friend.position = HERE_FAR
				_step(sim, 10)
				t.check(friend.temp_hp == 200 and friend.ailments.is_empty() and not friend.prone and not charm["came"].has(FRIEND), "%s: whoever has walked out is whole" % id)
				continue
			_step(sim, 2)
			var ail: String = GROUNDS[id]
			t.check(friend.prone if ail == "prone" else friend.has(ail) if ail != "" else friend.temp_hp < 200 or friend.position != place, "%s: then it comes, whatever the bonus" % id)
			var told := _of(sim.events, "grim_touch").filter(func(event: Dictionary) -> bool: return event["data"]["target"] == FRIEND)
			t.check(told.size() == 1 and told[0]["data"]["whole"] and not told[0]["data"]["saved"], "%s: once, without a throw: %s" % [id, told])
	_done(sim)
	t.groups_done += 1


const HERE_FAR := Vector3(-9.0, 0, -3.0)


## A ring of evasion makes a half of it, by the player's own setting; whoever keeps it back takes everything.
func _ring() -> void:
	var sim := await _with("wizard", [], 7.0)
	var friend: Actor = sim.actors[FRIEND]
	_give(sim, FRIEND, "ring_evasion", true)
	for keeps: bool in [false, true]:
		_beside_foe(sim, 5.5)
		friend.react = "all"
		friend.asks = true # nobody has time to ask about one's own fire
		friend.use_inspiration = not keeps
		sim.combat = Combat.NEW
		sim.Powers.explode(sim, sim.actors[HERO], sim.actors[GUARD].at_height(0.9), 28, 15)
		t.check(friend.temp_hp == 200 - (28 if keeps else 14), "a ring, kept back %s: %d" % [keeps, 200 - friend.temp_hp])
	_done(sim)
	t.groups_done += 1


## Caltrops are the same: half a second, then the whole.
func _thorns() -> void:
	var sim := await _with("rogue", [], 7.0)
	_sure(sim)
	sim.tick = maxi(sim.tick, 100)
	var friend: Actor = sim.actors[FRIEND]
	for combat: String in [Combat.NEW, Combat.OLD]:
		_beside_foe(sim, 5.5)
		sim.combat = combat
		friend.pinned_until = 0
		sim.things.clear()
		sim.things[1] = {"id": 1, "kind": "caltrops", "at": friend.position, "spread": {}, "owner": 0, "n": 1}
		_step(sim, HandRules.LEAVE_TICKS)
		t.check(friend.pinned_until == 0, "%s: time to step out" % combat)
		_step(sim, 2)
		t.check((friend.pinned_until > sim.tick) == (combat == Combat.NEW), "%s: a sure foot saves only by the d20 of the old way" % combat)
	_done(sim)
	t.groups_done += 1


## The question before one's own fire promises what comes.
func _words() -> void:
	t.check("целиком" in HandView.whole({"combat": Combat.NEW}) and HandView.whole({"combat": Combat.OLD}) == "", "the question says how much")
	t.groups_done += 1
