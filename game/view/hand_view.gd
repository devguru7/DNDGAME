extends RefCounted
## The words of the new way of fighting: what the blow under the crosshair would be, and what it
## was. The reckoning is core/hand.gd, the same the server asks.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Conditions := preload("res://core/conditions.gd")
const Hand := preload("res://core/hand.gd")
const Kin := preload("res://core/kin.gd")


## Which clip of view/motion.gd shows a stroke of a weapon, and whose is a different one: a kind or
## the blade the server has named. The straight one is in the other hand, where a clip is reflected.
const CLIPS := {"left": "backslash", "right": "slash", "over": "judge", "thrust": "thrust"}
const OWN := {"barbarian": {"right": "mow", "over": "chop"}, "curved": {"right": "reap"}, "straight": {"left": "slash", "right": "backslash"}}


static func clip(stroke: String, kind: String, blade := "") -> String:
	return OWN.get(blade if blade != "" else kind, {}).get(stroke, CLIPS[stroke])


## Whether a perfect blow at this body is critical now. foe: as in the snapshot.
static func opened(foe: Dictionary, tick: float) -> bool:
	return foe.get("open", 0) > tick and not foe["dead"] and not foe["captured"]


## Under the name of the foe: what the left button would do right now. aim: as Aiming.look() gives it. card: the name of the small game
## that will say how well it went, "" when the aim alone does.
static func promise(aim: Dictionary, foe: Dictionary, tick: float, card := "") -> String:
	if not aim.has("clean"):
		return "не видно: удар вслепую"
	var clean: String = aim["clean"]
	var text := landing(clean) if clean == "" or card == "" else "удар попадёт · дальше %s" % card
	if clean != "" and Conditions.under(foe, "felled"):
		text += " · беспомощен: крит"
	elif opened(foe, tick):
		text += " · враг открыт: " + ("идеально будет критом" if card != "" else "крит" if clean == "perfect" else "в середину будет крит")
	return text + "\n" + armor(foe["ac"]) + TILTS[int(aim["tilt"])]


## The same of a rope or a brace; "" for whoever does not strike it with the hand. ac: its armor.
static func promise_thing(aim: Dictionary, ac: int) -> String:
	if not aim.has("thing"):
		return ""
	return landing(aim["clean"]) + "\n" + armor(ac) + TILTS[int(aim["tilt"])] if aim.has("clean") else "не достать: подойдите ближе"


## A blow by the dice: told: [the least face that hits, advantage or disadvantage, cover], see sim/throw.gd.
static func by_dice(told: Array) -> String:
	return "бросок d20: нужно %d и выше · %d%%%s" % [told[0], roundi(chance(told[0], told[1]) * 100.0), {1: " · преимущество", 0: "", -1: " · помеха"}[int(told[1])]]


## Of throwing this face or more. The one never hits and the twenty always does, so the face is between 2 and 20.
static func chance(face: int, tilt: int) -> float:
	var one := (21 - face) / 20.0
	return one if tilt == 0 else 1.0 - (1.0 - one) * (1.0 - one) if tilt > 0 else one * one


static func landing(clean: String) -> String:
	return "мимо: удар уйдёт в воздух" if clean == "" else "удар: " + share(clean)


## What the left button, or the key held down, would send flying right now. foe: whom it meets or misses closely as in the
## snapshot, {} for a rope, a brace or nobody; ac: the armor of that. shot: see Aiming.
static func promise_shot(shot: Dictionary, foe: Dictionary, ac: int, tick: float, card := "") -> String:
	if shot["far"]:
		return "слишком далеко: не долетит"
	var more := PackedStringArray()
	if shot["shakes"]:
		more.append("враг рядом: рука дрожит")
	if shot["low"] >= 0.05:
		more.append("упадёт на %s м: берите выше" % metres(shot["low"]))
	var hands := "" if more.is_empty() else "\n" + " · ".join(more)
	if shot["wind"] and shot["clean"] == "":
		return "Стена ветров снесёт стрелу" + hands
	if shot["by"] == null:
		return "мимо" + hands
	if not shot.has("zone"):
		return "не видно: выстрел вслепую" + hands
	var clean: String = shot["clean"]
	var text := "мимо: на %d см в стороне" % roundi(shot["gap"] * 100.0) if clean == "" else "выстрел: " + share(clean) if card == "" else "попадёт · дальше %s" % card
	if shot["sought"]:
		text += " · довернёт сам"
	if not foe.is_empty() and opened(foe, tick):
		text += " · враг открыт: " + ("идеально будет критом" if card != "" else "крит" if clean == "perfect" else "в середину будет крит")
	return text + "\n" + armor(ac) + (" · далеко: только по самому телу" if shot["long"] and shot["tilt"] < 0 else TILTS[int(shot["tilt"])]) + hands


static func metres(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


const TILTS := {1: " · преимущество: зона шире", 0: "", -1: " · помеха: только по самому телу"}


static func share(clean: String) -> String:
	return Hand.WORDS[clean] + ("" if Hand.share(clean) == 100 else " " + Hand.times(Hand.share(clean)))


## Before the blow only the word: the number is told after it, in the journal.
static func armor(ac: int) -> String:
	return "броня %s: %s" % [Hand.hide_word(ac), "не мешает" if Hand.hide(ac) == 100 else "урон " + Hand.times(Hand.hide(ac))]


## For the journal, in place of the d20.
static func told(data: Dictionary) -> String:
	if not data["hit"]:
		return "мимо: на %d см в стороне" % data["gap"] if data.has("gap") else "мимо: на %d° в стороне" % data["off"]
	var text := share(data["clean"])
	if data["crit"]:
		text += " · крит"
	return text + " · броня КД %d %s" % [data["ac"], "не мешает" if data["hide"] == 100 else Hand.times(data["hide"])]


## The same of a blow nobody has pointed: what part of the damage has come through and why.
static func weighed(data: Dictionary) -> String:
	if not data["hit"]:
		return "мимо"
	var text := "%sсила удара %d%% · КД %d" % ["крит · " if data["crit"] else "", data["chance"], data["ac"]]
	return text if data["adv"] == data["dis"] else text + (" · преимущество" if data["adv"] else " · помеха")


## What has become of a block. data: the event "blocked".
static func blocked(data: Dictionary) -> String:
	if data["kept"]:
		return "встречный блок, враг открыт" if data.get("counter", false) else "удар отбит"
	return "Блок не помог: " + (Hand.BLOCK_NOT[data["why"]] if data["why"] != "" else "рано на %s с" % ("%.2f" % maxf(data["early"], 0.01)).replace(".", ","))


## The settings R goes through, rows as in C.REACTIONS, and which of them is on.
static func ways(kind: String, new_way: bool) -> Array:
	return Hand.ways(kind) if new_way else C.REACTIONS[kind]


static func chosen(state: Dictionary, new_way: bool) -> String:
	return Hand.ASK if new_way and state.get("asks", false) else str(state["react"])


## What to do about a wave, the light and the cargo: kind, percent: as in Roll.foretells; riding: in a saddle.
static func leave(kind: String, percent: int, riding: bool) -> String:
	return Hand.LEAVE[kind] % percent + (Hand.THROWN if kind == "wave" and riding and percent > Hand.SADDLE * 100.0 else "")


## And what they have done, a line for each: who has not got out of it in time and what has come through.
## The dice of a saving throw as the log tells them, or that there were none: the fire of one's own side, see sim/zone.gd.
static func thrown(row: Dictionary) -> String:
	return "" if row.get("whole", false) else "%d + %d · " % [row["face"], int(row["bonus"]) + int(row.get("bless", 0))]


## What the question before one's own fire adds in the new way.
static func whole(snap: Dictionary) -> String:
	return "" if snap.get("combat", "") != Combat.NEW else " (целиком, спасброска нет)"


static func stayed(what: String, data: Dictionary, who: Callable) -> Array[String]:
	var out: Array[String] = ["%s: урон %d · %s" % [what, data["total"], "не ушли:" if not data["victims"].is_empty() else "никого не задело"]]
	for victim: Dictionary in data["victims"]:
		out.append("  %s: дошло %d%% · -%d" % [who.call(victim["actor"]), victim["part"], victim["damage"]])
	return out


## A question to the player, see Answers.foretells: [what R would do, whom it is about and what it gives].
## me: the hero as in the snapshot, who: the name of a number, blow: promise() of the one at whoever leaves; the
## moment is too short for more than its first line.
static func asked(ask: Dictionary, me: Dictionary, who: Callable, blow := "") -> Array[String]:
	var what: String = ask["what"]
	var title: String = Hand.ASKED.get(what, Hand.ASKED_AFTER.get(what, ""))
	if what == "kin_answer":
		title = Kin.GIFTS[KIN_ANSWERS[me["line"]]]["name"]
	if ask["for"] != me["id"]:
		title += ": " + str(who.call(ask["for"]))
	var gives := str(Hand.ANSWER_GIVES.get(what, ""))
	if ask.has("now"):
		gives = _instead(ask) + ("" if gives == "" else " · " + gives)
	var words := PackedStringArray()
	if ask["source"] != 0:
		words.append(("уходит: " if what == "leaving" else "вас ранил: " if ask["after"] else "бьёт ") + str(who.call(ask["source"])))
	if blow != "":
		words.append(blow.get_slice("\n", 0))
	if gives != "":
		words.append(gives)
	return [title, " · ".join(words)]


## What would come through with the answer and without it.
static func _instead(ask: Dictionary) -> String:
	if not Hand.PLACES.has(ask.get("kind", "")):
		return ("попадёт с шансом %d%% вместо %d%%" if ask.get("dice", false) else "сила удара %d%% вместо %d%%") % [ask["then"], ask["now"]]
	return "%s: %s вместо %d%%" % [Hand.PLACES[ask["kind"]], "урона не будет" if ask["then"] == 0 else "половина урона" if ask["then"] == 50 else "%d%% урона" % ask["then"], ask["now"]]


const KIN_ANSWERS := {"storm": "thunder", "infernal": "retort"}


## What a setting of R is called; the careful ones mean another thing in the new way. way: a row of C.REACTIONS.
static func answer(way: Array, new_way: bool) -> String:
	if way[2].is_empty():
		return way[1]
	return Hand.ANSWERS.get(way[2][0], way[1]) if new_way and way[0] in C.REACTIONS_CAREFUL else way[1]


## Over the target, see _verdict in game_view.gd.
static func verdict(data: Dictionary) -> Array:
	if not data["hit"]:
		return ["мимо", Color(0.75, 0.8, 0.85), 64]
	if data["crit"]:
		return ["КРИТ -%d" % data["damage"], Color(1.0, 0.8, 0.2), 104]
	match data["clean"]:
		"perfect":
			return ["идеально -%d" % data["damage"], Color(1.0, 0.62, 0.2), 84]
		"poor":
			return ["вскользь -%d" % data["damage"], Color(0.9, 0.6, 0.55), 60]
		"fumble":
			return ["срыв -%d" % data["damage"], Color(0.7, 0.55, 0.55), 56]
	return ["-%d" % data["damage"], Color(1.0, 0.35, 0.3), 72]
