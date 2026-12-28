extends "res://tests/test_stance.gd"
## The new way of fighting: a hero helps a friend (sim/help.gd). It takes the action; the next blow it was meant for has advantage, one and no
## more; what would help nobody is refused and costs nothing; there is none of it in the old way.

const Help := preload("res://sim/help.gd")


func run(tree: SceneTree) -> void:
	t = tree
	for classes: Array in PARTIES:
		var sim := await _party(classes)
		sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
		sim.combat = Combat.NEW
		for id in range(1, 5):
			_foe(sim, id)
			_friend(sim, id)
		if classes[0] == "fighter":
			_no(sim)
			_file(sim)
		_done(sim)
	t.groups_done += 1


## A friend on the other side of the guard.
func _with_friend(sim: Match, id: int) -> Actor:
	var hero := _alone(sim, id)
	var friend := _put(sim, id % 4 + 1, FREE + Vector3(-2.4, 0, 0), FREE)
	for one: Actor in [hero, friend]:
		one.aided_until = 0
	sim.actors[GUARD].aided_until = 0
	friend.max_hp = 200
	friend.hp = 200
	friend.hidden = 0
	return friend


func _odds(sim: Match, by: Actor) -> bool:
	return sim.Blows.foreseen(sim, by, sim.actors[GUARD], {}).advantage


func _foe(sim: Match, id: int) -> void:
	var friend := _with_friend(sim, id)
	var hero: Actor = sim.actors[id]
	var guard: Actor = sim.actors[GUARD]
	var before := _purse(hero)
	t.check(not _odds(sim, friend) and sim.command(id, "help", {"target": GUARD}) == "", "%s gets in its way" % hero.kind)
	t.check(hero.attack_ready_at == sim.tick + C.ROUND and before == _purse(hero) and _of(sim.take_events(), "aid").size() == 1, "%s: the action and nothing else, and it is told" % hero.kind)
	t.check(_odds(sim, friend) and not _odds(sim, hero), "%s: for the friend and not for himself" % hero.kind)
	t.check(sim.snapshot(false)["actors"].any(func(row: Dictionary) -> bool: return row["id"] == GUARD and row.get("aided", 0) == sim.tick + C.ROUND and row["aider"] == id), "and seen")
	_dice(sim, [15, 15, 1, 1, 1, 1])
	sim.Blows.strike(sim, friend, guard, "удар", 1, 4, 0, false)
	t.check(guard.aided_until == 0 and not _odds(sim, friend), "%s: one blow" % hero.kind)
	guard.hp = guard.max_hp
	hero.attack_ready_at = 0
	hero.hands_at = 0
	sim.command(id, "help", {"target": GUARD})
	guard.aided_until = sim.tick + 1
	sim.tick += 1
	t.check(not _odds(sim, friend), "%s: and only for a turn" % hero.kind)


func _friend(sim: Match, id: int) -> void:
	var friend := _with_friend(sim, id)
	var hero: Actor = sim.actors[id]
	var guard: Actor = sim.actors[GUARD]
	friend.position = hero.position + Vector3(0, 0, 1.2)
	t.check(sim.command(id, "help", {"target": friend.id}) == "" and friend.aided_until == sim.tick + C.ROUND, "%s helps %s" % [hero.kind, friend.kind])
	friend.position = FREE + Vector3(-2.4, 0, 0)
	t.check(_odds(sim, friend) and not _odds(sim, hero), "his next blow, at anybody")
	guard.aided_until = sim.tick + 99
	guard.aided_by = hero.id
	_dice(sim, [15, 15, 1, 1, 1, 1])
	sim.Blows.strike(sim, friend, guard, "удар", 1, 4, 0, false)
	t.check(guard.aided_until == 0 and friend.aided_until > sim.tick, "two helps are two blows")
	guard.hp = guard.max_hp
	_dice(sim, [15, 15, 1, 1, 1, 1])
	sim.Blows.strike(sim, friend, guard, "удар", 1, 4, 0, false)
	t.check(friend.aided_until == 0 and not _odds(sim, friend), "and then none")
	guard.hp = guard.max_hp


func _no(sim: Match) -> void:
	for case: Array in [["old", "Такое есть только в новом бою"], ["far", "Рядом некому и нечем помочь"], ["self", "Рядом некому и нечем помочь"], ["twice", "Его уже отвлекли"], ["alone", "Помогать некому: рядом нет товарищей"],
			["spent", BUSY], ["down", "Рядом некому и нечем помочь"], ["nobody", "Рядом некому и нечем помочь"], ["foe", "Это могут герои"]]:
		var friend := _with_friend(sim, 1)
		var hero: Actor = sim.actors[1]
		var target := GUARD
		match case[0]:
			"old":
				sim.combat = Combat.OLD
			"far":
				sim.actors[GUARD].position = FREE + Vector3(-5, 0, 0)
			"self":
				target = 1
			"twice":
				sim.command(friend.id, "help", {"target": GUARD})
			"alone":
				for id in range(2, 5):
					sim.actors[id].hp = 0
			"spent":
				hero.attack_ready_at = sim.tick + 60
			"down":
				target = friend.id
				friend.position = hero.position + Vector3(0, 0, 1.2)
				friend.hp = 0
			"nobody":
				target = 77
			"foe":
				sim.gm_body = GUARD
		var paid := hero.attack_ready_at
		var said: String = Help.lend(sim, sim.actors[GUARD], 1) if case[0] == "foe" else sim.command(1, "help", {"target": target})
		t.check(said.begins_with(case[1]) and hero.attack_ready_at == paid, "%s: \"%s\", and nothing is paid" % [case[0], said])
		sim.combat = Combat.NEW
		sim.gm_body = 0
		for id in range(2, 5):
			sim.actors[id].hp = 200


func _file(sim: Match) -> void:
	_with_friend(sim, 1)
	sim.command(1, "help", {"target": GUARD})
	var until: int = sim.actors[GUARD].aided_until
	var file := Save.capture(sim)
	sim.actors[GUARD].aided_until = 0
	sim.load_state(file)
	t.check(until > 0 and sim.actors[GUARD].aided_until == until and sim.actors[GUARD].aided_by == 1, "it goes through a file")
