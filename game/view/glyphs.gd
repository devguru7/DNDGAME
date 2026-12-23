extends RefCounted
## A small sign for every spell of the book: it flashes over the hands, marks whoever bears
## the spell, lies on the key and on the page. A sign is drawn with strokes on a field ten
## by ten, "xy" for a point, a space between the strokes, "oxyr" for a circle of r halves.
## The frame around it tells the school.

const G := preload("res://core/grimoire.gd")

const HEART := "512628485768888651"
const SHIELD := "18599883502318"
const STEEL_TIP := "5059 3272"

const SIGNS := {
	"acid_splash": "59363351737659 1325 9785", "guidance": "5157 355775 o592", "produce_flame": "52344759667452 11225171 7182", "ray_of_frost": "1155 5559 5595 5588 4664", "resistance": SHIELD + " 5357 3575",
	"shillelagh": "2069 5486 4617 6798", "shocking_grasp": "69456541 o558", "spare_the_dying": HEART + " 5355 4464", "true_strike": "o556 5059 1525 7595",

	"bane": "5951 345174 2888 3676", "burning_hands": "5017 5039 5059 5079 5097", "color_spray": "5016 5058 5096 o182 o592 o982", "divine_favor": "5058 3373 1727 9787 2536 8576", "expeditious_retreat": "124518 427548 729578",
	"feather_fall": "11366999966311 1188 3353 4464", "find_familiar": "o432 o632 50465450 2436160324 8476968384 4738586737", "fog_cloud": "1738577897 1435547594 1132517291", "goodberry": "o324 o724 o564 5868 6889", "grease": "12317192733312 2688 688886", "guiding_bolt": "697796756355365769 1144 2132",
	"heroism": "1218355975989212 2484", "hideous_laughter": "24518424 263746 667786", "ice_knife": "5036597650 3676 1213 9293", "inflict_wounds": "2149 4169 6189", "jump": "1126587682 638294",
	"mage_armor": "392715363171768597795739", "sanctuary": "111559959111 o534", "sleep": "38783474 63836181", "thunderwave": "223528 416549 609569",

	"acid_arrow": "1188 588885 o722 o842", "aid": "5359 2686 1232 2123 7292 8183", "barkskin": "5059 5317 5397 5639 5679", "blindness": "05376795633305 1189", "blur": "o373 o673 103550 406580",
	"enhance_ability": "255885 225582", "enlarge": "3363663633 6799 799997 3300 200002", "find_steed": "2112164769888481 2747 7363 o492", "flame_blade": "42364759677562 5052 2272", "flaming_sphere": "o446 7699 5588 8597", "gust_of_wind": "0767887968 0585938273 0353",
	"heat_metal": "1383613113 25362739 55665769 85968799", "lesser_restoration": "5059 32743678", "magic_weapon": "1177 2442 8689 6898 7899", "mind_spike": "o346 99566599", "mirror_image": "o282 2126 o592 5157 o882 8186",
	"moonbeam": "795937365474555879 3330 5350 7370", "phantasmal_force": "212659868163514321 o362 o662", "prayer_of_healing": "215981 5357 4666", "protection_from_poison": SHIELD + " 57446457 5463", "shatter": "o558 5946654350 4617 6592",
	"silence": "15465566955315 5059", "spiritual_weapon": "2686892926 5056", "warding_bond": "o356 o656", "web": "5059 0595 1188 1881 o554 o557", "animate_dead": "2529589885 353233 757277 o372 o672 4252 5062", "beacon_of_hope": "30466670 o573 1736 9776 2938 8978",
	"bestow_curse": "18985118 o562 5253", "blink": "1787 698765 8323 412345", "conjure_animals": "o534 o262 o482 o682 o862", "fly": "5235081452 5275988452", "lightning_bolt": "69256630 99769672", "mass_healing_word": "1319999353303313 5458 3676",
	"protection_from_energy": SHIELD + " 68456542", "sleet_storm": "5059 1287 1782 385778 325272", "slow": "2989208029 4353", "spirit_guardians": "o554 395879 022320 927370", "stinking_cloud": "2416385978968424 33223120 63526150", "vampiric_touch": "1898 283348 687388 o512",
	"wind_wall": "20332639 50635669 80938699",
}
const FRAMES := {"abjuration": 6, "conjuration": 24, "divination": 2, "enchantment": 0, "evocation": 5, "illusion": -3, "necromancy": 3, "transmutation": 4}

static var _cache: Dictionary = {} # id -> strokes from -0.5 to 0.5


static func _ring(at: Vector2, radius: float, steps := 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		out.append(at + Vector2(sin(TAU * i / steps), cos(TAU * i / steps)) * radius)
	return out


## The strokes of a sign, a metre across, y up.
static func strokes(id: String) -> Array:
	if not _cache.has(id):
		var out: Array = []
		for token: String in str(SIGNS[id]).split(" ", false):
			if token[0] == "o":
				out.append(_ring(_point(token, 1), int(token[3]) / 18.0))
				continue
			var line := PackedVector2Array()
			for i in range(0, token.length() - 1, 2):
				line.append(_point(token, i))
			out.append(line)
		_cache[id] = out
	return _cache[id]


static func _point(text: String, at: int) -> Vector2:
	return Vector2(int(text[at]) - 4.5, int(text[at + 1]) - 4.5) / 9.0


## The outline of the school around the sign: how many corners, a spiral, an eye.
static func frame(school: String) -> Array:
	var corners: int = FRAMES[school]
	match corners:
		0:
			var line := PackedVector2Array()
			for i in 41:
				line.append(Vector2(sin(i * 0.32), cos(i * 0.32)) * lerpf(0.98, 0.76, i / 40.0))
			return [line]
		2:
			var above := PackedVector2Array()
			var below := PackedVector2Array()
			for i in 17:
				var k := i / 16.0
				above.append(Vector2(lerpf(-1.25, 1.25, k), 0.86 * sin(PI * k)))
				below.append(Vector2(lerpf(-1.25, 1.25, k), -0.86 * sin(PI * k)))
			return [above, below]
		-3:
			return [_ring(Vector2(-0.14, 0), 0.86, 24), _ring(Vector2(0.14, 0), 0.86, 24)]
		3:
			return [PackedVector2Array([Vector2(-1.3, 0.72), Vector2(1.3, 0.72), Vector2(0, -1.4), Vector2(-1.3, 0.72)])]
		4:
			return [PackedVector2Array([Vector2(0, 1.12), Vector2(1.12, 0), Vector2(0, -1.12), Vector2(-1.12, 0), Vector2(0, 1.12)])]
		5:
			return [_ring(Vector2.ZERO, 0.98, 5), _ring(Vector2.ZERO, 0.88, 5)]
	return [_ring(Vector2.ZERO, 0.9, corners)]


## What is wrong with the signs; an empty list means they are sound.
static func faults() -> PackedStringArray:
	var out := PackedStringArray()
	var seen := {}
	for id: String in G.ALL:
		if not SIGNS.has(id):
			out.append(id + ": нет знака")
			continue
		if seen.has(SIGNS[id]):
			out.append("%s и %s: один знак" % [id, seen[SIGNS[id]]])
		seen[SIGNS[id]] = id
		for token: String in str(SIGNS[id]).split(" ", false):
			var digits := token.trim_prefix("o")
			if not digits.is_valid_int() or (digits.length() != 3 if token[0] == "o" else digits.length() < 4 or digits.length() % 2 == 1):
				out.append("%s: черта «%s»" % [id, token])
		if not FRAMES.has(G.ALL[id].get("school", "")):
			out.append(id + ": нет школы")
	for id: String in SIGNS:
		if not G.ALL.has(id):
			out.append(id + ": знак без заклинания")
	return out
