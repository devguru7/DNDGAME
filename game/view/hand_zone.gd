extends Control
## The strip under the crosshair in the new way of fighting: the zone of a blow at arm's length as
## wide as it is on the screen where the foe stands, with what is forgiven beyond the body, and the
## mark where the blow goes now. Whatever the mark is over is what the server will answer: the
## borders are Hand.zone's, the direction is the one the blow is judged by.

const Hand := preload("res://core/hand.gd")

const BELOW := 34.0 # pixels under the crosshair: the hint starts lower
const WIDEST := 240.0 # to each side
const COLORS := {"poor": Color(0.85, 0.35, 0.3), "clean": Color(0.92, 0.95, 1.0), "perfect": Color(1.0, 0.72, 0.15)}
const TALL := {"poor": 5.0, "clean": 8.0, "perfect": 12.0} # not by the colour alone
const DARK := Color(0, 0, 0, 0.6)

## [how clean, from, to] in pixels to the right of the middle of the window, the widest first.
var bands: Array = []
var mark := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## view: the window of the game; on: whether there is a crosshair at all. A foe the hero does not
## see has no zone, and nothing is drawn.
func follow(view: Node, on: bool) -> void:
	var aim: Dictionary = view._aim
	bands = []
	visible = on and aim.has("zone")
	if visible:
		var camera: Camera3D = view._camera
		var me: Vector3 = view.figures[view._my_id()].position
		var foe: Vector3 = view.figures[aim["struck"]].position
		var way: Vector3 = view._aiming.way()
		var middle := Vector3(foe.x - me.x, 0, foe.z - me.z)
		mark = _across(camera, me, foe, Hand.line(me, way, aim["at"]), way)
		for i: int in [2, 1, 0]:
			var turn := deg_to_rad(minf(aim["zone"][i], 179.0))
			bands.append([Hand.SHARES.keys()[i], _across(camera, me, foe, middle.rotated(Vector3.UP, turn), way), _across(camera, me, foe, middle.rotated(Vector3.UP, -turn), way)])
	queue_redraw()


## Where a blow in this direction crosses the foe's distance, at the height of the crosshair.
static func _across(camera: Camera3D, me: Vector3, foe: Vector3, blow: Vector3, way: Vector3) -> float:
	var ahead := blow.normalized().dot(way)
	var far := maxf((foe - me).dot(way), 0.05)
	var aside := blow.normalized().dot(way.cross(Vector3.UP))
	if ahead < 0.05: # past the edge of any window
		return signf(aside) * WIDEST
	var spot := me + way * far + way.cross(Vector3.UP) * (aside * far / ahead)
	var lens := camera.global_position
	var sight := -camera.global_basis.z
	spot.y = lens.y + (spot - lens).dot(way) * sight.y / maxf(sight.dot(way), 0.05)
	if camera.is_position_behind(spot):
		return signf(aside) * WIDEST
	return clampf(camera.unproject_position(spot).x - camera.get_viewport().get_visible_rect().size.x / 2, -WIDEST, WIDEST)


func _draw() -> void:
	var at := get_viewport_rect().size / 2 + Vector2(0, BELOW)
	for band: Array in bands:
		var tall: float = TALL[band[0]]
		var box := Rect2(at.x + band[1], at.y - tall / 2, band[2] - band[1], tall)
		draw_rect(box.grow(1.5), DARK)
		draw_rect(box, COLORS[band[0]])
	if not bands.is_empty():
		draw_rect(Rect2(at.x + mark - 2.5, at.y - 11, 5, 22), Color.BLACK)
		draw_rect(Rect2(at.x + mark - 1, at.y - 9.5, 2, 19), Color.WHITE)
