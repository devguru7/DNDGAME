extends RefCounted
## One concentration at a time: a spell that would end the one the hero holds is asked about once more in the new way of fighting. The first
## press says what would be lost, the second within a few seconds casts. docs/2d/DIFFICULTY.md, «Сосредоточение».

const Combat := preload("res://core/combat.gd")

const FOR := 3000 # ms

var view: Node3D
var _about := ""
var _until := 0


func _init(of: Node3D) -> void:
	view = of


## True: the press was the first one, and nothing is to be sent. kind: what the hero would hold, a word of the snapshot's "conc"; "" for a spell
## that needs no holding.
func stops(kind: String) -> bool:
	var held: String = view._my_state().get("conc", "")
	if kind == "" or held in ["", kind] or view.client.snap.get("combat", "") != Combat.NEW:
		return false
	if _about == kind and Time.get_ticks_msec() < _until:
		_about = ""
		return false
	_about = kind
	_until = Time.get_ticks_msec() + FOR
	view._hud.toast("Прошлое заклинание оборвётся: %s. Нажмите ещё раз, чтобы сменить" % view.conc_name(held))
	return true
