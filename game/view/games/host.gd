extends Control
## Opens the small games on the screen and keeps the command back until one is played: the card is what the server has dealt (snapshot
## "next"), the press that opened it is what the blow is aimed with. Without a card, by the dice and in the old way nothing opens, and
## the command goes at once. A check or a saving throw is asked by the server (snapshot "trial"), and opens by itself. The world does not stop. When which opens is docs/2d/GAMES.md.

const Deck := preload("res://core/games/deck.gd")
const Hand := preload("res://core/hand.gd")

const PANEL := "res://view/games/%s_panel.gd"
const HINTS := {"ring": "ЛКМ в зоне", "balance": "мышью держи метку в зоне"}
const OFF := " · отмена: ПКМ"
const DIE := " · кубик: ПКМ" # a check that is called off is thrown

var view: Node
var panel: Control
var _send := Callable() # takes the field "game" and sends the command
var _still := Callable() # false: what it was about is gone, and the game goes too
var _slot := ""
var _offer: Dictionary = {}
var _trial: Dictionary = {} # the check that is being played
var _met := 0 # the last one that has been taken up
var _plays: Array = [] # its tries


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


func busy() -> bool:
	return panel != null and not panel.ended


## What the server has dealt for this slot, {} for nothing.
func offer(slot: String) -> Dictionary:
	var one: Dictionary = view.client.snap.get("next", {}).get(slot, {})
	return one if not Deck.card(one.get("card", "")).is_empty() and ResourceLoader.exists(PANEL % Deck.card(one["card"])["engine"]) else {}


## The name of the card that is next for what the left button does, "" for none. shot: from afar.
func coming(shot: bool) -> String:
	for slot: String in ["strike.ranged", "strike.spell"] if shot else ["strike.melee"]:
		var one := offer(slot)
		if not one.is_empty():
			return Deck.card(one["card"])["name"]
	return ""


## True: the game is open, and `send` is called with the field "game" when it is played. at: its middle on the screen.
func begin(slot: String, at: Vector2, send: Callable, still := Callable()) -> bool:
	if busy():
		return true
	var one := offer(slot)
	if one.is_empty():
		return false
	drop()
	_slot = slot
	_offer = one
	_send = send
	_still = still
	var card := Deck.card(one["card"])
	panel = load(PANEL % card["engine"]).new()
	add_child(panel)
	panel.done.connect(_done)
	panel.open(Deck.challenge(card["id"], {}, one["deal"], one["ease"]), {"at": at, "name": card["name"], "verb": card["verb"], "hint": HINTS.get(card["engine"], "") + OFF, "words": Hand.WORDS})
	return true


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


func _done(inputs: Array) -> void:
	_send.call({"slot": _slot, "deal": _offer["deal"], "ease": _offer["ease"], "inputs": inputs})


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
	if _trial["tries"] > 1:
		about += " · попытка %d из %d" % [_plays.size() + 1, _trial["tries"]]
	panel.open(Deck.challenge(card["id"], {}, _trial["deal"] + _plays.size(), _trial["ease"]), {"at": get_viewport_rect().size * Vector2(0.5, 0.3), "name": card["name"], "verb": card["verb"],
		"hint": HINTS.get(card["engine"], "") + DIE, "words": Hand.WORDS, "about": about})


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
	if panel.gone() or busy() and _still.is_valid() and not _still.call():
		drop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: # nobody plays a game he does not see
		if busy():
			drop()
