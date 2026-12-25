extends Node
## Tiny synthesised sounds, so warnings are heard as well as seen. The bard's phrases, the
## voices of the druid's beasts, the monk's blows, the paladin's light, the ranger's hunt,
## the sorcerer's elements, the warlock's abyss, the gifts of the species, the situations, the
## spells of the book and the companions come from tools/sounds/build.py.

const RATE := 22050
const SONGS := ["inspire", "mock", "whispers", "pattern", "heal", "retort"]
const WILD := ["howl", "growl", "meow", "shape", "roots", "thunder", "wisp"]
const OATH := ["smite", "burn", "hallow", "lay", "command"]
const TRAIL := ["bow", "blade", "mark", "vines", "spikes", "hush", "whistle", "bark", "whine"]
const SURGE := ["fire", "cold", "lightning", "acid", "poison", "thunder", "psychic", "breath", "dread", "blood", "craft", "spring"]
const ABYSS := ["beam", "ray", "curse", "dark", "whisper", "hold", "rebuke", "forge", "boon"]
const DEED := ["splash", "croak", "bell", "gong"]
const GEAR := ["take", "drop", "wear", "drink", "glass"]
const KIN := ["stone", "defy", "luck", "grow", "toy", "voice"]
const BOOK := ["lead", "wood", "aim", "hex", "colors", "fog", "berry", "grease", "star", "brave", "laugh", "shards", "wound", "spring", "shell", "peace", "sleep", "aid", "dusk", "blur", "roll", "wind", "iron", "glass", "moon", "ghost", "prayer", "crack", "hammer", "bond", "web", "hope", "blink", "pack", "wings", "flash", "storm", "clock", "choir", "stench", "drain", "page"]
const PETS := ["hoot", "caw", "screech", "squeak", "neigh", "snort", "hoof", "groan", "rattle", "summon", "gallop", "unearth"]
const MONK := ["fist", "foot", "parry", "stun", "step", "breath"]

static var _streams: Dictionary = {} # made once for all the windows of one start of the game


func _ready() -> void:
	if not _streams.is_empty():
		return
	_streams = {
		"swing": _make(0.14, 420.0, 180.0, 0.7), "hit": _make(0.16, 160.0, 60.0, 0.45),
		"block": _make(0.18, 1400.0, 900.0, 0.1), "fire": _make(0.3, 700.0, 120.0, 0.6),
		"snap": _make(0.2, 2200.0, 200.0, 0.5), "warning": _make(0.7, 660.0, 660.0, 0.0, 3),
		"crash": _make(0.7, 110.0, 30.0, 0.75), "bell": _make(0.9, 520.0, 515.0, 0.0),
		"toll": _make(2.2, 196.0, 194.0, 0.02), "creak": _make(1.2, 90.0, 140.0, 0.35, 4),
		"chain": _make(0.9, 900.0, 300.0, 0.85, 7), "wave": _make(0.9, 180.0, 70.0, 0.9),
		"deny": _make(0.12, 220.0, 150.0, 0.1), "ping": _make(0.25, 880.0, 1180.0, 0.0),
		"roar": _make(0.8, 130.0, 70.0, 0.45, 2),
		"heal": _make(0.5, 520.0, 1040.0, 0.0, 2),
	}
	for song: String in SONGS:
		_streams["song_" + song] = load("res://assets/sounds/song_%s.wav" % song)
	for sound: String in WILD:
		_streams[sound] = load("res://assets/sounds/wild_%s.wav" % sound)
	for sound: String in OATH:
		_streams["oath_" + sound] = load("res://assets/sounds/oath_%s.wav" % sound)
	for sound: String in TRAIL:
		_streams["trail_" + sound] = load("res://assets/sounds/trail_%s.wav" % sound)
	for sound: String in GEAR:
		_streams["gear_" + sound] = load("res://assets/sounds/gear_%s.wav" % sound)
	for sound: String in DEED:
		_streams["deed_" + sound] = load("res://assets/sounds/deed_%s.wav" % sound)
	for sound: String in SURGE:
		_streams["surge_" + sound] = load("res://assets/sounds/surge_%s.wav" % sound)
	for sound: String in ABYSS:
		_streams["abyss_" + sound] = load("res://assets/sounds/abyss_%s.wav" % sound)
	for sound: String in KIN:
		_streams["kin_" + sound] = load("res://assets/sounds/kin_%s.wav" % sound)
	for sound: String in BOOK:
		_streams["book_" + sound] = load("res://assets/sounds/book_%s.wav" % sound)
	for sound: String in PETS:
		_streams["pet_" + sound] = load("res://assets/sounds/pet_%s.wav" % sound)
	for sound: String in MONK:
		_streams["monk_" + sound] = load("res://assets/sounds/monk_%s.wav" % sound)


func _make(length: float, from_hz: float, to_hz: float, noise: float, pulses: int = 1) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in count:
		var k := float(i) / count
		phase += TAU * lerpf(from_hz, to_hz, k) / RATE
		var envelope := 1.0 - fposmod(k * pulses, 1.0)
		var sample := lerpf(sin(phase), rng.randf_range(-1.0, 1.0), noise) * envelope * 0.4
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


## A deafened hero hears nothing of the world; the signals of the interface stay.
var deaf := false


## pitch: the same voice higher or lower, so that kindred spells differ.
func play(sound: String, pitch := 1.0) -> void:
	if deaf and sound not in ["deny", "ping"]:
		return
	var player := AudioStreamPlayer.new()
	player.stream = _streams[sound]
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
