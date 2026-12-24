extends RefCounted
## In the new way of fighting: what a key, an ability, a gift of the species or a spell of the book,
## would send flying while it is held down. The path is the server's own, core/flight.gd, by the
## bonuses it has told beforehand; the words are hand_view.gd's, the picture shot_zone.gd's.

const Abilities := preload("res://core/abilities.gd")
const Flight := preload("res://core/flight.gd")
const Kin := preload("res://core/kin.gd")
const GearView := preload("res://view/gear_view.gd")
const GrimoireView := preload("res://view/grimoire_view.gd")
const KinView := preload("res://view/kin_view.gd")
const Marker := preload("res://view/marker.gd")

var view: Node


func setup(game_view: Node) -> void:
	view = game_view


## What the server has told of this shot, {} when it is none, and always in the old way.
func told(id: String) -> Dictionary:
	return view.client.snap.get("shots", {}).get(id, {})


## The shot behind a number of controls.gd, or "".
func at_key(number: int, alt: bool) -> String:
	var state: Dictionary = view._my_state()
	var id := ""
	if number == KinView.GIFT:
		id = view._blood.gift(state)
	elif number >= GrimoireView.FIRST:
		id = view._tome.at_key(state, number)
	elif number != GearView.HAND:
		id = Abilities.pressed(state["kind"], number, alt)
	return "" if told(id).is_empty() else id


## Fills `shown` with what the server will make of it, see game_view._place, and with "shot", as aim["shot"] of
## aiming.gd, "target": whom it meets, "moment": when it was seen so. name: of the ability, for the words.
func place(shown: Dictionary, id: String, aim: Dictionary, name := "") -> void:
	var facts := told(id)
	var shot: Dictionary = view._aiming.foresee(facts, aim, shown["yaw"])
	var met: bool = shot["by"] is int and shot["clean"] != ""
	shown.merge({"shot": shot, "aim": shot["point"], "moment": shot["tick"], "target": shot["by"] if met else 0}, true)
	shown["reason"] = Flight.refusal(shot, shot["away"], facts["far"], facts["keeps"], facts["things"])
	shown["note"] = ("" if name == "" else name + "\n") + view._about_shot(shot, null, view._estimated_tick())
	if met and shown["reason"] == "":
		shown["ids"].append(shot["by"])
		view._marker.ring(view.figures[shot["by"]].position, 0.6, Color(1.0, 0.7, 0.2))


## The name of what lies on a key, for whoever has no line of its own on the screen.
static func name_of(id: String, number: int) -> String:
	return Kin.GIFTS[id]["name"] if number == KinView.GIFT else str(Abilities.ALL[id]["name"])
