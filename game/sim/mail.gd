extends RefCounted
## The new way of fighting: heavy armour is heard. Its step carries further (`noise` in sim/senses.gd), and it hinders every check
## of Stealth (`check` in sim/powers.gd); the screen is told the same word beforehand. Whose armour it is stands in C.HEROES
## ("mail"), what muffles it in core/items.gd ("muffles"). In the old way nobody asks: it steals along like a shirt.

const Combat := preload("res://core/combat.gd")
const Items := preload("res://core/items.gd")
const Actor := preload("res://sim/actor.gd")
const Ranger := preload("res://sim/ranger.gd")


## The armour that gives this one away, "" when there is none or nothing is heard of it: a beast wears nothing, soft boots and
## the ranger's soft step muffle it. A cloak only helps to hide.
static func rattles(m: Node, who: Actor) -> String:
	var word: String = who.stats.get("mail", "")
	if word == "" or m.combat != Combat.NEW or who.form != "":
		return ""
	if who.stats.get("gear", {}).get("worn", []).any(func(kind: String) -> bool: return Items.ALL[kind].get("muffles", false)):
		return ""
	return "" if Ranger.hush(m, who) > 0 else word
