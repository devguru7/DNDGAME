extends SceneTree
## How strong the two ways of docs/2d/HYBRID.md are beside each other: every class strikes the same foe by the dice and by the hands of a
## bot, and the same foe strikes it. Not a suite: it prints a table.
##   godot --headless --path game --script res://tests/duel.gd -- level=middle blows=400

const Suite := preload("res://tests/test_guard.gd")

var groups_done := 0
var bench: Bench


func check(ok: bool, label: String) -> void:
	if not ok:
		print("FAIL ", label)


func rest(actor: Node) -> void:
	(load("res://tests/run.gd") as GDScript).new().rest(actor)


func _initialize() -> void:
	bench = Bench.new()
	bench.run(self)


class Bench extends Suite:
	const Deck := preload("res://core/games/deck.gd")
	const Hands := preload("res://tests/hands.gd")

	const REACH := {"rogue": ["sword", 1.4], "wizard": ["", 6.0], "druid": ["", 6.0], "ranger": ["bow", 6.0], "sorcerer": ["", 6.0], "warlock": ["beam", 6.0]}
	const ARMORS := [13, 16, 18]

	var hands: Hands
	var blows := 400

	func run(tree: SceneTree) -> void:
		t = tree
		await t.process_frame # the world is there from the first frame
		var options := {"level": "middle", "blows": "400"}
		for word in OS.get_cmdline_user_args():
			options[word.get_slice("=", 0)] = word.get_slice("=", 1)
		blows = int(options["blows"])
		hands = Hands.new(options["level"], 1)
		Deck.on = true
		print("Уровень «%s», ударов %d. Руками от кубика, проценты." % [options["level"], blows])
		await _deals()
		await _takes()
		t.quit()

	## The damage a blow of the left button does, by the armor of the foe.
	func _deals() -> void:
		var whole := [0.0, 0.0, 0.0]
		var classes := ["fighter", "barbarian", "paladin", "monk", "rogue", "ranger", "wizard", "sorcerer", "warlock", "druid"]
		for cls: String in classes:
			var sim := await _duel(cls)
			sim.combat = Combat.NEW
			sim.brains.clear()
			var hero: Actor = sim.actors[1]
			var foe: Actor = sim.actors[GUARD]
			var how: Array = REACH.get(cls, ["", 1.4])
			if how[0] != "":
				hero.weapon = how[0]
			hero.asks = false
			foe.stats = foe.stats.duplicate(true)
			foe.max_hp = 9999
			var said := []
			for a in ARMORS.size():
				foe.stats["ac"] = ARMORS[a]
				var made := {}
				for way: String in Ways.NAMES:
					sim.command(1, "ways", {"sort": "all", "way": way})
					var total := 0
					for i in blows:
						total += _one(sim, hero, foe, how[1], way)
					made[way] = total / float(blows)
				said.append("КД %d: %.1f и %.1f (%d)" % [ARMORS[a], made["dice"], made["hands"], roundi(100.0 * made["hands"] / maxf(0.01, made["dice"]))])
				whole[a] += made["hands"] / maxf(0.01, made["dice"]) / classes.size()
			print("наносит %-9s %s" % [cls, " · ".join(said)])
			_done(sim)
		print("наносит в среднем %s" % " · ".join(range(3).map(func(a: int) -> String: return "КД %d: %d" % [ARMORS[a], roundi(whole[a] * 100)])))

	func _one(sim: Match, hero: Actor, foe: Actor, distance: float, way: String) -> int:
		sim.tick += 400 # nothing of the last blow is left: no sapped arm, no vexed foe
		t.rest(hero)
		t.rest(foe)
		foe.position = hero.position + Vector3(0, 0, -distance)
		foe.hp = 9999
		foe.prone = false
		hero.arrows = 20
		hero.beams = {}
		hero.sneak_ready_at = sim.tick + 9999 # what comes once a turn is the same in both
		hero.face_towards(foe.position)
		var data := {"target": GUARD, "aim": foe.eye(), "stroke": "thrust"}
		if way == "hands":
			data["aim"] = hands.point(sim, hero, foe, foe.position + Vector3(0, 1, 0))
			var slot := "strike.melee" if distance < 2.0 else "strike.ranged" if hero.weapon == "bow" else "strike.spell"
			var game := hands.play(sim, hero, slot, GUARD)
			if not game.is_empty():
				sim.tick += 60
				data["game"] = game
		var why := sim.command(1, "attack", data)
		if why != "":
			print("FAIL ", hero.kind, " ", why)
		return 9999 - foe.hp

	## What the blows of a foe cost a hero of so much armor: by the dice, and by hand with a bot who gets out of the way of some.
	func _takes() -> void:
		for blow: String in ["", "arrow"]:
			var sim := await _ready_for("fighter")
			var said := []
			for ac: int in ARMORS:
				sim.actors[1].stats["ac"] = ac
				var made := {}
				for way: String in Ways.NAMES:
					sim.command(1, "ways", {"sort": "guard", "way": way})
					var total := 0
					for i in blows * 3:
						sim.tick += 400
						t.rest(sim.actors[1])
						var begun := _begin(sim, blow)
						sim.actors[1].block_ready_at = 0
						sim.actors[1].sapped_until = 0
						sim.dice._queue.clear()
						for tick in range(sim.tick + 1, begun[1] + 1):
							sim.tick = tick
							if way == "hands" and tick >= begun[1] - 4 and tick < begun[1]:
								hands.guard(sim, sim.actors[1])
						Threats.step(sim, sim.actors.keys())
						total += 200 - sim.actors[1].hp
						sim.take_events()
					made[way] = total / float(blows * 3)
				said.append("КД %d: %.2f и %.2f (%d)" % [ac, made["dice"], made["hands"], roundi(100.0 * made["dice"] / maxf(0.01, made["hands"]))])
			print("получает %-6s кубиком и руками: %s — здесь кубик от рук" % ["меч" if blow == "" else "стрела", " · ".join(said)])
			_done(sim)
