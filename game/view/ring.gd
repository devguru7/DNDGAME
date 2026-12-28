extends Control
## The ring of everything the hero can do, in the new way of fighting: the key of the sheet held down. Time goes on and the hero may walk;
## the mouse only chooses, and where he looks stays as it was. Letting the key go does what is chosen, by the same function as the key of
## that action; nothing chosen, nothing done. To the right what the class can, to the left what anybody can.

const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Kin := preload("res://core/kin.gd")
const Settings := preload("res://view/settings.gd")
const GrimoireView := preload("res://view/grimoire_view.gd")

const DEAD := 26.0 # pixels the mouse goes before anything is chosen
const FAR := 170.0
const LINE := 27.0
const CELL := Vector2(236, 24)
const INNER := 78.0 # from the middle to the nearest cell of a side
const BULGE := 46.0 # how much farther out the cells at the height of the middle are
const LETTERS := 14
const DARK := Color(0.03, 0.06, 0.09, 0.86)
const LIT := Color(0.42, 0.33, 0.12, 0.95)
const TEXT := Color(0.92, 0.94, 0.96)
const KEYS := Color(1.0, 0.82, 0.3)

var view: Node
var rows: Array = [] # {"name", "key", "about", "run": Callable, "right": of the class, "what": an id of the abilities or the book, a word of its own for the rest; and "n", "alt" of an ability}
var picked := -1
var _way := Vector2.ZERO


func _init(game_view: Node) -> void:
	view = game_view
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	z_index = 5


func open() -> void:
	if visible:
		return
	rows = entries()
	picked = -1
	_way = Vector2.ZERO
	visible = true
	size = get_viewport_rect().size
	if view.pointer != null:
		view.pointer.frozen = true
	queue_redraw()


## Shut. act: what is chosen is done.
func close(act := false) -> void:
	if not visible:
		return
	visible = false
	if view.pointer != null:
		view.pointer.frozen = false
		get_viewport().warp_mouse(view.pointer.at)
	if act and picked != -1:
		(rows[picked]["run"] as Callable).call()
		view._controls.by_click = view._controls.held != 0 # its key is not down: the place is agreed to with the left button


## The mouse is the ring's while it is open. Whether it has taken this.
func take(event: InputEvent) -> bool:
	if not visible or not event is InputEventMouse:
		return false
	if event is InputEventMouseMotion:
		_way = (_way + event.relative).limit_length(FAR)
		choose()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		close(event.button_index == MOUSE_BUTTON_LEFT)
	return true


func _process(_delta: float) -> void:
	if visible and (view._my_state().is_empty() or view._my_state()["hp"] <= 0 or view._hud.menu_open() or view._hud.asking() or view.client.snap.get("phase", "") != "running"):
		close()


## The cell nearest to the way the mouse has gone.
func choose() -> void:
	var was := picked
	picked = -1
	if _way.length() >= DEAD:
		var best := INF
		for i in rows.size():
			var at := _cell(i).get_center() - size / 2
			at.x = signf(at.x) * (INNER + BULGE) # by the side and the height
			var off := absf(angle_difference(at.angle(), _way.angle()))
			if off < best:
				best = off
				picked = i
	if picked != was:
		view._sfx.play("ping")
	queue_redraw()


## What the hero can do now that has a key: nothing the server would refuse to such a hero always.
func entries() -> Array:
	var state: Dictionary = view._my_state()
	var out: Array = []
	var own := func(name: String, key: String, about: String, run: Callable, what: String, n := 0, alt := false) -> void: out.append({"name": name, "key": key, "about": about, "run": run, "right": true, "what": what, "n": n, "alt": alt})
	var common := func(name: String, action: String, about: String, run: Callable) -> void: out.append({"name": name, "key": Settings.key_name(action), "about": about, "run": run, "right": false, "what": action, "n": 0, "alt": false})
	var controls: RefCounted = view._controls
	var kind: String = state["kind"]
	if view._living.reads():
		for n in range(1, 5):
			own.call("Закладка %d" % n, Settings.key_name("skill%d" % n), "Открыть книгу на этом листе", controls.ability.bind(n, false), "leaf", n)
	else:
		for n in range(1, 5):
			for alt: bool in [false, true]:
				var id := Abilities.by_key(kind, n, alt)
				var key: String = ("Shift+" if alt else "") + Settings.key_name("skill%d" % n)
				if alt and Abilities.by_key(kind, n) in view.at_hand.SHOVES:
					own.call("Сбить с ног", key, "Врага вплотную, раз за действие", controls.ability.bind(n, true), Abilities.by_key(kind, n), n, true)
				elif id != "" and (state["form"] == "" or id == "wild_shape" or view._placed_ability(kind, n, alt)):
					own.call(Abilities.ALL[id]["name"], key, Abilities.about(id), controls.ability.bind(n, alt), id, n, alt)
	if kind == "fighter":
		own.call("Взять щит" if state["grip"] == "two" else "Меч двумя руками", Settings.key_name("grip"), "Стоит действия; со щитом нет свободной руки", controls.grip, "grip")
	if not view._living.reads() and state["form"] == "" and view._tome.reads(state):
		var laid: Array = view._tome.keys(state)
		for i in laid.size():
			if laid[i] != "":
				own.call(Grimoire.ALL[laid[i]]["name"], Settings.key_name("book%d" % (i + 1)), "Заклинание книги", controls.from_book.bind(GrimoireView.FIRST + i, false), laid[i])
	common.call("Рывок", "dash", "На бегу: держите ещё и направление. Стоит действия", controls.dash)
	common.call("Отход", "withdraw", "Уйти без удара вслед. Стоит действия", controls.withdraw)
	common.call("Уклонение", "elude", "По вам бьют с помехой, пока не бьёте сами. Стоит действия", controls.elude)
	common.call("Помощь", "use", "Врагу или другу под курсором, вплотную: удар товарища с преимуществом. Стоит действия", _help)
	common.call("Зелье лечения", "potion", "Себе или соседу", controls.potion)
	if state["form"] == "":
		if view._blood.gift(state) != "":
			common.call(Kin.GIFTS[view._blood.gift(state)]["name"], "gift", "Дар вида", controls._act.bind("gift", false))
		if not view._gear.at_hand().is_empty():
			common.call("Предмет под рукой", "item", view._gear._named(view._gear.at_hand()), controls._act.bind("item", false))
	if state.get("conc", "") != "":
		common.call("Отпустить заклинание", "drop", "Сосредоточение кончится", controls.let_spell_go)
	common.call("Брать живым: %s" % ("да" if state["mercy"] else "нет"), "mercy", "Последний удар не убивает", controls.mercy)
	common.call("Своё действие", "propose", "Сказать мастеру, что вы делаете", controls.propose)
	common.call("Сумка", "bag", "Вещи и снаряжение", controls.bag)
	return out


func _help() -> void:
	var id: int = view.at_hand.whom()
	if id == 0:
		view.tell("Помочь можно у врага или друга вплотную: наведите на него")
	else:
		view.client.send_command("help", {"target": id})


# --- the picture --------------------------------------------------------------------------------

## Where a row is: each side from the top down, bent as a ring.
func _cell(i: int) -> Rect2:
	var side: Array = range(rows.size()).filter(func(j: int) -> bool: return rows[j]["right"] == rows[i]["right"])
	var tall := side.size() * LINE
	var y := side.find(i) * LINE - tall / 2 + (LINE - CELL.y) / 2
	var bend := cos((y + CELL.y / 2) / maxf(tall, 1.0) * PI) * BULGE
	var middle := size / 2
	return Rect2(middle + Vector2(INNER + bend if rows[i]["right"] else -INNER - bend - CELL.x, y), CELL)


func _draw() -> void:
	var font := get_theme_default_font()
	for i in rows.size():
		var cell := _cell(i)
		draw_rect(cell, LIT if i == picked else DARK)
		if i == picked:
			draw_rect(cell, KEYS, false, 1.0)
		var key: String = rows[i]["key"]
		var wide := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS).x
		var line := cell.position.y + 17
		draw_string(font, Vector2(cell.position.x + 8, line), rows[i]["name"], HORIZONTAL_ALIGNMENT_LEFT, CELL.x - wide - 24, LETTERS, TEXT)
		draw_string(font, Vector2(cell.end.x - wide - 8, line), key, HORIZONTAL_ALIGNMENT_LEFT, -1, LETTERS, KEYS)
	var middle := size / 2
	draw_circle(middle + _way * 0.35, 4.0, KEYS)
	var said: String = "Отпустите — ничего" if picked == -1 else str(rows[picked]["about"])
	var room := minf(520.0, size.x - 40)
	var tall := font.get_multiline_string_size(said, HORIZONTAL_ALIGNMENT_CENTER, room, LETTERS).y
	var under := middle.y + maxf(_height(true), _height(false)) / 2 + 12
	draw_rect(Rect2(middle.x - room / 2 - 8, under, room + 16, tall + 10), DARK)
	draw_multiline_string(font, Vector2(middle.x - room / 2, under + 5 + font.get_ascent(LETTERS)), said, HORIZONTAL_ALIGNMENT_CENTER, room, LETTERS, -1, TEXT)


func _height(right: bool) -> float:
	return LINE * rows.filter(func(row: Dictionary) -> bool: return row["right"] == right).size()
