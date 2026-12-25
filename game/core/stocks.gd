extends RefCounted
## What a hero spends: how much of everything there is after a long rest, which is also how a scene begins, and how much
## a short rest gives back. Another number, or another way of getting it back, is a change of one line here. Whatever is
## named here also comes back with the checkpoint, see Save.kept.
##
## The key is a field of sim/actor.gd. full: after a long rest. rest: after a short one: FULL, everything; a number, so many
## more; for the slots so many circles in all, the highest first; without it a short rest gives nothing. once: the mark, a
## line of its own, that this has already served and waits for a long rest. new: whatever of the line is different in the
## new way of fighting (core/combat.gd). The slots are the same in both.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")

## The new way: so many short rests in a mission, and each takes so long. In the old one they are neither counted nor waited for.
const RESTS := 2
const REST_TICKS := 30 * C.TPS

const FULL := "full"
const SLOTS := [4, 3, 2] # circles I, II, III
const HALF_SLOTS := [4, 2, 0] # those who took up magic later
const NO_SLOTS := [0, 0, 0]

const EVERYBODY := {
	"potions": {"full": 2},
	"hit_dice": {"full": 5}, # a short rest is what spends them
	"sealed": {"full": false}, # the spells of the book may be chosen anew
	"prayed": {"full": false}, # Prayer of Healing helps once
}
const ALL := {
	"fighter": {
		"winds": {"full": 3, "rest": 1}, # Second Wind
		"surges": {"full": 1, "rest": FULL},
	},
	"barbarian": {
		"rages": {"full": 3, "rest": 1},
		"hatchets": {"full": 4, "rest": FULL},
	},
	"rogue": {
		"arrows": {"full": 100, "new": {"full": 20}}, # and those shot can be gathered, sim/quiver.gd
	},
	"monk": {
		"poise": {"full": 5, "rest": FULL}, # focus points
		"renewed": {"full": false}, # Uncanny Metabolism
		"daggers": {"full": 5, "rest": FULL},
	},
	"wizard": {
		"slots": {"full": SLOTS, "rest": 3, "once": "recovered"}, # Arcane Recovery: half the level, rounded up
		"recovered": {"full": false},
	},
	"priest": {
		"slots": {"full": SLOTS},
		"sparks": {"full": 2, "rest": 1}, # Channel Divinity
	},
	"bard": {
		"slots": {"full": SLOTS},
		"verses": {"full": 4, "rest": FULL}, # Bardic Inspiration: as many as the Charisma modifier
	},
	"druid": {
		"slots": {"full": SLOTS},
		"shapes": {"full": 2, "rest": 1}, # Wild Shape
	},
	"paladin": {
		"slots": {"full": HALF_SLOTS},
		"sparks": {"full": 2, "rest": 1},
		"lay": {"full": 25}, # Lay On Hands: hit points
		"smite_free": {"full": true}, # the oath's own Divine Smite
		"steed_free": {"full": true},
		"steed_gift": {"full": false}, # not given yet
	},
	"ranger": {
		"slots": {"full": HALF_SLOTS},
		"arrows": {"full": 100, "new": {"full": 20}}, # and those shot can be gathered, sim/quiver.gd
		"marks": {"full": 2}, # Hunter's Mark without a slot
		"prey_used": {"full": false, "rest": FULL}, # Hunter's Prey may be chosen anew
	},
	"sorcerer": {
		"slots": {"full": SLOTS},
		"points": {"full": 5, "rest": 2, "once": "restored"}, # Sorcerous Restoration: half the level
		"restored": {"full": false},
		"innates": {"full": 2}, # Innate Sorcery
	},
	"warlock": {
		"slots": {"full": [0, 0, 2], "rest": FULL},
		"cunning": {"full": false}, # Magical Cunning
	},
}


## Everything this hero spends: field -> line.
static func of(kind: String) -> Dictionary:
	return EVERYBODY.merged(ALL[kind])


## Every field of the table, whoever it belongs to.
static func fields() -> Array:
	var out := EVERYBODY.keys()
	for kind: String in ALL:
		for field: String in ALL[kind]:
			if field not in out:
				out.append(field)
	return out


## One word of a line, null when it says nothing. combat: the way of fighting.
static func says(line: Dictionary, word: String, combat: String) -> Variant:
	var other: Dictionary = line.get("new", {}) if combat == Combat.NEW else {}
	return other.get(word, line.get(word))


## How much there is at most.
static func full(kind: String, field: String, combat := Combat.OLD) -> Variant:
	var most: Variant = says(EVERYBODY[field] if EVERYBODY.has(field) else ALL[kind][field], "full", combat)
	return most.duplicate() if most is Array else most


## The slots of a hero of this level, by circle.
static func slots_of(kind: String) -> Array:
	return full(kind, "slots") if ALL[kind].has("slots") else NO_SLOTS.duplicate()


## What there is after a short rest, when there was so much before it.
static func rested(kind: String, field: String, had: Variant, combat := Combat.OLD) -> Variant:
	var most: Variant = full(kind, field, combat)
	var back: Variant = says(of(kind)[field], "rest", combat)
	if back == null:
		return had
	if back is String: # FULL
		return most
	if not had is Array:
		return mini(most, had + back)
	var out: Array = had.duplicate()
	for circle: int in [3, 2, 1]:
		while back >= circle and out[circle - 1] < most[circle - 1]:
			out[circle - 1] += 1
			back -= circle
	return out
