extends RefCounted
## How wide the zones of a small game are for this hero: everything the rules count for him or against him makes them wider or narrower, so
## his numbers are seen on the screen. One function for the server and the panel. The model is docs/2d/DIFFICULTY.md.

const LIMITS := [0.35, 1.8]
const FIRST_TIME := 1.5 # a card this hero has never played
const HINDERED := 0.7 # disadvantage; advantage is a second try
## A check or a saving throw: a middling player gets through this much oftener than the die would, and never below or above these.
const HELP := 0.1
const GOALS := [0.3, 0.95]
const ERROR := 70.0 # ms, of a middling player
const GOOD := 80.0 # ms to either side of the middle that count as success with the ease of 1
## The chance to get through -> how many of his errors the zone has to be wide to either side: of the normal curve, straight in between.
const CURVE := [[0.3, 0.385], [0.5, 0.674], [0.7, 1.036], [0.85, 1.440], [0.95, 1.960]]


## Of the d20: bonus against dc, without advantage and disadvantage.
static func chance(bonus: float, dc: int) -> float:
	return clampf((21.0 - dc + bonus) / 20.0, 0.05, 0.95)


## The ease of a check or a saving throw the d20 would win with this chance.
static func of_chance(p: float) -> float:
	var goal := clampf(p + HELP, GOALS[0], GOALS[1])
	var wide: float = CURVE[-1][1]
	for i in CURVE.size() - 1:
		if goal <= CURVE[i + 1][0]:
			wide = remap(goal, CURVE[i][0], CURVE[i + 1][0], CURVE[i][1], CURVE[i + 1][1])
			break
	return ERROR * wide / GOOD


## With what goes over every game. known: he has played this card before.
static func whole(ease: float, hindered: bool, known: bool) -> float:
	return snappedf(clampf(ease * (HINDERED if hindered else 1.0), LIMITS[0], LIMITS[1]) * (1.0 if known else FIRST_TIME), 0.01)
