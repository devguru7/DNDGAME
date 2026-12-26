extends "res://tests/test_threats.gd"
## The new way of fighting: a roll and a dash. Whatever a foe or the lantern does goes past a hero in the first moment of a
## roll and wounds a hundredth of a tick to either side of it; breath is enough for two; the dash costs an action; and none of
## it is there in the old way, nor for a foe in the master's hands.

const Hand := preload("res://core/hand.gd")
const Roll := preload("res://sim/roll.gd")
const Save := preload("res://sim/save.gd")
const Arena := preload("res://sim/arena.gd")
const Predictor := preload("res://view/predictor.gd")
const Server := preload("res://net/server.gd")

const SAFE := 6 # ticks
const HALF := C.ROUND / 2 # ticks of breath a roll or a dash takes, of a whole round
const KINDS := ["swing", "sector", "aim", "wave", "beam"]
const FLOOR := Vector3(-7, 0, 0.5) # of the yard, with room to the west


func run(tree: SceneTree) -> void:
	t = tree
	_reckoning()
	var sim := await _finale()
	sim.actors[HERO].asks = false
	sim.combat = Combat.NEW
	_every_blow(sim)
	_only_the_hero(sim)
	_cut_short(sim)
	_leaving(sim)
	_wild_clients(sim)
	_foretold(sim)
	sim.combat = Combat.OLD
	_without(sim)
	sim.get_parent().queue_free()
	sim = await _yard()
	_steps_aside(sim)
	_dashes(sim)
	_refused(sim)
	_by_the_master(sim)
	_kept(sim)
	await _by_a_slow_line(sim)
	sim.get_parent().queue_free()


func _yard() -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	sim.add_hero(HERO, "fighter")
	await t.physics_frame
	await t.physics_frame
	sim.game_master("combat", {"value": Combat.NEW})
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.actors[HERO].asks = false
	sim.actors[sim.GUARD_ID].position = Vector3(9, 0, 6)
	return sim


func _reckoning() -> void:
	t.check(Hand.ROLL_SAFE * C.TPS == SAFE and Hand.ROLL_BREATH == HALF and Hand.DASH_BREATH == HALF and Hand.BREATH == 2 * HALF, "a fifth of a second, and a half of the breath each")
	for case: Array in [[0, 500, 1.0, 0.0], [500, 500, 1.0, 0.0], [500 + HALF, 500, 0.5, 0.0], [501 + HALF, 500, (HALF - 1.0) / C.ROUND, 1.0],
			[500 + C.ROUND, 500, 0.0, HALF], [500 + C.ROUND, 545.5, 45.5 / C.ROUND, HALF - 45.5], [500 + C.ROUND, 500 + HALF, 0.5, 0.0]]:
		t.check(is_equal_approx(Hand.breath(case[0], case[1]), case[2]) and is_equal_approx(Hand.breathless(case[0], case[1], HALF), case[3]), "whole at %d, now %.1f: %.3f, wait %.1f" % [case[0], case[1], Hand.breath(case[0], case[1]), Hand.breathless(case[0], case[1], HALF)])
	t.check(Hand.spent(0, 500, HALF) == 500 + HALF and Hand.spent(560, 500, HALF) == 560 + HALF, "it does not grow past the whole")
	t.check(is_equal_approx(Hand.DASH_AFTER * C.TPS, C.DODGE_TICKS) and Hand.DASH_AFTER > Hand.HOLD_AFTER, "a dash begins where the roll ends, and no tap is that long")
	t.groups_done += 1


func _fresh(sim: Match) -> Actor:
	var hero: Actor = sim.actors[HERO]
	hero.fresh_at = 0
	hero.dodge_ready_at = 0
	hero.dodge_until = 0
	hero.rolled_at = 0.0
	hero.dash_until = 0
	t.rest(hero)
	hero.reaction_ready_at = 0
	hero.prone = false
	hero.stands_at = 0
	hero.react = "off"
	hero.ailments.clear()
	return hero


func _due(sim: Match, begun: Array) -> int:
	return begun[0].windup_until if begun[0] != null else sim.hazards[0]["until"]


## The blow comes, wherever everybody stands: nothing here has moved them, so only the moment saves.
func _comes(sim: Match, at: int) -> Array[Dictionary]:
	sim.tick = at
	sim.dice._queue.clear()
	sim.dice.script_faces([3, 3, 3, 3, 3, 3])
	sim.take_events()
	Threats.step(sim, sim.actors.keys())
	sim.dice._queue.clear()
	return sim.take_events()


func _of(events: Array[Dictionary], kind: String) -> Array:
	return events.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


## A blow, the anchor, an arrow, a wave and the lantern: one moment for all of them.
func _every_blow(sim: Match) -> void:
	var hero: Actor = sim.actors[HERO]
	for kind: String in KINDS:
		for case: Array in [[0.0, true], [0.5, true], [3.0, true], [SAFE - 0.01, true], [float(SAFE), true], [SAFE + 0.02, false], [SAFE + 1.0, false], [SAFE + 3.0, false], [-1.0, false], [INF, false]]:
			var begun := _begin(sim, kind)
			_fresh(sim)
			var due := _due(sim, begun)
			var name := "%s, rolled %.2f ticks before" % [kind, case[0]]
			var before: float = case[0]
			if before >= 0.0 and before != INF:
				sim.tick = ceili(due - before)
				t.check(sim.command(HERO, "dodge", {"dir": Vector2(1, 0), "moment": due - before}) == "", name + ": off")
			var spot := hero.position
			var spent := [hero.fresh_at, hero.reaction_ready_at]
			var events := _comes(sim, due)
			t.check((hero.hp == hero.max_hp) == case[1], "%s: %d of %d" % [name, hero.hp, hero.max_hp])
			t.check(_of(events, "slipped").size() == int(case[1]) and (not case[1] or _of(events, "slipped")[0]["data"]["source"] == (begun[0].id if begun[0] != null else 0) and not _of(events, "slipped")[0].has("only")), "%s: everybody is told: %s" % [name, _of(events, "slipped")])
			t.check(not case[1] or _of(events, "attack").is_empty() and hero.position == spot and spent == [hero.fresh_at, hero.reaction_ready_at], "%s: nothing is left of it, no throw, no shove, no reaction" % name)
			t.check(begun[0] == null or begun[0].windup_until == 0, "%s: and the blow is over" % name)
			if before == -1.0: # a tick after it
				var after := hero.hp
				sim.tick = due + 1
				hero.falling_until = 0 # the wave has thrown the hero off
				hero.prone = false
				t.check(sim.command(HERO, "dodge", {"dir": Vector2(1, 0), "moment": due - 1.0}) == "" and hero.hp == after, "%s: a late roll takes nothing back, whatever it says of its moment" % name)
	t.groups_done += 1


## An arrow flies on to whoever stands behind, an anchor and a wave take the others, and a second roll saves for as long.
func _only_the_hero(sim: Match) -> void:
	sim.add_hero(2, "fighter").asks = false
	var hero: Actor = sim.actors[HERO]
	var other: Actor = sim.actors[2]
	other.react = "off"
	for kind: String in ["sector", "aim", "wave"]:
		for both: bool in [false, true]:
			var begun := _begin(sim, kind)
			_fresh(sim)
			other.position = HIGH + (Vector3(2.4, 0, 0) if kind == "aim" else Vector3(1.4, 0, 0.8))
			other.hp = other.max_hp
			other.dodge_ready_at = 0
			other.fresh_at = 0
			other.rolled_at = 0.0
			other.prone = false
			sim.tick = _due(sim, begun) - 2
			sim.command(HERO, "dodge", {})
			if both:
				sim.command(2, "dodge", {})
			var events := _comes(sim, sim.tick + 2)
			t.check(hero.hp == hero.max_hp and (other.hp < other.max_hp) == (not both), "%s, both %s: the other has %d" % [kind, both, other.hp])
			t.check(kind != "aim" or _of(events, "arrow").size() == 1, "one arrow")
			var past: Array = _of(events, "slipped").map(func(event: Dictionary) -> int: return event["data"]["actor"])
			t.check(past == ([HERO, 2] if both and kind != "aim" else [HERO]), "%s, both %s: past %s" % [kind, both, past])
	sim.remove_hero(2)
	# Twice in a row: the second begins as soon as the first no longer saves, and saves as long.
	for case: Array in [[SAFE, true], [SAFE + SAFE, true], [SAFE + SAFE + 1, false]]:
		var begun := _begin(sim, "swing")
		_fresh(sim)
		sim.tick = 5000
		sim.command(HERO, "dodge", {})
		sim.tick += SAFE - 1
		t.check(sim.command(HERO, "dodge", {}) == "Перекат ещё не закончен" and hero.fresh_at == 5000 + HALF, "not a tick sooner, and it costs nothing")
		sim.tick += 1
		t.check(sim.command(HERO, "dodge", {}) == "", "the second")
		begun[0].windup_until = 5000 + case[0]
		_comes(sim, 5000 + case[0])
		t.check((hero.hp == hero.max_hp) == case[1], "%d ticks after the first press" % case[0])
	# A steed leaps with its rider.
	var begun := _begin(sim, "wave")
	_fresh(sim)
	var steed: Actor = _body(sim, "guard")
	steed.rider = HERO
	sim.tick = 6000
	sim.command(HERO, "dodge", {})
	sim.tick += 1
	t.check(Roll.slips(sim, steed) and not Roll.slips(sim, begun[0]), "the horse under the hero, and nobody else")
	steed.rider = 0
	begun[0].windup_until = 0
	t.groups_done += 1


## Whoever is thrown down, stunned or falls in the middle of it is no longer rolling.
func _cut_short(sim: Match) -> void:
	var hero: Actor = sim.actors[HERO]
	for how: String in ["", "stunned", "prone", "dying"]:
		_begin(sim, "swing")
		_fresh(sim)
		sim.tick = 7000
		sim.command(HERO, "dodge", {"dir": Vector2(1, 0)})
		match how:
			"stunned":
				sim.Ailments.afflict(sim, hero, "stunned", sim.GUARD_ID, 60)
			"prone":
				hero.fall_out()
			"dying":
				sim.hurt(hero, hero.hp, false)
		sim.tick += 1
		t.check(Roll.slips(sim, hero) == (how == ""), "%s: %s" % [how, Roll.slips(sim, hero)])
		var spot := hero.position
		hero.move_tick(sim.tick)
		t.check(hero.position.is_equal_approx(spot) == (how != ""), "%s: and goes no further" % how)
		hero.dying = false
		hero.hp = hero.max_hp
		sim.Ailments.cure(sim, hero, "stunned")
	t.groups_done += 1


## Rolled out of reach: the foe strikes at whoever leaves, past them; a moment later it lands.
func _leaving(sim: Match) -> void:
	var hero: Actor = sim.actors[HERO]
	var guard := _body(sim, "guard")
	for ago: int in [0, SAFE, SAFE + 1, -1]:
		_begin(sim, "swing")
		guard.windup_until = 0
		guard.reaction_ready_at = 0
		_fresh(sim)
		sim.tick = 8000
		if ago >= 0:
			sim.command(HERO, "dodge", {"dir": Vector2(1, 0)})
			hero.dodge_until = sim.tick + 30 # so that only the moment tells
		sim.tick += maxi(ago, 0)
		var before := {HERO: hero.position, guard.id: guard.position}
		hero.position += Vector3(1.0, 0, 0)
		hero.moving = true
		sim.dice.script_faces([3, 3, 3])
		sim.take_events()
		sim.Reactions.step(sim, before)
		sim.dice._queue.clear()
		var events := sim.take_events()
		var saved := ago in [0, SAFE]
		t.check((hero.hp == hero.max_hp) == saved and _of(events, "slipped").size() == int(saved), "%d ticks after the press: %d of %d" % [ago, hero.hp, hero.max_hp])
		t.check(guard.reaction_ready_at == sim.tick + C.REACTION_TICKS and _of(events, "reaction").size() == 1, "%d: it has struck either way" % ago)
	t.groups_done += 1


func _wild_clients(sim: Match) -> void:
	for case: Array in [[{}, 1000.0], [{"moment": 997.25}, 997.25], [{"moment": 1000.9}, 1000.9], [{"moment": 0.0}, 994.0], [{"moment": -INF}, 1000.0], [{"moment": 9999.0}, 1001.0], [{"moment": NAN}, 1000.0], [{"moment": "now"}, 1000.0], [{"dir": Vector2(NAN, 9)}, 1000.0], [{"dir": "west"}, 1000.0], [{"dir": Vector2(900, 0)}, 1000.0]]:
		var hero := _fresh(sim)
		sim.tick = 1000
		t.check(sim.command(HERO, "dodge", case[0]) == "" and is_equal_approx(hero.rolled_at, case[1]) and is_equal_approx(hero.dodge_dir.length(), 1.0), "%s: %s, %s" % [case[0], hero.rolled_at, hero.dodge_dir])
	t.check(Server.SCHEMA["dodge"] == {"dir": TYPE_VECTOR2, "moment": TYPE_FLOAT} and Server.SCHEMA["dash"] == {}, "the server lets nothing else through")
	t.groups_done += 1


## The screen is told of a wave and of the lantern exactly when they would find this hero, and when.
func _foretold(sim: Match) -> void:
	var hero := _fresh(sim)
	for kind: String in ["wave", "beam"]:
		for aside: float in [0.0, 1.2, 1.9, 3.0]:
			var begun := _begin(sim, kind)
			var way: Vector3 = begun[1]["dir"]
			hero.position += way.cross(Vector3.UP) * aside
			var told: Array = sim.snapshot(false, HERO)["roll"]
			var due := _due(sim, begun)
			t.check(told.is_empty() or told[0].slice(0, 3) == [begun[0].id if begun[0] != null else 0, due, kind], "%s: whose, when and what: %s" % [kind, told])
			_comes(sim, due)
			t.check(told.is_empty() == (hero.hp == hero.max_hp) and (aside != 0.0 or not told.is_empty()) and (aside != 3.0 or told.is_empty()), "%s, %.1f aside: told %s, then %d of %d" % [kind, aside, told, hero.hp, hero.max_hp])
	for kind: String in ["swing", "aim"]:
		_begin(sim, kind)
		t.check(sim.snapshot(false, HERO)["roll"] == [], "%s: that is said by the strip of the block" % kind)
	var begun := _begin(sim, "wave")
	sim.Ailments.afflict(sim, begun[0], "invisible", 0, 9999)
	t.check(sim.snapshot(false, HERO)["roll"] == [], "nothing of a foe the hero does not see")
	begun[0].ailments.clear()
	t.groups_done += 1


## The old way: the same press at the same moment saves from nothing, and is ready again in three seconds.
func _without(sim: Match) -> void:
	var hero: Actor = sim.actors[HERO]
	for kind: String in KINDS:
		var begun := _begin(sim, kind)
		_fresh(sim)
		var due := _due(sim, begun)
		sim.tick = due - 2
		t.check(sim.command(HERO, "dodge", {"dir": Vector2(1, 0), "moment": due - 2.0}) == "" and hero.dodge_ready_at == sim.tick + C.DODGE_COOLDOWN and hero.fresh_at == 0 and hero.rolled_at == 0.0, "%s: a step aside as ever" % kind)
		sim.tick = due
		sim.dice.script_faces([19, 19, 3, 3, 3, 3] if kind in ["swing", "sector", "aim"] else [3, 3, 3, 3, 3, 3])
		sim.take_events()
		Threats.step(sim, sim.actors.keys())
		sim.dice._queue.clear()
		t.check(hero.hp < hero.max_hp and _of(sim.take_events(), "slipped").is_empty(), "%s: struck" % kind)
	_fresh(sim)
	sim.set_input(HERO, Vector2(1, 0), 0.0, false)
	t.check(sim.command(HERO, "dash", {}) == "Такой рывок есть только в новом бою" and hero.attack_ready_at == 0 and hero.dash_until == 0 and not sim.snapshot(false, HERO).has("roll"), "and no dash")
	t.groups_done += 1


# --- how it moves and what it costs --------------------------------------------------

func _run(sim: Match, ticks: int, move := Vector2.ZERO) -> float:
	var hero: Actor = sim.actors[HERO]
	var from := hero.position
	for i in ticks:
		sim.set_input(HERO, move, 0.0, false)
		sim.step()
	return hero.flat_distance(from)


## Two in a row by the real clock, then a wait, and the third exactly when it was promised.
func _steps_aside(sim: Match) -> void:
	var hero := _fresh(sim)
	hero.position = FLOOR
	sim.tick = 1000
	t.check(sim.command(HERO, "dodge", {"dir": Vector2(0, 1)}) == "" and is_equal_approx(_run(sim, C.DODGE_TICKS), C.DODGE_DISTANCE), "2.4 m as in the old way")
	t.check(_run(sim, 1) < 0.001, "and there it ends")
	t.check(sim.command(HERO, "dodge", {"dir": Vector2(0, -1)}) == "" and is_equal_approx(_run(sim, C.DODGE_TICKS), C.DODGE_DISTANCE), "another at once")
	var state := hero.state()
	var wait := ceili(Hand.breathless(state["fresh"], sim.tick, HALF))
	t.check(wait == 1000 + HALF - sim.tick, "the screen knows how long the third has to wait: %d" % wait)
	var before := [hero.fresh_at, hero.dodge_until, hero.rolls]
	t.check(sim.command(HERO, "dodge", {}) == "Вы запыхались: ещё %.1f с" % (ceilf(wait / 3.0) / 10.0) and before == [hero.fresh_at, hero.dodge_until, hero.rolls], "the third is refused with the time: %s" % sim.command(HERO, "dodge", {}))
	_run(sim, wait - 1)
	t.check(sim.command(HERO, "dodge", {}) == "Вы запыхались: ещё 0.1 с", "not a tick sooner")
	_run(sim, 1)
	t.check(sim.command(HERO, "dodge", {}) == "", "and then it comes")
	t.check(sim.command(HERO, "dodge", {}) != "", "one")
	# With legs like springs: nine metres, and nobody turns back halfway.
	_fresh(sim)
	hero.position = Vector3(-9, 0, 6)
	hero.springy = true
	sim.charms.append({"id": "jump", "by": HERO, "n": 1, "until": sim.tick + 9999, "targets": [HERO], "keep": false, "next": 0, "at": Vector3.INF, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0, "felt": {}})
	t.check(sim.command(HERO, "dodge", {"dir": Vector2(1, 0)}) == "" and hero.leaping and hero.fresh_at == sim.tick + HALF, "a leap takes as much breath")
	_run(sim, SAFE + 2)
	t.check(sim.command(HERO, "dodge", {}) == "Перекат ещё не закончен", "in the air")
	var gone := hero.position.x + 9.0
	gone += _run(sim, C.LEAP_TICKS - SAFE - 2)
	t.check(absf(gone - C.LEAP_DISTANCE) < 0.05, "nine metres: %.2f" % gone)
	sim.charms.clear()
	# Whoever holds a foe lets go.
	_fresh(sim)
	var guard: Actor = sim.actors[sim.GUARD_ID]
	hero.grappling = guard.id
	guard.grappled_by = HERO
	t.check(sim.command(HERO, "dodge", {}) == "" and hero.grappling == 0 and guard.grappled_by == 0, "a roll lets go of the one held")
	t.groups_done += 1


func _dashes(sim: Match) -> void:
	# On its own: an action and a half of the breath.
	var hero := _fresh(sim)
	hero.position = FLOOR
	_run(sim, 1, Vector2(0, 1))
	sim.take_events()
	t.check(sim.command(HERO, "dash", {}) == "" and hero.attack_ready_at == sim.tick + C.ROUND and hero.fresh_at == sim.tick + HALF and hero.bonus_ready_at <= sim.tick, "an action, a half of the breath, and nothing else")
	t.check(_of(sim.take_events(), "sprint").size() == 1, "everybody is told")
	t.check(absf(_run(sim, 10, Vector2(0, 1)) - C.WALK_SPEED * 2.0 / 3.0) < 0.01, "twice as fast")
	t.check(sim.command(HERO, "dash", {}) == "Вы и так в рывке" and hero.fresh_at < sim.tick + HALF, "again: nothing is spent")
	_run(sim, C.CUNNING_TICKS)
	t.check(hero.dash_until <= sim.tick, "for as long as any other")
	# Out of a roll: the roll has paid the breath.
	for late: int in [C.DODGE_TICKS, C.DODGE_TICKS + Hand.DASH_LATE, C.DODGE_TICKS + Hand.DASH_LATE + 1]:
		_fresh(sim)
		hero.position = FLOOR
		sim.command(HERO, "dodge", {"dir": Vector2(0, 1)})
		var full := hero.fresh_at
		_run(sim, late, Vector2(0, 1))
		var paid := late <= C.DODGE_TICKS + Hand.DASH_LATE
		t.check(sim.command(HERO, "dash", {}) == "" and hero.fresh_at == full + (0 if paid else HALF), "%d ticks after the press: %d" % [late, hero.fresh_at - full])
	# Two rolls and a dash out of the second.
	_fresh(sim)
	hero.position = FLOOR
	for i in 2:
		sim.command(HERO, "dodge", {"dir": Vector2(0, 1 - 2 * i)})
		_run(sim, C.DODGE_TICKS, Vector2(0, 1 - 2 * i))
	t.check(sim.command(HERO, "dash", {}) == "", "the whole breath is in the two rolls")
	# What it cannot be, and that it takes nothing then.
	for case: String in ["no action", "no breath", "standing", "prone", "held", "stunned"]:
		_fresh(sim)
		hero.position = FLOOR
		_run(sim, 1, Vector2.ZERO if case == "standing" else Vector2(0, 1))
		match case:
			"no action":
				hero.attack_ready_at = sim.tick + 5
			"no breath":
				hero.fresh_at = sim.tick + HALF + 1
			"prone":
				hero.prone = true
			"held":
				sim.Ailments.afflict(sim, hero, "restrained", sim.GUARD_ID, 60)
			"stunned":
				sim.Ailments.afflict(sim, hero, "stunned", sim.GUARD_ID, 60)
		var before := [hero.attack_ready_at, hero.fresh_at]
		var why := sim.command(HERO, "dash", {})
		var words: String = {"no action": "Действие этого хода уже потрачено: ещё 0.2 с", "no breath": "Вы запыхались: ещё 0.1 с", "standing": "Рывок — на бегу: держите ещё и направление", "prone": "Сначала встаньте", "held": "Вас что-то держит: с места не сойти"}.get(case, why)
		t.check(why == words and why != "" and before == [hero.attack_ready_at, hero.fresh_at] and hero.dash_until <= sim.tick, "%s: %s" % [case, why])
		sim.Ailments.cure(sim, hero, "stunned")
		sim.Ailments.cure(sim, hero, "restrained")
	t.groups_done += 1


## The same for a roll, for every state that keeps one on the spot.
func _refused(sim: Match) -> void:
	for case: Array in [["prone", "Сначала встаньте"], ["restrained", "Вас что-то держит: с места не сойти"], ["grappled", "Вас что-то держит: с места не сойти"], ["stunned", ""], ["paralyzed", ""], ["unconscious", ""], ["dying", ""], ["dead", ""]]:
		var hero := _fresh(sim)
		hero.position = FLOOR
		match case[0]:
			"prone":
				hero.prone = true
			"dying":
				hero.dying = true
				hero.hp = 0
			"dead":
				hero.dead = true
			"grappled":
				hero.grappled_by = sim.GUARD_ID
			_:
				sim.Ailments.afflict(sim, hero, case[0], sim.GUARD_ID, 60)
		var why := sim.command(HERO, "dodge", {"dir": Vector2(1, 0)})
		t.check(why != "" and (case[1] == "" or why == case[1]) and hero.fresh_at == 0 and hero.rolled_at == 0.0 and hero.dodge_until == 0, "%s: %s" % [case[0], why])
		hero.dying = false
		hero.dead = false
		hero.grappled_by = 0
		hero.hp = hero.max_hp
		sim.Ailments.cure(sim, hero, case[0])
	# Lying, the same key gets up, and the roll comes after that.
	var hero := _fresh(sim)
	hero.prone = true
	t.check(sim.command(HERO, "stand", {}) == "", "up")
	_run(sim, C.STAND_UP_TICKS + 1)
	t.check(not hero.prone and sim.command(HERO, "dodge", {}) == "", "and away")
	t.groups_done += 1


## A foe the master plays steps aside as it does in the old way: once in three seconds, and it is struck in the middle of it.
func _by_the_master(sim: Match) -> void:
	_fresh(sim)
	var guard: Actor = sim.actors[sim.GUARD_ID]
	guard.dodge_ready_at = 0
	sim.gm_body = guard.id
	t.check(sim.command(guard.id, "dodge", {"dir": Vector2(1, 0), "moment": float(sim.tick)}) == "" and guard.dodge_ready_at == sim.tick + C.DODGE_COOLDOWN, "a step aside")
	t.check(guard.rolled_at == 0.0 and guard.fresh_at == 0 and not Roll.slips(sim, guard) and Roll.rolling(sim).is_empty(), "but no roll")
	guard.wish = Vector3(1, 0, 0)
	t.check(sim.command(guard.id, "dash", {}) == "Это могут герои" and guard.dash_until == 0, "and no dash")
	sim.gm_body = 0
	t.groups_done += 1


## Saved in the middle of a roll, it is the same roll; the pause stops the breath too.
func _kept(sim: Match) -> void:
	var hero := _fresh(sim)
	hero.position = FLOOR
	sim.command(HERO, "dodge", {"dir": Vector2(0, 1), "moment": sim.tick - 1.5})
	_run(sim, 2)
	var was := [hero.rolled_at, hero.fresh_at, hero.dodge_until, sim.tick]
	sim.game_master("pause", {})
	for i in 30:
		sim.step()
	t.check(was == [hero.rolled_at, hero.fresh_at, hero.dodge_until, sim.tick] and sim.command(HERO, "dodge", {}) == "Пауза", "the clock stands")
	sim.game_master("pause", {})
	var data := Save.capture(sim)
	hero.rolled_at = 0.0
	hero.fresh_at = 0
	sim.load_state(data)
	hero = sim.actors[HERO]
	t.check(was == [hero.rolled_at, hero.fresh_at, hero.dodge_until, sim.tick] and Roll.slips(sim, hero), "after loading: %s" % [[hero.rolled_at, hero.fresh_at, hero.dodge_until, sim.tick]])
	sim.game_master("pause", {})
	t.check(not sim.paused, "a loaded game waits for the master")
	t.groups_done += 1


## The player's own picture against the server with a line between them that takes so many ticks each way: it goes the same
## way tick for tick, and nothing has to be put right when the answer comes.
func _by_a_slow_line(sim: Match) -> void:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var arena := Arena.new()
	world.add_child(arena)
	arena.build()
	await t.physics_frame
	await t.physics_frame
	var east := Vector2(1, 0)
	var south := Vector2(0, 1)
	for line: int in [0, 2, 5]:
		for case: Array in [ # what is pressed at which tick, and where the hero runs from then on
				["one", {4: ["dodge", south]}], ["two", {4: ["dodge", south], 10: ["dodge", east]}], ["two, the first to its end", {4: ["dodge", south], 14: ["dodge", -south]}],
				["a leap", {4: ["dodge", east]}], ["a dash", {4: ["dash", south]}], ["out of a roll", {4: ["dodge", south], 14: ["dash", south]}],
				["out of the second", {4: ["dodge", south], 10: ["dodge", east], 20: ["dash", east]}], ["refused", {4: ["dodge", south], 14: ["dash", south]}]]:
			var hero := _fresh(sim)
			hero.position = Vector3(-9, 0, 4)
			hero.springy = case[0] == "a leap"
			hero.wish = Vector3.ZERO
			if case[0] == "a leap":
				sim.charms.append({"id": "jump", "by": HERO, "n": 1, "until": sim.tick + 9999, "targets": [HERO], "keep": false, "next": 0, "at": Vector3.INF, "dir": Vector3.ZERO, "radius": 0.0, "pick": "", "left": 0, "felt": {}})
			if case[0] == "refused":
				hero.attack_ready_at = sim.tick + 9999
			var predictor := Predictor.new()
			world.add_child(predictor)
			var back: Array = [[hero.state(), sim.tick, 0]] # what the server has told, and what the player has sent: on their way
			var sent: Array = []
			var move := south
			var worst := 0.0
			for seq in range(1, 50):
				if seq - 1 >= line:
					var told: Array = back[mini(seq - 1 - line, back.size() - 1)]
					predictor._offset = Vector3.ZERO
					predictor.reconcile(told[0], told[1], told[2])
					worst = maxf(worst, predictor._offset.length())
				elif seq == 1:
					predictor.reconcile(back[0][0], back[0][1], 0)
				var press: Array = case[1].get(seq, [])
				if not press.is_empty():
					move = press[1]
					if press[0] == "dodge":
						predictor.start_dodge(seq, Vector3(move.x, 0, move.y))
					else:
						predictor.start_dash(seq)
				sent.append([move, press])
				predictor.push(seq, move, 0.0, false)
				if seq > line:
					var come: Array = sent[seq - line - 1]
					if not come[1].is_empty():
						t.check((sim.command(HERO, come[1][0], {"dir": come[1][1]}) == "") == (case[0] != "refused" or come[1][0] == "dodge"), "%s, %d ticks: the server's answer" % [case[0], line])
					sim.set_input(HERO, come[0], 0.0, false)
				sim.step()
				back.append([hero.state(), sim.tick, maxi(seq - line, 0)])
			var least := 0.02 if case[0] != "refused" else 1.5 * (line + 1) # what the server alone knew
			t.check(worst < least and predictor.pending() == 0 and predictor._dash_from == 0, "%s, %d ticks each way: put right by %.3f m" % [case[0], line, worst])
			predictor.free()
			sim.charms.clear()
	world.queue_free()
	t.groups_done += 1
