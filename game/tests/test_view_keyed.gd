extends "res://tests/test_view_flight.gd"
## The shots of the other keys in the new way in a real window: the key held down shows where it will fly
## and what will come of it, let go it is loosed, and the server makes of it what the screen has promised.

const Kin := preload("res://core/kin.gd")
const KinView := preload("res://view/kin_view.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Ailments := preload("res://sim/ailments.gd")

## class -> [the shot, the line of a tiefling, words only it says]
const TURNS := {
	"barbarian": [["hatchet", "", "Метнуть топорик\n"], ["fire_bolt", "infernal", "Огненный снаряд\n"]],
	"warlock": [["scorching_ray", "", "Палящие лучи\n"]],
	"sorcerer": [["chromatic_orb", "", "Цветная сфера\n"]],
	"wizard": [["ice_knife", "", "Осколки заденут"]],
	"druid": [["produce_flame", "", "Сотворение пламени"]],
}


func run(tree: SceneTree) -> void:
	t = tree
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := 24000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "the server starts")
	for kind: String in TURNS.keys() + ["ranger"]:
		await _join(kind, "herocode", port)
		var sim: Node = _server.sim
		var hero: Node = sim.actors[_client.seat]
		if sim.phase == "lobby":
			sim.game_master("combat", {"value": Combat.NEW})
			sim.game_master("start", {"scene": "yard"})
			sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
		sim.minds.clear()
		var guard: Node = sim.actors[GUARD]
		guard.max_hp = 9999
		guard.hp = 9999
		sim.rope_hp = 99
		_view._first = true
		await _stand(OTHER, Vector3(-8, 0, 11))
		await _stand(hero.id, Vector3(WEST, 0, LANE))
		await _stand(GUARD, Vector3(WEST + 7.0, 0, LANE))
		await _until(func() -> bool: return _view.figures[GUARD].position.distance_to(guard.position) < 0.01, 90)
		if kind == "ranger":
			await _windy(hero)
		else:
			for turn: Array in TURNS[kind]:
				await _held_key(hero, turn[0], turn[1], turn[2])
		if kind == "barbarian":
			await _charmed(hero)
			await _old_key(hero)
		await _leave()
		_server._seats.clear()
		sim.remove_hero(hero.id)
	_server.queue_free()
	_main.free()
	await _frames(5)
	t.groups_done += 1


## Everything the shot needs, once more.
func _again(hero: Node, id: String) -> void:
	var sim: Node = _server.sim
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.slot_lock_until = 0
	hero.slots.assign([3, 3, 3])
	hero.hatchets = 9
	hero.daggers = 9
	hero.beams = {}
	hero.element = "fire"
	hero.vex_until = 0
	hero.hidden = 0
	sim.actors[GUARD].ailments.clear()
	if id == "produce_flame" and Grimoire.mine(sim, hero.id, id).is_empty():
		Grimoire._hold(sim, hero, id, 0, [hero.id])


## Lets the key go at once and returns [the answer of the server, the blow it tells of, the message].
func _release(hero: Node) -> Array:
	var sim: Node = _server.sim
	_client._last_message = {}
	_view._controls.let_go(_view._controls.held)
	_view._controls.held_for = 1.0
	_view._controls.act_held(0.0)
	if _client._last_message.is_empty():
		return ["", {}, {}]
	var sent: Dictionary = _client._last_message["data"]
	_again(hero, str(sent.get("id", ""))) # the same press comes by the wire as well, later
	sim.events.clear()
	var why: String = sim.command(hero.id, _client._last_message["kind"], sent)
	var told: Array = sim.events.filter(func(event: Dictionary) -> bool: return event["kind"] == "attack")
	return [why, told[0]["data"] if not told.is_empty() else {}, sent]


func _held_key(hero: Node, id: String, line: String, words: String) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	if line != "":
		hero.kin = "tiefling"
		hero.line = line
	if hero.kind in ["wizard", "druid"]:
		hero.studied.assign([id])
	_again(hero, id)
	t.check(await _until(func() -> bool: return _client.snap.get("shots", {}).has(id), 90), "%s: the server tells of it: %s" % [id, _client.snap.get("shots", {}).keys()])
	var number: int = KinView.GIFT if Kin.GIFTS.has(id) else _view._tome.number_of(id) if Grimoire.G.ALL.has(id) else int(_view.Abilities.ALL[id]["key"])
	for off: Vector2 in [Vector2(0.3, 0), Vector2(-0.95, 0), Vector2(0, 3.0), Vector2(0.1, 0)]:
		var name := "%s, %s aside" % [id, off]
		await _frames(6) # the press that has come by the wire
		_again(hero, id)
		await _until(func() -> bool: return _view._my_state()["attack_ready"] == 0 and _view._my_state().get("pact", {}).get("beams", 0) == 0 and _client.snap["shots"].has(id), 60)
		await _cover(hero, guard.position + Vector3(0, 1.0 + off.y + Flight.drop(7.0, 6.0 if id in ["hatchet", "dagger"] else INF), off.x))
		if off.x == 0.1: # somebody at hand
			await _stand(OTHER, hero.position + Vector3(0.4, 0, 1.2))
			await _until(func() -> bool: return _client.snap["shots"].get(id, {}).get("shakes", false), 60)
		_view._controls.hold(number, false)
		await _frames(2)
		var shown: Dictionary = _view._shown.duplicate(true)
		t.check(shown.has("shot") and _view._controls.held == number, "%s: the key held down shows a shot: %s" % [name, shown])
		if not shown.has("shot"):
			_view._controls.drop_held()
			continue
		var shot: Dictionary = shown["shot"]
		var said := "%s\n%s" % [shown["reason"], shown["note"]]
		t.check(_view.shot_now() == _view._shown["shot"] and _view._hud.shot_zone.visible and not _view._hud.zone.visible, "%s: and it is that shot that is drawn" % name)
		var under := _under()
		var purse := [hero.slots.duplicate(), hero.hatchets, hero.daggers]
		var out := _release(hero)
		if off.y > 1.0:
			var costs: bool = id not in ["hatchet", "dagger", "fire_bolt"]
			t.check(shot["by"] == null and out[1].is_empty() and ("Наведите на врага" in shown["reason"] and out[2].is_empty() and purse == [hero.slots, hero.hatchets, hero.daggers] if costs else shown["reason"] == "" and out[0] == ""), "%s: at nobody: %s, %s" % [name, said, out])
			continue
		t.check(shown["reason"] == "" and out[0] == "" and out[2]["moment"] == shot["tick"] and out[2]["aim"] == shot["point"], "%s: loosed at what was looked at: %s, %s" % [name, said, out])
		if shot["by"] != null:
			t.check(out[1].get("clean", "?") == shot["clean"] and absf(out[1]["gap"] - shot["gap"] * 100.0) <= 3.0 and int(out[1]["adv"]) - int(out[1]["dis"]) == shot["tilt"], "%s: '%s', %.2f on the screen, on the server %s" % [name, shot["clean"], shot["gap"], out[1]])
			t.check(under == shot["clean"] and ("выстрел: " in said if shot["clean"] != "" else "мимо" in said), "%s: the words and the mark agree: '%s', %s" % [name, under, said])
		t.check(words in said or shown["shot"]["clean"] == "" or Grimoire.G.ALL.has(id) and id != "ice_knife", "%s: its name: %s" % [name, said])
		t.check(shot["shakes"] == (off.x == 0.1) and ("рука дрожит" in said) == shot["shakes"], "%s: whether the hand trembles: %s" % [name, said])
		if id == "chromatic_orb" and shot["clean"] != "":
			t.check("\n\n" not in said.trim_prefix("\n"), "%s: no empty lines: %s" % [name, said])
	await _stand(OTHER, Vector3(-8, 0, 11))
	t.groups_done += 1


## A wall of wind before the arrow: told before the shot, and so it is.
func _windy(hero: Node) -> void:
	var sim: Node = _server.sim
	var guard: Node = sim.actors[GUARD]
	hero.weapon = "bow"
	hero.arrows = 99
	await _until(func() -> bool: return not _client.snap.get("shot", {}).is_empty(), 60)
	for wind: bool in [false, true]:
		if wind:
			Grimoire._hold(sim, hero, "wind_wall", 3, [], {"at": Vector3(WEST + 3.0, 0, LANE), "dir": Vector3(0, 0, 1)})
			await _until(func() -> bool: return not _view._tome.charms().is_empty(), 60)
		await _cover(hero, guard.position + Vector3(0, 1.0, 0))
		var shot: Dictionary = _view._aim["shot"]
		var words: String = _view._about_blow(_client.snap["tick"])
		var told := _strike_now(hero)
		t.check(shot["wind"] == wind and (shot["clean"] == "") == wind and told.is_empty() == wind, "wind %s: %s, on the server %s" % [wind, shot, told])
		t.check(words.contains("Стена ветров снесёт стрелу") == wind, "and the words: %s" % words)
		t.check(not wind or absf(shot["to"].x - WEST - 3.0) < 0.05 and _view._hud._crosshair.modulate == Color.WHITE, "the mark ends in it, the crosshair is not lit: %s" % shot["to"])
	_view._on_event({"kind": "grim_guard", "tick": sim.tick, "data": {"spell": "wind_wall", "actor": 0, "source": hero.id, "at": guard.position}})
	t.check("Стена ветров сдувает стрелу" in "\n".join(_view._hud._lines), "in the journal without a name")
	sim.charms.clear()
	t.groups_done += 1


## Whom the hero is charmed by the shot goes past, and the screen says so.
func _charmed(hero: Node) -> void:
	var sim: Node = _server.sim
	for charmed: bool in [false, true]:
		await _frames(6)
		_again(hero, "hatchet")
		if charmed:
			Ailments.afflict(sim, hero, "charmed", GUARD, 0)
		await _until(func() -> bool: return _client.snap.get("shots", {}).get("hatchet", {}).get("past", []) == ([GUARD] if charmed else []) and _view._my_state()["attack_ready"] == 0, 60)
		await _cover(hero, sim.actors[GUARD].position + Vector3(0, 1.1, 0))
		_view._controls.hold(4, false)
		await _frames(2)
		var shot: Dictionary = _view._shown["shot"].duplicate()
		var out := _release(hero)
		t.check((shot["by"] == null) == charmed and out[1].is_empty() == charmed, "charmed %s: %s, on the server %s" % [charmed, shot, out])
	Ailments.cure(sim, hero, "charmed")
	t.groups_done += 1


## The old way: the key acts at once, with whoever is under the crosshair, and says nothing more.
func _old_key(hero: Node) -> void:
	var sim: Node = _server.sim
	sim.combat = Combat.OLD
	_again(hero, "hatchet")
	await _until(func() -> bool: return _client.snap["combat"] == Combat.OLD, 60)
	await _cover(hero, sim.actors[GUARD].position + Vector3(0, 1.0, 0))
	_view._controls.ability(4, false)
	var sent: Dictionary = _client._last_message["data"]
	t.check(_view._controls.held == 0 and sent.keys() == ["n", "alt", "target", "aim"] and sent["target"] == GUARD and _client.snap.get("shots", {}).is_empty(), "sent: %s" % sent)
	sim.combat = Combat.NEW
	await _until(func() -> bool: return _client.snap["combat"] == Combat.NEW, 60)
	t.groups_done += 1
