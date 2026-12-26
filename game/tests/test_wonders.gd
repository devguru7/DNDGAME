extends "res://tests/test_gear.gd"
## The registry of spells against the game, the spells a master rules on, scrolls, Haste
## and Revivify.

const Clock := preload("res://core/clock.gd")
const Abilities := preload("res://core/abilities.gd")
const Kin := preload("res://core/kin.gd")
const Book := preload("res://core/wonders.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Wonders := preload("res://sim/wonders.gd")
const Scrolls := preload("res://sim/scrolls.gd")
const Proposals := preload("res://sim/proposals.gd")

const GUARD := 100


func run(tree: SceneTree) -> void:
	t = tree
	_registry()
	await _rulings()
	await _saves()
	await _scrolls()
	await _haste()
	await _boots()
	await _revivify()


# --- the registry -------------------------------------------------------------

func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../docs/registry").path_join(path)))


## The book of the game against the facts of the SRD: who, when, how far, how long.
func _letters(claimed: Dictionary) -> void:
	const CLASSES := {"Bard": "bard", "Cleric": "priest", "Druid": "druid", "Paladin": "paladin", "Ranger": "ranger", "Sorcerer": "sorcerer", "Warlock": "warlock", "Wizard": "wizard"}
	const LASTS := {"Instantaneous": 0, "1 round": C.ROUND, "up to 1 minute": C.MINUTE, "1 minute": C.MINUTE, "up to 10 minutes": 10 * C.MINUTE, "10 minutes": 10 * C.MINUTE, "up to 1 hour": C.HOUR, "1 hour": C.HOUR, "8 hours": 8 * C.HOUR, "24 hours": 24 * C.HOUR}
	const TIMES := {"auto": "Reaction", "main": "Action", "bonus": "Bonus Action"}
	# Where the letters differ and the rule does not: what is said in the registry, a reach that
	# has doubled by the fifth level, a circle nobody has yet, the height of a cylinder.
	const OWN := {"feather_fall": ["lasts"], "prayer_of_healing": ["time"], "true_strike": ["range"], "vampiric_touch": ["range"], "spare_the_dying": ["range"], "guiding_bolt": ["lasts"],
		"phantasmal_force": ["area"], "sleet_storm": ["area"], "slow": ["area"], "bestow_curse": ["rises"],
		"find_familiar": ["time"], "animate_dead": ["time", "rises"]} # both wait for quiet instead of an hour and a minute
	const RISES := ["aid", "magic_weapon", "find_steed"] # their steps are not a die or a head more
	var faults := PackedStringArray()
	for id: String in Grimoire.ALL:
		var spell: Dictionary = Grimoire.ALL[id]
		var fact: Dictionary = claimed.get("book:" + id, {})
		if fact.is_empty():
			faults.append(id + " is not in the registry")
			continue
		var who: Array = fact["classes"].map(func(cls: String) -> String: return CLASSES[cls])
		var own: Array = spell["who"].duplicate()
		who.sort()
		own.sort()
		var skip: Array = OWN.get(id, [])
		if who != own:
			faults.append("%s: %s, not %s" % [id, own, who])
		if int(fact["circle"]) != int(spell["circle"]) or int(fact["page"]) != int(spell["page"]) or fact["school"].to_lower() != spell["school"]:
			faults.append("%s: circle, page or school" % id)
		if fact["concentration"] != spell.get("keep", false):
			faults.append("%s: concentration is %s" % [id, fact["concentration"]])
		if "time" not in skip and fact["time"] != TIMES["auto" if spell["shape"] == "auto" else spell.get("time", "main")]:
			faults.append("%s: %s" % [id, fact["time"]])
		var reach: String = fact["range"]
		if "range" not in skip and (reach == "Touch") != spell.get("touch", false) and spell["shape"] != "self":
			faults.append("%s: range %s" % [id, reach])
		if "range" not in skip and reach.ends_with(" feet") and absf(reach.to_float() * 0.3 - float(spell.get("range", -1.0))) > 0.01:
			faults.append("%s: %s is not %s m" % [id, reach, spell.get("range")])
		if "lasts" not in skip and LASTS.get(fact["duration"], -1) != int(spell.get("lasts", 0)):
			faults.append("%s: lasts %s, not %s" % [id, fact["duration"], spell.get("lasts", 0)])
		if fact["components"].has("V") == spell.get("mute", false):
			faults.append("%s: words %s" % [id, fact["components"]])
		if "area" not in skip and fact["area"] != "" and not ["radius", "length", "square", "width", "wall"].any(func(side: String) -> bool: return absf(fact["area"].to_float() * 0.3 - float(spell.get(side, -1.0))) < 0.01):
			faults.append("%s: area %s" % [id, fact["area"]])
		if "rises" not in skip and fact["upcast"] != (spell.has("more") or spell.has("wider") or spell.has("grow") or id in RISES):
			faults.append("%s: a higher slot: %s" % [id, fact["upcast"]])
		if spell.has("save") and not fact["saves"].any(func(save: String) -> bool: return save.to_lower().begins_with(spell["save"])):
			faults.append("%s: saves %s" % [id, fact["saves"]])
	t.check(faults.is_empty(), "the book says what the SRD says: %s" % "; ".join(faults))


func _registry() -> void:
	var facts: Array = _json("spells.json")
	var status: Dictionary = _json("spells_status.json")
	t.check(facts.size() == 339 and status.size() == 339, "every spell of the SRD has a line: %d, %d" % [facts.size(), status.size()])
	var circles := []
	for circle in 10:
		circles.append(facts.filter(func(spell: Dictionary) -> bool: return int(spell["circle"]) == circle).size())
	t.check(circles == [27, 57, 57, 42, 34, 38, 31, 20, 17, 16], "by circles: %s" % [circles])
	var names := {}
	var claimed := {}
	var faults := PackedStringArray()
	for spell: Dictionary in facts:
		var own: Dictionary = status.get(spell["name"], {})
		names[own.get("ru", "")] = true
		for field: String in ["school", "classes", "time", "range", "components", "duration"]:
			if spell[field].is_empty():
				faults.append("%s: пусто %s" % [spell["name"], field])
		var works: bool = own.get("state", "") in ["auto", "partial"]
		if works != own.has("by") or own.get("state", "") == "partial" and own.get("note", "") == "":
			faults.append("%s: состояние без основания" % spell["name"])
		for id: String in own.get("by", []):
			claimed[id] = spell
			var there := Kin.GIFTS.has(id.trim_prefix("kin:")) if id.begins_with("kin:") else Grimoire.ALL.has(id.trim_prefix("book:")) if id.begins_with("book:") else Items.ALL.has(id.trim_prefix("item:")) if id.begins_with("item:") else Abilities.ALL.has(id)
			if not there:
				faults.append("%s: в игре нет %s" % [spell["name"], id])
	t.check(names.size() == 339 and not names.has(""), "every spell has its own Russian name")
	t.check(faults.is_empty(), "nothing is claimed without an ability behind it: %s" % "; ".join(faults))
	# The other way round: what the game calls a spell is in the registry, with the same circle.
	for id: String in Abilities.ALL:
		var ability: Dictionary = Abilities.ALL[id]
		if not ability.has("circle") or id == "ice": # a spell of our own, not of the SRD
			continue
		t.check(claimed.has(id), "%s is in the registry" % id)
		if claimed.has(id) and ability["class"] != "warlock": # the pact casts everything at the third circle
			t.check(int(claimed[id]["circle"]) == int(ability["circle"]), "%s is of circle %d" % [id, ability["circle"]])
	for gift: String in Kin.GIFTS:
		if Kin.GIFTS[gift].has("circle"):
			t.check(claimed.has("kin:" + gift) and int(claimed["kin:" + gift]["circle"]) == int(Kin.GIFTS[gift]["circle"]), "the gift %s is in the registry" % gift)
	_letters(claimed)
	var classes := {"Bard": "bard", "Cleric": "priest", "Druid": "druid", "Paladin": "paladin", "Ranger": "ranger", "Sorcerer": "sorcerer", "Warlock": "warlock", "Wizard": "wizard"}
	for kind: String in Items.ALL:
		if Items.ALL[kind].get("use", "") == "scroll":
			var spell: Dictionary = claimed.get("item:" + kind, {})
			var list: Array = spell.get("classes", []).map(func(cls: String) -> String: return classes[cls])
			var own: Array = Items.ALL[kind]["list"].duplicate()
			list.sort()
			own.sort()
			t.check(list == own and int(spell.get("circle", 0)) == int(Items.ALL[kind]["circle"]), "%s: the list of classes and the circle are those of the SRD: %s, %s" % [kind, list, own])
	# The book inside the game is made from the same files.
	var cards := 0
	for spell: Dictionary in facts:
		var own: Dictionary = status[spell["name"]]
		if not own.has("card"):
			continue
		cards += 1
		var found: Array = Book.ALL.values().filter(func(entry: Dictionary) -> bool: return entry["name"] == own["ru"])
		t.check(found.size() == 1 and found[0]["card"].substr(1) == own["card"].substr(1) and int(found[0]["circle"]) == int(spell["circle"]) and found[0]["keep"] == spell["concentration"] and found[0]["ritual"] == spell["ritual"]
			and Proposals.CONSEQUENCES.has(found[0]["win"]), "the card of %s is up to date" % spell["name"])
	t.check(cards == Book.ALL.size() and Book.ALL.values().all(func(entry: Dictionary) -> bool: return int(entry["circle"]) <= 3), "%d cards, none above the third circle" % cards)
	t.check(Wonders.known("fighter").is_empty() and Wonders.known("monk").is_empty(), "those who do not cast have no cards")
	t.check(Wonders.known("ranger").all(func(id: String) -> bool: return int(Book.ALL[id]["circle"]) in [1, 2]) and not Wonders.known("ranger").is_empty(), "a ranger of the fifth level knows two circles")
	t.check("tongues" in Wonders.known("warlock") and "comprehend_languages" in Wonders.known("warlock"), "a warlock casts the lower circles too")
	t.groups_done += 1


# --- through the master -------------------------------------------------------

func _ask(sim: Match, seat: int, spell: String, text := "", target := 0) -> String:
	return sim.command(seat, "propose", {"about": "", "text": text, "spell": spell, "target": target})


func _card(sim: Match) -> Dictionary:
	var open: Array = sim.proposals.pending()
	return {} if open.is_empty() else open[-1]


func _told(sim: Match, kind: String) -> Array:
	return sim.take_events().filter(func(event: Dictionary) -> bool: return event["kind"] == kind)


func _rulings() -> void:
	var sim := await _new_match(["wizard", "fighter", "druid", "warlock", "priest"])
	var mage: Actor = sim.actors[1]
	t.check(_ask(sim, 1, "detect_magic") == "Мастера нет за столом: решать исход некому", "nobody to rule: the spell is not even begun")
	sim.attended = true
	t.check(_ask(sim, 2, "detect_magic").begins_with("Воин этого не колдует"), "a fighter has no such list")
	t.check(_ask(sim, 1, "speak_with_animals").ends_with("этого не колдует") and _ask(sim, 1, "fireball") != "" and _ask(sim, 1, "нет такого") != "", "only one's own list and only what a master rules on")
	# A ritual away from a fight costs nothing; a refusal never does.
	t.check(_ask(sim, 1, "detect_magic") == "" and _card(sim)["text"] == Book.ALL["detect_magic"]["card"], "a spell needs no words of one's own")
	t.check(_ask(sim, 1, "knock") == "Мастер ещё не ответил на прошлое предложение", "one card at a time")
	var slots: Array = mage.slots.duplicate()
	t.check(mage.conc.is_empty() and sim.game_master("reject", {"pid": _card(sim)["id"], "note": "нет"}) == "" and mage.slots == slots and mage.conc.is_empty(), "a refusal costs nothing")
	t.check(_ask(sim, 1, "detect_magic", "Что за сила в маяке?") == "", "asked again")
	sim.take_events()
	t.check(sim.game_master("allow", {"pid": _card(sim)["id"], "win": "none", "note": "Светится линза"}) == "", "allowed")
	var told := _told(sim, "wonder")
	t.check(told.size() == 1 and told[0]["data"]["ritual"] and told[0]["data"]["circle"] == 0 and mage.slots == slots, "said as a ritual: %s" % [told])
	t.check(mage.conc.get("kind", "") == "wonder:detect_magic" and mage.conc["until"] == sim.tick + 10 * C.MINUTE, "and held for ten minutes")
	var pid: int = sim.proposals._next - 1
	t.check(sim.game_master("allow", {"pid": pid, "win": "none", "note": ""}) == "Это предложение уже обработано" and _told(sim, "wonder").is_empty(), "a double click changes nothing")
	# In a fight the same spell takes a slot, the slow one waits.
	sim.guard_attacks = false
	sim.actors[GUARD].position = Vector3(-4, 0, 0)
	sim.brains[GUARD] = preload("res://sim/brain.gd").new()
	sim.brains[GUARD].target_id = 2
	t.check(not Wonders.calm(sim) and _ask(sim, 1, "alarm").begins_with("Нужно спокойное время"), "a minute of casting is not for a fight: %s" % _ask(sim, 1, "alarm"))
	mage.attack_ready_at = 0
	t.check(_ask(sim, 1, "detect_magic") == "" and sim.game_master("allow", {"pid": _card(sim)["id"], "win": "none", "note": ""}) == "", "in a fight")
	t.check(mage.slots == [3, 3, 2] and mage.slot_lock_until > sim.tick and mage.attack_ready_at == sim.tick + C.FIREBOLT_INTERVAL, "it costs a slot and an action: %s" % [mage.slots])
	t.check(_ask(sim, 1, "knock") == "Ячейку только что тратили", "one slot a round")
	# Concentration goes like any other: a new one ends it, a wound may, Z does.
	t.check(sim.command(1, "drop", {}) == "" and mage.conc.is_empty() and _told(sim, "conc_end")[-1]["data"]["spell"] == "wonder:detect_magic", "let go by hand")
	# The slot is gone between the card and the answer: the card stays, nothing is half done.
	sim.tick = mage.slot_lock_until
	t.check(_ask(sim, 1, "knock", "", 0) == "", "a knock")
	mage.slots = [0, 0, 0] as Array[int]
	t.check(sim.game_master("allow", {"pid": _card(sim)["id"], "win": "open_door", "note": ""}).begins_with("Сейчас не выйдет: Нет свободной ячейки") and not sim.mission.gate_open and _card(sim)["state"] == "open", "no slot, no wonder")
	mage.slots = [0, 0, 1] as Array[int]
	t.check(sim.game_master("allow", {"pid": _card(sim)["id"], "win": "open_door", "note": ""}) == "" and mage.slots == [0, 0, 0], "a higher slot will do")
	_step(sim, 1)
	t.check(sim.mission.gate_open, "and the lock opens")
	# An impossible consequence is found before the slot is taken.
	sim.tick = mage.slot_lock_until
	mage.slots = [1, 1, 1] as Array[int]
	t.check(_ask(sim, 1, "knock") == "" and sim.game_master("allow", {"pid": _card(sim)["id"], "win": "open_door", "note": ""}) == "Проход уже открыт" and mage.slots == [1, 1, 1], "the way is open already: nothing is spent")
	sim.game_master("reject", {"pid": _card(sim)["id"], "note": ""})
	# A beast says no spells; a cantrip is free; the pact gives its own slot.
	var druid: Actor = sim.actors[3]
	druid.wear("cat")
	t.check(_ask(sim, 3, "druidcraft") == "В облике зверя не колдуют", "paws")
	druid.wear("")
	t.check(_ask(sim, 3, "druidcraft") == "" and sim.game_master("allow", {"pid": _card(sim)["id"], "win": "none", "note": ""}) == "" and druid.slots == [4, 3, 2], "a cantrip takes no slot: %s" % [druid.slots])
	var pact: Actor = sim.actors[4]
	t.check(_ask(sim, 4, "charm_person", "", GUARD) == "" and sim.game_master("allow", {"pid": _card(sim)["id"], "win": "charm_foe", "note": ""}) == "" and pact.slots == [0, 0, 1], "a slot of the pact: %s" % [pact.slots])
	_step(sim, 1)
	t.check(sim.actors[GUARD].has("charmed"), "the guard under the crosshair is charmed")
	# The check and the way back: a ruling taken back returns the slot.
	var priest: Actor = sim.actors[5]
	t.check(_ask(sim, 5, "speak_with_dead", "Кто тебя убил?") == "", "the priest asks")
	_dice(sim, [15])
	var card := _card(sim)
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "religion", "dc": 12, "mode": 0, "hidden": false, "win": "hint", "lose": "none", "note": "Смотритель"}) == "" and priest.slots == [4, 3, 1], "a check casts the spell too: %s" % [priest.slots])
	t.check(sim.game_master("cancel", {"pid": card["id"], "note": ""}) == "" and priest.slots == [4, 3, 2], "a ruling taken back returns the slot")
	# All of it survives a save.
	mage.conc = {"kind": "wonder:light", "until": sim.tick + 500, "targets": []}
	t.check(var_to_str(Save.capture(sim)).contains("wonder:light"), "a held wonder is in the save file")
	_done(sim)
	t.groups_done += 1


func _saves() -> void:
	var sim := await _new_match(["sorcerer", "ranger"])
	sim.attended = true
	var guard: Actor = sim.actors[GUARD]
	guard.position = Vector3(-5, 0, -1)
	var second: Actor = sim._spawn_monster(130, "guard", Vector3(-7, 0, -1), C.SPAWN_FIGHTER, {"name": "Второй"})
	second.position = Vector3(-7, 0, -1)
	t.check(_ask(sim, 1, "charm_person", "", GUARD) == "" and _card(sim)["target"] == GUARD, "the far one was pointed at")
	var card := _card(sim)
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "save", "dc": 1, "mode": 0, "hidden": false, "win": "charm_foe", "lose": "none", "note": ""}) != "", "the DC of the form has its bounds even here")
	_dice(sim, [15])
	t.check(sim.game_master("check", {"pid": card["id"], "skill": "save", "dc": 14, "mode": 0, "hidden": false, "win": "charm_foe", "lose": "none", "note": ""}) == "", "a saving throw instead of a check")
	var bonus := int(guard.stats["wis_save"])
	var rolled: Dictionary = _told(sim, "proposal_roll")[-1]["data"]
	t.check(rolled["skill"] == "save" and rolled["target"] == GUARD and rolled["dc"] == C.SPELL_DC and rolled["bonus"] == bonus, "the guard rolls against the caster's DC, not the form's: %s" % [rolled])
	t.check(rolled["success"] == (15 + bonus < C.SPELL_DC), "his save is the caster's failure")
	sim.game_master("apply", {"pid": card["id"]})
	sim.tick = maxi(sim.tick, sim.actors[1].slot_lock_until)
	for face: int in [C.SPELL_DC - bonus - 1, C.SPELL_DC - bonus]: # one below and exactly
		guard.ailments.clear()
		sim.tick = maxi(sim.tick, sim.actors[1].slot_lock_until)
		sim.actors[1].slots = [4, 3, 2] as Array[int]
		t.check(_ask(sim, 1, "charm_person", "", GUARD) == "", "once more")
		_dice(sim, [face])
		sim.game_master("check", {"pid": _card(sim)["id"], "skill": "save", "dc": 14, "mode": 0, "hidden": false, "win": "charm_foe", "lose": "none", "note": ""})
		sim.game_master("apply", {"pid": sim.proposals._next - 1})
		_step(sim, 1)
		t.check(guard.has("charmed") == (face + bonus < C.SPELL_DC) and not second.has("charmed"), "%d+%d against %d: %s" % [face, bonus, C.SPELL_DC, guard.has("charmed")])
	t.check(Wonders.dc(sim, sim.actors[2]) == C.RANGER_DC, "a ranger has a DC of his own")
	sim.tick = maxi(sim.tick, sim.actors[1].slot_lock_until)
	t.check(_ask(sim, 1, "tongues") == "" and sim.game_master("check", {"pid": _card(sim)["id"], "skill": "save", "dc": 14, "mode": 0, "hidden": false, "win": "none", "lose": "none", "note": ""}) == "Проверьте навык, СЛ (5–30) и последствия",
		"a spell without a saving throw does not get one")
	_done(sim)
	t.groups_done += 1


# --- scrolls ------------------------------------------------------------------

func _read(sim: Match, seat: int, thing: Dictionary, target := 0, aim := Vector3.ZERO) -> String:
	return sim.command(seat, "item", {"do": "use", "id": thing["id"], "target": target, "aim": aim, "rope": false})


func _scrolls() -> void:
	var sim := await _new_match(["wizard", "fighter", "ranger", "priest", "barbarian"])
	var mage: Actor = sim.actors[1]
	var guard: Actor = sim.actors[GUARD]
	guard.position = Vector3(-3, 0, -1)
	mage.slots = [0, 0, 0] as Array[int]
	var arrows := Gear.add(sim, "scroll_missiles", 1, Vector3.ZERO, 2)
	_dice(sim, [2, 3, 4])
	sim.take_events()
	t.check(_read(sim, 1, arrows, GUARD) == "" and guard.hp == guard.max_hp - 12 and arrows["n"] == 1, "three darts without a slot: %d of %d" % [guard.hp, guard.max_hp])
	t.check(_told(sim, "scroll_read").map(func(event: Dictionary) -> int: return event["data"]["left"]) == [1], "everybody hears of it")
	t.check(_read(sim, 1, arrows, GUARD) == "Действие ещё не восстановилось" and arrows["n"] == 1, "too early: the scroll is whole")
	sim.tick = mage.attack_ready_at
	t.check(_read(sim, 1, arrows, 0) == "Наведите на врага" and arrows["n"] == 1, "nobody to aim at: the scroll is whole")
	t.check(mage.lent == 0, "nothing stays lent")
	t.check(_read(sim, 2, Gear.add(sim, "scroll_missiles", 2)).begins_with("Письмена непонятны") and _read(sim, 4, Gear.add(sim, "scroll_fireball", 4)).begins_with("Письмена непонятны"), "not on the list of the class")
	t.check(_read(sim, 5, Gear.add(sim, "scroll_cure", 5)).begins_with("Письмена непонятны"), "nor for a barbarian")
	# The burst is the same as of the slot, DC 15 for the third circle.
	mage.position = Vector3(-9, 0, -1)
	guard.position = Vector3(-9, 0, -8)
	var fire := Gear.add(sim, "scroll_fireball", 1)
	var hurt := guard.hp
	_dice(sim, [1, 1, 1, 1, 1, 1, 1, 1, 1])
	sim.take_events()
	t.check(_read(sim, 1, fire, 0, guard.position + Vector3(0, 0.9, 0)) == "", "a fireball is read")
	var blast := _told(sim, "blast")
	t.check(blast.size() == 1 and blast[0]["data"]["dc"] == 15 and guard.hp < hurt and not sim.things.has(fire["id"]), "DC 15, and the last scroll crumbles: %s" % [blast])
	# A step through the mist from paper.
	var mist := Gear.add(sim, "scroll_misty", 1)
	var ver: int = sim.ctrl_ver
	t.check(_read(sim, 1, mist, 0, Vector3(-8, 0, 1)) == "" and mage.position.distance_to(Vector3(-8, 0, 1)) < 0.6, "nine metres at most, no slot: %s, %d" % [mage.position, ver])
	# Nine metres and not a centimetre more; the point that was shown or none at all.
	mist = Gear.add(sim, "scroll_misty", 1, Vector3.ZERO, 3)
	for wanted: float in [9.0, 9.01]:
		mage.position = Vector3(-6, 0, 6)
		mage.bonus_ready_at = 0
		await t.physics_frame
		var left: int = mist["n"]
		var answer := _read(sim, 1, mist, 0, mage.position + Vector3.RIGHT * wanted)
		var went := mage.position.distance_to(Vector3(-6, 0, 6))
		t.check((answer == "" and absf(went - 9.0) < 0.001 and mist["n"] == left - 1) if wanted == 9.0 else (answer == "Туманный шаг — не дальше 9 м" and went == 0.0 and mist["n"] == left), "%.2f m by a scroll: %s, %.3f, %d left" % [wanted, answer, went, mist["n"]])
	mage.position = Vector3(-6, 0, 6)
	mage.bonus_ready_at = 0
	sim.actors[2].position = Vector3(-1, 0, 6)
	await t.physics_frame
	var taken := {"do": "use", "id": mist["id"], "target": 0, "aim": Vector3(-1, 0, 6), "rope": false}
	t.check(sim.command(1, "item", taken.merged({"alt": true})) == "Нет видимого свободного места" and mist["n"] == 2 and mage.position == Vector3(-6, 0, 6), "a shown point that has been taken since is refused, the scroll is whole")
	t.check(sim.command(1, "item", taken) == "" and mist["n"] == 1 and mage.position.distance_to(Vector3(-1, 0, 6)) > 0.75, "nobody was shown a point: the nearest free one does")
	# The reader heals with his own ability.
	var ranger: Actor = sim.actors[3]
	sim.actors[2].position = ranger.position + Vector3(0, 0, -1)
	sim.actors[2].hp = 10
	_dice(sim, [3, 4])
	t.check(_read(sim, 3, Gear.add(sim, "scroll_cure", 3), 2) == "" and sim.actors[2].hp == 17 + Skills.modifier(int(ranger.stats["abilities"]["wis"])) and ranger.slots == Stocks.slots_of("ranger"), "2d8 and the ranger's wisdom: %d" % sim.actors[2].hp)
	var priest: Actor = sim.actors[4]
	t.check(_read(sim, 4, Gear.add(sim, "scroll_bless", 4)) == "" and priest.conc.get("kind", "") == "bless" and (priest.conc["targets"] as Array).size() == 3 and priest.slots == [4, 3, 2], "a blessing for three")
	# In the dark nobody reads.
	Ailments.afflict(sim, priest, "blinded", 0, 100)
	sim.tick = priest.attack_ready_at
	t.check(_read(sim, 4, Gear.add(sim, "scroll_bless", 4)) == "Нужно видеть письмена", "a blind priest")
	t.check(Items.faults().is_empty(), "the tables are whole: %s" % "; ".join(Items.faults()))
	_done(sim)
	t.groups_done += 1


const Ailments := preload("res://sim/ailments.gd")


func _haste() -> void:
	var sim := await _new_match(["wizard", "fighter", "rogue"])
	var mage: Actor = sim.actors[1]
	var hero: Actor = sim.actors[2]
	var guard: Actor = sim.actors[GUARD]
	guard.position = Vector3(12, 0, 6)
	var ac: int = Powers.armor(sim, hero)
	t.check(_read(sim, 1, Gear.add(sim, "scroll_haste", 1), 2) == "" and Scrolls.hasted(sim, hero) and mage.conc.get("kind", "") == "haste" and Powers.armor(sim, hero) == ac + 2, "a friend is hastened, +2 to the armour")
	t.check(mage.slots == [4, 3, 2], "no slot")
	# Exactly twice the ground.
	var ran := func(actor: Actor, ticks: int) -> float:
		actor.position = Vector3(-8, 0, 0)
		var from := actor.position
		actor.yaw = 0
		for i in ticks:
			sim.set_input(actor.id, Vector2(0, -1), 0.0, false)
			sim.step()
		sim.idle(actor.id)
		return from.distance_to(actor.position)
	mage.position = Vector3(-8, 0, 7)
	sim.actors[3].position = Vector3(-6, 0, 7)
	var fast: float = ran.call(hero, 20)
	# One more blow each round, right after the usual one.
	guard.position = hero.position + Vector3(0, 0, -1.6)
	hero.yaw = 0
	var swings := func(ticks: int) -> int:
		var count := 0
		for i in ticks:
			if sim.tick >= hero.attack_ready_at:
				guard.hp = guard.max_hp
				hero.hp = hero.max_hp
				count += int(sim.command(2, "attack", {"target": GUARD, "rope": false, "brace": "", "aim": Vector3.ZERO}) == "")
			sim.step()
		return count
	hero.attack_ready_at = 0
	hero.haste_next = 0
	# As many whole pauses of the sword as a round holds: the extra blow pushes the rest a little, and the last must not fall out.
	var beats := C.ROUND / C.SWORD_INTERVAL * C.SWORD_INTERVAL
	var quick: int = swings.call(beats)
	# The spell is let go: the wave of lethargy, a whole round.
	sim.take_events()
	t.check(sim.command(1, "drop", {}) == "" and not Scrolls.hasted(sim, hero) and hero.has("incapacitated") and hero.under("still"), "the friend is out of strength")
	t.check(_told(sim, "slowed_down").size() == 1 and Powers.armor(sim, hero) == ac, "and slow again")
	t.check(sim.command(2, "attack", {"target": GUARD, "rope": false, "brace": "", "aim": Vector3.ZERO}) != "" and (ran.call(hero, 20) as float) < 0.01, "he neither strikes nor walks")
	guard.position = Vector3(12, 0, 6)
	_step(sim, C.ROUND + 1)
	t.check(not hero.has("incapacitated"), "for one round")
	var slow: float = ran.call(hero, 20)
	t.check(absf(fast - slow * 2.0) < 0.05, "twice the ground in the same time: %.2f and %.2f" % [fast, slow])
	guard.position = hero.position + Vector3(0, 0, -1.6)
	hero.yaw = 0
	hero.attack_ready_at = 0
	var usual: int = swings.call(beats)
	t.check(quick == usual + 1, "one more blow a round: %d and %d" % [quick, usual])
	# A wound that breaks the concentration does the same.
	sim.tick = maxi(sim.tick, mage.attack_ready_at)
	guard.position = Vector3(12, 0, 6)
	mage.position = Vector3(-8, 0, 3)
	hero.position = Vector3(-8, 0, 0)
	t.check(_read(sim, 1, Gear.add(sim, "scroll_haste", 1), 2) == "", "again")
	_dice(sim, [1])
	Powers.concentration_damage(sim, mage, 8)
	t.check(mage.conc.is_empty() and hero.has("incapacitated"), "a broken concentration tires the friend")
	hero.ailments.clear()
	# On oneself: letting go tires the caster.
	sim.tick = maxi(sim.tick, mage.attack_ready_at)
	t.check(_read(sim, 1, Gear.add(sim, "scroll_haste", 1), 0) == "" and Scrolls.hasted(sim, mage), "on oneself")
	_step(sim, C.HASTE_TICKS)
	t.check(not Scrolls.hasted(sim, mage) and mage.has("incapacitated") and mage.conc.is_empty(), "a minute, then the lethargy")
	mage.ailments.clear()
	# The potion has neither concentration nor lethargy.
	var rogue: Actor = sim.actors[3]
	var phial := Gear.add(sim, "potion_speed", 3, Vector3.ZERO, 2)
	t.check(sim.command(3, "item", {"do": "use", "id": phial["id"]}) == "" and Scrolls.hasted(sim, rogue) and phial["n"] == 1 and rogue.conc.is_empty(), "a potion of speed")
	sim.tick = rogue.bonus_ready_at
	t.check(sim.command(3, "item", {"do": "use", "id": phial["id"]}) == "Уже действует" and phial["n"] == 1, "the second one waits")
	sim.tick = maxi(sim.tick, mage.attack_ready_at)
	rogue.position = Vector3(-8, 0, 1)
	var more := Gear.add(sim, "scroll_haste", 1)
	t.check(_read(sim, 1, more, 3).ends_with("и так ускорен") and sim.things.has(more["id"]), "the spell over the potion is not wasted")
	rogue.haste_until = sim.tick + 1
	_step(sim, 1)
	t.check(not Scrolls.hasted(sim, rogue) and not rogue.has("incapacitated"), "and no lethargy after it")
	# Dexterity saves have advantage: the better of two dice.
	hero.haste_until = sim.tick + 50
	_dice(sim, [2, 17])
	t.check(Powers.save(sim, hero, "dex", 15)["face"] == 17, "the better of two for Dexterity")
	_dice(sim, [2, 17])
	t.check(Powers.save(sim, hero, "con", 15)["face"] == 2, "and one for the rest")
	_done(sim)
	t.groups_done += 1


func _boots() -> void:
	var sim := await _new_match(["fighter", "rogue"])
	var hero: Actor = sim.actors[1]
	sim.actors[GUARD].position = Vector3(12, 0, 6)
	var boots := Gear.add(sim, "boots_speed", 1)
	t.check(sim.command(1, "item", {"do": "use", "id": boots["id"]}) == "Сначала настройтесь: надеть", "they have to be worn")
	boots["worn"] = true
	Gear.refit(sim, hero)
	t.check(sim.command(1, "item", {"do": "use", "id": boots["id"]}) == "" and hero.heels_until == sim.tick + C.HEELS_TICKS and boots["left"] == 9, "a click, a minute of ten")
	t.check(sim.command(1, "item", {"do": "use", "id": boots["id"]}) == "Бонусное действие ещё не восстановилось", "a bonus action each")
	sim.tick = hero.bonus_ready_at
	t.check(sim.command(1, "item", {"do": "use", "id": boots["id"]}) == "" and hero.heels_until == 0 and boots["left"] == 9, "another click ends it for nothing")
	sim.tick = hero.bonus_ready_at
	sim.command(1, "item", {"do": "use", "id": boots["id"]})
	# A blow after somebody in these boots is rolled twice and the worse counts.
	var guard: Actor = sim.actors[GUARD]
	hero.position = Vector3(-8, 0, 0)
	guard.position = Vector3(-8, 0, -1.5)
	sim.take_events()
	_dice(sim, [19, 2])
	sim.Reactions.strike_leaving(sim, guard, hero)
	var blow := _told(sim, "attack")
	t.check(blow.size() == 1 and blow[0]["data"]["face"] == 2, "the worse of two: %s" % [blow])
	t.check(sim._chased == 0, "and only then")
	sim.command(1, "item", {"do": "off", "id": boots["id"]})
	sim.tick = hero.attack_ready_at
	sim.command(1, "item", {"do": "off", "id": boots["id"]})
	_step(sim, 1)
	t.check(not boots["worn"] and hero.heels_until == 0, "taken off, they carry nobody")
	boots["worn"] = true
	boots["left"] = 0
	sim.tick = hero.bonus_ready_at
	t.check(sim.command(1, "item", {"do": "use", "id": boots["id"]}) == "Сапоги отдали силу до завтра", "ten minutes a day")
	_done(sim)
	t.groups_done += 1


func _revivify() -> void:
	var sim := await _new_match(["priest", "fighter", "ranger", "wizard"])
	sim.actors[GUARD].position = Vector3(12, 0, 6)
	var priest: Actor = sim.actors[1]
	var fallen: Actor = sim.actors[2]
	var scroll := Gear.add(sim, "scroll_revivify", 1, Vector3.ZERO, 3)
	t.check(_read(sim, 1, scroll) == "Рядом нет товарища, который погиб меньше %s назад" % Clock.OF_MINUTE and scroll["n"] == 3, "nobody to raise: the scroll is whole")
	_step(sim, 1)
	sim.slay(fallen)
	t.check(fallen.dead and fallen.collision_layer == 0, "the fighter is dead")
	var died: int = fallen.died_at
	fallen.position = priest.position + Vector3(4, 0, 0)
	t.check(_read(sim, 1, scroll) != "", "too far to touch")
	fallen.position = priest.position + Vector3(1.2, 0, 0)
	sim.take_events()
	t.check(_read(sim, 1, scroll) == "" and not fallen.dead and fallen.hp == 1 and not fallen.dying and fallen.collision_layer != 0 and scroll["n"] == 2, "back with one hit point")
	t.check(_told(sim, "revived").size() == 1 and fallen.prone, "lying where he fell")
	t.check(sim.command(2, "stand", {}) == "", "he may get up")
	_step(sim, C.STAND_UP_TICKS + 1)
	t.check(not fallen.prone and fallen.can_act(), "and does")
	t.check(priest.slots == [4, 3, 2], "no slot")
	# The last tick of the minute and the one after it.
	for late: int in [0, 1]:
		sim.slay(fallen)
		fallen.position = priest.position + Vector3(1.2, 0, 0)
		sim.tick = fallen.died_at + C.REVIVE_TICKS + late
		priest.attack_ready_at = 0
		var reason := _read(sim, 1, scroll)
		t.check((reason == "") == (late == 0) and fallen.dead == (late == 1), "a minute and %d ticks: %s" % [late, reason])
	t.check(died > 0 and scroll["n"] == 1, "one left")
	# A ranger casts no third circle: wisdom against 13, and a failure empties the scroll.
	var ranger: Actor = sim.actors[3]
	var wise := Skills.modifier(int(ranger.stats["abilities"]["wis"]))
	fallen.position = Vector3(-8, 0, 0)
	ranger.position = Vector3(-8, 0, 1.2)
	priest.position = Vector3(-4, 0, 5)
	for face: int in [12 - wise, 13 - wise]:
		fallen.rise()
		sim.slay(fallen)
		fallen.position = Vector3(-8, 0, 0)
		ranger.attack_ready_at = 0
		var own := Gear.add(sim, "scroll_revivify", 3)
		sim.take_events()
		_dice(sim, [face])
		t.check(_read(sim, 3, own) == "" and not sim.things.has(own["id"]), "the scroll is spent either way")
		var told: Dictionary = _told(sim, "deciphered")[0]["data"]
		t.check(told["dc"] == 13 and told["success"] == (face + wise >= 13) and fallen.dead == (face + wise < 13), "%d+%d against 13" % [face, wise])
	# Nobody to raise: the check is not even rolled, so the scroll is not risked.
	if fallen.dead:
		fallen.rise()
	var saved := Gear.add(sim, "scroll_revivify", 3)
	ranger.attack_ready_at = 0
	sim.take_events()
	t.check(_read(sim, 3, saved) != "" and sim.things.has(saved["id"]) and _told(sim, "deciphered").is_empty(), "nothing is risked for nothing")
	t.check(_read(sim, 4, Gear.add(sim, "scroll_revivify", 4)).begins_with("Письмена непонятны"), "a wizard cannot read it")
	_done(sim)
	t.groups_done += 1
