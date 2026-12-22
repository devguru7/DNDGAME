extends Node3D
## One participant's window: camera, input and presentation of server state.

const C := preload("res://core/config.gd")
const Arena := preload("res://sim/arena.gd")
const Figure := preload("res://view/figure.gd")
const Hud := preload("res://view/hud.gd")
const Sfx := preload("res://view/sfx.gd")
const Predictor := preload("res://view/predictor.gd")
const Skills := preload("res://core/skills.gd")
const Proposals := preload("res://sim/proposals.gd")

const GUARD_ID := 100
const MOUSE_SPEED := 0.0028

var main: Node
var client: Node
var master := false
var figures: Dictionary = {}

var _hud := Hud.new()
var _sfx := Sfx.new()
var _predictor := Predictor.new()
var _camera := Camera3D.new()
var _spring := SpringArm3D.new()
var _pivot := Node3D.new()
var _cargo := Node3D.new()
var _weak_rope: MeshInstance3D
var _hang_rope: MeshInstance3D
var _ring := MeshInstance3D.new()
var _yaw := 0.0
var _pitch := -0.2
var _distance := 3.6
var _shoulder := 0.55
var _gm_focus := Vector3(0, 0, 1)
var _gm_yaw := 0.0
var _gm_height := 15.0
var _epoch := -1
var _snap_age := 0.0
var _aim := {"target": 0, "rope": false, "aim": Vector3.ZERO, "blocked": false}
var _host_info: Dictionary = {}
var _possessing := false
var _about := "" # object of the proposal being typed


## host_info is filled only for the master of a local room: {"invite", "code", "port"}.
func setup(main_node: Node, client_node: Node, host_info: Dictionary) -> void:
	main = main_node
	client = client_node
	_host_info = host_info
	_build_world()
	add_child(_sfx)
	add_child(_hud)
	add_child(_predictor)
	client.welcomed.connect(_on_welcomed)
	client.snapshot_received.connect(_on_snapshot)
	client.event_received.connect(_on_event)
	client.command_answered.connect(func(ok: bool, reason: String) -> void:
		if not ok:
			_hud.toast(reason))


func _on_welcomed(seat: int) -> void:
	master = seat == 0
	_hud.setup(master)
	_hud.action.connect(_on_action)
	_hud.ruling.connect(func(kind: String, data: Dictionary) -> void: client.send_command(kind, data))
	_hud.proposed.connect(_on_proposed)
	if master and not _host_info.is_empty():
		_hud.show_invite(_host_info["invite"], _host_info["code"], main.local_addresses(), _host_info["port"])
	if not master:
		_capture(true)


func _on_proposed(text: String) -> void:
	_capture(true)
	if text.strip_edges() != "":
		client.send_command("propose", {"about": _about, "text": text})


func _build_world() -> void:
	var arena := Arena.new()
	add_child(arena)
	arena.build() # static colliders also serve the camera and aiming rays
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.55, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.shadow_enabled = true
	add_child(sun)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.10, 0.17, 0.23)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.55, 0.65, 0.75)
	settings.ambient_light_energy = 0.55
	environment.environment = settings
	add_child(environment)

	for part: Array in [[Vector3(1.3, 0.8, 1.3), Vector3.ZERO, Arena.WOOD], [Vector3(1.36, 0.1, 1.36), Vector3(0, 0.2, 0), Arena.BRASS], [Vector3(0.9, 0.5, 0.9), Vector3(0, 0.6, 0), Arena.WOOD.darkened(0.2)]]:
		_cargo.add_child(Arena.box_mesh(part[0], part[2], part[1]))
	add_child(_cargo)
	var hemp := Color(0.86, 0.75, 0.52)
	_hang_rope = Arena.box_mesh(Vector3(0.07, 1.0, 0.07), hemp, Vector3.ZERO)
	add_child(_hang_rope)
	# The weak spot glows: this is what can be cut or burnt.
	_weak_rope = Arena.box_mesh(Vector3(0.1, 1.6, 0.1), Color(1.0, 0.72, 0.3), C.ROPE_POINT, 0.9)
	add_child(_weak_rope)
	var torus := TorusMesh.new()
	torus.inner_radius = C.CARGO_RADIUS - 0.14
	torus.outer_radius = C.CARGO_RADIUS
	_ring.mesh = torus
	_ring.position = C.CARGO_CENTER + Vector3(0, 0.04, 0)
	add_child(_ring)

	add_child(_pivot)
	_spring.collision_mask = C.LAYER_WORLD
	_spring.margin = 0.2
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	_spring.shape = sphere
	_pivot.add_child(_spring)
	_camera.fov = 70.0
	add_child(_camera)
	_camera.current = true


func _capture(on: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _my_id() -> int:
	return GUARD_ID if master else int(client.seat)


func _my_state() -> Dictionary:
	var figure: Node = figures.get(_my_id())
	return figure.data if figure != null else {}


# --- server state ---------------------------------------------------------

func _on_snapshot(snap: Dictionary) -> void:
	_snap_age = 0.0
	if snap["epoch"] != _epoch:
		_epoch = snap["epoch"]
		for figure: Node in figures.values():
			figure.queue_free()
		figures.clear()
		_hud.clear_log()
		_hud.set_result("")
	var seen: Array = []
	for state: Dictionary in snap["actors"]:
		var id: int = state["id"]
		seen.append(id)
		if not figures.has(id):
			var figure := Figure.new()
			figure.own = not master and id == client.seat
			figure.build(state["kind"])
			figure.position = state["pos"]
			figure.rotation.y = state["yaw"]
			add_child(figure)
			figures[id] = figure
			if figure.own:
				_yaw = state["yaw"]
		figures[id].apply(state)
	for id: int in figures.keys():
		if id not in seen:
			figures[id].queue_free()
			figures.erase(id)
	var owns: bool = master and snap.get("gm", {}).get("owner", "ai") == "gm"
	if owns != _possessing:
		_possessing = owns
		_predictor.clear()
		if figures.has(GUARD_ID):
			figures[GUARD_ID].predicted = false
			if owns:
				_yaw = figures[GUARD_ID].data["yaw"]
		_capture(owns)
	_reconcile(snap)
	if master:
		_hud.show_proposals(snap.get("proposals", []))


## Predict only while the body can actually move; otherwise simply follow the server.
func _reconcile(snap: Dictionary) -> void:
	var figure: Node = figures.get(_my_id())
	var predict: bool = _controls_body() and figure != null and not snap["paused"] and snap["phase"] != "ended" \
		and figure.data["hp"] > 0 and not figure.data["dead"]
	if not predict:
		_predictor.clear()
		if figure != null:
			figure.predicted = false
		return
	_predictor.reconcile(figure.data, snap["tick"], snap["you"]["seq"])
	figure.predicted = true


func _estimated_tick() -> float:
	return client.snap.get("tick", 0) + _snap_age * C.TPS


## Own attacks animate on the press; the server's echo must not restart them.
func _swing(actor: int) -> void:
	if figures.has(actor) and not (actor == _my_id() and _predictor.active()):
		figures[actor].swing()


func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit


func _who(id: int) -> String:
	return str(figures[id].data["name"]) if figures.has(id) else "?"


func _dice(data: Dictionary) -> String:
	var text := "%d + %d = %d против КД %d · %s" % [data["face"], data["bonus"], data["face"] + data["bonus"], data["ac"],
		("крит" if data["crit"] else "попадание") if data["hit"] else "промах"]
	if data.has("damage"):
		var faces := PackedStringArray()
		for face: int in data["faces"]:
			faces.append(str(face))
		text += " · %dd%d выпало %s" % [data["faces"].size(), data["sides"], "+".join(faces)]
		if data["damage_bonus"] != 0:
			text += " + %d" % data["damage_bonus"]
		text += " = %d" % data["damage"]
	return text


func _float_text(id: int, text: String, color: Color, at := Vector3.ZERO) -> void:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.font_size = 72
	label.outline_size = 16
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = (figures[id].position + Vector3(0, 2.0, 0)) if figures.has(id) else at
	add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y + 0.9, 1.1)
	tween.tween_callback(label.queue_free)


## Events arrive once each, so sounds and animations never double.
func _on_event(event: Dictionary) -> void:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	match event["kind"]:
		"join":
			_hud.add_log("%s вошёл в игру" % data["name"])
		"phase":
			_hud.add_log("Сцена началась" if data["phase"] == "running" else "Комната ожидания")
		"pause":
			_hud.add_log("Пауза" if data["paused"] else "Игра продолжается")
		"windup":
			if figures.has(actor):
				figures[actor].windup(float(C.GUARD_WINDUP) / C.TPS)
				_float_text(actor, "!", Color(1.0, 0.4, 0.2))
			_sfx.play("swing")
		"attack":
			_swing(actor)
			var rope: bool = str(data["target"]) == "rope"
			var target_name := "верёвка" if rope else _who(data["target"])
			_hud.add_log("%s → %s · %s · %s" % [_who(actor), target_name, data["weapon"], _dice(data)])
			var target: int = 0 if rope else data["target"]
			if data["hit"]:
				_sfx.play("hit")
				if figures.has(target):
					figures[target].flinch()
				_float_text(target, "-%d" % data["damage"], Color(1.0, 0.35, 0.3), C.ROPE_POINT + Vector3(0, 0.6, 0))
			else:
				_sfx.play("block")
				_float_text(target, "блок" if data["face"] + data["bonus"] > 9 else "мимо", Color(0.8, 0.85, 0.9), C.ROPE_POINT)
		"whiff":
			_swing(actor)
			_sfx.play("swing")
		"bolt":
			_bolt(data["from"], data["to"])
			_swing(actor)
			_sfx.play("fire")
		"wall":
			var scorch := Arena.box_mesh(Vector3(0.18, 0.18, 0.18), Color(0.08, 0.05, 0.04), data["at"])
			add_child(scorch)
			get_tree().create_timer(6.0).timeout.connect(scorch.queue_free)
		"shove":
			var outcome := "устоял" if data["saved"] else ("сбит с ног" if data["knock"] else "отброшен на 1,5 м")
			_hud.add_log("%s толкает · %s: спасбросок %s %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["ability"], data["face"], data["bonus"], data["dc"], outcome])
			_float_text(data["target"], outcome, Color(1.0, 0.85, 0.5))
			_sfx.play("block" if data["saved"] else "hit")
		"check":
			_hud.add_log("%s · %s %d + %d против СЛ %d · %s" % [_who(actor), data["skill"], data["face"], data["bonus"], data["dc"], "успех" if data["success"] else "провал"])
		"cutting":
			_hud.add_log("%s режет верёвку…" % _who(actor))
		"rope_cut":
			_hud.add_log("Верёвка порвана. Груз падает!")
			_sfx.play("snap")
			_sfx.play("warning")
		"cargo_hit":
			_sfx.play("crash")
			_hud.add_log("Груз ударил: 3d6 = %d, спасбросок ЛОВ СЛ %d" % [data["total"], data["dc"]])
			for victim: Dictionary in data["victims"]:
				var verdict := "половина" if victim["saved"] else "полный урон"
				_hud.add_log("  %s: %d + %d · %s · -%d" % [_who(victim["actor"]), victim["face"], victim["bonus"], verdict, victim["damage"]])
				_float_text(victim["actor"], "-%d" % victim["damage"], Color(1.0, 0.35, 0.3))
				if figures.has(victim["actor"]):
					figures[victim["actor"]].flinch()
		"down":
			_hud.add_log("%s падает без сознания" % _who(actor))
		"death":
			_hud.add_log("%s выбывает" % _who(actor))
		"death_save":
			_hud.add_log("%s · спасбросок от смерти: %d · успехи %d, провалы %d" % [_who(actor), data["face"], data["successes"], data["failures"]])
		"gm_take":
			if master:
				_hud.add_log("Вы управляете стражем")
		"ai_resume":
			if master:
				_hud.add_log("Страж снова сам по себе")
		"order":
			if master:
				_hud.add_log("Приказ: " + ("стоять" if data["order"] == "hold" else "снят"))
		"result":
			_sfx.play("bell")
		"link":
			_hud.add_log("%s: связь потеряна, герой остаётся в мире" % _who(actor) if data["lost"] else "%s снова в игре" % _who(actor))
		"harm":
			_hud.add_log("%s получает %d урона по решению мастера" % [_who(actor), data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(1.0, 0.35, 0.3))
			_sfx.play("hit")
		"proposal":
			_hud.add_log("%s предлагает (%s): «%s»" % [_who(actor), Proposals.ABOUT[data["about"]], data["text"]])
			if master:
				_sfx.play("bell")
		"proposal_roll":
			_hud.add_log("%s · %s %d + %d против СЛ %d · %s%s" % [_who(actor), Skills.title(data["skill"]), data["face"], data["bonus"], data["dc"],
				"успех" if data["success"] else "провал", " (скрыто)" if data["hidden"] else ""])
		"proposal_done":
			var verdict: String = {"allowed": "мастер разрешает", "success": "получилось", "failure": "не получилось",
				"resolved": "мастер принял решение", "rejected": "мастер отклоняет", "cancelled": "отменено мастером"}[data["verdict"]]
			var note: String = data["note"]
			var line := "%s: %s%s" % [_who(actor), verdict, "" if note == "" else " — " + note]
			_hud.add_log(line)
			_hud.toast(line)


func _bolt(from: Vector3, to: Vector3) -> void:
	var bolt := Arena.box_mesh(Vector3(0.18, 0.18, 0.45), Color(1.0, 0.55, 0.15), from, 3.0)
	add_child(bolt)
	if from.distance_to(to) > 0.1:
		bolt.look_at_from_position(from, to)
	var tween := bolt.create_tween()
	tween.tween_property(bolt, "position", to, clampf(from.distance_to(to) / 40.0, 0.08, 0.5))
	tween.tween_callback(bolt.queue_free)


# --- input ------------------------------------------------------------------

func _controls_body() -> bool:
	return not master or _possessing


func _unhandled_input(event: InputEvent) -> void:
	if client == null or client.seat == -1:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event)
		return
	if _hud.menu_open() or _hud.asking():
		return
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus() # a click in the world leaves the text field
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion:
		if _controls_body() and captured:
			_yaw = wrapf(_yaw - event.relative.x * MOUSE_SPEED, -PI, PI)
			_pitch = clampf(_pitch - event.relative.y * MOUSE_SPEED, -1.1, 0.7)
		elif master and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_gm_yaw -= event.relative.x * 0.005
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_distance = maxf(2.0, _distance - 0.4)
				_gm_height = maxf(7.0, _gm_height - 1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_distance = minf(6.0, _distance + 0.4)
				_gm_height = minf(28.0, _gm_height + 1.0)
			MOUSE_BUTTON_LEFT:
				if not _controls_body():
					return
				if not captured:
					_capture(true) # the first click only takes the mouse
				else:
					client.send_command("attack", {"target": _aim["target"], "rope": _aim["rope"], "aim": _aim["aim"]})
					if _predictor.active() and _my_state().get("attack_ready", 0) <= _estimated_tick():
						figures[_my_id()].swing()


func _key(event: InputEventKey) -> void:
	if _hud.asking() or _typing():
		return
	var playing := not master and not _hud.menu_open()
	# Physical keys keep the controls working with a Russian layout.
	match event.physical_keycode:
		KEY_ESCAPE:
			var open := not _hud.menu_open()
			_hud.set_menu(open)
			_capture(not open and _controls_body())
		KEY_TAB:
			_hud.toggle_sheet(_sheet())
		KEY_X:
			if _possessing:
				client.send_command("release")
		KEY_Q:
			_shoulder = -_shoulder
		KEY_SPACE:
			if _controls_body() and not _hud.menu_open():
				if _my_state().get("prone", false):
					client.send_command("stand")
				else:
					var move := _move_vector()
					client.send_command("dodge", {"dir": move})
					if _predictor.active() and _my_state().get("dodge_ready", 0) <= _estimated_tick():
						var direction := Vector3(move.x, 0, move.y).normalized() if move.length() > 0.1 else Vector3(sin(_yaw), 0, cos(_yaw))
						_predictor.start_dodge(client.next_input(), direction)
		KEY_ENTER, KEY_KP_ENTER:
			if playing and client.snap.get("phase", "") == "lobby":
				client.send_command("ready", {"value": not _mine_in_roster().get("ready", false)})
		KEY_F:
			if playing and client.snap.get("phase", "") == "running" and _my_state().get("hp", 0) > 0:
				_about = "rope" if _aim["rope"] else ("guard" if _aim["target"] == GUARD_ID else "")
				_capture(false)
				_hud.open_ask(Proposals.ABOUT[_about])
				get_viewport().set_input_as_handled()
		KEY_1:
			if not master and _my_state().get("kind", "") == "fighter" and not _hud.menu_open():
				client.send_command("shove", {"target": GUARD_ID, "knock": event.shift_pressed})
		KEY_E:
			if not master and not _hud.menu_open():
				client.send_command("cut")
		KEY_G:
			if not master and not _hud.menu_open():
				client.send_command("break")


func _on_action(name: String) -> void:
	match name:
		"resume":
			_hud.set_menu(false)
			_capture(_controls_body())
		"leave":
			main.show_menu.call_deferred("")
		"hold":
			client.send_command("order", {"order": "hold"})
		"unhold":
			client.send_command("order", {"order": ""})
		_:
			client.send_command(name)


func _sheet() -> String:
	if master:
		return "Мастер: камера WASD, поворот правой кнопкой, колесо — высота."
	if _my_state().get("kind", "") == "fighter":
		return "Воин 5 уровня · HP 49 · КД 18\nМеч +7, 1d8+4. Толчок: СЛ 15.\nАтлетика +7."
	return "Волшебник 5 уровня · HP 32 · КД 13\nОгненный снаряд +7, 2d10, до 36 м."


func _mine_in_roster() -> Dictionary:
	for person: Dictionary in client.snap.get("roster", []):
		if person["seat"] == client.seat:
			return person
	return {}


func _move_vector() -> Vector2:
	if _typing():
		return Vector2.ZERO
	var side := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var ahead := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var yaw := _yaw if _controls_body() else _gm_yaw
	var move := Vector2(cos(yaw), -sin(yaw)) * side + Vector2(-sin(yaw), -cos(yaw)) * ahead
	return move.limit_length(1.0)


func _physics_process(_delta: float) -> void:
	if client == null or client.seat == -1 or not _controls_body():
		return
	var active := not _hud.menu_open() and not _typing() and DisplayServer.window_is_focused()
	var move := _move_vector() if active else Vector2.ZERO
	var running := active and Input.is_physical_key_pressed(KEY_SHIFT)
	var seq: int = client.send_input(move, _yaw, running)
	_predictor.push(seq, move, _yaw, running)


# --- per frame ----------------------------------------------------------------

## What the crosshair points at. The server checks reach and line of fire again.
func _update_aim() -> void:
	_aim = {"target": 0, "rope": false, "aim": Vector3.ZERO, "blocked": false}
	var me: Node = figures.get(_my_id())
	if me == null or master:
		return
	var origin := _camera.global_position
	var direction := -_camera.global_basis.z
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * 60.0, C.LAYER_WORLD))
	_aim["aim"] = origin + direction * 40.0 if wall.is_empty() else wall["position"]
	var limit := origin.distance_to(_aim["aim"]) + 0.3
	var goal := Vector3.ZERO
	var guard: Node = figures.get(GUARD_ID)
	if guard != null and not guard.data["dead"]:
		var near := Geometry3D.get_closest_points_between_segments(origin, origin + direction * limit, guard.position + Vector3(0, 0.3, 0), guard.position + Vector3(0, 1.8, 0))
		if near[0].distance_to(near[1]) < 0.55:
			_aim["target"] = GUARD_ID
			goal = guard.position + Vector3(0, 1.5, 0)
	if _aim["target"] == 0 and client.snap.get("cargo", "") == "intact":
		var closest := Geometry3D.get_closest_point_to_segment(C.ROPE_POINT, origin, origin + direction * limit)
		if closest.distance_to(C.ROPE_POINT) < 0.55:
			_aim["rope"] = true
			goal = C.ROPE_POINT
	# A sword also finds the one reachable thing in front of the hero.
	if me.data["kind"] == "fighter" and _aim["target"] == 0 and not _aim["rope"]:
		if guard != null and not guard.data["dead"] and me.position.distance_to(guard.position) <= C.REACH + C.ACTOR_RADIUS:
			_aim["target"] = GUARD_ID
			goal = guard.position + Vector3(0, 1.5, 0)
		elif client.snap.get("cargo", "") == "intact" and Vector2(me.position.x - C.ROPE_POINT.x, me.position.z - C.ROPE_POINT.z).length() <= C.REACH + 0.2:
			_aim["rope"] = true
			goal = C.ROPE_POINT
	if goal != Vector3.ZERO:
		var eye: Vector3 = me.position + Vector3(0, 1.5, 0)
		_aim["blocked"] = not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.LAYER_WORLD)).is_empty()


func _process(delta: float) -> void:
	if client == null or client.seat == -1 or client.snap.is_empty():
		return
	var snap: Dictionary = client.snap
	if not snap["paused"]:
		_snap_age += delta
	var tick: float = snap["tick"] + _snap_age * C.TPS
	if _predictor.active() and figures.has(_my_id()):
		var mine: Node = figures[_my_id()]
		mine.position = _predictor.visual(Engine.get_physics_interpolation_fraction(), delta)
		if mine.data["windup"] <= tick:
			mine.rotation.y = _yaw # the look follows the mouse without waiting for the server
	_update_cargo(snap, tick)
	_update_camera(delta)
	_update_aim()
	_update_hud(snap, tick)


func _update_cargo(snap: Dictionary, tick: float) -> void:
	var state: String = snap["cargo"]
	var height := C.CARGO_HEIGHT
	if state == "landed":
		height = 0.4
	elif state != "intact":
		var k := clampf(1.0 - (float(snap["cargo_hit_at"]) - tick) / C.CARGO_FALL_TICKS, 0.0, 1.0)
		height = lerpf(C.CARGO_HEIGHT, 0.4, k * k)
	_cargo.position = C.CARGO_CENTER + Vector3(0, height, 0)
	var top := C.CARGO_HEIGHT + 1.2
	_hang_rope.visible = state == "intact"
	_hang_rope.position = Vector3(C.CARGO_CENTER.x, (top + height + 0.8) / 2, C.CARGO_CENTER.z)
	_hang_rope.scale.y = maxf(0.05, top - height - 0.8)
	_weak_rope.visible = state == "intact"
	var falling := state == "released" or state == "falling"
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)
	_ring.material_override = Arena.material(Color(1.0, 0.25, 0.1) if falling else Color(0.9, 0.7, 0.3, 0.35), 2.0 * pulse if falling else 0.0)


func _update_camera(delta: float) -> void:
	if not _controls_body():
		var move := _move_vector()
		_gm_focus += Vector3(move.x, 0, move.y) * delta * 9.0
		_gm_focus = _gm_focus.clamp(Vector3(-12, 0, -9), Vector3(12, 0, 9))
		var back := Vector3(sin(_gm_yaw), 0, cos(_gm_yaw))
		_camera.global_position = _gm_focus + Vector3(0, _gm_height, 0) + back * _gm_height * 0.65
		_camera.look_at(_gm_focus)
		return
	var me: Node = figures.get(_my_id())
	if me == null:
		return
	var head: Vector3 = me.position + Vector3(0, 1.75, 0)
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	# The shoulder offset must not push the camera through a wall.
	var side := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + right * _shoulder * 1.3, C.LAYER_WORLD))
	_pivot.global_position = head + right * (_shoulder if side.is_empty() else 0.0)
	_pivot.rotation = Vector3(_pitch, _yaw, 0)
	_spring.spring_length = _distance
	var back_dir := _pivot.global_basis.z
	_camera.global_position = _pivot.global_position + back_dir * _spring.get_hit_length()
	_camera.global_rotation = _pivot.rotation


func _update_hud(snap: Dictionary, tick: float) -> void:
	var phase: String = snap["phase"]
	var top := {"lobby": "Комната ожидания · мастер начинает сцену", "running": "Двор маяка", "ended": "Сцена завершена"}[phase] as String
	if snap["paused"]:
		top += " · ПАУЗА"
	var group := PackedStringArray()
	var ready := 0
	var heroes := 0
	for person: Dictionary in snap.get("roster", []):
		var seat: int = person["seat"]
		var link: String = "%d мс" % person["ping"] if person["connected"] else ("место свободно для замены" if person["expired"] else "нет связи, ждём %d с" % person["left"])
		if seat == 0:
			group.append("Мастер · " + link)
			continue
		heroes += 1
		ready += 1 if person["ready"] else 0
		var line := "▸ " if seat == client.seat else ""
		if figures.has(seat):
			var state: Dictionary = figures[seat].data
			var who: String = state["name"] if state["name"] == state["title"] else "%s (%s)" % [state["name"], state["title"]]
			line += "%s  %d/%d" % [who, state["hp"], state["max_hp"]]
		if phase == "lobby":
			line += " · готов" if person["ready"] else " · не готов"
		group.append(line + " · " + link)
	if phase == "lobby" and heroes > 0:
		top += " · готовы %d из %d" % [ready, heroes]
	var mine := ""
	var abilities := ""
	var prompt := ""
	var state := _my_state()
	var falling: bool = snap["cargo"] == "released" or snap["cargo"] == "falling"
	_hud.set_alarm("ГРУЗ ПАДАЕТ!  Уйдите из круга" if falling else "")
	_hud.set_invite_visible(phase == "lobby")
	if master:
		var info: Dictionary = snap.get("gm", {})
		var guard: Dictionary = figures[GUARD_ID].data if figures.has(GUARD_ID) else {}
		_hud.set_gm_info("Страж: %d/%d HP\nУправляет: %s\nПриказ: %s\nНамерение: %s" % [
			guard.get("hp", 0), guard.get("max_hp", 0), "вы" if info.get("owner") == "gm" else "ИИ",
			"стоять" if info.get("order") == "hold" else "нет", info.get("intent", "")])
		_hud.gm_buttons["start"].disabled = phase != "lobby"
		_hud.gm_buttons["pause"].disabled = phase != "running"
		_hud.gm_buttons["take"].disabled = _possessing or guard.get("dead", true)
		_hud.gm_buttons["release"].disabled = not _possessing
		_hud.gm_buttons["release_cargo"].disabled = phase != "running" or snap["cargo"] != "intact"
		if _possessing:
			abilities = "ЛКМ удар · WASD · X вернуть ИИ · Esc курсор"
	elif not state.is_empty():
		mine = "%s · КД %d\n%d / %d HP" % [state["title"], C.HEROES[state["kind"]]["ac"], state["hp"], state["max_hp"]]
		_hud.set_health(state["hp"], state["max_hp"])
		var cooldown := func(until: int) -> String:
			return "" if until <= tick else " (%.1f с)" % ((until - tick) / C.TPS)
		if state["kind"] == "fighter":
			abilities = "ЛКМ Меч%s    1 Толкнуть (Shift+1 сбить)    Пробел Уход%s" % [cooldown.call(state["attack_ready"]), cooldown.call(state["dodge_ready"])]
		else:
			abilities = "ЛКМ Огненный снаряд%s    Пробел Уход%s" % [cooldown.call(state["attack_ready"]), cooldown.call(state["dodge_ready"])]
		if phase == "lobby":
			prompt = "Enter — отменить готовность" if _mine_in_roster().get("ready", false) else "Enter — я готов"
		elif state["dying"]:
			prompt = "Вы без сознания. Идут спасброски от смерти"
		elif state["dead"]:
			prompt = "Вы выбыли и наблюдаете"
		elif state["prone"]:
			prompt = "Пробел — встать"
		elif state["channel"] > tick:
			prompt = "Режете верёвку…"
		elif _aim["blocked"]:
			prompt = "Преграда на линии удара"
		elif snap["cargo"] == "intact" and state["kind"] == "fighter" and Vector2(state["pos"].x - C.ROPE_POINT.x, state["pos"].z - C.ROPE_POINT.z).length() <= C.REACH + 0.2:
			prompt = "E — перерезать (1 с)   ·   G — рвануть руками (Атлетика СЛ 20)"
		elif _aim["rope"]:
			prompt = "Слабое место верёвки · КД 11, 2 HP"
		elif _aim["target"] == GUARD_ID:
			prompt = "Страж цепи"
		if phase == "running":
			abilities += "    F Своё действие"
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _hud.menu_open() and not _hud.asking():
			prompt = "Щёлкните, чтобы управлять мышью"
	var status := ""
	var proposal: Dictionary = snap.get("mine", {})
	if proposal.get("state", "") == "open":
		status = "Мастер рассматривает: «%s»" % proposal["text"]
	_hud.set_status(status)
	_hud.set_texts(top, "\n".join(group), mine, abilities, prompt)
	var color := Color(1.0, 0.3, 0.2) if _aim["blocked"] else (Color(1.0, 0.75, 0.35) if _aim["target"] != 0 or _aim["rope"] else Color.WHITE)
	_hud.set_crosshair(not master, color)
	var outcome := ""
	if phase == "ended":
		outcome = {"victory": "Победа: страж повержен", "surrender": "Победа: страж сдался"}.get(snap["result"], "Поражение")
		if not master:
			outcome += "\nЖдём мастера"
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_capture(false)
	_hud.set_result(outcome)
