extends Node3D
## Things on the player's screen: what lies on the ground, what flies and burns, the bag
## and the thing kept at hand. The server decides; here is only what is seen and pressed.

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Items := preload("res://core/items.gd")
const Hand := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Wares := preload("res://view/wares.gd")
const BagPanel := preload("res://view/bag_panel.gd")
const Settings := preload("res://view/settings.gd")
const Arena := preload("res://sim/arena.gd")
const Quiver := preload("res://sim/quiver.gd")

const HAND := 8 # the number of the thing at hand among the abilities of controls.gd
const NAMED := 4.0 # from how far the name of a thing is read
const FIRE := Color(1.0, 0.5, 0.12)
const ACID := Color(0.6, 1.0, 0.2)

var view: Node
var panel := BagPanel.new()
var quick := "" # the kind kept at hand

var _lying: Dictionary = {} # id -> node
var called: Dictionary = {} # the heap of arrows shown from anywhere, see _call_back; {} for none
var _flames: Dictionary = {} # actor -> particles
var _trails: Dictionary = {} # the same for whoever is hastened
var _warned := -INF # when the reader was told whom the fire would catch
var _near: Dictionary = {}
var _asked := false # the hint of the key was about a thing: only then does the key pick it up
var _full := "" # why the nearest thing stays where it is
var _arrows := INF # metres to the nearest heap of arrows, for whoever shoots them


func setup(game_view: Node) -> void:
	view = game_view
	view._hud.add_child(panel)
	panel.order.connect(_order)


func _me() -> Dictionary:
	return view._my_state()


func bag() -> Array:
	return view.client.snap.get("bag", [])


func _reach(state: Dictionary, at: Vector3) -> bool:
	return Reach.loose(view.get_world_3d().direct_space_state, state["pos"], view._eye_at(state), at)


## Whether one more of this kind would go anywhere.
func _room(state: Dictionary, kind: String) -> bool:
	var facts: Dictionary = Items.ALL[kind]
	if facts.has("belt"):
		return int(state[facts["belt"]]) < int(facts["hold"])
	if facts.has("stack") and bag().any(func(thing: Dictionary) -> bool: return thing["kind"] == kind and thing["n"] < facts["stack"]):
		return true
	return bag().filter(func(thing: Dictionary) -> bool: return not thing["worn"]).size() < Items.BAG


func refresh(snap: Dictionary) -> void:
	var state := _me()
	var here := {}
	_near = {}
	_full = ""
	var closest := INF
	var readable: Array = [] # [distance, label]: three names at most, or they cover one another
	var strewn := Quiver.unpacked(snap)
	var archer: bool = snap.has("strewn") and Quiver.archer(state.get("kind", ""))
	for thing: Dictionary in snap.get("ground", []) + strewn:
		here[thing["id"]] = true
		if _lying.has(thing["id"]) and _lying[thing["id"]].get_meta("what") != [thing["kind"], thing["at"]]: # a new scene counts from one again
			_lying[thing["id"]].queue_free()
			_lying.erase(thing["id"])
		if not _lying.has(thing["id"]):
			_lying[thing["id"]] = _put(thing)
		var node: Node3D = _lying[thing["id"]]
		var away: float = INF if state.is_empty() else (thing["at"] as Vector3).distance_to(state["pos"])
		var label: Label3D = node.get_meta("label")
		var heap: bool = thing["kind"] == Quiver.KIND and snap.has("strewn")
		if heap: # many, and all alike: no names, and only the archers see them glint
			label.visible = false
			(node.get_meta("glint") as Node3D).visible = archer
			if not archer and not view.master and _near.is_empty() and not state.is_empty() and _reach(state, thing["at"]) and _room(state, thing["kind"]):
				_near = thing # everything else lying here comes before it, see below
			continue
		label.visible = view.master
		if away < NAMED and not thing["spread"]:
			readable.append([away, label])
		label.text = _named(thing)
		(node.get_meta("glint") as Node3D).visible = away > 1.2 and not thing["spread"]
		if not view.master and not state.is_empty() and not thing["spread"] and away < closest and _reach(state, thing["at"]):
			if _room(state, thing["kind"]):
				closest = away
				_near = thing
			elif _near.is_empty():
				_full = _named(thing)
	called = {}
	_arrows = _call_back(strewn, state) if archer else INF
	readable.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for entry: Array in readable.slice(0, 3):
		(entry[1] as Label3D).visible = true
	for id: int in _lying.keys():
		if not here.has(id):
			_lying[id].queue_free()
			_lying.erase(id)
	_burning()
	_hurrying(float(snap["tick"]))
	if panel.visible:
		if state.is_empty() or state["hp"] <= 0 or snap.get("phase", "") != "running":
			close()
		else:
			panel.refresh(state, bag(), _mates(state))
			_centre()


## The nearest arrows, shown from anywhere and through walls while the quiver is nearly empty. Returns how far they are.
func _call_back(strewn: Array, state: Dictionary) -> float:
	var least := INF
	var best: Dictionary = {}
	for heap: Dictionary in strewn:
		var away: float = (heap["at"] as Vector3).distance_to(state["pos"])
		if away < least:
			least = away
			best = heap
	if not best.is_empty() and state["arrows"] <= Hand.ARROW_FEW and least > Hand.ARROW_NEAR:
		called = best
		var label: Label3D = _lying[best["id"]].get_meta("label")
		label.text = "%s · %d м" % [_named(best), ceili(least)]
		label.no_depth_test = true
		label.fixed_size = true
		label.pixel_size = 0.0007
		label.position.y = 0.0
		label.offset.y = -45.0 # under the arrows: at the feet of whoever has been struck the crosshair is above
		label.visible = true
	return least


## What an archer with an empty quiver is told, "" for the others.
func dry(state: Dictionary) -> String:
	if not view._aiming.new_way() or not Quiver.archer(state["kind"]) or state["arrows"] > 0:
		return ""
	return Quiver.EMPTY if _arrows == INF else "%s. Ближайшие стрелы — %d м" % [Quiver.EMPTY, ceili(_arrows)]


func _named(thing: Dictionary) -> String:
	return str(Items.ALL[thing["kind"]]["name"]) + (" ×%d" % thing["n"] if thing["n"] > 1 else "")


func _centre() -> void:
	panel.reset_size()
	var room := panel.get_viewport_rect().size
	panel.position = ((room - panel.size) / 2).round()


func _put(thing: Dictionary) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.position = thing["at"]
	node.set_meta("what", [thing["kind"], thing["at"]])
	var ware: Node3D = Wares.spikes() if thing["spread"] else Wares.build(thing["kind"])
	ware.rotation.y = fposmod(float(thing["id"]) * 2.4, TAU)
	ware.scale = Vector3.ONE * (1.0 if thing["spread"] else 1.25)
	node.add_child(ware)
	var glint := MeshInstance3D.new() # a thin column of light, seen from across the yard
	var beam := CylinderMesh.new()
	beam.bottom_radius = 0.05
	beam.top_radius = 0.0
	beam.height = 1.1
	beam.radial_segments = 6
	beam.rings = 1
	glint.mesh = beam
	glint.material_override = Arena.material(Color(1.0, 0.85, 0.45, 0.28), 1.2)
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.position.y = 0.6
	node.add_child(glint)
	var label := Label3D.new()
	label.font_size = 40
	label.outline_size = 12
	label.pixel_size = 0.004
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.5
	label.modulate = Color(1.0, 0.92, 0.7)
	node.add_child(label)
	node.set_meta("label", label)
	node.set_meta("glint", glint)
	return node


func _burning() -> void:
	for id: int in view.figures:
		var lit: bool = view.figures[id].data.get("ablaze", false)
		if lit and not is_instance_valid(_flames.get(id)):
			_flames[id] = _flame(view.figures[id])
		elif not lit and is_instance_valid(_flames.get(id)):
			_flames[id].queue_free()
			_flames.erase(id)


## Streaks of light fly off the heels of whoever moves twice as fast.
func _hurrying(tick: float) -> void:
	for id: int in view.figures:
		var state: Dictionary = view.figures[id].data
		var fast: bool = not state["dead"] and maxi(int(state.get("haste", 0)), int(state.get("heels", 0))) > tick
		if fast and not is_instance_valid(_trails.get(id)):
			_trails[id] = _trail(view.figures[id])
		elif not fast and is_instance_valid(_trails.get(id)):
			_trails[id].queue_free()
			_trails.erase(id)


func _trail(figure: Node3D) -> Node3D:
	var wake := CPUParticles3D.new()
	wake.amount = 48
	wake.lifetime = 0.6
	wake.local_coords = false # they stay behind where they were shed
	wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wake.emission_box_extents = Vector3(0.22, 0.5, 0.22)
	wake.direction = Vector3.UP
	wake.spread = 20.0
	wake.gravity = Vector3.ZERO
	wake.initial_velocity_min = 0.05
	wake.initial_velocity_max = 0.35
	var streak := BoxMesh.new()
	streak.size = Vector3(0.022, 0.3, 0.022)
	wake.mesh = streak
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake.material_override = glow
	var fade := Gradient.new()
	fade.offsets = [0.0, 0.3, 1.0]
	fade.colors = [Color(1.0, 0.95, 0.6, 0.0), Color(1.0, 0.85, 0.35, 0.8), Color(1.0, 0.6, 0.1, 0.0)]
	wake.color_ramp = fade
	wake.position.y = 0.65
	figure.add_child(wake)
	return wake


func _flame(figure: Node3D) -> Node3D:
	var fire := CPUParticles3D.new()
	fire.amount = 44
	fire.lifetime = 0.6
	var wide := 1.35 if C.MONSTERS.has(figure.kind) else 1.0
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING # around the body, not inside it
	fire.emission_ring_axis = Vector3.UP
	fire.emission_ring_height = 1.3 * wide
	fire.emission_ring_radius = 0.42 * wide
	fire.emission_ring_inner_radius = 0.26 * wide
	fire.direction = Vector3.UP
	fire.spread = 12.0
	fire.gravity = Vector3(0, 2.0, 0)
	fire.initial_velocity_min = 0.5
	fire.initial_velocity_max = 1.3
	var tongue := PrismMesh.new()
	tongue.size = Vector3(0.13, 0.3, 0.05)
	fire.mesh = tongue
	var burning := StandardMaterial3D.new()
	burning.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burning.vertex_color_use_as_albedo = true
	burning.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burning.cull_mode = BaseMaterial3D.CULL_DISABLED
	fire.material_override = burning
	var fade := Gradient.new()
	fade.offsets = [0.0, 0.35, 0.75, 1.0]
	fade.colors = [Color(1.0, 0.85, 0.35, 0.9), Color(1.0, 0.5, 0.1, 0.9), Color(0.85, 0.18, 0.05, 0.7), Color(0.3, 0.05, 0.02, 0.0)]
	fire.color_ramp = fade
	fire.scale_amount_min = 0.5
	fire.scale_amount_max = 1.3
	fire.position.y = 0.85 * wide
	var light := OmniLight3D.new()
	light.light_color = FIRE
	light.light_energy = 1.4
	light.omni_range = 4.0
	fire.add_child(light)
	figure.add_child(fire)
	return fire


# --- keys and words -----------------------------------------------------------

func _mates(state: Dictionary) -> Array:
	var out: Array = []
	for id: int in view.figures:
		var other: Dictionary = view.figures[id].data
		if id != view._my_id() and C.HEROES.has(other["kind"]) and not other["dead"] and other.get("form", "") == "" and _reach(state, other["pos"]):
			out.append([id, other["name"]])
	return out.slice(0, 4)


func open() -> void:
	var state := _me()
	if view.master or state.is_empty() or state["hp"] <= 0 or view.client.snap.get("phase", "") != "running":
		return
	panel.visible = true
	view._controls.drop_held()
	view._capture(false)
	panel.refresh(state, bag(), _mates(state))
	_centre()


func close() -> void:
	if panel.visible:
		panel.visible = false
		view._capture(true)


func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()


func _order(what: String, thing: Dictionary, more: Dictionary) -> void:
	match what:
		"potion":
			view.client.send_command("skill", {"n": 5, "alt": false, "target": 0, "aim": Vector3.ZERO})
		"quick":
			quick = thing["kind"]
			view._sfx.play("ping")
			view._hud.toast("Под рукой: %s · %s" % [Items.ALL[quick]["name"], Settings.key_name("item")])
		_:
			view.client.send_command("item", {"do": what, "id": thing["id"]}.merged(more))


## Things with a use, in the order they are gone through.
func _ready_to_use() -> Array:
	return bag().filter(func(thing: Dictionary) -> bool:
		var facts: Dictionary = Items.ALL[thing["kind"]]
		return facts.has("use") and (thing["worn"] or not facts.get("bond", false)) and (not facts.has("list") or view._my_state().get("kind", "") in facts["list"]))


func at_hand() -> Dictionary:
	var usable := _ready_to_use()
	for thing: Dictionary in usable:
		if thing["kind"] == quick:
			return thing
	return usable[0] if not usable.is_empty() else {}


## A companion who died within a minute at arm's length, when a scroll can bring them back.
func fallen(state: Dictionary) -> Dictionary:
	if state["form"] != "" or state["kind"] not in Items.ALL["scroll_revivify"]["list"]:
		return {}
	var scroll: Array = bag().filter(func(thing: Dictionary) -> bool: return thing["kind"] == "scroll_revivify")
	if scroll.is_empty():
		return {}
	for id: int in view.figures:
		var other: Dictionary = view.figures[id].data
		var left: float = float(other.get("died", 0)) + C.REVIVE_TICKS - float(view.client.snap["tick"])
		if id != view._my_id() and C.HEROES.has(other["kind"]) and other["dead"] and left > 0 and Reach.near(state["pos"], other["pos"]):
			return {"id": scroll[0]["id"], "name": other["name"], "left": ceili(left / C.TPS)}
	return {}


## The friends the burst of a scroll would catch, by name.
func _in_the_fire(at: Vector3) -> PackedStringArray:
	var out := PackedStringArray()
	for id: int in view.figures:
		var other: Dictionary = view.figures[id].data
		if C.HEROES.has(other["kind"]) and other["hp"] > 0 and (id == view._my_id() or view.client.snap.get("friendly", true)) and (other["pos"] as Vector3 + Vector3(0, 0.9, 0)).distance_to(at) <= C.FIREBALL_RADIUS + 0.4:
			out.append("вы" if id == view._my_id() else str(other["name"]))
	return out


## Whether the thing at hand acts in a place that has to be seen first.
func placed() -> bool:
	var thing := at_hand()
	return not thing.is_empty() and Items.ALL[thing["kind"]].get("aim", "") == "place"


## Fills `shown` the way the server will act. See game_view._place.
func place(shown: Dictionary, from: Vector3, space: PhysicsDirectSpaceState3D, aim: Dictionary) -> void:
	shown["note"] = _named(at_hand())
	view._place_step(shown, from, space, aim["aim"])


## The key is let go: the thing is used exactly where it was shown.
func send(shown: Dictionary) -> void:
	view.client.send_command("item", {"do": "use", "id": at_hand()["id"], "target": 0, "rope": false, "aim": shown["aim"], "alt": true})


## The key of the thing at hand; Shift takes the next one, or three charges of a wand.
## Returns true when its place is to be shown first, while the key is down.
func press(other: bool) -> bool:
	var thing := at_hand()
	var dead: Dictionary = {} if view.master or other or _me().is_empty() else fallen(_me())
	if not dead.is_empty(): # nothing at hand is worth more than this minute
		view.client.send_command("item", {"do": "use", "id": dead["id"], "target": 0, "rope": false, "aim": Vector3.ZERO})
		return false
	if view.master or thing.is_empty():
		view._hud.toast("Под рукой ничего нет: сумка — %s" % Settings.key_name("bag"))
		return false
	var usable := _ready_to_use()
	if other:
		var kinds: Array = []
		for one: Dictionary in usable:
			if one["kind"] not in kinds:
				kinds.append(one["kind"])
		quick = kinds[(kinds.find(thing["kind"]) + 1) % kinds.size()]
		view._sfx.play("ping")
		view._hud.toast("Под рукой: %s" % Items.ALL[quick]["name"])
		return false
	if placed():
		return true
	var aim: Dictionary = view._aim
	var use: String = Items.ALL[thing["kind"]]["use"]
	var spell: String = Items.ALL[thing["kind"]].get("spell", "")
	if spell == "fireball" and Time.get_ticks_msec() / 1000.0 - _warned > 2.5:
		var caught := _in_the_fire(aim["aim"])
		if not caught.is_empty():
			_warned = Time.get_ticks_msec() / 1000.0
			view._hud.toast("В огне окажутся: %s. Ещё раз — всё равно читать" % ", ".join(caught))
			return false
	view.client.send_command("item", {"do": "use", "id": thing["id"], "target": view._aiming.thirsty(aim) if use == "drink" or spell == "cure" else aim["ally"] if spell in ["bless", "haste"] else aim["target"], "rope": aim["rope"], "aim": aim["aim"]})
	return false


## Before every hint: a friend in need or a held spell takes the action key away.
func forget() -> void:
	_asked = false


## Something to pick up comes before the locks and the situations of the place.
func take() -> bool:
	if not _asked or _near.is_empty() or _me().get("form", "") != "":
		return false
	view.client.send_command("item", {"do": "take", "id": _near["id"]})
	return true


func prompt(state: Dictionary, usual: String) -> String:
	var use := Settings.key_name("use")
	var dead := fallen(state)
	if not dead.is_empty():
		return "%s — Свиток возрождения: поднять %s, ещё %d с" % [Settings.key_name("item"), dead["name"], dead["left"]]
	if not _near.is_empty() and (usual == "" or _near["kind"] != Quiver.KIND or not view._aiming.new_way()): # arrows keep nobody from a lock
		_asked = true
		var facts: Dictionary = Items.ALL[_near["kind"]]
		if state["form"] != "":
			return "%s: лапами не поднять" % facts["name"]
		return "%s — поднять: %s\n%s" % [use, _named(_near), facts["text"]]
	if usual == "" and _full != "":
		return "%s: сумка полна, %s — разобрать" % [_full, Settings.key_name("bag")]
	return usual


## What the ability line says about the thing at hand.
func key_line(state: Dictionary) -> String:
	var bag_key := "%s Сумка" % Settings.key_name("bag")
	var thing := at_hand()
	if thing.is_empty() or state["form"] != "":
		return bag_key + "    "
	return "%s %s%s    %s    " % [Settings.key_name("item"), Items.ALL[thing["kind"]]["name"], " ×%d" % (thing["n"] if not Items.ALL[thing["kind"]].has("charges") else thing["left"]), bag_key]


## The page of the hero: what is worn and what was drunk.
func sheet(state: Dictionary, text: String) -> String:
	var worn: Array = state.get("worn", [])
	if not worn.is_empty():
		text += "\nНа вас: " + "; ".join(PackedStringArray(worn.map(func(kind: String) -> String: return "%s (%s)" % [Items.ALL[kind]["name"], Items.ALL[kind]["text"]]))) + "."
	var brews: Array = state.get("brews", [])
	if not brews.is_empty():
		text += "\nДействуют до отдыха: " + ", ".join(PackedStringArray(brews.map(func(brew: String) -> String: return Items.BREWS[brew]))) + "."
	return text


# --- events -------------------------------------------------------------------

func _toss(data: Dictionary) -> void:
	var node: Node3D = Wares.build(data["kind"])
	view.add_child(node)
	var from: Vector3 = data["from"]
	var to: Vector3 = data["to"]
	node.position = from
	var time := clampf(from.distance_to(to) / 14.0, 0.12, 0.45)
	var tween := node.create_tween()
	tween.tween_method(func(k: float) -> void:
		node.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.6, 0)
		node.rotation = Vector3(k * 9.0, k * 4.0, 0), 0.0, 1.0, time)
	tween.tween_callback(func() -> void:
		_splash(to, FIRE if Items.ALL[data["kind"]]["harm"] == "fire" else ACID)
		view._sfx.play("gear_glass")
		node.queue_free())


func _splash(at: Vector3, color: Color) -> void:
	var drops := CPUParticles3D.new()
	drops.amount = 30
	drops.lifetime = 0.7
	drops.one_shot = true
	drops.explosiveness = 0.95
	drops.direction = Vector3.UP
	drops.spread = 80.0
	drops.initial_velocity_min = 1.5
	drops.initial_velocity_max = 4.0
	drops.gravity = Vector3(0, -9.0, 0)
	var drop := SphereMesh.new()
	drop.radius = 0.035
	drop.height = 0.07
	drop.radial_segments = 6
	drop.rings = 3
	drops.mesh = drop
	drops.material_override = Arena.material(color, 1.8)
	view.add_child(drops)
	drops.position = at
	drops.emitting = true
	drops.finished.connect(drops.queue_free)


func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	var who: String = view._who(actor)
	var hud: Node = view._hud
	var mine: bool = actor == view._my_id() and not view.master
	var facts: Dictionary = Items.ALL.get(data.get("kind", ""), {})
	var piece: String = str(facts.get("name", "")) + (" ×%d" % data["n"] if int(data.get("n", 1)) > 1 else "")
	match event["kind"]:
		"gathered": # the line of the keys counts them, and nothing more is said
			if mine:
				view._sfx.play("gear_take")
		"took":
			hud.add_log("%s · поднимает: %s" % [who, piece])
			if mine:
				hud.toast("%s — %s" % [piece, facts["text"]])
			view._sfx.play("gear_take")
		"gave":
			hud.add_log("%s отдаёт %s: %s" % [who, view._who(data["to"]), piece])
			if data["to"] == view._my_id() and not view.master:
				hud.toast("%s: вам %s · %s" % [who, piece, Settings.key_name("bag")])
			view._sfx.play("gear_take")
		"dropped":
			hud.add_log("%s кладёт на землю: %s" % [who, piece])
			view._sfx.play("gear_drop")
		"spilled":
			hud.add_log("%s: вещи рассыпались рядом (%d)" % [who, data["count"]])
			view._sfx.play("gear_drop")
		"granted":
			if actor == 0:
				hud.add_log("На земле появляется: %s" % facts["name"])
			else:
				hud.add_log("Мастер даёт %s: %s" % [who, facts["name"]])
				if mine:
					hud.toast("Мастер даёт вам: %s · %s" % [facts["name"], Settings.key_name("bag")])
			view._sfx.play("gear_take")
		"donned":
			hud.add_log("%s надевает: %s" % [who, facts["name"]] if facts["slot"] != "" else "%s носит с собой: %s" % [who, facts["name"]])
			if mine:
				hud.toast("%s: %s" % [facts["name"], facts["text"]])
			view._sfx.play("gear_wear")
		"doffed":
			hud.add_log("%s снимает: %s" % [who, facts["name"]])
			view._sfx.play("gear_wear")
		"drank":
			hud.add_log("%s · %s » %s%s" % [who, facts["name"], view._who(data["target"]), ": +%d HP" % data["amount"] if facts.has("heal") else ": " + str(facts["text"])])
			view._float_text(data["target"], "+%d" % data["amount"] if facts.has("heal") else str(Items.BREWS.get(facts.get("brew", ""), "невидимость" if facts.get("brew", "") == "invisible" else "ускорение")).capitalize(), Color(0.45, 1.0, 0.55) if facts.has("heal") else Color(0.6, 0.85, 1.0))
			view._sfx.play("gear_drink")
		"flask":
			_toss(data)
			if view.figures.has(actor):
				view.figures[actor].hurl()
			if data["target"] != 0:
				hud.add_log("%s · %s » %s: ЛОВ %d%+d против СЛ %d · %s" % [who, facts["name"], view._who(data["target"]), data["face"], data["bonus"], data["dc"], "увернулся" if data["saved"] else "%d урона" % data["damage"]])
				view._float_text(data["target"], "Мимо" if data["saved"] else "−%d" % data["damage"], Color(0.8, 0.85, 0.9) if data["saved"] else (FIRE if facts["harm"] == "fire" else ACID))
			else:
				hud.add_log("%s · %s: в верёвку" % [who, facts["name"]])
		"kindled":
			hud.add_log("%s горит: 1d4 каждые %s" % [who, Clock.ROUND])
			if mine:
				hud.toast("Вы горите! %s — упасть и сбить пламя" % Settings.key_name("use"))
			view._sfx.play("surge_fire")
		"scorched":
			view._float_text(actor, "−%d" % data["damage"], FIRE)
			hud.add_log("%s: огонь −%d" % [who, data["damage"]])
		"doused":
			if data["by"] == "":
				hud.add_log("%s падает и сбивает пламя" % who)
			else:
				hud.add_log("%s: пламя погасло · %s" % [who, "волна" if data["by"] == "wave" else str(Grimoire.ALL[data["by"]]["name"])])
		"scattered":
			hud.add_log("%s рассыпает калтропы" % who)
			view._sfx.play("gear_drop")
		"snagged":
			hud.add_log("%s на калтропах: %s%s" % [who, "" if data.get("whole", false) else "ЛОВ %d%+d против СЛ %d · " % [data["face"], data["bonus"], data["dc"]], "переступил" if data["saved"] else "наколол ногу, стоит " + Clock.ROUND])
			if not data["saved"]:
				view._float_text(actor, "Наколол ногу", Color(0.85, 0.85, 0.9))
				view._sfx.play("gear_drop")
		"pearl":
			hud.add_log("%s · Жемчужина силы: ячейка %s круга вернулась" % [who, ["I", "II", "III"][int(data["circle"]) - 1]])
			view._float_text(actor, "+ячейка", Color(0.9, 0.9, 1.0))
			view._sfx.play("gear_wear")
		"heels":
			hud.add_log("%s щёлкает каблуками: %s" % [who, "%s вдвое быстрее, осталось %s" % [Clock.MINUTE, Clock.span(int(data["left"]) * C.HEELS_TICKS)] if data["on"] else "снова обычный шаг"])
			view._sfx.play("gear_wear")
		"hasted":
			hud.add_log("%s ускоряется на %s%s" % [who, Clock.A_MINUTE, "" if data["by"] in [0, actor] else " · " + view._who(data["by"])])
			view._float_text(actor, "Ускорение", Color(1.0, 0.85, 0.35))
			if view.figures.has(data["by"]):
				view.figures[data["by"]].cast()
			view._sfx.play("heal")
		"slowed_down":
			hud.add_log("%s: Ускорение кончилось%s" % [who, ", раунд без сил" if data["tired"] else ""])
			if mine and data["tired"]:
				hud.toast("Ускорение кончилось: раунд вы без сил")
		"revived":
			hud.add_log("%s возвращает к жизни: %s" % [view._who(data["by"]), who])
			view._burst(view.figures[actor].position + Vector3(0, 0.6, 0) if view.figures.has(actor) else Vector3.ZERO, 1.2, Color(1.0, 0.75, 0.6))
			view._float_text(actor, "Снова жив!", Color(1.0, 0.8, 0.7))
			if mine:
				hud.toast("Вас вернули к жизни: 1 HP, вы лежите")
			view._sfx.play("heal")
		"scroll_read":
			hud.add_log("%s · %s%s" % [who, facts["name"], ": ещё %d" % data["left"] if data["left"] > 0 else " рассыпается"])
			if view.figures.has(actor): # the paper burns off in the reader's hand
				view._burst(view.figures[actor].position + Vector3(0, 1.3, 0), 0.5, Wares.LOOKS[data["kind"]][1])
			view._sfx.play("gear_wear")
		"deciphered":
			hud.add_log("%s читает %s: %d%+d против СЛ %d · %s" % [who, str(facts["name"]).to_lower(), data["face"], data["bonus"], data["dc"], "разобрано" if data["success"] else "письмена погасли"])
			if mine and not data["success"]:
				hud.toast("Круг выше вашего: письмена погасли, свиток пуст")
		"crumbled":
			hud.add_log("%s: %s рассыпался пеплом" % [who, str(facts["name"]).to_lower()])
		"evaded":
			hud.add_log("%s · Кольцо уклонения: %sзарядов %d" % [who, "" if view._aiming.new_way() else "спасбросок удался, ", data["left"]])
			view._float_text(actor, "Уклонение!", Color(0.6, 1.0, 0.75))
			view._sfx.play("gear_wear")
		_:
			return false
	return true
