extends RefCounted
## The busiest screen a hero can have: everything the interface may say, said at once.
## Used by the check of the window and by the frames for people (photo.gd, frames=busy).

const C := preload("res://core/config.gd")
const LONG := "Мирон, держись левее колонны: оттуда смотритель тебя не видит, а я пока сниму скобу с зеркала и позову остальных к лестнице."


## The window stops following the server until view.set_process(true).
static func fill(view: Node) -> void:
	view.set_process(false)
	var snap: Dictionary = view.client.snap.duplicate(true)
	var tick: float = snap["tick"]
	var late := int(tick) + 176
	var state: Dictionary = view._my_state()
	state.merge({"temp_hp": 8, "ailments": [["poisoned", late, 0, ""], ["frightened", late, 100, ""]], "haste": late, "heels": late, "stride": late, "shield": late, "blessed": true,
		"dash": late, "bardic": late, "inspiration": true, "aura": 3, "conc": "bless" if state["conc"] == "" else state["conc"], "attack_ready": late, "bonus_ready": late, "dodge_ready": late}, true)
	var mine: Array = snap["roster"].filter(func(person: Dictionary) -> bool: return person["seat"] == view.client.seat)
	snap["roster"] = [{"seat": 0, "ping": 120, "connected": true, "expired": false, "left": 0, "ready": true}] + mine + mine + mine + mine + mine
	snap["mission"] = (snap["mission"] as Dictionary).merged({"scene": "mission", "stage": "finale", "time_left": C.FINALE_TICKS, "hazards": [{"kind": "wave"}]}, true)
	snap["mine"] = {"state": "open", "text": LONG}
	view._controls.held = 1
	view._shown = {"reason": "", "note": "Заденет: Страж цепи, Дозорный с фонарём, Ася (СВОЙ), Лев (СВОЙ), Нина (СВОЙ) · погаснет: Огненная стена, Лунный луч"}
	view._update_hud(snap, tick)
	var hud: Node = view._hud
	for i in 5:
		hud.add_log("Мирон » Страж цепи · Булава · 18 + 7 = 25 против КД 15 · попадание · 1d8 выпало 7 + 4 = 11 · благословение +%d" % (i + 1))
	for who: String in ["Ася", "Лев", "Нина"]:
		hud.add_chat(who, LONG)
	hud.subtitle("Механик", LONG)
	hud.toast("Нет ячейки нужного круга: короткий отдых её не вернёт, нужен долгий")


static func leave(view: Node) -> void:
	view._controls.held = 0
	view._shown = {}
	view._hud._chat_lines.clear()
	view._hud._subtitle_left = 0.0
	view._hud._toast_left = 0.0
	view.set_process(true)


## Every line of the interface that says something now: name -> where it is on the screen.
static func lines(hud: Node) -> Dictionary:
	var out := {}
	for name: String in ["_group", "_top", "_objective", "_countdown", "_alarm", "_toast", "_prompt", "_subtitle", "_status", "_self", "_health", "_abilities", "_chat", "_log"]:
		var node: Control = hud.get(name)
		if node.is_visible_in_tree() and (not node is Label or (node as Label).text != ""):
			out[name.trim_prefix("_")] = node.get_global_rect()
	return out
