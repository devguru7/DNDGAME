extends RefCounted
## The beasts a druid of the fifth level may become (SRD 5.2.1, challenge up to 1/2, no
## flight): the numbers of the stat block and the size of the body. The server, the
## predicting client and the camera read the same table.

const C := preload("res://core/config.gd")
const Kin := preload("res://core/kin.gd")
const Pets := preload("res://core/pets.gd")

const TALL := 1.8 # a standing hero
const EYES := 1.5

## speed multiplies the walking pace; height, radius and eyes are metres; dice is the
## natural weapon as [count, sides, bonus]; pair: two blows for one action; weight: as of core/arms.gd.
const ALL := {
	"wolf": {"name": "Волк", "page": 364, "ac": 12, "speed": 4.0 / 3.0, "radius": 0.4, "height": 0.95, "eyes": 0.75,
		"abilities": {"str": 14, "dex": 15, "con": 12}, "saves": {"str": 2, "dex": 2, "con": 1}, "skills": {"perception": 5, "stealth": 4},
		"attack": 4, "weapon": "Укус", "dice": [1, 6, 2], "harm": "piercing", "interval": 45, "weight": "light",
		"text": "быстрый; укус валит с ног раз в раунд, рядом с союзником бьёт точнее"},
	"bear": {"name": "Чёрный медведь", "page": 345, "ac": 11, "speed": 1.0, "radius": 0.5, "height": 1.25, "eyes": 1.05,
		"abilities": {"str": 15, "dex": 12, "con": 14}, "saves": {"str": 2, "dex": 1, "con": 2}, "skills": {"perception": 5},
		"attack": 4, "weapon": "Когти", "dice": [1, 6, 2], "harm": "slashing", "interval": 48, "pair": true, "weight": "heavy",
		"text": "два удара когтями за одно действие, крепче держит концентрацию"},
	"cat": {"name": "Кошка", "page": 346, "ac": 12, "speed": 4.0 / 3.0, "radius": 0.2, "height": 0.4, "eyes": 0.3,
		"abilities": {"str": 3, "dex": 15, "con": 10}, "saves": {"str": -4, "dex": 4, "con": 0}, "skills": {"perception": 3, "stealth": 4},
		"attack": 4, "weapon": "Царапина", "dice": [0, 1, 1], "harm": "slashing", "interval": 42, "weight": "light",
		"text": "пролезет в лаз под калиткой; стража не тронет, если не видела превращения"},
}
const ORDER := ["wolf", "bear", "cat"]


## The size and the name of a body on four legs or of anybody who follows a hero, {} for a hero.
static func body(form: String) -> Dictionary:
	return ALL[form] if ALL.has(form) else Pets.shape(form)


## The size of any body from its snapshot: a beast's, or that of the hero's species.
static func of(state: Dictionary) -> Dictionary:
	if Pets.is_pet(state.get("kind", "")):
		return Pets.body(state["kind"], state.get("look", ""))
	if state.get("form", "") != "":
		return body(state["form"])
	var own: Dictionary = Kin.body(state.get("kin", ""), state.get("large", 0) > 0)
	if state.get("mount", 0) == 0:
		return own
	return own.merged({"radius": Pets.STEED["radius"], "height": own["height"] + Pets.SADDLE, "eyes": own["eyes"] + Pets.SADDLE}, true)


static func eyes(state: Dictionary) -> float:
	return of(state).get("eyes", EYES)


static func height(state: Dictionary) -> float:
	return of(state).get("height", TALL)


static func next(form: String) -> String:
	return ORDER[(ORDER.find(form) + 1) % ORDER.size()]


## The hero's own numbers with the beast's laid over them. Health, mind, own skills and
## the proficiency bonus stay; whichever bonus is higher counts (see core/skills.gd).
static func worn(own: Dictionary, form: String) -> Dictionary:
	var beast: Dictionary = ALL[form]
	var out := own.duplicate()
	out["own"] = own
	out.erase("resist") # the blood of a species sleeps under the hide
	out["ac"] = beast["ac"]
	out["attack"] = beast["attack"]
	out["beast"] = beast["skills"]
	if own.has("abilities"): # the predicting client knows only the name and the health
		out["abilities"] = (own["abilities"] as Dictionary).merged(beast["abilities"], true)
		for ability: String in beast["saves"]:
			out[ability + "_save"] = beast["saves"][ability]
		out["athletics"] = beast["saves"]["str"]
	return out


## Problems in the table itself; an empty list means it is sound.
static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for form: String in ALL:
		var beast: Dictionary = ALL[form]
		for field: String in ["name", "page", "ac", "speed", "radius", "height", "eyes", "abilities", "saves", "skills", "attack", "weapon", "dice", "harm", "interval", "text"]:
			if not beast.has(field):
				out.append("%s: нет поля %s" % [form, field])
		if beast["height"] < beast["radius"] * 2.0 or beast["eyes"] >= beast["height"]:
			out.append("%s: тело не сходится" % form)
		if form not in ORDER:
			out.append("%s: нет в очереди обликов" % form)
	return out
