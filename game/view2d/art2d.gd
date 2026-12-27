extends RefCounted
## The pictures of game/assets/sprites as docs/2d/ART.md names them; tools/art.sh puts them there. Each is looked for once. Whatever has no
## file is null here, and whoever has asked draws it without: the game goes with all of them, with some and with none.

const FOLDER := "res://assets/sprites/"
const GRIP := Vector2(2, 7) # the pixel of a weapon the hand is on; a bow is held by its wood instead, in the middle

static var off := false # as if there were no files at all: the tests go through both

static var _found: Dictionary = {} # "heroes/fighter" -> its picture or null
static var _grips: Dictionary = {} # a picture of a weapon -> its pixel


## name: with its folder, "tiles/planks".
static func picture(name: String) -> Texture2D:
	if off:
		return null
	if not _found.has(name):
		var path := FOLDER + name + ".png"
		_found[name] = load(path) if ResourceLoader.exists(path) else null
	return _found[name]


## Whether those who stand are drawn as people at all, and not as discs.
static func has_people() -> bool:
	return picture("heroes/fighter") != null


## Which pixel of this weapon is in the hand. A bow stands upright, its string to the left.
static func grip(weapon: Texture2D) -> Vector2:
	if not _grips.has(weapon):
		_grips[weapon] = GRIP
		var image := weapon.get_image()
		if image.is_compressed():
			image.decompress()
		if image.get_used_rect().size.y > image.get_used_rect().size.x:
			var y := image.get_height() / 2
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0.0:
					_grips[weapon] = Vector2(x, y)
	return _grips[weapon]
