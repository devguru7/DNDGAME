extends RefCounted
## Decision oracle only. The real game supplies perception, pathfinding and actions.
## No invisible target coordinates enter this function. All time values use 30 Hz.
const SEARCH_TICKS := 120
const SWITCH_TICKS := 24
const MELEE_LIMIT := 2

static func decision(tick: int, actor: Dictionary, seen: Array, memory: Dictionary, signs: Dictionary) -> Dictionary:
    if actor.get("ended", false) or not actor.get("able", true):
        return {"intent":"stop"}
    if actor.get("possessed", false):
        return {"intent":"manual"}
    if actor.get("committed", false):
        return {"intent":"finish_once"}
    if actor.get("order", "") == "hold":
        return {"intent":"hold"}
    if signs.get("danger", false) and signs.get("safe_path", false):
        return {"intent":"evade"}

    var guard: bool = actor.get("order","") == "guard"
    var candidates: Array = []
    var low_pressure: Array = []
    var by_id: Dictionary = {}
    for target in seen:
        if not target.get("alive",true) or not target.get("reachable",true):
            continue
        var eligible: bool = target.get("in_zone",false) or not guard
        if not eligible:
            continue
        var name := str(target.id)
        candidates.append(name)
        by_id[name] = target
        if int(target.get("melee",0)) < MELEE_LIMIT:
            low_pressure.append(name)
    if actor.get("role","") == "guard" and not low_pressure.is_empty():
        candidates = low_pressure
    if candidates.is_empty():
        if guard:
            return {"intent":"guard_point"}
        if signs.has("noise"):
            return {"intent":"investigate","point":signs.noise}
        var age := tick - int(memory.get("seen_tick", -SEARCH_TICKS))
        if age >= 0 and age < SEARCH_TICKS and memory.has("last_point"):
            return {"intent":"search","point":memory.last_point}
        return {"intent":"return"}

    candidates.sort()
    var best: String = candidates[0]
    for target_id in candidates:
        if float(by_id[target_id].score) > float(by_id[best].score):
            best = target_id
    var current: String = memory.get("focus","")
    if current in candidates and current != best:
        var elapsed := tick - int(memory.get("focus_tick",tick - SWITCH_TICKS))
        var baseline := float(by_id[current].score)
        var gain := float(by_id[best].score) - baseline
        if elapsed < SWITCH_TICKS or gain < maxf(0.3,absf(baseline)*0.2):
            best = current
    var enemy: Dictionary = by_id[best]
    var dist := float(enemy.distance)
    if actor.get("role","") == "archer":
        if dist < 8.0:
            return {"intent":"withdraw","target":best}
        if not enemy.get("clear",true) or dist > 16.0:
            return {"intent":"relocate","target":best}
        if not actor.get("ready",true):
            return {"intent":"cover","target":best}
        return {"intent":"shoot","target":best}
    if dist > 1.5 or not enemy.get("clear",true):
        return {"intent":"approach","target":best}
    return {"intent":"swing" if actor.get("ready",true) else "wait","target":best}

static func advance_phase(phase: int, hp: int, max_hp: int, mirrors: int, terminal: bool, active: int) -> Dictionary:
    var enter := not terminal and phase == 1 and hp > 0 and (hp * 2 <= max_hp or mirrors >= 1)
    return {"phase":2 if enter else phase, "summon":enter and active < 8}
