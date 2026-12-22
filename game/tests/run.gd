extends SceneTree
## godot --headless --path game --script res://tests/run.gd

## Loaded at run time: a script that does not compile must fail the run, not hang it.
const SUITES := ["test_sim", "test_mission", "test_heroes", "test_regressions", "test_save", "test_net", "test_view", "test_looks", "test_moves", "test_window", "test_voice", "test_processes"]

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
const GROUPS := 58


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
	# Nothing is worth running if something does not compile; stop at once.
	var paths: Array[String] = ["res://main.gd", "res://sim/match.gd", "res://net/server.gd", "res://view/game_view.gd"]
	for suite: String in SUITES:
		paths.append("res://tests/%s.gd" % suite)
	for path in paths:
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			printerr("FAIL " + path + " does not compile")
			quit(1)
			return
	# "-- only=test_sim,test_view" runs a part of the suite while working on it. A part
	# never prints the PASS line: only the whole suite counts.
	var only := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("only="):
			only = argument.trim_prefix("only=").split(",")
	for suite: String in SUITES:
		if not only.is_empty() and suite not in only:
			continue
		await (load("res://tests/%s.gd" % suite) as GDScript).new().run(self)
	if not only.is_empty():
		print("PART %s checks=%d failures=%d script_errors=%d" % [",".join(only), checks, failures, watch.script_errors])
		quit(1 if failures > 0 or watch.script_errors > 0 else 0)
		return
	check(groups_done == GROUPS, "only %d of %d test groups ran to the end" % [groups_done, GROUPS])
	check(watch.script_errors == 0, "%d script errors during the run" % watch.script_errors)
	if failures == 0:
		print("PASS game checks=%d" % checks)
		quit(0)
	else:
		printerr("FAILED %d of %d checks" % [failures, checks])
		quit(1)
