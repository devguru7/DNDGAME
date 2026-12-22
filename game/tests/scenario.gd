extends RefCounted
## Reproducible cargo regression from the design, section 3. Excluded from exports.

const C := preload("res://core/config.gd")


func configure(sim: Node) -> void:
	if OS.has_environment("TB_LIFETIME"):
		var tree := Engine.get_main_loop() as SceneTree
		tree.create_timer(float(OS.get_environment("TB_LIFETIME"))).timeout.connect(func() -> void: tree.quit(3))
	# The DTLS check provokes handshake failures on purpose; they are not test errors.
	if OS.has_environment("TB_EXPECT_ERRORS"):
		Engine.print_error_messages = false
	sim.guard_spawn = C.CARGO_CENTER
	sim.guard_attacks = false
	# Fire Bolt d20=4 (+7 = AC 11), 1+1 on the rope, cargo 3+4+5, guard save 7.
	sim.dice.script_faces([4, 1, 1, 3, 4, 5, 7])
