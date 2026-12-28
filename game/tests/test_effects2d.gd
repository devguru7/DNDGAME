extends "res://tests/test_actor2d.gd"
## The strips of fx/ (view2d/effects2d.gd, flights2d.gd, dangers2d.gd): every one of them is there and is shown when its time comes, a burst is as
## wide as the spell is, what lies on the floor lies where the server has it, what is the matter with a body goes on as long as it does, and
## "fewer" in the settings makes it calm. None of it is asked by the game, and without the files everything goes on as it did.

const Effects := preload("res://view2d/effects2d.gd")
const Dangers := preload("res://view2d/dangers2d.gd")
const Grimoire := preload("res://core/grimoire.gd")
const GrimoireSim := preload("res://sim/grimoire.gd")
const Items := preload("res://core/items.gd")

const ELEMENTS := ["acid", "cold", "fire", "force", "lightning", "necrotic", "poison", "psychic", "radiant", "thunder"]
const OTHERS := ["steel_hit", "heavy_hit", "arrow_hit", "wood_hit", "crit", "block", "parry", "miss", "heal", "concentration_break", "death", "summon", "teleport", "fireball"]
const HERE := Vector3(-8, 0, 3)
const CROWD_MS := 4.0 # of the time of a frame, all the effects of the whole crowd, on a machine that has other work

var _bare := false


func run(tree: SceneTree) -> void:
	t = tree
	_bare = Art.off
	await _open()
	_view.practice.set_physics_process(false) # it heals the dummies every tick
	_files()
	await _told()
	await _areas()
	await _states()
	await _flights()
	await _on_floor()
	await _calmer()
	await _crowd()
	await _close()


func _shown() -> Array:
	return _view.effects.playing.map(func(one: Dictionary) -> String: return one["name"])


func _tell(kind: String, data: Dictionary) -> void:
	_view.effects.playing.clear()
	_view._on_event({"kind": kind, "tick": _server.sim.tick, "data": data})


## Every strip the tables name has a file, and every file has somebody who shows it.
func _files() -> void:
	var named := {}
	for name: String in OTHERS + Effects.WORLD + Effects.STATES.keys() + Effects.ON_BODY.keys() + Effects.HITS.values() + Dangers.COVERS.values().map(func(cover: Array) -> String: return cover[0]):
		named[name] = true
	for element: String in ELEMENTS:
		for end: String in ["_bolt", "_hit", "_burst"]:
			named[element + end] = true
	for name: String in named:
		t.check(Art.strip("fx/" + name).is_empty() == _bare, "%s: %s" % [name, "there are no pictures now" if _bare else "has its strip"])
	var idle := Array(ResourceLoader.list_directory("res://assets/sprites/fx")).filter(func(file: String) -> bool: return file.ends_with(".png") and not named.has(file.get_basename()))
	t.check(idle.is_empty(), "nobody shows: %s" % [idle])
	for id: String in Grimoire.ALL:
		var spell: Dictionary = Grimoire.ALL[id]
		if spell["shape"] in ["burst", "cone", "cube", "line"]:
			t.check(Effects.HARMS.get(id, spell.get("harm", "")) in ELEMENTS, "%s: its burst has an element" % id)
	for name: String in Effects.ON_BODY:
		for id: String in Effects.ON_BODY[name]:
			t.check(Grimoire.ALL.has(id), "%s is a spell of the book" % id)
	t.groups_done += 1


## What the server tells of, and what is seen of it.
func _told() -> void:
	_put(_client.seat, HERE, HERE + Vector3(1.5, 0, 0))
	_put(FOE, HERE + Vector3(1.5, 0, 0), HERE)
	await _until(func() -> bool: return _still(FOE) and _view.figures[_client.seat].position.distance_to(HERE) < 0.05)
	var me: int = _client.seat
	var row := {"actor": FOE, "face": 9, "bonus": 1, "bless": 0, "damage": 5, "part": 100, "saved": false}
	var blow := {"actor": me, "target": FOE, "weapon": "Меч", "hit": true, "crit": false, "damage": 6, "faces": [6], "sides": 8, "damage_bonus": 0, "bless": 0, "face": 15, "bonus": 7, "ac": 13, "adv": false, "dis": false, "cover": 0}
	for case: Array in [["steel_hit", "attack", blow], ["crit", "attack", blow.merged({"crit": true}, true)], ["miss", "attack", blow.merged({"hit": false}, true)], ["wood_hit", "attack", blow.merged({"weapon": "Посох"}, true)],
			["heavy_hit", "attack", blow.merged({"weapon": "Секира"}, true)], ["heavy_hit", "attack", blow.merged({"actor": FOE, "target": me, "weapon": "Булава"}, true)],
			["block", "blocked", {"actor": me, "source": FOE, "kept": true}], ["parry", "blocked", {"actor": me, "source": FOE, "kept": true, "counter": true}],
			["heal", "heal", {"actor": me, "target": me, "amount": 5, "what": "Второе дыхание"}], ["heal", "lay", {"actor": me, "target": me, "amount": 5, "cured": false, "left": 3}],
			["heal", "grim_heal", {"actor": me, "spell": "goodberry", "rows": [[me, 1]], "left": 3}], ["bless", "bless", {"actor": me, "targets": [me]}],
			["concentration_break", "conc_end", {"actor": me, "spell": "bless", "reason": "damage"}], ["teleport", "misty", {"actor": me, "from": HERE, "to": HERE + Vector3(4, 0, 0)}],
			["summon", "pet_come", {"actor": me, "pets": [], "spell": "find_familiar", "at": HERE, "back": false, "free": true, "pick": "owl"}], ["death", "death", {"actor": FOE}],
			["cold_hit", "blast", {"total": 9, "dc": 15, "victims": [row], "what": "Дыхание дракона", "element": "cold"}], ["lightning_burst", "storm", {"actor": me, "at": HERE}]]:
		_tell(case[1], case[2])
		t.check(case[0] in _shown() if not _bare else _shown().is_empty(), "%s, %s: %s" % [case[1], case[0], _shown()])
		for one: Dictionary in _view.effects.playing:
			t.check(one["gone"] >= -0.1001, "%s is seen no more than a tenth of a second late: %.2f" % [one["name"], one["gone"]])
	_view.effects.playing.clear()
	t.groups_done += 1


## A burst is as wide as the spell is, on the very place, and its edge is seen as long as it.
func _areas() -> void:
	var at := HERE + Vector3(3, 0, 0)
	var metre: float = Flat.METRE
	if not _bare:
		t.check(Art.strip("fx/fireball")["frame"] == Vector2.ONE * C.FIREBALL_RADIUS * 2.0 * metre, "the frame of the fireball is twelve metres")
	_view.effects.playing.clear()
	for case: Array in [["fire", C.FIREBALL_RADIUS, "fireball"], ["cold", C.FIREBALL_RADIUS, "cold_burst"], ["thunder", 3.0, "thunder_burst"], ["acid", 1.5, "acid_burst"]]:
		_view.effects.playing.clear()
		t.check(_view.effects.burst(case[0], at, case[1]) != _bare, "%s bursts" % case[0])
		for one: Dictionary in _view.effects.playing:
			var edge: Array = Array(one["edge"]).map(func(point: Vector2) -> float: return point.distance_to(one["at"]))
			t.check(one["name"] == case[2] and one["size"] == Vector2.ONE * case[1] * 2.0 * metre and one["at"] == Flat.spot(at) + Token.MIDDLE and absf(edge.min() - case[1] * metre) < 0.01 and absf(edge.max() - case[1] * metre) < 0.01,
				"%s over %.1f m: %s wide, the edge %.1f" % [one["name"], case[1], one["size"], edge.max()])
	var dir := Vector3(1, 0, 0)
	for id: String in Grimoire.ALL:
		var spell: Dictionary = Grimoire.ALL[id]
		if spell["shape"] not in ["burst", "cone", "cube", "line"]:
			continue
		_tell("grimoire", {"actor": _client.seat, "spell": id, "circle": maxi(1, spell["circle"]), "from": HERE + Vector3(0, 1.5, 0), "at": HERE + Vector3(0, 1.5, 0) if spell["shape"] != "burst" else at, "dir": dir, "dc": 15, "targets": [], "rows": []})
		var shown: Array = _view.effects.playing.filter(func(one: Dictionary) -> bool: return not one["edge"].is_empty())
		t.check(shown.size() == (0 if _bare else 1), "%s has one edge: %s" % [id, _shown()])
		if shown.is_empty():
			continue
		var bounds := Rect2(shown[0]["edge"][0], Vector2.ZERO)
		for point: Vector2 in shown[0]["edge"]:
			bounds = bounds.expand(point)
		var far: float = spell["radius"] * 2.0 if spell["shape"] == "burst" else spell["length"]
		t.check(absf(bounds.size.x - far * metre) < 1.0 or spell["shape"] == "line" and bounds.size.x <= far * metre, "%s: %.1f pixels far, the spell has %.1f m" % [id, bounds.size.x, far])
		for one: Dictionary in _view.effects.playing:
			t.check(bounds.grow(one["size"].x / 2.0 + 1.0).has_point(one["at"]), "%s: all of it is there" % id)
	_view.effects.playing.clear()
	t.groups_done += 1


## What is the matter with a body goes round as long as it is so; what begins is told of once.
func _states() -> void:
	var sim: Node = _server.sim
	var foe: Node = sim.actors[FOE]
	var none := func(name: String) -> bool: return name not in _shown()
	for case: Array in [["poisoned", "poison"], ["stunned", "stun"], ["unconscious", "sleep"]]:
		sim.Ailments.afflict(sim, foe, case[0], _client.seat, 900)
		var came: bool = await _until(func() -> bool: return case[1] in _shown(), 30)
		t.check(came != _bare, "%s: %s" % [case[0], _shown()])
		await _frames(40) # longer than its strip
		t.check((case[1] in _shown()) != _bare and _shown().count(case[1]) <= 1, "and goes on: %s" % [_shown()])
		foe.ailments.clear()
		t.check(await _until(none.bind(case[1]), 60), "and ends: %s" % [_shown()])
	var hero: Node = sim.actors[_client.seat]
	hero.haste_until = sim.tick + 900
	t.check(await _until(func() -> bool: return "haste" in _shown(), 30) != _bare, "haste: %s" % [_shown()])
	await _frames(40)
	t.check("haste" not in _shown(), "is told of once")
	hero.haste_until = 0
	t.groups_done += 1


## Whatever flies has the strip of its element and ends in it; the fireball opens where and when it has come.
func _flights() -> void:
	var goal := HERE + Vector3(4, 0, 2)
	for case: Array in [["fireball", {"at": goal, "total": 20, "dc": 15, "element": "fire", "quiet": false}, "fireball"], ["bolt", {"to": goal + Vector3(0, 1.2, 0), "at": goal, "target": 0}, ""], ["dart", {"to": goal + Vector3(0, 1.2, 0), "target": 0, "element": "necrotic"}, ""]]:
		_view.flights.flying.clear()
		_view.effects.playing.clear()
		_view.flights.tell({"kind": case[0], "tick": 0, "data": {"actor": _client.seat, "from": HERE + Vector3(0, 1.5, 0)}.merged(case[1])})
		var one: Dictionary = _view.flights.flying[0]
		t.check(one["element"] in ELEMENTS and one["radius"] == (C.FIREBALL_RADIUS if case[0] == "fireball" else 0.0) and _shown().is_empty(), "%s flies: %s" % [case[0], one["element"]])
		_view.flights._process(one["time"] + 0.001)
		if case[2] != "":
			t.check((case[2] in _shown()) != _bare, "%s has come: %s" % [case[0], _shown()])
	for id: String in Items.ALL:
		if Items.ALL[id].has("harm"):
			t.check(Items.ALL[id]["harm"] in ELEMENTS or Items.ALL[id].get("slot", "") != "", "%s: %s" % [id, Items.ALL[id]["harm"]])
	_view.flights.flying.clear()
	_view.effects.playing.clear()
	t.groups_done += 1


## What a spell of the book has laid on the floor has its edge where the server has it.
func _on_floor() -> void:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var seen := []
	for id: String in Grimoire.ALL:
		var spell: Dictionary = Grimoire.ALL[id]
		if spell["shape"] not in ["zone", "aura", "servant"] or id == "spiritual_weapon":
			continue
		sim.charms.clear()
		var charm: Dictionary = GrimoireSim._hold(sim, hero, id, maxi(1, spell["circle"]), [], {"at": HERE + Vector3(3, 0, 0) if spell["shape"] != "aura" else HERE, "dir": Vector3(1, 0, 0)})

		await _until(func() -> bool: return _view.dangers.zones.keys().any(func(key: String) -> bool: return key.begins_with(id)), 20)
		var keys: Array = _view.dangers.zones.keys().filter(func(key: String) -> bool: return key.begins_with(id))
		t.check(keys.size() == 1, "%s is seen on the floor: %s" % [id, _view.dangers.zones.keys()])
		if keys.is_empty() or charm not in sim.charms:
			continue
		seen.append(id)
		var wrong := []
		for x in range(-7, 20):
			for z in range(-7, 8):
				var point: Vector3 = hero.position + Vector3(x, 0, z) * 0.9 + Vector3(0.13, 0, 0.07)
				if [Vector3.ZERO, Vector3(0.25, 0, 0), Vector3(-0.25, 0, 0), Vector3(0, 0, 0.25), Vector3(0, 0, -0.25)].any(func(off: Vector3) -> bool: return GrimoireSim.covers(charm, point + off) != GrimoireSim.covers(charm, point)):
					continue # at the very edge
				if _view.dangers.finds(keys[0], point) != GrimoireSim.covers(charm, point):
					wrong.append(point)
		t.check(wrong.is_empty(), "%s lies where the server has it, but %d places: %s" % [id, wrong.size(), wrong.slice(0, 3)])
	t.check(seen.size() == Dangers.SPREAD.size() - 5, "every one of them: %s" % [seen])
	sim.charms.clear()
	hero.conc = {}
	hero.position = HERE
	t.check(await _until(func() -> bool: return _view.dangers.zones.is_empty(), 40), "and nothing is left: %s" % [_view.dangers.zones.keys()])
	t.groups_done += 1


## With "fewer" the place is still, and what lasts is told of once.
func _calmer() -> void:
	var sim: Node = _server.sim
	await _until(func() -> bool: return _shown().any(func(name: String) -> bool: return name in Effects.WORLD), 400)
	t.check(_shown().any(func(name: String) -> bool: return name in Effects.WORLD) != _bare, "the place lives: %s" % [_shown()])
	Settings.put("fewer", true)
	sim.actors[FOE].ailments.clear() # of what has lain on the floor
	await _frames(40)
	t.check(not _shown().any(func(name: String) -> bool: return name in Effects.WORLD), "and is still: %s" % [_shown()])
	sim.Ailments.afflict(sim, sim.actors[FOE], "poisoned", _client.seat, 900)
	t.check(await _until(func() -> bool: return "poison" in _shown(), 30) != _bare, "it is told of")
	await _frames(40)
	t.check("poison" not in _shown(), "once: %s" % [_shown()])
	t.check(_view.effects.burst("fire", HERE, 3.0) != _bare, "a burst is seen all the same")
	sim.actors[FOE].ailments.clear()
	Settings.put("fewer", false)
	t.groups_done += 1


## Everybody there is, each with everything that may be the matter: there are never too many of them, and they take little of a frame.
func _crowd() -> void:
	var sim: Node = _server.sim
	var number := 200
	for kind: String in C.HEROES.keys().slice(0, 4) + C.MONSTERS.keys() + C.MONSTERS.keys():
		if C.HEROES.has(kind):
			sim.add_hero(number, kind, "Проба")
			_put(number, HERE + Vector3(number % 5, 0, 4 + number % 3), HERE)
		else:
			sim._spawn_monster(number, kind, HERE + Vector3(number % 7, 0, 2 + number % 4), Vector3.ZERO)
			sim.actors[number].order = "hold"
		number += 1
	sim.brains.clear()
	for id: int in sim.actors:
		for ailment: String in ["poisoned", "stunned"]:
			sim.Ailments.afflict(sim, sim.actors[id], ailment, 0, 9000)
	await _until(func() -> bool: return _view.figures.size() == sim.actors.size(), 60)
	await _frames(10)
	var most := 0
	var spent := 0
	for i in 60:
		_view.effects.burst(ELEMENTS[i % ELEMENTS.size()], HERE, 3.0)
		await t.process_frame
		var from := Time.get_ticks_usec()
		_view.effects._process(0.0)
		spent += Time.get_ticks_usec() - from
		most = maxi(most, _view.effects.playing.size())
	t.check(most <= Effects.MOST and (most > 20) != _bare, "%d bodies, %d strips at one time" % [sim.actors.size(), most])
	t.check(spent / 60.0 / 1000.0 < CROWD_MS, "they take %.2f ms of a frame" % (spent / 60.0 / 1000.0))
	print("effects: %.3f ms of a frame, %d strips, %d bodies" % [spent / 60.0 / 1000.0, most, sim.actors.size()])
	t.groups_done += 1
