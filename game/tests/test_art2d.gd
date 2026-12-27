extends RefCounted
## The files of game/assets/sprites against docs/2d/ART.md: names the game asks for, sizes, frames. Whatever tools/art.sh brings is looked at here; a
## file that is not there yet is no fault, for the game does without it.

const C := preload("res://core/config.gd")
const Art := preload("res://view2d/art2d.gd")

const TILES := ["planks", "planks_2", "planks_3", "stone", "stone_2", "stone_3", "stone_high", "stone_high_2", "stone_high_3", "ledge", "stairs", "tower", "rail"]
const WEAPONS := [Vector2(16, 16), Vector2(24, 16), Vector2(16, 24)]


func run(tree: SceneTree) -> void:
	_there(tree)
	_stands(tree)
	_weapons(tree)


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
	for folder: String in ["heroes", "monsters"]:
		for kind: String in C.HEROES if folder == "heroes" else C.MONSTERS:
			var art := Art.picture(folder + "/" + kind)
			if art == null:
				continue
			var side := 64 if kind == "keeper" else 32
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
