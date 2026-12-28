extends "res://tests/test_heroes.gd"
## The new way of fighting, a hero nobody plays. Whoever has lost the line eludes, foes pass by and look for somebody else, a table
## without players neither wins nor loses. It is no way to hide: nothing is struck from there, whoever comes back is seen at once, and
## whoever goes and comes by turns is seen all the time. Whoever writes in the chat eludes as well, at the price of Dodge. In the old way there is none of it.

const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Brain := preload("res://sim/brain.gd")
const Finale := preload("res://core/finale.gd")
const Save := preload("res://sim/save.gd")
const Shelter := preload("res://sim/shelter.gd")
const Stance := preload("res://sim/stance.gd")
const Unaimed := preload("res://sim/unaimed.gd")
const Pets := preload("res://sim/pets.gd")
const Server := preload("res://net/server.gd")
const Client := preload("res://net/client.gd")
const Ports := preload("res://tests/ports.gd")
const View := preload("res://view/game_view.gd")

const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	await _alone_for_long()
	await _looks_for_another()
	await _weighed()
	await _comes_back()
	await _walked_through()
	await _lets_go()
	await _followers()
	await _finale()
	await _through_a_file()
	await _old()
	await _over_a_line()
	await _writes()
	await _worth_no_lie()
	await _said_by_packets()


## A fight in the yard, the guard beside the first hero and with its wits about it, everybody able to stand a lot.
func _fight(classes: Array, combat := Combat.NEW) -> Match:
	var sim := await _party(classes)
	sim.combat = combat
	for hero: Actor in sim._heroes():
		hero.refill(combat)
		hero.max_hp = 200
		hero.hp = 200
		_put(sim, hero.id, FREE + Vector3(-6, 0, 3 - 2 * hero.id))
	_put(sim, 1, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
	sim.brains[GUARD] = Brain.new()
	sim.brains[GUARD].home = guard.position + Vector3(4, 0, 0)
	await t.physics_frame
	sim.brains[GUARD].choose_target(sim, guard, sim.tick) # it stands face to face with them: in the new way it must not turn home first
	return sim


## The minute and a half a seat is kept: not touched, not lost, and the guard goes home.
func _alone_for_long() -> void:
	var sim := await _fight(["fighter"])
	var guard: Actor = sim.actors[GUARD]
	_steps(sim, 60)
	var hero: Actor = sim.actors[1]
	hero.max_hp = 40
	hero.hp = 40
	guard.windup_until = 0
	sim.away = [1]
	var seen := _steps(sim, 90 * C.TPS)
	t.check(hero.hp == 40 and _of(seen, "windup").is_empty() and sim.phase == "running", "90 s beside a guard: %d HP, %s" % [hero.hp, sim.phase])
	t.check(guard.flat_distance(sim.brains[GUARD].home) < 0.5 and sim.brains[GUARD].intent == "ждёт", "it is back on its post: " + sim.brains[GUARD].intent)
	_done(sim)
	t.groups_done += 1


## In the middle of the fight: within a second it goes for somebody else, and a raised arm still comes down.
func _looks_for_another() -> void:
	var sim := await _fight(["fighter", "wizard"])
	var hero: Actor = sim.actors[1]
	var brain: Brain = sim.brains[GUARD]
	_steps(sim, 12)
	t.check(brain.target_id == 1 and sim.actors[GUARD].windup_until > sim.tick, "the nearer one is struck at")
	sim.away = [1]
	t.check(_of(_steps(sim, C.TPS), "attack").size() == 1 and hero.hp < 200, "the blow that was coming comes")
	t.check(brain.target_id == 2, "and the next one is not for the hero nobody plays")
	hero.hp = 200
	var seen := _steps(sim, 6 * C.TPS)
	t.check(hero.hp == 200 and not _of(seen, "attack").is_empty(), "the other one is struck at: %s" % [_of(seen, "attack").size()])
	_done(sim)
	t.groups_done += 1


## What finds the hero all the same is as strong as at one who eludes, no more and no less.
func _weighed() -> void:
	var sim := await _fight(["fighter", "rogue"])
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	hero.react = "off"
	var guard: Actor = sim.actors[GUARD]
	var plain := Unaimed.foreseen(sim, guard, hero, false)
	t.check(sim.command(1, "elude", {}) == "", "eluding by hand")
	var due := Unaimed.foreseen(sim, guard, hero, false)
	hero.eluding_until = 0
	t.check(is_equal_approx(due, plain * plain) and not Shelter.covers(sim, hero), "disadvantage: %.2f of %.2f" % [due, plain])
	sim.away = [1]
	_steps(sim, 1)
	t.check(is_equal_approx(Unaimed.foreseen(sim, guard, hero, false), due), "the same of one who is away")
	for ability: String in ["dex", "wis"]:
		_dice(sim, [2, 19, 2, 2])
		t.check((sim.Powers.save(sim, hero, ability, 10)["face"] == 19) == (ability == "dex"), "the %s save" % ability)
	sim.dice._queue.clear()
	sim.gm_body = GUARD
	guard.attack_ready_at = 0
	t.check(sim.command(GUARD, "attack", {}) == "", "the master may strike")
	var blow := _of(_steps(sim, 60), "attack")
	t.check(blow.size() == 1 and blow[0]["data"]["target"] == 1 and blow[0]["data"]["chance"] == roundi(due * 100.0) and blow[0]["data"]["dis"], "at %d%%: %s" % [roundi(due * 100.0), blow])
	hero.ailments.append({"kind": "restrained", "until": sim.tick + 600, "source": GUARD, "spell": ""})
	t.check(not Stance.eludes(sim, hero), "held fast, nobody eludes")
	hero.ailments.clear()
	t.check(sim.bodies()[0]["shelter"] == "gone" and not sim.bodies()[1].has("shelter"), "and the screens are told")
	for word: String in ["gone", "back", "words", "soon"]:
		t.check(View.SHELTERS.has(word), "in words: " + word)
	_done(sim)
	t.groups_done += 1


## Seen at once; eludes until the first step or deed, or a moment. Gone once more a little later: seen for a whole turn.
func _comes_back() -> void:
	var sim := await _fight(["fighter"])
	var hero: Actor = sim.actors[1]
	var brain: Brain = sim.brains[GUARD]
	for way: String in ["blow", "step", "time"]:
		sim.sheltered.clear()
		_put(sim, 1, FREE)
		_put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
		_ready_again(hero)
		sim.away = [1]
		_steps(sim, 90)
		t.check(brain.target_id == 0 and Shelter.why(sim, hero) == "gone", way + ": gone")
		sim.away = []
		_steps(sim, 7)
		t.check(brain.target_id == 1 and Shelter.why(sim, hero) == "back" and Stance.eludes(sim, hero), way + ": back, seen, and still out of the way")
		match way:
			"blow":
				t.check(sim.command(1, "attack", {"target": GUARD, "aim": sim.actors[GUARD].eye()}) == "", "strikes at once")
			"step":
				_drive(sim, 1, Vector2(-1, 0), 1)
			"time":
				_steps(sim, Hand.BACK_TICKS - 8)
				t.check(Stance.eludes(sim, hero), "the last tick")
				_steps(sim, 2)
		t.check(not Stance.eludes(sim, hero) and Shelter.why(sim, hero) == "", way + ": over")
	# By turns: away again three seconds later, and again.
	hero.hp = 200
	for i in 2:
		sim.away = [1]
		_steps(sim, Hand.FORGET_TICKS - 1)
		t.check(brain.target_id == 1 and Stance.eludes(sim, hero), "gone again: not forgotten yet")
		_steps(sim, 8)
		t.check(brain.target_id == 0, "but in the end")
		sim.away = []
		_steps(sim, 10)
	_steps(sim, Hand.BACK_AGAIN)
	sim.away = [1]
	_steps(sim, C.TPS)
	t.check(brain.target_id == 0, "long after it is as the first time")
	_done(sim)
	t.groups_done += 1


## Nobody holds a door by being away: a foe goes straight on, and stops at the hero who is back.
func _walked_through() -> void:
	for combat: String in [Combat.NEW, Combat.OLD]:
		for away: bool in [true, false]:
			var sim := await _fight(["fighter"], combat)
			sim.brains.clear()
			var hero: Actor = sim.actors[1]
			var guard: Actor = sim.actors[GUARD]
			sim.away = [1] if away else []
			for i in 60:
				guard.wish = Vector3(-1, 0, 0)
				sim.step()
			var through: bool = guard.position.x < hero.position.x - 1.0
			t.check(through == (away and combat == Combat.NEW), "%s, away %s: from %s past %s" % [combat, away, guard.position, hero.position])
			if through: # back while it stands in the same place: neither is stuck, neither is thrown
				_put(sim, GUARD, hero.position + Vector3(0.1, 0, 0))
				await t.physics_frame
				sim.away = []
				var furthest := 0.0
				for i in 60:
					var was := guard.position
					guard.wish = Vector3(1, 0, 0)
					sim.step()
					furthest = maxf(furthest, was.distance_to(guard.position))
				t.check(guard.position.x > hero.position.x + 0.8 and furthest < 0.3, "it steps out: %s, %.2f m in a tick" % [guard.position, furthest])
				for i in 90:
					guard.wish = Vector3(-1, 0, 0)
					sim.step()
				t.check(guard.position.x > hero.position.x + 0.5, "and does not get in again: %s" % guard.position)
			_done(sim)
	t.groups_done += 1


## Nothing goes on by itself: the foe held, the lock, the blows that follow, the spell that has to be held.
func _lets_go() -> void:
	var sim := await _fight(["fighter", "priest"])
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.grappling = GUARD
	guard.grappled_by = 1
	hero.channel_kind = "don:0"
	hero.channel_until = sim.tick + 900
	hero.buffered = {"target": GUARD}
	hero.beams = {"left": 2, "until": sim.tick + 900, "kind": "ray"}
	sim.away = [1]
	_steps(sim, 1)
	t.check(hero.grappling == 0 and guard.grappled_by == 0 and hero.channel_until == 0 and hero.buffered.is_empty() and hero.beams.is_empty(), "all of it dropped")
	var priest: Actor = sim.actors[2]
	priest.conc = {"kind": "bless", "until": sim.tick + 9000, "targets": [1, 2]}
	sim.away = [2]
	var seen := _steps(sim, Hand.LETS_GO)
	t.check(priest.conc.get("kind", "") == "bless" and _of(seen, "conc_end").is_empty(), "a short break does not end a spell")
	seen = _steps(sim, 1)
	t.check(priest.conc.is_empty() and _of(seen, "conc_end").size() == 1, "a turn does")
	# Down and away: still down, and dying goes on.
	hero.hp = 0
	hero.dying = true
	hero.next_death_save = sim.tick + 10
	hero.fall_out()
	sim.away = [1]
	_dice(sim, [7, 7]) # and not a 20
	t.check(_of(_steps(sim, 20), "death_save").size() == 1 and hero.prone and not Stance.eludes(sim, hero), "whoever is dying is not saved by it")
	_done(sim)
	t.groups_done += 1


## The hound goes to its master, bites nobody and is not bitten; the word it had is good again afterwards.
func _followers() -> void:
	var sim := await _fight(["ranger", "fighter"])
	var hound: Actor = Pets.owned(sim, 1)[0]
	_put(sim, 2, FREE + Vector3(-7, 0, 2))
	hound.position = FREE + Vector3(1.2, 0, 1)
	hound.max_hp = 200
	hound.hp = 200
	hound.order = "attack"
	hound.quarry = GUARD
	t.check(not _of(_steps(sim, 90), "attack").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == hound.id).is_empty(), "it bites while it is told to")
	sim.away = [1]
	_steps(sim, 45)
	hound.hp = 200
	var brain: Brain = sim.brains[GUARD]
	var seen := _steps(sim, 90)
	t.check(_of(seen, "attack").all(func(event: Dictionary) -> bool: return event["data"]["actor"] != hound.id) and hound.hp == 200 and brain.target_id in [0, 2], "neither bites nor is struck at: %d" % brain.target_id)
	t.check(hound.flat_distance(sim.actors[1].position) < 3.0, "it lies beside its master")
	sim.away = []
	_put(sim, GUARD, FREE + Vector3(2, 0, 0))
	seen = _steps(sim, 90)
	t.check(not _of(seen, "attack").filter(func(event: Dictionary) -> bool: return event["data"]["actor"] == hound.id).is_empty(), "and goes on when the player is back")
	_done(sim)
	t.groups_done += 1


## The keeper is measured by those who play; the lantern looks for them; without anybody the clock stands, and goes on afterwards.
func _finale() -> void:
	for combat: String in [Combat.NEW, Combat.OLD]:
		var new_way: bool = combat == Combat.NEW
		var sim := await _party(["fighter", "wizard", "rogue"], "mission")
		sim.combat = combat
		sim.guard_attacks = false
		sim.away = [2]
		_steps(sim, 1)
		sim.game_master("countdown", {})
		t.check(sim.mission.odds == Finale.odds(2 if new_way else 3, combat), "%s: the odds: %s" % [combat, sim.mission.odds])
		for hero: Actor in sim._heroes():
			hero.max_hp = 500
			hero.hp = 500
			_put(sim, hero.id, Map.ring_point(180.0 + 30.0 * hero.id))
		sim.brains.clear()
		for number in 3:
			sim.Threats.start_beam(sim, number)
			var beam: Dictionary = sim.hazards.pop_back()
			var lit: Array = sim._heroes().filter(func(hero: Actor) -> bool: return sim.along(beam["from"], beam["dir"], hero.position).y < 0.2).map(func(hero: Actor) -> int: return hero.id)
			t.check((lit != [2]) if new_way else (lit == [number + 1]), "%s, beam %d: at %s" % [combat, number, lit])
		_steps(sim, C.BELL_TICKS - 1)
		sim.away = [1, 2, 3]
		var left: int = sim.mission.time_left(sim.tick)
		var seen := _steps(sim, C.FINALE_TICKS + 60)
		if new_way:
			t.check(sim.phase == "running" and sim.mission.time_left(sim.tick) == left and _of(seen, "bell").is_empty() and _of(seen, "beam_warning").is_empty(), "nobody: the clock stands at %d of %d, %s" % [sim.mission.time_left(sim.tick), left, sim.phase])
			sim.away = [1, 3]
			seen = _steps(sim, 3)
			t.check(sim.mission.time_left(sim.tick) == left - 3 and _of(seen, "bell").size() == 1, "one is back: it goes on from there")
			sim.actors[2].set_dead()
			_steps(sim, 3)
			t.check(sim.mission.time_left(sim.tick) == left - 3 and sim.phase == "running", "only a dead one is left at the table: it stands")
			for id in [1, 3]:
				sim.actors[id].set_dead()
			_steps(sim, 1)
			t.check(sim.result == "defeat", "all dead is lost, whoever is there")
		else:
			t.check(sim.result == "wreck", "the old way: " + sim.result)
		_done(sim)
	t.groups_done += 1


## On pause nothing changes; a saved game knows nothing of who was away, and finds it out again.
func _through_a_file() -> void:
	var sim := await _fight(["fighter", "wizard"])
	sim.brains[GUARD].harpoon_at = 99999 # a chain already on its way is not taken back
	sim.away = [1]
	_steps(sim, 30)
	sim.game_master("pause", {})
	sim.away = []
	_steps(sim, 5)
	t.check(sim.sheltered[1].has("gone"), "on pause nobody comes back yet")
	var file := Save.capture(sim)
	t.check(not file["match"].has("sheltered") and not file["match"].has("away"), "not in the file")
	sim.away = [1, 2]
	sim.load_state(file)
	t.check(sim.sheltered.is_empty(), "loaded: a new beginning")
	sim.game_master("pause", {})
	_steps(sim, 12)
	t.check(Shelter.why(sim, sim.actors[2]) == "gone" and sim.brains[GUARD].target_id == 0, "nobody at the table yet, and nobody is struck at")
	sim.away = [2]
	_steps(sim, 12)
	t.check(sim.brains[GUARD].target_id == 1, "the first who comes is")
	_done(sim)
	t.groups_done += 1


func _old() -> void:
	var sim := await _fight(["fighter", "ranger"], Combat.OLD)
	var hero: Actor = sim.actors[1]
	hero.grappling = GUARD
	sim.away = [1, 2]
	var seen := _steps(sim, 90)
	t.check(sim.brains[GUARD].target_id == 1 and not _of(seen, "attack").is_empty() and hero.grappling == GUARD, "struck at as before")
	t.check(sim.sheltered.is_empty() and not Stance.eludes(sim, hero) and not sim.bodies()[0].has("shelter") and not Shelter.empty(sim), "nothing of it")
	_done(sim)
	t.groups_done += 1


func _until(condition: Callable, seconds := 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await t.process_frame
	return condition.call()


## Real sockets: one who leaves, and one whose line falls silent without a word.
func _over_a_line() -> void:
	var server := Server.new()
	t.root.add_child(server)
	var port := Ports.spare()
	t.check(server.start(port, {"gm": "master-code", "hero": "hero-code"}) == OK, "the server starts")
	var clients: Array = []
	for i in 2:
		var client := Client.new()
		t.root.add_child(client)
		client.start("127.0.0.1", port, "hero-code", "fighter", "Герой%d" % (i + 1), null)
		await _until(func() -> bool: return client.seat != -1 and not client.snap.is_empty())
		clients.append(client)
	var sim: Match = server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	var brain: Brain = sim.brains[GUARD]
	var set_up := func() -> void:
		for id in [1, 2]:
			sim.actors[id].max_hp = 500
			sim.actors[id].hp = 500
		_put(sim, 1, FREE)
		_put(sim, 2, FREE + Vector3(-5, 0, 0))
		_put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
		sim.sheltered.clear()
	set_up.call()
	t.check(await _until(func() -> bool: return brain.target_id == 1), "the guard is at the first one")
	clients[0].set_process(false) # not a word more, as when the wire is pulled out
	var from: int = server._clock
	t.check(await _until(func() -> bool: return brain.target_id == 2) and sim.away == [1], "silence is enough: %s" % [sim.away])
	t.check(server._clock - from <= Server.SILENT_TICKS + 2 * C.TPS and server._seats[1]["peer"] != null, "sooner than the connection is given up: %d ticks" % [server._clock - from])
	clients[0].set_process(true)
	t.check(await _until(func() -> bool: return sim.away.is_empty()), "heard again")
	set_up.call()
	brain.target_id = 0
	brain.held_since = 0
	t.check(await _until(func() -> bool: return brain.target_id == 1), "and seen again")
	var key: String = clients[0].resume_key
	clients[0].leave()
	t.check(await _until(func() -> bool: return sim.away == [1]), "left")
	from = server._clock
	t.check(await _until(func() -> bool: return brain.target_id == 2) and server._clock - from <= C.TPS, "within a second somebody else: %d ticks" % [server._clock - from])
	var back := Client.new()
	t.root.add_child(back)
	back.start("127.0.0.1", port, "hero-code", "fighter", "Герой1", null, key)
	t.check(await _until(func() -> bool: return back.seat == 1 and not back.snap.is_empty() and sim.away.is_empty()), "back in the same body")
	_ready_again(sim.actors[1])
	var had: int = sim.actors[1].attack_ready_at
	back.send_command("attack", {"target": 0, "aim": sim.actors[1].eye() + Vector3(0, 0, 3)})
	t.check(await _until(func() -> bool: return sim.actors[1].attack_ready_at > had) and Shelter.why(sim, sim.actors[1]) == "", "strikes at once, and is out in the open")
	for client: Node in clients + [back]:
		client.leave()
		client.queue_free()
	server.queue_free()
	await t.process_frame
	t.groups_done += 1


## The first hero writes and stands; foes choose it, the blow is that of one who eludes, and nobody is asked for R.
func _writes() -> void:
	var sim := await _fight(["wizard", "fighter"])
	var hero: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	hero.asks = true
	hero.react = "first"
	var plain := Unaimed.foreseen(sim, guard, hero, false)
	guard.attack_ready_at = sim.tick + Hand.WORDS_AFTER + 10
	sim.writing = [1]
	_steps(sim, 1)
	t.check(Shelter.told(sim, hero) == "soon" and not Stance.eludes(sim, hero), "not at once")
	_steps(sim, Hand.WORDS_AFTER - 1)
	t.check(Shelter.why(sim, hero) == "" and Hand.WORDS_AFTER > Hand.windup(guard.move("attack")), "nor within the time an arm is raised")
	_steps(sim, 1)
	t.check(Shelter.why(sim, hero) == "words" and is_equal_approx(Unaimed.foreseen(sim, guard, hero, false), plain * plain), "then as with Dodge")
	t.check(sim.brains[GUARD].target_id == 1, "and is chosen as anybody")
	hero.slots = [4, 3, 2]
	hero.reaction_ready_at = 0
	var seen := _steps(sim, 90)
	var blows := _of(seen, "attack")
	t.check(not blows.is_empty() and blows.all(func(event: Dictionary) -> bool: return event["data"]["target"] == 1 and event["data"]["dis"]), "struck at with disadvantage: %d" % blows.size())
	t.check(sim.held.is_empty() and sim.snapshot(false, 1)["ask"].is_empty() and hero.slots[0] == 3 and _of(seen, "reaction").size() == 1, "nobody is asked, the rule of the class answers: %s, %d slots" % [_of(seen, "reaction"), hero.slots[0]])
	sim.writing = []
	_steps(sim, 1)
	t.check(Shelter.told(sim, hero) == "" and not Stance.eludes(sim, hero) and sim.sheltered.is_empty(), "closed: over at once")
	hero.reaction_ready_at = 0
	hero.shield_until = 0
	seen = []
	for i in 90:
		seen.append_array(_steps(sim, 1))
		if not sim.held.is_empty():
			break
	t.check(sim.held.size() == 1 and not sim.snapshot(false, 1)["ask"].is_empty(), "and asked again")
	sim.writing = [1]
	seen = _steps(sim, 2)
	t.check(sim.held.is_empty() and _of(seen, "attack").size() == 1, "begun to write in the middle of it: the blow waits no longer")
	_done(sim)
	t.groups_done += 1


## A client may say it all the time. What it does ends it, what it has spent keeps it away: never both a deed and the shelter.
func _worth_no_lie() -> void:
	var sim := await _fight(["fighter", "rogue"])
	sim.brains.clear()
	var hero: Actor = sim.actors[1]
	sim.writing = [1, 2]
	var fresh := func() -> void:
		_put(sim, 1, FREE)
		_ready_again(hero)
		hero.potions = 3
		hero.hp = 100
		hero.channel_until = 0
		_steps(sim, Hand.WORDS_AFTER + 10) # a step held before it lasts for eight ticks
		t.check(Shelter.why(sim, hero) == "words", "out of harm")
	fresh.call()
	t.check(sim.command(1, "attack", {"target": GUARD, "aim": sim.actors[GUARD].eye()}) == "" and not Stance.eludes(sim, hero), "a blow ends it")
	var out := 0
	for i in C.ROUND - 1:
		_steps(sim, 1)
		out += int(not Stance.eludes(sim, hero))
	t.check(out == C.ROUND - 1, "and there is none until the action is back: %d ticks" % out)
	_steps(sim, 1)
	t.check(Stance.eludes(sim, hero), "then there is")
	fresh.call()
	for i in 90:
		_drive(sim, 1, Vector2(0.3, 0), 1)
		out -= int(Stance.eludes(sim, hero))
	t.check(out == C.ROUND - 1, "never on the way")
	fresh.call()
	t.check(sim.command(1, "item", {"do": "nothing"}) != "" and not Stance.eludes(sim, hero), "any command ends it, refused or not")
	_steps(sim, Hand.WORDS_AFTER - 1)
	t.check(not Stance.eludes(sim, hero), "and it begins anew")
	fresh.call()
	sim.mission._channel(sim, hero, "pick:wicket", 300)
	_steps(sim, 60)
	t.check(not Stance.eludes(sim, hero) and Shelter.told(sim, hero) == "soon", "not with the hands in a lock")
	fresh.call()
	hero.prone = true
	hero.ailments.append({"kind": "stunned", "until": sim.tick + 600, "source": GUARD, "spell": ""})
	t.check(not Stance.eludes(sim, hero), "nor stunned")
	# As much as a hero who eludes by hand every turn, and no more: a blow a turn and the shelter do not go together.
	t.check(sim.command(2, "elude", {}) == "" and sim.actors[2].attack_ready_at == sim.tick + C.ROUND, "by hand it takes the action")
	sim.combat = Combat.OLD
	hero.ailments.clear()
	hero.prone = false
	_steps(sim, 90)
	t.check(not Stance.eludes(sim, hero) and hero.asks and not sim.bodies()[0].get("shelter", "") == "words", "the old way knows nothing of it")
	_done(sim)
	t.groups_done += 1


## Every packet says it, so a lost one is no matter, and one that says nothing or something else ends it.
func _said_by_packets() -> void:
	var server := Server.new()
	t.root.add_child(server)
	var port := Ports.spare()
	t.check(server.start(port, {"gm": "master-code", "hero": "hero-code"}) == OK, "the server starts")
	var client := Client.new()
	t.root.add_child(client)
	client.start("127.0.0.1", port, "hero-code", "fighter", "Лев", null)
	await _until(func() -> bool: return client.seat != -1 and not client.snap.is_empty())
	var sim: Match = server.sim
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	await _until(func() -> bool: return client.snap["phase"] == "running" and client.snap["ctl"] == sim.ctl_for(false))
	var number := [client._seq]
	server.set_physics_process(false) # step by step from here
	var steps := func(ticks: int, writes: Variant, every := 1) -> void:
		for i in ticks:
			number[0] += 1
			if i % every == 0:
				var message := {"epoch": sim.epoch, "ctl": sim.ctl_for(false), "list": [[number[0], Vector2.ZERO, 0.0, false]]}
				if writes != null:
					message["writes"] = writes
				server._input_message(1, message)
			server._physics_process(1.0 / C.TPS)
	steps.call(5, null)
	t.check(sim.writing.is_empty() and sim.sheltered.is_empty(), "nothing said")
	steps.call(Hand.WORDS_AFTER + 5, true, 7)
	t.check(sim.writing == [1] and Shelter.why(sim, sim.actors[1]) == "words", "six packets of seven lost: %s" % [sim.writing])
	for i in Server.WRITES_TICKS + 1:
		server._physics_process(1.0 / C.TPS)
	t.check(sim.writing.is_empty() and Shelter.told(sim, sim.actors[1]) == "", "silence: over")
	steps.call(40, true)
	server._input_message(1, {"epoch": sim.epoch, "ctl": sim.ctl_for(false), "list": [[number[0] + 1, Vector2.ZERO, 0.0, false]]})
	server._input_message(1, {"epoch": sim.epoch, "ctl": sim.ctl_for(false), "list": [[number[0], Vector2.ZERO, 0.0, false]], "writes": true})
	server._physics_process(1.0 / C.TPS)
	t.check(sim.writing.is_empty(), "closed, and an older packet that comes late does not open it")
	number[0] += 1
	for wrong: Variant in ["yes", 1, [true], false]:
		steps.call(2, wrong)
		t.check(sim.writing.is_empty(), "%s says nothing" % [wrong])
	client.leave()
	client.queue_free()
	server.queue_free()
	await t.process_frame
	t.groups_done += 1
