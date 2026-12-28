extends RefCounted
## The windows in the frames of the interface (view/windows.gd): nothing leaves the screen or loses the end of its words, whoever the hero is,
## in the windows and with the letters players have; and every button that was there is there.

const C := preload("res://core/config.gd")
const Kin := preload("res://core/kin.gd")
const Menu := preload("res://view/menu.gd")
const Creator := preload("res://view/creator.gd")
const Settings := preload("res://view/settings.gd")
const SettingsPanel := preload("res://view/settings_panel.gd")
const Items := preload("res://core/items.gd")
const Windows := preload("res://view/windows.gd")
const GamePanel := preload("res://view/games/panel.gd")
const Host := preload("res://view/games/host.gd")

const ROOMS := [[Vector2i(1366, 768), 1.0], [Vector2i(1366, 768), 1.3], [Vector2i(1920, 1080), 1.0], [Vector2i(1920, 1080), 1.3], [Vector2i(1280, 720), 1.0]]
const BUTTONS := ["Подключиться", "Создать по Wi-Fi", "Тренировка", "Настройки", "Выход", "Лицо, волосы", "Показать в движении"]
const FIELDS := ["Ваше имя", "Приглашение", "Адрес", "Порт", "Код"]

var t: SceneTree


class Desk:
	extends Node
	func host(_port: int) -> void:
		pass


func run(tree: SceneTree) -> void:
	t = tree
	var was := [t.root.size, t.root.content_scale_factor, Settings.flat, Settings.read("text")]
	Settings.flat = true
	await _menus()
	await _makers()
	_pictures()
	t.root.size = was[0]
	Settings.flat = was[2]
	Settings.values["text"] = was[3]
	t.root.content_scale_factor = was[1]


func _room(size: Vector2i, text: float) -> Rect2:
	t.root.size = size
	Settings.values["text"] = text
	Settings.fit(t.root)
	return t.root.get_visible_rect()


func _frames(count: int) -> void:
	for i in count:
		await t.process_frame


## Everything one reads or presses is inside the room and as wide as its words.
func _is_whole(window: Node, room: Rect2, where: String) -> void:
	var bad := []
	for node: Node in window.find_children("*", "Control", true, false):
		var one := node as Control
		if not one.is_visible_in_tree() or not (one is Label or one is Button or one is LineEdit) or _rolls(one):
			continue
		var need := one.get_combined_minimum_size()
		if not room.grow(0.5).encloses(one.get_global_rect()) or need.x > one.size.x + 0.5 or need.y > one.size.y + 0.5 or one is Button and one.clip_text:
			bad.append([one.get("text"), one.get_global_rect()])
	t.check(bad.is_empty(), "%s: all of it is seen in %s: %s" % [where, room.size, bad.slice(0, 4)])


func _rolls(one: Control) -> bool:
	var up := one.get_parent()
	while up != null:
		if up is ScrollContainer:
			return true
		up = up.get_parent()
	return false


func _menus() -> void:
	Menu._known = true
	for case: Array in ROOMS:
		var room := _room(case[0], case[1])
		for kin: String in Kin.ALL:
			for line: String in Kin.ALL[kin]["lines"]:
				var cls: int = (Kin.ALL.keys().find(kin) * 5 + Kin.ALL[kin]["lines"].keys().find(line)) % C.HEROES.size()
				Menu.last = {"name": "", "invite": "", "address": "127.0.0.1", "port": C.PORT, "code": "", "cls": cls, "looks": {}, "kin": kin, "lines": {kin: line}, "guise": {}, "bio": ""}
				var desk := Desk.new()
				var menu := Menu.new()
				t.root.add_child(menu)
				menu.setup(desk, "Связь прервалась" if line == "" else "")
				await _frames(3)
				_is_whole(menu, room, "the menu, %s %s, %s" % [kin, line, C.HEROES.keys()[cls]])
				if line == Kin.ALL[kin]["lines"].keys()[0] and kin == "human":
					var said := menu.find_children("*", "Button", true, false).filter(func(one: Button) -> bool: return one.is_visible_in_tree()).map(func(one: Button) -> String: return one.text)
					for text: String in BUTTONS:
						t.check(said.any(func(one: String) -> bool: return one.begins_with(text)), "the button «%s» is there" % text)
					var fields := menu.find_children("*", "LineEdit", true, false).map(func(one: LineEdit) -> String: return one.placeholder_text)
					for text: String in FIELDS:
						t.check(fields.any(func(one: String) -> bool: return one.begins_with(text)), "the field «%s» is there" % text)
				menu.queue_free()
				desk.free()
				await _frames(1)
	t.groups_done += 1


func _makers() -> void:
	for case: Array in ROOMS:
		var room := _room(case[0], case[1])
		var maker := Creator.new()
		t.root.add_child(maker)
		maker.setup()
		maker.open({"cls": "sorcerer", "look": "", "kin": "dragonborn", "line": "", "guise": {}, "name": "Мирон", "bio": "Вырос на маяке."})
		for page: String in Creator.PAGES:
			maker.open_page(page)
			await _frames(3)
			_is_whole(maker, room, "the maker of heroes, %s" % page)
		maker.queue_free()
		var settings := SettingsPanel.new()
		t.root.add_child(settings)
		settings.flatten()
		settings.open()
		await _frames(3)
		settings.position = (room.size - settings.size) / 2.0
		await _frames(1)
		_is_whole(settings, room, "the settings")
		settings.queue_free()
		await _frames(1)
	t.groups_done += 1


## A picture for every thing that has one, a frame for every small game, and one look for all the windows.
func _pictures() -> void:
	for kind: String in Items.ALL:
		t.check(Windows.Frames.big(Windows.thing(kind)) != null, "%s has a picture, or lies in a bag" % kind)
	t.check(Items.ALL.keys().filter(func(kind: String) -> bool: return Windows.thing(kind).begins_with("items/")).size() >= 40, "nearly every thing has its own")
	for file: String in DirAccess.get_files_at("res://view/games"):
		if file.ends_with("_panel.gd") and ResourceLoader.exists("res://core/games/%s.gd" % file.trim_suffix("_panel.gd")) and file != "book_panel.gd":
			t.check(Windows.Frames.box("ui/" + GamePanel.FRAMES.get(file.trim_suffix("_panel.gd"), "")) != null, "%s has its frame" % file)
	for paper: bool in [false, true]:
		var look := Windows.theme(paper)
		t.check(look.get_stylebox("panel", "PanelContainer") is StyleBoxTexture and look == Windows.theme(paper), "one theme for all")
	t.groups_done += 1
