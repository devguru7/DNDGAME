extends "res://tests/test_pointer2d.gd"
## The strips of the flat picture (view2d/motion2d.gd): every file is as docs/2d/ART.md says; a body shows the frame of what it does; the frame of the
## blow and all that tells of it come together, no later than Feel.LATE after the server has told of it; the weapon is in the hand, the trail goes with the
## look; whoever has no strip is shown as before. A real window, a real server, real blows.

const Motion := preload("res://view2d/motion2d.gd")
const Feel := preload("res://view2d/feel2d.gd")
const Files := preload("res://tests/test_art2d.gd")
const Pets := preload("res://core/pets.gd")

const HERE := Vector3(-8, 0, 5)
const MOVES := ["idle", "walk", "guard", "hit", "fall", "roll", "left", "right", "over", "thrust", "punch", "palm", "kick", "cast", "shoot", "windup", "leap", "harpoon", "wave", "attack"]
const SLACK := 2.0 / 60


func run(tree: SceneTree) -> void:
	t = tree
	var size := t.root.size
	_files()
	_choice()
	await _open()
	t.root.size = SIZES[0]
	await _as("fighter")
	_hero().react = "off"
	_hero().asks = false
	_hero().max_hp = 9999
	_hero().hp = 9999
	await _own()
	await _theirs()
	await _of_the_body()
	await _leap()
	await _falls()
	await _others()
	await _peoples()
	await _close()
	t.root.size = size


func _motion(id: int) -> Motion:
	return _view.figures[id].token.motion


# --- the files -------------------------------------------------------------------------------------

func _files() -> void:
	var strips := 0
	for folder: String in ["heroes", "monsters", "swings", "npc", "pets", "forms"]:
		for name: String in Files.names(folder):
			var words := Array(name.trim_prefix("steed_").split("_")).slice(1)
			var tall: String = "_" + words.pop_back() if not words.is_empty() and "_" + words[-1] in Art.HEIGHTS.values() else ""
			if name.ends_with("_skin") or words.is_empty():
				continue
			var strip := Art.strip(folder + "/" + name)
			t.check(not strip.is_empty(), "%s: there is a json beside it" % name)
			if strip.is_empty():
				continue
			strips += 1
			var side := 96 if name.begins_with("keeper") else 64 if folder == "swings" or name.begins_with("steed") or name.begins_with("bear") else 52 if tall == "_tall" else 48
			var frames: int = strip["begins"].size() - 1
			t.check(strip["frame"] == Vector2(side, side) and strip["picture"].get_size() == Vector2(side * frames, side), "%s: %d frames of %d: %s" % [name, frames, side, strip["picture"].get_size()])
			t.check(strip["hit"] >= 0 and strip["hit"] < frames and strip["hand"].size() == frames and strip["head"].size() == frames, "%s: a hand and a head for every frame, a blow in one of them" % name)
			t.check(folder == "swings" or words.size() == 1 and words[0] in MOVES, "%s: a word of ART.md" % name)
			var inside := func(spot: Variant) -> bool: return spot == null or Rect2(Vector2.ZERO, strip["frame"]).has_point(spot)
			t.check(strip["hand"].all(inside) and strip["head"].all(inside), "%s: hand and head are within the frame" % name)
			if folder != "swings" and words[0] in Motion.TURNS:
				t.check(strip["hit"] <= Motion.TURNS[words[0]][0], "%s: a turn of the weapon for every frame before the blow" % name)
	t.check(strips > 40 and not Art.strip("heroes/fighter_left").is_empty() and Art.strip("heroes/nobody_left").is_empty(), "%d strips" % strips)
	var strip := Art.strip("heroes/fighter_left")
	t.check(is_equal_approx(Art.lead(strip), 0.12) and Art.frame_at(strip, -1.0) == 0 and Art.frame_at(strip, 0.0201) == 1 and Art.frame_at(strip, 0.1201) == 4 and Art.frame_at(strip, 9.0) == 6, "the frame of a time")
	Art.off = true
	t.check(Art.strip("heroes/fighter_left").is_empty(), "none without the pictures")
	Art.off = false
	t.groups_done += 1


# --- which of them --------------------------------------------------------------------------------

## A body that nobody draws.
class Dummy extends Node3D:
	var kind := ""
	var form := ""
	var look := ""
	var kin := ""
	var hop := 0.0
	var data := {}

	func fallen() -> bool:
		return false

	func is_down() -> bool:
		return data.get("hp", 1) <= 0


func _dummy(kind: String, weapon := "", look := "") -> Motion:
	var body := Dummy.new()
	body.kind = kind
	body.look = look
	body.data = {"weapon": weapon}
	t.root.add_child(body)
	return Motion.new(body)


func _choice() -> void:
	# [who, with what, looks to the left, move, stroke, at arm's length, the strip, the trail, is it reflected]
	for case: Array in [["fighter", "", false, "", "left", true, "left", "longsword_left", false], ["fighter", "", false, "", "right", true, "right", "longsword_left", true],
			["fighter", "", true, "", "left", true, "right", "longsword_left", false], ["fighter", "", true, "", "right", true, "left", "longsword_left", true],
			["fighter", "", false, "", "over", true, "over", "longsword_over", false], ["fighter", "", true, "", "thrust", true, "thrust", "longsword_thrust", false],
			["rogue", "sword", false, "", "left", true, "left", "shortsword_left", false], ["rogue", "bow", false, "", "", false, "shoot", "shortbow_shot", false],
			["wizard", "", false, "", "", false, "cast", "", false], ["wizard", "", false, "", "right", true, "left", "staff_left", true], ["wizard", "", false, "", "over", true, "idle", "staff_over", false],
			["guard", "", false, "", "right", true, "right", "mace_left", true], ["guard", "", false, "", "over", true, "over", "mace_over", false], ["keeper", "", false, "", "over", true, "left", "keeper_anchor_left", false],
			["skeleton", "", false, "", "left", true, "attack", "shortsword_left", false], ["skeleton", "", false, "", "", false, "", "shortbow_shot", false], ["zombie", "", false, "", "left", true, "attack", "", false], ["hound", "", false, "", "left", true, "attack", "", false],
			["sorcerer", "", false, "", "", false, "cast", "", false], ["bard", "", false, "", "", false, "cast", "", false], ["druid", "", false, "", "left", true, "left", "staff_left", false], ["barbarian", "", false, "", "over", true, "", "greataxe_over", false],
			["monk", "", false, "kick", "", true, "", "fist_kick", false], ["keeper", "", false, "", "over", true, "", "keeper_anchor_left", false], ["priest", "", false, "", "left", true, "", "mace_left", false],
			["barbarian", "", false, "", "over", true, "over", "greataxe_over", false], ["monk", "", false, "kick", "", true, "kick", "fist_kick", false], ["monk", "", false, "palm", "", true, "palm", "fist_palm", false],
			["priest", "", false, "", "left", true, "left", "mace_left", false], ["priest", "", false, "", "", false, "cast", "", false], ["paladin", "", true, "", "right", true, "left", "longsword_left", true],
			["ranger", "bow", false, "", "", false, "shoot", "longbow_shot", false], ["warlock", "blade", false, "", "thrust", true, "thrust", "pact_thrust", false]]:
		Art.still = [] if case[6] != "" else ["heroes/", "monsters/keeper_"] # some are looked at as they were before their strips
		var motion := _dummy(case[0], case[1])
		motion.step(0.01, case[2])
		motion.swing(case[3], case[4], case[5], true)
		motion.step(0.001, case[2])
		t.check(motion.deed == case[6], "%s, %s: the strip is \"%s\"" % [case[0], case.slice(2, 5), motion.deed])
		t.check(motion.trail == (Art.strip("swings/" + case[7]) if case[7] != "" else {}) and (case[7] == "" or not motion.trail.is_empty()) and motion.trail_back == case[8], "%s, %s: the trail is %s" % [case[0], case.slice(2, 5), case[7]])
		motion.body.free()
	Art.still = ["heroes/barbarian_"]
	# The frame of the blow and that of the trail come together, one's own after the press, another's within Feel.LATE.
	for kind: String in ["fighter", "rogue", "guard", "wizard", "paladin", "priest", "ranger", "warlock", "barbarian"]:
		for own: bool in [true, false]:
			var motion := _dummy(kind, "sword")
			motion.step(0.01, false)
			var late := 0.0 if own else motion.contact("", "left", false)
			motion.swing("", "left", true, own)
			var met := -1.0
			var trailed := -1.0
			var gone := 0.0
			while gone < 0.5 and (met < 0.0 or trailed < 0.0):
				if met < 0.0 and (motion.deed == "left" and motion.frame >= motion.strip["hit"] or kind == "barbarian"):
					met = gone
				if trailed < 0.0 and motion.trail_frame >= motion.trail["hit"]:
					trailed = gone
				motion.step(0.005, false)
				gone += 0.005
			if kind == "barbarian":
				met = trailed
			t.check(absf(met - trailed) < 0.012 and (own or absf(met - late) < 0.012 and late <= Feel.LATE), "%s, own %s: the arm at %.3f s, the trail at %.3f s, what is told waits %.3f s" % [kind, own, met, trailed, late])
			motion.body.free()
	Art.still = []
	# In a slow window too the arm is there when the blow is shown to land.
	for own: bool in [true, false]:
		var motion := _dummy("fighter")
		motion.step(0.01, false)
		motion.swing("", "left", true, own)
		motion.step(0.03, false)
		motion.land()
		motion.stop(Feel.STOP)
		motion.step(0.07, false)
		t.check(motion.frame == motion.strip["hit"] and motion.trail_frame == motion.trail["hit"], "own %s: the arm is there: %d, the trail %d" % [own, motion.frame, motion.trail_frame])
		motion.body.free()
	# An arm that waits for the answer does so no longer than that, and not at all once it is known that nobody was met.
	for told: bool in [false, true]:
		var motion := _dummy("fighter")
		motion.step(0.01, false)
		motion.swing("", "left", true, true)
		if told:
			motion.answered()
		var stays := 0.0
		for i in 100:
			motion.step(0.005, false)
			stays += 0.005 if motion.deed == "left" and motion.frame == motion.strip["hit"] else 0.0
		t.check(absf(stays - 0.09 - (0.0 if told else Feel.LATE)) < 0.02 and motion.deed == "idle", "answered %s: it stays for %.3f s" % [told, stays])
		motion.body.free()
	# A warning of any length: the arm goes up once, then the last two frames in turn until the end.
	for seconds: float in [0.3, 0.77, 3.0]:
		var motion := _dummy("guard")
		motion.step(0.01, false)
		motion.rise(seconds)
		var frames: Array[int] = []
		for i in int(seconds / 0.01):
			motion.step(0.01, false)
			if frames.is_empty() or frames[-1] != motion.frame:
				frames.append(motion.frame)
		t.check(motion.deed == "windup" and frames.slice(0, 4) == ([0, 1, 2, 3] as Array[int]) and frames.slice(4).all(func(frame: int) -> bool: return frame >= 2) and frames.size() >= seconds * 0.5 / 0.08, "%.2f s of a warning: %s" % [seconds, frames])
		motion.struck()
		motion.step(0.01, false)
		t.check(motion.deed == "windup", "a blow at him does not hide it")
		motion.swing("", "left", true, false)
		motion.step(0.01, false)
		t.check(motion.deed == "left", "and it ends with the blow")
		motion.body.free()
	t.groups_done += 1


# --- in the game ----------------------------------------------------------------------------------

## The hero's own blow from every side: at the press the arm goes, the frame that lands is seen when the foe goes white and the number comes.
func _own() -> void:
	var foe: Node3D = _view.figures[FOE]
	for case: Array in [[1.4, "left"], [1.4, "right"], [-1.4, "left"], [-1.4, "thrust"], [1.4, "over"]]:
		await _place(HERE, HERE + Vector3(case[0], 0, 0))
		await _on_body(FOE)
		await _frames(8) # until the server has him turned
		await _until(func() -> bool: return foe.token.struck._apart <= 0.0 and foe.token.struck._rest <= 0.0 and foe.token.gesture.marked <= 0.0 and _hero().attack_ready_at <= _server.sim.tick, 90)
		var me: Node3D = _view.figures[_client.seat]
		var motion := _motion(_client.seat)
		var told := [-1.0]
		var gone := 0.0
		var listen := func(event: Dictionary) -> void:
			if event["kind"] == "attack" and told[0] < 0.0:
				told[0] = 0.0
		_client.event_received.connect(listen)
		var words: int = _words()
		me.swing("", case[1])
		_client.send_command("attack", {"target": FOE, "aim": _server.sim.actors[FOE].position + Vector3(0, 1, 0), "stroke": case[1]})
		var landed := -1.0
		var white := -1.0
		var number := -1.0
		var frames := {}
		while gone < 0.6:
			await t.process_frame
			var delta := t.root.get_process_delta_time()
			gone += delta
			if told[0] >= 0.0 and white < 0.0:
				told[0] += delta
			frames[motion.frame] = true
			if landed < 0.0 and motion.deed in Motion.BLOWS and motion.frame == motion.strip["hit"]:
				landed = gone
			if white < 0.0 and foe.token.struck.white:
				white = gone
			if number < 0.0 and _words() > words:
				number = gone
		_client.event_received.disconnect(listen)
		t.check(landed > 0.0 and white > 0.0 and white >= landed - SLACK and white - landed <= Feel.LATE + SLACK, "%s: the arm lands at %.3f s, the foe goes white at %.3f s" % [case, landed, white])
		t.check(number > 0.0 and absf(number - white) <= SLACK, "%s: with the number, at %.3f s" % [case, number])
		t.check(told[0] <= Feel.LATE + SLACK * 2, "%s: %.3f s after the answer" % [case, told[0]])
		t.check(motion.deed in ["idle", ""] and motion.trail.is_empty() and frames.size() >= 4, "%s: and it is over: %s" % [case, motion.deed])
	t.groups_done += 1


func _words() -> int:
	return _view._floats._piles.get(FOE, {"words": []})["words"].size()


## The guard: the arm goes up for the whole warning, comes down with the blow; the weapon is in the hand all the time.
func _theirs() -> void:
	var sim: Node = _server.sim
	sim.guard_attacks = true
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	await _on_body(FOE)
	sim.actors[FOE].attack_ready_at = 0
	var hp: int = _hero().hp
	sim.Threats.start_swing(sim, sim.actors[FOE], _hero())
	var token: Node2D = _view.figures[FOE].token
	var motion := _motion(FOE)
	var mine: Node3D = _view.figures[_client.seat]
	t.check(await _until(func() -> bool: return motion.deed == "windup", 20) and not token.gesture.tip().is_zero_approx() and token.gesture.drawn, "the arm goes up, and no line is drawn for it")
	var frames := {}
	var held := true
	while _hero().hp == hp and frames.size() < 99 and motion.deed == "windup":
		await t.process_frame
		frames[motion.frame] = true
		held = held and token._blade.visible and token._blade.position.distance_to(token._shape.position + token._hand()) < 0.01
	t.check(frames.size() == 4 and held, "all the four frames, the mace in the hand: %s" % [frames.keys()])
	var landed := -1.0
	var white := -1.0
	var gone := 0.0
	while gone < 0.4:
		await t.process_frame
		gone += t.root.get_process_delta_time()
		if landed < 0.0 and motion.deed in ["left", "right"] and motion.frame == motion.strip["hit"]:
			landed = gone
		if white < 0.0 and mine.token.struck.white:
			white = gone
	t.check(_hero().hp < hp and landed >= 0.0 and white >= 0.0 and absf(landed - white) <= SLACK and white <= Feel.LATE + 0.1, "it lands at %.3f s, the hero goes white at %.3f s" % [landed, white])
	sim.guard_attacks = false
	t.groups_done += 1


## It stands, walks, blocks, rolls, is struck, falls; and the pointer finds it where it was all the time.
func _of_the_body() -> void:
	await _place(HERE, HERE + Vector3(5, 0, 0))
	var me: Node3D = _view.figures[_client.seat]
	var mine := _motion(_client.seat)
	var foe := _motion(FOE)
	await _until(func() -> bool: return mine.deed == "idle" and foe.deed == "idle", 60)
	t.check(mine.deed == "idle" and foe.deed == "idle", "both stand")
	var high: Vector2 = me.token.half()
	_keys([KEY_S], true)
	t.check(await _until(func() -> bool: return mine.deed == "walk", 20), "he walks")
	_keys([KEY_S], false)
	await _until(func() -> bool: return mine.deed == "idle", 40)
	me.block()
	await _frames(1)
	t.check(mine.deed == "guard" and mine.turn() != 0.0, "he holds the sword before him")
	await _until(func() -> bool: return mine.deed == "idle", 40)
	_hero().dodge_ready_at = 0
	_keys([KEY_D, KEY_SPACE], true)
	_keys([KEY_D, KEY_SPACE], false)
	t.check(await _until(func() -> bool: return mine.deed == "roll", 10), "he rolls")
	t.check(me.token.half() == high and me.token.lift() == me.token.chest(), "and is as large for a blow as ever")
	await _until(func() -> bool: return mine.deed == "idle", 60)
	_view.figures[FOE].met("hit", me.position)
	await _frames(1)
	t.check(foe.deed == "hit", "the guard is struck")
	await _until(func() -> bool: return foe.deed == "idle", 40)
	_server.sim.actors[FOE].prone = true
	t.check(await _until(func() -> bool: return foe.deed == "fall", 20), "he falls")
	await _until(func() -> bool: return foe.frame == 4, 60)
	await _frames(20)
	var token: Node2D = _view.figures[FOE].token
	t.check(foe.frame == 4 and token._settled() == token.LIES and token._shape.rotation == 0.0 and not token._blade.visible, "and lies there: %d" % foe.frame)
	_server.sim.actors[FOE].prone = false
	t.check(await _until(func() -> bool: return foe.deed == "idle", 20), "and is up again")
	t.groups_done += 1


## In the air between the two frames, down with the last.
func _leap() -> void:
	var motion := _dummy("guard")
	motion.step(0.01, false)
	motion.rise(1.0)
	var seen: Array[int] = []
	for i in 60:
		motion.body.hop = -0.2 if i < 10 else 1.0 if i < 30 else 0.0
		motion.step(0.016, false)
		if motion.deed == "leap" and (seen.is_empty() or seen[-1] != motion.frame):
			seen.append(motion.frame)
		if i == 29:
			t.check(motion.frame == 3, "in the air until it is down")
		if i == 30:
			motion.swing("", "left", true, false)
			t.check(motion.deed == "leap" and motion.frame == 4, "the blow of a leap is its landing: %s %d" % [motion.deed, motion.frame])
	t.check(seen == ([0, 1, 2, 3, 4] as Array[int]) and motion.deed in ["idle", "windup"], "%s, then %s" % [seen, motion.deed])
	motion.body.free()
	t.groups_done += 1


## Whoever has only a standing picture stands on it, a beast is a disc, and both go on being shown what they do.
func _others() -> void:
	var sim: Node = _server.sim
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	Art.still = ["heroes/barbarian_"]
	for case: Array in [[21, "barbarian", "", ""], [22, "druid", "wolf", "attack"]]:
		sim.add_hero(case[0], case[1], "Ася")
		if case[2] != "":
			sim.actors[case[0]].wear(case[2])
			sim.actors[case[0]].form_until = sim.tick + 99999
		_put(case[0], HERE + Vector3(1.4, 0, 1.4), HERE + Vector3(1.4, 0, 0))
		await _until(func() -> bool: return _view.figures.has(case[0]) and _view.figures[case[0]].form == case[2] and _still(case[0]))
		var figure: Node3D = _view.figures[case[0]]
		var motion := _motion(case[0])
		figure.swing("", "left")
		await _frames(2)
		t.check(figure.form == case[2] and motion.strip.is_empty() == (case[3] == "") and motion.deed == case[3] and figure.token.gesture.swinging > 0.0, "%s: his strip is \"%s\"" % [case[1], motion.deed])
		t.check(figure.token.gesture.drawn == (case[2] == "") and motion.trail.is_empty() == (case[2] != ""), "%s: a trail for a weapon, a line for a beast" % case[1])
		figure.met("hit", HERE)
		figure.block()
		figure.roll()
		figure.cast()
		await _frames(2)
		t.check(motion.deed == "" and figure.token.art == Art.picture("forms/wolf" if case[2] != "" else "heroes/barbarian"), "and nothing else is lost")
		sim.remove_hero(case[0])
	Art.still = []
	_beasts()
	# The mechanic stands in the picture of his own and breathes.
	var mechanic: Node2D = _view._scenery.mechanic().token
	mechanic.motion.step(0.01, false)
	t.check(mechanic.art == Art.picture("npc/mechanic") and mechanic.motion.deed == "idle" and mechanic.motion.strip == Art.strip("npc/mechanic_idle") and not mechanic.motion.strip.is_empty(), "the mechanic: %s" % mechanic.motion.deed)
	t.groups_done += 1


## Everybody who follows a hero and every beast a druid becomes has a picture of his own; a bird beats its wings wherever it is.
func _beasts() -> void:
	for kind: String in Pets.KINDS:
		for look: String in {"familiar": Pets.FORMS.keys(), "steed": Pets.SPIRITS.keys()}.get(kind, [""]):
			var motion := _dummy(kind, "", look)
			motion.step(0.01, false)
			t.check(Art.picture(motion.who) != null and motion.deed == ("walk" if Pets.winged(kind, look) else ""), "%s %s: %s, \"%s\"" % [kind, look, motion.who, motion.deed])
			for deed: String in ["walk", "attack", "fall"]:
				t.check(not motion._strip(deed).is_empty(), "%s: %s" % [motion.who, deed])
			motion.body.data["hp"] = 0
			motion.step(0.01, false)
			t.check(motion.deed == "fall", "%s falls" % motion.who)
			motion.body.free()
	for form: String in Forms.ALL:
		t.check(Art.picture("forms/" + form) != null and not Art.strip("forms/%s_walk" % form).is_empty(), "a druid as %s" % form)


## The head of a people over the body, in every frame that has a place for it, wherever the body looks; nobody else has one.
func _peoples() -> void:
	var sim: Node = _server.sim
	for case: Array in [[31, "fighter", "orc", 2], [32, "wizard", "tiefling:infernal", 3], [33, "monk", "dragonborn:red", 3], [37, "bard", "dwarf", 2], [34, "wizard", "elf:wood", 2], [35, "wizard", "human", 1], [36, "wizard", "", 1]]:
		sim.add_hero(case[0], case[1], "Ася", "", case[2])
		_put(case[0], HERE + Vector3(-3, 0, 1.4), HERE + Vector3(9, 0, 1.4))
		await _until(func() -> bool: return _view.figures.has(case[0]) and _still(case[0]))
		await _frames(2)
		var token: Node2D = _view.figures[case[0]].token
		var layers: Array = token.layers()
		t.check(layers.size() == case[3], "%s, %s: %d pictures one over the other" % [case[1], case[2], layers.size()])
		if case[2] in ["", "human"]:
			sim.remove_hero(case[0])
			continue
		var kin: String = case[2].get_slice(":", 0)
		var head: Array = layers[-1]
		t.check(head[0] == Art.picture("heads/%s_%s" % [case[1], kin]) and head[1].size == Vector2(24, 24), "%s: the head of his people" % [case])
		var middle: Vector2 = head[1].position + Art.HEAD
		t.check(token.motion.tall == Art.height(kin) and (token.motion.sheet.ends_with(Art.height(kin)) or token.motion.sheet == ""), "%s: as tall as his people are: %s" % [case, token.motion.sheet])
		t.check(middle.y < -15 and middle.y > -36 and absf(middle.x) < 8, "%s: on his shoulders: %s" % [case, middle])
		if case[1] == "fighter":
			var motion := _motion(case[0])
			var with := 0
			for name: String in ["left", "fall"]:
				motion._begin(name)
				for frame in motion.strip["begins"].size() - 1:
					motion.frame = frame
					var spot: Variant = motion.strip["head"][frame]
					var now: Array = token.layers()
					with += int(now.size() == 2)
					t.check(now.size() == (1 if spot == null else 2) and (spot == null or now[-1][1].position == spot - motion.strip["frame"] * Vector2(0.5, 1) - Art.HEAD), "%s, frame %d: a head where there is a place for it" % [name, frame])
			t.check(with == 8, "in %d frames" % with)
		sim.remove_hero(case[0])
	t.groups_done += 1


## The arm of a foe comes down as its strip runs out, and the word of the server does not make it strike twice; put off, it goes up again.
func _falls() -> void:
	await _place(HERE, HERE + Vector3(1.4, 0, 0))
	var sim: Node = _server.sim
	var foe: Node = sim.actors[FOE]
	sim.guard_attacks = true
	for side: String in ["left", "right", "over"]:
		t.rest(foe)
		foe.attack_ready_at = 0
		await _until(func() -> bool: return _view.figures[FOE].data["windup"] == 0, 60)
		_told.clear()
		sim.Threats.start_swing(sim, foe, _hero())
		foe.stroke = side
		await _until(func() -> bool: return _view.figures[FOE].data["windup"] > 0 and _view.figures[FOE].data.get("side", "") == side, 60)
		var figure: Node3D = _view.figures[FOE]
		var motion := _motion(FOE)
		var comes: int = figure.data["windup"]
		t.check(await _until(func() -> bool: return motion.deed == "windup", 15), "%s: the arm is up: %s" % [side, motion.deed])
		await _until(func() -> bool: return figure.fell == comes or _told.any(func(event: Dictionary) -> bool: return event["kind"] in ["attack", "whiff"]), 90)
		var left: float = (comes - _view._blow_tick()) / C.TPS
		t.check(figure.fell == comes and motion.deed in ["left", "right", "over"] and left > -0.1 and left <= motion.lead_of(side) + 0.02, "%s: it comes down %.2f s before: %s" % [side, left, motion.deed])
		var gone := 0.0
		var again := false
		await _until(func() -> bool:
			again = again or motion.deed in Motion.BLOWS and motion._at < gone
			gone = motion._at if motion.deed in Motion.BLOWS else gone
			return _told.any(func(event: Dictionary) -> bool: return event["kind"] in ["attack", "whiff"]), 60)
		await _frames(3)
		again = again or motion.deed in Motion.BLOWS and motion._at < gone
		t.check(figure.fell == -comes and not again, "%s: once and no more: %s" % [side, [figure.fell, comes, again, gone, motion.deed, motion._at]])
	# Somebody is being asked: the blow has a new time.
	t.rest(foe)
	foe.attack_ready_at = 0
	await _until(func() -> bool: return _view.figures[FOE].data["windup"] == 0, 60)
	sim.Threats.start_swing(sim, foe, _hero())
	var figure: Node3D = _view.figures[FOE]
	await _until(func() -> bool: return figure.data["windup"] > 0 and figure.fell == figure.data["windup"], 90)
	foe.windup_until += 40
	await _until(func() -> bool: return _motion(FOE)._raised > 0.0, 30)
	t.check(_motion(FOE)._raised > 0.2 and figure.fell == 0, "put off: it goes up again")
	foe.windup_until = 0
	sim.guard_attacks = false
	t.groups_done += 1
