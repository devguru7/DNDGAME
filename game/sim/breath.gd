extends RefCounted
## The new way of fighting: a run takes the breath of a hero, and while it takes it none comes back. Nobody gets away from a foe
## for ever: the breath is gone in some seconds, then one walks until a part of it is back. The numbers and the reckoning are
## core/hand.gd. A roll and the dashes pay in sim/roll.gd; here is what every step costs, and how fast it is.
## The body itself asks here in Actor.move_tick, on the server and on the player's screen alike, so whatever decides lies on
## the body: `gait`, `fresh_at`, `winded`, `dash_until`, `dash_short`.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")

## What a body moves by: as ever, for nothing, or for its breath.
const EVER := ""
const EASY := "easy"
const HARD := "hard"


## Of everybody this tick. While no foe is on the alert there is nobody to get away from, and a hero runs for nothing.
static func look(m: Node) -> void:
	var gait := EVER
	if m.combat == Combat.NEW:
		gait = EASY if m.gm_body == 0 and m.Grimoire.calm(m) else HARD
	for body: Node3D in m.actors.values():
		body.gait = gait if body.is_hero() else EVER


## Before the step of this tick: whoever has run out of breath gets it back to a certain part before they run again.
static func recover(body: Node3D, tick: int) -> void:
	if body.gait != EVER:
		body.winded = HandRules.winded(body.fresh_at, tick - 1, body.winded)


## Whether the run key does anything in this tick. A foe that withdraws, which is only in the new way, goes backwards and at a walk.
static func runs(body: Node3D, tick: int) -> bool:
	return body.running and not (body.gait == EVER and body.is_foe() and body.disengage_until > tick) and (body.gait != HARD or HandRules.run_left(body.fresh_at, tick - 1, body.winded, body.dash_until) == 0.0)


## The pace of a run and of a dash, in walks of this body.
static func run_pace(body: Node3D) -> float:
	return C.RUN_SPEED / C.WALK_SPEED if body.gait == EVER else HandRules.RUN


static func dash_pace(body: Node3D) -> float:
	return HandRules.DASHES["bonus" if body.gait != EVER and body.dash_short else "main"]


## A step has been made. ran: by the run key; a roll and a dash only keep the breath from coming back.
static func take(body: Node3D, tick: int, ran: bool) -> void:
	if body.gait == HARD and (ran or body.dodge_until >= tick or body.dash_until > tick):
		body.fresh_at = HandRules.spent(body.fresh_at, tick - 1, 1 + (HandRules.RUN_BREATH if ran else 0))
