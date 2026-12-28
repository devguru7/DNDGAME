extends Node2D
## What a fighter reads a fight by: the four stances under the player's own feet, the one of the last stroke lit, and beside a foe with a raised
## arm the side its blow will come from, as the way the mouse has to go with the block (core/hand.gd, SIDES). In the units of the window, over
## the picture. It only shows; whether a block has met the side is the server's.

const C := preload("res://core/config.gd")
const Hand := preload("res://core/hand.gd")
const Token := preload("res://view2d/token2d.gd")
const World := preload("res://view2d/world2d.gd")

## Where each stance lies under the feet, in pixels of the picture.
const STANCES := {"over": Vector2(0, -7), "left": Vector2(-13, 0), "right": Vector2(13, 0), "thrust": Vector2(0, 7)}
const LIT := Color("ffb826")
const DIM := Color(0.94, 0.93, 0.88, 0.45)
const SIDE := Color("ffe37a")
const OFF := 20.0 # pixels of the picture from the middle of a foe to the arrow, for a body of the size of a man

var view: Node
var arrows: Array[Array] = [] # [the foe, the way the mouse has to go over the screen, a key of Hand.SIDES]
var stance := "" # the stroke whose stance is lit; "" when nobody reads them


func _init(game_view: Node) -> void:
	view = game_view
	process_priority = 4 # after the bodies, the camera and the circles


## The way the mouse goes to meet a blow from this side of a foe who looks there.
static func way(side: String, yaw: float) -> Vector2:
	var looks := Vector2(-sin(yaw), -cos(yaw))
	match side:
		"left":
			return Vector2(looks.y, -looks.x)
		"right":
			return Vector2(-looks.y, looks.x)
	return -looks


func _process(_delta: float) -> void:
	var me: Dictionary = view._my_state()
	arrows.clear()
	stance = ""
	if me.get("kind", "") in Hand.COUNTERS and me["hp"] > 0 and me["form"] == "" and view.client.snap.get("combat", "") == "new" and view.figures.has(view._my_id()):
		stance = view.figures[view._my_id()].token.gesture.stroke
		stance = stance if stance != "" else Hand.THRUST
		for id: int in view.figures:
			var foe: Node3D = view.figures[id]
			if Hand.SIDES.has(foe.data.get("side", "")) and foe.visible and not foe.is_down():
				arrows.append([id, way(foe.data["side"], foe.data["yaw"]), foe.data["side"]])
	position = view.world2d.words.position # it goes with the names
	queue_redraw()


func _draw() -> void:
	if stance == "":
		return
	var zoom: float = view.world2d._zoom().x
	var under := feet()
	for key: String in STANCES:
		var at: Vector2 = under + STANCES[key] * zoom
		_diamond(at, 5.0, Color(Token.INK, 0.6))
		_diamond(at, 3.5, LIT if key == stance else DIM)
	for arrow: Array in arrows:
		var foe: Node3D = view.figures[arrow[0]]
		var on: Vector2 = arrow[1]
		var from: Vector2 = view.world2d.in_window(foe.token.middle()) + on * OFF * zoom * maxf(1.0, C.MONSTERS[foe.kind]["radius"] / 0.4)
		for part: Array in [[Token.INK, 3.0], [SIDE, 0.0]]:
			var side := on.orthogonal()
			var wide: float = 8.0 + part[1]
			draw_line(from - on * (10.0 + part[1]), from + on * 6.0, part[0], 5.0 + part[1] * 2.0)
			draw_colored_polygon(PackedVector2Array([from + on * (16.0 + part[1] * 1.5), from + on * (4.0 - part[1] * 0.5) + side * wide, from + on * (4.0 - part[1] * 0.5) - side * wide]), part[0])


## Where the player's hero stands, from here.
func feet() -> Vector2:
	return view.world2d.in_window(view.figures[view._my_id()].token.feet())


func _diamond(at: Vector2, size: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -size), at + Vector2(size * 1.4, 0), at + Vector2(0, size), at + Vector2(-size * 1.4, 0)]), color)
