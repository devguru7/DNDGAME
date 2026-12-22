extends RefCounted
## Shared constants. One world unit is one metre; the server runs 30 ticks per second.

const VERSION := "0.3-c"
const PORT := 7777
const TPS := 30
const SNAPSHOT_EVERY := 2
const RESERVE_SECONDS := 90.0
const NAME_LIMIT := 16
const TLS_NAME := "thirdbell-server" # the name every client verifies in DTLS mode

const WALK_SPEED := 4.5
const RUN_SPEED := 6.2
const DODGE_DISTANCE := 2.4
const DODGE_TICKS := 10
const DODGE_COOLDOWN := 90
const INPUT_BUFFER_TICKS := 4
const REACH := 1.5
const ACTOR_RADIUS := 0.4

const SWORD_INTERVAL := 36
const FIREBOLT_INTERVAL := 48
const FIREBOLT_RANGE := 36.0
const CUT_TICKS := 30
const STAND_UP_TICKS := 23
const SAP_TICKS := 180
const DEATH_SAVE_TICKS := 180

const GUARD_WINDUP := 23
const GUARD_INTERVAL := 72
const GUARD_SIGHT := 14.0
const GUARD_KEEP_TARGET := 24

const ARENA_HALF_X := 12.0
const ARENA_HALF_Z := 9.0

const CARGO_CENTER := Vector3(1.5, 0.0, 0.5)
const CARGO_RADIUS := 2.0
const CARGO_FALL_TICKS := 30
const CARGO_SAVE_DC := 13
const CARGO_HEIGHT := 4.2
const ROPE_POINT := Vector3(1.5, 1.2, -3.0)
const ROPE_AC := 11
const ROPE_HP := 2
const ROPE_BREAK_DC := 20

const CRATE_CENTER := Vector3(-3.0, 0.7, 0.5)
const CRATE_SIZE := Vector3(1.6, 1.4, 2.6)

const LAYER_WORLD := 1 # walls and obstacles: block bodies, sight and navigation
const LAYER_ACTOR := 2
const LAYER_FLOOR := 4 # walkable surfaces: bodies ignore them, height comes from the map
const SOLID := LAYER_WORLD | LAYER_FLOOR # what stops a ray

# Finale of the mission, section 9 of the design.
const BELL_TICKS := 900 # a bell every 30 s; the third one decides the ship
const FINALE_TICKS := 2700
const KEEPER_HP_PER_HERO := 130
const WAVE_EVERY := 360
const WAVE_WARNING := 45
const WAVE_LOCK := 24
const WAVE_LENGTH := 12.0
const WAVE_WIDTH := 3.0
const WAVE_DC := 14
const WAVE_PUSH := 3.0
const BEAM_WARNING := 60
const BEAM_WIDTH := 2.0
const BEAM_DC := 13
const BRACE_AC := 19
const BRACE_HP := 5
const LOCK_DC := 15
const LOCK_TICKS := 120
const TURN_TICKS := 60
const MECHANIC_INT := 13

const SPAWN_FIGHTER := Vector3(-7.0, 0.0, 0.5)
const SPAWN_WIZARD := Vector3(-6.0, 0.0, -6.0)
const SPAWN_GUARD := Vector3(6.0, 0.0, 1.5)

const HEROES := {
	"fighter": {
		"name": "Воин", "max_hp": 49, "ac": 18, "str_save": 7, "dex_save": 1,
		"athletics": 7, "attack": 7,
		"abilities": {"str": 18, "dex": 12, "int": 10, "wis": 13, "cha": 8},
		"skills": ["athletics", "perception"], "expertise": [],
	},
	"wizard": {
		"name": "Волшебник", "max_hp": 32, "ac": 13, "str_save": -1, "dex_save": 3,
		"athletics": -1, "attack": 7,
		"abilities": {"str": 8, "dex": 16, "int": 18, "wis": 12, "cha": 10},
		"skills": ["investigation"], "expertise": ["arcana"],
	},
}

## radius and speed describe the body; dice is [count, sides, bonus] of the weapon.
const MONSTERS := {
	"guard": {
		"name": "Страж цепи", "max_hp": 44, "ac": 15, "str_save": 3, "dex_save": 2, "athletics": 3,
		"attack": 5, "dice": [1, 8, 3], "windup": GUARD_WINDUP, "interval": GUARD_INTERVAL,
		"radius": 0.4, "speed": WALK_SPEED, "sight": GUARD_SIGHT,
	},
	"lookout": {
		"name": "Дозорный", "max_hp": 26, "ac": 13, "str_save": 0, "dex_save": 3, "athletics": 0,
		"attack": 5, "dice": [1, 6, 3], "windup": 27, "interval": 90,
		"radius": 0.4, "speed": 4.0, "sight": 20.0,
	},
	"keeper": {
		"name": "Смотритель отлива", "max_hp": KEEPER_HP_PER_HERO, "ac": 16, "str_save": 5, "dex_save": 2,
		"athletics": 5, "attack": 6, "dice": [2, 6, 3], "windup": 33, "interval": 90,
		"radius": 0.7, "speed": 3.0, "sight": 30.0,
	},
}
