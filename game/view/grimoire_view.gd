extends Node
## The book's part of the player's screen: four keys for the prepared spells, where each of
## them would act, what its events look and sound like, what lasts on the ground and on the
## bodies, and the page itself. It decides nothing: shapes, distances and choices come from
## the tables the server asks (core/grimoire.gd, sim/grimoire.gd).

const C := preload("res://core/config.gd")
const Turns := preload("res://core/turns.gd")
const G := preload("res://core/grimoire.gd")
const Map := preload("res://core/map.gd")
const Pact := preload("res://core/pact.gd")
const Forms := preload("res://core/forms.gd")
const Skills := preload("res://core/skills.gd")
const Landing := preload("res://core/landing.gd")
const Reach := preload("res://core/reach.gd")
const Conditions := preload("res://core/conditions.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Marker := preload("res://view/marker.gd")
const Settings := preload("res://view/settings.gd")
const Spellwork := preload("res://view/spellwork.gd")
const Surge := preload("res://view/surge.gd")
const Page := preload("res://view/grimoire_panel.gd")
const PetsView := preload("res://view/pets_view.gd")
const Pets := preload("res://core/pets.gd")
const Rules := preload("res://sim/grimoire.gd") # only for shapes and how far a servant gets
const Druid := preload("res://sim/druid.gd") # only for where the floor is

const FIRST := 11 # the numbers of the four keys among the abilities of controls.gd
const LEAVED := 100 # and of the spells of the living book, by their place in the table
const REACH := 14.0 # the badges over the heads are read from this far

## What lies on the keys until the player has chosen otherwise.
const LAID := {
	"bard": ["thunderwave", "hideous_laughter", "shatter", "mirror_image"], "priest": ["guiding_bolt", "spiritual_weapon", "spirit_guardians", "sanctuary"],
	"druid": ["thunderwave", "moonbeam", "conjure_animals", "produce_flame"], "paladin": ["heroism", "divine_favor", "find_steed", "aid"],
	"ranger": ["goodberry"], "sorcerer": ["ray_of_frost", "burning_hands", "mirror_image", "lightning_bolt"],
	"warlock": ["hideous_laughter", "vampiric_touch", "true_strike", "stinking_cloud"], "wizard": ["find_familiar", "sleep", "web", "lightning_bolt"],
}
## What a second press does while the spell lasts.
const AGAIN := {"expeditious_retreat": "Рывок ещё раз", "goodberry": "Съесть ягоду", "produce_flame": "Бросить огонь", "flame_blade": "Удар горящим клинком", "vampiric_touch": "Новое касание",
	"heat_metal": "Жечь снова", "gust_of_wind": "Повернуть ветер", "spiritual_weapon": "Послать молот", "flaming_sphere": "Катить шар", "moonbeam": "Передвинуть луч", "conjure_animals": "Послать стаю"}
## What a failed save or a touch means when there is no wound to tell of.
const FAILS := {"grease": "падает", "sleet_storm": "падает", "gust_of_wind": "сдут", "bane": "порча", "slow": "замедлен", "bestow_curse": "проклят", "phantasmal_force": "видит кошмар", "mind_spike": "открыт",
	"enlarge": "уменьшен", "hideous_laughter": "хохочет", "blindness": "", "sleep": "цепенеет", "color_spray": "", "web": "", "stinking_cloud": ""}
const SOUNDS := {"web": ["book_web", 1.5], "flaming_sphere": ["surge_fire", 1.5], "moonbeam": ["book_moon", 1.5], "spirit_guardians": ["book_choir", 1.6], "conjure_animals": ["growl", 1.3], "sleet_storm": ["surge_cold", 1.4],
	"stinking_cloud": ["surge_poison", 1.2], "grease": ["book_grease", 1.4], "gust_of_wind": ["book_wind", 1.4], "wind_wall": ["book_wind", 1.2], "phantasmal_force": ["book_ghost", 1.3], "heat_metal": ["book_iron", 1.3],
	"acid_arrow": ["surge_acid", 1.5], "hideous_laughter": ["book_laugh", 1.3], "ice_knife": ["surge_cold", 1.2], "slow": ["book_clock", 1.4], "sleep": ["book_sleep", 1.4], "warding_bond": ["book_bond", 1.4]}
const TOLD := ["web", "sleep", "hideous_laughter", "blindness", "color_spray", "goodberry"]
const HURTFUL := ["bane", "hideous_laughter", "sleep", "blindness", "heat_metal", "mind_spike", "phantasmal_force", "bestow_curse", "slow", "acid_arrow"]

signal opened # the practice yard waits for it
signal pressed(id: String)

var view: Node
var panel := Page.new()

var _zones: Dictionary = {} # n -> {"node", "id", "goal", "more"}
var _worn: Dictionary = {} # "n:who" -> {"node", "id", "who", "n"}
var _ghosts: Dictionary = {} # n -> {"who", "all": [figures], "id"}
var _badges: Dictionary = {} # who -> {"node", "what"}
var _away: Dictionary = {} # who -> true while another world holds them


func setup(game_view: Node) -> void:
	view = game_view
	view._hud.add_child(panel)
	panel.order.connect(_order)
	panel.closed.connect(close)


# --- the book --------------------------------------------------------------------------

func book() -> Dictionary:
	return view.client.snap.get("book", {})


static func reads(state: Dictionary) -> bool:
	return G.ROOM.has(state.get("kind", ""))


func ready(state: Dictionary) -> Array:
	return G.ready(state["kind"], book().get("studied", [])).filter(func(id: String) -> bool: return G.ALL.has(id)) if reads(state) else []


## What lies on the four keys: the player's choice, then the usual set, then whatever is left.
func keys(state: Dictionary) -> Array:
	var own := ready(state).filter(func(id: String) -> bool: return G.ALL[id]["shape"] != "auto")
	var saved: Array = Settings.pages.get(state["kind"], {}).get("keys", [])
	var out: Array = []
	for i in G.KEYS:
		var id: String = saved[i] if i < saved.size() else ""
		out.append(id if id in own and id not in out else "")
	for id: String in LAID.get(state["kind"], []) + own:
		var free := out.find("")
		if free == -1:
			break
		if id in own and id not in out:
			out[free] = id
	return out


func pick(state: Dictionary, id: String) -> String:
	return G.pick_or_first(id, str(Settings.pages.get(state["kind"], {}).get("picks", {}).get(id, "")))


static func pick_name(id: String, chosen: String) -> String:
	for entry: Array in G.picks(id):
		if entry[0] == chosen:
			return entry[1]
	return ""


func open() -> bool:
	return panel.visible or view._living.halt.visible


func toggle() -> void:
	var state: Dictionary = view.hero()
	if view._living.reads() and not panel.visible:
		view._living.rests(not view._living.halt.visible)
		return
	if panel.visible:
		close()
		return
	if not reads(state):
		view.tell("Этот герой не колдует: гримуара у него нет")
		return
	panel.visible = true
	view._hud.make_room(true)
	panel.refresh(state, book(), keys(state), Settings.pages.get(state["kind"], {}).get("picks", {}))
	_centre()
	view._capture(false)
	opened.emit()


func close() -> void:
	view._living.rests(false)
	if not panel.visible:
		return
	panel.visible = false
	view._hud.make_room(false)
	if view._controls_body() and not view._hud.menu_open():
		view._capture(true)


## In the middle of the window, and smaller when the window is: large letters or a narrow
## screen leave less room than the page wants.
func _centre() -> void:
	if panel.size != panel.get_combined_minimum_size(): # its words have found their width
		panel.reset_size()
	var room := panel.get_viewport_rect().size
	var fit := minf(1.0, minf((room.x - 24.0) / panel.size.x, (room.y - 24.0) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((room - panel.size * fit) / 2).round()


func _order(what: String, id: String, more: String) -> void:
	var state: Dictionary = view.hero()
	if state.is_empty():
		return
	var kind: String = state["kind"]
	match what:
		"study":
			var list: Array = book().get("studied", []).duplicate()
			if id in list:
				list.erase(id)
			else:
				var reason := G.refusal(kind, list, id)
				if reason != "":
					view.tell(reason)
					view._sfx.play("deny")
					return
				list.append(id)
			view.client.send_command("study", {"list": list})
			view._sfx.play("book_page")
		"key":
			var number := int(more)
			var laid := keys(state)
			var before := laid.find(id)
			if before != -1:
				laid[before] = laid[number]
			laid[number] = id
			_remember(kind, "keys", laid)
			view._sfx.play("book_page")
		"pick":
			var picks: Dictionary = Settings.pages.get(kind, {}).get("picks", {}).duplicate()
			picks[id] = more
			_remember(kind, "picks", picks)


func _remember(kind: String, what: String, value: Variant) -> void:
	var page: Dictionary = Settings.pages.get(kind, {}).duplicate()
	page[what] = value
	Settings.pages[kind] = page
	Settings.store()


# --- the keys ----------------------------------------------------------------------------

## What the charm on the ground or on somebody is, as the rules see it.
func charms() -> Array:
	return view.client.snap.get("charms", []).map(func(line: Array) -> Dictionary: return {"n": line[0], "id": line[1], "by": line[2], "until": line[3], "targets": line[4], "at": line[5], "dir": line[6], "radius": line[7], "pick": line[8], "left": line[9]})


func mine(id: String) -> Dictionary:
	for charm in charms():
		if charm["id"] == id and charm["by"] == view._my_id():
			return charm
	return {}


func on(who: int, id: String) -> Dictionary:
	for charm in charms():
		if charm["id"] == id and who in charm["targets"]:
			return charm
	return {}


## The spell a number stands for, or "".
func at_key(state: Dictionary, number: int) -> String:
	if number >= LEAVED:
		return G.ALL.keys()[number - LEAVED]
	return keys(state)[number - FIRST] if reads(state) and number >= FIRST and number < FIRST + G.KEYS else ""


## The other way round; 0 for a spell that lies on none.
func number_of(id: String) -> int:
	var place := keys(view.hero()).find(id)
	if place == -1 and view._living.reads() and view._living.Table.leaf_of(view._living.leaves(), id) != -1:
		return LEAVED + G.ALL.keys().find(id)
	return FIRST + place if place != -1 else 0


## Returns whether the key now shows where the spell would go.
func press(state: Dictionary, number: int) -> bool:
	if not reads(state):
		view.tell("Этот герой не колдует")
		return false
	var id := at_key(state, number)
	if id == "":
		view.tell("На этой клавише пусто: откройте гримуар (%s)" % Settings.key_name("book"))
		return false
	if state["form"] != "":
		view.tell(Druid.PAWS)
		return false
	pressed.emit(id)
	return true


func send(number: int, alt: bool, aim: Dictionary, shown: Dictionary) -> void:
	var state: Dictionary = view.hero()
	var id := at_key(state, number)
	view.client.send_command("spell", {"id": id, "alt": alt, "target": int(shown.get("target", 0)), "aim": shown["aim"], "yaw": float(shown["yaw"]), "pick": pick(state, id), "rope": aim["rope"], "brace": aim["brace"]}.merged(view._controls.seen(shown)).merged(view._living.sends))


## The circle the server will spend, 0 when there is none left.
static func _circle(state: Dictionary, id: String, alt: bool) -> int:
	var least: int = G.ALL[id]["circle"]
	var found := 0
	for circle in range(least, state["slots"].size() + 1):
		if state["slots"][circle - 1] > 0 and (found == 0 or alt):
			found = circle
	return found


func _tone(shown: Dictionary, id: String) -> Color:
	return Marker.BAD if shown["reason"] != "" else Spellwork.light(id, pick(view.hero(), id))


## Fills `shown` the way the server will act. See game_view._place.
func place(shown: Dictionary, number: int, alt: bool, aim: Dictionary, yaw: float) -> void:
	var state: Dictionary = view.hero()
	var id := at_key(state, number)
	var spell: Dictionary = G.ALL[id]
	if PetsView.calls(id):
		view._pets.place(shown, id, alt, state, aim)
		return
	var held := mine(id)
	var again: bool = not held.is_empty() and spell.has("again")
	shown["target"] = aim["target"]
	var circle := 0 if spell["circle"] == 0 else _circle(state, id, alt)
	if again:
		_place_again(shown, id, held, state, aim, yaw)
	else:
		_place_new(shown, id, circle if circle > 0 else int(spell["circle"]), state, aim, yaw)
		if spell["circle"] > 0 and circle == 0:
			shown["reason"] = "Нет ячеек %s круга и выше" % ["I", "II", "III"][int(spell["circle"]) - 1]
		elif not spell.get("mute", false) and _hushed(state["pos"]):
			shown["reason"] = Rules.HUSHED
	var line: String = AGAIN[id] if again else "%s%s" % [spell["name"], "" if spell["circle"] == 0 else " · ячейка " + ["I", "II", "III"][maxi(1, circle) - 1]]
	if not again and spell.has("pick"):
		line += " · " + pick_name(id, pick(state, id))
	if not again and spell.get("keep", false) and state["conc"] != "":
		line += " · сменит: " + view.conc_name(state["conc"])
	var wait := Turns.left(state, Turns.BONUS if (spell["again"] if again else spell.get("time", "main")) == "bonus" else Turns.MAGIC, view._estimated_tick()) / C.TPS
	if wait > 0.05 and not (again and spell["again"] == "free"):
		line += " · через %.1f с" % wait
	shown["note"] = line + ("" if shown["note"] == "" else "\n" + str(shown["note"]))
	if shown["reason"] != "":
		shown["reason"] = "%s\n%s" % [spell["name"], shown["reason"]]


func _hushed(at: Vector3) -> bool:
	return charms().any(func(charm: Dictionary) -> bool: return charm["id"] == "silence" and Rules.covers(charm, at))


func _eye(figure: Node3D) -> Vector3:
	return figure.position + Vector3(0, Forms.eyes(figure.data), 0)


func _space() -> PhysicsDirectSpaceState3D:
	return view.get_world_3d().direct_space_state


## The same answer the server's own ray gives; Rules._walk asks for it by this name.
func ray(from: Vector3, to: Vector3) -> Dictionary:
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(from, to, C.SOLID))


func _body(figure: Node) -> float:
	return float(C.MONSTERS.get(figure.kind, Forms.of(figure.data)).get("radius", C.ACTOR_RADIUS))


func _foe(me: Node3D, id: int, spell: Dictionary) -> String:
	if not view.figures.has(id) or not view._is_foe(view.figures[id]) or view.figures[id].data["hp"] <= 0:
		return "Наведите на врага"
	var other: Node3D = view.figures[id]
	if spell.get("touch", false):
		if view._pets.hand(me, other, spell) != null and not hides(other):
			return ""
		return "" if Reach.near(me.position, other.position, _body(other)) and Landing.clear(_space(), _eye(me), _eye(other)) else "Нужно коснуться: подойдите вплотную"
	if hides(other):
		return "Цель не видна"
	if _eye(me).distance_to(_eye(other)) > float(spell.get("range", 18.0)):
		return "Слишком далеко: до " + G.metres(spell["range"])
	return "" if Landing.clear(_space(), _eye(me), _eye(other)) else "Преграда на пути"


func _reachable(me: Node3D, id: int, spell: Dictionary) -> bool:
	var other: Node3D = view.figures[id]
	if other == me:
		return true
	if other.data["dead"] or other.data["falling"] or other.data["away"] > view._estimated_tick():
		return false
	if spell.get("touch", false):
		return view._pets.hand(me, other, spell) != null or Reach.near(me.position, other.position, _body(other) + Reach.SPARE) and Landing.clear(_space(), _eye(me), view._at(other, 0.5))
	return _eye(me).distance_to(_eye(other)) <= float(spell.get("range", 9.0)) and not hides(other) and (Landing.clear(_space(), _eye(me), _eye(other)) or Landing.clear(_space(), _eye(me), view._at(other, 0.3)))


func _friend(me: Node3D, id: int, spell: Dictionary, what: String) -> String:
	var other: Node3D = view.figures[id]
	if other == me and (spell.get("other", false) or spell.get("dying", false)):
		return "Наведите на товарища"
	if other.data["dead"]:
		return "Ему это уже не поможет"
	if not _reachable(me, id, spell):
		return "Нужно коснуться: подойдите вплотную" if spell.get("touch", false) else "Союзника не видно или он дальше " + G.metres(spell["range"])
	match what:
		"spare_the_dying":
			return "" if other.data["dying"] else "Он не при смерти"
		"lesser_restoration":
			return "" if Rules.MENDS.any(func(kind: String) -> bool: return kind in Conditions.present(other.data)) else "Лечить нечего: нет ни слепоты, ни глухоты, ни паралича, ни яда"
		"mage_armor":
			if other.data["kind"] not in Rules.BARE:
				return "На нём доспех: это для тех, кто без брони"
			var own: Dictionary = C.HEROES[other.data["kind"]]
			if 13 + Skills.modifier(int(own["abilities"]["dex"])) <= int(own["ac"]):
				return "Свой КД не хуже: пользы не будет"
		"barkskin":
			if other.data["ac"] >= 17:
				return "КД и так не ниже 17"
		"enlarge":
			if other.data["form"] != "" or other.data.get("large", 0) > 0 or Pets.is_pet(other.data["kind"]):
				return "Сейчас ему не вырасти"
			if int(other.data["mount"]) != 0:
				return Pets.reins(int(other.data["mount"]), "large")
	return "" if other.data["hp"] > 0 else "Он лежит без сознания"


## Whom a spell for several friends reaches, in the server's order.
func _company(me: Node3D, id: String, circle: int, first: int) -> Array:
	var spell: Dictionary = G.ALL[id]
	var fits: Array = view.figures.keys().filter(func(who: int) -> bool:
		var other: Dictionary = view.figures[who].data
		if view._is_foe(view.figures[who]) or other["dead"] or other.get("captured", false) or not _reachable(me, who, spell):
			return false
		if spell.has("heal"):
			return other["hp"] < other["max_hp"] and not (id == "prayer_of_healing" and who in book().get("prayed", []))
		return (other["hp"] > 0 or id == "aid") and on(who, id).is_empty())
	var worth := func(who: int) -> float:
		var other: Dictionary = view.figures[who].data
		if who == first:
			return -100.0 if not spell.has("heal") or other["hp"] <= 0 else -2.0
		if spell.has("heal") or id == "aid":
			return -10.0 if other["hp"] <= 0 else float(other["hp"]) / other["max_hp"]
		return -1.0 if view.figures[who] == me else me.position.distance_to(view.figures[who].position)
	fits.sort_custom(func(a: int, b: int) -> bool: return worth.call(a) < worth.call(b))
	return fits.slice(0, G.aims(id, circle))


func _point_out(shown: Dictionary, ids: Array, words: String, color: Color) -> void:
	var names := PackedStringArray()
	for id: int in ids:
		names.append("вы" if id == view._my_id() else str(view.figures[id].data["name"]))
		shown["ids"].append(id)
		view._marker.ring(view.figures[id].position, 0.6, color)
	shown["note"] = words + ": " + ", ".join(names)


func _place_new(shown: Dictionary, id: String, circle: int, state: Dictionary, aim: Dictionary, yaw: float) -> void:
	var spell: Dictionary = G.ALL[id]
	var me: Node3D = view.figures[state["id"]]
	var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
	var tone := Spellwork.light(id, pick(state, id))
	var foe: int = aim["target"]
	var warm := Color(1.0, 0.7, 0.2)
	match str(spell["shape"]):
		"bolt", "metal", "mind":
			if view._shots.told(id) != {}:
				view._shots.place(shown, id, aim)
				if id == "ice_knife" and shown["reason"] == "" and shown["shot"]["by"] is int: # it bursts beside whoever it misses, too
					var words: String = shown["note"]
					_burst(shown, id, view._at(view.figures[shown["shot"]["by"]], 0.9), "Осколки заденут")
					shown["note"] = words + "\n" + str(shown["note"])
				return
			shown["reason"] = _foe(me, foe, spell)
			if shown["reason"] == "" and spell["shape"] == "metal" and view.figures[foe].kind not in G.METAL:
				shown["reason"] = "На нём нет железа"
			if shown["reason"] != "":
				return
			var all: Array = [foe]
			var limit := G.aims(id, circle) if spell["shape"] == "mind" else 1
			if limit > 1:
				var others: Array = view.figures.keys().filter(func(who: int) -> bool: return who != foe and _foe(me, who, spell) == "" and view.figures[who].position.distance_to(view.figures[foe].position) <= float(spell.get("near", 99.0)))
				others.sort_custom(func(a: int, b: int) -> bool: return view.figures[a].position.distance_to(view.figures[foe].position) < view.figures[b].position.distance_to(view.figures[foe].position))
				all = ([foe] + others).slice(0, limit)
			_point_out(shown, all, "Цель" if all.size() == 1 else "Цели", warm)
			if id == "ice_knife":
				_burst(shown, id, view._at(view.figures[foe], 0.9), "Осколки заденут")
		"ally":
			var friend: int = aim["ally"] if aim["ally"] != 0 else state["id"]
			if aim["ally"] == 0 and (spell.get("other", false) or spell.get("dying", false)):
				friend = view._aiming.lying() if spell.get("dying", false) and view._aiming.lying() != 0 else friend
			shown["target"] = friend
			shown["reason"] = _friend(me, friend, spell, id)
			if shown["reason"] == "":
				_point_out(shown, [friend], "Кому", tone)
		"any":
			if view.figures.has(foe):
				shown["reason"] = _foe(me, foe, spell)
				if shown["reason"] == "":
					_point_out(shown, [foe], "Уменьшить", warm)
			else:
				var friend: int = aim["ally"] if aim["ally"] != 0 else state["id"]
				shown["target"] = friend
				shown["reason"] = _friend(me, friend, spell, id)
				if shown["reason"] == "":
					_point_out(shown, [friend], "Увеличить", tone)
		"allies":
			shown["target"] = aim["ally"]
			var all := _company(me, id, circle, aim["ally"])
			if all.is_empty():
				shown["reason"] = "Лечить некого: рядом все целы" if spell.has("heal") else "Рядом нет никого, кому это нужно"
			else:
				_point_out(shown, all, "Кому", tone)
				if spell.get("calm", false) and not book().get("calm", true):
					shown["reason"] = "Нужен покой: враги ещё ищут вас"
		"self":
			if id == "expeditious_retreat":
				shown["reason"] = view._controls.no_hurry()
			view._marker.ring(me.position, 0.6, tone)
		"cone", "line":
			var eye := _eye(me)
			var goal: Vector3 = view._at(view.figures[foe], 0.9) if view.figures.has(foe) else aim["aim"]
			shown["aim"] = goal
			var dir := (goal - eye).normalized() if goal.distance_to(eye) > 0.5 else ahead
			var flat := Vector3(dir.x, 0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.05 else ahead
			var limit := INF
			if spell["shape"] == "cone":
				view._marker.cone(me.position, flat, spell["length"], tone)
			else:
				var wall := ray(eye, eye + dir * float(spell["length"]))
				limit = INF if wall.is_empty() else eye.distance_to(wall["position"])
				view._marker.strip(me.position, flat, minf(limit, spell["length"]), spell["width"], tone)
			view._caught(shown, func(other: Node) -> bool:
				var middle: Vector3 = view._at(other, 0.9)
				if other == me or other.data["falling"] or other.data["away"] > view._estimated_tick():
					return false
				if spell["shape"] == "cone":
					return Sorcery.in_cone(eye, dir, spell["length"], middle, _body(other)) and Landing.clear(_space(), eye, middle)
				var far := (middle - eye).dot(dir)
				return far > 0.0 and far <= minf(limit, spell["length"]) + _body(other) and (middle - eye - dir * far).length() <= float(spell["width"]) / 2 + _body(other) + 0.3)
			_nobody(shown, id == "burning_hands" and view.client.snap["cargo"] == "intact" and Sorcery.in_cone(eye, dir, spell["length"], C.ROPE_POINT, 0.2))
		"cube":
			view._marker.strip(me.position, ahead, spell["length"], spell["width"], tone)
			view._caught(shown, func(other: Node) -> bool:
				var to: Vector3 = other.position - me.position
				return other != me and not other.data["falling"] and absf(to.y) < 2.5 and to.dot(ahead) > -0.2 and to.dot(ahead) <= float(spell["length"]) + _body(other) \
					and absf(to.dot(Vector3(ahead.z, 0, -ahead.x))) <= float(spell["width"]) / 2 + _body(other) and Landing.clear(_space(), _eye(me), view._at(other, 0.9)))
			_nobody(shown, false)
		"aura":
			if spell.has("radius"):
				view._marker.ring(me.position, spell["radius"], tone)
			else:
				view._marker.strip(me.position, ahead, spell["length"], spell["width"], tone)
			_inside(shown, {"id": id, "at": me.position, "dir": ahead, "radius": spell.get("radius", 0.0)}, true)
		"burst", "zone", "servant":
			_place_there(shown, id, circle, me, aim, ahead)


func _nobody(shown: Dictionary, rope: bool) -> void:
	if rope:
		shown["note"] = str(shown["note"]) + " · верёвка загорится"
	elif shown["ids"].is_empty():
		shown["reason"] = "Там никого нет"


## A burst in the air, a place on the floor or where a servant appears.
func _place_there(shown: Dictionary, id: String, circle: int, me: Node3D, aim: Dictionary, ahead: Vector3) -> void:
	var spell: Dictionary = G.ALL[id]
	var goal: Vector3 = aim["aim"]
	if view.figures.has(aim["target"]):
		goal = view._at(view.figures[aim["target"]], 0.9) if spell["shape"] == "burst" else view.figures[aim["target"]].position + Vector3(0, 0.05, 0)
	shown["aim"] = goal
	var eye := _eye(me)
	var wall := ray(eye, goal)
	var center: Vector3 = goal if wall.is_empty() else wall["position"]
	center -= (center - eye).normalized() * 0.15
	if eye.distance_to(center) > float(spell["range"]):
		shown["reason"] = "Слишком далеко: до " + G.metres(spell["range"])
	if spell["shape"] == "burst":
		view._marker.ball(center, spell["radius"], _tone(shown, id))
		if shown["reason"] == "":
			_burst(shown, id, center, "Заденет")
			var rope: bool = id == "shatter" and view.client.snap["cargo"] == "intact" and center.distance_to(C.ROPE_POINT) <= float(spell["radius"])
			var braces: Dictionary = view.client.snap.get("mission", {}).get("braces", {})
			var brace: bool = id == "shatter" and Map.BRACES.keys().any(func(name: String) -> bool: return braces.get(name, 0) > 0 and center.distance_to(Map.BRACES[name]["point"]) <= float(spell["radius"]))
			if rope or brace:
				shown["note"] = str(shown["note"]) + (" · верёвка" if rope else "") + (" · скоба" if brace else "")
			else:
				_nobody(shown, false)
		return
	var floor_at := Druid.ground(center)
	if floor_at.is_finite():
		center = floor_at
	elif spell.get("flat", false) or spell["shape"] == "servant":
		shown["reason"] = "Наведите на пол или землю" if shown["reason"] == "" else shown["reason"]
	var radius := G.radius(id, circle)
	var dir := Vector3(ahead.z, 0, -ahead.x) if spell.has("wall") else ahead
	var tone := _tone(shown, id)
	if spell.has("square"):
		view._marker.strip(center - dir * float(spell["square"]) / 2, dir, spell["square"], spell["square"], tone)
	elif spell.has("wall"):
		view._marker.strip(center - dir * float(spell["wall"]) / 2, dir, spell["wall"], 0.8, tone)
	else:
		view._marker.ring(center, maxf(0.5, radius), tone)
	if shown["reason"] == "" and id != "spiritual_weapon":
		_inside(shown, {"id": id, "at": center, "dir": dir, "radius": radius}, spell["shape"] == "servant" or spell.has("wall"))
		_quenched(shown, {"id": id, "at": center, "dir": dir, "radius": radius})


func _burst(shown: Dictionary, id: String, center: Vector3, words: String) -> void:
	var spell: Dictionary = G.ALL[id]
	var before: Array = shown["ids"]
	shown["ids"] = []
	view._caught(shown, func(other: Node) -> bool:
		if other.data["falling"] or other.data["away"] > view._estimated_tick() or spell.get("chosen", false) and not view._is_foe(other):
			return false
		return center.distance_to(view._at(other, 0.9)) <= float(spell["radius"]) + _body(other) and (Landing.clear(_space(), center, view._at(other, 1.5)) or Landing.clear(_space(), center, view._at(other, 0.4))))
	shown["note"] = str(shown["note"]).replace("Заденет", words)
	for who: int in before:
		if who not in shown["ids"]:
			shown["ids"].append(who)


## Who stands where a lasting spell will lie.
func _inside(shown: Dictionary, charm: Dictionary, wide: bool) -> void:
	var spell: Dictionary = G.ALL[charm["id"]]
	view._caught(shown, func(other: Node) -> bool:
		if other.data["hp"] <= 0 or other.data["falling"] or not view._is_foe(other) and (spell.get("foes", false) or charm["id"] == "gust_of_wind" and other.data["id"] == view._my_id()):
			return false
		return Rules.covers(charm, other.position, _body(other) if wide else 0.0))
	shown["note"] = str(shown["note"]).replace("Заденет", "Внутри")


## Whose fire the place will put out. Only flames the player can see are named.
func _quenched(shown: Dictionary, charm: Dictionary) -> void:
	var names := PackedStringArray()
	for id: int in view.figures:
		var other: Node = view.figures[id]
		if other.data["falling"] or other.data["away"] > view._estimated_tick():
			continue
		if other.visible and other.data.get("ablaze", false) and Rules.quenches(charm, other.position):
			names.append(str(other.data["name"]))
	if view.client.snap.get("burning", false) and Rules.quenches(charm, C.ROPE_POINT):
		names.append("верёвка")
	if not names.is_empty():
		shown["note"] = str(shown["note"]) + " · погаснет: " + ", ".join(names)


func _place_again(shown: Dictionary, id: String, charm: Dictionary, state: Dictionary, aim: Dictionary, yaw: float) -> void:
	var spell: Dictionary = G.ALL[id]
	var me: Node3D = view.figures[state["id"]]
	var foe: int = aim["target"]
	match id:
		"expeditious_retreat":
			shown["reason"] = view._controls.no_hurry()
			view._marker.ring(me.position, 0.6, _tone(shown, id))
			return
		"goodberry":
			var friend: int = aim["ally"] if aim["ally"] != 0 and _reachable(me, aim["ally"], {"touch": true}) else state["id"]
			shown["target"] = friend
			if view.figures[friend].data["hp"] >= view.figures[friend].data["max_hp"]:
				shown["reason"] = "Лечить нечего: осталось ягод %d" % charm["left"]
			else:
				_point_out(shown, [friend], "Осталось ягод %d · кому" % charm["left"], _tone(shown, id))
			return
		"produce_flame":
			if view._shots.told(id) != {}:
				view._shots.place(shown, id, aim)
				if is_same(shown["shot"]["by"], "rope") and shown["shot"]["clean"] != "":
					shown["note"] = str(shown["note"]) + "\nверёвка загорится"
				return
			if foe == 0 and (aim["rope"] or aim["brace"] != ""):
				shown["note"] = "Цель: " + ("верёвка" if aim["rope"] else str(Map.BRACES[aim["brace"]]["name"]))
				return
			shown["reason"] = _foe(me, foe, spell)
			if shown["reason"] == "":
				_point_out(shown, [foe], "Цель", Color(1.0, 0.7, 0.2))
			return
		"flame_blade", "vampiric_touch":
			shown["reason"] = _foe(me, foe, {"touch": true})
			if shown["reason"] == "":
				_point_out(shown, [foe], "Цель", Color(1.0, 0.7, 0.2))
			return
		"heat_metal":
			if not charm["targets"].is_empty() and view.figures.has(charm["targets"][0]) and _eye(me).distance_to(_eye(view.figures[charm["targets"][0]])) > float(spell["range"]) + 0.5:
				shown["reason"] = "Слишком далеко от раскалённого железа"
			_point_out(shown, charm["targets"].filter(func(who: int) -> bool: return view.figures.has(who)), "Цель", Color(1.0, 0.7, 0.2))
			return
		"gust_of_wind":
			var ahead := Vector3(-sin(yaw), 0, -cos(yaw))
			view._marker.strip(me.position, ahead, spell["length"], spell["width"], _tone(shown, id))
			_inside(shown, {"id": id, "at": me.position, "dir": ahead, "radius": 0.0}, true)
			return
	var goal: Vector3 = view.figures[foe].position if view.figures.has(foe) else aim["aim"]
	shown["aim"] = goal
	var there: Vector3 = Rules._walk(self, id, charm["at"], goal, 0.0 if not view.figures.has(foe) or id != "spiritual_weapon" else 1.0)
	if there == Vector3.INF:
		shown["reason"] = "Туда не послать: нужен ровный путь"
		return
	if id == "conjure_animals" and charm["left"] > view._estimated_tick():
		shown["reason"] = "Стая уже бежит: ещё %d с" % ceili((float(charm["left"]) - view._estimated_tick()) / C.TPS)
	elif there.distance_to(charm["at"]) < 0.3 and (id != "spiritual_weapon" or foe == 0):
		shown["reason"] = "Оно уже там"
	view._marker.ring(there, maxf(0.5, charm["radius"]), _tone(shown, id))
	if id != "spiritual_weapon":
		_inside(shown, {"id": id, "at": there, "dir": charm["dir"], "radius": charm["radius"]}, true)


# --- what has happened ----------------------------------------------------------------------

func _bright() -> bool:
	return Settings.read("flashes")


func _hand(id: int, otherwise: Vector3) -> Vector3:
	return view.figures[id].hand_at(otherwise) if view.figures.has(id) else otherwise


func _cry(id: String) -> void:
	if SOUNDS.has(id):
		view._sfx.play(SOUNDS[id][0], SOUNDS[id][1])


## Returns whether the event was the book's own.
func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	var id: String = data.get("spell", "")
	match event["kind"]:
		"grimoire":
			_cast(actor, id, data)
		"grim_touch":
			_touch(id, data)
		"grim_heal":
			_heal(actor, id, data)
		"grim_again":
			_again(actor, id, data)
		"grim_guard":
			_guard(actor, id, data)
		"grim_away":
			view._hud.add_log("%s исчезает: полраунда не достать" % view._who(actor))
			if view.figures.has(actor):
				view.add_child(Spellwork.splash(view.figures[actor].position + Vector3(0, 1, 0), "blink", 1.0, _bright()))
			view._sfx.play("book_blink")
		"grim_burn":
			view._hud.add_log("Паутина вспыхивает")
			for i in 5:
				view.add_child(Spellwork.splash(data["at"] + Vector3(cos(i * 1.3), 0.25, sin(i * 1.3)) * (0.0 if i == 0 else 2.0), "burning_hands", 1.5, _bright()))
			view.add_child(Spellwork.patch(data["at"], "burning_hands", 2.8, true))
			view._sfx.play("surge_fire")
		"grim_end":
			_ended(actor, id, data)
		"grim_leap":
			view._hud.add_log("%s прыгает на 9 м" % view._who(actor))
			view.add_child(Spellwork.ring(data["from"], "jump", 1.3, _bright()))
			if view.figures.has(actor):
				view.figures[actor].glide()
			view._sfx.play("book_spring", 1.2)
		_:
			return false
	return true


func _cast(actor: int, id: String, data: Dictionary) -> void:
	var spell: Dictionary = G.ALL[id]
	var show: Array = Spellwork.SHOWS[id]
	var figure: Node3D = view.figures.get(actor)
	var chosen: String = data.get("pick", "")
	var bright := _bright()
	var from: Vector3 = _hand(actor, data["from"]) if int(data.get("via", 0)) == 0 else data["from"]
	var own: bool = view._first and actor == view._my_id()
	if figure != null:
		if show[2] != "":
			figure.cast(show[2])
		var way := Vector3(-sin(figure.rotation.y), 0, -cos(figure.rotation.y))
		view.add_child(Spellwork.release(figure.position + Vector3(0, 1.25, 0) + way * (1.5 if own else 0.7), way, id, spell["school"], 0.5 if own else 1.25, bright, chosen))
	if view.figures.has(data.get("via", 0)): # the touch goes through the familiar
		view.figures[data["via"]].cast()
		view.add_child(Spellwork.thread(_hand(actor, from), from, id, chosen))
		view._pets._speak(data["via"])
	view._sfx.play(show[3], show[4])
	var spot: Vector3 = data["at"] if (data["at"] as Vector3).is_finite() else (figure.position if figure != null else data["from"])
	var bodies: Array = data["targets"].filter(func(who: int) -> bool: return view.figures.has(who) and data.get("met", true)) # a bolt of the new way may pass by
	var goals: Array = bodies.map(func(who: int) -> Vector3: return view._at(view.figures[who], 1.1)) if spell["shape"] in ["bolt", "mind", "metal", "ally", "allies", "any", "self", "auto"] and data.get("met", true) else [spot]
	var late := 0.0
	for step: Array in show[5]:
		for goal: Vector3 in goals:
			var node: Node3D = null
			match step[0]:
				"orb":
					node = Spellwork.orb(from, goal, id, step[1], bright, chosen)
					late = maxf(late, Spellwork.flight(from, goal))
				"ray":
					node = Spellwork.ray(from, goal, id, bright, chosen)
				"arc":
					if spell["shape"] == "line":
						var wall := ray(data["at"], data["at"] + data["dir"] * float(spell["length"]))
						goal = data["at"] + data["dir"] * float(spell["length"]) if wall.is_empty() else wall["position"]
					node = Spellwork.arc(from, goal, id, step[1], bright)
				"thread":
					if goal.distance_to(from) > 0.6:
						node = Spellwork.thread(from, goal, id, chosen)
				"back":
					node = Spellwork.back(from, goal, id)
				"cone":
					node = Surge.exhale(data["at"] + data["dir"] * 0.4 - Vector3(0, 0.35, 0), data["dir"], "fire", bright)
				"fan":
					node = Spellwork.fan(data["at"] + data["dir"] * 0.4 - Vector3(0, 0.35, 0), data["dir"], spell["length"], bright)
				"front":
					node = Spellwork.front(figure.position if figure != null else spot, data["dir"], step[1], step[2], id, bright)
			if node != null:
				view.add_child(node)
	if late > 0.05:
		get_tree().create_timer(late).timeout.connect(_land.bind(actor, id, bodies, spot, data, chosen))
	else:
		_land(actor, id, bodies, spot, data, chosen)
	if id == "conjure_animals":
		view._sfx.play("howl", 1.1)
	_tell(actor, id, data)


## What happens where it has come down.
func _land(actor: int, id: String, bodies: Array, spot: Vector3, data: Dictionary, chosen: String) -> void:
	var spell: Dictionary = G.ALL[id]
	var bright := _bright()
	var on_place: bool = spell["shape"] in ["burst", "zone", "servant", "aura", "cube", "call"]
	bodies = bodies.filter(func(who: int) -> bool: return view.figures.has(who))
	for step: Array in Spellwork.SHOWS[id][6]:
		var places: Array = [spot] if on_place and step[0] != "sign" else bodies.map(func(who: int) -> Vector3: return view.figures[who].position)
		for at: Vector3 in places:
			var ground := Vector3(at.x, view._floor(at), at.z)
			var middle := at if on_place and spell["shape"] == "burst" else at + Vector3(0, 1.05 if not on_place else 0.4, 0)
			var node: Node3D = null
			match step[0]:
				"splash":
					node = Spellwork.splash(middle, id, step[1], bright, chosen)
				"ring":
					node = Spellwork.ring(ground if on_place else at, id, float(data.get("radius", step[1])), bright, chosen)
				"rise", "sink":
					node = Spellwork.rise(at, id, step[1], step[0] == "sink", chosen)
				"shell":
					node = Spellwork.shell(at, id, chosen)
				"pillar":
					node = Spellwork.pillar(ground if on_place else at, id, step[1], bright, chosen)
				"sign":
					node = Spellwork.brand(at, id, step[1], chosen)
				"patch":
					node = Spellwork.patch(ground, id, step[1])
				"cracks":
					node = Spellwork.cracks(ground, id, step[1])
				"slashes":
					node = Spellwork.slashes(at, id, view.figures[actor].position if view.figures.has(actor) else at + Vector3.BACK)
			if node != null:
				view.add_child(node)


## The line in the log with every save, and a word over every head.
func _tell(actor: int, id: String, data: Dictionary) -> void:
	var spell: Dictionary = G.ALL[id]
	var line := "%s: «%s»" % [view._who(actor), spell["name"]]
	if data["circle"] > 0:
		line += " · ячейка " + ["I", "II", "III"][int(data["circle"]) - 1]
	if data.get("pick", "") != "":
		line += " · " + pick_name(id, data["pick"])
	if spell["shape"] in ["ally", "allies", "any"] and not data["targets"].is_empty():
		line += " · " + ", ".join(PackedStringArray(data["targets"].map(func(who: int) -> String: return view._who(who))))
	if data.get("via", 0) != 0:
		line += " · касается: " + str(view._who(data["via"])).to_lower()
	if data.get("total", 0) > 0:
		line += " · выпало %d" % data["total"]
	if not data["rows"].is_empty():
		line += " · %s против СЛ %d" % [G.SAVES[spell["save"]], data["dc"]]
	view._hud.add_log(line)
	for row: Dictionary in data["rows"]:
		_row(id, row["actor"], row)


func _row(id: String, who: int, row: Dictionary) -> void:
	var rolled: bool = row.get("rolled", row["face"] > 0) and not row.get("whole", false)
	var told: bool = rolled or row.get("whole", false)
	var fail: String = FAILS.get(id, "не устоял")
	var result := "устоял" if row["saved"] else ("не устоял" if fail == "" else fail)
	var line: String = "  %s: %s%s" % [view._who(who), "%d %+d · " % [row["face"], row["bonus"]] if rolled else "", result if told else ""]
	if row["damage"] > 0:
		line += (" · " if told else "") + "-%d %s" % [row["damage"], G.BY.get(G.ALL[id].get("harm", ""), "")]
	view._hud.add_log(line.trim_suffix(" "))
	if row["damage"] > 0:
		view._float_text(who, "-%d" % row["damage"], Color(1.0, 0.35, 0.3) if not row["saved"] else Color(1.0, 0.6, 0.45))
		if view.figures.has(who):
			view.figures[who].flinch()
		if who == view._my_id():
			view._jolt(view._camera.global_position, 0.4)
	elif row["saved"]:
		view._float_text(who, "устоял", Color(0.85, 0.85, 0.9), Vector3.ZERO, 60)
	elif fail != "" and told:
		view._float_text(who, fail, Spellwork.light(id))


## A lasting spell has done something to somebody again.
func _touch(id: String, data: Dictionary) -> void:
	var who: int = data["target"]
	if data["rolled"] or data["damage"] > 0:
		view._hud.add_log("«%s»%s%s" % [G.ALL[id]["name"], " · %s против СЛ %d" % [G.SAVES[G.ALL[id].get("save", "wis")], data["dc"]] if data["rolled"] else "", " · промах обдаёт половиной" if data["missed"] else ""])
		if data["saved"] and id in ["slow", "hideous_laughter", "phantasmal_force", "bestow_curse", "sleep"] and data["damage"] == 0:
			view._hud.add_log("  %s: %d %+d · %s" % [view._who(who), data["face"], data["bonus"], "опомнился"])
			view._float_text(who, "опомнился", Color(0.85, 0.85, 0.9), Vector3.ZERO, 60)
		elif id == "sleep":
			view._hud.add_log("  %s: %sзасыпает" % [view._who(who), "" if data.get("whole", false) else "%d %+d · " % [data["face"], data["bonus"]]])
		elif id == "bestow_curse":
			view._hud.add_log("  %s: %d %+d · теряет ход" % [view._who(who), data["face"], data["bonus"]])
			view._float_text(who, "теряет ход", Spellwork.light(id))
		else:
			_row(id, who, data)
	_cry(id)
	if view.figures.has(who) and data["damage"] > 0:
		view.add_child(Spellwork.splash(view._at(view.figures[who], 1.0), id, 0.55, _bright()))


func _heal(actor: int, id: String, data: Dictionary) -> void:
	for row: Array in data["rows"]:
		if row[1] <= 0:
			continue
		view._float_text(row[0], "+%d" % row[1], Color(0.45, 1.0, 0.5))
		view._hud.add_log("  %s: +%d HP%s" % [view._who(row[0]), row[1], " · «%s»" % G.ALL[id]["name"] if id in ["vampiric_touch", "goodberry"] else ""])
		if id in ["vampiric_touch", "goodberry"] and view.figures.has(row[0]):
			view.add_child(Spellwork.rise(view.figures[row[0]].position, id, 5, false))
	if id == "goodberry":
		view._sfx.play("book_berry", 1.3)
		if view.figures.has(actor):
			view.figures[actor].cast("lay")
		if actor == view._my_id():
			view.tell("Ягод осталось: %d" % data.get("left", 0))


## The second press: something is thrown, struck or sent on.
func _again(actor: int, id: String, data: Dictionary) -> void:
	var figure: Node3D = view.figures.get(actor)
	var show: Array = Spellwork.SHOWS[id]
	var bright := _bright()
	match id:
		"produce_flame":
			if figure != null:
				figure.cast("fling")
			view.add_child(Surge.bolt(_hand(actor, data["from"]), data["at"], "fire", 0.8, 26.0, bright))
		"vampiric_touch":
			if figure != null:
				figure.cast(show[2])
			view.add_child(Spellwork.back(_hand(actor, data["from"]), data["at"], id))
		"flame_blade":
			pass # the blow itself is an attack like any other
		"gust_of_wind":
			if figure != null:
				figure.cast(show[2])
				view.add_child(Spellwork.front(figure.position, data["at"] - data["from"], 18.0, 3.0, id, bright))
		_:
			if figure != null:
				figure.cast("point")
			view.add_child(Spellwork.thread(_hand(actor, data["from"]), data["at"] + Vector3(0, 0.8, 0), id))
	view._sfx.play(show[3], float(show[4]) * 1.15)


func _guard(actor: int, id: String, data: Dictionary) -> void:
	var who: String = view._who(actor)
	match id:
		"sanctuary":
			view._hud.add_log("Убежище хранит %s · %s: МУД %d %+d против СЛ %d · %s" % [who, view._who(data["source"]), data["face"], data["bonus"], data["dc"], "бьёт" if data["saved"] else "не поднимает руки"])
			if not data["saved"]:
				view._float_text(data["source"], "не может ударить", Spellwork.light(id), Vector3.ZERO, 60)
				if view.figures.has(actor):
					view.add_child(Spellwork.shell(view.figures[actor].position, id))
				view._sfx.play("book_peace", 1.3)
		"wind_wall":
			view._hud.add_log("Стена ветров сдувает стрелу" + (": %s невредим" % who if actor != 0 else ""))
			view._float_text(actor, "стрелу сдуло", Spellwork.light(id), data.get("at", Vector3.ZERO), 60)
			view._sfx.play("book_wind", 1.4)
		"mirror_image":
			view._hud.add_log("Удар пришёлся по отражению: у %s осталось %d" % [who, data["left"]])
			view._float_text(actor, "отражение", Spellwork.light(id), Vector3.ZERO, 60)
			if view.figures.has(actor):
				view.add_child(Spellwork.splash(view.figures[actor].position + Vector3(0.7, 1.1, 0).rotated(Vector3.UP, actor + int(data["left"]) * 2.1), id, 0.8, _bright()))
			view._sfx.play("book_glass", 1.25)
		"feather_fall":
			view._hud.add_log("«%s»: %s опускается невредимым" % [G.ALL[id]["name"], who])
			if view.figures.has(data["source"]):
				view.figures[data["source"]].cast(Spellwork.SHOWS[id][2])
			if view.figures.has(actor):
				view.add_child(Spellwork.rise(view.figures[actor].position, id, 9, false))
				view.add_child(Spellwork.shell(view.figures[actor].position, id))
			view._sfx.play(Spellwork.SHOWS[id][3], Spellwork.SHOWS[id][4])


const WHY := {"time": "время вышло", "conc": "сосредоточение прервано", "broken": "мир нарушен", "spent": "закончилось", "far": "вы слишком далеко друг от друга", "fire": "сгорело", "wind": "сдуло ветром", "down": "заклинатель упал", "seen": "обман раскрыт", "nobody": "держать больше некого"}


func _ended(actor: int, id: String, data: Dictionary) -> void:
	if data["reason"] in ["new", "gone"]:
		return
	view._hud.add_log("%s: «%s» — %s" % [view._who(actor), G.ALL[id]["name"], WHY.get(data["reason"], "закончилось")])
	if actor == view._my_id() and data["reason"] in ["conc", "broken", "far", "wind"]:
		view.tell("«%s»: %s" % [G.ALL[id]["name"], WHY[data["reason"]]])


## What the charms add to the line of a blow.
static func extras(data: Dictionary) -> String:
	var out := ""
	if data.has("glass"):
		out += " · по отражению"
	for charm: Array in data.get("charms", []):
		out += " · %s %s%dd%d" % [str(charm[0]).to_lower(), "−" if charm[2] < 0 else "+", charm[1].size(), {"Меткий удар": 6, "Благоволение": 4, "Рост": 4, "Проклятие": 8}.get(charm[0], 4)]
	return out


## Whether the hands have already moved for this weapon when the blow is told of.
static func cast_already(weapon: String) -> bool:
	return G.ALL.keys().any(func(id: String) -> bool: return G.ALL[id]["name"] == weapon and id not in ["flame_blade", "true_strike"])


# --- what lasts ---------------------------------------------------------------------------------

## Fog, sleet and stench stop every eye, a devil's as well.
func _veils() -> Array:
	var out: Array = []
	for n: int in _zones:
		if G.ALL[_zones[n]["id"]].get("veil", false):
			out.append([_zones[n]["at"] + Vector3(0, 1.0, 0), _zones[n]["radius"]])
	return out


func hides(other: Node3D) -> bool:
	if other.data.get("away", 0) > view._estimated_tick():
		return true
	var state: Dictionary = view.hero()
	if state.is_empty() or other.data["id"] == state["id"]:
		return false
	return Pact.veiled(_eye(view.figures[state["id"]]), _eye(other), _veils())


## Whether the hero stands in a cloud and sees nothing but it.
func blinds() -> bool:
	var state: Dictionary = view.hero()
	if state.is_empty():
		return false
	var eye := _eye(view.figures[state["id"]])
	return _veils().any(func(ball: Array) -> bool: return eye.distance_to(ball[0]) < ball[1])


func haze() -> Color:
	var state: Dictionary = view.hero()
	var eye := _eye(view.figures[state["id"]])
	for n: int in _zones:
		if G.ALL[_zones[n]["id"]].get("veil", false) and eye.distance_to(_zones[n]["at"] + Vector3(0, 1.0, 0)) < _zones[n]["radius"]:
			return Color(Spellwork.tone(_zones[n]["id"]).darkened(0.35), 0.62)
	return Color(0.4, 0.45, 0.5, 0.6)


func refresh(delta: float) -> void:
	var state: Dictionary = view.hero()
	if panel.visible:
		if not reads(state) or view._hud.menu_open():
			close()
		else:
			panel.refresh(state, book(), keys(state), Settings.pages.get(state["kind"], {}).get("picks", {}))
			_centre()
	var all := charms()
	_grounds(all, delta)
	_bodies(all, delta)
	_signs(all)


func _grounds(all: Array, delta: float) -> void:
	var here := {}
	for charm: Dictionary in all:
		var at: Vector3 = charm["at"]
		if not at.is_finite():
			continue
		var n: int = charm["n"]
		var id: String = charm["id"]
		here[n] = true
		if _zones.has(n) and _zones[n]["id"] != id: # another scene counts from one again
			_drop_zone(n)
		if not _zones.has(n):
			var node := Spellwork.zone(id, G.ALL[id], charm["radius"], view.master, _bright())
			view.add_child(node)
			node.position = at
			_zones[n] = {"node": node, "id": id, "pack": [], "swing": 0.0, "born": Time.get_ticks_msec()}
			if id == "conjure_animals":
				for i in 3:
					var wolf := Spellwork.ghost_wolf(Spellwork.light(id))
					node.add_child(wolf[0])
					_zones[n]["pack"].append(wolf)
		var zone: Dictionary = _zones[n]
		zone["at"] = at
		zone["radius"] = charm["radius"]
		_stir(zone, charm, delta)
	for n: int in _zones.keys():
		if not here.has(n):
			_drop_zone(n)


func _drop_zone(n: int) -> void:
	_zones[n]["node"].queue_free()
	_zones.erase(n)


## Every frame: a servant glides to its place, spirits go round, streaks turn with the wind.
func _stir(zone: Dictionary, charm: Dictionary, delta: float) -> void:
	var node: Node3D = zone["node"]
	var goal: Vector3 = charm["at"]
	var clock := Time.get_ticks_msec() * 0.001
	var grown := clampf((Time.get_ticks_msec() - int(zone["born"])) / 450.0, 0.02, 1.0)
	node.scale = Vector3.ONE * (1.0 - pow(1.0 - grown, 3.0))
	if G.ALL[charm["id"]]["shape"] == "aura" and view.figures.has(charm["by"]):
		goal = view.figures[charm["by"]].position
		node.position = goal
	var before := node.position
	node.position = node.position.lerp(goal, 1.0 - exp(-delta * 7.0))
	var dir: Vector3 = charm["dir"]
	var yaw := atan2(-dir.x, -dir.z)
	match zone["id"]:
		"gust_of_wind", "web", "grease":
			node.rotation.y = lerp_angle(node.rotation.y, yaw, 1.0 - exp(-delta * 10.0))
		"wind_wall":
			node.rotation.y = yaw
		"fog_cloud", "sleet_storm", "stinking_cloud":
			var paint: ShaderMaterial = (node.get_node("Mist") as MeshInstance3D).material_override
			var state: Dictionary = view.hero()
			var inside: bool = view.master or not state.is_empty() and _eye(view.figures[state["id"]]).distance_to(goal + Vector3(0, 1.0, 0)) < zone["radius"]
			paint.set_shader_parameter("clear", move_toward(float(paint.get_shader_parameter("clear")), 1.0 if inside else 0.0, delta * 4.0))
		"silence":
			for i in 3:
				var k := fposmod(clock * 0.16 + i / 3.0, 1.0)
				var hoop: MeshInstance3D = node.get_node("Hoop%d" % i)
				hoop.position.y = lerpf(3.4, 0.08, k)
				(hoop.material_override as StandardMaterial3D).albedo_color.a = 0.45 * sin(PI * k)
		"spirit_guardians":
			node.get_node("Round0").rotation.y = clock * 0.9
			node.get_node("Round1").rotation.y = -clock * 1.3
			for row in 2:
				for i in 4:
					(node.get_node("Round%d" % row).get_child(i) as Node3D).position.y = 0.15 * sin(clock * 2.0 + i * 1.6 + row)
		"flaming_sphere":
			var ball: Node3D = node.get_node("Ball")
			var moved := Vector3(node.position.x - before.x, 0, node.position.z - before.z)
			if moved.length() > 0.001:
				ball.basis = Basis(moved.normalized().cross(Vector3.DOWN).normalized(), moved.length() / 0.55) * ball.basis
			else:
				ball.rotate_y(delta * 0.8)
			ball.position.y = 0.72 + 0.04 * sin(clock * 5.0)
		"spiritual_weapon":
			var arm: Node3D = node.get_node("Hammer")
			zone["swing"] = maxf(0.0, float(zone["swing"]) - delta * 2.6)
			var k: float = zone["swing"]
			arm.rotation = Vector3(-1.7 * sin(PI * k), clock * 0.5 if k <= 0.0 else arm.rotation.y, 0.12 * sin(clock * 2.0))
			arm.position.y = 1.35 + 0.08 * sin(clock * 2.3)
		"conjure_animals":
			for i in zone["pack"].size():
				var wolf: Array = zone["pack"][i]
				var turn: float = clock * 1.1 + TAU * i / 3.0
				var out := 1.5 + 0.5 * sin(clock * 0.9 + i * 2.0)
				var at := Vector3(cos(turn), 0, sin(turn)) * out
				(wolf[0] as Node3D).position = at
				(wolf[0] as Node3D).rotation.y = -turn + PI
				if wolf[1] != null:
					wolf[1].step(delta, node.position + at, -turn + PI, "", 1.0)
					(wolf[0] as Node3D).position = at


## The hammer of a priest swings at whoever the attack names.
func strike(actor: int, weapon: String, target: int) -> void:
	if weapon != G.ALL["spiritual_weapon"]["name"] or not view.figures.has(target):
		return
	var charm := {}
	for other in charms():
		if other["id"] == "spiritual_weapon" and other["by"] == actor:
			charm = other
	if _zones.has(charm.get("n", 0)):
		var zone: Dictionary = _zones[charm["n"]]
		var arm: Node3D = zone["node"].get_node("Hammer")
		var to: Vector3 = view.figures[target].position - arm.global_position
		arm.rotation.y = atan2(-to.x, -to.z)
		zone["swing"] = 1.0


func _bodies(all: Array, delta: float) -> void:
	var here := {}
	var glass := {}
	var coats := {}
	var small := {}
	var clock := Time.get_ticks_msec() * 0.001
	for charm: Dictionary in all:
		var id: String = charm["id"]
		for who: int in charm["targets"]:
			if not view.figures.has(who):
				continue
			var figure: Node3D = view.figures[who]
			if id == "barkskin":
				coats[who] = Color(0.42, 0.30, 0.16, 0.55)
			elif id == "heat_metal":
				coats[who] = Color(1.0, 0.32, 0.06, 0.34 + 0.14 * roundf(sin(clock * 5.0)) * (1.0 if _bright() else 0.0))
			elif id == "enlarge" and view._is_foe(figure):
				small[who] = true
			elif id in ["mirror_image", "blur"]:
				glass[charm["n"]] = true
				_reflect(charm, figure, clock)
				continue
			var key := "%d:%d" % [charm["n"], who]
			var thing: Dictionary = _worn.get(key, {})
			if not thing.is_empty() and (thing["id"] != id or not is_instance_valid(thing["node"])): # the figure was made anew
				_take_off(key)
				thing = {}
			if thing.is_empty():
				var node := _dress(charm, figure)
				if node == null:
					continue
				thing = {"node": node, "id": id}
				_worn[key] = thing
			here[key] = true
			_sway(thing["node"], charm, figure, clock)
	for key: String in _worn.keys():
		if not here.has(key):
			_take_off(key)
	for n: int in _ghosts.keys():
		if not glass.has(n):
			_break(n)
	for id: int in view.figures:
		var figure: Node3D = view.figures[id]
		figure.coat = coats.get(id, Color(0, 0, 0, 0))
		figure.shrunk = 0.68 if small.has(id) else 1.0
		figure.lift = 0.32 + 0.05 * sin(clock * 2.0) if figure.data.get("flying", false) and figure.data["hp"] > 0 else 0.0


func _take_off(key: String) -> void:
	if is_instance_valid(_worn[key]["node"]):
		_worn[key]["node"].queue_free()
	_worn.erase(key)


## What a body wears while a spell lies on it, or null when the badge over the head is enough.
func _dress(charm: Dictionary, figure: Node3D) -> Node3D:
	var id: String = charm["id"]
	var tone := Spellwork.light(id, charm["pick"])
	var node: Node3D = null
	var joint := ""
	match id:
		"guidance":
			node = Spellwork.orbit("star", tone, 1, 0.42, 1.75, 0.2)
		"resistance":
			node = Spellwork.orbit("splinter", tone, 5, 0.5, 1.1, 0.24, 0.7)
		"produce_flame":
			node = Surge.palm("fire")
			node.scale = Vector3.ONE * 1.4
			joint = "RightItem"
		"shillelagh", "divine_favor", "magic_weapon", "vampiric_touch":
			node = Spellwork.orbit({"shillelagh": "leaf", "divine_favor": "star", "magic_weapon": "needle", "vampiric_touch": "drop"}[id], tone, 5, 0.09, 0.0, 0.12)
			node.position = Vector3(0, 0.25, 0)
			joint = "RightItem"
		"flame_blade":
			node = Spellwork.fire_blade()
			joint = "RightItem"
		"bane", "phantasmal_force":
			node = Spellwork.shower(tone, false)
		"acid_arrow":
			node = Spellwork.shower(tone, false, true)
		"heroism":
			node = Spellwork.orbit("tongue", tone, 6, 0.24, 1.95, 0.13)
		"beacon_of_hope":
			node = Spellwork.orbit("tongue", tone, 1, 0.0, 2.02, 0.22)
		"hideous_laughter", "sleep":
			node = Node3D.new()
			for i in 3:
				var mark := Spellwork.emblem(id, 0.24, Color(tone, 0.9))
				(mark.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				(mark.material_override as StandardMaterial3D).billboard_keep_scale = true
				node.add_child(mark)
		"goodberry":
			node = Spellwork.orbit("drop", tone, 3, 0.27, 0.92, 0.12)
		"expeditious_retreat", "jump":
			node = Spellwork.orbit("ring" if id == "jump" else "needle", tone, 4 if id == "jump" else 6, 0.05 if id == "jump" else 0.3, 0.12, 0.34 if id == "jump" else 0.18)
		"mage_armor", "sanctuary", "slow", "bestow_curse":
			node = Node3D.new()
			for i in 3:
				var hoop := Surge.Wind._shape(Surge.Wind._arc(), Surge.Wind._paint(Color(tone, {"mage_armor": 0.32, "sanctuary": 0.7}.get(id, 0.85))))
				hoop.position.y = {"mage_armor": 0.7 + 0.4 * i, "sanctuary": 0.12, "slow": 0.5 + 0.5 * i, "bestow_curse": 1.1}[id]
				hoop.rotation = Vector3(0.0 if id != "bestow_curse" else 0.6, TAU * i / 3.0, 0.0)
				hoop.scale = Vector3.ONE * float({"mage_armor": 0.42, "sanctuary": 0.95, "slow": 0.6, "bestow_curse": 0.5}[id])
				node.add_child(hoop)
		"protection_from_poison", "protection_from_energy":
			node = Spellwork.orbit("drop" if id == "protection_from_poison" else "needle", tone, 2, 0.5, 1.0, 0.24)
		"fly":
			node = Spellwork.wings(tone)
			joint = "Torso"
			node.position = Vector3(0, 0.25, 0.2)
		"blindness":
			if charm["pick"] == "blinded":
				var band := BoxMesh.new()
				band.size = Vector3(0.34, 0.1, 0.34)
				node = Surge.Wind._shape(band, Surge.Wind._paint(Color(0.06, 0.03, 0.10, 0.94)))
				node.position.y = 0.14
				joint = "Head"
		"warding_bond":
			node = Spellwork.bond(tone)
			view.add_child(node)
			return node
		"mind_spike":
			if charm["by"] != view._my_id() and not view.master:
				return null # nobody but the caster feels where the mind is
			node = Node3D.new()
			var mark := Spellwork.emblem(id, 0.5, Color(tone, 0.95), "", true)
			(mark.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			(mark.material_override as StandardMaterial3D).billboard_keep_scale = true
			node.add_child(mark)
			view.add_child(node)
			return node
	if node == null:
		return null
	if joint != "":
		figure.wear(joint, node)
	else:
		figure.add_child(node)
	return node


func _sway(node: Node3D, charm: Dictionary, figure: Node3D, clock: float) -> void:
	var id: String = charm["id"]
	var own: bool = view._first and figure.data["id"] == view._my_id()
	node.visible = not figure.data["dead"] and (not own or id in ["produce_flame", "flame_blade", "shillelagh", "divine_favor", "magic_weapon", "vampiric_touch", "warding_bond"])
	match id:
		"hideous_laughter", "sleep":
			for i in 3:
				var k := fposmod(clock * (1.4 if id == "hideous_laughter" else 0.45) + i / 3.0, 1.0)
				var mark: MeshInstance3D = node.get_child(i)
				mark.position = Vector3(0.28 * sin(i * 2.1 + k * 3.0), (0.5 if figure.data["prone"] else 1.8) + 0.8 * k, 0)
				mark.scale = Vector3.ONE * lerpf(0.12, 0.3, k)
				(mark.material_override as StandardMaterial3D).albedo_color.a = 0.95 * sin(PI * k)
		"warding_bond":
			if view.figures.has(charm["by"]):
				Spellwork.stretch(node, view.figures[charm["by"]].position + Vector3(0, 1.1, 0), figure.position + Vector3(0, 1.1, 0))
		"mind_spike":
			node.position = figure.position + Vector3(0, 2.6 + 0.06 * sin(clock * 3.0), 0)
			node.visible = not figure.data["dead"]
		"fly":
			var beat := 0.35 * sin(clock * (9.0 if figure.data["pos"] != figure.position else 4.0))
			(node.get_node("Left") as Node3D).rotation = Vector3(0, 0.5, beat)
			(node.get_node("Right") as Node3D).rotation = Vector3(0, -0.5, -beat)
		"jump":
			node.position.y = 0.12 + (0.14 * absf(sin(clock * 6.0)) if figure.data.get("springy", false) else 0.0)
		"slow":
			node.rotation.y = clock * 0.35
			for i in 3:
				(node.get_child(i) as Node3D).rotation.y = TAU * i / 3.0 - clock * 0.9 * i
		"produce_flame":
			(node.get_node("Motes") as Node3D).rotation.y = clock * 3.0
		"bestow_curse":
			node.rotation.y = -clock * 1.4
		"flame_blade":
			node.scale = Vector3(1, 1.0 + 0.07 * sin(clock * 13.0), 1)
		"bane", "phantasmal_force", "acid_arrow", "blindness":
			pass
		_:
			node.rotation.y = clock * {"mage_armor": 0.5, "sanctuary": 0.7, "goodberry": 0.0, "shillelagh": 3.0}.get(id, 1.7)


## Copies of the figure: they stand around it, or shiver on the same spot.
func _reflect(charm: Dictionary, figure: Node3D, clock: float) -> void:
	var n: int = charm["n"]
	var blurred: bool = charm["id"] == "blur"
	var count: int = 2 if blurred else maxi(0, int(charm["left"]))
	var own: bool = view._first and figure.data["id"] == view._my_id()
	var now: Dictionary = _ghosts.get(n, {})
	if not now.is_empty() and (now["of"] != figure.get_instance_id() or now["id"] != charm["id"]):
		_break(n)
		now = {}
	if now.is_empty():
		now = {"of": figure.get_instance_id(), "id": charm["id"], "all": []}
		_ghosts[n] = now
	while now["all"].size() < count:
		var ghost: Node3D = view.new_figure()
		ghost.own = figure.own
		ghost.nameless = true
		ghost.solid = false
		ghost.predicted = true # placed here
		ghost.build(figure.kind, figure.look, figure.form, figure.origin, figure.guise)
		ghost.coat = Color(Spellwork.tone(charm["id"]), 0.35)
		view.add_child(ghost)
		ghost.set_ghostly(0.72 if blurred else 0.42)
		figure.echoes.append(ghost)
		now["all"].append(ghost)
	while now["all"].size() > count:
		var ghost: Node3D = now["all"].pop_back()
		figure.echoes.erase(ghost)
		ghost.queue_free()
	for i in now["all"].size():
		var ghost: Node3D = now["all"][i]
		if not is_same(ghost.data, figure.data):
			ghost.apply(figure.data)
			ghost.set_ghostly(0.72 if blurred else 0.42)
		var turn: float = clock * 0.5 + TAU * i / 3.0
		ghost.position = figure.position + (Vector3(0.14 * sin(clock * 7.0 + PI * i), 0, 0.14 * cos(clock * 5.0 + PI * i)) if blurred else Vector3(cos(turn), 0, sin(turn)) * 0.95)
		ghost.rotation.y = figure.rotation.y
		ghost.lift = figure.lift
		ghost.visible = figure.visible and not (own and blurred) and not figure.data["dead"]


func _break(n: int) -> void:
	for ghost: Node3D in _ghosts[n]["all"]:
		for figure: Node3D in view.figures.values():
			figure.echoes.erase(ghost)
		ghost.queue_free()
	_ghosts.erase(n)


## A row of signs over every head: what lies on it, good in the spell's own tone, bad on red.
func _signs(all: Array) -> void:
	var rows := {}
	for charm: Dictionary in all:
		for who: int in charm["targets"]:
			if view.figures.has(who) and (charm["id"] != "mind_spike" or charm["by"] == view._my_id() or view.master):
				rows.get_or_add(who, []).append([charm["id"], charm["pick"]])
	for who: int in _badges.keys():
		if not rows.has(who) or rows[who] != _badges[who]["what"]:
			_badges[who]["node"].queue_free()
			_badges.erase(who)
	var camera: Vector3 = view._camera.global_position
	for who: int in rows:
		var figure: Node3D = view.figures[who]
		if not _badges.has(who):
			var row := Node3D.new()
			for i in rows[who].size():
				var id: String = rows[who][i][0]
				var mark := Node3D.new()
				var back := QuadMesh.new()
				back.size = Vector2(1.3, 1.3)
				var plate := Surge.Wind._shape(back, Surge.Wind._paint(Color(0.45, 0.05, 0.08, 0.75) if id in HURTFUL or id == "enlarge" and view._is_foe(figure) else Color(0.04, 0.09, 0.14, 0.72)))
				plate.position.z = -0.02
				mark.add_child(plate)
				mark.add_child(Spellwork.emblem(id, 1.0, Color(Spellwork.light(id, rows[who][i][1]).lightened(0.35), 1.0)))
				mark.position.x = (i - (rows[who].size() - 1) / 2.0) * 1.45
				row.add_child(mark)
			view.add_child(row)
			_badges[who] = {"node": row, "what": rows[who]}
		var node: Node3D = _badges[who]["node"]
		var away := camera.distance_to(figure.position)
		node.visible = figure.visible and away < REACH and not figure.data["dead"] and not (view._first and who == view._my_id())
		if not node.visible:
			continue
		node.scale = Vector3.ONE * 0.2 * clampf(away / 6.0, 0.8, 1.8)
		node.position = figure.position + Vector3(0, figure.name_height() + (0.0 if figure.own else 0.10 * maxf(3.0, away) * 0.55), 0)
		node.rotation.y = atan2(camera.x - node.position.x, camera.z - node.position.z)


# --- the lines of the interface ---------------------------------------------------------------------

## What lies on the hero, in one line.
func resources(state: Dictionary, tick: float) -> PackedStringArray:
	var out := PackedStringArray()
	var names := PackedStringArray()
	for charm in charms():
		if state["id"] not in charm["targets"] and (charm["by"] != state["id"] or charm["at"] == Vector3.INF):
			continue
		if charm["id"] == "mind_spike" and charm["by"] != state["id"]:
			continue
		var line: String = str(G.ALL[charm["id"]]["name"]).to_lower()
		match charm["id"]:
			"goodberry", "mirror_image":
				line += " ×%d" % charm["left"]
			_:
				var seconds := ceili((float(charm["until"]) - tick) / C.TPS)
				if seconds < 600:
					line += " %d:%02d" % [maxi(0, seconds) / 60, maxi(0, seconds) % 60]
		names.append(line)
	if not names.is_empty():
		out.append("Чары: " + ", ".join(names))
	if state.get("away", 0) > tick:
		out.append("Вы за гранью мира: ещё %d с" % ceili((state["away"] - tick) / C.TPS))
	return out


## What lies on somebody else, for the line under the sight.
func words(who: int) -> PackedStringArray:
	var out := PackedStringArray()
	for charm in charms():
		if charm["id"] in TOLD: # the condition already says so
			continue
		if who in charm["targets"] and (charm["id"] != "mind_spike" or charm["by"] == view._my_id()):
			out.append(str(G.ALL[charm["id"]]["name"]).to_lower())
	return out


func key_line(state: Dictionary) -> String:
	if not reads(state) or state["form"] != "":
		return ""
	var parts := PackedStringArray()
	var laid := keys(state)
	for i in laid.size():
		if laid[i] == "":
			continue
		var id: String = laid[i]
		var circle: int = G.ALL[id]["circle"]
		var held := mine(id)
		var name: String = AGAIN[id] if not held.is_empty() and AGAIN.has(id) else G.ALL[id]["name"]
		var order: String = view._pets.key_name(id, state) if PetsView.calls(id) else ""
		if order != "":
			name = order
		var price: String = "" if circle == 0 or PetsView.calls(id) and PetsView.gratis(id, state) or name != G.ALL[id]["name"] else (" " + ["I", "II", "III"][circle - 1] if _circle(state, id, false) > 0 else " (нет ячеек)")
		parts.append("%s %s%s" % [Settings.key_name("book%d" % (i + 1)), name, price])
	parts.append("%s Гримуар" % Settings.key_name("book"))
	return "    ".join(parts)
