extends "res://tests/test_view.gd"
## The grimoire in a real window over real sockets: the page and its keys, the place every
## spell shows against the place the server uses, and what stays on the ground and on bodies.

const G := preload("res://core/grimoire.gd")
const Rules := preload("res://sim/grimoire.gd")
const Glyphs := preload("res://view/glyphs.gd")
const Spellwork := preload("res://view/spellwork.gd")
const GrimoireView := preload("res://view/grimoire_view.gd")
const Settings := preload("res://view/settings.gd")
const Motion := preload("res://view/motion.gd")

const NOBODY := {"target": 0, "ally": 0, "rope": false, "brace": "", "aim": Vector3.ZERO}
const FOE := 100
const OTHER := 110
const FRIEND := 7
const ROGUE := 8


func run(tree: SceneTree) -> void:
	t = tree
	_drawn()
	var kept := Settings.path
	Settings.path = "user://book_%d.cfg" % (randi() % 100000)
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := 24000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "grimoire view server starts")
	await _parts(port)
	_server.queue_free()
	_main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = kept
	Settings.restore()
	await _frames(5)


func _parts(port: int) -> void:
	await _paper(port)
	await _kept(port)
	await _smothered(port)


## Every spell has a sign, a tone, a gesture and a voice of its own, and all of them exist.
func _drawn() -> void:
	t.check(Glyphs.faults().is_empty(), "every spell has a sign and every school a frame: %s" % [Glyphs.faults()])
	var clips := {}
	for name: String in Motion.CLIPS:
		clips[name] = true
	var faults := Spellwork.faults(G.ALL.keys(), clips)
	t.check(faults.is_empty(), "every spell looks like nothing else: %s" % [faults])
	var sfx := preload("res://view/sfx.gd").new()
	t.root.add_child(sfx)
	var mute: Array = G.ALL.keys().filter(func(id: String) -> bool: return not sfx._streams.has(Spellwork.SHOWS[id][3]))
	mute += GrimoireView.SOUNDS.keys().filter(func(id: String) -> bool: return not sfx._streams.has(GrimoireView.SOUNDS[id][0]))
	t.check(mute.is_empty(), "every voice exists: %s" % [mute])
	var voices := {}
	for id: String in G.ALL:
		voices.get_or_add("%s·%.2f" % [Spellwork.SHOWS[id][3], Spellwork.SHOWS[id][4]], []).append(id)
	t.check(voices.values().all(func(ids: Array) -> bool: return ids.size() == 1), "no two spells sound the same: %s" % [voices.values().filter(func(ids: Array) -> bool: return ids.size() > 1)])
	sfx.queue_free()
	var lost: Array = []
	for kind: String in GrimoireView.LAID:
		var able := G.ready(kind, G.FIRST[kind])
		for id: String in GrimoireView.LAID[kind]:
			if id not in able or G.ALL[id]["shape"] == "auto":
				lost.append(kind + ":" + id)
	t.check(lost.is_empty() and GrimoireView.LAID.keys().all(func(kind: String) -> bool: return G.ROOM.has(kind)), "what lies on the keys at first is prepared at first: %s" % [lost])
	t.check(GrimoireView.AGAIN.keys().all(func(id: String) -> bool: return G.ALL[id].has("again")) and G.ALL.keys().all(func(id: String) -> bool: return not G.ALL[id].has("again") or GrimoireView.AGAIN.has(id)), "the second press of every such spell has a name")
	t.groups_done += 1


func _tome() -> Node:
	return _view._tome


func _scene(cls: String) -> Node:
	var sim: Node = _server.sim
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.things.clear()
	sim.guard_attacks = false
	for charm: Dictionary in sim.charms.duplicate(): # whoever left still holds a spell
		Rules._end(sim, charm, "gone")
	var hero: Node = sim.actors[_client.seat]
	hero.react = "off"
	t.check(hero.kind == cls, "%s has a seat" % cls)
	return hero


## The page: opened with a key, read with the arrows, changed with Enter and the four keys.
## Every leaf of every class fits on the smallest screen, and no name runs into the next column.
func _leaves(open: Node) -> void:
	var worst := Vector2.ZERO
	var what := ["", ""]
	var tight := []
	for kind: String in G.ROOM:
		var page: Node = open.get_script().new()
		_view._hud.add_child(page)
		page.visible = true
		var keys: Array = GrimoireView.LAID[kind]
		page.refresh({"kind": kind}, {"studied": G.FIRST[kind], "sealed": false}, keys, {})
		for id: String in G.list_of(kind):
			page._choose(id)
			page.refresh({"kind": kind}, {"studied": G.FIRST[kind] if id in G.ready(kind, G.FIRST[kind]) else [id], "sealed": false}, keys, {})
			await t.process_frame
			await t.process_frame
			var size: Vector2 = page.get_combined_minimum_size()
			for axis in 2:
				if size[axis] > worst[axis]:
					worst[axis] = size[axis]
					what[axis] = "%s %s" % [kind, id]
		for id: String in page._rows:
			var label: Label = page._rows[id][2]
			if label.position.x + label.get_minimum_size().x > page._rows[id][0].size.x + 1.0:
				tight.append(id)
		page.queue_free()
	t.check(worst.x <= 1330 and worst.y <= 560, "every page fits on a small screen: %s (%s)" % [worst, ", ".join(what)])
	t.check(tight.is_empty(), "every name fits in its column: %s" % [tight])


func _paper(port: int) -> void:
	Settings.pages.clear()
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var tome := _tome()
	var page: Node = tome.panel
	_press(KEY_K)
	await _frames(3)
	t.check(page.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the book opens in the waiting room too")
	t.check(page._order_of.size() == G.list_of("wizard").size() and "3 из 3" in page._title.text and "4 из 4" in page._title.text, "with every spell of the class and what is chosen: " + page._title.text)
	t.check(tome.keys(_view.hero()) == ["find_familiar", "sleep", "web", "lightning_bolt"], "four spells lie on the keys: %s" % [tome.keys(_view.hero())])
	page._choose("shocking_grasp")
	_press(KEY_ENTER)
	await _until(func() -> bool: return "shocking_grasp" not in hero.studied and not hero.studied.is_empty())
	t.check("shocking_grasp" not in hero.studied and G.ready("wizard", hero.studied).size() == 7, "Enter takes a cantrip out: %s" % [hero.studied])
	t.check(not _view._mine_in_roster().get("ready", false), "and Enter does not mean ready while the book is open")
	await _until(func() -> bool: return "2 из 3" in page._title.text)
	page._choose("true_strike")
	_press(KEY_ENTER)
	await _until(func() -> bool: return "true_strike" in hero.studied)
	t.check("true_strike" in hero.studied, "and puts another in its place")
	await _until(func() -> bool: return "3 из 3" in page._title.text)
	page._choose("shocking_grasp")
	_press(KEY_ENTER)
	await _frames(6)
	t.check("shocking_grasp" not in hero.studied and _view._hud._toast.text != "", "a fourth one is refused with a reason: " + _view._hud._toast.text)
	page._choose("true_strike")
	_press(KEY_7)
	await _frames(2)
	t.check(tome.keys(_view.hero()) == ["true_strike", "sleep", "web", "lightning_bolt"], "seven puts it on the first key: %s" % [tome.keys(_view.hero())])
	_press(KEY_9)
	await _frames(2)
	t.check(tome.keys(_view.hero()) == ["web", "sleep", "true_strike", "lightning_bolt"], "and moving it changes two places: %s" % [tome.keys(_view.hero())])
	page._choose("blindness")
	_press(KEY_8)
	await _frames(2)
	t.check("blindness" not in tome.keys(_view.hero()), "what is not prepared does not go on a key")
	var before: String = page.chosen()
	_press(KEY_DOWN)
	var after: String = page.chosen()
	_press(KEY_UP)
	t.check(after != before and page.chosen() == before, "the arrows go down and up the list")
	_press(KEY_RIGHT)
	t.check(G.ALL[page.chosen()]["circle"] == 3, "and to the next circle: " + page.chosen())
	_press(KEY_ESCAPE)
	await _frames(2)
	t.check(not page.visible and not _view._hud.menu_open(), "Esc closes the book and nothing else")
	Settings.pages.clear()
	Settings.restore()
	t.check(Settings.pages["wizard"]["keys"] == ["web", "sleep", "true_strike", "lightning_bolt"], "the keys are remembered on this computer: %s" % [Settings.pages])
	_view._capture(true)
	hero = _scene("wizard")
	await _frames(10)
	t.check(G.ready("wizard", hero.studied).has("true_strike"), "the choice holds when the scene begins")
	_press(KEY_I)
	await _frames(2)
	_press(KEY_K)
	await _frames(2)
	t.check(page.visible and not _view._gear.panel.visible, "the book and the bag do not lie on each other")
	await _frames(4)
	t.check(page.size == page.get_combined_minimum_size() and (page.position + page.size / 2).distance_to(page.get_viewport_rect().size / 2) < 2.0, "and stands in the middle: %s at %s" % [page.size, page.position])
	t.check(not _view._hud._self.visible and not _view._hud._log.visible and _view._hud._health.visible, "the lines under it give way, health does not")
	_view.get_window().content_scale_factor = 1.3
	await _frames(4)
	var rect: Rect2 = Rect2(page.position, page.size * page.scale)
	t.check(page.scale.x < 1.0 and page.get_viewport_rect().encloses(rect), "with large letters it shrinks to fit: %s in %s" % [rect, page.get_viewport_rect().size])
	_view.get_window().content_scale_factor = 1.0
	await _leaves(page)
	_press(KEY_K)
	await _frames(2)
	t.check(_view._hud._self.visible and _view._hud._log.visible, "and come back when it is closed")
	# Ways of one spell are the player's own and go with the command.
	hero.studied.assign(["protection_from_energy", "enhance_ability"])
	hero.sealed = false
	await _until(func() -> bool: return "enhance_ability" in tome.keys(_view.hero()))
	_press(KEY_K)
	await _frames(2)
	page._choose("protection_from_energy")
	_press(KEY_RIGHT)
	await _frames(2)
	t.check(tome.pick(_view.hero(), "protection_from_energy") == G.picks("protection_from_energy")[1][0], "right chooses another way: " + tome.pick(_view.hero(), "protection_from_energy"))
	_press(KEY_K)
	var number: int = tome.keys(_view.hero()).find("protection_from_energy") + GrimoireView.FIRST
	hero.attack_ready_at = 0
	hero.slot_lock_until = 0
	var shown: Dictionary = _view._place(number, false, NOBODY, 0.0)
	_view._controls.use_place(number, false, NOBODY, shown)
	await _until(func() -> bool: return not sim.charms.is_empty())
	t.check(sim.charms.size() == 1 and sim.charms[0]["pick"] == G.picks("protection_from_energy")[1][0] and G.picks("protection_from_energy")[1][1] in shown["note"], "and that one is cast: %s" % shown["note"])
	await _until(func() -> bool: return tome.book().get("sealed", false))
	_press(KEY_K)
	await _frames(3)
	t.check("закрыт" in page._title.text and hero.sealed, "after a spell the page is closed until a rest: " + page._title.text)
	page._choose("enhance_ability")
	_press(KEY_ENTER)
	await _frames(5)
	t.check("enhance_ability" in hero.studied, "and Enter changes nothing")
	_press(KEY_ESCAPE)
	# The keys: held, shown, let go; the right button takes the spell back.
	hero.studied.assign(["sleep"])
	hero.conc = {}
	sim.charms.clear()
	hero.refill()
	hero.attack_ready_at = 0
	hero.slot_lock_until = 0
	_put(hero.id, Vector3(-4, 0, 5), Vector3(5, 0, 5))
	_put(FOE, Vector3(2, 0, 5), Vector3(-4, 0, 5))
	Settings.pages["wizard"] = {"keys": ["sleep"], "picks": {}}
	await _until(func() -> bool: return tome.keys(_view.hero())[0] == "sleep" and _view.figures[FOE].position.distance_to(sim.actors[FOE].position) < 0.2)
	await _point_at(sim.actors[FOE].position + Vector3(0, 1.0, 0))
	var slots: int = hero.slots[0]
	_down(KEY_7)
	await _frames(16)
	t.check(_view._controls.held == GrimoireView.FIRST and _view._shown.get("reason", "?") == "" and FOE in _view._shown["ids"] and "Усыпление" in _view._shown["note"], "a held key shows who will be reached: %s" % [_view._shown])
	_view._controls.drop_held()
	_up(KEY_7)
	await _frames(6)
	t.check(hero.slots[0] == slots and sim.charms.is_empty(), "taken back, it costs nothing")
	sim.dice._queue.clear()
	sim.dice.script_faces([2, 2, 2])
	_down(KEY_7)
	await _frames(3)
	_up(KEY_7)
	await _until(func() -> bool: return not sim.charms.is_empty())
	t.check(sim.charms.size() == 1 and sim.charms[0]["id"] == "sleep" and hero.slots[0] == slots - 1, "let go, it is cast")
	await _leave()
	# Who has no book is told so.
	await _join("fighter", "herocode", port)
	_scene("fighter")
	await _frames(8)
	_press(KEY_K)
	_press(KEY_7)
	await _frames(3)
	t.check(not _view._tome.panel.visible and _view._controls.held == 0 and "не колдует" in _view._hud._toast.text, "a fighter has no grimoire: " + _view._hud._toast.text)
	t.check("Гримуар" not in _view._hud._abilities.text, "nor its line of keys")
	await _leave()
	t.groups_done += 1


func _down(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	_view._unhandled_input(event)


func _up(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = false
	_view._unhandled_input(event)


# --- what lasts ----------------------------------------------------------------------------------

func _give(hero: Node, id: String) -> void:
	hero.studied.assign([id])
	hero.refill()
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.slot_lock_until = 0


## Fog and sleet close the eyes, a priest's spirits walk with him, reflections go one by one.
func _kept(port: int) -> void:
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	var hero := _scene("wizard")
	var tome := _tome()
	_put(hero.id, Vector3(-6, 0, 5), Vector3(5, 0, 5))
	_put(FOE, Vector3(5, 0, 5), Vector3(-4, 0, 5))
	sim.add_hero(FRIEND, "fighter")
	_put(FRIEND, Vector3(-6, 0, 7), Vector3(5, 0, 5))
	_give(hero, "fog_cloud")
	await _until(func() -> bool: return _view.figures.has(FRIEND) and _view.figures[FOE].position.distance_to(sim.actors[FOE].position) < 0.2 and _view.figures[hero.id].position.distance_to(hero.position) < 0.2)
	t.check(sim.command(hero.id, "spell", {"id": "fog_cloud", "target": 0, "aim": Vector3(5, 0.05, 5)}) == "", "a cloud over the foe")
	await _until(func() -> bool: return tome._zones.size() == 1 and not _view.figures[FOE].visible)
	t.check(tome._zones.size() == 1 and not _view.figures[FOE].visible and _view.figures[FRIEND].visible and not _view._hud._dark.visible, "whoever stands in the fog is not seen from outside")
	await _point_at(sim.actors[FOE].position + Vector3(0, 1.2, 0))
	t.check(_view._aim["target"] == 0, "nor aimed at")
	_put(hero.id, Vector3(3, 0, 5), Vector3(5, 0, 5))
	await _until(func() -> bool: return _view._hud._dark.visible)
	t.check(tome.blinds() and _view._hud._dark.visible and _view._hud._dark.color.a < 0.9, "inside there is only haze, not night")
	_put(hero.id, Vector3(-6, 0, 5), Vector3(5, 0, 5))
	sim.Powers.end_concentration(sim, hero, "")
	await _until(func() -> bool: return tome._zones.is_empty() and _view.figures[FOE].visible and not _view._hud._dark.visible)
	t.check(tome._zones.is_empty() and _view.figures[FOE].visible, "and it lifts with the spell")

	_give(hero, "mirror_image")
	sim.command(hero.id, "spell", {"id": "mirror_image", "target": 0, "aim": hero.position})
	await _until(func() -> bool: return tome._ghosts.size() == 1)
	await _frames(4)
	var figure: Node = _view.figures[hero.id]
	t.check(tome._ghosts.size() == 1 and tome._ghosts.values()[0]["all"].size() == 3 and figure.echoes.size() == 3, "three reflections stand around and repeat every move")
	figure.swing()
	t.check(figure.echoes.all(func(ghost: Node) -> bool: return ghost._motion.playing() == figure._motion.playing()), "they strike together")
	sim.charms[0]["left"] = 1
	await _until(func() -> bool: return figure.echoes.size() == 1)
	t.check(figure.echoes.size() == 1, "a broken one is gone")
	Rules._end(sim, sim.charms[0], "spent")
	await _until(func() -> bool: return tome._ghosts.is_empty())
	t.check(tome._ghosts.is_empty() and figure.echoes.is_empty(), "and so are all when it ends")

	_give(hero, "fly")
	t.check(sim.command(hero.id, "spell", {"id": "fly", "target": FRIEND, "aim": hero.position}) == "", "wings for a friend")
	await _until(func() -> bool: return _view.figures[FRIEND]._body.position.y > 0.25)
	t.check(_view.figures[FRIEND]._body.position.y > 0.25 and tome._worn.size() == 1 and tome._badges.has(FRIEND), "he hangs above the floor with wings and a sign over the head")
	t.check("полёт" in ", ".join(tome.words(FRIEND)), "and the words under the sight say so")
	sim.Powers.end_concentration(sim, hero, "")
	await _until(func() -> bool: return tome._worn.is_empty() and _view.figures[FRIEND]._body.position.y < 0.05)
	t.check(tome._worn.is_empty() and tome._badges.is_empty() and _view.figures[FRIEND]._body.position.y < 0.05, "and stands again when it is over")

	_give(hero, "enlarge")
	_put(FOE, Vector3(-1, 0, 5), Vector3(-6, 0, 5))
	await _frames(8)
	sim.dice._queue.clear()
	sim.dice.script_faces([2])
	t.check(sim.command(hero.id, "spell", {"id": "enlarge", "target": FOE, "aim": hero.position}) == "", "a foe is told to shrink")
	await _until(func() -> bool: return _view.figures[FOE]._body.scale.x < 0.8)
	t.check(_view.figures[FOE]._body.scale.x < 0.8, "a foe made smaller is smaller (%.2f)" % _view.figures[FOE]._body.scale.x)
	sim.Powers.end_concentration(sim, hero, "")
	_give(hero, "blink")
	sim.command(hero.id, "spell", {"id": "blink", "target": 0, "aim": hero.position})
	hero.away_until = sim.tick + 40
	await _until(func() -> bool: return not _view.figures[hero.id].visible)
	t.check(not _view.figures[hero.id].visible, "nobody is seen while in the other world")
	await _until(func() -> bool: return _view.figures[hero.id].visible)
	t.check(_view.figures[hero.id].visible, "and comes back")
	Rules._end(sim, sim.charms[0], "gone")

	# A figure that is rebuilt puts its magic on again.
	_give(hero, "mage_armor")
	sim.command(hero.id, "spell", {"id": "mage_armor", "target": 0, "aim": hero.position})
	await _until(func() -> bool: return tome._worn.size() == 1)
	var first: int = tome._worn.values()[0]["node"].get_instance_id()
	_view.figures[hero.id].queue_free()
	_view.figures.erase(hero.id)
	await _until(func() -> bool: return _view.figures.has(hero.id) and tome._worn.size() == 1 and tome._worn.values()[0]["node"].get_instance_id() != first)
	t.check(tome._worn.size() == 1 and is_instance_valid(tome._worn.values()[0]["node"]) and _view.figures[hero.id].is_ancestor_of(tome._worn.values()[0]["node"]), "a new body wears the same magic")
	sim.game_master("lobby", {})
	await _until(func() -> bool: return sim.charms.is_empty() and tome._worn.is_empty())
	t.check(tome._worn.is_empty() and tome._zones.is_empty() and tome._badges.is_empty(), "another scene begins without yesterday's magic")
	await _leave()
	t.groups_done += 1


## Sleet over a fire: before the cast the hint names whose flame goes out, and the server
## puts out exactly those.
func _smothered(port: int) -> void:
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	var hero := _scene("wizard")
	var tome := _tome()
	var rope := Vector3(C.ROPE_POINT.x, 0, C.ROPE_POINT.z)
	if not sim.actors.has(FRIEND):
		sim.add_hero(FRIEND, "fighter")
	sim.friendly_fire = false
	Settings.pages["wizard"] = {"keys": ["sleet_storm"], "picks": {}}
	# How far from the middle the rope hangs, and whether the friend burns inside or out.
	for case: Array in [[2.0, 3.0], [2.0, 6.6], [6.6, 3.0], [6.6, 6.6]]:
		for charm: Dictionary in sim.charms.duplicate():
			Rules._end(sim, charm, "test")
		sim.Powers.end_concentration(sim, hero, "choice")
		sim.dice._queue.clear()
		var middle := rope + Vector3(case[0], 0, 0)
		_put(hero.id, _outlook(middle), middle)
		_put(FRIEND, _outlook(middle, case[1], hero.position), middle)
		_put(FOE, _outlook(middle, 4.0, hero.position), middle)
		_give(hero, "sleet_storm")
		sim.actors[FRIEND].ablaze = sim.tick + 9000
		sim.actors[FOE].ablaze = 0
		sim.burn_at = sim.tick + 9000
		await _until(func() -> bool: return tome.keys(_view.hero())[0] == "sleet_storm" and _view.client.snap.get("burning", false) and _view.figures.has(FRIEND) and _view.figures[FRIEND].data.get("ablaze", false) \
			and [hero.id, FRIEND, FOE].all(func(id: int) -> bool: return _view.figures[id].position.distance_to(sim.actors[id].position) < 0.1))
		await _point_at(middle + Vector3(0, 0.02, 0))
		_down(KEY_7)
		await _frames(8)
		var note := str(_view._shown.get("note", ""))
		var words := note.get_slice("погаснет: ", 1) if "погаснет: " in note else ""
		var aim: Vector3 = _view._shown.get("aim", Vector3.INF)
		t.check(aim.distance_to(middle) < 0.3 and _view._shown.get("reason", "?") == "", "sleet is aimed at the floor: %s" % [_view._shown])
		_up(KEY_7)
		await _until(func() -> bool: return not sim.charms.is_empty())
		await _frames(6)
		var out_rope: bool = sim.burn_at == 0
		var out_friend: bool = sim.actors[FRIEND].ablaze == 0
		t.check(sim.charms.size() == 1 and out_rope == (case[0] < 6.0) and out_friend == (case[1] < 6.0), "%s: the rope %s, the friend %s" % [case, out_rope, out_friend])
		t.check(("верёвка" in words) == out_rope and (str(sim.actors[FRIEND].stats["name"]) in words) == out_friend and str(sim.actors[FOE].stats["name"]) not in words, "%s: the hint has said the same: %s" % [case, note])
		if out_rope:
			t.check(await _until(func() -> bool: return "Верёвка больше не горит" in "\n".join(_view._hud._lines)), "and the log tells of it")
	await _leave()
	t.groups_done += 1


## A free place so far from the point that sees it, and not on the line of whoever aims there.
func _outlook(middle: Vector3, far := 7.5, aiming := Vector3.INF) -> Vector3:
	var sim: Node = _server.sim
	for i in 24:
		var spot := middle + Vector3(far, 0, 0).rotated(Vector3.UP, i * TAU / 24)
		if absf(spot.x) > C.ARENA_HALF_X - 1.0 or absf(spot.z) > C.ARENA_HALF_Z - 1.0 or not Map.walkable(spot.x, spot.z) \
				or not sim.line_clear(spot + Vector3(0, 1.6, 0), middle + Vector3(0, 0.1, 0)):
			continue
		if aiming.is_finite() and (aiming - middle).angle_to(spot - middle) < 0.6:
			continue
		return spot
	t.check(false, "nowhere to stand %.1f m from %s" % [far, middle])
	return middle
