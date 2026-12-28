extends "res://tests/test_book.gd"
## The gestures of the spells on the server (core/games/gestures.gd, sling.gd, assign.gd, sim/book.gd): the four grades and what they cost, the place
## and the foes that the gesture names, and what is refused for nothing. A real match in the new way, the hero is the wizard.

const Deck := preload("res://core/games/deck.gd")
const Gestures := preload("res://core/games/gestures.gd")
const Ease := preload("res://core/games/ease.gd")
const HandRules := preload("res://core/hand.gd")
const GRADES := ["perfect", "clean", "poor", "fumble"]

var _second := 0 # another foe


func run(tree: SceneTree) -> void:
	t = tree
	Deck.on = true
	_engines()
	await _bolt()
	await _ball()
	await _darts()
	await _refusals()
	Deck.on = false


func _engines() -> void:
	for id: String in Gestures.ALL:
		var card := Gestures.MARK + id
		var circle: int = 0 if id == "fire_bolt" else Book.entry(id)["circle"]
		var limit: int = [600, 1200, 1800, 2500][circle]
		t.check(Gestures.is_one(card) and Deck.of(Gestures.SLOT + id).size() == 1 and range(200).all(func(deal: int) -> bool: return Deck.challenge(card, {"circle": circle}, deal, 1.8)["ms"] <= limit), "%s takes no longer than %d ms" % [id, limit])
	var sling := Deck.engine("sling")
	var game := Deck.challenge("gesture.fireball", {"circle": 3}, 5, 1.0)
	t.check(sling.grade(game, [["up", 0, 100]]) == "" and sling.grade(game, [["press", 0, 1300]]) == "" and sling.grade(game, [["up", 0, 200]]) == "fumble", "a mere click is no throw, and too early is a bad one")
	t.check(sling.aim(game, [["up", [3.0, -2], 1300]])["points"] == [Vector2(3, -2)], "it says where to")
	for bad: Variant in [0, null, "x", [1], [1, 2, 3], [NAN, 1.0], [INF, 1.0], ["1", "2"]]:
		t.check(sling.aim(game, [["up", bad, 1300]])["points"].is_empty(), "no place at all: %s" % str(bad))
	t.check(sling.aim(Deck.challenge("gesture.fire_bolt", {}, 5, 1.0), [["up", [3.0, 2.0], 300]])["points"].is_empty(), "the cantrip goes where it was pointed")
	var assign := Deck.engine("assign")
	for circle in [1, 2, 3]:
		game = Deck.challenge("gesture.magic_missile", {"circle": circle}, 5, 1.0)
		t.check(game["steps"].size() == 2 + circle and range(circle + 1).all(func(i: int) -> bool: return game["steps"][i]["at"] + game["steps"][i]["edge"] < game["steps"][i + 1]["at"] - game["steps"][i + 1]["edge"]), "circle %d: %d sparks, none over another" % [circle, 2 + circle])
	game = Deck.challenge("gesture.magic_missile", {"circle": 1}, 5, 1.0)
	var at: Array = game["steps"].map(func(step: Dictionary) -> float: return step["at"])
	t.check(assign.aim(game, [["press", 7, at[0]], ["press", 8, at[1]], ["press", 9, at[2]]])["targets"] == [7, 8, 9], "each to its own")
	t.check(assign.aim(game, [["press", 8, at[1]]])["targets"] == [8, 8, 8] and assign.aim(game, [["press", 7, at[0]], ["press", 9, at[2]]])["targets"] == [7, 7, 9] and assign.aim(game, [])["targets"].is_empty(), "one that was let slip goes with its neighbour")
	t.groups_done += 1


## The gesture as the screen sends it. more: over the record, "circle" for the slot.
func _gesture(sim: Match, id: String, want: String, circle: int, whom: Variant = null) -> Dictionary:
	var offer: Dictionary = sim.snapshot(false, HERO)["next"][Gestures.SLOT + id]
	var game := Deck.challenge(offer["card"], {"circle": circle}, offer["deal"], offer["ease"])
	var inputs: Array = Deck.engine(game["engine"]).sample(game, want)
	if whom is Vector2:
		inputs[0][1] = [whom.x, whom.y]
	elif whom is Array:
		for i in inputs.size():
			inputs[i][1] = whom[i]
	_step(sim, 90)
	return {"deal": offer["deal"], "ease": offer["ease"], "inputs": inputs}


func _step(sim: Match, ticks: int) -> void:
	for i in ticks:
		sim.tick += 1


func _new() -> Match:
	var sim := await _wizard()
	sim.actors[FRIEND].position = Vector3(30, 0, 0)
	sim.actors[HERO].max_hp = 999 # he stands in his own fire
	sim.actors[HERO].hp = 999
	sim.brains.clear()
	return sim


## The cantrip is the shot of the left button: the four grades, 50 of a hundred at the worst.
func _bolt() -> void:
	var harm := {}
	for want: String in GRADES:
		var sim := await _new()
		var guard: Actor = sim.actors[GUARD]
		var offer: Dictionary = sim.snapshot(false, HERO)["next"]["strike.spell"]
		t.check(offer["card"] == "gesture.fire_bolt", "the fire bolt has its gesture: %s" % offer["card"])
		var game := Deck.challenge(offer["card"], {}, offer["deal"], offer["ease"])
		var inputs: Array = Deck.engine("sling").sample(game, want)
		_step(sim, 60)
		_ready(sim)
		sim.events.clear()
		var why := sim.command(HERO, "attack", {"target": GUARD, "aim": guard.eye(), "game": {"slot": "strike.spell", "deal": offer["deal"], "ease": offer["ease"], "inputs": inputs}})
		var blows := _of(sim.events, "attack")
		harm[want] = blows[0]["data"].get("share") if why == "" and not blows.is_empty() else why
		_done(sim)
	t.check(GRADES.all(func(want: String) -> bool: return harm[want] is int and harm[want] == HandRules.share(want)), "the shares: %s" % [harm])
	t.groups_done += 1


func _ball() -> void:
	var harm := {}
	for want: String in GRADES:
		var sim := await _new()
		var hero: Actor = sim.actors[HERO]
		var guard: Actor = sim.actors[GUARD]
		var slots := hero.slots.duplicate()
		var before := guard.hp
		sim.dice.script_faces([4, 4, 4, 4, 4, 4, 4, 4, 1, 1, 1])
		var at := Vector2(guard.position.x, guard.position.z)
		var game := _gesture(sim, "fireball", want, 3, at)
		# The gesture has its own word about the place: the command points far away.
		t.check(_say(sim, "fireball", game, {"aim": guard.at_height(0.9) + Vector3(9, 0, 9)}) == "", "%s goes" % want)
		harm[want] = before - guard.hp
		t.check(not sim.Tempo.main_ready(sim, hero) and hero.slots[2] == slots[2] - int(want != "fumble") and _of(sim.events, "fizzle").size() == int(want == "fumble"), "%s: the turn is spent, the slot %s" % [want, "whole" if want == "fumble" else "too"])
		t.check(sim.craft.is_empty() and hero.met.has("gesture.fireball") and sim.snapshot(false, HERO)["next"]["cast.fireball"]["deal"] != game["deal"], "the next one is dealt")
		_done(sim)
	t.check(harm["clean"] > 0 and harm["perfect"] == roundi(harm["clean"] * 1.3) and harm["poor"] == roundi(harm["clean"] * 0.7) and harm["fumble"] == 0, "a ball: %s" % [harm])
	t.groups_done += 1


func _darts() -> void:
	var harm := {}
	for want: String in GRADES:
		for higher in [false, true]:
			var sim := await _new()
			var hero: Actor = sim.actors[HERO]
			var guard: Actor = sim.actors[GUARD]
			var slots := hero.slots.duplicate()
			var before := guard.hp
			var circle: int = sim.Powers.free_slot(hero, 1, higher)
			var many := 2 + circle
			var faces := []
			faces.resize(many)
			faces.fill(3)
			sim.dice.script_faces(faces)
			var whom := []
			whom.resize(many)
			whom.fill(GUARD)
			t.check(_say(sim, "magic_missile", _gesture(sim, "magic_missile", want, circle, whom), {"alt": higher}) == "", "%s goes by the circle %d" % [want, circle])
			var clean := 4 * (many if want != "fumble" else 3 if higher else 0)
			var share: int = {"perfect": 130, "poor": 70}.get(want, 100)
			t.check(before - guard.hp == roundi(clean * share / 100.0), "%s, circle %d: %d" % [want, circle, before - guard.hp])
			t.check(hero.slots[circle - 1] == slots[circle - 1] - int(want != "fumble" or higher), "%s, circle %d: the slot by the rule of a gesture gone wrong" % [want, circle])
			_done(sim)
	# Among two foes, and by the dice of each.
	var sim := await _new()
	var guard: Actor = sim.actors[GUARD]
	var other: Actor = _another(sim)
	var was := [guard.hp, other.hp]
	sim.dice.script_faces([4, 1, 2])
	t.check(_say(sim, "magic_missile", _gesture(sim, "magic_missile", "clean", 1, [GUARD, other.id, other.id])) == "", "to whom he pleases")
	t.check(was[0] - guard.hp == 5 and was[1] - other.hp == 5 and _of(sim.events, "missiles").size() == 2, "one dart and two: %s" % [[was[0] - guard.hp, was[1] - other.hp]])
	_done(sim)
	t.groups_done += 1


func _another(sim: Match) -> Actor:
	return sim._spawn_monster(101, "guard", sim.actors[GUARD].position + Vector3(0, 0, 1.6), sim.actors[HERO].position)


## A place too far away, a friend, nobody, a gesture of another deal: nothing is spent for any of it.
func _refusals() -> void:
	var sim := await _new()
	var hero: Actor = sim.actors[HERO]
	var slots := hero.slots.duplicate()
	sim.actors[FRIEND].position = hero.position + Vector3(0, 0, 1.5)
	var far := Vector2(hero.position.x + C.FIREBALL_RANGE + 5.0, hero.position.z)
	t.check(_say(sim, "fireball", _gesture(sim, "fireball", "perfect", 3, far)) == "Слишком далеко", "too far away, whatever the command points at")
	for whom: Array in [[FRIEND, FRIEND, FRIEND], [GUARD, GUARD, FRIEND], [GUARD, 7777, GUARD], [HERO, GUARD, GUARD]]:
		t.check(_say(sim, "magic_missile", _gesture(sim, "magic_missile", "perfect", 1, whom)) == "Наведите на врага", "not at these: %s" % [whom])
	var game := _gesture(sim, "fireball", "perfect", 3, Vector2.ZERO)
	t.check(_say(sim, "fireball", game.merged({"deal": 5}, true)) == sim.Games.STALE and _say(sim, "fireball", game.merged({"inputs": []}, true)) == sim.Games.DROPPED, "another deal, and none at all")
	t.check(_say(sim, "sleep", game) == Keeper.UNSAID, "a spell without a gesture has none")
	t.check(_say(sim, "fireball", game.merged({"leaf": 4}, true)) == Keeper.ELSEWHERE, "from another leaf")
	sim.actors[HERO].dealt["cast.fireball"]["since"] = sim.tick
	t.check(_say(sim, "fireball", game) == sim.Games.CHEAT, "sooner than any hand")
	t.check(hero.slots == slots and hero.hands_at <= sim.tick and sim.craft.is_empty() and _of(sim.events, "fizzle").is_empty(), "and nothing of it has cost anything")
	sim.actors[HERO].ways["spell"] = "dice"
	t.check(not sim.snapshot(false, HERO)["next"].has("cast.fireball"), "by the dice there are no gestures")
	_done(sim)
	t.groups_done += 1
