extends RefCounted
## The new way of fighting (core/combat.gd): what the player's own hand does instead of a d20.
## All its numbers, and the reckoning the server and the screen share. Angles are degrees over
## the floor, seen from whoever strikes.

const C := preload("res://core/config.gd")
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
const FUMBLED := 50 # of a blow that meets when the small game went wrong, docs/2d/DIFFICULTY.md
const WORDS := {"perfect": "идеально", "clean": "чисто", "poor": "вскользь", "fumble": "срыв"}

## Armour no longer turns a blow aside, it takes a part of the damage: [up to this AC, percent, the
## word]. Before a blow the player is told only the word and the part, the number after it.
const HIDES := [[13, 100, "лёгкая"], [16, 80, "средняя"], [99, 65, "тяжёлая"]]
## Whoever is this quick (the modifier of Dexterity) is a narrower mark.
const NIMBLE := 3
const NIMBLE_PART := 0.75
## A foe that has just struck is open: a perfect blow is critical for so long.
const OPEN_TICKS := 24
## Half the width of the weak place of a rope and of a lock, in metres. Neither is ever open.
const THING := 0.2
## The crosshair is over the shoulder, so the blow may point aside from the look, but not further.
const TURN := 40.0
## The server says beforehand what is forgiven against every foe and thing not further than this beyond the
## arm: enough for whoever runs up between two snapshots.
const FORESEEN := 3.0

# --- a blow nobody points ------------------------------------------------------

## A foe, and whoever follows a hero, throws no d20: whoever is still there when the blow comes is struck, and takes
## as great a part of the damage as the chance to be hit would be by the rules, between these two. It is
## (21 + the bonus - the armor) out of 20.
const CHANCES := [0.05, 0.95]
## Whoever answers a blow only when it is worth it does so against one that may bring somebody down: what the setting
## is called then, by the word it answers with.
const ANSWERS := {"shield": "Щит, если удар может свалить", "cut_save": "острое слово, если удар может свалить"}

# --- arrows ----------------------------------------------------------------------

## An archer gathers what lies this near, in metres, without a key and for nothing. Of the arrows that have struck a body
## every second one is whole (sim/quiver.gd).
const ARROW_NEAR := 1.2
const ARROW_HIGH := 0.3 # metres over the floor an arrow is looked for from
const ARROW_HEAPS := 40 # no more heaps than this: the next arrow goes to the nearest of them
const ARROW_FEW := 5 # with no more than this in the quiver the nearest heap is shown from anywhere

# --- a foe raises its arm --------------------------------------------------------

## The arm is up for no less than so many seconds: over a slow line there has to be time to see it and to press. What a line
## of C.MONSTERS says above that stays as it is.
const WINDUPS := {"plain": 0.8, "heavy": 1.1}

# --- a blow is met -------------------------------------------------------------

## A block raised in time turns the whole blow aside: that of an arm, and an arrow too for whoever holds a shield.
## In time is not earlier than so many seconds before it comes: [the bonus to hit of what it is met with, seconds],
## straight lines between them, and past the last one it goes on as between the last two.
const BLOCKS := [[0, 0.25], [5, 0.30], [7, 0.33], [9, 0.36]]
## A block that has met nothing leaves the arm out of place: the next one not sooner than in so many ticks. After
## one that has, at once.
const BLOCK_PAUSE := 30
## Whoever strikes has to be before the hero: so many degrees to each side of the look.
const BLOCK_SIDE := 60.0
## The press is judged by the moment the player saw, not older than so many ticks, see `believed`.
const BLOCK_LATE := 6
## Why a block would not help; the screen says it beforehand.
const BLOCK_NOT := {"turn": "повернитесь к врагу", "prone": "лёжа не закрыться", "unseen": "врага не видно", "arrow": "стрелу держит только щит: уйдите с полосы"}

# --- a place to get out of -------------------------------------------------------

## What comes over a place and is met by nothing: a wave, the light of the lantern, the cargo that falls. %d: percent of the damage
## for whoever stays, see `stayed`.
const LEAVE := {"wave": "не отбить: уйдите с полосы, иначе %d%% урона", "beam": "не отбить: уйдите с полосы, иначе %d%% урона", "cargo": "уйдите из-под груза, иначе %d%% урона"}
## Whoever has taken more than such a part of a blow that shoves falls out of the saddle, see sim/zone.gd.
const SADDLE := 0.5
const THROWN := " и вылетите из седла"
const PLACES := {"wave": "волна", "beam": "луч", "cargo": "груз"}
## What makes such a part smaller for whoever has it and says so: the ring makes the save good, the die of a bard adds its average, and
## inspiration lets a failed one be thrown again. In this order they are asked about too, see ASKED: the ring helps most, and the die is
## gone soon anyway.
const LEAVE_TICKS := 15 # whoever has stepped into a spell on the ground has this long to step out again, see sim/zone.gd
## Getting free by the key held down, see sim/wrest.gd: seconds, seconds for a point that is lacking, and the borders of it all.
const WREST := 1.5
const WREST_POINT := 0.15
const WREST_LEAST := 1.0
const WREST_MOST := 4.0
const WREST_AGAIN := 12 # ticks a fighter has to press the key once more after it was let go
const TERROR_TICKS := 90 # out of sight for so long the one who is feared is feared no more
const HELPS := ["evade", "bardic", "inspire"]
const BARDIC := (C.BARDIC_DIE + 1) / 2.0

# --- a sword that spoils the next attack ----------------------------------------

## Nearly every blow is a hit here, so one body has its attack spoiled by swords (the mastery "sap") once in so many ticks.
const SAP_AGAIN := C.ROUND

# --- a roll and a dash ---------------------------------------------------------

## A roll is the step aside of the old way, as far and as long. For so many seconds from the press whatever a foe does goes
## past the hero: a blow, an arrow, a wave, the light of the lantern.
const ROLL_SAFE := 0.2
## Breath comes back by itself, evenly, from nothing in so many ticks. A roll and a dash take a half of it each: two rolls
## in a row, and then a wait of nearly half a round.
const BREATH := C.ROUND
const ROLL_BREATH := BREATH / 2
const DASH_BREATH := BREATH / 2
## The key held as long as the roll goes on turns it into a dash, and the roll has paid its breath. It is an action of the
## rules, the whole of a turn, and lasts as long as any other dash (C.CUNNING_TICKS).
const DASH_AFTER := float(C.DODGE_TICKS) / C.TPS
const DASH_PAUSE := C.ROUND
## A run in walks of whoever runs: 5 m/s of an ordinary pace. The old way has its own, C.RUN_SPEED.
const RUN := 5.0 / C.WALK_SPEED
## Every tick of it takes so much of the breath, and none comes back meanwhile, nor in a roll or a dash: one round from the
## whole. When it is gone one walks until so much is back. While no foe is on the alert it takes nothing, see sim/breath.gd.
const RUN_BREATH := 1
const RUN_AGAIN := BREATH / 4
## A dash in walks: that of an action, and a shorter one for a bonus action (cunning, step of the wind, of an orc, Expeditious
## Retreat). After either one only walks until the turn it was taken in is over: else a bow would shoot and get away every turn.
const DASHES := {"main": 2.0, "bonus": 1.5}
const DASH_REST := C.ROUND - C.CUNNING_TICKS
## The server waits so many ticks after a roll for the dash that grows out of it: the way of the command.
const DASH_LATE := 10

# --- a slow line -----------------------------------------------------------------

## What the player presses gets to the server late by the way there and back. A blow that has come waits for it, and the
## strip on the player's screen runs ahead by what the wait does not cover: so a press in the last moment of the strip is in time on any
## line. The way is measured by the server, in milliseconds; less than this is only the waiting for the next frame and the next
## tick, which is there in one room too: nothing waits then. See sim/lag.gd.
const SLOW_FROM := 60
## A blow waits no longer than so many ticks, the last whole one within 150 ms, nor longer than the way takes.
const HOLD_MOST := 4
## So many of them are not promised on the strip: one is the server's own turn, one for a line that trembles or loses a packet.
const HOLD_SPARE := 2

## The picture on the screen is a little older than the line makes it: the figures of the foes run after the snapshots. By so many
## ticks over the way there and back; that way is never less than so many, in one room too. Measured, see tests/test_view_past.gd.
const EASED := 1.8
const PRESS := 0.55
## A blow and a shot of a hero look for a foe where the player saw it, but not further back than so many ticks: 0.2 s. So many are
## remembered: half a second. See sim/past.gd.
const LOOK_BACK := 6
const REMEMBERED := 15
## What is over it on a slow line the screen makes up for: it leads the foes on the way they go, by no more than so many ticks.
const AHEAD_MOST := 3.0
## A server that has stumbled for a moment is behind the clock of the screen, and it believes no press to be made later
## than now. So a strip says "now" by so many ticks later than the time for it begins, see `promised`.
const SCREEN_AHEAD := 1.0
## Whoever goes further than this in a tick has not walked there: a shove, not a step. In metres.
const STEP_MOST := 0.7

# --- to withdraw and to elude ----------------------------------------------------

## Both are an action of the rules, the whole of a turn. Eluding lasts until the next turn; a withdrawal as long as any other
## (C.CUNNING_TICKS). See sim/stance.gd.
const STANCE_PAUSE := C.ROUND
const ELUDE_TICKS := C.ROUND
## A foe withdraws too, at a walk, but not again for so long: two of them would back away for ever.
const WITHDRAW_AGAIN := 2 * C.ROUND

# --- a boss is thrown down -------------------------------------------------------

## A boss (the word in C.MONSTERS) falls only to whoever has run up to it: so many metres at a run straight at it, no more than so
## many degrees aside, and the blow comes not later than so many ticks after the last step. See core/footing.gd, sim/charge.gd.
const RUN_UP := 3.0
const RUN_UP_SIDE := 30.0
const RUN_UP_LATE := C.TPS / 2
## So many times in a fight a boss turns a failed save into a good one: only when it would lose an action or fall. sim/will.gd.
const BOSS_WILL := 3
## And it is stunned for so long, and not again for so long after that.
const BOSS_DAZE := 2 * C.TPS
const BOSS_DAZE_AGAIN := C.ROUND

# --- nobody plays this hero just now ----------------------------------------------

## The spans here are of people and lines, not of the rules: a longer turn does not change them.
## A hero whose player has lost the line eludes by itself, and foes pass it over: see sim/shelter.gd. A spell that has to be held
## goes after so long.
const LETS_GO := 6 * C.TPS
## Whoever comes back eludes so long, or until the first step or command.
const BACK_TICKS := 3 * C.TPS
## Gone again sooner than this after coming back: foes go on seeing the hero for so long. Else one could go and come by turns.
const BACK_AGAIN := 30 * C.TPS
const FORGET_TICKS := 6 * C.TPS
## Whoever writes in the chat or to the master and stands still eludes from so long after on: longer than a foe raises its arm for
## a plain blow, so it is no answer to one. It costs what Dodge costs: only while the action is there and is not used.
const WORDS_AFTER := C.TPS

# --- what a foe knows of the heroes ------------------------------------------------

## Eyes see so many degrees to each side of where the head is turned; how far is `sight` in C.MONSTERS. See sim/senses.gd.
const SIGHT_SIDE := 60.0
## From how many metres a hero is heard, whichever way the foe looks: standing, walking, walking in armour that
## rattles, and running, striking or casting aloud. Whoever hides is not heard at all.
const NOISES := {"still": 1.5, "walk": 4.0, "mail": 6.0, "loud": 9.0}
## Through a wall, as a part of that.
const THROUGH_WALL := 0.5
## A blow and the words of a spell are in the air for so long.
const LOUD_TICKS := C.TPS
## A foe that has noticed somebody calls its comrades from so many metres.
const CRY := 9.0
## At a noise it first stands and turns to it: 0.5 s, and so many degrees a second.
const PRICK_TICKS := 15
const TURN_PACE := 240.0
## The mark over it, that it has noticed somebody, is there for so long.
const NOTICED_TICKS := 45

# --- a reaction is asked for ----------------------------------------------------

## A blow that has found somebody waits so long for whoever may answer it: 0.6 s. After it a reaction to the wound may be
## asked for as long, and nothing waits for that. See sim/answers.gd.
const ASK_TICKS := 18
## What a hero is asked about, one thing at a time: the first of these that would help. The words are those of C.REACTIONS.
## The word of a bard is one answer: asked by hand it goes against the damage, "cut_save" is for the settings alone.
const ASKED := {
	"protect": "прикрыть щитом", "shield": "Щит", "dodge": "уклониться", "deflect": "отвести удар", "cut_damage": "острое слово",
	"evade": "кольцо уклонения", "bardic": "кость барда", "inspire": "вдохновение", "endure": "стойкость камня",
}
## These take no reaction.
const NO_REACTION := ["bardic", "inspire"]
## And after the blow, to whoever it has hurt; "kin_answer" is called as the gift of the kind is.
## Whoever walks out of the hero's reach is asked about in the same way: nothing waits, and the blow is pointed by hand.
const ASKED_AFTER := {"give_back": "вернуть удар", "rebuke": "Адское возмездие", "kin_answer": "", "leaving": "ударить вслед"}
## Such a blow gets so many metres further than the arm, as the foe goes on while the player makes up their mind: at a run
## it is less than this in the whole moment.
const FOLLOW := 4.0
## What it gives or costs, on the second line. The part of a blow that comes through is told in numbers before it.
const ANSWER_GIVES := {
	"dodge": "половина урона", "deflect": "урон меньше на 1d10 + 9", "cut_damage": "урон меньше на 1d8", "evade": "тратит заряд и реакцию", "bardic": "тратит кость", "inspire": "тратит вдохновение",
	"endure": "урон меньше на 1d12 + Телосложение", "give_back": "тратит сосредоточение", "rebuke": "тратит ячейку",
}
## These have no choice in them and no blow to wait with: they go by themselves whenever the setting is not "off".
const UNASKED := ["feather", "soft_landing"]
## The setting of R that is there only in the new way, and the first one in it: the player answers, key by key.
const ASK := "ask"
const ASK_WAY := [ASK, "по подсказке", []]
## A key with a second action on it (Settings.HOLDS): let go sooner than in so many seconds it was a short press.
const HOLD_AFTER := 0.25
## R held so many seconds goes over to the next setting, and on every so many more.
const RULE_AFTER := 0.5

# --- where a blow comes from ---------------------------------------------------

## The blade goes where the mouse goes: to the right means a stroke from the left. It changes no
## number of a hero's own blow; the side of a foe's is what a fighter meets, see COUNTERS.
const STROKES := {"left": "слева", "right": "справа", "over": "сверху", "thrust": "прямо"}
const THRUST := "thrust" # a still mouse, and whoever says nothing of it
## Only so long before the press the mouse is looked at, and it has to go at least so many degrees
## of the look (at the player's own mouse speed): less is a hand that trembles.
const SWAY_MSEC := 200
const SWAY_LEAST := 3.0
## A foe's blow comes from one of these sides, by the hands of whoever strikes. Facing each other, its left is on the hero's right: there the
## mouse goes with the block, up is towards the foe.
const SIDES := {"left": "вправо", "right": "влево", "over": "к врагу"}
## Those whose block to the side of the blow opens the foe for so long, and makes their next blow at it within RIPOSTE a perfect one.
const COUNTERS := ["fighter"]
const COUNTERED := 2 * C.TPS
const RIPOSTE := 8 * C.TPS

# --- an arrow, a bolt, a ray ---------------------------------------------------
# The path itself is core/flight.gd. A shot is counted in metres aside from the middle line of the
# body, a blow in degrees; the middle, the nimble and the shares are the same for both.

## What every +1 to hit forgives beyond the body itself, in metres: +5 is 15 cm.
const DRIFT := 0.03
## An arrow goes straight for its near range. Past it nothing is forgiven, as with any disadvantage,
## and it falls: by so many metres as far again as the near range, four times as many twice as far again.
const DROP := 0.5
## With a foe at arm's length nothing is forgiven either and the hands tremble: so many degrees to each
## side and up and down, and how many ticks each way there and back takes. Whoever waits for the
## middle of it hits.
const TREMBLE := Vector2(4.0, 2.5)
const TREMBLE_TICKS := Vector2(44, 30)
## The hand trembles as the player saw it when they pressed; an older or a later moment than so many
## ticks is not believed.
const LATE := 30
## A shot this close to a foe is told as a miss, "so many centimetres aside"; Seeking Spell turns it back.
const BESIDE := 1.0


## Degrees forgiven beyond the body.
static func grace(bonus: float, advantage: bool, disadvantage: bool) -> float:
	return _worth(bonus, advantage, disadvantage) * GRACE


## The same of a shot, in metres.
static func drift(bonus: float, advantage: bool, disadvantage: bool) -> float:
	return _worth(bonus, advantage, disadvantage) * DRIFT


## The bonus as it forgives.
static func _worth(bonus: float, advantage: bool, disadvantage: bool) -> float:
	if advantage and not disadvantage:
		return maxf(bonus * 2.0, LEAST_BONUS)
	return 0.0 if disadvantage and not advantage else maxf(bonus, 0.0)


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


## Which stroke a movement of the mouse is. sway: degrees over the screen, to the right and down.
static func stroke(sway: Vector2) -> String:
	if not sway.is_finite() or sway.length() < SWAY_LEAST:
		return THRUST
	if absf(sway.x) >= absf(sway.y):
		return "left" if sway.x > 0.0 else "right"
	return "over" if sway.y > 0.0 else THRUST


## Which side a block goes to with this movement of the mouse, a key of SIDES; "" for a still one and for one towards the hero himself.
static func side(sway: Vector2) -> String:
	if not sway.is_finite() or sway.length() < SWAY_LEAST:
		return ""
	if absf(sway.x) >= absf(sway.y):
		return "left" if sway.x > 0.0 else "right"
	return "over" if sway.y < 0.0 else ""


## How far from the middle of this body the line of the blow passes.
static func aside(from: Vector3, way: Vector3, body: Vector3) -> float:
	var to := Vector3(body.x - from.x, 0, body.z - from.z)
	return 0.0 if to.length() < 0.05 else rad_to_deg(way.angle_to(to))


## The zone of a blow: how far from the middle of the body it is still perfect, clean and poor.
## wide: half(), spare: grace(), or for a shot the radius of the body and drift(); kind: who strikes,
## dex: the modifier of the one struck.
static func zone(wide: float, spare: float, kind: String, dex: int) -> Array[float]:
	var part := NIMBLE_PART if dex >= NIMBLE else 1.0
	return [wide * part * float(MIDDLE_OF.get(kind, MIDDLE)), wide * part, (wide + spare) * part]


## How clean the blow is, "" past the zone. off: aside(), the rest: see zone().
static func judge(off: float, wide: float, spare: float, kind: String, dex: int) -> String:
	var borders := zone(wide, spare, kind, dex)
	for i in 3:
		if off <= borders[i]:
			return SHARES.keys()[i]
	return ""


## Percent of the damage that comes through this armour.
static func hide(armor: int) -> int:
	return _hide(armor)[1]


## Percent of the damage of a blow that has met so well.
static func share(clean: String) -> int:
	return SHARES.get(clean, FUMBLED)


static func hide_word(armor: int) -> String:
	return _hide(armor)[2]


static func _hide(armor: int) -> Array:
	for row: Array in HIDES:
		if armor <= row[0]:
			return row
	return HIDES[-1]


## The whole damage of a blow by both percents, rounded down; a hit is never for nothing.
static func dealt(total: int, share: int, hide_part: int) -> int:
	return maxi(1, total * share * hide_part / 10000) if total > 0 else 0


## The part of its damage a blow nobody points comes with. armor: with the cover, which is added to it.
static func chance(bonus: float, armor: int, advantage: bool, disadvantage: bool) -> float:
	var one := clampf((21.0 + bonus - armor) / 20.0, CHANCES[0], CHANCES[1])
	if advantage == disadvantage:
		return one
	return 1.0 - (1.0 - one) * (1.0 - one) if advantage else one * one


## So much of the damage, to the nearest whole number; a blow that has landed is never for nothing.
static func weighed(total: int, part: float) -> int:
	return maxi(1, roundi(total * part)) if total > 0 else 0


## Ticks a hero has to hold the key to get free of what holds them, see sim/wrest.gd: longer by a little for every point the bonus
## falls short of the difficulty.
static func wrest(bonus: int, dc: int, advantage: bool, disadvantage: bool) -> int:
	var seconds := WREST + WREST_POINT * maxi(0, dc - bonus)
	if advantage != disadvantage:
		seconds *= 0.5 if advantage else 2.0
	return roundi(clampf(seconds, WREST_LEAST, WREST_MOST) * C.TPS)


## The part of what covers a place that whoever has stayed there takes: the chance to fail the saving throw of the rules, and a half of
## the chance to make it where a good save takes a half. In whole percents, so that what the screen says is what comes.
## lucky: a halfling throws a 1 once more; twice: the whole throw is made again if it fails.
static func stayed(bonus: float, dc: int, advantage: bool, disadvantage: bool, half_too: bool, lucky := false, twice := false) -> float:
	var fails := clampf((dc - 1.0 - bonus) / 20.0, 0.0, 1.0)
	if lucky:
		fails = maxf(0.0, fails - (1.0 - fails) / 20.0)
	if advantage != disadvantage:
		fails = fails * fails if advantage else 1.0 - (1.0 - fails) * (1.0 - fails)
	if twice:
		fails *= fails
	return snappedf(fails + (1.0 - fails) / 2.0 if half_too else fails, 0.01)


## So much of the damage is that. Nothing at all only when nothing comes through.
static func taken(total: int, part: float) -> int:
	return weighed(total, part) if part > 0.0 else 0


## A part as the screen and the journal say it.
static func percent(part: float) -> int:
	return roundi(part * 100.0)


## For how many ticks the arm is up before this blow. move: of C.MONSTERS.
static func windup(move: Dictionary) -> int:
	return maxi(int(move["windup"]), roundi(WINDUPS["heavy" if move.get("heavy", false) else "plain"] * C.TPS))


## For how many seconds a block with this bonus stands.
static func block_window(bonus: float) -> float:
	var i := 1
	while i < BLOCKS.size() - 1 and bonus > BLOCKS[i][0]:
		i += 1
	var from: Array = BLOCKS[i - 1]
	var to: Array = BLOCKS[i]
	return maxf(BLOCKS[0][1], remap(bonus, from[0], to[0], from[1], to[1]))


## Whether a block raised at this moment meets a blow that comes at that one. Both in ticks, wide in seconds.
static func meets(pressed: float, comes: float, wide: float) -> bool:
	return pressed <= comes and comes - pressed <= wide * C.TPS + 0.001


## What a screen says of it: never sooner than the server would agree.
static func promised(pressed: float, comes: float, wide: float) -> bool:
	return meets(pressed, comes, wide - SCREEN_AHEAD / C.TPS)


## The way there and back in ticks, 0 when there is nothing to speak of. msec: as the server has measured it.
static func lag(msec: int) -> float:
	return 0.0 if msec < SLOW_FROM else msec * C.TPS / 1000.0


## For how many ticks a blow waits for whoever is so far away.
static func hold(slow: float) -> int:
	return mini(ceili(slow), HOLD_MOST)


## And for how many of them the steps of whoever walks out of it still come that were made before the end of the strip.
static func strides(slow: float) -> int:
	return maxi(hold(slow) - HOLD_SPARE, 0)


## By how many ticks the strip runs ahead of the last snapshot.
static func lead(slow: float) -> float:
	return slow + HOLD_SPARE - hold(slow) if slow > 0.0 else 0.0


## And how much of the strip of a question is not shown: an answer given later than that would not be in time.
static func unseen(slow: float) -> float:
	return slow + HOLD_SPARE if slow > 0.0 else 0.0


## How old the picture is in which the player has pressed, when the press gets there: in ticks. slow: see `lag`.
static func behind(slow: float) -> float:
	return minf(_picture(slow) - ahead(slow), LOOK_BACK)


## By how many ticks the screen leads the foes.
static func ahead(slow: float) -> float:
	return clampf(_picture(slow) - LOOK_BACK, 0.0, AHEAD_MOST)


## And how long ago it was pressed by the clock of that screen: it runs with the snapshots, only the figures come after.
static func late(slow: float) -> float:
	return minf(maxf(slow, PRESS), LOOK_BACK)


static func _picture(slow: float) -> float:
	return maxf(slow, PRESS) + EASED


## How far on the screen shows a foe from where the snapshot has it. before, now: two snapshots, so many ticks between them.
static func onward(before: Vector3, now: Vector3, ticks: int, slow: float) -> Vector3:
	var step := (now - before) / maxi(ticks, 1)
	return step * ahead(slow) if step.length() <= STEP_MOST else Vector3.ZERO


## The moment of a press that gets there at this tick. saw: what the client says of it. What has come so far cannot have been
## pressed just now, and nothing is older than the way.
static func believed(saw: Variant, tick: int, slow: float) -> float:
	var least := minf(ceilf(slow), BLOCK_LATE) if slow > 0.0 else float(BLOCK_LATE)
	var said: float = saw if saw is float and is_finite(saw) else float(tick)
	return clampf(said, tick - least, tick + 1.0 - (slow - lead(slow)))


## The breath of a hero, from 1 to 0. fresh: the tick it is whole again at.
static func breath(fresh: float, tick: float) -> float:
	return clampf(1.0 - (fresh - tick) / BREATH, 0.0, 1.0)


## For how many ticks there is not enough of it for this, 0 when there is.
static func breathless(fresh: float, tick: float, cost: int) -> float:
	return maxf(fresh - tick + cost - BREATH, 0.0)


## Whether whoever was out of breath, or was not, is now. fresh: see `breath`.
static func winded(fresh: float, tick: float, was: bool) -> bool:
	var there := BREATH - maxf(fresh - tick, 0.0)
	return there <= 0.0 or was and there < RUN_AGAIN


## For how many ticks the run key does nothing yet, 0 when one runs. dash: the tick the last dash is over at, 0 for none.
static func run_left(fresh: float, tick: float, is_winded: bool, dash: float) -> float:
	var wait := maxf(fresh - tick + RUN_AGAIN - BREATH, 0.0) if winded(fresh, tick, is_winded) else 0.0
	return maxf(wait, dash + DASH_REST - tick) if dash > 0.0 else wait


## Why there is no dash now, for a hero of the new way; "" when there is.
static func no_dash(fresh: float, tick: float, dash: float) -> String:
	if dash > tick:
		return "Вы и так в рывке"
	return out_of_breath(fresh, tick, DASH_BREATH)


static func out_of_breath(fresh: float, tick: float, cost: int) -> String:
	var wait := breathless(fresh, tick, cost)
	return "" if wait == 0.0 else "Вы запыхались: ещё " + seconds(wait)


## Why a sword will not spoil the next attack of this one, or "". again: the tick from which one may.
static func unsapped(again: int, tick: float) -> String:
	return "" if again <= tick else "Помеха ему от меча: снова через %d с" % ceili((again - tick) / C.TPS)


## Ticks as the player waits for them: never less than is left.
static func seconds(ticks: float) -> String:
	return "%.1f с" % (ceilf(ticks * 10.0 / C.TPS) / 10.0)


## When it will be whole again after this.
static func spent(fresh: int, tick: int, cost: int) -> int:
	return maxi(fresh, tick) + cost


## "×0,8" for the screen.
static func times(percent: int) -> String:
	return "×" + String.num(percent / 100.0, 2).replace(".", ",")


## The settings of R of this class in the new way.
static func ways(kind: String) -> Array:
	return [ASK_WAY] + C.REACTIONS[kind]
