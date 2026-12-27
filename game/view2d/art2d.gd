extends RefCounted
## The pictures of game/assets/sprites as docs/2d/ART.md names them; tools/art.sh puts them there. Each is looked for once. Whatever has no
## file is null here, and whoever has asked draws it without: the game goes with all of them, with some and with none.

const FOLDER := "res://assets/sprites/"
const GRIP := Vector2(2, 7) # the pixel of a weapon the hand is on; a bow is held by its wood instead, in the middle

static var off := false # as if there were no files at all: the tests go through both

static var _found: Dictionary = {} # "heroes/fighter" -> its picture or null
static var _grips: Dictionary = {} # a picture of a weapon -> its pixel
static var _used: Dictionary = {} # a picture -> the part of it that is drawn
static var _strips: Dictionary = {} # "heroes/fighter_left" -> see strip()


## name: with its folder, "tiles/planks".
static func picture(name: String) -> Texture2D:
	if off:
		return null
	if not _found.has(name):
		var path := FOLDER + name + ".png"
		_found[name] = load(path) if ResourceLoader.exists(path) else null
	return _found[name]


## Frames in a row with a json beside them, {} when there are none: "picture", "frame" the size of one, "hit" the frame of the blow, "hand" and "head"
## a pixel of every frame (null when a head is not to be put there), "begins" the seconds each frame begins at and, last, the end of them all.
static func strip(name: String) -> Dictionary:
	if off:
		return {}
	if not _strips.has(name):
		_strips[name] = _read(name)
	return _strips[name]


static func _read(name: String) -> Dictionary:
	var path := FOLDER + name + ".json"
	var sheet := picture(name)
	if sheet == null or not ResourceLoader.exists(path):
		return {}
	var note: Dictionary = (load(path) as JSON).data
	var begins := PackedFloat32Array([0.0])
	for ms: float in note["ms"]:
		begins.append(begins[-1] + ms / 1000.0)
	var spots := func(list: Array) -> Array: return list.map(func(spot: Variant) -> Variant: return null if spot == null else Vector2(spot[0], spot[1]))
	return {"picture": sheet, "frame": Vector2(note["frame"][0], note["frame"][1]), "hit": int(note["hit"]), "hand": spots.call(note.get("hand", [])), "head": spots.call(note.get("head", [])), "begins": begins}


## Which frame of a strip is seen so many seconds after its beginning; the last one stays.
static func frame_at(strip: Dictionary, seconds: float) -> int:
	return clampi(strip["begins"].bsearch(seconds, false) - 1, 0, strip["begins"].size() - 2)


## Seconds from its beginning to its blow.
static func lead(strip: Dictionary) -> float:
	return strip["begins"][strip["hit"]]


## Whether those who stand are drawn as people at all, and not as discs.
static func has_people() -> bool:
	return picture("heroes/fighter") != null


## The part of a picture that is not empty.
static func used(sheet: Texture2D) -> Rect2i:
	if not _used.has(sheet):
		_used[sheet] = _image(sheet).get_used_rect()
	return _used[sheet]


## Its pixels, one's own to change.
static func _image(sheet: Texture2D) -> Image:
	var image: Image = sheet.get_image().duplicate() # without a window it is the very one of the picture
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image


## The variants of a tile, as pixels: "stone", "stone_2", "stone_3". [] when there is no such tile.
static func tiles(name: String) -> Array[Image]:
	var out: Array[Image] = []
	for end: String in ["", "_2", "_3"]:
		var sheet := picture("tiles/" + name + end)
		if sheet != null:
			out.append(_image(sheet))
	return out


## Which pixel of this weapon is in the hand. A bow stands upright, its string to the left.
static func grip(weapon: Texture2D) -> Vector2:
	if not _grips.has(weapon):
		_grips[weapon] = GRIP
		var image := _image(weapon)
		if used(weapon).size.y > used(weapon).size.x:
			var y := image.get_height() / 2
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0.0:
					_grips[weapon] = Vector2(x, y)
	return _grips[weapon]
