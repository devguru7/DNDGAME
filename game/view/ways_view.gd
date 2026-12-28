extends RefCounted
## Dice or hands on the player's side: sends what he has chosen in the settings (view/ways_panel.gd), turns the next deed the other way with a
## key, and says the first time what has changed. How each thing is done now is asked of view/aiming.gd (by_hand).

const Settings := preload("res://view/settings.gd")
const Ways := preload("res://core/ways.gd")

const FIRST := {
	Ways.DICE: "Теперь кубиком: щёлкните врага или рядом с ним, решит d20.\n%s — следующий удар или заклинание руками",
	Ways.HANDS: "Теперь руками: цельтесь сами, сильный удар решит короткая игра.\n%s — следующий удар или заклинание кубиком",
}

var view: Node3D
var _met := false # what is kept on this computer has been told to the server


func _init(of: Node3D) -> void:
	view = of
	view._hud.ways.picked.connect(picked)
	view._hud.ways.felt.connect(func(value: String) -> void:
		if not view.master and not view._my_state().is_empty():
			view.client.send_command("feel", {"value": value}))


## The hero of this window is here for the first time: he does things as the settings say, when anybody has ever set them.
func meet() -> void:
	var state: Dictionary = view._my_state()
	if _met or view.master or state.is_empty():
		return
	_met = true
	if Settings.read("feel") != state.get("feel", "plain"):
		view.client.send_command("feel", {"value": Settings.read("feel")})
	if (Settings.read("ways") as Dictionary).is_empty():
		return
	var chosen: Dictionary = view._hud.ways.chosen()
	for sort: String in chosen:
		if chosen[sort] != state["ways"][sort]:
			view.client.send_command("ways", {"sort": sort, "way": chosen[sort]})


func picked(sort: String, way: String) -> void:
	if view.master or view._my_state().is_empty():
		return
	view.client.send_command("ways", {"sort": sort, "way": way})
	if not Settings.read("ways_told"):
		Settings.put("ways_told", true)
		Settings.store()
		view._hud.toast(FIRST[way] % Settings.key_name("eyes"))


## The key: the next blow or spell the other way; once more, and it is as ever.
func flip() -> void:
	var on: bool = not view._my_state()["once"]
	view.client.send_command("once", {"value": on})
	if view.client.snap["table"] == "each":
		view._hud.toast("Следующий удар или заклинание — %s" % ("иначе: " + _others() if on else "как обычно"))


func _others() -> String:
	var ways: Dictionary = view._my_state()["ways"]
	var names := Ways.FOR_ONCE.map(func(sort: String) -> String: return Ways.NAMES[Ways.other(ways[sort])])
	return names[0] if names[0] == names[1] else "удар %s, заклинание %s" % names
