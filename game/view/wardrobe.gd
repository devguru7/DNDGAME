extends VBoxContainer
## Shows a hero of the chosen class in each of its outfits: drag to turn around, turn the
## wheel to come closer, press the button to see the outfit move. The look is a stable name
## from core/config.gd. In the editor it also shows several heroes side by side.

const C := preload("res://core/config.gd")
const Arena := preload("res://sim/arena.gd")
const Figure := preload("res://view/figure.gd")
const Kin := preload("res://core/kin.gd")
const Doll2d := preload("res://view2d/doll2d.gd")
const Stage := preload("res://view/stage_light.gd")

enum Doll { NONE, BESIDE, ALONE } ## the figure of the flat game: not there, in a corner of the picture, instead of it

signal chosen(look: String)

## [seconds, what happens]
const SHOW := [[0.0, "run"], [1.5, "stop"], [1.9, "swing"], [2.5, "swing"], [3.2, "defend"], [4.1, "flinch"], [4.6, "answer"], [6.0, "end"]]
const DOLL := {"run": ["walk"], "swing": ["left", "over"], "defend": ["guard"], "answer": ["cast"]} # what act() asks for, in the strips of the doll
const APART := 1.5 # metres between the heroes of a row

var kind := ""
var look := ""
var origin := "" # species and branch
var guise := "" # see core/guise.gd
var zoom := 0.0 # 0: the whole body, 1: the face

var _viewport := SubViewport.new()
var _doll: Doll2d # null where only the solid figure is shown
var _camera := Camera3D.new()
var _figure: Figure
var _row: Array[Figure] = [] # instead of the one figure
var _title := Label.new()
var _arrows: Array[Button] = []
var _stage: Dictionary
var _turn := PI * 0.86
var _near := 0.0 # the zoom on its way
var _show_at := -1.0
var _show_step := 0
var _running := false


func setup(size_px: Vector2i, doll := Doll.NONE) -> void:
	add_theme_constant_override("separation", 6)
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = size_px
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_default_cursor_shape = Control.CURSOR_DRAG
	holder.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turn += event.relative.x * 0.012
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom + (0.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.25), 0.0, 1.0)
			holder.accept_event())
	add_child(holder)
	if doll != Doll.NONE:
		_doll = Doll2d.new()
		(self if doll == Doll.ALONE else holder).add_child(_doll)
		_doll.custom_minimum_size = size_px if doll == Doll.ALONE else Vector2i(144, 144)
		_doll.size = _doll.custom_minimum_size
		_doll.set_deferred("size", _doll.custom_minimum_size) # the picture it lies on arranges its own
		if doll == Doll.ALONE:
			_doll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			holder.visible = false
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	holder.add_child(_viewport)
	_stage = Stage.light(_viewport)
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
	if doll == Doll.ALONE: # a narrow place: the longest name takes two lines
		_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_title.add_theme_font_size_override("font_size", 14)
		_title.custom_minimum_size = Vector2(0, 42)
	row.add_child(_title)
	_button(row, "›", func() -> void: _step(1))
	_arrows.assign([row.get_child(0), row.get_child(2)])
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
	wear(kind, str(names[posmod(index + by, names.size())][0]), origin, guise)
	chosen.emit(look)


func _model(hero_class: String, outfit: String, blood: String, chosen_guise: String) -> Figure:
	var figure := Figure.new()
	figure.own = true
	figure.solid = false
	figure.predicted = true
	figure.on_map = false
	figure.build(hero_class, outfit, "", blood, chosen_guise)
	_viewport.add_child(figure)
	figure.apply({"name": "", "pos": Vector3.ZERO, "yaw": 0.0, "hp": 1, "max_hp": 1, "dead": false, "dying": false, "stable": false,
		"prone": false, "moving": false, "weapon": "sword" if hero_class == "rogue" else "", "react": "on"})
	return figure


func wear(hero_class: String, outfit: String, blood := "", chosen_guise := "") -> void:
	outfit = C.look_or_default(hero_class, outfit)
	if kind == hero_class and look == outfit and origin == blood and guise == chosen_guise and _figure != null:
		return
	kind = hero_class
	look = outfit
	origin = blood
	guise = chosen_guise
	if _figure != null:
		_figure.queue_free()
	if _doll != null:
		_doll.wear(kind, origin)
	_figure = _model(kind, look, origin, guise)
	_figure.visible = _row.is_empty()
	for entry: Array in C.LOOKS[kind]:
		if entry[0] == look:
			_title.text = "%s · %s м" % [entry[1], String.num(Kin.body(Kin.split(origin)[0])["height"], 2).replace(".", ",")]


## Several heroes next to each other: [[class, outfit, origin, guise], ...]; an empty list
## returns to the one that is being dressed.
func compare(heroes: Array) -> void:
	for figure in _row:
		figure.queue_free()
	_row.clear()
	for entry: Array in heroes:
		_row.append(_model(entry[0], entry[1], entry[2], entry[3]))
	_show_at = -1.0
	_running = false
	if _figure != null:
		_figure.visible = _row.is_empty()
		_figure.position.z = 0.0
	for arrow in _arrows:
		arrow.disabled = not _row.is_empty()


func comparing() -> int:
	return _row.size()


## Even white light shows the colours as they are; the usual one is the light of the yard.
func neutral(on: bool) -> void:
	var sun: DirectionalLight3D = _stage["sun"]
	sun.light_color = Color.WHITE if on else Color(1.0, 0.93, 0.82)
	sun.light_energy = 0.75 if on else 1.25
	(_stage["fill"] as DirectionalLight3D).visible = not on
	var settings: Environment = _stage["environment"]
	settings.ambient_light_color = Color.WHITE if on else Color(0.55, 0.65, 0.75)
	settings.background_color = Color(0.36, 0.36, 0.36) if on else Color(0.10, 0.17, 0.23)


func play() -> void:
	_show_at = 0.0
	_show_step = 0
	if _doll != null:
		_doll.play(Doll2d.SHOW)


## One movement; "run" goes on until the next press.
func act(what: String) -> void:
	_show_at = -1.0
	if _doll != null:
		_doll.play(DOLL.get(what, []))
	_running = what == "run" and not _running
	if what != "run":
		_figure.call(what)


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
	var side := Vector3(cos(_turn), 0, -sin(_turn)) # to the right of the camera
	for i in _row.size():
		_row[i].position = side * (i - (_row.size() - 1) / 2.0) * APART
	_near = move_toward(_near, zoom if _row.is_empty() else 0.0, delta * 3.0)
	var at := _figure.position + Vector3(0, lerpf(tall * 0.5 + 0.12, tall * 0.9, _near), 0)
	var back := lerpf(2.3 + 1.22 * tall, 0.45 + 0.62 * tall, _near)
	if not _row.is_empty(): # as far as it takes to see them all
		var aspect := maxf(0.4, float(_viewport.size.x) / maxf(1.0, _viewport.size.y))
		back = maxf(back, _row.size() * APART * 0.5 / (tan(deg_to_rad(_camera.fov / 2.0)) * aspect) + 0.6)
	_camera.look_at_from_position(at + Vector3(sin(_turn), lerpf(0.18, 0.06, _near), cos(_turn)) * back, at)
