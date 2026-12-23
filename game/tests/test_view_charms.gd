extends "res://tests/test_view_grimoire.gd"
## The hint and the server, spell by spell: whoever the held key shows is whoever the spell
## reaches, and what is refused was refused before the key was let go.

const Actor := preload("res://sim/actor.gd")

const ROUNDS := 5
const SPOTS := {FOE: [Vector3(-3.0, 0, 5.4), Vector3(1.0, 0, 4.0), Vector3(3.5, 0, 6.0), Vector3(7.0, 0, 5.0), Vector3(-3.1, 0, 4.6)], OTHER: [Vector3(0.0, 0, 6.2), Vector3(2.4, 0, 5.2), Vector3(5.0, 0, 3.0), Vector3(-1.4, 0, 3.0), Vector3(2.0, 0, 6.0)],
	FRIEND: [Vector3(-5.2, 0, 6.6), Vector3(-2.0, 0, 6.4), Vector3(2.0, 0, 6.8), Vector3(-5.0, 0, 4.2), Vector3(-1.0, 0, 5.4)], ROGUE: [Vector3(-1.6, 0, 5.0), Vector3(-5.6, 0, 4.4), Vector3(-3.0, 0, 3.4), Vector3(4.4, 0, 6.6), Vector3(-4.2, 0, 6.8)]}
const HERO_AT := Vector3(-4.5, 0, 5.5)


func _drawn() -> void:
	pass # in test_view_grimoire.gd


## The wizard's list is here, what others have besides it in test_view_charms_more.gd: they run side by side.
func _parts(port: int) -> void:
	await _tried(port, ["wizard"], {})


func _tried(port: int, kinds: Array, done: Dictionary) -> void:
	for kind: String in kinds:
		var ids := G.list_of(kind).filter(func(id: String) -> bool: return not done.has(id) and G.ALL[id]["shape"] != "auto")
		for id: String in ids:
			done[id] = true
		await _join(kind, "herocode", port)
		await _every(kind, ids)
		await _leave()
		_server.sim.remove_hero(FRIEND)
		_server.sim.remove_hero(ROGUE)
	t.groups_done += 1


func _every(kind: String, ids: Array) -> void:
	var sim: Node = _server.sim
	var hero := _scene(kind)
	var tome := _tome()
	if not sim.actors.has(OTHER):
		sim.game_master("spawn", {"what": "lookout", "place": 0})
	var other := OTHER
	sim.brains.clear()
	sim.add_hero(FRIEND, "fighter")
	sim.add_hero(ROGUE, "rogue")
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var heard: Array = []
	_client.event_received.connect(func(event: Dictionary) -> void: heard.append(event))
	var agreed := 0
	var refused := 0
	var reached := 0
	var late := 0
	for id: String in ids:
		var spell: Dictionary = G.ALL[id]
		for number in ROUNDS:
			for charm: Dictionary in sim.charms.duplicate():
				Rules._end(sim, charm, "gone")
			sim.hazards.clear()
			for actor: Node in sim.actors.values():
				actor.ailments.clear()
				actor.prone = false
				actor.wish = Vector3.ZERO
				actor.dying = false
				actor.stable = false
				actor.dead = false
				actor.prayed = false
				actor.large_until = 0
				actor.max_hp = 900
				actor.hp = 900 if actor.is_foe() or number % 2 == 0 and spell.has("heal") else 300 + dice.randi() % 400
			hero.conc = {}
			_give(hero, id)
			if number == 3 and spell["circle"] > 0: # only the highest slot is left, or none
				hero.slots.assign([0, 0, dice.randi() % 2])
			for who: int in SPOTS:
				_put(other if who == OTHER else who, SPOTS[who][number], HERO_AT)
			_put(hero.id, HERO_AT, Vector3(5, 0, 5))
			if number == 1 and spell.get("dying", false):
				_put(FRIEND, HERO_AT + Vector3(1.2, 0, 0), HERO_AT)
				sim.actors[FRIEND].hp = 0
				sim.actors[FRIEND].dying = true
				sim.actors[FRIEND].next_death_save = sim.tick + 99999
			if number == 1 and id == "lesser_restoration":
				_put(FRIEND, HERO_AT + Vector3(1.2, 0, 0), HERO_AT)
				sim.game_master("afflict", {"id": FRIEND, "kind": "poisoned", "seconds": 60})
			await _frames(2)
			var ready := await _until(func() -> bool: return tome.at_key(_view.hero(), GrimoireView.FIRST) == id and sim.actors.values().all(func(actor: Node) -> bool: return _view.figures.has(actor.id) and _view.figures[actor.id].position.distance_to(actor.position) < 0.005 and _view.figures[actor.id].data["hp"] == actor.hp and _view.figures[actor.id].data["ailments"].size() == actor.ailments.size() and _view.figures[actor.id].data.get("large", 0) == actor.large_until) and _view.hero()["slots"] == Array(hero.slots) and _view.client.snap["charms"].is_empty(), 90)
			if not ready:
				late += 1
			var aim: Dictionary = NOBODY.duplicate()
			aim["aim"] = Vector3(dice.randf_range(-6, 6), dice.randf_range(0.5, 2.0) if number == 3 else 0.05, dice.randf_range(1, 8))
			match number:
				0, 1, 4:
					aim["target"] = FOE if number != 4 else other
				2:
					aim["aim"] = Vector3(40, 0.05, 5) if spell.has("range") else aim["aim"]
			if spell["shape"] in ["ally", "allies", "any"] and number != 4:
				aim["target"] = 0
				aim["ally"] = [FRIEND, FRIEND, 0, ROGUE][number]
			var yaw := -PI / 2 + dice.randf_range(-0.7, 0.7)
			var alt := number == 4
			var shown: Dictionary = _view._place(GrimoireView.FIRST, alt, aim, yaw)
			heard.clear()
			var why: String = sim.command(hero.id, "spell", {"id": id, "alt": alt, "target": int(shown["target"]), "aim": shown["aim"], "yaw": yaw, "pick": ""}) if shown["reason"] == "" or number % 2 == 0 else str(shown["reason"])
			var struck: Array = []
			if why == "":
				await _until(func() -> bool: return heard.any(func(event: Dictionary) -> bool: return event["kind"] == "grimoire"), 60)
				struck = _reached(sim, hero, id, heard)
			var told: Array = shown["ids"].duplicate()
			told.sort()
			struck.sort()
			if (why == "") == (shown["reason"] == "") and (why != "" or spell["shape"] in ["self", "servant"] and id == "spiritual_weapon" or struck == told):
				agreed += 1
			else:
				print("  hint and server differ: %s %d: '%s' %s / '%s' %s" % [id, number, str(shown["reason"]).replace("\n", " · "), told, why, struck])
			refused += int(why != "")
			reached += struck.size()
	t.check(late == 0, "%s: the screen kept up every time (%d late)" % [kind, late])
	t.check(agreed == ids.size() * ROUNDS, "%s: the spell does what was shown: %d of %d" % [kind, agreed, ids.size() * ROUNDS])
	print("  %s: %d spells, %d reached, %d refused" % [kind, ids.size(), reached, refused])


## Whom the server has reached: those named in the event, or whoever stands in what now lies there.
func _reached(sim: Node, hero: Node, id: String, heard: Array) -> Array:
	var spell: Dictionary = G.ALL[id]
	var out := {}
	if spell["shape"] in ["zone", "servant", "aura"]:
		var charm := {} # as it was laid: a caster caught in his own sleet may lose it at once
		for event: Dictionary in heard:
			if event["kind"] == "grimoire":
				charm = {"id": id, "at": event["data"]["at"], "dir": event["data"]["dir"], "radius": G.radius(id, event["data"]["circle"])}
		var wide: bool = spell["shape"] in ["servant", "aura"] or spell.has("wall")
		for actor: Node in sim.actors.values():
			if actor.hp > 0 and (actor.is_foe() or not spell.get("foes", false)) and not (id == "gust_of_wind" and actor == hero) and Rules.covers(charm, actor.position, actor.radius if wide else 0.0):
				out[actor.id] = true
		return out.keys()
	for event: Dictionary in heard:
		if event["kind"] == "grimoire":
			for who: int in event["data"]["targets"]:
				out[who] = true
			for row: Dictionary in event["data"]["rows"]:
				out[row["actor"]] = true
		elif id == "ice_knife" and event["kind"] == "grim_touch":
			out[event["data"]["target"]] = true
	return [] if spell["shape"] == "self" else out.keys()
