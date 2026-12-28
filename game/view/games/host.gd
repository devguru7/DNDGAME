extends Control
## Opens the small games on the screen and keeps the command back until one is played: the card is what the server has dealt (snapshot
## "next"), the press that opened it is what the blow is aimed with. Without a card, by the dice and in the old way nothing opens, and
## the command goes at once. A check or a saving throw is asked by the server (snapshot "trial"), and opens by itself. The world does not stop. When which opens is docs/2d/GAMES.md.

const Deck := preload("res://core/games/deck.gd")
const Ease := preload("res://core/games/ease.gd")
const Gestures := preload("res://core/games/gestures.gd")
const Hand := preload("res://core/hand.gd")
const Settings := preload("res://view/settings.gd")

const PANEL := "res://view/games/%s_panel.gd"
const HINTS := {"ring": "ЛКМ в зоне", "balance": "мышью держи метку в зоне", "sling": "держи ЛКМ, отпусти в круге", "assign": "ЛКМ по врагам на вспышках"}
const PULL := 1.5 # the place goes so many times further than the mouse is pulled back
const OFF := " · отмена: ПКМ"
const DIE := " · кубик: ПКМ" # a check that is called off is thrown

signal graded(engine: String, game: Dictionary, inputs: Array) # the player has played one

var view: Node
var panel: Control
var _send := Callable() # takes the field "game" and sends the command
var _still := Callable() # false: what it was about is gone, and the game goes too
var _slot := ""
var _offer: Dictionary = {}
var _foe := 0 # whom it is about
var _by: Dictionary = {} # what the engine asks of the hero: "circle"
var _more: Dictionary = {} # what a gesture asks of the screen, see the panels of sling and assign
var _row: Array = [1.0, 1, []] # how wide, how many tries and why, as the server has told it
var _trial: Dictionary = {} # the check that is being played
var _met := 0 # the last one that has been taken up
var _plays: Array = [] # its tries
var _at := Vector2.ZERO


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


func busy() -> bool:
	return panel != null and not panel.ended


## What the server has dealt for this slot, {} for nothing.
func offer(slot: String) -> Dictionary:
	var one: Dictionary = view.client.snap.get("next", {}).get(slot, {})
	return one if not Deck.card(one.get("card", "")).is_empty() and (Settings.read("gestures") or not Gestures.is_one(one["card"])) and ResourceLoader.exists(PANEL % Deck.card(one["card"])["engine"]) else {}


## How wide the zones are against this foe, how many tries there are and the words why.
static func row(one: Dictionary, foe: int) -> Array:
	return one.get("foes", {}).get(foe, [one["ease"], 1, []])


## The name of the card that is next for what the left button does, how hard it is and why, for the line under the foe; "" for none. shot: from afar.
func coming(shot: bool, foe := 0) -> String:
	if _open(foe):
		return "враг открыт: бейте, удар будет идеальным"
	for slot: String in ["strike.ranged", "strike.spell"] if shot else ["strike.melee"]:
		var one := offer(slot)
		if not one.is_empty():
			var how := row(one, foe)
			return "«%s» · %s%s" % [Deck.card(one["card"])["name"], Ease.mark(how[0], how[1]), "" if how[2].is_empty() else " (%s)" % ", ".join(how[2])]
	return ""


## Whether a counter block has opened this foe: the blow is perfect without any game, and waits for none.
func _open(foe: int) -> bool:
	return foe != 0 and view._my_state().get("riposte", 0) == foe


## True: the game is open, and `send` is called with the field "game" when it is played. at: its middle on the screen. foe: whom it is about.
func begin(slot: String, at: Vector2, send: Callable, still := Callable(), foe := 0, by := {}, more := {}) -> bool:
	if busy():
		return true
	var one := offer(slot)
	if one.is_empty() or _open(foe):
		return false
	drop()
	_slot = slot
	_offer = one
	_send = send
	_still = still
	_foe = foe
	_by = by
	_more = more
	_row = row(one, foe)
	_plays = []
	_at = at
	_again()
	return true


## The next try of a blow: the second one is short of the word of command.
func _again() -> void:
	var card := Deck.card(_offer["card"])
	if panel != null:
		panel.queue_free()
	panel = load(PANEL % card["engine"]).new()
	add_child(panel)
	panel.done.connect(_done)
	panel.cancelled.connect(_done.bind([]))
	var game := Deck.challenge(card["id"], _by, _offer["deal"] + _plays.size(), _row[0])
	if game.get("aims", false) and view.pointer != null: # pulled back like a sling: the place goes the other way
		var from: Vector2 = view.pointer.at
		view.pointer.bent = func(mouse: Vector2) -> Vector2: return from + (from - mouse) * PULL
	panel.open(game, {"at": _at, "floor": view._hud.screen.low(), "name": card["name"], "verb": card["verb"] if _plays.is_empty() else "ЕЩЁ РАЗ", "hint": HINTS.get(card["engine"], "") + OFF, "words": Hand.WORDS, "late": late(),
		"about": "преимущество · попытка %d из 2" % (_plays.size() + 1) if _row[1] > 1 else ""}.merged(_more))


## Milliseconds this player's presses come later than he makes them, by the check in the settings (view/tap_check.gd).
static func late() -> int:
	return int(Settings.read("tap_late"))


## The event is the game's before it is anybody else's. A right button or Escape calls it off, and nothing is spent; the right button is
## still a block.
func take(event: InputEvent) -> bool:
	if not busy():
		return false
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		drop()
		return true
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		drop()
		return false
	return panel.feed(event)


func drop() -> void:
	if busy() and not _trial.is_empty():
		_answers()
	if panel != null:
		panel.queue_free()
		panel = null
	_straight()


## The place is again where the mouse is.
func _straight() -> void:
	if view.pointer != null:
		view.pointer.bent = Callable()


func _done(inputs: Array) -> void:
	_plays.append(inputs)
	if not inputs.is_empty():
		graded.emit(panel.game["engine"], panel.game, inputs)
	if _plays.size() < _row[1] and panel.over != "perfect" and not inputs.is_empty():
		_again()
	elif not (_plays[0] as Array).is_empty():
		var game := {"slot": _slot, "deal": _offer["deal"], "ease": _row[0], "inputs": _plays[0]}
		if _plays.size() > 1 and not inputs.is_empty():
			game["second"] = _plays[1]
		_send.call(game)
		_straight()
	else:
		_straight()
		if panel.game["engine"] == "sling":
			view.tell("Держите ЛКМ и отпустите, когда круг сойдётся")


## Something has made it harder in the middle of the game, a blow or a fall: the zones shrink at once. Nothing makes them wider.
func _shrinks() -> void:
	var now: Dictionary = view.client.snap.get("next", {}).get(_slot, {})
	if now.get("deal", 0) != _offer.get("deal", 0) or not _trial.is_empty():
		return
	var harder := row(now, _foe)
	if harder[0] < _row[0]:
		_row = [harder[0], _row[1], harder[2]]
		panel.game = Deck.challenge(_offer["card"], _by, _offer["deal"] + _plays.size(), _row[0])


## A check of the server's: it opens in the middle, over the hero's head; with an advantage it is played twice.
func _tries(one: Dictionary) -> void:
	drop()
	_met = one["id"]
	_trial = one
	_plays = []
	_play()


func _play() -> void:
	var card := Deck.card(_trial["card"])
	if card.is_empty() or not ResourceLoader.exists(PANEL % card["engine"]):
		_answers()
		return
	if panel != null:
		panel.queue_free()
	panel = load(PANEL % card["engine"]).new()
	add_child(panel)
	panel.done.connect(_tried)
	panel.cancelled.connect(_tried.bind([])) # nothing was pressed
	var about: String = "%s · %d из 100 кубиком" % [_trial["title"], _trial["chance"]]
	if _trial.has("push"):
		about = "Дожать: %s · дыхание уйдёт, только если выйдет" % _trial["title"]
	if _trial["tries"] > 1:
		about += " · попытка %d из %d" % [_plays.size() + 1, _trial["tries"]]
	panel.open(Deck.challenge(card["id"], {}, _trial["deal"] + _plays.size(), _trial["ease"]), {"floor": view._hud.screen.low(), "at": get_viewport_rect().size * Vector2(0.5, 0.3), "name": card["name"], "verb": card["verb"],
		"hint": HINTS.get(card["engine"], "") + (OFF if _trial.has("push") else DIE), "words": Hand.WORDS, "about": about, "late": late()})


func _tried(inputs: Array) -> void:
	_plays.append(inputs)
	if _plays.size() < _trial["tries"] and panel.over != "perfect":
		_play()
	else:
		_answers()


func _answers() -> void:
	var game := {}
	for i in _plays.size():
		game[["inputs", "second"][i]] = _plays[i]
	view.client.send_command("trial", {"id": _trial["id"], "game": game})
	_trial = {}


func _process(_delta: float) -> void:
	var asked: Dictionary = view.client.snap.get("trial", {})
	if not _trial.is_empty() and asked.get("id", 0) != _trial["id"]: # the time is out, or it matters no more
		_trial = {}
		if busy():
			drop()
	elif asked.get("id", 0) > _met and not busy() and not view._hud.menu_open():
		_tries(asked)
	if panel == null:
		return
	if busy():
		_shrinks()
	if panel.gone() or busy() and _still.is_valid() and not _still.call():
		drop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: # nobody plays a game he does not see
		if busy():
			drop()
