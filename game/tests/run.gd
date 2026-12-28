extends SceneTree
## godot --headless --path game --script res://tests/run.gd
##
## Without arguments every suite runs in a process of its own, a few at a time: most of
## them wait for the clock or the network. "-- only=test_sim,test_view" runs a part of the
## suites here, "-- serial" all of them one after another in this process. "test_view2d:bare" is the same suite without the
## pictures of game/assets/sprites: the flat picture has to do without them as well as with them.

## Loaded at run time: a script that does not compile must fail the run, not hang it.
## Each line is a process: starting the engine and reading the game takes two seconds of a core, as long as many a suite
## lasts, so the shorter ones go several together, up to eighty seconds of them. From the quickest line to the
## slowest by the last full run, which starts them from the end: a long one begun late would keep the whole run waiting.
## The run prints the seconds of each suite. test_view_past aims at runners on a slow line and is not for the rush of the start: it goes last.
const SUITES := [
	"test_view_past",
	"test_gear,test_footing,test_paladin,test_reactions,test_monk,test_conditions,test_combat,test_quiver,test_ground2d,test_their_arrows,test_moves",
	"test_view_pets,test_breath,test_situations,test_keyed,test_answers,test_view_stance",
	"test_heroes,test_flight,test_rest,test_save,test_zone,test_own_fire,test_wrest,test_way,test_games,test_trials,test_ease,test_throw,test_guard,test_past,test_backing,test_will,test_targets,test_warlock,test_unaimed,test_round,test_controls,test_quick,test_block,test_senses,test_arms,test_ranger,test_sorcerer",
	"test_view,test_everybody2d,test_view_grimoire",
	"test_view_lists,test_mission",
	"test_shelter,test_reach,test_grimoire,test_book,test_gestures,test_guise,test_view_answers,test_bard,test_view2d,test_finale",
	"test_view_chase,test_feel2d,test_window,test_view_shelter,test_mail",
	"test_view_lag,test_view_keyed,test_shots,test_view_games",
	"test_processes,test_view_gear",
	"test_view_charms_more,test_inputs,test_wonders",
	"test_dangers2d,test_walk2d,test_blows,test_motion2d",
	"test_actor2d:bare,test_feel2d:bare,test_pointer2d:bare",
	"test_blow2d:bare,test_shot2d:bare,test_art2d,test_ground2d:bare",
	"test_regressions,test_camera2d,test_lag,test_tempo",
	"test_view_charms,test_turns,test_roll",
	"test_view_book,test_view_gestures,test_view_beast,test_druid,test_stocks,test_foes",
	"test_practice_more,test_view_deeds,test_threats",
	"test_view_hand,test_view_roll",
	"test_shot2d,test_panels2d,test_pets",
	"test_deed_bar,test_windows,test_die,test_die:bare",
	"test_effects2d,test_effects2d:bare",
	"test_practice,test_gifts,test_hand,test_at_hand2d",
	"test_pointer2d,test_view_flight",
	"test_blow2d,test_view_more,test_abilities",
	"test_looks,test_view_wonders,test_harpoon,test_leap,test_view_block,test_barbarian,test_actor2d,test_kin,test_sim,test_chase,test_stance,test_help",
	"test_net",
	"test_ring2d,test_school2d",
	"test_voice",
]

## Said to such a process: the game itself is compiled by the one that started it.
const PART := "part"
const BARE := ":bare"
const NO_CODE := " does not compile"

## A script error anywhere fails the run, even inside a signal handler.
class Watch extends Logger:
	var script_errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, error_type: int, _traces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			script_errors += 1

var watch := Watch.new()
var checks := 0
var failures := 0
# A script error silently aborts a test group, so every group has to report its end.
var groups_done := 0
const GROUPS := 1001


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL " + label)


## The action is there and the hands are free, whichever way of fighting it is.
func rest(actor: Node) -> void:
	actor.attack_ready_at = 0
	actor.hands_at = 0
	actor.blows = 0
	actor.extra_until = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame # the root window is not in the tree before this
	OS.add_logger(watch)
	Engine.max_fps = 60 # as on a player's screen; without one the engine draws the window 145 times a second
	# A part never prints the PASS line: only the whole suite counts.
	var only := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("only="):
			only = argument.trim_prefix("only=").split(",")
	# Nothing is worth running if something does not compile; stop at once. The whole run looks at the
	# game while the first suites are already going, and every process at its own suites: compiling takes
	# a core for two seconds the game and a dozen all the suites, so nothing is compiled twice.
	var paths: Array[String] = []
	if PART not in OS.get_cmdline_user_args():
		paths.assign(["res://main.gd", "res://sim/match.gd", "res://net/server.gd", "res://view/game_view.gd"])
	var suites := ",".join(SUITES).split(",")
	var apart := only.is_empty() and "serial" not in OS.get_cmdline_user_args()
	for name in only:
		if name not in suites:
			suites.append(name) # any suite may be asked for bare
	for suite in suites:
		if not apart and (only.is_empty() or suite in only):
			paths.append(_path(suite))
	if not apart:
		for path in paths:
			if not _compiles(path):
				quit(1)
				return
	if apart:
		if not await _apart(paths):
			quit(1)
			return
		_verdict()
		return
	for suite in suites:
		if not only.is_empty() and suite not in only:
			continue
		var was := [checks, failures, watch.script_errors, groups_done]
		var begun := Time.get_ticks_msec()
		var tests: Object = (load(_path(suite)) as GDScript).new()
		(load("res://view2d/art2d.gd") as GDScript).off = suite.ends_with(BARE)
		(load("res://core/games/deck.gd") as GDScript).on = false # the suites of the small games turn them on
		await tests.run(self)
		if not only.is_empty():
			print("PART %s checks=%d failures=%d script_errors=%d groups=%d seconds=%.1f" % [suite, checks - was[0], failures - was[1], watch.script_errors - was[2], groups_done - was[3], (Time.get_ticks_msec() - begun) / 1000.0])
	if not only.is_empty():
		quit(1 if failures > 0 or watch.script_errors > 0 else 0)
		return
	_verdict()


func _path(suite: String) -> String:
	return "res://tests/%s.gd" % suite.trim_suffix(BARE)


func _compiles(path: String) -> bool:
	var script := load(path) as GDScript
	if script != null and script.can_instantiate():
		return true
	printerr("FAIL " + path + NO_CODE)
	return false


## The suites in processes of their own; the output is repeated here and the counts are added up.
## Meanwhile the game itself, `paths`, is compiled here. Returns false if it or a suite does not compile: then nothing goes on.
func _apart(paths: Array[String]) -> bool:
	var waiting: Array[PackedStringArray] = []
	for together: String in SUITES:
		waiting.append(together.split(","))
	waiting.reverse() # the longest are at the end of the list
	var running := {} # process -> [suites, log file]
	var seats := clampi(OS.get_processor_count() * 5 / 2, 4, 10) # they mostly wait; with more of them at once the windows of the game starve, and whatever counts frames fails
	var line := RegEx.create_from_string("PART (\\S+) checks=(\\d+) failures=(\\d+) script_errors=(\\d+) groups=(\\d+) seconds=(\\S+)")
	var complaint := RegEx.create_from_string("(?m)^(SCRIPT ERROR|ERROR|Parse Error):.*$")
	while not waiting.is_empty() or not running.is_empty() or not paths.is_empty():
		while running.size() < seats and not waiting.is_empty():
			var suites: PackedStringArray = waiting.pop_front()
			var log_file := OS.get_user_data_dir().path_join("run-%d-%s.log" % [OS.get_process_id(), suites[0].replace(":", "-")])
			var id := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
				"--log-file", log_file, "--script", "res://tests/run.gd", "--", "only=" + ",".join(suites), PART])
			running[id] = [suites, log_file]
		if paths.is_empty():
			await create_timer(0.1).timeout
		elif not _compiles(paths.pop_front()):
			_stop(running)
			return false
		for id: int in running.keys():
			if OS.is_process_running(id):
				continue
			var suites: PackedStringArray = running[id][0]
			var text := FileAccess.get_file_as_string(running[id][1])
			DirAccess.remove_absolute(running[id][1])
			var told := {}
			for found in line.search_all(text):
				told[found.get_string(1)] = found
			var ended := OS.get_process_exit_code(id) == 0
			if told.is_empty() and text.contains(NO_CODE):
				print(text.strip_edges())
				_stop(running)
				return false
			var noise := complaint.search(text) # the build script of the kit refuses such output too
			if not ended or told.size() < suites.size():
				print(text.strip_edges()) # where a child has no console of its own
			for suite in suites:
				var found: RegExMatch = told.get(suite)
				check(ended and found != null, "%s ran to the end without failures" % suite)
				check(noise == null, "%s prints an engine error: %s" % [suite, "" if noise == null else noise.get_string().left(200)])
				if found == null:
					continue
				print("%s: %s s" % [suite, found.get_string(6)])
				checks += int(found.get_string(2))
				failures += int(found.get_string(3))
				watch.script_errors += int(found.get_string(4))
				groups_done += int(found.get_string(5))
			running.erase(id)
	return true


func _stop(running: Dictionary) -> void:
	for id: int in running:
		OS.kill(id)
		DirAccess.remove_absolute(running[id][1])


func _verdict() -> void:
	check(groups_done == GROUPS, "only %d of %d test groups ran to the end" % [groups_done, GROUPS])
	check(watch.script_errors == 0, "%d script errors during the run" % watch.script_errors)
	if failures == 0:
		print("PASS game checks=%d" % checks)
		quit(0)
	else:
		printerr("FAILED %d of %d checks" % [failures, checks])
		quit(1)
