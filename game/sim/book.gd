extends RefCounted
## The living book on the server (docs/2d/BOOK.md): whether the spell is prepared and lies on the leaf the wizard has opened, how well it was said or
## laid in runes, and what that makes of it. The table and the reckoning are core/games/book.gd. Only the new way of fighting has the book.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Skills := preload("res://core/skills.gd")
const Table := preload("res://core/games/book.gd")
const Actor := preload("res://sim/actor.gd")
const Games := preload("res://sim/games.gd")
const Grimoire := preload("res://sim/grimoire.gd")
const Way := preload("res://sim/way.gd")
const Gestures := preload("res://core/games/gestures.gd")
const Powers := preload("res://sim/powers.gd")
const Tempo := preload("res://sim/tempo.gd")

const GESTURES: Array[String] = ["fireball", "magic_missile"] # of the book, core/games/gestures.gd
const SHUT := "Не подготовлено"
const ELSEWHERE := "На этом листе такого заклинания нет"
const UNSAID := "Руны не сложены"
const SHIFT := {"perfect": 2, "clean": 0, "poor": -2} # of the difficulty of a saving throw, where a spell has no dice


static func reads(m: Node, hero: Actor) -> bool:
	return m.combat == Combat.NEW and hero.is_hero() and hero.kind == Table.CLASS


## A command of the wizard begins. "" or why it does not; what it is worth stays in m.craft until close().
static func opens(m: Node, hero: Actor, kind: String, data: Dictionary) -> String:
	m.craft = {}
	if not reads(m, hero):
		return ""
	var id := Table.by_number(int(data.get("n", 0))) if kind == "skill" else str(data.get("id", "")) if kind == "spell" else ""
	if id == "" or not Table.has(id):
		return ""
	if not prepared(m, hero, id):
		return SHUT
	var grade := "clean"
	if data.get("game") is Dictionary:
		var game: Dictionary = data["game"]
		var laid := Table.leaves(hero.leaves, hero.studied)
		var leaf: Variant = game.get("leaf")
		if not leaf is int or leaf < 0 or leaf >= laid.size() or id not in laid[leaf]:
			return ELSEWHERE
		if Way.chosen(m, hero, "spell") and Table.prepared(id, hero.studied, hero.shut): # by the dice it is always clean, and so is a ritual read from the leaf
			if game.has("inputs"):
				return _gesture(m, hero, id, bool(data.get("alt", false)), data)
			grade = str(Table.SAID.get(game.get("said"), "")) if game.has("said") else Table.grade(id, game.get("runes"), wits(hero), Games.felt(m, hero))
			if grade == "":
				return UNSAID
	m.craft = {"grade": grade, "dice": has_dice(id)}
	return ""


static func closes(m: Node) -> void:
	m.craft = {}


## The circle a spell of the class has of itself.
static func circle(id: String) -> int:
	return int(Table.entry(id)["circle"])


## The spell was cast by its gesture: how well, and where the gesture sends it. The place and the foes are only written down here, the spell
## itself refuses them as it would refuse any other.
static func _gesture(m: Node, hero: Actor, id: String, highest: bool, data: Dictionary) -> String:
	var game: Dictionary = data["game"]
	var slot := Gestures.SLOT + id
	if id not in GESTURES:
		return UNSAID
	var by := {"circle": Powers.free_slot(hero, circle(id), highest)}
	var judged := Games.judge(m, hero, slot, game, 0, by)
	if judged["why"] != "":
		return judged["why"]
	var one: Dictionary = hero.dealt[slot]
	var rules := Games.Deck.engine(Gestures.ALL[id]["engine"])
	var aim: Dictionary = rules.aim(Games.Deck.challenge(one["card"], by, one["deal"], 1.0), game["inputs"]) # where to does not hang on the ease
	if not aim["points"].is_empty() and data.get("aim") is Vector3:
		data["aim"] = Vector3(aim["points"][0].x, data["aim"].y, aim["points"][0].y)
	m.craft = {"grade": judged["grade"], "dice": true, "slot": slot, "targets": aim["targets"]}
	return ""


## The command has gone through: the gesture is known, and the next one is dealt.
static func done(m: Node, hero: Actor) -> void:
	if m.craft.has("slot"):
		hero.grade = m.craft["grade"]
		Games.played(m, hero, m.craft["slot"])
		hero.grade = ""


## A gesture gone wrong, docs/2d/DIFFICULTY.md: by the spell's own circle the turn is spent and the slot is whole. True: it was so, and
## that is all of it.
static func fizzles(m: Node, hero: Actor, id: String, slot: int) -> bool:
	if m.craft.get("grade", "") != "fumble" or slot > circle(id):
		return false
	Tempo.spend_main(m, hero, C.FIREBOLT_INTERVAL)
	hero.hidden = 0
	m.emit("fizzle", {"actor": hero.id, "spell": id})
	return true


## By a higher slot it still comes off, but as by its own circle; the slot is gone.
static func power(m: Node, id: String, slot: int) -> int:
	return circle(id) if m.craft.get("grade", "") == "fumble" else slot


static func wits(hero: Actor) -> int:
	return Skills.modifier(int(hero.stats["abilities"]["int"]))


static func has_dice(id: String) -> bool:
	return not Table.Grimoire.ALL.has(id) and id in ["fireball", "magic_missile"] or Table.Grimoire.ALL.has(id) and (Table.Grimoire.ALL[id].has("dice") or id == "phantasmal_force")


static func prepared(m: Node, hero: Actor, id: String) -> bool:
	return Table.prepared(id, hero.studied, hero.shut) or Table.ritual(id) and Grimoire.calm(m)


## The dice of the spell that is being cast, by how well it went.
static func weighed(m: Node, total: int) -> int:
	return total if m.craft.is_empty() or total <= 0 else maxi(1, roundi(total * Hand.SHARES.get(m.craft["grade"], 100) / 100.0))


## And what a saving throw against it is harder by.
static func shift(m: Node) -> int:
	return 0 if m.craft.is_empty() or m.craft["dice"] else SHIFT.get(m.craft["grade"], 0)


# --- the choice -----------------------------------------------------------------

## What is prepared. shut: the class spells put away, null leaves them. After a short rest one of them may be changed for another.
static func study(m: Node, hero: Actor, list: Array, shut: Variant) -> String:
	if not reads(m, hero):
		return Grimoire.study(hero, list)
	var away: Array = shut if shut is Array else hero.shut
	var why := Table.refusal(list, away)
	if why != "":
		return why
	var recalls := hero.sealed and hero.recall
	if recalls:
		var before: Array = _held(hero.studied, hero.shut)
		var after: Array = _held(list, away)
		if before.filter(func(id: Variant) -> bool: return id not in after).size() > 1 or after.filter(func(id: Variant) -> bool: return id not in before).size() > 1 \
				or before.filter(func(id: Variant) -> bool: return id not in after).any(_simple) or after.filter(func(id: Variant) -> bool: return id not in before).any(_simple):
			return "На коротком отдыхе меняют одно заклинание"
		hero.sealed = false
	var was: Array = _held(hero.studied, hero.shut)
	why = Grimoire.study(hero, list, Table.room(away))
	if why == "":
		hero.shut.assign(away)
	if recalls:
		hero.sealed = true
		hero.recall = why != "" or was == _held(hero.studied, hero.shut)
	return why


static func _held(list: Array, shut: Array) -> Array:
	return list + Table.OWN.keys().filter(func(id: String) -> bool: return id not in shut)


static func _simple(id: Variant) -> bool:
	return Table.Grimoire.ALL.get(id, {}).get("circle", 1) == 0


## The leaves are laid anew, while nobody looks for the party. An empty list: as they came.
static func lay(m: Node, hero: Actor, laid: Variant) -> String:
	if not reads(m, hero):
		return "Такой книги у этого героя нет"
	var why := Table.unfit(laid)
	if why == "" and m.phase == "running" and not Grimoire.calm(m):
		why = "Листы перекладывают, когда вокруг спокойно"
	if why == "":
		hero.leaves = laid.duplicate(true)
	return why


## For this player's screen.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	return {"shut": hero.shut, "leaves": Table.leaves(hero.leaves, hero.studied), "laid": not hero.leaves.is_empty(), "recall": hero.recall, "hands": Way.chosen(m, hero, "spell"), "times": Table.times(wits(hero), Games.felt(m, hero))} \
		if reads(m, hero) else {}
