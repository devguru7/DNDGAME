extends "res://tests/test_pointer2d.gd"
## What is about to strike, on the floor of the flat picture (view2d/dangers2d.gd): what is drawn is where the server strikes, to a hair's breadth, for every blow of
## every foe in the table, the light and the crate; it is full when the blow comes and gone with it. And a name does not hide a body
## (view2d/nameplate2d.gd). A real window, a real server.

const Hand := preload("res://core/hand.gd")
const Landing := preload("res://core/landing.gd")
const Zone := preload("res://sim/zone.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Dangers := preload("res://view2d/dangers2d.gd")
const Flights := preload("res://view2d/flights2d.gd")
const Nameplate := preload("res://view2d/nameplate2d.gd")

const HERE := Vector3(-8, 0, 5) # with twenty metres of open deck to the east
const SEA := Vector3(-24, 0, 3) # out of everybody's way
const HAIR := 0.05 # metres to each side of an edge
const GRID := 0.43
const LANE := Vector3(-4, 0, -4) # nothing stands around it

var _foes: Dictionary = {} # kind -> number


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	await _open()
	t.root.size = SIZES[0]
	await _as("fighter")
	await _gather()
	await _table()
	await _where_it_strikes()
	await _fills()
	await _broken_off()
	await _shoved()
	await _for_another()
	await _past_the_edge()
	await _spread()
	await _sides()
	await _names_apart()
	await _close()
	t.root.size = size


## One of every kind there is in the table, and nobody does anything by himself.
func _gather() -> void:
	var sim: Node = _server.sim
	for kind: String in C.MONSTERS:
		var others: Array = sim.actors.keys()
		sim._spawn_monster(200 + _foes.size(), kind, SEA + Vector3(0, 0, -1.2 * _foes.size()), Vector3.ZERO)
		_foes[kind] = sim.actors.keys().filter(func(id: int) -> bool: return id not in others)[0]
	sim.brains.clear()
	for id: int in sim.actors:
		sim.actors[id].order = "hold"
		sim.actors[id].wish = Vector3.ZERO
	_put(FOE, SEA + Vector3(-1, 0, -6), Vector3.ZERO)
	sim.add_hero(FRIEND, "wizard", "Ася")
	_put(FRIEND, AWAY, Vector3.ZERO)
	_hero().react = "off"
	_hero().asks = false
	_hero().max_hp = 9999
	_hero().hp = 9999
	sim.rope_hp = 99
	sim.guard_attacks = false
	t.check(await _until(func() -> bool: return _foes.values().all(func(id: int) -> bool: return _view.figures.has(id))), "everybody is there")


# --- every blow there is ---------------------------------------------------------------------------

## Begins this blow of the table. Returns what will come true, {} when this test knows no way to begin it.
func _begin(kind: String, move: String) -> Dictionary:
	var sim: Node = _server.sim
	var body: Node = sim.actors[_foes[kind]]
	sim.hazards.clear()
	body.windup_until = 0
	body.attack_ready_at = 0
	sim.brains[body.id] = preload("res://sim/brain.gd").new()
	match move:
		"attack":
			if sim.Threats.shoots(body):
				sim.Threats.start_aim(sim, body, _hero())
			else:
				sim.Threats.start_swing(sim, body, _hero())
		"wave":
			sim.Threats.start_wave(sim, body, body.forward(), _client.seat)
		"leap":
			sim.Leap._start(sim, body, sim.Leap._floor(_hero().position), _hero())
		"harpoon":
			sim.Harpoon._start(sim, body, _hero())
		_:
			sim.brains.erase(body.id)
			return {}
	sim.brains.erase(body.id)
	return sim.hazards[0] if not sim.hazards.is_empty() and sim.hazards[0]["kind"] != "sector" else sim.Threats.SWING


func _zone_of(owner: int) -> String:
	for id: String in _view.dangers.zones:
		if _view.dangers.zones[id]["owner"] == owner:
			return id
	return ""


## The foe and the hero in their places, seen there, and the blow begun and seen: [what will come true, the name of its zone].
func _raise(kind: String, move: String, from: Vector3, to: Vector3) -> Array:
	var foe: int = _foes[kind]
	await _calm()
	for other: int in _foes.values():
		_put(other, SEA + Vector3(0, 0, -1.4 * _foes.values().find(other)), Vector3.ZERO)
	_put(foe, from, to)
	_put(_client.seat, to, from)
	await _until(func() -> bool: return _still(foe) and _view.figures[_client.seat].position.distance_to(_hero().position) < 0.01)
	await _frames(2)
	var threat := _begin(kind, move)
	if threat.is_empty():
		return [{}, ""]
	await _until(func() -> bool: return _zone_of(foe) != "", 12)
	await _frames(1)
	return [threat, _zone_of(foe)]


## Nothing is on its way any more.
func _calm() -> void:
	var sim: Node = _server.sim
	sim.hazards.clear()
	for id: int in sim.actors:
		sim.actors[id].windup_until = 0
		sim.actors[id].hp = sim.actors[id].max_hp
	t.check(await _until(func() -> bool: return _view.dangers.zones.is_empty(), 20), "nothing is on its way: %s" % [_view.dangers.zones.keys()])


## By the table and not by a list of this test: a new foe or a new blow without a shape on the floor fails here in words.
func _table() -> void:
	var words := {}
	for kind: String in C.MONSTERS:
		for move: String in C.MONSTERS[kind]["moves"]:
			var row: Dictionary = C.MONSTERS[kind]["moves"][move]
			var word: String = row.get("warns", "swing")
			words[word] = true
			t.check(Dangers.LOOKS.has(word), "«%s», удар %s: в 2D нет показа замаха «%s», нужна строка в LOOKS (view2d/dangers2d.gd)" % [C.MONSTERS[kind]["name"], move, word])
			var made: Array = await _raise(kind, move, HERE, HERE + Vector3(1.4 if word in ["swing", "sector"] else minf(6.0, float(row["length"]) * 0.75) if word == "harpoon" else 6.0, 0, 0))
			t.check(not made[0].is_empty(), "«%s», удар %s: test_dangers2d.gd не знает, как его начать, см. _begin" % [C.MONSTERS[kind]["name"], move])
			var zone: Dictionary = _view.dangers.zones.get(made[1], {})
			t.check(zone.get("kind", "") == word and zone["owner"] == _foes[kind] and _view.dangers.zones.size() == 1, "%s, %s: one shape, and it is his: %s" % [kind, move, _view.dangers.zones.keys()])
			t.check(zone.get("mine", false) and _view.dangers.called.get(_foes[kind], [""])[0] == ("Цепь" if kind == "guard" and move == "harpoon" else Dangers.LOOKS[word][2]), "%s, %s: the hero stands in it" % [kind, move])
	words.merge({"beam": true, "cargo": true})
	t.check(words.size() == Dangers.LOOKS.size(), "nothing in LOOKS that nobody does: %s" % [Dangers.LOOKS.keys()])
	await _calm()
	t.groups_done += 1


## In every part of the map a blow is made in, in both ways of fighting.
func _where_it_strikes() -> void:
	var sim: Node = _server.sim
	var ring := func(degrees: float) -> Vector3: return Map.ring_point(degrees)
	var column: Vector3 = ring.call(135.0)
	for case: Array in [
			["guard", "attack", HERE, HERE + Vector3(1.4, 0, 0.3)], ["guard", "attack", Vector3(11.4, 0, 1), Vector3(12.8, 0, 1.4)], ["guard", "attack", Vector3(5.2, 0, -8.4), Vector3(6.4, 0, -8.4)],
			["guard", "leap", HERE, HERE + Vector3(6, 0, 1)], ["guard", "leap", Vector3(8, 0, 1), Vector3(12.6, 0, 1.8)], ["guard", "leap", ring.call(110.0), column + Vector3(-0.9, 0, 0.3)],
			["keeper", "attack", HERE, HERE + Vector3(2, 0, 1)], ["keeper", "attack", Vector3(14, 0, 0), Vector3(15.8, 0, 0.5)], ["keeper", "attack", ring.call(147.0), column],
			["keeper", "wave", HERE, HERE + Vector3(6, 0, 1)], ["keeper", "wave", Vector3(9, 0, 0), Vector3(13, 0, 0)], ["keeper", "wave", ring.call(118.0), column],
			["keeper", "harpoon", HERE, HERE + Vector3(6, 0, -1)], ["keeper", "harpoon", Vector3(19, 4, 0), Vector3(14, 0, 0)], ["keeper", "harpoon", ring.call(118.0), column + Vector3(0.4, 0, -0.6)],
			["lookout", "attack", HERE, HERE + Vector3(9, 0, 1)], ["lookout", "attack", Vector3(19, 4, 0), Vector3(8, 0, 1)], ["lookout", "attack", Vector3(8, 0, 1), Vector3(16, 0, 0)], ["lookout", "attack", ring.call(118.0), column + Vector3(0.6, 0, 0.6)]]:
		for combat: String in [Combat.NEW, Combat.OLD]:
			if combat == Combat.OLD and (case[1] in ["leap", "harpoon"] or case[0] != "lookout" and case[2] != HERE): # the arm and the wave are the same in both
				continue
			sim.combat = combat
			await _until(func() -> bool: return _view._aiming.new_way() == (combat == Combat.NEW))
			var made: Array = await _raise(case[0], case[1], _floor(case[2]), _floor(case[3]))
			_same("%s, %s from %s to %s, %s" % [case[0], case[1], case[2], case[3], combat], made[1], sim.actors[_foes[case[0]]], made[0])
	sim.combat = Combat.NEW
	await _until(func() -> bool: return _view._aiming.new_way())
	# Smaller and lying low: the arrow goes by over his head sooner.
	await _raise("lookout", "attack", _floor(Vector3(19, 4, 0)), _floor(Vector3(8, 0, 1)))
	_hero().prone = true
	await _until(func() -> bool: return _view._my_state()["prone"])
	await _frames(2)
	_same("an arrow at one who lies", _zone_of(_foes["lookout"]), sim.actors[_foes["lookout"]], sim.hazards[0])
	_hero().prone = false
	await _calm()
	# Nobody's: the light goes along the gallery, the crate comes down in the yard.
	_put(_client.seat, Map.ring_point(100.0), Map.GALLERY)
	sim.Threats.start_beam(sim, 0)
	await _until(func() -> bool: return _view.dangers.zones.size() == 1, 12)
	_same("the light", _view.dangers.zones.keys()[0], null, sim.hazards[0])
	await _calm()
	_put(_client.seat, HERE, Vector3.ZERO)
	t.check(sim.break_rope("test"), "the crate comes down")
	await _until(func() -> bool: return _view.dangers.zones.has("cargo"), 12)
	_same("the crate", "cargo", null, Zone.CARGO)
	t.check(await _until(func() -> bool: return _view.dangers.zones.is_empty(), 60), "and it lies there")
	t.groups_done += 1


func _floor(at: Vector3) -> Vector3:
	return Vector3(at.x, Map.height_at(at.x, at.z), at.z)


## All over it and to both sides of its edge, wherever a hero has room to stand: whoever the server would strike there stands in what is drawn, and nobody else does.
func _same(name: String, id: String, body: Node, threat: Dictionary) -> void:
	var zone: Dictionary = _view.dangers.zones.get(id, {})
	t.check(not zone.is_empty() and not zone["area"].is_empty(), name + ": it is drawn")
	if zone.is_empty() or zone["area"].is_empty():
		return
	var spots: Array = []
	for part: PackedVector2Array in zone["area"]:
		var box := Rect2(part[0], Vector2.ZERO)
		for i in part.size():
			box = box.expand(part[i])
			var next := part[(i + 1) % part.size()]
			var off := (next - part[i]).normalized().orthogonal() * HAIR
			for at: Vector2 in [(part[i] + next) / 2 + off, (part[i] + next) / 2 - off]:
				spots.append(at)
		box = box.grow(1.0)
		for x in ceili(box.size.x / GRID):
			for z in ceili(box.size.y / GRID):
				spots.append(box.position + Vector2(x, z) * GRID)
	var hero: Node = _hero()
	var was: Vector3 = hero.position
	var wrong: Array = []
	var struck := 0
	var spared := 0
	for spot: Vector2 in spots:
		if not Landing.room(_view.get_world_3d().direct_space_state, _floor(Vector3(spot.x, 0, spot.y)), hero.radius, [], C.LAYER_WORLD) or not Map.walkable(spot.x, spot.y) or _from_edge(zone["area"], spot) < HAIR * 0.8:
			continue
		hero.position = _floor(Vector3(spot.x, 0, spot.y))
		var hit: bool = hero in _server.sim.Threats.found(_server.sim, body, threat)
		struck += int(hit)
		spared += int(not hit)
		if not hit and threat["kind"] == "aim" and not threat.has("flies"):
			continue # in the old way an arrow strikes behind a column too, whomever the shooter sees: more is drawn there than is struck, never less
		if hit != _view.dangers.finds(id, hero.position):
			wrong.append([hero.position.snappedf(0.01), hit])
	hero.position = was
	t.check(struck > 10 and spared > 10 and wrong.is_empty(), "%s: struck in %d places, spared in %d, drawn otherwise in %d: %s" % [name, struck, spared, wrong.size(), wrong.slice(0, 6)])


func _from_edge(area: Array, at: Vector2) -> float:
	var out := INF
	for part: PackedVector2Array in area:
		for i in part.size():
			out = minf(out, Geometry2D.get_closest_point_to_segment(at, part[i], part[(i + 1) % part.size()]).distance_to(at))
	return out


# --- when ------------------------------------------------------------------------------------------

## It only grows, is full as the strip of the block is, on a slow line too, and is gone with the blow.
func _fills() -> void:
	var sim: Node = _server.sim
	sim.guard_attacks = true
	for case: Array in [["guard", "attack"], ["guard", "leap"], ["keeper", "attack"], ["keeper", "wave"], ["keeper", "harpoon"], ["lookout", "attack"]]:
		var name := "%s, %s" % case
		var made: Array = await _raise(case[0], case[1], HERE, HERE + Vector3(1.4 if case[1] == "attack" and case[0] != "lookout" else 6.0, 0, 0))
		var zone: Dictionary = _view.dangers.zones[made[1]]
		var until: float = zone["until"]
		var shares: Array = [zone["share"]]
		var gone: float = zone["share"]
		_told.clear()
		var chain: Array = []
		var dashed: bool = zone["locked"]
		for i in 120:
			await _frames(1)
			zone = _view.dangers.zones.get(made[1], {})
			if chain.is_empty():
				chain = _view.flights.flying.filter(func(one: Dictionary) -> bool: return one["shape"] == "chain").duplicate(true)
			if zone.is_empty():
				break
			var bar: Node = _view._hud.block_bar
			gone = maxf(gone, clampf((_view._blow_tick() - zone["begun"]) / (until - zone["begun"]), 0.0, 1.0)) # under a load the clock of the screen steps back now and then
			t.check(zone["share"] >= shares[-1] and (not bar.visible or absf(bar.left * C.TPS - (until - _view._blow_tick())) < 0.01) and is_equal_approx(zone["share"], gone), "%s: it grows with the strip of the block: %.2f after %.2f, %.2f s left" % [name, zone["share"], shares[-1], bar.left])
			shares.append(zone["share"])
			dashed = dashed or zone["locked"]
		t.check(shares[0] < 0.4 and shares[-1] > 0.93 and shares.size() > 10 and dashed, "%s: from %.2f to %.2f in %d frames" % [name, shares[0], shares[-1], shares.size()])
		t.check(zone.is_empty() and _hero().hp < _hero().max_hp, name + ": it has struck and is gone")
		if case[1] == "harpoon":
			await _until(func() -> bool:
				chain = _view.flights.flying.duplicate(true) if chain.is_empty() else chain
				return not chain.is_empty(), 10)
			var flown: Array = _told.filter(func(event: Dictionary) -> bool: return event["kind"] == "harpoon")
			t.check(chain.size() == 1 and chain[0]["end"] == "body" and flown.size() == 1 and chain[0]["to"] == flown[0]["data"]["to"], "the chain is seen from the keeper to the hero: %s" % [chain])
		await _until(func() -> bool: return sim.actors[_foes[case[0]]].windup_until == 0, 30)
	# A line of 200 ms there and back: full that much sooner, as the press has to be.
	await _raise("guard", "attack", HERE, HERE + Vector3(1.4, 0, 0))
	for person: Dictionary in _client.snap["roster"]:
		person["ping"] = 200
	var one: Dictionary = _view.dangers.zones.values()[0]
	var ahead := Hand.lead(Hand.lag(200))
	_view._snap_age = (one["until"] - _client.snap["tick"] - ahead - 0.8) / C.TPS
	_view.dangers._process(0.0)
	t.check(_view.dangers.zones.values()[0]["share"] < 1.0, "a slow line: not full yet: %.2f" % _view.dangers.zones.values()[0]["share"])
	_view._snap_age += 1.0 / C.TPS
	_view.dangers._process(0.0)
	t.check(ahead > 2.0 and _view.dangers.zones.values()[0]["share"] == 1.0, "but it is %.1f ticks before the blow" % ahead)
	sim.guard_attacks = false
	await _calm()
	t.groups_done += 1


## Whoever is stunned, thrown down or slain strikes no more, and what he has drawn is gone with the next word of the server. Nothing piles up.
func _broken_off() -> void:
	var sim: Node = _server.sim
	var ground: Node = _view.world2d.ground
	var before := [ground.get_child_count(), _view.dangers.get_child_count(), _view.world2d.bodies.get_child_count(), _view.get_child_count()]
	var ways := 0
	for case: Array in [["guard", "attack"], ["guard", "leap"], ["keeper", "attack"], ["keeper", "wave"], ["keeper", "harpoon"], ["lookout", "attack"]]:
		var made: Array = await _raise(case[0], case[1], HERE, HERE + Vector3(2, 0, 0))
		var foe: Node = sim.actors[_foes[case[0]]]
		t.check(made[1] != "", "%s, %s: begun" % case)
		match ways % 3:
			0: # senseless
				sim.interrupt(foe)
			1:
				sim.Ailments.afflict(sim, foe, "stunned", _client.seat, 30)
			2: # the master has sent him off
				preload("res://sim/brain.gd").new().send_off(sim, foe, SEA, 30)
		ways += 1
		t.check(await _until(func() -> bool: return _view.dangers.zones.is_empty() and _view.dangers.called.is_empty(), 8), "%s, %s: broken off, it is gone at once" % case)
		foe.ailments.clear()
	t.check(before == [ground.get_child_count(), _view.dangers.get_child_count(), _view.world2d.bodies.get_child_count(), _view.get_child_count()], "and nothing is left of them: %s" % [before])
	# All at once: each keeps a shape of its own.
	_put(_foes["guard"], HERE + Vector3(-1.3, 0, 0), HERE)
	_put(_foes["keeper"], HERE + Vector3(4, 0, 0), HERE)
	_put(_foes["lookout"], HERE + Vector3(0, 0, -9), HERE)
	_put(_client.seat, HERE, HERE + Vector3(4, 0, 0))
	await _frames(4)
	var row := {}
	for case: Array in [["guard", "attack"], ["keeper", "harpoon"], ["lookout", "attack"]]:
		var others: Array = sim.hazards.duplicate()
		_begin(case[0], case[1])
		sim.hazards.append_array(others)
		row[case[0]] = true
	t.check(await _until(func() -> bool: return _view.dangers.zones.size() == 3, 12) and _view.dangers.zones.values().all(func(zone: Dictionary) -> bool: return zone["mine"]), "three at once: %s" % [_view.dangers.zones.keys()])
	await _calm()
	t.groups_done += 1


## Whoever is pushed while he aims shoots from where he stands now, and the strip begins there: № 60 of the journal. The same of the anchor.
func _shoved() -> void:
	var sim: Node = _server.sim
	for combat: String in [Combat.NEW, Combat.OLD]:
		sim.combat = combat
		await _until(func() -> bool: return _view._aiming.new_way() == (combat == Combat.NEW))
		for case: Array in [["lookout", 9.0], ["keeper", 2.0]]:
			for late: bool in [false, true]:
				var made: Array = await _raise(case[0], "attack", HERE, HERE + Vector3(case[1], 0, 0))
				var foe: Node = sim.actors[_foes[case[0]]]
				if late:
					await _until(func() -> bool: return _view.dangers.zones[made[1]]["locked"], 60)
				sim._push(foe, Vector3(0, 0, -2.0))
				await _frames(4)
				var zone: Dictionary = _view.dangers.zones.get(made[1], {})
				t.check(foe.position.distance_to(HERE + Vector3(0, 0, -2)) < 0.3 and not zone.is_empty() and zone["zone"]["from"].distance_to(foe.position) < 0.01, "%s, %s, late: %s: shoved to %s, it begins at %s" % [case[0], combat, late, foe.position, zone.get("zone", {}).get("from")])
				_same("%s, shoved, %s, late: %s" % [case[0], combat, late], made[1], foe, made[0] if made[0]["kind"] == "swing" else sim.hazards[0])
	sim.combat = Combat.NEW
	await _calm()
	t.groups_done += 1


## A blow of the arm is for one: whoever else stands there sees it pale, and whose it is.
func _for_another() -> void:
	var sim: Node = _server.sim
	await _raise("guard", "attack", HERE, HERE + Vector3(1.4, 0, 0))
	t.check(not _view.dangers.zones.values()[0]["elsewhere"], "for the player")
	await _calm()
	_put(FRIEND, HERE + Vector3(1.0, 0, 1.0), HERE)
	var guard: Node = sim.actors[_foes["guard"]]
	guard.attack_ready_at = 0
	sim.Threats.start_swing(sim, guard, sim.actors[FRIEND])
	await _until(func() -> bool: return not _view.dangers.zones.is_empty(), 12)
	var zone: Dictionary = _view.dangers.zones.values()[0]
	t.check(zone["elsewhere"] and zone["for"] == FRIEND and not zone["mine"] and _view.dangers.finds("swing %d" % guard.id, _hero().position) and _hero() not in sim.Threats.found(sim, guard, sim.Threats.SWING) and _view.dangers.called.is_empty(), "for the friend beside: %s" % zone["for"])
	# In the master's window, who has no hero, it is there too, and threatens nobody.
	_view.master = true
	_view.dangers._process(0.0)
	var watched: Dictionary = _view.dangers.zones.get("swing %d" % guard.id, {})
	t.check(not watched.is_empty() and not watched["mine"] and not watched["area"].is_empty() and _view.dangers.called.is_empty(), "the master sees it: %s" % [_view.dangers.zones.keys()])
	_view.master = false
	await _calm()
	_put(FRIEND, AWAY, Vector3.ZERO)
	t.groups_done += 1


## From past the edge of the window: an arrow there says what comes and from whom, in the colour of the strip.
func _past_the_edge() -> void:
	var sim: Node = _server.sim
	for case: Array in [["lookout", "attack", 17.5, "Стрела"], ["lookout", "attack", -16.0, "Стрела"]]:
		var to := HERE if case[2] > 0 else HERE + Vector3(17, 0, 0)
		await _raise(case[0], case[1], to + Vector3(case[2], 0, 0), to)
		await _on_floor(to + Vector3(-signf(case[2]) * 2.0, 0, 0))
		_begin(case[0], case[1])
		var id: int = _foes[case[0]]
		t.check(await _until(func() -> bool: return _view.dangers.called.has(id) and (_view.far.marks.has(id) or _view.far.threats.has(id)), 20), "%.1f m aside: there is an arrow at the edge" % case[2])
		t.check(_view.dangers.called.get(id, [""])[0] == case[3] and not t.root.get_visible_rect().has_point(_view.to_screen(_view.figures[id].position)), "and it says: %s" % [_view.dangers.called])
		if _view.far.marks.has(id): # the hero does not see him any more: the arrow stays as long as the danger does, only he cannot be pointed at
			sim.Ailments.afflict(sim, sim.actors[id], "invisible", 0, 60)
			await _frames(6)
			t.check(_view.far.marks.has(id) or _view.far.threats.has(id) or not _view.dangers.called.has(id), "unseen: %s, %s" % [_view.far.marks.keys(), _view.far.threats.keys()])
			sim.actors[id].ailments.clear()
	await _calm()
	await _frames(4)
	t.check(_view.far.threats.is_empty() and _view.dangers.called.is_empty(), "and it is gone with the danger")
	t.groups_done += 1


## What heroes have spread has its edge, does not fill and calls nobody; every kind of it the server tells of.
func _spread() -> void:
	var sim: Node = _server.sim
	_put(_client.seat, HERE, Vector3.ZERO)
	var caster: Node = _hero()
	var at := HERE + Vector3(5, 0, 0)
	var seen := {}
	for case: Array in [["ice", {"from": at, "dir": Vector3(1, 0, 0), "length": 6.0}], ["entangle", {"at": at, "dir": Vector3(1, 0, 0)}], ["spikes", {"at": at}], ["darkness", {"at": at}], ["storm", {"at": at}]]:
		caster.conc = {"kind": case[0], "until": sim.tick + 900, "targets": [], "zone": case[1]}
		await _until(func() -> bool: return not _view.dangers.zones.is_empty(), 12)
		var zone: Dictionary = _view.dangers.zones.values()[0] if not _view.dangers.zones.is_empty() else {}
		t.check(not zone.is_empty() and Dangers.SPREAD.has(zone["kind"]) and zone["share"] == 0.0 and _view.dangers.called.is_empty() and _view.dangers.finds(_view.dangers.zones.keys()[0], at + Vector3(0.5, 0, 0)) and not _view.dangers.finds(_view.dangers.zones.keys()[0], at + Vector3(0, 0, 30)), "%s: its edge lies there: %s" % [case[0], zone.get("kind")])
		seen[zone.get("kind")] = true
		caster.conc = {}
		await _until(func() -> bool: return _view.dangers.zones.is_empty(), 12)
	for kind: String in Dangers.SPREAD:
		t.check(seen.has(kind) != Grimoire.ALL.has(kind), "%s: either here or among the spells of test_effects2d.gd" % kind)
	t.groups_done += 1


# --- names -----------------------------------------------------------------------------------------

## The name and the bar of whoever stands below another go pale, and do not flicker on the very edge.
func _names_apart() -> void:
	var guard: int = _foes["guard"]
	for case: Array in [[FRIEND, guard], [guard, FRIEND]]:
		_put(case[1], LANE, LANE + Vector3(3, 0, 0))
		_put(case[0], LANE + Vector3(0, 0, 3.4 + Token.chest() / Flat.METRE), LANE) # a picture is taller than a disc
		await _until(func() -> bool: return _still(case[0]) and _still(case[1]))
		var below: Node3D = _view.figures[case[0]]
		var above: Node3D = _view.figures[case[1]]
		t.check(await _until(func() -> bool: return below.plate.modulate.a == 1.0 and above.plate.modulate.a == 1.0 and below.token._health.modulate.a == 1.0, 40), "%s: apart, both names are whole" % below.kind)
		_put(case[0], LANE + Vector3(0, 0, 1.4), LANE)
		await _until(func() -> bool: return _still(case[0]))
		var steps: Array = []
		for i in 20:
			await _frames(1)
			steps.append(below.plate.modulate.a)
		t.check(is_equal_approx(steps[-1], Nameplate.BEHIND) and is_equal_approx(below.token._health.modulate.a, Nameplate.BEHIND) and above.plate.modulate.a == 1.0, "%s: over the other body it is pale: %.2f, the other %.2f" % [below.kind, steps[-1], above.plate.modulate.a])
		t.check(steps.all(func(seen: float) -> bool: return seen <= steps[0]), "and it goes there without a turn: %s" % [steps])
		# Down pixel by pixel until it is just off, then to and fro.
		var down := 0
		while below.plate._over and down < 40:
			down += 1
			below.token.position.y += 1
			below.plate._process(0.0)
		t.check(down > 0 and down < 40, "%s: it is off the body %d pixels below" % [below.kind, down])
		var turns := 0
		for i in 12:
			below.token.position.y += -1 if i % 2 == 0 else 1
			var last: bool = below.plate._over
			below.plate._process(0.0)
			turns += int(below.plate._over != last)
		t.check(turns == 0, "%s: a pixel to and fro on the very edge does not turn it on and off: %d turns" % [below.kind, turns])
		_put(case[0], SEA, HERE)
		await _until(func() -> bool: return _still(case[0]))
	t.groups_done += 1


## The arrow beside a raised arm points where the mouse has to go for the block to meet the side the blow comes from, whichever way the two stand.
func _sides() -> void:
	for turn: float in [0.0, 1.2, PI, -2.0]:
		await _raise("guard", "attack", HERE, HERE + Vector3(0, 0, 1.8).rotated(Vector3.UP, turn))
		for side: String in Hand.SIDES:
			_server.sim.actors[_foes["guard"]].stroke = side
			t.check(await _until(func() -> bool: return _view.stances.arrows.any(func(arrow: Array) -> bool: return arrow[0] == _foes["guard"] and arrow[2] == side), 30), "%s, %.1f: an arrow" % [side, turn])
			var way: Vector2 = _view.stances.way(side, _view.figures[_foes["guard"]].data["yaw"])
			_view._yaw = _server.sim.actors[_foes["guard"]].yaw + PI # he looks at it
			t.check(Hand.side(_view.pointer.sweep(way * 60.0) * rad_to_deg(1.0)) == side, "%s, %.1f: the mouse goes there" % [side, turn])
			_server.sim.actors[_foes["guard"]].windup_until = _server.sim.tick + 60
	var stances: Node2D = _view.stances
	t.check(stances.stance != "", "and his own stance is lit")
	t.check((stances.get_global_transform() * stances.feet()).distance_to(_view.world2d.to_screen(_hero().position)) < 40.0, "under his feet: %s" % [stances.get_global_transform() * stances.feet()])
	await _calm()
	t.check(await _until(func() -> bool: return _view.stances.arrows.is_empty(), 20), "and no arm is raised")
	t.groups_done += 1
