extends RefCounted
## The engine "sling" of the small games, a throw: the button is held, the bead ripens, and it flies when the button is let go; the light
## moment is as wide as a zone of the engine "ring". Pulled back meanwhile, the bead goes further, and the last record says where to.
## params: core/games/gestures.gd.

const Ring := preload("res://core/games/ring.gd")

const UP := "up" # [UP, [x, z] in metres or 0, ms]
const TAP := 150 # ms: a mere click is no throw, and nothing is spent


static func challenge(card: Dictionary, hero: Dictionary, deal: int, ease: float) -> Dictionary:
	var params: Dictionary = card["params"]
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([card["id"], deal])
	var at := luck.randi_range(params["first"][0], params["first"][1])
	var step := Ring.step(at, ease, params["most"] - at, Ring.Ease.CIRCLES[int(hero.get("circle", 0))][2])
	return {"engine": "sling", "card": card["id"], "aims": params["aims"], "steps": [step], "ms": mini(params["most"], ceili(at + step["edge"]) + Ring.TAIL)}


static func offs(game: Dictionary, inputs: Array) -> Array[float]:
	var out: Array[float] = []
	var up := _thrown(inputs)
	if not up.is_empty():
		out.append(up[2] - game["steps"][0]["at"])
	return out


static func grade(game: Dictionary, inputs: Array) -> String:
	var up := _thrown(inputs)
	if up.is_empty() or up[2] < TAP:
		return ""
	if inputs.size() > Ring.MOST:
		return "fumble"
	var off := absf(up[2] - game["steps"][0]["at"])
	for row: Array in [["core", "perfect"], ["good", "clean"], ["edge", "poor"]]:
		if off <= game["steps"][0][row[0]]:
			return row[1]
	return "fumble"


static func after(game: Dictionary, inputs: Array) -> String:
	return Ring.told(offs(game, inputs))


## Where it goes, when the gesture says so: {"points", "targets"}.
static func aim(game: Dictionary, inputs: Array) -> Dictionary:
	var up := _thrown(inputs)
	var out := {"points": [], "targets": []}
	if game["aims"] and not up.is_empty() and up[1] is Array and up[1].size() == 2 and up[1].all(func(one: Variant) -> bool: return (one is float or one is int) and is_finite(one)):
		out["points"].append(Vector2(up[1][0], up[1][1]))
	return out


## The first time the button went up.
static func _thrown(inputs: Array) -> Array:
	for record: Variant in inputs:
		if record is Array and record.size() == 3 and record[0] is String and record[0] == UP and (record[2] is int or record[2] is float) and is_finite(record[2]) and record[2] >= 0:
			return record
	return []


## Always too late: too early may be a mere click.
static func sample(game: Dictionary, want: String) -> Array:
	if want == "":
		return []
	var step: Dictionary = game["steps"][0]
	var off: float = {"perfect": 0.0, "clean": (step["core"] + step["good"]) / 2, "poor": (step["good"] + step["edge"]) / 2, "fumble": step["edge"] + 20.0}[want]
	return [[UP, 0, roundi(step["at"] + off)]]


static func faults(cards: Array) -> PackedStringArray:
	return Ring.timed(cards, ["first", "most", "aims"])
