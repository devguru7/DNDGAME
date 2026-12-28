extends "res://tests/test_answers.gd"
## A hero who meets blows by the dice in the new way (sim/guard.gd): every kind of blow of a foe is a throw against his armor and
## Ways.DICE_GUARD, the way is settled when the arm goes up, a block, a roll and the answers of R still work, and a wave is the same as ever.

const Block := preload("res://sim/block.gd")
const Guard := preload("res://sim/guard.gd")
const Ways := preload("res://core/ways.gd")
const HandView := preload("res://view/hand_view.gd")

const MORE := 5 # for the armor of 13
const PLUS := {"": 5, "arrow": 5, "chase": 5}


func run(tree: SceneTree) -> void:
	t = tree
	await _faces()
	await _settled()
	await _saved_by_hand()
	await _asked_too()
	await _places()


func _ready_for(cls: String) -> Match:
	var sim := await _scene(cls)
	sim.actors[1].asks = false
	sim.actors[1].react = "off"
	sim.actors[1].stats = sim.actors[1].stats.duplicate(true)
	sim.actors[1].stats["ac"] = 13
	sim.command(1, "ways", {"sort": "guard", "way": "dice"})
	return sim


func _blow(events: Array[Dictionary]) -> Dictionary:
	var those := _of(events, "attack")
	return {} if those.is_empty() else those[0]["data"]


## Every face against the armor, for a sword, an arrow and a blow at whoever leaves; the whole damage or nothing.
func _faces() -> void:
	var sim := await _ready_for("fighter")
	for blow: String in PLUS:
		var needs: int = 13 + MORE - PLUS[blow]
		for face: int in [1, needs - 1, needs, 19, 20]:
			var begun := _begin(sim, blow)
			var told := _blow(_comes(sim, begun, blow, [face, 4, 4, 4, 4]))
			var hits := face >= needs
			t.check(told.get("face", 0) == face and told["ac"] == 13 + MORE and told["guard"] == MORE and told["hit"] == hits and told["crit"] == (face == 20) and not told.has("chance"), "'%s', %d: %s" % [blow, face, told])
			t.check((sim.actors[1].hp < 200) == hits and (not hits or told["damage"] == 200 - sim.actors[1].hp), "'%s', %d: the wound is whole: %d" % [blow, face, sim.actors[1].hp])
	for ac: int in {13: 5, 14: 5, 15: 4, 16: 4, 18: 4, 21: 4}:
		sim.actors[1].stats["ac"] = ac
		var other_armor := _blow(_comes(sim, _begin(sim, ""), "", [2, 4, 4, 4]))
		t.check(other_armor["guard"] == {13: 5, 14: 5, 15: 4, 16: 4, 18: 4, 21: 4}[ac] and other_armor["ac"] == ac + other_armor["guard"], "%d: %s" % [ac, other_armor])
	sim.actors[1].stats["ac"] = 13
	# Both dice of a disadvantage.
	var hard := _begin(sim, "")
	sim.actors[GUARD].sapped_until = sim.tick + 500
	var worse := _blow(_comes(sim, hard, "", [20, 2, 4, 4]))
	t.check(worse["face"] == 2 and worse["dis"] and not worse["hit"], "disadvantage: %s" % worse)
	sim.actors[GUARD].sapped_until = 0
	# The other hero has not chosen it.
	var other := _blow(_comes(sim, _begin(sim, "friend"), "friend"))
	t.check(other.get("target", 0) == FRIEND and other.has("chance") and not other.has("face"), "a friend beside meets it by hand: %s" % other)
	_done(sim)
	t.groups_done += 1


## What is chosen while the arm is up is for the next blow.
func _settled() -> void:
	var sim := await _ready_for("fighter")
	for blow: String in ["", "arrow"]:
		for way: String in Ways.NAMES:
			sim.command(1, "ways", {"sort": "guard", "way": way})
			var begun := _begin(sim, blow)
			sim.command(1, "ways", {"sort": "guard", "way": Ways.other(way)})
			var told := _blow(_comes(sim, begun, blow, [15, 4, 4, 4]))
			t.check(told.has("face") == (way == Ways.DICE) and told.has("chance") == (way == Ways.HANDS), "'%s', %s when it began: %s" % [blow, way, told])
			var next := _blow(_comes(sim, _begin(sim, blow), blow, [15, 4, 4, 4]))
			t.check(next.has("face") == (way == Ways.HANDS), "'%s': the next one goes the new way: %s" % [blow, next])
	sim.combat = Combat.OLD
	sim.command(1, "ways", {"sort": "guard", "way": "dice"})
	Guard.notes(sim, sim.actors[GUARD])
	t.check(not Guard.dices(sim, sim.actors[GUARD], sim.actors[1]), "in the old way of the world there is no such choice")
	_done(sim)
	t.groups_done += 1


## A block and a roll keep it off before anything is thrown.
func _saved_by_hand() -> void:
	var sim := await _ready_for("fighter")
	var begun := _begin(sim, "")
	sim.actors[1].block_ready_at = 0
	sim.tick = begun[1] - 2
	t.check(sim.command(1, "block", {"moment": float(begun[1] - 3)}) == "", "the shield goes up")
	var events := _comes(sim, begun, "", [20, 6, 6, 6])
	t.check(_blow(events).is_empty() and _of(events, "blocked").size() == 1 and sim.actors[1].hp == 200, "blocked: %s" % [events])
	begun = _begin(sim, "")
	sim.actors[1].rolled_at = float(begun[1] - 3)
	sim.actors[1].dodge_until = begun[1] + 5
	events = _comes(sim, begun, "", [20, 6, 6, 6])
	t.check(_blow(events).is_empty() and sim.actors[1].hp == 200, "rolled away: %s" % [events])
	_done(sim)
	t.groups_done += 1


## The player is asked as ever; what R promises is the chance of the die with the Shield and without it.
func _asked_too() -> void:
	var sim := await _ready_for("wizard")
	sim.actors[1].asks = true
	sim.actors[1].react = "save"
	var begun := _begin(sim, "")
	var events := _comes(sim, begun, "", [14, 4, 4, 4])
	t.check(_blow(events).is_empty() and sim.held.size() == 1, "the blow waits for the answer")
	var ask: Dictionary = sim.Answers.foretells(sim, sim.actors[1])
	var chance := roundi((21 + PLUS[""] - 13 - MORE) * 5.0)
	t.check(ask.get("what", "") == "shield" and ask["dice"] and ask["now"] == chance and ask["then"] == maxi(5, chance - 25), "promised: %s" % ask)
	t.check("попадёт с шансом" in HandView._instead(ask), HandView._instead(ask))
	sim.command(1, "answer", {"id": ask["id"]})
	events = _tick(sim, 12)
	var told := _blow(events)
	t.check(told.get("face", 0) == 14 and not told["hit"] and told["ac"] == 13 + MORE + C.SHIELD_AC, "with the Shield it does not get through: %s" % told)
	_done(sim)
	t.groups_done += 1


## A wave and the light: whoever stays takes the same in both ways.
func _places() -> void:
	var sim := await _ready_for("fighter")
	for blow: String in ["wave", "beam"]:
		var got := []
		for way: String in Ways.NAMES:
			sim.command(1, "ways", {"sort": "guard", "way": way})
			_comes(sim, _begin(sim, blow), blow)
			got.append(sim.actors[1].hp)
		t.check(got[0] == got[1] and got[0] < 200, "%s: %s" % [blow, got])
	_done(sim)
	t.groups_done += 1
