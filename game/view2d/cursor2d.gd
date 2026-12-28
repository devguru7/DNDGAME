extends RefCounted
## The cursor of the mouse says what a press would do: a sword over a foe who can be struck, a bubble over somebody to talk to, a barred
## circle where nothing would come of it. Without the pictures it is the one of the system.

const Frames := preload("res://view/frames.gd")
const Map := preload("res://core/map.gd")

const SPOTS := {"cursor": Vector2(1, 1), "cursor_attack": Vector2(13, 1), "cursor_talk": Vector2(4, 13), "cursor_no": Vector2(7, 7)} # the pixel of each that points
const NEAR := 0.9 # metres from somebody's place that is still on him

static var now := "" # what is set, "" for that of the system


static func put(name: String) -> void:
	if name == now:
		return
	var sheet := Frames.piece(name) if name != "" else null
	now = name if sheet != null else ""
	for shape: Input.CursorShape in [Input.CURSOR_ARROW, Input.CURSOR_CROSS]: # the second is the hero's, see GameView._hand_over
		Input.set_custom_mouse_cursor(sheet, shape, SPOTS[name] * Frames.PX if sheet != null else Vector2.ZERO)


## Which one this moment asks for.
static func choose(view: Node) -> String:
	var found: Dictionary = view.pointer.found if view.pointer != null else {}
	if found.is_empty() or not view.pointer.leads() or view._hud.screen.over():
		return "cursor"
	if view._shown.get("reason", "") != "":
		return "cursor_no"
	if found["target"] != 0:
		return "cursor_no" if view._aim.get("blocked", false) else "cursor_attack"
	if found.get("hidden", false):
		return "cursor_no"
	for one: Node3D in [view._scenery.mechanic(), view._deeds.sailor()]:
		if one != null and one.is_visible_in_tree() and Vector2(one.global_position.x - found["level"].x, one.global_position.z - found["level"].z).length() < NEAR:
			return "cursor_talk"
	return "cursor"
