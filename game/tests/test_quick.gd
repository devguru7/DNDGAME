extends "res://tests/test_controls.gd"
## The key of the main bonus action in the new way of fighting: for each of the twelve classes it sends what one of the keys
## 1–4 sends and shows the same place, the server takes the bonus action for it and nothing else, and the line of the keys says
## where it lies.

const Abilities := preload("res://core/abilities.gd")
const Stocks := preload("res://core/stocks.gd")
const Tempo := preload("res://sim/tempo.gd")

const ASYA := 2
## class -> [the key it doubles, whether with Shift, whom it is for with the look on the guard (or on the friend), what it is by the state
## of the hero].
var deeds := {
	"fighter": [2, false, 0, func(a: Node) -> bool: return a.winds < 3], "barbarian": [2, false, 0, func(a: Node) -> bool: return a.rage_until > 0],
	"rogue": [2, false, 0, func(a: Node) -> bool: return a.disengage_until > 0], "monk": [1, false, GUARD, func(a: Node) -> bool: return a.poise < Stocks.full("monk", "poise")],
	"paladin": [2, false, 1, func(a: Node) -> bool: return a.lay < Stocks.full("paladin", "lay")], "ranger": [1, false, GUARD, func(a: Node) -> bool: return a.marks < Stocks.full("ranger", "marks")],
	"bard": [1, false, ASYA, func(a: Node) -> bool: return a.verses < Stocks.full("bard", "verses")], "druid": [1, false, 0, func(a: Node) -> bool: return a.form != ""],
	"priest": [1, false, ASYA, func(a: Node) -> bool: return a.slots[0] < Stocks.SLOTS[0]], "wizard": [2, false, 0, func(a: Node) -> bool: return a.slots[1] < Stocks.SLOTS[1]],
	"sorcerer": [2, true, 0, func(a: Node) -> bool: return a.innate_until > 0], "warlock": [1, false, GUARD, func(a: Node) -> bool: return a.conc.get("kind", "") == "hex"],
}


func run(tree: SceneTree) -> void:
	t = tree
	var usual := Settings.path
	Settings.path = "user://quick-test-%d.cfg" % OS.get_process_id()
	Settings.reset_keys()
	t.check(deeds.size() == C.HEROES.size(), "every class is here")
	for kind: String in deeds:
		await _open(kind)
		_sim.combat = Combat.NEW
		_sim.add_hero(ASYA, "fighter", "Ася")
		_sim.actors[ASYA].position = Vector3(-2, 0, 4)
		_show()
		_same(kind)
		_paid(kind)
		_told(kind)
		_no_digit()
		await _close()
	Settings.reset_keys()
	Settings.path = usual
	t.groups_done += 1


## Turns the look at a body and lets the camera come to rest.
func _look_at(at: Vector3) -> void:
	for i in 20:
		var way: Vector3 = at - _view._camera.global_position
		_view._yaw = atan2(-way.x, -way.z)
		_view._pitch = asin(clampf(way.y / way.length(), -1.0, 1.0))
		_frame()
	for i in 20:
		_frame()


## The same command by either key, whole: with Shift and without, on the usual key and on the player's own.
func _same(kind: String) -> void:
	var row: Array = deeds[kind]
	_look_at(_sim.actors[ASYA if row[2] == ASYA else GUARD].position + Vector3(0, 1.0, 0))
	for own: bool in [false, true]:
		if own:
			Settings.bind("quick", KEY_F9)
			t.check(_tap(KEY_Q).is_empty(), "%s: the old key is free" % kind)
		for shift: bool in [false, true]:
			var digit := _tap(KEY_0 + row[0], shift or row[1])
			var shown := _held_down(KEY_0 + row[0], shift or row[1])
			var quick := _tap(Settings.key("quick"), shift)
			t.check(digit.size() == 1 and quick == digit and _held_down(Settings.key("quick"), shift) == shown and _view._controls.held == 0, "%s, own key %s, Shift %s: %s, not %s" % [kind, own, shift, quick, digit])
			if not shift:
				var data: Dictionary = quick[0][1]
				t.check(quick[0][0] == "skill" and data["n"] == row[0] and data["target"] == row[2] and (data["alt"] == row[1] or kind == "wizard"), "%s: %s" % [kind, data])
	Settings.reset_keys()


## What the screen shows while the key is down, and that it waits for the key to be let go: [the place, what has been sent].
func _held_down(code: int, shift: bool) -> Array:
	_client.said = []
	_key(code, true, shift)
	_view._process(1.0)
	var out := [_view._shown.duplicate(true), _client.said.duplicate(true)]
	_key(code, false, shift)
	_frame()
	return out


## The server does what the key promised, for the bonus action alone, and refuses the second one for want of it.
func _paid(kind: String) -> void:
	var hero: Node = _sim.actors[1]
	for id: int in [1, ASYA]:
		_sim.actors[id].hp = 10
	t.rest(hero)
	hero.bonus_ready_at = 0
	hero.reaction_ready_at = 0
	_show()
	_frame()
	var sent: Array = _tap(KEY_Q)[0]
	var why: String = _sim.command(1, sent[0], sent[1])
	t.check(why == "" and (deeds[kind][3] as Callable).call(hero), "%s: it is done: «%s»" % [kind, why])
	t.check(hero.bonus_ready_at == _sim.tick + C.BONUS_TICKS and hero.attack_ready_at == 0 and hero.reaction_ready_at == 0, "%s: a bonus action and nothing else: %d %d %d" % [kind, hero.bonus_ready_at, hero.attack_ready_at, hero.reaction_ready_at])
	why = _sim.command(1, sent[0], sent[1])
	t.check(why != "", "%s: not twice: «%s»" % [kind, why])
	hero.bonus_ready_at = 0
	_show()


## The line of the keys names both keys, the player's own, and only in the new way; there the old way keeps its shoulder.
func _told(kind: String) -> void:
	var row: Array = deeds[kind]
	for own: bool in [false, true]:
		if own:
			Settings.bind("quick", KEY_F9)
		var name := Settings.key_name("quick")
		var line: String = _view._abilities(_view._my_state(), _sim.tick)
		t.check(line.count("%d/%s " % [row[0], name]) == int(not row[1]) and line.count("Shift или %s" % name) == int(row[1]), "%s: %s" % [kind, line])
	Settings.reset_keys()
	if kind == "rogue": # two ways out, told apart by what they cost
		var line: String = _view._abilities(_view._my_state(), _sim.tick)
		t.check(line.contains("2/Q Отход бонусом (Shift — рывок)") and line.contains("X Отход действием, держать — уклонение"), line)
	_sim.combat = Combat.OLD
	_show()
	var side := _view._shoulder
	t.check(_tap(KEY_Q).is_empty() and _view._shoulder == -side and not _view._abilities(_view._my_state(), _sim.tick).contains("Q"), "%s, the old way: the other shoulder, as ever" % kind)
	_sim.combat = Combat.NEW
	_show()


## While two spells are offered the digits choose between them; this key is none of them and forgets the offer.
func _no_digit() -> void:
	var spoken: Node = _view._spoken
	spoken.stage = "choose"
	spoken.ids = ["fire_bolt", "fireball"]
	_client.said = []
	_key(KEY_Q, true)
	t.check(spoken.stage == "" and _view._said[0] == "", "nothing is chosen by it")
	_key(KEY_Q, false)
	_frame()
	t.check(_names(_client.said) == ["skill"], "it does its own: %s" % [_client.said])
