extends SceneTree
## A short film of one figure in the real menu, with the build number on the screen.
##   xvfb-run -a -s "-screen 0 1366x768x24" godot --audio-driver Dummy --resolution 1366x768 --fixed-fps 30 \
##     --write-movie /tmp/clip.avi --path game --script res://tests/clip.gd -- cls=0

func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var main: Node = (load("res://main.gd") as Script).new()
	root.add_child(main)
	await create_timer(0.6).timeout
	var stands: Array = root.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node.has_method("wear"))
	for turn in 3: # the three outfits, each through the whole demonstration
		stands[0]._turn = PI * 0.86 # from the front, where the emblem is
		stands[0].play()
		await create_timer(5.5).timeout
		stands[0]._step(1)
	quit()
