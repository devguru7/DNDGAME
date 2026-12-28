extends RefCounted
## How the harpoon of the keeper looks (sim/harpoon.gd): the words for whoever stands in its strip, and the chain that is seen for a
## moment when it has flown. The strip itself is in scenery.gd.

const Arena := preload("res://sim/arena.gd")
const C := preload("res://core/config.gd")

const STRIP := Color(0.8, 0.3, 1.0) # neither the wave, nor the arrow, nor the anchor
const LASTS := 0.35 # seconds the chain is seen


## In big letters for whoever stands where it will fly; "" for everybody else, and at once for whoever has stepped out.
static func alarm(hazard: Dictionary, me: Dictionary, kind := "keeper") -> String:
	if me.is_empty() or me.get("hp", 0) <= 0:
		return ""
	var to := Vector2(me["pos"].x - hazard["from"].x, me["pos"].z - hazard["from"].z)
	var dir := Vector2(hazard["dir"].x, hazard["dir"].z).normalized()
	var along := to.dot(dir)
	return word(kind).to_upper() + "!  Шаг в сторону" if along > 0.0 and along <= hazard["length"] + hazard["width"] / 2 and absf(to.cross(dir)) <= hazard["width"] / 2 else ""


## What it is called in the hands of this one.
static func word(kind: String) -> String:
	return str(C.MONSTERS.get(kind, {}).get("moves", {}).get("harpoon", {}).get("thing", "гарпун"))


static func chain(from: Vector3, to: Vector3) -> Node3D:
	var node := Node3D.new()
	var far := from.distance_to(to)
	if far < 0.1:
		return node
	var side := Basis.looking_at(to - from, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	for i in ceili(far / 0.3): # link by link, every other one lies flat
		var link := Arena.box_mesh(Vector3(0.12, 0.03, 0.24) if i % 2 == 0 else Vector3(0.03, 0.12, 0.24), Color(0.5, 0.5, 0.55), from.lerp(to, minf(1.0, (i + 0.5) * 0.3 / far)), 0.0)
		link.basis = side
		node.add_child(link)
	var head := Arena.box_mesh(Vector3(0.16, 0.16, 0.5), STRIP, to, 1.5)
	head.basis = side
	node.add_child(head)
	return node
