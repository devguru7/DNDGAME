extends RefCounted
## Pure SRD 5.2.1 arithmetic. No nodes, no scene, no randomness of its own.

const Dice := preload("res://core/dice.gd")


static func total(values: Array[int]) -> int:
	var sum := 0
	for value in values:
		sum += value
	return sum


## Advantage and disadvantage cancel each other regardless of how many there are.
static func d20(dice: Dice, advantage: bool, disadvantage: bool) -> int:
	var first := dice.roll(20)
	if advantage == disadvantage:
		return first
	var second := dice.roll(20)
	return maxi(first, second) if advantage else mini(first, second)


static func attack_hits(face: int, bonus: int, armor_class: int) -> bool:
	if face == 1:
		return false
	if face == 20:
		return true
	return face + bonus >= armor_class


## A critical hit doubles the dice, never the flat bonus.
static func damage(dice: Dice, count: int, sides: int, bonus: int, critical: bool) -> Dictionary:
	var faces := dice.rolls(count * (2 if critical else 1), sides)
	return {"faces": faces, "bonus": bonus, "total": maxi(0, total(faces) + bonus)}


static func half(amount: int) -> int:
	return floori(amount / 2.0)


## Resistance comes after a saved half, vulnerability after resistance (SRD, page 17).
## Several resistances to the same damage count as one, and so do vulnerabilities.
static func soak(amount: int, resistant: bool, vulnerable: bool, immune: bool) -> int:
	if immune:
		return 0
	var left := half(amount) if resistant else amount
	return left * 2 if vulnerable else left


## Returns "up", "dying" or "dead" for a hero that takes damage.
static func hero_damage_outcome(hp: int, max_hp: int, amount: int) -> String:
	if amount < hp:
		return "up"
	return "dead" if amount - hp >= max_hp else "dying"


## Applies one death saving throw to {"successes", "failures"}.
static func death_save(tally: Dictionary, face: int) -> String:
	if face == 20:
		return "revived"
	if face >= 10:
		tally["successes"] = int(tally["successes"]) + 1
	else:
		tally["failures"] = int(tally["failures"]) + (2 if face == 1 else 1)
	if int(tally["failures"]) >= 3:
		return "dead"
	if int(tally["successes"]) >= 3:
		return "stable"
	return "dying"
