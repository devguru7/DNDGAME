extends SceneTree
## godot --headless --path game --script res://tests/run.gd
##
## Without arguments every suite runs in a process of its own, a few at a time: most of
## them wait for the clock or the network. "-- only=test_sim,test_view" runs a part of the
## suites here, "-- serial" all of them one after another in this process.

## Loaded at run time: a script that does not compile must fail the run, not hang it.
## From the quickest to the slowest by the last full run, which starts them from the end: a long
## suite begun late would keep the whole run waiting. The run prints the seconds of each.
const SUITES := ["test_foes", "test_tempo", "test_moves", "test_blows", "test_threats", "test_combat", "test_conditions", "test_shots", "test_round", "test_wonders", "test_abilities", "test_monk", "test_finale", "test_controls", "test_their_arrows", "test_reactions", "test_paladin", "test_ranger", "test_arms", "test_sorcerer", "test_pets", "test_gear", "test_warlock", "test_save", "test_heroes", "test_unaimed", "test_sim", "test_flight", "test_looks", "test_kin", "test_barbarian", "test_hand", "test_grimoire", "test_view_wonders", "test_bard", "test_guise", "test_situations", "test_reach", "test_keyed", "test_view_deeds", "test_druid", "test_view_grimoire", "test_view_pets", "test_view_keyed", "test_window", "test_regressions", "test_view_gear", "test_gifts", "test_mission", "test_view_flight", "test_view", "test_view_hand", "test_view_more", "test_processes", "test_view_charms_more", "test_view_charms", "test_net", "test_voice", "test_view_beast", "test_practice"]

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
const GROUPS := 435


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL " + label)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame # the root window is not in the tree before this
	OS.add_logger(watch)
	# A part never prints the PASS line: only the whole suite counts.
	var only := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("only="):
			only = argument.trim_prefix("only=").split(",")
	# Nothing is worth running if something does not compile; stop at once. The whole run looks at
	# every suite before it starts one, a part only at its own: compiling all of them takes seven
	# seconds of a core, and fifty processes doing that over again were half of the whole run.
	var paths: Array[String] = ["res://main.gd", "res://sim/match.gd", "res://net/server.gd", "res://view/game_view.gd"]
	for suite: String in SUITES:
		if only.is_empty() or suite in only:
			paths.append("res://tests/%s.gd" % suite)
	for path in paths:
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			printerr("FAIL " + path + " does not compile")
			quit(1)
			return
	if only.is_empty() and "serial" not in OS.get_cmdline_user_args():
		await _apart()
		_verdict()
		return
	for suite: String in SUITES:
		if not only.is_empty() and suite not in only:
			continue
		await (load("res://tests/%s.gd" % suite) as GDScript).new().run(self)
	if not only.is_empty():
		print("PART %s checks=%d failures=%d script_errors=%d groups=%d" % [",".join(only), checks, failures, watch.script_errors, groups_done])
		quit(1 if failures > 0 or watch.script_errors > 0 else 0)
		return
	_verdict()


## Every suite in its own process; its output is repeated here and its counts are added up.
func _apart() -> void:
	var waiting := SUITES.duplicate() # a constant is read-only
	waiting.reverse() # the longest are at the end of the list
	var running := {} # process -> [suite, log file, started]
	var seats := clampi(OS.get_processor_count() * 2, 4, 12) # they mostly wait: a third of a core each
	var line := RegEx.create_from_string("PART (\\S+) checks=(\\d+) failures=(\\d+) script_errors=(\\d+) groups=(\\d+)")
	var complaint := RegEx.create_from_string("(?m)^(SCRIPT ERROR|ERROR|Parse Error):.*$")
	while not waiting.is_empty() or not running.is_empty():
		while running.size() < seats and not waiting.is_empty():
			var suite: String = waiting.pop_front()
			var log_file := OS.get_user_data_dir().path_join("run-%d-%s.log" % [OS.get_process_id(), suite])
			var id := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
				"--log-file", log_file, "--script", "res://tests/run.gd", "--", "only=" + suite])
			running[id] = [suite, log_file, Time.get_ticks_msec()]
		await create_timer(0.1).timeout
		for id: int in running.keys():
			if OS.is_process_running(id):
				continue
			var suite: String = running[id][0]
			var text := FileAccess.get_file_as_string(running[id][1])
			DirAccess.remove_absolute(running[id][1])
			var found := line.search(text)
			var clean: bool = found != null and found.get_string(1) == suite and OS.get_process_exit_code(id) == 0
			print("%s: %.1f s" % [suite, (Time.get_ticks_msec() - running[id][2]) / 1000.0])
			if not clean:
				print(text.strip_edges()) # where a child has no console of its own
			check(clean, "%s ran to the end without failures" % suite)
			var noise := complaint.search(text) # the build script of the kit refuses such output too
			check(noise == null, "%s prints an engine error: %s" % [suite, "" if noise == null else noise.get_string().left(200)])
			if found != null:
				checks += int(found.get_string(2))
				failures += int(found.get_string(3))
				watch.script_errors += int(found.get_string(4))
				groups_done += int(found.get_string(5))
			running.erase(id)


func _verdict() -> void:
	check(groups_done == GROUPS, "only %d of %d test groups ran to the end" % [groups_done, GROUPS])
	check(watch.script_errors == 0, "%d script errors during the run" % watch.script_errors)
	if failures == 0:
		print("PASS game checks=%d" % checks)
		quit(0)
	else:
		printerr("FAILED %d of %d checks" % [failures, checks])
		quit(1)
