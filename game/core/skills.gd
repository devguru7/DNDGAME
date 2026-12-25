extends RefCounted
## SRD 5.2.1 skills. Bonus = ability modifier + proficiency (doubled for expertise).

const PROFICIENCY := 3 # level 5

const SOCIAL := ["deception", "intimidation", "performance", "persuasion"]
const LIST := {
	"athletics": ["str", "Атлетика"],
	"acrobatics": ["dex", "Акробатика"], "sleight": ["dex", "Ловкость рук"], "stealth": ["dex", "Скрытность"],
	"arcana": ["int", "Магия"], "history": ["int", "История"], "investigation": ["int", "Анализ"],
	"nature": ["int", "Природа"], "religion": ["int", "Религия"],
	"animals": ["wis", "Уход за животными"], "insight": ["wis", "Проницательность"],
	"medicine": ["wis", "Медицина"], "perception": ["wis", "Восприятие"], "survival": ["wis", "Выживание"],
	"deception": ["cha", "Обман"], "intimidation": ["cha", "Запугивание"],
	"performance": ["cha", "Выступление"], "persuasion": ["cha", "Убеждение"],
}

const ABILITY_NAMES := {"str": "Сила", "dex": "Ловкость", "int": "Интеллект", "wis": "Мудрость", "cha": "Харизма"}


static func modifier(score: int) -> int:
	return floori((score - 10) / 2.0)


static func bonus(hero: Dictionary, skill: String) -> int:
	var result := modifier(int(hero["abilities"][LIST[skill][0]]))
	if skill in hero.get("expertise", []):
		result += PROFICIENCY * 2
	elif skill in hero.get("skills", []):
		result += PROFICIENCY
	elif hero.get("jack", false): # Jack of All Trades: half the bonus, rounded down
		result += PROFICIENCY / 2
	if skill in hero.get("lore", []): # Primal Order, Magician: Wisdom helps the memory
		result += maxi(1, modifier(int(hero["abilities"]["wis"])))
	result += int(hero.get("gear", {}).get("checks", 0))
	return maxi(result, int(hero.get("beast", {}).get(skill, result))) # the better of the two in a beast's skin


## A tool the hero is trained with, used in a skill the hero is trained in: advantage.
static func handy(hero: Dictionary, skill: String) -> bool:
	return skill in hero.get("tools", []) and (skill in hero.get("skills", []) or skill in hero.get("expertise", []))


## Beside a Stealth check, before it and after. mail: the armour, see sim/mail.gd.
static func rattle(mail: String) -> String:
	return "" if mail == "" else " · помеха: %s гремит" % mail


static func title(skill: String) -> String:
	return "%s (%s)" % [ABILITY_NAMES[LIST[skill][0]], LIST[skill][1]]
