extends RefCounted
## The pictures of game/assets/sprites as docs/2d/ART.md names them; tools/art.sh puts them there. Each is looked for once. Whatever has no
## file is null here, and whoever has asked draws it without: the game goes with all of them, with some and with none.

const C := preload("res://core/config.gd")
const Pets := preload("res://core/pets.gd")

const FOLDER := "res://assets/sprites/"
const GRIP := Vector2(2, 7) # the pixel of a weapon the hand is on; a bow is held by its wood instead, in the middle

const MASK := [Color("5b6070"), Color("8a8f9c"), Color("c3c7cf")] # the three greys of a mask of the skin: shade, half light, light
## What they become for a people whose skin is not that of the picture itself: the colours of its heads.
const SKINS := {"goliath": [Color("5b6070"), Color("8a8f9c"), Color("c3c7cf")], "orc": [Color("1e3f27"), Color("2f5d3a"), Color("5a8a5e")],
	"tiefling": [Color("4a1420"), Color("7a1f2b"), Color("c4463e")], "dragonborn": [Color("855c38"), Color("b98a54"), Color("e8c08a")]}
const HEIGHTS := {"dwarf": "_low", "gnome": "_low", "halfling": "_low", "goliath": "_tall", "orc": "_tall", "dragonborn": "_tall"} # and the rest have "" at the end
const INK := Color("14121c")
const HEAD := Vector2(12, 12) # the pixel of a head that comes to the place the frame has for it

static var off := false # as if there were no files at all: the tests go through both

static var still: Array = [] # "heroes/bard_": as if this body had no strips yet, for the tests

static var _found: Dictionary = {} # "heroes/fighter" -> its picture or null
static var _grips: Dictionary = {} # a picture of a weapon -> its pixel
static var _used: Dictionary = {} # a picture -> the part of it that is drawn
static var _skins: Dictionary = {} # [name, a key of SKINS] -> what is laid over the picture
static var _strips: Dictionary = {} # "heroes/fighter_left" -> see strip()


## name: with its folder, "tiles/planks".
static func picture(name: String) -> Texture2D:
	if off:
		return null
	if not _found.has(name):
		var path := FOLDER + name + ".png"
		_found[name] = load(path) if ResourceLoader.exists(path) else null
	return _found[name]


## Where the pictures of this body are.
static func folder(kind: String) -> String:
	return "heroes/" if C.HEROES.has(kind) else "monsters/" if C.MONSTERS.has(kind) else "npc/"


## The name all the pictures of this body begin with: a beast a druid has become, a beast that follows, or the body itself.
static func of(body: Node3D) -> String:
	if Pets.is_pet(body.kind):
		return "pets/" + (body.look if body.kind == "familiar" else "steed_" + body.look if body.kind == "steed" else body.kind)
	return "forms/" + body.form if body.form != "" else folder(body.kind) + body.kind


## How this people ends the names of its pictures: "" where it is as tall as a human.
static func height(kin: String) -> String:
	return HEIGHTS.get(kin, "")


## The strip of this deed, as tall as the body is; whoever has none of his height for it takes the common one. Returns its name too: "" when there is none.
static func deed(who: String, name: String, tall: String) -> Array:
	for end: String in [tall, ""] if tall != "" else [""]:
		var found := strip("%s_%s%s" % [who, name, end])
		if not found.is_empty():
			return [found, "%s_%s%s" % [who, name, end]]
	return [{}, ""]


## Frames in a row with a json beside them, {} when there are none: "picture", "frame" the size of one, "hit" the frame of the blow, "hand" and "head"
## a pixel of every frame (null when a head is not to be put there), "begins" the seconds each frame begins at and, last, the end of them all.
static func strip(name: String) -> Dictionary:
	if off or still.any(func(who: String) -> bool: return name.begins_with(who)):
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
	return {"picture": sheet, "frame": Vector2(note["frame"][0], note["frame"][1]), "hit": int(note.get("hit", 0)), "hand": spots.call(note.get("hand", [])), "head": spots.call(note.get("head", [])), "begins": begins}


## The frames of a strip as pictures of their own, for a floor that repeats them. [] when there is no such strip.
static func frames(name: String) -> Array:
	var from := strip(name)
	if from.is_empty():
		return []
	if not from.has("frames"):
		var image := pixels(from["picture"])
		var size := Vector2i(from["frame"])
		from["frames"] = range(from["begins"].size() - 1).map(func(i: int) -> Texture2D: return ImageTexture.create_from_image(image.get_region(Rect2i(Vector2i(size.x * i, 0), size))))
	return from["frames"]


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
		_used[sheet] = pixels(sheet).get_used_rect()
	return _used[sheet]


## Its pixels, one's own to change.
static func pixels(sheet: Texture2D) -> Image:
	var image: Image = sheet.get_image().duplicate() # without a window it is the very one of the picture
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image


## What is laid over a picture where skin is seen, in the colours of this people; null when nothing is to be changed.
static func skin(name: String, kin: String) -> Texture2D:
	var mask := picture(name + "_skin")
	if mask == null or not SKINS.has(kin):
		return null
	var key := [name, kin]
	if not _skins.has(key):
		var image := pixels(mask)
		for x in image.get_width():
			for y in image.get_height():
				var tone := MASK.find(Color(image.get_pixel(x, y).to_html(false)))
				image.set_pixel(x, y, SKINS[kin][tone] if image.get_pixel(x, y).a > 0.0 and tone >= 0 else Color.TRANSPARENT)
		_skins[key] = ImageTexture.create_from_image(image)
	return _skins[key]


## Where the head is in the two frames of the standing picture of this class. tall: a word of HEIGHTS, "" for the common one.
static func anchors(kind: String, tall := "") -> Array:
	var path := FOLDER + "heads/anchors.json"
	if off or not ResourceLoader.exists(path):
		return []
	var note: Dictionary = (load(path) as JSON).data
	return (note["heroes"].get(kind, []) if tall == "" else note.get("heights", {}).get(kind + tall, [])).map(func(spot: Array) -> Vector2: return Vector2(spot[0], spot[1]))


## The variants of a tile, as pixels: "stone", "stone_2", "stone_3". [] when there is no such tile.
static func tiles(name: String) -> Array[Image]:
	var out: Array[Image] = []
	for end: String in ["", "_2", "_3"]:
		var sheet := picture("tiles/" + name + end)
		if sheet != null:
			out.append(pixels(sheet))
	return out


## A thing that is seen from the front and from above: tiles over a place of so many pixels, one under the other, with an outline. slices: [tile, rows of it].
## Null when one of the tiles is not there.
static func built(width: int, slices: Array) -> Texture2D:
	var tall := 0
	for slice: Array in slices:
		if picture("tiles/" + slice[0]) == null:
			return null
		tall += slice[1]
	var image := Image.create_empty(width, tall, false, Image.FORMAT_RGBA8)
	var y := 0
	for slice: Array in slices:
		var tile := pixels(picture("tiles/" + slice[0]))
		for down in range(0, slice[1], tile.get_height()):
			for x in range(0, width, tile.get_width()):
				image.blit_rect(tile, Rect2i(0, 0, tile.get_width(), mini(tile.get_height(), slice[1] - down)), Vector2i(x, y + down))
		y += slice[1]
	for edge: Rect2i in [Rect2i(0, 0, width, 1), Rect2i(0, tall - 1, width, 1), Rect2i(0, 0, 1, tall), Rect2i(width - 1, 0, 1, tall)]:
		image.fill_rect(edge, INK)
	return ImageTexture.create_from_image(image)


## Which pixel of this weapon is in the hand. A bow stands upright, its string to the left.
static func grip(weapon: Texture2D) -> Vector2:
	if not _grips.has(weapon):
		_grips[weapon] = GRIP
		var image := pixels(weapon)
		if used(weapon).size.y > used(weapon).size.x:
			var y := image.get_height() / 2
			for x in image.get_width():
				if image.get_pixel(x, y).a > 0.0:
					_grips[weapon] = Vector2(x, y)
	return _grips[weapon]
