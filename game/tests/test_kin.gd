extends "res://tests/test_heroes.gd"
## The nine species: every gift with its limits, the size of a body and what it changes,
## and what a species adds to each of the twelve classes.

const Rules := preload("res://core/rules.gd")
const Save := preload("res://sim/save.gd")
const Ailments := preload("res://sim/ailments.gd")
const Kin := preload("res://core/kin.gd")
const Kindred := preload("res://sim/kindred.gd")
const Forms := preload("res://core/forms.gd")
const Brain := preload("res://sim/brain.gd")
const Skills := preload("res://core/skills.gd")
const HERO := 1
const FRIEND := 2
const GUARD := 100
const LOOKOUT := 101


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	await _all_pairs()
	await _bodies()
	await _human()
	await _elf()
	await _drow()
	await _dwarf()
	await _gnome()
	await _goliath_blows()
	await _goliath_answers()
	await _goliath_large()
	await _halfling()
	await _orc()
	await _infernal()
	await _abyssal()
	await _chthonic()
	await _dragonborn()
	await _slots_after()
	await _under_the_hide()
	await _kept()


## A party with species: [class, "elf:wood"] each; a foe six metres away that stands still.
func _folk(who: Array, away := 6.0) -> Match:
	var sim: Match = await _party([])
	sim.phase = "lobby"
	for i in who.size():
		sim.add_hero(i + 1, who[i][0], "", "", who[i][1])
	sim.phase = "running"
	sim.friendly_fire = false
	var hero := _put(sim, HERO, FREE)
	var guard := _put(sim, GUARD, FREE + Vector3(away, 0, 0), FREE)
	guard.max_hp = 300
	guard.hp = 300
	hero.face_towards(guard.position)
	if who.size() > 1:
		_put(sim, FRIEND, FREE + Vector3(-3, 0, 0))
	await t.physics_frame
	sim.take_events()
	return sim


func _second(sim: Match, at: Vector3, kind := "lookout", id := LOOKOUT) -> Actor:
	var foe: Actor = sim._spawn_monster(id, kind, at, FREE)
	sim.brains.erase(id)
	foe.position = at
	foe.max_hp = 300
	foe.hp = 300
	return foe


func _fresh(sim: Match, who := HERO) -> void:
	_ready_again(sim.actors[who])
	sim.dice._queue.clear()
	sim.take_events()


func _gift(sim: Match, id: String, target := 0, aim := Vector3.ZERO, who := HERO) -> String:
	return sim.command(who, "kin", {"id": id, "target": target, "aim": aim})


func _one(sim: Match, kind: String) -> Dictionary:
	var list := _of(sim.take_events(), kind)
	return list[0]["data"] if not list.is_empty() else {}


func _table() -> void:
	t.check(Kin.ALL.size() == 9, "nine species of the SRD")
	for kin: String in Kin.ALL:
		var entry: Dictionary = Kin.ALL[kin]
		t.check(entry["page"] in [84, 85, 86] and entry["eyes"] < entry["height"] and entry["height"] > entry["radius"] * 2.0 and entry["hint"] != "" and not entry["traits"].is_empty(), "%s: the entry is whole" % kin)
		for line: String in entry["lines"]:
			t.check(Kin.gifts(kin, line).all(func(gift: String) -> bool: return Kin.GIFTS.has(gift)), "%s %s: every gift is described" % [kin, line])
			t.check(Kin.split(Kin.join(kin, line)) == [kin, line], "%s %s: the name of the origin reads back" % [kin, line])
	for gift: String in Kin.GIFTS:
		var data: Dictionary = Kin.GIFTS[gift]
		t.check(data["cost"] in ["action", "bonus", "attack", "none"] and data["aim"] in ["place", "ally", "self", "foe", "front"] and (data["cost"] == "none") == data.has("ready"), "%s: cost and aim" % gift)
		t.check(Kin.ALL.values().any(func(entry: Dictionary) -> bool: return entry["lines"].values().any(func(line: Array) -> bool: return gift in line[2])), "%s: somebody has it" % gift)
	t.check(Kin.split("elf:moon") == ["", ""] and Kin.split("") == ["", ""] and Kin.split("dwarf") == ["dwarf", ""], "an unknown origin is nobody's")
	t.check(Kin.proper("elf", "moon") == ["elf", "high"] and Kin.proper("ork", "") == ["human", "skilled"], "the nearest that exists")
	t.groups_done += 1


## 12 classes with every species and branch: the sheet is whole, and only what a species gives has changed.
func _all_pairs() -> void:
	var sim: Match = await _party([])
	var pairs := 0
	for cls: String in C.HEROES:
		var bare: Dictionary = C.HEROES[cls]
		for kin: String in Kin.ALL:
			for line: String in Kin.ALL[kin]["lines"]:
				sim.remove_hero(HERO)
				var hero: Actor = sim.add_hero(HERO, cls, "", "", Kin.join(kin, line))
				var sheet: Dictionary = hero.stats
				var wrong := PackedStringArray()
				for field: String in bare:
					if not sheet.has(field) or (field not in ["skills", "max_hp", "resist", "name"] and sheet[field] != bare[field]):
						wrong.append(field)
				var learnt: int = (sheet["skills"] as Array).size() - (bare.get("skills", []) as Array).size()
				if learnt != {"human": 4 if line == "skilled" else 1, "elf": 1}.get(kin, 0):
					wrong.append("навыки")
				if (sheet["skills"] as Array).any(func(skill: String) -> bool: return not Skills.LIST.has(skill) or (sheet["skills"] as Array).count(skill) > 1):
					wrong.append("навык повторился")
				if hero.max_hp != int(bare["max_hp"]) + (5 if kin == "dwarf" else 0) or hero.hp != hero.max_hp:
					wrong.append("HP")
				if absf(hero.tall - float(Kin.ALL[kin]["height"])) > 0.001:
					wrong.append("рост")
				if not wrong.is_empty():
					t.check(false, "%s + %s %s: %s" % [cls, kin, line, ", ".join(wrong)])
				pairs += 1
	t.check(pairs == 12 * 29, "12 classes with 29 branches of 9 species: %d" % pairs)
	_done(sim)
	t.groups_done += 1


## Every body walks from the pier through the gate and up the stairs, and through the wicket.
func _bodies() -> void:
	for origin: String in ["halfling", "gnome:rock", "dwarf", "elf:wood", "goliath:cloud"]:
		var sim: Match = await _folk([["fighter", origin]])
		var hero: Actor = sim.actors[HERO]
		var name := origin.get_slice(":", 0)
		if name == "goliath":
			hero.position = Vector3(-15, 0, 0)
			t.check(_gift(sim, "large") == "" and is_equal_approx(hero.tall, 2.2 * 1.3) and hero.radius == 0.6, "a goliath grows: %.2f m" % hero.tall)
		_put(sim, GUARD, Vector3(-8, 0, -7))
		_put(sim, HERO, Vector3(-16, 0, 0))
		await t.physics_frame
		_drive(sim, HERO, Vector2(1, 0), 160, true)
		t.check(hero.position.x > -8.0, "%s: through the gate to x=%.1f" % [name, hero.position.x])
		_put(sim, HERO, Vector3(10.5, 0, 0))
		_drive(sim, HERO, Vector2(1, 0), 200, true)
		t.check(hero.position.x > 18.0 and absf(hero.position.y - Map.GALLERY.y) < 0.05, "%s: up the stairs to %s" % [name, hero.position])
		sim.arena.set_door(true)
		_put(sim, HERO, Vector3(Map.WICKET_X, 0, -7))
		await t.physics_frame
		_drive(sim, HERO, Vector2(0, -1), 90, true)
		t.check(hero.position.z < -10.0, "%s: through the wicket to z=%.1f" % [name, hero.position.z])
		var eye: float = hero.eye().y - hero.position.y
		t.check(absf(eye - float(Kin.body(hero.kin, hero.large_until > sim.tick)["eyes"])) < 0.001, "%s: the eyes are at %.2f" % [name, eye])
		_done(sim)
	# A step is longer for those with longer legs.
	for entry: Array in [["elf:high", 1.0], ["elf:wood", 7.0 / 6.0], ["goliath:hill", 7.0 / 6.0], ["dwarf", 1.0], ["halfling", 1.0]]:
		var sim: Match = await _folk([["fighter", entry[0]], ["monk", entry[0]]], 9.0)
		var hero: Actor = sim.actors[HERO]
		var from := hero.position
		_drive(sim, HERO, Vector2(0, -1), 30)
		t.check(absf(hero.position.distance_to(from) / (C.WALK_SPEED * float(entry[1])) - 1.0) < 0.02, "%s walks %.2f m in a second" % [entry[0], hero.position.distance_to(from)])
		t.check(is_equal_approx(sim.actors[FRIEND].base_speed, C.WALK_SPEED * (float(entry[1]) + 1.0 / 3.0)), "%s: a monk adds the class to the species" % entry[0])
		_done(sim)
	t.groups_done += 1


func _human() -> void:
	var sim: Match = await _folk([["fighter", "human:savage"], ["wizard", "human:skilled"]], 1.2)
	var hero: Actor = sim.actors[HERO]
	t.check(hero.inspiration and sim.actors[FRIEND].inspiration, "a human begins inspired")
	hero.inspiration = false
	# d20, then 1d8 twice: the better set counts.
	_dice(sim, [15, 2, 7])
	sim.command(HERO, "attack", {"target": GUARD})
	var blow := _one(sim, "attack")
	t.check(blow["hit"] and blow["savage"] == [2 + int(blow["damage_bonus"]), 7 + int(blow["damage_bonus"])] and blow["damage"] == 7 + int(blow["damage_bonus"]), "savage attacker keeps the better of two throws: %s" % blow)
	_fresh(sim)
	_dice(sim, [15, 5])
	sim.command(HERO, "attack", {"target": GUARD})
	t.check(not _one(sim, "attack").has("savage"), "only once in a round")
	hero.savage_at = 0
	_fresh(sim)
	_dice(sim, [2])
	sim.command(HERO, "attack", {"target": GUARD})
	t.check(hero.savage_at == 0, "a miss does not use it up")
	# A spell is no weapon.
	_fresh(sim)
	sim.remove_hero(FRIEND)
	var wizard: Actor = sim.add_hero(FRIEND, "wizard", "", "", "human:savage")
	_put(sim, FRIEND, FREE + Vector3(-5, 0, 0), FREE)
	wizard.inspiration = false
	_dice(sim, [15, 4, 4])
	sim.command(FRIEND, "attack", {"target": GUARD})
	t.check(not _one(sim, "attack").has("savage") and wizard.savage_at == 0, "a bolt of fire is not thrown twice")
	t.check(_gift(sim, "step") == "У вашего вида такого дара нет", "a human has no gifts to press")
	_done(sim)
	t.groups_done += 1


func _elf() -> void:
	var sim: Match = await _folk([["fighter", "elf:high"], ["rogue", "elf:wood"]], 9.0)
	var hero: Actor = sim.actors[HERO]
	var before := hero.position
	t.check(_gift(sim, "step", 0, FREE + Vector3(4, 0, 0)) == "" and hero.position.distance_to(before) > 3.5, "a high elf steps through the mist without a slot")
	t.check(hero.bonus_ready_at == sim.tick + C.BONUS_TICKS and hero.attack_ready_at <= sim.tick, "for a bonus action")
	t.check(Kindred.left(hero, "step") == 0 and hero.lent == 0, "the free one is spent")
	_fresh(sim)
	t.check(_gift(sim, "step", 0, FREE).begins_with("Дар уже использован"), "a fighter has no slots to go on with")
	# Fey Ancestry: advantage against being charmed.
	_dice(sim, [3, 17])
	var roll := Powers.save(sim, hero, "wis", 15, 0, false, false, "charmed")
	t.check(roll["face"] == 17, "two dice against charm")
	_dice(sim, [3, 17])
	t.check(Powers.save(sim, hero, "wis", 15, 0, false, false, "frightened")["face"] == 3, "one against fear")
	# The wood elf.
	var rogue: Actor = sim.actors[FRIEND]
	_fresh(sim)
	t.check(_gift(sim, "stride", 0, Vector3.ZERO, FRIEND) == "" and rogue.stride_until == sim.tick + C.STRIDE_TICKS, "longstrider on oneself")
	t.check(rogue.attack_ready_at == sim.tick + Kindred.pace(rogue), "takes the action of the class")
	_fresh(sim, FRIEND)
	t.check(_gift(sim, "trackless", 0, Vector3.ZERO, FRIEND) == "" and rogue.conc["kind"] == "trackless", "pass without trace")
	t.check(_gift(sim, "faerie", 0, Vector3.ZERO, FRIEND) == "У вашего вида такого дара нет", "the gifts of another branch are not")
	_done(sim)
	t.groups_done += 1


func _drow() -> void:
	var sim: Match = await _folk([["ranger", "elf:drow"], ["fighter", "human:skilled"]], 6.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var far := _second(sim, FREE + Vector3(6, 0, -4.5))
	await t.physics_frame
	# DEX saves: the guard fails, whoever stands outside the six metres is not asked.
	_dice(sim, [2])
	t.check(_gift(sim, "faerie", 0, guard.position) == "", "faerie fire")
	var event := _one(sim, "faerie")
	t.check(event["victims"].size() == 1 and event["victims"][0]["actor"] == GUARD and hero.conc["targets"] == [GUARD], "a square of six metres: %s" % [event.get("victims", [])])
	t.check(Kindred.outlined(sim, guard) and not Kindred.outlined(sim, far), "the guard glows")
	var slots: Array = hero.slots.duplicate()
	_put(sim, FRIEND, guard.position + Vector3(-1.2, 0, 0), guard.position)
	sim.actors[FRIEND].inspiration = false
	_dice(sim, [4, 16, 3])
	sim.command(FRIEND, "attack", {"target": GUARD})
	var blow := _one(sim, "attack")
	t.check(blow["adv"] and blow["face"] == 16, "everybody strikes a glowing one with advantage")
	Ailments.afflict(sim, guard, "invisible", 0, 600)
	_steps(sim, 2)
	t.check(Ailments.sees(sim.actors[FRIEND], guard), "and nobody can be unseen in that light")
	t.check(hero.slots == slots, "no slot has gone")
	sim.command(HERO, "drop", {})
	_steps(sim, 4)
	t.check(not Kindred.outlined(sim, guard), "it goes out with the concentration")
	# Everybody leaps aside: nothing is left to hold.
	_fresh(sim)
	hero.kin_used = {}
	_dice(sim, [20])
	var said := _gift(sim, "faerie", 0, guard.position)
	t.check(said == "" and hero.conc.is_empty(), "nobody caught, nothing to concentrate on: %s %s %s" % [said, hero.conc, sim.take_events()])
	_fresh(sim)
	t.check(_gift(sim, "faerie", 0, FREE + Vector3(40, 0, 0)).begins_with("Слишком далеко") and Kindred.left(hero, "faerie") == 0, "too far")
	hero.kin_used = {}
	t.check(_gift(sim, "faerie", 0, FREE + Vector3(40, 0, 0)).begins_with("Слишком далеко") and Kindred.left(hero, "faerie") == 1 and hero.attack_ready_at <= sim.tick, "a refusal costs nothing")
	t.check(_gift(sim, "darkness", 0, FREE + Vector3(5, 1, 0)) == "" and hero.conc["kind"] == "darkness" and sim.glooms.size() == 1 and hero.slots == slots, "darkness of the drow")
	t.check(not hero.pledged, "which is no pact")
	_done(sim)
	t.groups_done += 1


func _dwarf() -> void:
	var sim: Match = await _folk([["fighter", "dwarf"]], 6.0)
	var hero: Actor = sim.actors[HERO]
	t.check(hero.max_hp == int(C.HEROES["fighter"]["max_hp"]) + 5, "tough")
	t.check(Powers.soak(sim, hero, 9, "poison") == 4 and Powers.soak(sim, hero, 9, "fire") == 9, "half of poison")
	_dice(sim, [2, 18])
	t.check(Powers.save(sim, hero, "con", 15, 0, false, false, "poisoned")["face"] == 18, "advantage against being poisoned")
	sim._spawn_monster(LOOKOUT, "lookout", Map.ring_point(180.0), FREE)
	sim.brains.erase(LOOKOUT)
	_put(sim, LOOKOUT, Vector3(8, 0, -8))
	t.check(_gift(sim, "stone_sense") == "" and hero.tremor_until > sim.tick, "the dwarf listens to the stone")
	var felt := Kindred.felt(sim, hero)
	t.check(felt.map(func(entry: Array) -> int: return entry[0]) == [GUARD, LOOKOUT], "and feels both through any wall: %s" % [felt])
	t.check(sim.snapshot(false, HERO).get("felt", []).size() == 2 and not sim.snapshot(true).has("felt"), "only the dwarf is told")
	_put(sim, HERO, Vector3(-18, 0, 0))
	t.check(Kindred.felt(sim, hero).is_empty() and Kindred.left(hero, "stone_sense") == 2, "planks say nothing")
	hero.tremor_until = 0
	_fresh(sim)
	t.check(_gift(sim, "stone_sense").begins_with("Под ногами доски") and Kindred.left(hero, "stone_sense") == 2, "nor can one begin on them")
	_put(sim, HERO, FREE)
	for i in 2:
		hero.tremor_until = 0
		_fresh(sim)
		t.check(_gift(sim, "stone_sense") == "", "use %d" % (i + 2))
	hero.tremor_until = 0
	_fresh(sim)
	t.check(_gift(sim, "stone_sense") == "Дар исчерпан: его вернёт долгий отдых", "three times and no more")
	sim.Rest.gives(sim)
	t.check(Kindred.left(hero, "stone_sense") == 0, "a short rest does not bring it back")
	_done(sim)
	t.groups_done += 1


func _gnome() -> void:
	var sim: Match = await _folk([["wizard", "gnome:forest"], ["fighter", "gnome:rock"]], 9.0)
	var hero: Actor = sim.actors[HERO]
	t.check(hero.radius == 0.3 and is_equal_approx(hero.tall, 1.1), "small")
	for ability: String in ["int", "wis", "cha"]:
		_dice(sim, [3, 14])
		t.check(Powers.save(sim, hero, ability, 15)["face"] == 14, "gnomish cunning: %s" % ability)
	_dice(sim, [3, 14])
	t.check(Powers.save(sim, hero, "dex", 15)["face"] == 3, "but not DEX")
	# A foe that sees nobody goes to look at the noise.
	var guard: Actor = sim.actors[GUARD]
	sim.brains[GUARD] = Brain.new()
	sim.brains[GUARD].home = guard.position
	var there := FREE + Vector3(3, 0, 1.5)
	t.check(_gift(sim, "illusion", 0, there) == "", "a sound out of nowhere")
	var event := _one(sim, "sound")
	t.check(event["heard"] == 1 and sim.brains[GUARD].last_seen.distance_to(there) < 0.3 and sim.brains[GUARD].search_until > sim.tick, "the guard hears it: %s" % event)
	sim.brains[GUARD].target_id = HERO
	hero.mirage = {}
	_fresh(sim)
	t.check(_gift(sim, "illusion", 0, there) == "" and _one(sim, "sound")["heard"] == 0, "whoever sees a hero is not fooled")
	sim.brains[GUARD].target_id = 0
	_put(sim, GUARD, there)
	hero.mirage["until"] = sim.tick + 200
	sim.brains[GUARD].last_seen = hero.mirage["at"]
	for i in C.TPS + 1:
		sim.tick += 1
		Kindred.upkeep(sim, hero)
	t.check(GUARD in hero.mirage["wise"], "up close there is nobody")
	hero.mirage["until"] = sim.tick
	Kindred.upkeep(sim, hero)
	t.check(hero.mirage.is_empty(), "a minute later it is quiet")
	t.check(_gift(sim, "illusion", 0, FREE + Vector3(-11, 0, 0)).begins_with("Действие") or _gift(sim, "illusion", 0, FREE + Vector3(-11, 0, 0)).begins_with("Слишком"), "not further than nine metres")
	# The boxes of a rock gnome.
	var smith: Actor = sim.actors[FRIEND]
	_put(sim, GUARD, FREE + Vector3(9, 0, 0))
	sim.brains[GUARD].search_until = 0
	t.check(_gift(sim, "toy", 0, Vector3.ZERO, FRIEND) == "" and sim.toys.size() == 1, "a box is set down")
	_fresh(sim, FRIEND)
	t.check(_gift(sim, "toy", 0, Vector3.ZERO, FRIEND) == "" and sim.toys.size() == 1 and _one(sim, "sound")["what"] == "toy", "and wound up from beside it")
	t.check(sim.brains[GUARD].last_seen.distance_to(sim.toys[0]["at"]) < 0.1, "the guard goes to the music")
	for i in 3:
		_put(sim, FRIEND, FREE + Vector3(-3, 0, -3.0 * (i + 1)))
		_fresh(sim, FRIEND)
		var said := _gift(sim, "toy", 0, Vector3.ZERO, FRIEND)
		t.check((said == "") == (i < 2), "box %d: %s" % [i + 2, said])
	_put(sim, HERO, sim.toys[1]["at"] + Vector3(0.5, 0, 0))
	_fresh(sim)
	t.check(sim.command(HERO, "use", {}) == "" and not _one(sim, "sound").is_empty(), "anybody may wind it with E")
	t.check(sim.snapshot(false, HERO)["toys"].size() == 3 and smith.bonus_ready_at <= sim.tick, "everybody sees the boxes")
	_done(sim)
	t.groups_done += 1


func _goliath_blows() -> void:
	for line: String in ["fire", "frost", "hill"]:
		var sim: Match = await _folk([["fighter", "goliath:" + line]], 1.2)
		var hero: Actor = sim.actors[HERO]
		var guard: Actor = sim.actors[GUARD]
		var gift: String = Kin.gifts("goliath", line)[0]
		_dice(sim, [15, 4])
		sim.command(HERO, "attack", {"target": GUARD})
		t.check(not _one(sim, "attack").has("giant"), "%s: nothing by itself" % line)
		t.check(_gift(sim, gift) == "" and hero.kin_ready, "%s: ready" % line)
		_fresh(sim)
		_dice(sim, [2])
		sim.command(HERO, "attack", {"target": GUARD})
		t.check(hero.kin_ready and Kindred.left(hero, gift) == 3, "%s: a miss keeps it" % line)
		_fresh(sim)
		_dice(sim, [15, 4, 5])
		sim.command(HERO, "attack", {"target": GUARD})
		var blow := _one(sim, "attack")
		var more := {"fire": 5, "frost": 5, "hill": 0}[line] as int
		t.check(blow.has("giant") and blow["damage"] == 4 + int(blow["damage_bonus"]) + more, "%s: %s" % [line, blow])
		t.check(Kindred.left(hero, gift) == 2 and hero.kin_ready, "%s: two are left, and it stays ready" % line)
		if line == "frost":
			t.check(guard.lamed_until == sim.tick + C.ROUND, "the cold slows by three metres")
		if line == "hill":
			t.check(guard.prone, "off its feet")
		# A critical doubles the dice of the giant as well.
		_fresh(sim)
		guard.prone = false
		_dice(sim, [20, 4, 4, 3, 6])
		sim.command(HERO, "attack", {"target": GUARD})
		blow = _one(sim, "attack")
		t.check(blow["crit"] and blow["giant"]["faces"].size() == (0 if line == "hill" else 2), "%s: a critical" % line)
		guard.prone = false
		_fresh(sim)
		_dice(sim, [15, 4, 5])
		sim.command(HERO, "attack", {"target": GUARD})
		t.check(Kindred.left(hero, gift) == 0 and not hero.kin_ready, "%s: the third is the last" % line)
		t.check(_gift(sim, gift) == "Дар исчерпан: его вернёт долгий отдых", "%s: and cannot be made ready again" % line)
		_done(sim)
	t.groups_done += 1


func _goliath_answers() -> void:
	var sim: Match = await _folk([["fighter", "goliath:stone"], ["fighter", "goliath:storm"]], 1.2)
	var stone: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var con := Skills.modifier(int(stone.stats["abilities"]["con"]))
	sim.hurt(stone, 10, false)
	t.check(stone.hp == stone.max_hp - 10, "not ready: the whole wound")
	_gift(sim, "endure")
	stone.hp = stone.max_hp
	sim.hurt(stone, 4, false)
	t.check(stone.hp == stone.max_hp - 4 and Kindred.left(stone, "endure") == 3, "a scratch is let through")
	stone.hp = stone.max_hp
	_dice(sim, [6])
	sim.hurt(stone, 20, false)
	t.check(stone.hp == stone.max_hp - (20 - 6 - con) and stone.reaction_ready_at > sim.tick, "1d12 and CON less: %d of %d" % [stone.hp, stone.max_hp])
	sim.hurt(stone, 10, false)
	t.check(Kindred.left(stone, "endure") == 2, "one reaction in a round")
	stone.reaction_ready_at = 0
	stone.hp = stone.max_hp
	_dice(sim, [12])
	sim.hurt(stone, 6, false)
	t.check(stone.hp == stone.max_hp, "a wound may come to nothing")
	# The storm answers from up to eighteen metres.
	var storm: Actor = sim.actors[FRIEND]
	_put(sim, FRIEND, FREE + Vector3(0, 0, 1.2))
	_put(sim, GUARD, FREE + Vector3(1.0, 0, 1.2))
	_gift(sim, "thunder", 0, Vector3.ZERO, FRIEND)
	var hp := guard.hp
	_dice(sim, [15, 15, 3, 7])
	stone.reaction_ready_at = sim.tick + 1000 # the shield of the other fighter stays down
	storm.kin_ready = true
	sim.Blows.strike(sim, guard, storm, "Удар стража", 1, 8, 3, false)
	var clap := _one(sim, "thunderclap")
	t.check(not clap.is_empty() and guard.hp == hp - int(clap["damage"]) and Kindred.left(storm, "thunder") == 2, "thunder for a wound: %s" % clap)
	storm.reaction_ready_at = 0
	hp = guard.hp
	_dice(sim, [2, 2])
	sim.Blows.strike(sim, guard, storm, "Удар стража", 1, 8, 3, false)
	t.check(guard.hp == hp and Kindred.left(storm, "thunder") == 2, "a miss is not answered")
	_done(sim)
	t.groups_done += 1


func _goliath_large() -> void:
	var sim: Match = await _folk([["fighter", "goliath:cloud"], ["fighter", "human:skilled"]], 9.0)
	var hero: Actor = sim.actors[HERO]
	var before := hero.position
	t.check(_gift(sim, "jaunt", 0, FREE + Vector3(0, 0, -6)) == "" and hero.position.distance_to(before) > 5.0, "through the clouds")
	_fresh(sim)
	t.check(_gift(sim, "jaunt", 0, hero.position + Vector3(0, 0, -20)).contains("Облачный прыжок — не дальше 9 м"), "nine metres at most")
	t.check(Kindred.left(hero, "jaunt") == 2, "three times a day")
	# There has to be room.
	_put(sim, HERO, FREE)
	_put(sim, FRIEND, FREE + Vector3(0.85, 0, 0))
	await t.physics_frame
	_fresh(sim)
	t.check(_gift(sim, "large") == "Здесь не вырасти: мало места" and hero.large_until == 0 and Kindred.left(hero, "large") == 1, "no room beside a friend")
	_put(sim, FRIEND, FREE + Vector3(-4, 0, 0))
	await t.physics_frame
	_fresh(sim)
	t.check(_gift(sim, "large") == "" and hero.radius == 0.6 and is_equal_approx(hero.base_speed, C.WALK_SPEED * 1.5), "large: %.2f m/s" % hero.base_speed)
	_dice(sim, [3, 16])
	t.check(Powers.check(sim, hero, "athletics", 15)["face"] == 16, "advantage on Strength checks")
	_dice(sim, [3, 16])
	t.check(Powers.check(sim, hero, "stealth", 15)["face"] == 3, "and on no others")
	_steps(sim, 1)
	t.check(sim.bodies()[0]["large"] == hero.large_until, "everybody sees the size")
	_fresh(sim)
	t.check(_gift(sim, "large") == "" and hero.radius == 0.4 and is_equal_approx(hero.tall, 2.2), "shrinks back at will")
	_fresh(sim)
	t.check(_gift(sim, "large") == "Дар исчерпан: его вернёт долгий отдых", "once a day")
	hero.kin_used = {}
	_gift(sim, "large")
	sim.tick = hero.large_until
	Kindred.upkeep(sim, hero)
	t.check(hero.radius == 0.4 and hero.large_until == 0, "ten minutes and back")
	_done(sim)
	t.groups_done += 1


func _halfling() -> void:
	var sim: Match = await _folk([["fighter", "halfling"], ["fighter", "human:skilled"]], 1.2)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	_dice(sim, [1, 17, 4])
	sim.command(HERO, "attack", {"target": GUARD})
	var events := sim.take_events()
	t.check(_of(events, "luck").size() == 1 and _of(events, "attack")[0]["data"]["face"] == 17, "a one is thrown again")
	_dice(sim, [1, 1])
	t.check(Powers.check(sim, hero, "athletics", 15)["face"] == 1, "the second one stays")
	_dice(sim, [1, 9, 12])
	t.check(Kindred.d20(sim, hero, true, false) == 12, "with advantage one die is thrown again: 1 and 9, then 12")
	_dice(sim, [1, 9, 12])
	t.check(Kindred.d20(sim, hero, false, true) == 9, "with disadvantage too")
	_dice(sim, [1])
	t.check(Kindred.d20(sim, sim.actors[FRIEND], false, false) == 1, "a human has no such luck")
	_dice(sim, [4, 15])
	t.check(Powers.save(sim, hero, "wis", 15, 0, false, false, "frightened")["face"] == 15, "brave")
	# Straight through the guard, and never left standing in it.
	_put(sim, GUARD, FREE + Vector3(1.6, 0, 0), FREE)
	_put(sim, HERO, FREE)
	await t.physics_frame
	guard.attack_ready_at = 1 << 30
	_drive(sim, HERO, Vector2(1, 0), 30)
	t.check(hero.position.x > FREE.x + 2.4, "between the legs to x=%.2f" % hero.position.x)
	_put(sim, HERO, guard.position + Vector3(-0.1, 0, 0))
	await t.physics_frame
	for i in 40:
		sim.set_input(HERO, Vector2.ZERO, 0.0, false)
		_steps(sim, 1)
	t.check(hero.flat_distance(guard.position) > hero.radius + guard.radius - 0.05, "steps out at once: %.2f" % hero.flat_distance(guard.position))
	_put(sim, FRIEND, FREE + Vector3(-3, 0, 0))
	await t.physics_frame
	var friend: Actor = sim.actors[FRIEND]
	_drive(sim, FRIEND, Vector2(1, 0), 60)
	_put(sim, FRIEND, FREE)
	_put(sim, GUARD, FREE + Vector3(1.0, 0, 0))
	await t.physics_frame
	_drive(sim, FRIEND, Vector2(1, 0), 30)
	t.check(friend.position.x < FREE.x + 0.5, "a human is stopped by a guard: %.2f" % friend.position.x)
	# Behind somebody's back.
	_put(sim, GUARD, FREE + Vector3(6, 0, 0), FREE)
	_put(sim, FRIEND, FREE + Vector3(1.0, 0, 0))
	_put(sim, HERO, FREE)
	await t.physics_frame
	_fresh(sim)
	_dice(sim, [18])
	t.check(_gift(sim, "hide") == "" and hero.hidden > 0, "hides behind a friend")
	hero.hidden = 0
	_put(sim, FRIEND, FREE + Vector3(1.0, 0, 2.0))
	_fresh(sim)
	t.check(_gift(sim, "hide").begins_with("Вас видят"), "but not in the open")
	_done(sim)
	t.groups_done += 1


func _orc() -> void:
	var sim: Match = await _folk([["fighter", "orc"]], 6.0)
	var hero: Actor = sim.actors[HERO]
	t.check(_gift(sim, "rush") == "" and hero.temp_hp == 3 and hero.dash_until > sim.tick, "a rush with three temporary HP")
	hero.temp_hp = 8
	_fresh(sim)
	t.check(_gift(sim, "rush") == "" and hero.temp_hp == 8, "a better buffer stays")
	_fresh(sim)
	_gift(sim, "rush")
	_fresh(sim)
	t.check(_gift(sim, "rush") == "Дар исчерпан: его вернёт короткий отдых", "three times")
	sim.Rest.gives(sim)
	t.check(Kindred.left(hero, "rush") == 3, "a short rest brings it back")
	hero.temp_hp = 0
	hero.hp = 7
	sim.hurt(hero, 7, false)
	t.check(hero.hp == 1 and not hero.dying and not _one(sim, "relentless").is_empty(), "stands where others fall")
	sim.hurt(hero, 5, false)
	t.check(hero.hp == 0 and hero.dying, "but only once")
	_done(sim)
	sim = await _folk([["wizard", "orc"]], 6.0)
	hero = sim.actors[HERO]
	hero.hp = 4
	sim.hurt(hero, 4 + hero.max_hp, false)
	t.check(hero.dead, "killed outright is killed")
	_done(sim)
	t.groups_done += 1


func _infernal() -> void:
	var sim: Match = await _folk([["fighter", "tiefling:infernal"], ["wizard", "tiefling:infernal"]], 6.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	t.check(Powers.soak(sim, hero, 9, "fire") == 4, "half of fire")
	_dice(sim, [12, 5, 6])
	t.check(_gift(sim, "fire_bolt", GUARD) == "", "a bolt of fire from a fighter")
	var blow := _one(sim, "attack")
	t.check(blow["bonus"] == 3 + Kin.wits(hero.stats["abilities"]) and blow["damage"] == 11, "with the best of the three minds: %s" % blow)
	t.check(hero.attack_ready_at == sim.tick + 2 * C.SWORD_INTERVAL, "a whole action: both blows")
	_fresh(sim)
	_put(sim, HERO, C.ROPE_POINT + Vector3(-4, 0, 0))
	await t.physics_frame
	_dice(sim, [18, 9, 9])
	sim.actors[HERO].face_towards(C.ROPE_POINT)
	t.check(_gift(sim, "fire_bolt", 0, C.ROPE_POINT) == "" and sim.cargo != "intact", "and the rope burns through")
	# Rebuke: free first, then with a slot, if there are any.
	_put(sim, HERO, FREE)
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0))
	_fresh(sim)
	t.check(_gift(sim, "retort") == "" and hero.kin_ready, "the rebuke is ready")
	var hp := guard.hp
	_dice(sim, [15, 4, 6, 7, 2])
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	t.check(guard.hp == hp - 13 and Kindred.left(hero, "retort") == 0 and not hero.kin_ready, "2d10 of fire back: %d" % (hp - guard.hp))
	t.check(_gift(sim, "retort") == "Дар исчерпан: его вернёт долгий отдых", "a fighter has nothing more")
	var wizard: Actor = sim.actors[FRIEND]
	wizard.kin_used["retort"] = 1
	var said := _gift(sim, "retort", 0, Vector3.ZERO, FRIEND)
	t.check(said == "" and wizard.kin_ready, "a wizard goes on with slots: %s" % said)
	wizard.react = "off"
	_put(sim, GUARD, wizard.position + Vector3(1.0, 0, 0))
	hero.reaction_ready_at = sim.tick + 1000
	hp = guard.hp
	var slots: Array = wizard.slots.duplicate()
	_dice(sim, [15, 4, 6, 7, 2])
	sim.Blows.strike(sim, guard, wizard, "Удар стража", 1, 8, 3, false)
	t.check(wizard.slots[0] == slots[0] - 1 and guard.hp == hp - 13, "a slot of the first circle: %s" % [wizard.slots])
	_done(sim)
	t.groups_done += 1


func _abyssal() -> void:
	var sim: Match = await _folk([["bard", "tiefling:abyssal"]], 6.0)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	var keeper := Powers.soak(sim, hero, 9, "poison")
	t.check(keeper == 4, "half of poison")
	guard.stats = guard.stats.duplicate(true)
	guard.stats.erase("immune")
	guard.stats.erase("resist")
	_dice(sim, [12, 5, 6])
	t.check(_gift(sim, "spray", GUARD) == "" and _one(sim, "attack")["damage"] == 11, "a spray of poison")
	_fresh(sim)
	var slots: Array = hero.slots.duplicate()
	_dice(sim, [12, 5, 6])
	t.check(_gift(sim, "sickness", GUARD) == "" and guard.has("poisoned") and hero.slots == slots, "a ray that sickens, free")
	_fresh(sim)
	_dice(sim, [12, 5, 6])
	t.check(_gift(sim, "sickness", GUARD) == "" and hero.slots[0] == slots[0] - 1, "then with a slot")
	_fresh(sim)
	_dice(sim, [3])
	if guard.stats.get("type", "") == "humanoid":
		t.check(_gift(sim, "hold", GUARD) == "" and guard.has("paralyzed") and hero.conc["targets"] == [GUARD], "hold person")
	else:
		t.check(_gift(sim, "hold", GUARD).contains("не человек"), "a golem is nobody to hold")
		var man := _second(sim, FREE + Vector3(5, 0, 1.5))
		_second(sim, FREE + Vector3(5, 0, 3.0), "lookout", 105)
		await t.physics_frame
		_fresh(sim)
		_dice(sim, [3, 3])
		t.check(_gift(sim, "hold", LOOKOUT) == "" and man.has("paralyzed") and hero.conc["targets"] == [LOOKOUT], "one only, from a gift of circle II: %s" % [hero.conc.get("targets")])
	t.check(_gift(sim, "spray", 0) != "", "somebody has to be aimed at")
	_done(sim)
	t.groups_done += 1


func _chthonic() -> void:
	var sim: Match = await _folk([["priest", "tiefling:chthonic"]], 1.2)
	var hero: Actor = sim.actors[HERO]
	var guard: Actor = sim.actors[GUARD]
	guard.stats = guard.stats.duplicate(true)
	guard.stats.erase("immune")
	guard.stats.erase("resist")
	guard.hp = 100
	_dice(sim, [12, 5, 6])
	t.check(_gift(sim, "touch", GUARD) == "" and guard.hp == 89, "a chill touch")
	t.check(Powers.heal(sim, guard, 10) == 0, "whoever is touched does not mend")
	guard.chilled_until = 0
	t.check(Powers.heal(sim, guard, 10) == 10, "until it wears off")
	_fresh(sim)
	_put(sim, GUARD, FREE + Vector3(5, 0, 0))
	t.check(_gift(sim, "touch", GUARD) == "Нужно коснуться: подойдите вплотную", "an arm's length")
	_dice(sim, [3, 4])
	t.check(_gift(sim, "vigor") == "" and hero.temp_hp == 11, "false life")
	_fresh(sim)
	hero.temp_hp = 20
	var slots: Array = hero.slots.duplicate()
	t.check(_gift(sim, "vigor") == "Прежние временные HP не хуже" and hero.slots == slots, "is not cast in vain")
	hero.temp_hp = 0
	# Ray of Enfeeblement: disadvantage and 1d8 less, a new save every round.
	_dice(sim, [2])
	t.check(_gift(sim, "enfeeble", GUARD) == "" and Kindred.enfeebled(sim, guard), "the strength runs out")
	_put(sim, GUARD, FREE + Vector3(1.2, 0, 0), FREE)
	hero.react = "off"
	_dice(sim, [17, 14, 6, 2, 20]) # the last one keeps the concentration
	sim.take_events()
	sim.Blows.strike(sim, guard, hero, "Удар стража", 1, 8, 3, false)
	var blow := _one(sim, "attack")
	t.check(blow["dis"] and blow["face"] == 14 and (not blow["hit"] or blow["damage"] == 7), "worse and weaker: %s" % blow)
	hero.conc["next"] = sim.tick
	_dice(sim, [20])
	Kindred.upkeep(sim, hero)
	t.check(hero.conc.is_empty() and not Kindred.enfeebled(sim, guard), "and comes back with a save: %s %s" % [hero.conc, sim.take_events()])
	_fresh(sim)
	hero.kin_used = {}
	_dice(sim, [20])
	guard.sapped_until = 0
	t.check(_gift(sim, "enfeeble", GUARD) == "" and hero.conc.is_empty() and guard.sapped_until > sim.tick, "a save still spoils the next blow: %s %s" % [hero.conc, sim.take_events()])
	_done(sim)
	t.groups_done += 1


func _dragonborn() -> void:
	for line: String in ["red", "blue", "white", "black", "green"]:
		var sim: Match = await _folk([["fighter", "dragonborn:" + line], ["wizard", "human:skilled"]], 3.0)
		var hero: Actor = sim.actors[HERO]
		var guard: Actor = sim.actors[GUARD]
		guard.stats = guard.stats.duplicate(true)
		for field: String in ["immune", "resist", "vulnerable"]:
			guard.stats.erase(field)
		var element: String = Kin.BREATHS[line]
		t.check(Powers.soak(sim, hero, 9, element) == 4, "%s: half of its own element" % line)
		_put(sim, FRIEND, FREE + Vector3(2.5, 0, 0.8))
		await t.physics_frame
		var hp := guard.hp
		var said := ""
		_dice(sim, [7, 8, 2])
		t.check(_gift(sim, "cone") == "" and guard.hp == hp - 15 and sim.actors[FRIEND].hp == sim.actors[FRIEND].max_hp, "%s: 2d10 to a foe, friends are spared: %d %s" % [line, hp - guard.hp, sim.take_events()])
		t.check(hero.attack_ready_at == sim.tick + C.SWORD_INTERVAL, "%s: instead of one blow" % line)
		if line == "red":
			_put(sim, GUARD, FREE + Vector3(8, 0, 0))
			_fresh(sim)
			_dice(sim, [7, 8, 19])
			said = _gift(sim, "cone")
			t.check(said == "" and guard.hp == hp - 15, "a cone is 4.5 m: %s %d" % [said, hp - guard.hp])
			_fresh(sim)
			_dice(sim, [7, 8, 20])
			t.check(_gift(sim, "line") == "" and guard.hp == hp - 15 - 7, "a stripe is 9 m, a save halves it")
			_fresh(sim)
			t.check(_gift(sim, "line") == "Дар исчерпан: его вернёт долгий отдых" and _gift(sim, "cone") == "Дар исчерпан: его вернёт долгий отдых", "both shapes drink from one well")
			sim.friendly_fire = true
			hero.kin_used = {}
			_dice(sim, [7, 8, 2, 2])
			sim.actors[FRIEND].inspiration = false
			t.check(_gift(sim, "cone") == "" and sim.actors[FRIEND].hp < sim.actors[FRIEND].max_hp, "with friendly fire on it burns friends")
		_done(sim)
	t.groups_done += 1


## After the free casting whoever has slots pays with them, and the slot is locked as for any spell.
func _slots_after() -> void:
	var sim: Match = await _folk([["wizard", "elf:high"], ["warlock", "elf:drow"]], 9.0)
	var hero: Actor = sim.actors[HERO]
	var slots: Array = hero.slots.duplicate()
	t.check(_gift(sim, "step", 0, FREE + Vector3(2, 0, 0)) == "" and hero.slots == slots and hero.slot_lock_until <= sim.tick, "free: no slot and no lock")
	_fresh(sim)
	t.check(_gift(sim, "step", 0, FREE) == "" and hero.slots[1] == slots[1] - 1 and hero.slot_lock_until > sim.tick, "then a slot of the second circle")
	hero.bonus_ready_at = 0
	t.check(_gift(sim, "step", 0, FREE + Vector3(2, 0, 0)).begins_with("Дар уже использован, а ячейку только что"), "which is locked for a while")
	var warlock: Actor = sim.actors[FRIEND]
	t.check(_gift(sim, "darkness", 0, FREE + Vector3(2, 1, 0), FRIEND) == "" and warlock.slots[2] == 2, "the darkness of a drow keeps the pact slots")
	_fresh(sim, FRIEND)
	t.check(_gift(sim, "darkness", 0, FREE + Vector3(2, 1, 0), FRIEND) == "" and warlock.slots[2] == 1, "until it does not")
	# The server takes nothing on trust.
	t.check(_gift(sim, "нет такого") != "" and sim.command(HERO, "kin", {}) != "", "an unknown gift")
	t.check(sim.command(GUARD, "kin", {"id": "step"}) != "", "a monster has none")
	hero.hp = 0
	hero.dying = true
	t.check(_gift(sim, "step", 0, FREE) != "", "the fallen use none")
	_done(sim)
	t.groups_done += 1


## A druid in a beast's skin has the body of the beast and none of the traits.
func _under_the_hide() -> void:
	var sim: Match = await _folk([["druid", "goliath:stone"], ["druid", "tiefling:infernal"]], 9.0)
	var hero: Actor = sim.actors[HERO]
	_gift(sim, "large")
	t.check(hero.radius == 0.6, "grown")
	_fresh(sim)
	hero.shape = "wolf"
	var said := _skill(sim, HERO, 1)
	t.check(said == "" and hero.form == "wolf" and hero.large_until == 0 and is_equal_approx(hero.tall, float(Forms.ALL["wolf"]["height"])), "a wolf is a wolf: %s" % said)
	t.check(is_equal_approx(hero.base_speed, C.WALK_SPEED * float(Forms.ALL["wolf"]["speed"])), "with the legs of a wolf")
	_fresh(sim)
	t.check(_gift(sim, "endure") == "В чужой шкуре дары вида спят", "the gifts sleep")
	var devil: Actor = sim.actors[FRIEND]
	devil.wear("cat")
	t.check(Powers.soak(sim, devil, 9, "fire") == 9, "and so does the blood")
	devil.wear("")
	t.check(Powers.soak(sim, devil, 9, "fire") == 4, "until the hero is back")
	hero.wear("")
	t.check(is_equal_approx(hero.tall, 2.2) and is_equal_approx(hero.base_speed, C.WALK_SPEED * 7.0 / 6.0), "a goliath again")
	_done(sim)
	t.groups_done += 1


## Saves, the checkpoint and a repeated scene keep the species; an old save has none.
func _kept() -> void:
	var sim: Match = await _folk([["fighter", "goliath:frost"], ["bard", "gnome:rock"]], 6.0)
	var hero: Actor = sim.actors[HERO]
	_gift(sim, "large")
	t.check(hero.radius == 0.6, "grown before the save: %.2f" % hero.radius)
	_gift(sim, "chill")
	hero.kin_used["chill"] = 1
	_gift(sim, "toy", 0, Vector3.ZERO, FRIEND)
	var data: Dictionary = bytes_to_var(var_to_bytes(Save.capture(sim)))
	var other: Match = await _party([])
	other.load_state(data)
	var copy: Actor = other.actors[HERO]
	t.check(copy.kin == "goliath" and copy.line == "frost" and copy.kin_ready and Kindred.left(copy, "chill") == 2, "species and spent gifts are saved")
	t.check(copy.radius == 0.6 and is_equal_approx(copy.tall, 2.86) and is_equal_approx(copy.base_speed, hero.base_speed), "and the size: %.2f" % copy.tall)
	t.check(other.toys.size() == 1 and other.actors[FRIEND].tall < 1.2, "and the boxes")
	for body: Dictionary in data["bodies"]:
		body.erase("origin")
		if body.has("fields"):
			for field: String in ["kin_used", "kin_ready", "large_until", "savage_at", "tremor_until", "chilled_until", "mirage"]:
				(body["fields"] as Dictionary).erase(field)
	other.load_state(data)
	copy = other.actors[HERO]
	t.check(copy.kin == "" and is_equal_approx(copy.tall, Forms.TALL), "a save from before the species: a human body without traits")
	_done(other)
	sim.reset("lobby")
	t.check(sim.actors[HERO].kin == "goliath" and sim.actors[FRIEND].line == "rock" and sim.toys.is_empty(), "a new scene keeps the species and clears the boxes")
	_done(sim)
	t.groups_done += 1
