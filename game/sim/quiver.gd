extends RefCounted
## The new way of fighting (core/combat.gd): a quiver is short, and what has been shot lies where it can be taken
## back. An arrow never ends where nobody can go: from a wall it falls to its foot, from beyond the edge it comes back to
## the edge. Only striking a body breaks it, every second time. Whoever shoots with such arrows gathers them by walking
## past, for nothing; the others take them with the key and may hand them over. Its numbers are in core/hand.gd. Every
## function that changes something takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const Hand := preload("res://core/hand.gd")
const Items := preload("res://core/items.gd")
const Landing := preload("res://core/landing.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")
const Actor := preload("res://sim/actor.gd")
const Gear := preload("res://sim/gear.gd")

const KIND := "arrows"
const EMPTY := "Стрелы кончились: подойдите и бейте клинками"
const STEP := 0.25 # metres between the places tried on the way back


## Whether this hero shoots with them at all.
static func archer(kind: String) -> bool:
	return kind in Items.ALL[KIND]["who"]


## Whether this thing is a heap of arrows on the ground; never in the old way, where a shot leaves nothing.
static func heap(m: Node, thing: Dictionary) -> bool:
	return m.combat == Combat.NEW and thing["kind"] == KIND and thing["owner"] == 0


## All of them, the oldest first.
static func heaps(m: Node) -> Array:
	var out: Array = m.things.values().filter(func(thing: Dictionary) -> bool: return heap(m, thing))
	out.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one["id"] < other["id"])
	return out


## An arrow of a hero has ended its way. hit: whom it has struck, or null.
static func lands(m: Node, actor: Actor, from: Vector3, to: Vector3, hit: Actor) -> void:
	if actor.grade == "fumble": # the string has lashed, see "slip" of core/arms.gd
		hit = null
		to = from
	if hit != null:
		actor.splinters = not actor.splinters
		if not actor.splinters:
			return
		to = hit.position + Vector3(0, Hand.ARROW_HIGH, 0)
	var at := rests(m.get_world_3d().direct_space_state, from, to)
	var lying := heaps(m)
	if lying.size() >= Hand.ARROW_HEAPS: # to the nearest one
		lying.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one["at"].distance_squared_to(at) < other["at"].distance_squared_to(at))
		at = lying[0]["at"]
	Gear.lay(m, Gear.add(m, KIND, actor.id), 1, at)


## Where an arrow that has flown from here to there can be taken: the last place under its way where somebody can stand.
static func rests(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Vector3:
	var steps := maxi(1, ceili(Reach.flat(from, to) / STEP))
	for i in steps + 1:
		var point := to.lerp(from, i / float(steps))
		if not Map.walkable(point.x, point.z):
			continue
		var spot := Vector3(point.x, Map.height_at(point.x, point.z), point.z)
		if point.y > spot.y - Hand.ARROW_HIGH and Landing.room(space, spot, C.ACTOR_RADIUS, [], C.LAYER_WORLD):
			return spot
	return Vector3(from.x, Map.height_at(from.x, from.z), from.z)


## Put down on purpose: it stays there for the others until its owner has gone away.
static func leaves(m: Node, actor: Actor) -> void:
	for pile: Dictionary in heaps(m):
		if actor.flat_distance(pile["at"]) <= Hand.ARROW_NEAR:
			pile["left_by"] = actor.id


static func step(m: Node) -> void:
	if m.combat != Combat.NEW:
		return
	var archers: Array = m.actors.values().filter(func(actor: Actor) -> bool: return actor.is_hero() and archer(actor.kind))
	if archers.is_empty():
		return
	for pile: Dictionary in heaps(m):
		var owner: Actor = m.actors.get(pile.get("left_by", 0))
		if owner == null or owner.flat_distance(pile["at"]) > Hand.ARROW_NEAR + 0.5:
			pile.erase("left_by")
		var best: Actor = null
		for actor: Actor in archers:
			if actor != owner and _takes(m, actor, pile["at"]) and (best == null or actor.flat_distance(pile["at"]) < best.flat_distance(pile["at"])):
				best = actor
		if best != null:
			var n := Gear.stow(m, best, pile, pile["n"])
			m.emit("gathered", {"actor": best.id, "n": n}, [best.seat])
	for actor: Actor in archers: # nothing for the bow: the blade is in the hand, as a ranger does by himself
		if actor.kind == "rogue" and actor.weapon == "bow" and actor.arrows <= 0:
			m.Powers.draw(m, actor, "sword")


static func _takes(m: Node, actor: Actor, at: Vector3) -> bool:
	return actor.flat_distance(at) <= Hand.ARROW_NEAR and actor.can_act() and actor.form == "" and actor.grappling == 0 and actor.arrows < int(Items.ALL[KIND]["hold"]) \
		and Reach.loose(m.get_world_3d().direct_space_state, actor.position, actor.eye(), at)


# --- the snapshot -------------------------------------------------------------

## The heaps in few bytes: [the number and how many, one after another], [the places].
static func packed(m: Node) -> Array:
	var counts := PackedInt32Array()
	var places := PackedVector3Array()
	for pile: Dictionary in heaps(m):
		counts.append_array([pile["id"], pile["n"]])
		places.append(pile["at"])
	return [counts, places]


## The same again as Gear.ground tells of the other things.
static func unpacked(snap: Dictionary) -> Array:
	var out: Array = []
	if snap.has("strewn"):
		var counts: PackedInt32Array = snap["strewn"][0]
		for i in counts.size() / 2:
			out.append({"id": counts[2 * i], "kind": KIND, "n": counts[2 * i + 1], "at": snap["strewn"][1][i], "spread": false})
	return out
