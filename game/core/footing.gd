extends RefCounted
## Who can be thrown off their feet by a shove, and in the new way of fighting by a blow as well: the trip of a rogue,
## the open hand of a monk, the teeth of a wolf, the smite of a warlock, the tumble of a hill goliath. In the new way a boss
## falls only to whoever has run up to it. The server decides with it (sim/charge.gd) and the hint under the crosshair says
## the same, so nobody spends a shove on a foe who keeps standing. Spells and the master ask nobody.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Reach := preload("res://core/reach.gd")


## Why a shove will not throw this one down now, or "". steady: the tick until which it stands firm, is_rooted: see `rooted`.
static func holds(prone: bool, steady: int, tick: float, is_rooted := false) -> String:
	if prone: # and the rise already begun is not put back
		return "Враг уже лежит"
	if steady > tick:
		return "Враг крепко стоит: сбить можно через %d с" % ceili((steady - tick) / C.TPS)
	return "Босса валит только разбег: %d м бегом прямо на него" % HandRules.RUN_UP if is_rooted else ""


## Whether a blow that has landed throws this one down. In the old way always.
static func falls(way: String, prone: bool, steady: int, tick: float, is_rooted := false) -> bool:
	return way != Combat.NEW or holds(prone, steady, tick, is_rooted) == ""


## Whether this is a boss that whoever strikes has not run up to. kind: of the foe, at: where it stands, run: `run_up` of the hero.
static func rooted(way: String, kind: String, at: Vector3, run: Array, tick: float) -> bool:
	return way == Combat.NEW and boss(kind) and not (long_enough(run, tick) and _aside(run[0], run[1], at) <= HandRules.RUN_UP_SIDE)


static func boss(kind: String) -> bool:
	return C.MONSTERS.get(kind, {}).get("boss", false)


## One more step of a run: [where it began, where it is, the tick of the last step]. It goes on while it is straight, and a step
## that leads nowhere, into a wall or into the foe, neither adds to it nor ends it.
static func run_on(run: Array, before: Vector3, now: Vector3, tick: int) -> Array:
	if Reach.flat(before, now) < C.WALK_SPEED / C.TPS / 2.0:
		return run
	if run.is_empty() or tick - run[2] > HandRules.RUN_UP_LATE or Reach.flat(run[1], before) > HandRules.STEP_MOST or _aside(run[0], run[1], run[0] + now - before) > HandRules.RUN_UP_SIDE:
		return [before, now, tick]
	return [run[0], now, tick]


static func long_enough(run: Array, tick: float) -> bool:
	return not run.is_empty() and tick - run[2] <= HandRules.RUN_UP_LATE and Reach.flat(run[0], run[1]) >= HandRules.RUN_UP


## Degrees between the way of the run and the way from its beginning to this point.
static func _aside(from: Vector3, to: Vector3, point: Vector3) -> float:
	return absf(rad_to_deg(Vector2(to.x - from.x, to.z - from.z).angle_to(Vector2(point.x - from.x, point.z - from.z)))) if Reach.flat(from, to) > 0.0 else 0.0
