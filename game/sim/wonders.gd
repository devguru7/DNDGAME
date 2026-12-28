extends RefCounted
## Spells a master rules on. The server keeps the honest part: whose list it is, the slot
## or the ritual, the time, concentration, the save. What comes of it the master decides on
## the card of the hero's proposal, and a refusal costs nothing.

const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Book := preload("res://core/wonders.gd")
const Kin := preload("res://core/kin.gd")
const Stocks := preload("res://core/stocks.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Sorcerer := preload("res://sim/sorcerer.gd")

const MARK := "wonder:" # how concentration on such a spell is called


## Longer than an hour, and what the book does not measure, is for the scene: an hour of it.
static func _lasts(spell: Dictionary) -> int:
	var ticks := Clock.ticks_of(spell["lasts"])
	return mini(ticks, C.HOUR) if ticks > 0 else C.HOUR


## Every such spell the hero could name at this level.
static func known(kind: String) -> Array:
	var slots := Stocks.slots_of(kind)
	return Book.ALL.keys().filter(func(id: String) -> bool:
		var circle: int = Book.ALL[id]["circle"]
		return kind in Book.ALL[id]["who"] and (circle == 0 or range(circle, slots.size() + 1).any(func(n: int) -> bool: return slots[n - 1] > 0)))


static func calm(m: Node) -> bool:
	return not m.brains.values().any(func(brain: RefCounted) -> bool: return brain.target_id != 0)


## Without a fight a spell with that sign is said as a ritual and takes no slot.
static func ritual(m: Node, id: String) -> bool:
	return Book.ALL[id]["ritual"] and calm(m)


## Why it cannot be cast now, or "".
static func refusal(m: Node, actor: Actor, id: String) -> String:
	if not Book.ALL.has(id):
		return "Такого заклинания в книге мастера нет"
	if id not in known(actor.kind):
		return "%s этого не колдует" % C.HEROES[actor.kind]["name"]
	if not m.attended:
		return "Мастера нет за столом: решать исход некому"
	if actor.form != "":
		return "В облике зверя не колдуют"
	if not actor.can_act():
		return "Герой сейчас не может действовать"
	var spell: Dictionary = Book.ALL[id]
	if spell["slow"] and not calm(m):
		return "Нужно спокойное время (%s): рядом бой" % Clock.told(spell["time"])
	if int(spell["circle"]) > 0 and not ritual(m, id):
		if m.tick < actor.slot_lock_until:
			return "Ячейку только что тратили"
		if m.Powers.free_slot(actor, spell["circle"], false) == 0:
			return "Нет свободной ячейки: нужен %s круг" % ["I", "II", "III"][int(spell["circle"]) - 1]
	return ""


static func dc(m: Node, actor: Actor) -> int:
	return Sorcerer.dc(m, actor) if actor.kind == "sorcerer" else {"paladin": C.PALADIN_DC, "ranger": C.RANGER_DC}.get(actor.kind, C.SPELL_DC) + m.Book.shift(m)


## The master lets the spell happen: only now it is paid for.
static func cast(m: Node, actor: Actor, item: Dictionary) -> String:
	var id: String = item["spell"]
	var reason := refusal(m, actor, id)
	if reason != "":
		return "Сейчас не выйдет: " + reason
	var spell: Dictionary = Book.ALL[id]
	var free := int(spell["circle"]) == 0 or ritual(m, id)
	var circle: int = 0 if free else m.Powers.free_slot(actor, spell["circle"], false)
	if circle > 0:
		m.Powers._spend(m, actor, circle)
	actor.hidden = 0
	actor.channel_until = 0
	if spell["time"] == "бонусное":
		Tempo.delay_bonus(m, actor, C.BONUS_TICKS)
	else:
		Tempo.owe_main(m, actor, C.FIREBOLT_INTERVAL)
	if spell["keep"]:
		m.Powers._concentrate(m, actor, {"kind": MARK + id, "until": m.tick + _lasts(spell), "targets": []})
	item["paid"] = circle
	m.Rest.stirred(m, actor, "spell")
	m.emit("wonder", {"actor": actor.id, "spell": id, "circle": circle, "ritual": free and int(spell["circle"]) > 0})
	return ""


## The master takes the ruling back after the roll: the slot returns, the spell is over.
static func undo(m: Node, item: Dictionary) -> void:
	var actor: Actor = m.actors.get(item["seat"])
	if actor == null or not item.has("paid"):
		return
	var circle := int(item["paid"])
	if circle > 0:
		actor.slots[circle - 1] = mini(Stocks.slots_of(actor.kind)[circle - 1], actor.slots[circle - 1] + 1)
	if actor.conc.get("kind", "") == MARK + str(item["spell"]):
		m.Powers.end_concentration(m, actor, "choice")
