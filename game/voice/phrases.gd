extends RefCounted
## Decides what was said. Two recognisers hear every phrase: "formula" knows only the
## formulas and a few everyday words, "speech" knows the whole language. An ability is
## chosen only when the whole phrase is a formula; the nearest spell is never guessed.

const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")

const SURE := 0.6 # the least confidence of any word
const EXTRA := 2 # syllables the open recogniser may hear beyond the formula
const TALK := 0.97 # the open recogniser is this certain of a longer, different sentence
const ASIDE := 0.25 # seconds of speech beside the formula: a lost «не трать» still takes its time
const NOISE := "0" # how a sound that is no known word is written down
const GUESSED := 0.5 # below this the open recogniser itself does not believe the word
const NOT := ["не", "нет", "без"]
## Everyday phrases that sound like a formula: known to the recogniser so as not to be one.
const DECOYS := {"wizard": ["пламя свечи", "щит веры", "попутный ветер"], "sorcerer": ["щит веры", "сфера катится", "сфера катилась", "попутный ветер", "лозы держите", "туманный шаг", "цепкие корни"], "priest": ["раны затянулись", "раны затянутся"], "bard": ["раны затянулись", "раны затянутся", "шаг назад"],
	"druid": ["раны затянулись", "раны затянутся", "зверь проснулся", "зверь спит", "корни держат", "небо чистое", "земля близко", "включи микрофон"],
	"paladin": ["божественная искра", "звезда сияй"],
	"warlock": ["замёрз человек", "замёрзла человек", "тьма кругом", "злая шутка", "не сглаз", "не сглазил", "клинок сломан", "лозы держите", "звериный облик"],
	"ranger": ["пёс ждать", "щит висит", "щит воина", "волшебная стрела", "сиди тихо", "пошли наверх", "пёс голодный", "включи микрофон", "скорый поход", "скоро ход", "шар катился", "шар покатился", "раны заживут", "раны затянулись", "раны затянутся"]}
## Talk that sounds like a formula of the book, known while the spell lies on a key.
const NEARBY := {"moonbeam": ["луна взошла", "луна скрылась", "луна зашла", "луна светит"],
	"find_familiar": ["верный друг", "верный путь", "дух явился"], "find_steed": ["скакун устал", "скакун явился"], "animate_dead": ["мёртвые встают", "мёртвые встали", "мертвец восстал"],
	"familiar_attack": ["помощник отвлёк", "помощник мешает", "дух отвлёкся", "дух отвлёк", "дух захватывает", "отвлеки его", "не мешай"], "familiar_heel": ["иди ко мне", "подойди ко мне"],
	"familiar_eyes": ["помощник подожди", "дух подожди"], "steed_attack": ["верный друг ушёл вперёд", "верный друг впереди", "друг убит"], "steed_stay": ["верный друг ждёт", "верный друг стоит"],
	"dead_attack": ["мертвецы взяли"], "dead_heel": ["мертвецы ко мне лезут"], "dead_stay": ["мертвецы на месте", "мёртвые на месте", "мёртвые стоят", "мёртвые ждут"]}
const CANCEL := ["отмена", "отменить"]
## Everyday words give ordinary speech somewhere to go instead of a formula.
const COMMON := "не ни нет как где кто что это мне меня у на в и а ну да он она мы ты я его если или уже был была было надо сейчас потом может давай скажи сказать говорю говорить кидай хочу дай с из за по под сюда там тут еще какой почему когда когда-нибудь пожалуйста будет вот вчера кончились нас мой моя твой только очень бы же"


## An ability of a class or a spell of the grimoire: no name is in both tables.
static func entry(id: String) -> Dictionary:
	return Abilities.ALL[id] if Abilities.ALL.has(id) else Grimoire.ALL[id]


## Everything this hero can say. book: the spells on the four quick keys.
static func spoken(kind: String, book: Array = []) -> Array:
	return Abilities.spoken(kind) + book


static func _ways(id: String) -> Array:
	return entry(id)["voice"] + entry(id).get("heard", [])


## What the narrow recogniser listens for. Words missing from its dictionary are left out.
static func grammar(kind: String, knows := Callable(), book: Array = []) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in spoken(kind, book):
		for phrase: String in _ways(id) + ([entry(id)["word"]] if entry(id).has("word") else []):
			out.append(phrase.to_lower().replace(",", ""))
	for start: String in starts(kind, book):
		out.append(start)
	out.append_array(PackedStringArray(DECOYS.get(kind, [])))
	for id: String in book:
		out.append_array(PackedStringArray(NEARBY.get(id, [])))
	out.append_array(foreign(kind, book))
	out.append_array(PackedStringArray(CANCEL))
	out.append_array(COMMON.split(" "))
	if knows.is_valid():
		var known := PackedStringArray()
		for phrase in out:
			if Array(phrase.split(" ")).all(func(word: String) -> bool: return knows.call(word)):
				known.append(phrase)
		out = known
	out.append("[unk]")
	return out


## What the other classes say and what waits in the book without a key: known as it is, a
## friend's spell does not become one's own.
static func foreign(kind: String, book: Array = []) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in Abilities.ALL.keys() + Grimoire.ALL.keys():
		for phrase: String in entry(id).get("voice", []):
			var text := phrase.to_lower().replace(",", "")
			if exact(kind, Abilities.normal(phrase), book) == "" and text not in out:
				out.append(text)
	return out


## First words shared by two abilities: {"огненный": ["fire_bolt", "fireball"]}.
static func starts(kind: String, book: Array = []) -> Dictionary:
	var found := {}
	for id: String in spoken(kind, book):
		for phrase: String in entry(id)["voice"]:
			var words := Abilities.normal(phrase).split(" ")
			if words.size() > 1:
				var owners: Array = found.get_or_add(words[0], [])
				if id not in owners:
					owners.append(id)
	for word: String in found.keys():
		if found[word].size() < 2:
			found.erase(word)
	return found


static func exact(kind: String, text: String, book: Array = []) -> String:
	for id: String in spoken(kind, book):
		if text in _plain_ways(id):
			return id
	return ""


## Which of its two phrases it was, "name" or "formula": what is misheard belongs to the nearer one.
static func said(id: String, text: String) -> String:
	var both: Array = entry(id)["voice"].map(Abilities.normal)
	return "formula" if both.size() > 1 and distance(text, both[1]) < distance(text, both[0]) else "name"


static var _plain := {} # ability -> its phrases as they are compared: asked for every piece of sound


static func _plain_ways(id: String) -> Array:
	if not _plain.has(id):
		_plain[id] = _ways(id).map(Abilities.normal)
	return _plain[id]


static func syllables(text: String) -> int:
	var count := 0
	for letter in text:
		count += int(letter in "аеиоуыэюя")
	return count


## The last word of the short formula: enough to choose between two that begin alike.
static func _last(id: String) -> String:
	return Abilities.normal(entry(id)["voice"][1]).get_slice(" ", 1) if entry(id)["voice"].size() > 1 else ""


## What the page may answer to while the player still speaks. It never casts anything.
static func guess(kind: String, parts: Array, book: Array = []) -> Array:
	var text := _joined(parts, "partial")
	var id := exact(kind, text, book)
	return [id] if id != "" else starts(kind, book).get(text, [])


## heard: {"formula": [{"text", "result": [{"conf"}]}], "speech": [{"text"}]}.
## between: two abilities on offer, so that one word is enough to choose.
## Returns {"verdict": "cast", "id"}, {"verdict": "choose", "ids"}, {"verdict": "cancel"} or
## {"verdict": "none", "why": "silence" | "refusal" | "unsure" | "other"}, always with "text".
static func judge(kind: String, heard: Dictionary, between: Array = [], book: Array = []) -> Dictionary:
	var text := _joined(heard.get("formula", []), "")
	var speech := _joined(heard.get("speech", []), "")
	var shown := speech if speech != "" else text
	if text == "" and speech == "":
		return {"verdict": "none", "why": "silence", "text": ""}
	var words := speech.split(" ", false)
	for word: String in NOT:
		if word in text.split(" ", false) or _heard(heard.get("speech", []), word):
			return {"verdict": "none", "why": "refusal", "text": shown}
	var bare := text.trim_prefix(NOISE + " ").trim_suffix(" " + NOISE)
	if bare != text and syllables(speech) - syllables(bare) <= 1: # a clang beside the phrase, not a word
		text = bare
	if text in CANCEL:
		return {"verdict": "cancel", "text": text}
	var id := exact(kind, text, book)
	var ids: Array = starts(kind, book).get(text, [])
	if id == "":
		for other: String in between:
			if entry(other).get("word", _last(other)) == text:
				id = other
				ids = []
	if id == "" and ids.is_empty():
		var closed := exact("", text, Grimoire.list_of(kind) if Grimoire.ROOM.has(kind) else [])
		return {"verdict": "none", "why": "closed" if closed != "" else "other", "text": entry(closed)["name"] if closed != "" else shown}
	if syllables(speech) - syllables(text) > EXTRA:
		return {"verdict": "none", "why": "other", "text": speech}
	if _aside(heard["formula"], heard.get("speech", [])) > ASIDE:
		return {"verdict": "none", "why": "other", "text": speech}
	if words.size() > 2 and _mean(heard.get("speech", [])) >= TALK and distance(speech, text) >= 0.5:
		return {"verdict": "none", "why": "other", "text": speech}
	if _least(heard["formula"]) < SURE:
		return {"verdict": "none", "why": "unsure", "text": shown}
	if id == "":
		return {"verdict": "choose", "ids": ids, "text": text}
	return {"verdict": "cast", "id": id, "text": text, "said": said(id, text)}


static func _joined(parts: Array, key: String) -> String:
	var out := PackedStringArray()
	for part: Variant in parts:
		if part is Dictionary:
			var text: Variant = part.get("text", part.get(key, "") if key != "" else "")
			if text is String and text != "":
				out.append(text)
	return Abilities.normal(" ".join(out).replace("[unk]", NOISE)) # an unknown word stays a word: "огненный 0" is no formula


## How long the open recogniser hears somebody speak before or after the formula.
static func _aside(formula: Array, speech: Array) -> float:
	var from := INF
	var to := -INF
	for word: Dictionary in _timed(formula):
		if word["word"] != "[unk]":
			from = minf(from, word["start"])
			to = maxf(to, word["end"])
	var before := 0.0
	var after := 0.0
	if from < to:
		for word: Dictionary in _timed(speech):
			before += maxf(0.0, minf(word["end"], from) - word["start"])
			after += maxf(0.0, word["end"] - maxf(word["start"], to))
	return maxf(before, after)


static func _timed(parts: Array) -> Array:
	var out := []
	for part: Variant in parts:
		for word: Variant in (part.get("result", []) if part is Dictionary else []):
			if word is Dictionary and word.has("word") and word.has("start") and word.has("end"):
				out.append(word)
	return out


static func _heard(parts: Array, word: String) -> bool:
	for part: Variant in parts:
		if part is Dictionary:
			if not part.has("result") and word in Abilities.normal(str(part.get("text", ""))).split(" "):
				return true
			for one: Dictionary in part.get("result", []):
				if Abilities.normal(str(one.get("word", ""))) == word and float(one.get("conf", 1.0)) >= GUESSED:
					return true
	return false


static func _mean(parts: Array) -> float:
	var sum := 0.0
	var count := 0
	for part: Variant in parts:
		for word: Variant in (part.get("result", []) if part is Dictionary else []):
			sum += float(word.get("conf", 0.0))
			count += 1
	return sum / count if count > 0 else 0.0


## How many letters have to change, as a share of the formula.
static func distance(said: String, formula: String) -> float:
	var a := said.replace(" ", "")
	var b := formula.replace(" ", "")
	var row := range(b.length() + 1)
	for i in a.length():
		var next: Array = [i + 1]
		for j in b.length():
			next.append(mini(mini(next[j] + 1, row[j + 1] + 1), row[j] + int(a[i] != b[j])))
		row = next
	return float(row[b.length()]) / maxi(b.length(), 1)


static func _least(parts: Array) -> float:
	var least := 1.0
	for part: Variant in parts:
		for word: Variant in (part.get("result", []) if part is Dictionary else []):
			least = minf(least, float(word.get("conf", 1.0)))
	return least
