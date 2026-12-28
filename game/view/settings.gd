extends RefCounted
## What each player sets for themselves. Kept in one file next to the saves, without
## invitations or codes. Nothing here reaches the server or changes a rule.

const Voice := preload("res://voice/voice.gd")

static var path := "user://settings.cfg"

const DEFAULTS := {"fov": 70.0, "mouse": 1.0, "invert": false, "volume": 0.8, "text": 1.0, "flashes": true, "shake": true, "fewer": false,
	"shadows": true, "quality": 1, "fullscreen": false,
	"ways": {}, "ways_told": false, "schooled": false, "feel": "plain", "gestures": true, "tap_late": 0, "mic": false, "mic_device": "Default", "mic_gain": 1.0, "mic_auto": false}
const LIMITS := {"fov": [55.0, 100.0, 1.0], "mouse": [0.2, 3.0, 0.05], "volume": [0.0, 1.0, 0.05], "text": [0.8, 1.3, 0.05], "mic_gain": [0.5, 4.0, 0.1]}

## Physical keys, so they stay in place with a Russian layout. Esc, Enter, F3 and the
## mouse buttons are fixed.
const ACTIONS := {
	"forward": ["Вперёд", KEY_W], "back": ["Назад", KEY_S], "left": ["Влево", KEY_A], "right": ["Вправо", KEY_D],
	"run": ["Бег", KEY_SHIFT], "dodge": ["Уход (перекат), встать", KEY_SPACE], "withdraw": ["Отход (новый бой)", KEY_X],
	"skill1": ["Умение 1", KEY_1], "skill2": ["Умение 2", KEY_2], "skill3": ["Умение 3", KEY_3], "skill4": ["Умение 4", KEY_4],
	"book": ["Гримуар", KEY_K], "book1": ["Заклинание 1", KEY_7], "book2": ["Заклинание 2", KEY_8], "book3": ["Заклинание 3", KEY_9], "book4": ["Заклинание 4", KEY_0],
	"magic": ["Книга и голос (держать)", KEY_CTRL],
	"potion": ["Зелье лечения", KEY_5], "item": ["Предмет под рукой (Shift — другой)", KEY_6], "bag": ["Сумка и снаряжение", KEY_I], "grip": ["Сменить хват (воин)", KEY_B],
	"use": ["Действие", KEY_E], "gift": ["Дар вида (Shift — другой)", KEY_G], "force": ["Рвануть верёвку", KEY_U], "react": ["Реакция", KEY_R],
	"mercy": ["Брать живым", KEY_C], "propose": ["Своё действие", KEY_F], "drop": ["Отпустить заклинание", KEY_Z],
	"reserve": ["Беречь вдохновение и дыхание", KEY_H], "eyes": ["Вид из глаз", KEY_V], "shoulder": ["Другое плечо (старый бой)", KEY_Q],
	"quick": ["Главное бонусное действие (новый бой)", KEY_Q],
	"sheet": ["Лист и журнал", KEY_TAB], "outfit": ["Облик (в комнате)", KEY_O], "chat": ["Чат", KEY_T],
	"release": ["Мастер: вернуть ИИ", KEY_X], "director": ["Мастер: миссия", KEY_M], "tools": ["Мастер: импровизация", KEY_N],
}
## What the same keys do in the new way of fighting (core/combat.gd) when they are held down: [the name, the action
## whose key it lies on until the player moves it]. A short press of that key is still its action. One key has
## at most one of each for one person, see bind().
const HOLDS := {"dash": ["Рывок", "dodge"], "elude": ["Уклонение", "withdraw"], "swap": ["Другое плечо", "eyes"], "rule": ["Реакция: следующая настройка", "react"], "ring": ["Круг всех действий", "sheet"],
	"fall_back": ["Мастер: враг отходит", "release"]}
## These need the going down and the letting go of their key for themselves: nothing else can be held on it.
const WHOLE := ["forward", "back", "left", "right", "run", "skill1", "skill2", "skill3", "skill4", "book1", "book2", "book3", "book4", "gift", "item", "magic", "quick", "use"]
const OLD_ONLY := ["shoulder"] # in the new way it is held on another key
const NEW_ONLY := ["withdraw", "quick"] # and all of HOLDS
## The master has no hero and a hero has no master's panel, so one of each may lie on one key: nobody has both. The other
## keys of a hero do not share theirs.
const MASTERS := ["release", "director", "tools", "fall_back"]
const HEROS := ["withdraw", "elude", "ring"]
const FLAT := {"eyes": "Один раз иначе: кубиком или руками"} # what the key of one of those does there instead
const ONLY_3D := ["eyes", "shoulder", "swap"] # the flat picture has no camera behind the hero: there they do nothing
const BASE := Vector2(1366, 768) # the window of the project
const LEAST_ROOM := Vector2(1050, 590) # what the pages are made to fit into
const SPARE := [KEY_U, KEY_Y, KEY_J, KEY_L, KEY_P, KEY_K, KEY_7, KEY_8, KEY_9, KEY_0, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10]
const FIXED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_F1, KEY_F3]

static var flat := false # this launch shows the world as a flat picture: main.gd says so
static var values: Dictionary = DEFAULTS.duplicate()
static var profile := {"name": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
static var pages: Dictionary = {} # class -> {"keys": [ids], "picks": {id: way}} of the grimoire
static var _keys: Dictionary = {} # action -> physical key, only what differs from the default
static var _apart: Dictionary = {} # the same of HOLDS


static func read(name: String) -> Variant:
	return values[name]


static func put(name: String, value: Variant) -> void:
	if LIMITS.has(name):
		value = clampf(float(value), LIMITS[name][0], LIMITS[name][1])
	values[name] = value


static func key(action: String) -> int:
	if HOLDS.has(action):
		return int(_apart.get(action, key(HOLDS[action][1])))
	return int(_keys.get(action, ACTIONS[action][1]))


## Whether these two never meet, whatever key they are on: of different people, or of different ways of fighting.
static func apart(one: String, other: String) -> bool:
	return one in MASTERS and other in HEROS or one in HEROS and other in MASTERS \
		or one in OLD_ONLY and _only_new(other) or _only_new(one) and other in OLD_ONLY


static func _only_new(action: String) -> bool:
	return action in NEW_ONLY or HOLDS.has(action)


## What a press of this key does, "" when nothing.
static func action_of(code: int, new_way := false, master := false) -> String:
	for action: String in ACTIONS:
		if key(action) == code and action not in (OLD_ONLY if new_way else NEW_ONLY) and not (new_way and action in (HEROS if master else MASTERS)):
			return action
	return ""


## What it does held down, in the new way.
static func hold_of(code: int, master := false) -> String:
	for action: String in HOLDS:
		if key(action) == code and action not in (HEROS if master else MASTERS):
			return action
	return ""


static func key_name(action: String) -> String:
	var code := key(action)
	return {KEY_SPACE: "Пробел", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt"}.get(code, OS.get_keycode_string(code)) as String


## Two actions that may meet never share a key: the two keys change places with all that is on them. Otherwise the action
## moves, and what is held down on its key goes with it. An action that is held down moves alone, and not to a key that is
## needed whole.
static func bind(action: String, code: int) -> bool:
	if code == 0 or code in FIXED or not (ACTIONS.has(action) or HOLDS.has(action)):
		return false
	var old := key(action)
	if HOLDS.has(action):
		if action_of(code, true) in WHOLE:
			return false
		var held := _on(code).filter(func(other: String) -> bool: return HOLDS.has(other))
		var moves: Array = [action]
		if not held.all(func(other: String) -> bool: return apart(action, other)): # with whatever else is held on it, or the two that change places would meet a third
			moves = _on(old).filter(func(other: String) -> bool: return HOLDS.has(other))
			for other: String in held:
				_apart[other] = old
		for other: String in moves:
			_apart[other] = code
		return true
	if code == old:
		return true
	var ours := _on(old)
	var theirs := _on(code)
	if theirs.all(func(other: String) -> bool: return apart(action, other)):
		ours = ours.filter(func(other: String) -> bool: return other == action or HOLDS.has(other) and not apart(action, other))
		theirs.clear()
	for other in ours:
		(_apart if HOLDS.has(other) else _keys)[other] = code
	for other in theirs:
		(_apart if HOLDS.has(other) else _keys)[other] = old
	return true


## Everything on this key, in both ways and for everybody.
static func _on(code: int) -> Array[String]:
	var out: Array[String] = []
	out.assign((ACTIONS.keys() + HOLDS.keys()).filter(func(action: String) -> bool: return key(action) == code))
	return out


static func reset_keys() -> void:
	_keys.clear()
	_apart.clear()


static func restore() -> void:
	values = DEFAULTS.duplicate()
	reset_keys()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for name: String in DEFAULTS:
		var saved: Variant = file.get_value("view", name, DEFAULTS[name])
		if typeof(saved) == typeof(DEFAULTS[name]):
			put(name, saved)
	values["quality"] = clampi(values["quality"], 0, 2)
	_restore_keys(file)
	for name: String in profile:
		var saved: Variant = file.get_value("profile", name, profile[name])
		if typeof(saved) == typeof(profile[name]):
			profile[name] = saved
	pages.clear()
	for kind: String in file.get_section_keys("book") if file.has_section("book") else PackedStringArray():
		var page: Variant = file.get_value("book", kind)
		if page is Dictionary and page.get("keys", []) is Array and page.get("picks", {}) is Dictionary:
			pages[kind] = {"keys": page.get("keys", []).filter(func(id: Variant) -> bool: return id is String), "picks": page.get("picks", {})}


## What the server says about a key: it writes the action in braces and does not know what the player has bound it to.
static func spelled(text: String) -> String:
	for action: String in ACTIONS:
		text = text.replace("{%s}" % action, key_name(action))
	return text


## What the player chose stays. An action the file does not know yet, because it came with a
## newer version, takes its usual key, or a spare one when that is busy. A damaged entry
## brings all the usual keys back: no action may be left without one.
static func _restore_keys(file: ConfigFile) -> void:
	var taken := {} # key -> what is on it
	var fits := func(action: String, code: int) -> bool: return taken.get(code, []).all(func(other: String) -> bool: return apart(action, other))
	var fresh: Array[String] = []
	for action: String in ACTIONS:
		if not file.has_section_key("keys", action):
			fresh.append(action)
			continue
		var code: Variant = file.get_value("keys", action)
		if action == "force" and code is int and code == KEY_G and not file.has_section_key("keys", "gift"):
			fresh.append(action) # not a choice: that was its usual key before the gifts came
			continue
		if not code is int or code == 0 or code in FIXED or not fits.call(action, code):
			_keys.clear()
			return
		taken.get_or_add(code, []).append(action)
		if code != ACTIONS[action][1]:
			_keys[action] = code
	for action in fresh:
		var spare: Array = [ACTIONS[action][1]] + SPARE.filter(func(code: int) -> bool: return not ACTIONS.values().any(func(entry: Array) -> bool: return entry[1] == code))
		for code: int in spare:
			if fits.call(action, code):
				taken.get_or_add(code, []).append(action)
				if code != ACTIONS[action][1]:
					_keys[action] = code
				break
	for held: String in HOLDS:
		var code: Variant = file.get_value("holds", held, 0)
		if code is int and code != 0 and code not in FIXED:
			_apart[held] = code
	if _crowded():
		_apart.clear()


## Whether two things are held on one key, or one on a key that is needed whole: only a damaged file says so.
static func _crowded() -> bool:
	return HOLDS.keys().any(func(held: String) -> bool: return action_of(key(held), true) in WHOLE or hold_of(key(held), held in MASTERS) != held)


static func store() -> void:
	var file := ConfigFile.new()
	for name: String in values:
		file.set_value("view", name, values[name])
	for action: String in ACTIONS:
		file.set_value("keys", action, key(action))
	for held: String in _apart:
		file.set_value("holds", held, key(held))
	for name: String in profile:
		file.set_value("profile", name, profile[name])
	for kind: String in pages:
		file.set_value("book", kind, pages[kind])
	file.save(path)


## How much larger the interface is drawn than the engine would by the window alone. At the usual size of the text a pixel of its pictures is
## a whole number of pixels of the screen, or the frames would be uneven; and a window always has the room the pages need.
static func scale_for(size: Vector2) -> float:
	var own := minf(size.x / BASE.x, size.y / BASE.y)
	if size.x < LEAST_ROOM.x or size.y < LEAST_ROOM.y: # too small for anything but shrinking all of it
		return float(values["text"])
	var whole := maxf(1.0, roundf(own * 2.0) / 2.0) # a pixel of a picture is two of the interface
	return minf(whole * float(values["text"]), minf(size.x / LEAST_ROOM.x, size.y / LEAST_ROOM.y)) / own


static func fit(window: Window) -> void:
	var now := scale_for(window.size)
	if not is_equal_approx(window.content_scale_factor, now):
		window.content_scale_factor = now


## Everything that is not read frame by frame.
static func apply(tree: SceneTree) -> void:
	var volume: float = values["volume"]
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.0)
	var window := tree.root
	fit(window)
	hear()
	var quality: int = values["quality"]
	window.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	window.scaling_3d_scale = [0.7, 1.0, 1.0][quality]
	for sun: Node in tree.get_nodes_in_group("sun"):
		(sun as DirectionalLight3D).shadow_enabled = values["shadows"]
	if DisplayServer.get_name() != "headless":
		var mode := Window.MODE_FULLSCREEN if values["fullscreen"] else Window.MODE_WINDOWED
		if (window.mode == Window.MODE_FULLSCREEN) != values["fullscreen"]:
			window.mode = mode


## The microphone opens only when the player asked for it.
static func hear() -> void:
	var voice: Node = Voice.current
	if voice == null:
		return
	voice.gain = values["mic_gain"]
	voice.auto = values["mic_auto"]
	if values["mic"]:
		voice.start(values["mic_device"])
	elif voice.state != "off":
		voice.stop()
