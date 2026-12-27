extends "res://tests/test_heroes.gd"
## The length of a round is one number, C.ROUND_SECONDS. With a six in its place every span is what it was
## before it became that number. The same scripts with a four in its place shrink every span of the
## rules by a third and leave everything else alone: in the tables, in a running match, on the screen.
## The game itself, whatever its number is now, is held against the six in the same way.

const Clock := preload("res://core/clock.gd")
const Grimoire := preload("res://core/grimoire.gd")
const NUMBER := "const ROUND_SECONDS := %d\n"
const FIRST := 6
const OTHER := 4
## The words at every length the owner may choose, and at the other one: see _words.
const COLUMNS := [FIRST, OTHER, 8, 10]
const GUARD := 100
## The spans of core/config.gd that are rounds, minutes and hours of the rules, in ticks at six seconds.
## A new constant there is found by `_tables`: it either hangs on the round and stands here, or does not.
const SPANS := {
	"ROUND": 180, "MINUTE": 1800, "HOUR": 108000,
	"BONUS_TICKS": 180, "REACTION_TICKS": 180, "SLOT_LOCK_TICKS": 180, "DEATH_SAVE_TICKS": 180, "ESCAPE_TICKS": 180, "STEADY_TICKS": 180,
	"SAP_TICKS": 180, "VEX_TICKS": 360, "SNEAK_TICKS": 180, "RECKLESS_TICKS": 180, "TRIP_TICKS": 180, "SHIELD_TICKS": 180, "BURN_TICKS": 180, "VOW_TICKS": 180,
	"CUNNING_TICKS": 90, "SURGE_TICKS": 90, "WITHDRAW_TICKS": 45, "STEP_BACK_TICKS": 30,
	"RAGE_TICKS": 360, "RAGE_LONGEST": 18000, "MOCK_TICKS": 360, "WISP_TICKS": 360, "ICE_TICKS": 360,
	"BLESS_TICKS": 1800, "POISON_TICKS": 1800, "PATTERN_TICKS": 1800, "ENTANGLE_TICKS": 1800, "SMITE_TICKS": 1800, "SNARE_TICKS": 1800, "HASTE_TICKS": 1800,
	"HEELS_TICKS": 1800, "REVIVE_TICKS": 1800, "INNATE_TICKS": 1800, "BREATH_TICKS": 1800, "DREAD_TICKS": 1800, "HOLD_TICKS": 1800, "RITE_TICKS": 1800, "KIN_SOUND_TICKS": 1800,
	"FAITH_TICKS": 18000, "STORM_TICKS": 18000, "BLADE_TICKS": 18000, "SPIKE_TICKS": 18000, "GLOOM_TICKS": 18000, "KIN_LARGE_TICKS": 18000, "KIN_TREMOR_TICKS": 18000,
	"BARDIC_LASTS": 108000, "MARK_TICKS": 108000, "TRACKLESS_TICKS": 108000, "STRIDE_TICKS": 108000, "SHAPE_LASTS": 216000, "HEX_TICKS": 864000,
}
## Where else in the tables of core/ a span of the rules lies: file and the end of the path to it.
const ELSEWHERE := {"grimoire": ["MINUTE", "HOUR", "DAY", "lasts", "for"], "pets": ["interval"], "hand": ["SAP_AGAIN", "BREATH", "ROLL_BREATH", "DASH_BREATH", "RUN_AGAIN", "DASH_REST", "DASH_PAUSE", "STANCE_PAUSE", "ELUDE_TICKS", "WITHDRAW_AGAIN", "BOSS_DAZE_AGAIN"]}
## Seconds and minutes written out on the screen that do not hang on the round: file -> what they are.
const OWN_SECONDS := {
	"res://core/situations.gd": 3, # the scene of the lighthouse: the second lookout is late, the guard is away, the watch looks at the sea
	"res://view/save_panel.gd": 2, # the autosave; the time of a save
	"res://view/game_view.gd": 2, # the lock, the mirror
	"res://net/server.gd": 1, # too many wrong codes
	"res://sim/proposals.gd": 2, # slowed by the master
	"res://view/bag_panel.gd": 1, # the quiet that a thing asks for
}

const FOLDERS := ["core", "core/games", "core/games/cards", "sim", "view"]
const FOLDERS_BACK := ["core/games/cards", "core/games", "core", "sim", "view"] # the inner ones first
var _six := "user://round-%d-six" % OS.get_process_id()
var _root := "user://round-%d" % OS.get_process_id()


func run(tree: SceneTree) -> void:
	t = tree
	_copy(_six, FIRST)
	_copy(_root, OTHER)
	t.groups_done += 1
	_tables()
	await _in_a_match()
	_words()
	_screen()
	_clear()


## The game of core/, sim/ and the master's tools with the other number in it, read from user://.
func _copy(to: String, seconds: int) -> void:
	var changed := 0
	for folder: String in FOLDERS:
		DirAccess.make_dir_recursive_absolute(to.path_join(folder))
		for file in ["gm_tools.gd"] if folder == "view" else Array(DirAccess.get_files_at("res://" + folder)):
			if file.get_extension() != "gd":
				continue
			var source := FileAccess.get_file_as_string("res://%s/%s" % [folder, file])
			changed += source.count(NUMBER % C.ROUND_SECONDS)
			source = source.replace(NUMBER % C.ROUND_SECONDS, NUMBER % seconds)
			for part: String in ["core", "sim"]:
				source = source.replace("res://%s/" % part, to.path_join(part) + "/")
			var out := FileAccess.open(to.path_join(folder).path_join(file), FileAccess.WRITE)
			out.store_string(source)
			out.close()
	t.check(changed == 1 and C.ROUND_SECONDS in COLUMNS and C.ROUND_SECONDS != OTHER, "the length of a round is written in one place and is one of those the words are known for: %d" % C.ROUND_SECONDS)


func _clear() -> void:
	for root: String in [_six, _root]:
		for folder: String in FOLDERS_BACK:
			for file in DirAccess.get_files_at(root.path_join(folder)):
				DirAccess.remove_absolute(root.path_join(folder).path_join(file))
			DirAccess.remove_absolute(root.path_join(folder))
		t.check(DirAccess.remove_absolute(root) == OK, "nothing is left behind")


## Every number of every table of core/, the same or in the ratio of the two rounds.
func _tables() -> void:
	var now := (load(_six + "/core/config.gd") as GDScript).get_script_constant_map()
	for id: String in SPANS:
		t.check(now.get(id) == SPANS[id], "%s is still %d ticks: %s" % [id, SPANS[id], now.get(id)])
	var seen := _beside(_root, OTHER)
	_beside("res://", C.ROUND_SECONDS)
	for id: String in SPANS:
		t.check(seen.has("config/" + id), id + " hangs on the round")
	var lasting := 0
	for id: String in Grimoire.ALL:
		for field: String in ["lasts", "for"]:
			if Grimoire.ALL[id].has(field):
				lasting += 1
				t.check(seen.has("grimoire/ALL/%s/%s" % [id, field]), "%s, %s hangs on the round" % [id, field])
	t.check(lasting > 45, "the grimoire is looked through: %d" % lasting)
	t.check(seen.has("pets/TINY/interval"), "a familiar strikes once a round")
	# Whoever writes a round, a minute or an hour as a number of ticks is found here.
	# So are a minute and an hour of now; a round of now is not, being too like the ticks of a scene.
	var spans := [180, 1800, 18000, 108000, 216000, 864000, 2592000] + [1, 10, 60, 120, 480, 1440].map(func(minutes: int) -> int: return minutes * C.MINUTE)
	var literal := RegEx.create_from_string("(^|[^0-9.])(%s)([^0-9.]|$)" % "|".join(spans))
	for folder: String in ["res://core", "res://sim"]:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() != "gd":
				continue
			var found := Array(FileAccess.get_file_as_string(folder.path_join(file)).split("\n")).filter(func(line: String) -> bool: return literal.search(line.get_slice("#", 0)) != null)
			t.check(found.is_empty(), "%s counts from C.ROUND: %s" % [file, found])
	t.groups_done += 1


## Every table with six seconds in it and with so many. Returns what differs, all of it known and in that ratio.
func _beside(root: String, seconds: int) -> Dictionary:
	var seen := {}
	for file in DirAccess.get_files_at("res://core"):
		if file.get_extension() != "gd":
			continue
		var name := file.get_basename()
		var here := (load(_six.path_join("core").path_join(file)) as GDScript).get_script_constant_map()
		var there := (load(root.path_join("core").path_join(file)) as GDScript).get_script_constant_map()
		t.check(here.keys() == there.keys(), name + ": the same constants")
		if name == "clock": # it is all words: see _words
			continue
		var moved := []
		for id: String in here:
			_compare(here[id], there.get(id), id, moved)
		for entry: Array in moved:
			var last: String = entry[0].get_slice("/", entry[0].get_slice_count("/") - 1)
			if name == "config" and last == "ROUND_SECONDS":
				continue
			var known: bool = SPANS.has(entry[0]) if name == "config" else last in ELSEWHERE.get(name, [])
			t.check(known and entry[1] * seconds == entry[2] * FIRST, "%s, %s: %s and %s" % [name, entry[0], entry[1], entry[2]])
			seen[name + "/" + entry[0]] = true
	return seen


## Numbers that differ, as [path, here, there]. Scripts and words are not compared.
func _compare(here: Variant, there: Variant, path: String, out: Array) -> void:
	if here is Dictionary and there is Dictionary:
		for key: Variant in here:
			_compare(here[key], there.get(key), "%s/%s" % [path, key], out)
	elif here is Array and there is Array and here.size() == there.size():
		for i: int in here.size():
			_compare(here[i], there[i], "%s/%d" % [path, i], out)
	elif not here is Object and not here is String and (typeof(here) != typeof(there) or here != there):
		out.append([path, here, there])


## The same deeds in a match of each length: what is of the rules shrinks, what is of the body does not.
func _in_a_match() -> void:
	var six := await _deeds(_six + "/")
	var four := await _deeds(_root + "/")
	var now := await _deeds("res://")
	var rules := {
		"bonus": 180, "reaction": 180, "step back": 30, "surge": 90, "second death save": 180, "bless": 1800, "rage": 360, "rage at most": 18000,
		"blinded": 180, "frightened": 360, "burns again": 180, "slot": 180, "a wonder, 1 min": 1800, "a wonder, 10 min": 18000, "a wonder, 8 h": 108000,
	}
	var bodies := {"sword": C.SWORD_INTERVAL, "wind-up": C.GUARD_WINDUP, "dodge": C.DODGE_COOLDOWN, "getting up": C.STAND_UP_TICKS, "slowed by the master": 300}
	for id: String in rules:
		t.check(six.get(id) == rules[id] and four.get(id) == rules[id] * OTHER / FIRST and now.get(id) == rules[id] * C.ROUND_SECONDS / FIRST, "%s: %s, %s and now %s ticks" % [id, six.get(id), four.get(id), now.get(id)])
	for id: String in bodies:
		t.check(six.get(id) == bodies[id] and four.get(id) == bodies[id] and now.get(id) == bodies[id], "%s is not of the rules: %s, %s and now %s ticks" % [id, six.get(id), four.get(id), now.get(id)])
	t.check(six.size() == rules.size() + bodies.size() and now.size() == six.size(), "every span is compared: %d" % six.size())
	t.groups_done += 1


## What was measured, in ticks, in a match made of the scripts of this folder.
func _deeds(root: String) -> Dictionary:
	var out := {}
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim: Node = (load(root + "sim/match.gd") as GDScript).new()
	world.add_child(sim)
	for entry: Array in [[1, "fighter"], [2, "priest"], [3, "barbarian"], [4, "wizard"]]:
		sim.add_hero(entry[0], entry[1])
	await t.physics_frame
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	sim.take_events()
	var guard: Node = sim.actors[GUARD]
	var fighter: Node = sim.actors[1]
	for id: int in [1, 2, 3, 4]:
		sim.actors[id].position = Vector3(id * 1.2 - 3.0, 0, 6)
	guard.position = Vector3(6, 0, 6)
	fighter.hp = 10
	t.check(sim.command(1, "skill", {"n": 2}) == "", root + ": second wind")
	out["bonus"] = fighter.bonus_ready_at - sim.tick
	out["step back"] = fighter.disengage_until - sim.tick
	t.check(sim.command(1, "skill", {"n": 3}) == "", root + ": surge")
	out["surge"] = fighter.surge_until - sim.tick
	fighter.surge_swings = 0
	fighter.position = guard.position + Vector3(-1.2, 0, 0)
	fighter.face_towards(guard.position)
	fighter.attack_ready_at = 0
	t.check(sim.command(1, "attack", {"target": GUARD}) == "", root + ": a blow")
	out["sword"] = fighter.attack_ready_at - sim.tick
	sim.Tempo.spend_reaction(sim, guard)
	out["reaction"] = guard.reaction_ready_at - sim.tick
	sim.Threats.start_swing(sim, guard, fighter)
	out["wind-up"] = guard.windup_until - sim.tick
	guard.windup_until = 0
	t.check(sim.command(2, "skill", {"n": 2}) == "", root + ": bless")
	out["bless"] = sim.actors[2].conc["until"] - sim.tick
	out["slot"] = sim.actors[2].slot_lock_until - sim.tick
	t.check(sim.command(3, "skill", {"n": 2}) == "", root + ": rage")
	out["rage"] = sim.actors[3].rage_until - sim.tick
	out["rage at most"] = sim.actors[3].rage_ends - sim.tick
	sim.command(3, "dodge", {"dir": Vector2.RIGHT})
	out["dodge"] = sim.actors[3].dodge_ready_at - sim.tick
	var wizard: Node = sim.actors[4]
	wizard.fall_out()
	sim.stand_up(wizard)
	out["getting up"] = wizard.stands_at - sim.tick
	for effect: Array in [["blind_foe", "blinded"], ["scare_foe", "frightened"]]:
		sim._effects.append({"effect": effect[0], "seat": 1, "about": "guard", "by": "judge", "target": GUARD})
		sim._apply_effects()
		for entry: Dictionary in guard.ailments:
			if entry["kind"] == effect[1]:
				out[effect[1]] = entry["until"] - sim.tick
	sim._effects.append({"effect": "slow_foe", "seat": 1, "about": "guard", "by": "judge", "target": GUARD})
	sim._apply_effects()
	out["slowed by the master"] = guard.slow_until - sim.tick
	for entry: Array in [["1 мин", "a wonder, 1 min"], ["до 10 мин", "a wonder, 10 min"], ["до 8 ч", "a wonder, 8 h"]]:
		out[entry[1]] = (load(root + "sim/wonders.gd") as GDScript).call("_lasts", {"lasts": entry[0]})
	# Two spans that have to pass: one lies dying, another burns.
	guard.position = Vector3(11, 0, -8)
	sim.actors[3].ablaze = sim.tick + 1
	sim.actors[3].hp = 40
	sim.hurt(wizard, wizard.hp, false)
	var burnt := []
	var saves := []
	for i in 2 * C.ROUND + 40:
		sim.dice._queue.clear()
		sim.dice.script_faces([10, 10, 10, 10])
		sim.step()
		for event: Dictionary in sim.take_events():
			if event["kind"] == "death_save" and event["data"]["actor"] == 4:
				saves.append(sim.tick)
			elif event["kind"] == "scorched" and event["data"]["actor"] == 3:
				burnt.append(sim.tick)
	out["second death save"] = saves[1] - saves[0] if saves.size() > 1 else 0
	out["burns again"] = burnt[1] - burnt[0] if burnt.size() > 1 else 0
	world.queue_free()
	return out


## What the player reads: at six seconds, at the other number and in the game itself. The columns are COLUMNS.
func _words() -> void:
	const TOLD := {"ROUND": ["6 с", "4 с", "8 с", "10 с"], "TWO_ROUNDS": ["12 с", "8 с", "16 с", "20 с"], "HALF_ROUND": ["3 с", "2 с", "4 с", "5 с"], "MINUTE": ["минута", "40 с", "80 с", "100 с"],
		"A_MINUTE": ["минуту", "40 с", "80 с", "100 с"], "OF_MINUTE": ["минуты", "40 с", "80 с", "100 с"], "TEN_MINUTES": ["10 минут", "6 мин 40 с", "13 мин 20 с", "16 мин 40 с"]}
	const OF_BOOK := {"1 мин": ["1 мин", "40 с", "1 мин 20 с", "1 мин 40 с"], "до 10 мин": ["до 10 мин", "до 6 мин 40 с", "до 13 мин 20 с", "до 16 мин 40 с"], "1 ч": ["1 ч", "40 мин", "1 ч 20 мин", "1 ч 40 мин"],
		"до 8 ч": ["до 8 ч", "до 5 ч 20 мин", "до 10 ч 40 мин", "до 13 ч 20 мин"], "24 ч": ["24 ч", "16 ч", "32 ч", "40 ч"]}
	# The master's own spans: what the button says is what the server counts.
	const BUTTONS := [["6 секунд", "30 секунд", "минуту"], ["4 секунды", "20 секунд", "40 секунд"], ["8 секунд", "40 секунд", "80 секунд"], ["10 секунд", "50 секунд", "100 секунд"]]
	for game: Array in [[_six, FIRST], [_root, OTHER], ["res://", C.ROUND_SECONDS]]:
		var root: String = game[0]
		var column := COLUMNS.find(game[1])
		var clock := load(root.path_join("core/clock.gd")) as GDScript
		for id: String in TOLD:
			var told: String = clock.get_script_constant_map()[id]
			t.check(told == TOLD[id][column], "%d s: %s is told as %s" % [game[1], id, told])
		for term: String in OF_BOOK:
			t.check(clock.call("told", term) == OF_BOOK[term][column], "%d s: %s of the book: %s" % [game[1], term, clock.call("told", term)])
		for term: String in ["мгновенно", "10 дн.", "действие"]:
			t.check(clock.call("told", term) == term, "%d s: %s is no span" % [game[1], term])
		var ten: String = TOLD["TEN_MINUTES"][column]
		for entry: Array in [["core/abilities.gd", "ensnare", "1d6 каждые " + TOLD["ROUND"][column]], ["core/abilities.gd", "sacred_weapon", "светится " + ten], ["core/grimoire.gd", "bane", OF_BOOK["1 мин"][column]], ["core/grimoire.gd", "fly", OF_BOOK["до 10 мин"][column].trim_prefix("до ")]]:
			var about: String = (load(root.path_join(entry[0])) as GDScript).call("about", entry[1])
			t.check(entry[2] in about and (column == 0 or entry[2] != "" and "1d6 каждые 6 с" not in about and "10 минут" not in about and "10 мин." not in about), "%d s, %s: %s" % [game[1], entry[1], about])
		var things: Dictionary = (load(root.path_join("core/items.gd")) as GDScript).get_script_constant_map()["ALL"]
		var minute: String = TOLD["A_MINUTE"][column]
		t.check(TOLD["MINUTE"][column] + " Ускорения" in things["potion_speed"]["text"] and minute + " шаг вдвое" in things["boots_speed"]["text"] and ten + " в день" in things["boots_speed"]["text"], "%d s: the things too: %s | %s" % [game[1], things["potion_speed"]["text"], things["boots_speed"]["text"]])
		var judged: Dictionary = (load(root.path_join("sim/proposals.gd")) as GDScript).get_script_constant_map()["CONSEQUENCES"]
		t.check(judged["blind_foe"] == "Враг ослеплён на " + TOLD["ROUND"][column] and judged["bind_foe"] == "Враг опутан на " + TOLD["TWO_ROUNDS"][column] and judged["slow_foe"] == "Враг замедлен на 10 с", "%d s: and the consequences the master chooses from" % game[1])
		var tools: Node = (load(root.path_join("view/gm_tools.gd")) as GDScript).new()
		t.root.add_child(tools)
		var spans: OptionButton = tools._span
		var labels := range(spans.item_count).map(func(i: int) -> String: return spans.get_item_text(i))
		var seconds := range(spans.item_count).map(func(i: int) -> int: return tools.SPANS[i] / C.TPS)
		t.check(labels == BUTTONS[column] + ["пока не сниму"] and seconds == [game[1], 5 * game[1], 10 * game[1], 0], "%d s: the master lays a condition for %s: %s" % [game[1], labels, seconds])
		tools.free()
	t.check(Clock.span(150) == "5 с" and Clock.span(2700) == "1 мин 30 с" and Clock.span(0) == "0 мин", "any span is told")
	t.groups_done += 1


## A span of the rules is not written out by hand anywhere on the screen.
func _screen() -> void:
	var span := RegEx.create_from_string("(^|[^0-9.,])(2|3|4|5|6|8|10|12|16|20) с([^а-яё]|$)|минут|секунд|[0-9] мин")
	var seen := 0
	for folder: String in ["res://core", "res://sim", "res://net", "res://view", "res://voice"]:
		for file in DirAccess.get_files_at(folder):
			var path := folder.path_join(file)
			if file.get_extension() != "gd" or path in ["res://core/clock.gd", "res://core/wonders.gd"]: # the words themselves; the book, told by Clock.told
				continue
			seen += 1
			var found := []
			for line in FileAccess.get_file_as_string(path).split("\n"):
				if not line.strip_edges().begins_with("#") and span.search(line) != null:
					found.append(line.strip_edges().left(90))
			t.check(found.size() == OWN_SECONDS.get(path, 0), "%s takes the length of a round from core/clock.gd: %s" % [path, found])
	t.check(seen > 60, "all the files are looked through: %d" % seen)
	t.groups_done += 1
