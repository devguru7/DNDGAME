extends "res://view/plate.gd"
## What the hero can do now, in the middle of the bottom of the window: the clock of his action, and under it his own abilities and spells
## by what they take of the turn. What is spent is dark and fills up as it comes back. Every button is a row of the ring (view/ring.gd)
## and does what the key of that row does; while Shift is down it is the other one of its key.

const Abilities := preload("res://core/abilities.gd")
const Arms := preload("res://core/arms.gd")
const C := preload("res://core/config.gd")
const Clock := preload("res://core/clock.gd")
const Forms := preload("res://core/forms.gd")
const Grimoire := preload("res://core/grimoire.gd")
const Hand := preload("res://core/hand.gd")
const Items := preload("res://core/items.gd")
const Kin := preload("res://core/kin.gd")
const Page := preload("res://view/spell_page.gd")
const Settings := preload("res://view/settings.gd")
const TurnBar := preload("res://view/turn_bar.gd")
const Turns := preload("res://core/turns.gd")

const CELL := 48.0
const GAP := 4.0
const APART := 12.0 # between two groups
const LEAST := 62.0 # how narrow a group may be: its name has to fit
const PAD := 12.0
const HEAD := 18.0 # the name of a group
const FOOT := 18.0 # the key under a button
const CLOCK := 24.0 # the bar of the turn, over the plate
const MOVE := "move"
const GROUPS := {Turns.ACTION: "Действие", Turns.BONUS: "Бонус", Turns.REACTION: "Реакция", MOVE: "Движение"}
const FRAMES := {Turns.ACTION: "button_action_", Turns.BONUS: "button_bonus_", Turns.REACTION: "button_reaction_", MOVE: "button_"}
## Icons of what is no spell; a class whose deed is not here has the first letter of its name.
const ICONS := {"shove": "interface/icons/prone", "heave": "interface/icons/prone", "grapple": "interface/icons/grapple", "action_surge": "interface/icons/action",
	"hide": "interface/icons/invisible", "cunning_action": "interface/icons/withdraw", "hatchet": "weapons/handaxe", "dagger": "weapons/dagger", "wind_step": "interface/icons/dash",
	"patience": "interface/icons/defense", "stunning_strike": "interface/icons/stun", "flurry": "interface/icons/attack", "smite": "interface/spells/divine_smite",
	"hex_ability": "interface/spells/hex", "pact_way": "interface/spells/pact_blade", "grip": "weapons/shield", "swap_weapon": "weapons/shortsword", "leaf": "interface/icons/book",
	"use": "interface/icons/hand", "potion": "items/potion_healing", "dash": "interface/icons/dash", "withdraw": "interface/icons/withdraw", "elude": "interface/icons/defense"}
const SWITCHES := {"smite": "smiting", "ensnare": "snaring", "stunning_strike": "stunning", "reckless": "reckless"} # what is on until it is pressed again: the field of the snapshot
const GIFTS := {"step": "misty_step", "stride": "longstrider", "trackless": "trackless", "darkness": "darkness", "jaunt": "misty_step"} # a gift of the kin that is a spell

var rows: Dictionary = {} # a word of GROUPS -> its buttons: rows of the ring and "icon", "left": ticks to wait, "able", "count": what is left of its stock or "", "on"
var clocks: Array = [] # TurnBar.read
var room := 600.0 # how wide it may be
var _state: Dictionary = {}
var _tick := 0.0
var lines := 1 # rows of buttons
var _places: Dictionary = {} # a word of GROUPS -> where the group begins and how wide it is


static func icon_of(what: String) -> String:
	if ICONS.has(what):
		return ICONS[what]
	return "interface/spells/" + what if Abilities.ALL.has(what) or Grimoire.ALL.has(what) else ""


## What the left button does: [its name, its icon, about it].
static func strike(state: Dictionary) -> Array:
	if state["form"] != "":
		return [Forms.ALL[state["form"]]["weapon"], "interface/icons/attack", "Удар зверя"]
	var key := Arms.left(state["kind"], state["weapon"])
	var spell := ""
	for id: String in Abilities.of(state["kind"]):
		if Abilities.ALL[id]["key"] == 0 and Abilities.ALL[id].has("circle"):
			spell = id
	if spell != "" and state["weapon"] != "blade":
		return [Abilities.ALL[spell]["name"], "interface/spells/" + spell, Abilities.about(spell)]
	return [Arms.ALL[key]["name"], "interface/icons/hand" if key == "fist" else "weapons/" + key, Arms.text(key)] if Arms.ALL.has(key) else ["Удар", "interface/icons/attack", ""]


## The buttons of this hero now, by group. few: a novice has only the first of them.
static func read(view: Node, state: Dictionary, tick: float, shift: bool, few := false) -> Dictionary:
	var out := {Turns.ACTION: [], Turns.BONUS: [], Turns.REACTION: [], MOVE: []}
	var add := func(group: String, row: Dictionary, icon: String, takes: String, able := true, count := "", on := false) -> void:
		out[group].append(row.merged({"icon": icon, "left": Turns.left(state, takes, tick) if takes != "" else 0.0, "takes": takes, "able": able, "count": count, "on": on}, true))
	var hit := strike(state)
	var arrows := str(state["arrows"]) if Arms.wields(Arms.left(state["kind"], state["weapon"])) and Arms.shoots(Arms.left(state["kind"], state["weapon"])) and state["form"] == "" else ""
	add.call(Turns.ACTION, {"name": hit[0], "key": "ЛКМ", "about": hit[2], "run": Callable(), "what": "strike"}, hit[1], Turns.button(state), arrows != "0", arrows)
	var ring: Array = view.ring.entries()
	for row: Dictionary in ring:
		var what: String = row["what"]
		if row["alt"] and not shift and ring.any(func(other: Dictionary) -> bool: return other["n"] == row["n"] and not other["alt"]):
			continue
		if shift and not row["alt"] and row["n"] > 0 and ring.any(func(other: Dictionary) -> bool: return other["n"] == row["n"] and other["alt"]):
			continue
		if few and not (row["n"] in [1, 2] or what in ["use", "potion"] or what == Abilities.quick(state["kind"])):
			continue
		if what == "leaf":
			_leaf(view, row, add, state)
		elif Abilities.ALL.has(what):
			if not row["alt"]:
				row["key"] = view.skill_key(row["n"]) # the main bonus action has two
			var takes := Abilities.takes(what)
			var stock: String = Abilities.SPENDS.get(what, "")
			var held: Variant = state["sorcery"]["innates"] if stock == "innates" else state.get(stock)
			var able: bool = held > 0 if stock != "" and held != null else Page.can_pay(what, state) if Abilities.ALL[what].has("circle") else true
			add.call(Turns.BONUS if takes == Turns.BONUS else Turns.ACTION, row, icon_of(what), takes, able or what == "wild_shape" and Page.can_pay(what, state),
				str(held) if stock != "" and held != null else "", bool(state.get(SWITCHES.get(what, ""), false)))
		elif Grimoire.ALL.has(what):
			var quick: bool = Grimoire.ALL[what].get("time", "") == "bonus"
			add.call(Turns.BONUS if quick else Turns.ACTION, row, icon_of(what), Turns.BONUS if quick else Turns.MAGIC, Page.can_pay(what, state))
		elif what == "potion":
			add.call(Turns.BONUS, row, icon_of(what), Turns.BONUS, state["potions"] > 0, str(state["potions"]))
		elif what == "gift":
			var gift: String = view._blood.gift(state)
			var cost: String = Kin.GIFTS[gift]["cost"]
			var takes: String = Turns.BONUS if cost == "bonus" else Turns.MAGIC if Kin.GIFTS[gift].get("magic", false) else {"action": Turns.ACTION, "attack": Turns.BLOW}.get(cost, "")
			var left: int = view._blood.left(state, gift) if Kin.GIFTS[gift]["times"] > 0 else -1
			add.call(Turns.BONUS if takes == Turns.BONUS else Turns.ACTION, row, "interface/spells/" + GIFTS[gift] if GIFTS.has(gift) else "", takes, left != 0, str(left) if left >= 0 else "")
		elif what == "item":
			var thing: Dictionary = view._gear.at_hand()
			var much: int = thing["n"] if not Items.ALL[thing["kind"]].has("charges") else thing["left"]
			add.call(Turns.ACTION, row.merged({"name": Items.ALL[thing["kind"]]["name"]}, true), "items/" + thing["kind"], "", much > 0, str(much))
		elif what in ["use", "grip"]:
			add.call(Turns.ACTION, row, icon_of(what), Turns.ACTION)
	if view._living.reads(): # his key goes straight to the spell, whatever leaf that is on
		var id := Abilities.quick(state["kind"])
		add.call(Turns.BONUS, {"name": Abilities.ALL[id]["name"], "key": Settings.key_name("quick"), "about": Abilities.about(id), "run": view._controls.quick.bind(false), "what": id}, icon_of(id),
			Abilities.takes(id), Page.can_pay(id, state))
	add.call(Turns.REACTION, {"name": "Реакция", "key": Settings.key_name("react"), "about": "Ответить, когда игра спросит. Держать — сменить настройку", "run": view._controls.reaction, "what": "react"},
		"interface/icons/reaction", Turns.REACTION, true, "", view._hud.answer_bar.visible)
	var controls: RefCounted = view._controls
	var short: float = Hand.breathless(controls.fresh(), controls.breath_tick(), Hand.ROLL_BREATH)
	add.call(MOVE, {"name": "Перекат", "key": Settings.key_name("dodge"), "about": "Уйти от удара; держите клавишу стороны", "run": controls.dodge, "what": "dodge"}, "interface/icons/roll", "", short == 0.0)
	for row: Dictionary in ring:
		if row["what"] in ["dash", "withdraw"] and not few:
			var held: bool = row["what"] == "dash" and Settings.key("dash") == Settings.key("dodge")
			add.call(MOVE, row.merged({"key": "держать" if held else row["key"]}, true), icon_of(row["what"]), Turns.ACTION)
	return out


## A leaf of the living book: its button has the icon of its first spell and tells of all.
static func _leaf(view: Node, row: Dictionary, add: Callable, state: Dictionary) -> void:
	var leaves: Array = view._living.leaves()
	var on: int = row["n"] - 1
	if on >= leaves.size() or leaves[on].is_empty():
		return
	var names: Array = leaves[on].map(func(id: String) -> String: return view._living.Table.entry(id)["name"])
	add.call(Turns.ACTION, row.merged({"name": "Лист %d: %s" % [row["n"], view._living.title(on)], "about": ", ".join(names)}, true), icon_of(leaves[on][0]), Turns.MAGIC,
		leaves[on].any(func(id: String) -> bool: return Page.can_pay(id, state)), "", view._living.shown() and view._living.leaf == on)


func follow(view: Node, state: Dictionary, tick: float, few: bool) -> void:
	_state = state
	_tick = tick
	clocks = TurnBar.read(state, tick)
	rows = read(view, state, tick, Input.is_physical_key_pressed(KEY_SHIFT), few)
	lay()
	queue_redraw()


## Its groups side by side; when they are wider than the room, the buttons stand in more rows.
func lay() -> void:
	lines = 1
	while _wide() > room and lines < 4:
		lines += 1
	size = Vector2(_wide(), CLOCK + PAD + HEAD + lines * (CELL + FOOT) + PAD - 4)
	spots = []
	var x := PAD
	for group: String in GROUPS:
		var many := _across(group)
		var own := many * (CELL + GAP) - GAP
		_places[group] = Vector2(x, maxf(own, LEAST))
		var from: float = x + roundf((_places[group].y - own) / 2)
		for i: int in rows[group].size():
			var row: Dictionary = rows[group][i]
			spots.append({"at": Rect2(from + (i % many) * (CELL + GAP), CLOCK + PAD + HEAD + (i / many) * (CELL + FOOT), CELL, CELL), "name": "%s · %s" % [row["name"], row["key"]],
				"about": _about(row), "run": row["run"], "row": row, "group": group})
		x += _places[group].y + APART


func _across(group: String) -> int:
	return maxi(1, ceili(float(rows[group].size()) / lines))


func _wide() -> float:
	var wide := PAD * 2 - APART
	for group: String in GROUPS:
		wide += maxf(_across(group) * (CELL + GAP) - GAP, LEAST) + APART
	return wide


func _about(row: Dictionary) -> String:
	var out := PackedStringArray([row["about"]] if row["about"] != "" else [])
	if row["takes"] != "":
		out.append({Turns.BLOW: "Удар", Turns.BONUS: "Бонусное действие", Turns.REACTION: "Реакция"}.get(row["takes"], "Действие") + ("" if row["left"] <= 0.0 else ": ещё " + Hand.seconds(row["left"])))
	if not row["able"]:
		out.append("Сейчас не на что" if row["what"] != "dodge" else "Нужно отдышаться")
	return "\n".join(out)


func _draw() -> void:
	if rows.is_empty():
		return
	var action: Array = clocks[0]
	var place := Rect2(0, 0, size.x, 20)
	draw_style_box(Frames.box("bar_frame"), place)
	var wide := roundf((size.x - 8) * action[2] / Frames.PX) * Frames.PX
	if wide >= 4.0:
		draw_style_box(Frames.box("bar_turn"), Rect2(4, 2, wide, 16))
	var words := "Действие готово %s" % action[3] if action[1] else "Действие вернётся: %s из %d с" % [action[3], roundi(float(C.ROUND) / C.TPS)]
	var font := get_theme_default_font()
	draw_string_outline(font, Vector2(0, 15), words, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, 4, Color.BLACK)
	draw_string(font, Vector2(0, 15), words, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color.WHITE)
	draw_style_box(Frames.box("panel"), Rect2(0, CLOCK, size.x, size.y - CLOCK))
	for group: String in GROUPS:
		var waits := clocks.filter(func(plate: Array) -> bool: return plate[0] == group and not plate[1])
		var title: String = GROUPS[group] if waits.is_empty() or group == Turns.ACTION else str(waits[0][3])
		Frames.write(self, Vector2(_places[group].x - 4, CLOCK + PAD + 9), title, _places[group].y + 8, 13, Frames.GOLD if waits.is_empty() else Frames.DIM, true)
	for i in spots.size():
		_button(i)


func _button(i: int) -> void:
	var row: Dictionary = spots[i]["row"]
	var at: Rect2 = spots[i]["at"]
	var ready: bool = row["able"] and row["left"] <= 0.0
	var now: String = "disabled" if not ready else "pressed" if i == down else "hover" if i == over else "selected" if row["on"] else "normal"
	draw_texture(Frames.piece(FRAMES[spots[i]["group"]] + now), at.position)
	mark(row["icon"], row["name"], at, Color.WHITE if ready else Color(0.72, 0.72, 0.78, 0.8))
	if row["left"] > 0.0 and row["able"]:
		var part := clampf(row["left"] / C.ROUND, 0.0, 1.0)
		draw_rect(Rect2(at.position + Vector2(6, 6), Vector2(CELL - 12, roundf((CELL - 12) * part))), Color(0, 0, 0, 0.35))
	if row["count"] != "":
		var font := get_theme_default_font()
		var spot := at.position + Vector2(0, 15)
		draw_string_outline(font, spot, row["count"], HORIZONTAL_ALIGNMENT_RIGHT, CELL - 4, 13, 4, Color.BLACK)
		draw_string(font, spot, row["count"], HORIZONTAL_ALIGNMENT_RIGHT, CELL - 4, 13, Color.WHITE if row["able"] else Frames.BAD)
	Frames.write(self, at.position + Vector2(-2, CELL + 13), row["key"], CELL + 4, 13, Frames.TEXT if ready else Frames.DIM, true)
