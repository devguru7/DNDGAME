extends RefCounted
## A short rest of the whole party. The master begins it, in both ways of fighting only while no foe is about. In the old one it is
## over at once, as often as they like. In the new one it takes a while, there are so many of them in a mission, and it goes on only
## in peace: a foe in sight, a blow, a spell or a wound breaks it off, and then it has cost nothing. Walking is no matter.
## What it gives back is core/stocks.gd, how many and how long too; how many are gone and until when it lasts lies on the mission.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Stocks := preload("res://core/stocks.gd")
const Skills := preload("res://core/skills.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")

const NEAR := 25.0 # metres to a foe in sight
const OVER := "Короткие отдыхи в этой миссии кончились"


## The word of the master.
static func begin(m: Node) -> String:
	var why := _unrest(m)
	if why != "":
		return {"bell": "Во время отсчёта не отдохнуть", "foe": "Рядом враг: отдохнуть не получится"}[why]
	if m.combat != Combat.NEW:
		_done(m)
		return ""
	if m.mission.rest_until > 0:
		return "Группа уже отдыхает"
	if m.mission.rests >= Stocks.RESTS:
		return OVER
	m.mission.rest_until = m.tick + Stocks.REST_TICKS
	m.emit("rest_begun", {"ticks": Stocks.REST_TICKS})
	return ""


static func step(m: Node) -> void:
	if m.mission.rest_until == 0:
		return
	var why := _unrest(m)
	if why != "":
		_broken(m, why, 0)
	elif m.tick >= m.mission.rest_until:
		m.mission.rest_until = 0
		m.mission.rests += 1
		_done(m)


## What there is no rest with, or "".
static func _unrest(m: Node) -> String:
	if m.mission.stage == "finale":
		return "bell"
	for foe: Actor in m.actors.values():
		if not foe.is_foe() or not foe.in_fight():
			continue
		for hero: Actor in m.actors.values():
			if hero.is_hero() and not hero.dead and foe.position.distance_to(hero.position) < NEAR and m.line_clear(foe.eye(), hero.eye()):
				return "foe"
	return ""


static func _done(m: Node) -> void:
	gives(m)
	m.mission.tried.clear() # rested, everybody may have another go


# --- what breaks it ---------------------------------------------------------------

static func _broken(m: Node, why: String, who: int) -> void:
	m.mission.rest_until = 0
	m.emit("rest_broken", {"why": why, "actor": who})


## Somebody of the party strikes ("blow"), casts ("spell"), takes an action for something else of their craft ("deed") or is wounded ("wound").
static func stirred(m: Node, actor: Actor, why: String) -> void:
	if m.mission.rest_until > 0 and not actor.is_foe():
		_broken(m, why, actor.id)


## To be kept before a command and shown to `obeyed` after it; null while nobody rests.
static func stamp(m: Node, actor: Actor) -> Variant:
	return [Tempo.paid(actor), actor.slots.duplicate()] if m.mission.rest_until > 0 and actor != null else null


## A command has been carried out. To run, to roll, to drink and to give a potion is all right, whatever it costs.
static func obeyed(m: Node, actor: Actor, kind: String, before: Variant) -> void:
	if before == null:
		return
	if kind == "shove":
		stirred(m, actor, "blow")
	elif kind == "spell" or actor.slots != before[1] and kind != "font":
		stirred(m, actor, "spell")
	elif kind in ["skill", "kin", "gift", "item", "pet", "break"] and Tempo.paid(actor) != before[0]:
		stirred(m, actor, "deed")


# --- what it gives ----------------------------------------------------------------

## Hit dice until whole, then what core/stocks.gd gives back. only: whom a prayer reaches, and that rest is not one of the
## party's own; nobody means everybody.
static func gives(m: Node, only: Array = []) -> void:
	var lines: Array = []
	for hero: Actor in m.Powers._all(m):
		if not only.is_empty() and hero not in only or not hero.is_hero() or hero.dead or hero.hp <= 0:
			continue
		var before := hero.hp
		while hero.hp < hero.max_hp and hero.hit_dice > 0:
			hero.hit_dice -= 1
			m.Powers.heal(m, hero, maxi(1, m.dice.roll(int(hero.stats["hit_die"])) + Skills.modifier(int(hero.stats["abilities"]["con"]))) * (2 if m.Gear.has(hero, "periapt_closure") else 1))
		hero.catch_breath(m.combat)
		hero.recall = m.Book.reads(m, hero) # one spell may be changed for another
		hero.prey_at = 0
		hero.kin_used.erase("rush")
		hero.brews.clear() # an hour is an hour for a potion too
		m.Ailments.lift(m, hero, "potion")
		m.Gear.refit(m, hero)
		for pet: Actor in m.Pets.owned(m, hero.id):
			if pet.stats.get("type", "") != "undead": # their wounds do not close by themselves
				m.Powers.heal(m, pet, pet.max_hp)
		lines.append({"actor": hero.id, "healed": hero.hp - before, "dice": hero.hit_dice})
	m.emit("rest", {"heroes": lines})
