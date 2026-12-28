extends "res://tests/test_games.gd"
## How hard the small games are: three levels of hands give the tables of docs/2d/DIFFICULTY.md, everything that helps or hinders makes the
## zones wider or narrower, and a game gone wrong has the price of its weapon and no more. The numbers are core/games/ease.gd.

const Ring := preload("res://core/games/ring.gd")
const TapCheck := preload("res://view/tap_check.gd")

const LEVELS := {"novice": [110.0, 0.04], "middle": [70.0, 0.02], "skilled": [45.0, 0.01]} # the error and the lapses
const TABLE := { # circle -> level -> [the four grades of a hundred, the strength]
	0: {"novice": [[25, 28, 34, 12], 91], "middle": [[40, 36, 21, 3], 104], "skilled": [[58, 35, 6, 1], 115]},
	1: {"novice": [[9, 47, 35, 9], 84], "middle": [[22, 62, 15, 2], 100], "skilled": [[45, 52, 2, 1], 112]},
	2: {"novice": [[7, 37, 38, 19], 72], "middle": [[23, 54, 19, 4], 97], "skilled": [[55, 39, 4, 1], 114]},
	3: {"novice": [[5, 31, 38, 26], 64], "middle": [[18, 52, 23, 7], 92], "skilled": [[47, 45, 6, 1], 111]},
}


func run(tree: SceneTree) -> void:
	t = tree
	var was := Deck.on
	Deck.on = true
	_tables()
	_marks()
	_words()
	await _widths()
	await _tries()
	await _prices()
	await _settings()
	Deck.on = was


## The share of each grade out of so many games.
func _play(circle: int, bonus: float, level: Array, games := 6000) -> Array[float]:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([circle, bonus, level])
	var out: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var ease_now := Ease.of_blow(bonus, "", false, circle)
	for i in games:
		var game := Ring.challenge({"id": "x", "params": {"zones": 1, "speed": 1.0}}, {"circle": circle}, i, ease_now)
		var inputs := []
		for step: Dictionary in game["steps"]:
			if luck.randf() >= level[1]:
				inputs.append(["press", 0, maxi(0, roundi(step["at"] + luck.randfn(0.0, level[0])))])
		out[GRADES.find(Ring.grade(game, inputs) if not inputs.is_empty() else "fumble")] += 100.0 / games
	return out


func _tables() -> void:
	for circle: int in TABLE:
		for level: String in TABLE[circle]:
			var got := _play(circle, 7.0, LEVELS[level])
			for i in 4:
				t.check(absf(got[i] - TABLE[circle][level][0][i]) <= 3.0, "circle %d, %s, %s: %.1f, not %d" % [circle, level, GRADES[i], got[i], TABLE[circle][level][0][i]])
	for row: Array in [[1, 93], [3, 97], [5, 101], [7, 104], [10, 108]]:
		t.check(absf(Ease.expected(Ease.of_blow(row[0])) - row[1]) <= 2.0, "+%d: %.1f, not %d" % [row[0], Ease.expected(Ease.of_blow(row[0])), row[1]])
	t.groups_done += 1


func _marks() -> void:
	t.check(Ease.mark(Ease.of_blow(11)) == "легко" and Ease.mark(Ease.of_blow(7)) == "обычно" and Ease.mark(Ease.of_blow(7) * 0.7) == "трудно" and Ease.mark(0.4) == "очень трудно", "four words")
	t.check(Ease.expected(1.0, 2) > Ease.expected(1.0) + 8.0, "two tries are better than one")
	t.check(Ease.of_blow(6) == 1.0 and is_equal_approx(Ease.of_blow(7) / Ease.of_blow(6), 1.06), "a point is six of a hundred")
	t.check(Ease.of_blow(6, "light") == 1.12 and Ease.of_blow(6, "heavy") == 0.86 and Ease.of_blow(6, "heavy", true) == 0.93, "the weight")
	t.check(Arms.faults().is_empty(), "the weapons: %s" % Arms.faults())
	t.groups_done += 1


func _words() -> void:
	var game := Ring.challenge({"id": "x", "params": {"zones": 1, "speed": 1.0}}, {}, 1, 1.0)
	var at: float = game["steps"][0]["at"]
	t.check(Ring.after(game, [["press", 0, at - 60]]) == "рано на 60 мс" and Ring.after(game, [["press", 0, at + 45]]) == "поздно на 45 мс" and Ring.after(game, [["press", 0, at]]) == "точно в середину" and Ring.after(game, []) == "", "how it was missed")
	for card: Dictionary in Deck.all():
		var one := Deck.challenge(card["id"], {}, 4, 1.0)
		for want: String in GRADES:
			t.check(Deck.engine(card["engine"]).after(one, Deck.engine(card["engine"]).sample(one, want)) is String, "%s has words for %s" % [card["id"], want])
	var late: Array[float] = []
	for i in 10:
		late.append(60.0 + (i % 3) * 8.0)
	t.check(TapCheck.correction(late) == 68 and TapCheck.correction([0.0, 1.0] as Array[float]) == -1, "the middle delay: %d" % TapCheck.correction(late))
	t.check(TapCheck.correction([-300.0, -200.0, -100.0, 0.0, 50.0, 100.0, 150.0, 200.0, 250.0, 300.0] as Array[float]) == -1, "no rhythm at all")
	t.check(TapCheck.correction([-40.0, -40.0, -40.0, -40.0, -40.0, -40.0, -40.0, -40.0, -40.0, -40.0] as Array[float]) == 0, "nobody is told to press later")
	t.groups_done += 1


func _row(sim: Match) -> Array:
	return sim.snapshot(false, HERO)["next"]["strike.melee"]["foes"][GUARD]


func _widths() -> void:
	var sim := await _fight()
	var hero: Actor = sim.actors[HERO]
	var foe: Actor = sim.actors[GUARD]
	hero.met = {}
	for card: Dictionary in Deck.of("strike.melee"):
		hero.met[card["id"]] = true
	var plain := _row(sim)
	t.check(plain[1] == 1 and plain[2].is_empty() and is_equal_approx(plain[0], snappedf(Ease.of_blow(hero.stats["attack"]), 0.01)), "the bonus to hit: %s" % [plain])
	foe.prone = true
	t.check(_row(sim)[1] == 2 and _row(sim)[2] == PackedStringArray(["преимущество"]), "an advantage: %s" % [_row(sim)])
	foe.prone = false
	Ailments.afflict(sim, hero, "poisoned", 0, C.MINUTE)
	t.check(is_equal_approx(_row(sim)[0], snappedf(plain[0] * 0.7, 0.01)) and _row(sim)[2] == PackedStringArray(["помеха"]), "poison: %s" % [_row(sim)])
	Ailments.cure(sim, hero, "poisoned")
	sim.hurt(hero, 1, false)
	t.check(_row(sim)[0] < plain[0] and _row(sim)[2] == PackedStringArray(["рука дрогнула"]), "struck: %s" % [_row(sim)])
	t.check(sim.game_master("feel", {"shaky": false}) == "" and is_equal_approx(_row(sim)[0], plain[0]), "not if the master says so")
	hero.jolted_until = 0
	hero.slips = 2
	t.check(is_equal_approx(_row(sim)[0], snappedf(Ease.of_blow(hero.stats["attack"]) * 1.2, 0.01)), "twice wrong: %s" % [_row(sim)])
	hero.slips = 0
	hero.met = {}
	t.check(_row(sim)[2] == PackedStringArray(["в первый раз"]) and _row(sim)[0] > plain[0] * 1.45, "a new card: %s" % [_row(sim)])
	_done(sim)
	t.groups_done += 1


## An advantage gives a second try and the better one counts; without it the second is not looked at.
func _tries() -> void:
	for open: bool in [true, false]:
		var sim := await _fight()
		var foe: Actor = sim.actors[GUARD]
		foe.prone = open
		var offer: Dictionary = sim.snapshot(false, HERO)["next"]["strike.melee"]
		var row: Array = offer["foes"][GUARD]
		_step(sim, 170)
		var game := {"slot": "strike.melee", "deal": offer["deal"], "ease": row[0]}
		for i in 2:
			var rules := Deck.challenge(offer["card"], {}, offer["deal"] + i, row[0])
			game[["inputs", "second"][i]] = Deck.engine(rules["engine"]).sample(rules, ["fumble", "perfect"][i])
		foe.prone = open
		var struck := _strike(sim, {"game": game})
		t.check(struck[0] == "" and struck[1]["clean"] == ("perfect" if open else "fumble"), "open %s: %s" % [open, struck])
		_done(sim)
	t.groups_done += 1


func _prices() -> void:
	for cls: String in ["fighter", "barbarian", "rogue", "warlock"]:
		var sim := await _with(cls, [], 1.4)
		sim.combat = Combat.NEW
		sim.brains.clear()
		var hero: Actor = sim.actors[HERO]
		hero.weapon = {"rogue": "sword", "warlock": "blade"}.get(cls, hero.weapon)
		var arm: String = sim.Strikes.at_hand(sim, hero)["arm"]
		var slip: Array = Arms.ALL[arm]["slip"]
		_strike(sim, {"game": _game(sim, "clean")})
		var usual := hero.hands_at - sim.tick
		var struck := _strike(sim, {"game": _game(sim, "fumble")})
		t.check(struck[0] == "" and struck[1]["share"] == 50 and _of(sim.events, "slip").size() == 1 and hero.slips == 1, "%s: half of it: %s" % [cls, struck])
		var waits: int = {"block": hero.block_ready_at, "roll": hero.dodge_ready_at, "attack": hero.hands_at - usual}.get(slip[0], 0) - sim.tick
		t.check(waits >= int(slip[1]) - 1 and waits <= C.TPS, "%s: %s waits %d of %d" % [cls, slip[0], waits, slip[1]])
		_strike(sim, {"game": _game(sim, "clean")})
		t.check(hero.slips == 0 and _of(sim.events, "slip").is_empty(), "%s: and a good one after it" % cls)
		_done(sim)
	# an arrow lies at the feet
	var sim := await _with("ranger", [], 6.0)
	sim.combat = Combat.NEW
	sim.brains.clear()
	var hero: Actor = sim.actors[HERO]
	hero.weapon = "bow"
	_strike(sim, {"game": _game(sim, "fumble", "strike.ranged")} if sim.snapshot(false, HERO)["next"].has("strike.ranged") else {})
	if hero.grade == "fumble":
		var heaps: Array = sim.Quiver.heaps(sim)
		t.check(heaps.size() == 1 and hero.flat_distance(heaps[0]["at"]) < 1.0, "the arrow is at the feet: %s" % [heaps])
	_done(sim)
	t.groups_done += 1


func _settings() -> void:
	var sim := await _fight()
	var hero: Actor = sim.actors[HERO]
	for card: Dictionary in Deck.of("strike.melee"):
		hero.met[card["id"]] = true
	var plain: float = _row(sim)[0]
	t.check(sim.command(HERO, "feel", {"value": "soft"}) == "" and is_equal_approx(_row(sim)[0], snappedf(Ease.of_blow(hero.stats["attack"]) * 1.25, 0.01)), "softly")
	t.check(sim.command(HERO, "feel", {"value": "silk"}) != "" and sim.command(HERO, "feel", {}) != "" and hero.feel == "soft", "nothing else")
	t.check(sim.game_master("feel", {"value": "hard"}) == "" and _row(sim)[0] < plain and sim.snapshot(false, HERO)["feel"] == "hard", "the master goes first")
	t.check(sim.game_master("feel", {"value": "silk"}) != "" and sim.game_master("feel", {"value": "each"}) == "" and _row(sim)[0] > plain, "and lets them be")
	_done(sim)
	t.groups_done += 1
