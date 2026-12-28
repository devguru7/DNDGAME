extends RefCounted
## The engine "assign" of the small games: sparks flare one after another, and each goes to whom the player presses as it flares. The light
## moments are the zones of the engine "ring", and so are the points. A slot of a higher circle gives one spark more.
## params: core/games/gestures.gd.

const Ring := preload("res://core/games/ring.gd")
const LIMITS := [600, 1200, 1800, 2500] # ms the gesture may take, by the circle of the slot


static func challenge(card: Dictionary, hero: Dictionary, deal: int, ease: float) -> Dictionary:
	var params: Dictionary = card["params"]
	var circle: int = int(hero.get("circle", 0))
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([card["id"], deal])
	var most: int = maxi(params["most"], LIMITS[circle])
	var count: int = params["sparks"] + maxi(0, circle - 1)
	var ats := [luck.randi_range(params["first"][0], params["first"][1])]
	for i in count - 1:
		ats.append(ats[-1] + luck.randi_range(params["apart"][0], params["apart"][1]))
	var steps := []
	for i in count:
		var room: float = most - ats[i] if i == count - 1 else (ats[i + 1] - ats[i]) / 2.0 - 5.0
		if i > 0:
			room = minf(room, (ats[i] - ats[i - 1]) / 2.0 - 5.0)
		steps.append(Ring.step(ats[i], ease, room, Ring.Ease.CIRCLES[circle][2] if i == count - 1 else 1.0))
	return {"engine": "assign", "card": card["id"], "steps": steps, "ms": mini(most, ceili(steps[-1]["at"] + steps[-1]["edge"]) + Ring.TAIL)}


static func offs(game: Dictionary, inputs: Array) -> Array[float]:
	return Ring.offs(game, inputs)


static func grade(game: Dictionary, inputs: Array) -> String:
	return Ring.grade(game, inputs)


static func after(game: Dictionary, inputs: Array) -> String:
	return Ring.after(game, inputs)


## Whom each spark goes to: {"points", "targets"}. One that nobody was pressed for follows the one before it, the first ones the next.
static func aim(game: Dictionary, inputs: Array) -> Dictionary:
	var steps: Array = game["steps"]
	var whom := []
	whom.resize(steps.size())
	for record: Variant in inputs:
		if record is Array and record.size() == 3 and record[0] is String and record[0] == Ring.PRESS and record[1] is int and (record[2] is int or record[2] is float) and is_finite(record[2]):
			var i := 0
			while i + 1 < steps.size() and record[2] >= (steps[i]["at"] + steps[i + 1]["at"]) / 2.0:
				i += 1
			if whom[i] == null:
				whom[i] = record[1]
	var last: Variant = null
	for one: Variant in whom:
		if one != null:
			last = one
			break
	for i in whom.size():
		last = whom[i] if whom[i] != null else last
		whom[i] = last
	return {"points": [], "targets": whom if last != null else []}


static func sample(game: Dictionary, want: String) -> Array:
	return Ring.sample(game, want)


static func faults(cards: Array) -> PackedStringArray:
	var out := Ring.timed(cards, ["first", "apart", "most", "sparks"])
	for card: Dictionary in cards:
		if int(card.get("params", {}).get("sparks", 0)) not in range(2, 6):
			out.append("%s: sparks is 2 to 5" % card.get("id"))
	return out
