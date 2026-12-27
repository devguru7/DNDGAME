extends Node
## The species' part of the player's screen: the gift key and what it would do, the lines
## about the gifts, what their events look and sound like, clockwork boxes and the steps a
## dwarf feels through the stone. It decides nothing: distances and shapes are the ones the
## server asks (core/kin.gd, sim/kindred.gd).

const C := preload("res://core/config.gd")
const HandView := preload("res://view/hand_view.gd")
const Turns := preload("res://core/turns.gd")
const Clock := preload("res://core/clock.gd")
const Kin := preload("res://core/kin.gd")
const Skills := preload("res://core/skills.gd")
const Following := preload("res://core/pets.gd")
const Map := preload("res://core/map.gd")
const Forms := preload("res://core/forms.gd")
const Landing := preload("res://core/landing.gd")
const Marker := preload("res://view/marker.gd")
const Settings := preload("res://view/settings.gd")
const Surge := preload("res://view/surge.gd")
const Arena := preload("res://sim/arena.gd")
const Bard := preload("res://sim/bard.gd") # only for where a point before a wall is
const Kindred := preload("res://sim/kindred.gd") # only for the shape of the breath
const Sorcerer := preload("res://sim/sorcerer.gd") # only for where a mouth is

const GIFT := 9 # the number of the gift key among the abilities of controls.gd

## What a gift does, for the moment it is chosen.
const TEXTS := {
	"step": "до 9 м в видимое место, бонусным действием",
	"stride": "час на 3 м быстрее, вам или союзнику под прицелом",
	"trackless": "час Скрытность всей группы рядом +10, держите заклинание",
	"faerie": "квадрат 6 м: кто не увернулся, светится, по нему бьют с преимуществом",
	"darkness": "шар тьмы 4,5 м, внутри не видит никто",
	"stone_sense": Clock.TEN_MINUTES + " чувствуете шаги врагов через камень",
	"illusion": "звук до 9 м от вас: туда пойдут те, кто вас не видит",
	"toy": "поставить шкатулку, а рядом с ней — завести: на звон сойдутся",
	"jaunt": "до 9 м в видимое место, бонусным действием",
	"burn": "наготове: следующее попадание сильнее на 1d10 огнём",
	"chill": "наготове: следующее попадание +1d6 холодом и замедлит",
	"tumble": "наготове: следующее попадание свалит с ног",
	"endure": "наготове: погасит часть раны реакцией",
	"thunder": "наготове: ранившего вас ударит гром",
	"large": Clock.TEN_MINUTES + " выше на треть и быстрее; нужно место. Ещё раз — вернуться",
	"hide": "спрятаться за укрытием или за спиной того, кто крупнее",
	"rush": "рывок бонусным действием и 3 временных HP",
	"fire_bolt": "2d10 огнём, до 36 м; жжёт верёвку и замки",
	"retort": "наготове: ранившему вас 2d10 огнём, реакцией",
	"spray": "2d12 ядом, до 9 м",
	"sickness": "2d8 ядом, до 18 м, и отравит на раунд",
	"hold": "человек не шевельнётся, пока не вырвется; до 18 м",
	"touch": "2d10 вплотную, и раунд цель не лечится",
	"vigor": "2d4+4 временных HP",
	"enfeeble": "враг бьёт слабее на 1d8, пока не стряхнёт; до 18 м",
	"cone": "2d10 стихией предка, конус 4,5 м",
	"line": "2d10 стихией предка, полоса 9 м",
}
const TONES := {"human": Color(1.0, 0.85, 0.45), "elf": Color(0.55, 0.95, 0.8), "dwarf": Color(0.85, 0.7, 0.5), "gnome": Color(1.0, 0.7, 0.35), "goliath": Color(0.7, 0.85, 1.0),
	"halfling": Color(1.0, 0.95, 0.55), "orc": Color(0.95, 0.35, 0.25), "tiefling": Color(0.95, 0.4, 0.55), "dragonborn": Color(1.0, 0.6, 0.3)}

var view: Node

var _gift := ""
var _toys: Array[Node3D] = []
var _toys_at: Array = []
var _steps: Dictionary = {} # id of a foe -> the ring that shows it through the walls
var _ring_mesh: TorusMesh


func setup(game_view: Node) -> void:
	view = game_view


# --- the key -----------------------------------------------------------------------------

func gifts(state: Dictionary) -> Array:
	return Kin.gifts(state.get("kin", ""), state.get("line", ""))


## The chosen gift, or "" when the species has none.
func gift(state: Dictionary) -> String:
	var all := gifts(state)
	if _gift not in all:
		_gift = "" if all.is_empty() else str(all[0])
	return _gift


## Beside the gift of hiding: whether there is any here, and what will hinder it.
func hiding() -> String:
	return view.watched() + Skills.rattle(view.client.snap.get("mail", ""))


## Returns whether the gift waits for the key to be let go, with its place shown meanwhile.
func press(state: Dictionary, other: bool, aim: Dictionary) -> bool:
	var all := gifts(state)
	var now := gift(state)
	if now == "":
		view.tell("%s: дары этого вида действуют сами" % Kin.title(state.get("kin", ""), state.get("line", "")))
		return false
	if other:
		if all.size() > 1:
			_gift = all[(all.find(now) + 1) % all.size()]
		view.tell("%s — %s%s" % [Kin.GIFTS[_gift]["name"], TEXTS[_gift], hiding() if _gift == "hide" else ""])
		return false
	if placed(state):
		return true
	send(state, {"aim": aim["aim"], "yaw": view.yaw_now()}, aim)
	return false


func placed(state: Dictionary) -> bool:
	var now := gift(state)
	return now != "" and state.get("form", "") == "" and (Kin.GIFTS[now]["aim"] in ["place", "front"] or now == "hold" or not view._shots.told(now).is_empty())


func send(state: Dictionary, shown: Dictionary, aim: Dictionary) -> void:
	var now := gift(state)
	var target: int = aim["ally"] if Kin.GIFTS[now]["aim"] == "ally" else aim["target"] if Kin.GIFTS[now]["aim"] == "foe" else 0
	view.client.send_command("kin", {"id": now, "target": shown["target"] if shown.has("shot") else target, "aim": shown["aim"], "yaw": float(shown["yaw"])}.merged(view._controls.seen(shown)))


## Fills `shown` the way the server will act. See game_view._place.
func place(shown: Dictionary, aim: Dictionary, yaw: float) -> void:
	var state: Dictionary = view.hero()
	var me: Node3D = view.figures[state["id"]]
	var eye := me.position + Vector3(0, Forms.eyes(state), 0)
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	var dir := Vector3(-sin(yaw), 0, -cos(yaw))
	var tone: Color = TONES[state["kin"]]
	match gift(state):
		"step", "jaunt":
			view._place_step(shown, me.position, space, aim["aim"])
		"darkness":
			view._abyss.place(shown, 2, aim)
		"hold":
			view._abyss.place(shown, 3, aim)
		"faerie":
			var center := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, aim["aim"], C.SOLID)), aim["aim"])
			if eye.distance_to(aim["aim"]) > C.HOLD_RANGE:
				shown["reason"] = "Слишком далеко: до %d м" % C.HOLD_RANGE
			view._marker.strip(Vector3(center.x, view._floor(center), center.z) - dir * 3.0, dir, 6.0, 6.0, Marker.BAD if shown["reason"] != "" else tone)
			if shown["reason"] == "":
				view._caught(shown, func(other: Node) -> bool:
					return other.data["hp"] > 0 and not other.data["falling"] and Bard.in_square(center, dir, other.position, 6.0) and Landing.clear(space, center + Vector3(0, 0.6, 0), view._at(other, 1.5)))
				shown["note"] = str(shown["note"]).replace("Заденет", "Осветит")
		"illusion":
			var at := Bard.middle(space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, aim["aim"], C.SOLID)), aim["aim"])
			at.y = Map.height_at(at.x, at.z)
			if eye.distance_to(aim["aim"]) > C.KIN_SOUND_RANGE:
				shown["reason"] = "Слишком далеко: до %d м" % C.KIN_SOUND_RANGE
			elif not Map.walkable(at.x, at.z):
				shown["reason"] = "Там никто не услышит: выберите место на земле"
			view._marker.ring(at, 0.6, Marker.BAD if shown["reason"] != "" else tone)
			shown["note"] = "Сюда придут те, кто не видит героев"
		"cone", "line":
			var shape := gift(state)
			var element: String = Kin.BREATHS[state["line"]]
			var tip := Sorcerer.mouth(me.position, Forms.height(state))
			if shape == "cone":
				view._marker.cone(me.position, dir, C.BREATH_LENGTH, Surge.tone(element))
			else:
				view._marker.strip(me.position, dir, C.KIN_LINE, C.KIN_LINE_HALF * 2.0, Surge.tone(element))
			view._caught(shown, func(other: Node) -> bool:
				return other != me and not other.data["falling"] \
					and Kindred.reaches(tip, dir, shape, view._at(other, 1.0), C.MONSTERS.get(other.kind, Forms.of(other.data)).get("radius", C.ACTOR_RADIUS)) \
					and (Landing.clear(space, tip, view._at(other, 1.5)) or Landing.clear(space, tip, view._at(other, 0.5))))


# --- lines on the screen --------------------------------------------------------------------

func left(state: Dictionary, name: String) -> int:
	return int(Kin.GIFTS[name]["times"]) - int(state["blood"]["used"].get(Kin.pool(name), 0))


func resources(state: Dictionary, tick: float) -> PackedStringArray:
	var out := PackedStringArray()
	var now := gift(state)
	if now == "" or not state.has("blood"):
		return out
	var entry: Dictionary = Kin.GIFTS[now]
	if state["form"] != "":
		out.append("Дары вида спят в чужом облике")
		return out
	var line: String = "%s: %s" % [Settings.key_name("gift"), entry["name"]]
	if entry["times"] > 0:
		line += "  %d из %d" % [maxi(0, left(state, now)), entry["times"]]
		if left(state, now) <= 0 and entry.has("circle"):
			line += " · дальше ячейкой %s" % ["I", "II", "III"][int(entry["circle"]) - 1]
	if entry.get("ready", false):
		line += " · наготове" if state["blood"]["ready"] else " · придержан"
	if Following.reins(int(state["mount"]), now) != "":
		line += " · не верхом"
	out.append(line)
	if gifts(state).size() > 1:
		out.append("Shift+%s — другой дар" % Settings.key_name("gift"))
	if state["kin"] == "orc":
		out.append("Стойкость орка: " + ("вернёт долгий отдых" if state["blood"]["used"].get("relentless", 0) > 0 else "спасёт от падения"))
	if state["blood"]["tremor"] > tick:
		out.append("Чувство камня: %s%s" % [_clock(state["blood"]["tremor"] - tick), "" if Map.stone(state["pos"].x, state["pos"].z) else " · здесь не камень"])
	if state.get("large", 0) > tick:
		out.append("Великанский рост: %s" % _clock(state["large"] - tick))
	return out


static func _clock(ticks: float) -> String:
	return "%d:%02d" % [int(ticks / C.TPS) / 60, int(ticks / C.TPS) % 60]


## The hero's own sheet with the species in it. A species may change the hit points.
func sheet(state: Dictionary, text: String) -> String:
	var kin: String = state.get("kin", "")
	if kin == "":
		return text
	text = text.replace("· HP %d" % C.HEROES[state["kind"]]["max_hp"], "· HP %d" % state["max_hp"])
	text += "\n" + Kin.describe(kin, state["line"])
	var names := PackedStringArray()
	for id: String in gifts(state):
		names.append("%s: %s" % [Kin.GIFTS[id]["name"], TEXTS[id]])
	return text + ("" if names.is_empty() else "\n%s (Shift — другой). %s." % [Settings.key_name("gift"), ". ".join(names)])


func key_line(state: Dictionary, tick: float) -> String:
	var now := gift(state)
	if now == "" or state["form"] != "":
		return ""
	var cost: String = Kin.GIFTS[now]["cost"]
	var takes: String = Turns.BONUS if cost == "bonus" else "" if not view._aiming.new_way() else Turns.MAGIC if Kin.GIFTS[now].get("magic", false) else {"action": Turns.ACTION, "attack": Turns.BLOW}.get(cost, "")
	return "%s %s%s    " % [Settings.key_name("gift"), Kin.short(now), ("" if takes == "" else view.turn_wait(state, takes, tick)) + (view.hurry_note() if now == "rush" else "")]


## Beside a clockwork box anybody may wind it.
func prompt(state: Dictionary) -> String:
	for toy: Dictionary in view.client.snap.get("toys", []):
		if (toy["at"] as Vector3).distance_to(state["pos"]) <= C.REACH and state["form"] == "":
			return "%s — завести шкатулку: на звон сойдутся те, кто вас не видит" % Settings.key_name("use")
	return ""


# --- what lies and what is felt ---------------------------------------------------------------

func refresh() -> void:
	var now: Array = (view.client.snap.get("toys", []) as Array).map(func(toy: Dictionary) -> Vector3: return toy["at"])
	if now != _toys_at:
		_toys_at = now
		for toy in _toys:
			toy.queue_free()
		_toys.clear()
		for at: Vector3 in now:
			var toy := box()
			toy.position = at
			view.add_child(toy)
			_toys.append(toy)
	var felt := {}
	for entry: Array in view.client.snap.get("felt", []):
		felt[entry[0]] = true
	for id: int in _steps.keys():
		if not felt.has(id) or not view.figures.has(id):
			_steps[id].queue_free()
			_steps.erase(id)
	var beat := fposmod(Time.get_ticks_msec() * 0.0012, 1.0)
	for id: int in felt:
		if not view.figures.has(id):
			continue
		if not _steps.has(id):
			_steps[id] = _step_ring()
			view.add_child(_steps[id])
		_steps[id].position = view.figures[id].position + Vector3(0, 0.05, 0)
		_steps[id].scale = Vector3.ONE * lerpf(0.4, 1.3, beat)
		(_steps[id].material_override as StandardMaterial3D).albedo_color.a = 0.75 * (1.0 - beat)


func _step_ring() -> MeshInstance3D:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.55
		_ring_mesh.outer_radius = 0.62
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 4
	var node := MeshInstance3D.new()
	node.mesh = _ring_mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = TONES["dwarf"]
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.no_depth_test = true # that is the point: through the walls
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## A gnome's box: brass corners, a key in the side and a small horn on top.
static func box() -> Node3D:
	var node := Node3D.new()
	node.add_child(Arena.box_mesh(Vector3(0.24, 0.16, 0.18), Arena.WOOD, Vector3(0, 0.1, 0)))
	node.add_child(Arena.box_mesh(Vector3(0.26, 0.03, 0.2), Arena.BRASS, Vector3(0, 0.03, 0)))
	node.add_child(Arena.box_mesh(Vector3(0.26, 0.03, 0.2), Arena.BRASS, Vector3(0, 0.18, 0)))
	node.add_child(Arena.box_mesh(Vector3(0.07, 0.02, 0.02), Arena.BRASS, Vector3(0.155, 0.11, 0)))
	node.add_child(Arena.box_mesh(Vector3(0.02, 0.09, 0.04), Arena.BRASS, Vector3(0.195, 0.11, 0)))
	var horn := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.085
	cone.bottom_radius = 0.015
	cone.height = 0.16
	cone.radial_segments = 10
	horn.mesh = cone
	horn.material_override = Arena.material(Arena.BRASS)
	horn.position = Vector3(-0.03, 0.27, 0)
	horn.rotation.x = -0.5
	node.add_child(horn)
	return node


## A ring that runs over the floor: a step in the stone, a sound.
func _wave(at: Vector3, radius: float, color: Color) -> void:
	var node := _step_ring()
	(node.material_override as StandardMaterial3D).albedo_color = Color(color, 0.8 if Settings.read("flashes") else 0.4)
	(node.material_override as StandardMaterial3D).no_depth_test = false
	node.position = at + Vector3(0, 0.06, 0)
	node.scale = Vector3.ONE * 0.2
	view.add_child(node)
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "scale", Vector3(radius / 0.62, 1.0, radius / 0.62), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(node.material_override, "albedo_color:a", 0.0, 0.9)
	tween.chain().tween_callback(node.queue_free)


# --- what has happened --------------------------------------------------------------------------

func _chest(id: int) -> Vector3:
	return view._at(view.figures[id], 1.2) if view.figures.has(id) else Vector3.ZERO


## Returns whether the event was one of the species' own.
func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	var figure: Node = view.figures.get(actor)
	var hud: Node = view._hud
	var who: String = view._who(actor)
	var tone: Color = TONES.get(figure.kin if figure != null else "", TONES["human"])
	var bright: bool = Settings.read("flashes")
	match event["kind"]:
		"dart":
			if figure != null:
				figure.cast()
			var start: Vector3 = figure.hand_at(data["from"]) if figure != null else data["from"]
			view.add_child(Surge.bolt(start, data["to"], data["element"], 0.7, 34.0, bright))
			view._sfx.play("surge_" + data["element"] if data["element"] != "necrotic" else "abyss_ray")
		"faerie":
			if figure != null:
				figure.cast()
			view.add_child(Surge.splash(data["at"] + Vector3(0, 0.8, 0), "psychic", 3.2, bright, 44))
			hud.add_log("%s: Волшебный огонь, спасбросок ЛОВ против СЛ %d%s" % [who, data["dc"], "" if not data["victims"].is_empty() else " · никого не задело"])
			for victim: Dictionary in data["victims"]:
				hud.add_log("  %s: %s%s" % [view._who(victim["actor"]), HandView.thrown(victim), "увернулся" if victim["saved"] else "светится: по нему бьют с преимуществом"])
				view._float_text(victim["actor"], "увернулся" if victim["saved"] else "светится", Color(0.85, 0.85, 0.9) if victim["saved"] else Color(0.95, 0.6, 0.95))
			view._sfx.play("surge_craft")
		"enfeeble":
			hud.add_log("%s: Луч слабости · %s: спасбросок ТЕЛ %d + %d против СЛ %d · %s" % [who, view._who(data["target"]), data["face"], data["bonus"], data["dc"], "помеха одному удару" if data["saved"] else "бьёт слабее на 1d8"])
			view._float_text(data["target"], "устоял" if data["saved"] else "слабеет", Color(0.7, 0.9, 0.7))
		"chilled":
			hud.add_log("  %s: раунд не лечится" % who)
		"thunderclap":
			view.add_child(Surge.splash(_chest(data["target"]), "thunder", 1.1, bright))
			hud.add_log("  %s: раскат грома в ответ, -%d" % [view._who(data["target"]), data["damage"]])
			view._float_text(data["target"], "-%d" % data["damage"], Color(0.8, 0.85, 1.0))
			view._sfx.play("surge_thunder")
		"endure":
			hud.add_log("  %s: Стойкость камня гасит %d" % [who, data["held"]])
			view._float_text(actor, "камень −%d" % data["held"], tone)
			view._sfx.play("kin_stone")
		"relentless":
			hud.add_log("%s: Непреклонная стойкость — остаётся на ногах с 1 HP" % who)
			view._float_text(actor, "НЕ ПАДАЕТ", tone, Vector3.ZERO, 88)
			if figure != null:
				figure.cast("defy")
				view._burst(_chest(actor), 1.1, tone)
			if actor == view._my_id():
				hud.toast("Кровь орка удержала вас: 1 HP. До долгого отдыха это больше не поможет")
			view._sfx.play("kin_defy")
		"luck":
			hud.add_log("  %s: удача полурослика — единица перебрасывается, теперь %d" % [who, data["face"]])
			view._float_text(actor, "удача!", tone)
			view._sfx.play("kin_luck")
		"grow":
			hud.add_log("%s: %s" % [who, "растёт, как великан" if data["large"] else "снова своего роста"])
			if figure != null:
				if data["large"]:
					figure.cast("defy")
				_wave(figure.position, 1.6, tone)
			view._sfx.play("kin_grow")
		"tremor":
			hud.add_log("%s слушает камень" % who)
			if figure != null:
				figure.cast("track")
				_wave(figure.position, 6.0, tone)
			view._sfx.play("kin_stone")
		"sound":
			var toy: bool = data["what"] == "toy"
			if figure != null:
				figure.cast("track" if toy else "")
			_wave(data["at"], 5.0, TONES["gnome"])
			hud.add_log("%s: %s · %s" % [who, "шкатулка звенит" if toy else "звук-обманка", "никто не обернулся" if data["heard"] == 0 else "пошли на звук: %d" % data["heard"]])
			view._float_text(0, "дзинь-дзинь" if toy else "«Эй, сюда!»", TONES["gnome"], data["at"] + Vector3(0, 1.0, 0), 52)
			view._sfx.play("kin_toy" if toy else "kin_voice")
		"toy":
			if figure != null:
				figure.cast("track")
			hud.add_log("%s ставит заводную шкатулку" % who)
			view._sfx.play("chain")
		"bolster":
			hud.add_log("%s: Псевдожизнь, +%d временных HP" % [who, data["amount"]])
			if figure != null:
				figure.cast()
				view._burst(_chest(actor), 0.8, Color(0.55, 0.9, 0.6))
			view._float_text(actor, "+%d врем." % data["amount"], Color(0.6, 0.95, 0.65))
			view._sfx.play("abyss_boon")
		"rush":
			hud.add_log("%s: Прилив сил, рывок и +%d временных HP" % [who, data["amount"]])
			view._float_text(actor, "рывок", tone)
			if figure != null:
				_wave(figure.position, 1.2, tone)
			view._sfx.play("roar")
		_:
			return false
	return true


## What the blood adds to the line of a blow.
static func extras(data: Dictionary) -> String:
	var out := ""
	if data.has("savage"):
		out += " · Дикий атакующий: %d или %d" % data["savage"]
	if data.has("giant"):
		var sum: int = (data["giant"]["faces"] as Array).reduce(func(total: int, face: int) -> int: return total + face, 0)
		out += {"fire": " · огонь великана +%d" % sum, "frost": " · стужа великана +%d, цель медленнее" % sum}.get(data["giant"]["line"], " · поступь холма: сбит с ног")
	return out
