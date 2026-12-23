extends "res://tests/test_view.gd"
## How a hero looks: the tables of the editor, the pieces on the figures, the way through the
## server, the save file and a late arrival, and the editor itself.

const Figure := preload("res://view/figure.gd")
const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")
const Physique := preload("res://view/physique.gd")
const Creator := preload("res://view/creator.gd")
const Heroes := preload("res://view/heroes.gd")
const Menu := preload("res://view/menu.gd")
const Settings := preload("res://view/settings.gd")
const Save := preload("res://sim/save.gd")
const Match := preload("res://sim/match.gd")


class Desk extends Node: # stands where main.gd stands
	var asked: Dictionary = {}

	func join(target: Dictionary) -> void:
		asked = target


func run(tree: SceneTree) -> void:
	t = tree
	Heroes.path = "user://heroes-test-%d.json" % OS.get_process_id()
	Settings.path = "user://settings-guise-%d.cfg" % OS.get_process_id()
	_tables()
	_words()
	await _figures()
	_rules()
	await _editor()
	await _table()
	for path: String in [Heroes.path, Heroes.path + ".broken", Settings.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _bloods() -> Array:
	var out := [["", ""]]
	for kin: String in Kin.ALL:
		for line: String in Kin.ALL[kin]["lines"]:
			out.append([kin, line])
	return out


func _tables() -> void:
	for cls: String in C.LOOKS:
		for entry: Array in C.LOOKS[cls]:
			var head: Array = Guise.HEADS.get("%s:%s" % [cls, entry[0]], [])
			t.check(head.size() == 4 and head[0] in [0, 1, 2] and Guise.HAIR.has(head[2]) and Guise.BEARDS.has(head[3]) and (head[1] != "" or head[0] == 2), "%s %s says what covers the head: %s" % [cls, entry[0], head])
	var known := 0
	for blood: Array in _bloods():
		for part: String in Guise.PARTS:
			for id: String in Guise.options(part, blood[0], blood[1]):
				known += 1
				var hex := Guise.colour(part, blood[0], blood[1], id)
				if Guise.title(part, blood[0], blood[1], id) == "" or (hex != "" and not Color.html_is_valid(hex)) or ("=" in id or ";" in id or id.length() > 12):
					t.check(false, "a broken choice: %s %s %s" % [blood, part, id])
				if Physique.PIECES.has(part) and not (Physique.PIECES[part] as Dictionary).has(id) and id not in ["bald", "none"]:
					t.check(false, "nothing is carved for %s=%s" % [part, id])
	t.check(known > 1000, "every choice of every species: %d" % known)
	var trim := (load("res://assets/figures/trim.glb") as PackedScene).instantiate()
	for part: String in Physique.PIECES:
		for id: String in Physique.PIECES[part]:
			t.check(trim.find_child(Physique.PIECES[part][id] + "Shape", true, false) is MeshInstance3D, "carved: " + Physique.PIECES[part][id])
	trim.free()
	for scheme: Array in Guise.HARMONIES:
		t.check(Guise.HAIR_COLOURS.has(scheme[0]) and Guise.EYES.has(scheme[1]) and Guise.DYES.has(scheme[2]) and Guise.INK_COLOURS.has(scheme[3]), "a scheme of known colours: %s" % [scheme])
	t.groups_done += 1


## What travels is one line, and a line from outside can only choose from the tables.
func _words() -> void:
	var full := {}
	for part: String in Guise.PARTS: # the longest line there can be
		for blood: Array in _bloods():
			for id: String in Guise.options(part, blood[0], blood[1]):
				if id.length() > str(full.get(part, "")).length():
					full[part] = id
	t.check(Guise.write(full).length() <= Guise.LINE_LIMIT and Guise.read(Guise.write(full)) == full, "the longest line fits: %d" % Guise.write(full).length())
	t.check(Guise.write({"dye": "teal", "hair": "bun"}) == Guise.write({"hair": "bun", "dye": "teal"}), "the order of choices does not matter")
	t.check(Guise.clean("hair=bun;horns=ram;ears=up", "human", "skilled") == "hair=bun", "a human grows no horns")
	t.check(Guise.clean("hair=bun;horns=ram", "tiefling", "infernal") == "hair=bun;horns=ram", "a tiefling does")
	t.check(Guise.clean("horns=ram;hair=long;skin=pale", "dragonborn", "red") == "skin=pale;horns=ram", "a dragonborn has no hair")
	t.check(Guise.clean("skin=ash", "elf", "wood") == "" and Guise.clean("skin=ash", "elf", "drow") == "skin=ash", "ash is the skin of a drow")
	for bad: String in ["", ";;;", "=", "hair", "hair=", "hair=../../x", "hair=bun=long", "none=none", "HAIR=bun", "x".repeat(5000), "hair=\nbun", "gear=on"]:
		t.check(Guise.clean(bad, "human", "skilled") == "", "nothing comes of %s" % bad.left(20).c_escape())
	t.check(Guise.clean("hair=bun;hair=long", "", "") == "hair=long", "the last word counts, and a hero of an old save is a human")
	t.check(Guise.clean_bio("  Вырос\n\nна\tмаяке. ") == "Вырос на маяке." and Guise.clean_bio("я".repeat(900)).length() == Guise.BIO_LIMIT, "a story is one short paragraph")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for blood: Array in _bloods():
		var seen := {}
		var sound := true
		for i in 40:
			var line := Guise.write(Guise.random(blood[0], blood[1], rng))
			sound = sound and Guise.clean(line, blood[0], blood[1]) == line and line.length() <= Guise.LINE_LIMIT
			seen[line] = true
		t.check(sound and seen.size() > 35, "chance gives %s only what it can wear, each time anew: %d of 40" % [blood, seen.size()])
	t.groups_done += 1


func _figure(outfit: String, origin: String, chosen: Dictionary) -> Figure:
	var figure := Figure.new()
	figure.on_map = false
	figure.build(outfit.get_slice(":", 0), outfit.get_slice(":", 1), "", origin, Guise.write(chosen))
	t.root.add_child(figure)
	figure.set_process(false)
	return figure


## [the pieces on a figure, mark -> its colours on everything that is not metal]
func _seen(figure: Figure, only := "") -> Array:
	var pieces: Array = []
	var tints := {}
	for name: String in figure._joints:
		if name == "root" or (only != "" and name != only):
			continue
		for child: Node in (figure._joints[name] as Node).get_children():
			if not child is MeshInstance3D:
				continue
			if str(child.name).begins_with("Trim"):
				pieces.append(str(child.name).trim_prefix("Trim").trim_suffix("Shape"))
			var mesh := (child as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				if mesh.surface_get_material(i) != null and mesh.surface_get_material(i).resource_name == "Metal":
					continue
				var arrays := mesh.surface_get_arrays(i)
				for corner: int in arrays[Mesh.ARRAY_INDEX]:
					var tint: Color = arrays[Mesh.ARRAY_COLOR][corner]
					var mark := roundi(tint.a * 10.0)
					if mark < 10:
						tints.get_or_add(mark, {})[tint.to_html(false)] = true
	return [pieces, tints]


## What the editor says is covered is not drawn, and everything else is.
func _figures() -> void:
	var example := {"hair": "bun", "beard": "goatee", "face": "sharp", "scar": "eye", "ink": "runes"}
	var wrong: Array = []
	for outfit: String in Guise.HEADS:
		for bare: bool in [false, true]:
			var chosen := example.duplicate()
			if bare:
				chosen["gear"] = "off"
			var figure := _figure(outfit, "human:skilled", chosen)
			var pieces: Array = _seen(figure, "Head")[0]
			for part: String in example:
				var promised := Guise.hidden(part, outfit, chosen, "human") == ""
				if promised != pieces.has(Physique.PIECES[part][example[part]]):
					wrong.append("%s %s bare=%s" % [outfit, part, bare])
			if (bare and Guise.head(outfit)[1] != "") != pieces.has("Bare"):
				wrong.append("%s head bare=%s" % [outfit, bare])
			figure.free()
		await t.process_frame
	t.check(wrong.is_empty(), "72 heads show what the editor promises: %s" % [wrong])

	var hair := Guise.HAIR_COLOURS["red"][1] as String
	var figure := _figure("barbarian:breaker", "human:skilled", {"skin": "ebony", "hair": "long", "tint": "red", "beard": "none", "eyes": "green", "dye": "teal"})
	var found := _seen(figure)
	var tints: Dictionary = found[1]
	t.check(tints[Physique.SKIN].keys() == [Guise.HUMAN_SKIN["ebony"][1]], "one skin from head to feet: %s" % [tints[Physique.SKIN].keys()])
	t.check(tints[Physique.HAIR].keys() == [hair] and tints[Physique.BROW].keys() == [hair], "hair and brows of one colour")
	t.check(not tints.has(Physique.BEARD) and tints[Physique.IRIS].keys() == [Guise.EYES["green"][1]], "shaven, with green eyes")
	t.check(tints[Physique.CLOTH].size() > 1 and tints[Physique.CLOTH].keys().all(func(hex: String) -> bool: return absf(Color(hex).h - Color(Guise.DYES["teal"][1]).h) < 0.03), "teal cloth with its folds: %s" % [tints[Physique.CLOTH].keys()])
	figure.free()
	# Who takes the hat off keeps the skin and the hair of the outfit.
	for outfit: String in ["wizard:stars", "sorcerer:ember", "warlock:bell", "druid:kelp"]:
		var dressed := _figure(outfit, "human:skilled", {})
		var skin: Array = _seen(dressed, "Head")[1][Physique.SKIN].keys()
		dressed.free()
		var bare := _figure(outfit, "human:skilled", {"gear": "off"})
		t.check(_seen(bare, "Head")[1][Physique.SKIN].keys() == skin, "%s: the same person without the hat, %s" % [outfit, skin])
		bare.free()
	# Species: their own pieces, and the size the server counts.
	for case: Array in [["elf:wood", {}, ["EarsLong"]], ["elf:drow", {"ears": "up"}, ["EarsUp"]], ["tiefling:infernal", {}, ["HornsRam", "TipSpade"]], ["tiefling:abyssal", {"horns": "short", "tip": "fork"}, ["HornsShort", "TipFork"]],
			["dragonborn:red", {}, ["HornsBack"]], ["dragonborn:blue", {"horns": "ram"}, ["HornsRam"]], ["dwarf", {"beard": "short"}, ["BeardShort"]], ["dwarf", {}, []], ["orc", {}, []], ["human:skilled", {}, []]]:
		var plain := _figure("fighter:channel", case[0], {})
		var dressed := _figure("fighter:channel", case[0], case[1])
		var pieces: Array = _seen(dressed)[0]
		pieces.sort()
		t.check(pieces == case[2], "%s with %s: %s" % [case[0], case[1], pieces])
		var one: CapsuleShape3D = plain._collider.shape
		var two: CapsuleShape3D = dressed._collider.shape
		t.check(one.height == two.height and one.radius == two.radius and plain._body.scale == dressed._body.scale, "%s: looks change no size" % case[0])
		plain.free()
		dressed.free()
	var shaven := _figure("fighter:channel", "dwarf", {"beard": "none"})
	t.check(not _seen(shaven)[1].has(Physique.BEARD), "a dwarf can shave")
	shaven.free()
	var pale := _figure("rogue:scout", "dragonborn:red", {"skin": "pale"})
	var deep := _figure("rogue:scout", "dragonborn:red", {"skin": "deep"})
	var light := Color(_seen(pale)[1][Physique.SKIN].keys()[0])
	var dark := Color(_seen(deep)[1][Physique.SKIN].keys()[0])
	t.check(light.v > dark.v + 0.2 and light.r > light.b and dark.r > dark.b, "a red dragonborn is light or dark, and always red: %s %s" % [light, dark])
	pale.free()
	deep.free()
	# Many tries in the editor do not pile up.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var joints_ok := true
	for i in 60:
		var blood: Array = _bloods()[1 + i % (_bloods().size() - 1)]
		var some := _figure(Guise.HEADS.keys()[i % Guise.HEADS.size()], Kin.join(blood[0], blood[1]), Guise.random(blood[0], blood[1], rng))
		some.apply(_calm())
		for clip: String in ["swing", "cast", "flinch"]:
			some.call(clip)
			some._process(1.0 / 60.0)
		for name: String in some._joints:
			joints_ok = joints_ok and (some._joints[name] as Node3D).global_transform.is_finite()
		some.set_first_person(true)
		for name: String in ["Head", "Jaw", "Tail3"]:
			for child: Node in (some._joints[name] as Node).get_children() if some._joints.has(name) else []:
				joints_ok = joints_ok and not (child is MeshInstance3D and (child as MeshInstance3D).visible)
		some.free()
	t.check(joints_ok, "sixty chance heroes move, and nothing hangs before their eyes")
	t.check(Physique._meshes.size() <= Physique.KEPT, "repainted meshes are not kept for ever: %d" % Physique._meshes.size())
	await t.process_frame
	t.groups_done += 1


func _calm() -> Dictionary:
	return {"name": "", "pos": Vector3.ZERO, "yaw": 0.0, "hp": 1, "max_hp": 1, "dead": false, "dying": false, "stable": false, "prone": false, "moving": false, "weapon": "", "react": "off"}


func _sim() -> Match:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.root.add_child(world)
	var sim := Match.new()
	world.add_child(sim)
	return sim


func _rules() -> void:
	var sim := _sim()
	sim.add_hero(1, "fighter", "Мирон", "beacon", "elf:drow", "hair=braids;skin=coal;horns=ram", "Молчит\nо доме.")
	sim.add_hero(2, "fighter", "Лев", "beacon", "elf:drow")
	var hero: Node = sim.actors[1]
	t.check(hero.guise == "skin=coal;hair=braids" and hero.bio == "Молчит о доме.", "the server keeps only what a drow has: " + hero.guise)
	var one: Dictionary = hero.state()
	var two: Dictionary = sim.actors[2].state()
	for key: String in one:
		if key not in ["id", "seat", "pos", "yaw", "name"]:
			t.check(one[key] == two[key], "looks change nothing else: " + key)
	t.check(not one.has("guise") and not one.has("bio"), "the frequent snapshot does not carry looks")
	t.check(sim.faces() == {1: {"guise": "skin=coal;hair=braids", "bio": "Молчит о доме."}, 2: {"guise": "", "bio": ""}}, "the table is told once: %s" % sim.faces())
	t.check(sim.set_look(1, "channel", "ears=low;tip=fork", "Нашёл дом.") == "" and hero.guise == "ears=low" and hero.bio == "Нашёл дом." and hero.look == "channel", "all of it can change in the room")
	t.check(sim.set_look(1, "beacon") == "" and hero.guise == "ears=low", "the outfit alone leaves the face as it was")
	sim.game_master("start", {"scene": "mission"})
	t.check(sim.set_look(1, "beacon", "", "") != "" and hero.guise == "ears=low", "and nothing changes in a fight")
	var file := Save.capture(sim)
	sim.game_master("replay", {})
	t.check(sim.actors[1].guise == "ears=low" and sim.actors[1].bio == "Нашёл дом.", "a replay keeps the face")
	var later := _sim()
	later.load_state(file)
	t.check(later.actors[1].guise == "ears=low" and later.actors[1].bio == "Нашёл дом." and later.faces()[1]["guise"] == "ears=low", "so does a save")
	var old := Save.capture(sim)
	for body: Dictionary in old["bodies"]:
		body.erase("guise")
		body.erase("bio")
	later.load_state(old)
	t.check(later.actors[1].guise == "" and later.actors[1].look == "beacon", "a save without faces opens")
	for body: Dictionary in old["bodies"]:
		body["guise"] = "hair=<script>;horns=ram"
		body["bio"] = "я".repeat(5000)
	later.load_state(old)
	t.check(later.actors[1].guise == "" and later.actors[1].bio.length() == Guise.BIO_LIMIT, "a damaged one brings nothing strange")
	sim.get_parent().queue_free()
	later.get_parent().queue_free()
	t.groups_done += 1


func _button(root: Node, starts: String) -> Button:
	for node: Node in root.find_children("*", "Button", true, false):
		if (node as Button).text.begins_with(starts) and (node as Button).is_visible_in_tree():
			return node
	return null


func _editor() -> void:
	var editor := Creator.new()
	t.root.add_child(editor)
	editor.setup()
	var told: Array = []
	var ended: Array = []
	editor.changed.connect(func(hero: Dictionary) -> void: told.append(hero))
	editor.done.connect(func(hero: Dictionary) -> void: ended.append(hero))
	editor.open({"cls": "wizard", "look": "charts", "kin": "tiefling", "line": "abyssal", "guise": {"horns": "short", "tint": "red"}, "name": "Ася", "bio": ""})
	t.check(editor.turntable.guise == "tint=red;horns=short" and editor.turntable.origin == "tiefling:abyssal", "the figure wears what was brought: " + editor.turntable.guise)
	editor.choose_kin("elf")
	t.check("рога" in editor._notice.text and editor.hero["guise"]["horns"] == "short" and editor.turntable.guise == "tint=red", "an elf puts the horns aside and says so: " + editor._notice.text)
	editor.choose_kin("tiefling")
	t.check(editor.hero["line"] == "abyssal" and editor.turntable.guise == "tint=red;horns=short" and editor._notice.text == "", "and they come back with the legacy")
	editor.choose_class("rogue")
	editor._change({"look": "scout"})
	editor.choose_class("wizard")
	t.check(editor.hero["look"] == "charts", "each class remembers its outfit")
	editor.choose_class("rogue")
	t.check(editor.hero["look"] == "scout", "the other one too")
	# Back and forth.
	var here := editor.hero.duplicate(true)
	var steps := editor._past.size()
	t.check(steps == 6, "every choice is one step: %d" % steps)
	for i in steps:
		editor.undo()
	t.check(editor.hero == editor._first and editor._undo.disabled, "all the way back")
	editor.undo()
	for i in steps:
		editor.redo()
	t.check(editor.hero == here and editor._redo.disabled, "and forward again")
	editor.choose("hair", "bun")
	editor.choose("hair", "bun")
	t.check(editor._past.size() == steps + 1, "the same choice twice is no step")
	editor.undo()
	editor.choose("dye", "gold")
	t.check(editor._future.is_empty(), "a new choice drops the undone one")
	for i in Creator.STEPS + 20:
		editor.choose("hair", ["bun", "long"][i % 2])
	t.check(editor._past.size() == Creator.STEPS, "the memory has an end")
	editor.open_page("hero")
	var name_field: LineEdit = editor.find_child("NameField", true, false)
	steps = editor._past.size()
	for text: String in ["М", "Ми", "Мир"]:
		name_field.text = text
		name_field.text_changed.emit(text)
	t.check(editor.hero["name"] == "Мир", "the name follows the letters")
	editor.undo()
	t.check(editor.hero["name"] == "Ася", "one step takes back the whole word")
	# Covered things say so, and one press uncovers them.
	editor._change({"guise": {"hair": "bun"}, "look": "shadow"})
	editor.open_page("head")
	t.check("закрывает капюшон" in (editor._notes["hair"][1] as Label).text and (editor._notes["hair"][2] as Button).visible, "the hood hides the bun: " + (editor._notes["hair"][1] as Label).text)
	(editor._notes["hair"][2] as Button).pressed.emit()
	t.check(editor.hero["guise"]["gear"] == "off" and (editor._notes["hair"][1] as Label).text == "", "until it is taken off")
	var chip: Button = editor.find_child("tint_blond", true, false)
	chip.pressed.emit()
	t.check(editor.hero["guise"]["tint"] == "blond" and "золотистый" in (editor._notes["tint"][0] as Label).text, "a coloured button tells its colour: " + (editor._notes["tint"][0] as Label).text)
	# Side by side.
	editor.offer_random()
	await _frames(2)
	t.check(editor.turntable.comparing() == 3 and not editor.turntable._figure.visible, "three strangers stand side by side")
	var second := editor._offers[1].duplicate(true)
	steps = told.size()
	editor.take(1)
	t.check(editor.hero["guise"] == second["guise"] and editor.hero["look"] == "shadow" and editor.turntable.comparing() == 0 and editor.turntable._figure.visible and told.size() == steps + 1, "the second one is taken")
	editor.undo()
	t.check(editor.hero["guise"]["tint"] == "blond", "and given back")
	editor.offer_outfits()
	t.check(editor._offers.map(func(hero: Dictionary) -> String: return hero["look"]) == ["shadow", "smuggler", "scout"], "the outfits of the class side by side")
	_button(editor, "Оставить своё").pressed.emit()
	t.check(editor.turntable.comparing() == 0 and editor.hero["look"] == "shadow", "nothing was taken")
	for page: String in Creator.PAGES:
		editor.open_page(page)
		for what: String in ["run", "swing", "defend", "answer", "run"]:
			editor.turntable.act(what)
			editor.turntable._process(0.1)
	editor.turntable.neutral(true)
	editor.turntable.neutral(false)
	# Heroes kept for later.
	t.check(Heroes.all().is_empty(), "nobody is kept yet")
	editor.open_page("kept")
	_button(editor, "Сохранить этого").pressed.emit()
	var kept := Heroes.all()
	t.check(kept.size() == 1 and kept[0] == Heroes.proper(editor.hero), "one is: %s" % [kept])
	editor.choose_class("bard")
	_button(editor, Heroes.caption(kept[0])).pressed.emit()
	t.check(editor.hero["cls"] == "rogue" and editor.hero["guise"] == kept[0]["guise"], "and returns whole")
	_button(editor, "Удалить").pressed.emit()
	t.check(Heroes.all().size() == 1 and _button(editor, "Точно") != null, "a cross asks again")
	_button(editor, "Точно").pressed.emit()
	t.check(Heroes.all().is_empty(), "and then removes")
	var many: Array[Dictionary] = []
	for i in Heroes.LIMIT + 5:
		many.append(Heroes.fresh())
	Heroes.keep(many)
	editor.open_page("kept")
	t.check(Heroes.all().size() == Heroes.LIMIT and _button(editor, "Сохранить этого").disabled, "twelve at most")
	var file := FileAccess.open(Heroes.path, FileAccess.WRITE)
	file.store_string(JSON.stringify([{"cls": "lich"}, 7, null, {"cls": "bard", "kin": "ghost", "guise": {"hair": 5, "beard": "x".repeat(400), "dye": "teal"}, "name": "Очень длинное имя героя", "bio": 3}]))
	file.close()
	kept = Heroes.all()
	t.check(kept.size() == 1 and kept[0]["kin"] == "human" and kept[0]["guise"] == {"dye": "teal"} and kept[0]["name"].length() <= C.NAME_LIMIT, "a damaged file gives what is sound: %s" % [kept])
	var broken := FileAccess.open(Heroes.path, FileAccess.WRITE)
	broken.store_string("[{\"cls\": \"bard\", ((((")
	broken.close()
	t.check(Heroes.all().is_empty(), "or nobody")
	Heroes.keep([Heroes.fresh("monk")] as Array[Dictionary])
	t.check(Heroes.all().size() == 1 and FileAccess.get_file_as_string(Heroes.path + ".broken").ends_with("(((("), "the next hero does not wipe the unreadable file")
	Heroes.keep([] as Array[Dictionary])
	# Taking everything back.
	editor.open({"cls": "monk", "look": "pier", "kin": "orc", "line": "", "guise": {}, "name": "", "bio": ""})
	editor.choose("scar", "eye")
	editor.cancel()
	t.check(ended.back()["guise"] == {} and ended.back()["cls"] == "monk" and not editor.visible, "a refusal returns the hero as it was")
	editor.open({"cls": "monk", "look": "pier", "kin": "orc", "line": "", "guise": {}, "name": "", "bio": ""})
	editor.choose("scar", "eye")
	editor.finish()
	t.check(ended.back()["guise"] == {"scar": "eye"}, "and an agreement the new one")
	editor.queue_free()
	# From the main menu to the ticket.
	Menu._known = true
	Menu.last = {"name": "", "invite": "", "address": "127.0.0.1", "port": C.PORT, "code": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
	var desk := Desk.new()
	t.root.add_child(desk)
	var menu := Menu.new()
	t.root.add_child(menu)
	menu.setup(desk, "")
	_button(menu, "Лицо, волосы").pressed.emit()
	var own: Creator = menu.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Creator)[0]
	t.check(own.visible, "the menu opens the editor")
	own.choose_class("warlock")
	own.choose_kin("elf", "drow")
	own.choose("ears", "up")
	own._type("name", "Нерис")
	own._type("bio", "Ищет эхо.")
	own.finish()
	_button(menu, "Подключиться").pressed.emit()
	await _frames(2)
	t.check(desk.asked.get("cls") == "warlock" and desk.asked.get("origin") == "elf:drow" and desk.asked.get("guise") == "ears=up" and desk.asked.get("name") == "Нерис" and desk.asked.get("bio") == "Ищет эхо.", "everything reaches the ticket: %s" % desk.asked)
	Settings.profile = {"name": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
	Settings.restore()
	t.check(Settings.profile["guise"] == {"ears": "up"} and Settings.profile["bio"] == "Ищет эхо.", "and the next launch: %s" % Settings.profile)
	Settings.profile = {"name": "", "cls": 0, "looks": {}, "kin": "human", "lines": {}, "guise": {}, "bio": ""}
	menu.queue_free()
	desk.queue_free()
	await _frames(2)
	t.groups_done += 1


func _enter(port: int, token: String, cls: String, hero_name: String, origin: String, chosen: String, story := "") -> Array:
	var client := Client.new()
	t.root.add_child(client)
	var view := View.new()
	t.root.add_child(view)
	view.setup(_main, client, {})
	client.start("127.0.0.1", port, token, cls, hero_name, null, "", "", origin, chosen, story)
	for i in 200:
		await _frames(1)
		if client.seat >= 0 and not client.snap.is_empty() and not client.faces.is_empty():
			break
	await _frames(4)
	return [client, view]


func _guise_on(view: Node, seat: int) -> String:
	return view.figures[seat].guise if view.figures.has(seat) else "nobody"


func _table() -> void:
	_main = Main.new()
	_server = Server.new()
	t.root.add_child(_server)
	_server.save_dir = "user://guise-saves-%d" % OS.get_process_id()
	var port := 32000 + randi() % 8000
	t.check(_server.start(port, {"gm": "mastercode", "hero": "herocode"}) == OK, "guise test server starts")
	var gm: Array = await _enter(port, "mastercode", "fighter", "", "", "")
	var one: Array = await _enter(port, "herocode", "bard", "Мирон", "tiefling:infernal", "hair=curls;horns=crown;ears=up", "Поёт о море.")
	var seat: int = one[0].seat
	t.check(_guise_on(one[1], seat) == "hair=curls;horns=crown" and _guise_on(gm[1], seat) == "hair=curls;horns=crown", "the player and the master see one hero: %s, %s" % [_guise_on(one[1], seat), _guise_on(gm[1], seat)])
	t.check(gm[0].faces[seat]["bio"] == "Поёт о море.", "and know the story")
	t.check(gm[0].snap["actors"].all(func(state: Dictionary) -> bool: return not state.has("guise")), "the snapshots stay as light as before")
	one[1]._dress()
	var closet: Creator = one[1]._hud._closet
	t.check(closet.fixed and closet.hero["guise"] == {"hair": "curls", "horns": "crown"}, "in the room the editor begins with what is worn: %s" % closet.hero["guise"])
	closet.choose_class("wizard")
	closet.choose_kin("orc")
	t.check(closet.hero["cls"] == "bard" and closet.hero["kin"] == "tiefling", "class and species are settled")
	closet.choose("dye", "rose")
	closet._change({"look": "skald"})
	for i in 60:
		await _frames(1)
		if _guise_on(gm[1], seat) == "hair=curls;horns=crown;dye=rose" and gm[1].figures[seat].look == "skald":
			break
	t.check(_guise_on(gm[1], seat) == "hair=curls;horns=crown;dye=rose" and gm[1].figures[seat].look == "skald", "the master sees the change: %s" % _guise_on(gm[1], seat))
	closet.finish()
	t.check(not one[1]._hud.dressing(), "the editor is closed")
	one[0].send_command("look", {"id": "skald", "guise": "x".repeat(Guise.LINE_LIMIT + 1), "bio": ""})
	one[0].send_command("look", {"id": "skald", "guise": 7})
	await _frames(12)
	t.check(_server.sim.actors[seat].guise == "hair=curls;horns=crown;dye=rose" and _server.sim.actors[seat].bio == "Поёт о море.", "an oversized or wrong command changes nothing")
	_server.sim.game_master("start", {"scene": "yard"})
	await _frames(4)
	var late: Array = await _enter(port, "herocode", "fighter", "Лев", "dwarf", "beard=braided")
	for i in 60: # his first snapshot comes to him before the next one comes to the others
		if _guise_on(one[1], late[0].seat) == "beard=braided" and _guise_on(gm[1], late[0].seat) == "beard=braided":
			break
		await _frames(1)
	t.check(_guise_on(late[1], seat) == "hair=curls;horns=crown;dye=rose" and _guise_on(one[1], late[0].seat) == "beard=braided", "a late arrival sees the others and is seen: %s, %s" % [_guise_on(late[1], seat), _guise_on(one[1], late[0].seat)])
	t.check("Мирон — бард, тифлинг" in late[1]._party() and "Поёт о море." in late[1]._party() and "Лев — воин, дварф" in gm[1]._party(), "the sheet tells who is at the table: " + late[1]._party().c_escape())
	# Under a beast's skin nobody has a haircut, and it comes back afterwards.
	t.check(one[1]._guise_of({"id": seat, "form": "wolf"}) == "" and one[1]._guise_of({"id": seat, "form": ""}) != "", "a beast wears only its fur")
	_server.sim.paused = true
	t.check(_server.save_game("manual") == "", "saved")
	_server.sim.actors[seat].guise = ""
	_server.sim._seats[seat]["guise"] = ""
	t.check(_server.load_game("manual") == "", "loaded")
	for i in 60:
		await _frames(1)
		if _guise_on(gm[1], one[0].seat) == "hair=curls;horns=crown;dye=rose":
			break
	t.check(_guise_on(gm[1], one[0].seat) == "hair=curls;horns=crown;dye=rose" and _guise_on(late[1], late[0].seat) == "beard=braided", "a loaded game gives everybody their face back")
	for pair: Array in [gm, one, late]:
		pair[0].leave()
		pair[1].queue_free()
		pair[0].queue_free()
	await _frames(4)
	for file in DirAccess.get_files_at(_server.save_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_server.save_dir).path_join(file))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_server.save_dir))
	_server.queue_free()
	_main.free()
	await _frames(3)
	t.groups_done += 1
