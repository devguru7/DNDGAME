extends Node
## Microphone and speech recognition of one player. It never decides what the hero does:
## it answers "this phrase was said for request number N", and view/spoken.gd does the rest.
## Sound is read straight from the input device, so it is never mixed into the speakers;
## it lives in memory until the phrase ends and is neither stored nor sent.
##
## The recogniser belongs to one background thread. Without the voice folder, a device or
## the permission to use it the state says why, and the game goes on with keys.

const Phrases := preload("res://voice/phrases.gd")

signal guessed(id: int, abilities: Array) # while speaking
signal decided(id: int, verdict: Dictionary) # once for every request that was not dropped
signal state_changed

const PREROLL := 0.3 # seconds kept from before the key went down
const TAIL := 0.12 # and after it came up: fingers are quicker than words
const LONGEST := 7.0 # seconds of one phrase
const QUIET := 40 # thousandths of full scale: below this nothing was said
const LOST_AFTER := 2.0 # seconds without sound mean that the device is gone

static var current: Node # the player's own, made by main.gd; none on a server or in a bot

var kit := "" # the folder with the recogniser
var maker: Callable # checks replace the recogniser
var source: Callable # and the microphone: -> PackedVector2Array
var rate := 0.0 # of the replaced microphone

var state := "off" # off, starting, ready, failed
var fault := "" # why not ready, for the player
var level := 0.0 # loudness of the last moment, 0..1
var gain := 1.0
var auto := false # the end of the phrase ends the request
var reserved := false # a trial in the settings listens for a class of its own
var measured := {} # {"wait": ms from the end of the request to the answer}
var raw: Dictionary = {} # what both recognisers wrote last; stays in memory, for tests/voice_bench.gd

var _thread: Thread
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _jobs: Array = [] # [what, request, ...]
var _waiting := 0 # frames sent to the thread and not heard yet
var _kind := ""
var _book: Array = []
var _next := 0
var _request := 0 # the open one, 0 when nobody speaks
var _stage := 0 # of the open request: 1 listening, 2 the last sounds, 3 waiting for the answer
var _between: Array = []
var _seconds := 0.0
var _tail := 0.0 # > 0 while the last sounds after the key are collected
var _ended_at := 0
var _before: Array[PackedVector2Array] = []
var _before_frames := 0
var _device_on := false
var _silent_for := 0.0


static func find_kit() -> String:
	var places := [OS.get_environment("TB_VOICE_KIT"), OS.get_executable_path().get_base_dir().path_join("voice")]
	if OS.has_feature("editor"):
		places.append(ProjectSettings.globalize_path("res://").path_join("../dist/voice/%s/voice" % OS.get_name().to_lower()).simplify_path())
	for place: String in places:
		if place != "" and FileAccess.file_exists(place.path_join("voice.gdextension")):
			return place
	return ""


func start(device := "Default") -> void:
	if state in ["starting", "ready"]:
		choose_device(device)
		return
	fault = ""
	if not maker.is_valid():
		kit = find_kit()
		if kit == "":
			_fail("Нет папки voice рядом с игрой: распакуйте архив целиком")
			return
		if not ClassDB.class_exists("ThirdBellVoice"):
			var loaded := GDExtensionManager.load_extension(kit.path_join("voice.gdextension"))
			if loaded != GDExtensionManager.LOAD_STATUS_OK or not ClassDB.class_exists("ThirdBellVoice"):
				_fail("Модуль распознавания не загрузился (код %d)" % loaded)
				return
	if not source.is_valid() and not _open_device(device):
		return
	_set_state("starting")
	_thread = Thread.new()
	_thread.start(_work)
	_send(["open", 0])
	if _kind != "":
		_prepare()


func stop() -> void:
	drop()
	if _thread != null:
		_send(["quit", 0])
		_thread.wait_to_finish()
		_thread = null
	_jobs.clear()
	_waiting = 0
	_close_device()
	level = 0.0
	if state != "off":
		_set_state("off")


func _exit_tree() -> void:
	stop()
	if current == self:
		current = null


## Which formulas to listen for. Changes with the hero and with the spells on the quick keys.
func prepare(kind: String, book: Array = []) -> void:
	if kind == _kind and book == _book:
		return
	drop()
	_kind = kind
	_book = book.duplicate()
	if _thread != null:
		_prepare()


func _prepare() -> void:
	_send(["prepare", 0, _kind, _rate(), _book])


func _rate() -> float:
	return rate if source.is_valid() else AudioServer.get_input_mix_rate()


## Opens a request; returns its number, or 0 when nobody listens.
func listen(between: Array = []) -> int:
	if state != "ready":
		return 0
	drop()
	_next += 1
	_request = _next
	_between = between
	_seconds = 0.0
	_stage = 1
	_send(["begin", _request])
	for piece in _before:
		_hear(piece)
	return _request


## The key is up: the phrase is over.
func finish() -> void:
	if listening():
		_ended_at = Time.get_ticks_msec()
		_stage = 2
		_tail = TAIL


## Forgets the open request: its answer never comes.
func drop() -> void:
	if _request != 0:
		_send(["drop", _request])
	_request = 0
	_stage = 0


func listening() -> bool:
	return _request != 0 and _stage == 1


func _close() -> void:
	_send(["end", _request])
	_stage = 3


func _set_state(name: String) -> void:
	state = name
	state_changed.emit()


func _fail(text: String) -> void:
	stop()
	fault = text
	print("Голос: ", text)
	_set_state("failed")


# --- the microphone ----------------------------------------------------------

static func devices() -> PackedStringArray:
	return AudioServer.get_input_device_list()


func _open_device(device: String) -> bool:
	AudioServer.input_device = device if device in devices() else "Default"
	if AudioServer.set_input_device_active(true) != OK:
		_fail("Микрофон не открылся. Проверьте, что он подключён и разрешён в параметрах системы")
		return false
	_device_on = true
	_silent_for = 0.0
	return true


func _close_device() -> void:
	if _device_on:
		AudioServer.set_input_device_active(false)
	_device_on = false
	_before.clear()
	_before_frames = 0


func choose_device(device: String) -> void:
	if source.is_valid() or (_device_on and device == AudioServer.input_device):
		return
	drop()
	_close_device()
	if _open_device(device) and _kind != "" and _thread != null:
		_prepare() # another device may have another sampling rate


func _process(delta: float) -> void:
	if state not in ["starting", "ready"]:
		return
	var frames := PackedVector2Array()
	if source.is_valid():
		frames = source.call()
	else:
		var ready := AudioServer.get_input_frames_available()
		if ready > 0:
			frames = AudioServer.get_input_frames(ready)
	if frames.is_empty():
		_silent_for += delta
		if _silent_for > LOST_AFTER and _device_on:
			_reopen()
	else:
		_silent_for = 0.0
		if fault != "":
			fault = ""
			state_changed.emit()
		if _stage in [1, 2]:
			_hear(frames)
		else:
			_remember(frames)
	level = maxf(0.0, level - delta * 2.0)
	_seconds += delta
	if _stage == 2:
		_tail -= delta
		if _tail <= 0.0:
			_close()
	elif _stage == 1 and _seconds > LONGEST:
		finish()


## The headset was unplugged or the computer slept: try again, with any device.
func _reopen() -> void:
	drop()
	_close_device()
	if _open_device(AudioServer.input_device):
		fault = "Микрофон не передаёт звук"
		state_changed.emit()
		if _kind != "":
			_prepare()


func _remember(frames: PackedVector2Array) -> void:
	_before.append(frames)
	_before_frames += frames.size()
	while _before.size() > 1 and _before_frames - _before[0].size() > _rate() * PREROLL:
		_before_frames -= _before.pop_front().size()
	_loudness(frames)


func _loudness(frames: PackedVector2Array) -> void:
	for i in range(0, frames.size(), 16): # enough for a lamp
		level = maxf(level, minf(1.0, absf(frames[i].x + frames[i].y) * 0.5 * gain))


func _hear(frames: PackedVector2Array) -> void:
	_loudness(frames)
	if _waiting > _rate() * 3.0: # the computer cannot keep up: better no spell than a late one
		var id := _request
		drop()
		_answer(id, {"verdict": "none", "why": "late", "text": ""})
		return
	_lock.lock()
	_waiting += frames.size()
	_lock.unlock()
	_send(["sound", _request, frames, gain])


# --- answers, in the main thread ----------------------------------------------

func _opened(error: String) -> void:
	if _thread == null:
		return
	if error == "":
		_set_state("ready")
	else:
		_fail("Распознавание не запустилось: " + error)


func _partial(id: int, text: String, over: bool) -> void:
	if id != _request:
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Array:
		guessed.emit(id, Phrases.guess(_kind, parsed, _book))
	if over and auto and _stage == 1:
		_ended_at = Time.get_ticks_msec()
		_close()


func _heard(id: int, text: String, peak: int) -> void:
	if id != _request:
		return
	_request = 0
	_stage = 0
	var parsed: Variant = JSON.parse_string(text)
	raw = parsed if parsed is Dictionary else {}
	var verdict := Phrases.judge(_kind, raw, _between, _book)
	if peak < QUIET:
		verdict = {"verdict": "none", "why": "silence", "text": ""}
	_answer(id, verdict)


func _answer(id: int, verdict: Dictionary) -> void:
	measured = {"wait": Time.get_ticks_msec() - _ended_at}
	decided.emit(id, verdict)


# --- the thread ----------------------------------------------------------------

func _send(job: Array) -> void:
	if _thread == null and job[0] != "open":
		return
	_lock.lock()
	_jobs.append(job)
	_lock.unlock()
	_wake.post()


func _work() -> void:
	var engine: Object = null
	var request := 0
	var peak := 0
	while true:
		_wake.wait()
		_lock.lock()
		var job: Array = _jobs.pop_front() if not _jobs.is_empty() else ["none", 0]
		_lock.unlock()
		match job[0]:
			"quit":
				return
			"open":
				var error := ""
				if maker.is_valid():
					engine = maker.call()
				else:
					engine = ClassDB.instantiate("ThirdBellVoice")
					error = engine.open(kit.path_join("libvosk.dll" if OS.get_name() == "Windows" else "libvosk.so"), kit.path_join("model"))
				_opened.call_deferred(error)
			"prepare":
				var knows := func(word: String) -> bool: return engine.knows(word) != ""
				var problem: String = engine.configure(JSON.stringify(Phrases.grammar(job[2], knows, job[4])), float(job[3]))
				if problem != "":
					_opened.call_deferred(problem)
				request = 0
			"begin":
				engine.reset()
				request = job[1]
				peak = 0
			"sound":
				if job[1] == request and request != 0:
					var answer: PackedStringArray = str(engine.feed((job[2] as PackedVector2Array).to_byte_array(), job[3])).split(" ")
					peak = maxi(peak, int(answer[0]))
					_partial.call_deferred(request, engine.partial(), answer.size() > 1 and answer[1] == "1")
				_lock.lock()
				_waiting -= job[2].size()
				_lock.unlock()
			"end":
				if job[1] == request and request != 0:
					_heard.call_deferred(request, engine.finish(), peak)
				request = 0
			"drop":
				if job[1] == request:
					engine.reset()
					request = 0
