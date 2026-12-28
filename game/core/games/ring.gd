extends RefCounted
## The engine "ring" of the small games: a runner goes along a ring or a strip, or a circle closes in, and the player presses as it passes
## a light zone. Pure rules: the server and the panel reckon the same out of the card, the number of the deal and the ease, and only
## the server's word counts. The agreement of all the engines is docs/2d/GAMES.md, the widths and the points are docs/2d/DIFFICULTY.md.
##
## params of a card: "zones": how many presses, 1 to 3; "speed": 1.0 is LAP for the whole way; "look": "dial", "bar" or "close", for
## the panel; "turns": the runner goes back after every zone; "jumps": its speed leaps between them; "key": the word of the button.

const Ease := preload("res://core/games/ease.gd")

const WIDTHS := [35.0, 80.0, 180.0] # ms to either side of the middle with the ease of 1: perfect, clean, poor
const POINTS := [2.0, 1.0, 0.5] # for the same, when there are several zones
const PERFECT := 1.6 # points a zone, on the average
const CLEAN := 1.0
const LAP := 1000.0 # ms
const FIRST := [480, 760] # ms from the opening to the first zone
const APART := [400, 520] # and from one to the next
const TAIL := 40 # ms after the last zone before it closes by itself
const MOST := 64 # records a player may send
const LOOKS := ["dial", "bar", "close"]
const PRESS := "press"


## hero: "circle" of the slot that is spent, for a spell: more presses and a stricter last one, core/games/ease.gd.
static func challenge(card: Dictionary, hero: Dictionary, deal: int, ease: float) -> Dictionary:
	var params: Dictionary = card["params"]
	var circle: Array = Ease.CIRCLES[int(hero.get("circle", 0))]
	var zones: int = maxi(int(params["zones"]), circle[0]) if hero.get("circle", 0) > 0 else int(params["zones"])
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([card["id"], deal])
	var steps := []
	var at := luck.randi_range(FIRST[0], FIRST[1])
	var apart := []
	for i in zones - 1:
		apart.append(luck.randi_range(APART[0], APART[1]))
	for i in zones:
		var room := INF # half the way to the neighbours: two zones never cover each other
		if i > 0:
			at += apart[i - 1]
			room = apart[i - 1] / 2.0 - 5.0
		if i < apart.size():
			room = minf(room, apart[i] / 2.0 - 5.0)
		steps.append(step(at, ease, room, circle[2] if i == zones - 1 else 1.0))
	var paces := [] # of the runner up to each zone, and past the last one
	for i in steps.size() + 1:
		paces.append(float(params["speed"]) * (luck.randf_range(0.6, 1.5) if params.get("jumps", false) else 1.0) * (-1.0 if params.get("turns", false) and i % 2 == 1 else 1.0))
	return {"engine": "ring", "card": card["id"], "look": params.get("look", "dial"), "steps": steps, "paces": paces, "from": luck.randf(),
		"ms": ceili(steps[-1]["at"] + steps[-1]["edge"] + TAIL)}


## One zone: its middle and how far to either side of it a press is perfect, clean and poor. room: ms there are to either side at the
## most. strict: how much narrower it is outside.
static func step(at: float, ease: float, room: float, strict: float) -> Dictionary:
	var out := {"at": at}
	for k in 3:
		out[["core", "good", "edge"][k]] = minf(minf(WIDTHS[k] * ease * (strict if k == 2 else 1.0), room * [0.4, 0.7, 1.0][k]), at - 60.0)
	return out


## Where the runner is at this time, in laps from the top; the panel draws it and the zones with the same.
static func place(game: Dictionary, ms: float) -> float:
	var out: float = game["from"]
	var was := 0.0
	for i in game["paces"].size():
		var until: float = game["steps"][i]["at"] if i < game["steps"].size() else INF
		out += (minf(ms, until) - was) / LAP * game["paces"][i]
		if ms <= until:
			break
		was = until
	return out


## Which zone every press has answered: the points of each, 0 for a miss.
static func points(game: Dictionary, inputs: Array) -> Array[float]:
	var out: Array[float] = []
	var presses := _presses(inputs)
	for i in game["steps"].size():
		var step: Dictionary = game["steps"][i]
		var until: float = (step["at"] + game["steps"][i + 1]["at"]) / 2.0 if i + 1 < game["steps"].size() else INF
		var got := 0.0
		if not presses.is_empty() and presses[0] < until: # a press is about the zone it is nearest to, and the first one counts
			var off := absf(presses[0] - step["at"])
			for k in 3:
				if off <= step[["core", "good", "edge"][k]]:
					got = POINTS[k]
					break
		while not presses.is_empty() and presses[0] < until:
			presses.pop_front()
		out.append(got)
	return out


## "perfect", "clean", "poor" or "fumble"; "" when nothing was pressed at all, and nothing is spent then.
static func grade(game: Dictionary, inputs: Array) -> String:
	if inputs.is_empty():
		return ""
	if inputs.size() > MOST or _presses(inputs).is_empty():
		return "fumble"
	var got := points(game, inputs)
	if got.size() == 1:
		return {2.0: "perfect", 1.0: "clean", 0.5: "poor"}.get(got[0], "fumble")
	var missed := got.count(0.0)
	if got[-1] == 0.0 or missed > 1:
		return "fumble"
	var mean: float = got.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) / got.size()
	return "poor" if missed == 1 or mean < CLEAN else "perfect" if mean >= PERFECT else "clean"


## How far every press was from the middle of its zone, in ms: early below nought.
static func offs(game: Dictionary, inputs: Array) -> Array[float]:
	var out: Array[float] = []
	var presses := _presses(inputs)
	for i in mini(presses.size(), game["steps"].size()):
		out.append(presses[i] - game["steps"][i]["at"])
	return out


## In words, how it was missed: of the press that was the furthest off. "" when there is nothing to say.
static func after(game: Dictionary, inputs: Array) -> String:
	return told(offs(game, inputs))


static func told(all: Array[float]) -> String:
	var worst := 0.0
	for off: float in all:
		if absf(off) > absf(worst):
			worst = off
	if all.is_empty() or absf(worst) < 10.0:
		return "" if all.is_empty() else "точно в середину"
	return "%s на %d мс" % ["рано" if worst < 0 else "поздно", roundi(absf(worst))]


static func _presses(inputs: Array) -> Array:
	var out := []
	for record: Variant in inputs:
		if record is Array and record.size() == 3 and record[0] is String and record[0] == PRESS and (record[2] is int or record[2] is float) and is_finite(record[2]) and record[2] >= 0:
			out.append(float(record[2]))
	out.sort()
	return out


## Presses of such a grade: for the bots and the tests.
static func sample(game: Dictionary, want: String) -> Array:
	if want == "":
		return []
	var out := []
	for step: Dictionary in game["steps"]:
		var off: float = {"perfect": 0.0, "clean": (step["core"] + step["good"]) / 2, "poor": (step["good"] + step["edge"]) / 2, "fumble": step["edge"] + 20.0}[want]
		out.append([PRESS, 0, roundi(step["at"] - off)])
	return out


static func faults(cards: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for card: Dictionary in cards:
		var params: Dictionary = card.get("params", {})
		if int(params.get("zones", 0)) not in [1, 2, 3]:
			out.append("%s: zones is 1, 2 or 3" % card.get("id"))
		if float(params.get("speed", 0.0)) < 0.3 or float(params.get("speed", 0.0)) > 1.6:
			out.append("%s: speed is 0.3 to 1.6" % card.get("id"))
		if params.get("look", "dial") not in LOOKS:
			out.append("%s: look is one of %s" % [card.get("id"), LOOKS])
		for key: String in params:
			if key not in ["zones", "speed", "look", "turns", "jumps", "key"]:
				out.append("%s: nobody knows %s" % [card.get("id"), key])
	return out


## The same for the engines of the gestures, which borrow the zones: "first" and "apart" are [from, to] in ms, "most" is what it all may take.
static func timed(cards: Array, keys: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for card: Dictionary in cards:
		var params: Dictionary = card.get("params", {})
		for key: String in params:
			if key not in keys:
				out.append("%s: nobody knows %s" % [card.get("id"), key])
		for key: String in keys:
			if not params.has(key):
				out.append("%s: %s is missing" % [card.get("id"), key])
			elif key in ["first", "apart"] and (params[key].size() != 2 or params[key][0] < 200 or params[key][1] < params[key][0]):
				out.append("%s: %s is [from, to], from 200 ms on" % [card.get("id"), key])
	return out
