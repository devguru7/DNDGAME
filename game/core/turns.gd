extends RefCounted
## The turn of a hero in the new way of fighting (core/combat.gd): one action, one bonus action and one reaction in a round
## (C.ROUND), each back a whole round after it was taken. This is the one reckoning of what is ready: the server refuses by it
## (sim/tempo.gd) and the screen shows it (view/turn_bar.gd, the line of the keys, the places of spells). In the old way the
## same functions answer by the clocks alone.
##
## clocks: Actor.clocks(), which is also in the snapshot of every body. "attack_ready", "bonus_ready", "reaction_ready": the tick
## each is back at. Of a hero in the new way, and only when there is something to tell: "hands", the tick the next blow may begin
## at; "blows", what is left of an Attack action begun, good until "blows_until", "shoved" when a shove was among those made;
## "extra", until when one more action is there, not for magic.

const C := preload("res://core/config.gd")
const Forms := preload("res://core/forms.gd")

const ACTION := "action" # a whole one
const MAGIC := "magic" # a whole one for a spell: the one more there is of the surge will not do
const BLOW := "blow" # one blow of the Attack action, the first or one that is left of it
const BONUS := "bonus"
const REACTION := "reaction"
## The hands need a moment between an action and whatever follows it, when there is something to follow.
const PAUSE := C.SURGE_INTERVAL


## Ticks until this may be done, 0 when it may.
static func left(clocks: Dictionary, what: String, tick: float) -> float:
	match what:
		BONUS:
			return maxf(clocks["bonus_ready"] - tick, 0.0)
		REACTION:
			return maxf(clocks["reaction_ready"] - tick, 0.0)
	var hands := maxf(clocks.get("hands", 0) - tick, 0.0)
	if what == BLOW and blows(clocks, tick + hands) > 0 or what != MAGIC and clocks.get("extra", 0) > tick + hands:
		return hands
	return maxf(clocks["attack_ready"] - tick, hands)


## How many blows are left of the Attack action begun.
static func blows(clocks: Dictionary, tick: float) -> int:
	return clocks.get("blows", 0) if clocks.get("blows_until", 0) > tick else 0


## Why the next blow may not be a shove, though it may be a blow: one in an action. "" when it may.
static func shoved(clocks: Dictionary, tick: float) -> String:
	return "Толчок — раз за действие, остался удар" if clocks.get("shoved", false) and blows(clocks, tick) > 0 else ""


## How many blows the left button makes of one action; 0 when it is a spell, which takes the whole of it. form: of a druid, "".
static func of_action(kind: String, weapon: String, form: String, gifts: Array) -> int:
	if form != "":
		return 2 if Forms.ALL[form].get("pair", false) else 1
	if kind == "warlock":
		return 0 if weapon != "blade" else 2 if "thirsting" in gifts else 1
	return 2 if kind in C.TWICE else int(kind in C.BLOWS)


## What the left button of this hero needs, and how much it does, by the snapshot.
static func by_button(state: Dictionary) -> int:
	return of_action(state["kind"], state["weapon"], state["form"], state.get("pact", {}).get("gifts", []))


static func button(state: Dictionary) -> String:
	return BLOW if by_button(state) > 0 else MAGIC
