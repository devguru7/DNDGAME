extends SceneTree
## godot --headless --path game --script res://tests/run.gd

## Loaded at run time: a script that does not compile must fail the run, not hang it.
const SUITES := ["test_sim", "test_mission", "test_net", "test_processes"]

var checks := 0
var failures := 0
# A script error silently aborts a test group, so every group has to report its end.
var groups_done := 0
const GROUPS := 17


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL " + label)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame # the root window is not in the tree before this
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
	for suite: String in SUITES:
		await (load("res://tests/%s.gd" % suite) as GDScript).new().run(self)
	check(groups_done == GROUPS, "only %d of %d test groups ran to the end" % [groups_done, GROUPS])
	if failures == 0:
		print("PASS game checks=%d" % checks)
		quit(0)
	else:
		printerr("FAILED %d of %d checks" % [failures, checks])
		quit(1)
