extends "res://tests/photo.gd"
## Frames of the grimoire: every spell at the moment it is cast and a little later.
##   SHOTS=dir xvfb-run … --script res://tests/photo_book.gd -- ids=web,sleep at=0.12,0.6 eyes=no
## ids=all with cls=wizard takes what the wizard casts, part=1/2 a half of it; the other
## classes (priest, druid) add what they alone have. side=yes looks from aside. page=yes shows the book itself.

const Grimoire := preload("res://core/grimoire.gd")

var _side := Camera3D.new()


## Who casts it when the frames are taken: anybody who has it.
func _class_of(id: String) -> String:
	for kind: String in ["wizard", "priest", "druid", "sorcerer", "bard", "warlock", "paladin", "ranger"]:
		if id in Grimoire.list_of(kind):
			return kind
	return "wizard"


func _run() -> void:
	await process_frame
	main = (load("res://main.gd") as Script).new()
	root.add_child(main)
	await _wait(0.3)
	var ids: Array = Array(str(options.get("ids", "web")).split(","))
	if ids == ["all"]:
		ids = Grimoire.ALL.keys().filter(func(id: String) -> bool: return Grimoire.ALL[id]["shape"] != "auto" and _class_of(id) == options["cls"])
	var part: PackedStringArray = str(options.get("part", "1/1")).split("/")
	var share: Array = []
	for i in ids.size():
		if i % int(part[1]) == int(part[0]) - 1:
			share.append(ids[i])
	server = Server.new()
	root.add_child(server)
	var port := 20000 + randi() % 20000
	server.start(port, {"gm": "gm", "hero": "hero"})
	server.sim.guard_attacks = false
	var master: bool = options["seat"] == "gm"
	var cls: String = options["cls"] if options["cls"] != "fighter" else _class_of(share[0])
	main.join({"address": "127.0.0.1", "port": port, "code": "gm" if master else "hero", "cls": cls, "look": options["look"], "origin": "", "guise": "", "name": "Мирон", "certificate": ""})
	await _wait(0.9)
	server.sim.add_hero(5, "fighter", "Ася", str(C.LOOKS["fighter"][0][0]))
	server.sim.add_hero(4, "rogue", "Лев", str(C.LOOKS["rogue"][1][0]))
	await _wait(0.5)
	var view: Node = main._screen
	server.sim.game_master("start", {"scene": "yard"})
	server.sim.brains.clear()
	await _wait(0.5)
	if options.get("page", "no") == "yes":
		view._tome.toggle()
		await _wait(0.3)
		await _snap("page")
		view._tome.panel._choose(share[0])
		await _wait(0.3)
		await _snap("page2")
		view._tome.close()
	for id: String in share:
		var sim: Node = server.sim
		var hero: Node = sim.actors[1]
		var spell: Dictionary = Grimoire.ALL[id]
		if not sim.charms.is_empty():
			for charm: Dictionary in sim.charms.duplicate():
				Rules._end(sim, charm, "gone")
		hero.studied.assign([id])
		hero.slots.assign([4, 3, 2])
		hero.attack_ready_at = 0
		hero.bonus_ready_at = 0
		hero.slot_lock_until = 0
		hero.sealed = false
		for who: Node in sim.actors.values():
			who.prone = false
			who.lamed_until = 0
		_put(1, Vector3(-3, 0, 5.5), Vector3(4, 0, 4.5))
		var near: bool = spell.get("touch", false) and not spell["shape"] in ["ally", "allies"]
		var wide: bool = float(spell.get("radius", 0.0)) >= 6.0 and spell["shape"] != "aura" # nobody casts these at their own feet
		_put(100, Vector3(-1.2, 0, 5.2) if near else Vector3(6.5, 0, 3.8) if wide else Vector3(1.6, 0, 4.2), Vector3(-3, 0, 5))
		_put(5, Vector3(-1.7, 0, 6.6), Vector3(4, 0, 4))
		_put(4, Vector3(-1.9, 0, 3.4), Vector3(4, 0, 4))
		for friend: int in [4, 5]:
			sim.actors[friend].hp = 9
			sim.actors[friend].ailments.clear()
			sim.actors[friend].dying = friend == 5 and spell.get("dying", false)
			if sim.actors[friend].dying:
				sim.actors[friend].hp = 0
				sim.actors[friend].next_death_save = sim.tick + 99999
		if id == "lesser_restoration":
			sim.game_master("afflict", {"id": 5, "kind": "poisoned", "seconds": 60})
		sim.actors[100].hp = 44
		sim.actors[100].ailments.clear()
		view._first = options.get("eyes", "no") == "yes"
		view._distance = 4.2
		if not master:
			await _look_at(Vector3(1.0, 1.0, 4.6))
		if options.get("side", "no") == "yes" and not _side.is_inside_tree(): # a stranger who stands aside
			root.add_child(_side)
			_side.look_at_from_position(Vector3(0.2, 2.6, 10.6), Vector3(-0.7, 1.15, 4.6))
			_side.current = true
			view._hud.visible = false
		await _wait(0.35)
		sim.dice._queue.clear()
		sim.dice.script_faces([19, 3, 3, 3, 3, 3, 3, 3, 3, 3] if spell["shape"] == "bolt" else [3, 3, 3, 3, 3, 3, 3, 3, 3, 3])
		var friend_id := 5 if spell["shape"] in ["ally", "allies", "any"] else 100
		var said: String = sim.command(1, "spell", {"id": id, "alt": false, "target": friend_id, "aim": sim.actors[100].position + Vector3(0, 0.05, 0), "yaw": hero.yaw, "pick": Grimoire.pick_or_first(id, ""), "rope": false, "brace": ""})
		if said != "":
			print("%s: %s" % [id, said])
		var before := 0.0
		var shots: PackedStringArray = str(options.get("at", "0.14,0.6")).split(",")
		for i in shots.size():
			await _wait(maxf(0.01, float(shots[i]) - before))
			before = float(shots[i])
			await _snap("%s%d" % [id, i])
	_side.free()
	quit()


const Rules := preload("res://sim/grimoire.gd")
