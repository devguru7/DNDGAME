extends RefCounted
## One blow of one body against another, or against a thing: a blade, an arrow, a bolt, claws. Whoever
## strikes and whyever, the d20, the cover, the damage and what follows are counted here, step by step
## in strike(), and told as "attack". When a blow is allowed and what it costs is not decided here.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Rules := preload("res://core/rules.gd")
const Arms := preload("res://core/arms.gd")
const Cover := preload("res://core/cover.gd")
const Reach := preload("res://core/reach.gd")
const HandRules := preload("res://core/hand.gd")
const Charge := preload("res://sim/charge.gd")
const Finale := preload("res://core/finale.gd")
const Items := preload("res://core/items.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Bard := preload("res://sim/bard.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Gear := preload("res://sim/gear.gd")
const Hand := preload("res://sim/hand.gd")
const Kindred := preload("res://sim/kindred.gd")
const Monk := preload("res://sim/monk.gd")
const Paladin := preload("res://sim/paladin.gd")
const Past := preload("res://sim/past.gd")
const Pets := preload("res://sim/pets.gd")
const Powers := preload("res://sim/powers.gd")
const Ranger := preload("res://sim/ranger.gd")
const Reactions := preload("res://sim/reactions.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Stance := preload("res://sim/stance.gd")
const Help := preload("res://sim/help.gd")
const Unaimed := preload("res://sim/unaimed.gd")
const Warlock := preload("res://sim/warlock.gd")


## One blow on its way through the four steps of strike(). Each step reads what the ones before it have
## written here and writes only its own part, so one of them can be changed without the others.
class Blow:
	# What strike() was asked for.
	var source: Actor
	var target: Actor
	var count := 0
	var sides := 0
	var bonus := 0
	var ranged := false
	var options := {} # the caller's own: "rolled", "dealt" and "chance" go back to it from here
	var near := false
	var reaction := false
	var type := "" # of the damage
	# circumstances()
	var advantage := false
	var disadvantage := false
	var cover := 0
	var guard := 0 # and what the dice give a hero who meets it so, see sim/guard.gd
	# decide()
	var hit := false
	var critical := false
	var share := 100 # percent of the damage: how clean the blow is
	var hide := 100 # and what the armor lets through; both only in the new way of fighting
	var chance := 1.0 # and there the part of the damage of a blow nobody points
	# damage(), only after a hit
	var total := 0
	var trick := "" # of the rogue, for a part of the sneak attack
	var smite := {}
	# Every step adds what the log and the screen should know: this goes out as "attack".
	var told := {}

	func _init(from: Actor, to: Actor, weapon: String, dice_count: int, dice_sides: int, plus: int, far: bool, more: Dictionary) -> void:
		source = from
		target = to
		count = dice_count
		sides = dice_sides
		bonus = plus
		ranged = far
		options = more
		near = more.get("near", Reach.within(from.position, to.position, to.radius))
		reaction = more.get("reaction", false)
		type = more.get("type", from.move("attack").get("harm", ""))
		told = {"actor": from.id, "target": to.id, "weapon": weapon}
		if more.has("move"):
			told["move"] = more["move"]
			told["series"] = more.get("series", false)


## weapon: its name for the log. options: "arm", the key of core/arms.gd by which everything else
## knows it; "arrow" for a shot of somebody without one; "dis" extra disadvantage, "sneak", "vex",
## "reaction" for an opportunity attack, "hand" for a blow that goes where the player points,
## "follows" for a second foe under the same swing: how cleanly it has met the first, which the blow
## leaves behind in "clean" ("" in the old way), "flown" for a shot of the new way: how it has passed,
## and in "adv" whether it had advantage when it left.
static func strike(m: Node, source: Actor, target: Actor, weapon: String, count: int, sides: int, bonus: int, ranged: bool, options: Dictionary = {}) -> bool:
	if Grimoire.guard(m, source, target, not options.has("flown") and (Arms.looses(options.get("arm", "")) or options.get("arrow", false))) != "": # what has flown has met the wind on its way
		source.hidden = 0
		return false
	var blow := Blow.new(source, target, weapon, count, sides, bonus, ranged, options)
	if not options.has("near") and Hand.leads(m, source, options):
		blow.near = Reach.within(source.position, Past.place(m, source, target), target.radius)
	circumstances(m, blow)
	blow.told.merge(Hand.tells(m, source, options))
	if Hand.leads(m, source, options):
		Hand.decide(m, blow, bonus_of(m, blow))
	elif Unaimed.leads(m, source, target, options):
		Unaimed.decide(m, blow, bonus_of(m, blow))
	else:
		blow.guard = m.Guard.armor(m, source, target)
		decide(m, blow)
	if blow.hit:
		damage(m, blow)
	aftermath(m, blow)
	return blow.hit


## A blow that has not been dealt, with what speaks for it and against it: for the screen. Nothing is
## spent. options: as for strike(); from_afar: a shot, else it is at arm's length.
static func foreseen(m: Node, source: Actor, target: Actor, options: Dictionary, from_afar := false) -> Blow:
	var blow := Blow.new(source, target, "", 0, 0, 0, from_afar, options if from_afar else options.merged({"near": true}))
	odds(m, blow)
	return blow


## Advantage and disadvantage, as they are now: it only looks, circumstances() spends.
static func odds(m: Node, blow: Blow) -> void:
	var source := blow.source
	var target := blow.target
	var options := blow.options
	var states := Ailments.on_attack(m, source, target)
	var charmed := Grimoire.tilt(m, source, target)
	var reckless: bool = source.reckless_until > m.tick or _dares(blow)
	var advantage: bool = states[0] or bool(options.get("adv", false)) or bool(options.get("flown", {}).get("adv", false)) or (target.prone and blow.near) or source.hidden > 0 or reckless or target.reckless_until > m.tick
	var disadvantage: bool = states[1] or (target.prone and not blow.near) or (blow.ranged and hostile_adjacent(m, source)) \
		or target.hidden > 0 or target.id == m._chased or charmed[1] or bool(options.get("dis", false))
	if source.form == "wolf" and ally_beside(m, source, target): # Pack Tactics
		advantage = true
	if Stance.eludes(m, target) and Ailments.sees(target, source):
		disadvantage = true
	if Paladin.shone(m, target):
		advantage = true
	if Help.given(m, source, target):
		advantage = true
	if Pets.helper(m, source, target) != null:
		advantage = true
	if Pets.wary(target):
		disadvantage = true
	if Kindred.outlined(m, target) and Ailments.sees(source, target):
		advantage = true
	if not blow.ranged and Kindred.enfeebled(m, source):
		disadvantage = true
	if target.shaken_until > m.tick:
		advantage = true
	if source.sapped_until > m.tick:
		disadvantage = true
	if source.vex_until > m.tick and source.vex_target == target.id:
		advantage = true
	blow.advantage = advantage
	blow.disadvantage = disadvantage


## A barbarian who has chosen to strike without care.
static func _dares(blow: Blow) -> bool:
	return blow.source.kind == "barbarian" and blow.source.reckless and not blow.reaction


## The first step: advantage, disadvantage and cover. What is good for one attack is spent here.
static func circumstances(m: Node, blow: Blow) -> void:
	var source := blow.source
	var target := blow.target
	var options := blow.options
	odds(m, blow)
	if _dares(blow):
		source.reckless_until = m.tick + C.RECKLESS_TICKS
	if source.kind == "barbarian":
		Powers.prolong(m, source)
	var friend := Pets.helper(m, source, target)
	if friend != null:
		friend.helping_until = 0
	Help.spend(m, source, target)
	if target.shaken_until > m.tick:
		target.shaken_until = 0
	if source.sapped_until > m.tick:
		source.sapped_until = 0
	if source.vex_until > m.tick and source.vex_target == target.id:
		source.vex_until = 0
	if source.is_foe() and not target.is_foe() and Reactions.protect(m, source, target):
		blow.disadvantage = true
	var cover: int = Cover.behind(m.get_world_3d().direct_space_state, options["from"], target.position, target.tall / 1.8) if options.has("from") else cover_of(m, source, target, blow.ranged)
	if cover == 2 and blow.ranged and Gear.has(source, "war_wand") and not Arms.wields(options.get("arm", "")): # half cover does not stop its owner's spells
		cover = 0
	blow.cover = cover
	blow.told.merge({"adv": blow.advantage, "dis": blow.disadvantage, "cover": cover})


## The second step: whether it lands. The d20 against the armor, everything that meddles with that
## roll, and the reflections, which take a blow that would have landed.
static func decide(m: Node, blow: Blow) -> void:
	var source := blow.source
	var target := blow.target
	var face := Kindred.d20(m, source, blow.advantage, blow.disadvantage)
	var bless := Powers.bless_die(m, source)
	var to_hit := bonus_of(m, blow) + bless
	var armor := Powers.armor(m, target) + blow.cover + blow.guard
	if blow.options.has("spell"):
		face = Sorcerer.seek(m, source, face, to_hit, armor)
	var last := Powers.rescue(m, source, face, to_hit, armor, true)
	face = last["face"]
	to_hit += last["extra"]
	var hit := Rules.attack_hits(face, to_hit, armor)
	if hit and target.is_hero() and Reactions.shield(m, target, face, face + to_hit, armor):
		armor = Powers.armor(m, target) + blow.cover + blow.guard
		hit = Rules.attack_hits(face, to_hit, armor)
	if hit and not target.is_foe() and face != 20:
		to_hit -= Bard.cut(m, source, face + to_hit - armor)
		hit = Rules.attack_hits(face, to_hit, armor)
	var glass := Grimoire.mirrored(m, source, target) if hit else -1
	blow.hit = hit and glass == -1
	blow.critical = blow.hit and (face == 20 or (blow.near and target.under("felled")))
	blow.told.merge({"face": face, "bonus": to_hit, "bless": bless, "ac": armor, "hit": blow.hit, "crit": blow.critical})
	if blow.guard > 0:
		blow.told["guard"] = blow.guard
	if glass != -1:
		blow.told["glass"] = glass


## All there is to hit but the dice.
static func bonus_of(m: Node, blow: Blow) -> int:
	return int(blow.options.get("to_hit", blow.source.stats["attack"])) - Ailments.burden(blow.source) + _edge(m, blow)[0] \
		+ (C.BLADE_BONUS if Paladin.hallowed(m, blow.source) and not blow.ranged else 0)


## The third step, for a blow that has landed: how much it takes. Nobody is hurt yet, but whatever
## is spent on the damage, and on taking less of it, is spent here.
static func damage(m: Node, blow: Blow) -> void:
	var source := blow.source
	var target := blow.target
	var options := blow.options
	var told := blow.told
	var critical := blow.critical
	var total := _dice(m, blow)
	if Powers.raging(m, source):
		total += C.RAGE_BONUS
		told["damage_bonus"] += C.RAGE_BONUS
		if source.reckless_until > m.tick and m.tick >= source.frenzy_at: # Frenzy: the first foe hit in a round
			source.frenzy_at = m.tick + C.RECKLESS_TICKS
			told["frenzy"] = m.dice.rolls(C.RAGE_BONUS * (2 if critical else 1), 6)
			total += Rules.total(m.dice_array(told["frenzy"]))
	var has_advantage := blow.advantage and not blow.disadvantage
	var has_disadvantage := blow.disadvantage and not blow.advantage
	var eligible: bool = bool(options.get("sneak", false)) and (blow.reaction or m.tick >= source.sneak_ready_at)
	if eligible and (has_advantage or (not has_disadvantage and ally_beside(m, source, target))):
		# A strike on someone else's move spends the reaction, not the main window.
		if not blow.reaction:
			source.sneak_ready_at = m.tick + C.SNEAK_TICKS
		if source.trick != "" and target.hp > 0 and (source.trick != "trip" or Charge.falls(m, source, target)): # no die is given for nothing
			blow.trick = source.trick
		var pool := 3 if blow.trick == "" else 2
		var extra: Array[int] = m.dice.rolls(pool * 2 if critical else pool, 6)
		told["sneak"] = extra
		total += Rules.total(extra)
	if not target.is_foe():
		total = maxi(0, total - Bard.cut(m, source, 0, "damage"))
	if target.is_hero() and Reactions.dodges(m, source, target):
		total = Rules.half(total)
		told["dodged"] = true
	var turned := Monk.deflect(m, source, target, total, blow.type)
	if turned > 0:
		told["deflected"] = turned
		total -= turned
	var harm := Paladin.harm(m, source, target, total, blow.type)
	var hunt := Ranger.extra(m, source, target, critical)
	if hunt.has("colossus"):
		told["colossus"] = hunt["colossus"]
		total += Rules.total(hunt["colossus"])
	var left := Powers.soak(m, target, total, harm)
	if left != total:
		told["resisted" if left < total else "exposed"] = true
		total = left
	if not blow.ranged and not blow.reaction:
		blow.smite = Paladin.smite(m, source, target, HandRules.dealt(total, blow.share, blow.hide), critical)
	if not blow.smite.is_empty():
		told["smite"] = blow.smite
		total += blow.smite["damage"]
	var curse := Warlock.extra(m, source, target, critical, bool(options.get("blade", false)))
	if curse.has("doom"):
		told["doom"] = curse["doom"]
		total += Powers.soak(m, target, Rules.total(curse["doom"]), "force")
	if curse.has("hex"):
		told["hex"] = curse["hex"]
		total += Powers.soak(m, target, Rules.total(curse["hex"]), "necrotic")
	if hunt.has("mark"):
		told["mark"] = hunt["mark"]
		total += Powers.soak(m, target, Rules.total(hunt["mark"]), "force")
	var giant := Kindred.extra(m, source, target, critical)
	if not giant.is_empty():
		told["giant"] = giant
		total += Powers.soak(m, target, Rules.total(m.dice_array(giant["faces"])), giant["type"])
	for charm: Array in Grimoire.extra(m, source, target, critical, options):
		var gain := Powers.soak(m, target, Rules.total(m.dice_array(charm[1])), charm[2] if charm[2] != "" else harm) if charm[3] > 0 else -Rules.total(m.dice_array(charm[1]))
		told.get_or_add("charms", []).append([charm[0], charm[1], charm[3]])
		total = maxi(1 if total > 0 else 0, total + gain)
	blow.total = HandRules.weighed(Kindred.weaken(m, source, HandRules.dealt(total, blow.share, blow.hide)), blow.chance)
	told["damage"] = blow.total
	options["dealt"] = blow.total


## The dice of the weapon itself, before everything that comes on top of them.
static func _dice(m: Node, blow: Blow) -> int:
	var source := blow.source
	var told := blow.told
	var bonus: int = blow.bonus + _edge(m, blow)[1]
	var rolled := Rules.damage(m.dice, blow.count, blow.sides, bonus, blow.critical)
	if Kindred.savage(m, source, "piercing" if blow.options.get("blade", false) else blow.type, blow.options.has("spell")):
		var again := Rules.damage(m.dice, blow.count, blow.sides, bonus, blow.critical)
		told["savage"] = [rolled["total"], again["total"]]
		if again["total"] > rolled["total"]:
			rolled = again
	if blow.options.has("spell"):
		Sorcerer.temper(m, source, rolled, blow.sides, blow.options["spell"])
		blow.options["rolled"] = rolled["faces"].slice(0, rolled["first"])
		told["first"] = rolled["first"]
	told["faces"] = rolled["faces"]
	told["damage_bonus"] = bonus
	told["sides"] = blow.sides
	if source.stats.get("might", 100) != 100:
		told["might"] = source.stats["might"]
	return Finale.blow(source.stats, rolled["total"])


## What the things and the charms on the weapon add: [to the roll, to the damage].
static func _edge(m: Node, blow: Blow) -> Array[int]:
	var arm: String = blow.options.get("arm", "")
	var edge := Items.edge(blow.source.stats, arm, blow.ranged)
	var honed := Grimoire.edge(m, blow.source, arm)
	return [edge[0] + honed, edge[1] + honed]


## The last step, hit or miss: the blow is told, the wound is dealt, and everybody answers it.
static func aftermath(m: Node, blow: Blow) -> void:
	var source := blow.source
	var target := blow.target
	var told := blow.told
	var spared := false
	if blow.hit:
		if blow.options.get("vex", false) and blow.total > 0:
			source.vex_target = target.id
			source.vex_until = m.tick + C.VEX_TICKS
		# A melee blow chosen in advance can take a monster alive.
		spared = source.mercy and not blow.ranged and target.is_foe() and blow.total >= target.hp
		if spared:
			target.channel_until = 0
			Powers.end_concentration(m, target, "down")
			target.capture()
	source.hidden = 0
	source.stray = false
	Ailments.broke_cover(m, source)
	m.emit("attack", told)
	if spared:
		m.emit("captured", {"actor": target.id, "by": source.id})
		Warlock.reap(m, target)
		if source.kind == "warlock":
			Warlock._boon(m, source)
	elif blow.hit:
		m.hurt(target, blow.total, blow.critical, blow.source)
		if told.get("deflected", 0) > 0 and blow.total == 0:
			Monk.give_back(m, target, source, blow.ranged, blow.type)
		Paladin.seal(m, source, target, blow.smite)
		if told.has("doom") and target.in_fight() and Charge.falls(m, source, target):
			target.fall_out()
			target.stands_at = 0
		if source.kind == "warlock" and target.is_foe() and not target.in_fight():
			Warlock._boon(m, source)
		if told.has("giant"):
			Kindred.after_hit(m, target, told["giant"]["line"])
		Kindred.answer(m, target, source)
		Warlock.rebuke(m, target, source)
		if not blow.reaction:
			Ranger.bind(m, source, target)
		if blow.trick != "":
			Powers.cunning_strike(m, source, target, blow.trick)


## What a hit of a sword adds: the next attack of the target goes wrong. In the new way, where nearly every blow is a hit, one
## body suffers it once in a while, whoever strikes.
static func sap(m: Node, target: Actor) -> void:
	if m.combat == Combat.NEW:
		if HandRules.unsapped(target.sap_at, m.tick) != "":
			return
		target.sap_at = m.tick + HandRules.SAP_AGAIN
	target.sapped_until = m.tick + C.SAP_TICKS


## An attack on a thing: the state of the attacker weighs as in a fight. arm: the key of
## core/arms.gd; whatever has none goes the way the hero's left button does, and in the new way as what it is:
## a spell or a splash, which a foe at hand does not spoil. at: where the thing is,
## by_hand: a blow that goes where the player points, flown: a shot that has gone there. Returns the damage.
static func hit_thing(m: Node, actor: Actor, what: Dictionary, at: Vector3, armor: int, weapon: String, count: int, sides: int, bonus: int, arm: String, by_hand := false, flown := {}) -> int:
	var strong := actor.kind == "barbarian"
	if strong and actor.reckless:
		actor.reckless_until = m.tick + C.RECKLESS_TICKS
	var ranged: bool = Arms.shoots(arm) if arm != "" else not flown.is_empty() if m.combat == Combat.NEW else m._shoots(actor)
	var plus := thing_bonus(m, actor, arm, ranged)
	bonus += plus[1]
	var odds := thing_odds(m, actor, ranged)
	var data := {"actor": actor.id, "weapon": weapon}
	var how := {"hand": by_hand} if flown.is_empty() else {"flown": flown}
	if Hand.leads(m, actor, how):
		data.merge(Hand.tells(m, actor, how))
		data.merge(Hand.decide_thing(m, actor, at, armor, plus[0], odds, flown))
	else:
		var face := Kindred.d20(m, actor, odds[0], odds[1])
		var to_hit := plus[0] + Powers.bless_die(m, actor)
		var last := Powers.rescue(m, actor, face, to_hit, armor, true)
		face = last["face"]
		to_hit += last["extra"]
		data.merge({"face": face, "bonus": to_hit, "ac": armor, "hit": Rules.attack_hits(face, to_hit, armor), "crit": face == 20})
	data.merge(what)
	var amount := 0
	if data["hit"]:
		if strong and Powers.raging(m, actor):
			bonus += C.RAGE_BONUS
		var rolled := Rules.damage(m.dice, count, sides, bonus, data["crit"])
		amount = HandRules.dealt(rolled["total"], data.get("share", 100), data.get("hide", 100))
		data.merge({"faces": rolled["faces"], "damage_bonus": bonus, "sides": sides, "damage": amount})
	Ailments.broke_cover(m, actor)
	m.emit("attack", data)
	return amount


## All there is but the dice for a blow at a thing: [to hit, to the damage].
static func thing_bonus(m: Node, actor: Actor, arm: String, ranged: bool) -> Array[int]:
	var innate := arm == "fire_bolt" and actor.kind != "wizard" # the bolt of an infernal tiefling
	var edge := Items.edge(actor.stats, arm, ranged)
	var honed := Grimoire.edge(m, actor, arm) if m.combat == Combat.NEW else 0 # forgotten in the old way, see PROGRESS.md, 2
	return [(Kindred.skill(actor) if innate else int(actor.stats["attack"])) - Ailments.burden(actor) + (C.BLADE_BONUS if Paladin.hallowed(m, actor) else 0) \
		+ (C.ARCHERY if arm == "longbow" else 0) + edge[0] + honed, edge[1] + honed]


## Advantage and disadvantage of a blow at a thing, as they are now.
static func thing_odds(m: Node, actor: Actor, ranged: bool) -> Array[bool]:
	return [actor.reckless_until > m.tick or actor.kind == "barbarian" and actor.reckless or actor.has("invisible"),
		actor.under("clumsy") or Ailments.scared(m, actor) or (ranged and hostile_adjacent(m, actor))]


## Partial cover from walls and, for shots, from whoever stands in between.
static func cover_of(m: Node, source: Actor, target: Actor, ranged: bool) -> int:
	var value := Cover.behind(m.get_world_3d().direct_space_state, source.eye(), target.position, 1.5 if target.kind == "keeper" else target.tall / 1.8)
	if value == 0 and ranged:
		var others: Array = []
		for other: Actor in m.actors.values():
			if other != source and other != target and other.in_fight() and not other.prone:
				others.append([other.position, other.radius, other.tall])
		if Cover.between(source.eye(), target.at_height(1.2), others):
			value = Cover.HALF
	return value


static func hostile_adjacent(m: Node, actor: Actor) -> bool:
	for other: Actor in m.actors.values():
		if other.is_foe() == actor.is_foe() or not other.can_act():
			continue
		if Reach.near(actor.position, Past.place(m, actor, other), other.radius) \
				and Ailments.sees(other, actor) and m.line_clear(other.eye(), actor.eye()):
			return true
	return false


static func ally_beside(m: Node, source: Actor, target: Actor) -> bool:
	for other: Actor in m.actors.values():
		if other != source and other.is_foe() == source.is_foe() and other.can_act() and Reach.near(other.position, target.position, target.radius):
			return true
	return false
