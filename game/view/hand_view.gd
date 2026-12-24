extends RefCounted
## The words of the new way of fighting: what the blow under the crosshair would be, and what it
## was. The reckoning is core/hand.gd, the same the server asks.

const Hand := preload("res://core/hand.gd")


## Which clip of view/motion.gd shows a stroke of a weapon, and whose is a different one: a kind or
## the blade the server has named. The straight one is in the other hand, where a clip is reflected.
const CLIPS := {"left": "backslash", "right": "slash", "over": "judge", "thrust": "thrust"}
const OWN := {"barbarian": {"right": "mow", "over": "chop"}, "curved": {"right": "reap"}, "straight": {"left": "slash", "right": "backslash"}}


static func clip(stroke: String, kind: String, blade := "") -> String:
	return OWN.get(blade if blade != "" else kind, {}).get(stroke, CLIPS[stroke])


## Under the name of the foe. clean: how the hand alone lands it, "" past the body; what the bonus
## forgives beyond that is for the server to say.
static func promise(clean: String, foe: Dictionary, tick: float) -> String:
	var open: bool = foe.get("open", 0) > tick
	match clean:
		"perfect":
			return "удар: идеально %s%s" % [Hand.times(Hand.SHARES["perfect"]), " · враг открыт: крит" if open else ""]
		"clean":
			return "удар: чисто" + (" · враг открыт: в середину будет крит" if open else "")
	return "мимо тела: удар выйдет вскользь или в воздух"


## For the journal, in place of the d20.
static func told(data: Dictionary) -> String:
	if not data["hit"]:
		return "мимо: на %d° в стороне" % data["off"]
	var text: String = Hand.WORDS[data["clean"]]
	if data["share"] != 100:
		text += " " + Hand.times(data["share"])
	if data["crit"]:
		text += " · крит"
	return text + " · броня КД %d %s" % [data["ac"], "не мешает" if data["hide"] == 100 else Hand.times(data["hide"])]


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
	return ["-%d" % data["damage"], Color(1.0, 0.35, 0.3), 72]
