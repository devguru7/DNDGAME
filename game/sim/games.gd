extends RefCounted
## The small games on the server: it deals the cards beforehand, takes what the player has pressed and alone says how well it went. Where a
## hero does a thing by hand and there is a card for it (core/games/deck.gd), the command brings "game": {"slot", "deal", "ease",
## "inputs"}, and the grade goes in place of how clean the aim was: whether the blow meets at all the aim still decides. A command
## without a game goes as it did before there were any. The agreement is docs/2d/GAMES.md.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Deck := preload("res://core/games/deck.gd")
const Gestures := preload("res://core/games/gestures.gd")
const Ease := preload("res://core/games/ease.gd")
const Forms := preload("res://core/forms.gd")
const Hand := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Tempo := preload("res://sim/tempo.gd")
const Way := preload("res://sim/way.gd")

const SLACK := 12 # ticks the clock of the player may be ahead of ours
const WORD := 400.0 # ms the word of command stands before the game
const TOLD_FOR := 8 * C.TPS # an ease the screen was told is good for so long, whatever has changed since
const CHEAT := "Игра не с начала"
const STALE := "Эта карточка уже сыграна"
const DROPPED := "Отменено"


## What this hero may play now: slot -> {"card", "deal", "ease", "foes"}: how wide the zones are and, for every foe the blow may be at,
## [the ease, the tries, what makes it so]. It is told beforehand, so that a press waits for nobody.
static func offers(m: Node, actor: Actor) -> Dictionary:
	var out := {}
	for slot: String in _slots(m, actor):
		var one := _dealt(m, actor, slot)
		if not one.is_empty():
			var plain := width(m, actor, slot, one["card"], null)
			var foes := {}
			for foe: Actor in m.actors.values():
				if foe.is_foe() and foe.in_fight() and foe.hidden <= 0 and Ailments.sees(actor, foe) and (slot != "strike.melee" or m.Reach.near(actor.position, foe.position, foe.radius + Hand.FORESEEN)):
					foes[foe.id] = width(m, actor, slot, one["card"], foe)
			for row: Array in [plain] + foes.values():
				one["told"][_named(row[0], row[1])] = m.tick
			out[slot] = {"card": one["card"], "deal": one["deal"], "ease": plain[0], "foes": foes}
	return out


## The slots of what this hero does by hand now.
static func _slots(m: Node, actor: Actor) -> Array[String]:
	var out: Array[String] = []
	if not actor.is_hero() or not actor.can_act():
		return out
	if m.Book.reads(m, actor) and Way.chosen(m, actor, "spell"):
		for id: String in m.Book.GESTURES:
			out.append(Gestures.SLOT + id)
	if not Way.chosen(m, actor, "attack"):
		return out
	if not m.Strikes.at_hand(m, actor).is_empty():
		out.append("strike.melee")
	var shot: RefCounted = m.Strikes.from_afar(m, actor)
	if shot != null:
		out.append("strike.ranged" if Arms.wields(shot.arm) else "strike.spell")
	return out


## How wide the zones are for this hero and this blow: [the ease, the tries, the words why]. foe: null for nobody yet.
static func width(m: Node, actor: Actor, slot: String, card: String, foe: Actor) -> Array:
	if slot.begins_with(Gestures.SLOT): # a spell has no armor to beat: only its circle and the hand
		var circle: int = m.Book.circle(slot.trim_prefix(Gestures.SLOT))
		var known: bool = actor.met.has(card)
		return [Ease.whole(Ease.CIRCLES[circle][1], false, known, _hand(m, actor)), 1, PackedStringArray() if known else PackedStringArray(["в первый раз"])]
	var shot: RefCounted = null if slot == "strike.melee" else m.Strikes.from_afar(m, actor)
	var options: Dictionary = shot.options.merged({"dis": false}, true) if shot != null else m.Strikes.at_hand(m, actor)
	var arm: String = shot.arm if shot != null else options.get("arm", "")
	var bonus := float(actor.stats["attack"])
	var good := false
	var bad := false
	if foe != null:
		var blow: RefCounted = m.Blows.foreseen(m, actor, foe, options, shot != null)
		bonus = m.Hand.worth(m, actor, m.Blows.bonus_of(m, blow))
		good = blow.advantage
		bad = blow.disadvantage or shot != null and actor.position.distance_to(foe.position) > shot.near
	var weight: String = Forms.ALL[actor.form]["weight"] if actor.form != "" else Arms.ALL.get(arm, {}).get("weight", "")
	var strong: bool = maxi(int(actor.stats["abilities"]["str"]), int(actor.stats["abilities"]["dex"])) >= Ease.STRONG
	var why := PackedStringArray()
	if good != bad:
		why.append("преимущество" if good else "помеха")
	if weight == "heavy":
		why.append("тяжёлое")
	var more := _hand(m, actor)
	if m.shaky and actor.jolted_until > m.tick:
		why.append("рука дрогнула")
	if actor.slips >= Ease.SLIPS:
		why.append("собрался")
	if not actor.met.has(card):
		why.append("в первый раз")
	return [Ease.whole(Ease.of_blow(bonus, weight, strong), bad and not good, actor.met.has(card), more), 2 if good and not bad else 1, why]


## What the hand itself makes of it: the choice of the player, a shake a moment ago, and a run of failures.
static func _hand(m: Node, actor: Actor) -> float:
	return felt(m, actor) * (Ease.SHAKEN if m.shaky and actor.jolted_until > m.tick else 1.0) * (Ease.GATHERED if actor.slips >= Ease.SLIPS else 1.0)


## How strict the games are for this hero: the word of the master goes first.
static func felt(m: Node, actor: Actor) -> float:
	return Ease.FEELS[actor.feel if m.feel == Ease.EACH else m.feel]


static func _named(ease_now: float, tries: int) -> String:
	return "%.2f %d" % [ease_now, tries]


static func _dealt(m: Node, actor: Actor, slot: String) -> Dictionary:
	if actor.dealt.has(slot) and not Deck.card(actor.dealt[slot]["card"]).is_empty() and Deck.on:
		return actor.dealt[slot]
	var luck := RandomNumberGenerator.new() # its own: the dice of the match know nothing of the cards
	actor.deals += 1
	luck.seed = hash([actor.id, slot, actor.deals, m.epoch])
	var from := slot
	if slot == "strike.spell" and m.Strikes.from_afar(m, actor) != null: # a cantrip with a gesture of its own has no other game
		var own: String = Gestures.SLOT + m.Strikes.from_afar(m, actor).arm
		from = own if not Deck.of(own).is_empty() else slot
	var card := Deck.draw(actor.bags, from, luck, actor.favourites.get(slot, ""))
	if card == "":
		return {}
	actor.dealt[slot] = {"card": card, "deal": luck.randi_range(1, 1 << 30), "since": m.tick, "told": {}}
	return actor.dealt[slot]


## A command begins. "" or why it does not; the grade stays with the hero until the next one. Nothing is spent here.
static func takes(m: Node, actor: Actor, data: Dictionary) -> String:
	actor.grade = ""
	if not data.get("game") is Dictionary or not Way.by_hand(m, actor):
		return ""
	var judged := judge(m, actor, data["game"].get("slot"), data["game"], int(data.get("target", 0)))
	if judged["why"] != "":
		return judged["why"]
	actor.grade = judged["grade"]
	var one: Dictionary = actor.dealt[data["game"]["slot"]]
	var last: float = judged["last"]
	# The blow is that of the click, before the game: a foe that was open then is open to it.
	var clock: float = m.looking.get("clock", m.tick) - minf((last + WORD) * C.TPS / 1000.0, m.tick - one["since"])
	m.looking = {"hero": actor.id, "at": m.looking.get("at", m.tick), "clock": clock}
	data["graded"] = actor.grade
	data.erase("game")
	return ""


## What was played against what was dealt: {"why" it does not count, "grade", "last": ms it has taken}. hero: what the engine asks of him.
static func judge(m: Node, actor: Actor, slot: Variant, game: Dictionary, target := 0, hero := {}) -> Dictionary:
	if not slot is String or not actor.dealt.has(slot) or not game.get("deal") is int or game["deal"] != actor.dealt[slot]["deal"]:
		return {"why": STALE}
	var plays: Array = [game.get("inputs"), game.get("second")].map(func(inputs: Variant) -> Array: return inputs if inputs is Array else [])
	var got := grade(m, actor, slot, plays, game.get("ease"), target, hero)
	var last := lasted(plays[0]) + lasted(plays[1])
	var why := DROPPED if got == "" else CHEAT if last > (m.tick - actor.dealt[slot]["since"] + SLACK) * 1000.0 / C.TPS else ""
	return {"why": why, "grade": got, "last": last}


## The ms of the last record.
static func lasted(inputs: Array) -> float:
	return inputs.reduce(func(most: float, record: Variant) -> float: return maxf(most, record[2]) if record is Array and record.size() == 3 and (record[2] is int or record[2] is float) else most, 0.0)


## How well it went, the better of the tries there are. told: the ease the screen has played with, good only when it was really told a
## moment ago.
static func grade(m: Node, actor: Actor, slot: String, plays: Array, told: Variant, target := 0, hero := {}) -> String:
	var one: Dictionary = actor.dealt[slot]
	var tries := 2 if not plays[1].is_empty() else 1
	var easy := 0.0
	if told is float and is_finite(told) and int(one["told"].get(_named(told, tries), one["told"].get(_named(told, 2), -TOLD_FOR))) >= m.tick - TOLD_FOR:
		easy = told
	else:
		var foe: Actor = m.actors.get(target)
		var now := width(m, actor, slot, one["card"], foe if foe != null and foe.is_foe() else null)
		easy = now[0]
		tries = mini(tries, now[1])
	var best := ""
	for i in tries:
		var game := Deck.challenge(one["card"], hero, one["deal"] + i, easy)
		best = Ease.better(best, Deck.engine(game["engine"]).grade(game, plays[i]))
	return best


## The command has gone through: this card is played, and the next one is dealt. A game gone wrong has its price, a small one.
static func played(m: Node, actor: Actor, slot: String) -> void:
	if actor.grade == "fumble":
		actor.slips += 1
		_slips(m, actor, slot)
	elif actor.grade in ["perfect", "clean"]:
		actor.slips = 0
	if actor.dealt.has(slot):
		actor.met[actor.dealt[slot]["card"]] = true
		actor.dealt.erase(slot)
		_dealt(m, actor, slot)


## What the weapon does then besides striking weakly, "slip" of core/arms.gd; the arrow is laid by sim/quiver.gd.
static func _slips(m: Node, actor: Actor, slot: String) -> void:
	var arm: String = m.Strikes.at_hand(m, actor).get("arm", "") if slot == "strike.melee" else ""
	if slot == "strike.ranged":
		arm = Arms.left(actor.kind, actor.weapon)
	if not Arms.ALL.get(arm, {}).has("slip") or actor.form != "":
		return
	var slip: Array = Arms.ALL[arm]["slip"]
	match slip[0]:
		"block":
			actor.block_ready_at = maxi(actor.block_ready_at, m.tick + int(slip[1]))
		"roll":
			actor.dodge_ready_at = maxi(actor.dodge_ready_at, m.tick + int(slip[1]))
		"attack":
			Tempo.put_off_main(m, actor, int(slip[1]))
	m.emit("slip", {"actor": actor.id, "arm": arm})


## The player's favourite card of a slot; "" is whatever comes.
static func choose(actor: Actor, slot: String, card: String) -> String:
	if card != "" and slot not in Deck.card(card).get("slots", []):
		return "Такой карточки здесь нет"
	actor.favourites[slot] = card
	actor.dealt.erase(slot)
	return ""
