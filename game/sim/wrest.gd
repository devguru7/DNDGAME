extends RefCounted
## The new way of fighting: getting free by one's own strength. Whoever is held by a foe, by roots or a web holds the key of deeds down,
## and there is no d20: what the check of the rules would add makes the time shorter (HandRules.wrest). It is the whole action, and it
## is spent when the hold gives, not before; a wound does not stop it, letting go does. A hero in terror comes to when the one they
## fear has been out of their sight for a while, and at once when a bard speaks to them.
## Foes, companions and the old way throw their dice as before: Druid.struggle, Powers._held, Sorcerer._terror.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Druid := preload("res://sim/druid.gd")
const Powers := preload("res://sim/powers.gd")
const Tempo := preload("res://sim/tempo.gd")

const WORK := "wrest" # the word of it in Actor.channel_kind
const GRIP := "grip"


## Whether this one gets free by the key and not by the dice.
static func by_hand(m: Node, actor: Actor) -> bool:
	return m.combat == Combat.NEW and actor.is_hero()


## What holds this hero: GRIP, a word of Druid.BONDS or "".
static func held(actor: Actor) -> String:
	return GRIP if actor.grappled_by != 0 else Druid.bonds(actor)


## Ticks to hold the key. Out of a grip a quick hero slips as well as a strong one tears it.
static func needs(m: Node, actor: Actor) -> int:
	var what := held(actor)
	if what == "":
		return 0
	var dc := Druid.bond_of(actor, what) if what != GRIP else C.FIST_DC
	var strong: Dictionary = Powers.tilt(m, actor, "athletics")
	var ticks := HandRules.wrest(strong["bonus"], dc, strong["better"], strong["worse"])
	if what == GRIP:
		var quick: Dictionary = Powers.leans(m, actor, "dex")
		ticks = mini(ticks, HandRules.wrest(quick["bonus"], dc, quick["better"], quick["worse"]))
	return ticks


static func working(m: Node, actor: Actor) -> bool:
	return actor.channel_kind == WORK and actor.channel_until > m.tick


## The key is down. Down again before the hands have dropped, a fighter puts the second wind into it: a half of what is left.
static func begin(m: Node, actor: Actor) -> String:
	if held(actor) == "":
		return "Вас ничто не держит"
	if working(m, actor):
		if actor.wrest_off > 0:
			actor.wrest_off = 0
			_spur(m, actor)
		return ""
	var reason: String = Tempo.main_refusal(m, actor)
	if reason != "":
		return reason
	actor.channel_kind = WORK
	actor.channel_until = m.tick + needs(m, actor)
	actor.wrest_off = 0
	actor.wrest_spurred = false
	m.emit("working", {"actor": actor.id, "what": WORK, "until": actor.channel_until})
	return ""


static func _spur(m: Node, actor: Actor) -> void:
	if actor.kind != "fighter" or actor.wrest_spurred or actor.winds <= 0 or not actor.use_inspiration:
		return
	actor.wrest_spurred = true
	actor.winds -= 1
	actor.channel_until = m.tick + maxi(1, ceili((actor.channel_until - m.tick) / 2.0))
	m.emit("spurred", {"actor": actor.id, "until": actor.channel_until})


## The key is up. Only a fighter has a moment to press it again, see `begin`.
static func let_go(m: Node, actor: Actor) -> void:
	if not working(m, actor):
		return
	if actor.kind == "fighter" and not actor.wrest_spurred and actor.winds > 0 and actor.use_inspiration:
		actor.wrest_off = m.tick + HandRules.WREST_AGAIN
	else:
		actor.channel_until = 0


static func drop(actor: Actor) -> void:
	if actor.channel_kind == WORK:
		actor.channel_until = 0


static func upkeep(m: Node, actor: Actor) -> void:
	if working(m, actor) and (held(actor) == "" or not actor.can_act() or actor.wrest_off > 0 and m.tick >= actor.wrest_off):
		actor.channel_until = 0


## The hold gives: now it costs the action.
static func done(m: Node, actor: Actor) -> void:
	var what := held(actor)
	if what == "":
		return
	Tempo.spend_main(m, actor, int(actor.stats.get("interval", C.SWORD_INTERVAL)))
	var holder: Actor = m.actors.get(actor.grappled_by) if what == GRIP else null
	m.emit("wrested", {"actor": actor.id, "what": what, "target": holder.id if holder != null else 0})
	if what != GRIP:
		Ailments.lift(m, actor, what)
	elif holder != null:
		Powers.release(m, holder)
	else:
		actor.grappled_by = 0


# --- terror ----------------------------------------------------------------------

## Whether the hero has had the one they fear out of their eyes long enough. since: number -> the tick they lost sight of it at.
static func comes_to(m: Node, victim: Actor, source: Actor, since: Dictionary) -> bool:
	var to := source.position - victim.position
	var looks: bool = victim.forward().dot(Vector3(to.x, 0, to.z)) > 0.0 and Ailments.sees(victim, source) and m.line_clear(victim.eye(), source.eye())
	if looks:
		since.erase(victim.id)
		return false
	return m.tick >= int(since.get_or_add(victim.id, m.tick)) + HandRules.TERROR_TICKS


## A bard's word brings them to at once.
static func heartened(m: Node, actor: Actor) -> void:
	if by_hand(m, actor) and Ailments.lift(m, actor, "dread"):
		actor.flee_until = 0
