extends RefCounted
## What a warlock has from the patron: invocations, the ways of striking they open, whom a
## curse hampers and what magical darkness hides. The server decides with these functions
## and the client shows the same answer.

const C := preload("res://core/config.gd")
const Arms := preload("res://core/arms.gd")

const KNOWN := 5 # invocations of a warlock of level 5
## needs: another invocation without which this one means nothing. does: what its line in
## the panel does when pressed; the others work by themselves.
const GIFTS := {
	"agonizing": {"name": "Мучительный заряд", "text": "+%d к урону каждого луча" % C.WARLOCK_CHARISMA},
	"repelling": {"name": "Отталкивающий заряд", "text": "луч отбрасывает на %d м" % C.BLAST_PUSH, "does": "толчок"},
	"sight": {"name": "Взор дьявола", "text": "видит в любой темноте до %d м" % C.DEVIL_SIGHT},
	"mind": {"name": "Мистический разум", "text": "концентрация держится с преимуществом"},
	"vigor": {"name": "Мощь исчадия", "text": "действием: %d временных HP, без ячейки" % C.VIGOR, "does": "принять"},
	"shadows": {"name": "Доспех теней", "text": "КД %d вместо %d" % [C.SHADOW_AC, 14]},
	"blade": {"name": "Договор клинка", "text": "клинок из пустоты: +7, %dd%d+%d" % Arms.ALL["pact"]["dice"], "does": "чем ранит"},
	"thirsting": {"name": "Жаждущий клинок", "text": "клинком бьёт вдвое чаще", "needs": "blade"},
	"smite": {"name": "Мистическая кара", "text": "ячейка в удар клинка: +4d8 и с ног", "needs": "blade"},
	"tome": {"name": "Договор гримуара", "text": "пламя и насмешка из книги; спасает умирающего с 9 м"},
}
const FIRST := ["agonizing", "repelling", "sight", "blade", "thirsting"]
const PACTS := ["blade", "tome"]
## What the left button does; the first is always there. The numbers: core/arms.gd.
const WAYS := {
	"beam": {"name": Arms.ALL["eldritch_blast"]["name"], "short": "Заряд", "word": "лучи"},
	"blade": {"name": Arms.ALL["pact"]["name"], "short": "Клинок", "word": "клинок", "gift": "blade"},
	"flame": {"name": Arms.ALL["sacred_flame"]["name"], "short": "Пламя", "word": "пламя", "gift": "tome"},
	"mock": {"name": Arms.ALL["vicious_mockery"]["name"], "short": "Насмешка", "word": "насмешка", "gift": "tome"},
}
const HARMS := {"necrotic": "некротический", "psychic": "психический", "radiant": "свет", "slashing": "рубящий"}
const ABILITIES := {"str": "Сила", "wis": "Мудрость", "dex": "Ловкость", "int": "Интеллект", "cha": "Харизма", "con": "Телосложение"}
const VOLLEYS := {
	"blast": Arms.ALL["eldritch_blast"],
	"rays": {"name": "Палящий луч", "beams": 4, "dice": [2, 6], "harm": "fire", "far": C.BLAST_RANGE}, # three, and one more for a slot of circle III
}


static func ways(gifts: Array) -> Array:
	return WAYS.keys().filter(func(way: String) -> bool: return not WAYS[way].has("gift") or WAYS[way]["gift"] in gifts)


static func next_of(order: Array, now: String) -> String:
	return order[(order.find(now) + 1) % order.size()]


## The list after this line of the panel was pressed, or {"reason"}.
static func chosen(gifts: Array, gift: String) -> Dictionary:
	if not GIFTS.has(gift):
		return {"reason": "Такого воззвания нет"}
	if gift in gifts:
		return {"gifts": gifts.filter(func(id: String) -> bool: return id != gift and GIFTS[id].get("needs", "") != gift)}
	if GIFTS[gift].has("needs") and GIFTS[gift]["needs"] not in gifts:
		return {"reason": "Сначала — %s" % GIFTS[GIFTS[gift]["needs"]]["name"]}
	if gifts.size() >= KNOWN:
		return {"reason": "Воззваний пять: сначала уберите одно"}
	return {"gifts": GIFTS.keys().filter(func(id: String) -> bool: return id in gifts or id == gift)}


## Whether a ball of magical darkness lies on the way of a look. balls: [[centre, radius], ...]
static func veiled(from: Vector3, to: Vector3, balls: Array) -> bool:
	for ball: Array in balls:
		if Geometry3D.get_closest_point_to_segment(ball[0], from, to).distance_to(ball[0]) < ball[1]:
			return true
	return false


static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	for gift: String in GIFTS:
		if GIFTS[gift].has("needs") and not GIFTS.has(GIFTS[gift]["needs"]):
			out.append("%s: нет воззвания, на котором оно держится" % gift)
	for gift: String in FIRST:
		if not GIFTS.has(gift):
			out.append("%s: нет в списке воззваний" % gift)
	if FIRST.size() != KNOWN:
		out.append("на старте не пять воззваний")
	return out
