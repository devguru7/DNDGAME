extends RefCounted
## The new way of fighting (core/combat.gd): the path of whatever a hero sends flying where the
## player looks, and whom it meets. The server decides with it and the screen promises by it before the
## shot, with the same bodies, the same fall and the same trembling hand. Its numbers are in core/hand.gd.
## The arrows of the lookout and of the raised dead go the same way, only nobody's hand points them.

const C := preload("res://core/config.gd")
const Forms := preload("res://core/forms.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Hand := preload("res://core/hand.gd")

const STEP := 1.5 # metres of a falling path counted as a straight line
const LYING := 0.6 # how high a body on the floor is


## Where it leaves for: at the point looked at, no further aside from the look over the floor than a
## blow may go. tick: of the press, when the hands tremble; -1: they do not.
static func way(eye: Vector3, look: Vector3, point: Vector3, tick := -1) -> Vector3:
	var over := Hand.line(eye, look, point).normalized()
	var rise := atan2(point.y - eye.y, maxf(Vector2(point.x - eye.x, point.z - eye.z).length(), 0.05)) if point.is_finite() else 0.0
	if tick >= 0:
		var off := tremble(tick)
		over = over.rotated(Vector3.UP, -deg_to_rad(off.x))
		rise = clampf(rise + deg_to_rad(off.y), -1.55, 1.55)
	return over * cos(rise) + Vector3.UP * sin(rise)


## Degrees to the right and up.
static func tremble(tick: int) -> Vector2:
	return Vector2(sin(TAU * tick / Hand.TREMBLE_TICKS.x), sin(TAU * tick / Hand.TREMBLE_TICKS.y)) * Hand.TREMBLE


## How much lower than the look it is after so many metres. near: its near range, INF for what never falls.
static func drop(gone: float, near: float) -> float:
	return Hand.DROP * pow(maxf(gone - near, 0.0) / near, 2.0)


## Somebody who may be met, as a line with a width. id: whatever the caller calls it.
static func body(id: Variant, kind: String, foot: Vector3, prone: bool) -> Dictionary:
	var stats: Dictionary = C.MONSTERS[kind]
	var radius: float = stats["radius"]
	var tall: float = LYING if prone else float(stats.get("stature", Forms.TALL))
	return {"id": id, "low": foot + Vector3(0, minf(radius, tall / 2 - 0.01), 0), "high": foot + Vector3(0, maxf(tall - radius, tall / 2 + 0.01), 0),
		"radius": radius, "dex": int(stats["dex_save"])}


## The same of a hero or of whoever follows one, before an arrow that is not pointed by a hand: aside,
## metres from the whole body, as tall as it is now, that are still a hit.
static func figure(id: int, foot: Vector3, tall: float, prone: bool, aside: float) -> Dictionary:
	return {"id": id, "low": foot, "high": foot + Vector3(0, LYING if prone else tall, 0), "radius": aside, "dex": 0}


## The same of a rope or a lock.
static func thing(id: String, point: Vector3) -> Dictionary:
	return {"id": id, "low": point - Vector3(0, 0.01, 0), "high": point + Vector3(0, 0.01, 0), "radius": Hand.THING, "dex": 0}


## Where a wall of wind lies across this straight way, INF when none does. winds: charms, "at" and "dir" of each.
static func gust(winds: Array, from: Vector3, to: Vector3) -> Vector3:
	for wind: Dictionary in winds:
		var at: Vector3 = wind["at"]
		var dir: Vector3 = wind["dir"]
		var across := Vector3(dir.z, 0, -dir.x)
		var near := (from - at).dot(across)
		var far := (to - at).dot(across)
		if signf(near) == signf(far) or is_equal_approx(near, far):
			continue
		var middle := from.lerp(to, near / (near - far))
		if absf((middle - at).dot(dir)) <= float(Grimoire.ALL["wind_wall"]["wall"]) / 2 and absf(middle.y - at.y) < 4.5:
			return middle
	return Vector3.INF


## The whole flight. marks: body() and thing(), each with "odds": [bonus, advantage, disadvantage] of this
## shot, [] for a foe the hero does not see. kind: who shoots, near and far: the ranges, seeks: whether
## Seeking Spell waits for a miss; winds: the walls of wind in its way (see gust), none for what they do not stop.
## Whoever is met without any forgiveness stops it, the first on the way; only when it passes
## everybody the bonus helps, and gives it the closest one. Returns {"by": the id of who is met or
## missed closely, null for nobody, "clean": how well, "" for a miss, "gap": metres from its middle, "at": the
## point of the path beside it, "gone": metres to there, "long": whether that is past the near range, "sought", "to": where it
## all ends, "wall": in something solid, "wind": swept away there}.
static func course(space: PhysicsDirectSpaceState3D, eye: Vector3, dir: Vector3, near: float, far: float, marks: Array, kind: String, seeks := false, winds: Array = []) -> Dictionary:
	var out := {"by": null, "clean": "", "gap": 0.0, "at": eye, "gone": 0.0, "long": false, "sought": false, "to": eye, "wall": false, "wind": false}
	var passed: Array = marks.map(func(_mark: Dictionary) -> Array: return [INF, 0.0, eye, eye]) # metres aside, gone, the point of the path, of the body
	var from := eye
	var gone := 0.0
	while gone < far and not out["wall"] and not out["wind"]:
		var next := minf(near if gone < near else gone + STEP, far)
		var to := eye + dir * next - Vector3(0, drop(next, near), 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, C.SOLID))
		if not hit.is_empty():
			to = hit["position"]
			out["wall"] = true
		var swept := gust(winds, from, to)
		if swept.is_finite():
			to = swept
			out.merge({"wall": false, "wind": true}, true)
		for i in marks.size():
			var close := Geometry3D.get_closest_points_between_segments(from, to, marks[i]["low"], marks[i]["high"])
			var aside := close[0].distance_to(close[1])
			if aside < passed[i][0] and (close[1] - eye).dot(dir) > 0.0: # nobody is shot behind the back
				passed[i] = [aside, gone + from.distance_to(close[0]), close[0], close[1]]
		from = to
		gone = next
	out["to"] = from
	var best := [3, INF] # how sure it is, and what decides between two equally sure
	for i in marks.size():
		var mark: Dictionary = marks[i]
		if passed[i][0] == INF:
			continue
		var odds: Array = mark["odds"]
		var long: bool = passed[i][1] > near
		var spare := Hand.drift(odds[0], odds[1], odds[2] or long) if not odds.is_empty() else 0.0
		var clean := Hand.judge(passed[i][0], mark["radius"], spare, kind, mark["dex"])
		var over: float = passed[i][0] - Hand.zone(mark["radius"], spare, kind, mark["dex"])[1]
		var rank := [0, passed[i][1]] if over <= 0.0 else [1 if clean != "" else 2, over]
		if rank[0] == 2 and (over > Hand.BESIDE or odds.is_empty()) or rank[0] > best[0] or rank[0] == best[0] and rank[1] >= best[1]:
			continue
		if gust(winds, passed[i][2] - dir * 0.05, passed[i][3]).is_finite() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(passed[i][2] - dir * 0.05, passed[i][3], C.SOLID)).is_empty():
			continue # it is on the other side of what has stopped the shot
		best = rank
		out.merge({"by": mark["id"], "clean": clean, "gap": passed[i][0], "at": passed[i][2], "gone": passed[i][1], "long": long}, true)
	if best[0] == 2 and seeks and out["by"] is int:
		out.merge({"clean": "poor", "sought": true}, true)
	if out["clean"] != "":
		out["to"] = out["at"]
	return out


## Why a shot is not loosed at all, "" when it is: the server refuses by it, the screen warns by it. away:
## metres to the point looked at. keeps: it costs too much to be loosed at nobody. things: it harms the rope and the braces, too.
static func refusal(met: Dictionary, away: float, far: float, keeps: bool, things: bool) -> String:
	if away > far:
		return "Слишком далеко: до %d м" % far
	if keeps and met["by"] == null and not met["wind"]:
		return "Наведите на врага, верёвку или скобу" if things else "Наведите на врага"
	return ""
