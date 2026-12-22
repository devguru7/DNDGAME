extends Node3D
## One participant's window: camera, input and presentation of server state.

const C := preload("res://core/config.gd")
const Arena := preload("res://sim/arena.gd")
const Figure := preload("res://view/figure.gd")
const Hud := preload("res://view/hud.gd")
const Sfx := preload("res://view/sfx.gd")
const Predictor := preload("res://view/predictor.gd")
const Skills := preload("res://core/skills.gd")
const Map := preload("res://core/map.gd")
const Scenery := preload("res://view/scenery.gd")
const Proposals := preload("res://sim/proposals.gd")
const Stage := preload("res://view/stage_light.gd")

const MOUSE_SPEED := 0.0028

var main: Node
var client: Node
var master := false
var figures: Dictionary = {}

var _hud := Hud.new()
var _sfx := Sfx.new()
var _predictor := Predictor.new()
var _scenery := Scenery.new()
var _arena := Arena.new()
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
var _aim := {"target": 0, "ally": 0, "rope": false, "brace": "", "aim": Vector3.ZERO, "blocked": false}
var _host_info: Dictionary = {}
var _body_id := 0 # the monster the master controls
var _summary: Dictionary = {} # data of the last result event
var _about := "" # object of the proposal being typed
var _first := false # the camera sits in the hero's eyes
var _welcomed := false
var _meter: Label # F3: frame times, for measuring on real hardware
var _frames := PackedFloat32Array()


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
	if _welcomed: # a loaded game may move a hero to another seat
		_epoch = -1 # rebuild the figures so the right one is "mine"
		return
	_welcomed = true
	master = seat == 0
	_hud.setup(master)
	_hud.action.connect(_on_action)
	_hud.ruling.connect(func(kind: String, data: Dictionary) -> void: client.send_command(kind, data))
	_hud.preview.connect(func(point: Vector3) -> void: _gm_focus = point)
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
	add_child(_arena)
	_arena.build() # static colliders also serve the camera and aiming rays
	add_child(_scenery)
	Stage.light(self)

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
	_spring.collision_mask = C.SOLID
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
	return _body_id if master else int(client.seat)


func _is_foe(figure: Node) -> bool:
	return C.MONSTERS.has(figure.data.get("kind", "")) and not figure.data["dead"] and not figure.data["captured"]


## Living enemy closest to a point, within reach plus its body.
func _foe_near(at: Vector3, reach: float) -> int:
	var best := 0
	var nearest := INF
	for id: int in figures:
		var figure: Node = figures[id]
		if not _is_foe(figure) or absf(figure.position.y - at.y) > 1.2:
			continue
		var distance := Vector2(figure.position.x - at.x, figure.position.z - at.z).length() - float(C.MONSTERS[figure.data["kind"]]["radius"])
		if distance <= reach and distance < nearest:
			best = id
			nearest = distance
	return best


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
		_summary = {}
	var seen: Array = []
	for state: Dictionary in snap["actors"]:
		var id: int = state["id"]
		seen.append(id)
		if figures.has(id) and figures[id].look != C.look_or_default(state["kind"], state.get("look", "")):
			figures[id].queue_free() # someone changed clothes in the waiting room
			figures.erase(id)
		if not figures.has(id):
			var figure := Figure.new()
			figure.own = not master and id == client.seat
			figure.build(state["kind"], state.get("look", ""))
			figure.position = state["pos"]
			figure.rotation.y = state["yaw"]
			add_child(figure)
			figures[id] = figure
			if figure.own:
				_yaw = state["yaw"]
		figures[id].apply(state)
		figures[id].busy = state["channel"] > snap["tick"]
	for id: int in figures.keys():
		if id not in seen:
			figures[id].queue_free()
			figures.erase(id)
	var mission: Dictionary = snap.get("mission", {})
	_arena.set_door(mission.get("gate", false))
	if figures.has(102):
		figures[102].set_cracked(mission.get("phase2", false))
	var body: int = snap.get("gm", {}).get("body", 0) if master else 0
	if body != _body_id:
		if figures.has(_body_id):
			figures[_body_id].predicted = false
		_body_id = body
		_predictor.clear()
		if figures.has(body):
			_yaw = figures[body].data["yaw"]
		_capture(body != 0)
	_reconcile(snap)
	if master:
		_hud.show_proposals(snap.get("proposals", []))
		_show_master(snap)


func _show_master(snap: Dictionary) -> void:
	var info: Dictionary = snap.get("gm", {})
	var foes: Array = []
	var heroes: Array = []
	var ids := figures.keys()
	ids.sort()
	for id: int in ids:
		var state: Dictionary = figures[id].data
		if not C.MONSTERS.has(state["kind"]):
			heroes.append([id, state["name"]])
			continue
		var out: bool = state["dead"] or state["captured"]
		var line := "%s %d/%d" % [state["name"], state["hp"], state["max_hp"]]
		if id == _body_id:
			line = "▶ " + line + " · вы"
		elif out:
			line += " · выбыл"
		else:
			line = "Управлять: " + line
		foes.append([id, line, id != _body_id and not out])
	_hud.show_foes(foes)
	var monsters: Array = []
	for id: int in ids:
		var state: Dictionary = figures[id].data
		if C.MONSTERS.has(state["kind"]) and not state["dead"] and not state["captured"]:
			monsters.append([id, state["name"]])
	_hud.show_tools(snap, heroes, monsters)
	_hud.show_saves(snap)
	_hud.show_mission_controls(snap, heroes)
	var shown := _body_id if _body_id != 0 else 100
	var notes := PackedStringArray()
	for id: int in ids:
		var state: Dictionary = figures[id].data
		if C.MONSTERS.has(state["kind"]) and not state["dead"] and not state["captured"]:
			var doing: String = "вы" if id == _body_id else info.get("intents", {}).get(id, "")
			var order: String = info.get("orders", {}).get(id, "")
			if order != "":
				doing += " · приказ «%s»" % {"hold": "стоять", "guard": "охранять", "retreat": "отступить"}[order]
			notes.append("%s: %s" % [state["name"], doing])
	_hud.set_gm_info("\n".join(notes))
	var phase: String = snap["phase"]
	_hud.gm_buttons["start"].disabled = phase != "lobby"
	_hud.gm_buttons["start_mission"].disabled = phase != "lobby"
	_hud.gm_buttons["pause"].disabled = phase != "running"
	_hud.gm_buttons["release"].disabled = _body_id == 0 or not figures.has(shown)
	_hud.gm_buttons["release_cargo"].disabled = phase != "running" or snap["cargo"] != "intact"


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
		"windup", "aim", "wave_warning":
			if figures.has(actor):
				figures[actor].windup(maxf(0.2, (float(data["until"]) - float(event["tick"])) / C.TPS))
				_float_text(actor, "!", Color(1.0, 0.4, 0.2))
			_sfx.play("wave" if event["kind"] == "wave_warning" else "swing")
			if event["kind"] == "wave_warning":
				_hud.add_log("Смотритель поднимает волну — уйдите с полосы или встаньте за колонну")
		"attack":
			_swing(actor)
			var rope: bool = str(data["target"]) == "rope"
			var lock: bool = str(data["target"]) == "brace"
			var target_name := "верёвка" if rope else (str(Map.BRACES[data["brace"]]["name"]) if lock else _who(data["target"]))
			var extras := ""
			if data.get("bless", 0) > 0:
				extras += " · благословение +%d" % data["bless"]
			if data.has("sneak"):
				extras += " · скрытая атака"
			if data.get("dodged", false):
				extras += " · уклонение: половина"
			_hud.add_log("%s → %s · %s · %s%s" % [_who(actor), target_name, data["weapon"], _dice(data), extras])
			var target: int = 0 if rope or lock else data["target"]
			var spot: Vector3 = Map.BRACES[data["brace"]]["point"] if lock else C.ROPE_POINT
			if data["hit"]:
				_sfx.play("hit")
				if figures.has(target):
					figures[target].flinch()
				_float_text(target, "-%d" % data["damage"], Color(1.0, 0.35, 0.3), spot + Vector3(0, 0.6, 0))
			else:
				_sfx.play("block")
				_float_text(target, "блок" if data["face"] + data["bonus"] > 9 else "мимо", Color(0.8, 0.85, 0.9), spot)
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
			if figures.has(actor):
				figures[actor].shove()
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
				_hud.add_log("Вы управляете: %s" % _who(actor))
		"ai_resume":
			if master:
				_hud.add_log("%s снова сам по себе" % _who(actor))
		"order":
			if master:
				_hud.add_log("Приказ: " + str({"hold": "стоять", "guard": "охранять точку", "retreat": "отступить", "": "снят"}[data["order"]]))
		"result":
			_summary = data
			_sfx.play("bell")
		"say":
			for figure: Node in figures.values() + [_scenery.mechanic()]:
				if figure.data.get("name", "") == data["who"]:
					figure.answer()
			_hud.subtitle(data["who"], data["text"])
			_hud.add_log("%s: «%s»" % [data["who"], data["text"]])
		"clue":
			_hud.add_log("В журнале: " + data["text"])
			_hud.toast("Новая запись в журнале (Tab)")
		"examine":
			_hud.add_log("%s осматривает оправу линзы" % _who(actor))
		"stage":
			var place: String = data["stage"]
			if master:
				_gm_focus = {"pier": Vector3(-18, 0, 0), "yard": Vector3(0, 0, 1)}.get(place, Map.GALLERY)
			_hud.add_log({"pier": "Причал. Механик ждёт с находкой", "yard": "Двор маяка: дозор не спит"}.get(place, "Галерея маяка"))
		"working":
			var what: String = str(data["what"]).get_slice(":", 0)
			_hud.add_log("%s %s" % [_who(actor), "возится с замком…" if what == "pick" else "разворачивает зеркало…"])
		"brace":
			var lock_name: String = Map.BRACES[data["id"]]["name"]
			_hud.add_log("Сорвана %s (%s)" % [lock_name, data["by"]])
			_sfx.play("snap")
		"locked":
			_hud.add_log("Рукоять держит железная скоба")
		"mirror":
			_hud.add_log("%s развернул зеркало: %d из 2" % [_who(actor), data["count"]])
			_sfx.play("bell")
		"alert":
			_hud.add_log("Дозор насторожился")
			_sfx.play("warning")
		"finale":
			_hud.add_log("Удар колокола: до третьего звона 90 секунд")
			_sfx.play("toll")
		"bell":
			var number: int = data["number"]
			_hud.toast("Звон %d из 3" % number)
			_hud.add_log("Колокол: звон %d из 3" % number)
			_sfx.play("toll")
		"beam_warning":
			_hud.add_log("Фонарь скрипит — сейчас ударит луч")
			_sfx.play("creak")
		"beam", "wave":
			var light: bool = event["kind"] == "beam"
			_hud.add_log("%s: урон %d, спасбросок ЛОВ СЛ %d" % ["Луч" if light else "Волна", data["total"], data["dc"]])
			_sfx.play("fire" if light else "crash")
			for victim: Dictionary in data["victims"]:
				var verdict := "полный урон" if not victim["saved"] else ("уклонение" if light else "половина")
				_hud.add_log("  %s: %d + %d · %s · -%d" % [_who(victim["actor"]), victim["face"], victim["bonus"], verdict, victim["damage"]])
				if victim["damage"] > 0:
					_float_text(victim["actor"], "-%d" % victim["damage"], Color(1.0, 0.35, 0.3))
					if figures.has(victim["actor"]):
						figures[victim["actor"]].flinch()
		"arrow":
			_bolt(data["from"], data["to"], Color(0.8, 0.75, 0.6), 0.6)
			_swing(actor)
			_sfx.play("snap")
		"phase2":
			_hud.add_log("Линза смотрителя треснула. Гремит цепь!")
			_hud.toast("Смотритель меняет тактику")
			_sfx.play("chain")
		"reinforcement":
			_hud.add_log("На зов смотрителя прибежал дозорный")
		"captured":
			_hud.add_log("%s взят живым" % _who(actor))
		"surrender":
			_hud.add_log("%s сдаётся" % _who(actor))
		"restored":
			_hud.add_log("Возврат к контрольной точке перед финалом")
		"loaded":
			_hud.add_log("Сохранение загружено. Игра на паузе")
		"saved":
			if data["slot"] == "manual":
				_hud.toast("Сохранено")
				_sfx.play("chain")
		"link":
			_hud.add_log("%s: связь потеряна, герой остаётся в мире" % _who(actor) if data["lost"] else "%s снова в игре" % _who(actor))
		"reaction":
			if figures.has(actor):
				figures[actor].defend()
			_hud.add_log("Реакция: %s %s" % [_who(actor), data["what"]])
			_float_text(actor, "!R", Color(0.55, 0.9, 1.0))
			_sfx.play("block")
		"heal":
			if figures.has(actor):
				figures[actor].cast()
			_hud.add_log("%s · %s → %s: +%d HP" % [_who(actor), data["what"], _who(data["target"]), data["amount"]])
			_float_text(data["target"], "+%d" % data["amount"], Color(0.45, 1.0, 0.55))
			_sfx.play("heal")
		"surge":
			_hud.add_log("%s: всплеск действий" % _who(actor))
			_float_text(actor, "Всплеск!", Color(1.0, 0.8, 0.3))
		"cunning":
			_hud.add_log("%s: %s на 3 с" % [_who(actor), "рывок" if data["dash"] else "отход"])
		"swap":
			_hud.add_log("%s берёт %s" % [_who(actor), "лук" if data["weapon"] == "bow" else "короткий меч"])
		"stowed":
			_hud.add_log("%s убирает булаву, освобождая руку" % _who(actor))
		"hide":
			_hud.add_log("%s прячется · Скрытность %d + %d против %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "успех" if data["success"] else "провал"])
		"found":
			_hud.add_log("%s обнаружен" % _who(actor) if data["by"] != 0 else "%s выдаёт себя шумом" % _who(actor))
		"search":
			if master:
				_hud.add_log("%s ищет: %d + %d против %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "нашёл" if data["success"] else "не нашёл"])
		"shot":
			_bolt(data["from"], data["to"], Color(0.85, 0.8, 0.65), 0.6)
			_swing(actor)
			_sfx.play("snap")
		"flame":
			if figures.has(actor):
				figures[actor].cast()
			var spot: Vector3 = figures[data["target"]].position if figures.has(data["target"]) else Vector3.ZERO
			_burst(spot + Vector3(0, 1.0, 0), 0.8, Color(1.0, 0.95, 0.6))
			_hud.add_log("%s → %s · Священное пламя · спасбросок ЛОВ %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]),
				data["face"], data["bonus"], data["dc"], "устоял" if data["saved"] else "урон %d" % data["damage"]])
			_float_text(data["target"], "устоял" if data["saved"] else "-%d" % data["damage"], Color(1.0, 0.9, 0.5))
			_sfx.play("block" if data["saved"] else "fire")
		"fireball":
			if figures.has(actor):
				figures[actor].cast()
			_bolt(data["from"], data["at"])
			_burst(data["at"], C.FIREBALL_RADIUS, Color(1.0, 0.45, 0.1))
			_hud.add_log("%s: Огненный шар, 8d6 = %d" % [_who(actor), data["total"]])
			_sfx.play("crash")
		"blast":
			for victim: Dictionary in data["victims"]:
				_hud.add_log("  %s: %d + %d · %s · -%d" % [_who(victim["actor"]), victim["face"], victim["bonus"] + victim["bless"], "половина" if victim["saved"] else "полный урон", victim["damage"]])
				_float_text(victim["actor"], "-%d" % victim["damage"], Color(1.0, 0.35, 0.3))
				if figures.has(victim["actor"]):
					figures[victim["actor"]].flinch()
		"misty":
			_burst(data["from"] + Vector3(0, 1.0, 0), 0.9, Color(0.75, 0.85, 1.0))
			_burst(data["to"] + Vector3(0, 1.0, 0), 0.9, Color(0.75, 0.85, 1.0))
			_hud.add_log("%s: туманный шаг" % _who(actor))
			_sfx.play("creak")
		"ice":
			if figures.has(actor):
				figures[actor].cast()
			_hud.add_log("%s: ледяная полоса — по ней идут вдвое медленнее" % _who(actor))
			_sfx.play("chain")
		"bless":
			if figures.has(actor):
				figures[actor].cast()
			var names := PackedStringArray()
			for id: int in data["targets"]:
				names.append(_who(id))
			_hud.add_log("%s: Благословение — %s" % [_who(actor), ", ".join(names)])
			_sfx.play("heal")
		"faith":
			if figures.has(actor):
				figures[actor].cast()
			_hud.add_log("%s: Щит веры на %s, КД +2" % [_who(actor), _who(data["target"])])
			_sfx.play("heal")
		"conc_end":
			var spell: String = {"bless": "Благословение", "faith": "Щит веры", "ice": "Ледяная полоса"}[data["spell"]]
			_hud.add_log("%s: «%s» заканчивается" % [_who(actor), spell])
		"concentration":
			_hud.add_log("%s держит заклинание: %d + %d против СЛ %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "удержал" if data["kept"] else "сорвалось"])
		"fall":
			_hud.add_log("%s срывается с галереи!" % _who(actor))
			_sfx.play("warning")
		"recover":
			_hud.add_log("%s выбирается по лестнице: -%d" % [_who(actor), data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(1.0, 0.35, 0.3))
			_sfx.play("hit")
		"burning":
			_hud.add_log("Верёвка загорелась")
		"burn":
			_hud.add_log("Огонь ест верёвку: -%d" % data["damage"])
		"stabilised":
			_hud.add_log("%s перевязывает раны: %s стабилен" % [_who(data["by"]), _who(actor)])
		"inspired":
			_hud.add_log("%s получает вдохновение: один переброс d20" % _who(actor))
			_sfx.play("bell")
		"inspiration":
			_hud.add_log("%s тратит вдохновение: %d → %d" % [_who(actor), data["old"], data["face"]])
		"adjust":
			_hud.add_log("Мастер меняет HP: %s %+d — %s" % [_who(actor), data["delta"], data["reason"]])
		"spawned":
			_hud.add_log("Появляется %s" % _who(actor))
		"harm":
			_hud.add_log("%s получает %d урона по решению мастера" % [_who(actor), data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(1.0, 0.35, 0.3))
			_sfx.play("hit")
		"proposal":
			if figures.has(actor):
				figures[actor].answer()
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


## A short flash that grows to the radius of an effect.
func _burst(at: Vector3, radius: float, color: Color) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	ball.mesh = sphere
	var mat := Arena.material(Color(color, 0.4), 2.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ball.material_override = mat
	ball.position = at
	ball.scale = Vector3.ONE * 0.2
	add_child(ball)
	var tween := ball.create_tween()
	tween.tween_property(ball, "scale", Vector3.ONE * radius, 0.25)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tween.tween_callback(ball.queue_free)


func _bolt(from: Vector3, to: Vector3, color := Color(1.0, 0.55, 0.15), glow := 3.0) -> void:
	var bolt := Arena.box_mesh(Vector3(0.18, 0.18, 0.45) if glow > 1.0 else Vector3(0.06, 0.06, 0.8), color, from, glow)
	add_child(bolt)
	if from.distance_to(to) > 0.1:
		bolt.look_at_from_position(from, to)
	var tween := bolt.create_tween()
	tween.tween_property(bolt, "position", to, clampf(from.distance_to(to) / 40.0, 0.08, 0.5))
	tween.tween_callback(bolt.queue_free)


# --- input ------------------------------------------------------------------

func _controls_body() -> bool:
	return not master or _body_id != 0


func _unhandled_input(event: InputEvent) -> void:
	if client == null or client.seat == -1:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event)
		return
	if _hud.menu_open() or _hud.asking() or _hud.dressing():
		return
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus() # a click in the world leaves the text field
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion:
		if _controls_body() and captured:
			_yaw = wrapf(_yaw - event.relative.x * MOUSE_SPEED, -PI, PI)
			_pitch = clampf(_pitch - event.relative.y * MOUSE_SPEED, -1.3 if _first else -1.1, 1.3 if _first else 0.7)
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
					client.send_command("attack", {"target": _aim["target"], "rope": _aim["rope"], "brace": _aim["brace"], "aim": _aim["aim"]})
					if _predictor.active() and _my_state().get("attack_ready", 0) <= _estimated_tick():
						figures[_my_id()].swing()


func _key(event: InputEventKey) -> void:
	if _hud.asking() or _typing():
		return
	var playing := not master and not _hud.menu_open()
	if _hud.dressing() and event.physical_keycode not in [KEY_O, KEY_ESCAPE]:
		return
	# Physical keys keep the controls working with a Russian layout.
	match event.physical_keycode:
		KEY_O:
			_dress()
		KEY_ESCAPE:
			if _hud.dressing():
				_dress()
				return
			var open := not _hud.menu_open()
			_hud.set_menu(open)
			_capture(not open and _controls_body())
		KEY_TAB:
			_hud.toggle_sheet(_sheet())
		KEY_F3:
			_toggle_meter()
		KEY_X:
			if master and _body_id != 0:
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
				_about = _subject()
				_capture(false)
				_hud.open_ask(Proposals.ABOUT[_about])
				get_viewport().set_input_as_handled()
		KEY_1:
			_ability(1, event.shift_pressed)
		KEY_2:
			_ability(2, event.shift_pressed)
		KEY_3:
			_ability(3, event.shift_pressed)
		KEY_V:
			if _controls_body():
				_first = not _first
				_hud.toast("Вид из глаз" if _first else "Вид из-за плеча")
		KEY_R:
			if playing and not _my_state().is_empty():
				var modes: Array = C.REACTIONS[_my_state()["kind"]]
				var next := 0
				for i in modes.size():
					if modes[i][0] == _my_state()["react"]:
						next = (i + 1) % modes.size()
				client.send_command("react", {"mode": modes[next][0]})
				_hud.toast("R · " + str(modes[next][1]))
		KEY_Z:
			if playing and _my_state().get("conc", "") != "":
				client.send_command("drop")
		KEY_H:
			if playing and not _my_state().is_empty():
				var use: bool = not _my_state().get("use_inspiration", true)
				client.send_command("insp", {"value": use})
				_hud.toast("Вдохновение: " + ("перебросить первый провал" if use else "приберечь"))
		KEY_E:
			if not master and not _hud.menu_open():
				client.send_command("use")
		KEY_C:
			if not master and not _hud.menu_open():
				client.send_command("mercy", {"value": not _my_state().get("mercy", false)})
		KEY_G:
			if not master and not _hud.menu_open():
				client.send_command("break")
		KEY_M:
			if master:
				_hud.toggle_director()
		KEY_N:
			if master:
				_hud.toggle_tools()


## Opens or closes the outfits; they can be changed only before the start.
func _dress() -> void:
	if _hud.dressing():
		_hud.close_wardrobe()
		_capture(true)
	elif not master and client.snap.get("phase", "") == "lobby" and not _hud.menu_open() and not _my_state().is_empty():
		_capture(false)
		_hud.open_wardrobe(_my_state()["kind"], _my_state()["look"])


func _toggle_meter() -> void:
	if _meter != null:
		_meter.queue_free()
		_meter = null
		return
	_frames.clear()
	_meter = Label.new()
	_meter.position = Vector2(16, 240)
	_meter.add_theme_font_size_override("font_size", 14)
	_meter.add_theme_color_override("font_outline_color", Color.BLACK)
	_meter.add_theme_constant_override("outline_size", 4)
	_hud.add_child(_meter)


## Frames per second and the 95th percentile of the last ten seconds or so.
func _measure(delta: float) -> void:
	if _meter == null:
		return
	_frames.append(delta * 1000.0)
	if _frames.size() > 600:
		_frames.remove_at(0)
	if Engine.get_process_frames() % 30 != 0:
		return
	var sorted := _frames.duplicate()
	sorted.sort()
	_meter.text = "F3 · %d FPS\nкадр p95: %.1f мс\n%s\n%d×%d" % [Engine.get_frames_per_second(), sorted[int(sorted.size() * 0.95)],
		RenderingServer.get_video_adapter_name(), get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]


## Keys 1–3: the server decides whether the class can do it right now.
func _ability(number: int, alt: bool) -> void:
	if _hud.menu_open():
		return
	var state := _my_state()
	if master:
		if number == 1 and state.get("kind", "") == "keeper":
			client.send_command("wave")
		return
	if state.is_empty():
		return
	var kind: String = state["kind"]
	var target: int = _aim["ally"] if kind == "priest" else _aim["target"]
	var point: Vector3 = _aim["aim"]
	if kind == "fighter" and target == 0:
		target = _foe_near(figures[_my_id()].position, C.REACH)
	if kind == "wizard" and number == 1 and figures.has(_aim["target"]):
		point = figures[_aim["target"]].position + Vector3(0, 0.9, 0) # burst on the foe, not on the wall behind
	client.send_command("skill", {"n": number, "alt": alt, "target": target, "aim": point})


## What the player is most likely talking about when proposing an action.
func _subject() -> String:
	if _aim["rope"]:
		return "rope"
	if _aim["target"] != 0:
		return "guard"
	if _aim["brace"] != "":
		return "brace"
	var me: Node = figures.get(_my_id())
	if me == null:
		return ""
	for id: String in Map.MIRRORS:
		if me.position.distance_to(Map.MIRRORS[id]["handle"]) <= 3.0:
			return "mirror"
	if client.snap.get("mission", {}).get("scene", "") == "mission" and me.position.distance_to(Map.MECHANIC) <= 3.5:
		return "mechanic"
	return ""


func _on_action(name: String) -> void:
	match name:
		"wardrobe":
			_dress()
		"resume":
			_hud.set_menu(false)
			_capture(_controls_body())
		"leave":
			main.show_menu.call_deferred("")
		"hold", "unhold":
			for id: int in figures:
				if _is_foe(figures[id]):
					client.send_command("order", {"id": id, "order": "hold" if name == "hold" else ""})
		"director":
			_hud.toggle_director()
		"tools":
			_hud.toggle_tools()
		"saves":
			_hud.toggle_saves()
		"start", "start_mission":
			client.send_command("start", {"scene": "mission" if name == "start_mission" else "yard"})
		_:
			client.send_command(name)


func _sheet() -> String:
	var clues: Array = client.snap.get("mission", {}).get("clues", [])
	var journal := "" if clues.is_empty() else "\n\nУлики\n• " + "\n• ".join(PackedStringArray(clues))
	if master:
		return "Мастер: камера WASD, поворот правой кнопкой, колесо — высота. M — реплики и миссия." + journal
	var text: String = {
		"fighter": "Воин 5 уровня · HP 49 · КД 18\nМеч +7, 1d8+4. Толчок и сбивание: СЛ 15. Атлетика +7.\nВторое дыхание 1d10+5 (3 раза). Всплеск действий: два быстрых удара, один раз.\nРеакция: щит прикрывает соседа или удар по уходящему.",
		"wizard": "Волшебник 5 уровня · HP 32 · КД 13\nОгненный снаряд +7, 2d10, до 36 м. Ячейки 4/3/2.\nОгненный шар (III) 8d6, радиус 6 м, СЛ 15 — задевает и своих.\nТуманный шаг (II) до 9 м. Лёд (II) 3×9 м, 12 с. Реакция: Щит (I), КД +5.",
		"rogue": "Плут 5 уровня · HP 38 · КД 16\nЛук или меч +7, 1d6+4; скрытая атака +3d6: при преимуществе или союзнике рядом с целью.\nОтход или рывок на 3 с. Спрятаться: вне взгляда всех врагов, Скрытность +10.\nРеакция: вдвое уменьшить урон или ударить уходящего мечом.",
		"priest": "Жрец 5 уровня · HP 43 · КД 18\nСвященное пламя 2d8, спасбросок ЛОВ СЛ 15, до 18 м. Ячейки 4/3/2.\nЛечащее слово 2d4+4 и выше. Благословение +1d4 к атакам и спасброскам.\nЩит веры +2 КД. Держать можно только одно. Реакция: булава по уходящему (R).",
	}.get(_my_state().get("kind", ""), "")
	return text + "\nПервая помощь: E рядом с умирающим." + journal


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
	var active := not _hud.menu_open() and not _typing() and not _hud.dressing() and DisplayServer.window_is_focused()
	var move := _move_vector() if active else Vector2.ZERO
	var running := active and Input.is_physical_key_pressed(KEY_SHIFT)
	var seq: int = client.send_input(move, _yaw, running)
	_predictor.push(seq, move, _yaw, running)


# --- per frame ----------------------------------------------------------------

## What the crosshair points at. The server checks reach and line of fire again.
func _update_aim() -> void:
	_aim = {"target": 0, "ally": 0, "rope": false, "brace": "", "aim": Vector3.ZERO, "blocked": false}
	var me: Node = figures.get(_my_id())
	if me == null or master:
		return
	var origin := _camera.global_position
	var direction := -_camera.global_basis.z
	var space := get_world_3d().direct_space_state
	# Both cameras reach equally far: distances count from the hero, not from the lens.
	var behind := origin.distance_to(me.position + Vector3(0, 1.6, 0))
	var sight := float(C.BOW_LONG) + behind
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * sight, C.SOLID))
	_aim["aim"] = origin + direction * (40.0 + behind) if wall.is_empty() else wall["position"]
	var end := origin + direction * (sight if wall.is_empty() else origin.distance_to(wall["position"]) + 0.3)
	var goal := Vector3.ZERO
	var nearest := INF
	for id: int in figures:
		var figure: Node = figures[id]
		if not _is_foe(figure):
			continue
		var body: Dictionary = C.MONSTERS[figure.data["kind"]]
		var top: float = 3.0 if figure.data["kind"] == "keeper" else 1.8
		var near := Geometry3D.get_closest_points_between_segments(origin, end, figure.position + Vector3(0, 0.3, 0), figure.position + Vector3(0, top, 0))
		if near[0].distance_to(near[1]) < float(body["radius"]) + 0.15 and origin.distance_to(near[0]) < nearest:
			nearest = origin.distance_to(near[0])
			_aim["target"] = id
			goal = figure.position + Vector3(0, 1.5, 0)
	var closest := INF
	for id: int in figures:
		var figure: Node = figures[id]
		if id == _my_id() or C.MONSTERS.has(figure.data.get("kind", "")) or figure.data["dead"]:
			continue
		var low: bool = figure.data["prone"]
		var near := Geometry3D.get_closest_points_between_segments(origin, end, figure.position + Vector3(0, 0.2, 0), figure.position + Vector3(0, 0.4 if low else 1.8, 0))
		if near[0].distance_to(near[1]) < (1.0 if low else 0.6) and origin.distance_to(near[0]) < closest:
			closest = origin.distance_to(near[0])
			_aim["ally"] = id
	var mission: Dictionary = client.snap.get("mission", {})
	var braces: Dictionary = mission.get("braces", {})
	var rope_there: bool = client.snap.get("cargo", "") == "intact"
	if _aim["target"] == 0 and rope_there and Geometry3D.get_closest_point_to_segment(C.ROPE_POINT, origin, end).distance_to(C.ROPE_POINT) < 0.55:
		_aim["rope"] = true
		goal = C.ROPE_POINT
	if _aim["target"] == 0 and not _aim["rope"]:
		for id: String in braces:
			var point: Vector3 = Map.BRACES[id]["point"]
			if braces[id] > 0 and Geometry3D.get_closest_point_to_segment(point, origin, end).distance_to(point) < 0.45:
				_aim["brace"] = id
				goal = point
	# A sword also finds the one reachable thing in front of the hero.
	var blade: bool = me.data["kind"] == "fighter" or (me.data["kind"] == "rogue" and me.data["weapon"] == "sword")
	if blade and _aim["target"] == 0 and not _aim["rope"] and _aim["brace"] == "":
		var foe := _foe_near(me.position, C.REACH)
		if foe != 0:
			_aim["target"] = foe
			goal = figures[foe].position + Vector3(0, 1.5, 0)
		elif rope_there and me.position.y < 1.0 and Vector2(me.position.x - C.ROPE_POINT.x, me.position.z - C.ROPE_POINT.z).length() <= C.REACH + 0.2:
			_aim["rope"] = true
			goal = C.ROPE_POINT
		else:
			for id: String in braces:
				var point: Vector3 = Map.BRACES[id]["point"]
				if braces[id] > 0 and _beside(me.position, point):
					_aim["brace"] = id
					goal = point
	if goal != Vector3.ZERO:
		var eye: Vector3 = me.position + Vector3(0, 1.5, 0)
		_aim["blocked"] = not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)).is_empty()


func _beside(at: Vector3, point: Vector3) -> bool:
	return Vector2(at.x - point.x, at.z - point.z).length() <= C.REACH + 0.2 and absf(point.y - 1.0 - at.y) < 1.2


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
	_scenery.apply(snap.get("mission", {}), snap["phase"], snap["result"], delta)
	for id: int in figures:
		figures[id].set_first_person(_first and _controls_body() and id == _my_id() and not figures[id].data.get("dead", false))
	_measure(delta)
	_update_camera(delta)
	if _controls_body():
		for id: int in figures:
			var gap: Vector3 = _camera.global_position - figures[id].position
			figures[id].set_near(id != _my_id() and Vector2(gap.x, gap.z).length() < 1.0 and gap.y > -0.5 and gap.y < 3.0)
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
		_gm_focus = _gm_focus.clamp(Map.BOUNDS_MIN, Map.BOUNDS_MAX)
		_gm_focus.y = lerpf(_gm_focus.y, Map.height_at(_gm_focus.x, _gm_focus.z), 1.0 - exp(-delta * 6.0))
		var back := Vector3(sin(_gm_yaw), 0, cos(_gm_yaw))
		_camera.global_position = _gm_focus + Vector3(0, _gm_height, 0) + back * _gm_height * 0.65
		_camera.look_at(_gm_focus)
		return
	var me: Node = figures.get(_my_id())
	if me == null:
		return
	var tall: bool = me.data.get("kind", "") == "keeper" # look over its shoulders, not into its back
	if _first and not me.data.get("dead", false) and not me.data.get("falling", false):
		var eyes := 2.9 if tall else (0.6 if me.data.get("prone", false) else 1.65)
		_camera.global_position = me.position + Vector3(0, eyes, 0)
		_camera.global_rotation = Vector3(_pitch, _yaw, 0)
		return
	var head: Vector3 = me.position + Vector3(0, 3.5 if tall else 1.75, 0)
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	# The shoulder offset must not push the camera through a wall.
	var side := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + right * _shoulder * 1.3, C.SOLID))
	_pivot.global_position = head + right * (_shoulder if side.is_empty() else 0.0)
	_pivot.rotation = Vector3(_pitch, _yaw, 0)
	_spring.spring_length = _distance + (2.0 if tall else 0.0)
	var back_dir := _pivot.global_basis.z
	_camera.global_position = _pivot.global_position + back_dir * _spring.get_hit_length()
	_camera.global_rotation = _pivot.rotation


## One line telling the group what there is to do now.
func _objective(mission: Dictionary) -> String:
	if mission.get("scene", "yard") != "mission":
		return "Одолейте стража цепи"
	match str(mission.get("stage", "")):
		"pier":
			return "Расспросите механика или идите во двор"
		"yard":
			return "Пройдите двор: лестница или калитка ведут на галерею. Отсчёт начнёт мастер"
		"gallery":
			return "Соберитесь: мастер начнёт отсчёт"
	var turned: int = mission.get("turned", []).size()
	return "Разверните зеркала (%d из 2) или остановите смотрителя" % turned


## The epilogue: what happened to the ship and what the group learned.
func _epilogue(snap: Dictionary) -> String:
	var mission_scene: bool = snap.get("mission", {}).get("scene", "yard") == "mission"
	var result: String = snap["result"]
	var texts := {
		"victory": "Победа: страж повержен",
		"surrender": "Смотритель сдался. Ложный свет погашен, корабль уходит от отмелей." if mission_scene else "Победа: страж сдался",
		"mirrors": "Зеркала развёрнуты. Смотритель узнал старый сигнал и опустил якорь. Корабль проходит мимо отмелей.",
		"slain": "Смотритель повержен, ложный свет погас. Корабль спасён, но расспросить смотрителя уже не выйдет.",
		"captured": "Смотритель взят живым. Корабль спасён, а пленник ещё заговорит.",
		"lens": "Линза с клеймом предъявлена, и ложный маяк разоблачён. Корабль уходит в безопасную воду.",
		"wreck": "Третий звон. Корабль сел на отмель — теперь нужно спасать экипаж.",
		"defeat": "Все герои выбыли. Поражение.",
	}
	var text: String = texts.get(result, result)
	if mission_scene:
		var clues: Array = snap["mission"].get("clues", [])
		text += "\n\nУлик в журнале: %d · время: %d:%02d" % [clues.size(), int(_summary.get("seconds", 0)) / 60, int(_summary.get("seconds", 0)) % 60]
		if clues.any(func(clue: String) -> bool: return clue.contains("Солт")):
			text += "\nСлед ведёт к откупщику отмелей Эдмару Солту."
	var down: Array = _summary.get("down", [])
	if not down.is_empty():
		text += "\nНе на ногах: " + ", ".join(PackedStringArray(down))
	return text


func _update_hud(snap: Dictionary, tick: float) -> void:
	var phase: String = snap["phase"]
	var mission: Dictionary = snap.get("mission", {})
	var place: String = {"": "Двор маяка · свободный бой", "pier": "Причал", "yard": "Двор маяка",
		"gallery": "Галерея маяка", "finale": "Галерея маяка · финал"}[mission.get("stage", "")]
	var top := {"lobby": "Комната ожидания · мастер начинает сцену", "running": place, "ended": "Сцена завершена"}[phase] as String
	if snap["paused"]:
		top += " · ПАУЗА"
	var countdown := ""
	if phase == "running" and mission.get("stage", "") == "finale":
		var left := int(ceil(float(mission.get("time_left", 0)) / C.TPS))
		countdown = "До третьего звона %d:%02d" % [left / 60, left % 60]
	_hud.set_mission(_objective(mission) if phase == "running" else "", countdown)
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
	var alarm := "ГРУЗ ПАДАЕТ!  Уйдите из круга" if falling else ""
	for hazard: Dictionary in mission.get("hazards", []):
		if hazard["kind"] == "wave":
			alarm = "ВОЛНА!  Прочь с полосы"
		elif hazard["kind"] == "beam":
			alarm = "ЛУЧ!  Прочь с полосы"
	_hud.set_alarm(alarm)
	_hud.set_invite_visible(phase == "lobby")
	if phase != "lobby" and _hud.dressing():
		_dress()
	if master:
		if _body_id != 0:
			abilities = "ЛКМ удар · WASD · X вернуть ИИ · Esc курсор"
			if state.get("kind", "") == "keeper":
				abilities = "ЛКМ якорь · 1 волна · WASD · X вернуть ИИ"
	elif not state.is_empty():
		mine = "%s · КД %d\n%d / %d HP%s" % [state["title"], state["ac"], state["hp"], state["max_hp"], _resources(state, tick)]
		_hud.set_health(state["hp"], state["max_hp"])
		abilities = _abilities(state, tick)
		if phase == "lobby":
			prompt = ("Enter — отменить готовность" if _mine_in_roster().get("ready", false) else "Enter — я готов") + "    O — облик"
		elif state["dying"]:
			prompt = "Вы без сознания. Идут спасброски от смерти"
		elif state["dead"]:
			prompt = "Вы выбыли и наблюдаете"
		elif state["falling"]:
			prompt = "Вы падаете… сейчас выберетесь по лестнице"
		elif state["prone"]:
			prompt = "Пробел — встать"
		elif state["channel"] > tick:
			var what: String = str(state["channel_kind"]).get_slice(":", 0)
			prompt = {"cut": "Режете верёвку…", "pick": "Возитесь с замком… не двигайтесь", "turn": "Разворачиваете зеркало… не двигайтесь"}.get(what, "")
		elif _dying_near(state):
			prompt = "E — оказать первую помощь (Медицина СЛ %d)" % C.AID_DC
		elif _aim["blocked"]:
			prompt = "Преграда на линии удара"
		elif snap["cargo"] == "intact" and state["kind"] in ["fighter", "rogue"] and state["pos"].y < 1.0 and Vector2(state["pos"].x - C.ROPE_POINT.x, state["pos"].z - C.ROPE_POINT.z).length() <= C.REACH + 0.2:
			prompt = "E — перерезать (1 с)   ·   G — рвануть руками (Атлетика СЛ 20)"
		elif _hand_prompt(state, mission) != "":
			prompt = _hand_prompt(state, mission)
		elif _aim["rope"]:
			prompt = "Слабое место верёвки · КД 11, 2 HP"
		elif _aim["brace"] != "":
			prompt = "%s · КД %d, %d HP" % [str(Map.BRACES[_aim["brace"]]["name"]).capitalize(), C.BRACE_AC, mission["braces"][_aim["brace"]]]
		elif figures.has(_aim["target"]):
			prompt = figures[_aim["target"]].data["name"]
		elif figures.has(_aim["ally"]) and state["kind"] == "priest":
			var ally: Dictionary = figures[_aim["ally"]].data
			prompt = "Союзник: %s %d/%d" % [ally["name"], ally["hp"], ally["max_hp"]]
		if phase == "running":
			abilities += "\nR %s    E Действие    C Брать живым: %s    F Своё действие    V Камера" % [_reaction_name(state), "ДА" if state["mercy"] else "нет"]
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _hud.menu_open() and not _hud.asking() and not _hud.dressing():
			prompt = "Щёлкните, чтобы управлять мышью"
	var status := ""
	var proposal: Dictionary = snap.get("mine", {})
	if proposal.get("state", "") == "open":
		status = "Мастер рассматривает: «%s»" % proposal["text"]
	_hud.set_status(status)
	_hud.set_texts(top, "\n".join(group), mine, abilities, prompt)
	var marked: bool = _aim["ally"] != 0 and state.get("kind", "") == "priest" or _aim["target"] != 0 or _aim["rope"] or _aim["brace"] != ""
	var color := Color(1.0, 0.3, 0.2) if _aim["blocked"] else (Color(1.0, 0.75, 0.35) if marked else Color.WHITE)
	_hud.set_crosshair(not master, color)
	var outcome := ""
	if phase == "ended":
		outcome = _epilogue(snap)
		if not master:
			outcome += "\nЖдём мастера"
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_capture(false)
	_hud.set_result(outcome, mission.get("checkpoint", false))


func _dying_near(me: Dictionary) -> bool:
	for id: int in figures:
		var other: Dictionary = figures[id].data
		if id != _my_id() and other.get("dying", false) and Vector2(other["pos"].x - me["pos"].x, other["pos"].z - me["pos"].z).length() <= C.REACH:
			return true
	return false


func _reaction_name(state: Dictionary) -> String:
	for entry: Array in C.REACTIONS[state["kind"]]:
		if entry[0] == state["react"]:
			var spent: bool = state["reaction_ready"] > _estimated_tick()
			return "Реакция: %s%s" % [entry[1], " (восстанавливается)" if spent else ""]
	return ""


## Slots, charges and the states that matter right now.
func _resources(state: Dictionary, tick: float) -> String:
	var lines := PackedStringArray()
	if state["kind"] in ["wizard", "priest"]:
		lines.append("Ячейки  I %d · II %d · III %d" % state["slots"])
	var states := PackedStringArray()
	if state["shield"] > tick:
		states.append("Щит +5")
	if state["blessed"]:
		states.append("Благословение")
	if state["hidden"]:
		states.append("Скрыт")
	if state["slowed"]:
		states.append("Замедлен")
	if state["dash"] > tick:
		states.append("Рывок")
	if state["disengage"] > tick:
		states.append("Отход")
	if state["conc"] != "":
		states.append("Держит: %s\n(Z — отпустить)" % {"bless": "Благословение", "faith": "Щит веры", "ice": "лёд"}[state["conc"]])
	if state["inspiration"]:
		states.append("Вдохновение (H: %s)" % ("перебросит провал" if state["use_inspiration"] else "бережёт"))
	lines.append_array(states) # a narrow column, clear of the abilities in the middle
	return "" if lines.is_empty() else "\n" + "\n".join(lines)


func _abilities(state: Dictionary, tick: float) -> String:
	var wait := func(until: int) -> String:
		return "" if until <= tick else " (%.1f с)" % ((until - tick) / C.TPS)
	var main: String = wait.call(state["attack_ready"])
	var bonus: String = wait.call(state["bonus_ready"])
	var dodge: String = "Пробел Уход%s" % wait.call(state["dodge_ready"])
	match str(state["kind"]):
		"fighter":
			return "ЛКМ Меч%s    1 Толкнуть (Shift — сбить)    2 Второе дыхание ×%d%s    3 Всплеск ×%d    %s" % [main, state["winds"], bonus, state["surges"], dodge]
		"wizard":
			return "ЛКМ Снаряд%s    1 Огненный шар    2 Туманный шаг%s    3 Лёд    %s" % [main, bonus, dodge]
		"rogue":
			var weapon := "Лук, стрел %d" % state["arrows"] if state["weapon"] == "bow" else "Короткий меч"
			return "ЛКМ %s%s    1 Сменить оружие    2 Отход (Shift — рывок)%s    3 Спрятаться    %s" % [weapon, main, bonus, dodge]
	return "ЛКМ Священное пламя%s    1 Лечащее слово (Shift — сильнее)%s    2 Благословение    3 Щит веры    %s" % [main, bonus, dodge]


## What the E key would do where the hero stands.
func _hand_prompt(state: Dictionary, mission: Dictionary) -> String:
	var at: Vector3 = state["pos"]
	var braces: Dictionary = mission.get("braces", {})
	for id: String in braces:
		if braces[id] > 0 and _beside(at, Map.BRACES[id]["point"]):
			return "E — открыть замок (Ловкость рук СЛ %d, 4 с) · или разбить" % C.LOCK_DC
	for id: String in Map.MIRRORS:
		var handle: Vector3 = Map.MIRRORS[id]["handle"]
		if id not in mission.get("turned", []) and braces.get(id, 0) <= 0 and _beside(at, handle + Vector3(0, 1.0, 0)):
			return "E — развернуть зеркало (2 с)"
	if mission.get("scene", "") == "mission" and at.y < 1.0 and Vector2(at.x - Map.MECHANIC.x, at.z - Map.MECHANIC.z).length() <= 2.2:
		return "E — осмотреть оправу линзы"
	return ""
