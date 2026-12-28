extends RefCounted
## The new way of fighting: what the key of deeds and the wheel would do with whoever is under the pointer at arm's length. It is
## written over him before anything is pressed. The former deeds of the key come first: lifting, taking, opening, the saddle.
## A foe: a fighter with a free hand seizes him, the rest get in his way for a friend; with Shift it is always help. The wheel from
## oneself pushes, to oneself throws down, for the classes that have a shove on a key: it is the same command.

const C := preload("res://core/config.gd")
const Abilities := preload("res://core/abilities.gd")
const Pets := preload("res://core/pets.gd")
const Reach := preload("res://core/reach.gd")
const Turns := preload("res://core/turns.gd")
const Hand := preload("res://core/hand.gd")
const Settings := preload("res://view/settings.gd")

const SHOVES := ["shove", "heave"]
const NOTCH := 450 # ms: a turn of the wheel is many notches and one shove

var view: Node
var _turned := -NOTCH


func _init(game_view: Node) -> void:
	view = game_view


## The number of the foe or the friend under the pointer the hands reach, 0 for nobody.
func whom() -> int:
	var me: Dictionary = view._my_state()
	if view.master or me.is_empty() or me["hp"] <= 0 or not view._aiming.new_way() or view.client.snap.get("phase", "") != "running":
		return 0
	for word: String in ["target", "ally"]:
		var id := int(view._aim.get(word, 0))
		if id == 0 or not view.figures.has(id):
			continue
		var body: Dictionary = view.figures[id].data
		if word == "ally" and Pets.is_pet(body["kind"]) or body.get("dead", false) or body["hp"] <= 0:
			return 0
		return id if Reach.near(me["pos"], body["pos"], C.MONSTERS[body["kind"]]["radius"] if C.MONSTERS.has(body["kind"]) else 0.0) else 0
	return 0


## What E does with this one: "help", "seize", "let_go", or "" when there is nothing.
func deed(id: int, other := false) -> String:
	if id == 0:
		return ""
	var me: Dictionary = view._my_state()
	var foe := C.MONSTERS.has(view.figures[id].kind)
	if foe and not other and Abilities.of(me["kind"]).has("grapple"):
		if me["grappling"] == id:
			return "let_go"
		if me["grappling"] == 0 and me["grip"] == "two" and view.figures[id].data.get("grappled", 0) == 0:
			return "seize"
	return "help" if not foe or view.figures.values().any(func(one: Node) -> bool: return not C.MONSTERS.has(one.kind) and not Pets.is_pet(one.kind) and one.data["id"] != view._my_id() and one.data["hp"] > 0) else ""


## The key of deeds is down and has no former deed. Whether it was for whoever is under the pointer.
func takes(other: bool) -> bool:
	var id := whom()
	var what := deed(id, other)
	if what == "" or view.former_deed():
		return false
	if what == "help":
		view.client.send_command("help", {"target": id})
	else:
		view._controls.use(Abilities.ALL["grapple"]["key"], false, view._aim)
	return true


## Whether the wheel is for the foe at hand and not for the camera.
func shoves() -> bool:
	var id := whom()
	return id != 0 and C.MONSTERS.has(view.figures[id].kind) and Abilities.by_key(view._my_state()["kind"], 1) in SHOVES and view._my_state()["form"] == ""


## A notch of the wheel. down: to oneself. True: the camera stays.
func notch(down: bool) -> bool:
	if not shoves():
		return false
	if Time.get_ticks_msec() - _turned >= NOTCH:
		_turned = Time.get_ticks_msec()
		view._controls.use(1, down, view._aim)
	return true


## The words over whoever is under the pointer.
func words() -> PackedStringArray:
	var out := PackedStringArray()
	var id := whom()
	if id == 0:
		return out
	var me: Dictionary = view._my_state()
	var foe := C.MONSTERS.has(view.figures[id].kind)
	var tick: float = view._estimated_tick()
	var key := Settings.key_name("use")
	if not view.former_deed():
		match deed(id):
			"let_go":
				out.append(key + " — отпустить")
			"seize":
				out.append(key + " — схватить" + _wait(Turns.left(me, Turns.BLOW, tick)) + "   Shift+%s — отвлечь" % key)
			"help":
				var been: bool = view.figures[id].data.get("aided", 0) > tick
				out.append(("уже отвлечён" if foe else "уже помогли") if been else "%s — %s: %s удар с преимуществом%s" % [key, "отвлечь" if foe else "помочь", "друга" if foe else "его", _wait(Turns.left(me, Turns.ACTION, tick))])
	if shoves():
		var spent := Turns.shoved(me, tick)
		out.append("Колесо: от себя — толкнуть, к себе — сбить" + _wait(Turns.left(me, Turns.BLOW, tick)) if spent == "" else spent)
	return out


func _wait(ticks: float) -> String:
	return "" if ticks <= 0.0 else " (через %s)" % Hand.seconds(ticks)
