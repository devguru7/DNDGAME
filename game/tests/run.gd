extends SceneTree
## godot --headless --path game --script res://tests/run.gd
##
## Without arguments every suite runs in a process of its own, a few at a time: most of
## them wait for the clock or the network. "-- only=test_sim,test_view" runs a part of the
## suites here, "-- serial" all of them one after another in this process.

## Loaded at run time: a script that does not compile must fail the run, not hang it.
## Each line is a process: starting the engine and reading the game takes two seconds of a core, as long as many a suite
## lasts, so the shorter ones go several together, nearly all of those with a window apart from the rest. From the quickest line to the
## slowest by the last full run, which starts them from the end: a long one begun late would keep the whole run waiting.
## The run prints the seconds of each suite. test_view_past aims at runners on a slow line and is not for the rush of the start: it goes last.
const SUITES := [
	"test_feel2d,test_breath,test_grimoire,test_heroes,test_reach,test_kin,test_sim,test_targets,test_unaimed,test_senses,test_pets,test_reactions,test_stocks,test_tempo",
	"test_net,test_inputs,test_lag,test_bard,test_leap,test_warlock,test_ranger,test_finale,test_monk,test_paladin,test_moves",
	"test_regressions,test_round,test_zone,test_backing,test_save,test_stance,test_arms,test_conditions,test_wonders,test_their_arrows",
	"test_mission,test_situations,test_turns,test_harpoon,test_chase,test_barbarian,test_rest,test_block,test_roll,test_sorcerer,test_quiver,test_shots,test_blows,test_foes",
	"test_processes,test_shelter,test_answers,test_hand,test_flight,test_past,test_will,test_gear,test_footing,test_combat,test_mail,test_threats",
	"test_view_lag,test_view,test_view_chase,test_druid,test_ground2d",
	"test_view_beast,test_view_more,test_panels2d,test_view_shelter,test_abilities",
	"test_practice_more,test_blow2d,test_view_gear,test_guise,test_looks",
	"test_practice,test_everybody2d,test_view_pets,test_view_stance,test_view_past",
	"test_view_charms_more,test_pointer2d,test_view_grimoire,test_view_keyed,test_controls",
	"test_shot2d,test_view_lists,test_gifts,test_window,test_quick",
	"test_view_charms,test_view_flight,test_view_roll,test_keyed,test_view_wonders",
	"test_voice,test_walk2d,test_view_deeds,test_view_answers,test_view_block",
	"test_view_hand,test_dangers2d,test_camera2d,test_view2d,test_actor2d",
]

## Said to such a process: the game itself is compiled by the one that started it.
const PART := "part"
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
const GROUPS := 803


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
	for suite in suites:
		if not apart and (only.is_empty() or suite in only):
			paths.append("res://tests/%s.gd" % suite)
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
		await (load("res://tests/%s.gd" % suite) as GDScript).new().run(self)
		if not only.is_empty():
			print("PART %s checks=%d failures=%d script_errors=%d groups=%d seconds=%.1f" % [suite, checks - was[0], failures - was[1], watch.script_errors - was[2], groups_done - was[3], (Time.get_ticks_msec() - begun) / 1000.0])
	if not only.is_empty():
		quit(1 if failures > 0 or watch.script_errors > 0 else 0)
		return
	_verdict()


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
	var seats := clampi(OS.get_processor_count() * 3 + 2, 4, 14) # they mostly wait: a third of a core each
	var line := RegEx.create_from_string("PART (\\S+) checks=(\\d+) failures=(\\d+) script_errors=(\\d+) groups=(\\d+) seconds=(\\S+)")
	var complaint := RegEx.create_from_string("(?m)^(SCRIPT ERROR|ERROR|Parse Error):.*$")
	while not waiting.is_empty() or not running.is_empty() or not paths.is_empty():
		while running.size() < seats and not waiting.is_empty():
			var suites: PackedStringArray = waiting.pop_front()
			var log_file := OS.get_user_data_dir().path_join("run-%d-%s.log" % [OS.get_process_id(), suites[0]])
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
