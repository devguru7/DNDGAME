extends RefCounted
## How every ability is aimed and which game of the hands it is to have: nothing empty, nothing
## unknown, and the way of aiming in the table is what the server really looks at.

const C := preload("res://core/config.gd")
const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Plays := preload("res://core/plays.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Aiming := preload("res://view/aiming.gd")

const HERO := 1
const FRIEND := 2
const GUARD := 100
const LOOKOUT := 110
const HERE := Vector3(-1, 0, 6) # open deck in the courtyard
## What the server has to notice for each way of aiming. A thrown thing may also miss everybody,
## so where a foe is aimed at, the point is not asked about; a square lies as the hero looks, so
## the look is not where a place is.
const ASKS := {"self": [], "foe": ["foe"], "beside": ["foe"], "foes": ["foe"], "ally": ["friend"], "friend": ["friend"], "touch": ["friend"], "allies": ["friend"],
	"any": ["foe", "friend"], "place": ["point"], "line": ["turn"]}

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	_sent()
	_plays()
	await _obeyed()


func _broken(id: String, line: Dictionary) -> Dictionary:
	var table := Abilities.ALL.duplicate(true)
	table[id].merge(line, true)
	return table


func _table() -> void:
	t.check(ASKS.keys().all(func(aim: String) -> bool: return Abilities.AIMS.has(aim)) and ASKS.size() == Abilities.AIMS.size(), "every way of aiming is tried below")
	for aim: String in Abilities.AIMS:
		t.check(Abilities.ALL.values().any(func(line: Dictionary) -> bool: return line["aim"] == aim), "%s: somebody aims so" % aim)
	for wrong: String in ["", "enemy"]:
		var said := Abilities.faults(_broken("fireball", {"aim": wrong}))
		t.check(said.size() == 1 and "fireball" in said[0], "an aim «%s» is noticed: %s" % [wrong, said])
	t.check(Abilities.pressed("wizard", 1, true) == "fireball" and Abilities.pressed("druid", 2, true) == "lands_aid" and Abilities.pressed("druid", 2, false) == "entangle" and Abilities.pressed("wizard", 9, true) == "",
		"Shift is another ability where there is one, and the same one stronger where there is none")
	var shown := Abilities.ALL.keys().filter(func(id: String) -> bool: return Abilities.held(id))
	shown.sort()
	t.check(shown == ["bless", "call_lightning", "chromatic_orb", "darkness", "dread", "entangle", "familiar_go", "fireball", "hold_person", "hypnotic_pattern", "ice", "lands_aid", "misty_step",
		"sorcerer_fireball", "spike_growth"] and not Abilities.held(""), "what is shown before it happens: %s" % [shown])
	t.groups_done += 1


## The key sends whom the server looks at, see _obeyed: the same word of the table for both.
func _sent() -> void:
	var aiming := Aiming.new()
	for id: String in Abilities.ALL:
		var asks: Array = ASKS[Abilities.ALL[id]["aim"]]
		var meant := aiming.meant(id, {"target": GUARD, "ally": FRIEND})
		t.check(meant == (FRIEND if "friend" in asks else GUARD if "foe" in asks else 0), "%s is for %d" % [id, meant])
	t.check(aiming.meant("divine_spark", {"target": GUARD, "ally": 0}) == GUARD and aiming.meant("bardic_inspiration", {"target": GUARD, "ally": 0}) == 0 and aiming.meant("fire_bolt", {"target": 0, "ally": FRIEND}) == 0,
		"a companion is not taken for a foe, nor a foe for a companion")
	# The server cannot tell these from "ally" and "foe": only what the screen finds by itself differs.
	for pair: Array in [["touch", ["cure_wounds", "lay_on_hands", "ranger_healing"]], ["beside", ["flurry", "grapple", "heave", "shove"]], ["foes", ["chromatic_orb", "hold_person"]]]:
		var found := Abilities.ALL.keys().filter(func(id: String) -> bool: return Abilities.ALL[id]["aim"] == pair[0])
		found.sort()
		t.check(found == pair[1], "%s: %s" % [pair[0], found])
	t.groups_done += 1


func _plays() -> void:
	t.check(Plays.faults().is_empty(), "every ability has a game of the hands: %s" % "; ".join(Plays.faults()))
	for id: String in Plays.ALL:
		t.check(Plays.ALL[id]["name"] != "" and Plays.ALL[id]["note"] != "", "%s: is told in words" % id)
	var used := {}
	for id: String in Abilities.ALL:
		used[Plays.of(id, Abilities.ALL[id]["class"])] = true
	for kind: String in Grimoire.ROOM:
		for id: String in Grimoire.list_of(kind):
			used[Plays.of(id, kind)] = true
	t.check(used.size() == Plays.ALL.size() and used.keys().all(func(id: String) -> bool: return Plays.ALL.has(id)), "all of them are known and none is idle: %s" % [used.keys()])
	for case: Array in [["sword", "fighter", "aim"], ["ranger_weapons", "ranger", "draw"], ["divine_smite", "paladin", "window"], ["shield", "wizard", "window"], ["fireball", "wizard", "book"],
			["sorcerer_fireball", "sorcerer", "recall"], ["hex", "warlock", "sign"], ["bardic_inspiration", "bard", "notes"], ["bless", "priest", "hold"], ["command", "paladin", "word"],
			["silence", "bard", "notes"], ["silence", "priest", "hold"], ["feather_fall", "bard", "window"], ["prayer_of_healing", "paladin", "hold"], ["grapple", "fighter", "rhythm"]]:
		t.check(Plays.of(case[0], case[1]) == case[2], "%s, %s: %s" % [case[1], case[0], Plays.of(case[0], case[1])])
	var bare := Abilities.ALL.duplicate(true)
	bare["sword"].erase("play")
	var book := Grimoire.ALL.duplicate(true)
	book["web"]["play"] = "dance"
	var casts := Plays.CASTS.duplicate()
	casts.erase("bard")
	for said: PackedStringArray in [Plays.faults(bare), Plays.faults(_broken("sword", {"play": ""})), Plays.faults(_broken("fireball", {"play": "book"})), Plays.faults(Abilities.ALL, book)]:
		t.check(said.size() == 1, "an empty, an unknown and a needless game are noticed: %s" % [said])
	t.check(Plays.faults(Abilities.ALL, Grimoire.ALL, casts).size() > 1, "and a class that casts nohow")
	t.groups_done += 1


# --- the server against the table -------------------------------------------------------

func _fields(of: Object) -> Array:
	return of.get_property_list().filter(func(field: Dictionary) -> bool: return field["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and field["type"] != TYPE_OBJECT).map(func(field: Dictionary) -> String: return field["name"])


func _copy(value: Variant) -> Variant:
	return value.duplicate(true) if value is Dictionary or value is Array else value


func _keep(of: Object) -> Dictionary:
	var out := {}
	for field: String in _fields(of):
		out[field] = _copy(of.get(field))
	return out


func _back(of: Object, kept: Dictionary) -> void:
	for field: String in kept:
		if kept[field] is Array:
			of.get(field).assign(_copy(kept[field])) # typed ones stay typed
		else:
			of.set(field, _copy(kept[field]))


## Presses every key of every class from the same moment, each time with one more thing under
## the crosshair, and looks what of it changes the outcome.
func _obeyed() -> void:
	var tried := 0
	for cls: String in C.HEROES:
		var world := SubViewport.new()
		world.own_world_3d = true
		world.render_target_update_mode = SubViewport.UPDATE_DISABLED
		t.root.add_child(world)
		var sim := Match.new()
		world.add_child(sim)
		sim.set_physics_process(false)
		sim.add_hero(HERO, cls)
		sim.add_hero(FRIEND, "fighter")
		await t.physics_frame
		await t.physics_frame
		sim.game_master("start", {"scene": "yard"})
		sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
		sim.actors[HERO].position = HERE
		sim.actors[HERO].grip = "two"
		sim.actors[FRIEND].position = HERE + Vector3(-1.1, 0, 0)
		sim.actors[FRIEND].hp = 9
		sim.actors[GUARD].position = HERE + Vector3(1.4, 0, 0)
		sim.actors[LOOKOUT].position = HERE + Vector3(0.5, 0, -0.9) # nearer than the one who is meant
		sim.actors[HERO].face_towards(sim.actors[GUARD].position)
		await t.physics_frame
		await t.physics_frame
		while NavigationServer3D.map_get_iteration_id(sim.get_world_3d().navigation_map) == 0: # the engine makes the map in its own time
			await t.physics_frame
		sim.take_events()
		var bodies := {}
		for id: int in sim.actors:
			bodies[id] = [_keep(sim.actors[id]), sim.actors[id].position]
		var match_was := _keep(sim)
		match_was.erase("actors")
		var dice: Dictionary = sim.dice.save_state()
		for id: String in Abilities.of(cls):
			var line: Dictionary = Abilities.ALL[id]
			if line["key"] < 1 or id in ["pact_panel", "font_of_magic"]: # the left button is arms.gd's; these two open a page and send nothing
				continue
			var ends := {}
			for way: String in ["", "foe", "friend", "point", "turn"]:
				for body: int in bodies:
					_back(sim.actors[body], bodies[body][0])
					sim.actors[body].position = bodies[body][1]
				_back(sim, match_was)
				sim.dice.load_state(dice)
				var yaw: float = sim.actors[HERO].yaw
				var why := sim.command(HERO, "skill", {"n": line["key"], "alt": line.has("alt"), "target": {"foe": GUARD, "friend": FRIEND}.get(way, 0),
					"aim": HERE + (Vector3(-1.1, 0.05, 0) if way == "point" else Vector3(3, 0.05, -6)), "yaw": yaw + (PI if way == "turn" else 0.0)})
				sim.actors[HERO].yaw = yaw # turned by the command itself
				ends[way] = var_to_str([why, sim.take_events(), sim.actors.values().map(func(body: Actor) -> Dictionary: return _keep(body))])
			var asked := ["foe", "friend", "point", "turn"].filter(func(way: String) -> bool: return ends[way] != ends[""])
			asked.erase({["foe"]: "point", ["point"]: "turn"}.get(ASKS[line["aim"]], ""))
			t.check(asked == ASKS[line["aim"]], "%s, %s: the server looks at %s" % [id, line["aim"], asked])
			tried += 1
		world.queue_free()
		await t.process_frame
	t.check(tried > 60, "every key was pressed: %d" % tried)
	t.groups_done += 1
