extends "res://tests/test_view.gd"
## Spoken magic without a microphone: the table of abilities, the meaning of phrases, the
## recogniser's thread, and a real client window where a formula and a key do the same.
## The recogniser is replaced by one that "hears" the prepared text; accuracy on sound is
## measured separately by tests/voice_bench.gd.

const Abilities := preload("res://core/abilities.gd")
const Phrases := preload("res://voice/phrases.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Voice := preload("res://voice/voice.gd")
const Settings := preload("res://view/settings.gd")
const VoicePanel := preload("res://view/voice_panel.gd")
const Powers := preload("res://sim/powers.gd")
const Following := preload("res://sim/pets.gd")


class Ear extends RefCounted:
	static var formula := "" # what the narrow recogniser hears
	static var speech := "" # and the open one
	static var conf := 1.0
	static var over := false
	static var slow := 0 # ms per piece of sound
	static var fed := 0
	static var threads := {}
	var _any := false

	func knows(word: String) -> String:
		return "" if word in ["взорвись", "стелись", "затянитесь", "лечащее"] else "yes"

	func configure(_grammar: String, _rate: float) -> String:
		return ""

	func reset() -> String:
		_any = false
		return ""

	func feed(bytes: PackedByteArray, _gain: float) -> String:
		threads[OS.get_thread_caller_id()] = true
		_any = true
		fed += bytes.size()
		if slow > 0:
			OS.delay_msec(slow)
		return "700 %d" % int(over)

	func partial() -> String:
		return JSON.stringify([{"partial": formula if _any else ""}])

	func finish() -> String:
		var words := Array(formula.split(" ", false)).map(func(word: String) -> Dictionary: return {"word": word, "conf": conf})
		return JSON.stringify({"formula": [{"text": formula, "result": words}], "speech": [{"text": speech if speech != "" else formula}]})


var _voice: Voice
var _heard: Array = []
var _answers: Array = []


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	_phrases()
	_book()
	await _thread()
	await _window()


func _table() -> void:
	t.check(Abilities.faults().is_empty(), "the table of abilities is sound: %s" % [Abilities.faults()])
	for kind: String in C.HEROES:
		var keys := Abilities.of(kind).map(func(id: String) -> int: return Abilities.ALL[id]["key"])
		for key in 5:
			t.check(key in keys, "%s: key %d has a name" % [kind, key])
	var broken := Abilities.ALL.duplicate(true)
	broken["copy"] = {"class": "wizard", "key": 1, "name": "Х", "aim": "foe", "voice": ["ОГНЕННЫЙ ШАР!", "Ещё"], "heard": []}
	t.check(Abilities.faults(broken).size() == 3, "a clash of keys, a clash of phrases and a missing description are noticed: %s" % [Abilities.faults(broken)])
	t.groups_done += 1


static func _said(text: String, speech := "", conf := 1.0) -> Dictionary:
	return {"formula": [{"text": text, "result": [{"conf": conf}]}], "speech": [{"text": speech if speech != "" else text}]}


func _phrases() -> void:
	for kind: String in C.CASTERS:
		for id: String in Abilities.spoken(kind):
			for phrase: String in Abilities.ALL[id]["voice"] + Abilities.ALL[id]["heard"]:
				var said := phrase.to_upper().replace(",", " , ") + "!"
				t.check(Phrases.judge(kind, _said(said)).get("id", "") == id, "%s: «%s» means %s" % [kind, phrase, id])
	for ear: String in ["Огненный шар", "огненный  ШАР", "огнённый шар"]:
		t.check(Phrases.judge("wizard", _said(ear)).get("id", "") == "fireball", "spelling does not matter: " + ear)
	var half := Phrases.judge("wizard", _said("огненный"))
	t.check(half["verdict"] == "choose" and half["ids"] == ["fire_bolt", "fireball"], "an unfinished formula offers both spells: %s" % half)
	t.check(Phrases.judge("wizard", _said("шар"))["verdict"] == "none" and Phrases.judge("wizard", _said("шар"), ["fire_bolt", "fireball"]).get("id", "") == "fireball", "one word is enough only while choosing")
	t.check(Phrases.judge("priest", _said("щит"))["verdict"] == "none" and Phrases.judge("priest", _said("щит веры")).get("id", "") == "shield_of_faith" \
		and Phrases.judge("wizard", _said("щит")).get("id", "") == "shield" and Phrases.judge("wizard", _said("щит веры"))["verdict"] == "none", "«Щит» and «Щит веры» are different phrases")
	t.check(Phrases.judge("wizard", _said("священное пламя"))["verdict"] == "none", "a wizard has no prayers")
	# «Щит веры» of a friend holds the whole «Щит» of a wizard: the narrow recogniser has to
	# know the longer phrase, or it hears the short one.
	for kind: String in C.CASTERS:
		var grammar := Phrases.grammar(kind)
		for id: String in Abilities.spoken(kind):
			for phrase: String in Abilities.ALL[id]["voice"]:
				var mine := Array(Abilities.normal(phrase).split(" "))
				for other: String in Abilities.ALL:
					for foreign: String in Abilities.ALL[other].get("voice", []):
						var words := Array(Abilities.normal(foreign).split(" "))
						if Abilities.ALL[other]["class"] != kind and words.size() > mine.size() and mine.all(func(word: String) -> bool: return word in words):
							t.check(foreign.to_lower().replace(",", "") in grammar, "%s: «%s» would be heard as «%s»" % [kind, foreign, phrase])
	t.check(Phrases.judge("wizard", _said("отмена"))["verdict"] == "cancel", "a word takes it back")
	t.check(Phrases.judge("wizard", _said("огненный шар", "", 0.3))["why"] == "unsure", "a doubtful phrase is not a spell")
	t.check(Phrases.judge("wizard", {})["why"] == "silence" and Phrases.judge("wizard", {"formula": [], "speech": [null, 7]})["why"] == "silence", "nothing heard, nothing cast")
	# What the narrow recogniser may write and what the open one hears at the same time.
	var talk := [["не огненный шар", "не кидай огненный шар"], ["огненный шар", "не кидай огненный шар"], ["как туманный шаг", "как сказать туманный шаг"],
		["туманный шаг", "как сказать туманный шаг"], ["у меня нет огненный шар", "у меня нет огненного шара"], ["огненный шар", "у меня нет огненного шара"],
		["огненный шар", "давай кидай огненный шар сюда"], ["щит", "держи щит повыше"], ["ледяная полоса", "там была ледяная полоса"], ["огненный [unk]", "огненный дракон"],
		["[unk] шар", "воздушный шар"], ["туман", "туман рассеялся"], ["стрелы", "стрелы кончились"], ["огненный снаряд огненный шар", "огненный снаряд огненный шар"],
		["щит веры", "без щита веры"], ["огненный шар", "не огненный шар"], ["щит", "нет щит"], ["не туманный шаг", "туманный шаг"], ["волшебная", "волшебная страна"], ["огненный снаряд", "а потом он бросил огненный снаряд"], ["[unk]", "лестница скользкая"], ["мастер урон", "мастер убей стража"]]
	for pair: Array in talk:
		var verdict := Phrases.judge("wizard", _said(pair[0], pair[1]))
		t.check(verdict["verdict"] == "none", "talk is not magic: «%s» %s" % [pair[1], verdict])
	var candle := _said("пламя взорвите", "пламя свечи дрожит")
	t.check(Phrases.judge("wizard", candle).get("id", "") == "fireball", "a doubtful open sentence does not veto a formula")
	candle["speech"][0]["result"] = [{"conf": 1.0}, {"conf": 1.0}, {"conf": 1.0}]
	t.check(Phrases.judge("wizard", candle)["verdict"] == "none", "a certain one does: a trembling candle is not a fireball")
	t.check(Phrases.judge("wizard", _said("[unk] искра лети", "в искра лети")).get("id", "") == "fire_bolt" and Phrases.judge("wizard", _said("огненный шар [unk]", "огненный шар")).get("id", "") == "fireball",
		"a clang of swords beside the formula is not a word")
	t.check(Phrases.judge("wizard", _said("[unk] искра лети", "маленькая искра лети"))["verdict"] == "none" and Phrases.judge("wizard", _said("искра [unk] лети", "искра лети"))["verdict"] == "none",
		"a real word beside it, or a sound inside it, is another phrase")
	var doubt := _said("свет порази", "нет порази")
	doubt["speech"][0]["result"] = [{"word": "нет", "conf": 0.45}, {"word": "порази", "conf": 0.5}]
	t.check(Phrases.judge("priest", doubt).get("id", "") == "sacred_flame", "a «no» the recogniser itself doubts is not a refusal")
	doubt["speech"][0]["result"][0]["conf"] = 0.8
	t.check(Phrases.judge("priest", doubt)["why"] == "refusal" and Phrases.judge("priest", _said("не свет порази", "свет порази"))["why"] == "refusal", "a clear one is")
	# «Не трать гипнотический узор» in a loud battle: neither ear catches the «не», but one
	# of them hears that somebody was speaking before the formula. Times as recorded.
	var lost := {"formula": [{"text": "гипнотический узор", "result": [{"word": "гипнотический", "conf": 1.0, "start": 5.32, "end": 6.28}, {"word": "узор", "conf": 1.0, "start": 6.28, "end": 6.67}]}],
		"speech": [{"text": "нейтраль гипнотические взор", "result": [{"word": "нейтраль", "conf": 0.49, "start": 4.81, "end": 5.32}, {"word": "гипнотические", "conf": 0.89, "start": 5.32, "end": 6.28}, {"word": "взор", "conf": 0.86, "start": 6.34, "end": 6.67}]}]}
	t.check(Phrases.judge("bard", lost)["why"] == "other", "half a second of speech before the formula makes it another phrase")
	lost["speech"][0]["result"][0]["start"] = 5.2
	t.check(Phrases.judge("bard", lost).get("id", "") == "hypnotic_pattern", "a breath before it does not")
	for text: String in (FileAccess.get_file_as_string("res://tests/voice_negatives.txt").split("\n", false)):
		for kind: String in C.CASTERS:
			t.check(Phrases.judge(kind, _said(text))["verdict"] == "none", "%s: «%s» does nothing" % [kind, text])
	var grammar := Phrases.grammar("wizard", func(word: String) -> bool: return word != "взорвись")
	t.check("огненный шар" in grammar and "лёд стели" in grammar and "пламя взорвись" not in grammar and "[unk]" in grammar and "не" in grammar, "words missing from the dictionary are left out")
	t.check(Phrases.guess("wizard", [{"partial": "огненный"}]).size() == 2 and Phrases.guess("wizard", [{"partial": "туманный шаг"}]) == ["misty_step"] and Phrases.guess("wizard", [{"partial": "туманный"}]).is_empty(), "the page answers before the end")
	t.groups_done += 1


## The book: only what lies on the quick keys is a formula, the rest is known and refused.
func _book() -> void:
	for kind: String in Grimoire.ROOM:
		var able := Grimoire.list_of(kind).filter(func(id: String) -> bool: return Grimoire.ALL[id]["shape"] != "auto")
		for id: String in able:
			for phrase: String in Phrases._ways(id):
				var said := _said(phrase.replace(",", " , ") + "!")
				t.check(Phrases.judge(kind, said, [], [id]).get("id", "") == id, "%s: «%s» means %s" % [kind, phrase, id])
				var closed := Phrases.judge(kind, said)
				t.check(closed["verdict"] == "none" and closed["why"] == "closed" and closed["text"] == Grimoire.ALL[id]["name"], "%s: without a key «%s» is only named: %s" % [kind, phrase, closed])
				if kind == "wizard" or id not in Grimoire.list_of("wizard"):
					t.check(Phrases.judge("fighter" if kind != "wizard" else "priest", said)["verdict"] == "none", "and to another it is nothing")
		var twins := {} # any four together: no two of them, and nothing of the class, share a phrase
		for id: String in Phrases.spoken(kind, able):
			for phrase: String in Phrases._ways(id):
				twins.get_or_add(Abilities.normal(phrase), []).append(id)
		t.check(twins.values().all(func(ids: Array) -> bool: return ids.size() == 1), "%s: one phrase, one spell: %s" % [kind, twins.values().filter(func(ids: Array) -> bool: return ids.size() > 1)])
		able += Abilities.ALL.keys().filter(func(id: String) -> bool: return Abilities.ALL[id]["class"] == "pet" and Abilities.ALL[id]["spell"] in able) # with everybody who may come at a call
		var one_each := {}
		for id: String in Phrases.spoken(kind, able):
			for phrase: String in Phrases._ways(id):
				one_each.get_or_add(Abilities.normal(phrase), []).append(id)
				if Abilities.ALL.get(id, {}).get("class", "") == "pet":
					t.check(Phrases.judge(kind, _said(phrase), [], able).get("id", "") == id and Phrases.judge(kind, _said(phrase))["verdict"] == "none", "%s: «%s» is an order to whoever is here, and nothing without him" % [kind, phrase])
		t.check(one_each.values().all(func(ids: Array) -> bool: return ids.size() == 1), "%s: one order, one phrase: %s" % [kind, one_each.values().filter(func(ids: Array) -> bool: return ids.size() > 1)])
		for text: String in FileAccess.get_file_as_string("res://tests/voice_negatives.txt").split("\n", false):
			t.check(Phrases.judge(kind, _said(text), [], able)["verdict"] == "none", "%s with the whole book: «%s» does nothing" % [kind, text])
	# In a loud battle «Мёртвые, взять» was once heard as «Мёртвые, ждать»: two orders to the same
	# companion that begin alike may not rhyme.
	var orders := Abilities.ALL.keys().filter(func(id: String) -> bool: return Abilities.ALL[id]["class"] == "pet")
	for id: String in orders:
		for other: String in orders:
			if id != other and Abilities.ALL[id]["spell"] == Abilities.ALL[other]["spell"]:
				for phrase: String in Abilities.ALL[id]["voice"]:
					for rival: String in Abilities.ALL[other]["voice"]:
						if phrase.get_slice(",", 0) == rival.get_slice(",", 0):
							t.check(_tail(phrase).length() < 2 or _tail(phrase) != _tail(rival), "«%s» and «%s» do not rhyme" % [phrase, rival])
	# Talk that was heard as an order is known as talk, but only while there is somebody to order.
	for pair: Array in [["dead_stay", "мертвецы на месте"], ["dead_heel", "мертвецы ко мне лезут"], ["familiar_attack", "дух отвлёкся"], ["familiar_attack", "дух захватывает"]]:
		t.check(pair[1] in Phrases.grammar("wizard", Callable(), [pair[0]]) and pair[1] not in Phrases.grammar("wizard"), "«%s» is talk, not an order" % pair[1])
	for id: String in Grimoire.ALL:
		for phrase: String in Phrases._ways(id):
			t.check(not Array(Abilities.normal(phrase).split(" ")).any(func(word: String) -> bool: return word in Phrases.NOT), "%s: «%s» has no «не» in it" % [id, phrase])
	var pair := ["jump", "grease"]
	t.check(Phrases.starts("wizard", ["jump", "expeditious_retreat"]).get("ноги", []) == ["jump", "expeditious_retreat"] and Phrases.starts("wizard", pair).get("ноги", []).is_empty(), "two formulas that begin alike offer a choice")
	t.check(Phrases.judge("wizard", _said("ноги"), [], ["jump", "expeditious_retreat"])["verdict"] == "choose" and Phrases.judge("wizard", _said("прыгайте"), ["jump", "expeditious_retreat"], ["jump", "expeditious_retreat"]).get("id", "") == "jump", "and the second word is enough to make it")
	var grammar := Phrases.grammar("wizard", Callable(), ["web"])
	t.check("нити свяжите" in grammar and "молния ударь" in grammar and grammar.size() < 700, "the narrow recogniser knows them all: %d phrases" % grammar.size())
	t.groups_done += 1


## How a phrase ends for the ear, from its last vowel: «взять» and «ждать» both end in «ать».
static func _tail(phrase: String) -> String:
	var heard := Abilities.normal(phrase).replace("я", "а").replace("ю", "у")
	var from := heard.length() - 1
	while from > 0 and heard[from] not in "аеиоуыэ":
		from -= 1
	return heard.substr(from)


func _listener() -> Voice:
	var voice := Voice.new()
	voice.maker = func() -> Object: return Ear.new()
	voice.rate = 16000.0
	voice.source = func() -> PackedVector2Array:
		var out := PackedVector2Array()
		out.resize(260)
		out.fill(Vector2(0.3, 0.3))
		return out
	t.root.add_child(voice)
	voice.prepare("wizard")
	voice.start()
	return voice


func _thread() -> void:
	Ear.formula = "огненный шар"
	Ear.speech = ""
	var voice := _listener()
	voice.decided.connect(func(id: int, verdict: Dictionary) -> void: _answers.append([id, verdict]))
	t.check(await _until(func() -> bool: return voice.state == "ready"), "the recogniser starts in the background: %s %s" % [voice.state, voice.fault])
	var id := voice.listen()
	await _frames(20)
	t.check(id > 0 and _answers.is_empty() and voice.listening(), "nothing is decided while the key is down")
	voice.finish()
	t.check(await _until(func() -> bool: return _answers.size() > 0) and _answers[0][0] == id and _answers[0][1].get("id", "") == "fireball", "one phrase, one answer: %s" % [_answers])
	await _frames(20)
	t.check(_answers.size() == 1 and not Ear.threads.has(OS.get_main_thread_id()), "the sound is worked on outside the main thread")
	_answers.clear()
	id = voice.listen()
	await _frames(5)
	voice.finish()
	voice.drop()
	await _frames(30)
	t.check(_answers.is_empty(), "a dropped phrase is never answered")
	id = voice.listen()
	await _frames(3)
	var newer := voice.listen() # a second request replaces the first
	await _frames(3)
	voice.finish()
	await _until(func() -> bool: return _answers.size() > 0)
	await _frames(20)
	t.check(_answers.size() == 1 and _answers[0][0] == newer and newer != id, "only the last request is answered")
	_answers.clear()
	voice.auto = true
	Ear.over = true
	voice.listen()
	t.check(await _until(func() -> bool: return _answers.size() == 1), "the end of the phrase is noticed without the key")
	Ear.over = false
	voice.auto = false
	_answers.clear()
	Ear.slow = 120 # a computer too slow to listen
	voice.rate = 4000.0
	voice.listen()
	t.check(await _until(func() -> bool: return _answers.size() > 0, 400) and _answers[0][1].get("why", "") == "late", "a slow computer gives no late spell: %s" % [_answers])
	Ear.slow = 0
	_answers.clear()
	voice.stop()
	t.check(voice.state == "off" and voice.listen() == 0, "a closed microphone takes no requests")
	voice.start()
	t.check(await _until(func() -> bool: return voice.state == "ready"), "and it can be opened again")
	voice.maker = Callable()
	voice.stop()
	OS.set_environment("TB_VOICE_KIT", "/nowhere")
	if Voice.find_kit() == "":
		voice.start()
		t.check(voice.state == "failed" and voice.fault.contains("voice"), "without the folder the player reads why: " + voice.fault)
	voice.queue_free()
	await _frames(2)
	t.groups_done += 1


func _down(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	_view._unhandled_input(event)


func _mouse(button: MouseButton, pressed := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	_view._unhandled_input(event)


## Holds the magic key, "says" the phrase and lets go.
func _say(formula: String, speech := "", wait := 30) -> void:
	Ear.formula = formula
	Ear.speech = speech
	_down(KEY_CTRL)
	await _frames(6)
	_down(KEY_CTRL, false)
	await _frames(wait)


func _kinds(kind: String) -> Array:
	return _heard.filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _rest(actor: Node) -> void:
	actor.attack_ready_at = 0
	actor.bonus_ready_at = 0
	actor.slot_lock_until = 0
	actor.slots = Stocks.SLOTS.duplicate()


## The reference scene: the rope, the cargo and the guard, with the same dice every time.
func _rope(act: Callable, guard_at: Vector3) -> Array:
	var sim: Node = _server.sim
	sim.game_master("replay", {})
	sim.brains.clear()
	var seat: int = _client.seat
	_put(100, guard_at, Vector3(9, 0, 9))
	_put(seat, Vector3(4.5, 0, 3.5), C.ROPE_POINT)
	await _frames(15)
	await _point_at(C.ROPE_POINT)
	_heard.clear()
	sim.dice._queue.clear()
	sim.dice.script_faces([4, 1, 1, 3, 4, 5, 7])
	await act.call()
	await _frames(70)
	sim.dice._queue.clear()
	var story := []
	for event: Dictionary in _heard:
		if event["kind"] in ["attack", "rope_cut", "cargo_hit"]:
			var data: Dictionary = event["data"].duplicate(true)
			data.erase("hit_at")
			story.append([event["kind"], data])
	return [story, sim.actors[100].hp]


## Every lesson of the practice yard, by voice for spells and by the usual commands otherwise.
func _yard(kinds: Array) -> void:
	Settings.path = "user://settings-test-voice-%d.cfg" % OS.get_process_id()
	var main: Node = Main.new()
	t.root.add_child(main)
	await _frames(2)
	var voice: Voice = Voice.current
	voice.maker = func() -> Object: return Ear.new()
	voice.rate = 16000.0
	voice.source = func() -> PackedVector2Array: return PackedVector2Array([Vector2(0.3, 0.3), Vector2(0.3, 0.3)])
	voice.start()
	for kind: String in kinds:
		main.practice(kind, "")
		_view = main._screen
		_client = main.client
		var yard: Node = _view.practice
		t.check(await _until(func() -> bool: return _client.snap.get("phase", "") == "running" and _view.figures.has(100) and _view.figures.has(4)), kind + ": the practice yard opens by itself")
		var sim: Node = main.server.sim
		await _frames(20)
		t.check(yard.text().contains("1 из") and _view._hud._objective.text == yard.text(), "the first lesson is on the screen: " + yard.text())
		var hero: Node = sim.actors[_client.seat]
		for index in yard.lessons().size():
			var lesson: Array = yard.lessons()[index]
			t.check(yard.step == index, "%s: lesson %d waits for its turn (%d)" % [kind, index + 1, yard.step])
			_rest(hero)
			sim.dice._queue.clear()
			sim.dice.script_faces([15, 5, 5])
			var goal: Vector3 = {"rope": C.ROPE_POINT, "friend": sim.actors[4].position + Vector3(0, 1.1, 0), "guard": sim.actors[100].position + Vector3(0, 1.1, 0)}.get(lesson[3], sim.actors[100].position + Vector3(0, 1.1, 0))
			if lesson[2] == "misty":
				goal = hero.position + Vector3(2, 0, 1)
			if lesson[2] == "ask":
				goal = sim.actors[4].position + Vector3(0, 1.1, 0)
			if lesson[1] in ["cure_wounds", "lay_on_hands", "ranger_healing"]: # a touch: the hero has to walk up
				hero.position = sim.actors[4].position + Vector3(-1.2, 0, 0)
				await _frames(8)
			elif lesson[2] == "attack" and lesson[1] in ["", "divine_smite"] and lesson[3] != "rope":
				hero.position = sim.actors[100].position + Vector3(-1.2, 0, 0)
				await _frames(8)
			elif lesson[2] == "exhale":
				hero.position = sim.actors[100].position + Vector3(-2.5, 0, 0)
				await _frames(8)
			elif lesson[1] in ["call_lightning", "spike_growth", "sorcerer_fireball"]: # at arm's length it would strike the druid too
				hero.position = yard.HERE
				await _frames(8)
			if lesson[1] == "find_steed":
				hero.position = yard.HERE
				goal = yard.HERE + Vector3(1.0, 0, 2.2)
			if lesson[2] == "saddle":
				await _until(func() -> bool: return _view.figures.has(70 + _client.seat))
				hero.position = sim.actors[70 + _client.seat].position + Vector3(-1.4, 0, 0)
				await _frames(8)
			if lesson[2] == "pattern": # past the guard: the square must not touch Ася
				goal = Vector3(6.4, 0, 2.0)
			if lesson[1] == "sorcerer_fireball":
				goal = Vector3(7.2, 0, 1.2)
			if lesson[1] == "spike_growth": # behind the guard, for the same reason
				goal = Vector3(7.2, 0, 1.2)
			await _until(func() -> bool: return _view.figures[_client.seat].position.distance_to(hero.position) < 0.05) # the camera has to come along
			await _frames(3)
			await _point_at(goal)
			if lesson[2] == "cancel":
				_down(KEY_CTRL)
				await _frames(5)
				_down(KEY_ESCAPE)
				_down(KEY_CTRL, false)
				await _frames(5)
			elif lesson[1] == "": # by hand
				if lesson[2] == "attack":
					_view._controls.strike() # a window without a mouse cannot capture it
				else:
					if lesson[2] in ["font", "pact"]: # Shift opens the list, then a digit
						var opener := InputEventKey.new()
						opener.physical_keycode = KEY_4
						opener.pressed = true
						opener.shift_pressed = true
						_view._unhandled_input(opener)
						await _frames(3)
					var key: Key = {"tracks": KEY_E, "saddle": KEY_E, "exhale": KEY_2}.get(lesson[2], KEY_1)
					_down(key)
					await _frames(3)
					_down(key, false)
					if lesson[2] == "font":
						_down(KEY_ESCAPE)
						_down(KEY_ESCAPE, false)
					elif lesson[2] == "pact":
						t.check(not hero.repel and _view._abyss.open(), "the first line of the pact holds the push back")
						_down(KEY_ESCAPE)
						_down(KEY_ESCAPE, false)
			else:
				if lesson[2] == "craft":
					_down(KEY_4)
					_down(KEY_4, false)
					await _until(func() -> bool: return not hero.craft.is_empty())
				await _until(func() -> bool: return lesson[1] in Phrases.spoken(kind, _view.quick_spells()), 60)
				await _say(Abilities.normal(Phrases.entry(lesson[1])["voice"][0]))
				if lesson[2] == "ask":
					_mouse(MOUSE_BUTTON_RIGHT)
				elif lesson[3] == "smite": # words hold it ready, the blow pays for it
					t.check(await _until(func() -> bool: return hero.smiting, 60) and hero.smite == "divine", "a spoken smite is held")
					_view._controls.strike()
				elif lesson[2] == "snare": # so do vines
					t.check(await _until(func() -> bool: return hero.snaring, 60), "spoken vines are held")
					_view._controls.strike()
			if not await _until(func() -> bool: return yard.step > index, 60):
				print("LESSON %s %d: said «%s», hero %s, friend %s hp %d, aim %s goal %s, log %s" % [kind, index + 1, _view._hud._toast.text, hero.position, sim.actors[4].position, sim.actors[4].hp, _view._aim, goal, _view._hud._log.text.right(200)])
		t.check(yard.step == yard.lessons().size() and yard.text().contains("Готово"), "%s: every lesson can be finished (%d of %d)" % [kind, yard.step, yard.lessons().size()])
		hero.slots = [0, 0, 0]
		sim.actors[100].hp = 5
		sim.actors[4].hp = 1
		await _frames(5)
		t.check(hero.slots == Stocks.slots_of(kind) and sim.actors[100].hp > 30 and sim.actors[4].hp > 5, "the yard mends slots, the dummy and the friend")
		if sim.cargo == "intact":
			sim.game_master("release_cargo", {})
		t.check(await _until(func() -> bool: return sim.cargo == "landed", 200), "the load falls")
		yard._lying = yard.REHANG - 0.1
		await _frames(12)
		t.check(sim.cargo == "intact" and sim.rope_hp == C.ROPE_HP, "and hangs again")
		main.show_menu("")
		await _frames(3)
	main.queue_free()
	await _frames(3)
	t.check(Voice.current == null, "closing the game closes the microphone")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	t.groups_done += 1


func _window() -> void:
	_heard.clear()
	Voice.current = _listener()
	_voice = Voice.current
	await _until(func() -> bool: return _voice.state == "ready")
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	var port := Ports.spare()
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "voice test server starts")
	await _join("wizard", "herocode", port)
	_client.event_received.connect(func(event: Dictionary) -> void: _heard.append(event))
	var sim: Node = _server.sim
	var seat: int = _client.seat
	sim.game_master("start", {"scene": "yard"})
	sim.brains.clear()
	await _frames(20)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# The reference scene twice: by the button and by voice.
	var click := func() -> void: _view._controls.strike()
	var say := func() -> void: await _say("огненный снаряд")
	for place: Array in [[C.CARGO_CENTER, 32], [Vector3(-3, 0, 5), 44]]:
		var by_hand: Array = await _rope(click, place[0])
		var by_voice: Array = await _rope(say, place[0])
		t.check(by_hand[1] == place[1] and by_voice[1] == place[1], "the guard ends with %d HP either way (%d, %d)" % [place[1], by_hand[1], by_voice[1]])
		t.check(by_hand[0].size() == 3 and str(by_hand[0]) == str(by_voice[0]), "a formula and the button tell the same story:\n%s\n%s" % [by_hand[0], by_voice[0]])
	await _rope(say, C.CARGO_CENTER)
	await _say("искра лети", "", 60)
	t.check(_kinds("rope_cut").size() == 1 and _kinds("cargo_hit").size() == 1, "a cut rope does not drop a second cargo")

	var wizard: Node = sim.actors[seat]
	sim.game_master("replay", {})
	sim.brains.clear()
	await _frames(15)
	wizard = sim.actors[seat]
	sim.add_hero(4, "fighter", "Ася")
	var guard: Node = sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	_put(seat, Vector3(-1, 0, 6), Vector3(6, 0, 6))
	_put(100, Vector3(7, 0, 6), Vector3(-1, 0, 6))
	_put(4, Vector3(-6, 0, 9), Vector3(6, 0, 6))
	await _frames(20)
	await _point_at(guard.position + Vector3(0, 1.1, 0))
	_rest(wizard)
	_heard.clear()
	var full: Array = wizard.slots.duplicate()

	for talk: Array in [["огненный шар", "не кидай огненный шар"], ["туманный шаг", "как сказать туманный шаг"], ["огненный шар", "у меня нет огненного шара"], ["[unk]", "лестница скользкая"]]:
		await _say(talk[0], talk[1])
	t.check(wizard.slots == full and _kinds("attack").is_empty() and _kinds("fireball").is_empty() and _view._spoken.note != "", "talk casts nothing and the page says so: " + _view._spoken.note)

	# «Огненный…» and a pause: two spells on offer, nothing spent, then the second one.
	await _say("огненный")
	t.check(_view._spoken.stage == "choose" and _view._hud._page.visible and wizard.slots == full and _kinds("attack").is_empty(), "an unfinished formula only asks: " + _view._spoken.stage)
	_down(KEY_2)
	await _frames(15)
	t.check(wizard.slots[2] == full[2] - 1 and wizard.slots[1] == full[1] and _kinds("fireball").size() == 1, "the digit picks the fireball, not the second key: %s" % [wizard.slots])
	_down(KEY_2, false)
	_rest(wizard)
	await _say("огненный")
	await _say("снаряд")
	t.check(_kinds("attack").size() == 1, "a second word chooses too")

	# Friends in the fire: a second consent, and a way back.
	_put(4, Vector3(5.5, 0, 6), Vector3(7, 0, 6))
	_rest(wizard)
	_heard.clear()
	await _frames(20)
	await _point_at(guard.position + Vector3(0, 1.1, 0))
	await _say("огненный шар")
	t.check(_view._spoken.stage == "confirm" and _view._spoken.note.contains("Ася") and _kinds("fireball").is_empty(), "a fire over a friend waits: " + _view._spoken.note)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(15)
	t.check(_kinds("fireball").is_empty() and wizard.slots == full and _view._spoken.stage == "", "the right button takes it back")
	await _say("пламя взорви с")
	_view._controls.strike()
	await _frames(15)
	t.check(_kinds("fireball").size() == 1 and wizard.slots[2] == full[2] - 1, "and a second consent lets it go once")
	_put(4, Vector3(-6, 0, 9), Vector3(6, 0, 6))

	# A click during the phrase wins; a click on top of the answer is the same shot.
	_rest(wizard)
	_heard.clear()
	Ear.formula = "огненный снаряд"
	_down(KEY_CTRL)
	await _frames(6)
	_view._controls.strike()
	_down(KEY_CTRL, false)
	await _frames(60)
	t.check(_kinds("attack").size() == 1, "a click while speaking: one shot, not two (%d)" % _kinds("attack").size())
	_rest(wizard)
	Ear.formula = "туманный шаг"
	_down(KEY_CTRL)
	await _frames(6)
	_view._controls.strike()
	_down(KEY_CTRL, false)
	await _frames(40)
	t.check(_kinds("attack").size() == 2 and wizard.slots == full and _kinds("misty").is_empty(), "the hand is faster than the word: the step is forgotten %s" % [wizard.slots])
	Ear.formula = "огненный снаряд"
	_rest(wizard)
	_heard.clear()
	_down(KEY_CTRL)
	await _frames(6)
	_down(KEY_CTRL, false)
	await _until(func() -> bool: return _view._spoken.stage == "")
	_view._controls.strike()
	t.check(_view._just_said(0) and not _view._just_said(1), "a click on top of the spoken spell is the same wish")
	await _frames(40)
	t.check(_kinds("attack").size() == 1, "the spoken shot goes once")

	# The target is fixed when the key comes up.
	_rest(wizard)
	_heard.clear()
	_down(KEY_CTRL)
	await _frames(6)
	_down(KEY_CTRL, false)
	_view._yaw += 1.5
	await _frames(40)
	t.check(_kinds("attack").size() == 1 and _kinds("attack")[0]["data"].get("target", 0) == 100, "turning away after the phrase does not change the target")
	await _point_at(guard.position + Vector3(0, 1.1, 0))

	# A pause, a new scene, a lost window or a lost hero: the words are forgotten for good.
	_rest(wizard)
	_heard.clear()
	for trouble: Array in [["pause", func() -> void: sim.game_master("pause", {})], ["window", func() -> void: _view._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)],
			["escape", func() -> void: _down(KEY_ESCAPE)], ["fall", func() -> void: wizard.hp = 0]]:
		_down(KEY_CTRL)
		await _frames(6)
		t.check(_view._spoken.stage == "listen", "listening before: %s" % trouble[0])
		trouble[1].call()
		await _frames(8)
		_down(KEY_CTRL, false)
		await _frames(30)
		if trouble[0] == "pause":
			sim.game_master("pause", {})
		wizard.hp = wizard.max_hp
		await _frames(30)
		t.check(_kinds("attack").is_empty() and _view._spoken.stage == "", "%s: the formula never fires later" % trouble[0])
	_down(KEY_CTRL)
	await _frames(6)
	_down(KEY_CTRL, false)
	sim.game_master("replay", {})
	sim.brains.clear()
	await _frames(60)
	t.check(_kinds("attack").is_empty() and sim.actors[seat].slots == full, "a new scene does not inherit the formula")

	# The book: what lies on its four keys can be said, with the same place, price and consent.
	Settings.pages.erase("wizard")
	wizard = sim.actors[seat]
	wizard.react = "off"
	guard = sim.actors[100]
	guard.max_hp = 9999
	guard.hp = 9999
	_rest(wizard)
	_put(seat, Vector3(-4, 0, 6), Vector3(6, 0, 6))
	_put(100, Vector3(4, 0, 6), Vector3(-1, 0, 6))
	_put(4, Vector3(0, 0, 6), Vector3(6, 0, 6))
	await _frames(20)
	await _point_at(guard.position + Vector3(0, 0.3, 0))
	_down(KEY_CTRL)
	await _frames(3)
	var shown: Dictionary = _view._hud._page._names
	t.check(shown.has("web") and shown["web"].text.to_lower().contains("нити, свяжите"), "the page of formulas has the four spells of the book: %s" % [shown.keys()])
	Ear.formula = "отмена"
	_down(KEY_CTRL, false)
	await _frames(20)
	await _say("молния ударь")
	t.check(_view._spoken.stage == "confirm" and _view._spoken.note.contains("Ася") and wizard.slots == full, "a bolt through a friend waits for a second word: " + _view._spoken.note)
	_mouse(MOUSE_BUTTON_RIGHT)
	await _frames(10)
	_put(4, Vector3(-6, 0, 9), Vector3(6, 0, 6))
	await _frames(15)
	_heard.clear()
	await _say("молния ударь")
	t.check(_kinds("grimoire").size() == 1 and _kinds("grimoire")[0]["data"]["spell"] == "lightning_bolt" and wizard.slots[2] == full[2] - 1, "with nobody in the way it flies at once: %s" % [wizard.slots])
	_rest(wizard)
	await _say("кислота жги")
	t.check(_view._spoken.note.contains("не лежит") and _view._spoken.note.contains("Кислотная стрела") and wizard.slots == full, "a spell without a key is named, not cast: " + _view._spoken.note)
	sim.charms.clear()
	_heard.clear()
	await _say("нити свяжите")
	t.check(sim.charms.size() == 1 and sim.charms[0]["id"] == "web" and wizard.slots[1] == full[1] - 1 and sim.charms[0]["at"].distance_to(guard.position) < 2.5, "the web falls where the hero looked: %s" % [sim.charms])
	sim.Powers.end_concentration(sim, wizard, "")
	_rest(wizard)

	# A companion hears its master as long as it is here, and nobody else's words.
	_heard.clear()
	await _say("дух отвлеки")
	t.check(_kinds("pet").is_empty() and _view._spoken.note != "" and sim.actors[seat].slots == full, "an order to nobody is only talk: " + _view._spoken.note)
	wizard.studied.append("find_familiar")
	var bird: Node = Following.make(sim, wizard, "familiar", "owl")
	bird.order = "heel"
	Following.settle(sim, bird, wizard, wizard.position, true)
	await _until(func() -> bool: return "familiar_attack" in _view.quick_spells())
	await _point_at(guard.position + Vector3(0, 1.1, 0))
	for word: Array in [["дух отвлеки", "attack"], ["помощник ко мне", "heel"], ["помощник отвлеки", "attack"], ["дух ко мне", "heel"]]:
		_rest(wizard)
		await _say(word[0])
		await _until(func() -> bool: return bird.order == word[1])
		t.check(bird.order == word[1] and (word[1] == "heel" or bird.quarry == 100), "said aloud «%s», it does: %s" % [word[0], bird.order])
	_rest(wizard)
	await _say("дух отвлеки", "не дух отвлеки")
	await _say("скакун бей")
	await _say("мёртвые взять")
	t.check(bird.order == "heel" and wizard.slots == full, "«не» and the orders of others move nobody: " + bird.order)

	await _say("щит прикрой")
	t.check(sim.actors[seat].react == "first" and sim.actors[seat].slots == full, "«Щит» only sets the reaction: " + sim.actors[seat].react)
	_voice.stop()
	_down(KEY_CTRL)
	await _frames(3)
	t.check(_view._spoken.page and _view._hud._page.visible and _view._spoken.stage == "" and _view._spoken.note.contains("выключен"), "without a microphone the page still shows the keys")
	_down(KEY_CTRL, false)

	# The trial in the settings has no hero and no way to act.
	_voice.start()
	await _until(func() -> bool: return _voice.state == "ready")
	var panel := VoicePanel.new()
	t.root.add_child(panel)
	panel.refresh()
	_heard.clear()
	Ear.formula = "огненный шар"
	panel.trial()
	await _frames(5)
	_voice.finish()
	await _frames(30)
	t.check(panel.verdict_text.contains("Огненный шар") and _kinds("fireball").is_empty() and sim.actors[seat].slots == full, "the trial names the spell and casts nothing: " + panel.verdict_text)
	panel.queue_free()

	# The connection is lost in the middle of a word.
	_down(KEY_CTRL)
	await _frames(5)
	await _leave()
	await _frames(20)
	t.check(is_instance_valid(_voice) and _voice.state == "ready", "the microphone outlives the lost game")
	_server.queue_free()
	_main.free()
	_voice.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(3)
	t.groups_done += 1
