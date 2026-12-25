extends "res://tests/test_answers.gd"
## The new way of fighting over a slow line: a block, a roll and an answer pressed in time by the player's own screen save, however
## long they are on their way; a blow waits for them no longer than it may, and for nobody else; and a client that lies
## about the moment has gained nothing by it.

const Lag := preload("res://sim/lag.gd")
const Threat := preload("res://sim/threats.gd")
const Ports := preload("res://tests/ports.gd")

const MOST := 4 # ticks a blow waits for a press: 0.13 s
const NEVER := 1 << 40
## The way there and back in ticks: a little over what counts, 100, 150 and 190 ms, 150 ms each way, and a hopeless one.
const WAYS := [1.8, 3.0, 4.5, 5.7, 10.0, 20.0]
const BLOWS := {"block": ["", "arrow"], "dodge": ["", "arrow", "wave", "beam"]}


func run(tree: SceneTree) -> void:
	t = tree
	_reckoned()
	var sim := await _scene("fighter")
	_by_the_screen(sim)
	_fast(sim)
	_lies(sim)
	_not_waited_for(sim)
	_outlives(sim)
	_two(sim)
	_walks_out(sim)
	await _loaded(sim)
	_old(sim)
	_done(sim)
	sim = await _scene("wizard")
	_longest(sim)
	_answered(sim)
	_done(sim)
	await _left_alone()


func _reckoned() -> void:
	t.check(Hand.HOLD_MOST == MOST and MOST / float(C.TPS) <= 0.15 and (MOST + 1) / float(C.TPS) > 0.15, "the last whole tick within 150 ms")
	t.check(Hand.lag(Hand.SLOW_FROM - 1) == 0.0 and Hand.hold(0.0) == 0 and Hand.lead(0.0) == 0.0 and Hand.unseen(0.0) == 0.0, "in one room nothing waits, and the strip is where it was")
	for msec in range(Hand.SLOW_FROM, 900, 7):
		var slow := Hand.lag(msec)
		t.check(is_equal_approx(slow, msec * 0.03) and Hand.hold(slow) <= MOST and Hand.hold(slow) < slow + 1.0 and Hand.lead(slow) >= 0.0, "%d ms: no longer than the way: %d" % [msec, Hand.hold(slow)])
		t.check(is_equal_approx(slow - Hand.lead(slow) + Hand.HOLD_SPARE, Hand.hold(slow)), "%d ms: what the strip does not run ahead is waited for, with two ticks to spare" % msec)
	t.groups_done += 1


## Everybody fresh, the hero on a line this slow, and the blow begun.
func _ready_for(sim: Match, blow: String, slow: float) -> Array:
	var begun := _begin(sim, blow)
	var hero: Actor = sim.actors[1]
	hero.asks = false
	hero.react = "off"
	hero.block_at = 0.0
	hero.block_ready_at = 0
	hero.rolled_at = 0.0
	hero.dodge_ready_at = 0
	hero.dodge_until = 0
	hero.fresh_at = 0
	hero.ailments.clear()
	hero.grip = "one"
	sim.lags = {hero.seat: slow} if slow > 0.0 else {}
	return begun


## The blow comes, and at this tick of the server a press does, which says it was made at that moment. Returns [the tick it was over at,
## whether the hero is whole, what was told].
func _against(sim: Match, blow: String, slow: float, kind: String, arrives: int, says: Variant) -> Array:
	var begun := _ready_for(sim, blow, slow)
	var hero: Actor = sim.actors[1]
	var data := {"moment": says} if says != null else {}
	var comes: int = begun[1]
	if arrives < comes:
		sim.tick = arrives
		sim.command(1, kind, data)
	var seen := _comes(sim, begun, blow)
	while not sim.held.is_empty() and sim.tick < comes + 60:
		if sim.tick == arrives:
			sim.command(1, kind, data)
		seen.append_array(_tick(sim))
	return [sim.tick, hero.hp == 200, seen]


func _wide(sim: Match, kind: String) -> float:
	return (sim.Block.window(sim, sim.actors[1]) if kind == "block" else Hand.ROLL_SAFE) * C.TPS


## What an honest player presses by the strip, from its first moment to its last, on every line and in every part of a tick.
func _by_the_screen(sim: Match) -> void:
	for kind: String in BLOWS:
		var wide := _wide(sim, kind)
		for blow: String in BLOWS[kind]:
			for slow: float in WAYS:
				for case: Array in [[0.0, true], [0.01, true], [0.6, true], [wide / 2, true], [wide - 0.01, true], [wide + 0.05, false], [-0.05, false]]:
					for more: float in [0.0, 0.99]: # the server's own turn
						var comes: int = _ready_for(sim, blow, slow)[1]
						var moment: float = comes - case[0]
						var gets := floori(moment + slow - Hand.lead(slow) + more)
						var out := _against(sim, blow, slow, kind, gets, moment)
						var name := "%s of '%s', %.1f ticks away, pressed %.2f before, %.2f more" % [kind, blow, slow, case[0], more]
						t.check(out[1] == case[1], "%s: whole %s" % [name, out[1]])
						t.check(out[0] <= comes + Hand.hold(slow) and (not case[1] or out[0] == maxi(comes, gets + 1)), "%s: it does not wait any longer: %d after" % [name, out[0] - comes])
						if case[1]:
							t.check(_of(out[2], "blocked" if kind == "block" else "slipped").size() == 1 and not out[2].any(func(event: Dictionary) -> bool: return event["kind"] == "attack"), "%s: told once" % name)
	t.groups_done += 1


## Nothing is measured: the blow lands in its own tick, and a press after it is too late as it always was. A friend's slow line holds
## nothing of the hero's.
func _fast(sim: Match) -> void:
	for blow: String in ["", "arrow", "wave", "beam"]:
		for friend: bool in [false, true]:
			var begun := _ready_for(sim, blow, 0.0)
			if friend:
				sim.lags = {sim.actors[FRIEND].seat: 9.0}
			var seen := _comes(sim, begun, blow)
			t.check(sim.held.is_empty() and sim.actors[1].hp < 200 and _landed(seen) != (blow == "arrow" and _of(seen, "attack").is_empty()), "'%s', a slow friend %s: in its own tick" % [blow, friend])
	t.groups_done += 1


## A client may send its press at any tick and name any moment. It is never saved when an honest one on the same line could not have been: one
## whose press takes as long as was measured, or a hair less, or a tick more.
func _lies(sim: Match) -> void:
	for kind: String in BLOWS:
		var wide := _wide(sim, kind)
		for slow: float in WAYS:
			var owed: float = slow - Hand.lead(slow)
			var honest := {}
			var liar := {}
			for hundredth in range(0, int(wide * 100.0) + 1, 5):
				for more: float in [-0.01, 0.0, 0.5, 0.99, 1.99]:
					honest[floori(owed + more - hundredth / 100.0)] = true
			for after in range(-int(wide) - 8, 9):
				for says: Variant in [null, 0.0, -INF, INF, NAN, 99999999.0, 0, 1, -1, -3, -6, -wide]:
					var comes: int = _ready_for(sim, "", slow)[1]
					var moment: Variant = comes + float(says) if says is int or says is float and says < 0.0 and says > -100.0 else says
					if _against(sim, "", slow, kind, comes + after, moment)[1]:
						liar[after] = true
			t.check(liar.keys().all(func(after: int) -> bool: return honest.has(after)) and liar.size() <= honest.size(), "%s, %.1f ticks away: a liar is saved at %s, an honest one at %s" % [kind, slow, liar.keys(), honest.keys()])
			for says: float in [-1e9, -60.0, 60.0, 1e9]: # what is not to be believed is cut to what may have been
				var comes: int = _ready_for(sim, "", slow)[1]
				sim.tick = comes - 5
				t.check(sim.command(1, kind, {"moment": comes + says}) == "", "pressed")
				var hero: Actor = sim.actors[1]
				var ago: float = sim.tick - (hero.block_at if kind == "block" else hero.rolled_at)
				t.check(absf(ago - (minf(ceilf(slow), 6.0) if says < 0.0 else owed - 1.0)) < 0.001, "%s, %.1f, says %.0f: %.2f ticks ago" % [kind, slow, says, ago])
			t.check(liar.keys().max() < Hand.hold(slow), "%s, %.1f: and never after the blow has landed" % [kind, slow])
	t.groups_done += 1


## Whom there is nothing to wait for: the blow comes as it always has, or as soon as that is plain.
func _not_waited_for(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	for how: String in ["waits", "away", "stunned", "lies", "breathless", "harmless", "a friend's dog"]:
		var begun := _ready_for(sim, "arrow", 9.0)
		match how:
			"away":
				sim.away = [hero.seat]
			"stunned":
				Ailments.afflict(sim, hero, "stunned", GUARD, 60)
			"lies":
				hero.prone = true
			"breathless": # and two hands on the sword: an arrow is not met with it
				hero.grip = "two"
				hero.fresh_at = begun[1] + 9999
			"harmless":
				sim.guard_attacks = false
			"a friend's dog":
				sim.lags = {-1: 9.0, 0: 9.0}
		_comes(sim, begun, "arrow")
		t.check(sim.held.size() == int(how == "waits"), "%s: %s" % [how, sim.held])
		sim.away = []
		sim.guard_attacks = true
	for how: String in ["away", "stunned", "pressed too late", "pressed too early", "a good line"]:
		var begun := _ready_for(sim, "", 9.0)
		if how == "pressed too early": # and nothing left to roll with
			hero.fresh_at = begun[1] + 9999
			sim.tick = begun[1] - 15
			sim.command(1, "block", {"moment": float(sim.tick - 1)})
			_comes(sim, begun, "")
			t.check(sim.held.is_empty() and hero.hp < 200, "%s: at once" % how)
			continue
		_comes(sim, begun, "")
		t.check(sim.held.size() == 1 and hero.hp == 200, "%s: it waits" % how)
		match how:
			"away":
				sim.away = [hero.seat]
			"stunned":
				Ailments.afflict(sim, hero, "stunned", GUARD, 60)
			"pressed too late":
				sim.tick += 2
				sim.command(1, "block", {"moment": begun[1] + 1.0})
			"a good line":
				sim.lags = {}
		_tick(sim)
		t.check(sim.held.is_empty() and hero.hp < 200, "%s: in the next tick" % how)
		sim.away = []
	# The master strikes with the guard himself; nobody asks how far off the master is.
	var begun := _ready_for(sim, "", 9.0)
	sim.actors[GUARD].windup_until = 0
	sim.actors[GUARD].attack_ready_at = 0
	sim.gm_body = GUARD
	sim.command(GUARD, "attack", {})
	begun[1] = sim.actors[GUARD].windup_until
	_comes(sim, begun, "")
	t.check(sim.held.size() == 1 and _landed(_tick(sim, MOST)) and sim.held.is_empty(), "led by the master: as long and no longer")
	sim.gm_body = 0
	t.groups_done += 1


## A blow that has come lands, whatever becomes of who has dealt it, as it would have without the wait.
func _outlives(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	for blow: String in ["", "arrow", "wave"]:
		for how: String in ["", "dead", "stunned", "interrupted"]:
			for pressed: bool in [false, true]:
				var begun := _ready_for(sim, blow, 9.0)
				var body: Actor = begun[0]
				var layer := body.collision_layer
				_comes(sim, begun, blow)
				match how:
					"dead":
						sim.slay(body)
					"stunned":
						Ailments.afflict(sim, body, "stunned", 1, 60)
					"interrupted":
						sim.interrupt(body)
				hero.position += Vector3(0, 0, 0.3) # and it lands where it came
				var stands := hero.position
				sim.game_master("pause", {})
				for i in 40:
					sim.step()
				t.check(sim.held.size() == 1 and sim.command(1, "dodge", {}) == "Пауза", "'%s' %s: the pause keeps it" % [blow, how])
				sim.game_master("pause", {})
				if pressed:
					sim.command(1, "dodge", {"moment": float(begun[1])})
				var seen := _tick(sim, MOST)
				t.check(sim.held.is_empty() and (hero.hp == 200) == pressed, "'%s' %s, pressed %s: %d, %s" % [blow, how, pressed, hero.hp, seen.map(func(event: Dictionary) -> String: return event["kind"])])
				t.check(blow == "wave" or hero.position == stands, "'%s' %s: and nobody is moved back" % [blow, how])
				body.dead = false
				body.captured = false
				body.collision_layer = layer
				body.prone = false
	for how: String in ["striker", "hero"]:
		_comes(sim, _ready_for(sim, "", 9.0), "")
		if how == "striker":
			sim.actors[GUARD].dead = false
			var guard: Actor = sim.actors[GUARD]
			sim.actors.erase(GUARD)
			_tick(sim, MOST)
			sim.actors[GUARD] = guard
			t.check(sim.held.is_empty() and hero.hp == 200, "with nobody to deal it there is none")
		else:
			hero.set_dead()
			var seen := _tick(sim, MOST)
			t.check(sim.held.is_empty() and _of(seen, "attack").is_empty(), "the dead are not struck again")
			hero.dead = false
			hero.dying = false
	t.groups_done += 1


## Two heroes: each is waited for by their own line, and an arrow that one has rolled from under flies on to the other.
func _two(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	var friend: Actor = sim.actors[FRIEND]
	for slow: float in [0.0, 9.0]: # of the friend behind
		for rolls: bool in [false, true]:
			var begun := _ready_for(sim, "arrow", 9.0)
			friend.position = hero.position - Vector3(0, 0, 1.5)
			friend.asks = false
			friend.rolled_at = 0.0
			friend.dodge_until = 0
			friend.dodge_ready_at = 0
			friend.fresh_at = 0
			friend.block_at = 0.0
			sim.lags[friend.seat] = slow
			_comes(sim, begun, "arrow")
			_tick(sim, 1)
			hero.position += Vector3(1.0, 0, 0)
			friend.position += Vector3(1.0, 0, 0)
			sim.command(1, "dodge", {"moment": float(begun[1])})
			_tick(sim, 1)
			t.check(hero.hp == 200 and sim.held.size() == int(slow > 0.0) and (friend.hp < 200) == (slow == 0.0), "the friend %.0f ticks away: it flies on: %d, %d" % [slow, hero.hp, friend.hp])
			if slow > 0.0:
				if rolls:
					sim.command(FRIEND, "dodge", {"moment": float(begun[1])})
				_tick(sim, MOST - 2)
				t.check(sim.held.is_empty() and (friend.hp == 200) == rolls and hero.hp == 200, "rolled %s: and it is over in the same time: %d" % [rolls, friend.hp])
	# The anchor over both: the one is hurt when it lands, the other is not.
	var keeper: Actor = sim.actors[sim.KEEPER_ID]
	_ready_for(sim, "", 9.0)
	sim.lags[friend.seat] = 0.0
	keeper.position = SKY
	keeper.yaw = 0.0
	hero.position = SKY + Vector3(0.8, 0, -1.8)
	friend.position = SKY + Vector3(-0.8, 0, -1.8)
	Threat.start_swing(sim, keeper, hero)
	_comes(sim, [keeper, keeper.windup_until], "")
	t.check(sim.held.size() == 1 and friend.hp == 200, "one blow lands on both at once")
	sim.command(1, "dodge", {"moment": float(sim.tick)})
	_tick(sim)
	t.check(sim.held.is_empty() and hero.hp == 200 and friend.hp < 200 and keeper.windup_until == 0 and not Threat.hazard_of(sim, keeper.id, "sector"), "as soon as nobody is waited for: %d, %d" % [hero.hp, friend.hp])
	# Who rides goes with the horse.
	var begun := _ready_for(sim, "", 9.0)
	friend.rider = 1
	sim.actors[GUARD].windup_target = FRIEND
	friend.position = hero.position
	_comes(sim, begun, "")
	t.check(sim.held.size() == 1, "the horse waits for its rider")
	sim.command(1, "dodge", {"moment": float(sim.tick)})
	_tick(sim)
	t.check(sim.held.is_empty() and friend.hp == 200, "and leaps with them")
	friend.rider = 0
	t.groups_done += 1


## Saved in the middle of the wait: loaded, the blow is still there; a player on the same line may still be in time, and nobody else is
## waited for.
func _loaded(sim: Match) -> void:
	for slow: float in [0.0, 9.0]:
		var begun := _ready_for(sim, "", 9.0)
		_comes(sim, begun, "")
		_tick(sim)
		var data := Save.capture(sim)
		var other := await _party(["fighter"])
		other.load_state(data)
		var hero: Actor = other.actors[1]
		var whole := hero.hp
		t.check(other.held == sim.held and other.held.size() == 1 and other.held[0]["late"] == {1: begun[1] + MOST}, "it is in the file: %s" % [other.held])
		other.lags = {hero.seat: slow} if slow > 0.0 else {}
		other.step()
		t.check(other.held.size() == 1 and other.paused, "a loaded game waits for the master")
		other.game_master("pause", {})
		if slow > 0.0:
			t.check(other.command(1, "block", {"moment": float(begun[1])}) == "", "up")
		_tick(other)
		t.check(other.held.is_empty() and (hero.hp == whole) == (slow > 0.0), "%.0f ticks away: %d" % [slow, hero.hp])
		_done(other)
	t.groups_done += 1


## How long a blow may wait at the most, all told: the question and the press are waited for side by side.
func _longest(sim: Match) -> void:
	for case: Array in [[0.0, false, 0], [0.0, true, MOMENT], [3.0, false, 3], [3.0, true, MOMENT + 3], [9.0, false, MOST], [9.0, true, MOMENT + MOST], [999.0, false, MOST], [999.0, true, MOMENT + MOST]]:
		for blow: String in ["", "arrow"]:
			var begun := _ready_for(sim, blow, case[0])
			sim.actors[1].asks = case[1]
			var comes: int = begun[1]
			var seen := _comes(sim, begun, blow)
			while not _landed(seen) and sim.tick < comes + 99:
				seen = _tick(sim)
			t.check(sim.tick - comes == case[2] and sim.actors[1].hp < 200, "'%s', %.0f ticks away, asked %s: %d ticks" % [blow, case[0], case[1], sim.tick - comes])
			t.check(sim.actors[1].open_until == 0 and sim.actors[GUARD].windup_until <= sim.tick, "and the arm is down")
	# An arrow that flies on takes no more than that either: the second one is asked too.
	var begun := _ready_for(sim, "arrow", 9.0)
	var friend: Actor = sim.actors[FRIEND]
	friend.position = sim.actors[1].position - Vector3(0, 0, 1.5)
	friend.kin = "goliath"
	friend.line = "stone"
	friend.asks = true
	sim.lags[friend.seat] = 9.0
	_comes(sim, begun, "arrow")
	_tick(sim, MOST - 1)
	sim.command(1, "dodge", {"moment": float(begun[1])})
	_tick(sim)
	t.check(sim.held.size() == 1 and not Answers.foretells(sim, friend).is_empty(), "the friend behind is asked")
	while not sim.held.is_empty():
		_tick(sim)
	t.check(sim.tick - begun[1] == MOMENT + MOST and friend.hp < 200, "%d ticks all told" % (sim.tick - begun[1]))
	friend.kin = "human"
	friend.line = ""
	t.groups_done += 1


## R by the strip of the question: pressed while it is there it is in time on every line, whether it was the block that did not come.
func _answered(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	for slow: float in WAYS:
		for case: Array in [["first", true], ["last", true], ["after", false]]:
			for more: float in [0.0, 0.99]:
				var begun := _ready_for(sim, "", slow)
				hero.asks = true
				hero.reaction_ready_at = 0
				_comes(sim, begun, "")
				var ask := Answers.foretells(sim, hero)
				var ends: float = ask["until"] - Hand.unseen(slow) # by the snapshots, where the strip is empty
				var moment: float = begun[1] if case[0] == "first" else ends - 0.01 if case[0] == "last" else ask["until"] - slow + 0.01
				t.check(ends - begun[1] > MOMENT / 2.0 or slow > 10.0, "%.1f ticks away: there are %.1f ticks to see it" % [slow, ends - begun[1]])
				var gets := floori(moment + slow + more)
				var why := "not sent"
				while sim.tick <= gets:
					if sim.tick == gets:
						why = sim.command(1, "answer", {"id": ask["id"]})
					_tick(sim)
				t.check((why == "") == case[1] and (hero.shield_until > sim.tick) == case[1], "%.1f ticks away, %s, %.2f more: '%s'" % [slow, case[0], more, why])
				_tick(sim, 30)
	# A block that was pressed in time takes the question back, and nothing is spent on it.
	var begun := _ready_for(sim, "", 9.0)
	hero.asks = true
	_comes(sim, begun, "")
	var ask := Answers.foretells(sim, hero)
	t.check(ask["came"] == begun[1] and sim.command(1, "answer", {"id": ask["id"]}) == "", "asked, and answered")
	t.check(sim.held.size() == 1, "the block may still come")
	sim.command(1, "block", {"moment": float(begun[1])})
	_tick(sim)
	t.check(sim.held.is_empty() and hero.hp == 200 and hero.shield_until == 0 and hero.reaction_ready_at == 0 and Answers.foretells(sim, hero).is_empty(), "the block has met it: no Shield is spent")
	for kind: String in BLOWS: # and nobody waits for an answer that is not needed any more
		begun = _ready_for(sim, "", 9.0)
		hero.asks = true
		_comes(sim, begun, "")
		t.check(sim.held.size() == 1 and not Answers.foretells(sim, hero).is_empty(), "%s: asked" % kind)
		sim.command(1, kind, {"moment": float(begun[1])})
		_tick(sim)
		t.check(sim.held.is_empty() and hero.hp == 200 and hero.reaction_ready_at <= sim.tick, "%s: over at once, not answered" % kind)
	# What is asked after a wound, or about whoever leaves, is asked for as much longer.
	for slow: float in [0.0, 3.0, 9.0]:
		sim.lags = {hero.seat: slow}
		sim.replies.clear()
		Answers._ask_after(sim, hero, "rebuke", {"source": GUARD})
		t.check(sim.replies[0]["until"] == sim.tick + MOMENT + Hand.hold(slow), "%.0f ticks away: %d" % [slow, sim.replies[0]["until"] - sim.tick])
	sim.replies.clear()
	t.groups_done += 1


## Whoever walks out by the end of the strip on their own screen is out, though the last steps are still on their way when the blow
## comes: the server waits for so many of them as it holds the blow, less the spare ticks, and for nobody who stands still.
func _walks_out(sim: Match) -> void:
	var hero: Actor = sim.actors[1]
	var away := {"": Vector3(0, 0, -3), "arrow": Vector3(3, 0, 0), "wave": Vector3(4, 0, 0)}
	for blow: String in away:
		for slow: float in [0.0] + WAYS:
			var most := maxi(Hand.hold(slow) - Hand.HOLD_SPARE, 0)
			for steps in range(0, MOST + 2): # so many ticks after the blow
				for how: String in ["walks", "is moved", "walks about"]:
					var begun := _ready_for(sim, blow, slow)
					hero.fresh_at = begun[1] + 9999 # neither rolls nor blocks: only the steps save
					hero.block_ready_at = begun[1] + 9999
					var out: Vector3 = away[blow] if how != "walks about" else Vector3(0.05, 0, 0)
					hero.moving = how != "is moved"
					if steps == 0:
						hero.position += out
					_comes(sim, begun, blow)
					var count := 0
					while not sim.held.is_empty() and count < 20:
						count += 1
						if count == steps:
							hero.position += out
						_tick(sim)
					hero.moving = false
					var whole := hero.hp == 200
					var name := "'%s', %.1f ticks away, %s %d after" % [blow, slow, how, steps]
					if steps == 0 and how != "walks about":
						t.check(whole and count == 0, "%s: gone before it came: %s, %d" % [name, whole, count])
					else:
						t.check(whole == (how == "walks" and steps <= most) and count <= Hand.hold(slow), "%s: whole %s after %d ticks" % [name, whole, count])
	t.groups_done += 1


## The old way knows nothing of lines.
func _old(sim: Match) -> void:
	sim.combat = Combat.OLD
	for blow: String in ["", "arrow", "wave", "beam"]:
		var begun := _ready_for(sim, blow, 9.0)
		var seen := _comes(sim, begun, blow)
		t.check(sim.held.is_empty() and (_landed(seen) or not _of(seen, "arrow").is_empty()), "'%s': in its own tick" % blow)
	t.check(Lag.of(sim, sim.actors[1]) == 0.0, "and nothing is measured by it")
	sim.combat = Combat.NEW
	t.groups_done += 1


## The relay of the other suites, udp_proxy.gd, when the one who started it is gone and cannot kill it: it carries on while the
## server speaks, however seldom, and ends by itself when only the players are left.
func _left_alone() -> void:
	var server := PacketPeerUDP.new()
	var port := Ports.spare()
	t.check(server.bind(port, "127.0.0.1") == OK, "a server for the relay")
	var relay := Ports.away()
	var ready := OS.get_user_data_dir().path_join("alone-%d" % port)
	var id := OS.create_process(OS.get_executable_path(), ["--headless", "--no-header", "--log-file", ready + ".log", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/udp_proxy.gd", "--", "--listen=%d" % relay, "--target=%d" % port, "--delay=0", "--loss=0", "--idle=1.5", "--ready-file=" + ready])
	for i in 900:
		if FileAccess.file_exists(ready):
			break
		await t.create_timer(0.02).timeout
	var player := PacketPeerUDP.new()
	player.connect_to_host("127.0.0.1", relay)
	var answers := 0
	for i in 12: # three seconds, twice as long as its patience
		player.put_packet([i])
		await t.create_timer(0.25).timeout
		if server.get_available_packet_count() > 0:
			server.get_packet()
			server.set_dest_address(server.get_packet_ip(), server.get_packet_port())
			server.put_packet([i])
		while player.get_available_packet_count() > 0:
			player.get_packet()
			answers += 1
	t.check(answers >= 6 and OS.is_process_running(id), "the relay stays while the server speaks: %d answers" % answers)
	server.close()
	var waited := 0
	while OS.is_process_running(id) and waited < 40:
		player.put_packet([waited])
		await t.create_timer(0.25).timeout
		waited += 1
	t.check(not OS.is_process_running(id), "nobody but the player speaks: the relay ends by itself")
	if OS.is_process_running(id):
		OS.kill(id)
	else:
		t.check(OS.get_process_exit_code(id) == 0, "and that is no failure")
	for path: String in [ready, ready + ".log"]:
		DirAccess.remove_absolute(path)
	t.groups_done += 1
