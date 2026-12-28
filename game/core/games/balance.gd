extends RefCounted
## The engine "balance" of the small games: a light zone creeps to and fro along a strip, and the player keeps his mark in it with the
## mouse. What counts is the part of the time it was inside. Pure rules, the same for the server and the panel; the agreement of all the
## engines is docs/2d/GAMES.md, the marks are docs/2d/MINIGAMES.md.
##
## params of a card: "ms": how long; "wide": half the zone with the ease of 1, the strip goes from -1 to 1; "drift": how fast it
## creeps, 1.0 is once across in about two seconds; "look": "thread" or "scales", for the panel; "after": ms at the start that do not count.

const PARTS := {"perfect": 0.85, "clean": 0.6, "poor": 0.35} # of the time in the zone, at least
const REACH := 0.7 # the middle of the zone goes so far
const STEP := 50 # ms between two looks at the mark
const APART := 100 # ms between two records of the mouse
const MOST := 64
const MOVE := "move"
const LOOKS := ["thread", "scales"]


static func challenge(card: Dictionary, _hero: Dictionary, deal: int, ease: float) -> Dictionary:
	var params: Dictionary = card["params"]
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([card["id"], deal])
	var waves := []
	for i in 2:
		waves.append([luck.randf_range(0.6, 1.1) * (1.0 + i * 0.7) * float(params["drift"]), luck.randf_range(0.0, TAU), 0.65 if i == 0 else 0.35])
	return {"engine": "balance", "card": card["id"], "look": params.get("look", "thread"), "ms": int(params["ms"]), "after": int(params.get("after", 350)),
		"wide": minf(float(params["wide"]) * ease, 0.9), "waves": waves}


## The middle of the zone at this time. It begins where the hand is, in the middle of the strip.
static func place(game: Dictionary, ms: float) -> float:
	var out := 0.0
	for wave: Array in game["waves"]:
		out += (sin(ms / 1000.0 * PI * wave[0] + wave[1]) - sin(wave[1])) * wave[2] * REACH
	return clampf(out, -REACH, REACH)


## The part of the time the mark was in the zone, from 0 to 1.
static func inside(game: Dictionary, inputs: Array) -> float:
	var marks := _marks(inputs)
	var held := 0
	var seen := 0
	var next := 0
	for ms in range(int(game["after"]), int(game["ms"]) + 1, STEP):
		while next < marks.size() and marks[next][0] <= ms:
			next += 1
		var at := 0.0
		if next > 0 and next < marks.size():
			at = lerpf(marks[next - 1][1], marks[next][1], (ms - marks[next - 1][0]) / maxf(1.0, marks[next][0] - marks[next - 1][0]))
		elif next > 0:
			at = marks[-1][1]
		seen += 1
		held += int(absf(at - place(game, ms)) <= game["wide"])
	return held / float(maxi(1, seen))


static func grade(game: Dictionary, inputs: Array) -> String:
	if inputs.is_empty():
		return ""
	if inputs.size() > MOST or _marks(inputs).is_empty():
		return "fumble"
	var part := inside(game, inputs)
	for word: String in PARTS:
		if part >= PARTS[word]:
			return word
	return "fumble"


## In words, to which side the mark has gone out of the zone.
static func after(game: Dictionary, inputs: Array) -> String:
	var part := inside(game, inputs)
	var side := 0.0
	for mark: Array in _marks(inputs):
		if absf(mark[1] - place(game, mark[0])) > game["wide"]:
			side += signf(mark[1] - place(game, mark[0]))
	return "ни разу не ушёл" if part >= 1.0 else "в зоне %d%%%s" % [roundi(part * 100.0), "" if side == 0.0 else ", увёл влево" if side < 0.0 else ", увёл вправо"]


## [ms, place] in order.
static func _marks(inputs: Array) -> Array:
	var out := []
	for record: Variant in inputs:
		if record is Array and record.size() == 3 and record[0] is String and record[0] == MOVE and (record[1] is int or record[1] is float) and is_finite(record[1]) \
				and (record[2] is int or record[2] is float) and is_finite(record[2]) and record[2] >= 0:
			out.append([float(record[2]), clampf(record[1], -1.0, 1.0)])
	out.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])
	return out


## The mark goes with the zone for such a part of the time and then leaves it.
static func sample(game: Dictionary, want: String) -> Array:
	if want == "":
		return []
	var part: float = {"perfect": 1.0, "clean": 0.72, "poor": 0.47, "fumble": 0.1}[want]
	var until: float = game["after"] + (game["ms"] - game["after"]) * part
	var out := []
	for ms in range(0, int(game["ms"]) + 1, APART):
		var at := place(game, ms)
		out.append([MOVE, at if ms <= until else (-1.0 if at > 0.0 else 1.0), ms])
	return out


static func faults(cards: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for card: Dictionary in cards:
		var params: Dictionary = card.get("params", {})
		if int(params.get("ms", 0)) < 1000 or int(params.get("ms", 0)) > 5000:
			out.append("%s: ms is 1000 to 5000" % card.get("id"))
		if float(params.get("wide", 0.0)) < 0.1 or float(params.get("wide", 0.0)) > 0.5:
			out.append("%s: wide is 0.1 to 0.5" % card.get("id"))
		if float(params.get("drift", 0.0)) < 0.2 or float(params.get("drift", 0.0)) > 2.0:
			out.append("%s: drift is 0.2 to 2" % card.get("id"))
		if params.get("look", "thread") not in LOOKS:
			out.append("%s: look is one of %s" % [card.get("id"), LOOKS])
		for key: String in params:
			if key not in ["ms", "wide", "drift", "look", "after"]:
				out.append("%s: nobody knows %s" % [card.get("id"), key])
	return out
