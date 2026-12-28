extends Node3D
## One participant's window: camera, input and presentation of server state.

const Offer2d := preload("res://view2d/offer2d.gd")
const Ring := preload("res://view/ring.gd")
const School := preload("res://view/school.gd")
const AtHand := preload("res://view/at_hand.gd")
const C := preload("res://core/config.gd")
const Turns := preload("res://core/turns.gd")
const Clock := preload("res://core/clock.gd")
const Arms := preload("res://core/arms.gd")
const ThreadAsk := preload("res://view/thread_ask.gd")
const Ease := preload("res://core/games/ease.gd")
const Combat := preload("res://core/combat.gd")
const Conditions := preload("res://core/conditions.gd")
const Arena := preload("res://sim/arena.gd")
const Body := preload("res://view/body.gd")
const Figure := preload("res://view/figure.gd")
const Hud := preload("res://view/hud.gd")
const Floats := preload("res://view/floats.gd")
const Sfx := preload("res://view/sfx.gd")
const Predictor := preload("res://view/predictor.gd")
const Skills := preload("res://core/skills.gd")
const Map := preload("res://core/map.gd")
const Scenery := preload("res://view/scenery.gd")
const Decor := preload("res://view/decor.gd")
const Proposals := preload("res://sim/proposals.gd")
const Wonders := preload("res://core/wonders.gd")
const WONDER := "wonder:" # concentration on a spell the master rules on
const Stage := preload("res://view/stage_light.gd")
const Settings := preload("res://view/settings.gd")
const Marker := preload("res://view/marker.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Abilities := preload("res://core/abilities.gd")
const Aiming := preload("res://view/aiming.gd")
const Controls := preload("res://view/controls.gd")
const Ways := preload("res://core/ways.gd")
const WaysView := preload("res://view/ways_view.gd")
const Die := preload("res://view/die.gd")
const GamesHost := preload("res://view/games/host.gd")
const Spoken := preload("res://view/spoken.gd")
const Footing := preload("res://core/footing.gd")
const Boss := preload("res://core/boss.gd")
const Bard := preload("res://sim/bard.gd") # only the shape of the pattern: the page and the server must agree
const Druid := preload("res://sim/druid.gd") # and of the druid's places, for the same reason
const Ranger := preload("res://sim/ranger.gd") # and of the thorns
const Forms := preload("res://core/forms.gd")
const Following := preload("res://core/pets.gd")
const Kin := preload("res://core/kin.gd")
const Wild := preload("res://view/wild.gd")
const Oath := preload("res://view/oath.gd")
const Wind := preload("res://view/wind.gd")
const Trail := preload("res://view/trail.gd")
const Surge := preload("res://view/surge.gd")
const SorcererView := preload("res://view/sorcerer_view.gd")
const WarlockView := preload("res://view/warlock_view.gd")
const KinView := preload("res://view/kin_view.gd")
const SituationsView := preload("res://view/situations_view.gd")
const GearView := preload("res://view/gear_view.gd")
const Grimoire := preload("res://core/grimoire.gd")
const GrimoireView := preload("res://view/grimoire_view.gd")
const Hand := preload("res://core/hand.gd")
const HarpoonView := preload("res://view/harpoon_view.gd")
const LeapView := preload("res://view/leap_view.gd")
const HandView := preload("res://view/hand_view.gd")
const KeyedShots := preload("res://view/keyed_shots.gd")
const PetsView := preload("res://view/pets_view.gd")
const Situations := preload("res://core/situations.gd")
const Warlock := preload("res://core/pact.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Stocks := preload("res://core/stocks.gd")
const Sorcerer := preload("res://sim/sorcerer.gd") # only for the names of two spells
const WEAVE := preload("res://view/weave.gdshader")
const Flat := preload("res://view2d/world2d.gd")
const Shot2d := preload("res://view2d/shot2d.gd")
const Places2d := preload("res://view2d/places2d.gd")
const LivingBook := preload("res://view/living_book.gd")
const Flights := preload("res://view2d/flights2d.gd")
const Floats2d := preload("res://view2d/floats2d.gd")
const FlatCamera := preload("res://view2d/camera2d.gd")
const Ground := preload("res://view2d/ground2d.gd")
const Actor2d := preload("res://view2d/actor2d.gd")
const Pointer := preload("res://view2d/pointer2d.gd")
const Cursor := preload("res://view2d/cursor2d.gd")
const Far := preload("res://view2d/far2d.gd")
const Stances := preload("res://view2d/stances2d.gd")
const Pings := preload("res://view2d/pings2d.gd")
const Blow := preload("res://view2d/blow2d.gd")
const Dangers := preload("res://view2d/dangers2d.gd")
const Impacts := preload("res://view2d/impacts2d.gd")
const Effects := preload("res://view2d/effects2d.gd")
const Torches := preload("res://view2d/torches2d.gd")
const Props := preload("res://view2d/props2d.gd")

const PAWS := "Лапами не справиться: %s — вернуть свой облик"
## Why a hero eludes without having been told to, see sim/shelter.gd.
const SHELTERS := {
	"gone": "Связь потеряна: герой закрывается",
	"back": "Вы вернулись: герой закрывается, пока не шагнёте и не начнёте действовать",
	"words": "Вы пишете: герой закрывается, по вам бьют с помехой",
	"soon": "Вы пишете: герой закроется, если стоит, ничем не занят и действие готово",
}
## Work that takes time: what the others read in the log and what the hero reads meanwhile.
const WORKS := {
	"cut": ["режет верёвку…", "Режете верёвку…"], "pick": ["возится с замком…", "Возитесь с замком… не двигайтесь"],
	"key": ["открывает замок ключом…", "Открываете замок ключом… не двигайтесь"], "bolt": ["отодвигает засов…", "Отодвигаете засов… не двигайтесь"],
	"turn": ["разворачивает зеркало…", "Разворачиваете зеркало… не двигайтесь"], "sit": ["занят делом…", "Заняты делом… не двигайтесь"],
	"don": ["настраивается на магическую вещь…", "Настраиваетесь на вещь… не двигайтесь"],
	"wrest": ["вырывается…", "Вырываетесь… держите клавишу"],
	"mount": ["садится в седло…", "Садитесь в седло… не двигайтесь"], "dismount": ["слезает с седла…", "Слезаете с седла…"],
}
const CONC := {"breath": "Дыхание дракона", "dread": "Ужас", "bless": "Благословение", "faith": "Щит веры", "ice": "Ледяная полоса", "hypnotic": "Гипнотический узор",
	"entangle": "Цепкие корни", "storm": "Призыв молнии", "shining": "Сияющая кара",
	"haste": "Ускорение", "mark": "Метка охотника", "ensnare": "Цепкие лозы", "spikes": "Заросли шипов", "trackless": "Тихий шаг", "hex": "Сглаз", "darkness": "Тьма", "suggestion": "Внушение", "hold": "Удержание личности", "faerie": "Волшебный огонь", "enfeeble": "Луч слабости"}
const WEAVES := {"Ограждение": Color(0.55, 0.75, 1.0), "Вызов": Color(0.6, 0.95, 0.75), "Прорицание": Color(0.85, 0.85, 1.0), "Очарование": Color(1.0, 0.6, 0.85),
	"Воплощение": Color(1.0, 0.85, 0.5), "Иллюзия": Color(0.75, 0.6, 1.0), "Некромантия": Color(0.55, 0.85, 0.5), "Преобразование": Color(0.95, 0.75, 0.45)} # the light of a school of magic
const MENDERS := ["priest", "bard", "druid", "paladin", "ranger", "sorcerer"] # they have something for a friend under the crosshair
const UNHOLY := {"fiend": "исчадие", "undead": "нежить", "celestial": "небожитель"}

var main: Node
var client: Node
var master := false
var in_2d := false # the world is a flat picture, see view2d/; said before setup
var figures: Dictionary = {}

var _hud := Hud.new()
var _sfx := Sfx.new()
var _predictor := Predictor.new()
var _aiming := Aiming.new()
var _shots := KeyedShots.new()
var _controls := Controls.new()
var _die := Die.new()
var _ways: WaysView # dice or hands, as the player likes
var _thread := ThreadAsk.new(self) # one concentration at a time
var _living := LivingBook.new() # the wizard's book, see docs/2d/BOOK.md
var _games := GamesHost.new() # the small games, see docs/2d/GAMES.md
var _magic := SorcererView.new()
var _abyss := WarlockView.new()
var _blood := KinView.new()
var _deeds := SituationsView.new()
var _gear := GearView.new()
var _tome := GrimoireView.new()
var _pets := PetsView.new()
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
var _head := 1.75 # the height the camera looks over, sliding when the body changes
var _distance := 3.6
var _shoulder := 0.55
var _gm_focus := Vector3(0, 0, 1)
var _gm_yaw := 0.0
var _gm_height := 15.0
var _epoch := -1
var _snap_age := 0.0
var _told_at := 0 # the tick of the last snapshot
var _aim := {"target": 0, "ally": 0, "rope": false, "brace": "", "aim": Vector3.ZERO, "blocked": false}
var _host_info: Dictionary = {}
var _body_id := 0 # the monster the master controls
var _summary: Dictionary = {} # data of the last result event
var _about := "" # object of the proposal being typed
var _about_whom := 0 # and the foe under the crosshair
var _first := false # the camera sits in the hero's eyes
var _welcomed := false
var _meter: Label # F3: frame times, for measuring on real hardware
var _frames := PackedFloat32Array()
var _stage: Dictionary = {}
var _marker := Marker.new()
var _shown: Dictionary = {} # what the marker says: {"aim", "reason", "note"}
var practice: Node # the lessons, when this is the practice yard
var _spoken := Spoken.new()
var _focus_wait := 0.0
var _said := ["", 0] # the last spell cast by voice and when: a click on top of it is the same wish
var _chatting := false
var _shake := 0.0
var _floats: Floats
var _tools_at := Vector3.INF
var world2d: Flat # only when `in_2d`, and so is what follows
var pointer: Pointer
var far: Far
var pings: Pings
var blow: Blow
var aimed: Shot2d
var places: Places2d
var flights: Flights
var dangers: Dangers
var at_hand := AtHand.new(self)
var ring := Ring.new(self) # of all actions
var stances: Stances
var impacts: Impacts
var effects: Effects
var torches: Torches
var _follower: FlatCamera
var _steers := false # see _has_mouse()
var _led := false # the same as it was told to the pointer, only in the flat picture


## host_info is filled only for the master of a local room: {"invite", "code", "port"}.
func setup(main_node: Node, client_node: Node, host_info: Dictionary) -> void:
	main = main_node
	client = client_node
	_host_info = host_info
	if in_2d:
		world2d = Flat.new()
		world2d.ground.add_child(Ground.new())
		world2d.ground.move_child(world2d.bodies, -1)
		add_child(world2d)
		_follower = FlatCamera.new(self)
		add_child(_follower)
		pointer = Pointer.new(self)
		add_child(pointer)
		far = Far.new(self)
		world2d.add_child(far)
		pings = Pings.new(self)
		world2d.add_child(pings)
		dangers = Dangers.new(self) # under all that is drawn for the player's own blow
		blow = Blow.new(self)
		world2d.add_child(blow)
		aimed = Shot2d.new(self)
		places = Places2d.new(self)
		world2d.add_child(aimed)
		stances = Stances.new(self)
		world2d.add_child(stances)
		world2d.add_child(Offer2d.new(self))
		flights = Flights.new(self)
		impacts = Impacts.new(self)
		effects = Effects.new(self)
	_floats = Floats2d.new(self) if in_2d else Floats.new()
	_build_world()
	add_child(_sfx)
	_hud.flat = in_2d
	add_child(_hud)
	add_child(_predictor)
	add_child(_marker)
	add_child(_floats)
	_floats.setup(figures, _camera)
	_aiming.setup(self)
	_shots.setup(self)
	_controls.setup(self)
	_games.view = self
	_hud.add_child(_games)
	_ways = WaysView.new(self)
	_hud.add_child(_die)
	add_child(_spoken)
	_spoken.setup(self)
	add_child(_living)
	_hud.add_child(ring)
	_living.setup(self)
	add_child(_magic)
	_magic.setup(self, _hud)
	add_child(_blood)
	_blood.setup(self)
	add_child(_deeds)
	_deeds.setup(self)
	add_child(_gear)
	_gear.setup(self)
	add_child(_tome)
	_tome.setup(self)
	add_child(_pets)
	_pets.setup(self)
	add_child(_abyss)
	_abyss.setup(self, _hud)
	client.welcomed.connect(_on_welcomed)
	client.snapshot_received.connect(_on_snapshot)
	client.event_received.connect(_on_event)
	client.command_answered.connect(func(ok: bool, reason: String) -> void:
		if not ok:
			_hud.toast(Settings.spelled(reason))
			_sfx.play("deny"))


func _on_welcomed(seat: int) -> void:
	if _welcomed: # a loaded game may move a hero to another seat
		_epoch = -1 # rebuild the figures so the right one is "mine"
		return
	_welcomed = true
	master = seat == 0
	_hud.setup(master)
	_hud.action.connect(_on_action)
	_hud.ruling.connect(func(kind: String, data: Dictionary) -> void:
		if kind == "spawn" and data["place"] == -2:
			data = data.merged({"at": _gm_focus})
		if kind == "grant" and data["seat"] == 0:
			data = data.merged({"at": _gm_focus})
		client.send_command(kind, data))
	_hud.preview.connect(func(point: Vector3) -> void: _gm_focus = point)
	_hud.proposed.connect(_on_proposed)
	if master and not _host_info.is_empty():
		_hud.show_invite(_host_info["invite"], _host_info["code"], main.local_addresses(), _host_info["port"])
	if not master:
		_capture(true)


func _on_proposed(text: String) -> void:
	_capture(_controls_body())
	var spell: String = "" if _chatting else _hud.asked_spell
	if text.strip_edges() != "" or spell != "":
		if _chatting:
			client.send_command("chat", {"text": text})
		else:
			client.send_command("propose", {"about": _about, "text": text, "spell": spell, "target": _about_whom})
	_chatting = false


## What a body is shown by; the rest of view/ does not know which of the two it is.
func new_figure() -> Body:
	return Actor2d.new(world2d) if in_2d else Figure.new()


func _build_world() -> void:
	add_child(_arena)
	_arena.build() # static colliders also serve the camera and aiming rays
	_scenery.new_figure = new_figure
	add_child(_scenery)
	_stage = Stage.light(self)
	Stage.open_sky(_stage)
	var decor := Decor.new()
	add_child(decor)
	decor.build()
	if in_2d:
		torches = Torches.new(decor.lamps)
		world2d.ground.add_child(torches)
		world2d.ground.move_child(torches, 1)
		var ground: Ground = world2d.ground.get_child(0)
		ground.add_child(Props.new(self, decor.things, decor.lamps, ground.land, ground.corner(), torches))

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
	_camera.fov = Settings.read("fov")
	add_child(_camera)
	_camera.current = true


## Gives the mouse to the hero, or back to the panels.
func _capture(on: bool) -> void:
	_steers = on
	if world2d == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	else:
		_hand_over()


## In the flat picture the hero's mouse is a pointer that everybody sees and that does not leave the window. Called every frame too: a
## page may be opened and shut by itself.
func _hand_over() -> void:
	if _led == _has_mouse():
		return
	_led = not _led
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED if _led else Input.MOUSE_MODE_VISIBLE
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if _led else Input.CURSOR_ARROW)
	pointer.handed()


## Whether the mouse is the hero's now, not the panels'. In the flat picture any page that is open has it, a click beside the page or not.
func _has_mouse() -> bool:
	return _steers and not _page_open() if world2d != null else Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _page_open() -> bool:
	return _hud.wants_mouse() or _gear.panel.visible or _tome.open()


## Where a place of the world is in the window, INF when it is behind the camera.
## Where a small game about this body opens: beside it, over it when there is room, and never on top of it.
func _place_of_game(figure: Node3D) -> Vector2:
	var at := to_screen(figure.position)
	var window := get_viewport().get_visible_rect().size
	return Vector2(clampf(at.x, 0, window.x), at.y + (-190.0 if at.y > window.y * 0.45 else 150.0)) if at.is_finite() else window / 2 + Vector2(0, -170)


func to_screen(at: Vector3) -> Vector2:
	if world2d != null:
		return world2d.to_screen(at)
	return Vector2.INF if _camera.is_position_behind(at) else _camera.unproject_position(at)


func _my_id() -> int:
	return _body_id if master else int(client.seat)


func _is_foe(figure: Node) -> bool:
	return C.MONSTERS.has(figure.data.get("kind", "")) and not figure.data["dead"] and not figure.data["captured"]


func _my_state() -> Dictionary:
	var figure: Node = figures.get(_my_id())
	return figure.data if figure != null else {}


# --- server state ---------------------------------------------------------

static func _origin_of(state: Dictionary) -> String:
	return Kin.join(state.get("kin", ""), state.get("line", ""))


## Face, hair and colours; a beast wears only its fur.
func _guise_of(state: Dictionary) -> String:
	return str(client.faces.get(state["id"], {}).get("guise", "")) if state.get("form", "") == "" else ""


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
		var turned := false
		if figures.has(id) and (figures[id].look != Body.look_of(state["kind"], state.get("look", "")) or figures[id].form != state.get("form", "") or figures[id].origin != _origin_of(state) or figures[id].guise != _guise_of(state)):
			turned = figures[id].form != state.get("form", "")
			figures[id].queue_free() # other clothes in the waiting room, or another body altogether
			figures.erase(id)
		if not figures.has(id):
			var figure := new_figure()
			figure.own = not master and id == client.seat
			figure.build(state["kind"], state.get("look", ""), state.get("form", ""), _origin_of(state), _guise_of(state))
			figure.position = state["pos"]
			figure.rotation.y = state["yaw"]
			add_child(figure)
			figures[id] = figure
			if turned:
				figure.arrive()
				Wild.whirl(self, state["pos"], maxf(0.7, Forms.height(state)))
			elif figure.own:
				_yaw = state["yaw"]
		figures[id].glowing = state.get("lit", 0) > snap["tick"]
		figures[id].calm = maxi(state.get("patient", 0), state.get("eluding", 0)) > snap["tick"] or state.get("shelter", "soon") != "soon"
		figures[id].backs = C.MONSTERS.has(state["kind"]) and state["disengage"] > snap["tick"]
		figures[id].hunted = not master and client.seat in state.get("marked", [])
		var cursers: Array = state.get("cursed", [])
		figures[id].cursed_own = not master and client.seat in cursers
		var curser: int = 0 if cursers.is_empty() else client.seat if figures[id].cursed_own else int(cursers[0])
		figures[id].cursed = figures[curser].look if figures.has(curser) else ""
		var before: Vector3 = figures[id].data.get("pos", state["pos"])
		figures[id].apply(state)
		_lead(figures[id], before, snap["tick"] - _told_at)
		figures[id].led = snap["combat"] == Combat.NEW and C.MONSTERS.has(state["kind"])
		figures[id].show_will(Boss.is_one(snap["combat"], state["kind"]), Boss.will(snap["combat"], state["kind"], state.get("will_used", 0)))
		figures[id].busy = state["channel"] > snap["tick"]
		if id != _my_id():
			figures[id].focus = state.get("focus", false)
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
	_told_at = snap["tick"]
	_reconcile(snap)
	_ways.meet()
	if master:
		_hud.show_proposals(snap.get("proposals", []), float(snap["tick"]))
		_show_master(snap)


## On a slow line a foe that goes somewhere is shown a little further on its way: the server looks back to what the player saw for
## 0.2 s and no more, see core/hand.gd. before: where the last snapshot had it, so many ticks ago.
func _lead(figure: Node, before: Vector3, ticks: int) -> void:
	if not _is_foe(figure) or not figure.data["moving"] or figure.data["falling"] or Hand.ahead(_lag()) == 0.0:
		return
	var on := Hand.onward(before, figure.data["pos"], ticks, _lag())
	var middle: Vector3 = figure.data["pos"] + Vector3(0, 0.9, 0)
	if Landing.clear(get_world_3d().direct_space_state, middle, middle + on * 1.3): # not into a wall
		figure.target_pos += on


func _show_master(snap: Dictionary) -> void:
	var info: Dictionary = snap.get("gm", {})
	var foes: Array = []
	var heroes: Array = []
	var ids := figures.keys()
	ids.sort()
	for id: int in ids:
		var state: Dictionary = figures[id].data
		if not C.MONSTERS.has(state["kind"]):
			if C.HEROES.has(state["kind"]): # a hound answers to its owner only
				heroes.append([id, state["name"]])
			continue
		var out: bool = state["dead"] or state["captured"]
		var line := "%s %d/%d" % [state["name"], state["hp"], state["max_hp"]]
		if id == _body_id:
			line = "» " + line + " · вы"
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
			notes.append("%s%s: %s" % [state["name"], _condition(state, _estimated_tick()), doing])
	for id: int in ids: # heroes only when something is wrong with them
		var state: Dictionary = figures[id].data
		if not C.MONSTERS.has(state["kind"]) and not Conditions.present(state).is_empty():
			notes.append("%s%s" % [state["name"], _condition(state, _estimated_tick())])
	_hud.set_gm_info("\n".join(notes))
	var phase: String = snap["phase"]
	_hud.show_combat(snap["combat"], phase == "lobby")
	_hud.gm_buttons["start"].disabled = phase != "lobby"
	_hud.gm_buttons["start_mission"].disabled = phase != "lobby"
	_hud.gm_buttons["pause"].disabled = phase != "running"
	_hud.gm_buttons["release"].disabled = _body_id == 0 or not figures.has(shown)
	_hud.gm_buttons["release_cargo"].disabled = phase != "running" or snap["cargo"] != "intact"


## Predict only while the body can actually move; otherwise simply follow the server.
func _reconcile(snap: Dictionary) -> void:
	var figure: Node = figures.get(_my_id())
	var predict: bool = _controls_body() and figure != null and not snap["paused"] and snap["phase"] != "ended" \
		and figure.data["hp"] > 0 and not figure.data["dead"] and figure.data["flees"] <= snap["tick"] # terror moves the body, not the keys
	if not predict:
		_predictor.clear()
		if figure != null:
			figure.predicted = false
		return
	_predictor.reconcile(figure.data, snap["tick"], snap["you"]["seq"])
	figure.predicted = true


func _estimated_tick() -> float:
	return client.snap.get("tick", 0) + _snap_age * C.TPS


## How slow the line of this player is, in ticks, as the server has measured it and reckons with it.
func _lag() -> float:
	return Hand.lag(int(_mine_in_roster().get("ping", 0))) if _aiming.new_way() and not master else 0.0


## The tick a blow is waited for by, and a block and a roll are pressed by: ahead of the snapshots as far as the server does not wait.
func _blow_tick() -> float:
	return _estimated_tick() + Hand.lead(_lag())


## The arm of a foe comes down as its strip runs out, not when the server has told of the blow: on a slow line that is later. A blow that is put off, for
## somebody is being asked, has a new time, and the arm goes up again.
func _arms_fall() -> void:
	if not _aiming.new_way():
		return
	var tick := _blow_tick()
	for id: int in figures:
		var foe: Node3D = figures[id]
		var comes := int(foe.data.get("windup", 0))
		if comes == 0 or comes == absi(foe.fell) or not C.MONSTERS.has(foe.kind) or client.snap.get("mission", {}).get("hazards", []).any(func(hazard: Dictionary) -> bool: return hazard.get("owner", 0) == id and hazard["kind"] != "sector"):
			continue
		var left := (comes - tick) / C.TPS
		if foe.fell > 0 and foe.fallen() and left > 0.1:
			foe.fell = 0
			foe.windup(left)
		elif left <= foe.falls_for() and left > -0.5:
			foe.swing("", foe.data.get("side", ""), true)
			foe.fell = comes
			foe.fell_at = Time.get_ticks_msec()


## Own attacks animate on the press; the server's echo must not restart them.
## own_too: a blow that followed by itself, so nobody drew it when a key went down.
func _swing(actor: int, move := "", own_too := false, stroke := "") -> void:
	if figures.has(actor) and figures[actor].told(): # the arm has fallen already, by the strip
		return
	if figures.has(actor) and (own_too or not (actor == _my_id() and _predictor.active())):
		figures[actor].swing(move, stroke)


## What somebody is busy with, for the log (0) or for the one who does it (1).
## How long to hold the key against what holds the hero, or that it is held.
## A d20 the player has thrown, or one thrown against him, tumbles over his hero.
func _throws(actor: int, data: Dictionary) -> void:
	var me := _my_id()
	if data.has("face") and _aiming.new_way() and figures.has(me) and (actor == me or data["target"] is int and data["target"] == me):
		var at := to_screen(figures[me].position)
		if at.is_finite():
			_die.throw(data["face"], data["hit"], at + Vector2(-96, -72), actor != me, data.get("faces", []), int(data.get("sides", 0)))


func _held_fast(state: Dictionary, tick: float) -> String:
	if state["channel"] > tick and state["channel_kind"] == "wrest":
		return _working("wrest", 1)
	return "%s — держать %s: вырваться%s" % [Settings.key_name("use"), Hand.seconds(client.snap["wrest"]), " из хватки" if state["grappled"] != 0 else ""]


static func _working(what: String, for_whom: int) -> String:
	var kind := what.get_slice(":", 0)
	var deed: Dictionary = Situations.ALL.get(what.get_slice(":", 1), {}) if kind == "sit" else {}
	if deed.is_empty():
		return WORKS[kind][for_whom]
	return deed["doing"] if for_whom == 0 else str(deed["title"]) + "… не двигайтесь"


func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


## How a check came about, for the journal: the die, or how the small game went.
static func _thrown(data: Dictionary) -> String:
	return "руками: %s" % Hand.WORDS.get(data["grade"], "") if data.has("grade") else "%d %+d против СЛ %d" % [data["face"], data["bonus"], data["dc"]]


func _who(id: int) -> String:
	return str(figures[id].data["name"]) if figures.has(id) else "?"


## Why less or more has come through than the dice say.
func _hide(id: int, element: String) -> String:
	var stats: Dictionary = C.MONSTERS.get(figures[id].kind, {}) if figures.has(id) else {}
	if element in stats.get("immune", []):
		return " · неуязвимость"
	return " · сопротивление" if element in stats.get("resist", []) else " · уязвимость" if element in stats.get("vulnerable", []) else ""


func _dice(data: Dictionary) -> String:
	var text := HandView.told(data) if data.has("clean") else HandView.weighed(data) if data.has("chance") else "%d + %d = %d против КД %d · %s" % [data["face"], data["bonus"], data["face"] + data["bonus"], data["ac"],
		("крит" if data["crit"] else "попадание") if data["hit"] else "промах"]
	if data.has("stroke"):
		text = Hand.STROKES[data["stroke"]] + " · " + text
	if data.get("cover", 0) > 0:
		text += " (укрытие +%d)" % data["cover"]
	if data.has("guard"):
		text += " (защита кубиком +%d)" % data["guard"]
	if data.has("damage"):
		var faces := PackedStringArray()
		for face: int in data["faces"]:
			faces.append(str(face))
		if faces.is_empty(): # the scratch of a cat has no dice
			return text + " · урон %d" % data["damage"]
		text += " · %dd%d выпало %s" % [data["faces"].size(), data["sides"], "+".join(faces)]
		if data["damage_bonus"] != 0:
			text += " + %d" % data["damage_bonus"]
		text += (" · урон %d" if data.has("clean") or data.has("chance") else " = %d") % data["damage"]
	return text


## A wave, the light or the cargo has come down. In the old way they were saved from with a d20: rolled is the first line then, saved
## the word for a good save.
func _struck(what: String, data: Dictionary, rolled: String, saved: String) -> void:
	if not data.has("dc"):
		for line in HandView.stayed(what, data, _who):
			_hud.add_log(line)
	else:
		_hud.add_log(rolled % [data["total"], data["dc"]])
	for victim: Dictionary in data["victims"]:
		if data.has("dc"):
			_hud.add_log("  %s: %s%s · -%d" % [_who(victim["actor"]), HandView.thrown(victim), saved if victim["saved"] else "полный урон", victim["damage"]])
		if victim["damage"] > 0:
			_float_text(victim["actor"], "-%d" % victim["damage"], Color(1.0, 0.35, 0.3))
			if figures.has(victim["actor"]):
				figures[victim["actor"]].flinch()


func _float_text(id: int, text: String, color: Color, at := Vector3.ZERO, size := 72) -> void:
	_floats.say(id, text, color, at, size)


## One word over the target: what stopped the blow, or how much it hurt.
func _verdict(data: Dictionary) -> Array:
	if data.has("clean"):
		return HandView.verdict(data)
	if data["hit"]:
		if data["crit"]:
			return ["КРИТ -%d" % data["damage"], Color(1.0, 0.8, 0.2), 104]
		return ["-%d" % data["damage"], Color(1.0, 0.35, 0.3), 72]
	if data.has("chance"): # only a reflection stops such a blow, and "grim_guard" has said so
		return ["", Color.WHITE, 64]
	var total: int = data["face"] + data["bonus"]
	if data.get("cover", 0) > 0 and data["face"] != 1 and total >= data["ac"] - data["cover"]:
		return ["укрытие", Color(0.7, 0.85, 0.7), 64]
	if data["face"] == 1 or total < 10:
		return ["мимо", Color(0.75, 0.8, 0.85), 64]
	return ["броня", Color(0.85, 0.9, 1.0), 64]


func _jolt(at: Vector3, strength: float) -> void:
	if Settings.read("shake") and _controls_body():
		strength *= clampf(1.0 - _camera.global_position.distance_to(at) / 25.0, 0.0, 1.0)
		if impacts != null:
			impacts.shake(strength)
		else:
			_shake = maxf(_shake, strength)


## Events arrive once each, so sounds and animations never double.
func _on_event(event: Dictionary) -> void:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	if flights != null:
		flights.tell(event)
		impacts.tell(event)
		effects.tell(event, impacts.late())
	if _magic.on_event(event) or _abyss.on_event(event) or _blood.on_event(event) or _deeds.on_event(event) or _gear.on_event(event) or _tome.on_event(event) or _pets.on_event(event):
		return
	match event["kind"]:
		"join":
			_hud.add_log("В игру входит %s" % data["name"])
		"phase":
			_hud.add_log("Сцена началась" if data["phase"] == "running" else "Комната ожидания")
		"pause":
			_hud.add_log("Пауза" if data["paused"] else "Игра продолжается")
		"windup", "aim", "wave_warning", "leap", "harpoon_warning":
			if figures.has(actor):
				figures[actor].windup(maxf(0.2, (float(data["until"]) - float(event["tick"])) / C.TPS))
				_float_text(actor, "!", Color(1.0, 0.4, 0.2))
			_sfx.play("wave" if event["kind"] == "wave_warning" else "swing")
			if event["kind"] == "wave_warning":
				_hud.add_log("Смотритель поднимает волну — уйдите с полосы или встаньте за колонну")
			elif event["kind"] == "harpoon_warning":
				_hud.add_log("%s бросает %s — шаг в сторону с узкой полосы" % [_who(actor), HarpoonView.word(figures[actor].kind if figures.has(actor) else "keeper")])
		"harpoon":
			var chain := HarpoonView.chain(data["from"], data["to"])
			add_child(chain)
			get_tree().create_timer(HarpoonView.LASTS).timeout.connect(chain.queue_free)
			_swing(actor)
			_sfx.play("chain")
		"hauled":
			_hud.add_log("Гарпун подтянул: %s, на %.1f м" % [_who(actor), data["far"]])
		"attack":
			_throws(actor, data)
			var move: String = data.get("move", "")
			var smite: Dictionary = data.get("smite", {})
			var extras_first := ""
			if data["weapon"] == Following.SKELETON["bow"] and figures.has(actor) and figures[actor].kind == "skeleton":
				move = "shoot"
			if move == "" and data["weapon"] in [Arms.ALL["shortsword"]["name"], Arms.ALL["scimitar"]["name"]] and figures.has(actor) and figures[actor].kind == "ranger":
				move = "curved" # at the rope or a lock
			if data["weapon"] in Sorcerer.NAMES.values(): # the hands have already moved, see "burst" and "orb"
				if data.has("first") and data["faces"].size() > data["first"]:
					extras_first = " · восьмёрки: ещё %dd8" % (data["faces"].size() - data["first"])
			elif data["weapon"] in [Warlock.VOLLEYS["blast"]["name"], Warlock.VOLLEYS["rays"]["name"]]:
				pass # see "ray"
			elif GrimoireView.cast_already(data["weapon"]): # see "grimoire"
				_tome.strike(actor, data["weapon"], int(str(data["target"])) if str(data["target"]).is_valid_int() else 0)
			elif smite.is_empty():
				_swing(actor, move, data.get("series", false), data.get("stroke", ""))
			elif figures.has(actor):
				figures[actor].smite(smite["kind"], data.get("stroke", ""))
			var rope: bool = str(data["target"]) == "rope"
			var lock: bool = str(data["target"]) == "brace"
			var target_name := "верёвка" if rope else (str(Map.BRACES[data["brace"]]["name"]) if lock else _who(data["target"]))
			var extras := extras_first
			if data.get("bless", 0) > 0:
				extras += " · благословение +%d" % data["bless"]
			if data.has("sneak"):
				extras += " · скрытая атака"
			if data.has("might"): # the keeper against a party of this size
				extras += " · урон ×%s" % String.num(data["might"] / 100.0, 1).replace(".", ",")
			if data.get("dodged", false):
				extras += " · уклонение: половина"
			if data.has("colossus"):
				extras += " · Убийца колоссов +%dd8" % data["colossus"].size()
			if data.has("mark"):
				extras += " · метка +%dd6" % data["mark"].size()
			if data.has("frenzy"):
				extras += " · исступление +%dd6" % data["frenzy"].size()
			if data.get("resisted", false):
				extras += " · сопротивление: половина" if data["damage"] > 0 else " · неуязвимость: урона нет"
			if data.get("exposed", false):
				extras += " · уязвимость: вдвое"
			if data.get("deflected", 0) > 0:
				extras += " · отведено %d" % data["deflected"]
			extras += WarlockView.extras(data) + KinView.extras(data) + GrimoireView.extras(data)
			if not smite.is_empty():
				extras += " · %s (%s): %dd%d = %d" % [C.SMITES[smite["kind"]]["name"], "даром" if smite["free"] else ["", "I", "II"][smite["circle"]], smite["faces"].size(), C.SMITES[smite["kind"]]["die"], smite["damage"]]
			_hud.add_log("%s » %s · %s · %s%s" % [_who(actor), target_name, data["weapon"], _dice(data), extras])
			var target: int = 0 if rope or lock else data["target"]
			var spot: Vector3 = Map.BRACES[data["brace"]]["point"] if lock else C.ROPE_POINT
			var fist: bool = move != "" and move not in ["straight", "curved"]
			if data["hit"]:
				_sfx.play("oath_smite" if not smite.is_empty() else "monk_foot" if move == "kick" else "monk_fist" if fist else "trail_blade" if move != "" else "hit")
				if not smite.is_empty() and figures.has(target):
					var rays := Oath.burst(figures[target].position + Vector3(0, 1.25, 0), figures[actor].position if figures.has(actor) else Vector3.ZERO, float(C.MONSTERS.get(figures[target].kind, {}).get("radius", C.ACTOR_RADIUS)), smite["kind"], data["crit"])
					add_child(rays)
					Oath.spread(rays, (1.35 if data["crit"] else 1.0) * (1.0 if Settings.read("flashes") else 0.5) * (0.55 if _first and actor == _my_id() else 1.0))
				if fist and figures.has(actor):
					var struck: Vector3 = figures[target].position + Vector3(0, 1.15, 0) if figures.has(target) else spot
					add_child(Wind.hit(struck, figures[actor].position, Color(1.0, 0.86, 0.5) if data["crit"] else Wind.AIR, 0.75 if move == "kick" else 0.55))
				if figures.has(target):
					figures[target].flinch()
				if target != 0 and target == _my_id():
					_jolt(_camera.global_position, 0.5)
			else:
				_sfx.play("swing" if _verdict(data)[0] == "мимо" else "block")
			var word := _verdict(data)
			if figures.has(target):
				figures[target].met("hit" if data["hit"] else "miss" if word[0] == "мимо" else "armor", figures[actor if figures.has(actor) else target].position)
			if word[0] != "":
				_float_text(target, word[0], word[1], spot + Vector3(0, 0.6, 0), word[2])
		"whiff":
			_swing(actor, data.get("move", ""), data.get("series", false), data.get("stroke", ""))
			if actor == _my_id():
				_hud.toast(("Удар шквала ушёл в воздух" if data.get("series", false) else "Не достали: подойдите ближе") if data.get("move", "") != "" else "Клинок не достал: подойдите ближе")
			elif _aiming.new_way() and not data.get("met", false) and figures.has(actor) and C.MONSTERS.has(figures[actor].kind): # getting away is all there is against a foe
				_float_text(actor, "мимо", Color(0.75, 0.8, 0.85), Vector3.ZERO, 64)
			_sfx.play("swing")
		"block":
			if figures.has(actor) and not (actor == _my_id() and _predictor.active()): # one's own has moved on the press
				figures[actor].block()
		"blocked":
			if data["kept"]:
				_hud.add_log("%s » %s · %s" % [_who(data["source"]), _who(actor), HandView.blocked(data)])
				_float_text(actor, "ВСТРЕЧНЫЙ БЛОК" if data.get("counter", false) else "БЛОК", Color(0.45, 0.95, 0.6), Vector3.ZERO, 84)
				if figures.has(actor):
					figures[actor].block()
					figures[actor].met("block", figures[data["source"] if figures.has(data["source"]) else actor].position)
				if figures.has(data["source"]):
					figures[data["source"]].flinch()
				_sfx.play("block")
			else:
				_hud.toast(HandView.blocked(data))
		"slipped":
			_hud.add_log("%s » %s · перекат: мимо" % [("Груз" if data["kind"] == "cargo" else "Луч фонаря") if data["source"] == 0 else _who(data["source"]), _who(actor)])
			_float_text(actor, "УВОРОТ", Color(0.45, 0.95, 0.6), Vector3.ZERO, 84)
			_sfx.play("swing")
		"sprint":
			_hud.add_log("%s: рывок на %s" % [_who(actor), Clock.HALF_ROUND])
		"withdraw":
			_hud.add_log("%s отходит: %s вслед не ударят" % [_who(actor), Clock.HALF_ROUND])
			if not (figures.has(actor) and C.MONSTERS.has(figures[actor].kind)): # a foe has it over its name, see sense_mark.gd
				_float_text(actor, "отход", Wind.AIR)
		"aid":
			var foe: bool = figures.has(data["target"]) and C.MONSTERS.has(figures[data["target"]].kind)
			if figures.has(actor) and foe:
				figures[actor].shove()
			_hud.add_log(("%s отвлекает · %s: следующий удар товарища с преимуществом" if foe else "%s помогает · %s: следующий удар с преимуществом") % [_who(actor), _who(data["target"])])
			_float_text(data["target"], "отвлечён" if foe else "помощь", Color(1.0, 0.85, 0.5))
		"fizzle":
			if figures.has(actor):
				figures[actor].cast()
			_hud.add_log("%s · %s: жест сорвался, ход потрачен, ячейка цела" % [_who(actor), Abilities.ALL[data["spell"]]["name"]])
			_float_text(actor, "СРЫВ", Color(0.85, 0.55, 0.5))
			_sfx.play("deny")
		"elude":
			_hud.add_log("%s уклоняется: %s по нему бьют с помехой" % [_who(actor), Clock.ROUND])
			_float_text(actor, "уклонение", Wind.AIR)
		"elude_over":
			_hud.add_log("%s больше не уклоняется: %s" % [_who(actor), "держат на месте" if data["why"] == "held" else "начинает действовать"])
			if actor == _my_id():
				_hud.toast("Уклонение кончилось: " + ("вас держат" if data["why"] == "held" else "вы сами начали действовать"))
		"bolt":
			_bolt(data["from"], data["to"])
			_swing(actor)
			_sfx.play("fire")
		"wall":
			var scorch := Arena.box_mesh(Vector3(0.18, 0.18, 0.18), Color(0.08, 0.05, 0.04), data["at"])
			add_child(scorch)
			get_tree().create_timer(6.0).timeout.connect(scorch.queue_free)
			_float_text(0, "преграда", Color(0.75, 0.75, 0.7), data["at"] + Vector3(0, 0.3, 0), 56)
			_hud.add_log("Выстрел попал в преграду")
		"shove":
			if figures.has(actor):
				figures[actor].shove()
			var outcome := "устоял" if data["saved"] else ("сбит с ног" if data["knock"] else "отброшен на 1,5 м")
			_hud.add_log("%s толкает · %s: спасбросок %s %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["ability"], data["face"], data["bonus"], data["dc"], outcome])
			_float_text(data["target"], outcome, Color(1.0, 0.85, 0.5))
			_sfx.play("block" if data["saved"] else "hit")
		"check":
			_hud.add_log("%s · %s %s · %s%s" % [_who(actor), data["skill"], _thrown(data), "успех" if data["success"] else "провал", _deeds.manner(data)])
		"cutting":
			_hud.add_log("%s режет верёвку…" % _who(actor))
		"rope_cut":
			_hud.add_log("Верёвка порвана. Груз падает!")
			_sfx.play("snap")
			_sfx.play("warning")
		"cargo_hit":
			_sfx.play("crash")
			_jolt(C.CARGO_CENTER, 1.0)
			_struck("Груз", data, "Груз ударил: 3d6 = %d, спасбросок ЛОВ СЛ %d", "половина")
		"down":
			if figures.has(actor) and figures[actor].kind == "hound":
				_hud.add_log("%s лежит без сил: перевязать может любой" % _who(actor))
				_sfx.play("trail_whine")
			else:
				_hud.add_log("%s падает без сознания" % _who(actor))
		"death":
			_hud.add_log("%s выбывает" % _who(actor))
		"death_save":
			_hud.add_log("%s · спасбросок от смерти: %s · успехи %d, провалы %d" % [_who(actor), str(data["face"]) if data.has("face") else Hand.WORDS.get(data.get("grade", ""), ""), data["successes"], data["failures"]])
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
			_hud.toast("Новая запись в журнале (%s)" % Settings.key_name("sheet"))
		"stage":
			var place: String = data["stage"]
			if master:
				_gm_focus = {"pier": Vector3(-18, 0, 0), "yard": Vector3(0, 0, 1)}.get(place, Map.GALLERY)
			_hud.add_log({"pier": "Причал. Механик ждёт с находкой", "yard": "Двор маяка: дозор не спит"}.get(place, "Галерея маяка"))
		"working":
			_hud.add_log("%s %s" % [_who(actor), _working(str(data["what"]), 0)])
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
			_hud.add_log("Удар колокола: до третьего звона " + Clock.span(C.FINALE_TICKS))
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
			_sfx.play("fire" if light else "crash")
			_jolt(_camera.global_position, 0.6)
			_struck("Луч" if light else "Волна", data, ("Луч" if light else "Волна") + ": урон %d, спасбросок ЛОВ СЛ %d", "уклонение" if light else "половина")
		"arrow", "shot":
			add_child(Trail.arrow(data["from"], data["to"]))
			_swing(actor, "shoot" if figures.has(actor) and figures[actor].kind == "skeleton" else "")
			_sfx.play("trail_bow")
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
		"feel":
			_hud.add_log("Короткие игры: %s%s" % ["каждому как он выбрал" if data.get("value") not in Ease.FEELS else Ease.FEEL_NAMES[data["value"]], "" if data.get("shaky", true) else "; удар руку не сбивает"])
		"slip":
			var slip: Array = Arms.ALL.get(data.get("arm", ""), {}).get("slip", ["", 0, "срыв"])
			_hud.add_log("%s: %s" % [_who(actor), slip[2]])
			_float_text(actor, slip[2], Color(0.85, 0.6, 0.5))
		"table":
			_hud.add_log("Правило стола: %s" % str(Ways.TABLES.get(data["value"], "")).to_lower())
			_hud.toast("Правило мастера: %s" % str(Ways.TABLES.get(data["value"], "")).to_lower())
		"combat":
			_hud.add_log("Мастер выбрал. " + Settings.spelled(Combat.title(data["value"])))
		"link":
			_hud.add_log(("%s: связь потеряна, герой закрывается, враги его не выбирают" if _aiming.new_way() else "%s: связь потеряна, герой остаётся в мире") % _who(actor) if data["lost"] else "%s снова в игре" % _who(actor))
		"reaction":
			if figures.has(actor):
				figures[actor].defend()
			_hud.add_log("Реакция: %s %s" % [_who(actor), data["what"]])
			_float_text(actor, "!R", Color(0.55, 0.9, 1.0))
			_sfx.play("monk_parry" if data["what"] == "отводит удар" else "block")
		"heal":
			var sung: bool = figures.has(actor) and figures[actor].kind == "bard" and data["what"] == "Лечащее слово"
			if sung:
				figures[actor].strum()
				_notes(actor, data["target"], Color(0.5, 1.0, 0.65), 3)
			elif figures.has(actor) and data["what"] != "Дары земли": # the gesture was made when the flowers came up
				figures[actor].cast({"druid": "sow", "ranger": "lay"}.get(figures[actor].kind, "") if data["what"] != "Перевязка" else "lay")
			_hud.add_log("%s · %s » %s: +%d HP" % [_who(actor), data["what"], _who(data["target"]), data["amount"]])
			if data["amount"] > 0:
				_float_text(data["target"], "+%d" % data["amount"], Color(0.45, 1.0, 0.55))
			_sfx.play("song_heal" if sung else "heal")
		"surge":
			_hud.add_log("%s: всплеск действий" % _who(actor))
			_float_text(actor, "Всплеск!", Color(1.0, 0.8, 0.3))
		"rage":
			if figures.has(actor):
				figures[actor].roar()
			_hud.add_log("%s впадает в ярость: урон +2, удары оружия вполовину слабее" % _who(actor))
			_float_text(actor, "Ярость!", Color(1.0, 0.35, 0.2))
			_sfx.play("roar")
		"rage_end":
			_hud.add_log("%s остывает: ярость прошла" % _who(actor))
		"hatchet":
			if figures.has(actor):
				figures[actor].hurl()
			_bolt(data["from"], data["to"], Color(0.75, 0.8, 0.85), 0.6)
			_sfx.play("swing")
		"dagger":
			if figures.has(actor):
				figures[actor].hurl()
			_bolt(data["from"], data["to"], Color(0.8, 0.86, 0.9), 0.6)
			_sfx.play("swing")
		"flurry":
			_hud.add_log("%s: %s" % [_who(actor), "шквал ударов" if data["blows"] == 2 else "ещё один удар"])
		"open_hand":
			var style: String = data["style"]
			var effect: String = "ответный удар невозможен" if style == "addle" else "устоял" if data["saved"] else {"topple": "сбит с ног", "push": "отброшен"}[style]
			_hud.add_log("%s » %s · Открытая ладонь%s · %s" % [_who(actor), _who(data["target"]),
				"" if style == "addle" else ": спасбросок %s %d + %d против СЛ %d" % [data["ability"], data["face"], data["bonus"], data["dc"]], effect])
			_float_text(data["target"], "сбит с толку" if style == "addle" else effect, Color(1.0, 0.85, 0.5))
		"will":
			_hud.add_log("%s: воля босса — провал спасброска стал успехом, %s. Осталось %d из %d" % [_who(actor), {"fall": "он устоял на ногах", "act": "он не поддался"}[data["what"]], data["left"], Hand.BOSS_WILL])
			_float_text(actor, "воля! осталось %d" % data["left"], Color(1.0, 0.85, 0.35))
			_sfx.play("block")
		"stun_try":
			_hud.add_log("%s » %s · Оглушающий удар · спасбросок %s %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["ability"], data["face"], data["bonus"], data["dc"],
				"замедлен, следующий удар по нему с преимуществом" if data["saved"] else "оглушён"])
			_float_text(data["target"], "замедлен" if data["saved"] else "оглушён!", Color(1.0, 0.88, 0.35))
			if figures.has(data["target"]):
				_burst(figures[data["target"]].position + Vector3(0, 1.5, 0), 0.5 if data["saved"] else 0.9, Color(1.0, 0.88, 0.4))
			_sfx.play("block" if data["saved"] else "monk_stun")
		"wind_step":
			if figures.has(actor):
				figures[actor].glide()
				add_child(Wind.gust(figures[actor].position, figures[actor].rotation.y))
			_hud.add_log("%s: Шаг ветра%s" % [_who(actor), ", уходит без ответа" if data["clean"] else ""])
			_sfx.play("monk_step")
		"patience":
			_hud.add_log("%s: Терпеливая защита · %s" % [_who(actor), "по нему бьют с помехой " + Clock.ROUND + ", уйти можно без ответа" if data["full"] else "уйти можно без ответа"])
			_float_text(actor, "защита" if data["full"] else "отход", Wind.AIR)
			_sfx.play("monk_breath")
		"renewed":
			if figures.has(actor):
				add_child(Wind.breath(figures[actor].position))
			_hud.add_log("%s собирается с духом: сосредоточение полное" % _who(actor))
			_sfx.play("monk_breath")
		"give_back":
			if figures.has(actor) and figures.has(data["target"]):
				var hand: Vector3 = figures[actor].position + Vector3(0, 1.3, 0)
				var chest: Vector3 = figures[data["target"]].position + Vector3(0, 1.2, 0)
				if data["ranged"]:
					_bolt(hand, chest, Color(0.85, 0.8, 0.65), 0.6)
				add_child(Wind.hit(chest, hand, Wind.AIR, 0.6))
				if not data["saved"]:
					figures[data["target"]].flinch()
			_hud.add_log("%s возвращает %s » %s · спасбросок %s %d + %d против СЛ %d · %s" % [_who(actor), "выстрел" if data["ranged"] else "удар", _who(data["target"]), data["ability"], data["face"], data["bonus"], data["dc"],
				"увернулся" if data["saved"] else "урон %d" % data["damage"]])
			_float_text(data["target"], "увернулся" if data["saved"] else "-%d" % data["damage"], Color(0.75, 0.95, 1.0))
			_sfx.play("swing" if data["saved"] else "monk_fist")
		"cunning":
			_hud.add_log("%s: %s на %s" % [_who(actor), "рывок" if data["dash"] else "отход", Clock.HALF_ROUND])
		"swap":
			_hud.add_log("%s берёт %s" % [_who(actor), "лук" if data["weapon"] == "bow" else "короткий меч"])
		"stowed":
			_hud.add_log("%s убирает булаву, освобождая руку" % _who(actor))
		"hide":
			_hud.add_log("%s прячется · Скрытность %d + %d против %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "успех" if data["success"] else "провал"] + Skills.rattle(data.get("mail", "")))
		"found":
			_hud.add_log("%s обнаружен" % _who(actor) if data["by"] != 0 else "%s выдаёт себя шумом" % _who(actor))
		"search":
			if master:
				_hud.add_log("%s ищет: %d + %d против %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "нашёл" if data["success"] else "не нашёл"])
		"flame":
			if figures.has(actor):
				figures[actor].cast()
			var spot: Vector3 = figures[data["target"]].position if figures.has(data["target"]) else Vector3.ZERO
			_burst(spot + Vector3(0, 1.0, 0), 0.8, Color(1.0, 0.95, 0.6))
			_hud.add_log("%s » %s · Священное пламя · спасбросок ЛОВ %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]),
				data["face"], data["bonus"], data["dc"], "устоял" if data["saved"] else "урон %d" % data["damage"]])
			_float_text(data["target"], "устоял" if data["saved"] else "-%d" % data["damage"], Color(1.0, 0.9, 0.5))
			_sfx.play("block" if data["saved"] else "fire")
		"spark":
			if figures.has(actor):
				figures[actor].cast()
			if figures.has(data["target"]):
				_burst(figures[data["target"]].position + Vector3(0, 1.0, 0), 0.9, Color(1.0, 0.95, 0.7))
			_hud.add_log("%s » %s · Божественная искра · спасбросок ТЕЛ %d + %d против СЛ %d · %s: -%d" % [_who(actor), _who(data["target"]),
				data["face"], data["bonus"], data["dc"], "половина" if data["saved"] else "полный урон", data["damage"]])
			_float_text(data["target"], "-%d" % data["damage"], Color(1.0, 0.9, 0.5))
			_sfx.play("fire")
		"missiles":
			_swing(actor)
			var darts := PackedStringArray()
			for face: int in data["faces"]:
				darts.append(str(face))
				if figures.has(data["target"]):
					_bolt(data["from"] + Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.4), randf_range(-0.4, 0.4)), figures[data["target"]].position + Vector3(0, 1.2, 0), Color(0.6, 0.75, 1.0), 2.0)
			if figures.has(data["target"]):
				figures[data["target"]].flinch()
			_hud.add_log("%s » %s · Волшебная стрела · %dd4 выпало %s + %d = %d" % [_who(actor), _who(data["target"]), data["faces"].size(), "+".join(darts), data["faces"].size(), data["damage"]])
			_float_text(data["target"], "-%d" % data["damage"], Color(0.7, 0.8, 1.0))
			_sfx.play("fire")
		"presses_on":
			_hud.add_log("%s: Тактический ум · %s" % [_who(actor), "дожал, дыхание потрачено" if data["success"] else "не помогло, дыхание цело"])
			if data["success"]:
				_float_text(actor, "ДОЖАЛ", Color(1.0, 0.8, 0.3))
		"tactical":
			_hud.add_log("%s: Тактический ум +%d = %d против СЛ %d · %s" % [_who(actor), data["extra"], data["total"], data["dc"], "успех, дыхание потрачено" if data["success"] else "не помогло, дыхание цело"])
			_float_text(actor, "+%d" % data["extra"], Color(1.0, 0.8, 0.3))
		"grip":
			_hud.add_log("%s: %s" % [_who(actor), "меч двумя руками, щит за спиной (КД −2)" if data["grip"] == "two" else "снова меч и щит"])
			_sfx.play("chain")
		"grapple":
			if figures.has(actor):
				figures[actor].shove()
			_hud.add_log("%s хватает · %s: спасбросок %s %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["ability"], data["face"], data["bonus"], data["dc"], "вывернулся" if data["saved"] else "схвачен"])
			_float_text(data["target"], "вывернулся" if data["saved"] else "схвачен", Color(1.0, 0.85, 0.5))
			_sfx.play("block" if data["saved"] else "hit")
		"escape":
			_hud.add_log("%s вырывается: %d + %d против СЛ %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "свободен" if data["success"] else "держат"])
		"trick":
			var move: String = {"trip": "подсечка", "withdraw": "отскок", "poison": "яд"}[data["trick"]]
			if data["trick"] == "withdraw":
				_hud.add_log("%s: отскок, уйти можно без ответа" % _who(actor))
			else:
				_hud.add_log("%s: %s · спасбросок %d + %d против СЛ %d · %s" % [_who(actor), move, data["face"], data["bonus"], data["dc"], "устоял" if data["saved"] else "подействовало"])
				_float_text(data["target"], "устоял" if data["saved"] else {"trip": "сбит с ног", "poison": "отравлен"}[data["trick"]], Color(0.8, 1.0, 0.5))
		"bardic":
			if figures.has(actor):
				figures[actor].strum()
				_notes(actor, data["target"], Color(1.0, 0.82, 0.35))
			_hud.add_log("%s вдохновляет: %s получает кость d%d" % [_who(actor), _who(data["target"]), C.BARDIC_DIE])
			_float_text(data["target"], "+ кость d%d" % C.BARDIC_DIE, Color(1.0, 0.85, 0.4))
			if data["target"] == _my_id():
				_hud.toast("У вас кость барда d%d: сама добавится к провалу%s. %s — приберечь" % [C.BARDIC_DIE, ", под волной — по R" if _aiming.new_way() else "", Settings.key_name("reserve")])
			_sfx.play("song_inspire")
		"bardic_slot":
			_hud.add_log("%s возвращает кость вдохновения за ячейку %s круга" % [_who(actor), ["I", "II", "III"][data["circle"] - 1]])
			_sfx.play("song_retort")
		"bardic_used":
			_hud.add_log("%s бросает кость барда: +%d, не хватало %d · %s" % [_who(actor), data["extra"], data["missing"], "получилось" if data["success"] else "мало"])
			_float_text(actor, "+%d" % data["extra"], Color(1.0, 0.82, 0.35))
			_sfx.play("bell" if data["success"] else "deny")
		"retort":
			_notes(actor, data["target"], Color(1.0, 0.5, 0.35), 2)
			_hud.add_log("%s: острое слово, %s −%d %s" % [_who(actor), _who(data["target"]), data["extra"], "к урону" if data["damage"] else "к точности · удар слабее" if data.has("weaker") else ("к броску · удар сбит" if data["success"] else "к броску · не помогло")])
			_float_text(data["target"], "−%d" % data["extra"], Color(1.0, 0.7, 0.45))
			_sfx.play("song_retort")
		"mock":
			_swing(actor)
			_notes(actor, data["target"], Color(0.95, 0.45, 0.4), 3)
			if figures.has(data["target"]) and not data["saved"]:
				figures[data["target"]].flinch()
			_hud.add_log("%s » %s · Злая насмешка · спасбросок МУД %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["face"], data["bonus"], data["dc"],
				"не слушает" if data["saved"] else "урон %d, следующий удар с помехой" % data["damage"]])
			_float_text(data["target"], "не слушает" if data["saved"] else "-%d" % data["damage"], Color(1.0, 0.6, 0.55))
			_sfx.play("song_mock")
		"whispers":
			if figures.has(actor):
				figures[actor].strum()
			_notes(actor, data["target"], Color(0.62, 0.45, 0.95), 5)
			if figures.has(data["target"]):
				figures[data["target"]].flinch()
			_hud.add_log("%s » %s · Шёпот разлада · спасбросок МУД %d + %d против СЛ %d · %s: -%d" % [_who(actor), _who(data["target"]), data["face"], data["bonus"], data["dc"],
				"половина" if data["saved"] else "полный урон", data["damage"]])
			_float_text(data["target"], "-%d" % data["damage"], Color(0.8, 0.65, 1.0))
			_sfx.play("song_whispers")
		"flees":
			_hud.add_log("%s бежит прочь" % _who(actor))
			_float_text(actor, "бежит!", Color(0.8, 0.65, 1.0))
		"pattern":
			if figures.has(actor):
				figures[actor].cast()
			_weave(data["at"], data["dir"])
			_hud.add_log("%s: Гипнотический узор, спасбросок МУД против СЛ %d" % [_who(actor), data["dc"]])
			for victim: Dictionary in data["victims"]:
				_hud.add_log("  %s: %s%s" % [_who(victim["actor"]), HandView.thrown(victim), "отводит глаза" if victim["saved"] else "смотрит на узор"])
				if victim["saved"]:
					_float_text(victim["actor"], "отводит глаза", Color(0.85, 0.85, 0.9))
			if data["victims"].is_empty():
				_hud.add_log("  Никто не смотрел на узор")
			_sfx.play("song_pattern")
		"wisp":
			_bolt(data["from"], data["to"], Color(0.8, 0.9, 1.0), 4.0)
			_burst(data["to"], 0.45, Color(0.8, 0.9, 1.0))
			_swing(actor)
			_sfx.play("wisp")
		"wild_slot":
			_hud.add_log("%s отдаёт ячейку %s круга за ещё один облик" % [_who(actor), ["I", "II", "III"][data["circle"] - 1]])
		"wild_shape": # the new figure comes with the snapshot, see _on_snapshot
			var beast: Dictionary = Forms.ALL[data["form"]]
			_hud.add_log("%s оборачивается: %s, +%d временных HP" % [_who(actor), str(beast["name"]).to_lower(), C.SHAPE_TEMP_HP])
			_float_text(actor, str(beast["name"]) + "!", Color(0.7, 0.95, 0.45))
			if actor == _my_id():
				_hud.toast("Вы — %s: %s. %s — вернуться" % [str(beast["name"]).to_lower(), "на бродячую кошку враги не смотрят, пока вы не ударите" if data["stray"] else str(beast["text"]), Settings.key_name("skill1")])
			_sfx.play("shape")
			_sfx.play({"wolf": "howl", "bear": "growl"}.get(data["form"], "meow"))
		"wild_end":
			_hud.add_log("%s %s" % [_who(actor), "теряет звериный облик" if data["forced"] else "возвращает свой облик"])
			_sfx.play("shape")
		"tripped":
			_hud.add_log("%s валит с ног: %s" % [_who(actor), _who(data["target"])])
			_float_text(data["target"], "сбит с ног", Color(1.0, 0.85, 0.5))
		"entangle":
			if figures.has(actor):
				figures[actor].cast("plant")
			_hud.add_log("%s: Цепкие корни, спасбросок СИЛ против СЛ %d" % [_who(actor), data["dc"]])
			for victim: Dictionary in data["victims"]:
				_hud.add_log("  %s: %s%s" % [_who(victim["actor"]), HandView.thrown(victim), "увернулся от корней" if victim["saved"] else "опутан"])
				if victim["saved"]:
					_float_text(victim["actor"], "увернулся", Color(0.85, 0.9, 0.75))
			if data["victims"].is_empty():
				_hud.add_log("  Корни никого не схватили, но идти по ним трудно")
			_sfx.play("roots")
		"struggle":
			_hud.add_log("%s рвёт " % _who(actor) + ("лозы" if data.get("spell", "") == "ensnare" else "корни") + ": %s · %s" % [_thrown(data), "свободен" if data["success"] else "держат"])
			_float_text(actor, "свободен" if data["success"] else "держат", Color(0.8, 0.95, 0.5))
			_sfx.play("snap" if data["success"] else "roots")
		"wrested":
			_hud.add_log("%s вырывается: %s" % [_who(actor), "из хватки, держал %s" % _who(data["target"]) if data["what"] == "grip" else {"entangle": "корни порваны", "ensnare": "лозы порваны", "web": "паутина порвана"}.get(data["what"], "путы порваны")])
			_float_text(actor, "свободен", Color(0.8, 0.95, 0.5))
			_sfx.play("snap")
		"spurred":
			_hud.add_log("%s: второе дыхание, рывок вдвое короче" % _who(actor))
			_float_text(actor, "рывок!", Color(1.0, 0.8, 0.3))
		"came_to":
			_hud.add_log("%s приходит в себя: страха больше не видно" % _who(actor))
			_float_text(actor, "опомнился", Color(0.85, 0.85, 0.9))
		"storm":
			_hud.add_log("%s собирает тучу: молнии бьют, пока её держат" % _who(actor))
		"lightning":
			if figures.has(actor):
				figures[actor].cast("summon")
			Wild.lightning(self, data["at"], Settings.read("flashes"))
			_jolt(data["at"], 0.7)
			_hud.add_log("%s: молния, 3d10 = %d" % [_who(actor), data["total"]])
			_sfx.play("thunder")
		"land":
			if figures.has(actor):
				figures[actor].cast("sow")
			Wild.gifts(self, data["at"])
			_hud.add_log("%s: Дары земли — шипы врагам, 2d6 = %d, цветы своим" % [_who(actor), data["total"]])
			_sfx.play("roots")
		"mark":
			if figures.has(actor):
				figures[actor].cast("point")
			_hud.add_log("%s: метка %s: %s" % [_who(actor), "переходит дальше" if data["moved"] else "охотника" + ("" if data["circle"] == 0 else " за ячейку %s круга" % ["I", "II", "III"][data["circle"] - 1]), _who(data["target"])])
			if actor == _my_id() and figures.has(data["target"]):
				_hud.add_log("Знание охотника: " + Ranger.lore(C.MONSTERS[figures[data["target"]].kind]))
			_float_text(data["target"], "метка", Trail.SIGN if actor == _my_id() else Trail.THEIRS)
			_sfx.play("trail_mark")
		"horde":
			_hud.add_log("%s: Сокрушитель орды, ещё один удар по соседу" % _who(actor))
		"snare":
			_hud.add_log("%s » %s · Цепкие лозы · спасбросок СИЛ %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["face"], data["bonus"], data["dc"], "стряхивает их" if data["saved"] else "опутан, 1d6 каждые " + Clock.ROUND])
			if data["saved"]:
				_float_text(data["target"], "стряхнул лозы", Color(0.85, 0.9, 0.75))
			_sfx.play("trail_vines")
		"spikes":
			if figures.has(actor):
				figures[actor].cast("sow")
			_hud.add_log("%s: Заросли шипов, 2d4 за каждые полтора метра пути" % _who(actor))
			_sfx.play("trail_spikes")
		"pricked":
			_hud.add_log("%s: %s, -%d" % [_who(actor), "лозы впиваются" if data.get("vines", false) else "шипы колют", data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(0.75, 0.9, 0.4))
			if figures.has(actor):
				figures[actor].flinch()
			_sfx.play("trail_vines" if data.get("vines", false) else "hit")
		"trackless":
			if figures.has(actor):
				figures[actor].cast("track")
				add_child(Trail.hush(figures[actor].position))
			_hud.add_log("%s: Тихий шаг, Скрытность всех в %d м +%d" % [_who(actor), C.TRACKLESS_RADIUS, C.TRACKLESS_BONUS])
			_sfx.play("trail_hush")
		"stride":
			if figures.has(actor):
				figures[actor].cast("lay")
			if figures.has(data["target"]):
				add_child(Wind.gust(figures[data["target"]].position, figures[data["target"]].rotation.y))
			_hud.add_log("%s: Скороход, %s идёт на треть быстрее" % [_who(actor), _who(data["target"])])
			_float_text(data["target"], "скороход", Wind.AIR)
			_sfx.play("monk_step")
		"tracks":
			if figures.has(actor):
				figures[actor].cast("track")
			if data["dc"] == 0:
				_hud.add_log("%s не находит здесь ничьих следов" % _who(actor))
				if actor == _my_id():
					_hud.toast("Свежих следов рядом нет")
				_sfx.play("deny")
			else:
				_hud.add_log("%s читает следы · Выживание %s · %s" % [_who(actor), _thrown(data), "успех" if data["success"] else "следы путаются"])
				for found: Dictionary in data["found"]:
					_hud.add_log("  " + str(found["what"]))
					add_child(Trail.prints(found["points"], figures[found["id"]].kind if figures.has(found["id"]) else ""))
				_sfx.play("trail_hush")
		"searing":
			_hud.add_log("%s горит: -%d" % [_who(actor), data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(1.0, 0.55, 0.2))
			_sfx.play("oath_burn")
		"searing_save":
			_hud.add_log("  %s: спасбросок ТЕЛ %d + %d против СЛ %d · %s" % [_who(actor), data["face"], data["bonus"], data["dc"], "огонь гаснет" if data["saved"] else "огонь держится"])
		"hallowed":
			if figures.has(actor):
				figures[actor].cast("salute")
			_hud.add_log("%s освящает меч: +%d к попаданию, урон светом там, где он больнее" % [_who(actor), C.BLADE_BONUS])
			_sfx.play("oath_hallow")
		"hallowed_end":
			_hud.add_log("%s: свет на мече гаснет" % _who(actor))
		"lay":
			if figures.has(actor):
				figures[actor].cast("lay")
			if figures.has(data["target"]):
				var warmth := Oath.warmth(figures[data["target"]].position)
				add_child(warmth)
				Oath.rise(warmth)
			_hud.add_log("%s · Наложение рук » %s: +%d HP%s · осталось %d" % [_who(actor), _who(data["target"]), data["amount"], ", яд снят" if data["cured"] else "", data["left"]])
			_float_text(data["target"], "+%d" % data["amount"] if data["amount"] > 0 else "яд снят", Color(0.45, 1.0, 0.55))
			_sfx.play("oath_lay")
		"command":
			if figures.has(actor):
				figures[actor].cast("bid")
			_hud.subtitle(_who(actor), "На колени!")
			_hud.add_log("%s » %s · Приказ «На колени!» · спасбросок МУД %d + %d против СЛ %d · %s" % [_who(actor), _who(data["target"]), data["face"], data["bonus"], data["dc"], "не подчинился" if data["saved"] else "падает и теряет ход"])
			if data["saved"]:
				_float_text(data["target"], "не подчинился", Color(0.85, 0.9, 0.75))
			_sfx.play("oath_command")
		"sense":
			_hud.toast("Чутьё: рядом ни нежити, ни исчадий" if data["found"].is_empty() else "Чутьё: %s" % ", ".join(PackedStringArray(data["found"].map(func(one: Array) -> String: return "%s — %s" % [_who(one[0]), UNHOLY[one[1]]]))))
			_sfx.play("oath_hallow")
		"shaken":
			if figures.has(actor):
				figures[actor].shove()
			_hud.add_log("%s расталкивает: %s приходит в себя" % [_who(actor), _who(data["target"])])
			_sfx.play("block")
		"afflicted":
			var condition: Dictionary = Conditions.SPELLS.get(data.get("spell", ""), Conditions.ALL[data["kind"]])
			var level := " %d" % data["level"] if data.has("level") else ""
			_hud.add_log("%s %s%s: %s" % [_who(actor), condition["name"], level, condition["text"]])
			_float_text(actor, condition["name"] + level, Color(0.85, 0.7, 1.0))
			if actor == _my_id():
				_hud.toast("Вы: %s" % condition["name"])
			_sfx.play("deny")
		"condition_end":
			if not data["still"]:
				_hud.add_log("%s: %s — прошло" % [_who(actor), str(Conditions.ALL[data["kind"]]["noun"]).to_lower()])
		"key":
			_hud.add_log("%s снимает со стража связку ключей: замки откроются без проверки" % _who(actor))
			_sfx.play("chain")
		"rest":
			_hud.add_log("Короткий отдых")
			for line: Dictionary in data["heroes"]:
				_hud.add_log("  %s: +%d HP, костей хитов %d" % [_who(line["actor"]), line["healed"], line["dice"]])
			_sfx.play("heal")
		"rest_begun":
			_hud.add_log("Короткий отдых: %s" % Clock.span(data["ticks"]))
			_sfx.play("ping")
		"rest_broken":
			var why: String = _hud.RestBar.broken(data["why"], _who(actor))
			_hud.toast(why)
			_hud.add_log(why)
			_sfx.play("deny")
		"chat":
			_hud.add_chat(data["who"], data["text"])
			_sfx.play("ping")
		"ping":
			_ping(data["who"], data["at"])
		"fireball":
			var element: String = data.get("element", "fire")
			if figures.has(actor) and not data.get("quiet", false):
				figures[actor].cast()
			_bolt(data["from"], data["at"], Surge.tone(element))
			_burst(data["at"], C.FIREBALL_RADIUS, Surge.tone(element))
			_magic.explosion(data)
			_jolt(data["at"], 0.8)
			_hud.add_log("%s: Огненный шар%s, 8d6 = %d" % [_who(actor), "" if element == "fire" else " (%s)" % Sorcery.ELEMENTS[element]["name"], data["total"]])
			_sfx.play("crash")
		"blast":
			if data.get("what", "") in ["Дыхание дракона", "Адское возмездие"]:
				_hud.add_log("  %s = %d, спасбросок ЛОВ против СЛ %d%s" % [data["what"], data["total"], data["dc"], "" if not data["victims"].is_empty() else " · никого не задело"])
			for victim: Dictionary in data["victims"]:
				if _magic.blast_line(victim):
					continue
				_hud.add_log("  %s: %s%s · -%d" % [_who(victim["actor"]), HandView.thrown(victim), "половина" if victim["saved"] else "полный урон", victim["damage"]] + _hide(victim["actor"], data.get("element", "")))
				_float_text(victim["actor"], "-%d" % victim["damage"], Color(1.0, 0.35, 0.3))
				if figures.has(victim["actor"]):
					figures[victim["actor"]].flinch()
		"misty":
			_burst(data["from"] + Vector3(0, 1.0, 0), 0.9, Color(0.75, 0.85, 1.0))
			_burst(data["to"] + Vector3(0, 1.0, 0), 0.9, Color(0.75, 0.85, 1.0))
			_hud.add_log("%s: %s" % [_who(actor), str(data.get("what", "Туманный шаг")).to_lower()])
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
			if data["reason"] != "nobody": # nobody was caught: the lines above have said so
				_hud.add_log("%s: «%s» заканчивается" % [_who(actor), conc_name(data["spell"])])
		"concentration":
			_hud.add_log("%s держит заклинание: %s · %s" % [_who(actor), _thrown(data), "удержал" if data["kept"] else "сорвалось"])
		"fall":
			_hud.add_log("%s срывается с галереи!" % _who(actor))
			_sfx.play("warning")
		"recover":
			_hud.add_log("%s выбирается по лестнице: -%d" % [_who(actor), data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(1.0, 0.35, 0.3))
			_sfx.play("hit")
		"burning":
			_hud.add_log("Верёвка загорелась")
		"rope_doused":
			_hud.add_log("Верёвка больше не горит · %s" % Grimoire.ALL[data["by"]]["name"])
		"burn":
			_hud.add_log("Огонь ест верёвку: -%d" % data["damage"])
		"stabilised":
			_hud.add_log(("%s произносит слово: %s стабилен" if data.get("word", false) else "%s перевязывает раны: %s стабилен") % [_who(data["by"]), _who(actor)])
			if data.get("word", false):
				_abyss.word(data["by"], actor)
		"inspired":
			_hud.add_log("%s получает вдохновение: один переброс d20" % _who(actor))
			_sfx.play("bell")
		"helped":
			var what: String = Hand.ASKED[data["what"]]
			_hud.add_log("%s: %s · урон %d%% вместо %d%%" % [_who(actor), what, data["then"], data["now"]])
			_float_text(actor, what, Color(1.0, 0.85, 0.3))
			_sfx.play("bell")
		"inspiration":
			_hud.add_log("%s тратит вдохновение: %d » %d" % [_who(actor), data["old"], data["face"]])
		"adjust":
			_hud.add_log("Мастер меняет HP: %s %+d — %s" % [_who(actor), data["delta"], data["reason"]])
		"spawned":
			_hud.add_log("Появляется %s" % data["name"])
		"harm":
			_hud.add_log("%s получает %d урона по решению мастера" % [_who(actor), data["damage"]])
			_float_text(actor, "-%d" % data["damage"], Color(1.0, 0.35, 0.3))
			_sfx.play("hit")
		"proposal":
			if figures.has(actor):
				figures[actor].answer()
			if data.get("spell", "") != "":
				_hud.add_log("%s готовит «%s»: «%s»" % [_who(actor), Wonders.ALL[data["spell"]]["name"], data["text"]])
			else:
				_hud.add_log("%s предлагает (%s): «%s»" % [_who(actor), Proposals.ABOUT[data["about"]], data["text"]])
			if master:
				_sfx.play("bell")
		"wonder":
			var spell: Dictionary = Wonders.ALL[data["spell"]]
			if figures.has(actor):
				figures[actor].cast()
				_burst(figures[actor].position + Vector3(0, 1.2, 0), 0.9, WEAVES[spell["school"]])
			var how: String = "ритуал" if data["ritual"] else "заговор" if data["circle"] == 0 else ["I", "II", "III"][int(data["circle"]) - 1] + " круг"
			_hud.add_log("%s творит «%s» (%s)" % [_who(actor), spell["name"], how])
			_sfx.play("heal")
		"proposal_roll":
			_hud.add_log("%s · %s %s · %s%s" % [_who(data["target"]) if data.get("target", 0) != 0 else _who(actor), "спасбросок" if data["skill"] == "save" else Skills.title(data["skill"]), _thrown(data),
				"успех" if data["success"] else "провал", " (скрыто)" if data["hidden"] else ""] + Skills.rattle(data.get("mail", "")))
		"proposal_done":
			var verdict: String = {"allowed": "мастер разрешает", "success": "получилось", "failure": "не получилось",
				"resolved": "мастер принял решение", "rejected": "мастер отклоняет", "cancelled": "отменено мастером", "closed": "не состоялось"}[data["verdict"]]
			var note: String = data["note"]
			var line := "%s: %s%s" % [_who(actor), verdict, "" if note == "" else " — " + note]
			_hud.add_log(line)
			_hud.toast(line)


## Notes fly from the bard to the listener, one after another.
func _notes(from: int, to: int, color: Color, count := 4) -> void:
	if not figures.has(from) or not figures.has(to):
		return
	var start: Vector3 = figures[from].position + Vector3(0, 1.35, 0)
	for i in count:
		var note := Node3D.new()
		var glow := 1.6 if Settings.read("flashes") else 0.4
		var head := Arena.box_mesh(Vector3(0.13, 0.09, 0.09), color, Vector3.ZERO, glow)
		head.rotation.z = 0.35
		note.add_child(head)
		note.add_child(Arena.box_mesh(Vector3(0.022, 0.3, 0.022), color, Vector3(0.06, 0.15, 0), glow))
		note.add_child(Arena.box_mesh(Vector3(0.1, 0.035, 0.022), color, Vector3(0.1, 0.27, 0), glow))
		note.position = start
		note.scale = Vector3.ZERO
		add_child(note)
		var side := (i % 2) * 2.0 - 1.0
		var fly := func(k: float) -> void:
			var goal: Vector3 = figures[to].position + Vector3(0, 1.5, 0) if figures.has(to) else start
			note.position = start.lerp(goal, k) + Vector3(0, sin(k * PI) * 0.7 + 0.12 * sin(k * 18.0 + i), 0) + (goal - start).cross(Vector3.UP).normalized() * side * 0.35 * sin(k * PI)
			note.rotation = Vector3(0, k * 5.0 * side, 0.3 * sin(k * 14.0))
			note.scale = Vector3.ONE * clampf(minf(k, 1.0 - k) * 7.0, 0.001, 1.0)
		var tween := note.create_tween()
		tween.tween_interval(0.09 * i)
		tween.tween_method(fly, 0.0, 1.0, clampf(start.distance_to(figures[to].position) / 14.0, 0.35, 0.9))
		tween.tween_callback(note.queue_free)


## The hypnotic pattern itself hangs for a moment; what it did shows on those who looked.
func _weave(at: Vector3, dir: Vector3) -> void:
	var bright: bool = Settings.read("flashes")
	for layer: Array in [[0.07, 1.0, 1.0], [1.9, 0.62, -0.7]]: # on the floor and a smaller one at the height of the eyes
		var sheet := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * C.PATTERN_SIZE * float(layer[1])
		sheet.mesh = plane
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := ShaderMaterial.new()
		paint.shader = WEAVE
		paint.set_shader_parameter("turn", float(layer[2]) * (1.0 if bright else 0.35))
		paint.set_shader_parameter("strength", 0.0)
		sheet.material_override = paint
		sheet.position = Vector3(at.x, _floor(at) + float(layer[0]), at.z)
		sheet.rotation.y = atan2(-dir.x, -dir.z)
		add_child(sheet)
		var tween := sheet.create_tween()
		var show_it := func(k: float) -> void: paint.set_shader_parameter("strength", k)
		tween.tween_method(show_it, 0.0, (0.95 if bright else 0.4) * (1.0 if layer[0] < 1.0 else 0.55), 0.35)
		tween.tween_interval(1.3)
		tween.tween_method(show_it, (0.95 if bright else 0.4) * (1.0 if layer[0] < 1.0 else 0.55), 0.0, 0.9)
		tween.tween_callback(sheet.queue_free)


## A short flash that grows to the radius of an effect.
func _burst(at: Vector3, radius: float, color: Color) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	ball.mesh = sphere
	var bright: bool = Settings.read("flashes")
	var mat := Arena.material(Color(color, 0.4 if bright else 0.15), 2.0 if bright else 0.3)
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


## A companion's marker: a ring on the spot and a name above it.
func _ping(who: String, at: Vector3) -> void:
	_sfx.play("ping")
	if pings != null:
		pings.add(who, at)
		return
	var mark := Marker.new()
	add_child(mark)
	mark.begin()
	mark.ring(at, 0.6, Color(1.0, 0.85, 0.3))
	mark.finish()
	var label := Label3D.new()
	label.text = who + "\n•"
	label.font_size = 56
	label.outline_size = 14
	label.pixel_size = 0.004
	label.modulate = Color(1.0, 0.85, 0.3)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = at + Vector3(0, 0.8, 0)
	mark.add_child(label)
	get_tree().create_timer(5.0).timeout.connect(mark.queue_free)


func _send_ping(at_screen: Vector2) -> void:
	if pointer != null:
		client.send_command("ping", {"at": pointer.spot(at_screen)})
		return
	if _controls_body() and not master:
		var spot: Vector3 = _aim["aim"]
		if figures.has(_aim["target"]):
			spot = figures[_aim["target"]].position
		client.send_command("ping", {"at": spot})
		return
	var from := _camera.project_ray_origin(at_screen)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + _camera.project_ray_normal(at_screen) * 120.0, C.SOLID))
	if not hit.is_empty():
		client.send_command("ping", {"at": hit["position"]})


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
	if client != null and client.seat != -1:
		_controls.take(event)


## Opens or closes the outfits; they can be changed only before the start.
func _dress() -> void:
	if _hud.dressing():
		_hud.close_wardrobe()
		_capture(true)
	elif not master and client.snap.get("phase", "") == "lobby" and not _hud.menu_open() and not _my_state().is_empty():
		_capture(false)
		_hud.open_wardrobe(_my_state()["kind"], _my_state()["look"], _origin_of(_my_state()), _guise_of(_my_state()), str(client.faces.get(client.seat, {}).get("bio", "")))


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


func _just_said(number: int) -> bool:
	var kind: String = _my_state().get("kind", "")
	return Time.get_ticks_msec() - int(_said[1]) < 300 and (_said[0] in [Abilities.by_key(kind, number), Abilities.by_key(kind, number, true)] \
		or number > 0 and Abilities.ALL.get(_said[0], {}).get("with", 0) == number)


# --- what the spoken formulas need (see spoken.gd) ---------------------------

func aim_now() -> Dictionary:
	return _aim


func yaw_now() -> float:
	return _yaw


## The player's own hero; a master has none and says no formulas.
func hero() -> Dictionary:
	return {} if master else _my_state()


func tell(text: String) -> void:
	_hud.toast(text)


func magic_key_down() -> bool:
	return _controls.magic_down


## The spells that lie on the four keys of the book and the orders to companions: they can be said too.
func quick_spells() -> Array:
	var state := hero()
	if not GrimoireView.reads(state):
		return []
	return (_living.here().filter(func(id: String) -> bool: return Grimoire.ALL.has(id)) if _living.reads() else _tome.keys(state).filter(func(id: String) -> bool: return id != "")) + Abilities.of("pet").filter(func(id: String) -> bool:
		return not _pets.mine(Abilities.ALL[id]["spell"]).is_empty()) # a companion hears its master


func may_cast() -> bool:
	return client.snap.get("phase", "") == "running" and hero().get("hp", 0) > 0 and not _hud.menu_open() and not _hud.asking()


## Whether what is said can still be done by a key: the player may take a spell of the book off its own at any time.
func on_a_key(id: String) -> bool:
	return not Grimoire.ALL.has(id) or _tome.number_of(id) != 0


## Why a spell needs a second word, or "".
func danger_of(id: String, aim: Dictionary, yaw: float) -> String:
	if Grimoire.ALL.has(id):
		if _my_state().get("form", "") != "" or not Grimoire.ALL[id].has("save") and not Grimoire.ALL[id].has("harm") or not _tome.mine(id).is_empty():
			return ""
		var there := _place(_tome.number_of(id), false, aim, yaw)
		return "" if there["friends"].is_empty() or there["reason"] != "" else "«%s» заденет своих%s: %s. ЛКМ — бросить, ПКМ — отмена" % [Grimoire.ALL[id]["name"], HandView.whole(client.snap), ", ".join(there["friends"])]
	var harm: String = {"fireball": "Огонь заденет", "hypnotic_pattern": "Узор заденет", "entangle": "Корни схватят", "call_lightning": "Молния заденет", "spike_growth": "Шипы поранят",
		"sorcerer_fireball": "Взрыв заденет", "dread": "Ужас погонит", "dragon_breath": "Дыхание заденет", "darkness": "Тьма ослепит"}.get(id, "")
	if harm == "" or not _placed_ability(Abilities.ALL[id]["class"], Abilities.ALL[id]["key"], Abilities.ALL[id].has("alt")):
		return ""
	var shown := _place(Abilities.ALL[id]["key"], Abilities.ALL[id].has("alt"), aim, yaw)
	return "" if shown["friends"].is_empty() or shown["reason"] != "" else "%s своих%s: %s. ЛКМ — бросить, ПКМ — отмена" % [harm, HandView.whole(client.snap), ", ".join(shown["friends"])]


func perform(id: String, alt: bool, aim: Dictionary, yaw: float) -> void:
	_controls.drop_held()
	_said = [id, Time.get_ticks_msec()]
	if Grimoire.ALL.has(id):
		if _tome.press(_my_state(), _tome.number_of(id)):
			_controls.use_place(_tome.number_of(id), alt, aim, _place(_tome.number_of(id), alt, aim, yaw))
		return
	var number: int = Abilities.ALL[id]["key"]
	alt = alt or Abilities.ALL[id].has("alt")
	if id in ["shield", "sorcerer_shield"]:
		client.send_command("react", {"mode": "first"})
	elif id.begins_with("hound_"):
		client.send_command("pet", {"spell": "hound", "order": id.trim_prefix("hound_"), "target": aim["target"]})
	elif Abilities.ALL[id]["class"] == "pet":
		client.send_command("pet", {"spell": Abilities.ALL[id]["spell"], "order": Abilities.ALL[id]["order"], "target": aim["target"], "at": aim.get("floor", aim["aim"])})
	elif Abilities.ALL[id].has("way"): # the blade comes; the book opens and strikes at once
		client.send_command("way", {"id": Abilities.ALL[id]["way"]})
		if Abilities.ALL[id]["aim"] == "foe":
			_controls.attack(aim, true)
	elif id == "hellish_rebuke":
		client.send_command("react", {"mode": "first"})
	elif Abilities.ALL[id].has("with"): # said aloud, it is chosen and held at once
		client.send_command("smite", {"kind": id.trim_suffix("_smite")})
	elif number == 0:
		_controls.attack(aim, true)
	elif _placed_ability(Abilities.ALL[id]["class"], number, alt):
		_controls.use_place(number, alt, aim, _place(number, alt, aim, yaw))
	else:
		_controls.use(number, alt, aim)


func _placed_ability(kind: String, number: int, alt: bool) -> bool:
	if number > 0 and _shots.at_key(number, alt) != "":
		return true
	if number == KinView.GIFT:
		return _blood.placed(_my_state())
	if number == GearView.HAND:
		return _gear.placed()
	if number >= GrimoireView.FIRST:
		return _my_state().get("form", "") == "" and _tome.at_key(_my_state(), number) != ""
	var id := Abilities.pressed(kind, number, alt) if number > 0 else ""
	var state := _my_state()
	if kind == "druid" and state.get("form", "") != "": # a beast points only at the storm it already holds
		return id == "call_lightning" and state.get("conc", "") == "storm"
	return Abilities.held(id) or id == "dragon_breath" and _magic.breathing(state) # lent by a touch, breathed out as a cone


## The player's own book rises at once; the others see it through the server.
func _show_focus(delta: float) -> void:
	var state := hero()
	if state.is_empty() or not figures.has(_my_id()):
		return
	var on: bool = state["hp"] > 0 and (_controls.precise or _controls.held != 0 or _living.shown() or _spoken.page or _spoken.busy())
	figures[_my_id()].focus = on
	_focus_wait -= delta
	if on != state.get("focus", false) and _focus_wait <= 0.0 and client.snap["phase"] == "running":
		_focus_wait = 0.4
		client.send_command("focus", {"value": on})


## Every frame while a key is down or a formula is spoken: the exact place the server will
## be asked for.
func _show_held(delta: float) -> void:
	_marker.begin()
	if master and _hud.placing():
		_marker.ring(_gm_focus, 0.5, Marker.GOOD)
	var state := _my_state()
	if _controls.held != 0 and (state.is_empty() or state["hp"] <= 0 or not _placed_ability(state["kind"], _controls.held, _controls.held_alt) or client.snap["phase"] != "running" or _hud.menu_open()):
		_controls.drop_held()
		return
	if _controls.held != 0:
		_shown = _place(_controls.held, _controls.held_alt, _aim, _yaw)
	elif _living.stage == "aim":
		_show_spoken(_living.chosen, _aim, _yaw, _living.higher)
	elif _spoken.ability != "":
		_show_spoken(_spoken.ability, _spoken.aim(), _spoken.yaw())
	else:
		_shown = {}
	_marker.finish()
	_controls.act_held(delta)


## The place or the target of the spell the recogniser takes the words for.
func _show_spoken(id: String, aim: Dictionary, yaw: float, alt := false) -> void:
	if Grimoire.ALL.has(id):
		_shown = _place(_tome.number_of(id), alt, aim, yaw) if _my_state().get("form", "") == "" and on_a_key(id) else {}
		return
	var entry: Dictionary = Abilities.ALL[id]
	if _placed_ability(entry["class"], entry["key"], entry.has("alt")):
		_shown = _place(entry["key"], entry.has("alt"), aim, yaw)
		return
	_shown = {}
	var target: int = _aiming.meant(id, aim)
	if entry["aim"] == "ally" and target == 0:
		target = _my_id()
	if figures.has(target):
		_marker.ring(figures[target].position, 0.6, Color(1.0, 0.7, 0.2) if target == aim["target"] else Color(0.6, 0.95, 1.0))
	elif entry["aim"] == "foe" and aim["rope"]:
		_shown["note"] = "Цель: верёвка груза"
	elif entry["aim"] == "friend":
		_shown["note"] = "Наведите на союзника"


## Draws where an ability would act: {"aim", "reason" it cannot, "note", "friends" in danger,
## "ids" of everyone it would touch, "yaw" it was drawn for}.
func _place(number: int, alt: bool, aim: Dictionary, yaw: float) -> Dictionary:
	var state := _my_state()
	var me: Node3D = figures[_my_id()]
	var eye := me.position + Vector3(0, Forms.eyes(state), 0)
	var space := get_world_3d().direct_space_state
	var shown := {"aim": aim["aim"], "reason": "", "note": "", "friends": PackedStringArray(), "ids": [], "yaw": yaw}
	var flies := _shots.at_key(number, alt)
	if flies != "" and number < GrimoireView.FIRST: # the book has a line of its own to say, and the orb leaps on
		_shots.place(shown, flies, aim, KeyedShots.name_of(flies, number))
		if flies == "chromatic_orb":
			_magic.place(shown, number, alt, aim, yaw)
		return shown
	if number == KinView.GIFT:
		_blood.place(shown, aim, yaw)
		return shown
	if number == GearView.HAND:
		_gear.place(shown, me.position, space, aim)
		return shown
	if number >= GrimoireView.FIRST:
		_tome.place(shown, number, alt, aim, yaw)
		return shown
	if state["kind"] == "sorcerer":
		_magic.place(shown, number, alt, aim, yaw)
		return shown
	if state["kind"] == "warlock":
		_abyss.place(shown, number, aim)
		return shown
	match [state["kind"], number]:
		["wizard", 1]:
			var goal: Vector3 = aim["aim"]
			if figures.has(aim["target"]):
				goal = figures[aim["target"]].position + Vector3(0, 0.9, 0) # on the foe, not on the wall behind
			shown["aim"] = goal
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID))
			var center: Vector3 = goal if wall.is_empty() else wall["position"]
			center -= (center - eye).normalized() * 0.15
			var far := eye.distance_to(goal) > C.FIREBALL_RANGE
			shown["reason"] = "Слишком далеко" if far else ""
			_marker.ball(center, C.FIREBALL_RADIUS, Marker.BAD if far else Color(1.0, 0.55, 0.2))
			_caught(shown, func(other: Node) -> bool:
				var body: float = float(C.MONSTERS[other.data["kind"]]["radius"]) if C.MONSTERS.has(other.data["kind"]) else C.ACTOR_RADIUS
				return center.distance_to(_at(other, 0.9)) <= C.FIREBALL_RADIUS + body \
					and (Landing.clear(space, center, _at(other, 1.5)) or Landing.clear(space, center, _at(other, 0.4))))
		["bard", 3]:
			var goal: Vector3 = aim["aim"]
			if figures.has(aim["target"]):
				goal = figures[aim["target"]].position
			shown["aim"] = goal
			var dir := Vector3(-sin(yaw), 0, -cos(yaw))
			var center := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)), goal)
			if eye.distance_to(goal) > C.PATTERN_RANGE:
				shown["reason"] = "Слишком далеко"
			elif Bard.in_square(center, dir, me.position):
				shown["reason"] = "Вы сами окажетесь в узоре: цельтесь дальше"
			_marker.strip(Vector3(center.x, _floor(center), center.z) - dir * C.PATTERN_SIZE / 2, dir, C.PATTERN_SIZE, C.PATTERN_SIZE,
				Marker.BAD if shown["reason"] != "" else Color(0.95, 0.6, 1.0))
			_caught(shown, func(other: Node) -> bool:
				return other.data["hp"] > 0 and "blinded" not in Conditions.present(other.data) and Bard.in_square(center, dir, other.position) \
					and Landing.clear(space, center + Vector3(0, 0.6, 0), _at(other, 1.5)))
		["druid", 2]:
			var goal: Vector3 = aim["aim"]
			if figures.has(aim["target"]):
				goal = figures[aim["target"]].position + Vector3(0, 0.9 if alt else 0.05, 0)
			elif alt and figures.has(aim["ally"]):
				goal = _at(figures[aim["ally"]], 0.9)
			shown["aim"] = goal
			var center := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)), goal)
			if alt:
				_place_gift(shown, center, eye.distance_to(goal) > C.LAND_RANGE, space, state)
			else:
				_place_roots(shown, center, eye.distance_to(goal) > C.ENTANGLE_RANGE, space, Vector3(-sin(yaw), 0, -cos(yaw)))
		["druid", 3]:
			var goal: Vector3 = aim["aim"]
			if figures.has(aim["target"]):
				goal = figures[aim["target"]].position + Vector3(0, 0.05, 0)
			shown["aim"] = goal
			_place_bolt(shown, eye, goal, space, state, alt)
		["ranger", 3]:
			var goal: Vector3 = aim["aim"]
			if figures.has(aim["target"]):
				goal = figures[aim["target"]].position + Vector3(0, 0.05, 0)
			shown["aim"] = goal
			var point := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)), goal)
			var center := Druid.ground(point)
			shown["reason"] = "Слишком далеко" if eye.distance_to(goal) > C.SPIKE_RANGE else "Шипам нужна земля: цельтесь в пол" if not center.is_finite() else ""
			_marker.ring(center if center.is_finite() else point, C.SPIKE_RADIUS, Marker.BAD if shown["reason"] != "" else Color(0.85, 0.55, 0.3))
			if shown["reason"] == "":
				_caught(shown, func(other: Node) -> bool: return other.data["hp"] > 0 and Ranger.thorny(center, other.position))
				shown["note"] = str(shown["note"]).replace("Заденет", "В круге") + "\nРанят на каждом шаге, кто бы ни шёл"
		["wizard", 2]:
			_place_step(shown, me.position, space, aim["aim"])
		["wizard", 3]:
			var dir := Vector3(-sin(yaw), 0, -cos(yaw))
			var start := me.position + Vector3(0, 0.6, 0)
			var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + dir * C.ICE_LENGTH, C.SOLID))
			_marker.strip(me.position, dir, C.ICE_LENGTH if wall.is_empty() else start.distance_to(wall["position"]), C.ICE_WIDTH, Color(0.7, 0.92, 1.0))
		["priest", 2]:
			var chosen := _blessed_by(me, state, space, aim["ally"], alt)
			var names := PackedStringArray()
			for id: int in chosen:
				names.append(str(figures[id].data["name"]))
				_marker.ring(figures[id].position, 0.55, Color(1.0, 0.9, 0.5))
			shown["note"] = "Благословение получат: " + ", ".join(names)
	return shown


## Where a step through the air ends.
func _place_step(shown: Dictionary, from: Vector3, space: PhysicsDirectSpaceState3D, aim: Vector3) -> void:
	var place := _landing(from, space, aim)
	if place.has("goal"):
		var state := _my_state()
		shown["reason"] = Landing.forbids(from, place["goal"], state["fears"], "blinded" in Conditions.present(state))
		if shown["reason"] != "":
			_marker.ring(place["goal"], 0.45, Marker.BAD)
			return
		shown["aim"] = place["goal"]
		_marker.ring(place["goal"], 0.45, Marker.GOOD)
		_marker.strip(place["goal"], Vector3.FORWARD, 0.05, 0.05, Marker.GOOD)
	else:
		shown["reason"] = place["reason"]
		_marker.ring(place["at"], 0.45, Marker.BAD)


## The square of roots, on the floor where the server will put it.
func _place_roots(shown: Dictionary, center: Vector3, far: bool, space: PhysicsDirectSpaceState3D, dir: Vector3) -> void:
	var spot := Druid.ground(center)
	if far:
		shown["reason"] = "Слишком далеко"
	elif not spot.is_finite():
		shown["reason"] = "Корням нужна земля: цельтесь в пол"
	if not spot.is_finite():
		spot = center
	_marker.strip(spot - dir * C.ENTANGLE_SIZE / 2, dir, C.ENTANGLE_SIZE, C.ENTANGLE_SIZE, Marker.BAD if shown["reason"] != "" else Color(0.6, 0.85, 0.35))
	if shown["reason"] == "":
		_caught(shown, func(other: Node) -> bool:
			return other != figures[_my_id()] and other.data["hp"] > 0 and Druid.rooted_ground(spot, dir, other.position) and Landing.clear(space, spot + Vector3(0, 0.6, 0), _at(other, 1.5)))


## Thorns for the foes inside, flowers for the one companion who needs them most.
func _place_gift(shown: Dictionary, center: Vector3, far: bool, space: PhysicsDirectSpaceState3D, state: Dictionary) -> void:
	if state["shapes"] <= 0:
		shown["reason"] = "Нужно использование Звериного облика: его вернёт отдых"
	elif far:
		shown["reason"] = "Слишком далеко"
	_marker.ball(center, C.LAND_RADIUS, Marker.BAD if shown["reason"] != "" else Color(0.75, 0.95, 0.5))
	var hurt := PackedStringArray()
	var friend: Node = null
	for id: int in figures:
		var other: Node = figures[id]
		var body: float = C.MONSTERS.get(other.kind, Forms.of(other.data)).get("radius", C.ACTOR_RADIUS)
		if other.data["dead"] or other.data["captured"] or other.data["falling"] or not Druid.in_gift(center, _at(other, 0.9), body) or not Landing.clear(space, center, _at(other, 0.9)):
			continue
		if _is_foe(other):
			hurt.append(str(other.data["name"]))
			shown["ids"].append(id)
			_marker.ring(other.position, 0.55, Color(1.0, 0.7, 0.2))
		elif C.HEROES.has(other.data["kind"]) and other.data["hp"] < other.data["max_hp"] and (friend == null or other.data["max_hp"] - other.data["hp"] > friend.data["max_hp"] - friend.data["hp"]):
			friend = other
	if friend != null:
		shown["ids"].append(friend.data["id"])
		_marker.ring(friend.position, 0.55, Marker.GOOD)
	if shown["reason"] == "" and friend == null and hurt.is_empty():
		shown["reason"] = "Там некого лечить и ранить"
	shown["note"] = "Шипы: %s · цветы: %s" % [", ".join(hurt) if not hurt.is_empty() else "никому", ("вам" if friend == figures[_my_id()] else str(friend.data["name"])) if friend != null else "никому"]


## Where the lightning lands: the first thing in the way, then the floor under it.
func _place_bolt(shown: Dictionary, eye: Vector3, goal: Vector3, space: PhysicsDirectSpaceState3D, state: Dictionary, anew: bool) -> void:
	var held: bool = state["conc"] == "storm" and (not anew or state["form"] != "")
	var point := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, goal, C.SOLID)), goal)
	if Map.walkable(point.x, point.z):
		point.y = Map.height_at(point.x, point.z)
	if held:
		for hazard: Dictionary in client.snap.get("mission", {}).get("hazards", []):
			if hazard["kind"] == "cloud" and hazard["id"] == -_my_id() and Vector2(point.x - hazard["from"].x, point.z - hazard["from"].z).length() > C.STORM_RADIUS:
				shown["reason"] = "Туча осталась позади" + (": Shift — позвать новую за ячейку" if state["form"] == "" else "")
	elif eye.distance_to(goal) > C.STORM_RANGE:
		shown["reason"] = "Слишком далеко"
	_marker.ring(point, C.BOLT_RADIUS, Marker.BAD if shown["reason"] != "" else Color(0.65, 0.8, 1.0))
	_caught(shown, func(other: Node) -> bool:
		return not other.data["falling"] and Druid.in_bolt(point, other.position, C.MONSTERS.get(other.kind, Forms.of(other.data)).get("radius", C.ACTOR_RADIUS)))
	shown["note"] += "\nТуча уже здесь: без ячейки" if held else "\nНовая туча: ячейка III круга"


## A height on a standing body, scaled to a beast the way the server does it.
func _at(figure: Node, height: float) -> Vector3:
	return figure.position + Vector3(0, height * Forms.height(figure.data) / Forms.TALL, 0)


## Who stands where a spell will act: rings, names and the friends among them.
func _caught(shown: Dictionary, inside: Callable) -> void:
	var names := PackedStringArray()
	for id: int in figures:
		var other: Node = figures[id]
		var foe := _is_foe(other)
		if other.data["dead"] or other.data["captured"] or (not foe and id != _my_id() and not client.snap.get("friendly", true)) or not inside.call(other):
			continue
		names.append(str(other.data["name"]) + ("" if foe else " (СВОЙ)"))
		shown["ids"].append(id)
		if not foe:
			shown["friends"].append("вас" if id == _my_id() else str(other.data["name"]))
		if foe or world2d == null: # the flat picture has a circle of its own for a friend
			_marker.ring(other.position, 0.55, Color(1.0, 0.7, 0.2) if foe else Marker.BAD)
	shown["note"] = "Заденет: " + (", ".join(names) if not names.is_empty() else "никого")


## The floor under a point, unless the point hangs too high above it.
func _floor(at: Vector3) -> float:
	var ground := Map.height_at(at.x, at.z)
	return ground if absf(ground - at.y) < C.PATTERN_SIZE / 2 else at.y


## The aimed spot, or the nearest free one back towards the hero.
func _landing(from: Vector3, space: PhysicsDirectSpaceState3D, aim: Vector3) -> Dictionary:
	var flat := Vector3(aim.x - from.x, 0, aim.z - from.z)
	var reach := minf(flat.length(), C.MISTY_RANGE - 0.3) # the server may see the hero a step behind
	var first := Vector3.INF
	var reason := "Нет видимого свободного места"
	var body := Forms.of(_my_state())
	while reach > 0.8:
		var spot := from + flat.normalized() * reach
		spot.y = Map.height_at(spot.x, spot.z)
		if not first.is_finite():
			first = spot
		var found := Landing.find(space, from, body["radius"], [], spot, true, body["eyes"], body["height"])
		if found.has("goal"):
			return found
		reach -= 0.4
	return {"reason": reason, "at": first if first.is_finite() else from}


## The same order the server uses: the aimed companion, the priest, the nearest ones.
func _blessed_by(me: Node3D, state: Dictionary, space: PhysicsDirectSpaceState3D, ally: int, stronger: bool) -> Array:
	var circle := 0
	for i: int in ([2, 1, 0] if stronger else [0, 1, 2]):
		if circle == 0 and state["slots"][i] > 0:
			circle = i + 1
	var near: Array = []
	var aimed: Array = []
	var eye := me.position + Vector3(0, Forms.eyes(state), 0)
	for id: int in figures:
		var other: Node3D = figures[id]
		if id == _my_id() or not C.HEROES.has(other.data["kind"]) or other.data["dead"] or me.position.distance_to(other.position) > C.BLESS_RANGE:
			continue
		if id == ally:
			aimed.append(id)
		elif Landing.clear(space, eye, other.position + Vector3(0, Forms.eyes(other.data), 0)):
			near.append(id)
	near.sort_custom(func(a: int, b: int) -> bool: return me.position.distance_squared_to(figures[a].position) < me.position.distance_squared_to(figures[b].position))
	return (aimed + [_my_id()] + near).slice(0, 2 + circle)


## The spells this hero may cast through the master, with what each of them takes now.
func _wonders() -> Array:
	var state := _my_state()
	var out := []
	var slots: Array = state.get("slots", [])
	if state.get("form", "") != "":
		return out
	for id: String in Wonders.ALL:
		var spell: Dictionary = Wonders.ALL[id]
		var circle: int = spell["circle"]
		if state["kind"] not in spell["who"] or circle > 0 and not range(circle, slots.size() + 1).any(func(n: int) -> bool: return Stocks.slots_of(state["kind"])[n - 1] > 0):
			continue
		var price := "без ячейки" if circle == 0 else "ячейка" if range(circle, slots.size() + 1).any(func(n: int) -> bool: return slots[n - 1] > 0) else "ячеек нет"
		if spell["ritual"]:
			price += ", вне боя ритуалом без ячейки"
		var facts := PackedStringArray(["заговор" if circle == 0 else ["I", "II", "III"][circle - 1] + " круг", price, Clock.told(spell["time"]), spell["range"], ("концентрация, " if spell["keep"] else "") + Clock.told(spell["lasts"])])
		out.append([id, spell["name"], "%s\n%s" % [" · ".join(facts), spell["card"]]])
	return out


static func conc_name(kind: String) -> String:
	return Wonders.ALL[kind.trim_prefix(WONDER)]["name"] if kind.begins_with(WONDER) else GrimoireView.G.title(kind) if kind.begins_with(GrimoireView.G.MARK) else CONC[kind]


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
		"dressed": # the editor has closed itself
			_capture(true)
		"settings":
			_hud.open_settings(client.snap.get("table", "each"))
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
		return "Мастер: %s. %s — реплики и миссия, %s — импровизация, средняя кнопка — метка." % ["камера WASD, поворот правой кнопкой, колесо — высота" if world2d == null else "WASD — куда смотреть", Settings.key_name("director"), Settings.key_name("tools")] + journal
	var text: String = {
		"sorcerer": "Чародей 5 уровня, драконья кровь · HP 37 · КД 16 без доспеха\nВспышка силы +7, 2d8 вашей стихией, до 36 м: каждая восьмёрка добавляет кость. Ячейки 4/3/2.\nСтихий семь, меняйте их даром (Shift+%s): у врагов бывают слабости и сопротивления.\nЦветная сфера (I) 3d8: две одинаковые кости — скачет к соседу. Дыхание дракона (II): вы или союзник %s выдыхаете 3d6 конусом 4,5 м.\nОгненный шар (III) 8d6, радиус 6 м, СЛ 15. Ужас (III): конус 9 м, кто провалит МУД — бросает всё и бежит каждый раунд.\nВрождённая магия (2 раза): %s атаки заклинаний с преимуществом, СЛ +1.\nМетамагия меняет следующее заклинание за очки чародейства: приёмы и обмен очков на ячейки — Shift+%s. Короткий отдых раз вернёт 2 очка. Реакция: Щит (I), КД +5." % [Settings.key_name("skill1"), Clock.A_MINUTE, Clock.A_MINUTE, Settings.key_name("skill4")],
		"ranger": "Следопыт 5 уровня, Охотник · HP 44 · КД 16\nВплотную клинки +7, 1d6+4, и раз в раунд удар второй рукой; дальше лук +9, 1d8+4, до 45 м, попадание замедляет. Ячейки 4/2.\nМетка охотника: +1d6 к каждому попаданию; с павшего врага переходит даром. Две метки без ячейки.\nУбийца колоссов: +1d8 раненому раз в раунд. Сокрушитель орды: ещё удар по соседу. Сменить можно после отдыха.\nЛозы ждут попадания: СИЛ СЛ 14. Заросли шипов ранят всех, кто по ним идёт. Тихий шаг: Скрытность всей группы +10.\nСледы: %s, где рядом ходил враг. Собаку посылают на врага, зовут и оставляют; раненую поднимет любой." % Settings.key_name("use"),
		"paladin": "Паладин 5 уровня, Клятва преданности · HP 44 · КД 19\nМеч +7, 1d8+4. Ячейки 4/2. Аура защиты: вам и союзникам в 3 м +3 к любому спасброску, пока вы в сознании.\nКара держится наготове и платится только за попадание, крит удваивает её кости. Божественная +2d8 (первая между долгими отдыхами даром), жгучая +1d6 и огонь, сияющая (II) +2d6 и преимущество всем по цели.\nНаложение рук: 25 HP на день, касанием, порциями; яд снимается за 5. Освятить меч: +3 к попаданию на " + Clock.TEN_MINUTES + ".\nПриказ «На колени!» (I): МУД СЛ 14, до 18 м — падает и пропускает ход. Щит веры (I): КД +2.\nРеакция: удар по уходящему.",
		"monk": "Монах 5 уровня · HP 38 · КД 17 без доспеха, ходит на треть быстрее\nКулак, ладонь и нога +7, 1d8+4. Сосредоточение: 5 очков.\nШквал (1 очко, бонусное действие): ещё два удара; каждое попадание сбивает с ног (ЛОВ СЛ 14), отбрасывает (СИЛ СЛ 14) или лишает ответного удара. Без очков — один простой удар.\nОглушающий удар (1 очко при попадании, раз в раунд, ТЕЛ СЛ 14): оглушён на " + Clock.ROUND + " или замедлен.\nШаг ветра: рывок; если враг рядом, 1 очко даёт уйти без ответа. Терпеливая защита: отход, за очко ещё и помеха врагам на " + Clock.ROUND + ".\nСобраться с духом (один раз): все очки и 1d8+5 HP. Кинжалы (5) +7, 1d4+4, до 6 м (до 18 с помехой).\nРеакция: отвести удар (−1d10−9), полностью остановленный вернуть за очко; падение на 25 мягче.",
		"barbarian": "Варвар 5 уровня · HP 55 · КД 15 без доспеха, ходит на треть быстрее\nСекира +7, 1d12+4; раз в раунд задевает второго врага рядом. Толчок и сбивание: СЛ 15.\nЯрость (3 раза): урон +2, удары, стрелы и падения вполовину, преимущество Силы. Длится, пока вы атакуете: " + Clock.TWO_ROUNDS + " после удара.\nБезрассудно: преимущество вам и по вам; в ярости первый удар раунда ещё +2d6.\nТопорик +7, 1d6+4, до 6 м (до 18 с помехой). Чутьё опасности: преимущество спасбросков ЛОВ. Реакция: удар уходящему.",
		"bard": "Бард 5 уровня · HP 38 · КД 14\nЗлая насмешка 2d6, спасбросок МУД СЛ 15, до 18 м: следующий удар врага с помехой. Ячейки 4/3/2.\nВдохновение (4 кости d8, до 18 м): союзник добавит кость к проваленной атаке, проверке или спасброску. Shift — вернуть кость за ячейку.\nШёпот разлада (I) 3d6: кто провалит спасбросок, бежит прочь. Гипнотический узор (III) 9×9 м, до " + Clock.OF_MINUTE + ": заворожённый не действует, пока его не ранят или не растолкают.\nЛечащее слово 2d4+4. Мастер на все руки: +1 к навыкам без владения. Выступление под свой инструмент — с преимуществом.\nРеакция: острое слово отнимает d8 у удара или урона врага, или кинжал вслед уходящему.",
		"fighter": "Воин 5 уровня · HP 49 · КД 18\nМеч +7, 1d8+4. Толчок, сбивание и захват: СЛ 15. Атлетика +7.\nХват двумя руками: 1d10, КД 16 и свободная рука для захвата.\nТактический ум: +1d10 к проваленной проверке за счёт дыхания.\nВторое дыхание 1d10+5 (3 раза). Всплеск действий: два быстрых удара, один раз.\nРеакция: щит прикрывает соседа или удар по уходящему.",
		"wizard": "Волшебник 5 уровня · HP 32 · КД 13\nОгненный снаряд +7, 2d10, до 36 м. Ячейки 4/3/2.\nОгненный шар (III) 8d6, радиус 6 м, СЛ 15 — задевает и своих.\nТуманный шаг (II) до 9 м. Лёд (II) 3×9 м, " + Clock.TWO_ROUNDS + ". Волшебная стрела (I): 3 снаряда 1d4+1 без промаха. Реакция: Щит (I), КД +5.",
		"warlock": "Колдун 5 уровня, Исчадие · HP 38 · КД 14 (с доспехом теней 15)\nМистический заряд +7, до 36 м: два луча по 1d10+4, каждый со своим броском. Пока луч в запасе, ЛКМ по другой цели направит его туда.\nДве ячейки договора, все III круга; их вернёт короткий отдых, а одну — обряд: %s покоя, раз до долгого отдыха.\nСглаз: +1d6 к каждому вашему попаданию и помеха проверкам выбранной характеристики; с павшего переходит даром. Одно длящееся заклинание за раз: Сглаз, Тьма, Внушение или Удержание.\nТьма радиусом 4,5 м: сквозь неё видите только вы. Внушение уводит из боя, пока цель не ранят. Палящие лучи 4 × 2d6. Удержание: только люди, вблизи по ним криты.\nРеакция: Адское возмездие 4d10 тому, кто ранил. Воззвания, книга и клинок: Shift+%s." % [Clock.MINUTE, Settings.key_name("skill4")],
		"druid": "Друид 5 уровня · HP 38 · КД 15\nЗвёздный огонёк +7, 2d8, до 18 м: цель светится и не спрячется в невидимости. Ячейки 4/3/2.\nЗвериный облик (2, бонусное действие, +5 врем. HP): волк валит с ног, медведь бьёт дважды, кошка пролезает в лаз под калиткой. Свои HP и разум остаются, колдовать нельзя, начатое заклинание держится. Без сознания облик спадает. Кончились облики — плата ячейкой.\nЦепкие корни (I) 6×6 м, СИЛ СЛ 15: держат и мешают идти. Призыв молнии (III) 3d10, радиус 1,5 м; пока туча держится, бьёт снова без ячейки, и зверем тоже.\nДары земли: 2d6 врагам и 2d6 лечения самому раненому своему в круге 3 м. Лечение ран (I) 2d8+4 касанием. Держать можно только одно.\nРеакция: посох или зубы вслед уходящему.",
		"rogue": "Плут 5 уровня · HP 38 · КД 16\nЛук или меч +7, 1d6+4; скрытая атака +3d6: при преимуществе или союзнике рядом с целью.\nОтход или рывок на " + Clock.HALF_ROUND + ". Спрятаться: вне взгляда всех врагов, Скрытность +10. Замки открывает отмычками с преимуществом.\nСкрытый удар может вместо одной d6 сбить с ног, отравить (СЛ 15) или дать отскочить.\nРеакция: вдвое уменьшить урон или ударить уходящего мечом.",
		"priest": "Жрец 5 уровня · HP 43 · КД 18\nСвященное пламя 2d8, спасбросок ЛОВ СЛ 15, до 18 м. Ячейки 4/3/2.\nЛечащее слово 2d4+4 и выше. Благословение +1d4 к атакам и спасброскам.\nЩит веры +2 КД. Держать можно только одно. Божественная искра 1d8+4: лечит или жжёт, 2 раза. Реакция: булава по уходящему (%s)." % Settings.key_name("react"),
	}.get(_my_state().get("kind", ""), "")
	text = _gear.sheet(_my_state(), _blood.sheet(_my_state(), text))
	if not _my_state().is_empty(): # all of it: the column on the screen may be too short
		text += "\nСейчас: %s." % "; ".join(_resources(_my_state(), _estimated_tick()).strip_edges().split("\n", false))
	for kind in Conditions.present(_my_state()):
		text += "\n%s: %s." % [Conditions.ALL[kind]["noun"], Conditions.meaning(_my_state(), kind)]
	return text + "\nПервая помощь: %s рядом с умирающим. Зелье 2d4+2: %s, себе или соседу.\nУкрытие: +2 или +5 к КД и спасброску ЛОВ. Полный список клавиш: Esc » Настройки." % [Settings.key_name("use"), Settings.key_name("potion")] + journal


## Who sits at the table and what they tell about themselves.
func _party() -> String:
	var lines := PackedStringArray()
	for state: Dictionary in client.snap.get("actors", []):
		if C.HEROES.has(state["kind"]):
			var story := str(client.faces.get(state["id"], {}).get("bio", ""))
			lines.append("%s — %s, %s%s" % [state["name"], C.HEROES[state["kind"]]["name"].to_lower(), Kin.title(state.get("kin", ""), state.get("line", "")).to_lower(), "" if story == "" else ". " + story])
	return "" if lines.is_empty() else "Партия\n" + "\n".join(lines)


func _mine_in_roster() -> Dictionary:
	for person: Dictionary in client.snap.get("roster", []):
		if person["seat"] == client.seat:
			return person
	return {}


func _physics_process(_delta: float) -> void:
	if client == null or client.seat == -1 or not _controls_body():
		return
	var active := not _hud.menu_open() and not _typing() and not _hud.dressing() and DisplayServer.window_is_focused()
	var move := _controls.move_vector() if active else Vector2.ZERO
	var running := active and _controls.running()
	client.writing = _hud.asking() # the chat or a word to the master: sim/shelter.gd
	var seq: int = client.send_input(move, _yaw, running)
	_predictor.push(seq, move, _yaw, running)


# --- per frame ----------------------------------------------------------------

## The eyes of a body where the server has it.
func _eye_at(state: Dictionary) -> Vector3:
	return state["pos"] + Vector3(0, Forms.eyes(state), 0)


## A lock, a handle or a bolt the hands get to: not through the door it hangs on.
func _handles(state: Dictionary, point: Vector3) -> bool:
	return Reach.thing(state["pos"], point) and Landing.clear(get_world_3d().direct_space_state, _eye_at(state), point)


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
	if pointer != null: # the picture goes with the body, and what is under the pointer with the picture
		_hand_over()
		_follower.follow(delta)
		pointer.look()
	if _predictor.active() and figures.has(_my_id()):
		var mine: Node = figures[_my_id()]
		if mine.data["windup"] <= tick:
			mine.rotation.y = _yaw # the look follows the mouse without waiting for the server
	_update_cargo(snap, tick)
	_scenery.apply(snap.get("mission", {}), snap["phase"], snap["result"], delta)
	_arms_fall()
	for id: int in figures:
		figures[id].set_first_person(_first and _controls_body() and id == _my_id() and not figures[id].data.get("dead", false))
		figures[id].set_open(HandView.opened(figures[id].data, tick))
		if figures[id].led and not figures[id].fallen(): # a blow that waits for a reaction: the arm stays up
			if not figures[id].predicted:
				figures[id].trail(delta)
			figures[id].keep_up((float(figures[id].data["windup"]) - tick) / C.TPS)
	LeapView.show(figures, snap.get("mission", {}).get("hazards", []), tick)
	_measure(delta)
	_update_camera(delta)
	if _controls_body():
		for id: int in figures:
			var gap: Vector3 = _camera.global_position - figures[id].position
			figures[id].set_near(id != _my_id() and int(figures[id].data.get("rider", 0)) != _my_id() and Vector2(gap.x, gap.z).length() < 1.0 and gap.y > -0.5 and gap.y < 3.0)
	_aim = _aiming.look()
	_controls.look_closer(delta)
	_controls.hold_on(delta)
	_show_held(delta)
	_show_focus(delta)
	_magic.refresh()
	_tome.refresh(delta)
	_abyss.refresh()
	_blood.refresh()
	_pets.refresh()
	_deeds.refresh(delta)
	_gear.refresh(client.snap)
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and client != null and _welcomed:
		_controls.forget()
		_spoken.cancel()
		_capture(false)


func _update_camera(delta: float) -> void:
	var wide: float = Settings.read("fov")
	Stage.follow(_stage, _camera.global_position.x)
	_camera.fov = lerpf(_camera.fov, wide * 0.55 if _controls.precise and _controls_body() else wide, 1.0 - exp(-delta * 14.0))
	_shake = maxf(0.0, _shake - delta * 2.2)
	_camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.06
	_camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.06
	if not _controls_body():
		var move := _controls.move_vector()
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
		var eyes := 2.9 if tall else (Forms.eyes(me.data) * 1.1 if me.data.get("form", "") == "" else Forms.eyes(me.data) + 0.05)
		if me.data.get("prone", false):
			eyes = minf(eyes, 0.6)
		_camera.global_position = me.position + Vector3(0, eyes, 0)
		_camera.global_rotation = Vector3(_pitch, _yaw, 0)
		return
	# Behind a beast the camera sinks, but not to the grass: the yard has to stay in sight.
	_head = lerpf(_head, 3.5 if tall else (maxf(1.0, Forms.height(me.data) - 0.05) if me.data.get("form", "") == "" else maxf(1.0, Forms.height(me.data) + 0.3)), 1.0 - exp(-delta * 9.0))
	var head: Vector3 = me.position + Vector3(0, _head, 0)
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	# The shoulder offset must not push the camera through a wall.
	var side := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + right * _shoulder * 1.3, C.SOLID))
	_pivot.global_position = head + right * (_shoulder if side.is_empty() else 0.0)
	_pivot.rotation = Vector3(_pitch, _yaw, 0)
	_spring.spring_length = _distance + (2.0 if tall else maxf(0.0, Forms.height(me.data) - 2.0))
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
		"surrender": "Смотритель сдался. Ложный свет погашен, корабль уходит от отмелей." if mission_scene else "Победа: последний враг сдался",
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
	if mission_scene:
		for line: String in SituationsView.aftermath(snap["mission"], result):
			text += "\n" + line
	var down: Array = _summary.get("down", [])
	if not down.is_empty():
		text += "\nНе на ногах: " + ", ".join(PackedStringArray(down))
	return text


func _update_hud(snap: Dictionary, tick: float) -> void:
	var phase: String = snap["phase"]
	var mission: Dictionary = snap.get("mission", {})
	var novice: bool = practice != null and practice.novice() # only the first keys
	var place: String = {"": "Двор маяка · свободный бой", "pier": "Причал", "yard": "Двор маяка",
		"gallery": "Галерея маяка", "finale": "Галерея маяка · финал"}[mission.get("stage", "")]
	var top := {"lobby": "Комната ожидания", "running": place, "ended": "Сцена завершена"}[phase] as String
	if practice != null:
		top = "Тренировочный двор"
	elif phase != "lobby" and snap["combat"] != Combat.OLD:
		top += " · " + (Combat.ALL[snap["combat"]]["name"] as String).to_lower()
	if snap["paused"]:
		top += " · ПАУЗА"
	var countdown := ""
	if phase == "running" and mission.get("stage", "") == "finale":
		var left := int(ceil(float(mission.get("time_left", 0)) / C.TPS))
		countdown = "До третьего звона %d:%02d" % [left / 60, left % 60]
	_hud.set_mission(practice.text() if practice != null else {"running": _objective(mission), "lobby": "Сцену начинает мастер\n" + Settings.spelled(Combat.title(snap["combat"]))}.get(phase, ""), countdown)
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
		var line := "» " if seat == client.seat else ""
		if figures.has(seat):
			var state: Dictionary = figures[seat].data
			var who: String = state["name"] if state["name"] == state["title"] else "%s (%s)" % [state["name"], state["title"]]
			line += who if phase == "lobby" else "%s  %d/%d%s" % [who, state["hp"], state["max_hp"], " · d%d" % C.BARDIC_DIE if state["bardic"] > 0 else ""]
		if phase == "lobby":
			line += " · готов" if person["ready"] else " · не готов"
		group.append(line + " · " + link)
		if phase == "lobby" and figures.has(seat) and figures[seat].data.get("kin", "") != "": # a line of its own, or it runs into the title
			group.append("      " + Kin.title(figures[seat].data["kin"], figures[seat].data["line"]))
	if phase == "lobby" and heroes > 0:
		top += " · готовы %d из %d" % [ready, heroes]
	var mine := ""
	var abilities := ""
	var prompt := ""
	var state := _my_state()
	_deeds.forget()
	_gear.forget()
	var falling: bool = snap["cargo"] == "released" or snap["cargo"] == "falling"
	var alarm := "ГРУЗ ПАДАЕТ!  Уйдите из круга" if falling else ""
	for hazard: Dictionary in mission.get("hazards", []):
		if hazard["kind"] == "wave":
			alarm = "ВОЛНА!  Прочь с полосы"
		elif hazard["kind"] == "beam":
			alarm = "ЛУЧ!  Прочь с полосы"
		elif hazard["kind"] == "leap" and alarm == "":
			alarm = LeapView.alarm(hazard, state)
		elif hazard["kind"] == "harpoon" and alarm == "":
			alarm = HarpoonView.alarm(hazard, state, figures[hazard["owner"]].kind if figures.has(hazard["owner"]) else "keeper")
	_hud.set_alarm(alarm)
	# Also in the middle of a game: after loading a save or a lost friend somebody has to be let in.
	_hud.set_invite_visible(phase == "lobby" or snap["paused"] or snap.get("roster", []).any(func(person: Dictionary) -> bool: return not person["connected"]))
	if phase != "lobby" and _hud.dressing():
		_dress()
	if master:
		if _body_id != 0:
			abilities = "ЛКМ удар · %s вернуть ИИ · Esc курсор" % Settings.key_name("release")
			if state.get("kind", "") == "keeper":
				abilities = "ЛКМ якорь · %s волна · %s вернуть ИИ" % [Settings.key_name("skill1"), Settings.key_name("release")]
				var will := Boss.will_words(snap["combat"], "keeper", state.get("will_used", 0))
				abilities += "" if will == "" else " · " + will
			if _aiming.new_way():
				if C.MONSTERS[state["kind"]]["moves"].has("leap"):
					abilities += " · %s прыжок" % Settings.key_name("skill1")
				if C.MONSTERS[state["kind"]]["moves"].has("harpoon"):
					abilities += " · %s %s" % [Settings.key_name("skill2"), HarpoonView.word(state["kind"])]
				abilities += " · %s%s отход" % ["держать " if Settings.key("fall_back") == Settings.key("release") else "", Settings.key_name("fall_back")]
	elif not state.is_empty():
		mine = "%s · КД %d\n%d / %d HP%s%s" % [state["title"], state["ac"], state["hp"], state["max_hp"],
			" +%d врем." % state["temp_hp"] if state["temp_hp"] > 0 else "", _resources(state, tick)]
		var ailing := Conditions.present(state)
		_hud.set_blind(("blinded" in ailing or _abyss.blinds()) and state["hp"] > 0, _tome.haze() if state["hp"] > 0 and _tome.blinds() else Color(0, 0, 0, 0))
		_sfx.deaf = "deafened" in ailing
		var helpless := Conditions.helpless(state)
		_hud.set_health(state["hp"], state["max_hp"])
		abilities = _abilities(state, tick) if not novice else School.keys(state["kind"])
		if phase == "lobby":
			prompt = ("Enter — отменить готовность" if _mine_in_roster().get("ready", false) else "Enter — я готов") + "    %s — облик    %s — чат" % [Settings.key_name("outfit"), Settings.key_name("chat")]
		elif state["dying"]:
			prompt = "Вы без сознания. Идут спасброски от смерти"
		elif state["dead"]:
			prompt = "Вы выбыли и наблюдаете"
		elif state["falling"]:
			prompt = "Вы падаете… сейчас выберетесь по лестнице"
		elif state["flees"] > tick:
			prompt = "Страх гонит вас прочь: ещё %d с" % ceili((state["flees"] - tick) / C.TPS)
		elif helpless != "":
			prompt = "Вы не можете действовать: %s" % helpless
		elif int(client.snap.get("wrest", 0)) > 0 and not state["ablaze"]:
			prompt = _held_fast(state, tick)
		elif Conditions.spellbound(state, "entangle"):
			prompt = "%s — рвать корни (Атлетика СЛ %d)" % [Settings.key_name("use"), C.SPELL_DC]
		elif state["ablaze"]:
			prompt = "%s — %s: 1d4 огнём каждые %s" % [Settings.key_name("use"), "сбить пламя" if state["prone"] else "упасть и сбить пламя", Clock.ROUND]
		elif state["prone"]:
			prompt = Settings.key_name("dodge") + " — встать"
		elif state["channel"] > tick:
			prompt = _working(str(state["channel_kind"]), 1)
		elif _controls.held != 0 and not _shown.is_empty():
			prompt = (str(_shown["reason"]) if _shown["reason"] != "" else str(_shown["note"])) + ("\nЛевая кнопка" if _controls.by_click else "\nОтпустите") + " — применить, правая — отмена"
		elif not _shown.is_empty():
			prompt = str(_shown["reason"]) if _shown.get("reason", "") != "" else str(_shown.get("note", ""))
		elif _abyss.fading(state) != "":
			prompt = "%s — одним словом удержать на краю: %s" % [Settings.key_name("use"), _abyss.fading(state)]
		elif _dying_near(state):
			prompt = "%s — первая помощь (Медицина СЛ %d)   ·   %s — влить зелье" % [Settings.key_name("use"), C.AID_DC, Settings.key_name("potion")]
		elif _dreamer_near(state) != "":
			prompt = "%s — растолкать: %s" % [Settings.key_name("use"), _dreamer_near(state)]
		elif _hurt_hound(state) != "":
			prompt = "%s — перевязать и поднять: %s" % [Settings.key_name("use"), _hurt_hound(state)]
		elif _place_prompt(snap, state, mission) != "":
			prompt = _place_prompt(snap, state, mission)
		elif _pets.prompt(state) != "" and _aim["target"] == 0:
			prompt = _pets.prompt(state)
		elif _aim["blocked"]:
			prompt = "Преграда на линии удара"
		elif state.get("breath", "") != "" and state["kind"] != "sorcerer":
			prompt = _magic.breath_prompt(state)
		elif _blood.prompt(state) != "":
			prompt = _blood.prompt(state)
		elif _aim["rope"]:
			prompt = _about_thing("Слабое место верёвки", C.ROPE_AC, C.ROPE_HP, tick)
		elif _aim["brace"] != "":
			prompt = _about_thing(str(Map.BRACES[_aim["brace"]]["name"]).capitalize(), C.BRACE_AC, mission["braces"][_aim["brace"]], tick)
		elif figures.has(_aim["target"]):
			prompt = _about_foe(state, tick)
		elif _aim.get("shot", {}).get("by") != null: # not under the crosshair, but the shot passes there
			prompt = _about_blow(tick)
		elif figures.has(_aim["ally"]) and state["kind"] in MENDERS and state["form"] == "":
			var ally: Dictionary = figures[_aim["ally"]].data
			prompt = "Союзник: %s %d/%d%s" % [ally["name"], ally["hp"], ally["max_hp"], " · кость барда уже есть" if ally["bardic"] > 0 and state["kind"] == "bard" else ""]
		if world2d == null and not at_hand.words().is_empty(): # in the flat picture it is written over him
			prompt += ("" if prompt == "" else "\n") + "\n".join(at_hand.words())
		if prompt == "" and phase == "running" and state["hp"] > 0:
			prompt = _gear.dry(state)
		if state["kind"] == "sorcerer" and phase == "running" and _controls.held == 0 and _shown.is_empty() and _magic.ready_line(state) != "":
			prompt += ("" if prompt == "" else "\n") + _magic.ready_line(state)
		if state["kind"] == "warlock" and phase == "running" and _controls.held == 0 and _abyss.beams_line(state) != "":
			prompt += ("" if prompt == "" else "\n") + _abyss.beams_line(state)
		if phase == "running":
			abilities += "" if novice else "\n" + _blood.key_line(state, tick) + _gear.key_line(state) + "%s %s    %s Действие    %s Зелье ×%d    %s Живым: %s    %s Своё действие    %s Чат" % [Settings.key_name("react"), _reaction_name(state),
				Settings.key_name("use") + (" Следы," if state["kind"] == "ranger" else ""), Settings.key_name("potion"), state["potions"], Settings.key_name("mercy"), "ДА" if state["mercy"] else "нет", Settings.key_name("propose"), Settings.key_name("chat")]
			var book: String = _tome.key_line(state)
			if book != "" and not novice:
				abilities += "\n" + book
		if _gear.panel.visible or _tome.open() or _hud.screen.visible and _games.busy(): # the bag, the book or a small game covers the middle
			prompt = ""
		elif not _has_mouse() and not (_page_open() if world2d != null else _hud.menu_open() or _hud.asking() or _hud.dressing()):
			prompt = "Щёлкните, чтобы управлять мышью"
	var status := ""
	var proposal: Dictionary = snap.get("mine", {})
	if proposal.get("state", "") == "open":
		status = "Мастер рассматривает: «%s»" % proposal["text"]
	_hud.set_status(status)
	_hud.show_page(state if not master and phase == "running" and not (_living.reads() and (_living.shown() or _spoken.stage != "choose" and _spoken.note == "")) else {}, _spoken)
	var stands: bool = world2d != null and not master and _aiming.new_way() and phase in ["running", "ended"] and not state.is_empty() and not state["dead"]
	_hud.screen.follow(self, state, tick, stands, mine, conc_name(state["conc"]) if stands and state["conc"] != "" else "", novice)
	_hud.set_texts(top, "\n".join(group), _hud.screen.HeroPlate.rest(mine, state, tick) if _hud.screen.visible else mine, abilities, prompt)
	var shot := shot_now()
	var marked: bool = shot["clean"] != "" and not shot["far"] and _shown.get("reason", "") == "" if not shot.is_empty() else false if _aim.has("dry") else _aim["ally"] != 0 and state.get("kind", "") in MENDERS and state.get("form", "") == "" or _aim["target"] != 0 and _aim.get("clean", "" if _aim.has("struck") else "clean") != "" or (_aim["rope"] or _aim["brace"] != "") and _aim.get("clean", "" if _aim.has("thing") or _aim.has("struck") else "clean") != ""
	var color := Color(1.0, 0.3, 0.2) if _aim["blocked"] and not _shown.has("shot") else (Color(1.0, 0.75, 0.35) if marked else Color.WHITE)
	var sights: bool = not master and not _gear.panel.visible and not _tome.open()
	_hud.set_crosshair(sights, color)
	_hud.zone.follow(self, _aim if sights and not _shown.has("shot") and world2d == null else {}) # these two are drawn around the crosshair
	_hud.shot_zone.follow(self, sights and world2d == null)
	var fights: bool = sights and _aiming.new_way() and phase == "running" and not state.is_empty() and state["hp"] > 0
	_hud.breath_bar.follow(_blow_tick(), _controls.fresh(), _controls.breath_tick(), _controls.run_left(), fights)
	_hud.turn_bar.follow(state, tick, fights)
	_hud.ways_bar.follow(state, client.snap["table"], fights)
	if _hud.screen.visible: # the plates say both
		_hud.turn_bar.visible = false
		_hud.ways_bar.visible = false
	_hud.rest_bar.follow(mission.get("rest", []), tick, phase == "running")
	_hud.block_bar.follow(self, sights)
	_hud.wrest_bar.follow(int(client.snap.get("wrest", 0)), state["channel"] if state.get("channel_kind", "") == "wrest" else 0.0, tick)
	_hud.answer_bar.follow(self)
	if world2d != null:
		Cursor.put(Cursor.choose(self))
	if world2d != null and figures.has(_my_id()):
		_hud.stand_by(to_screen(figures[_my_id()].position))
	if blow != null:
		var flat_aim: Dictionary = _aim if sights and phase == "running" and not _shown.has("shot") else {}
		blow.follow(flat_aim, _aiming.chased() if _hud.answer_bar.visible else {})
		aimed.follow(shot if sights and phase == "running" else {}, flat_aim)
	var outcome := ""
	if phase == "ended":
		outcome = _epilogue(snap)
		if not master:
			outcome += "\nЖдём мастера"
		if _has_mouse():
			_capture(false)
	_hud.set_result(outcome, mission.get("checkpoint", false))


## The shot to be drawn: of the key held down, else of the left button; {} for neither.
func shot_now() -> Dictionary:
	return _shown.get("shot", _aim.get("shot", {}))


## The foe under the crosshair, and what the left button would do now.
func _about_foe(mine: Dictionary, tick: float) -> String:
	var foe: Dictionary = figures[_aim["target"]].data
	var text: String = foe["name"] + _condition(foe, tick)
	if _aim.get("cover", 0) > 0:
		text += "\nза укрытием: КД +%d" % _aim["cover"]
	if _aim.has("struck") or _aim.has("shot"):
		text += "\n" + _about_blow(tick)
	elif _aim.has("dry"):
		text += "\n" + _gear.dry(mine)
	elif client.snap.get("faces", {}).has(_aim["target"]):
		text += "\n" + HandView.by_dice(client.snap["faces"][_aim["target"]])
	return text + _firm(mine, foe, tick)


## The rope or the brace under the crosshair. A number of its armor means a d20: nothing else asks for it.
func _about_thing(name: String, ac: int, hp: int, tick: float) -> String:
	var blow := _about_blow(tick)
	return "%s · КД %d, %d HP" % [name, ac, hp] if blow == "" else "%s · %d HP\n%s" % [name, hp, blow]


## What the left button would do now where the hand decides, "" where the d20 does.
func _about_blow(tick: float) -> String:
	if _aim.has("shot"):
		return _about_shot(_aim["shot"], _aim["target"] if _aim["target"] != 0 else "rope" if _aim["rope"] else _aim["brace"], tick)
	if _aim.has("struck"):
		var foe: Dictionary = figures[_aim["struck"]].data
		return ("" if _aim["struck"] == _aim["target"] else str(foe["name"]) + ": ") + HandView.promise(_aim, foe, tick, _games.coming(false, _aim["struck"]))
	return HandView.promise_thing(_aim, C.ROPE_AC if _aim["rope"] else C.BRACE_AC)


## What a shot would do now. here: who is already named above, null for nobody.
func _about_shot(shot: Dictionary, here: Variant, tick: float) -> String:
	var by: Variant = shot["by"]
	var foe: Dictionary = figures[by].data if by is int else {}
	var name: String = "" if by == null or is_same(by, here) else str(foe["name"]) + ": " if by is int else ("Верёвка" if by == "rope" else str(Map.BRACES[by]["name"]).capitalize()) + ": "
	return name + HandView.promise_shot(shot, foe, foe["ac"] if by is int else C.ROPE_AC if by == "rope" else C.BRACE_AC, tick, _games.coming(true, by if by is int else 0))


## What the hero could do to this foe and may not now, each on a line of its own: why there is no shove, or neither Shift with
## it nor the blow chosen would throw this one down, or the sword would not spoil its next attack. That a foe lies, or that
## its attack is spoiled already, is said beside its name.
func _firm(mine: Dictionary, foe: Dictionary, tick: float) -> String:
	var shoves: bool = Abilities.by_key(mine["kind"], 1) in ["shove", "heave"]
	var spent := Turns.shoved(mine, tick) if shoves else ""
	var reasons: Array[String] = [spent]
	if spent == "" and not foe["prone"] and (shoves or _aiming.new_way() and _fells(mine, foe)):
		reasons.append(Footing.holds(false, foe.get("steady", 0), tick, Footing.rooted(client.snap.get("combat", ""), foe["kind"], foe["pos"], mine.get("run_up", []), tick)))
	if mine.get("stunning", false) and _aiming.new_way():
		reasons.append(Boss.undazed(foe.get("daze_at", 0), tick))
	var arm := Arms.left(mine["kind"], mine.get("weapon", ""))
	if arm != "" and Arms.masters(arm, "sap") and foe.get("sapped", 0) <= tick:
		reasons.append(Hand.unsapped(foe.get("sap_at", 0), tick))
	return "".join(reasons.map(func(reason: String) -> String: return "" if reason == "" else "\n" + reason))


## Whether what this hero has chosen for the next blow would throw this foe down.
static func _fells(mine: Dictionary, foe: Dictionary) -> bool:
	if mine.get("line", "") == "hill" and mine["blood"]["ready"]:
		return true
	match str(mine["kind"]):
		"rogue":
			return mine["trick"] == "trip"
		"monk":
			return mine["style"] == "topple"
		"druid":
			return mine["form"] == "wolf" and not C.MONSTERS[foe["kind"]].get("boss", false) # too large for its teeth
		"warlock":
			return mine["pact"]["dooming"] and mine["weapon"] == "blade"
	return false


func _condition(state: Dictionary, tick: float) -> String:
	var words := Conditions.words(state, tick, C.TPS)
	var will := Boss.will_words(client.snap.get("combat", ""), state["kind"], state.get("will_used", 0))
	if will != "":
		words.insert(0, will)
	if state.get("flees", 0) > tick:
		words.append("бежит прочь")
	if state.get("sapped", 0) > tick:
		words.append("следующий удар с помехой")
	if state.get("lamed", 0) > tick:
		words.append("хромает")
	for curser: int in state.get("cursed", []):
		words.append("ваш сглаз" if curser == client.seat else "сглаз: " + _who(curser))
	for hunter: int in state.get("marked", []):
		words.append("ваша метка" if hunter == client.seat else "метка: " + _who(hunter))
	if state.get("aided", 0) > tick:
		words.append(("вы отвлекли: преимущество товарищу" if state["aider"] == client.seat else "отвлечён: ваш удар с преимуществом") if C.MONSTERS.has(state["kind"]) else "помогли: следующий удар с преимуществом")
	if state.get("shaken", 0) > tick:
		words.append("следующий удар по нему с преимуществом")
	if state.get("shone", false):
		words.append("сияет: по нему бьют с преимуществом")
	if state.get("searing", false):
		words.append("горит")
	for found: Array in client.snap.get("sensed", []):
		if found[0] == state["id"]:
			words.append(UNHOLY[found[1]])
	words.append_array(_tome.words(state["id"]))
	return "" if words.is_empty() else " · " + ", ".join(words)


## Whether the key of deeds has something to do here that comes before anybody under the pointer: the same the prompts tell of.
func former_deed() -> bool:
	var state := _my_state()
	var snap: Dictionary = client.snap
	return state["ablaze"] or state["prone"] or state["channel"] > snap["tick"] or _abyss.fading(state) != "" or _dying_near(state) or _dreamer_near(state) != "" or _hurt_hound(state) != "" \
		or _place_prompt(snap, state, snap.get("mission", {})) != "" or _pets.prompt(state) != "" or state.get("breath", "") != "" and state["kind"] != "sorcerer" or _blood.prompt(state) != ""


func _dying_near(me: Dictionary) -> bool:
	for id: int in figures:
		var other: Dictionary = figures[id].data
		if id != _my_id() and other.get("dying", false) and Reach.near(me["pos"], other["pos"]):
			return true
	return false


## A hound on the ground at arm's length, whoever owns it.
func _hurt_hound(me: Dictionary) -> String:
	for id: int in figures:
		var other: Dictionary = figures[id].data
		if other["kind"] == "hound" and other["hp"] <= 0 and not other["dead"] and Reach.near(me["pos"], other["pos"]):
			return other["name"]
	return ""


## A companion under the hypnotic pattern within an arm's reach.
func _dreamer_near(me: Dictionary) -> String:
	for id: int in figures:
		var other: Dictionary = figures[id].data
		if id != _my_id() and C.HEROES.has(other["kind"]) and figures[id].dreaming() and Reach.near(me["pos"], other["pos"], _tome._body(figures[id])):
			return other["name"]
	return ""


func _reaction_name(state: Dictionary) -> String:
	var chosen := HandView.chosen(state, _aiming.new_way())
	for entry: Array in HandView.ways(state["kind"], _aiming.new_way()):
		if entry[0] == chosen:
			var spent := Turns.left(state, Turns.REACTION, _estimated_tick()) > 0.0
			return "Реакция: %s%s" % [HandView.answer(entry, _aiming.new_way()), " (восстанавливается)" if spent else ""]
	return ""


## How much of it this hero has after a long rest: core/stocks.gd.
func most(state: Dictionary, stock: String) -> int:
	return Stocks.full(state["kind"], stock, client.snap["combat"])


## Slots, charges and the states that matter right now.
func _resources(state: Dictionary, tick: float) -> String:
	var lines := PackedStringArray()
	if state["kind"] == "paladin":
		lines.append("Ячейки  I %d · II %d" % [state["slots"][0], state["slots"][1]])
		if state["smite_free"]:
			lines.append("Первая божественная кара даром")
		lines.append("Сила в руках  %d из %d HP" % [state["lay"], most(state, "lay")])
		lines.append("Божественный канал  %d из %d" % [state["sparks"], most(state, "sparks")])
	elif state["kind"] == "ranger":
		lines.append("Ячейки  I %d · II %d" % [state["slots"][0], state["slots"][1]])
		lines.append("Метки без ячейки  %d из %d" % [state["marks"], most(state, "marks")])
		for trick: Array in C.PREY:
			if trick[0] == state["prey"]:
				lines.append("Приём: %s%s" % [trick[1], "" if state["prey_used"] else " (Shift+%s — другой)" % Settings.key_name("skill1")])
		if figures.has(C.HOUND_ID + _my_id()):
			var dog: Dictionary = figures[C.HOUND_ID + _my_id()].data
			lines.append("%s  %s" % [dog["name"], "лежит: перевяжите (%s)" % Settings.key_name("use") if dog["hp"] <= 0 else "%d/%d · %s" % [dog["hp"], dog["max_hp"], {"stay": "ждёт", "attack": "на охоте"}.get(dog["order"], "рядом")]])
	elif state["kind"] in C.CASTERS and state["kind"] != "warlock":
		lines.append("Ячейки  I %d · II %d · III %d" % state["slots"])
	if state["kind"] == "sorcerer":
		lines.append_array(_magic.resources(state, tick))
	if state["kind"] == "warlock":
		lines.append_array(_abyss.resources(state, tick))
	if state["kind"] == "bard":
		lines.append("Кости вдохновения  %d из %d" % [state["verses"], most(state, "verses")])
	if state["kind"] == "monk":
		lines.append("Сосредоточение  %d из %d" % [state["poise"], most(state, "poise")])
		for style: Array in C.STYLES:
			if style[0] == state["style"]:
				lines.append("Приём шквала: " + style[1])
	if state["kind"] == "druid":
		lines.append("Облики  %d из %d · %s%s" % [state["shapes"], most(state, "shapes"), "" if state["form"] == "" else "сейчас ", str(Forms.ALL[state["shape"] if state["form"] == "" else state["form"]]["name"]).to_lower()])
	lines.append_array(_blood.resources(state, tick))
	lines.append_array(_tome.resources(state, tick))
	lines.append_array(_pets.resources(state, tick))
	var states := Conditions.words(state, tick, C.TPS)
	for i in states.size():
		states[i] = states[i].left(1).to_upper() + states[i].substr(1)
	if state["searing"]:
		states.append("Горит: 1d6 каждые %s, пока не удастся спасбросок ТЕЛ" % Clock.ROUND)
	if state["smiting"]:
		states.append("%s — в следующий удар%s" % [C.SMITES[state["smite"]]["name"], "" if Turns.left(state, Turns.BONUS, tick) == 0.0 else ", когда вернётся бонусное действие"])
	if state["snaring"]:
		states.append("Лозы — в следующее попадание%s" % ("" if Turns.left(state, Turns.BONUS, tick) == 0.0 else ", когда вернётся бонусное действие"))
	if state["haste"] > tick:
		states.append("Ускорение: ещё %d с" % ceili((state["haste"] - tick) / C.TPS))
	if state["heels"] > tick:
		states.append("Сапоги скорости: ещё %d с" % ceili((state["heels"] - tick) / C.TPS))
	if state["stride"] > tick:
		states.append("Скороход: %d:%02d" % [int((state["stride"] - tick) / C.TPS) / 60, int((state["stride"] - tick) / C.TPS) % 60])
	if state["lamed"] > tick:
		states.append("Стрела в ноге: медленнее")
	if state["blade"] > tick:
		states.append("Меч освящён: +%d к попаданию, %d:%02d" % [C.BLADE_BONUS, int((state["blade"] - tick) / C.TPS) / 60, int((state["blade"] - tick) / C.TPS) % 60])
	if state.get("aura", 0) > 0:
		states.append("Аура защиты: +%d к спасброскам" % state["aura"])
	if state["sense"] > tick:
		states.append("Чутьё открыто: %s" % ("рядом ни нежити, ни исчадий" if client.snap.get("sensed", []).is_empty() else "нечисть рядом!"))
	if state["shield"] > tick:
		states.append("Щит +5")
	if state["patient"] > tick:
		states.append("Терпеливая защита: %d с" % ceili((state["patient"] - tick) / C.TPS))
	if state.get("aided", 0) > tick:
		states.append("Вам помогли: следующий удар с преимуществом")
	if state.get("eluding", 0) > tick:
		states.append("Уклонение, пока не бьёте сами: %d с" % ceili((state["eluding"] - tick) / C.TPS))
	if state.has("shelter"):
		states.append(SHELTERS[state["shelter"]])
	if state["stunning"]:
		states.append("Следующее попадание оглушит")
	if state["rage"] > tick:
		states.append("Ярость: %d с" % ceili((state["rage"] - tick) / C.TPS))
	if state["reckless_until"] > tick:
		states.append("Открыт: по вам бьют с преимуществом")
	if state["grappling"] != 0:
		states.append("Держит врага (%s — отпустить)" % Settings.key_name("skill4"))
	if state["stray"]:
		states.append("Бродячая кошка: враги не смотрят")
	if state["blessed"]:
		states.append("Благословение")
	if state["hidden"]:
		states.append("Скрыт")
	if state["slowed"]:
		states.append("Замедлен")
	if state["dash"] > tick:
		states.append("Рывок")
	if state["disengage"] > tick:
		states.append("Отход: вслед не ударят%s" % (", %d с" % ceili((state["disengage"] - tick) / C.TPS)) if _aiming.new_way() else "Отход")
	if state["conc"] != "":
		states.append("Держит: %s (%s — отпустить)" % [conc_name(state["conc"]), Settings.key_name("drop")])
	if state["bardic"] > 0:
		states.append("Кость барда d%d (%s: %s)" % [C.BARDIC_DIE, Settings.key_name("reserve"), "спасёт провал" if state["use_inspiration"] else "бережёт"])
	if state["inspiration"]:
		states.append("Вдохновение (%s: %s)" % [Settings.key_name("reserve"), "перебросит провал" if state["use_inspiration"] else "бережёт"])
	# What is happening now stands above what is kept: the end of a long list goes to the page of the hero.
	var all := lines.slice(0, 1) + states + lines.slice(1)
	return "" if all.is_empty() else "\n" + "\n".join(all)


func _abilities(state: Dictionary, tick: float) -> String:
	var main := turn_wait(state, Turns.button(state), tick)
	var bonus := turn_wait(state, Turns.BONUS, tick)
	var k := skill_key
	var shove := "Толкнуть (Shift — сбить)" if Turns.shoved(state, tick) == "" else "Толчок уже был"
	var dodge: String = _roll_line() + "    " + _stance_line(state) if _aiming.new_way() else "%s Уход%s" % [Settings.key_name("dodge"), _seconds(state["dodge_ready"] - tick)]
	match str(state["kind"]):
		"fighter":
			var two: bool = state["grip"] == "two"
			return "ЛКМ %s%s    %s %s    %s Дыхание ×%d%s    %s Всплеск ×%d    %s    %s %s    %s" % [Arms.ALL["longsword"]["name"] + (" 1d%d" % Arms.sides("longsword", state["grip"], state["grappling"]) if two else ""), main, k.call(1), shove, k.call(2),
				state["winds"], bonus, k.call(3), state["surges"], ("%s Захват" % k.call(4)) if two else "%s Захват: нужна рука" % k.call(4), Settings.key_name("grip"), "Взять щит" if two else "Двумя руками", dodge]
		"barbarian":
			return "ЛКМ %s%s    %s %s    %s Ярость ×%d%s    %s Безрассудно: %s    %s %s ×%d    %s" % [Arms.ALL["greataxe"]["name"], main, k.call(1), shove, k.call(2), state["rages"], bonus,
				k.call(3), "ДА" if state["reckless"] else "нет", k.call(4), Arms.ALL["handaxe"]["name"], state["hatchets"], dodge]
		"monk":
			return "ЛКМ %s%s    %s Шквал (Shift — приём)%s    %s Шаг ветра%s (Shift — защита)    %s Оглушить: %s%s    %s Кинжал ×%d    %s" % [Arms.ALL["fist"]["name"], main, k.call(1), bonus,
				k.call(2), hurry_note(), k.call(3), "ДА" if state["stunning"] else "нет", "" if state["renewed"] else " (Shift — дух)", k.call(4), state["daggers"], dodge]
		"ranger":
			var dog: Dictionary = figures[C.HOUND_ID + _my_id()].data if figures.has(C.HOUND_ID + _my_id()) else {}
			return "ЛКМ %s%s    %s Метка%s    %s Лозы: %s (Shift — Скороход)    %s Шипы (Shift — тихо)    %s Пёс%s (Shift — лечить)    %s" % [
				"Клинки" if _aiming.at_blades(state, _aiming.wish(_aim)) else "Лук ×%d" % state["arrows"], main, k.call(1), bonus, k.call(2), "ДА" if state["snaring"] else "нет", k.call(3), k.call(4),
				"" if dog.is_empty() else " лежит" if dog["hp"] <= 0 else ": взять" if _aim["target"] != 0 else ": ждать" if dog["order"] == "heel" else ": ко мне", dodge]
		"paladin":
			return "ЛКМ %s%s    %s %s кара: %s (Shift — другая)    %s Руки: %d HP%s    %s Освятить    %s Приказ (Shift — Щит веры)    %s" % [Arms.ALL["longsword"]["name"], main, k.call(1), str(C.SMITES[state["smite"]]["short"]).capitalize(),
				"ДА" if state["smiting"] else "нет", k.call(2), mini(state["portion"], state["lay"]), bonus, k.call(3), k.call(4), dodge]
		"bard":
			return "ЛКМ Насмешка%s    %s Вдохновить ×%d (Shift — вернуть кость)%s    %s Шёпот (Shift — сильнее)    %s Узор    %s Лечащее слово    %s" % [main, k.call(1), state["verses"], bonus,
				k.call(2), k.call(3), k.call(4), dodge]
		"druid":
			var again: String = "Молния ещё раз" if state["conc"] == "storm" else "Молния"
			if state["form"] != "":
				var beast: Dictionary = Forms.ALL[state["form"]]
				return "ЛКМ %s%s    %s Вернуть облик%s    %s Спрятаться%s%s    %s" % [beast["weapon"], main, k.call(1), bonus, k.call(2), watched(),
					"    %s %s" % [k.call(3), again] if state["conc"] == "storm" else "", dodge]
			return "ЛКМ Огонёк%s    %s Облик: %s (Shift — другой)%s    %s Корни (Shift — Дары земли)    %s %s    %s Лечение рукой    %s" % [main, k.call(1),
				str(Forms.ALL[state["shape"]]["name"]).to_lower(), bonus, k.call(2), k.call(3), again, k.call(4), dodge]
		"sorcerer":
			return _magic.abilities(state, main, bonus, dodge)
		"warlock":
			return _abyss.abilities(state, main, bonus, dodge)
		"wizard":
			if _living.reads():
				return "ЛКМ Снаряд%s    %s Книга: свой лист на клавише    %s Книга: держать    %s Туманный шаг%s    %s" % [main, "%s–%s" % [Settings.key_name("skill1"), Settings.key_name("skill4")], Settings.key_name("magic"), Settings.key_name("quick"), bonus, dodge]
			return "ЛКМ Снаряд%s    %s Огненный шар    %s Туманный шаг%s    %s Лёд    %s Волшебная стрела    %s" % [main, k.call(1), k.call(2), bonus, k.call(3), k.call(4), dodge]
		"rogue":
			var weapon := "%s, стрел %d" % [Arms.ALL["shortbow"]["name"], state["arrows"]] if state["weapon"] == "bow" else str(Arms.ALL["shortsword"]["name"]) + (", стрел %d" % state["arrows"] if _aiming.new_way() else "")
			var trick := ""
			for entry: Array in C.TRICKS:
				if entry[0] == state["trick"]:
					trick = entry[1]
			return "ЛКМ %s%s    %s Сменить оружие    %s Отход%s (Shift — рывок%s)%s    %s Спрятаться%s    %s Скрытый удар: %s    %s" % [weapon, main, k.call(1), k.call(2), " бонусом" if _aiming.new_way() else "", hurry_note(), bonus, k.call(3), watched(), k.call(4), trick, dodge]
	return "ЛКМ Священное пламя%s    %s Лечащее слово (Shift — сильнее)%s    %s Благословение    %s Щит веры    %s Искра ×%d    %s" % [main, k.call(1), bonus, k.call(2), k.call(3), k.call(4), state["sparks"], dodge]


## Beside the word "hide", in the new way: the server has said that there is no hiding here.
func watched() -> String:
	return " (вас видят)" if client.snap.get("watched", false) else ""


## How long until this may be done, for the line of the keys; "" when it may. what: a word of core/turns.gd.
static func turn_wait(state: Dictionary, what: String, tick: float) -> String:
	return _seconds(Turns.left(state, what, tick))


static func _seconds(wait: float) -> String:
	return "" if wait <= 0.0 else " (%.1f с)" % (wait / C.TPS)


## The key of an ability as the line below calls it: the main bonus action of the class has two in the new way.
func skill_key(number: int) -> String:
	var name := Settings.key_name("skill%d" % number)
	var quick: Dictionary = Abilities.ALL[Abilities.quick(_my_state()["kind"])]
	return "%s/%s" % [name, Settings.key_name("quick")] if _aiming.new_way() and quick["key"] == number and not quick.has("alt") else name


## How many rolls there is breath for, else how long until one, and where the dash is.
func _roll_line() -> String:
	var now: float = _controls.breath_tick()
	var wait := Hand.breathless(_controls.fresh(), now, Hand.ROLL_BREATH)
	var same: bool = Settings.key("dash") == Settings.key("dodge")
	return "%s Перекат%s%s%s — рывок" % [Settings.key_name("dodge"), " ×%d" % int(Hand.breath(_controls.fresh(), now) * Hand.BREATH / Hand.ROLL_BREATH) if wait == 0.0 else " (%s)" % Hand.seconds(wait),
		", " if same else "    ", "держать" if same else Settings.key_name("dash")]


## Beside the name of a dash that takes a bonus action: what is in its way now.
func hurry_note() -> String:
	var why: String = _controls.no_hurry()
	return "" if why == "" else " (%s)" % (why[0].to_lower() + why.substr(1))


## A rogue has another way out, for a bonus action: the line tells the two apart by what they cost.
func _stance_line(state: Dictionary) -> String:
	var same: bool = Settings.key("elude") == Settings.key("withdraw")
	return "%s Отход%s%s%s — уклонение" % [Settings.key_name("withdraw"), " действием" if state["kind"] == "rogue" else "", ", " if same else "    ", "держать" if same else Settings.key_name("elude")]


## What the E key would do where the hero stands.
## What stands here to be used, and whatever else the place offers.
func _place_prompt(snap: Dictionary, state: Dictionary, mission: Dictionary) -> String:
	var said: String = _gear.prompt(state, _deeds.prompt(state, _rope_prompt(snap, state) if _rope_prompt(snap, state) != "" else _hand_prompt(state, mission)))
	if said != "" and _aim["target"] == 0 and (_aim.has("clean") or _aim.get("shot", {}).get("by") is String): # a rope or a lock is also struck
		said += "\n" + _about_blow(snap["tick"])
	return said


func _rope_prompt(snap: Dictionary, state: Dictionary) -> String:
	if snap["cargo"] == "intact" and state["kind"] in C.BLADES and Reach.rope(state["pos"]):
		return "%s — %s (1 с)   ·   %s — рвануть %s (Атлетика СЛ %d)" % [Settings.key_name("use"), "перерезать" if state["form"] == "" else "перегрызть", Settings.key_name("force"), "руками" if state["form"] == "" else "зубами",
			C.WEAK_ROPE_DC if snap["mission"].get("deeds", {}).get("chain", "") == "won" else C.ROPE_BREAK_DC]
	return ""


func _hand_prompt(state: Dictionary, mission: Dictionary) -> String:
	var use := Settings.key_name("use")
	var paws: bool = state["form"] != ""
	var braces: Dictionary = mission.get("braces", {})
	if braces.get("wicket", 0) > 0 and _handles(state, Map.WICKET_BACK):
		return use + " — отодвинуть засов изнутри (1 с)" if not paws else PAWS % Settings.key_name("skill1")
	for id: String in braces:
		if braces[id] > 0 and _handles(state, Map.BRACES[id]["point"]):
			if paws and id == "wicket" and state["form"] == "cat":
				return "Лаз внизу калитки: кошка пролезет. Засов с той стороны откроют руки"
			if paws:
				return PAWS % Settings.key_name("skill1")
			if mission.get("key", false):
				return use + " — открыть ключом (1 с)"
			return use + " — открыть замок (Ловкость рук СЛ %d%s, 4 с) · или разбить" % [C.LOCK_DC, ", отмычки: преимущество" if Skills.handy(C.HEROES[state["kind"]], "sleight") else ""]
	for id: String in Map.MIRRORS:
		var handle: Vector3 = Map.MIRRORS[id]["handle"]
		if id not in mission.get("turned", []) and braces.get(id, 0) <= 0 and _handles(state, handle + Vector3(0, 1.0, 0)):
			return use + " — развернуть зеркало (2 с)" if not paws else PAWS % Settings.key_name("skill1")
	var guard: Dictionary = figures[100].data if figures.has(100) else {}
	if mission.get("scene", "") == "mission" and not mission.get("key", false) and not guard.is_empty() and (guard["dead"] or guard["captured"]) and Reach.near(state["pos"], guard["pos"], Reach.EASY):
		return use + " — забрать ключи стража" if not paws else PAWS % Settings.key_name("skill1")
	return ""
