extends RefCounted
## What the player's keys and mouse do. Which key is whose lies in settings.gd (ACTIONS, the
## player may change it); here is what an action does and when it may: DEEDS, read by one
## function for every key. The keys of an open page belong to the page, see _press.
## Where the look goes is aiming.gd's, how the places are drawn is game_view.gd's.

const Abilities := preload("res://core/abilities.gd")
const Gestures := preload("res://core/games/gestures.gd")
const Turns := preload("res://core/turns.gd")
const C := preload("res://core/config.gd")
const Proposals := preload("res://sim/proposals.gd")
const Settings := preload("res://view/settings.gd")
const Spoken := preload("res://view/spoken.gd")
const KinView := preload("res://view/kin_view.gd")
const GearView := preload("res://view/gear_view.gd")
const GrimoireView := preload("res://view/grimoire_view.gd")
const HandView := preload("res://view/hand_view.gd")
const Hand := preload("res://core/hand.gd")

const MOUSE_SPEED := 0.0028
const PRECISE_SPEED := 0.45 # of that with the right button down
const CLOSER_AFTER := 0.2 # in the new way a tap of the right button is a block, and held so many seconds it is a closer look
const SHOWN_FIRST := 0.15 # seconds a place is shown before a quick tap spends anything

## action -> {"when": see _may, "down": the function for the key going down, "up": for the key let
## go, whatever is open by then, "n": the number both of them get, "shift": "down" also gets
## whether Shift is held}. The keys that are asked every frame instead are in STEERING.
## A key with something held on it (Settings.HOLDS) waits to be let go before its short press acts, unless "first", asked
## as it goes down, has already found what to do; with "at_once" the short press acts as it goes down whatever comes of it
## later: a step aside that waits for the key to be let go comes too late. "after": how long the key is held, "again": it goes on every so long, "let": what is called when a key held long enough goes up.
const DEEDS := {
	"skill1": {"when": "free", "down": "ability", "up": "let_go", "n": 1, "shift": true},
	"skill2": {"when": "free", "down": "ability", "up": "let_go", "n": 2, "shift": true},
	"skill3": {"when": "free", "down": "ability", "up": "let_go", "n": 3, "shift": true},
	"skill4": {"when": "free", "down": "ability", "up": "let_go", "n": 4, "shift": true},
	"quick": {"when": "hero", "down": "quick", "up": "let_quick_go", "shift": true},
	"book1": {"when": "fight", "down": "from_book", "up": "let_go", "n": GrimoireView.FIRST, "shift": true},
	"book2": {"when": "fight", "down": "from_book", "up": "let_go", "n": GrimoireView.FIRST + 1, "shift": true},
	"book3": {"when": "fight", "down": "from_book", "up": "let_go", "n": GrimoireView.FIRST + 2, "shift": true},
	"book4": {"when": "fight", "down": "from_book", "up": "let_go", "n": GrimoireView.FIRST + 3, "shift": true},
	"gift": {"when": "fight", "down": "gift", "up": "let_go", "n": KinView.GIFT, "shift": true},
	"item": {"when": "fight", "down": "item", "up": "let_go", "n": GearView.HAND, "shift": true},
	"magic": {"when": "any", "down": "speak", "up": "fall_silent"},
	"potion": {"when": "hero", "down": "potion"}, "grip": {"when": "hero", "down": "grip"},
	"dodge": {"when": "free", "down": "dodge", "at_once": true}, "dash": {"when": "fight", "down": "dash", "after": Hand.DASH_AFTER},
	"withdraw": {"when": "fight", "down": "withdraw"}, "elude": {"when": "fight", "down": "elude"}, "use": {"when": "play", "down": "hand", "up": "hand_up", "shift": true},
	"force": {"when": "play", "down": "tear"}, "mercy": {"when": "play", "down": "mercy"},
	"react": {"when": "hero", "first": "answer", "down": "reaction"}, "rule": {"when": "hero", "down": "next_rule", "after": Hand.RULE_AFTER, "again": true}, "reserve": {"when": "hero", "down": "reserve"},
	"drop": {"when": "hero", "down": "let_spell_go"}, "propose": {"when": "fight", "down": "propose"},
	"book": {"when": "play", "down": "book"}, "bag": {"when": "play", "down": "bag"},
	"eyes": {"when": "any", "down": "eyes"}, "shoulder": {"when": "any", "down": "shoulder"}, "swap": {"when": "any", "down": "shoulder"},
	"sheet": {"when": "any", "down": "sheet"}, "ring": {"when": "fight", "down": "open_ring", "let": "shut_ring"}, "outfit": {"when": "any", "down": "outfit"}, "chat": {"when": "free", "down": "chat"},
	"release": {"when": "master", "down": "release"}, "director": {"when": "master", "down": "director"}, "tools": {"when": "master", "down": "tools"},
	"fall_back": {"when": "master", "down": "fall_back"},
}
const STEERING := ["forward", "back", "left", "right", "run"]
## Keys nobody can change, the same as Settings.FIXED.
const FIXED := {KEY_ESCAPE: "escape", KEY_F1: "list", KEY_F3: "meter", KEY_ENTER: "ready", KEY_KP_ENTER: "ready"}

var view: Node
var precise := false # the right button: a closer look, a slower mouse and no running
var pressed_for := -1.0 # seconds the right button is down in the new way, -1 when it is not
var waiting: Dictionary = {} # key -> {"tap", "hold": actions, "for": seconds it is down, "shift"}: not yet known which of the two it is
var held := 0 # the ability whose place is being shown
var held_alt := false
var held_for := 0.0
var by_click := false # chosen on the ring: no key of it is down, and the left button lets it go
var held_gone := false # the key is already up, the cast follows
var magic_down := false
var wresting := false # the key of deeds is down against what holds the hero


func setup(game_view: Node) -> void:
	view = game_view


# --- events -------------------------------------------------------------------

func take(event: InputEvent) -> void:
	if view.ring.take(event):
		view.get_viewport().set_input_as_handled()
		return
	if view._games.take(event):
		view.get_viewport().set_input_as_handled()
		return
	if view._living.take(event):
		view.get_viewport().set_input_as_handled()
		return
	if view._hud.screen.take(event, view):
		view.get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			_press(event)
		elif not event.pressed:
			_release(event)
	elif not view._hud.menu_open() and not view._hud.asking() and not view._hud.dressing():
		_mouse(event)


func _press(event: InputEventKey) -> void:
	if view._hud.asking() or view._typing():
		return
	var code := event.physical_keycode
	var new_way: bool = view._aiming.new_way()
	var action := Settings.action_of(code, new_way, view.master)
	var hold_too := Settings.hold_of(code, view.master) if new_way else ""
	if view._hud.dressing() and action != "outfit" and code != KEY_ESCAPE:
		return
	if _may("play") and (view._magic.key(event) or view._abyss.key(event)):
		return
	if view._gear.panel.key(code) or view._tome.panel.key(code):
		view.get_viewport().set_input_as_handled()
		return
	if view.world2d != null and new_way and Settings.FLAT.has(action):
		if _may("fight"):
			view._ways.flip()
	elif FIXED.has(code):
		call(FIXED[code])
	elif hold_too == "":
		_act(action, event.shift_pressed)
	elif DEEDS.get(action, {}).get("at_once", false):
		_act(action, event.shift_pressed)
		waiting[code] = {"tap": "", "hold": hold_too, "for": 0.0, "shift": event.shift_pressed}
	elif not (DEEDS.has(action) and DEEDS[action].has("first") and _may(DEEDS[action]["when"]) and call(DEEDS[action]["first"])):
		waiting[code] = {"tap": action, "hold": hold_too, "for": 0.0, "shift": event.shift_pressed}


func _act(action: String, shift: bool) -> void:
	if view.world2d != null and action in Settings.ONLY_3D:
		return
	if DEEDS.has(action) and _may(DEEDS[action]["when"]):
		var deed: Dictionary = DEEDS[action]
		var words: Array = [deed["n"]] if deed.has("n") else []
		callv(deed["down"], words + [shift] if deed.has("shift") else words)


func _release(event: InputEventKey) -> void:
	if waiting.has(event.physical_keycode):
		var pressed: Dictionary = waiting[event.physical_keycode]
		waiting.erase(event.physical_keycode)
		_act(pressed["tap"], pressed["shift"])
		if pressed["tap"] == "" and DEEDS[pressed["hold"]].has("let") and pressed["for"] < 0.0:
			call(DEEDS[pressed["hold"]]["let"])
		return
	var deed: Dictionary = DEEDS.get(Settings.action_of(event.physical_keycode, view._aiming.new_way(), view.master), {})
	if deed.has("up"):
		callv(deed["up"], [deed["n"]] if deed.has("n") else [])


## "any", "free": no menu is open, "play": and this is no master, "hero": who has a body in the
## world, "fight": and the time runs, "master".
func _may(when: String) -> bool:
	match when:
		"any":
			return true
		"free":
			return not view._hud.menu_open()
		"play":
			return not view.master and _may("free")
		"hero":
			return _may("play") and not view._my_state().is_empty()
		"fight":
			return _may("hero") and view.client.snap.get("phase", "") == "running"
		"master":
			return view.master
	return false


func _mouse(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		view.get_viewport().gui_release_focus() # a click in the world leaves the text field
	var captured := _captured()
	if view.pointer != null:
		view.pointer.passed()
	if event is InputEventMouseMotion:
		if view._controls_body() and captured and view.pointer != null: # where he looks the pointer says by its place
			view._aiming.sway(view.pointer.sweep(event.relative))
		elif view._controls_body() and captured:
			var speed: float = MOUSE_SPEED * float(Settings.read("mouse")) * (PRECISE_SPEED if precise else 1.0)
			view._aiming.sway(event.relative * MOUSE_SPEED * float(Settings.read("mouse")) * Vector2(1.0, -1.0 if Settings.read("invert") else 1.0))
			view._yaw = wrapf(view._yaw - event.relative.x * speed, -PI, PI)
			view._pitch = clampf(view._pitch - event.relative.y * speed * (-1.0 if Settings.read("invert") else 1.0), -1.3 if view._first else -1.1, 1.3 if view._first else 0.7)
		elif view.master and view.world2d == null and event.button_mask & MOUSE_BUTTON_MASK_RIGHT: # the flat picture does not turn
			view._gm_yaw -= event.relative.x * 0.005
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and view._controls_body():
		if event.pressed and held != 0:
			drop_held()
		elif event.pressed and view._spoken.stage == "confirm":
			view._spoken.cancel(Spoken.REFUSED)
		elif view._aiming.new_way() and not view.master and captured and event.pressed:
			pressed_for = 0.0
			block()
		else:
			pressed_for = -1.0
			precise = event.pressed and captured and view.pointer == null
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN when view.at_hand.notch(event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				pass
			MOUSE_BUTTON_WHEEL_UP:
				view._distance = maxf(2.0, view._distance - 0.4)
				view._gm_height = maxf(7.0, view._gm_height - 1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				view._distance = minf(6.0, view._distance + 0.4)
				view._gm_height = minf(28.0, view._gm_height + 1.0)
			MOUSE_BUTTON_MIDDLE:
				view._send_ping(event.position)
			MOUSE_BUTTON_LEFT:
				if not view._controls_body():
					return
				if not captured:
					view._capture(true) # the first click only takes the mouse
				elif held != 0 and by_click:
					let_go(held)
				else:
					if view.pointer != null: # at what is under it now, not a frame ago
						view.pointer.look()
						view._aim = view._aiming.look()
					strike()


## Whether the mouse turns the look of the hero and strikes.
func _captured() -> bool:
	return view._has_mouse()


# --- keys asked every frame ---------------------------------------------------

func _down(action: String) -> float:
	return float(Input.is_physical_key_pressed(Settings.key(action)))


## Where the keys lead over the floor: the hero, or the look of a master without a body. In 3D ahead is where the look goes; in the
## flat picture up is up, wherever the hero looks.
func move_vector() -> Vector2:
	if view._typing():
		return Vector2.ZERO
	var side := _down("right") - _down("left")
	var ahead := _down("forward") - _down("back")
	var yaw: float = 0.0 if view.world2d != null else view._yaw if view._controls_body() else view._gm_yaw
	var move := Vector2(cos(yaw), -sin(yaw)) * side + Vector2(-sin(yaw), -cos(yaw)) * ahead
	return move.limit_length(1.0) * (view._living.SLOWER if view._living.reading() else 1.0)


func running() -> bool:
	return not precise and not view._living.reading() and _down("run") > 0.0


# --- what is shown while its key is down ----------------------------------------

## The key is down: its place is shown from now on, and it acts when the key is let go.
func hold(number: int, alt: bool) -> void:
	held = number
	held_alt = alt
	held_for = 0.0
	held_gone = false
	by_click = false


func let_go(number: int) -> void:
	if held == number:
		held_gone = true


func drop_held() -> void:
	held = 0
	view._shown = {}
	view._marker.begin()
	view._marker.finish()


## Every frame: a key held long enough is no short press any more. A page that takes the letters lets go of them all.
func hold_on(delta: float) -> void:
	if view._hud.asking() or view._typing() or view._hud.dressing():
		waiting.clear()
	for code: int in waiting.keys():
		var pressed: Dictionary = waiting[code]
		var deed: Dictionary = DEEDS[pressed["hold"]]
		pressed["for"] += delta
		if pressed["for"] >= deed.get("after", Hand.HOLD_AFTER):
			pressed["tap"] = ""
			pressed["for"] = 0.0 if deed.get("again", false) else -INF
			_act(pressed["hold"], pressed["shift"])


## Every frame: the right button held long enough brings the look closer. Not in the flat picture: the camera goes to the pointer by
## itself, and the button is the block alone.
func look_closer(delta: float) -> void:
	if pressed_for >= 0.0 and view.pointer == null:
		pressed_for += delta
		precise = precise or pressed_for >= CLOSER_AFTER


## Every frame after the place is drawn: acts once the key is up and the place was seen.
func act_held(delta: float) -> void:
	if held == 0:
		return
	held_for += delta
	if held_gone and held_for >= SHOWN_FIRST:
		if view._shown["reason"] != "" or not _lets_go_of(held, held_alt):
			use_place(held, held_alt, view._aim, view._shown)
		drop_held()


## Nothing stays pressed in a window that lost the keyboard.
func forget() -> void:
	precise = false
	pressed_for = -1.0
	waiting.clear()
	drop_held()
	hand_up()
	view.ring.close()
	magic_down = false
	view._living.close()


# --- the hero's blows and abilities -----------------------------------------------

## The left button: a second consent, or a blow that takes the unfinished formula back.
func strike() -> void:
	if view._spoken.stage == "confirm":
		view._spoken.confirm()
		return
	view._spoken.by_hand()
	if not view._just_said(0):
		attack(view._aim)


## The left button and the spell of the same name: one command for both. In the new way of
## fighting a blow at arm's length also says where it comes from.
func attack(aim: Dictionary, said := false) -> void:
	var data: Dictionary = view._aiming.wish(aim)
	var stroke: String = view._aiming.stroke(aim)
	if stroke != "":
		data["stroke"] = stroke
	if not _plays(aim, data, said):
		_strike(aim, data)


## A blow at a foe by hand is played first, when there is a card for it. True: the game is open and the command waits for it.
func _plays(aim: Dictionary, data: Dictionary, said := false) -> bool:
	var id := int(data["target"])
	if id == 0 or not view.figures.has(id) or not view.figures.has(view._my_id()) or not _hand_free() or aim.get("clean", aim.get("shot", {}).get("clean", "")) == "" \
			or view._my_state().get("pact", {}).get("beams", 0) != 0:
		return false
	var slot := "strike.melee"
	if aim.has("shot"):
		slot = "strike.ranged" if view.client.snap.get("next", {}).has("strike.ranged") else "strike.spell"
	if said and Gestures.is_one(view._games.offer(slot).get("card", "")): # nobody holds the button
		return false
	var me: Node3D = view.figures[view._my_id()]
	var foe: Node3D = view.figures[id]
	var was := foe.position - me.position
	var off: Vector3 = data["aim"] - foe.position
	if view.pointer != null:
		view.pointer.keeps = id
	return view._games.begin(slot, view._place_of_game(foe), func(game: Dictionary) -> void:
		var now := foe.position - me.position # both have gone on meanwhile, the hand is where it was beside the foe
		data["aim"] = foe.position + off.rotated(Vector3.UP, Vector2(now.x, -now.z).angle() - Vector2(was.x, -was.z).angle())
		data["game"] = game
		_strike(aim, data),
		func() -> bool: return is_instance_valid(foe) and view.figures.get(id) == foe and foe.data["hp"] > 0 and view._my_state().get("hp", 0) > 0, id)


func _strike(aim: Dictionary, data: Dictionary) -> void:
	var stroke: String = data.get("stroke", "")
	view.client.send_command("attack", data)
	if view._predictor.active() and _hand_free() and view._my_state().get("pact", {}).get("beams", 0) == 0:
		view.figures[view._my_id()].swing("beam" if _beaming() else view._aiming.blade_now(aim), stroke)


## The right button in the new way of fighting: whatever is in hand goes up against a blow. The server is told the moment
## the player saw, with its fraction: a window is a few ticks wide.
func block() -> void:
	var state: Dictionary = view._my_state()
	if not _may("fight") or state["hp"] <= 0 or view.client.snap.get("paused", false):
		return
	var tick: float = view._blow_tick()
	if state["prone"] or view.client.snap.get("block", {}).get("ready", 0) > tick: # the strip says why; a closer look needs no refusal
		return
	view.client.send_command("block", {"moment": tick, "side": view._aiming.side()})
	if view._hud.block_bar.press(tick):
		view._hud.toast("Блок не помог: поздно")
	if view._predictor.active():
		view.figures[view._my_id()].block()


func _hand_free() -> bool:
	var state: Dictionary = view._my_state()
	return state.is_empty() or Turns.left(state, Turns.button(state), view._estimated_tick()) == 0.0


## Whether the left button looses the warlock's beams.
func _beaming() -> bool:
	return view._my_state()["kind"] == "warlock" and view._my_state()["weapon"] == "beam"


## Keys 1–4: the server decides whether the class can do it right now.
func ability(number: int, alt: bool) -> void:
	var state: Dictionary = view._my_state()
	if view.master:
		if number == 1 and state.get("kind", "") == "keeper":
			view.client.send_command("wave")
		elif number == 1 and view._aiming.new_way() and C.MONSTERS.get(state.get("kind", ""), {}).get("moves", {}).has("leap"):
			view.client.send_command("leap")
		elif number == 2 and view._aiming.new_way() and C.MONSTERS.get(state.get("kind", ""), {}).get("moves", {}).has("harpoon"):
			view.client.send_command("harpoon")
		return
	if state.is_empty() or view._spoken.pick(number):
		return
	if view._living.reads():
		view._living.bookmark(number)
		return
	view._spoken.by_hand()
	if view._just_said(number):
		return
	var kind: String = state["kind"]
	if kind == "sorcerer" and number == 4 and alt:
		view._magic.toggle()
		return
	if kind == "warlock" and number == 4 and alt:
		view._abyss.toggle()
		return
	if view._placed_ability(kind, number, alt): # shown first, cast when the key is let go
		hold(number, alt)
		return
	if not _lets_go_of(number, alt):
		use(number, alt, view._aim)


## The key of the main bonus action of the class, whichever of 1–4 that lies on: the same press, place and command, with
## Shift too. Only it is no digit, so it chooses nothing among the spells offered.
func quick(other: bool) -> void:
	view._spoken.by_hand()
	if view._living.reads():
		view._living.straight(Abilities.quick(view._my_state()["kind"]))
		return
	var entry: Dictionary = Abilities.ALL[Abilities.quick(view._my_state()["kind"])]
	ability(entry["key"], other or entry.has("alt"))


func let_quick_go() -> void:
	var id := Abilities.quick(view._my_state().get("kind", ""))
	if id != "":
		let_go(Abilities.ALL[id]["key"])


## Whether this would end a concentration, and the player has only been asked about it: see view/thread_ask.gd.
func _lets_go_of(number: int, alt: bool) -> bool:
	var state: Dictionary = view._my_state()
	var id: String = view._tome.at_key(state, number) if number >= GrimoireView.FIRST else ""
	var keeps: String = Abilities.ALL.get(Abilities.pressed(state["kind"], number, alt), {}).get("keeps", "") if id == "" else GrimoireView.G.MARK + id if GrimoireView.G.ALL.get(id, {}).get("keep", false) else ""
	return view._thread.stops(keeps)


## An ability that needs no place on the floor.
func use(number: int, alt: bool, aim: Dictionary) -> void:
	var kind: String = view._my_state()["kind"]
	var target: int = view._aiming.meant(Abilities.pressed(kind, number, alt), aim)
	view.client.send_command("skill", {"n": number, "alt": alt, "target": target, "aim": aim["aim"]}.merged(view._living.sends))


## An ability whose place was shown. Says why nothing happens when the place is wrong.
func use_place(number: int, alt: bool, aim: Dictionary, shown: Dictionary) -> void:
	if shown["reason"] != "":
		view.tell(shown["reason"])
		view._sfx.play("deny")
		return
	if number == KinView.GIFT:
		view._blood.send(view._my_state(), shown, aim)
		return
	if number == GearView.HAND:
		view._gear.send(shown)
		return
	if number >= GrimoireView.FIRST:
		view._tome.send(number, alt, aim, shown)
		return
	var kind: String = view._my_state()["kind"]
	view.client.send_command("skill", {"n": number, "alt": alt or (kind == "wizard" and number == 2),
		"target": shown["target"] if shown.has("shot") else view._aiming.meant(Abilities.pressed(kind, number, alt), aim), "aim": shown["aim"], "yaw": float(shown["yaw"])}.merged(seen(shown)).merged(view._living.sends))


## In the new way a shot also says when it was seen so: the hands tremble by it.
static func seen(shown: Dictionary) -> Dictionary:
	return {"moment": shown["moment"]} if shown.has("shot") else {}


## A prepared spell of the book: shown while the key is down, cast when it is let go.
func from_book(number: int, alt: bool) -> void:
	if view._my_state()["hp"] <= 0:
		return
	view._spoken.by_hand()
	if view._living.reads() and view._tome.at_key(view._my_state(), number) != "":
		view._living.straight(view._tome.at_key(view._my_state(), number))
		return
	if view._tome.press(view._my_state(), number):
		hold(number, alt)


## The key of the species: what it does is chosen with Shift.
func gift(number: int, other: bool) -> void:
	view._spoken.by_hand()
	if view._blood.press(view._my_state(), other, view._aim):
		hold(number, false)


## The thing at hand; another one with Shift.
func item(number: int, other: bool) -> void:
	if view._gear.press(other):
		view._spoken.by_hand()
		hold(number, false)


func potion() -> void:
	view.client.send_command("skill", {"n": 5, "alt": false, "target": view._aiming.thirsty(view._aim), "aim": Vector3.ZERO})


func grip() -> void:
	if view._my_state()["kind"] == "fighter":
		view.client.send_command("skill", {"n": 6, "alt": false, "target": 0, "aim": Vector3.ZERO})


func speak() -> void:
	magic_down = true
	if _may("play"):
		if view._living.reads():
			view._living.open(view._living.leaf, true)
			if view._spoken.voice == null or view._spoken.voice.state != "ready": # the runes do without it
				return
		view._spoken.press()


func fall_silent() -> void:
	if magic_down:
		magic_down = false
		view._spoken.release()
		view._living.let_go()


# --- the hero's other deeds -------------------------------------------------------

func dodge() -> void:
	if not view._controls_body():
		return
	view._living.close()
	if view._my_state().get("prone", false):
		view.client.send_command("stand")
		return
	var move := move_vector()
	var tick: float = view._blow_tick()
	var then: float = view._predictor.comes_at() if view._predictor.active() else tick
	var ready: bool = view._my_state().get("dodge_ready", 0) <= then
	if view._aiming.new_way() and not view.master: # a roll: the server is told the moment the player saw, as with a block
		view.client.send_command("dodge", {"dir": move, "moment": tick})
		ready = ready and Hand.breathless(fresh(), breath_tick(), Hand.ROLL_BREATH) == 0.0 and _may("fight")
		if ready:
			view._hud.breath_bar.press(tick)
	else:
		view.client.send_command("dodge", {"dir": move})
	if view._predictor.active() and ready: # with no key a step back from where the hero looks: on the server that is the yaw of the last step sent, or the one a wind-up holds
		var direction: Vector3 = Vector3(move.x, 0, move.y).normalized() if move.length() > 0.1 else -view._predictor.body.forward()
		view._predictor.start_dodge(view.client.next_input(), direction)


## When the breath will be whole again, with the steps and the rolls the server has not told of yet, and the tick to reckon it at.
func fresh() -> float:
	return view._predictor.fresh() if view._predictor.active() else float(view._my_state().get("fresh", 0))


func breath_tick() -> float:
	return view._predictor.comes_at() if view._predictor.active() else view._blow_tick()


## For how many ticks the run key, which is down, does nothing yet.
func run_left() -> float:
	return view._predictor.run_left() if view._predictor.active() and running() and move_vector() != Vector2.ZERO else 0.0


## Why a dash of a bonus action would be refused now, "" when it would not.
func no_hurry() -> String:
	return Hand.no_dash(fresh(), breath_tick(), view._my_state()["dash"]) if view._aiming.new_way() else ""


## The key of the roll is still down when the roll is over. Whether it comes to anything the server says.
func dash() -> void:
	var state: Dictionary = view._my_state()
	if state["prone"]: # the press was to get up
		return
	view.client.send_command("dash")
	var tick: float = view._estimated_tick()
	var paid: bool = view._predictor.active() and view._predictor.body.dodge_until + Hand.DASH_LATE >= breath_tick() # as sim/roll.gd has it
	if view._predictor.active() and move_vector().length() > 0.1 and Turns.left(state, Turns.ACTION, tick) == 0.0 and state["dash"] <= tick \
			and (paid or Hand.breathless(fresh(), breath_tick(), Hand.DASH_BREATH) == 0.0):
		view._predictor.start_dash(view.client.next_input(), paid)


## One key, and an action each: let go at once it is a way out without a blow after it, held down the hero only keeps out of
## the way. So neither can begin before it is known which it is. What the server refuses costs nothing, and it says why.
func withdraw() -> void:
	view.client.send_command("withdraw")


func elude() -> void:
	view.client.send_command("elude")


func hand(other: bool) -> void:
	if view._my_state().get("ablaze", false):
		view.client.send_command("use")
	elif int(view.client.snap.get("wrest", 0)) > 0: # held by something: the key is held against it, and nothing else is done with it
		wresting = true
		view.client.send_command("use")
	elif view._gear.take():
		pass
	elif other and view._deeds.turn():
		view._sfx.play("ping")
	elif view._deeds.chosen() != "":
		view.client.send_command("try", {"id": view._deeds.chosen()})
	elif not view.at_hand.takes(other):
		view.client.send_command("use")


func hand_up() -> void:
	if wresting:
		wresting = false
		view.client.send_command("use", {"off": true})


func tear() -> void:
	view.client.send_command("break")


func mercy() -> void:
	view.client.send_command("mercy", {"value": not view._my_state().get("mercy", false)})


## R. In the new way it answers what is asked on the screen; the settings are on the same key held down, see next_rule. In
## the old way one press goes through them.
func reaction() -> void:
	if not view._aiming.new_way():
		next_rule()
	elif not answer() and _may("fight"):
		view._hud.toast("Сейчас отвечать не на что. Держите %s, чтобы сменить настройку" % Settings.key_name("rule"))


## Whether there was something to answer.
func answer() -> bool:
	var asked: int = view._hud.answer_bar.press()
	if asked == 0:
		return false
	var blow: Dictionary = view._aiming.chased() # at whoever leaves: it goes where the player points
	view.client.send_command("answer", {"id": asked}.merged({} if blow.is_empty() else {"aim": blow["at"], "stroke": view._aiming.swept()}))
	return true


func next_rule() -> void:
	var state: Dictionary = view._my_state()
	var new_way: bool = view._aiming.new_way()
	var modes := HandView.ways(state["kind"], new_way)
	var chosen := HandView.chosen(state, new_way)
	var next := 0
	for i in modes.size():
		if modes[i][0] == chosen:
			next = (i + 1) % modes.size()
	view.client.send_command("react", {"mode": modes[next][0]})
	view._hud.toast(Settings.key_name("react") + " · " + ("сама: " if new_way and not modes[next][2].is_empty() else "") + HandView.answer(modes[next], new_way))


func reserve() -> void:
	var spend: bool = not view._my_state().get("use_inspiration", true)
	view.client.send_command("insp", {"value": spend})
	view._hud.toast(("Вдохновение и Тактический ум: " if view._my_state()["kind"] == "fighter" else "Вдохновение: ") + ("помогут при провале" if spend else "приберечь"))


func let_spell_go() -> void:
	if view._my_state().get("conc", "") != "":
		view.client.send_command("drop")


func propose() -> void:
	if view._my_state().get("hp", 0) <= 0:
		return
	view._about = view._subject()
	view._about_whom = view._aim["target"]
	view._capture(false)
	view._hud.open_ask("Предложить своё действие · объект: " + str(Proposals.ABOUT[view._about]), "Что делает герой? Enter — мастеру, Esc — отмена", view._wonders())
	view.get_viewport().set_input_as_handled()


# --- pages, the camera and the master's keys ----------------------------------------

func escape() -> void:
	if view._hud.keys.visible:
		view._hud.keys.visible = false
	elif view._hud.dressing():
		view._dress()
	elif view._gear.panel.visible:
		view._gear.close()
	elif view.world2d != null and view._hud.reading(): # there it has taken the mouse, as the bag does
		sheet()
	elif held != 0:
		drop_held()
	elif view._spoken.busy():
		view._spoken.cancel(Spoken.TAKEN_BACK)
	else:
		var open: bool = not view._hud.menu_open()
		view._hud.set_menu(open)
		view._capture(not open and view._controls_body())


## Every key there is. Nothing stops for it.
func list() -> void:
	view._hud.keys.toggle(view)


func meter() -> void:
	view._toggle_meter()


func ready() -> void:
	if view.practice != null and _may("play"):
		view.practice.skip()
		return
	if _may("play") and view.client.snap.get("phase", "") == "lobby":
		view.client.send_command("ready", {"value": not view._mine_in_roster().get("ready", false)})


func book() -> void:
	view._gear.close()
	view._tome.toggle()


func bag() -> void:
	view._tome.close()
	view._gear.toggle()


func eyes() -> void:
	if view._controls_body():
		view._first = not view._first
		view._hud.toast("Вид из глаз" if view._first else "Вид из-за плеча")


func shoulder() -> void:
	view._shoulder = -view._shoulder


func sheet() -> void:
	view._hud.toggle_sheet(view._sheet(), view._party())


## Everything the hero can do, for as long as the key is down.
func open_ring() -> void:
	drop_held()
	view.ring.open()


func shut_ring() -> void:
	view.ring.close(true)


func outfit() -> void:
	view._dress()


func chat() -> void:
	view._chatting = true
	drop_held()
	view._capture(false)
	view._hud.open_ask("Сообщение всем · Enter — отправить, Esc — отмена", "Ваше сообщение")
	view.get_viewport().set_input_as_handled()


func release() -> void:
	if view._body_id != 0:
		view.client.send_command("release")


## The foe in the master's hands backs away, as a hero does on the same key.
func fall_back() -> void:
	if view._body_id != 0:
		view.client.send_command("withdraw")


func director() -> void:
	view._hud.toggle_director()


func tools() -> void:
	view._hud.toggle_tools()
