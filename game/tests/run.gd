extends SceneTree
## godot --headless --path game --script res://tests/run.gd

const Unit := preload("res://tests/test_sim.gd")
const Processes := preload("res://tests/test_processes.gd")
const Network := preload("res://tests/test_net.gd")

var checks := 0
var failures := 0
# A script error silently aborts a test group, so every group has to report its end.
var groups_done := 0
const GROUPS := 8


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL " + label)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame # the root window is not in the tree before this
	await Unit.new().run(self)
	await Network.new().run(self)
	await Processes.new().run(self)
	check(groups_done == GROUPS, "only %d of %d test groups ran to the end" % [groups_done, GROUPS])
	if failures == 0:
		print("PASS game checks=%d" % checks)
		quit(0)
	else:
		printerr("FAILED %d of %d checks" % [failures, checks])
		quit(1)
