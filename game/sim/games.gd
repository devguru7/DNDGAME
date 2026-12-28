extends RefCounted
## The small games on the server: it deals the cards beforehand, takes what the player has pressed and alone says how well it went. Where a
## hero does a thing by hand and there is a card for it (core/games/deck.gd), the command brings "game": {"slot", "deal", "ease",
## "inputs"}, and the grade goes in place of how clean the aim was: whether the blow meets at all the aim still decides. A command
## without a game goes as it did before there were any. The agreement is docs/2d/GAMES.md.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")
const Deck := preload("res://core/games/deck.gd")
const Actor := preload("res://sim/actor.gd")
const Way := preload("res://sim/way.gd")

const FIRST_TIME := 1.5 # the ease of a card this hero has never played
const SLACK := 12 # ticks the clock of the player may be ahead of ours
const WORD := 400.0 # ms the word of command stands before the game
const TOLD_FOR := 8 * C.TPS # an ease the screen was told is good for so long, whatever has changed since
const CHEAT := "Игра не с начала"
const STALE := "Эта карточка уже сыграна"
const DROPPED := "Отменено"


## What this hero may play now: slot -> {"card", "deal", "ease"}. It is told beforehand, so that a press waits for nobody.
static func offers(m: Node, actor: Actor) -> Dictionary:
	var out := {}
	for slot: String in _slots(m, actor):
		var one := _dealt(m, actor, slot)
		if not one.is_empty():
			var now := width(m, actor, one["card"])
			one["told"][now] = m.tick
			out[slot] = {"card": one["card"], "deal": one["deal"], "ease": now}
	return out


## The slots of what this hero does by hand now.
static func _slots(m: Node, actor: Actor) -> Array[String]:
	var out: Array[String] = []
	if not actor.is_hero() or not actor.can_act() or not Way.chosen(m, actor, "attack"):
		return out
	if not m.Strikes.at_hand(m, actor).is_empty():
		out.append("strike.melee")
	var shot: RefCounted = m.Strikes.from_afar(m, actor)
	if shot != null:
		out.append("strike.ranged" if Arms.wields(shot.arm) else "strike.spell")
	return out


## How wide the zones are for this hero.
static func width(_m: Node, actor: Actor, card: String) -> float:
	return snappedf(1.0 if actor.met.has(card) else FIRST_TIME, 0.01)


static func _dealt(m: Node, actor: Actor, slot: String) -> Dictionary:
	if actor.dealt.has(slot) and not Deck.card(actor.dealt[slot]["card"]).is_empty() and Deck.on:
		return actor.dealt[slot]
	var luck := RandomNumberGenerator.new() # its own: the dice of the match know nothing of the cards
	actor.deals += 1
	luck.seed = hash([actor.id, slot, actor.deals, m.epoch])
	var card := Deck.draw(actor.bags, slot, luck, actor.favourites.get(slot, ""))
	if card == "":
		return {}
	actor.dealt[slot] = {"card": card, "deal": luck.randi_range(1, 1 << 30), "since": m.tick, "told": {}}
	return actor.dealt[slot]


## A command begins. "" or why it does not; the grade stays with the hero until the next one. Nothing is spent here.
static func takes(m: Node, actor: Actor, data: Dictionary) -> String:
	actor.grade = ""
	if not data.get("game") is Dictionary or not Way.by_hand(m, actor):
		return ""
	var game: Dictionary = data["game"]
	var slot: Variant = game.get("slot")
	if not slot is String or not actor.dealt.has(slot) or not game.get("deal") is int or game["deal"] != actor.dealt[slot]["deal"]:
		return STALE
	var one: Dictionary = actor.dealt[slot]
	var inputs: Array = game["inputs"] if game.get("inputs") is Array else []
	actor.grade = grade(m, actor, one, inputs, game.get("ease"))
	if actor.grade == "":
		return DROPPED
	for record: Variant in inputs:
		if record is Array and record.size() == 3 and (record[2] is int or record[2] is float) and record[2] > (m.tick - one["since"] + SLACK) * 1000.0 / C.TPS:
			actor.grade = ""
			return CHEAT
	# The blow is that of the click, before the game: a foe that was open then is open to it.
	var last := lasted(inputs)
	var clock: float = m.looking.get("clock", m.tick) - minf((last + WORD) * C.TPS / 1000.0, m.tick - one["since"])
	m.looking = {"hero": actor.id, "at": m.looking.get("at", m.tick), "clock": clock}
	data["graded"] = actor.grade
	data.erase("game")
	return ""


## The ms of the last record.
static func lasted(inputs: Array) -> float:
	return inputs.reduce(func(most: float, record: Variant) -> float: return maxf(most, record[2]) if record is Array and record.size() == 3 and (record[2] is int or record[2] is float) else most, 0.0)


## How well it went. told: the ease the screen has played with, good only when it was really told a moment ago.
static func grade(m: Node, actor: Actor, one: Dictionary, inputs: Array, told: Variant) -> String:
	var easy := width(m, actor, one["card"])
	if told is float:
		for was: float in one["told"]:
			if is_equal_approx(was, told) and one["told"][was] >= m.tick - TOLD_FOR:
				easy = was
	var game := Deck.challenge(one["card"], {}, one["deal"], easy)
	return Deck.engine(game["engine"]).grade(game, inputs)


## The command has gone through: this card is played, and the next one is dealt.
static func played(m: Node, actor: Actor, slot: String) -> void:
	if actor.dealt.has(slot):
		actor.met[actor.dealt[slot]["card"]] = true
		actor.dealt.erase(slot)
		_dealt(m, actor, slot)


## The player's favourite card of a slot; "" is whatever comes.
static func choose(actor: Actor, slot: String, card: String) -> String:
	if card != "" and slot not in Deck.card(card).get("slots", []):
		return "Такой карточки здесь нет"
	actor.favourites[slot] = card
	actor.dealt.erase(slot)
	return ""
