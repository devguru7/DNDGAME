extends Node
## Owns the match and the sockets. Clients send intents; only this node changes the world.

const C := preload("res://core/config.gd")
const Match := preload("res://sim/match.gd")
const Proposals := preload("res://sim/proposals.gd")
const Transport := preload("res://net/transport.gd")
const Inputs := preload("res://net/inputs.gd")
const Save := preload("res://sim/save.gd")
const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")

signal event_published(event: Dictionary)

const GM_SEAT := 0
const MAX_HEROES := 5
const COMMANDS_PER_SECOND := 40
const KEPT := 64 # an older command than so many before the newest one is not done any more
const HELLO_MSEC := 6000
const BAD_CODES := 5
const BAD_CODE_MSEC := 60000
const SILENT_MSEC := 2000
const SILENT_TICKS := 2 * C.TPS # the same on the clock of the server: a hitch of its own is nobody's silence
const WRITES_TICKS := C.TPS / 2 # a player writes for so long after the last packet that says so
const SAVE_SLOTS := ["manual", "auto"] # the master's own, and the one the server keeps by itself
const AUTOSAVE_TICKS := 60 * C.TPS
const MASTER_KINDS := ["start", "pause", "take", "release", "order", "release_cargo", "replay", "lobby",
	"allow", "reject", "check", "apply", "cancel",
	"say", "stance", "persuade", "retry_talk", "skip", "countdown", "checkpoint", "lens",
	"rest", "inspire", "roll", "adjust", "afflict", "cure", "spawn", "clear", "friendly", "table", "feel", "combat", "hands_off", "grant", "save", "load"]
const STEPS := ["dodge", "dash"] # what the player's own picture begins with a certain step, see view/predictor.gd
const SCHEMA := {
	"attack": {"target": TYPE_INT, "rope": TYPE_BOOL, "brace": TYPE_STRING, "aim": TYPE_VECTOR3, "stroke": TYPE_STRING, "moment": TYPE_INT, "way": TYPE_STRING, "game": TYPE_DICTIONARY},
	"skill": {"n": TYPE_INT, "alt": TYPE_BOOL, "target": TYPE_INT, "aim": TYPE_VECTOR3, "yaw": TYPE_FLOAT, "moment": TYPE_INT, "way": TYPE_STRING, "game": TYPE_DICTIONARY},
	"spell": {"id": TYPE_STRING, "alt": TYPE_BOOL, "target": TYPE_INT, "aim": TYPE_VECTOR3, "yaw": TYPE_FLOAT, "pick": TYPE_STRING, "rope": TYPE_BOOL, "brace": TYPE_STRING, "moment": TYPE_INT, "way": TYPE_STRING, "game": TYPE_DICTIONARY},
	"study": {"list": TYPE_ARRAY, "shut": TYPE_ARRAY}, "leaves": {"list": TYPE_ARRAY},
	"react": {"mode": TYPE_STRING}, "ways": {"sort": TYPE_STRING, "way": TYPE_STRING}, "once": {"value": TYPE_BOOL}, "trial": {"id": TYPE_INT, "game": TYPE_DICTIONARY}, "setup": {"slot": TYPE_STRING, "card": TYPE_STRING}, "answer": {"id": TYPE_INT, "aim": TYPE_VECTOR3, "stroke": TYPE_STRING}, "insp": {"value": TYPE_BOOL}, "drop": {},
	"inspire": {"seat": TYPE_INT}, "roll": {"seat": TYPE_INT}, "friendly": {"value": TYPE_BOOL}, "table": {"value": TYPE_STRING}, "feel": {"value": TYPE_STRING, "shaky": TYPE_BOOL}, "combat": {"value": TYPE_STRING},
	"adjust": {"id": TYPE_INT, "delta": TYPE_INT, "reason": TYPE_STRING},
	"afflict": {"id": TYPE_INT, "kind": TYPE_STRING, "source": TYPE_INT, "seconds": TYPE_INT}, "cure": {"id": TYPE_INT, "kind": TYPE_STRING}, "spawn": {"what": TYPE_STRING, "place": TYPE_INT, "at": TYPE_VECTOR3},
	"clear": {}, "rest": {}, "try": {"id": TYPE_STRING}, "hands_off": {"value": TYPE_BOOL}, "chat": {"text": TYPE_STRING}, "ping": {"at": TYPE_VECTOR3},
	"save": {}, "load": {"slot": TYPE_STRING}, "kin": {"id": TYPE_STRING, "target": TYPE_INT, "aim": TYPE_VECTOR3, "yaw": TYPE_FLOAT, "moment": TYPE_INT, "way": TYPE_STRING, "game": TYPE_DICTIONARY},
	"item": {"do": TYPE_STRING, "id": TYPE_INT, "n": TYPE_INT, "to": TYPE_INT, "target": TYPE_INT, "aim": TYPE_VECTOR3, "rope": TYPE_BOOL, "alt": TYPE_BOOL},
	"grant": {"what": TYPE_STRING, "seat": TYPE_INT, "at": TYPE_VECTOR3},
	"use": {"off": TYPE_BOOL}, "wave": {}, "leap": {}, "harpoon": {}, "smite": {"kind": TYPE_STRING}, "pet": {"spell": TYPE_STRING, "order": TYPE_STRING, "target": TYPE_INT, "at": TYPE_VECTOR3}, "font": {"circle": TYPE_INT, "undo": TYPE_BOOL}, "learn": {"craft": TYPE_STRING}, "gift": {"id": TYPE_STRING}, "way": {"id": TYPE_STRING}, "mercy": {"value": TYPE_BOOL}, "focus": {"value": TYPE_BOOL},
	"shove": {"target": TYPE_INT, "knock": TYPE_BOOL},
	"block": {"moment": TYPE_FLOAT, "side": TYPE_STRING}, "dodge": {"dir": TYPE_VECTOR2, "moment": TYPE_FLOAT}, "dash": {}, "withdraw": {}, "elude": {}, "help": {"target": TYPE_INT}, "cut": {}, "break": {}, "stand": {},
	"propose": {"about": TYPE_STRING, "text": TYPE_STRING, "spell": TYPE_STRING, "target": TYPE_INT},
	"ready": {"value": TYPE_BOOL}, "look": {"id": TYPE_STRING, "guise": TYPE_STRING, "bio": TYPE_STRING},
	"start": {"scene": TYPE_STRING}, "pause": {}, "take": {"id": TYPE_INT}, "release": {}, "release_cargo": {}, "replay": {}, "lobby": {},
	"order": {"order": TYPE_STRING, "id": TYPE_INT},
	"say": {"who": TYPE_STRING, "text": TYPE_STRING}, "stance": {"value": TYPE_STRING},
	"persuade": {"seat": TYPE_INT, "skill": TYPE_STRING, "mode": TYPE_INT}, "retry_talk": {},
	"skip": {}, "countdown": {}, "checkpoint": {}, "lens": {},
	"allow": {"pid": TYPE_INT, "win": TYPE_STRING, "note": TYPE_STRING},
	"reject": {"pid": TYPE_INT, "note": TYPE_STRING},
	"check": {"pid": TYPE_INT, "skill": TYPE_STRING, "dc": TYPE_INT, "mode": TYPE_INT, "hidden": TYPE_BOOL,
		"win": TYPE_STRING, "lose": TYPE_STRING, "note": TYPE_STRING},
	"apply": {"pid": TYPE_INT}, "cancel": {"pid": TYPE_INT},
}

var sim: Match
var reserve_seconds := C.RESERVE_SECONDS
var save_dir := "" # where the game is saved; empty switches saving off
var verbose := false # a dedicated server notes who connected, never with what code
var _saves: Dictionary = {} # slot -> description for the master
var _unsaved := 0 # running ticks since the last automatic save
var _net := Transport.new()
var _peers: Dictionary = {} # peer -> {"seat", "since", "budget", "address"}
var _seats: Dictionary = {} # seat -> what survives a lost connection
var _faces: Dictionary = {} # what the table was last told about looks
var _tokens: Dictionary = {} # role -> secret
var _bad: Dictionary = {} # address -> times of wrong codes
var _queue: Array = [] # commands: [peer, message, the tick of the clock after which it waits no longer]
var _clock := 0


func start(port: int, tokens: Dictionary, scenario: Object = null, tls: TLSOptions = null) -> Error:
	_tokens = tokens
	var error := _net.host(port, MAX_HEROES + 11, tls) # spare slots for refusals
	if error != OK:
		return error
	var world := SubViewport.new() # separate physics space from any local client view
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(world)
	sim = Match.new()
	if scenario != null:
		scenario.call("configure", sim)
		if scenario.has_method("configure_server"):
			scenario.call("configure_server", self)
	world.add_child(sim)
	sim.before_finale.connect(func() -> void: save_game("auto"))
	if save_dir != "":
		for slot: String in SAVE_SLOTS:
			var info := Save.describe(save_path(slot))
			if not info.is_empty():
				_saves[slot] = info
	return OK


func save_path(slot: String) -> String:
	return save_dir.path_join(slot + ".tbsave")


## Only a game in progress is worth keeping: a lobby or a finished run never overwrites it.
func save_game(slot: String) -> String:
	if save_dir == "":
		return "Сохранения на этом сервере выключены"
	if sim == null or sim.phase != "running":
		return "Сохранить можно только идущую сцену"
	var error := Save.write(save_path(slot), Save.capture(sim))
	if error != OK:
		printerr("Не удалось записать сохранение: ", error_string(error))
		return "Не удалось записать сохранение"
	if slot == "auto":
		_unsaved = 0
	_saves[slot] = Save.describe(save_path(slot))
	sim.emit("saved", {"slot": slot}, [])
	return ""


## Heroes come back to their bodies by name, then by class; nobody keeps a network identity
## from the file.
func load_game(slot: String) -> String:
	if save_dir == "" or slot not in SAVE_SLOTS:
		return "Сохранения нет"
	var found := Save.read(save_path(slot))
	if not found.has("data"):
		return found["error"]
	var present: Array = [] # [old seat, record] of connected heroes
	var old := _seats.keys()
	old.sort()
	for seat: int in old:
		if seat != GM_SEAT and _seats[seat]["peer"] != null:
			_seats[seat]["was"] = seat
			_seats[seat]["look"] = sim.actors[seat].look
			_seats[seat]["origin"] = Kin.join(sim.actors[seat].kin, sim.actors[seat].line)
			_seats[seat]["guise"] = sim.actors[seat].guise
			_seats[seat]["bio"] = sim.actors[seat].bio
			present.append(_seats[seat])
		if seat != GM_SEAT:
			sim.remove_hero(seat)
			_seats.erase(seat)
	sim.load_state(found["data"])
	var now := Time.get_ticks_msec()
	for actor_id: int in sim.actors:
		var actor: Node = sim.actors[actor_id]
		if actor.is_hero():
			var record := _record(actor.kind, actor.stats["name"])
			record["lost"] = now
			record["loaded"] = true
			_seats[actor_id] = record
	for by_name: bool in [true, false]:
		for record: Dictionary in present.duplicate():
			var seat := _saved_seat(record["cls"], record["name"] if by_name else "", record["look"], record["was"])
			if seat != -1:
				_move_to(record, seat)
				present.erase(record)
	for record: Dictionary in present: # someone who was not in the saved game
		var seat := _free_seat()
		if seat == -1:
			_refuse(record["peer"], "В сохранённой партии нет свободного места")
			_peers.erase(record["peer"])
			continue
		sim.add_hero(seat, record["cls"], record["name"], record["look"], record["origin"], record["guise"], record["bio"])
		_seats[seat] = _record(record["cls"], record["name"])
		_move_to(record, seat)
	return ""


func _free_seat() -> int:
	for candidate in range(1, MAX_HEROES + 1):
		if not _seats.has(candidate):
			return candidate
	return -1


## A body from a loaded game that nobody has claimed yet. An empty name matches any.
## Of two namesakes the one in the same seat, then in the same clothes, is meant.
func _saved_seat(hero_class: String, hero_name: String, look := "", was := -1) -> int:
	var best := -1
	var closest := -1
	for seat: int in _seats:
		var record: Dictionary = _seats[seat]
		if seat == GM_SEAT or not record.get("loaded", false) or record["peer"] != null or record["cls"] != hero_class:
			continue
		if hero_name != "" and sim.actors[seat].stats["name"] != hero_name:
			continue
		var likeness := (2 if seat == was else 0) + (1 if look != "" and sim.actors[seat].look == look else 0)
		if likeness > closest:
			best = seat
			closest = likeness
	return best


## The same connection, now in another seat: it gets a new welcome.
func _move_to(from: Dictionary, seat: int) -> void:
	var peer: ENetPacketPeer = from["peer"]
	var record: Dictionary = _seats[seat]
	if from["name"] != "":
		record["name"] = from["name"]
		sim.rename_hero(seat, from["name"])
	for field: String in ["peer", "key", "heard", "told", "seq"]:
		record[field] = from[field]
	record["applied"] = from["seq"]
	record["expired"] = false
	record.erase("loaded")
	_peers[peer]["seat"] = seat
	_net.send(peer, {"t": "welcome", "seat": seat, "epoch": sim.epoch, "key": record["key"], "cls": record["cls"],
		"last_id": 0, "last_seq": record["seq"]})


static func make_token() -> String:
	return Crypto.new().generate_random_bytes(5).hex_encode()


func _exit_tree() -> void:
	save_game("auto") # the host closing the game keeps what was being played
	_net.close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game("auto")


func _physics_process(_delta: float) -> void:
	if sim == null:
		return
	_clock += 1
	_receive()
	var now := Time.get_ticks_msec()
	for peer: ENetPacketPeer in _peers.keys():
		var session: Dictionary = _peers[peer]
		if _clock % C.TPS == 0:
			session["budget"] = COMMANDS_PER_SECOND
		if session["seat"] == -1 and now - int(session["since"]) > HELLO_MSEC:
			peer.peer_disconnect_now()
			_peers.erase(peer)
	_expire(now)
	sim.lags = _lags()
	_obey()
	_feed_inputs()
	sim.attended = _seats.has(GM_SEAT) and _seats[GM_SEAT]["peer"] != null
	sim.away = _away()
	sim.writing = _seats.keys().filter(func(seat: int) -> bool: return seat != GM_SEAT and _clock <= int(_seats[seat].get("writes", 0)))
	sim.step()
	if sim.phase == "running" and not sim.paused:
		_unsaved += 1
		if _unsaved >= AUTOSAVE_TICKS:
			_unsaved = 0
			save_game("auto")
	_broadcast()
	_net.flush()


## The seats nobody plays from. Every connection says something twice a second, and a broken one is given up on only in 3 to 8 s:
## in a fight that is long, so silence will do.
func _away() -> Array:
	return _seats.keys().filter(func(seat: int) -> bool: return _seats[seat]["peer"] == null or _clock - int(_seats[seat].get("told", _clock)) > SILENT_TICKS)


## Seat -> the way to that player and back in ticks, 0 when the line is not slow, of the heroes at the table. Whatever they say
## of it is not asked.
func _lags() -> Dictionary:
	var out := {}
	for seat: int in _seats:
		var peer: ENetPacketPeer = _seats[seat]["peer"]
		if peer != null and seat != GM_SEAT:
			out[seat] = Hand.lag(_way(peer))
	return out


## There and back, in milliseconds.
static func _way(peer: ENetPacketPeer) -> int:
	return int(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _receive() -> void:
	for entry: Array in _net.poll():
		var peer: ENetPacketPeer = entry[1]
		match entry[0]:
			"connect":
				_peers[peer] = {"seat": -1, "since": Time.get_ticks_msec(), "budget": COMMANDS_PER_SECOND, "address": peer.get_remote_address()}
				peer.set_timeout(32, 3000, 8000)
			"disconnect":
				_lose(peer)
			"data":
				if _peers.has(peer):
					_handle(peer, entry[2])


# --- seats -----------------------------------------------------------------

func _record(hero_class: String, hero_name: String) -> Dictionary:
	return {"cls": hero_class, "name": hero_name, "key": "", "peer": null, "lost": 0, "expired": false,
		"ready": false, "heard": 0, "epoch": 0, "last": 0, "acks": {}, "inputs": Inputs.new(), "seq": 0, "applied": 0}


## The body stays in the world; the seat waits for its owner.
func _lose(peer: ENetPacketPeer) -> void:
	if not _peers.has(peer):
		return
	var seat: int = _peers[peer]["seat"]
	_peers.erase(peer)
	if seat == -1 or not _seats.has(seat):
		return
	var record: Dictionary = _seats[seat]
	record["peer"] = null
	record["lost"] = Time.get_ticks_msec()
	record["ready"] = false
	record["inputs"].clear()
	record["writes"] = 0
	if seat == GM_SEAT:
		if sim.gm_body != 0:
			sim.game_master("release", {})
		if sim.phase == "running" and not sim.paused:
			sim.game_master("pause", {})
		save_game("auto")
		return
	var actor: Node = sim.actors.get(seat)
	if actor != null:
		actor.wish = Vector3.ZERO
		actor.buffered = {}
		actor.channel_until = 0
		sim.emit("link", {"actor": seat, "lost": true})


func _expire(now: int) -> void:
	for seat: int in _seats.keys():
		var record: Dictionary = _seats[seat]
		if seat == GM_SEAT or record["peer"] != null or record["expired"]:
			continue
		if now - int(record["lost"]) < reserve_seconds * 1000.0:
			continue
		if sim.phase == "lobby":
			sim.remove_hero(seat)
			_seats.erase(seat)
		else:
			record["expired"] = true # the body stays; a newcomer of this class may take it over


func _purge_expired() -> void:
	for seat: int in _seats.keys():
		if seat != GM_SEAT and _seats[seat]["expired"]:
			sim.remove_hero(seat)
			_seats.erase(seat)


func _refuse(peer: ENetPacketPeer, reason: String) -> void:
	_net.send(peer, {"t": "reject", "reason": reason})
	peer.peer_disconnect_later()


func _too_many_bad(address: String) -> bool:
	var now := Time.get_ticks_msec()
	var times: Array = _bad.get(address, []).filter(func(at: int) -> bool: return now - at < BAD_CODE_MSEC)
	_bad[address] = times
	return times.size() >= BAD_CODES


static func clean_name(text: String) -> String:
	return Proposals.clean(text).left(C.NAME_LIMIT)


func _hello(peer: ENetPacketPeer, message: Dictionary) -> void:
	var session: Dictionary = _peers[peer]
	if session["seat"] != -1:
		return
	var version := str(message.get("version", "")).left(20)
	if version != C.VERSION:
		_refuse(peer, "Разные версии игры: у вас %s, на сервере %s" % [version, C.VERSION])
		return
	var address: String = session["address"]
	if _too_many_bad(address):
		_refuse(peer, "Слишком много неверных кодов. Подождите минуту")
		return
	var resume := str(message.get("resume", ""))
	# A return key brings back a seat of the same role only: the invitation decides the role.
	var as_master: bool = str(message.get("token", "")) == _tokens.get("gm")
	var seat := -1
	if resume != "":
		for candidate: int in _seats.keys():
			var record: Dictionary = _seats[candidate]
			if record["key"] != resume or (candidate == GM_SEAT) != as_master:
				continue
			# A crashed game is often back before ENet gives up on its old connection.
			# A connection that still talks is a second window, not a return.
			var old: ENetPacketPeer = record["peer"]
			if old != null and Time.get_ticks_msec() - int(record["heard"]) > SILENT_MSEC:
				_lose(old)
				old.peer_disconnect_now()
				old = null
			if old == null:
				seat = candidate
	if seat == -1:
		seat = _assign(peer, message)
		if seat == -1:
			return
	_seat(peer, seat)


## A newcomer with an invitation. Returns -1 after refusing.
func _assign(peer: ENetPacketPeer, message: Dictionary) -> int:
	var token := str(message.get("token", ""))
	if token != "" and token == _tokens.get("gm"):
		if _seats.has(GM_SEAT) and _seats[GM_SEAT]["peer"] != null:
			_refuse(peer, "Мастер уже за столом")
			return -1
		_seats[GM_SEAT] = _record("", "Мастер")
		return GM_SEAT
	if token == "" or token != _tokens.get("hero"):
		var address: String = _peers[peer]["address"]
		_bad[address] = _bad.get(address, []) + [Time.get_ticks_msec()]
		_refuse(peer, "Неверный код приглашения")
		return -1
	var hero_class := str(message.get("cls", ""))
	if not C.HEROES.has(hero_class):
		_refuse(peer, "Неизвестный класс")
		return -1
	var look := str(message.get("look", ""))
	if look != "" and not C.has_look(hero_class, look):
		_refuse(peer, "Неизвестный облик")
		return -1
	var origin := str(message.get("origin", ""))
	if origin != "" and Kin.split(origin)[0] == "":
		_refuse(peer, "Неизвестный вид")
		return -1
	var hero_name := clean_name(str(message.get("name", "")))
	# A latecomer gets their own loaded body by name. Someone else's body of the class goes
	# to a newcomer only when no seat is free, or later through the expiry below.
	var mine := _saved_seat(hero_class, hero_name, look) if hero_name != "" else -1
	if mine == -1 and _free_seat() == -1:
		mine = _saved_seat(hero_class, "")
	if mine != -1:
		_seats[mine].erase("loaded")
		if hero_name != "":
			_seats[mine]["name"] = hero_name
			sim.rename_hero(mine, hero_name)
		return mine
	for candidate: int in _seats: # an abandoned body keeps its wounds
		var record: Dictionary = _seats[candidate]
		if candidate != GM_SEAT and record["expired"] and record["cls"] == hero_class:
			record["expired"] = false
			return candidate
	for candidate in range(1, MAX_HEROES + 1):
		if not _seats.has(candidate):
			_seats[candidate] = _record(hero_class, hero_name)
			sim.add_hero(candidate, hero_class, hero_name, look, origin, str(message.get("guise", "")), str(message.get("bio", "")))
			return candidate
	_refuse(peer, "Все пять мест героев заняты (или держатся для вернувшихся)")
	return -1


## One seat, one connection, one fresh return key.
func _seat(peer: ENetPacketPeer, seat: int) -> void:
	var record: Dictionary = _seats[seat]
	var returning: bool = record["key"] != ""
	record["peer"] = peer
	record["heard"] = Time.get_ticks_msec()
	record["told"] = _clock
	record["expired"] = false
	record["key"] = Crypto.new().generate_random_bytes(16).hex_encode()
	_peers[peer]["seat"] = seat
	if verbose:
		print("Подключение: %s, место %d, адрес %s" % ["мастер" if seat == GM_SEAT else "герой", seat, _peers[peer]["address"]])
	_net.send(peer, {"t": "welcome", "seat": seat, "epoch": sim.epoch, "key": record["key"], "cls": record["cls"],
		"last_id": record["last"] if record["epoch"] == sim.epoch else 0, "last_seq": record["seq"]})
	if returning and seat != GM_SEAT:
		sim.emit("link", {"actor": seat, "lost": false})


# --- messages ----------------------------------------------------------------

func _handle(peer: ENetPacketPeer, message: Dictionary) -> void:
	var session: Dictionary = _peers[peer]
	if session["seat"] != -1:
		_seats[session["seat"]]["heard"] = Time.get_ticks_msec()
		_seats[session["seat"]]["told"] = _clock
	var type := str(message.get("t", ""))
	if type == "hello":
		_hello(peer, message)
		return
	var seat: int = session["seat"]
	if seat == -1:
		return
	if type == "input":
		_input_message(seat, message)
	elif type == "cmd":
		if session["budget"] <= 0:
			return
		session["budget"] -= 0.5 if sim.combat == Combat.NEW and message.get("kind") in Transport.TWICE else 1.0 # it comes with a copy of itself
		_queue.append([peer, message, _clock + Inputs.LIMIT])


## Every packet repeats the last few inputs, so a lost datagram costs nothing.
func _input_message(seat: int, message: Dictionary) -> void:
	if message.get("epoch") != sim.epoch or message.get("ctl") != sim.ctl_for(seat == GM_SEAT):
		return
	var list: Variant = message.get("list")
	if not list is Array or (list as Array).size() > 4:
		return
	var record: Dictionary = _seats[seat]
	for item: Variant in list:
		if not item is Array or (item as Array).size() != 4:
			continue
		if not item[0] is int or not item[1] is Vector2 or not item[2] is float or not item[3] is bool:
			continue
		if item[0] <= record["seq"] or not (item[1] as Vector2).is_finite() or not is_finite(item[2]):
			continue
		record["seq"] = item[0]
		record["inputs"].add(item)
		record["writes"] = _clock + WRITES_TICKS if message.get("writes") is bool and message["writes"] else 0 # an older packet that comes late has no new step


## One input per tick, so the sender's prediction and the server agree step for step.
func _feed_inputs() -> void:
	for seat: int in _seats:
		var record: Dictionary = _seats[seat]
		if record["peer"] == null:
			continue
		var actor: int = sim.gm_body if seat == GM_SEAT else seat
		if seat == GM_SEAT and sim.gm_body == 0:
			record["inputs"].clear()
			continue
		var body: Node = sim.actors.get(actor)
		var item: Array = record["inputs"].take(body != null and body.dodge_until > sim.tick)
		if item.is_empty():
			sim.idle(actor)
			continue
		record["applied"] = item[0]
		sim.set_input(actor, item[1], item[2], item[3])


func _valid(kind: String, data: Variant) -> bool:
	if not SCHEMA.has(kind) or not data is Dictionary:
		return false
	var expected: Dictionary = SCHEMA[kind]
	for key: Variant in data:
		if not expected.has(key) or typeof(data[key]) != expected[key]:
			return false
		if typeof(data[key]) == TYPE_STRING and (data[key] as String).length() > (Guise.LINE_LIMIT if key in ["guise", "bio"] else Proposals.TEXT_LIMIT):
			return false
	return true


## A step aside overtakes no step that was made before it: the player's own picture goes from one to the other. No more does a blow
## of the left button in the new way, when there are steps: it was pressed where these lead. It waits for
## what is here already, never for what has not come, and whatever the same player sent after it waits behind it.
func _obey() -> void:
	var behind := {} # peers whose earlier command still waits
	var waiting: Array = []
	for item: Array in _queue:
		if behind.has(item[0]) or _early(item):
			behind[item[0]] = true
			waiting.append(item)
		else:
			sim.kept = Inputs.LIMIT - (int(item[2]) - _clock)
			_execute(item[0], item[1])
	sim.kept = 0
	_queue = waiting


## One step made before it may still lie there: it is taken in this very tick.
func _early(item: Array) -> bool:
	var kind := str(item[1].get("kind", ""))
	var blow: bool = kind == "attack" and sim.combat == Combat.NEW
	if not _peers.has(item[0]) or _clock >= item[2] or not blow and kind not in STEPS:
		return false
	var after: Variant = item[1].get("after")
	var steps: Inputs = _seats[_peers[item[0]]["seat"]]["inputs"]
	return after is int and steps.before(after) > 1 and (not blow or steps.lead())


## A repeated command id returns the original answer and changes nothing. A copy may overtake a command sent before it that was
## lost on the way: that one is still done when it comes.
func _execute(peer: ENetPacketPeer, message: Dictionary) -> void:
	if not _peers.has(peer):
		return
	var seat: int = _peers[peer]["seat"]
	var record: Dictionary = _seats[seat]
	var id := int(message.get("id", 0))
	var epoch := int(message.get("epoch", -1))
	if epoch != sim.epoch:
		_net.send(peer, {"t": "ack", "id": id, "ok": false, "reason": "Команда из прошлой попытки"})
		return
	if record["epoch"] != epoch:
		record["epoch"] = epoch
		record["last"] = 0
		record["acks"] = {}
	var acks: Dictionary = record["acks"]
	if acks.has(id):
		_net.send(peer, acks[id])
		return
	if id <= int(record["last"]) - KEPT:
		return
	record["last"] = maxi(id, int(record["last"]))
	var reason := _perform(seat, str(message.get("kind", "")), message.get("data", {}), int(message.get("ctl", -1)))
	var ack := {"t": "ack", "id": id, "ok": reason == "", "reason": reason}
	acks[id] = ack
	if acks.size() > 2 * KEPT: # so none is forgotten that might come again
		acks.erase(acks.keys()[0])
	_net.send(peer, ack)


func _perform(seat: int, kind: String, data: Variant, ctl: int) -> String:
	if not _valid(kind, data):
		return "Неверные данные команды"
	if kind in MASTER_KINDS:
		if seat != GM_SEAT:
			return "Это решает мастер"
		if kind in ["replay", "lobby", "checkpoint"]:
			_purge_expired()
			for record: Dictionary in _seats.values():
				record["ready"] = false
		if kind == "save":
			return "Сначала поставьте паузу" if sim.phase == "running" and not sim.paused else save_game("manual")
		if kind == "load":
			return load_game(str(data.get("slot", "")))
		return sim.game_master(kind, data)
	if kind == "ready":
		if seat == GM_SEAT or sim.phase != "lobby":
			return "Готовность отмечают герои перед началом"
		_seats[seat]["ready"] = bool(data.get("value", false))
		return ""
	if kind == "look":
		return "Облик выбирают герои" if seat == GM_SEAT else sim.set_look(seat, str(data.get("id", "")), data.get("guise"), data.get("bio"))
	if kind in ["chat", "ping"]:
		return _speak(seat, kind, data)
	if kind == "propose":
		return "Предложения присылают герои" if seat == GM_SEAT else sim.command(seat, kind, data)
	if ctl != sim.ctl_for(seat == GM_SEAT):
		return "Команда устарела"
	return sim.command(sim.gm_body if seat == GM_SEAT else seat, kind, data)


## Words and markers for the whole table, on pause and in the waiting room too.
func _speak(seat: int, kind: String, data: Dictionary) -> String:
	var record: Dictionary = _seats[seat]
	var now := Time.get_ticks_msec()
	if now - int(record.get("spoke", -10000)) < 500:
		return "Чуть помедленнее"
	var who: String = "Мастер" if seat == GM_SEAT else str(sim.actors[seat].stats["name"])
	if kind == "chat":
		var text := Proposals.clean(str(data.get("text", "")))
		if text == "":
			return "Пустое сообщение"
		sim.emit("chat", {"seat": seat, "who": who, "text": text})
	else:
		var at: Vector3 = data.get("at", Vector3.INF)
		if not at.is_finite() or at.distance_to(Vector3(9, 0, 0)) > 120.0:
			return "Сюда метку не поставить"
		sim.emit("ping", {"seat": seat, "who": who, "at": at})
	record["spoke"] = now
	return ""


# --- output ------------------------------------------------------------------

func roster() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seats := _seats.keys()
	seats.sort()
	var now := Time.get_ticks_msec()
	for seat: int in seats:
		var record: Dictionary = _seats[seat]
		var peer: Variant = record["peer"]
		var ping := 0
		if peer != null:
			ping = _way(peer)
		out.append({"seat": seat, "name": record["name"], "cls": record["cls"], "ready": record["ready"],
			"connected": peer != null, "ping": ping, "expired": record["expired"],
			"left": 0 if peer != null else maxi(0, int(reserve_seconds - (now - int(record["lost"])) / 1000.0))})
	return out


func _broadcast() -> void:
	var fresh := sim.take_events()
	for event in fresh:
		event_published.emit(event)
	var snap := _clock % C.SNAPSHOT_EVERY == 0
	var people: Array[Dictionary] = []
	var bodies: Array[Dictionary] = []
	if snap:
		people = roster()
		bodies = sim.bodies()
	var faces := sim.faces()
	var redrawn: bool = faces != _faces
	_faces = faces
	for peer: ENetPacketPeer in _peers:
		var seat: int = _peers[peer]["seat"]
		if seat == -1:
			continue
		if redrawn or not _peers[peer].has("faces"):
			_peers[peer]["faces"] = true
			_net.send(peer, {"t": "faces", "of": faces})
		# Secrets are filtered here, before anything leaves the server.
		var visible: Array = []
		for event in fresh:
			if seat == GM_SEAT or not event.has("only") or seat in event["only"]:
				var copy: Dictionary = event.duplicate()
				copy.erase("only")
				visible.append(copy)
		if not visible.is_empty():
			_net.send(peer, {"t": "events", "list": visible})
		if snap:
			var view := sim.snapshot(seat == GM_SEAT, seat, bodies)
			view["t"] = "snap"
			view["roster"] = people
			view["you"] = {"seq": _seats[seat]["applied"]}
			if seat == GM_SEAT:
				view["gm"]["saves"] = _saves.duplicate(true)
			_net.send(peer, view, false)
