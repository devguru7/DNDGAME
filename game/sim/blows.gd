extends RefCounted
## One blow of one body against another, or against a thing: a blade, an arrow, a bolt, claws. Whoever
## strikes and whyever, the d20, the cover, the damage and what follows are counted here and told as
## "attack". When a blow is allowed and what it costs is not decided here. Every function takes the match.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Arms := preload("res://core/arms.gd")
const Cover := preload("res://core/cover.gd")
const Reach := preload("res://core/reach.gd")
const Finale := preload("res://core/finale.gd")
const Items := preload("res://core/items.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Bard := preload("res://sim/bard.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Gear := preload("res://sim/gear.gd")
const Kindred := preload("res://sim/kindred.gd")
const Monk := preload("res://sim/monk.gd")
const Paladin := preload("res://sim/paladin.gd")
const Pets := preload("res://sim/pets.gd")
const Powers := preload("res://sim/powers.gd")
const Ranger := preload("res://sim/ranger.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Warlock := preload("res://sim/warlock.gd")


## weapon: its name for the log. options: "arm", the key of core/arms.gd by which everything else
## knows it; "arrow" for a shot of somebody without one; "dis" extra disadvantage, "sneak", "vex",
## "reaction" for an opportunity attack.
static func strike(m: Node, source: Actor, target: Actor, weapon: String, count: int, sides: int, bonus: int, ranged: bool, options: Dictionary = {}) -> bool:
	var near := bool(options.get("near", Reach.within(source.position, target.position, target.radius)))
	var arm: String = options.get("arm", "")
	if Grimoire.guard(m, source, target, Arms.looses(arm) or options.get("arrow", false)) != "":
		source.hidden = 0
		return false
	var states := Ailments.on_attack(m, source, target)
	var charmed := Grimoire.tilt(m, source, target)
	if source.kind == "barbarian":
		if source.reckless and not bool(options.get("reaction", false)):
			source.reckless_until = m.tick + C.RECKLESS_TICKS
		Powers.prolong(m, source)
	var advantage: bool = states[0] or bool(options.get("adv", false)) or (target.prone and near) or source.hidden > 0 or source.reckless_until > m.tick or target.reckless_until > m.tick
	var disadvantage: bool = states[1] or (target.prone and not near) or (ranged and hostile_adjacent(m, source)) \
		or target.hidden > 0 or target.id == m._chased or charmed[1] or bool(options.get("dis", false))
	if source.form == "wolf" and ally_beside(m, source, target): # Pack Tactics
		advantage = true
	if Monk.evades(m, target) and Ailments.sees(target, source):
		disadvantage = true
	if Paladin.shone(m, target):
		advantage = true
	if Pets.helped(m, source, target):
		advantage = true
	if Pets.wary(target):
		disadvantage = true
	if Kindred.outlined(m, target) and Ailments.sees(source, target):
		advantage = true
	if not ranged and Kindred.enfeebled(m, source):
		disadvantage = true
	if target.shaken_until > m.tick:
		advantage = true
		target.shaken_until = 0
	if source.sapped_until > m.tick:
		disadvantage = true
		source.sapped_until = 0
	if source.vex_until > m.tick and source.vex_target == target.id:
		advantage = true
		source.vex_until = 0
	if source.is_foe() and not target.is_foe() and Powers.protect(m, source, target):
		disadvantage = true
	var face := Kindred.d20(m, source, advantage, disadvantage)
	var bless := Powers.bless_die(m, source)
	var edge := Items.edge(source.stats, arm, ranged)
	var honed := Grimoire.edge(m, source, arm)
	edge = [edge[0] + honed, edge[1] + honed]
	bonus += edge[1]
	var to_hit := int(options.get("to_hit", source.stats["attack"])) + bless - Ailments.burden(source) + edge[0]
	if Paladin.hallowed(m, source) and not ranged:
		to_hit += C.BLADE_BONUS
	var cover: int = Cover.behind(m.get_world_3d().direct_space_state, options["from"], target.position, target.tall / 1.8) if options.has("from") else cover_of(m, source, target, ranged)
	if cover == 2 and ranged and Gear.has(source, "war_wand") and not Arms.wields(arm): # half cover does not stop its owner's spells
		cover = 0
	var armor := Powers.armor(m, target) + cover
	if options.has("spell"):
		face = Sorcerer.seek(m, source, face, to_hit, armor)
	var last := Powers.rescue(m, source, face, to_hit, armor, true)
	face = last["face"]
	to_hit += last["extra"]
	var hit := Rules.attack_hits(face, to_hit, armor)
	if hit and target.is_hero() and Powers.shield(m, target, face, face + to_hit, armor):
		armor = Powers.armor(m, target) + cover
		hit = Rules.attack_hits(face, to_hit, armor)
	if hit and not target.is_foe() and face != 20:
		to_hit -= Bard.cut(m, source, face + to_hit - armor)
		hit = Rules.attack_hits(face, to_hit, armor)
	var glass := Grimoire.mirrored(m, source, target) if hit else -1
	hit = hit and glass == -1
	var critical := hit and (face == 20 or (near and target.under("felled")))
	var data := {
		"actor": source.id, "target": target.id, "weapon": weapon, "face": face, "bonus": to_hit, "bless": bless,
		"ac": armor, "hit": hit, "crit": critical, "adv": advantage, "dis": disadvantage, "cover": cover,
	}
	if glass != -1:
		data["glass"] = glass
	if options.has("move"):
		data["move"] = options["move"]
		data["series"] = options.get("series", false)
	var trick := ""
	var smite := {}
	var spared := false
	var total := 0
	if hit:
		var rolled := Rules.damage(m.dice, count, sides, bonus, critical)
		if Kindred.savage(m, source, "piercing" if options.get("blade", false) else str(options.get("type", source.move("attack").get("harm", ""))), options.has("spell")):
			var again := Rules.damage(m.dice, count, sides, bonus, critical)
			data["savage"] = [rolled["total"], again["total"]]
			if again["total"] > rolled["total"]:
				rolled = again
		if options.has("spell"):
			Sorcerer.temper(m, source, rolled, sides, options["spell"])
			options["rolled"] = rolled["faces"].slice(0, rolled["first"])
			data["first"] = rolled["first"]
		data["faces"] = rolled["faces"]
		data["damage_bonus"] = bonus
		data["sides"] = sides
		total = Finale.blow(source.stats, rolled["total"])
		if source.stats.get("might", 100) != 100:
			data["might"] = source.stats["might"]
		if Powers.raging(m, source):
			total += C.RAGE_BONUS
			data["damage_bonus"] += C.RAGE_BONUS
			if source.reckless_until > m.tick and m.tick >= source.frenzy_at: # Frenzy: the first foe hit in a round
				source.frenzy_at = m.tick + C.RECKLESS_TICKS
				data["frenzy"] = m.dice.rolls(C.RAGE_BONUS * (2 if critical else 1), 6)
				total += Rules.total(m.dice_array(data["frenzy"]))
		var reaction := bool(options.get("reaction", false))
		var has_advantage := advantage and not disadvantage
		var has_disadvantage := disadvantage and not advantage
		var eligible: bool = bool(options.get("sneak", false)) and (reaction or m.tick >= source.sneak_ready_at)
		if eligible and (has_advantage or (not has_disadvantage and ally_beside(m, source, target))):
			# A strike on someone else's move spends the reaction, not the main window.
			if not reaction:
				source.sneak_ready_at = m.tick + C.SNEAK_TICKS
			if source.trick != "" and target.hp > 0:
				trick = source.trick
			var pool := 3 if trick == "" else 2
			var extra: Array[int] = m.dice.rolls(pool * 2 if critical else pool, 6)
			data["sneak"] = extra
			total += Rules.total(extra)
		if not target.is_foe():
			total = maxi(0, total - Bard.cut(m, source, 0, "damage"))
		if target.is_hero() and Powers.dodges(m, source, target):
			total = Rules.half(total)
			data["dodged"] = true
		var harm: String = options.get("type", source.move("attack").get("harm", ""))
		var turned := Monk.deflect(m, source, target, total, harm)
		if turned > 0:
			data["deflected"] = turned
			total -= turned
		harm = Paladin.harm(m, source, target, total, harm)
		var hunt := Ranger.extra(m, source, target, critical)
		if hunt.has("colossus"):
			data["colossus"] = hunt["colossus"]
			total += Rules.total(hunt["colossus"])
		var left := Powers.soak(m, target, total, harm)
		if left != total:
			data["resisted" if left < total else "exposed"] = true
			total = left
		if not ranged and not reaction:
			smite = Paladin.smite(m, source, target, total, critical)
		if not smite.is_empty():
			data["smite"] = smite
			total += smite["damage"]
		var curse := Warlock.extra(m, source, target, critical, bool(options.get("blade", false)))
		if curse.has("doom"):
			data["doom"] = curse["doom"]
			total += Powers.soak(m, target, Rules.total(curse["doom"]), "force")
		if curse.has("hex"):
			data["hex"] = curse["hex"]
			total += Powers.soak(m, target, Rules.total(curse["hex"]), "necrotic")
		if hunt.has("mark"):
			data["mark"] = hunt["mark"]
			total += Powers.soak(m, target, Rules.total(hunt["mark"]), "force")
		var giant := Kindred.extra(m, source, critical)
		if not giant.is_empty():
			data["giant"] = giant
			total += Powers.soak(m, target, Rules.total(m.dice_array(giant["faces"])), giant["type"])
		for charm: Array in Grimoire.extra(m, source, target, critical, options):
			var gain := Powers.soak(m, target, Rules.total(m.dice_array(charm[1])), charm[2] if charm[2] != "" else harm) if charm[3] > 0 else -Rules.total(m.dice_array(charm[1]))
			data.get_or_add("charms", []).append([charm[0], charm[1], charm[3]])
			total = maxi(1 if total > 0 else 0, total + gain)
		total = Kindred.weaken(m, source, total)
		data["damage"] = total
		options["dealt"] = total
		if options.get("vex", false) and total > 0:
			source.vex_target = target.id
			source.vex_until = m.tick + C.VEX_TICKS
		# A melee blow chosen in advance can take a monster alive.
		spared = source.mercy and not ranged and target.is_foe() and total >= target.hp
		if spared:
			target.channel_until = 0
			Powers.end_concentration(m, target, "down")
			target.capture()
	source.hidden = 0
	source.stray = false
	Ailments.broke_cover(m, source)
	m.emit("attack", data)
	if spared:
		m.emit("captured", {"actor": target.id, "by": source.id})
		Warlock.reap(m, target)
		if source.kind == "warlock":
			Warlock._boon(m, source)
	elif hit:
		m.hurt(target, total, critical)
		if data.get("deflected", 0) > 0 and total == 0:
			Monk.give_back(m, target, source, ranged, options.get("type", source.move("attack").get("harm", "")))
		Paladin.seal(m, source, target, smite)
		if data.has("doom") and target.in_fight():
			target.fall_out()
			target.stands_at = 0
		if source.kind == "warlock" and target.is_foe() and not target.in_fight():
			Warlock._boon(m, source)
		if data.has("giant"):
			Kindred.after_hit(m, target, data["giant"]["line"])
		Kindred.answer(m, target, source)
		Warlock.rebuke(m, target, source)
		if not options.get("reaction", false):
			Ranger.bind(m, source, target)
		if trick != "":
			Powers.cunning_strike(m, source, target, trick)
	return hit


## An attack on a thing: the state of the attacker weighs as in a fight. arm: the key of
## core/arms.gd; whatever has none goes the way the hero's left button does. Returns the damage.
static func hit_thing(m: Node, actor: Actor, what: Dictionary, armor: int, weapon: String, count: int, sides: int, bonus: int, arm: String) -> int:
	var strong := actor.kind == "barbarian"
	if strong and actor.reckless:
		actor.reckless_until = m.tick + C.RECKLESS_TICKS
	var innate := arm == "fire_bolt" and actor.kind != "wizard" # the bolt of an infernal tiefling
	var ranged: bool = Arms.shoots(arm) if arm != "" else m._shoots(actor)
	var edge := Items.edge(actor.stats, arm, ranged)
	bonus += edge[1]
	var face := Kindred.d20(m, actor, actor.reckless_until > m.tick or actor.has("invisible"),
		actor.under("clumsy") or Ailments.scared(m, actor) or (ranged and hostile_adjacent(m, actor)))
	var to_hit := (Kindred.skill(actor) if innate else int(actor.stats["attack"])) + Powers.bless_die(m, actor) - Ailments.burden(actor) + (C.BLADE_BONUS if Paladin.hallowed(m, actor) else 0) + (C.ARCHERY if arm == "longbow" else 0) + edge[0]
	var last := Powers.rescue(m, actor, face, to_hit, armor, true)
	face = last["face"]
	to_hit += last["extra"]
	var hit := Rules.attack_hits(face, to_hit, armor)
	var data := {"actor": actor.id, "weapon": weapon, "face": face, "bonus": to_hit, "ac": armor, "hit": hit, "crit": face == 20}
	data.merge(what)
	var amount := 0
	if hit:
		if strong and Powers.raging(m, actor):
			bonus += C.RAGE_BONUS
		var rolled := Rules.damage(m.dice, count, sides, bonus, face == 20)
		amount = rolled["total"]
		data.merge({"faces": rolled["faces"], "damage_bonus": bonus, "sides": sides, "damage": amount})
	Ailments.broke_cover(m, actor)
	m.emit("attack", data)
	return amount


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
		if Reach.near(actor.position, other.position, other.radius) \
				and Ailments.sees(other, actor) and m.line_clear(other.eye(), actor.eye()):
			return true
	return false


static func ally_beside(m: Node, source: Actor, target: Actor) -> bool:
	for other: Actor in m.actors.values():
		if other != source and other.is_foe() == source.is_foe() and other.can_act() and Reach.near(other.position, target.position, target.radius):
			return true
	return false
