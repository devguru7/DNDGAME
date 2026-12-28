extends RefCounted
## The pace of a fight: whether a creature, hero or monster, may act, take a bonus action, react, and
## what that costs. Nobody else asks these clocks or moves them: the body only keeps them, the save
## writes them down and the screen is shown them. Another pace is a change of this file and of core/turns.gd,
## which reckons what is ready for the server and the screen alike.
## In the old way every deed has a pause of its own. In the new way a hero has turns: whatever takes the action takes
## the whole of a round, however short the pause it asks for, and only the blows of one Attack action follow each other at that pause.
## Monsters and companions strike at their own pace in both.
## A deed pays with `spend_…`; what others do to somebody's time is `delay_…` and `hurry_main`.
## Every function takes the match. All spans are in ticks.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Turns := preload("res://core/turns.gd")
const Actor := preload("res://sim/actor.gd")


## Whether this body has turns: one action in a round.
static func by_turns(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and actor.is_hero()


# --- whether it is time ----------------------------------------------------------

## The whole action.
static func main_ready(m: Node, actor: Actor) -> bool:
	return main_left(m, actor) == 0


## One blow of an Attack action: the first, or one that is left of it.
static func blow_ready(m: Node, actor: Actor) -> bool:
	return blow_left(m, actor) == 0


## For what takes a moment and no action, such as putting on a cloak. Without turns the two are the same.
static func hands_free(m: Node, actor: Actor) -> bool:
	return m.tick >= actor.hands_at if by_turns(m, actor) else main_ready(m, actor)


static func bonus_ready(m: Node, actor: Actor) -> bool:
	return m.tick >= actor.bonus_ready_at


## The clock alone. Whether the creature is able to react at all is asked of Reactions.ready.
static func reaction_ready(m: Node, actor: Actor) -> bool:
	return m.tick >= actor.reaction_ready_at


## How long the action is still to wait for, 0 when it is ready.
static func main_left(m: Node, actor: Actor) -> int:
	return int(Turns.left(actor.clocks(), Turns.ACTION, m.tick))


static func blow_left(m: Node, actor: Actor) -> int:
	return int(Turns.left(actor.clocks(), Turns.BLOW, m.tick))


## The whole action, when it is for a spell or for a thing that casts one.
static func spell_left(m: Node, actor: Actor) -> int:
	return int(Turns.left(actor.clocks(), Turns.MAGIC, m.tick))


## How long until the left button does something: for some it is a blow, for others a spell and the whole action.
static func button_left(m: Node, actor: Actor) -> int:
	return blow_left(m, actor) if _blows(actor) > 0 else spell_left(m, actor)


## What to tell the player whose action is not ready, "" when it is.
static func main_refusal(m: Node, actor: Actor) -> String:
	return _refusal(m, actor, main_left(m, actor), "Действие ещё не восстановилось", "Действие этого хода уже потрачено")


static func spell_refusal(m: Node, actor: Actor) -> String:
	var wait := spell_left(m, actor)
	var spent := "Действие этого хода уже потрачено" if wait == main_left(m, actor) else "Всплеск действий — не для магии, своё действие потрачено"
	return _refusal(m, actor, wait, "Действие ещё не восстановилось", spent)


## old: what the old way calls it.
static func blow_refusal(m: Node, actor: Actor, old := "Действие ещё не восстановилось") -> String:
	return _refusal(m, actor, blow_left(m, actor), old, "Удары этого хода уже потрачены")


## Beside blow_refusal, of a shove alone.
static func shove_refusal(m: Node, actor: Actor) -> String:
	return Turns.shoved(actor.clocks(), m.tick)


## The same of the left button, whichever of the two it needs.
static func button_refusal(m: Node, actor: Actor) -> String:
	if not by_turns(m, actor):
		return "" if main_ready(m, actor) else "Атака ещё не восстановилась"
	return blow_refusal(m, actor) if _blows(actor) > 0 else spell_refusal(m, actor)


static func bonus_refusal(m: Node, actor: Actor) -> String:
	return _refusal(m, actor, maxi(actor.bonus_ready_at - m.tick, 0), "Бонусное действие ещё не восстановилось", "Бонусное действие этого хода уже потрачено")


## The hands are in the way only of what the turn still has.
static func _refusal(m: Node, actor: Actor, wait: int, old: String, turn: String) -> String:
	if wait == 0:
		return ""
	if not by_turns(m, actor):
		return old
	return "%s: ещё %s" % ["Руки ещё заняты" if wait == actor.hands_at - m.tick else turn, HandRules.seconds(wait)]


# --- a deed is paid for ----------------------------------------------------------

## A whole action. ticks: until the next one, where there are no turns.
## A spell asks spell_refusal first, so it never comes here for the one more action of the surge.
static func spend_main(m: Node, actor: Actor, ticks: int) -> void:
	if by_turns(m, actor):
		_take_action(m, actor)
		actor.hands_at = maxi(actor.hands_at, m.tick + Turns.PAUSE)
	else:
		actor.attack_ready_at = m.tick + ticks


## One blow of the Attack action. ticks: until the next one.
static func spend_blow(m: Node, actor: Actor, ticks: int) -> void:
	if not by_turns(m, actor):
		actor.attack_ready_at = m.tick + ticks
		return
	if Turns.blows(actor.clocks(), m.tick) > 0:
		actor.blows -= 1
	else:
		_take_action(m, actor)
		actor.blows = maxi(_blows(actor), 1) - 1
		actor.blows_until = m.tick + C.ROUND
		actor.shoved = false
	actor.hands_at = m.tick + ticks


## The same when the blow is a shove: one in an action. Which action the next blow would be of, core/turns.gd knows.
static func spend_shove(m: Node, actor: Actor, ticks: int) -> void:
	spend_blow(m, actor, ticks)
	actor.shoved = by_turns(m, actor)


## The action of this turn, or the one more there is.
static func _take_action(m: Node, actor: Actor) -> void:
	if m.tick < actor.attack_ready_at and actor.extra_until > m.tick:
		actor.extra_until = 0
	else:
		actor.attack_ready_at = m.tick + C.ROUND


static func _blows(actor: Actor) -> int:
	return Turns.of_action(actor.kind, actor.weapon, actor.form, actor.gifts)


static func spend_bonus(m: Node, actor: Actor) -> void:
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS


## The clock alone: Reactions.spend also tells everybody what was done.
static func spend_reaction(m: Node, actor: Actor) -> void:
	actor.reaction_ready_at = m.tick + C.REACTION_TICKS


## The master has let a spell happen, whether the action was there or not.
static func owe_main(m: Node, actor: Actor, ticks: int) -> void:
	if by_turns(m, actor):
		spend_main(m, actor, ticks)
	else:
		delay_main(m, actor, ticks)


# --- somebody's time is taken or given back --------------------------------------

## The hands are busy for so long, or somebody keeps them from acting; a longer wait stays as it is. It is not the action of the
## turn that is spent on it.
static func delay_main(m: Node, actor: Actor, ticks: int) -> void:
	if by_turns(m, actor):
		actor.hands_at = maxi(actor.hands_at, m.tick + ticks)
	else:
		actor.attack_ready_at = maxi(actor.attack_ready_at, m.tick + ticks)


## The next action comes so much later than it would have.
static func put_off_main(m: Node, actor: Actor, ticks: int) -> void:
	delay_main(m, actor, maxi(0, (actor.hands_at if by_turns(m, actor) else actor.attack_ready_at) - m.tick) + ticks)


static func delay_bonus(m: Node, actor: Actor, ticks: int) -> void:
	actor.bonus_ready_at = maxi(actor.bonus_ready_at, m.tick + ticks)


static func delay_reaction(m: Node, actor: Actor, ticks: int) -> void:
	actor.reaction_ready_at = maxi(actor.reaction_ready_at, m.tick + ticks)


## The action comes back sooner: at once or after so many ticks, never later than it would.
static func hurry_main(m: Node, actor: Actor, ticks := 0) -> void:
	actor.attack_ready_at = mini(actor.attack_ready_at, m.tick + ticks)
	actor.hands_at = mini(actor.hands_at, m.tick + ticks)


## One more action, for anything but a spell, for so long as a turn lasts. Where there are no turns the action comes back at once instead.
static func one_more_action(m: Node, actor: Actor) -> void:
	if by_turns(m, actor):
		actor.extra_until = m.tick + C.ROUND
		actor.hands_at = mini(actor.hands_at, m.tick)
	else:
		hurry_main(m, actor)


## One more blow after the one just made, not sooner than in so many ticks. Whether it gave anything.
static func one_more_blow(m: Node, actor: Actor, ticks: int) -> bool:
	if by_turns(m, actor):
		actor.blows = Turns.blows(actor.clocks(), m.tick) + 1
		actor.blows_until = m.tick + C.ROUND
		actor.hands_at = mini(actor.hands_at, m.tick + ticks)
		return true
	if main_left(m, actor) <= ticks:
		return false
	hurry_main(m, actor, ticks)
	return true


# --- whether anything was done meanwhile -----------------------------------------

## To be kept and shown to `idle_since` later; it lies in the save.
static func stamp(actor: Actor) -> Dictionary:
	return {"main": actor.attack_ready_at, "bonus": actor.bonus_ready_at, "turn": [actor.hands_at, actor.blows, actor.extra_until]}


## Neither an action nor a bonus action since that stamp.
static func idle_since(actor: Actor, kept: Dictionary) -> bool:
	var now := stamp(actor)
	return now["main"] == kept["main"] and now["bonus"] == kept["bonus"] and now["turn"] == kept.get("turn", now["turn"])


## The same of the action alone, whatever the hands are busy with: another one here later, and a blow or an action has been paid for.
static func paid(actor: Actor) -> Array:
	return [actor.attack_ready_at, actor.blows, actor.extra_until]
