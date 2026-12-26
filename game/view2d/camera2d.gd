extends Node
## Where the flat picture looks: at the body in the player's hands, and aside of it to where the mouse points, for there is more to
## aim at than fits into the picture. A master without a body looks where the keys have led. The body itself is never followed
## late: a long way in one step is shown at once, and only the look aside is smooth. All the numbers of it are here.

const World := preload("res://view2d/world2d.gd")

const CALM := 3.0 # metres around the middle of the window where the mouse moves nothing: a fight at arm's length does not rock the picture
const SHARE := 0.8 # of the way of the mouse past them, for the way of the camera
const SOON := 6.0 # the more, the sooner the camera is there: two thirds of the way in 1 / SOON seconds

var view: Node
var _aside := Vector2.ZERO # pixels of the picture
var _goal := Vector2.ZERO


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 1 # after the figures have moved, or the hero would tremble against the floor


## How far aside to look when the mouse is so far from the middle of the window, both in pixels of the picture. It goes by the place
## in the window and not in the world: the place in the world moves with the camera, and the camera would run after itself.
static func aside(pointer: Vector2) -> Vector2:
	return pointer.normalized() * maxf(0.0, pointer.length() - CALM * World.METRE) * SHARE


## The last word of the frame: a body that goes after the snapshots has moved since follow().
func _process(_delta: float) -> void:
	follow(0.0)


## Called by the game as soon as the own body is where this frame shows it, so that whatever asks what is under the pointer asks the
## picture of this frame.
func follow(delta: float) -> void:
	if not view._controls_body():
		_aside = Vector2.ZERO
		view.world2d.centre_on(view._gm_focus)
		return
	var me: Node3D = view.figures.get(view._my_id())
	if me == null:
		return
	if view._has_mouse() and view.pointer.at.is_finite(): # while a panel has the mouse the picture stays as it is
		_goal = World.whole(aside(view.world2d.off_centre(view.pointer.at)))
	_aside = _aside.lerp(_goal, 1.0 - exp(-delta * SOON))
	view.world2d.centre_on(me.position, _aside)
