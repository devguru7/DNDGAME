extends RefCounted
## Deterministic reference. The caller supplies validated rolls and the resolved source of an effect.
const R = preload("res://rules.gd")

static func modifier(score: int) -> int:
    return floori((score - 10) * 0.5)

static func die(a: int, b: int, adv: bool, dis: bool) -> int:
    if adv == dis:
        return a
    return maxi(a,b) if adv else mini(a,b)

static func can_shove(source_size: int, target_size: int, in_reach: bool) -> bool:
    return in_reach and target_size <= source_size + 1

static func shove(str_score: int, proficiency: int, selected_save: int, prone: bool) -> String:
    if selected_save >= 8 + modifier(str_score) + proficiency:
        return "saved"
    return "prone" if prone else "push_5ft"

static func sneak(finesse_or_ranged: bool, creature_hit: bool, adv: bool, dis: bool, eligible_ally: bool, turn_used: bool) -> bool:
    return finesse_or_ranged and creature_hit and not turn_used and ((adv and not dis) or (eligible_ally and not (dis and not adv)))

static func may_react(visible: bool, took_reaction: bool, can_act: bool, exits_reach: bool, self_cost: bool, blink: bool, disengaged: bool) -> bool:
    return visible and not took_reaction and can_act and exits_reach and self_cost and not blink and not disengaged

static func hide_dc(stealth: int, heavy_obscurity: bool, cover_pct: int, observed: bool) -> int:
    if observed or not (heavy_obscurity or cover_pct >= 75) or stealth < 15:
        return -1
    return stealth

static func cover_bonus(percentage: int, sacred: bool = false) -> int:
    if percentage >= 100:
        return -1 # no direct path
    if sacred:
        return 0
    if percentage >= 75:
        return 5
    return 2 if percentage >= 50 else 0

static func bow_band(feet: int) -> String:
    if feet > 320:
        return "invalid"
    return "disadvantage" if feet > 80 else "normal"

static func bless_count(slot: int) -> int:
    return 2 + slot if slot >= 1 and slot <= 3 else 0

static func healing_word_dice(slot: int) -> int:
    return 2 * slot if slot >= 1 and slot <= 3 else 0

static func spell_ready(parts: String, speaking: bool, free_hand: bool, material_in_hand: bool, holy_symbol_gp: int = 0, bless: bool = false) -> bool:
    # M input means the correct material is held (or substituted where legal).
    if parts.contains("V") and not speaking:
        return false
    if parts.contains("M") and (not material_in_hand or (bless and holy_symbol_gp < 5)):
        return false
    return not parts.contains("S") or free_hand or (parts.contains("M") and material_in_hand)

static func valid_recovery(spent: Array, requested: Array, available: bool) -> bool:
    # Number of slots at spell levels 1, 2 and 3 for the level-5 preset.
    if not available or spent.size() != 3 or requested.size() != 3:
        return false
    var cost := 0
    var capacity := [4,3,2]
    for i in 3:
        if typeof(requested[i]) != TYPE_INT or typeof(spent[i]) != TYPE_INT or requested[i] < 0 or spent[i] < requested[i] or spent[i] > capacity[i]:
            return false
        cost += (i + 1) * int(requested[i])
    return cost > 0 and cost <= 3

static func resolve_save(damage: int, save: bool, half: bool, resistant: bool, vulnerable: bool, immune: bool = false) -> int:
    if immune or (save and not half):
        return 0
    var value := R.final_damage(maxi(damage,0),save,resistant)
    return value * 2 if vulnerable else value

static func fresh(cap: int, hp: int) -> Dictionary:
    return {"cap":cap, "hp":clampi(hp,0,cap), "temp":0, "phase":"dead" if cap==0 else ("up" if hp>0 else "dying"), "pass":0, "fail":0, "prone":hp<=0, "focus":false}

static func clear_counts(c: Dictionary) -> void:
    c["pass"] = 0
    c["fail"] = 0

static func kill(c: Dictionary) -> void:
    c.phase = "dead"
    c.hp = 0
    c.prone = true
    c.focus = false

static func temp_hp(c: Dictionary, value: int, replace: bool = true) -> void:
    if c.phase != "dead" and replace:
        c.temp = maxi(value,0)

static func heal(c: Dictionary, amount: int) -> void:
    if c.phase == "dead" or amount <= 0:
        return
    c.hp = mini(c.cap,c.hp + amount)
    c.phase = "up"
    clear_counts(c)
    # Consciousness returns, but the Prone condition is independent.

static func stabilize(c: Dictionary) -> void:
    if c.phase == "dying":
        clear_counts(c)
        c.phase = "stable"

static func hurt(c: Dictionary, damage: int, crit: bool = false, con_save: int = -1) -> int:
    # Input damage is after saving throw and adjustments, before temporary HP.
    if damage <= 0 or c.phase == "dead":
        return 0
    var dc := R.concentration_dc(damage) if c.focus else 0
    if dc > 0 and con_save < dc:
        c.focus = false
    var absorbed := mini(damage,c.temp)
    c.temp -= absorbed
    var left := damage-absorbed
    if c.hp == 0:
        c.phase = "dying"
        c["fail"] += 2 if crit else 1
        if damage >= c.cap or c["fail"] >= 3:
            kill(c)
        return dc
    var before := int(c.hp)
    c.hp = maxi(before-left,0)
    if c.hp == 0:
        c.prone = true
        c.focus = false
        if left-before >= c.cap:
            kill(c)
        else:
            c.phase = "dying"
    return dc

static func death_save(c: Dictionary, face: int, extra: int = 0) -> void:
    if c.phase != "dying":
        return
    if face == 20:
        heal(c,1)
        return
    if face == 1:
        c["fail"] += 2
    elif face+extra >= 10:
        c["pass"] += 1
    else:
        c["fail"] += 1
    if c["fail"] >= 3:
        kill(c)
    elif c["pass"] >= 3:
        stabilize(c)

# House timing for a continuous simulation at 30 ticks/s.
# "other" is computed on the server for a reaction to another actor's event.
static func ready_at(tick: int, deadline: int) -> bool:
    return tick >= deadline

static func budget() -> Dictionary:
    return {"reaction":0, "bonus":0, "slot":0, "sneak":0, "slots":[4,3,2]}

static func cast(b: Dictionary, tick: int, level: int, kind: String, other: bool = false) -> bool:
    if level < 0 or level > 3 or kind not in ["action","bonus","reaction"]:
        return false
    if kind != "action" and tick < b[kind]:
        return false
    var separate := kind == "reaction" and other
    if level > 0 and (b.slots[level-1] <= 0 or (not separate and tick < b.slot)):
        return false
    if kind != "action":
        b[kind] = tick+180
    if level > 0:
        b.slots[level-1] -= 1
        if not separate:
            b.slot = tick+180
    return true

static func sneak_use(b: Dictionary, tick: int, reaction: bool, eligible: bool) -> bool:
    # For a committed opportunity attack, even a miss consumes the Reaction.
    if not eligible and not reaction:
        return false
    var key := "reaction" if reaction else "sneak"
    if not ready_at(tick,b[key]):
        return false
    b[key] = tick+180
    return eligible

# One attack and the later pending cargo event, no physics engine in this fixture.
static func cargo(attack_face: int, rope_damage: int, inside: bool, dex_total: int, rolled: int) -> int:
    if not R.attack(attack_face,1,7,11).hit or rope_damage < 2 or not inside:
        return 44
    return maxi(0,44-resolve_save(rolled,dex_total>=13,true,false,false))

static func hit_crit(confirmed_hit: bool, natural: int, feet: int, condition: String) -> bool:
    return confirmed_hit and (natural == 20 or (feet <= 5 and condition in ["unconscious","paralyzed"]))
