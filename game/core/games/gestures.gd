extends RefCounted
## The gestures of the spells: what the hands do to cast one, always the same for the same spell (docs/2d/SPELLS.md; the agreement is
## docs/2d/GAMES.md, "Жесты заклинаний"). A gesture is a card of the small games for the slot "cast.<spell>" that is dealt every time.
## No row here: the spell goes as it did before.

const MARK := "gesture."
const SLOT := "cast."

## "first", "apart": ms to the first moment and between them, [from, to]; "most": ms the whole of it may take: a cantrip 600, the circles
## 1200, 1800 and 2500. "aims": the gesture says itself where the spell goes. "sparks": how many there are to give by the lowest slot.
const ALL := {
	"fire_bolt": {"engine": "sling", "name": "Бросок искры", "verb": "ДЕРЖИ", "params": {"first": [280, 400], "most": 600, "aims": false}},
	"fireball": {"engine": "sling", "name": "Бусина на рогатке", "verb": "ТЯНИ", "params": {"first": [1100, 1700], "most": 2500, "aims": true}},
	"magic_missile": {"engine": "assign", "name": "Огоньки", "verb": "РАЗДАЙ", "params": {"first": [330, 400], "apart": [300, 330], "most": 1200, "sparks": 3}},
}


static func cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in ALL:
		out.append({"id": MARK + id, "slots": [SLOT + id], "passive": false}.merged(ALL[id]))
	return out


static func is_one(card: String) -> bool:
	return card.begins_with(MARK)
