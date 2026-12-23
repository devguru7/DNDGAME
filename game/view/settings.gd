extends RefCounted
## What each player sets for themselves. Kept in one file next to the saves, without
## invitations or codes. Nothing here reaches the server or changes a rule.

const Voice := preload("res://voice/voice.gd")

static var path := "user://settings.cfg"

const DEFAULTS := {"fov": 70.0, "mouse": 1.0, "invert": false, "volume": 0.8, "text": 1.0, "flashes": true, "shake": true,
	"shadows": true, "quality": 1, "fullscreen": false,
	"mic": false, "mic_device": "Default", "mic_gain": 1.0, "mic_auto": false}
const LIMITS := {"fov": [55.0, 100.0, 1.0], "mouse": [0.2, 3.0, 0.05], "volume": [0.0, 1.0, 0.05], "text": [0.8, 1.3, 0.05], "mic_gain": [0.5, 4.0, 0.1]}

## Physical keys, so they stay in place with a Russian layout. Esc, Enter, F3 and the
## mouse buttons are fixed.
const ACTIONS := {
	"forward": ["Вперёд", KEY_W], "back": ["Назад", KEY_S], "left": ["Влево", KEY_A], "right": ["Вправо", KEY_D],
	"run": ["Бег", KEY_SHIFT], "dodge": ["Уход, встать", KEY_SPACE],
	"skill1": ["Умение 1", KEY_1], "skill2": ["Умение 2", KEY_2], "skill3": ["Умение 3", KEY_3], "skill4": ["Умение 4", KEY_4],
	"book": ["Гримуар", KEY_K], "book1": ["Заклинание 1", KEY_7], "book2": ["Заклинание 2", KEY_8], "book3": ["Заклинание 3", KEY_9], "book4": ["Заклинание 4", KEY_0],
	"magic": ["Книга и голос (держать)", KEY_CTRL],
	"potion": ["Зелье лечения", KEY_5], "item": ["Предмет под рукой (Shift — другой)", KEY_6], "bag": ["Сумка и снаряжение", KEY_I], "grip": ["Сменить хват (воин)", KEY_B],
	"use": ["Действие", KEY_E], "gift": ["Дар вида (Shift — другой)", KEY_G], "force": ["Рвануть верёвку", KEY_U], "react": ["Режим реакции", KEY_R],
	"mercy": ["Брать живым", KEY_C], "propose": ["Своё действие", KEY_F], "drop": ["Отпустить заклинание", KEY_Z],
	"reserve": ["Беречь вдохновение и дыхание", KEY_H], "eyes": ["Вид из глаз", KEY_V], "shoulder": ["Другое плечо", KEY_Q],
	"sheet": ["Лист и журнал", KEY_TAB], "outfit": ["Облик (в комнате)", KEY_O], "chat": ["Чат", KEY_T],
	"release": ["Мастер: вернуть ИИ", KEY_X], "director": ["Мастер: миссия", KEY_M], "tools": ["Мастер: импровизация", KEY_N],
}
const SPARE := [KEY_U, KEY_Y, KEY_J, KEY_L, KEY_P, KEY_K, KEY_7, KEY_8, KEY_9, KEY_0, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10]
const FIXED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_F3]

static var values: Dictionary = DEFAULTS.duplicate()
static var profile := {"name": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
static var pages: Dictionary = {} # class -> {"keys": [ids], "picks": {id: way}} of the grimoire
static var _keys: Dictionary = {} # action -> physical key, only what differs from the default


static func read(name: String) -> Variant:
	return values[name]


static func put(name: String, value: Variant) -> void:
	if LIMITS.has(name):
		value = clampf(float(value), LIMITS[name][0], LIMITS[name][1])
	values[name] = value


static func key(action: String) -> int:
	return int(_keys.get(action, ACTIONS[action][1]))


static func action_of(code: int) -> String:
	for action: String in ACTIONS:
		if key(action) == code:
			return action
	return ""


static func key_name(action: String) -> String:
	var code := key(action)
	return {KEY_SPACE: "Пробел", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt"}.get(code, OS.get_keycode_string(code)) as String


## Two actions never share a key: the other one takes the old key instead.
static func bind(action: String, code: int) -> bool:
	if code == 0 or code in FIXED or not ACTIONS.has(action):
		return false
	var other := action_of(code)
	if other != "" and other != action:
		_keys[other] = key(action)
	_keys[action] = code
	return true


static func reset_keys() -> void:
	_keys.clear()


static func restore() -> void:
	values = DEFAULTS.duplicate()
	_keys.clear()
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


## What the player chose stays. An action the file does not know yet, because it came with a
## newer version, takes its usual key, or a spare one when that is busy. A damaged entry
## brings all the usual keys back: no action may be left without one.
static func _restore_keys(file: ConfigFile) -> void:
	var taken := {}
	var fresh: Array[String] = []
	for action: String in ACTIONS:
		if not file.has_section_key("keys", action):
			fresh.append(action)
			continue
		var code: Variant = file.get_value("keys", action)
		if action == "force" and code is int and code == KEY_G and not file.has_section_key("keys", "gift"):
			fresh.append(action) # not a choice: that was its usual key before the gifts came
			continue
		if not code is int or code == 0 or code in FIXED or taken.has(code):
			_keys.clear()
			return
		taken[code] = true
		if code != ACTIONS[action][1]:
			_keys[action] = code
	for action in fresh:
		var spare: Array = [ACTIONS[action][1]] + SPARE.filter(func(code: int) -> bool: return not ACTIONS.values().any(func(entry: Array) -> bool: return entry[1] == code))
		for code: int in spare:
			if not taken.has(code):
				taken[code] = true
				if code != ACTIONS[action][1]:
					_keys[action] = code
				break


static func store() -> void:
	var file := ConfigFile.new()
	for name: String in values:
		file.set_value("view", name, values[name])
	for action: String in ACTIONS:
		file.set_value("keys", action, key(action))
	for name: String in profile:
		file.set_value("profile", name, profile[name])
	for kind: String in pages:
		file.set_value("book", kind, pages[kind])
	file.save(path)


## Everything that is not read frame by frame.
static func apply(tree: SceneTree) -> void:
	var volume: float = values["volume"]
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.0)
	var window := tree.root
	window.content_scale_factor = values["text"]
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
