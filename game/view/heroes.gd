extends RefCounted
## Heroes a player keeps for later: class, species, outfit, face and story. One file beside
## the settings; it holds no codes and never leaves this computer.

const C := preload("res://core/config.gd")
const Kin := preload("res://core/kin.gd")
const Guise := preload("res://core/guise.gd")

const LIMIT := 12

static var path := "user://heroes.json"


## A hero as the editor keeps it. guise may hold choices this species cannot show: they wait.
static func fresh(cls := "fighter") -> Dictionary:
	return {"cls": cls, "look": C.look_or_default(cls, ""), "kin": "human", "line": "skilled", "guise": {}, "name": "", "bio": ""}


## Whatever the file says, the result is a hero that exists in this version.
static func proper(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not C.HEROES.has(str(raw.get("cls", ""))):
		return {}
	var out := fresh(str(raw["cls"]))
	out["look"] = C.look_or_default(out["cls"], str(raw.get("look", "")))
	var blood := Kin.proper(str(raw.get("kin", "")), str(raw.get("line", "")))
	out["kin"] = blood[0]
	out["line"] = blood[1]
	if raw.get("guise") is Dictionary:
		for part: String in Guise.PARTS:
			if raw["guise"].get(part) is String and (raw["guise"][part] as String).length() <= 16:
				out["guise"][part] = raw["guise"][part]
	out["name"] = str(raw.get("name", "")).strip_edges().left(C.NAME_LIMIT)
	out["bio"] = Guise.clean_bio(str(raw.get("bio", "")))
	return out


## The list in the file, or null when it cannot be read.
static func _stored() -> Variant:
	var reader := JSON.new() # parse() of an instance tells of a mistake quietly
	return reader.data if FileAccess.file_exists(path) and reader.parse(FileAccess.get_file_as_string(path)) == OK else null


static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Variant = _stored()
	for raw: Variant in (list if list is Array else []):
		var hero := proper(raw)
		if not hero.is_empty() and out.size() < LIMIT:
			out.append(hero)
	return out


## The new file takes the place of the old one in one step; an unreadable one is put aside.
static func keep(list: Array[Dictionary]) -> void:
	if FileAccess.file_exists(path) and not _stored() is Array:
		DirAccess.copy_absolute(path, path + ".broken")
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(list.slice(0, LIMIT), "\t"))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)


static func caption(hero: Dictionary) -> String:
	return "%s · %s, %s" % [hero["name"] if hero["name"] != "" else "Без имени", C.HEROES[hero["cls"]]["name"].to_lower(), (Kin.ALL[hero["kin"]]["name"] as String).to_lower()]
