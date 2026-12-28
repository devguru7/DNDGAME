extends Node
## The path from a spoken formula to an action. One intent lives at a time:
##   listen (the magic key is down) -> wait (the phrase is over, the aim is fixed)
##   -> cast, or choose (two spells fit), or confirm (friends stand in the fire).
## An intent belongs to one hero in one scene and dies with a pause, a new scene, another
## owner, a lost window, a cancel, an action by hand or after a short time. The action
## itself goes through the same function as the keys.

const Phrases := preload("res://voice/phrases.gd")
const Settings := preload("res://view/settings.gd")
const Voice := preload("res://voice/voice.gd")

const ANSWER := 1.5 # seconds: a later answer of the recogniser is stale
const DECIDE := 5.0 # to choose or to confirm
const TAKEN_BACK := "Формула отменена"
const REFUSED := "Заклинание отменено"
const SHOWN := 2.5 # the last words stay on the page

signal ended(how: String) # "cast", "cancel" by the player, "ask" for consent, "lost"

var view: Node
var voice: Node
var stage := "" # "", listen, wait, choose, confirm
var page := false # the book is open: the key is down or something is being decided
var ability := "" # the guess while listening, the spell to confirm
var ids: Array = [] # to choose from
var said := "" # which phrase of the spell it was, see Phrases.said
var note := "" # one line for the player

var _request := 0
var _epoch := -1
var _owner := 0
var _kind := ""
var _left := 0.0
var _note_left := 0.0
var _aim: Dictionary = {}
var _yaw := 0.0
var _told := false


func setup(game_view: Node) -> void:
	view = game_view
	voice = Voice.current
	if voice != null:
		voice.guessed.connect(_on_guessed)
		voice.decided.connect(_on_decided)


func busy() -> bool:
	return stage != ""


## The aim an intent will use: fixed when the phrase is over, the live one before that.
func aim() -> Dictionary:
	return _aim if stage in ["wait", "choose", "confirm"] else view.aim_now()


func yaw() -> float:
	return _yaw if stage in ["wait", "choose", "confirm"] else view.yaw_now()


func press() -> void:
	if stage == "confirm":
		confirm()
		return
	var state: Dictionary = view.hero()
	if state.is_empty() or Phrases.spoken(state["kind"]).is_empty():
		view.tell("Этому герою формулы не нужны: всё под рукой")
		return
	if stage == "listen": # the end-of-phrase mode: the second press takes it back
		cancel(TAKEN_BACK)
		return
	page = true
	note = ""
	if voice == null or voice.state != "ready":
		if voice != null and voice.state == "starting":
			_say("Готовлю распознавание…")
		elif not _told:
			_told = true
			_say("Микрофон выключен. Клавиши на странице работают и без него")
		return
	if not view.may_cast():
		return
	var between := ids if stage == "choose" else []
	_begin(state)
	_request = voice.listen(between)
	stage = "listen" if _request != 0 else ""


## The leaf was turned: from now on it listens for the spells of the new one.
func turned() -> void:
	if stage != "listen":
		return
	voice.prepare(view.hero()["kind"], view.quick_spells())
	_request = voice.listen([])
	stage = "listen" if _request != 0 else ""


func release() -> void:
	if stage == "listen" and not voice.auto:
		voice.finish()
		_fix()
	elif stage == "":
		page = false


## Somebody pressed a key or clicked: the hand is faster than the word.
func by_hand() -> void:
	if stage != "":
		_end()
		note = ""


## A digit while two spells are offered. Returns false when it means the usual ability.
func pick(number: int) -> bool:
	if stage != "choose" or number < 1 or number > ids.size():
		return false
	if _alive():
		_consider(ids[number - 1])
	return true


func cancel(why := "") -> void:
	if stage == "" and not page:
		return
	var by_player := why in [TAKEN_BACK, REFUSED]
	_end()
	ended.emit("cancel" if by_player else "lost")
	if why != "":
		_say(why)


func _begin(state: Dictionary) -> void:
	_epoch = view.client.snap["epoch"]
	_owner = state["id"]
	_kind = state["kind"]
	_aim = {}
	ids = []
	ability = ""


func _fix() -> void:
	stage = "wait"
	_left = ANSWER
	_aim = view.aim_now().duplicate()
	_yaw = view.yaw_now()


func _end() -> void:
	if voice != null and _request != 0:
		voice.drop()
	_request = 0
	stage = ""
	page = false
	ability = ""
	ids = []


func _say(text: String) -> void:
	note = text
	_note_left = SHOWN


func _process(delta: float) -> void:
	_note_left -= delta
	if _note_left <= 0.0:
		note = ""
	if voice != null and not voice.reserved and voice.state in ["starting", "ready"] and not view.hero().is_empty():
		voice.prepare(view.hero()["kind"], view.quick_spells())
	if stage == "":
		if page and not view.magic_key_down():
			page = false
		return
	if _alive() and stage != "listen":
		_left -= delta
		if _left <= 0.0:
			cancel({"wait": "Не расслышал вовремя", "choose": "Выбор отменён", "confirm": "Время вышло, огонь погас"}[stage])


## Why the intent no longer belongs to this moment.
func _stale() -> String:
	var state: Dictionary = view.hero()
	var snap: Dictionary = view.client.snap
	if state.is_empty() or snap.is_empty() or snap["epoch"] != _epoch or state["id"] != _owner or state["kind"] != _kind:
		return "Сцена сменилась — формула забыта"
	if snap["paused"]:
		return "Пауза — формула забыта"
	if not view.may_cast():
		return "Формула прервана"
	if voice.state != "ready":
		return "Микрофон отключился. Клавиши работают"
	if stage == "confirm" and not view.on_a_key(ability):
		return _off(ability)
	return ""


func _off(id: String) -> String:
	return "«%s» больше не лежит на быстрых клавишах" % Phrases.entry(id)["name"]


## Asked every frame and before every answer of the player: a snapshot that came after the last frame has already
## changed the scene, or taken the hero away, when the button goes down.
func _alive() -> bool:
	var why := _stale()
	if why != "":
		cancel(why)
	return why == ""


func _on_guessed(id: int, abilities: Array) -> void:
	if id == _request and stage in ["listen", "wait"]:
		ids = abilities if abilities.size() > 1 else []
		ability = abilities[0] if abilities.size() == 1 else ""


func _on_decided(id: int, verdict: Dictionary) -> void:
	if id != _request or stage not in ["listen", "wait"]:
		return
	_request = 0
	if stage == "listen": # the recogniser noticed the end by itself
		_fix()
	if not _alive():
		return
	match str(verdict["verdict"]):
		"cast":
			said = verdict.get("said", "name")
			_consider(verdict["id"])
		"choose":
			stage = "choose"
			ids = verdict["ids"]
			said = "name" # half a phrase and a digit
			ability = ""
			_left = DECIDE
			page = true
			_say("«%s…» — что именно?" % str(verdict["text"]).capitalize())
			_note_left = DECIDE
		"cancel":
			cancel(TAKEN_BACK)
		_:
			cancel({"closed": "«%s» не лежит на быстрых клавишах: откройте гримуар (%s)" % [verdict["text"], Settings.key_name("book")], "silence": "Ничего не слышно. Проверьте микрофон в настройках", "refusal": "Похоже на разговор: заклинания нет",
				"unsure": "Неразборчиво. Повторите", "late": "Компьютер не успевает распознавать. Используйте клавиши"}.get(verdict["why"],
				"Не формула: «%s»" % verdict["text"]))


## A spell that would burn friends waits for one more word from the player.
func _consider(id: String) -> void:
	if view._living.reads() and view._living.Table.has(id) and id not in view._living.Table.UNLEAVED:
		_end()
		view._living.hears(id, said)
		ended.emit("cast")
		return
	if not view.on_a_key(id):
		cancel(_off(id))
		return
	ability = id
	ids = []
	var danger: String = view.danger_of(id, _aim, _yaw)
	if danger == "":
		_cast(id)
		return
	stage = "confirm"
	ended.emit("ask")
	page = true
	_left = DECIDE
	_say(danger)
	_note_left = DECIDE


func confirm() -> void:
	if stage == "confirm" and _alive():
		_cast(ability)


func _cast(id: String) -> void:
	var at := _aim
	var facing := _yaw
	_end()
	_say(Phrases.entry(id)["name"] + "!")
	view.perform(id, false, at, facing)
	ended.emit("cast")
