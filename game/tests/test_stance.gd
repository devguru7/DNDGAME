extends "res://tests/test_heroes.gd"
## The new way of fighting: any hero walks away from a foe without a blow after them, or does nothing but keep out of the way and
## is struck at with disadvantage. Either takes the action, once; what comes of it is told beforehand; none of it is there in the
## old way, and the abilities of a rogue and a monk that give the same are as they were.

const Ailments := preload("res://sim/ailments.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Save := preload("res://sim/save.gd")
const Tempo := preload("res://sim/tempo.gd")
const Stance := preload("res://sim/stance.gd")
const Unaimed := preload("res://sim/unaimed.gd")

const GUARD := 100
const PARTIES := [["fighter", "wizard", "rogue", "priest"], ["barbarian", "bard", "druid", "monk"], ["paladin", "ranger", "sorcerer", "warlock"]]
const FAR := Vector3(-9, 0, 6)
const HELD := "Вас что-то держит: с места не сойти"
const BUSY := "Действие этого хода уже потрачено: ещё "


func run(tree: SceneTree) -> void:
	t = tree
	for classes: Array in PARTIES:
		var sim := await _party(classes)
		sim.game_master("spawn", {"what": "lookout", "place": 1})
		sim.brains.clear()
		sim.combat = Combat.NEW
		for id in range(1, 5):
			_leaves(sim, id)
			_eludes(sim, id)
			_ends(sim, id)
		match classes[0]:
			"fighter":
				_refused(sim)
				_rogue_knows(sim)
				_surge(sim)
				_kept(sim)
			"barbarian":
				_monk_knows(sim)
				_reacts(sim)
		sim.combat = Combat.OLD
		_old_way(sim)
		_done(sim)
	t.groups_done += 1


## This hero at arm's length of the guard, whole and with everything ready; the others far away.
func _alone(sim: Match, id: int) -> Actor:
	for other: Actor in sim.actors.values():
		other.position = FAR + Vector3(0, 0, other.id % 10)
		other.wish = Vector3.ZERO
		other.ailments.clear()
		other.grappled_by = 0
		other.windup_until = 0
		_ready_again(other)
	var hero := _put(sim, id, FREE)
	hero.max_hp = 200
	hero.hp = 200
	hero.prone = false
	hero.dying = false
	hero.react = "off"
	hero.asks = true
	hero.disengage_until = 0
	hero.eluding_until = 0
	hero.patient_until = 0
	hero.reckless_until = 0
	hero.dodge_until = 0
	hero.rolled_at = 0.0
	hero.hidden = 0
	var guard := _put(sim, GUARD, FREE + Vector3(-1.2, 0, 0), FREE)
	guard.hp = guard.max_hp
	guard.sapped_until = 0
	hero.face_towards(guard.position)
	sim.held.clear()
	sim.replies.clear()
	sim.dice._queue.clear()
	sim.take_events()
	return hero


## Everything a deed may be paid with but the action.
func _purse(hero: Actor) -> Array:
	return [hero.bonus_ready_at, hero.reaction_ready_at, hero.slots.duplicate(), hero.poise, hero.sparks, hero.points, hero.verses, hero.fresh_at, hero.hp]


## Walks east until well out of reach. Whether anybody was asked anything or struck.
func _walks_off(sim: Match, hero: Actor, ticks := 24) -> bool:
	var seen := false
	for i in ticks:
		var events := _drive(sim, hero.id, Vector2(1, 0), 1)
		seen = seen or not _of(events, "reaction").is_empty() or not _of(events, "attack").is_empty() or not sim.held.is_empty() or not sim.replies.is_empty()
	return seen


## By real steps: struck without it, not with it, whether the player answers by hand or by a setting, and no longer than it lasts.
func _leaves(sim: Match, id: int) -> void:
	for asks: bool in [true, false]:
		var hero := _alone(sim, id)
		hero.asks = asks
		t.check(_walks_off(sim, hero) and sim.actors[GUARD].reaction_ready_at > 0, "%s: the guard strikes at whoever just walks away" % hero.kind)
		hero = _alone(sim, id)
		var before := _purse(hero)
		t.check(sim.command(id, "withdraw", {}) == "" and hero.attack_ready_at == sim.tick + C.ROUND and before == _purse(hero), "%s: an action and nothing else" % hero.kind)
		t.check(hero.disengage_until == sim.tick + C.CUNNING_TICKS and _of(sim.take_events(), "withdraw").size() == 1, "%s: for as long as any other, and it is told" % hero.kind)
		t.check(sim.command(id, "withdraw", {}) != "" and hero.attack_ready_at == sim.tick + C.ROUND, "%s: once" % hero.kind)
		t.check(not _walks_off(sim, hero) and sim.actors[GUARD].reaction_ready_at == 0 and hero.position.x > FREE.x + 1.0 and hero.hp == 200, "%s: away without a blow or a question" % hero.kind)
	var hero := _alone(sim, id)
	sim.command(id, "withdraw", {})
	_steps(sim, C.CUNNING_TICKS)
	t.check(_walks_off(sim, hero), "%s: three seconds later it is over" % hero.kind)


## What the server promises of a blow is what the rules give with disadvantage, and the blow is just that.
func _eludes(sim: Match, id: int) -> void:
	var hero := _alone(sim, id)
	var guard: Actor = sim.actors[GUARD]
	var lookout: Actor = sim.actors.values().filter(func(actor: Actor) -> bool: return actor.kind == "lookout")[0]
	var plain := []
	for stage in 2:
		for foe: Actor in [guard, lookout]:
			var shoots: bool = foe == lookout
			foe.position = hero.position + (Vector3(0, 0, -6) if shoots else Vector3(-1.2, 0, 0))
			var one := Hand.chance(foe.stats["attack"], Powers.armor(sim, hero), false, false)
			var due := one if stage == 0 else one * one
			var told := Unaimed.foreseen(sim, foe, hero, shoots)
			hero.hp = 200
			_dice(sim, [6, 6, 6, 6])
			var dice: Array = foe.move("attack")["dice"]
			sim.take_events()
			sim.Blows.strike(sim, foe, hero, "Удар", dice[0], dice[1], dice[2], shoots)
			var blow: Dictionary = _of(sim.take_events(), "attack")[0]["data"]
			var whole: int = 6 * int(dice[0]) + int(dice[2])
			t.check(is_equal_approx(told, due) and blow["chance"] == roundi(told * 100.0) and blow["dis"] == (stage == 1), "%s, %s, stage %d: promised %.3f of %.3f, dealt %s" % [hero.kind, foe.kind, stage, told, due, blow])
			t.check(hero.kind == "barbarian" or hero.hp == 200 - Hand.weighed(whole, due), "%s, %s, stage %d: %d of %d" % [hero.kind, foe.kind, stage, 200 - hero.hp, whole])
			plain.append(200 - hero.hp)
			guard.position = FREE + Vector3(-1.2, 0, 0)
			lookout.position = FAR
		if stage == 0:
			var before := _purse(hero)
			before[-1] = 200
			hero.hp = 200
			t.check(sim.command(id, "elude", {}) == "" and hero.attack_ready_at == sim.tick + C.ROUND and hero.eluding_until == sim.tick + C.ROUND and before == _purse(hero), "%s: an action and nothing else, until the next one" % hero.kind)
			t.check(sim.command(id, "elude", {}) == "Вы и так уклоняетесь" and hero.attack_ready_at == sim.tick + C.ROUND, "%s: once" % hero.kind)
	t.check(plain[2] < plain[0] and plain[3] < plain[1], "%s: it is worth it: %s" % [hero.kind, plain])
	# A Dexterity save is thrown twice and the better one stands; another one is not.
	for ability: String in ["dex", "wis"]:
		_dice(sim, [2, 19, 2, 2])
		var better: bool = ability == "dex"
		t.check((Powers.save(sim, hero, ability, 10)["face"] == 19) == better, "%s: the %s save" % [hero.kind, ability])
	# Whom the hero does not see they do not elude.
	Ailments.afflict(sim, hero, "blinded", GUARD, 60)
	t.check(not sim.Blows.foreseen(sim, guard, hero, {}).disadvantage, "%s: blind" % hero.kind)
	hero.ailments.clear()
	t.check(sim.Blows.foreseen(sim, guard, hero, {}).disadvantage, "%s: and seeing again" % hero.kind)


## A blow, an ability and being held end it, and so does the time; walking, rolling and what was refused do not.
func _ends(sim: Match, id: int) -> void:
	for case: String in ["walk", "roll", "refused", "settings", "attack", "bonus", "potion", "restrained", "grappled", "stunned", "dying", "time"]:
		var hero := _alone(sim, id)
		var name := "%s, %s" % [hero.kind, case]
		t.check(sim.command(id, "elude", {}) == "", name + ": begun")
		_steps(sim, 2)
		var over := true
		var why := "deed"
		match case:
			"walk":
				_drive(sim, id, Vector2(1, 0), 5)
				over = false
			"roll":
				t.check(sim.command(id, "dodge", {"dir": Vector2(1, 0)}) == "", name)
				_steps(sim, C.DODGE_TICKS)
				over = false
			"refused":
				t.check(sim.command(id, "attack", {"target": GUARD}) != "" and sim.command(id, "withdraw", {}) != "", name + ": no action is left")
				over = false
			"settings":
				sim.command(id, "react", {"mode": C.REACTIONS[hero.kind][0][0]})
				sim.command(id, "mercy", {"value": true})
				hero.mercy = false
				over = false
			"attack": # somebody has given the action back
				Tempo.hurry_main(sim, hero)
				hero.buffered = {}
				_dice(sim, [2, 2, 2, 2, 2, 2, 2, 2])
				t.check(sim.command(id, "attack", {"target": GUARD, "aim": sim.actors[GUARD].eye()}) == "", name)
			"bonus", "potion":
				hero.hp = 100
				hero.potions = 1
				if case == "bonus" and hero.kind != "fighter":
					continue
				_dice(sim, [2, 2, 2, 2, 2, 2])
				t.check(_skill(sim, id, 2 if case == "bonus" else 5, id if case == "potion" else 0) == "", name)
			"restrained":
				Ailments.afflict(sim, hero, "restrained", GUARD, 60)
				t.check(not Stance.eludes(sim, hero), name + ": at once")
				_steps(sim, 1)
				why = "held"
			"grappled":
				hero.grappled_by = GUARD
				t.check(not Stance.eludes(sim, hero), name + ": at once")
				Stance.upkeep(sim, hero)
				why = "held"
			"stunned":
				Ailments.afflict(sim, hero, "stunned", GUARD, 60)
				why = ""
			"dying":
				sim.hurt(hero, 201, false)
				why = ""
			"time":
				_steps(sim, C.ROUND - 3)
				t.check(Stance.eludes(sim, hero) and sim.command(id, "elude", {}) != "", name + ": the last tick")
				_steps(sim, 1)
				t.check(sim.command(id, "elude", {}) == "", name + ": and the next one at once")
				over = false
		hero.ailments.clear()
		hero.grappled_by = 0
		t.check(Stance.eludes(sim, hero) == not over and (hero.eluding_until > sim.tick) == not over, name + (": over" if over else ": goes on"))
		var said := _of(sim.take_events(), "elude_over").map(func(event: Dictionary) -> String: return event["data"]["why"])
		t.check(case in ["restrained", "time"] or said == ([why] if over and why != "" else []), "%s: told %s" % [name, said])


## What cannot come of it is refused with the reason, and nothing is spent.
func _refused(sim: Match) -> void:
	for kind: String in ["withdraw", "elude"]:
		for case: Array in [["busy", BUSY], ["restrained", HELD], ["grappled", HELD], ["stunned", ""], ["dying", ""], ["fear", "Страх гонит прочь"], ["pause", "Пауза"], ["prone", ""], ["work", ""]]:
			var hero := _alone(sim, 1)
			match case[0]:
				"busy":
					hero.attack_ready_at = sim.tick + 1
				"restrained", "stunned":
					Ailments.afflict(sim, hero, case[0], GUARD, 60)
				"grappled":
					hero.grappled_by = GUARD
				"dying":
					hero.dying = true
					hero.hp = 0
				"fear":
					hero.flee_until = sim.tick + 30
				"pause":
					sim.paused = true
				"prone":
					hero.prone = true
				"work":
					hero.channel_until = sim.tick + 30
			var ready := hero.attack_ready_at
			var why := sim.command(1, kind, {})
			if case[0] in ["prone", "work"]: # crawling away is leaving too; an action drops the work of the hands
				t.check(why == "" and hero.channel_until == 0, "%s, %s: %s" % [kind, case[0], why])
			else:
				t.check(why != "" and why.begins_with(case[1]) and hero.attack_ready_at == ready and hero.disengage_until == 0 and hero.eluding_until == 0, "%s, %s: %s" % [kind, case[0], why])
			sim.paused = false
			hero.flee_until = 0
			hero.dying = false
			hero.prone = false
			hero.channel_until = 0
		var guard: Actor = sim.actors[GUARD]
		_alone(sim, 1)
		sim.gm_body = GUARD
		if kind == "elude": # the way out it has: test_backing.gd
			t.check(sim.command(GUARD, kind, {}) == "Это могут герои" and guard.disengage_until == 0 and guard.eluding_until == 0 and guard.attack_ready_at == 0, "%s: not for a foe" % kind)
		sim.gm_body = 0


## The cunning action of a rogue takes the bonus action, as it did; after it the key costs nothing, for it would give nothing.
func _rogue_knows(sim: Match) -> void:
	var hero := _alone(sim, 3)
	t.check(_skill(sim, 3, 2) == "" and hero.bonus_ready_at == sim.tick + C.BONUS_TICKS and hero.attack_ready_at == 0 and hero.disengage_until == sim.tick + C.CUNNING_TICKS, "the rogue: a bonus action")
	t.check(sim.command(3, "withdraw", {}) == "Вы и так отходите: вслед не ударят" and hero.attack_ready_at == 0, "and no action on top of it")
	t.check(not _walks_off(sim, hero), "away")
	hero = _alone(sim, 3)
	sim.command(3, "withdraw", {})
	t.check(hero.bonus_ready_at == 0 and _skill(sim, 3, 2, 0, Vector3.ZERO, true) == "" and hero.dash_until > sim.tick, "after the key the cunning dash is still there")


## A monk pays with a point and a bonus action, may strike on, and does not pay twice.
func _monk_knows(sim: Match) -> void:
	var hero := _alone(sim, 4)
	hero.poise = 3
	t.check(_skill(sim, 4, 2, 0, Vector3.ZERO, true) == "" and hero.poise == 2 and hero.attack_ready_at == 0 and hero.patient_until == sim.tick + C.ROUND, "the monk: a point and a bonus action")
	t.check(sim.command(4, "elude", {}) == "Вы и так уклоняетесь" and sim.command(4, "withdraw", {}) != "" and hero.attack_ready_at == 0, "and no action on top of it")
	_dice(sim, [2, 2, 2, 2])
	t.check(sim.command(4, "attack", {"target": GUARD, "aim": sim.actors[GUARD].eye()}) == "" and Stance.eludes(sim, hero), "a blow does not end the patience of a monk")
	# Out of the plain way into their own: the bonus action ends the one, and the other begins.
	hero = _alone(sim, 4)
	hero.poise = 3
	sim.command(4, "elude", {})
	t.check(_skill(sim, 4, 2, 0, Vector3.ZERO, true) == "" and hero.eluding_until == 0 and Stance.eludes(sim, hero), "one after the other")
	hero.poise = 0


## A reaction is no deed of one's own turn: whoever eludes still strikes at a foe that walks away.
func _reacts(sim: Match) -> void:
	var hero := _alone(sim, 1)
	var guard: Actor = sim.actors[GUARD]
	sim.command(1, "elude", {})
	guard.max_hp = 999
	guard.hp = 999
	sim.gm_body = GUARD
	var asked := {}
	for i in 20:
		sim.set_input(GUARD, Vector2(-1, 0), 0.0, false)
		sim.step()
		asked = sim.snapshot(false, 1)["ask"]
		if not asked.is_empty():
			break
	_dice(sim, [4, 4, 4, 4])
	t.check(asked.get("what", "") == "leaving" and sim.command(1, "answer", {"id": asked["id"], "aim": guard.eye()}) == "" and hero.reaction_ready_at > sim.tick, "the blow after the guard is struck: %s" % asked)
	t.check(Stance.eludes(sim, hero), "and the hero eludes on")
	# A foe that withdraws by its own means is not asked about.
	hero = _alone(sim, 1)
	guard.disengage_until = sim.tick + 60
	for i in 20:
		sim.set_input(GUARD, Vector2(-1, 0), 0.0, false)
		sim.step()
		t.check(sim.replies.is_empty(), "nobody is asked about a foe that withdraws")
	guard.disengage_until = 0
	sim.gm_body = 0


## The action surge gives the action back: it can be a way out after a blow, and it ends what it is used to leave.
func _surge(sim: Match) -> void:
	var hero := _alone(sim, 1)
	hero.surges = 1
	_dice(sim, [2, 2])
	t.check(sim.command(1, "attack", {"target": GUARD, "aim": sim.actors[GUARD].eye()}) == "" and sim.command(1, "withdraw", {}).begins_with(BUSY), "after a blow there is no action")
	t.check(_skill(sim, 1, 3) == "" and sim.command(1, "withdraw", {}) == "", "but the surge gives one")
	sim.take_events()
	t.check(not _walks_off(sim, hero), "and away")
	hero.surge_swings = 0
	hero.surges = 0


## Saved in the middle, it goes on after loading; the clock of a pause does not run.
func _kept(sim: Match) -> void:
	var hero := _alone(sim, 1)
	sim.command(1, "elude", {})
	sim.command(1, "withdraw", {})
	_steps(sim, 10)
	var until := hero.eluding_until
	sim.game_master("pause", {})
	for i in 5:
		sim.step()
	t.check(until - sim.tick == C.ROUND - 10, "the clock stands")
	sim.game_master("pause", {})
	var data := Save.capture(sim)
	hero.eluding_until = 0
	sim.load_state(data)
	hero = sim.actors[1]
	t.check(hero.eluding_until == until and hero.state()["eluding"] == until and Stance.eludes(sim, hero), "after loading")
	sim.game_master("pause", {})
	sim.brains.clear()


## Nothing of it: refused, nothing spent and nothing new said of a body.
func _old_way(sim: Match) -> void:
	for id in range(1, 5):
		var hero := _alone(sim, id)
		for kind: String in ["withdraw", "elude"]:
			t.check(sim.command(id, kind, {}) == "Такое есть только в новом бою" and hero.attack_ready_at == 0 and hero.disengage_until == 0 and hero.eluding_until == 0, "%s, %s: not in the old way" % [hero.kind, kind])
		t.check(not hero.state().has("eluding"), "%s: nor in the snapshot" % hero.kind)
