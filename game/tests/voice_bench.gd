extends SceneTree
## Measures the real path from sound to intent: view-independent, no microphone. Every
## clip goes through voice.gd, its thread, the Vosk bridge and the phrase judge.
##
##   TB_CLIPS=<folder with list.json and .wav> godot --headless --path game \
##     --script res://tests/voice_bench.gd -- slice=0/4 snr=10
##
## list.json: [[file without .wav, ability or "" for talk, class, text, speaker, spells on the
## four quick keys and orders to companions who are here (may be left out)], ...].
## tools/voice/clips.py makes both out of what plan=<path> writes: everything the game listens
## for, as [[ability or "" for talk, class, text, spells and orders], ...]; plan needs no sound.
## snr=N mixes in the game's own battle sounds N decibels below the voice. live=1 feeds
## the sound at the speed of speech and measures the wait from the end of the phrase.
## mic=<sink> plays the clips into that PulseAudio sink instead, and the game listens to the
## default input device as it does at home (add --display-driver headless --audio-driver
## PulseAudio instead of --headless).
## dump=<path> writes what both recognisers heard, one JSON line per clip.
## replay=<path>.* judges such records again, to compare the rules without the sound.
## Prints one JSON line with the counts; the clips themselves are never copied anywhere.

const Voice := preload("res://voice/voice.gd")
const Sfx := preload("res://view/sfx.gd")
const Phrases := preload("res://voice/phrases.gd")
const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")
const GrimoireView := preload("res://view/grimoire_view.gd")
const C := preload("res://core/config.gd")

var _voice: Voice
var _queue := PackedVector2Array()
var _answer: Dictionary = {}
var _live := false
var _dump: FileAccess


func _option(name: String, other: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(name + "="):
			return argument.get_slice("=", 1)
	return other


func _initialize() -> void:
	if _option("plan", "") != "":
		FileAccess.open(_option("plan", ""), FileAccess.WRITE).store_string(JSON.stringify(_plan()))
		quit(0)
	elif _option("replay", "") != "":
		_replay(_option("replay", ""))
	else:
		_run()


func _replay(files: String) -> void:
	var count := {"right": 0, "refused": 0, "wrong": 0, "asked": 0, "said": 0, "talk": 0, "false": 0}
	var notes := []
	for path in files.split(","):
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			var record: Variant = JSON.parse_string(line)
			if record is Array:
				_count(count, notes, record[0], Phrases.judge(record[0][2], record[3], [], _keys(record[0])))
	print("BENCH " + JSON.stringify(count))
	for note: Array in notes:
		print("  ", note)
	quit(0)


## Every formula with the longest list of others it can meet in a real game, and the talk of
## voice_negatives.txt for every class with all its companions around.
static func _plan() -> Array:
	var out := []
	for kind: String in C.CASTERS:
		var laid: Array = GrimoireView.LAID.get(kind, [])
		var able := Grimoire.list_of(kind).filter(func(id: String) -> bool: return Grimoire.ALL[id]["shape"] != "auto")
		var orders := Abilities.ALL.keys().filter(func(id: String) -> bool: return Abilities.ALL[id]["class"] == "pet" and Abilities.ALL[id]["spell"] in able)
		for id: String in Phrases.spoken(kind, able + orders):
			var keys: Array = laid
			if id in able and id not in laid:
				var from := able.find(id)
				keys = range(Grimoire.KEYS).map(func(step: int) -> String: return able[(from + step * 3) % able.size()])
			for text: String in Phrases.entry(id)["voice"]:
				out.append([id, kind, text, keys + orders])
		for text: String in FileAccess.get_file_as_string("res://tests/voice_negatives.txt").split("\n", false):
			out.append(["", kind, text, laid + orders])
	return out


static func _keys(clip: Array) -> Array:
	return clip[5] if clip.size() > 5 else []


func _count(count: Dictionary, notes: Array, clip: Array, verdict: Dictionary) -> void:
	var got: String = verdict.get("id", "")
	if clip[1] != "":
		count["said"] += 1
		count["right" if got == clip[1] else ("wrong" if got != "" else ("asked" if verdict["verdict"] == "choose" else "refused"))] += 1
	else:
		count["talk"] += 1
		count["false"] += int(got != "")
	if got != clip[1]:
		notes.append([clip[0], clip[3], verdict["verdict"] + " " + got, verdict.get("text", "")])


static func _samples(path: String) -> Array:
	var bytes := FileAccess.get_file_as_bytes(path)
	var rate := bytes.decode_u32(24)
	var channels := bytes.decode_u16(22)
	var at := 12
	while bytes.slice(at, at + 4).get_string_from_ascii() != "data":
		at += 8 + bytes.decode_u32(at + 4)
	var out := PackedFloat32Array()
	for i in range(at + 8, bytes.size() - 1, 2 * channels):
		out.append(bytes.decode_s16(i) / 32768.0)
	return [out, rate]


static func _loud(samples: PackedFloat32Array) -> float:
	var sum := 0.0
	for value in samples:
		sum += value * value
	return sqrt(sum / maxf(1.0, samples.size()))


## Blows, spells and falling cargo one after another, as they come out of the speakers.
func _battle(length: int, rate: int, sounds: Array, random: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(length)
	var at := 0
	while at < length:
		var stream: AudioStreamWAV = sounds[random.randi() % sounds.size()]
		var step := float(stream.mix_rate) / rate
		var count := stream.data.size() / 2
		for i in range(0, length - at):
			var from := int(i * step)
			if from >= count:
				break
			out[at + i] += stream.data.decode_s16(from * 2) / 32768.0
		at += random.randi_range(rate / 6, rate / 2)
	return out


func _run() -> void:
	await process_frame
	var folder := OS.get_environment("TB_CLIPS")
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("list.json")))
	var part := _option("slice", "0/1").split("/")
	if _option("dump", "") != "":
		_dump = FileAccess.open("%s.%s" % [_option("dump", ""), part[0]], FileAccess.WRITE)
	var snr := float(_option("snr", "0"))
	_live = _option("live", "") != ""
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var sfx := Sfx.new()
	root.add_child(sfx)
	var sounds: Array = sfx._streams.values()
	_voice = Voice.new()
	var sink := _option("mic", "")
	if sink == "":
		_voice.source = _pull
		_voice.rate = 24000.0
	else:
		print("driver %s, devices %s, %d Hz" % [AudioServer.get_driver_name(), Voice.devices(), AudioServer.get_input_mix_rate()])
	_voice.decided.connect(func(_id: int, verdict: Dictionary) -> void: _answer = verdict)
	root.add_child(_voice)
	var began := Time.get_ticks_msec()
	_voice.start()
	while _voice.state == "starting":
		await process_frame
	if _voice.state != "ready":
		printerr("FAIL " + _voice.fault)
		quit(1)
		return
	var opened := Time.get_ticks_msec() - began
	if sink != "":
		print("input %d Hz" % AudioServer.get_input_mix_rate())
	var count := {"right": 0, "refused": 0, "wrong": 0, "asked": 0, "said": 0, "talk": 0, "false": 0}
	var notes := []
	var waits := []
	for index in range(int(part[0]), list.size(), int(part[1])):
		var clip: Array = list[index]
		if sink != "":
			_voice.prepare(clip[2], _keys(clip))
			await create_timer(0.4).timeout
			_answer = {}
			var player := OS.create_process("paplay", ["--device=" + sink, folder.path_join(str(clip[0]) + ".wav")])
			_voice.listen()
			while OS.is_process_running(player):
				await process_frame
			_voice.finish()
			while _answer.is_empty():
				await process_frame
			waits.append(_voice.measured["wait"])
			_count(count, notes, clip, _answer)
			continue
		var sound := _samples(folder.path_join(str(clip[0]) + ".wav"))
		var samples: PackedFloat32Array = sound[0]
		if int(sound[1]) != int(_voice.rate):
			_voice.rate = sound[1]
			_voice._kind = ""
		_voice.prepare(clip[2], _keys(clip))
		var lead := int(_voice.rate * 0.25)
		var frames := PackedVector2Array()
		frames.resize(lead + samples.size() + int(_voice.rate * 0.05))
		var noise := PackedFloat32Array()
		var scale := 0.0
		if snr > 0.0:
			noise = _battle(frames.size(), int(_voice.rate), sounds, random)
			scale = _loud(samples) / pow(10.0, snr / 20.0) / maxf(_loud(noise), 0.0001)
		for i in frames.size():
			var value := samples[i - lead] if i >= lead and i - lead < samples.size() else 0.0
			if scale > 0.0:
				value += noise[i] * scale
			frames[i] = Vector2(value, value)
		_answer = {}
		_voice.listen()
		_queue = frames
		while not _queue.is_empty():
			await process_frame
		_voice.finish()
		while _answer.is_empty():
			await process_frame
		waits.append(_voice.measured["wait"])
		var got: String = _answer.get("id", "")
		if _dump != null:
			_dump.store_line(JSON.stringify([clip, got, _answer["verdict"], _voice.raw]))
		_count(count, notes, clip, _answer)
	waits.sort()
	count["wait_p50"] = waits[waits.size() / 2]
	count["wait_p95"] = waits[int(waits.size() * 0.95)]
	count["opened_ms"] = opened
	count["notes"] = notes
	print("BENCH " + JSON.stringify(count))
	_voice.stop()
	quit(0)


func _pull() -> PackedVector2Array:
	if _queue.is_empty() or (not _live and _voice._waiting > _voice.rate):
		return PackedVector2Array([Vector2.ZERO]) if _live else _silence()
	var portion := int(_voice.rate * (root.get_process_delta_time() if _live else 0.1))
	var out := _queue.slice(0, portion)
	_queue = _queue.slice(portion)
	return out


func _silence() -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(16)
	return out
