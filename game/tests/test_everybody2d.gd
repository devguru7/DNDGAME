extends "res://tests/test_actor2d.gd"
## Every hero, foe, companion and beast of the tables in core/ in the flat picture, all at once in the real yard: they come with the
## snapshots of the server, go, are hurt, fall, rise and leave; whatever happens to them in a fight is shown through the game's own
## window; and every method of a figure is called. A new one in a table, a new method or a new event is here by itself.

const Landing := preload("res://core/landing.gd")
const Pets := preload("res://core/pets.gd")
const Yard := preload("res://sim/match.gd")

const HEROES := 20 # numbers of the bodies, away from those the game gives
const FOES := 300
const PETS := 400
const APART := 2.0 # metres from one to the next
const STEP := 0.9 # metres everybody must go at the least
const LEGS := 3 # in so many parts

## What the server may say of an event, whichever it is; the rest is in OWN and in _told_of(). Taken from what it did say in the other
## suites. A new event that says more fails here until its words are added.
const SAID := {"ability": "СИЛ", "ac": 15, "adv": false, "amount": 6, "at": Vector3(1, 0, 6), "back": false, "bless": 0, "blows": 2, "bonus": 1, "by": 0, "circle": 1, "clean": "clean", "cost": 1, "count": 2, "crit": false, "cured": false,
	"damage": 8, "damage_bonus": 3, "dash": false, "dc": 15, "delta": -5, "dir": Vector3(0, 0, -1), "element": "fire", "extra": 3, "face": 12, "faces": [4, 5], "failures": 1, "far": 3.0, "forced": false, "form": "wolf", "free": true,
	"from": Vector3(-3, 1.5, 4), "full": true, "grip": "two", "healed": 10, "held": 4, "hidden": false, "hit": true, "id": "crest", "immune": "", "kept": true, "kind": "potion_greater", "knock": true, "large": true, "leap": 0, "left": 1,
	"lost": true, "missed": false, "missing": 2, "moved": false, "n": 1, "name": "Проба", "note": "", "now": 73, "number": 1, "off": 6, "hide": 100, "share": 100, "old": 2, "on": true, "order": "attack", "paused": true, "phase": "running", "points": 2, "quiet": false,
	"ranged": true, "reason": "проверка", "ritual": false, "rolled": true, "saved": false, "seconds": 10, "shot": 2, "sides": 6, "skill": "Мудрость (Медицина)", "slot": "manual", "stage": "yard", "state": "begun",
	"still": false, "stray": false, "style": "topple", "success": true, "successes": 1, "text": "Проба", "then": 61, "thorns": true, "ticks": 900, "tired": true, "to": Vector3(1, 1.2, 6), "total": 20, "trick": "trip",
	"until": 1000000, "value": true, "weapon": "Меч", "what": "", "who": "Проба", "why": ""}
## Where the same word means another thing.
const OWN := {"fizzle": {"spell": "fireball"}, 
	"afflicted": {"kind": "restrained", "spell": "entangle"}, "blast": {"what": "Дыхание дракона"}, "brace": {"id": "wicket", "by": "Меч"}, "combat": {"value": "new"}, "conc_end": {"spell": "storm", "reason": "damage"}, "condition_end": {"kind": "charmed"},
	"craft": {"craft": ["careful"]}, "doused": {"by": "sleet_storm"}, "elude_over": {"why": "deed"}, "fireball": {"at": Vector3(1, 0, 6)}, "flask": {"kind": "alchemist_fire"}, "donned": {"kind": "ring_protection"}, "doffed": {"kind": "ring_protection"}, "gave": {"to": 1}, "heal": {"what": "Лечащее слово"}, "helped": {"what": "bardic"},
	"grim_again": {"spell": "produce_flame"}, "grim_end": {"spell": "sleep", "reason": "time", "targets": []}, "grim_guard": {"spell": "mirror_image"}, "grim_heal": {"spell": "goodberry"}, "grim_touch": {"spell": "sleet_storm"},
	"grimoire": {"spell": "acid_splash"}, "hex": {"ability": "str"}, "order": {"order": "hold"}, "pet_come": {"pick": "owl", "spell": "find_familiar"}, "pet_gift": {"look": "celestial"}, "pet_gone": {"kind": "familiar", "look": "owl", "why": "wound"},
	"proposal": {"about": "guard", "spell": ""}, "proposal_done": {"verdict": "success"}, "proposal_roll": {"skill": "save"}, "ray": {"kind": "blast"}, "reaction": {"what": "отводит удар"}, "rest_broken": {"why": "blow"}, "retort": {"damage": false}, "rope_doused": {"by": "sleet_storm"},
	"saddle": {"what": "thrown"}, "scroll_read": {"kind": "scroll_fireball"}, "slipped": {"kind": "cargo"}, "sound": {"what": "toy", "heard": 1}, "will": {"what": "fall"}, "wonder": {"spell": "charm_person"},
	"working": {"what": "mount"}}
## The same event told another way, where another way of moving hangs on it.
const TWICE := [["attack", {"smite": {"kind": "divine", "circle": 1, "free": false, "faces": [3, 4], "damage": 7}}], ["attack", {"move": "kick", "crit": true}], ["attack", {"hit": false, "face": 2}], ["attack", {"stroke": "left", "clean": "perfect", "share": 130}],
	["heal", {"what": "Перевязка"}], ["ray", {"kind": "rays"}], ["orb", {"leap": 1}], ["fireball", {"quiet": true}], ["slipped", {"kind": "beam", "source": 0}], ["pet", {"order": "heel"}], ["pet", {"order": "go"}], ["pet_come", {"back": true}],
	["pet_gift", {"look": "fey"}], ["pet_gift", {"look": "fiend"}], ["pet_gone", {"why": "pocket"}], ["grim_again", {"spell": "gust_of_wind"}], ["grim_again", {"spell": "vampiric_touch"}], ["grim_again", {"spell": "moonbeam"}], ["grim_guard", {"spell": "sanctuary"}],
	["grim_guard", {"spell": "feather_fall"}], ["grim_guard", {"spell": "wind_wall"}]]

var _bodies := {} # number -> what it is, in words
var _drawn := {} # number -> how often its token was drawn


func run(tree: SceneTree) -> void:
	t = tree
	await _open()
	await _come()
	await _go()
	await _knocked_down()
	await _hurt()
	await _happens()
	await _methods()
	await _leave_one_by_one()
	await _close()


## Everything the tables have, each on a place of its own. The server makes them all.
func _come() -> void:
	var sim: Yard = _server.sim
	for kind: String in C.HEROES.keys() + C.MONSTERS.keys() + Pets.KINDS.keys():
		var look: Variant = Token.LOOKS.get(kind)
		t.check(look is Array and look.size() == 2 and look[0] is String and look[0] != "" and look[1] is Color, "%s has letters and a colour: a line of LOOKS in view2d/token2d.gd" % kind)
	var places := _places()
	var number := HEROES
	for kind: String in C.HEROES:
		sim.add_hero(number, kind, "Проба %d" % number)
		_bodies[number] = kind
		number += 1
	for form: String in Forms.ALL:
		var druid: Node = sim.add_hero(number, "druid", "Проба %d" % number)
		druid.shape = form
		t.check(sim.Druid.shift(sim, druid) == "" and druid.form == form, "the druid turns into: " + form)
		_bodies[number] = "druid as " + form
		number += 1
	number = FOES
	for kind: String in C.MONSTERS:
		sim._spawn_monster(number, kind, places[0], Vector3.ZERO)
		_bodies[number] = kind
		number += 1
	number = PETS
	var looks := {"hound": C.HOUND_NAMES.keys(), "familiar": Pets.FORMS.keys(), "steed": Pets.SPIRITS.keys()}
	for kind: String in Pets.KINDS:
		for look: String in looks.get(kind, [""]):
			sim.Pets.make(sim, sim.actors[_client.seat], kind, look, 2, number)
			_bodies[number] = (kind + " " + look).strip_edges()
			number += 1
	sim.brains.clear() # nobody does anything by himself
	sim.minds.clear()
	for id: int in sim.actors:
		if not _bodies.has(id):
			_bodies[id] = sim.actors[id].kind
	t.check(places.size() >= _bodies.size(), "there is room for %d of them: %d places" % [_bodies.size(), places.size()])
	for id: int in _bodies:
		_put(id, places[0], places.pop_front() + Vector3(0, 0, 5))
	t.check(await _until(func() -> bool: return _view.figures.size() == _bodies.size() and _view.figures.keys().all(_still)), "all %d have come: %s" % [_bodies.size(), _names_of(_view.figures.keys().filter(func(id: int) -> bool: return not _still(id)))])
	for id: int in _bodies:
		var figure: Actor2d = _view.figures[id]
		figure.token._shape.draw.connect(func() -> void: _drawn[id] = _drawn.get(id, 0) + 1)
		t.check(figure.kind == sim.actors[id].kind and figure.form == (sim.actors[id].form if not Pets.is_pet(figure.kind) else Pets.form(figure.kind, figure.look)) and figure.radius == sim.actors[id].radius, "%s: is what it is, as wide as on the server: %s, %s, %.2f" % [_bodies[id], figure.kind, figure.form, figure.radius])
	await _in_place("has come")
	t.groups_done += 1


## Free floor of the yard, room enough for a step to the right.
func _places() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var space: PhysicsDirectSpaceState3D = _server.sim.get_world_3d().direct_space_state
	for row in 12:
		for column in 14:
			var at := Vector3(-13 + column * APART, 0, -11 + row * APART)
			if range(3).all(func(step: int) -> bool: return Map.walkable(at.x + step * 0.8, at.z) and Map.height_at(at.x + step * 0.8, at.z) == 0.0 and Landing.room(space, at + Vector3(step * 0.8, 0, 0), 0.7, [], C.LAYER_WORLD)):
				out.append(at)
	return out


func _names_of(ids: Array) -> Array:
	return ids.map(func(id: int) -> String: return _bodies.get(id, str(id)))


## Where the server has everybody, there they are in the world and in the picture; whoever is told of is written over the head.
func _in_place(when: String) -> void:
	await _frames(2)
	await _until(func() -> bool: return _bodies.keys().all(func(id: int) -> bool: return _view.figures[id].position.distance_to(_server.sim.actors[id].position) < 0.02)) # the last snapshot may still be on its way
	var away := []
	var unnamed := []
	for id: int in _bodies:
		var figure: Actor2d = _view.figures[id]
		var body: Node = _server.sim.actors[id]
		if figure.position.distance_to(body.position) > 0.02 or not figure.token.visible or (not figure._winged and figure.token.position != Flat.whole(Flat.spot(figure.position))):
			away.append(id)
		if figure.title() != "" and (figure.plate.rows.is_empty() or not figure.plate.visible or figure.plate.rows[-1][0] != body.stats["name"]):
			unnamed.append(id)
	t.check(away.is_empty(), "%s: everybody is seen where the server has them, but %s" % [when, _names_of(away)])
	t.check(unnamed.is_empty(), "%s: everybody is called by name, but %s" % [when, _names_of(unnamed)])


## Some steps to the right for all, one after another: each of them is seen on the way, and comes to the same place.
func _go() -> void:
	var sim: Yard = _server.sim
	var was := {}
	var wrong := {}
	var walked := {}
	var ways := {}
	for id: int in _bodies:
		was[id] = sim.actors[id].position
		ways[id] = {}
	for leg in LEGS:
		var from := {} # a busy machine may make several steps between two looks: whoever has gone too far still has the next leg to go
		for id: int in _bodies:
			from[id] = sim.actors[id].position
		for frame in 240:
			var going := 0
			for id: int in _bodies:
				var body: Node = sim.actors[id]
				var on: bool = id != _client.seat and body.position.x - from[id].x < STEP / LEGS # the player's own goes by the keys: test_walk2d.gd
				body.wish = Vector3(1, 0, 0) if on else Vector3.ZERO
				body.input_until = sim.tick + 10
				body.yaw = -PI / 2
				going += int(on)
				var figure: Actor2d = _view.figures[id]
				if figure.token._walked > 0.0:
					walked[id] = true
				if figure.token.visible and not figure._winged and figure.token.position != Flat.whole(Flat.spot(figure.position)):
					wrong[id] = true
			if going == 0:
				break
			await _frames(1)
		await _until(func() -> bool: return _view.figures.keys().all(func(id: int) -> bool: return id == _client.seat or _still(id)))
		await _frames(1)
		for id: int in _bodies:
			ways[id][_view.figures[id].token.position] = true
	var stood := _bodies.keys().filter(func(id: int) -> bool: return id != _client.seat and (_view.figures[id].position.x - was[id].x < STEP - 0.02 or ways[id].size() < LEGS))
	t.check(stood.is_empty(), "all went, step by step, but %s" % [_names_of(stood)])
	t.check(wrong.is_empty(), "and each was seen on its way where it was, but %s" % [_names_of(wrong.keys())])
	t.check(walked.size() == _bodies.size() - 1, "the walk was shown of all but %s" % [_names_of(_bodies.keys().filter(func(id: int) -> bool: return not walked.has(id)))])
	await _in_place("has gone")
	t.groups_done += 1


func _knocked_down() -> void:
	var sim: Yard = _server.sim
	_drawn.clear()
	for id: int in _bodies:
		sim.actors[id].prone = true
	await _until(func() -> bool: return _view.figures.values().all(func(figure: Node) -> bool: return figure.data["prone"]))
	await _frames(2)
	var up := _bodies.keys().filter(func(id: int) -> bool: return _view.figures[id].token._gaze.visible or not _view.figures[id].token.lies() or _view.figures[id].token.z_index != -1)
	t.check(up.is_empty(), "all lie, but %s" % [_names_of(up)])
	t.check(_drawn.size() == _bodies.size(), "and are drawn anew, but %s" % [_names_of(_bodies.keys().filter(func(id: int) -> bool: return not _drawn.has(id)))])
	for id: int in _bodies:
		sim.stand_up(sim.actors[id])
	await _until(func() -> bool: return _view.figures.values().all(func(figure: Node) -> bool: return not figure.data["prone"]))
	await _frames(2)
	var down := _bodies.keys().filter(func(id: int) -> bool: return not _view.figures[id].token._gaze.visible or _view.figures[id].token.lies() or _view.figures[id].token.z_index != 0)
	t.check(down.is_empty(), "and stand again, but %s" % [_names_of(down)])
	await _in_place("has risen")
	t.groups_done += 1


## A wound, and for the heroes the fall without senses and the way back.
func _hurt() -> void:
	var sim: Yard = _server.sim
	for id: int in _bodies:
		if sim.actors[id].max_hp > 1: # one hit point has no half
			sim.hurt(sim.actors[id], maxi(1, sim.actors[id].max_hp / 2 + sim.actors[id].temp_hp), false)
	await _told_hp()
	var heroes := _bodies.keys().filter(func(id: int) -> bool: return id >= HEROES and id < HEROES + C.HEROES.size())
	t.check(heroes.size() == C.HEROES.size(), "every class falls: %d" % heroes.size())
	for id: int in heroes:
		sim.hurt(sim.actors[id], sim.actors[id].hp + sim.actors[id].temp_hp, false)
	await _until(func() -> bool: return heroes.all(func(id: int) -> bool: return _view.figures[id].data["dying"]))
	await _frames(2)
	var well := heroes.filter(func(id: int) -> bool: return not "умирает" in _view.figures[id].plate.rows[0][0] or _view.figures[id].token._was[-1] != 0 or _view.figures[id].token._gaze.visible)
	t.check(well.is_empty(), "who has no hit points lies and is dying, but %s" % [_names_of(well)])
	for id: int in heroes:
		sim.Powers.heal(sim, sim.actors[id], 1000)
		sim.stand_up(sim.actors[id])
	await _until(func() -> bool: return heroes.all(func(id: int) -> bool: return not _view.figures[id].is_down()))
	await _told_hp()
	var down := heroes.filter(func(id: int) -> bool: return _view.figures[id].is_down() or not _view.figures[id].token._gaze.visible or _view.figures[id].token._was[-1] != Token.BAR.x)
	t.check(down.is_empty(), "and is whole and on the feet again, but %s" % [_names_of(down)])
	await _in_place("has been healed")
	t.groups_done += 1


func _told_hp() -> void:
	var sim: Yard = _server.sim
	await _until(func() -> bool: return _bodies.keys().all(func(id: int) -> bool: return _view.figures[id].data["hp"] == sim.actors[id].hp))
	await _frames(2)
	var wrong := _bodies.keys().filter(func(id: int) -> bool: return _view.figures[id].token._was[-1] != ceili(Token.BAR.x * sim.actors[id].hp / sim.actors[id].max_hp) or _view.figures[id].title() != "" and not _view.figures[id].only_name and not ("%d/%d HP" % [sim.actors[id].hp, sim.actors[id].max_hp]) in _view.figures[id].plate.rows[0][0] and _view.figures[id].kind != "familiar")
	t.check(wrong.is_empty(), "the hit points over the heads are those of the server, but %s" % [_names_of(wrong)])


## Everything the window shows for an event, done by everybody and to everybody. No event may ask a body for what only a carved one has.
func _happens() -> void:
	var events: Array = []
	for event: String in _events_shown():
		events.append([event, {}])
	t.check(events.size() > 200, "the text of view/ was read: %d events" % events.size())
	events += TWICE
	var kinds := {} # one of each: other clothes and another breed change nothing here
	for id: int in _bodies:
		kinds.get_or_add([_view.figures[id].kind, _view.figures[id].form if not Pets.is_pet(_view.figures[id].kind) else "", _view.figures[id]._winged], id)
	var ids := kinds.values()
	if _client.seat not in ids:
		ids.append(_client.seat)
	t.check(ids.size() >= C.HEROES.size() + Forms.ALL.size() + C.MONSTERS.size() + Pets.KINDS.size(), "every kind takes part: %s" % [_names_of(ids)])
	for i in ids.size():
		var actor: int = ids[i]
		var other: int = FOES if actor == _client.seat else ids[(i + 1) % ids.size()] # the player's own marks only foes
		var failed := {}
		var before: int = t.watch.script_errors
		for event: Array in events:
			var data: Dictionary = _told_of(event[0], actor, other).merged(event[1], true)
			if event[0] in ["beam", "wave", "cargo_hit"] and i % 2 == 0: # in the new way nothing is saved from with a die
				data.erase("dc")
			var errors: int = t.watch.script_errors
			_view._on_event({"kind": event[0], "tick": _server.sim.tick, "data": data})
			if t.watch.script_errors != errors:
				failed[str(event)] = true
		await _frames(1)
		t.check(t.watch.script_errors == before, "%s does it to %s without an error of the script, but %s" % [_bodies[actor], _bodies[other], failed.keys() if not failed.is_empty() else "in the frame after"])
	await _in_place("has done everything")
	t.groups_done += 1


## What the server would say of this event between these two.
func _told_of(event: String, actor: int, other: int) -> Dictionary:
	var victim := {"actor": other, "face": 9, "bonus": 1, "bless": 0, "damage": 5, "part": 55, "saved": false}
	var data := SAID.merged({"actor": actor, "target": other, "source": other, "pet": other, "owner": actor, "targets": [other], "victims": [victim], "rows": [victim]}, true).merged(OWN.get(event, {}), true)
	match event: # whom else it names
		"grim_heal":
			data["rows"] = [[other, 5]]
		"pet_come":
			data["pets"] = [other] if Pets.is_pet(_view.figures[other].kind) else []
		"rest":
			data["heroes"] = [{"actor": actor, "healed": 5, "dice": 3}]
		"sense":
			data["found"] = [[other, "undead"]]
		"tracks":
			data["found"] = [{"id": other, "what": "Проба", "points": PackedVector3Array([Vector3(1, 0, 6), Vector3(2, 0, 6), Vector3(3, 0, 6)])}]
	return data


## Every method a figure has in view/body.gd, with every word view/ says to it, for every kind there is, the player's own too.
func _methods() -> void:
	var words := {}
	var said := RegEx.create_from_string("\\.(\\w+)\\(\"(\\w+)\"")
	for file in DirAccess.get_files_at("res://view"):
		if file.ends_with(".gd"):
			for found in said.search_all(FileAccess.get_file_as_string("res://view/" + file)):
				words.get_or_add(found.get_string(1), {})[found.get_string(2)] = true
	for spell: Array in _view._tome.Spellwork.SHOWS.values():
		words["cast"][spell[2]] = true
	var states: Array = _bodies.keys().map(func(id: int) -> Dictionary: return _view.figures[id].data)
	states.append(_view._scenery.mechanic().data)
	var all := []
	for state: Dictionary in states:
		for own: bool in [false, true]:
			var one: Actor2d = _view.new_figure()
			one.own = own
			one.build(state.get("kind", "mechanic"), state.get("look", ""), state.get("form", ""), _view._origin_of(state), "")
			_view.add_child(one)
			one.apply(state.duplicate(true))
			all.append(one)
	await _frames(2)
	var called := {}
	for one: Actor2d in all:
		for method: Dictionary in (Body as Script).get_script_method_list():
			var name: String = method["name"]
			if name.begins_with("_") or name.begins_with("@") or name == "build" or method["flags"] & METHOD_FLAG_STATIC: # it is built already
				continue
			for value: Variant in words.get(name, {"": true}).keys() + [""]:
				var args: Array = method["args"].map(func(arg: Dictionary) -> Variant: return _given(one, arg, value))
				var errors: int = t.watch.script_errors
				one.callv(name, args)
				called[name] = true
				if t.watch.script_errors != errors:
					t.check(false, "%s: %s(%s) is an error of the script" % [one.kind, name, args])
	t.check(called.size() >= 35 and ["cast", "swing", "smite", "block", "flinch", "windup", "wear", "senses", "trail"].all(func(name: String) -> bool: return called.has(name)), "every method was called: %s" % [called.keys()])
	# And all that may be the matter with a body, drawn.
	var matters: Array = [{}, {"moving": true}, {"prone": true}, {"dead": true, "hp": 0}, {"dying": true, "prone": true, "hp": 0}, {"stable": true, "prone": true, "hp": 0}, {"captured": true}, {"falling": true}, {"hidden": 5}, {"large": 1},
			{"rage": 5}, {"senses": "hears"}]
	for ailment: String in Body.Conditions.ALL:
		matters.append({"ailments": [[ailment, 0, ""]]})
	for matter: Dictionary in matters:
		var errors: int = t.watch.script_errors
		var drawn := {}
		for one: Actor2d in all:
			one.apply(one.data.merged({"moving": false, "prone": false, "dead": false, "dying": false, "stable": false, "captured": false, "falling": false, "hidden": 0, "large": 0, "ailments": [], "rage": 0, "senses": ""}, true).merged({"hp": one.data["max_hp"]}, true).merged(matter, true))
			one.token._shape.draw.connect(func() -> void: drawn[one] = true, CONNECT_ONE_SHOT)
			one.token._was = []
		await _frames(2)
		t.check(t.watch.script_errors == errors and drawn.size() == all.size(), "%s: all %d are drawn: %d" % [matter, all.size(), drawn.size()])
	for one: Actor2d in all:
		one.free()
	t.groups_done += 1


## Something of the type a method asks for.
func _given(one: Actor2d, arg: Dictionary, word: String) -> Variant:
	match arg["type"]:
		TYPE_STRING:
			return word
		TYPE_FLOAT:
			return 0.5
		TYPE_INT:
			return 1
		TYPE_BOOL:
			return true
		TYPE_VECTOR3:
			return Vector3(1, 2, 3)
		TYPE_DICTIONARY:
			return one.data
		TYPE_OBJECT:
			return Node3D.new()
	t.check(false, "what to give for %s?" % [arg])
	return null


## The dead and the gone.
func _leave_one_by_one() -> void:
	var sim: Yard = _server.sim
	var world: Flat = _view.world2d
	var foes := _bodies.keys().filter(func(id: int) -> bool: return sim.actors[id].is_foe() and id != FOE) # with no foe left the fight would be over
	for id: int in foes:
		sim.hurt(sim.actors[id], 100000, false)
	await _until(func() -> bool: return foes.all(func(id: int) -> bool: return _view.figures[id].data["dead"]))
	await _frames(2)
	t.check(foes.size() == C.MONSTERS.size() and foes.all(func(id: int) -> bool: return "пал" in _view.figures[id].plate.rows[0][0] and not _view.figures[id].token._health.visible and _view.figures[id].token.lies()), "the dead foes lie without colour: %s" % [_names_of(foes)])
	var tokens := {}
	for id: int in _bodies:
		if id != _client.seat and id != FOE:
			tokens[id] = [_view.figures[id], _view.figures[id].token, _view.figures[id].plate]
			sim._remove(id)
	await _until(func() -> bool: return _view.figures.size() == 2)
	await _frames(2)
	var left := tokens.keys().filter(func(id: int) -> bool: return tokens[id].any(func(one: Variant) -> bool: return is_instance_valid(one)))
	t.check(tokens.size() == _bodies.size() - 2 and left.is_empty() and _tokens(world) == 4 and world.words.get_child_count() == 4, "nothing is left of who has gone, but of %s: %d tokens" % [_names_of(left), _tokens(world)])
	t.groups_done += 1


## How many bodies stand in the picture, without the things of the place.
static func _tokens(world: Node) -> int:
	return world.bodies.get_children().filter(func(one: Node) -> bool: return one is Token).size()
