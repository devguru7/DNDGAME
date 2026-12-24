extends RefCounted
## The pace of a fight: whether a creature, hero or monster, may act, take a bonus action, react, and
## what that costs. Nobody else asks these clocks or moves them: the body only keeps them, the save
## writes them down and the screen is shown them. Another pace is a change of this file.
## A deed pays with `spend_…`; what others do to somebody's time is `delay_…` and `hurry_main`.
## Every function takes the match. All spans are in ticks.

const C := preload("res://core/config.gd")
const Actor := preload("res://sim/actor.gd")


# --- whether it is time ----------------------------------------------------------

static func main_ready(m: Node, actor: Actor) -> bool:
	return m.tick >= actor.attack_ready_at


static func bonus_ready(m: Node, actor: Actor) -> bool:
	return m.tick >= actor.bonus_ready_at


## The clock alone. Whether the creature is able to react at all is asked of Reactions.ready.
static func reaction_ready(m: Node, actor: Actor) -> bool:
	return m.tick >= actor.reaction_ready_at


## How long the action is still to wait for, 0 when it is ready.
static func main_left(m: Node, actor: Actor) -> int:
	return maxi(actor.attack_ready_at - m.tick, 0)


## What to tell the player whose action is not ready, "" when it is.
static func main_refusal(m: Node, actor: Actor) -> String:
	return "" if main_ready(m, actor) else "Действие ещё не восстановилось"


static func bonus_refusal(m: Node, actor: Actor) -> String:
	return "" if bonus_ready(m, actor) else "Бонусное действие ещё не восстановилось"


# --- a deed is paid for ----------------------------------------------------------

## An action or one blow of it. ticks: until the next one.
static func spend_main(m: Node, actor: Actor, ticks: int) -> void:
	actor.attack_ready_at = m.tick + ticks


static func spend_bonus(m: Node, actor: Actor) -> void:
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS


## The clock alone: Reactions.spend also tells everybody what was done.
static func spend_reaction(m: Node, actor: Actor) -> void:
	actor.reaction_ready_at = m.tick + C.REACTION_TICKS


# --- somebody's time is taken or given back --------------------------------------

## No action for so long; a longer wait stays as it is.
static func delay_main(m: Node, actor: Actor, ticks: int) -> void:
	actor.attack_ready_at = maxi(actor.attack_ready_at, m.tick + ticks)


static func delay_bonus(m: Node, actor: Actor, ticks: int) -> void:
	actor.bonus_ready_at = maxi(actor.bonus_ready_at, m.tick + ticks)


static func delay_reaction(m: Node, actor: Actor, ticks: int) -> void:
	actor.reaction_ready_at = maxi(actor.reaction_ready_at, m.tick + ticks)


## The action comes back sooner: at once or after so many ticks, never later than it would.
static func hurry_main(m: Node, actor: Actor, ticks := 0) -> void:
	actor.attack_ready_at = mini(actor.attack_ready_at, m.tick + ticks)


# --- whether anything was done meanwhile -----------------------------------------

## To be kept and shown to `idle_since` later; it lies in the save.
static func stamp(actor: Actor) -> Dictionary:
	return {"main": actor.attack_ready_at, "bonus": actor.bonus_ready_at}


## Neither an action nor a bonus action since that stamp.
static func idle_since(actor: Actor, kept: Dictionary) -> bool:
	return actor.attack_ready_at == kept["main"] and actor.bonus_ready_at == kept["bonus"]
