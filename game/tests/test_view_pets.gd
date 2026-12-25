extends "res://tests/test_view_grimoire.gd"
## Companions in a real window over real sockets. What the key promises is compared with
## what the server does, in every case at once: call, order, refusal. Then the birds that
## sit and circle, the saddle that carries, the picture from a familiar's eyes.

const Following := preload("res://core/pets.gd")
const Pets := preload("res://sim/pets.gd")
const PetsView := preload("res://view/pets_view.gd")
const Sfx := preload("res://view/sfx.gd")
const CENTRE := Vector3(-3, 0, 5)


func _drawn() -> void:
	var sfx := Sfx.new()
	t.root.add_child(sfx)
	var mute: Array = PetsView.VOICES.values().filter(func(line: Array) -> bool: return not sfx._streams.has(line[0]))
	sfx.queue_free()
	t.check(mute.is_empty() and Following.KINDS.keys().all(func(kind: String) -> bool: return kind == "familiar" or PetsView.VOICES.has(kind)) and Following.FORMS.keys().all(func(form: String) -> bool: return PetsView.VOICES.has(form)), "everybody who comes has a voice: %s" % [mute])
	t.check(G.ALL.keys().filter(func(id: String) -> bool: return PetsView.calls(id)).all(func(id: String) -> bool: return PetsView.ORDERS.has(id)), "the page tells the orders of each")
	t.groups_done += 1


func _parts(port: int) -> void:
	await _bird(port)
	await _horse(port)
	await _bones(port)


func _ready_again(hero: Node) -> void:
	hero.attack_ready_at = 0
	hero.bonus_ready_at = 0
	hero.slot_lock_until = 0


## What the screen promises and what the server answers to the very same press.
func _both(id: String, aim: Dictionary, alt := false) -> Array:
	var sim: Node = _server.sim
	var hero: Node = sim.actors[_client.seat]
	var state: Dictionary = _view.hero()
	var full := NOBODY.duplicate()
	full.merge(aim, true)
	var number: int = _tome().keys(state).find(id) + GrimoireView.FIRST
	var shown: Dictionary = _view._place(number, alt, full, hero.yaw)
	_ready_again(hero)
	var said: String = sim.command(hero.id, "spell", {"id": id, "alt": alt, "target": int(shown.get("target", 0)), "aim": shown["aim"], "yaw": hero.yaw, "pick": _tome().pick(state, id), "rope": false, "brace": ""})
	return [shown, said]


func _alike(both: Array, words: String, fits: bool, what: String) -> void:
	var shown: Dictionary = both[0]
	t.check((shown["reason"] == "") == (both[1] == "") and (both[1] == "") == fits, "%s: the same yes or no: «%s» and «%s»" % [what, shown["reason"], both[1]])
	t.check(words in (shown["note"] if fits else shown["reason"]), "%s: and says why: «%s» «%s»" % [what, shown["note"], shown["reason"]])


func _settled(ids: Array) -> void:
	await _until(func() -> bool: return ids.all(func(id: int) -> bool: return _view.figures.has(id) and _view.figures[id].data["pos"].distance_to(_server.sim.actors[id].position) < 0.15))


func _bird(port: int) -> void:
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	var hero := _scene("wizard")
	var tome := _tome()
	var me: int = hero.id
	var bird := Following.KINDS["familiar"]["ids"] as int + me
	_put(me, CENTRE, Vector3(5, 0, 5))
	_put(FOE, Vector3(4, 0, 5), Vector3(-4, 0, 5))
	_give(hero, "find_familiar")
	hero.studied.append("shocking_grasp")
	hero.sealed = false
	Settings.pages["wizard"] = {"keys": ["find_familiar", "shocking_grasp"], "picks": {"find_familiar": "owl"}}
	await _until(func() -> bool: return tome.keys(_view.hero())[0] == "find_familiar" and tome.pick(_view.hero(), "find_familiar") == "owl")
	await _settled([me, FOE])
	var slots: Array = hero.slots.duplicate()
	# The first press through the keyboard and the socket.
	_press(KEY_7)
	await _until(func() -> bool: return _view.figures.has(bird))
	t.check(sim.actors.has(bird) and hero.slots == slots, "the key calls the bird, and the ritual spends no slot")
	await _until(func() -> bool: return "Приказ: сова" in _view._hud._abilities.text)
	t.check("Приказ: сова" in _view._hud._abilities.text and "Поиск фамильяра" not in _view._hud._abilities.text, "the key has a new name: " + _view._hud._abilities.text)
	t.check("Сова  1/1 · рядом" in "\n".join(_view._pets.resources(_view.hero(), _view._estimated_tick())), "and the panel tells how it is")
	var figure: Node = _view.figures[bird]
	await _until(func() -> bool: return figure._air != Vector3.INF and figure.away_from_perch() < 0.1 and not figure.aloft) # it is drawn from its first frame on
	t.check(not figure.aloft and figure._air.y > hero.position.y + 1.2 and _view.figures[me].position.distance_to(figure._air) < 1.8, "it sits on the shoulder, not on the floor: %s" % [figure._air])
	await _point_at(figure._air)
	t.check(_view._aim["ally"] != bird, "and is not aimed at by accident")
	# Every order in turn: the promise and the deed.
	_alike(_both("find_familiar", {"target": FOE}), "мешать", true, "at a foe")
	t.check(sim.actors[bird].order == "attack" and sim.actors[bird].quarry == FOE, "it flies at the guard")
	_alike(_both("find_familiar", {"aim": CENTRE + Vector3(5, 0.05, 3)}), "туда и ждать", true, "at the floor")
	t.check(sim.actors[bird].order in ["go", "stay"], "it goes there: " + sim.actors[bird].order)
	_alike(_both("find_familiar", {"aim": Vector3(500, 0, 0)}), "ближе 36 м", false, "at the sky")
	await _until(func() -> bool: return figure.data["order"] in ["go", "stay"])
	_alike(_both("find_familiar", {"aim": CENTRE + Vector3(1, 0.05, 0)}), "ко мне", true, "at one's own feet")
	await _until(func() -> bool: return figure.data["order"] == "heel")
	_alike(_both("find_familiar", {"aim": CENTRE + Vector3(1, 0.05, 0)}), "уже рядом", true, "at the feet again")
	t.check(sim.actors.has(bird) and sim.actors[bird].order == "heel", "back to the shoulder, and nobody hides it by mistake")
	# The same said aloud.
	t.check("familiar_eyes" in _view.quick_spells() and "steed_heel" not in _view.quick_spells(), "orders are heard while he is here: %s" % [_view.quick_spells()])
	var full := NOBODY.duplicate()
	full.merge({"target": FOE, "aim": sim.actors[FOE].position}, true)
	_view.perform("familiar_attack", false, full, 0.0)
	await _until(func() -> bool: return sim.actors[bird].order == "attack")
	t.check(sim.actors[bird].order == "attack" and sim.actors[bird].quarry == FOE, "«Помощник, отвлеки»")
	full.merge({"target": 0, "aim": CENTRE + Vector3(3, 0.05, 2)}, true)
	_view.perform("familiar_go", false, full, 0.0)
	await _until(func() -> bool: return sim.actors[bird].order != "attack")
	t.check(sim.actors[bird].order in ["go", "stay"], "«Помощник, туда»: " + sim.actors[bird].order)
	_view.perform("familiar_heel", false, full, 0.0)
	await _until(func() -> bool: return sim.actors[bird].order == "heel")
	t.check(sim.actors[bird].order == "heel", "«Помощник, ко мне»")
	# Its eyes.
	await _settled([bird, FOE])
	var eyes := _both("find_familiar", {}, true)
	_alike(eyes, "смотреть его глазами", true, "with Shift")
	await _until(func() -> bool: return _view._pets._box != null and _view._pets._box.visible)
	t.check(_view._pets._box.visible and "сова" in (_view._pets._box.get_meta("title") as Label).text and _view._pets._screen.world_3d == _view.get_world_3d(), "a small picture of the same world opens")
	hero.eyes_until = 0
	await _until(func() -> bool: return not _view._pets._box.visible)
	t.check(not _view._pets._box.visible and _view._pets._screen.render_target_update_mode == SubViewport.UPDATE_DISABLED, "and closes, and is not drawn in vain")
	# A touch through it.
	_both("find_familiar", {"target": FOE})
	await _until(func() -> bool: return sim.actors[bird].flat_distance(sim.actors[FOE].position) < 1.4 and _view.figures[bird].data["pos"].distance_to(sim.actors[bird].position) < 0.2)
	var touch := _both("shocking_grasp", {"target": FOE, "aim": sim.actors[FOE].position + Vector3(0, 1, 0)})
	t.check(touch[0]["reason"] == "" and touch[1] == "", "seven metres away, and a touch reaches through the bird: «%s» «%s»" % touch.map(func(part: Variant) -> String: return part if part is String else part["reason"]))
	await _until(func() -> bool: return float(figure.data["reaction_ready"]) > _view._estimated_tick())
	_alike(_both("shocking_grasp", {"target": FOE, "aim": sim.actors[FOE].position + Vector3(0, 1, 0)}), "коснуться", false, "its reaction is spent")
	# Circling over the guard's head, then away behind the edge of the world and back.
	await _until(func() -> bool: return figure._air.y - sim.actors[FOE].position.y > 1.4 and figure.aloft)
	t.check(figure.aloft and figure._air.y - sim.actors[FOE].position.y > 1.4, "it circles over the head of the guard: %s" % [figure._air])
	_alike(_both("find_familiar", {"ally": bird, "aim": Vector3(3, 0.05, 4)}), "спрятать", true, "at the bird itself")
	t.check(not sim.actors.has(bird) and hero.pocket == "owl", "it is out of the world")
	await _until(func() -> bool: return "familiar_heel" not in _view.quick_spells())
	t.check("familiar_heel" not in _view.quick_spells(), "and hears nothing there")
	await _until(func() -> bool: return not _view.figures.has(bird))
	_alike(_both("find_familiar", {"aim": CENTRE}), "Вернуть из-за грани", true, "called from there")
	await _until(func() -> bool: return _view.figures.has(bird))
	_alike(_both("find_familiar", {"aim": CENTRE + Vector3(0.5, 0.05, 0)}, true), "спрятать", true, "Shift at one's own feet")
	t.check(not sim.actors.has(bird), "hides it as well")
	await _until(func() -> bool: return not _view.figures.has(bird) and "Вернуть: сова" in _view._hud._abilities.text)
	t.check("Вернуть: сова" in _view._hud._abilities.text, "the key brings it back now")
	_alike(_both("find_familiar", {"aim": CENTRE}), "Вернуть из-за грани", true, "from the pocket")
	await _until(func() -> bool: return _view.figures.has(bird))
	t.check(sim.actors.has(bird) and hero.slots == slots, "and it is here again, for nothing")
	# Another shape, only while it is calm.
	Settings.pages["wizard"]["picks"]["find_familiar"] = "cat"
	await _until(func() -> bool: return tome.pick(_view.hero(), "find_familiar") == "cat" and tome.book().get("calm", false))
	await _settled([bird])
	_alike(_both("find_familiar", {"aim": CENTRE}), "Сменит: сова", true, "another shape")
	await _until(func() -> bool: return _view.figures.has(bird) and _view.figures[bird].look == "cat")
	t.check(_view.figures[bird].look == "cat" and sim.actors[bird].look == "cat", "a cat sits where the owl was")
	await _tall_rider(hero)
	await _leave()
	t.groups_done += 1


## Enlarge at a friend in the saddle and at the same friend on foot.
func _tall_rider(hero: Node) -> void:
	var sim: Node = _server.sim
	_give(hero, "enlarge")
	Settings.pages["wizard"]["keys"] = ["enlarge"]
	sim.add_hero(FRIEND, "paladin")
	var rider: Node = sim.actors[FRIEND]
	var steed: Node = Pets.make(sim, rider, "steed", "celestial")
	rider.position = CENTRE + Vector3(3, 0, 0)
	steed.position = rider.position
	steed.rider = FRIEND
	rider.mount = steed.id
	rider.measure()
	await _until(func() -> bool: return _tome().keys(_view.hero())[0] == "enlarge" and _view.figures.has(FRIEND) and int(_view.figures[FRIEND].data["mount"]) == steed.id)
	await _settled([FRIEND])
	var slots: Array = hero.slots.duplicate()
	var both := _both("enlarge", {"ally": FRIEND, "aim": rider.at_height(1.0)})
	_alike(both, "В седле не вырасти", false, "enlarge, a rider")
	t.check(both[0]["reason"].ends_with("\n" + both[1]) and hero.slots == slots, "in the same words, and no slot is spent")
	Pets.unseat(sim, rider, false)
	await _until(func() -> bool: return int(_view.figures[FRIEND].data["mount"]) == 0)
	await _settled([FRIEND])
	_alike(_both("enlarge", {"ally": FRIEND, "aim": rider.at_height(1.0)}), rider.stats["name"], true, "enlarge, the same friend on foot")
	t.check(rider.large_until > sim.tick, "he grows")
	sim.remove_hero(FRIEND)


## A key the window polls, not one it is told about.
func _hold(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _horse(port: int) -> void:
	await _join("paladin", "herocode", port)
	var sim: Node = _server.sim
	var hero := _scene("paladin")
	var tome := _tome()
	var me: int = hero.id
	var id := Following.KINDS["steed"]["ids"] as int + me
	_put(me, CENTRE, Vector3(5, 0, 5))
	_put(FOE, Vector3(4, 0, 5), Vector3(-4, 0, 5))
	_ready_again(hero)
	Settings.pages["paladin"] = {"keys": ["find_steed"], "picks": {"find_steed": "celestial"}}
	await _until(func() -> bool: return tome.keys(_view.hero())[0] == "find_steed" and tome.pick(_view.hero(), "find_steed") == "celestial")
	await _settled([me, FOE])
	_alike(_both("find_steed", {"aim": Vector3(9, 0.05, 5)}), "Слишком далеко", false, "too far to stand a horse")
	var slots: Array = hero.slots.duplicate()
	var call := _both("find_steed", {"aim": CENTRE + Vector3(0, 0.05, 2.5)})
	_alike(call, "без ячейки", true, "the first one of the day")
	t.check(hero.slots == slots, "free indeed")
	await _until(func() -> bool: return _view.figures.has(id))
	sim.actors[id].order = "stay"
	_put(me, sim.actors[id].position + Vector3(1.4, 0, 0), sim.actors[id].position)
	await _settled([me, id])
	t.check("в седло" in _view._pets.prompt(_view.hero()), "the hint offers the saddle: " + _view._pets.prompt(_view.hero()))
	_press(KEY_E)
	await _until(func() -> bool: return _view.hero().get("mount", 0) == id)
	var steed: Node = _view.figures[id]
	var rider: Node = _view.figures[me]
	await _frames(4)
	t.check(hero.mount == id and rider.saddle > 0.5 and rider.steed == steed and steed.position.distance_to(rider.position) < 0.02, "the rider sits on it, and both are drawn at one place")
	t.check(_view._predictor.body.mount == id and absf(_view._predictor.body.tall - hero.tall) < 0.01, "the forecast knows how tall one is in the saddle")
	t.check(_view._pets.underfoot(steed), "one's own steed is not in the way of the sight")
	t.check("под седлом" in "\n".join(_view._pets.resources(_view.hero(), _view._estimated_tick())), "the panel knows too")
	# Riding is the same on both sides of the wire.
	var from: Vector3 = hero.position
	_view._yaw = -PI / 2
	_hold(KEY_W, true)
	var gap := 0.0
	for i in 40:
		await _frames(1)
		gap = maxf(gap, steed.position.distance_to(rider.position))
	_hold(KEY_W, false)
	t.check(gap < 0.05, "the steed never lags behind its rider: %.3f" % gap)
	await _frames(20)
	t.check(rider.position.distance_to(hero.position) < 0.3, "and the forecast agrees with the server: %.2f from %s" % [rider.position.distance_to(hero.position), from])
	_alike(_both("find_steed", {"target": FOE}), "поводьев", false, "a ridden steed is led by the reins")
	await _reined(hero)
	rider = _view.figures[me] # the species has changed, the figure was made anew
	hero.hp = 20
	await _until(func() -> bool: return _view.hero()["hp"] == 20)
	_alike(_both("find_steed", {}, true), "2d8", true, "its gift")
	t.check(hero.hp > 20, "heals the rider")
	await _until(func() -> bool: return _view.hero().get("steed_gift", false))
	_alike(_both("find_steed", {}, true), "после долгого отдыха", false, "once a day")
	hero.channel_until = 0
	_press(KEY_E)
	await _until(func() -> bool: return _view.hero().get("mount", 0) == 0)
	await _frames(3)
	t.check(hero.mount == 0 and rider.saddle == 0.0 and rider.steed == null and not steed.predicted, "down again, each on its own legs")
	await _settled([me, id])
	_put(me, sim.actors[id].position + Vector3(2.0, 0, 0), Vector3(5, 0, 5))
	await _settled([me])
	_alike(_both("find_steed", {"target": FOE}), "бить", true, "without a rider it fights")
	t.check(sim.actors[id].order == "attack", "at the guard")
	await _no_seat(hero, sim.actors[id])
	await _touch(hero, sim.actors[id])
	await _leave()
	t.groups_done += 1


## What does not go with a saddle: the panel warns, and the key gets the words of the server.
func _reined(hero: Node) -> void:
	var sim: Node = _server.sim
	for row: Array in [["halfling", "", "hide"], ["goliath", "stone", "large"]]:
		hero.kin = row[0]
		hero.line = row[1]
		hero.measure()
		hero.kin_used = {}
		_ready_again(hero)
		await _until(func() -> bool: return _view.hero().get("kin", "") == row[0])
		while _view._blood.gift(_view.hero()) != row[2]:
			_press(KEY_G, true)
		t.check("не верхом" in "\n".join(_view._blood.resources(_view.hero(), float(sim.tick))), "%s: the panel says it is not for a rider" % row[2])
		var said: Array = []
		var hear := func(ok: bool, reason: String) -> void: said.append("yes" if ok else reason)
		_client.command_answered.connect(hear)
		_press(KEY_G)
		await _until(func() -> bool: return not said.is_empty())
		_client.command_answered.disconnect(hear)
		t.check(said == [Following.reins(int(_view.hero()["mount"]), row[2])] and hero.mount != 0 and hero.hidden == 0 and hero.large_until == 0, "%s: the key is answered: %s" % [row[2], said])
	hero.kin = ""
	hero.line = ""
	hero.measure()
	await _until(func() -> bool: return _view.hero().get("kin", "") == "")


## Beside the steed, but with no way into the saddle: the line on the screen and the answer of
## the server are the same words.
func _no_seat(hero: Node, steed: Node) -> void:
	var sim: Node = _server.sim
	for row: Array in [["", 0], ["large_until", 99999], ["grappling", FOE]]:
		steed.order = "stay"
		steed.goal = steed.position
		_put(hero.id, steed.position + Vector3(1.4, 0, 0), steed.position)
		if row[0] != "":
			hero.set(row[0], row[1])
		_ready_again(hero)
		await _until(func() -> bool: return _view.hero()["grappling"] == hero.grappling and _view.hero().get("large", 0) == hero.large_until and _view.hero()["pos"].distance_to(hero.position) < 0.01)
		var line: String = _view._pets.prompt(_view.hero())
		var said: String = sim.command(hero.id, "use", {})
		hero.channel_until = 0
		t.check("в седло:" in line and said == "" if row[0] == "" else line == said and said != "", "%s: the screen «%s», the server «%s»" % [row[0], line, said])
		if row[0] != "":
			hero.set(row[0], 0)
	await _until(func() -> bool: return _view.hero()["grappling"] == 0 and _view.hero().get("large", 0) == 0)


## The healing touch, whoever stands where: the hint names the one the server heals or says
## what the server says.
func _touch(hero: Node, steed: Node) -> void:
	var sim: Node = _server.sim
	sim.add_hero(FRIEND, "fighter")
	sim.add_hero(ROGUE, "rogue")
	var friend: Node = sim.actors[FRIEND]
	var rogue: Node = sim.actors[ROGUE]
	steed.order = "stay"
	steed.quarry = 0
	steed.position = CENTRE
	steed.goal = CENTRE
	# what it is, where the friend stands, wounds of the friend, the hero and the rogue, pointed at, the answer, who is healed
	for row: Array in [
			["nobody is hurt", Vector3(1.4, 0, 0), 0, 0, 0, 0, "Лечить некого", 0],
			["the one pointed at is whole", Vector3(1.4, 0, 0), 0, 5, 0, FRIEND, "и так без ран", 0],
			["the hurt one is far", Vector3(4.0, 0, 0), 20, 0, 0, 0, "Лечить некого", 0],
			["pointed at, but far", Vector3(4.0, 0, 0), 20, 5, 0, FRIEND, "Лечить некого", 0],
			["too high", Vector3(1.4, 1.3, 0), 20, 0, 0, FRIEND, "Лечить некого", 0],
			["too high, another is near", Vector3(1.4, 1.3, 0), 20, 5, 0, 0, "лечит", hero.id],
			["the worst wound of three", Vector3(1.4, 0, 0), 20, 5, 6, 0, "лечит", FRIEND],
			["the one pointed at, not the worst", Vector3(1.4, 0, 0), 20, 5, 6, ROGUE, "лечит", ROGUE],
			["the steed is pointed at", Vector3(1.4, 0, 0), 0, 5, 0, steed.id, "лечит", hero.id],
			["like wounds", Vector3(1.4, 0, 0), 6, 0, 6, 0, "лечит", FRIEND]]:
		for actor: Node in [hero, friend, rogue]:
			actor.hp = actor.max_hp
		friend.hp -= row[2]
		hero.hp -= row[3]
		rogue.hp -= row[4]
		_put(hero.id, CENTRE + Vector3(-1.4, 0, 0), CENTRE)
		_put(ROGUE, CENTRE + Vector3(0, 0, 1.4), CENTRE)
		friend.position = CENTRE + row[1]
		hero.steed_gift = false
		var before := {}
		for actor: Node in [hero, friend, rogue]:
			before[actor.id] = actor.hp
		await _until(func() -> bool: return not _view.hero()["steed_gift"] and [hero, friend, rogue, steed].all(func(actor: Node) -> bool: return _view.figures.has(actor.id) and _view.figures[actor.id].data["hp"] == actor.hp and _view.figures[actor.id].data["pos"].distance_to(actor.position) < 0.01))
		var both := _both("find_steed", {"ally": row[5]}, true)
		_alike(both, row[6], row[7] != 0, "touch, " + row[0])
		var healed := [hero, friend, rogue].filter(func(actor: Node) -> bool: return actor.hp > before[actor.id]).map(func(actor: Node) -> int: return actor.id)
		t.check(healed == ([] if row[7] == 0 else [row[7]]) and hero.steed_gift == (row[7] != 0), "touch, %s: healed %s" % [row[0], healed])
		if row[7] != 0:
			t.check(both[0]["target"] == row[7] and ("лечит: " + sim.actors[row[7]].stats["name"]) in both[0]["note"], "touch, %s: the hint has named him: %s" % [row[0], both[0]["note"]])
	# A steed that cannot act says so before the key is let go.
	hero.steed_gift = false
	hero.hp = 5
	sim.game_master("afflict", {"id": steed.id, "kind": "stunned", "seconds": 60})
	await _until(func() -> bool: return not _view.hero()["steed_gift"] and not _view.figures[steed.id].data["ailments"].is_empty())
	_alike(_both("find_steed", {}, true), "не может", false, "a stunned steed")
	sim.remove_hero(FRIEND)
	sim.remove_hero(ROGUE)


func _bones(port: int) -> void:
	await _join("wizard", "herocode", port)
	var sim: Node = _server.sim
	var hero := _scene("wizard")
	var tome := _tome()
	var me: int = hero.id
	sim._spawn_monster(OTHER, "lookout", Vector3(9, 0, -3), Vector3.ZERO)
	sim.brains.clear()
	_put(me, CENTRE, Vector3(5, 0, 5))
	_put(FOE, CENTRE + Vector3(1.6, 0, 0), CENTRE)
	_give(hero, "animate_dead")
	Settings.pages["wizard"] = {"keys": ["animate_dead"], "picks": {}}
	await _until(func() -> bool: return tome.keys(_view.hero())[0] == "animate_dead" and _view.figures.has(OTHER))
	await _settled([me, FOE])
	_alike(_both("animate_dead", {"aim": CENTRE + Vector3(1.6, 0.05, 0)}), "ни тела, ни костей", false, "a living guard is no remains")
	sim.actors[FOE].hp = 0
	sim.actors[FOE].dead = true
	await _until(func() -> bool: return _view.figures[FOE].data["dead"])
	var slots: int = hero.slots[2]
	_alike(_both("animate_dead", {"aim": CENTRE + Vector3(1.6, 0.05, 0)}), "Встанет: зомби", true, "the fallen guard")
	t.check(hero.slots[2] == slots - 1 and sim.actors.has(200 + me * 10), "a slot of the third circle: %s" % [sim.actors.keys()])
	await _until(func() -> bool: return sim.actors.values().all(func(actor: Node) -> bool: return _view.figures.has(actor.id)) and not _view.figures[FOE].visible)
	var zombie: Node = _view._pets.mine("animate_dead")[0]
	t.check(not _view.figures[FOE].visible and zombie.visible and zombie.kind == "zombie" and zombie.look == "guard", "one body lay, one body stands")
	t.check("зомби" in _view._pets.key_name("animate_dead", _view.hero()), "the key gives orders now: " + _view._pets.key_name("animate_dead", _view.hero()))
	_alike(_both("animate_dead", {"target": OTHER}), "бить", true, "at a foe")
	t.check(sim.actors[zombie.data["id"]].quarry == OTHER, "it goes")
	_alike(_both("animate_dead", {}, true), "не умеют", false, "nothing special")
	await _until(func() -> bool: return zombie.data["order"] == "attack")
	_alike(_both("animate_dead", {"target": FOE, "aim": CENTRE}), "ко мне", true, "what is dead and gone is no target")
	# Bones by the sea.
	t.check(_view._pets._bones.size() == Following.BONES.size() and _view._pets._bones.all(func(heap: Node3D) -> bool: return heap.visible), "bones lie in the yard")
	_put(me, Following.BONES[0] + Vector3(0, 0, 1.6), Following.BONES[0])
	await _settled([me])
	hero.refill()
	await _until(func() -> bool: return _view.hero()["slots"][2] > 0)
	_alike(_both("animate_dead", {"aim": Following.BONES[0]}), "скелет с луком", true, "bones")
	await _until(func() -> bool: return _view._pets.mine("animate_dead").size() == 2 and not _view._pets._bones[0].visible)
	t.check(_view._pets.mine("animate_dead").size() == 2 and not _view._pets._bones[0].visible and _view._pets._bones[1].visible, "these are gone, the others lie")
	t.check("×2" in _view._pets.key_name("animate_dead", _view.hero()) and "Мертвецы ×2" in "\n".join(_view._pets.resources(_view.hero(), _view._estimated_tick())), "two of them now")
	await _leave()
	t.groups_done += 1
