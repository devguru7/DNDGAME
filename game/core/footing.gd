extends RefCounted
## Who can be thrown off their feet by a shove, and in the new way of fighting by a blow as well: the trip of a rogue,
## the open hand of a monk, the teeth of a wolf, the smite of a warlock. The server decides with it and the hint under
## the crosshair says the same, so nobody spends a shove on a foe who keeps standing. Spells and the master ask nobody.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")


## Why a shove will not throw this one down now, or "". steady: the tick until which it stands firm.
static func holds(prone: bool, steady: int, tick: float) -> String:
	if prone: # and the rise already begun is not put back
		return "Враг уже лежит"
	if steady > tick:
		return "Враг крепко стоит: сбить можно через %d с" % ceili((steady - tick) / C.TPS)
	return ""


## Whether a blow that has landed throws this one down. In the old way always.
static func falls(way: String, prone: bool, steady: int, tick: float) -> bool:
	return way != Combat.NEW or holds(prone, steady, tick) == ""
