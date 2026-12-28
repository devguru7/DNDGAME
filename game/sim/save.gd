extends RefCounted
## A versioned snapshot of a running game, written atomically with one backup.
## It holds the game only: no invitations, return keys, peers or addresses.
## Every field of the simulation is listed here as saved or skipped; a test compares
## the lists with the scripts, so a new field cannot be forgotten.

const C := preload("res://core/config.gd")
const Kin := preload("res://core/kin.gd")
const Combat := preload("res://core/combat.gd")
const Stocks := preload("res://core/stocks.gd")

const SCHEMA := 2 # raise it when an old file can no longer be read as it is
const READABLE := [1, 2] # 1: before the looks, heroes get the first one of their class
const MAGIC := "THIRDBELL-SAVE"

const MATCH_FIELDS := ["tick", "result", "cargo", "rope_hp", "cargo_hit_at", "settle_at", "burn_at",
	"friendly_fire", "table", "feel", "shaky", "combat", "hands_off", "hazards", "held", "replies", "next_ask", "charms", "next_charm", "_effects", "_next_hazard", "placed", "trails", "toys", "things", "next_thing", "bones"]
# Rebuilt, saved in their own part, or tied to this launch of the server.
const MATCH_SKIPPED := ["craft", "trials", "verdict", "dice", "_legs", "actors", "brains", "minds", "mission", "proposals", "arena", "events", "epoch",
	"ctrl_ver", "guard_ver", "phase", "paused", "gm_body", "attended", "_offered", "_chased", "landing", "away", "writing", "sheltered", "lags", "kept", "looking", "sharing", "guard_spawn", "guard_attacks", "_next_event", "_seats", "glooms"]

const ACTOR_FIELDS := ["seat", "hp", "max_hp", "yaw", "attack_ready_at", "dodge_ready_at", "dodge_until", "dodge_dir",
	"windup_until", "windup_target", "channel_until", "channel_kind", "captured", "mercy", "order", "prone", "stands_at", "steady_until", "block_side", "riposte", "riposte_until", "block_at", "block_ready_at", "rolled_at", "fresh_at", "winded", "open_until", "hand_at", "stroke",
	"sapped_until", "sap_at", "will_used", "daze_at", "dying", "stable", "dead", "next_death_save", "tally", "bonus_ready_at", "reaction_ready_at", "hands_at", "blows", "blows_until", "shoved", "extra_until",
	"slot_lock_until", "react", "asks", "ways", "deed", "favourites", "met", "feel", "slots", "winds", "surges", "surge_swings", "surge_until", "arrows", "splinters", "weapon",
	"shield_until", "sneak_ready_at", "vex_target", "vex_until", "hidden", "hide_serial", "conc", "dash_until", "dash_short",
	"disengage_until", "eluding_until", "aided_by", "aided_until", "slow_until", "falling_until", "inspiration", "use_inspiration", "grip", "trick", "grappling",
	"grappled_by", "escape_at", "wrest_off", "wrest_spurred", "ailments", "exhaustion", "temp_hp", "sparks", "potions", "hit_dice", "recovered", "clock",
	"rages", "rage_until", "rage_ends", "reckless", "reckless_until", "frenzy_at", "cleave_at", "hatchets", "verses", "bardic_until", "flee_until", "flee_to",
	"shapes", "shape", "form", "form_until", "claw_at", "trip_at", "stray", "lit_until",
	"poise", "renewed", "style", "stunning", "stun_at", "flurry", "combo", "daggers", "patient_until", "shaken_until",
	"smite", "smiting", "smite_free", "lay", "portion", "blade_until", "sense_until", "searing",
	"marks", "prey", "prey_used", "prey_at", "snaring", "nick_at", "offhand", "owner_id", "quarry", "goal", "circle", "rider", "helping_until", "struck_by", "risen", "mount", "steed_free", "steed_gift", "eyes_until", "pocket", "pocket_hp", "stride_until", "haste_until", "haste_by", "haste_next", "heels_until", "died_at", "lamed_until", "trodden",
	"points", "restored", "innates", "innate_until", "element", "known", "craft", "crafted",
	"gifts", "pledged", "cunning", "rite", "beams", "repel", "wound", "forged", "hexing", "dooming", "doom_at",
	"kin_used", "kin_ready", "large_until", "savage_at", "tremor_until", "chilled_until", "mirage", "brews", "ablaze", "pinned_until",
	"studied", "shut", "leaves", "recall", "sealed", "prayed", "away_until", "feathered", "leaping", "loud_until"]
# Identity, data rebuilt from the config, and whatever keys were held before the pause.
const ACTOR_SKIPPED := ["once", "slips", "jolted_until", "guards", "dealt", "bags", "deals", "grade", "id", "focus", "kind", "look", "guise", "bio", "stats", "moving", "radius", "base_speed", "tall", "eyes", "kin", "line", "lent", "_capsule", "buffered", "past", "moment", "slowed", "mired", "flying", "springy", "fears", "gloom",
	"wish", "running", "ran", "run_up", "gait", "input_until", "rolls"]

# The checkpoint before the countdown is a smaller snapshot, kept in the mission. What a body has left to spend goes into
# it by itself, core/stocks.gd names all of that; here is the rest of it: what was chosen, learned or lasts for hours.
# sim/mission.gd writes the state of the body, and all else begins anew, clocks and spells above all. tests/test_stocks.gd
# goes through ACTOR_FIELDS and asks about every one that is in none of these places.
const CHECKPOINT_FIELDS := ["inspiration", "splinters", "weapon", "react", "asks", "ways", "favourites", "met", "feel", "use_inspiration", "grip", "trick", "exhaustion", "reckless", "bardic_until",
	"shape", "style", "smite", "portion", "prey", "element", "known", "crafted", "gifts", "pledged", "repel", "wound", "hexing",
	"kin_used", "kin_ready", "brews", "studied", "shut", "leaves", "pocket", "pocket_hp"]

const BRAIN_FIELDS := ["target_id", "held_since", "intent", "last_seen", "search_until", "home", "post", "wave_at",
	"guard_point", "retreat_to", "_searched", "lulled_until", "errand_until", "errand_to", "listens_until", "_shunned", "known", "pricked_until", "noticed_at", "gaze", "sore_at", "sore_until", "withdraw_at", "backs_from", "leap_at", "harpoon_at"]
const BRAIN_SKIPPED := ["_path", "_path_goal", "_path_index", "_repath_at"] # the route is asked for again

const MISSION_FIELDS := ["scene", "stage", "braces", "turned", "gate_open", "stance", "talk", "clues",
	"finale_start", "odds", "phase2", "reinforced", "lock_key", "checkpoint", "deeds", "tried", "notes", "beam_lead", "jammed_until", "rests", "rest_until"]

const PROPOSAL_FIELDS := ["items", "_next"]


static func _copy(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).duplicate(true)
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return value


static func _take(source: Object, fields: Array) -> Dictionary:
	var out := {}
	for field: String in fields:
		out[field] = _copy(source.get(field))
	return out


## Fields a newer build added keep their defaults; unknown ones in a file are ignored.
static func _give(target: Object, fields: Array, saved: Dictionary) -> void:
	for field: String in fields:
		if not saved.has(field):
			continue
		var current: Variant = target.get(field)
		if current is Array: # assign keeps the element type of a typed array
			(current as Array).assign((saved[field] as Array).duplicate(true))
		else:
			target.set(field, _copy(saved[field]))


## What the checkpoint remembers of a body besides its state.
static func kept(actor: Object, m: Node) -> Dictionary:
	var out := _take(actor, Stocks.fields() + CHECKPOINT_FIELDS)
	if m.combat == Combat.NEW: # the old way forgets the one, and the other lasts too long there
		out["mercy"] = actor.mercy
		out["bardic_until"] = maxi(0, actor.bardic_until - m.tick) # the clock begins at nought again
	return out


static func capture(m: Node) -> Dictionary:
	var bodies: Array = []
	var ids: Array = m.actors.keys()
	ids.sort()
	for id: int in ids:
		var actor: Node3D = m.actors[id]
		var body := {"id": id, "kind": actor.kind, "look": actor.look, "origin": Kin.join(actor.kin, actor.line), "guise": actor.guise, "bio": actor.bio, "name": actor.stats["name"], "pos": actor.position,
			"fields": _take(actor, ACTOR_FIELDS)}
		if m.brains.has(id):
			body["brain"] = _take(m.brains[id], BRAIN_FIELDS)
		if m.minds.has(id):
			body["brain"] = _take(m.minds[id], BRAIN_FIELDS)
		bodies.append(body)
	return {"match": _take(m, MATCH_FIELDS), "bodies": bodies, "mission": _take(m.mission, MISSION_FIELDS),
		"proposals": _take(m.proposals, PROPOSAL_FIELDS), "dice": m.dice.save_state()}


static func _digest(body: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(body)
	return context.finish().hex_encode()


## The new file replaces the old one in one step; the previous one stays as .bak.
static func write(path: String, data: Dictionary) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var body := var_to_bytes(data)
	var fresh := path + ".tmp"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_line("%s %d %s %s" % [MAGIC, SCHEMA, C.VERSION, _digest(body)])
	file.store_buffer(body)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	if FileAccess.file_exists(path) and _read_one(path).has("data"): # never back up a broken file
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(fresh, path)


static func _read_one(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var end := bytes.find(10)
	if end < 0 or end > 200:
		return {"error": "Файл сохранения повреждён"}
	var header := bytes.slice(0, end).get_string_from_utf8().split(" ")
	if header.size() != 4 or header[0] != MAGIC:
		return {"error": "Это не сохранение игры"}
	if header[1].to_int() not in READABLE:
		return {"error": "Сохранение другой версии формата (%s, нужна %d или старше)" % [header[1], SCHEMA]}
	var body := bytes.slice(end + 1)
	if _digest(body) != header[3]: # checked before anything is decoded
		return {"error": "Файл сохранения повреждён"}
	var data: Variant = bytes_to_var(body) # plain data only, objects are never decoded
	if not data is Dictionary:
		return {"error": "Файл сохранения повреждён"}
	return {"data": data}


## {"data": ...} or {"error": reason}. A damaged file falls back to the backup.
static func read(path: String) -> Dictionary:
	var found := {"error": "Сохранения нет"}
	for candidate: String in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var result := _read_one(candidate)
		if result.has("data"):
			result["backup"] = candidate != path
			return result
		found = result
	return found


## What the master sees before loading.
static func describe(path: String) -> Dictionary:
	var result := read(path)
	if not result.has("data"):
		return {}
	var data: Dictionary = result["data"]
	var names := PackedStringArray()
	for body: Dictionary in data["bodies"]:
		if C.HEROES.has(body["kind"]):
			names.append(body["name"])
	var mission: Dictionary = data["mission"]
	var file := path + ".bak" if result["backup"] else path
	return {"at": int(FileAccess.get_modified_time(file)), "scene": mission["scene"], "stage": mission["stage"],
		"heroes": ", ".join(names), "seconds": int(data["match"]["tick"]) / C.TPS, "combat": Combat.of_save(data["match"])}
