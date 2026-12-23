extends RefCounted
## Who can be thrown off their feet by a shove. The server decides with it and the hint under
## the crosshair says the same, so nobody spends a shove on a foe who keeps standing.

const C := preload("res://core/config.gd")


## Why a shove will not throw this one down now, or "". steady: the tick until which it stands firm.
static func holds(prone: bool, steady: int, tick: float) -> String:
	if prone: # and the rise already begun is not put back
		return "Враг уже лежит"
	if steady > tick:
		return "Враг крепко стоит: сбить можно через %d с" % ceili((steady - tick) / C.TPS)
	return ""
