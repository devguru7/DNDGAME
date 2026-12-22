extends RefCounted
## Small pure reference for the tabletop-inspired house rules. Test with injected dice.
## Never accept client rolls. A game server would own the actual random stream.

static func attack(a: int, b: int, bonus: int, ac: int, advantage: bool = false, disadvantage: bool = false, shield_ready: bool = false) -> Dictionary:
    var roll := a
    if advantage != disadvantage:
        roll = maxi(a, b) if advantage else mini(a, b)
    var crit := roll == 20
    var total := roll + bonus
    var initial := crit or (roll > 1 and total >= ac)
    var used := shield_ready and initial and not crit and total < ac + 5
    return {"roll":roll, "total":total, "hit":initial and not used, "crit":crit, "spend_shield":used}

static func check(roll: int, bonus: int, dc: int) -> bool:
    return roll + bonus >= dc

static func concentration_dc(damage: int) -> int:
    if damage <= 0:
        return 0 # no check
    return clampi(floori(damage * 0.5), 10, 30)

## Called only for a save that halves damage. Other saves use combat.resolve_save.
static func final_damage(rolled: int, saved: bool, resistance: bool) -> int:
    var amount := floori(rolled * 0.5) if saved else rolled
    return floori(amount * 0.5) if resistance else amount

static func verdict(existing: String, ruling: bool, mirrors: int, boss_hp: int, tick: int, defeated: bool, captured: bool = false, death_saves: bool = false, confirmed_dead: bool = false) -> String:
    if not existing.is_empty():
        return existing
    if ruling:
        return "ruling"
    if mirrors >= 2:
        return "mirrors"
    if captured or confirmed_dead or (boss_hp <= 0 and not death_saves):
        return "boss"
    if tick >= 90 * 30:
        return "reef"
    if defeated:
        return "party"
    return ""
