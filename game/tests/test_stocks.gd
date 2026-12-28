extends RefCounted
## What a hero spends, core/stocks.gd: the numbers the owner has played with, what a short rest gives back of them through
## the server's own rest, and that the checkpoint forgets none of it.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Stocks := preload("res://core/stocks.gd")
const Match := preload("res://sim/match.gd")
const Actor := preload("res://sim/actor.gd")
const Gear := preload("res://sim/gear.gd")
const Save := preload("res://sim/save.gd")

## Of everybody and of each class: [after a long rest, after a short one when all was spent, after another one].
const COMMON := {"potions": [2, 0, 0], "hit_dice": [5, 0, 0], "sealed": [false, true, true], "prayed": [false, true, true]}
const KNOWN := {
	"fighter": {"winds": [3, 1, 2], "surges": [1, 1, 1]},
	"barbarian": {"rages": [3, 1, 2], "hatchets": [4, 4, 4]},
	"rogue": {"arrows": [100, 0, 0]},
	"monk": {"poise": [5, 5, 5], "renewed": [false, true, true], "daggers": [5, 5, 5]},
	"wizard": {"slots": [[4, 3, 2], [0, 0, 1], [0, 0, 1]], "recovered": [false, true, true]},
	"priest": {"slots": [[4, 3, 2], [0, 0, 0], [0, 0, 0]], "sparks": [2, 1, 2]},
	"bard": {"slots": [[4, 3, 2], [0, 0, 0], [0, 0, 0]], "verses": [4, 4, 4]},
	"druid": {"slots": [[4, 3, 2], [0, 0, 0], [0, 0, 0]], "shapes": [2, 1, 2]},
	"paladin": {"slots": [[4, 2, 0], [0, 0, 0], [0, 0, 0]], "sparks": [2, 1, 2], "lay": [25, 0, 0],
		"smite_free": [true, false, false], "steed_free": [true, false, false], "steed_gift": [false, true, true]},
	"ranger": {"slots": [[4, 2, 0], [0, 0, 0], [0, 0, 0]], "arrows": [100, 0, 0], "marks": [2, 0, 0], "prey_used": [false, false, false]},
	"sorcerer": {"slots": [[4, 3, 2], [0, 0, 0], [0, 0, 0]], "points": [5, 2, 2], "restored": [false, true, true], "innates": [2, 0, 0]},
	"warlock": {"slots": [[0, 0, 2], [0, 0, 2], [0, 0, 2]], "cunning": [false, true, true]},
}
## What of it is another number in the new way of fighting.
const NEW_WAY := {"rogue": {"arrows": [20, 0, 0]}, "ranger": {"arrows": [20, 0, 0]}}
## What the mission writes itself, and what begins anew at the checkpoint: a new field of a body has to find its place.
const BODY := ["hp", "dead", "captured", "dying", "stable", "tally"]
const ANEW := ["seat", "recall", "max_hp", "yaw", "attack_ready_at", "dodge_ready_at", "dodge_until", "dodge_dir", "windup_until", "windup_target",
	"channel_until", "channel_kind", "mercy", "order", "prone", "stands_at", "steady_until", "block_side", "riposte", "riposte_until", "block_at", "block_ready_at", "rolled_at", "fresh_at", "winded",
	"open_until", "loud_until", "hand_at", "stroke", "sapped_until", "sap_at", "will_used", "daze_at", "next_death_save", "bonus_ready_at", "reaction_ready_at", "hands_at", "blows", "blows_until", "shoved",
	"extra_until", "slot_lock_until", "surge_swings", "surge_until", "shield_until", "sneak_ready_at", "vex_target", "vex_until", "hidden", "hide_serial",
	"conc", "dash_until", "dash_short", "disengage_until", "eluding_until", "aided_by", "aided_until", "slow_until", "falling_until", "grappling", "grappled_by", "escape_at", "wrest_off", "deed", "wrest_spurred", "ailments",
	"temp_hp", "clock", "rage_until", "rage_ends", "reckless_until", "frenzy_at", "cleave_at", "flee_until", "flee_to", "form", "form_until",
	"claw_at", "trip_at", "stray", "lit_until", "stunning", "stun_at", "flurry", "combo", "patient_until", "shaken_until", "smiting", "blade_until",
	"sense_until", "searing", "prey_at", "snaring", "nick_at", "offhand", "owner_id", "quarry", "goal", "circle", "rider", "helping_until",
	"struck_by", "risen", "mount", "eyes_until", "stride_until", "haste_until", "haste_by", "haste_next", "heels_until", "died_at", "lamed_until",
	"trodden", "innate_until", "craft", "rite", "beams", "forged", "dooming", "doom_at", "large_until", "savage_at", "tremor_until",
	"chilled_until", "mirage", "ablaze", "pinned_until", "away_until", "feathered", "leaping"]
const WORDS := ["full", "rest", "once", "new"]
const PARTIES := [["fighter", "barbarian", "rogue", "monk"], ["wizard", "priest", "bard", "druid"], ["paladin", "ranger", "sorcerer", "warlock"]]

var t: SceneTree


func run(tree: SceneTree) -> void:
	t = tree
	_table()
	_words()
	_lists()
	for party: Array in PARTIES:
		await _rests(party)
	await _twice()
	t.groups_done += 1


func _party(kinds: Array) -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	for i in kinds.size():
		sim.add_hero(i + 1, kinds[i])
	await t.physics_frame
	await t.physics_frame
	return sim


## All spent and every mark set: once marks stay down when asked, so that what they guard may still come.
func _spend(hero: Actor) -> void:
	var guards: Array = Stocks.of(hero.kind).values().map(func(line: Dictionary) -> String: return line.get("once", ""))
	for field: String in Stocks.of(hero.kind):
		var most: Variant = Stocks.full(hero.kind, field)
		hero.set(field, field not in guards and not most if most is bool else [0, 0, 0] if most is Array else 0)


func _table() -> void:
	t.check(Stocks.ALL.keys().all(func(kind: String) -> bool: return C.HEROES.has(kind)) and Stocks.ALL.size() == C.HEROES.size(), "every class has its lines")
	var bare := Actor.new()
	for kind: String in Stocks.ALL:
		var lines := Stocks.of(kind)
		t.check(lines.size() == Stocks.EVERYBODY.size() + Stocks.ALL[kind].size(), "%s: no line twice" % kind)
		t.check((kind in C.CASTERS) == (Stocks.slots_of(kind) != [0, 0, 0]), "%s: slots for those who cast" % kind)
		for field: String in lines:
			var line: Dictionary = lines[field]
			var label := "%s %s" % [kind, field]
			t.check(line.keys().all(func(word: String) -> bool: return word in WORDS) and line.has("full"), "%s: only the words the server knows" % label)
			t.check(typeof(bare.get(field)) == typeof(line["full"]), "%s: a field of a body, of the same sort" % label)
			t.check(not line.has("once") or lines.get(line["once"], {}).get("full", null) == false, "%s: its mark is a line too" % label)
			t.check(field != "slots" or not line.has("new"), "%s: the slots do not depend on the way of fighting" % label)
	bare._capsule.free() # it gets it as a child only in a scene
	bare.free()
	Stocks.slots_of("wizard")[0] = 9
	t.check(Stocks.slots_of("wizard") == [4, 3, 2] and Stocks.full("bard", "slots") == [4, 3, 2], "nobody spends out of the table itself")
	t.groups_done += 1


## A line may say something else for the new way of fighting; whatever it leaves out is as before.
func _words() -> void:
	var line := {"full": 100, "rest": 5, "new": {"full": 20}}
	t.check(Stocks.says(line, "full", Combat.OLD) == 100 and Stocks.says(line, "full", Combat.NEW) == 20, "another number in the new way only")
	t.check(Stocks.says(line, "rest", Combat.NEW) == 5 and Stocks.says(line, "once", Combat.NEW) == null, "the rest of the line is the same")
	for case: Array in [[[4, 3, 0], [4, 3, 1]], [[4, 0, 2], [4, 1, 2]], [[2, 2, 2], [3, 3, 2]], [[0, 3, 2], [3, 3, 2]], [[3, 3, 2], [4, 3, 2]], [[4, 3, 2], [4, 3, 2]]]:
		t.check(Stocks.rested("wizard", "slots", case[0]) == case[1], "three circles, the highest first: %s gives %s" % [case[0], Stocks.rested("wizard", "slots", case[0])])
	t.check(Stocks.rested("fighter", "winds", 3) == 3 and Stocks.rested("sorcerer", "points", 4) == 5, "never above the full")
	t.groups_done += 1


## Every saved field of a body is either brought back by the checkpoint or left out on purpose.
func _lists() -> void:
	var lists: Array = [Stocks.fields(), Save.CHECKPOINT_FIELDS, BODY, ANEW]
	for field: String in Save.ACTOR_FIELDS:
		var found := lists.filter(func(list: Array) -> bool: return field in list).size()
		t.check(found == 1, "%s: the checkpoint has to know what to do with it, once: %d" % [field, found])
	var stale: Array = lists.reduce(func(all: Array, list: Array) -> Array: return all + list, []).filter(func(field: String) -> bool: return field not in Save.ACTOR_FIELDS)
	t.check(stale.is_empty(), "nothing is remembered that a body does not have: %s" % [stale])
	t.groups_done += 1


func _rests(party: Array) -> void:
	for combat: String in [Combat.OLD, Combat.NEW]:
		var sim := await _party(party)
		for hero: Actor in sim._heroes():
			_spend(hero)
		if combat == Combat.NEW: # chosen in the room, after everybody has come: they get what this way gives
			sim.game_master("combat", {"value": combat})
			_compare(sim, 0, "the other way is chosen")
		sim.game_master("start", {"scene": "mission"})
		for hero: Actor in sim._heroes():
			hero.refill(combat)
		_compare(sim, 0, combat + ", whole")
		sim._heroes().map(_spend)
		sim.Rest.gives(sim)
		_compare(sim, 1, combat + ", rested")
		sim.Rest.gives(sim)
		_compare(sim, 2, combat + ", rested again")
		# To the checkpoint with so much, away with nothing, back.
		var had := {}
		for hero: Actor in sim._heroes():
			for field: String in Stocks.of(hero.kind):
				var most: Variant = Stocks.full(hero.kind, field)
				hero.set(field, not most if most is bool else most.map(func(n: int) -> int: return maxi(n - 1, 0)) if most is Array else most - 1)
			had[hero.id] = Save._take(hero, Stocks.of(hero.kind).keys())
		sim.game_master("countdown", {})
		for hero: Actor in sim._heroes():
			hero.refill(combat)
			hero.potions = 0
		t.check(sim.game_master("checkpoint", {}) == "", "back to the checkpoint")
		for hero: Actor in sim._heroes():
			t.check(Save._take(hero, Stocks.of(hero.kind).keys()) == had[hero.id], "%s, %s: as much as there was at the checkpoint" % [combat, hero.kind])
		sim.get_parent().queue_free()


## The checkpoint may be gone back to again and again: what is spent, drunk and used up in between stays out of it.
func _twice() -> void:
	for combat: String in [Combat.OLD, Combat.NEW]:
		var sim := await _party(["wizard", "ranger"])
		sim.game_master("combat", {"value": combat})
		sim.game_master("start", {"scene": "mission"})
		for hero: Actor in sim._heroes():
			hero.kin_used = {"breath": 1}
			hero.brews = {"heroism": sim.tick + 9000}
			hero.tally["failures"] = 1
		var id: int = Gear.add(sim, "potion_greater", 1, Vector3.ZERO, 3)["id"]
		sim.game_master("countdown", {})
		var point := var_to_bytes(sim.mission.checkpoint)
		for time in range(1, 4):
			t.check(sim.game_master("checkpoint", {}) == "" and var_to_bytes(sim.mission.checkpoint) == point, "%s, return %d: the checkpoint is as it was written" % [combat, time])
			t.check(sim.things[id]["n"] == 3, "%s, return %d: the potions are three again" % [combat, time])
			for hero: Actor in sim._heroes():
				t.check(hero.kin_used == {"breath": 1} and hero.brews.has("heroism") and hero.tally["failures"] == 1,
					"%s, %s, return %d: the gifts and the brews are back: %s %s %s" % [combat, hero.kind, time, hero.kin_used, hero.brews, hero.tally])
				hero.kin_used["breath"] = 3
				hero.brews.clear()
				hero.tally["failures"] = 2
				hero.slots[0] = 0
			sim.things[id]["n"] = 1
		sim.get_parent().queue_free()
	t.groups_done += 1


func _compare(sim: Match, column: int, label: String) -> void:
	for hero: Actor in sim._heroes():
		var known: Dictionary = COMMON.merged(KNOWN[hero.kind]).merged(NEW_WAY.get(hero.kind, {}) if sim.combat == Combat.NEW else {}, true)
		t.check(known.size() == Stocks.of(hero.kind).size(), "%s: every line is checked here" % hero.kind)
		for field: String in known:
			t.check(hero.get(field) == known[field][column], "%s, %s: %s is %s, not %s" % [label, hero.kind, field, hero.get(field), known[field][column]])
