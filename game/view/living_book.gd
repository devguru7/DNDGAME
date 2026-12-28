extends Node
## The living book in the player's hands (docs/2d/BOOK.md): opened on a leaf, a card is chosen, its runes are laid or its name is said, and the spell
## goes where he presses. Nothing is spent before that press. What lies in the book the server tells (snapshot "book"), the runes and marks are
## core/games/book.gd's, the window is view/games/book_panel.gd. Only the wizard in the flat picture has it; elsewhere the keys do as ever.

const C := preload("res://core/config.gd")
const Table := preload("res://core/games/book.gd")
const Turns := preload("res://core/turns.gd")
const Abilities := preload("res://core/abilities.gd")
const BookPanel := preload("res://view/games/book_panel.gd")
const LeavesPanel := preload("res://view/games/leaves_panel.gd")
const Page := preload("res://view/spell_page.gd")
const Host := preload("res://view/games/host.gd")
const Gestures := preload("res://core/games/gestures.gd")
const Settings := preload("res://view/settings.gd")

const TURNS := 250 # ms a leaf takes to turn
const READS := 3000 # ms a ritual is read from the leaf, the button held down
const SLOWER := 0.5 # of the walk, while the eyes are in the book
const MARKS := [0, 1, 2, 3] # the leaves of the four keys, till the player has chosen others
const SHUT := "Не подготовлено"

var view: Node
var panel := BookPanel.new()
var halt := LeavesPanel.new() # what is prepared and how the leaves lie
var stage := "" # "", "leaf": the leaf is read, "runes": a card is chosen, "aim": it is ready to go
var leaf := 0
var chosen := "" # the spell
var higher := false # by the highest slot there is
var laid: Array = [] # the runes, as the server reads them
var grade := "" # what they were worth, "" by the dice
var _swapped := "" # what goes out when one is changed for another
var ritual := "" # what is being read with the button down
signal thrown

var sends: Dictionary = {} # the field "game" of the command that is being sent
var clock := Callable() # a test holds the time itself
var _by_key := false # the key of magic holds it open
var _turned := -TURNS
var _since := 0
var _epoch := -1


func setup(game_view: Node) -> void:
	view = game_view
	panel.book = self
	view._hud.add_child(panel)
	halt.book = self
	view._hud.add_child(halt)
	halt.z_index = 2 # over the words of the mission and of the keys
	panel.z_index = 1
	halt.studies.connect(_studies)
	halt.lays.connect(func(laid: Array) -> void: view.client.send_command("leaves", {"list": laid}))
	halt.varies.connect(_varies)


func _msec() -> int:
	return clock.call() if clock.is_valid() else Time.get_ticks_msec()


# --- what the server has told ----------------------------------------------------

func facts() -> Dictionary:
	return view.client.snap.get("book", {})


## Whether this hero has a living book.
func reads() -> bool:
	return view.world2d != null and facts().has("leaves") and view.hero().get("kind", "") == Table.CLASS


func leaves() -> Array:
	return facts()["leaves"]


func here() -> Array:
	return leaves()[leaf] if leaf < leaves().size() else []


func title(which: int) -> String:
	return Table.title(leaves() if facts()["laid"] else [], which)


func prepared(id: String) -> bool:
	return Table.prepared(id, facts()["studied"], facts()["shut"])


## A ritual needs neither preparing nor a slot, but only while it is calm.
func quietly(id: String) -> bool:
	return Table.ritual(id) and facts()["calm"]


func pays(id: String) -> bool:
	return Page.can_pay(id, view.hero())


## The circle its slot will be of, 0 for none.
func circle(id: String) -> int:
	var least: int = Table.entry(id)["circle"]
	var found := 0
	if least > 0:
		for one in range(least, view.hero()["slots"].size() + 1):
			if view.hero()["slots"][one - 1] > 0 and (found == 0 or higher and id == chosen):
				found = one
	return found


## Which leaf each of the four keys opens.
func marks() -> Array:
	var kept: Variant = Settings.pages.get(Table.CLASS, {}).get("marks", MARKS)
	return kept if kept is Array and kept.size() == 4 and kept.all(func(one: Variant) -> bool: return one is int and one >= 0) else MARKS


## "ice" and the others hold a concentration of their own names.
func breaks(id: String) -> bool:
	var held: String = view.hero().get("conc", "")
	return held != "" and Table.entry(id).get("keep", Table.entry(id).has("keeps"))


# --- opening and closing -----------------------------------------------------------

func shown() -> bool:
	return stage != ""


## The eyes are in the book.
func reading() -> bool:
	return stage in ["leaf", "runes"]


## by_key: it shuts when the key of magic is let go.
func open(which: int, by_key := false) -> void:
	if not reads() or not view.may_cast() or halt.visible:
		return
	_forget()
	_by_key = by_key
	_epoch = view.client.snap["epoch"]
	stage = "leaf"
	leaf = clampi(which, 0, leaves().size() - 1)
	_turned = _msec() - TURNS # it opens where the finger was
	view._sfx.play("book_page")


## One of the four keys: its leaf, and the same key once more shuts it.
func bookmark(number: int) -> void:
	open(marks()[number - 1])


func close() -> void:
	_forget()
	stage = ""


func _forget() -> void:
	chosen = ""
	higher = false
	laid = []
	grade = ""
	ritual = ""


func let_go() -> void:
	if _by_key and reading():
		close()


func turn(which: int) -> void:
	if which < 0 or which >= leaves().size() or which == leaf and stage == "leaf":
		return
	_forget()
	stage = "leaf"
	leaf = which
	_turned = _msec()
	view._sfx.play("book_page")
	view._spoken.turned()


func turning() -> float:
	return clampf(1.0 - float(_msec() - _turned) / TURNS, 0.0, 1.0)


## The leaf of this spell and the spell itself, from a key of its own.
func straight(id: String) -> void:
	var there := Table.leaf_of(leaves(), id)
	if there == -1:
		view.tell("Этого заклинания нет на листах")
		return
	if stage == "aim" and chosen == id:
		return
	open(there)
	choose(id)


# --- the halt ---------------------------------------------------------------------------

func rests(on: bool) -> void:
	if halt.visible == on:
		return
	close()
	halt.visible = on
	halt.over = ""
	halt.dragged = ""
	view._hud.make_room(on)
	if on:
		halt.follow()
		view._capture(false)
		view._tome.opened.emit()
	elif view._controls_body() and not view._hud.menu_open():
		view._capture(true)


## Prepared, or put away; between two short rests one may be changed for another, and then it goes out first and comes in with the next click.
func _studies(id: String) -> void:
	if Table.FREE.has(id):
		view.tell("Ледяная полоса наготове всегда")
		return
	var list: Array = facts()["studied"].duplicate()
	var shut: Array = facts()["shut"].duplicate()
	if Table.OWN.has(id):
		if id in shut:
			shut.erase(id)
		else:
			shut.append(id)
	elif id in list:
		list.erase(id)
	else:
		list.append(id)
	if facts()["sealed"] and facts()["recall"]: # the change is sent whole
		if prepared(id):
			_swapped = id if _swapped != id else ""
			view.tell("Вместо «%s» выберите другое" % Table.entry(id)["name"] if _swapped != "" else "Замена отменена")
			return
		if _swapped != "":
			list.erase(_swapped)
			if Table.OWN.has(_swapped):
				shut.append(_swapped)
			_swapped = ""
	var taken := Table.taken(list, shut)
	if not prepared(id) and (taken[0] > Table.ROOM[0] or taken[1] > Table.ROOM[1]):
		view.tell("Мест больше нет: сначала уберите другое")
		view._sfx.play("deny")
		return
	view.client.send_command("study", {"list": list, "shut": shut})
	view._sfx.play("book_page")


func _varies(id: String) -> void:
	var names: Array = Table.Grimoire.picks(id).map(func(entry: Array) -> String: return entry[0])
	var now: String = view._tome.pick(view.hero(), id)
	view._tome._order("pick", id, names[(names.find(now) + 1) % names.size()])


# --- choosing -------------------------------------------------------------------------

## Why this card cannot be chosen now, or "".
func refusal(id: String) -> String:
	if not prepared(id) and not quietly(id):
		return SHUT
	if not pays(id) and not quietly(id):
		return "Нет ячеек %s круга и выше" % ["I", "II", "III"][int(Table.entry(id)["circle"]) - 1]
	return ""


func choose(id: String) -> void:
	if turning() > 0.0 or id not in here():
		return
	var why := refusal(id)
	if why == "" and not prepared(id): # it is read aloud, the button held down
		ritual = id
		_since = _msec()
		return
	if why != "":
		view.tell(why)
		view._sfx.play("deny")
		return
	_forget()
	chosen = id
	if facts()["hands"] and not by_gesture(id):
		stage = "runes"
		_since = _msec()
	else:
		_aims({"leaf": leaf})


## A digit from 1 to 4 while a card is chosen.
func rune(digit: int) -> void:
	var at := maxi(0, _msec() - _since - Host.late())
	laid.append([digit, 0, maxi(at, int(laid[-1][2]) if not laid.is_empty() else 0)])
	view._sfx.play("ping", 0.8 + 0.1 * digit)
	if laid.size() == Table.RUNES:
		var times: Array = facts()["times"]
		var clean: bool = range(Table.RUNES).all(func(i: int) -> bool: return laid[i][0] == Table.runes(chosen)[i])
		grade = "poor" if not clean or laid[-1][2] > times[1] else "perfect" if laid[-1][2] <= times[0] else "clean"
		_aims({"leaf": leaf, "runes": laid.duplicate(true)})


## It was said aloud. said: "formula" or "name". False: it does not lie here.
func hears(id: String, said: String) -> bool:
	if not reads() or not Table.has(id) or id in Table.UNLEAVED:
		return false
	var why := "" if id in here() else "«%s» не на этом листе" % Table.entry(id)["name"]
	if why == "":
		why = refusal(id)
	if why != "":
		view.tell(why)
		view._sfx.play("deny")
		return true
	_forget()
	_epoch = view.client.snap["epoch"]
	chosen = id
	grade = Table.SAID.get(said, "clean") if facts()["hands"] else ""
	_aims({"leaf": leaf, "said": said} if facts()["hands"] else {"leaf": leaf})
	return true


var _game: Dictionary = {} # what the command will say of it


func _aims(game: Dictionary) -> void:
	_game = game
	stage = "aim"
	if Table.Grimoire.ALL.get(chosen, {}).get("shape", "") == "self": # there is nothing to point at
		cast()


# --- the throw --------------------------------------------------------------------------

## The left button: it goes where the pointer is. What cannot be is said, and it stays in the hand.
func cast() -> void:
	var state: Dictionary = view.hero()
	var why := ""
	var bonus: bool = Table.entry(chosen).get("time", "bonus" if chosen == Abilities.quick(Table.CLASS) else "main") == "bonus"
	var wait: float = Turns.left(state, Turns.BONUS if bonus else Turns.MAGIC, view._estimated_tick()) / C.TPS
	if wait > 0.05:
		why = "Ещё %.1f с" % wait
	elif chosen == "magic_missile" and view._aiming.meant(chosen, view._aim) == 0:
		why = "Наведите на врага"
	elif not view._shown.is_empty():
		why = str(view._shown.get("reason", ""))
	if why != "":
		view.tell(why)
		view._sfx.play("deny")
		return
	if view._controls._lets_go_of(number(chosen), higher):
		return
	if grade == "" and not _game.has("inputs") and by_gesture(chosen):
		_gesture()
		return
	sends = {"game": _game}
	view.perform(chosen, higher, view._aim, view._yaw)
	sends = {}
	close()
	thrown.emit()


## Whether the hands cast it by its own gesture (core/games/gestures.gd) and not by the runes.
func by_gesture(id: String) -> bool:
	return facts()["hands"] and not view._games.offer(Gestures.SLOT + id).is_empty()


## The button is down: the gesture begins, and the spell goes when it is done. Called off, it is still in the hand.
func _gesture() -> void:
	var id := chosen
	var foe := func() -> int:
		_looks()
		return view._aiming.meant(id, view._aim)
	var place := func() -> Dictionary:
		_looks()
		return view._place(number(id), higher, view._aim, view._yaw)
	var goes := func(game: Dictionary) -> void:
		var why: String = place.call()["reason"] if Table.entry(id)["aim"] == "place" else ""
		if why != "":
			view.tell(why)
			view._sfx.play("deny")
			return
		_game = {"leaf": leaf}.merged(game)
		cast()
	view._games.begin(Gestures.SLOT + id, view._place_of_game(view.figures[view._my_id()]), goes, func() -> bool: return stage == "aim" and chosen == id, 0, {"circle": circle(id)}, {
		"foe": foe, "over": func() -> Vector2: return view.pointer.at if view.pointer != null else Vector2.INF,
		"spot": func() -> Array:
			var at: Vector3 = place.call()["aim"]
			return [at.x, at.z]})


## At what is under the pointer now, not a frame ago.
func _looks() -> void:
	if view.pointer != null:
		view.pointer.handed() # the press has come here before the panels have let it through
		view.pointer.look()
		view._aim = view._aiming.look()


## The number of controls.gd it goes by.
func number(id: String) -> int:
	return Table.number(id) if Table.number(id) > 0 else view._tome.number_of(id)


# --- the hands ----------------------------------------------------------------------------

## The event is the book's before it is anybody else's.
func take(event: InputEvent) -> bool:
	if halt.visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		rests(false)
		return true
	if not shown() or view._typing() or view._hud.asking() or view._hud.menu_open():
		return false
	if event is InputEventKey:
		return event.pressed and not event.echo and _key(event)
	return event is InputEventMouseButton and _click(event)


func _key(event: InputEventKey) -> bool:
	var digit := event.physical_keycode - KEY_0
	if event.physical_keycode == KEY_ESCAPE:
		close()
		return true
	if digit < 1 or digit > 9:
		return false
	if view._spoken.stage == "choose" and view._spoken.pick(digit):
		return true
	if stage == "runes":
		if digit <= 4:
			rune(digit)
		return true
	if stage == "aim":
		return false
	if event.shift_pressed and digit <= 4:
		var own := marks().duplicate()
		own[digit - 1] = leaf
		view._tome._remember(Table.CLASS, "marks", own)
		view._hud.toast("Клавиша %d открывает этот лист" % digit)
	elif digit == leaf + 1 and not _by_key and stage == "leaf":
		close()
	else:
		turn(digit - 1)
	return true


func _click(event: InputEventMouseButton) -> bool:
	if stage == "aim":
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_looks()
			cast()
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			close()
		return event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if not event.pressed:
		if ritual != "" and event.button_index == MOUSE_BUTTON_LEFT:
			ritual = ""
			return true
		return false
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if turning() == 0.0:
			turn(leaf + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		return true
	if not panel.get_global_rect().has_point(event.position):
		return false
	var tab: int = panel.tab_at(event.position - panel.position)
	var card: String = panel.card_at(event.position - panel.position)
	if event.button_index == MOUSE_BUTTON_LEFT and tab != -1:
		turn(tab)
	elif event.button_index == MOUSE_BUTTON_LEFT and card != "":
		choose(card)
	elif event.button_index == MOUSE_BUTTON_RIGHT and card != "" and card == chosen:
		higher = not higher
	elif event.button_index == MOUSE_BUTTON_RIGHT and card != "" and stage == "leaf" and refusal(card) == "":
		choose(card)
		higher = true
	return true


func _process(_delta: float) -> void:
	if shown() and (not reads() or not view.may_cast() or view.client.snap.get("paused", false) or view.client.snap["epoch"] != _epoch or leaf >= leaves().size() or chosen != "" and chosen not in here()):
		close()
	if ritual != "" and _msec() - _since >= READS:
		var id := ritual
		_forget()
		chosen = id
		_aims({"leaf": leaf})
	if halt.visible:
		if reads() and view.hero()["hp"] > 0:
			halt.follow()
		else:
			rests(false)
	panel.visible = shown() and not (stage == "aim" and view._games.busy()) # the gesture has the place to itself
	if panel.visible:
		panel.follow()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and shown(): # nobody reads what he does not see
		close()
