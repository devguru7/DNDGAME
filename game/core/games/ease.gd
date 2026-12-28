extends RefCounted
## How wide the zones of a small game are for this hero: everything the rules count for him or against him makes them wider or narrower, so
## his numbers are seen on the screen. One function for the server and the panel. The model is docs/2d/DIFFICULTY.md.

## Every point of the bonus to hit makes the zones so much wider than the one before; with ORDINARY they are as the engine has them.
const POINT := 1.06
const ORDINARY := 6.0
## A light weapon forgives, a heavy one does not, and less so to whoever is strong enough: "weight" of core/arms.gd and core/forms.gd.
const WEIGHTS := {"light": 1.12, "heavy": 0.86}
const HEAVY_FOR_STRONG := 0.93
const STRONG := 18 # strength or dexterity
## Of the circle of a slot, from a cantrip on: how many presses, how wide the zones, and how much narrower the last one is outside.
const CIRCLES := [[1, 1.0, 1.0], [2, 1.2, 0.95], [3, 1.0, 0.85], [3, 0.9, 0.8]]
const SHAKEN := 0.85 # struck while at it; the master may forbid it
const SHAKEN_TICKS := 45
const GATHERED := 1.2 # after so many games gone wrong running, up to the first that goes well
const SLIPS := 2
## How strict the games are: the player's choice, or the master's for all; "each" is a word of the master only.
const FEELS := {"soft": 1.25, "plain": 1.0, "hard": 0.85}
const FEEL_NAMES := {"soft": "мягко", "plain": "обычно", "hard": "жёстко"}
const ADVICE := [["hard", 57.0], ["plain", 90.0], ["soft", INF]] # who misses the middle by no more than so many ms on the average: half way between the three players of docs/2d/DIFFICULTY.md
const EACH := "each"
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


## Of a blow, a shot or a spell. strong: strength or dexterity from STRONG on; circle: of the slot, 0 for none.
static func of_blow(bonus: float, weight := "", strong := false, circle := 0) -> float:
	return pow(POINT, bonus - ORDINARY) * (HEAVY_FOR_STRONG if weight == "heavy" and strong else float(WEIGHTS.get(weight, 1.0))) * CIRCLES[circle][1]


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


## With what goes over every game. known: he has played this card before. more: the product of whatever else there is, FEELS and the like.
static func whole(ease: float, hindered: bool, known: bool, more := 1.0) -> float:
	return snappedf(clampf(ease * more * (HINDERED if hindered else 1.0), LIMITS[0], LIMITS[1]) * (1.0 if known else FIRST_TIME), 0.01)


## What a middling player's blow comes to with this ease, in hundredths of a plain one: every miss and every grade by its share. tries: of
## an advantage, the better counts.
static func expected(ease: float, tries := 1) -> float:
	var out := 0.0
	var before := 0.0
	for row: Array in [[35.0, 130.0], [GOOD, 100.0], [180.0, 70.0], [INF, 50.0]]:
		var within := 1.0 if row[0] == INF else 0.98 * _within(row[0] * ease / ERROR) # two of a hundred go nowhere at all
		var best := 1.0 - pow(1.0 - within, tries)
		out += (best - before) * row[1]
		before = best
	return out


## Of a normal curve, the part no further than so many errors from its middle.
static func _within(errors: float) -> float:
	var x := errors / sqrt(2.0)
	var t := 1.0 / (1.0 + 0.47047 * x)
	return 1.0 - (0.3480242 * t - 0.0958798 * t * t + 0.7478556 * t * t * t) * exp(-x * x)


## The word for the player, before he does it.
static func mark(ease: float, tries := 1) -> String:
	var worth := expected(ease, tries)
	return "легко" if worth >= 108.0 else "обычно" if worth >= 98.0 else "трудно" if worth >= 88.0 else "очень трудно"


## How strict the games should be, a key of FEELS, for whoever misses by so many ms on the average.
static func advised(mean: float) -> String:
	for row: Array in ADVICE:
		if mean <= row[1]:
			return row[0]
	return "soft"


## The better of two grades.
static func better(one: String, other: String) -> String:
	const ORDER := ["", "fumble", "poor", "clean", "perfect"]
	return one if ORDER.find(one) >= ORDER.find(other) else other
