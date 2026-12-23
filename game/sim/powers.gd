extends RefCounted
## What the heroes can do beyond a basic swing: spells, tricks, reactions,
## concentration and the dice that go with them. Every function takes the match.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Gear := preload("res://sim/gear.gd")
const Rules := preload("res://core/rules.gd")
const Landing := preload("res://core/landing.gd")
const Cover := preload("res://core/cover.gd")
const Skills := preload("res://core/skills.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Bard := preload("res://sim/bard.gd")
const Druid := preload("res://sim/druid.gd")
const Monk := preload("res://sim/monk.gd")
const Paladin := preload("res://sim/paladin.gd")
const Ranger := preload("res://sim/ranger.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Warlock := preload("res://sim/warlock.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Kindred := preload("res://sim/kindred.gd")
const Kin := preload("res://core/kin.gd")
const Sorcery := preload("res://core/sorcery.gd")
const Grimoire := preload("res://sim/grimoire.gd")


# --- dice ------------------------------------------------------------------

static func blessed(m: Node, actor: Actor) -> bool:
	for other: Actor in m.actors.values():
		if other.conc.get("kind", "") == "bless" and actor.id in other.conc["targets"]:
			return true
	return actor.brews.has("heroism")


## Several blessings still give one d4, and only to attacks and saves. A bane takes one.
static func bless_die(m: Node, actor: Actor) -> int:
	return (m.dice.roll(4) if actor.is_hero() and blessed(m, actor) else 0) - (m.dice.roll(4) if Grimoire.baned(m, actor) else 0)


## Heroic inspiration rerolls one failed d20; the new face has to be kept.
static func inspire(m: Node, actor: Actor, face: int, failed: bool) -> int:
	if not failed or not actor.inspiration or not actor.use_inspiration:
		return face
	actor.inspiration = false
	var second: int = m.dice.roll(20)
	m.emit("inspiration", {"actor": actor.id, "old": face, "face": second})
	return second


## What a hero can still do about a failed roll: the bard's die when it can reach the
## goal, otherwise a new throw of inspiration, and then the die if it helps after all.
static func rescue(m: Node, actor: Actor, face: int, bonus: int, goal: int, attack := false) -> Dictionary:
	var fails := func(shown: int, extra: int) -> bool:
		return not Rules.attack_hits(shown, bonus + extra, goal) if attack else shown + bonus + extra < goal
	if not fails.call(face, 0):
		return {"face": face, "extra": 0}
	var extra := 0 if attack and face == 1 else Bard.lift(m, actor, goal - face - bonus)
	if extra == 0:
		face = inspire(m, actor, face, true)
		if fails.call(face, 0) and not (attack and face == 1):
			extra = Bard.lift(m, actor, goal - face - bonus)
	return {"face": face, "extra": extra}


## One saving throw. The helpless fail Strength and Dexterity automatically.
static func save(m: Node, actor: Actor, ability: String, dc: int, cover := 0, favoured := false, hindered := false, against := "") -> Dictionary:
	if actor.under("limp") and ability in ["str", "dex"]:
		return {"face": 0, "bonus": 0, "bless": 0, "saved": false}
	var charmed: Array = Grimoire.save_tilt(m, actor, ability, against)
	var bonus := int(actor.stats[ability + "_save"]) + cover + Paladin.aura(m, actor) - Ailments.burden(actor) + int(charmed[0])
	# Danger Sense helps a barbarian who can act, a rage every barbarian's Strength.
	var better := actor.kind == "barbarian" and ((ability == "dex" and actor.can_act()) or (ability == "str" and raging(m, actor)))
	better = better or charmed[1] or favoured or against == "poisoned" and actor.brews.has("antitoxin") or ability == "dex" and (Monk.evades(m, actor) or Scrolls.hasted(m, actor)) or Kin.favours(Kindred.of(actor), ability, against)
	var face := Kindred.d20(m, actor, better, hindered or charmed[2] or ability == "dex" and actor.has("restrained") or ability == "str" and Kindred.enfeebled(m, actor))
	var extra := bless_die(m, actor)
	var last := rescue(m, actor, face, bonus + extra, dc)
	bonus += last["extra"]
	var saved: bool = last["face"] + bonus + extra >= dc
	return {"face": last["face"], "bonus": bonus, "bless": extra, "saved": saved or ability == "dex" and Gear.evades(m, actor)}


## The one ability check of the game: a lock, a talk, a card of the master. mode is what
## the situation gives: 1 advantage, -1 disadvantage; the conditions add their own, a
## listener charmed by the hero is easier to talk to, and a bard performs by playing.
static func check(m: Node, actor: Actor, skill: String, dc: int, mode := 0, listener: Actor = null) -> Dictionary:
	var charmed: Array = Grimoire.check_tilt(m, actor, skill)
	var bonus: int = Skills.bonus(actor.stats, skill) - Ailments.burden(actor) + int(charmed[0]) + (Ranger.hush(m, actor) if skill == "stealth" else 0)
	var strong: bool = Skills.LIST[skill][0] == "str"
	if raging(m, actor) and skill in PRIMAL: # Primal Knowledge: these become Strength checks
		bonus += Skills.modifier(int(actor.stats["abilities"]["str"])) - Skills.modifier(int(actor.stats["abilities"][Skills.LIST[skill][0]]))
		strong = true
	var fond: bool = listener != null and skill in Skills.SOCIAL and Ailments.charmed_by(listener, actor)
	var played: bool = skill == "performance" and Skills.handy(actor.stats, skill) or skill in actor.stats.get("gear", {}).get("eager", [])
	var face := Kindred.d20(m, actor, mode > 0 or charmed[1] or fond or played or strong and (raging(m, actor) or actor.large_until > m.tick), mode < 0 or charmed[2] or Ailments.weak(m, actor, Skills.LIST[skill][0]))
	var last := rescue(m, actor, face, bonus, dc)
	face = last["face"]
	bonus += last["extra"]
	bonus += tactical(m, actor, face + bonus, dc)
	return {"face": face, "bonus": bonus, "success": face + bonus >= dc}


## Tactical Mind: a fighter adds 1d10 to a failed ability check. The use of Second Wind
## is spent only when that turns the failure around. H keeps it back, like inspiration.
static func tactical(m: Node, actor: Actor, total: int, dc: int) -> int:
	if actor.kind != "fighter" or total >= dc or total + 10 < dc or actor.winds <= 0 or not actor.use_inspiration:
		return 0
	var extra: int = m.dice.roll(10)
	var turned := total + extra >= dc
	if turned:
		actor.winds -= 1
	m.emit("tactical", {"actor": actor.id, "extra": extra, "total": total + extra, "dc": dc, "success": turned})
	return extra


const PRIMAL := ["acrobatics", "intimidation", "perception", "stealth", "survival"]
const HARD := ["bludgeoning", "piercing", "slashing"]


static func raging(m: Node, actor: Actor) -> bool:
	return actor.rage_until > m.tick


## What is left of the damage after resistance, vulnerability and immunity; a saved half
## has already been taken. Stone resists everything, rage only weapons and falls.
static func soak(m: Node, target: Actor, amount: int, type: String) -> int:
	target.struck_by = type
	if Grimoire.immune(m, target, type):
		return 0
	amount = Grimoire.ease(m, target, amount, type)
	var resistant: bool = type in target.stats.get("resist", []) or Grimoire.resists(m, target, type) or target.brews.has("resist_" + type) or (type in HARD and raging(m, target)) or target.has("petrified")
	return Rules.soak(amount, resistant, type in target.stats.get("vulnerable", []), type in target.stats.get("immune", []))


## Every attack on a foe carries the rage on for another round, up to ten minutes.
static func prolong(m: Node, actor: Actor) -> void:
	if raging(m, actor):
		actor.rage_until = mini(m.tick + C.RAGE_TICKS, actor.rage_ends)


static func end_rage(m: Node, actor: Actor) -> void:
	if actor.rage_until > 0:
		actor.rage_until = 0
		m.emit("rage_end", {"actor": actor.id})


static func _rage(m: Node, actor: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	if raging(m, actor): # the bonus action keeps it burning without a new use
		prolong(m, actor)
		actor.bonus_ready_at = m.tick + C.BONUS_TICKS
		return ""
	if actor.rages <= 0:
		return "Ярость иссякла: нужен отдых"
	actor.rages -= 1
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	actor.rage_ends = m.tick + C.RAGE_LONGEST
	actor.rage_until = m.tick + C.RAGE_TICKS
	actor.hidden = 0
	m.emit("rage", {"actor": actor.id})
	return ""


static func _reckless(m: Node, actor: Actor) -> String:
	actor.reckless = not actor.reckless
	return ""


## Thrown with Strength: rage and recklessness count, the great axe stays in the other hand.
static func _hatchet(m: Node, actor: Actor, target: Actor, aim: Vector3) -> String:
	return throw_blade(m, actor, target, aim, {"field": "hatchets", "none": "Топорики кончились", "event": "hatchet", "interval": C.AXE_INTERVAL,
		"near": C.HATCHET_RANGE, "far": C.HATCHET_LONG, "weapon": "Топорик", "sides": 6, "vex": true, "type": ""})


## what: the field with the supply, the ranges, the die and the name of the thrown thing.
static func throw_blade(m: Node, actor: Actor, target: Actor, aim: Vector3, what: Dictionary) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	if int(actor.get(what["field"])) <= 0:
		return what["none"]
	if target != null and (not target.is_foe() or not target.in_fight()):
		target = null
	if target != null and Ailments.charmed_by(actor, target):
		return CHARMED
	var goal := target.eye() if target != null else aim
	var distance := actor.eye().distance_to(goal)
	if distance > what["far"]:
		return "Слишком далеко: до %d м" % what["far"]
	actor.attack_ready_at = m.tick + int(what["interval"])
	actor.set(what["field"], int(actor.get(what["field"])) - 1)
	actor.channel_until = 0
	var blocked: Dictionary = m.ray(actor.eye(), goal)
	var end: Vector3 = goal if blocked.is_empty() else blocked["position"]
	m.emit(what["event"], {"actor": actor.id, "from": actor.eye(), "to": end})
	if not blocked.is_empty():
		m.emit("wall", {"at": end})
	elif target != null:
		var options := {"dis": distance > what["near"], "vex": what["vex"]}
		if what["type"] != "":
			options["type"] = what["type"]
		if m.strike(actor, target, what["weapon"], 1, what["sides"], 4, true, options) and actor.kind == "monk":
			Monk.landed(m, actor, target)
	actor.hidden = 0
	return ""


static func armor(m: Node, actor: Actor) -> int:
	var value := int(actor.stats["ac"]) - (C.GRIP_AC if actor.grip == "two" else 0)
	if "shadows" in actor.gifts:
		value = C.SHADOW_AC + int(actor.stats.get("gear", {}).get("ac", 0))
	elif actor.grip != "two":
		value += int(actor.stats.get("gear", {}).get("guard", 0))
	value = Grimoire.armor(m, actor, value)
	if actor.shield_until > m.tick:
		value += C.SHIELD_AC
	if Scrolls.hasted(m, actor):
		value += C.HASTE_AC
	for other: Actor in m.actors.values():
		if other.conc.get("kind", "") == "faith" and actor.id in other.conc["targets"]:
			value += C.FAITH_AC
			break
	return Grimoire.armor_more(m, actor, value)


const CHARMED := "Вы очарованы: поднять руку на эту цель нельзя"
const UNSEEN := "Нужно видеть цель"


# --- resources -------------------------------------------------------------

## The lowest free slot of at least this circle, or the highest when asked. 0: none.
static func free_slot(actor: Actor, minimum: int, highest: bool) -> int:
	var order := [3, 2, 1] if highest else [1, 2, 3]
	for circle: int in order:
		if circle >= minimum and actor.slots[circle - 1] > 0:
			return circle
	return 0


static func _main_ready(m: Node, actor: Actor) -> String:
	return "" if m.tick >= actor.attack_ready_at else "Действие ещё не восстановилось"


static func _bonus_ready(m: Node, actor: Actor) -> String:
	return "" if m.tick >= actor.bonus_ready_at else "Бонусное действие ещё не восстановилось"


## A spell cast with an action or a bonus action locks further slots for a while.
static func _slot(m: Node, actor: Actor, minimum: int, highest: bool) -> Dictionary:
	if actor.lent > 0: # a gift of the blood, cast for free
		return {"reason": "", "circle": actor.lent}
	if m.tick < actor.slot_lock_until:
		return {"reason": "Ячейку только что тратили"}
	var circle := free_slot(actor, minimum, highest)
	if circle == 0:
		return {"reason": "Нет свободных ячеек"}
	return {"reason": "", "circle": circle}


static func _spend(m: Node, actor: Actor, circle: int) -> void:
	if actor.lent == 0:
		actor.slots[circle - 1] -= 1
		actor.slot_lock_until = m.tick + C.SLOT_LOCK_TICKS
	actor.hidden = 0 # the words give the caster away
	actor.channel_until = 0
	Grimoire.unwarded(m, actor)


# --- health ----------------------------------------------------------------

## The dice of healing: all at their highest for whoever has a beacon of hope.
static func mend(m: Node, target: Actor, count: int, sides: int) -> int:
	return count * sides if not Grimoire.on(m, target.id, "beacon_of_hope").is_empty() else Rules.total(m.dice.rolls(count, sides))


static func heal(m: Node, target: Actor, amount: int) -> int:
	if target.dead or target.captured or amount <= 0 or target.chilled_until > m.tick:
		return 0
	var before := maxi(0, target.hp)
	target.hp = mini(target.max_hp, before + amount)
	if before == 0:
		target.dying = false
		target.stable = false
		target.tally = {"successes": 0, "failures": 0}
	return target.hp - before


# --- concentration ---------------------------------------------------------

static func end_concentration(m: Node, caster: Actor, reason: String) -> void:
	if caster.conc.is_empty():
		return
	var kind: String = caster.conc["kind"]
	caster.conc = {}
	for other: Actor in _all(m): # only this caster's own threads, not another's
		Ailments.lift(m, other, kind, caster.id)
	if kind == "haste":
		Scrolls.tire(m, caster.id)
	Grimoire.dropped(m, caster.id, kind)
	m.emit("conc_end", {"actor": caster.id, "spell": kind, "reason": reason})


static func _concentrate(m: Node, caster: Actor, conc: Dictionary) -> void:
	end_concentration(m, caster, "new")
	caster.conc = conc


## Every separate hit on a concentrating caster asks for a Constitution save.
static func concentration_damage(m: Node, caster: Actor, amount: int) -> void:
	if caster.conc.is_empty():
		return
	if caster.hp <= 0 or caster.dead:
		end_concentration(m, caster, "down")
		return
	var dc := mini(30, maxi(10, Rules.half(amount)))
	var roll := save(m, caster, "con", dc, 0, caster.conc.get("firm", false) or "mind" in caster.gifts) # Extended Spell and Eldritch Mind hold firmer
	m.emit("concentration", {"actor": caster.id, "dc": dc, "face": roll["face"], "bonus": roll["bonus"] + roll["bless"], "kept": roll["saved"]})
	if not roll["saved"]:
		end_concentration(m, caster, "damage")


## Difficult ground: ice for everybody, roots for everybody as well, their caster included.
static func rough_ground(m: Node, actor: Actor) -> bool:
	if actor.flying:
		return false
	for caster: Actor in m.actors.values():
		if caster.conc.get("kind", "") == "entangle" and Druid.rooted_ground(caster.conc["zone"]["at"], caster.conc["zone"]["dir"], actor.position):
			return true
		if caster.conc.get("kind", "") == "spikes" and Ranger.thorny(caster.conc["zone"]["at"], actor.position):
			return true
		if caster.conc.get("kind", "") != "ice":
			continue
		var zone: Dictionary = caster.conc["zone"]
		var at: Vector2 = m.along(zone["from"], zone["dir"], actor.position)
		if at.x > 0.5 and at.x <= float(zone["length"]) and at.y <= C.ICE_WIDTH / 2 and absf(actor.position.y - float(zone["from"].y)) < 1.2:
			return true
	return false


static func upkeep(m: Node, actor: Actor) -> void:
	if not actor.conc.is_empty() and m.tick >= int(actor.conc["until"]):
		end_concentration(m, actor, "time")
	elif actor.conc.get("kind", "") == "hypnotic" and not _all(m).any(func(other: Actor) -> bool: return Ailments.spellbound(other, "hypnotic", actor.id)):
		end_concentration(m, actor, "nobody")
	if actor.rage_until > 0 and m.tick >= actor.rage_until:
		end_rage(m, actor)
	if actor.bardic_until <= m.tick:
		actor.bardic_until = 0
	Druid.upkeep(m, actor)
	Paladin.upkeep(m, actor)
	Ranger.upkeep(m, actor)
	Sorcerer.upkeep(m, actor)
	Warlock.upkeep(m, actor)
	Kindred.upkeep(m, actor)
	Scrolls.upkeep(m, actor)
	if actor.surge_swings > 0 and m.tick >= actor.surge_until:
		actor.surge_swings = 0
	actor.slowed = actor.slow_until > m.tick or actor.mired or rough_ground(m, actor)
	if actor.grappled_by != 0:
		_held(m, actor)
	Ailments.upkeep(m, actor)


## A hold ends when either is out, they are pulled apart, or the foe wrestles free.
static func _held(m: Node, foe: Actor) -> void:
	var hero: Actor = m.actors.get(foe.grappled_by)
	if hero == null or hero.grappling != foe.id or not _at_hand(hero, foe):
		if hero != null and hero.grappling == foe.id:
			hero.grappling = 0
		foe.grappled_by = 0
		return
	if m.phase == "running" and m.tick >= foe.escape_at and foe.windup_until <= m.tick and foe.can_act():
		foe.escape_at = m.tick + C.ESCAPE_TICKS
		foe.attack_ready_at = maxi(foe.attack_ready_at, m.tick + C.GUARD_INTERVAL) # its action
		var strong := int(foe.stats["athletics"]) >= int(foe.stats["dex_save"])
		var face := Rules.d20(m.dice, false, Ailments.weak(m, foe, "str" if strong else "dex") or strong and Kindred.enfeebled(m, foe))
		var bonus := maxi(int(foe.stats["athletics"]), int(foe.stats["dex_save"])) - Ailments.burden(foe)
		var free := face + bonus >= C.FIST_DC
		if free:
			bonus -= Bard.cut(m, foe, face + bonus - C.FIST_DC)
			free = face + bonus >= C.FIST_DC
		m.emit("escape", {"actor": foe.id, "target": hero.id, "face": face, "bonus": bonus, "dc": C.FIST_DC, "success": free})
		if free:
			release(m, hero)


static func _at_hand(holder: Actor, held: Actor) -> bool:
	return holder.can_act() and not holder.prone and held.in_fight() \
		and holder.flat_distance(held.position) <= C.REACH + held.radius + 0.4 and absf(holder.position.y - held.position.y) <= 1.2


static func _seize(m: Node, holder: Actor, held: Actor) -> void:
	held.grappled_by = holder.id
	held.escape_at = m.tick + C.ESCAPE_TICKS
	holder.grappling = held.id


## The master's word instead of a saving throw: anybody may hold anybody within reach. The
## hold itself then lives by the usual rules.
static func hold(m: Node, holder: Actor, held: Actor) -> String:
	if holder == null or holder == held:
		return "Выберите, кто держит"
	if held.grappled_by != 0:
		return "Его уже держат"
	if holder.grappling != 0:
		return "Руки заняты: сначала снимите прежний захват"
	if holder.mount != 0 or held.mount != 0:
		return "Верхом не хватают: сперва нужно спешиться"
	if not _at_hand(holder, held):
		return "Схватить может только тот, кто стоит рядом и может действовать"
	_seize(m, holder, held)
	return ""


static func release(m: Node, hero: Actor) -> void:
	var foe: Actor = m.actors.get(hero.grappling)
	hero.grappling = 0
	if foe != null and foe.grappled_by == hero.id:
		foe.grappled_by = 0


# --- the class buttons -----------------------------------------------------

## Keys 1–3. Returns "" when done, otherwise why nothing happened.
static func skill(m: Node, actor: Actor, number: int, alt: bool, target: Actor, aim: Vector3) -> String:
	if not actor.is_hero():
		return "Это умения героев"
	if actor.kind == "wizard" and number == 2 and alt:
		return _misty_step(m, actor, aim, true)
	if actor.prone and actor.kind == "rogue" and number == 3:
		return "Сначала встаньте"
	match [actor.kind, number]:
		["fighter", 1]:
			return m.shove(actor, target.id if target != null else 0, alt)
		["fighter", 2]:
			return _second_wind(m, actor)
		["fighter", 3]:
			return _surge(m, actor)
		["wizard", 1]:
			return _fireball(m, actor, aim)
		["wizard", 2]:
			return _misty_step(m, actor, aim)
		["wizard", 3]:
			return _ice(m, actor)
		["rogue", 1]:
			return _swap(m, actor)
		["rogue", 2]:
			return _cunning(m, actor, alt)
		["rogue", 3]:
			return _hide(m, actor)
		["priest", 1]:
			return _healing_word(m, actor, target, alt)
		["priest", 2]:
			return _bless(m, actor, target, alt)
		["priest", 3]:
			return _shield_of_faith(m, actor, target)
		["fighter", 4]:
			return _grapple(m, actor, target)
		["fighter", 6]:
			return _change_grip(m, actor)
		["wizard", 4]:
			return _missiles(m, actor, target, alt)
		["rogue", 4]:
			return _choose_trick(m, actor)
		["priest", 4]:
			return _divine_spark(m, actor, target)
		["barbarian", 1]:
			return m.shove(actor, target.id if target != null else 0, alt)
		["barbarian", 2]:
			return _rage(m, actor)
		["barbarian", 3]:
			return _reckless(m, actor)
		["barbarian", 4]:
			return _hatchet(m, actor, target, aim)
		["bard", 1]:
			return Bard.inspire(m, actor, target, alt)
		["bard", 2]:
			return Bard.whispers(m, actor, target, alt)
		["bard", 3]:
			return Bard.pattern(m, actor, aim)
		["bard", 4]:
			return _healing_word(m, actor, target, alt)
	if actor.kind == "druid" and number >= 1 and number <= 4:
		return Druid.skill(m, actor, number, alt, target, aim)
	if actor.kind == "monk" and number >= 1 and number <= 4:
		return Monk.skill(m, actor, number, alt, target, aim)
	if actor.kind == "paladin" and number >= 1 and number <= 4:
		return Paladin.skill(m, actor, number, alt, target)
	if actor.kind == "ranger" and number >= 1 and number <= 4:
		return Ranger.skill(m, actor, number, alt, target, aim)
	if actor.kind == "sorcerer" and number >= 1 and number <= 4:
		return Sorcerer.skill(m, actor, number, alt, target, aim)
	if actor.kind == "warlock" and number >= 1 and number <= 4:
		return Warlock.skill(m, actor, number, alt, target, aim)
	if number == 5:
		return _potion(m, actor, target) if actor.form == "" else Druid.PAWS
	return "Такого умения нет"


## Both hands on the hilt: 1d10 instead of 1d8, no shield and one hand free to grab.
static func _change_grip(m: Node, actor: Actor) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	release(m, actor)
	actor.grip = "" if actor.grip == "two" else "two"
	actor.attack_ready_at = m.tick + C.SWORD_INTERVAL # strapping a shield on or off is an action
	m.emit("grip", {"actor": actor.id, "grip": actor.grip})
	return ""


static func _grapple(m: Node, actor: Actor, target: Actor) -> String:
	if actor.grappling != 0:
		release(m, actor)
		return ""
	if actor.grip != "two":
		return "Нужна свободная рука: смените хват"
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	if target != null and Ailments.charmed_by(actor, target):
		return CHARMED
	if target == null or not target.is_foe() or not target.in_fight() or not m.in_reach(actor, target.position, target.radius) \
			or absf(actor.position.y - target.position.y) > 1.2 or not m.line_clear(actor.eye(), target.eye()):
		return "Нет цели рядом"
	if target.grappled_by != 0:
		return "Его уже держат"
	actor.attack_ready_at = m.tick + C.SWORD_INTERVAL
	actor.channel_until = 0
	actor.hidden = 0
	var strong := int(target.stats["str_save"]) >= int(target.stats["dex_save"])
	var roll := save(m, target, "str" if strong else "dex", C.FIST_DC)
	if not roll["saved"]:
		_seize(m, actor, target)
	m.emit("grapple", {"actor": actor.id, "target": target.id, "ability": "СИЛ" if strong else "ЛОВ", "face": roll["face"],
		"bonus": roll["bonus"], "dc": C.FIST_DC, "saved": roll["saved"]})
	return ""


## Three darts of 1d4+1 and one more for every higher circle. They cannot miss.
static func _missiles(m: Node, actor: Actor, target: Actor, highest: bool) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	if target == null or not target.is_foe() or not target.in_fight():
		return "Наведите на врага"
	if Ailments.charmed_by(actor, target):
		return CHARMED
	if not Ailments.sees(actor, target):
		return UNSEEN
	if actor.eye().distance_to(target.eye()) > C.MISSILE_RANGE:
		return "Слишком далеко"
	if not m.line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	var slot := _slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.FIREBOLT_INTERVAL
	var faces: Array[int] = m.dice.rolls(2 + int(slot["circle"]), 4)
	var total := soak(m, target, Rules.total(faces) + faces.size(), "force")
	m.emit("missiles", {"actor": actor.id, "target": target.id, "from": actor.eye(), "faces": faces, "damage": total})
	m.hurt(target, total, false)
	return ""


static func _choose_trick(m: Node, actor: Actor) -> String:
	for i in C.TRICKS.size():
		if C.TRICKS[i][0] == actor.trick:
			actor.trick = C.TRICKS[(i + 1) % C.TRICKS.size()][0]
			return ""
	actor.trick = ""
	return ""


## One die of the sneak attack buys an effect, resolved after the damage.
static func cunning_strike(m: Node, actor: Actor, target: Actor, trick: String) -> void:
	if trick == "withdraw":
		actor.disengage_until = maxi(actor.disengage_until, m.tick + C.WITHDRAW_TICKS)
		m.emit("trick", {"actor": actor.id, "target": target.id, "trick": trick, "saved": false})
		return
	if not target.in_fight():
		return
	var roll := save(m, target, "dex" if trick == "trip" else "con", C.TRICK_DC)
	if not roll["saved"]:
		if trick == "trip":
			target.fall_out()
			target.stands_at = 0
		else:
			Ailments.afflict(m, target, "poisoned", actor.id, C.POISON_TICKS, {"save": "con", "dc": C.TRICK_DC})
	m.emit("trick", {"actor": actor.id, "target": target.id, "trick": trick, "face": roll["face"], "bonus": roll["bonus"], "dc": C.TRICK_DC, "saved": roll["saved"]})


## Channel Divinity. Light mends a friend or burns a foe for 1d8+4.
static func _divine_spark(m: Node, actor: Actor, target: Actor) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	if actor.sparks <= 0:
		return "Божественный канал исчерпан до отдыха"
	var goal := target if target != null else actor
	if goal.dead or goal.captured or goal.gone():
		return "Эту цель не достать"
	if goal != actor and (actor.eye().distance_to(goal.eye()) > C.SPARK_RANGE or not (m.line_clear(actor.eye(), goal.eye()) or m.line_clear(actor.eye(), goal.position + Vector3(0, 0.3, 0)))):
		return "Цели не видно или она дальше 9 м"
	if not goal.is_foe() and goal.hp >= goal.max_hp:
		return "%s и так цел" % goal.stats["name"]
	if goal.is_foe() and Ailments.charmed_by(actor, goal):
		return CHARMED
	if goal != actor and not Ailments.sees(actor, goal):
		return UNSEEN
	actor.sparks -= 1
	actor.attack_ready_at = m.tick + C.PRIEST_INTERVAL
	actor.channel_until = 0
	actor.hidden = 0
	var amount: int = (m.dice.roll(8) if goal.is_foe() else mend(m, goal, 1, 8)) + 4
	if not goal.is_foe():
		m.emit("heal", {"actor": actor.id, "target": goal.id, "amount": heal(m, goal, amount), "what": "Божественная искра"})
		return ""
	var roll := save(m, goal, "con", C.SPELL_DC)
	if roll["saved"]:
		amount = Rules.half(amount)
	amount = soak(m, goal, amount, "radiant")
	m.emit("spark", {"actor": actor.id, "target": goal.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.SPELL_DC, "saved": roll["saved"], "damage": amount})
	m.hurt(goal, amount, false)
	return ""


## A healing potion: a bonus action for oneself or a companion within reach.
static func _potion(m: Node, actor: Actor, target: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	if actor.potions <= 0:
		return "Зелья кончились"
	var drinker := actor
	if target != null and target != actor and not target.is_foe() and not target.dead and not target.gone() \
			and actor.flat_distance(target.position) <= C.REACH + 0.3 and absf(actor.position.y - target.position.y) < 1.2:
		drinker = target
	if drinker.hp >= drinker.max_hp:
		return "%s и так цел" % drinker.stats["name"]
	actor.potions -= 1
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	actor.channel_until = 0
	m.emit("heal", {"actor": actor.id, "target": drinker.id, "amount": heal(m, drinker, mend(m, drinker, 2, 4) + 2), "what": "Зелье лечения"})
	return ""


## A short rest: hit dice until whole, then what each class gets back. only: whom a prayer
## reaches; nobody means everybody.
static func rest(m: Node, only: Array = []) -> void:
	var lines: Array = []
	for hero: Actor in _all(m):
		if not only.is_empty() and hero not in only or not hero.is_hero() or hero.dead or hero.hp <= 0:
			continue
		var before := hero.hp
		while hero.hp < hero.max_hp and hero.hit_dice > 0:
			hero.hit_dice -= 1
			heal(m, hero, maxi(1, m.dice.roll(int(hero.stats["hit_die"])) + Skills.modifier(int(hero.stats["abilities"]["con"]))) * (2 if Gear.has(hero, "periapt_closure") else 1))
		match hero.kind:
			"fighter":
				hero.winds = mini(C.SECOND_WINDS, hero.winds + 1)
				hero.surges = 1
			"barbarian":
				hero.rages = mini(C.RAGES, hero.rages + 1)
				hero.hatchets = C.HATCHETS
			"bard":
				hero.verses = C.VERSES
			"monk":
				hero.poise = C.POISE
				hero.daggers = C.DAGGERS
			"druid":
				hero.shapes = mini(C.SHAPES, hero.shapes + 1)
			"ranger":
				hero.prey_used = false
				hero.prey_at = 0
			"sorcerer":
				if not hero.restored and hero.points < C.SORCERY_POINTS:
					hero.restored = true
					hero.points = mini(C.SORCERY_POINTS, hero.points + C.RESTORATION)
			"warlock":
				hero.slots = C.slots_of("warlock")
			"priest", "paladin":
				hero.sparks = mini(C.SPARKS, hero.sparks + 1)
			"wizard":
				if not hero.recovered:
					var left := 3 # circles in all, half the level rounded up
					for circle: int in [3, 2, 1]:
						while left >= circle and hero.slots[circle - 1] < C.SLOTS[circle - 1]:
							hero.slots[circle - 1] += 1
							left -= circle
							hero.recovered = true
		hero.kin_used.erase("rush")
		hero.brews.clear() # an hour is an hour for a potion too
		Ailments.lift(m, hero, "potion")
		Gear.refit(m, hero)
		for pet: Actor in m.Pets.owned(m, hero.id):
			if pet.stats.get("type", "") != "undead": # their wounds do not close by themselves
				heal(m, pet, pet.max_hp)
		lines.append({"actor": hero.id, "healed": hero.hp - before, "dice": hero.hit_dice})
	m.emit("rest", {"heroes": lines})


static func _second_wind(m: Node, actor: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	if actor.winds <= 0:
		return "Второе дыхание кончилось"
	if actor.hp >= actor.max_hp:
		return "Вы и так целы"
	actor.winds -= 1
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	var healed := heal(m, actor, mend(m, actor, 1, 10) + 5)
	actor.disengage_until = m.tick + C.TPS # a step back that provokes nobody
	m.emit("heal", {"actor": actor.id, "target": actor.id, "amount": healed, "what": "Второе дыхание"})
	return ""


static func _surge(m: Node, actor: Actor) -> String:
	if actor.surges <= 0:
		return "Всплеск действий уже потрачен"
	actor.surges -= 1
	actor.surge_swings = 2
	actor.surge_until = m.tick + 90
	actor.attack_ready_at = m.tick
	m.emit("surge", {"actor": actor.id})
	return ""


static func _fireball(m: Node, actor: Actor, aim: Vector3) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 3, false)
	if slot["reason"] != "":
		return slot["reason"]
	if actor.eye().distance_to(aim) > C.FIREBALL_RANGE:
		return "Слишком далеко"
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.FIREBOLT_INTERVAL
	explode(m, actor, aim, Rules.total(m.dice.rolls(8, 6)), C.SPELL_DC)
	return ""


## The burst itself, of whatever it is made. craft: what Metamagic changes in it.
static func explode(m: Node, actor: Actor, aim: Vector3, total: int, dc: int, element := "fire", craft: Array = []) -> void:
	var center: Vector3 = aim
	var wall: Dictionary = m.ray(actor.eye(), aim)
	if not wall.is_empty(): # it bursts on whatever is in the way
		center = wall["position"]
	center -= (center - actor.eye()).normalized() * 0.15
	var caught: Array = []
	for other: Actor in _all(m):
		if other.dead or other.gone() or (not other.is_foe() and other != actor and not m.friendly_fire):
			continue
		var middle: Vector3 = other.at_height(0.9)
		if center.distance_to(middle) > C.FIREBALL_RADIUS + other.radius:
			continue
		if m.line_clear(center, other.eye()) or m.line_clear(center, other.at_height(0.4)):
			caught.append(other)
	m.emit("fireball", {"actor": actor.id, "from": actor.eye(), "at": center, "total": total, "dc": dc, "element": element, "quiet": "subtle" in craft})
	var kept := Sorcerer.spared(actor, caught) if "careful" in craft else []
	var chief := Sorcerer.pressed(center, caught) if "heightened" in craft else 0
	var victims: Array[Dictionary] = []
	for other: Actor in caught:
		if other.id in kept:
			victims.append({"actor": other.id, "saved": true, "spared": true, "damage": 0})
			continue
		var roll := save(m, other, "dex", dc, Cover.behind(m.get_world_3d().direct_space_state, center, other.position, other.tall / 1.8), false, other.id == chief)
		var amount := soak(m, other, Rules.half(total) if roll["saved"] else total, element)
		roll.merge({"actor": other.id, "damage": amount})
		victims.append(roll)
		m.hurt(other, amount, false)
	m.emit("blast", {"total": total, "dc": dc, "victims": victims, "what": "Огненный шар", "element": element})
	if element == "fire":
		m.ignite(center, C.FIREBALL_RADIUS)
	m.alert(center)


## A short teleport: it needs a visible, free spot and passes nobody's blade.
## exact: the player was shown this very point, so no other one will do.
static func _misty_step(m: Node, actor: Actor, aim: Vector3, exact := false) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 2, false)
	if slot["reason"] != "":
		return slot["reason"]
	var place := Landing.find(m.get_world_3d().direct_space_state, actor.position, actor.radius, [actor.get_rid()], aim, exact, actor.eyes, actor.tall)
	if place.has("reason"):
		return place["reason"]
	reason = Landing.forbids(actor.position, place["goal"], actor.fears, actor.has("blinded"))
	if reason != "":
		return reason
	_spend(m, actor, slot["circle"])
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	m.emit("misty", {"actor": actor.id, "from": actor.position, "to": place["goal"]})
	actor.position = place["goal"]
	actor.dodge_until = 0
	return ""


static func _ice(m: Node, actor: Actor) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 2, false)
	if slot["reason"] != "":
		return slot["reason"]
	var dir := actor.forward()
	var from := actor.position
	var start := from + Vector3(0, 0.6, 0)
	var length := C.ICE_LENGTH
	var wall: Dictionary = m.ray(start, start + dir * C.ICE_LENGTH)
	if not wall.is_empty():
		length = start.distance_to(wall["position"])
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.FIREBOLT_INTERVAL
	_concentrate(m, actor, {"kind": "ice", "until": m.tick + C.ICE_TICKS, "targets": [], "zone": {"from": from, "dir": dir, "length": length}})
	m.emit("ice", {"actor": actor.id})
	return ""


static func _swap(m: Node, actor: Actor) -> String:
	actor.weapon = "sword" if actor.weapon == "bow" else "bow"
	actor.attack_ready_at = maxi(actor.attack_ready_at, m.tick + C.SWAP_TICKS) # no free extra attack
	m.emit("swap", {"actor": actor.id, "weapon": actor.weapon})
	return ""


static func _cunning(m: Node, actor: Actor, dash: bool) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	if dash:
		actor.dash_until = m.tick + C.CUNNING_TICKS
	else:
		actor.disengage_until = m.tick + C.CUNNING_TICKS
	m.emit("cunning", {"actor": actor.id, "dash": dash})
	return ""


static func seen_by_foe(m: Node, actor: Actor) -> bool:
	for other: Actor in m.actors.values():
		if not other.is_foe() or not other.can_act() or not Ailments.sees(other, actor):
			continue
		if (m.line_clear(other.eye(), actor.eye()) or m.line_clear(other.eye(), actor.at_height(0.8))) and not Kindred.behind_somebody(m, other, actor):
			return true
	return false


static func _hide(m: Node, actor: Actor, with_action := false) -> String:
	var reason: String = m.Pets.Table.reins(actor.mount, "hide")
	if reason == "" and not with_action:
		reason = _bonus_ready(m, actor)
	if reason != "":
		return reason
	if actor.hidden > 0:
		return "Вы уже скрыты"
	if seen_by_foe(m, actor):
		return "Вас видят: уйдите за полное укрытие"
	if with_action:
		actor.attack_ready_at = m.tick + C.DRUID_INTERVAL
	else:
		actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	var roll := check(m, actor, "stealth", C.HIDE_DC)
	if roll["success"]:
		actor.hidden = roll["face"] + roll["bonus"] + int(actor.stats.get("gear", {}).get("blur", 0))
		actor.hide_serial += 1
	m.emit("hide", {"actor": actor.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.HIDE_DC, "success": roll["success"]})
	return ""


static func _healing_word(m: Node, actor: Actor, target: Actor, highest: bool) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and not target.is_foe() else actor
	if ally.dead or ally.gone():
		return "Эту цель уже не вылечить"
	if actor.eye().distance_to(ally.eye()) > C.HEAL_RANGE or not (ally == actor or m.line_clear(actor.eye(), ally.eye()) or m.line_clear(actor.eye(), ally.position + Vector3(0, 0.3, 0))):
		return "Союзника не видно или он дальше 18 м"
	if ally != actor and not Ailments.sees(actor, ally):
		return UNSEEN
	if ally.hp >= ally.max_hp:
		return "%s и так цел" % ally.stats["name"]
	var slot := _slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	_spend(m, actor, slot["circle"])
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	var circle: int = slot["circle"]
	var healed := heal(m, ally, mend(m, ally, 2 * circle, 4) + 4)
	m.Pets.bond(m, ally, healed)
	m.emit("heal", {"actor": actor.id, "target": ally.id, "amount": healed, "what": "Лечащее слово %s" % ["I", "II", "III"][circle - 1]})
	return ""


## The aimed ally first, then the priest, then whoever stands nearest.
static func _bless(m: Node, actor: Actor, target: Actor, highest: bool) -> String:
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	var slot := _slot(m, actor, 1, highest)
	if slot["reason"] != "":
		return slot["reason"]
	var near: Array = _all(m).filter(func(other: Actor) -> bool:
		return other.is_hero() and not other.dead and other != actor and other != target \
			and actor.eye().distance_to(other.eye()) <= C.BLESS_RANGE and m.line_clear(actor.eye(), other.eye()))
	near.sort_custom(func(a: Actor, b: Actor) -> bool: return actor.position.distance_squared_to(a.position) < actor.position.distance_squared_to(b.position))
	var chosen: Array = []
	if target != null and target.is_hero() and target != actor and not target.dead and actor.eye().distance_to(target.eye()) <= C.BLESS_RANGE:
		chosen.append(target)
	chosen.append(actor)
	chosen.append_array(near)
	chosen = chosen.slice(0, 2 + slot["circle"])
	_spend(m, actor, slot["circle"])
	actor.attack_ready_at = m.tick + C.PRIEST_INTERVAL
	var ids: Array = chosen.map(func(other: Actor) -> int: return other.id)
	_concentrate(m, actor, {"kind": "bless", "until": m.tick + C.BLESS_TICKS, "targets": ids})
	m.emit("bless", {"actor": actor.id, "targets": ids})
	return ""


static func _shield_of_faith(m: Node, actor: Actor, target: Actor) -> String:
	var reason := _bonus_ready(m, actor)
	if reason != "":
		return reason
	var ally := target if target != null and not target.is_foe() and not target.dead else actor
	if actor.eye().distance_to(ally.eye()) > C.HEAL_RANGE or not (ally == actor or m.line_clear(actor.eye(), ally.eye())):
		return "Союзника не видно или он дальше 18 м"
	var slot := _slot(m, actor, 1, false)
	if slot["reason"] != "":
		return slot["reason"]
	_spend(m, actor, slot["circle"])
	actor.bonus_ready_at = m.tick + C.BONUS_TICKS
	_concentrate(m, actor, {"kind": "faith", "until": m.tick + C.FAITH_TICKS, "targets": [ally.id]})
	m.emit("faith", {"actor": actor.id, "target": ally.id})
	return ""


## E next to a dying companion: Medicine DC 10 stops the death saves.
static func dying_beside(m: Node, actor: Actor) -> Actor:
	var best: Actor = null
	for other: Actor in _all(m):
		if other != actor and other.is_hero() and other.dying and actor.flat_distance(other.position) <= C.REACH and absf(actor.position.y - other.position.y) < 1.2:
			if best == null or actor.flat_distance(other.position) < actor.flat_distance(best.position):
				best = other
	return best


static func first_aid(m: Node, actor: Actor, ally: Actor) -> String:
	if actor.form != "":
		return Druid.PAWS
	var reason := _main_ready(m, actor)
	if reason != "":
		return reason
	actor.attack_ready_at = m.tick + C.SWORD_INTERVAL
	actor.hidden = 0
	var dressed := Gear.dress(m, actor)
	if not dressed:
		var roll := check(m, actor, "medicine", C.AID_DC)
		m.emit("check", {"actor": actor.id, "skill": Skills.title("medicine"), "face": roll["face"], "bonus": roll["bonus"], "dc": C.AID_DC, "success": roll["success"]})
		dressed = roll["success"]
	if dressed:
		ally.dying = false
		ally.stable = true
		ally.tally = {"successes": 0, "failures": 0}
		m.emit("stabilised", {"actor": ally.id, "by": actor.id})
	return ""


static func _all(m: Node) -> Array:
	var ids: Array = m.actors.keys()
	ids.sort()
	return ids.map(func(id: int) -> Actor: return m.actors[id])


# --- reactions -------------------------------------------------------------

static func can_react(m: Node, actor: Actor) -> bool:
	return actor.can_act() and m.tick >= actor.reaction_ready_at and actor.react != "off"


static func use_reaction(m: Node, actor: Actor, what: String, target: int = 0) -> void:
	actor.reaction_ready_at = m.tick + C.REACTION_TICKS
	m.emit("reaction", {"actor": actor.id, "what": what, "target": target})


## A fighter beside the victim gives the foe's roll disadvantage.
static func protect(m: Node, source: Actor, target: Actor) -> bool:
	for other: Actor in _all(m):
		if other == target or other.kind != "fighter" or other.grip == "two" or not can_react(m, other) or other.react == "attack":
			continue
		if other.flat_distance(target.position) <= C.REACH and absf(other.position.y - target.position.y) < 1.2 and Ailments.sees(other, source) and m.line_clear(other.eye(), source.eye()):
			use_reaction(m, other, "прикрывает щитом", target.id)
			return true
	return false


## Shield answers a blow that lands: by default only when +5 AC turns it aside.
static func shield(m: Node, target: Actor, face: int, total: int, ac: int) -> bool:
	if target.kind not in ["wizard", "sorcerer"] or not can_react(m, target) or target.shield_until > m.tick:
		return false
	var circle := free_slot(target, 1, false)
	if circle == 0 or (target.react == "save" and (face == 20 or total >= ac + C.SHIELD_AC)):
		return false
	target.slots[circle - 1] -= 1 # another creature's event: the slot lock does not apply
	target.shield_until = m.tick + C.SHIELD_TICKS
	target.hidden = 0
	use_reaction(m, target, "накрывается «Щитом»")
	return true


static func dodges(m: Node, source: Actor, target: Actor) -> bool:
	if target.kind != "rogue" or not can_react(m, target) or target.react == "attack":
		return false
	if not Ailments.sees(target, source) or not m.line_clear(target.eye(), source.eye()):
		return false
	use_reaction(m, target, "уклоняется")
	return true


## Whether this creature would strike at someone walking out of its reach.
static func guards_reach(m: Node, actor: Actor) -> bool:
	if not actor.can_act() or actor.prone or m.tick < actor.reaction_ready_at:
		return false
	match actor.kind:
		"fighter":
			return actor.react in ["all", "attack"]
		"rogue", "ranger":
			return actor.react in ["all", "attack"] and actor.weapon == "sword"
		"priest":
			return actor.react == "on"
		"barbarian", "druid", "paladin":
			return actor.react == "all"
		"monk":
			return actor.react in ["all", "attack"]
		"bard":
			return actor.react == "attack"
		"warlock":
			return actor.react == "attack" and actor.weapon == "blade"
		"guard", "keeper":
			return m.guard_attacks
	return false
