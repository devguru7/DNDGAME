extends RefCounted
## The files of game/assets/sprites against docs/2d/ART.md: names the game asks for, sizes, frames. Whatever tools/art.sh brings is looked at here; a
## file that is not there yet is no fault, for the game does without it.

const C := preload("res://core/config.gd")
const Art := preload("res://view2d/art2d.gd")
const Kin := preload("res://core/kin.gd")

const TILES := ["planks", "planks_2", "planks_3", "stone", "stone_2", "stone_3", "stone_high", "stone_high_2", "stone_high_3", "ledge", "stairs", "tower", "rail"]
const WEAPONS := [Vector2(16, 16), Vector2(24, 16), Vector2(16, 24), Vector2(32, 24)]


func run(tree: SceneTree) -> void:
	_there(tree)
	_stands(tree)
	_weapons(tree)
	_heads(tree)


## The names of the pictures in a folder, without the end. In an exported game only the notes of the import are left, so by them.
static func names(folder: String) -> Array:
	var out := {}
	for file in DirAccess.get_files_at(Art.FOLDER + folder):
		if file.get_slice(".", 1) == "png":
			out[file.get_slice(".", 0)] = true
	return out.keys()


func _there(tree: SceneTree) -> void:
	for folder in DirAccess.get_directories_at(Art.FOLDER):
		for name: String in names(folder):
			var sheet := Art.picture(folder + "/" + name)
			tree.check(sheet != null and not sheet.get_image().is_compressed(), "%s/%s is a picture as it was drawn" % [folder, name])
	tree.check(Art.has_people(), "there are pictures at all")
	Art.off = true
	tree.check(Art.picture("heroes/fighter") == null and not Art.has_people(), "and without them there are none")
	Art.off = false
	for name: String in TILES:
		var tile := Art.picture("tiles/" + name)
		tree.check(tile == null or tile.get_size() == Vector2(16, 16) and tile.get_image().detect_alpha() == Image.ALPHA_NONE or name in ["rail", "ledge"], name + ": a tile of a metre with no holes in it")
	tree.groups_done += 1


## Two frames side by side, the feet on the lower edge.
func _stands(tree: SceneTree) -> void:
	for folder: String in ["heroes", "monsters", "pets", "forms", "npc"]:
		for kind: String in names(folder):
			var end := kind.get_slice("_", kind.get_slice_count("_") - 1)
			if "_" in kind and end not in ["low", "tall"] and kind not in ["steed_celestial", "steed_fey", "steed_fiend"] or kind.count("_") > 1:
				continue
			var art := Art.picture(folder + "/" + kind)
			var side := 64 if kind == "keeper" else 36 if end == "tall" else 48 if kind == "bear" or "steed" in kind else 32
			tree.check(art.get_size() == Vector2(side * 2, side), "%s: two frames of %d: %s" % [kind, side, art.get_size()])
			for frame in 2:
				var used := art.get_image().get_region(Rect2i(side * frame, 0, side, side)).get_used_rect()
				tree.check(used.end.y >= side - 1 and absf(used.get_center().x - side / 2.0) <= side / 6.0, "%s: stands on the lower edge, in the middle: %s" % [kind, used])
	tree.groups_done += 1


## Every weapon of a hero that has a picture is of one of the three sizes, and is held by something that is drawn there.
func _weapons(tree: SceneTree) -> void:
	var seen := {}
	for name: String in names("weapons"):
		var art := Art.picture("weapons/" + name)
		seen[art.get_size()] = true
		tree.check(art.get_size() in WEAPONS, "%s: %s" % [name, art.get_size()])
		var grip := Art.grip(art)
		var near := false
		for x in range(-1, 2):
			for y in range(-1, 2):
				near = near or art.get_image().get_pixelv(Vector2i(grip) + Vector2i(x, y)).a > 0.0
		tree.check(near, "%s: the hand is on it at %s" % [name, grip])
	tree.check(seen.size() == WEAPONS.size(), "all the three sizes are there: %s" % [seen.keys()])
	tree.check(Art.grip(Art.picture("weapons/longbow")).x > 7.0 and Art.grip(Art.picture("weapons/longsword")) == Art.GRIP, "a bow by its wood, a sword by its handle")
	tree.groups_done += 1


## A head of every people for every class, all of one size, and a place for it; a mask lies on its picture and has three greys.
func _heads(tree: SceneTree) -> void:
	for kind: String in C.HEROES:
		var spots := Art.anchors(kind)
		tree.check(spots.size() == 2 and spots.all(func(spot: Vector2) -> bool: return Rect2(8, 0, 16, 20).has_point(spot)), "%s: a place for the head in both frames: %s" % [kind, spots])
		for tall: String in ["_low", "_tall"]:
			var heights := Art.anchors(kind, tall)
			tree.check(heights.size() == 2 and heights.all(func(spot: Vector2) -> bool: return Rect2(8, 0, 20, 20).has_point(spot)), "%s%s: a place for the head in both frames: %s" % [kind, tall, heights])
		for kin: String in Kin.ALL:
			var head := Art.picture("heads/%s_%s" % [kind, kin])
			tree.check(head == null if kin == "human" else head != null and head.get_size() == Art.HEAD * 2.0, "%s, %s: a head" % [kind, kin])
	for kin: String in Art.HEIGHTS:
		tree.check(Kin.ALL.has(kin) and Art.HEIGHTS[kin] in ["_low", "_tall"], "%s has a height" % kin)
	for kin: String in Art.SKINS:
		tree.check(Kin.ALL.has(kin) and Art.SKINS[kin].size() == Art.MASK.size(), "%s: a colour for every grey" % kin)
	var masks := 0
	for name: String in names("heroes"):
		if not name.ends_with("_skin"):
			continue
		masks += 1
		var of := "heroes/" + name.trim_suffix("_skin")
		tree.check(Art.picture(of) != null and Art.picture(of).get_size() == Art.picture(of + "_skin").get_size(), "%s lies on its picture" % name)
		var mask := Art._image(Art.picture(of + "_skin"))
		var orc := Art.skin(of, "orc").get_image()
		var right := true
		for x in mask.get_width():
			for y in mask.get_height():
				var grey := mask.get_pixel(x, y)
				var tone := Art.MASK.find(Color(grey.to_html(false)))
				right = right and (orc.get_pixel(x, y).a == 0.0 if grey.a == 0.0 else tone >= 0 and orc.get_pixel(x, y).is_equal_approx(Art.SKINS["orc"][tone]))
		tree.check(right, "%s: three greys, each becomes the colour of the people, nothing else is painted over" % name)
		tree.check(Art.skin(of, "elf") == null and Art.skin(of, "") == null, "%s: whoever is as light as the picture stays so" % name)
	tree.check(masks >= 7, "%d masks" % masks)
	Art.off = true
	tree.check(Art.anchors("fighter").is_empty() and Art.skin("heroes/wizard", "orc") == null, "nothing of it without the pictures")
	Art.off = false
	tree.groups_done += 1
