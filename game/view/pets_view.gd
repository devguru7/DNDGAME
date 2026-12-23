extends Node
## Companions on the player's screen: what the key of a calling spell would do now, where a
## bird sits or circles, who is under a saddle, bones the sea has given back, the picture
## from a familiar's eyes, and what everything they do looks and sounds like. It decides
## nothing: places and distances are the ones the server asks (core/pets.gd, sim/pets.gd).

const C := preload("res://core/config.gd")
const G := preload("res://core/grimoire.gd")
const Table := preload("res://core/pets.gd")
const Forms := preload("res://core/forms.gd")
const Landing := preload("res://core/landing.gd")
const Conditions := preload("res://core/conditions.gd")
const Rules := preload("res://sim/pets.gd") # only for places, never for deeds
const Druid := preload("res://sim/druid.gd") # only for where the floor is
const Marker := preload("res://view/marker.gd")
const Settings := preload("res://view/settings.gd")
const Spellwork := preload("res://view/spellwork.gd")
const Look := preload("res://view/look.gd")

const WARM := Color(1.0, 0.7, 0.2)
const CIRCLES := ["", "I", "II", "III"]
## Voices, the pitch with them.
const VOICES := {"hound": ["trail_bark", 1.0], "owl": ["pet_hoot", 1.0], "raven": ["pet_caw", 1.0], "hawk": ["pet_screech", 1.0], "cat": ["meow", 1.25], "rat": ["pet_squeak", 1.0],
	"steed": ["pet_neigh", 1.0], "zombie": ["pet_groan", 1.0], "skeleton": ["pet_rattle", 1.0]}
## The orders in one line, for the page of the book.
const ORDERS := {
	"find_familiar": "Дальше клавиша — приказ. Враг: мешать, пол: ждать там, под ноги: ко мне. Shift: его глазами, Shift под ноги: спрятать",
	"find_steed": "Дальше клавиша — приказ. Враг: бить, пол: ждать там, под ноги: ко мне. Shift: его дар",
	"animate_dead": "Дальше клавиша — приказ. Враг: бить, пол: стеречь, под ноги: ко мне, другое тело: поднять и его",
}
const PICTURE := Vector2i(352, 216)
const RISING := 1.4

var view: Node

var _bones: Array[Node3D] = []
var _new: Dictionary = {} # id -> how it appears: its figure may come a moment later
var _box: PanelContainer # the picture from the familiar's eyes
var _screen: SubViewport
var _eye: Camera3D


func setup(game_view: Node) -> void:
	view = game_view


static func calls(id: String) -> bool:
	return G.ALL.has(id) and G.ALL[id]["shape"] == "call"


## The hero's living companions brought by a spell ("" for any), in the order of their names.
func mine(id := "") -> Array:
	var me: int = view._my_id()
	var out: Array = view.figures.values().filter(func(figure: Node) -> bool:
		return Table.is_pet(figure.kind) and int(figure.data.get("owner", 0)) == me and not figure.data["dead"] and (id == "" or Table.KINDS[figure.kind]["spell"] == id))
	out.sort_custom(func(a: Node, b: Node) -> bool: return a.data["id"] < b.data["id"])
	return out


func _name(kind: String, look: String) -> String:
	return Table.stats(kind, look)["name"]


# --- the key --------------------------------------------------------------------------------

## What stands on the key instead of the name of the spell, "" for the name itself.
func key_name(id: String, state: Dictionary) -> String:
	var all := mine(id)
	if id == "find_familiar" and all.is_empty() and state.get("pocket", "") != "":
		return "Вернуть: " + _name("familiar", state["pocket"]).to_lower()
	if all.is_empty():
		return ""
	return "Приказ: " + ("мертвецы ×%d" % all.size() if id == "animate_dead" and all.size() > 1 else str(all[0].data["name"]).to_lower())


static func gratis(id: String, state: Dictionary) -> bool:
	return G.ALL[id].get("ritual", false) or id == "find_steed" and state.get("steed_free", false)


## Fills `shown` the way the server will act; the same questions in the same order as
## sim/pets.gd: cast and told.
func place(shown: Dictionary, id: String, alt: bool, state: Dictionary, aim: Dictionary) -> void:
	var all := mine(id)
	var me: Node3D = view.figures[state["id"]]
	var foe: int = aim["target"]
	var at: Vector3 = aim["aim"]
	if foe != 0 and (not view.figures.has(foe) or view.figures[foe].data["dead"]):
		foe = 0
	if foe != 0:
		at = view.figures[foe].position + Vector3(0, 0.05, 0)
	shown["aim"] = at
	shown["target"] = foe
	var line := ""
	if id == "find_familiar" and not all.is_empty() and (alt and _flat(me.position, at) <= Rules.HEEL and foe == 0 or not alt and aim["ally"] == all[0].data["id"]):
		shown["target"] = all[0].data["id"]
		view._marker.ring(all[0].position, 0.4, Spellwork.light(id))
		line = "%s — спрятать за грань мира%s" % [all[0].data["name"], _wait(state["attack_ready"])]
	elif not all.is_empty() and not _anew(id, all, state, me, foe, at):
		line = _command(shown, id, all, alt, state, me, aim, at, foe)
	else:
		line = _call(shown, id, all, alt, state, me, at)
	shown["note"] = line
	if shown["reason"] != "":
		shown["reason"] = "%s\n%s" % [G.ALL[id]["name"], shown["reason"]]


func _wait(ready: Variant) -> String:
	var left: float = maxf(float(ready) - view._estimated_tick(), 0.0) / C.TPS
	return " · через %.1f с" % left if left > 0.05 else ""


func _anew(id: String, all: Array, state: Dictionary, me: Node3D, foe: int, at: Vector3) -> bool:
	var calm: bool = view._tome.book().get("calm", true)
	match id:
		"find_familiar":
			return foe == 0 and all[0].look != view._tome.pick(state, id) and _flat(me.position, at) <= Rules.HEEL and calm
		"animate_dead":
			var found := _remains(me, at)
			return foe == 0 and not found.is_empty() and (found["at"] as Vector3).distance_to(at) <= 1.5 and calm
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Rules.corpse with what the snapshot tells.
func _remains(me: Node3D, at: Vector3) -> Dictionary:
	var best := {}
	for id: int in view.figures:
		var data: Dictionary = view.figures[id].data
		if C.MONSTERS.has(data["kind"]) and data["dead"] and not data.get("risen", false) and not data["falling"] and C.MONSTERS[data["kind"]].get("type", "") == "humanoid":
			best = Rules.nearer(me.position, at, best, {"at": data["pos"], "body": id})
	var taken: Array = view.client.snap.get("bones", [])
	for i in Table.BONES.size():
		if i not in taken:
			best = Rules.nearer(me.position, at, best, {"at": Table.BONES[i], "bones": i})
	return best


func _call(shown: Dictionary, id: String, all: Array, alt: bool, state: Dictionary, me: Node3D, at: Vector3) -> String:
	var spell: Dictionary = G.ALL[id]
	var tone := Spellwork.light(id, view._tome.pick(state, id))
	if id == "find_familiar" and state.get("pocket", "") != "":
		view._marker.ring(me.position, 0.9, tone)
		return "Вернуть из-за грани: %s%s" % [_name("familiar", state["pocket"]), _wait(state["attack_ready"])]
	var chosen: String = view._tome.pick_name(id, view._tome.pick(state, id))
	var line: String = spell["name"] + (" · " + chosen if chosen != "" else "")
	var circle: int = view._tome._circle(state, id, alt)
	if spell.get("ritual", false):
		line += " · ритуал, без ячейки"
	elif gratis(id, state) and not alt:
		line += " · без ячейки"
	elif circle == 0:
		shown["reason"] = "Нет ячеек %s круга и выше" % CIRCLES[int(spell["circle"])]
	else:
		line += " · ячейка " + CIRCLES[circle]
	if view._tome._hushed(state["pos"]):
		shown["reason"] = view._tome.Rules.HUSHED
	if spell.get("calm", false) and not view._tome.book().get("calm", true):
		shown["reason"] = Rules.RESTLESS
	match id:
		"find_familiar":
			view._marker.ring(me.position, 0.9, Marker.BAD if shown["reason"] != "" else tone)
			if not all.is_empty():
				line += "\nСменит: " + str(all[0].data["name"]).to_lower()
		"find_steed":
			var spot: Variant = Rules.stall(me.get_world_3d().direct_space_state, me.position, me.position + Vector3(0, Forms.eyes(me.data), 0), Vector3(-sin(me.rotation.y), 0, -cos(me.rotation.y)), at)
			if spot is String:
				shown["reason"] = spot if shown["reason"] == "" else shown["reason"]
			else:
				view._marker.ring(spot, 0.9, Marker.BAD if shown["reason"] != "" else tone)
		"animate_dead":
			var found := _remains(me, at)
			if found.is_empty():
				shown["reason"] = "Рядом нет ни тела, ни костей: подойдите на " + G.metres(Rules.CORPSE_REACH)
			else:
				view._marker.ring(found["at"], 0.8, Marker.BAD if shown["reason"] != "" else tone)
				line += "\nВстанет: " + ("зомби, " + str(view.figures[found["body"]].data["name"]) if found.has("body") else "скелет с луком")
			if all.size() >= Table.HORDE:
				shown["reason"] = "Больше %d мертвецов вам не удержать" % Table.HORDE
	return line + _wait(state["attack_ready"])


## The words of sim/pets.gd: told and order.
func _command(shown: Dictionary, id: String, all: Array, alt: bool, state: Dictionary, me: Node3D, aim: Dictionary, at: Vector3, target: int) -> String:
	var kind: String = all[0].kind
	var far := float(Table.KINDS[kind]["range"])
	var near := all.filter(func(pet: Node3D) -> bool: return me.position.distance_to(pet.position) <= far)
	var who: String = "Мертвецы ×%d" % near.size() if near.size() > 1 else str(all[0].data["name"])
	if near.is_empty():
		shown["reason"] = "Слишком далеко: слышит до " + G.metres(far)
		return who
	if alt:
		return _special(shown, near[0], state, aim)
	if int(near[0].data.get("rider", 0)) != 0:
		shown["reason"] = "Верхом он слушается поводьев: сперва спешьтесь (%s)" % Settings.key_name("use")
		return who
	var tone := Spellwork.light(id)
	var wait := _wait(state["bonus_ready"]) if id == "animate_dead" else ""
	if target != 0:
		var foe: Node3D = view.figures[target]
		view._marker.ring(foe.position, 0.8, WARM)
		return "%s — %s: %s%s" % [who, "мешать, следующий удар точнее" if kind == "familiar" else "бить", foe.data["name"], wait]
	if _flat(me.position, at) <= Rules.HEEL and absf(at.y - me.position.y) < 1.5:
		view._marker.ring(me.position, 0.9, tone)
		return "%s — %s%s" % [who, "уже рядом" if near.all(func(pet: Node3D) -> bool: return pet.data["order"] == "heel") else "ко мне", wait]
	var spot: Vector3 = Druid.ground(at) if at.is_finite() else Vector3.INF
	if spot == Vector3.INF or me.position.distance_to(spot) > 36.0:
		shown["reason"] = "Туда не послать: наведите на пол ближе 36 м"
		return who
	view._marker.ring(spot, 0.8, tone)
	return "%s — туда и %s%s" % [who, "ждать" if kind == "familiar" else "стеречь", wait]


func _special(shown: Dictionary, pet: Node3D, state: Dictionary, aim: Dictionary) -> String:
	if pet.kind == "familiar":
		view._marker.ring(pet.position, 0.4, Spellwork.light("find_familiar"))
		return "%s — смотреть его глазами 6 с%s" % [pet.data["name"], _wait(state["bonus_ready"])]
	if pet.kind != "steed":
		shown["reason"] = "Этого они не умеют: только идти и бить"
		return ""
	var gift: String = Table.SPIRITS[pet.look]["gift"]
	var line := "%s — «%s»" % [pet.data["name"], gift]
	if state.get("steed_gift", false):
		shown["reason"] = "«%s» вернётся после долгого отдыха" % gift
		return line
	if Conditions.helpless(pet.data) != "":
		shown["reason"] = Rules.DAZED
		return line
	match pet.look:
		"celestial":
			shown["target"] = aim["ally"]
			line += ": 2d8 и круг"
			var found: Variant = Rules.patient(pet.data, aim["ally"], view.figures.values().map(func(figure: Node) -> Dictionary: return figure.data))
			if found is String:
				shown["reason"] = found
				view._marker.ring(pet.position, C.REACH, Marker.BAD)
			else:
				var tone := Spellwork.light("find_steed", "celestial")
				shown["target"] = found["id"] # whoever is named here is healed, even if another is hurt worse a moment later
				line += ", лечит: " + str(found["name"])
				view._marker.ring(pet.position, C.REACH, tone)
				view._marker.ring(view.figures[found["id"]].position, 0.6, tone)
		"fey":
			shown["aim"] = aim["aim"]
			var mover: Node3D = view.figures[state["id"]] if int(pet.data.get("rider", 0)) == state["id"] else pet
			var body: Dictionary = Forms.of(mover.data)
			var found := Landing.find(pet.get_world_3d().direct_space_state, mover.position, float(body["radius"]), [], aim["aim"], false, float(body["eyes"]), float(body["height"]), Table.GIFT_RANGE)
			if found.has("reason"):
				shown["reason"] = found["reason"]
			else:
				view._marker.ring(found["goal"], 0.9, Spellwork.light("find_steed", "fey"))
				line += ": вместе с вами" if mover != pet else ": без седока"
		_:
			if not view.figures.has(aim["target"]) or pet.position.distance_to(view.figures[aim["target"]].position) > Table.GIFT_RANGE:
				shown["reason"] = "Наведите на врага, которого видит скакун, до " + G.metres(Table.GIFT_RANGE)
			else:
				view._marker.ring(view.figures[aim["target"]].position, 0.8, WARM)
				line += ": " + str(view.figures[aim["target"]].data["name"])
	return line


## The familiar that would carry a touch to somebody out of arm's reach: Rules.hand.
func hand(me: Node3D, other: Node3D, spell: Dictionary) -> Node3D:
	if not spell.has("school") or not spell.get("touch", false) or spell.get("own", false):
		return null
	for pet: Node3D in mine("find_familiar"):
		if pet == other or pet.data["prone"] or float(pet.data["reaction_ready"]) > view._estimated_tick() or me.position.distance_to(pet.position) > float(Table.KINDS["familiar"]["range"]):
			continue
		var radius := float(C.MONSTERS.get(other.kind, Forms.of(other.data)).get("radius", C.ACTOR_RADIUS))
		if _flat(pet.position, other.position) <= C.REACH + radius + 0.2 and absf(pet.position.y - other.position.y) <= 1.2 \
				and Landing.clear(me.get_world_3d().direct_space_state, pet.position + Vector3(0, Forms.eyes(pet.data), 0), view._at(other, 0.8)):
			return pet
	return null


## The steed one sits on and the bird on one's own shoulder are not aimed at by accident.
func underfoot(figure: Node3D) -> bool:
	var me: int = view._my_id()
	return int(figure.data.get("rider", 0)) == me or figure.kind == "familiar" and int(figure.data.get("owner", 0)) == me and figure.data["order"] == "heel" and _flat(view.figures[me].position, figure.position) < 1.2


# --- the lines ---------------------------------------------------------------------------------

## Beside one's own steed, when nothing else is at hand.
func prompt(state: Dictionary) -> String:
	if int(state["mount"]) != 0 or state["form"] != "" or state["kind"] != "paladin":
		return ""
	for steed: Node3D in mine("find_steed"):
		if _flat(state["pos"], steed.position) <= C.REACH + float(Table.STEED["radius"]) and absf(state["pos"].y - steed.position.y) < 1.0:
			var reason := Table.no_seat(state)
			return reason if reason != "" else "%s — в седло: %s" % [Settings.key_name("use"), steed.data["name"]]
	return ""


func resources(state: Dictionary, tick: float) -> PackedStringArray:
	var out := PackedStringArray()
	if state.get("pocket", "") != "":
		out.append(_name("familiar", state["pocket"]) + " ждёт за гранью мира")
	if state.get("eyes", 0) > tick:
		out.append("Глазами фамильяра: %d с" % ceili((state["eyes"] - tick) / C.TPS))
	var dead := mine("animate_dead")
	for pet: Node3D in mine("find_familiar") + mine("find_steed") + (dead if dead.size() == 1 else []):
		var data: Dictionary = pet.data
		var doing: String = "под седлом (%s — спешиться, %s — галоп)" % [Settings.key_name("use"), Settings.key_name("run")] if int(data.get("rider", 0)) != 0 else _doing(pet)
		out.append("%s  %d/%d · %s" % [data["name"], data["hp"], data["max_hp"], doing])
		if pet.kind == "steed" and not state.get("steed_gift", false):
			out.append("Дар скакуна: " + str(Table.SPIRITS[pet.look]["gift"]))
	if dead.size() > 1:
		out.append("Мертвецы ×%d · %s" % [dead.size(), _doing(dead[0])])
	return out


func _doing(pet: Node3D) -> String:
	if pet.data["order"] == "attack":
		var prey: Node = view.figures.get(int(pet.data.get("quarry", 0)))
		return ("мешает" if pet.kind == "familiar" else "бьёт") + ("" if prey == null else ": " + str(prey.data["name"]))
	return "рядом" if pet.data["order"] == "heel" else "ждёт" if pet.kind == "familiar" else "стережёт"


# --- what has happened ----------------------------------------------------------------------------

func _voice(kind: String, look: String, pitch := 1.0) -> void:
	var line: Array = VOICES[look if kind == "familiar" else kind]
	view._sfx.play(line[0], float(line[1]) * pitch)


func _speak(pet: int, pitch := 1.0) -> void:
	if view.figures.has(pet) and Table.is_pet(view.figures[pet].kind):
		_voice(view.figures[pet].kind, view.figures[pet].look, pitch)


func _puff(at: Vector3, id: String, pick := "") -> void:
	view.add_child(Spellwork.splash(at + Vector3(0, 0.8, 0), id, 0.9, Settings.read("flashes"), pick))


## Returns whether the event was about a companion.
func on_event(event: Dictionary) -> bool:
	var data: Dictionary = event["data"]
	var actor: int = data.get("actor", 0)
	var pet: int = data.get("pet", 0)
	match event["kind"]:
		"pet_come":
			_come(actor, data)
		"pet":
			_obey(actor, pet, data)
		"pet_lost":
			var why: String = "не идёт по шипам" if data["thorns"] else "не находит пути"
			view._hud.add_log("%s %s: %s" % [view._who(pet), why, "ждёт хозяина" if data["target"] == 0 else "цель (%s) не достать, возвращается" % view._who(data["target"])])
			if actor == view._my_id():
				view.tell("%s %s" % [view._who(pet), why])
			if view.figures.has(pet) and view.figures[pet].kind != "hound":
				_speak(pet, 0.85)
			else:
				view._sfx.play("trail_whine")
		"pet_help":
			view._hud.add_log("%s мешает: %s. Следующий удар по нему точнее" % [view._who(pet), view._who(data["target"])])
			view._float_text(data["target"], "отвлечён", Spellwork.light("find_familiar"), Vector3.ZERO, 60)
			if view.figures.has(pet):
				view.figures[pet].cast()
			_speak(pet)
		"pet_eyes":
			view._hud.add_log("%s смотрит глазами: %s" % [view._who(actor), view._who(pet)])
			_speak(pet, 0.8)
		"pet_gift":
			_gift(actor, pet, data)
		"pet_gone":
			var gone := _name(data["kind"], data["look"])
			view._hud.add_log({"wound": "%s: тело рассыпается, дух можно позвать снова", "owner": "%s уходит вслед за хозяином", "pocket": "%s прячется за грань мира"}[data["why"]] % gone)
			_puff(data["at"], Table.KINDS[data["kind"]]["spell"], data["look"] if data["kind"] == "steed" else "")
			if data["why"] == "pocket":
				view._sfx.play("book_blink", 1.2)
				if view.figures.has(actor):
					view.figures[actor].cast("bid")
			else:
				_voice(data["kind"], data["look"], 0.8)
			if data["owner"] == view._my_id() and data["why"] == "wound":
				view.tell("%s потерян: позовите снова" % gone)
		"saddle":
			_saddle(actor, pet, data)
		"fortitude":
			view._hud.add_log("%s: Стойкость нежити · ТЕЛ %d %+d против СЛ %d · %s" % [view._who(actor), data["face"], data["bonus"], data["dc"], "остаётся на 1 HP" if data["saved"] else "падает"])
			if data["saved"]:
				view._float_text(actor, "не упал", Spellwork.light("animate_dead"))
				_speak(actor)
		_:
			return false
	return true


func _come(actor: int, data: Dictionary) -> void:
	for id: int in data["pets"]:
		_new[id] = [data["spell"], Time.get_ticks_msec()]
	if data["back"]:
		view._hud.add_log("%s зовёт из-за грани: %s" % [view._who(actor), _name("familiar", data["pick"])])
		if view.figures.has(actor):
			view.figures[actor].cast("bid")
		view._sfx.play("pet_summon", 1.25)
		_puff(data["at"], data["spell"])
		return
	var from: Vector3 = view.figures[actor].position + Vector3(0, 1.2, 0) if view.figures.has(actor) else data["at"]
	view._tome._cast(actor, data["spell"], {"from": from, "at": data["at"], "dir": Vector3.FORWARD, "targets": [], "rows": [], "circle": 0 if data["free"] else data["circle"], "pick": data["pick"]})


## Told something, or has chosen the next foe by itself.
func _obey(actor: int, pet: int, data: Dictionary) -> void:
	var kind: String = view.figures[pet].kind if view.figures.has(pet) else "hound"
	var alone: bool = data.get("alone", false)
	var bites: bool = data["order"] == "attack"
	var who: String = "Мертвецы ×%d" % data["count"] if data.get("count", 1) > 1 else view._who(pet)
	if not alone and view.figures.has(actor):
		view.figures[actor].cast("point" if bites or data["order"] == "go" else "whistle" if kind in ["hound", "steed"] else "bid")
	if bites:
		view._hud.add_log("%s: %s » %s" % [who, "следующий" if alone else {"hound": "берёт след", "familiar": "летит мешать" if Table.winged(kind, view.figures[pet].look if view.figures.has(pet) else "") else "бежит мешать"}.get(kind, "к бою"), view._who(data["target"])])
		if view.figures.has(pet):
			view.figures[pet].cast()
	elif alone:
		view._hud.add_log("%s: врагов рядом больше нет, назад" % who)
	else:
		view._hud.add_log("%s: %s" % [who, {"stay": "ждёт на месте", "heel": "к хозяину", "go": "отправлен на место"}[data["order"]]])
	if not alone and kind in ["hound", "steed"]:
		view._sfx.play("trail_whistle")
	if bites or kind not in ["hound", "steed"] and not alone:
		_speak(pet)


func _gift(actor: int, pet: int, data: Dictionary) -> void:
	var gift: String = Table.SPIRITS[data["look"]]["gift"]
	var bright: bool = Settings.read("flashes")
	if view.figures.has(pet):
		view.figures[pet].cast()
	match data["look"]:
		"celestial":
			view._hud.add_log("%s: «%s» · %s: +%d HP" % [view._who(pet), gift, view._who(data["target"]), data["healed"]])
			view._float_text(data["target"], "+%d" % data["healed"], Color(0.45, 1.0, 0.5))
			if view.figures.has(data["target"]):
				view.add_child(Spellwork.pillar(view.figures[data["target"]].position, "find_steed", 0.7, bright, "celestial"))
				view.add_child(Spellwork.rise(view.figures[data["target"]].position, "find_steed", 8, false, "celestial"))
			view._sfx.play("oath_lay", 1.1)
		"fey":
			view._hud.add_log("%s: «%s»" % [view._who(pet), gift])
			for at: Vector3 in [data["from"], data["at"]]:
				_puff(at, "find_steed", "fey")
				view.add_child(Spellwork.ring(at, "find_steed", 1.4, bright, "fey"))
			view._sfx.play("book_blink", 0.8)
		_:
			view._hud.add_log("%s: «%s» · %s: МУД %d %+d против СЛ %d · %s" % [view._who(pet), gift, view._who(data["target"]), data["face"], data["bonus"], data["dc"], "устоял" if data["saved"] else "в ужасе"])
			view._float_text(data["target"], "устоял" if data["saved"] else "в ужасе", Color(0.85, 0.85, 0.9) if data["saved"] else Color(1.0, 0.45, 0.25))
			if view.figures.has(pet):
				view.add_child(Spellwork.thread(view.figures[pet].position + Vector3(0, 1.7, 0), data["at"], "find_steed", "fiend"))
			view.add_child(Spellwork.splash(data["at"], "find_steed", 0.7, bright, "fiend"))
			view._sfx.play("surge_dread", 1.2)
	view._sfx.play("pet_neigh", 0.9 if data["look"] == "fiend" else 1.1)


func _saddle(actor: int, pet: int, data: Dictionary) -> void:
	var own: bool = actor == view._my_id()
	var roll := " · ЛОВ %d %+d против СЛ %d" % [data["face"], data["bonus"], data["dc"]] if data.has("face") else ""
	match str(data["what"]):
		"up":
			view._hud.add_log("%s в седле: %s" % [view._who(actor), view._who(pet)])
			view._sfx.play("pet_snort")
			if own:
				view.tell("%s — галоп, %s — спешиться" % [Settings.key_name("run"), Settings.key_name("use")])
		"down":
			view._hud.add_log("%s спешивается" % view._who(actor))
			view._sfx.play("pet_snort", 0.9)
		"held":
			view._hud.add_log("%s удерживается в седле%s" % [view._who(actor), roll])
			view._float_text(actor, "в седле", Color(0.85, 0.85, 0.9), Vector3.ZERO, 60)
		"thrown":
			view._hud.add_log("%s вылетает из седла%s" % [view._who(actor), roll])
			view._float_text(actor, "выбит из седла", Color(1.0, 0.6, 0.4))
			view._sfx.play("pet_neigh")
		"no":
			if own:
				view.tell(str(data["why"]))
				view._sfx.play("deny")


# --- every frame --------------------------------------------------------------------------------

func refresh() -> void:
	var tick: float = view._estimated_tick()
	for id: int in _new.keys():
		if view.figures.has(id):
			var figure: Node3D = view.figures[id]
			if figure.kind in ["zombie", "skeleton"]:
				figure.rise(RISING)
				_voice(figure.kind, "", 0.95)
			else:
				figure.arrive()
				_voice(figure.kind, figure.look)
			_new.erase(id)
		elif Time.get_ticks_msec() - int(_new[id][1]) > 2000:
			_new.erase(id)
	for id: int in view.figures:
		var figure: Node3D = view.figures[id]
		if figure.data.get("risen", false):
			figure.visible = false # it stands elsewhere now
		var steed: Node3D = view.figures.get(int(figure.data.get("mount", 0)))
		if figure.steed != steed:
			if is_instance_valid(figure.steed):
				figure.steed.predicted = false
			figure.steed = steed
		figure.saddle = Table.SADDLE if steed != null else 0.0
		if steed != null:
			steed.predicted = true # its rider moves it
			if "bowed" in steed._motion:
				steed._motion.bowed = figure.own and view._first
		if figure.kind == "familiar" and Table.winged(figure.kind, figure.look):
			_wing(figure, tick)
	_lay_bones()
	_look_through(tick)


func _wing(bird: Node3D, tick: float) -> void:
	var clock := Time.get_ticks_msec() * 0.001
	var owner: Node3D = view.figures.get(int(bird.data.get("owner", 0)))
	var prey: Node3D = view.figures.get(int(bird.data.get("quarry", 0)))
	bird.aloft = true
	if prey != null and not prey.data["dead"] and _flat(bird.position, prey.position) < 2.6 and (bird.data["order"] == "attack" or float(bird.data.get("helping", 0)) > tick):
		bird.perch = prey.position + Vector3(cos(clock * 3.0) * 0.75, 1.85 + 0.18 * sin(clock * 4.1), sin(clock * 3.0) * 0.75)
	elif bird.data["order"] == "heel" and owner != null and owner.data["hp"] > 0 and not owner.data["prone"] and _flat(bird.position, owner.position) < 2.4:
		var side: float = -signf(view._shoulder) if owner.own and view._shoulder != 0.0 else -1.0 # not between the camera and the aim
		var tall := Forms.height(owner.data)
		bird.perch = owner.position + Vector3(0.27 * side, tall * 0.8, 0.04).rotated(Vector3.UP, owner.rotation.y)
		bird.perch_yaw = owner.rotation.y
		bird.aloft = bird.away_from_perch() > 0.3
	elif bird.data["order"] == "stay" and not bird.data["moving"]:
		bird.perch = bird.position + Vector3(cos(clock * 1.3) * 0.9, 1.6 + 0.12 * sin(clock * 0.9), sin(clock * 1.3) * 0.9)
	else:
		bird.perch = bird.position + Vector3(0, 1.45 + 0.08 * sin(clock * 2.0), 0)


## What the sea has given back lies in the yard until somebody calls it up.
func _lay_bones() -> void:
	var taken: Array = view.client.snap.get("bones", [])
	if _bones.is_empty():
		for i in Table.BONES.size():
			var heap := Node3D.new()
			var joints: Dictionary = Look.make("skeleton", "")
			if not joints.is_empty():
				var root: Node3D = joints["root"]
				for turn: Array in [["LeftArm", Vector3(0.2, 0, -1.1)], ["RightArm", Vector3(-0.1, 0, 0.7)], ["LeftForearm", Vector3(0.7, 0, 0)], ["LeftLeg", Vector3(0.3, 0, -0.25)], ["RightLeg", Vector3(-0.05, 0, 0.3)], ["RightShin", Vector3(-0.6, 0, 0)], ["Head", Vector3(0, 0.7, 0.2)]]:
					if joints.has(turn[0]):
						joints[turn[0]].rotation = turn[1]
				root.rotation = Vector3(PI / 2, 0, 0)
				root.position = Vector3(0, 0.13, 0)
				heap.add_child(root)
			heap.position = Table.BONES[i]
			heap.rotation.y = 0.9 + i * 2.1
			view.add_child(heap)
			_bones.append(heap)
	for i in _bones.size():
		_bones[i].visible = i not in taken


## A second small picture: the familiar looks where the player looks.
func _look_through(tick: float) -> void:
	var state: Dictionary = view.hero()
	var pets := mine("find_familiar") if not state.is_empty() and state.get("eyes", 0) > tick else []
	if pets.is_empty():
		if _box != null and _box.visible:
			_box.visible = false
			_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if _box == null:
		_make_box()
	var pet: Node3D = pets[0]
	_box.visible = true
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var facts: Dictionary = Table.body("familiar", pet.look)
	(_box.get_meta("title") as Label).text = "Глазами: %s · %d с" % [str(pet.data["name"]).to_lower(), ceili((state["eyes"] - tick) / C.TPS)]
	var eye: Vector3 = pet.eyes_at(float(facts["eyes"]))
	var way := Vector3(-sin(view._yaw) * cos(view._pitch), sin(view._pitch), -cos(view._yaw) * cos(view._pitch))
	_eye.global_position = eye + way * 0.35
	_eye.global_rotation = Vector3(view._pitch, view._yaw, 0)


func _make_box() -> void:
	_box = PanelContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.03, 0.06, 0.09, 0.9)
	frame.border_color = Color(Spellwork.tone("find_familiar"), 0.8)
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(6)
	frame.set_content_margin_all(5)
	_box.add_theme_stylebox_override("panel", frame)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(column)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Spellwork.light("find_familiar"))
	column.add_child(title)
	_screen = SubViewport.new()
	_screen.size = PICTURE
	_screen.world_3d = view.get_world_3d()
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_eye = Camera3D.new()
	_eye.fov = 82.0
	_eye.near = 0.03
	_screen.add_child(_eye)
	view._hud.add_child(_screen)
	_eye.current = true
	var picture := TextureRect.new()
	picture.texture = _screen.get_texture()
	picture.custom_minimum_size = PICTURE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(picture)
	_box.set_meta("title", title)
	view._hud.add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
