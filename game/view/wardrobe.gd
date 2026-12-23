extends VBoxContainer
## Shows a hero of the chosen class in each of its outfits: drag to turn around, press the
## button to see the outfit move. The look is a stable name from core/config.gd.

const C := preload("res://core/config.gd")
const Arena := preload("res://sim/arena.gd")
const Figure := preload("res://view/figure.gd")
const Kin := preload("res://core/kin.gd")
const Stage := preload("res://view/stage_light.gd")

signal chosen(look: String)

## [seconds, what happens]
const SHOW := [[0.0, "run"], [1.5, "stop"], [1.9, "swing"], [2.5, "swing"], [3.2, "defend"], [4.1, "flinch"], [4.6, "answer"], [6.0, "end"]]

var kind := ""
var look := ""
var origin := "" # species and branch

var _viewport := SubViewport.new()
var _camera := Camera3D.new()
var _figure: Figure
var _title := Label.new()
var _turn := PI * 0.86
var _show_at := -1.0
var _show_step := 0
var _running := false


func setup(size_px: Vector2i) -> void:
	add_theme_constant_override("separation", 6)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = size_px
	holder.mouse_default_cursor_shape = Control.CURSOR_DRAG
	holder.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turn += event.relative.x * 0.012)
	add_child(holder)
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	holder.add_child(_viewport)
	Stage.light(_viewport)
	var disc := MeshInstance3D.new()
	var floor_shape := PlaneMesh.new()
	floor_shape.size = Vector2(80, 80)
	disc.mesh = floor_shape
	disc.material_override = Arena.material(Color(0.16, 0.23, 0.28))
	_viewport.add_child(disc)
	_camera.fov = 32.0
	_viewport.add_child(_camera)
	var row := HBoxContainer.new()
	add_child(row)
	_button(row, "‹", func() -> void: _step(-1))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_title)
	_button(row, "›", func() -> void: _step(1))
	_button(self, "Показать в движении", play)


func _button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)


func _step(by: int) -> void:
	var names: Array = C.LOOKS[kind]
	var index := 0
	for i in names.size():
		if names[i][0] == look:
			index = i
	wear(kind, str(names[posmod(index + by, names.size())][0]), origin)
	chosen.emit(look)


func wear(hero_class: String, outfit: String, blood := "") -> void:
	outfit = C.look_or_default(hero_class, outfit)
	if kind == hero_class and look == outfit and origin == blood and _figure != null:
		return
	kind = hero_class
	look = outfit
	origin = blood
	if _figure != null:
		_figure.queue_free()
	_figure = Figure.new()
	_figure.own = true
	_figure.solid = false
	_figure.predicted = true
	_figure.on_map = false
	_figure.build(kind, look, "", origin)
	_viewport.add_child(_figure)
	_figure.apply({"name": "", "pos": Vector3.ZERO, "yaw": 0.0, "hp": 1, "max_hp": 1, "dead": false, "dying": false, "stable": false,
		"prone": false, "moving": false, "weapon": "sword" if kind == "rogue" else "", "react": "on"})
	for entry: Array in C.LOOKS[kind]:
		if entry[0] == look:
			_title.text = "%s · %s м" % [entry[1], String.num(Kin.body(Kin.split(origin)[0])["height"], 2).replace(".", ",")]


func play() -> void:
	_show_at = 0.0
	_show_step = 0


func _process(delta: float) -> void:
	if _figure == null:
		return
	if _show_at >= 0.0:
		_show_at += delta
		while _show_step < SHOW.size() and _show_at >= SHOW[_show_step][0]:
			var what: String = SHOW[_show_step][1]
			_show_step += 1
			match what:
				"run":
					_running = true
				"stop":
					_running = false
				"end":
					_show_at = -1.0
				_:
					_figure.call(what)
	if _running:
		_figure.position.z -= 4.5 * delta
		if _figure.position.z < -30.0:
			_figure.position.z = 0.0
	var tall: float = Kin.body(Kin.split(origin)[0])["height"] # the small ones come closer, yet still look small
	var at := _figure.position + Vector3(0, tall * 0.5 + 0.12, 0)
	_camera.look_at_from_position(at + Vector3(sin(_turn), 0.18, cos(_turn)) * (2.3 + 1.22 * tall), at)
