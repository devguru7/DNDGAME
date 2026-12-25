extends RefCounted
## What makes a boss, the word in C.MONSTERS, no guard in the new way of fighting (core/combat.gd): it falls only to a run-up
## (core/footing.gd), three times in a fight its will turns a failed save, and it is not stunned for long nor again at once.
## The server (sim/will.gd) and the screen reckon with this; the numbers are core/hand.gd.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")


static func is_one(way: String, kind: String) -> bool:
	return way == Combat.NEW and C.MONSTERS.get(kind, {}).get("boss", false)


## How many times more its will may turn a save. used: `will_used` of the body.
static func will(way: String, kind: String, used: int) -> int:
	return maxi(HandRules.BOSS_WILL - used, 0) if is_one(way, kind) else 0


## The same for the screen, "" for whoever is no boss.
static func will_words(way: String, kind: String, used: int) -> String:
	return "воля %d из %d" % [will(way, kind, used), HandRules.BOSS_WILL] if is_one(way, kind) else ""


## Why this one cannot be stunned now, or "". again: the tick from which it can.
static func undazed(again: int, tick: float) -> String:
	return "" if again <= tick else "Босса ошеломить снова можно через %d с" % ceili((again - tick) / C.TPS)
