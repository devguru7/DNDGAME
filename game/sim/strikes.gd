extends RefCounted
## The left button of a hero, whatever the class: the swing of a blade, the bow, the cantrip, and the
## shove. When one may be made, what it costs and whom it reaches is decided here; a class with more to
## say has it in its own file. The blow itself is sim/blows.gd, the flight sim/shots.gd. Every
## function takes the match.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Rules := preload("res://core/rules.gd")
const Arms := preload("res://core/arms.gd")
const Combat := preload("res://core/combat.gd")
const Way := preload("res://sim/way.gd")
const Forms := preload("res://core/forms.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Will := preload("res://sim/will.gd")
const Charge := preload("res://sim/charge.gd")
const Blows := preload("res://sim/blows.gd")
const Hand := preload("res://sim/hand.gd")
const Shots := preload("res://sim/shots.gd")
const Powers := preload("res://sim/powers.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Bard := preload("res://sim/bard.gd")
const Druid := preload("res://sim/druid.gd")
const Monk := preload("res://sim/monk.gd")
const Ranger := preload("res://sim/ranger.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")
const Warlock := preload("res://sim/warlock.gd")


## An attack, and the one more that Haste gives each round. data: the command of the client.
static func swing(m: Node, actor: Actor, data: Dictionary) -> String:
	var wrong := Hand.refuses(m, data)
	if wrong != "":
		return wrong
	var ready := Tempo.button_left(m, actor) == 0
	var reason := _attack(m, actor, data)
	if reason == "":
		m.Rest.stirred(m, actor, "blow")
	if ready and reason == "":
		Scrolls.again(m, actor)
	return reason


static func _attack(m: Node, actor: Actor, data: Dictionary) -> String:
	var wait := Tempo.button_left(m, actor)
	if wait > 0 and actor.beams.is_empty() and not (actor.kind == "sorcerer" and Sorcerer.hastes(actor, "sorcerous_burst")):
		# One press shortly before recovery is remembered.
		if wait <= C.INPUT_BUFFER_TICKS:
			actor.buffered = data.merged({"looking": m.looking}, true)
			return ""
		return Tempo.button_refusal(m, actor)
	var to_rope := bool(data.get("rope", false))
	var brace := str(data.get("brace", ""))
	if m.mission.braces.get(brace, 0) <= 0:
		brace = ""
	var target: Actor = m.actors.get(int(data.get("target", 0)))
	if target != null and (not target.is_foe() or not target.in_fight()):
		target = null
	if target != null and Ailments.charmed_by(actor, target):
		return Powers.CHARMED
	var aim: Variant = data.get("aim", Vector3.ZERO)
	var aim_point: Vector3 = aim if aim is Vector3 and (aim as Vector3).is_finite() else actor.eye() + actor.forward() * 5.0
	Hand.takes(m, actor, aim_point, data)
	if target == null and not to_rope and brace == "" and aim is Vector3 and Way.by_dice(m, actor): # a click beside the foe
		target = m.Throw.near(m, actor, aim_point)
	var mark := Shots.pointed(m, actor, target, to_rope, brace, aim_point)
	match actor.kind:
		"fighter", "barbarian", "paladin":
			return _melee(m, actor, target, to_rope, brace, Arms.left(actor.kind, actor.weapon))
		"wizard":
			return _firebolt(m, actor, mark)
		"priest":
			return sacred_flame(m, actor, target)
		"bard": # words for the living, the dagger for a lock
			return _melee(m, actor, null, false, brace, "dagger") if brace != "" else Bard.mock(m, actor, target)
		"druid":
			if actor.form != "":
				return Druid.maul(m, actor, target, to_rope, brace)
			if target != null and not Grimoire.mine(m, actor.id, "shillelagh").is_empty() and m.can_touch(actor, target):
				return _shillelagh(m, actor, target)
			return _wisp(m, actor, mark)
		"monk":
			Tempo.spend_blow(m, actor, int(Arms.ALL["fist"]["every"]))
			Monk.blow(m, actor, target, brace)
			return ""
		"ranger":
			return Ranger.attack(m, actor, target, to_rope, brace, aim_point)
		"sorcerer":
			return Sorcerer.attack(m, actor, mark)
		"warlock":
			return Warlock.attack(m, actor, target, to_rope, brace, aim_point) if actor.beams.is_empty() else Warlock.direct(m, actor, target, to_rope, brace, aim_point)
	if actor.weapon == "sword":
		if m.combat == Combat.NEW and actor.arrows <= 0 and not (target != null and m.can_strike(actor, target)) and not (brace != "" and m.can_handle(actor, Map.BRACES[brace]["point"])):
			return m.Quiver.EMPTY
		return _melee(m, actor, target, false, brace, "shortsword")
	return _bow(m, actor, mark)


# --- at arm's length ---------------------------------------------------------

## What the left button would now strike with a foe at hand: the options of that blow by which
## bonuses are counted. {}: nothing, this hero only shoots or speaks.
static func at_hand(m: Node, actor: Actor) -> Dictionary:
	if actor.form != "":
		return {"hand": true}
	var key := Arms.left(actor.kind, actor.weapon)
	match actor.kind:
		"druid":
			key = "" if Grimoire.mine(m, actor.id, "shillelagh").is_empty() else "shillelagh"
		"ranger":
			key = Ranger.blade(actor)
	return {} if key == "" or Arms.ALL[key].has("far") else {"hand": true, "arm": key}


## The same with a rope or a lock at hand.
static func at_thing(actor: Actor, rope: bool) -> Dictionary:
	if actor.form != "":
		return {"hand": true} if not rope or Forms.ALL[actor.form]["harm"] == "slashing" else {}
	var key := Arms.at_thing(actor.kind, actor.weapon, rope)
	if actor.kind == "ranger" and not rope:
		key = Ranger.blade(actor)
	return {} if key == "" else {"hand": true, "arm": key}


## One swing of a steel weapon; key: its line in core/arms.gd.
static func _melee(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, key: String) -> String:
	var arm: Dictionary = Arms.ALL[key]
	var weapon: String = arm["name"]
	var count: int = arm["dice"][0]
	var sides := Arms.sides(key, actor.grip, actor.grappling)
	var bonus: int = arm["dice"][2]
	var interval: int = arm["every"]
	if actor.surge_swings > 0:
		actor.surge_swings -= 1
		interval = C.SURGE_INTERVAL # separate swings in quick succession, never at once
	Tempo.spend_blow(m, actor, interval)
	actor.channel_until = 0
	if to_rope and Arms.cuts(key) and _at_rope(m, actor):
		m._hit_rope(actor, weapon, count, sides, bonus, key, true)
		return ""
	if brace != "" and m.can_handle(actor, Map.BRACES[brace]["point"]):
		m._hit_brace(actor, brace, weapon, count, sides, bonus, key, true)
		return ""
	if target != null and m.can_strike(actor, target):
		var options := {"type": arm["harm"], "arm": key, "hand": true, "sneak": actor.kind == "rogue", "vex": Arms.masters(key, "vex")}
		var hit := Blows.strike(m, actor, target, weapon, count, sides, bonus, false, options)
		if hit and Arms.masters(key, "sap") and target.in_fight():
			Blows.sap(m, target)
		if hit and Arms.masters(key, "cleave") and m.tick >= actor.cleave_at:
			_cleave(m, actor, target, key, options.get("clean", ""))
		return ""
	m.emit("whiff", {"actor": actor.id}.merged(Hand.tells(m, actor, {"hand": true})))
	return ""


## The great axe goes on into a second foe beside the first, without the arm's strength. clean: how
## the first was struck; led by the hand, the axe does not reach behind the back.
static func _cleave(m: Node, actor: Actor, first: Actor, key: String, clean: String) -> void:
	var arc := Reach.AROUND if clean == "" else Reach.ARC
	var arm: Dictionary = Arms.ALL[key]
	for id: int in m.actors:
		var other: Actor = m.actors[id]
		if other == first or not other.is_foe() or not other.in_fight() or Ailments.charmed_by(actor, other) \
				or not Reach.within(other.position, first.position, other.radius + first.radius) or not m.can_strike(actor, other, C.REACH, arc):
			continue
		actor.cleave_at = m.tick + C.RECKLESS_TICKS
		Blows.strike(m, actor, other, arm["name"] + " с размаха", arm["dice"][0], arm["dice"][1], 0, false, {"type": arm["harm"], "arm": key, "follows": clean})
		return


## The staff under its spell; without a foe at hand the same button sends the wisp.
static func _shillelagh(m: Node, actor: Actor, target: Actor) -> String:
	var arm: Dictionary = Arms.ALL["shillelagh"]
	Tempo.spend_main(m, actor, int(arm["every"]))
	actor.channel_until = 0
	Blows.strike(m, actor, target, arm["name"], arm["dice"][0], arm["dice"][1], arm["dice"][2], false, {"type": arm["harm"], "arm": "shillelagh", "hand": true})
	return ""


## One blow in reach that is not a swing of steel: a beast's, a monk's, a pair of blades'. It goes
## where the player points, unless options say "hand": false. 1: a foe was hit, 0: missed, struck a thing or the air.
static func beast_blow(m: Node, actor: Actor, target: Actor, to_rope: bool, brace: String, weapon: String, dice_set: Array, options: Dictionary) -> int:
	actor.channel_until = 0
	var key: String = options.get("arm", "")
	options.merge({"hand": true})
	if to_rope and _at_rope(m, actor):
		m._hit_rope(actor, weapon, dice_set[0], dice_set[1], dice_set[2], key, options["hand"])
		return 0
	if brace != "" and m.can_handle(actor, Map.BRACES[brace]["point"]):
		m._hit_brace(actor, brace, weapon, dice_set[0], dice_set[1], dice_set[2], key, options["hand"])
		return 0
	if target != null and m.can_strike(actor, target):
		return int(Blows.strike(m, actor, target, weapon, dice_set[0], dice_set[1], dice_set[2], false, options))
	m.emit("whiff", {"actor": actor.id, "move": options.get("move", ""), "series": options.get("series", false)}.merged(Hand.tells(m, actor, options)))
	return 0


static func _at_rope(m: Node, actor: Actor) -> bool:
	return m.cargo == "intact" and Reach.rope(actor.position) and m.line_clear(actor.eye(), C.ROPE_POINT)


static func shove(m: Node, actor: Actor, target_id: int, knock: bool) -> String:
	var early: String = Tempo.shove_refusal(m, actor)
	if early == "":
		early = Tempo.blow_refusal(m, actor, "Атака ещё не восстановилась")
	if early != "":
		return early
	var target: Actor = m.actors.get(target_id)
	if target == null or not target.is_foe() or not target.in_fight() or not m.can_touch(actor, target):
		return "Нет цели рядом"
	if Ailments.charmed_by(actor, target):
		return Powers.CHARMED
	var firm := Charge.holds(m, actor, target) if knock else ""
	if firm != "":
		return firm
	Tempo.spend_shove(m, actor, C.SWORD_INTERVAL)
	actor.channel_until = 0
	actor.face_towards(target.position)
	var use_strength := int(target.stats["str_save"]) >= int(target.stats["dex_save"])
	var roll := Powers.save(m, target, "str" if use_strength else "dex", C.FIST_DC)
	if knock:
		Will.turn(m, target, roll, Will.FALL)
	var saved: bool = roll["saved"]
	m.emit("shove", {
		"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.FIST_DC,
		"ability": "СИЛ" if use_strength else "ЛОВ", "saved": saved, "knock": knock,
	})
	if saved:
		return ""
	if knock:
		target.fall_out()
		target.stands_at = 0
	else:
		var away := Vector3(target.position.x - actor.position.x, 0, target.position.z - actor.position.z)
		if away.length() < 0.01:
			away = actor.forward()
		m._push(target, away.normalized() * C.REACH)
	return ""


# --- from afar ---------------------------------------------------------------

## What the left button would now send flying, wherever it is pointed; null for whoever strikes by
## hand, speaks or prays. For whoever takes blades to a foe at hand it is the bow.
static func from_afar(m: Node, actor: Actor) -> Shots.Shot:
	if actor.form != "":
		return null
	match actor.kind:
		"wizard":
			return Shots.of("fire_bolt", "bolt")
		"druid":
			return Shots.of("starry_wisp", "wisp")
		"rogue":
			return _arrow() if actor.weapon == "bow" else null
		"ranger":
			return Ranger.arrow(actor) if m.combat != Combat.NEW or actor.arrows > 0 else null
		"sorcerer":
			return Sorcerer.burst(m, actor)
		"warlock":
			return Warlock.beam(actor, actor.beams.get("kind", "blast")) if actor.weapon == "beam" or not actor.beams.is_empty() else null # the button points what is still to come, whatever is in the hand
	return null


static func _arrow() -> Shots.Shot:
	return Shots.of("shortbow", "shot", {"sneak": true, "vex": Arms.masters("shortbow", "vex")})


static func _firebolt(m: Node, actor: Actor, mark: Dictionary) -> String:
	var arm: Dictionary = Arms.ALL["fire_bolt"]
	if Shots.distance(m, actor, mark) > arm["far"]:
		return "Слишком далеко"
	Tempo.spend_main(m, actor, int(arm["every"]))
	Shots.loose(m, actor, mark, Shots.of("fire_bolt", "bolt"))
	actor.hidden = 0
	return ""


## Starry Wisp: light that sticks to a living target and gives away the unseen.
static func _wisp(m: Node, actor: Actor, mark: Dictionary) -> String:
	var arm: Dictionary = Arms.ALL["starry_wisp"]
	if Shots.distance(m, actor, mark) > arm["far"]:
		return "Слишком далеко: до %d м" % arm["far"]
	Tempo.spend_main(m, actor, int(arm["every"]))
	actor.channel_until = 0
	if Shots.loose(m, actor, mark, Shots.of("starry_wisp", "wisp")):
		var target: Actor = m.actors[mark["target"]]
		if target.in_fight():
			target.lit_until = m.tick + C.WISP_TICKS
	actor.hidden = 0
	return ""


static func _bow(m: Node, actor: Actor, mark: Dictionary) -> String:
	if mark["rope"]:
		return "Стрелой верёвку не перебить: подойдите и режьте ({use})"
	if actor.arrows <= 0:
		return "Стрелы кончились"
	var arm: Dictionary = Arms.ALL["shortbow"]
	var distance := Shots.distance(m, actor, mark)
	if distance > arm["far"]:
		return "Слишком далеко"
	Tempo.spend_blow(m, actor, int(arm["every"]))
	actor.arrows -= 1
	actor.channel_until = 0
	var shot := _arrow()
	shot.options["dis"] = distance > arm["near"]
	Shots.loose(m, actor, mark, shot)
	actor.hidden = 0
	return ""


## A saving throw instead of an attack roll; cover short of a full wall does not help.
static func sacred_flame(m: Node, actor: Actor, target: Actor) -> String:
	var arm: Dictionary = Arms.ALL["sacred_flame"]
	if target == null:
		return "Наведите на врага"
	if actor.eye().distance_to(target.eye()) > arm["far"]:
		return "Слишком далеко: до %d м" % arm["far"]
	if not m.line_clear(actor.eye(), target.eye()):
		return "Преграда на пути"
	if not Ailments.sees(actor, target):
		return Powers.UNSEEN
	var stows: bool = actor.react == "on" # the mace goes back to the belt to free a hand
	Tempo.spend_main(m, actor, int(arm["every"]) + (C.SWAP_TICKS if stows else 0))
	if stows:
		actor.react = "off"
		m.emit("stowed", {"actor": actor.id})
	actor.channel_until = 0
	actor.hidden = 0
	var roll := Powers.save(m, target, arm["save"], C.SPELL_DC)
	var amount := 0
	var faces: Array = []
	if not roll["saved"]:
		faces = m.dice.rolls(arm["dice"][0], arm["dice"][1])
		amount = Powers.soak(m, target, Rules.total(m.dice_array(faces)), arm["harm"])
	m.emit("flame", {"actor": actor.id, "target": target.id, "face": roll["face"], "bonus": roll["bonus"], "dc": C.SPELL_DC,
		"saved": roll["saved"], "damage": amount, "faces": faces})
	m.hurt(target, amount, false, actor)
	return ""
