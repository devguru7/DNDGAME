extends RefCounted
## The new way of fighting (core/combat.gd): what the player's own hand does instead of a d20.
## All its numbers, and the reckoning the server and the screen share. Angles are degrees over
## the floor, seen from whoever strikes.

const Reach := preload("res://core/reach.gd")

# --- a blow at arm's length ----------------------------------------------------

## What every +1 to hit forgives beyond the body itself.
const GRACE := 2.0
## With advantage the grace is doubled, and is never less than such a bonus gives.
const LEAST_BONUS := 5
## Bless and Bane are a d4 on the roll; there is no roll, so they weigh as its average.
const BLESSING := 2.5
## The middle of the body, as a part of its width: a perfect blow. A champion's is wider.
const MIDDLE := 0.35
const MIDDLE_OF := {"fighter": 0.5}
## How clean the blow is -> percent of the damage. Only the hand makes it perfect: whoever is
## struck thanks to the grace is struck poorly.
const SHARES := {"perfect": 130, "clean": 100, "poor": 70}
const WORDS := {"perfect": "идеально", "clean": "чисто", "poor": "вскользь"}
## Armour no longer turns a blow aside, it takes a part of the damage: [up to this AC, percent].
const HIDES := [[13, 100], [16, 80], [99, 65]]
## Whoever is this quick (the modifier of Dexterity) is a narrower mark.
const NIMBLE := 3
const NIMBLE_PART := 0.75
## A foe that has just struck is open: a perfect blow is critical for so long.
const OPEN_TICKS := 24
## The crosshair is over the shoulder, so the blow may point aside from the look, but not further.
const TURN := 40.0


## Degrees forgiven beyond the body.
static func grace(bonus: float, advantage: bool, disadvantage: bool) -> float:
	if advantage and not disadvantage:
		return maxf(bonus * 2.0, LEAST_BONUS) * GRACE
	return 0.0 if disadvantage and not advantage else maxf(bonus, 0.0) * GRACE


## Half of the width a body shows from here.
static func half(from: Vector3, body: Vector3, radius: float) -> float:
	return rad_to_deg(asin(clampf(radius / maxf(Reach.flat(from, body), 0.01), 0.0, 1.0)))


## Where a blow aimed at this point goes: no further aside from the look than TURN.
static func line(from: Vector3, look: Vector3, point: Vector3) -> Vector3:
	var to := Vector3(point.x - from.x, 0, point.z - from.z)
	if to.length() < 0.05 or not to.is_finite():
		return look
	var turn := rad_to_deg(look.signed_angle_to(to, Vector3.UP))
	return look.rotated(Vector3.UP, deg_to_rad(clampf(turn, -TURN, TURN)))


## How far from the middle of this body the line of the blow passes.
static func aside(from: Vector3, way: Vector3, body: Vector3) -> float:
	var to := Vector3(body.x - from.x, 0, body.z - from.z)
	return 0.0 if to.length() < 0.05 else rad_to_deg(way.angle_to(to))


## How clean the blow is, "" past the body. off: aside(), wide: half(), kind: who strikes,
## dex: the modifier of the one struck.
static func judge(off: float, wide: float, spare: float, kind: String, dex: int) -> String:
	var part := NIMBLE_PART if dex >= NIMBLE else 1.0
	if off <= wide * part * float(MIDDLE_OF.get(kind, MIDDLE)):
		return "perfect"
	if off <= wide * part:
		return "clean"
	return "poor" if off <= (wide + spare) * part else ""


## Percent of the damage that comes through this armour.
static func hide(armor: int) -> int:
	for row: Array in HIDES:
		if armor <= row[0]:
			return row[1]
	return HIDES[-1][1]


## The whole damage of a blow by both percents, rounded down; a hit is never for nothing.
static func dealt(total: int, share: int, hide_part: int) -> int:
	return maxi(1, total * share * hide_part / 10000) if total > 0 else 0


## "×0,8" for the screen.
static func times(percent: int) -> String:
	return "×" + String.num(percent / 100.0, 2).replace(".", ",")
