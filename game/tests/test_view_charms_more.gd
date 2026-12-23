extends "res://tests/test_view_charms.gd"
## The second half of the comparison: what the other classes have besides the wizard's list.


func _parts(port: int) -> void:
	var done := {}
	for id: String in G.list_of("wizard"):
		if G.ALL[id]["shape"] != "auto":
			done[id] = true
	await _tried(port, ["priest", "druid", "bard", "paladin"], done)
	t.check(done.size() == G.ALL.values().filter(func(spell: Dictionary) -> bool: return spell["shape"] != "auto").size(), "every spell has been tried: %d" % done.size())
