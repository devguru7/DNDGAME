extends RefCounted
## A check or a saving throw a player goes through by hand (sim/way.gd, "check"): the server asks him, a small game opens at once on his
## screen, and what hangs on the check waits for him alone; the world goes on. Whoever does not answer in time throws the die. Hidden checks, bots
## and foes always throw. The agreement is docs/2d/GAMES.md, how wide the zones are is core/games/ease.gd.
##
## Where the d20 of a hero is thrown stands one line before it: `if m.Trials.asks(...): return`. When the player has answered, the same
## function is called again with the answer lying in `m.verdict`, and Powers.check or Powers.save finds it there instead of the die.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Deck := preload("res://core/games/deck.gd")
const Ease := preload("res://core/games/ease.gd")
const Actor := preload("res://sim/actor.gd")
const Games := preload("res://sim/games.gd")
const Lag := preload("res://sim/lag.gd")
const Way := preload("res://sim/way.gd")

const WAITS := {"check": 6 * C.TPS, "save": 5 * C.TPS / 2, "death": 5 * C.TPS / 2, "conc": 4 * C.TPS} # ticks, by the first word of the slot
const ROW := "conc" # the shakes of a concentration are answered one after another, however many come at once
const PUSH := 4 * C.TPS # a fighter may press on with a check that has failed: one more game, for a use of the Second Wind
const PUSHED := 1000 # so far from the deals of the first tries is that of this one
const WON := ["perfect", "clean"]


## Whether the player is asked, and the caller has to stop here: `again` goes on from the same place. odds: "bonus", "better", "worse", as of
## Powers.tilt and Powers.leans. title: for the panel. A game that is called off throws the die: there is one try, not as many as one likes.
static func asks(m: Node, hero: Actor, slot: String, dc: int, odds: Dictionary, title: String, again: Callable) -> bool:
	if word(m, hero, slot) != null or not _there(m, hero):
		return false
	if slot != ROW and of(m, hero, slot) != null: # it is asked already
		return true
	var busy: bool = m.trials.any(func(one: Dictionary) -> bool: return one["hero"] == hero.id)
	if busy and slot != ROW:
		return false # one at a time, the other is thrown
	var luck := RandomNumberGenerator.new()
	hero.deals += 1
	luck.seed = hash([hero.id, slot, hero.deals, m.epoch])
	var card := Deck.draw(hero.bags, slot, luck, hero.favourites.get(slot, ""))
	if card == "":
		return false
	var chance := Ease.chance(odds["bonus"] + (0.0 if slot.begins_with("check") else m.Hand.worth(m, hero, 0)), dc) # a blessing adds to what is thrown to be saved
	var tries := 2 if odds["better"] and not odds["worse"] else 1
	var fair: bool = odds["better"] == odds["worse"]
	m.trials.append({"id": m.next_ask, "hero": hero.id, "slot": slot, "card": card, "deal": luck.randi_range(1, 1 << 30),
		"ease": Ease.whole(Ease.of_chance(chance), odds["worse"] and not fair, hero.met.has(card), Games.felt(m, hero)), "tries": tries,
		"since": m.tick, "long": int(WAITS[slot.get_slice(".", 0)]) * tries, "until": m.tick + int(WAITS[slot.get_slice(".", 0)]) * tries + Lag.hold(m, hero), "title": title, "dc": dc, "chance": roundi(chance * 100.0), "again": again})
	m.next_ask += 1
	return true


## Whether there is a player, and he does it with his own hands.
static func _there(m: Node, hero: Actor) -> bool:
	return hero.is_hero() and Way.chosen(m, hero, "check") and hero.seat not in m.away and hero.seat not in m.writing


## What this hero is asked now for this slot, null for nothing.
static func of(m: Node, hero: Actor, slot: String) -> Variant:
	for one: Dictionary in m.trials:
		if one["hero"] == hero.id and one["slot"] == slot:
			return one
	return null


## How it went, for whoever would throw the die: a grade, "" for the die after all, null when nobody was asked.
static func word(m: Node, hero: Actor, slot: String) -> Variant:
	return m.verdict["grade"] if m.verdict.get("hero", 0) == hero.id and m.verdict["slot"] == slot else null


## The player has played, or has called it off. data: "id", "game": {"inputs", "second"}, the second try of an advantage. Nothing in it but
## the presses is believed.
static func answer(m: Node, hero: Actor, data: Dictionary) -> String:
	for one: Dictionary in m.trials:
		if one["hero"] != hero.id:
			continue
		if one["id"] != data.get("id"):
			break # only the first of his is on the screen
		var game: Dictionary = data["game"] if data.get("game") is Dictionary else {}
		var best := ""
		var last := 0.0
		var plays: Array = [game.get("inputs"), game.get("second")].slice(0, one["tries"])
		for i in plays.size():
			var inputs: Array = plays[i] if plays[i] is Array else []
			var rules := Deck.challenge(one["card"], {}, one["deal"] + i, one["ease"])
			best = Ease.better(best, Deck.engine(rules["engine"]).grade(rules, inputs))
			last += Games.lasted(inputs)
		if last > (m.tick - one["since"] + Games.SLACK) * 1000.0 / C.TPS:
			return Games.CHEAT
		if best != "":
			hero.met[one["card"]] = true
		if one.has("push"): # Tactical Mind: the breath goes only where it has helped
			var turned := best in WON
			if turned:
				hero.winds -= 1
			else:
				best = one["push"]
			m.emit("presses_on", {"actor": hero.id, "success": turned})
		elif best != "" and best not in WON and one["slot"].begins_with("check") and m.Powers.has_tactics(hero):
			one.merge({"id": m.next_ask, "push": best, "deal": one["deal"] + PUSHED, "tries": 1, "since": m.tick, "until": m.tick + PUSH + Lag.hold(m, hero)}, true)
			m.next_ask += 1
			return ""
		_goes_on(m, hero, one, best)
		return ""
	return "Проверка уже прошла"


## Every tick: whoever has let the time go by throws the die, and whoever cannot do it any more does nothing.
static func step(m: Node) -> void:
	var first := {} # whose turn it is, of each hero
	for one: Dictionary in m.trials.duplicate():
		if not m.trials.has(one): # gone with the one before
			continue
		if first.has(one["hero"]): # it waits for the one before
			one["since"] = m.tick
			one["until"] = m.tick + one["long"]
			continue
		first[one["hero"]] = true
		var hero: Actor = m.actors.get(one["hero"])
		if hero == null or hero.dead or one["slot"].begins_with("check") and not hero.can_act() or one["slot"] == "death" and not hero.dying:
			m.trials.erase(one)
		elif m.tick >= one["until"] or not _there(m, hero):
			_goes_on(m, hero, one, one.get("push", ""))


## What these were about is over: there is nothing to answer.
static func forget(m: Node, hero: Actor, slot: String) -> void:
	m.trials.assign(m.trials.filter(func(one: Dictionary) -> bool: return one["hero"] != hero.id or one["slot"] != slot))


static func _goes_on(m: Node, hero: Actor, one: Dictionary, grade: String) -> void:
	m.trials.erase(one)
	m.verdict = {"hero": hero.id, "slot": one["slot"], "grade": grade}
	(one["again"] as Callable).call()
	m.verdict = {}


## For this player's screen, {} for nothing.
static func foretells(m: Node, hero: Actor) -> Dictionary:
	for one: Dictionary in m.trials:
		if one["hero"] == hero.id:
			var out := one.duplicate()
			out.erase("again")
			return out
	return {}
