extends Control
## Opens the small games on the screen and keeps the command back until one is played: the card is what the server has dealt (snapshot
## "next"), the press that opened it is what the blow is aimed with. Without a card, by the dice and in the old way nothing opens, and
## the command goes at once. The world does not stop. When which opens is docs/2d/GAMES.md.

const Deck := preload("res://core/games/deck.gd")
const Hand := preload("res://core/hand.gd")

const PANEL := "res://view/games/%s_panel.gd"
const HINTS := {"ring": "ЛКМ в зоне · отмена: ПКМ"}

var view: Node
var panel: Control
var _send := Callable() # takes the field "game" and sends the command
var _still := Callable() # false: what it was about is gone, and the game goes too
var _slot := ""
var _offer: Dictionary = {}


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
	panel.open(Deck.challenge(card["id"], {}, one["deal"], one["ease"]), {"at": at, "name": card["name"], "verb": card["verb"], "hint": HINTS.get(card["engine"], ""), "words": Hand.WORDS})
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
	if panel != null:
		panel.queue_free()
		panel = null


func _done(inputs: Array) -> void:
	_send.call({"slot": _slot, "deal": _offer["deal"], "ease": _offer["ease"], "inputs": inputs})


func _process(_delta: float) -> void:
	if panel == null:
		return
	if panel.gone() or busy() and _still.is_valid() and not _still.call():
		drop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: # nobody plays a game he does not see
		if busy():
			drop()
