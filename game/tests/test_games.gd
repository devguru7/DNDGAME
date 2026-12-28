extends "res://tests/test_grimoire.gd"
## The nest of the small games, docs/2d/GAMES.md: every engine and every card there is, whoever wrote them, found by themselves; the deck;
## and the server, which deals the cards, believes no grade but its own and goes on without any card as before.

const Combat := preload("res://core/combat.gd")
const Deck := preload("res://core/games/deck.gd")
const Ease := preload("res://core/games/ease.gd")
const HandRules := preload("res://core/hand.gd")
const Games := preload("res://sim/games.gd")

const GRADES := ["perfect", "clean", "poor", "fumble"]
const JUNK := [[1], ["press"], [null], [["press", 0, -5]], [["press", 0, INF]], [["press", 0, NAN]], [["press", 0, "now"]], [{}], [["fly", 0, 10]], [[1, 2, 3]], [["press", 0, 1 << 60]]]
const EASES := [0.35, 0.7, 1.0, 1.8, 2.7]


func run(tree: SceneTree) -> void:
	t = tree
	var was := Deck.on
	Deck.on = true
	_engines()
	_cards()
	_deck()
	await _server()
	await _liars()
	await _without()
	Deck.on = was


func _engines() -> void:
	t.check("ring" in Deck.engines(), "the engines are found: %s" % [Deck.engines()])
	for name: String in Deck.engines():
		var cards := Deck.all().filter(func(card: Dictionary) -> bool: return card["engine"] == name)
		t.check(not cards.is_empty() and Deck.engine(name).faults(cards).is_empty(), "%s: %s" % [name, Deck.engine(name).faults(cards)])
		t.check(not Deck.engine(name).faults([{"id": "wrong", "params": {"zones": 99, "nobody": 1}}]).is_empty(), "%s: a wrong card is told from a right one" % name)
		t.check(ResourceLoader.exists("res://view/games/%s_panel.gd" % name), "%s has its panel" % name)
	t.groups_done += 1


func _cards() -> void:
	var ids := {}
	for card: Dictionary in Deck.all():
		var id: String = card["id"]
		t.check(not ids.has(id) and card["name"] != "" and card["verb"] == card["verb"].to_upper() and not card["slots"].is_empty() and card["passive"] is bool, "%s is a whole card, and the only one" % id)
		ids[id] = true
		var rules := Deck.engine(card["engine"])
		var clean := true
		for deal in 40:
			for ease: float in EASES:
				var game := Deck.challenge(id, {}, deal, ease)
				clean = clean and game == Deck.challenge(id, {}, deal, ease) and rules.grade(game, []) == ""
				for want: String in GRADES:
					var got: String = rules.grade(game, rules.sample(game, want))
					clean = clean and got == want
					if got != want:
						t.check(false, "%s, deal %d, ease %.2f: %s, not %s" % [id, deal, ease, got, want])
						break
		t.check(clean, "%s: the grade of a sample is the grade asked for, and the same deal is the same game" % id)
		var game := Deck.challenge(id, {}, 7, 1.0)
		for junk: Array in JUNK:
			t.check(rules.grade(game, junk) in ["", "poor", "fumble"], "%s: junk is worth nothing: %s" % [id, junk])
		var flood := []
		for i in 200:
			flood.append(["press", 0, i * 10])
		t.check(rules.grade(game, flood) in ["", "poor", "fumble"], "%s: neither is hammering away" % id)
	t.groups_done += 1


func _deck() -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 5
	for slot: String in _slots_of_all():
		var ids := Deck.of(slot).map(func(card: Dictionary) -> String: return card["id"])
		var bag := {}
		var seen := {}
		for i in ids.size():
			seen[Deck.draw(bag, slot, luck)] = true
		if ids.all(func(id: String) -> bool: return Deck.card(id)["engine"] == Deck.card(ids[0])["engine"]):
			t.check(seen.size() == ids.size(), "%s: all of them come once before any comes again" % slot)
		var last := ""
		for i in 60:
			var id := Deck.draw(bag, slot, luck)
			var name: String = Deck.card(id)["engine"]
			t.check(id in ids and (name != last or ids.all(func(other: String) -> bool: return Deck.card(other)["engine"] == name)), "%s: %s after %s" % [slot, name, last])
			last = name
		t.check(Deck.draw(bag, slot, luck, ids[-1]) == ids[-1] and Deck.draw(bag, slot, luck, "nobody") in ids, "%s: the favourite card, if there is one" % slot)
	t.check(Deck.draw({}, "no.such", luck) == "" and Deck.of("no.such").is_empty() and Deck.card("nobody").is_empty() and Deck.challenge("nobody", {}, 1, 1.0).is_empty(), "a slot without cards has none")
	t.groups_done += 1


func _slots_of_all() -> Array:
	var out := {}
	for card: Dictionary in Deck.all():
		for slot: String in card["slots"]:
			out[slot] = true
	return out.keys()


func _fight() -> Match:
	var sim := await _with("fighter", [], 1.4)
	sim.combat = Combat.NEW
	sim.brains.clear()
	return sim


func _strike(sim: Match, more := {}) -> Array: # [the answer, the blow]
	var hero: Actor = sim.actors[HERO]
	var foe: Actor = sim.actors[GUARD]
	t.rest(hero)
	foe.hp = foe.max_hp
	hero.face_towards(foe.position)
	sim.take_events()
	var why := sim.command(HERO, "attack", {"target": GUARD, "aim": foe.eye(), "stroke": "thrust"}.merged(more))
	var blows := _of(sim.events, "attack")
	return [why, blows[0]["data"] if not blows.is_empty() else {}]


## The offer of the snapshot played so well, as the screen would send it.
func _game(sim: Match, want: String, slot := "strike.melee") -> Dictionary:
	var offer: Dictionary = sim.snapshot(false, HERO)["next"][slot]
	var game := Deck.challenge(offer["card"], {}, offer["deal"], offer["ease"])
	_step(sim, 120) # as long as it takes to play it
	return {"slot": slot, "deal": offer["deal"], "ease": offer["ease"], "inputs": Deck.engine(game["engine"]).sample(game, want)}


func _server() -> void:
	var sim := await _fight()
	var hero: Actor = sim.actors[HERO]
	for want: String in GRADES:
		var offer: Dictionary = sim.snapshot(false, HERO)["next"]["strike.melee"]
		var told := _strike(sim, {"game": _game(sim, want)})
		t.check(told[0] == "" and told[1]["hit"] and told[1]["clean"] == want and told[1]["share"] == HandRules.share(want), "%s: %s" % [want, told])
		var after: Dictionary = sim.snapshot(false, HERO)["next"]["strike.melee"]
		t.check(after["deal"] != offer["deal"] and hero.met.has(offer["card"]), "%s: the next card is dealt at once" % want)
	t.check(HandRules.share("fumble") == 50, "a fumble is a half")
	# The first time a card is met the zones are wider.
	hero.met.clear()
	var card: String = sim.snapshot(false, HERO)["next"]["strike.melee"]["card"]
	var usual := Ease.of_blow(sim.actors[HERO].stats["attack"]) # by the bonus, docs/2d/DIFFICULTY.md
	t.check(is_equal_approx(sim.snapshot(false, HERO)["next"]["strike.melee"]["ease"], snappedf(Ease.FIRST_TIME * snappedf(usual, 0.0001), 0.01)), "a new card is easier")
	hero.met[card] = true
	t.check(is_equal_approx(sim.snapshot(false, HERO)["next"]["strike.melee"]["ease"], snappedf(usual, 0.01)), "a known one is not")
	# The aim still says whether it meets at all.
	var aside: Vector3 = hero.position + (sim.actors[GUARD].position - hero.position).rotated(Vector3.UP, deg_to_rad(80)) + Vector3(0, 1.2, 0)
	var played := _game(sim, "perfect")
	t.rest(hero)
	hero.face_towards(aside)
	sim.take_events()
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": aside, "stroke": "thrust", "game": played}) == "" and not _of(sim.events, "attack").any(func(one: Dictionary) -> bool: return one["data"]["hit"]), "a blow past the foe is past it, however well it is played")
	# A favourite.
	for one: Dictionary in Deck.of("strike.melee"):
		t.check(sim.command(HERO, "setup", {"slot": "strike.melee", "card": one["id"]}) == "" and sim.snapshot(false, HERO)["next"]["strike.melee"]["card"] == one["id"], "the favourite: %s" % one["id"])
	t.check(sim.command(HERO, "setup", {"slot": "strike.melee", "card": "nobody"}) != "" and sim.command(HERO, "setup", {"slot": "strike.melee", "card": ""}) == "", "a card that is not there is refused, none is whatever comes")
	# A foe that was open at the click is open to the blow.
	var foe: Actor = sim.actors[GUARD]
	var game := _game(sim, "perfect")
	foe.open_until = sim.tick - 10
	t.check(_strike(sim, {"game": game})[1]["crit"], "it was open when the player clicked")
	game = _game(sim, "perfect")
	foe.open_until = sim.tick - 100
	t.check(not _strike(sim, {"game": game})[1]["crit"], "and not long before that")
	_done(sim)
	t.groups_done += 1


func _liars() -> void:
	var sim := await _fight()
	var hero: Actor = sim.actors[HERO]
	var good := _game(sim, "perfect")
	for wrong: Dictionary in [{"deal": good["deal"] + 1}, {"slot": "strike.ranged"}, {"slot": 3}, {"deal": "7"}]:
		t.check(_strike(sim, {"game": good.merged(wrong, true)})[0] == Games.STALE and hero.attack_ready_at <= sim.tick, "not what was dealt: %s" % wrong)
	t.check(_strike(sim, {"game": good.merged({"inputs": []}, true)})[0] == Games.DROPPED and hero.attack_ready_at <= sim.tick, "nothing pressed is nothing spent")
	t.check(_strike(sim, {"game": good.merged({"inputs": "perfect"}, true)})[0] == Games.DROPPED, "nor is a word of one's own")
	t.check(_strike(sim, {"game": good.merged({"ease": 9.0}, true)})[1]["clean"] == "perfect", "an ease nobody has told is not heard, the press is judged by ours")
	t.check(_strike(sim, {"game": good})[0] == Games.STALE, "no card is played twice")
	var fresh: Dictionary = sim.snapshot(false, HERO)["next"]["strike.melee"]
	var game := Deck.challenge(fresh["card"], {}, fresh["deal"], fresh["ease"])
	t.check(_strike(sim, {"game": {"slot": "strike.melee", "deal": fresh["deal"], "ease": fresh["ease"], "inputs": Deck.engine(game["engine"]).sample(game, "perfect")}})[0] == Games.CHEAT, "and none before there was time for it")
	# A refused blow leaves the card where it is.
	game = _game(sim, "perfect")
	sim.actors[GUARD].position += Vector3(0, 0, -20)
	hero.attack_ready_at = sim.tick + 100
	hero.blows = 0
	t.check(sim.command(HERO, "attack", {"target": GUARD, "aim": hero.eye(), "stroke": "thrust", "game": game}) != "" and sim.snapshot(false, HERO)["next"]["strike.melee"]["deal"] == game["deal"], "refused, and the card stays")
	_done(sim)
	t.groups_done += 1


## Without a card, by the dice and in the old way nothing is offered, and a blow goes as it did.
func _without() -> void:
	var sim := await _fight()
	t.check(_strike(sim)[1]["clean"] == "perfect" and sim.actors[HERO].grade == "", "without a game the aim says how clean it is")
	Deck.on = false
	t.check(sim.snapshot(false, HERO)["next"].is_empty() and _strike(sim)[1]["clean"] == "perfect", "no card at all")
	Deck.on = true
	sim.command(HERO, "ways", {"sort": "attack", "way": "dice"})
	t.check(sim.snapshot(false, HERO)["next"].is_empty() and _strike(sim)[1].has("face"), "by the dice")
	sim.combat = Combat.OLD
	t.check(sim.snapshot(false, HERO).get("next", {}).is_empty() and _strike(sim)[1].has("face"), "in the old way")
	_done(sim)
	t.groups_done += 1
