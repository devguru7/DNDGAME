extends "res://tests/test_grimoire.gd"
## The living book of the wizard in the new way of fighting (core/games/book.gd, sim/book.gd): what is prepared and on which leaf, how well the
## runes are laid and what that makes of the spell. A real match; the hero is the wizard, the friend a fighter.

const Book := preload("res://core/games/book.gd")
const Keeper := preload("res://sim/book.gd")
const Combat := preload("res://core/combat.gd")
const Abilities := preload("res://core/abilities.gd")
const Wonders := preload("res://sim/wonders.gd")


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	_laying()
	await _asked()
	await _worth()
	await _choice()
	await _old()


func _wizard(studied: Array = G.FIRST["wizard"], combat := Combat.NEW) -> Match:
	var sim := await _new_match(["wizard", "fighter"])
	sim.combat = combat
	(sim.actors[HERO] as Actor).studied.assign(studied)
	sim.actors[HERO].ways["spell"] = "hands"
	sim.actors[GUARD].max_hp = 999
	_again(sim, 3.4)
	return sim


## The runes of this spell, each so many ms after the one before, so many of them wrong.
static func _runes(id: String, every: int, wrong := 0) -> Array:
	var out: Array = []
	for i in Book.RUNES:
		out.append([Book.runes(id)[i] if i >= wrong else Book.runes(id)[i] % 4 + 1, 0, every * (i + 1)])
	return out


## The command the screen sends for a spell chosen on its leaf.
func _say(sim: Match, id: String, game: Dictionary, more := {}) -> String:
	var hero: Actor = sim.actors[HERO]
	var data := {"target": GUARD, "aim": sim.actors[GUARD].at_height(0.9), "game": {"leaf": Book.leaf_of(Book.leaves(hero.leaves, hero.studied), id)}.merged(game, true)}.merged(more, true)
	_ready(sim)
	sim.events.clear()
	if Book.number(id) > 0:
		return sim.command(HERO, "skill", data.merged({"n": Book.number(id)}))
	return sim.command(HERO, "spell", data.merged({"id": id}))


func _table() -> void:
	var signs := {}
	for id: String in Book.OWN.keys() + Book.FREE.keys() + G.ALL.keys().filter(func(one: String) -> bool: return "wizard" in G.ALL[one]["who"]):
		var runes := Book.runes(id)
		t.check(Book.has(id) and runes.size() == 4 and runes.all(func(sign_: int) -> bool: return sign_ in [1, 2, 3, 4]) and not signs.has(runes), "%s has runes of its own: %s" % [id, runes])
		signs[runes] = id
	t.check(not Book.has("bless") and not Book.has("fire_bolt") and not Book.has("wish"), "and nothing else is in the book")
	t.check(Book.unfit(Book.LAID) == "" and Book.LAID.size() == Book.NAMES.size(), "the leaves as they come")
	for n in [1, 2, 3, 4]:
		t.check(Book.number(Book.by_number(n)) == n and Abilities.by_key("wizard", n) == Book.by_number(n), "the key %d: %s" % [n, Book.by_number(n)])
	t.check(Book.by_number(0) == "" and Book.by_number(5) == "", "and no others")
	t.check(Book.taken(G.FIRST["wizard"], []) == [3, 8] and Book.room([]) == [3, 5], "eight of nine at first: %s" % [Book.taken(G.FIRST["wizard"], [])])
	# The leaves: what is prepared later finds a place, nothing lies twice, and nine leaves of four are the end.
	var laid := Book.leaves([], ["fly", "blur", "blink", "true_strike", "web"])
	t.check(Book.unfit(laid) == "" and laid[0].has("true_strike") and ["fly", "blur", "blink"].all(func(id: String) -> bool: return Book.leaf_of(laid, id) > 0), "new ones find room: %s" % [laid])
	t.check(Book.leaves([["web"]], [])[0][0] == "web" and Book.leaf_of(Book.leaves([["web"]], []), "fireball") >= 0, "leaves of one's own, and the rest after them")
	for bad: Variant in [null, 3, [3], [["web", "web"]], [["web"], ["web"]], [["shield"]], [["bless"]], [[1]], [["web", "sleep", "blur", "fly", "blink"]], range(10).map(func(_i: int) -> Array: return [])]:
		t.check(Book.unfit(bad) != "", "no such leaves: %s" % str(bad).left(60))
	t.groups_done += 1


func _laying() -> void:
	for case: Array in [[300, 0, "perfect"], [301, 0, "clean"], [625, 0, "clean"], [626, 0, "poor"], [100, 1, "poor"], [100, 4, "poor"], [39, 0, ""]]:
		t.check(Book.grade("web", _runes("web", case[0], case[1]), 0, 1.0) == case[2], "%d ms each, %d wrong: %s" % [case[0], case[1], Book.grade("web", _runes("web", case[0], case[1]), 0, 1.0)])
	t.check(Book.times(4, 1.0) == [1800, 3100] and Book.times(-1, 1.0) == [1200, 2500] and Book.times(0, 0.85) == [1020, 2125], "wits give time: %s" % [Book.times(4, 1.0)])
	for bad: Variant in [null, [], "1234", _runes("web", 300).slice(0, 3), _runes("web", 300) + [[1, 0, 1300]], [[1, 0, 500], [2, 0, 400], [3, 0, 600], [4, 0, 700]], [[1, 0, NAN], [2, 0, 1], [3, 0, 2], [4, 0, 300]], [[1.0, 0, 100], [2, 0, 200], [3, 0, 300], [4, 0, 400]], [1, 2, 3, 4]]:
		t.check(Book.grade("web", bad, 0, 1.0) == "", "no laying at all: %s" % str(bad).left(60))
	t.groups_done += 1


## What is refused costs nothing.
func _asked() -> void:
	var sim := await _wizard()
	var hero: Actor = sim.actors[HERO]
	var slots := hero.slots.duplicate()
	var good := {"runes": _runes("sleep", 300)}
	t.check(_say(sim, "blur", good) == Keeper.SHUT and _say(sim, "burning_hands", good) == Keeper.SHUT, "what is not prepared")
	hero.shut.assign(["fireball"])
	t.check(_say(sim, "fireball", good) == Keeper.SHUT, "nor a spell of the class put away")
	hero.shut.clear()
	for leaf: Variant in [0, 4, 9, -1, "1", null]:
		t.check(_say(sim, "sleep", good.merged({"leaf": leaf})) == Keeper.ELSEWHERE, "not on the leaf %s" % [leaf])
	for bad: Dictionary in [{}, {"runes": []}, {"runes": "1234"}, {"said": "loud"}, {"said": 1}, {"runes": _runes("sleep", 10)}]:
		t.check(_say(sim, "sleep", bad) == Keeper.UNSAID, "neither said nor laid: %s" % [bad])
	t.check(hero.slots == slots and sim.charms.is_empty() and sim.craft.is_empty() and hero.hands_at <= sim.tick, "and nothing of it has cost anything")
	# A ritual needs no preparing, while it is calm.
	hero.studied.erase("find_familiar")
	t.check(_say(sim, "find_familiar", {"runes": _runes("find_familiar", 300)}, {"aim": hero.position + Vector3(0, 0, 1.5), "target": 0}) == "", "a ritual is read from the leaf")
	t.check(hero.slots == slots and sim.Pets.owned(sim, HERO).size() == 1, "for nothing")
	_done(sim)
	t.groups_done += 1


## The same dice: 130, 100 and 70 of a hundred; where there are none, the saving throw is harder or easier by two.
func _worth() -> void:
	var harm := {}
	for id: String in ["fireball", "magic_missile", "lightning_bolt"]:
		for case: Array in [["perfect", {"runes": _runes(id, 300)}], ["clean", {"runes": _runes(id, 600)}], ["poor", {"runes": _runes(id, 300, 1)}], ["perfect", {"said": "formula"}], ["clean", {"said": "name"}], ["dice", {"runes": _runes(id, 300)}]]:
			var sim := await _wizard()
			var guard: Actor = sim.actors[GUARD]
			sim.actors[FRIEND].position = Vector3(30, 0, 0)
			if case[0] == "dice":
				sim.actors[HERO].ways["spell"] = "dice"
			sim.dice.script_faces([4, 4, 4, 4, 4, 4, 4, 4, 1, 1, 1, 1] if id != "magic_missile" else [4, 4, 4])
			var before := guard.hp
			var turned: float = sim.actors[HERO].yaw
			t.check(_say(sim, id, case[1], {"yaw": turned}) == "", "%s, %s goes" % [id, case])
			harm["%s %s %s" % [id, case[0], "said" if case[1].has("said") else ""]] = before - guard.hp
			t.check(sim.craft.is_empty(), "nothing is left of it for the next")
			_done(sim)
		var clean: int = harm[id + " clean "]
		t.check(clean > 0 and harm[id + " perfect "] == roundi(clean * 1.3) and harm[id + " poor "] == roundi(clean * 0.7) and harm[id + " perfect said"] == harm[id + " perfect "] and harm[id + " clean said"] == clean and harm[id + " dice "] == clean, "%s: %s" % [id, harm])
	for case: Array in [[300, 0, C.SPELL_DC + 2], [600, 0, C.SPELL_DC], [300, 1, C.SPELL_DC - 2]]:
		var sim := await _wizard()
		t.check(_say(sim, "web", {"runes": _runes("web", case[0], case[1])}) == "" and _of(sim.events, "grimoire")[0]["data"]["dc"] == case[2], "a web is as hard as %d" % case[2])
		t.check(Wonders.dc(sim, sim.actors[HERO]) == C.SPELL_DC and sim.charms[0]["craft"]["grade"] != "", "and only this web, as long as it hangs")
		_done(sim)
	t.groups_done += 1


func _choice() -> void:
	var sim := await _wizard()
	var hero: Actor = sim.actors[HERO]
	var pick := func(list: Array, shut: Variant = null) -> String: return sim.command(HERO, "study", {"list": list} if shut == null else {"list": list, "shut": shut})
	var four := ["mage_armor", "sleep", "web", "lightning_bolt"]
	t.check(pick.call(four + ["fly"]) == "" and hero.studied.size() == 5, "a ninth finds its place")
	t.check(pick.call(four + ["fly", "blur"]).contains("Мест") and hero.studied.size() == 5, "a tenth does not")
	t.check(pick.call(four + ["fly", "blur"], ["fireball"]) == "" and hero.shut == ["fireball"], "unless one of the class is put away")
	t.check(pick.call(four, ["ice"]) != "" and pick.call(four, ["shield", "shield"]) != "" and pick.call(four, [7]) != "" and hero.shut == ["fireball"], "not the ice, and no nonsense")
	t.check(not sim.Reactions.may_shield(sim, hero) == false and pick.call(four, ["shield"]) == "" and not sim.Reactions.may_shield(sim, hero), "a shield put away does not come")
	t.check(pick.call(four, []) == "" and hero.shut.is_empty(), "and all of them back")
	# A short rest: one for one, once, and no cantrips.
	hero.sealed = true
	t.check(pick.call(["blur", "sleep", "web", "lightning_bolt"]).contains("после долгого отдыха"), "the choice is made")
	hero.recall = true
	t.check(pick.call(["blur", "fly", "web", "lightning_bolt"]).contains("одно") and pick.call(four + ["ray_of_frost"]).contains("одно") and hero.recall, "two of them, or a cantrip")
	t.check(pick.call(["blur", "sleep", "web", "lightning_bolt"]) == "" and hero.studied[0] == "blur" and hero.sealed and not hero.recall, "one for another")
	t.check(pick.call(four) != "", "and that is all")
	# The leaves.
	var laid := [["web", "fireball"], ["ice"]]
	t.check(sim.command(HERO, "leaves", {"list": laid}) == "" and Book.leaf_of(sim.snapshot(false, HERO)["book"]["leaves"], "web") == 0, "laid anew, and told")
	t.check(_say(sim, "web", {"leaf": 0, "runes": _runes("web", 300)}) == "", "and cast from there")
	sim.brains[GUARD] = preload("res://sim/brain.gd").new()
	sim.brains[GUARD].target_id = HERO
	t.check(sim.command(HERO, "leaves", {"list": []}).contains("спокойно") and hero.leaves == laid, "not in the middle of a fight")
	t.check(sim.command(FRIEND, "leaves", {"list": []}) != "", "and a fighter has none")
	
	_done(sim)
	t.groups_done += 1


## The old way knows nothing of the book.
func _old() -> void:
	var sim := await _wizard(G.FIRST["wizard"], Combat.OLD)
	var hero: Actor = sim.actors[HERO]
	t.check(sim.command(HERO, "study", {"list": ["mage_armor", "sleep", "web", "lightning_bolt", "fly"]}).contains("Мест"), "four and no more")
	t.check(sim.command(HERO, "leaves", {"list": []}) != "" and not sim.snapshot(false, HERO)["book"].has("leaves"), "no leaves")
	hero.shut.assign(["fireball"])
	_ready(sim)
	t.check(sim.command(HERO, "skill", {"n": 1, "aim": sim.actors[GUARD].at_height(0.9)}) == "" and sim.craft.is_empty(), "the ball flies as ever")
	_done(sim)
	t.groups_done += 1
