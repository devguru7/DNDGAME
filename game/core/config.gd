extends RefCounted
## Shared constants. One world unit is one metre; the server runs 30 ticks per second.

const VERSION := "0.8-b"
const PORT := 7777
const TPS := 30
## The length of a round of the rules, and with it of a turn: the one number to change. Everything the
## rules measure in rounds, minutes and hours is counted from it, a minute being ten rounds, and so are
## the words on the screen (core/clock.gd). What a body, a scene, a person or the network needs has its own
## ticks below and stays: swings, wind-ups, flights, falls, hands at a lock, bells, waves, the master's
## time to answer. The server and the client have to be of one build. docs/RULES.md lists both kinds.
const ROUND_SECONDS := 8
const ROUND := ROUND_SECONDS * TPS
const MINUTE := 10 * ROUND
const HOUR := 60 * MINUTE
const SNAPSHOT_EVERY := 2
const RESERVE_SECONDS := 90.0
const NAME_LIMIT := 16
const TLS_NAME := "thirdbell-server" # the name every client verifies in DTLS mode

const WALK_SPEED := 4.5
const RUN_SPEED := 6.2
const TELEPORT := 3.0 # metres at once: nobody has walked there
const DODGE_DISTANCE := 2.4
const DODGE_TICKS := 10
const LEAP_DISTANCE := 9.0 # the spell Jump turns one dodge a round into this
const LEAP_TICKS := 18
const DODGE_COOLDOWN := 90
const INPUT_BUFFER_TICKS := 4
const REACH := 1.5
const ACTOR_RADIUS := 0.4

const SWORD_INTERVAL := 36
const FIREBOLT_INTERVAL := 48
const CUT_TICKS := 30
const STAND_UP_TICKS := 23
const STEADY_TICKS := ROUND # after getting up no shove throws a body down again
const SAP_TICKS := ROUND
const DEATH_SAVE_TICKS := ROUND

const GUARD_WINDUP := 23
const GUARD_INTERVAL := 72
const GUARD_SIGHT := 14.0
const GUARD_LEASH := 6.0 # metres from the place it was told to guard
const EARSHOT := 4.0 # metres at which a blinded monster, or anybody facing the unseen, still finds a foe
const GUARD_KEEP_TARGET := 24
const CHAIN_EVERY := 300 # a guard hauls whoever keeps just out of its reach
const LEAP_EVERY := 240 # a guard after whoever runs: a hero with ten seconds of breath in one run is still caught, see test_leap

const ARENA_HALF_X := 12.0
const ARENA_HALF_Z := 9.0

const CARGO_CENTER := Vector3(1.5, 0.0, 0.5)
const CARGO_RADIUS := 2.0
const CARGO_FALL_TICKS := 30
const CARGO_SAVE_DC := 13
const CARGO_DICE := [3, 6]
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
const LAYER_SMALL := 8 # small bodies: a halfling slips between all the others but not these
const SOLID := LAYER_WORLD | LAYER_FLOOR # what stops a ray

# Finale of the mission, section 9 of the design.
const BELL_TICKS := 90 * TPS # the third bell decides the ship
const FINALE_TICKS := 3 * BELL_TICKS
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
const BEAM_DICE := [2, 6]
const BRACE_AC := 19
const BRACE_HP := 5
const BRACE_BLOW := {"length": REACH + 0.6, "angle": 110.0} # where a heavy blow of a monster tears one off
const LOCK_DC := 15
const LOCK_TICKS := 120
const TURN_TICKS := 60
# What the situations of core/situations.gd change in the mission.
const ASK_TICKS := 600 # the master has 20 s for a card, 8 s while somebody is fighting
const ASK_FIGHT_TICKS := 240
const VOW_TICKS := ROUND # the keeper listens for a round
const ERRAND_TICKS := 1200 # the guard is away for 40 s
const LULL_TICKS := 900
const LULL_SIGHT := 4.0 # an answered roll call: only what comes this close is a stranger
const ERRAND_SIGHT := 1.5
const JAM_TICKS := 600 # a wedged door holds the second lookout back
const FOREWARNED := 20 # waves and beams are heard this much earlier by those who understood them
const WEAK_ROPE_DC := 13
# Things (core/items.gd, sim/gear.gd).
const PICK_TICKS := 15
const DON_TICKS := 30
const BOND_TICKS := 300 # ten seconds of quiet stand for the short rest of an attunement
const FLASK_RANGE := 6.0
const FLASK_INTERVAL := 45
const CALTROPS_DC := 15
const CALTROPS_RADIUS := 0.9
const MECHANIC_INT := 13

const SPAWN_FIGHTER := Vector3(-7.0, 0.0, 0.5)
const SPAWN_WIZARD := Vector3(-6.0, 0.0, -6.0)
const SPAWN_GUARD := Vector3(6.0, 0.0, 1.5)

## mail: armour that is heard and hinders Stealth (SRD p. 92), see sim/mail.gd. The priest has none: 18 is a shield, Dexterity and
## a breastplate, which the figure wears.
const HEROES := {
	"fighter": {
		"name": "Воин", "max_hp": 49, "ac": 18, "str_save": 7, "dex_save": 1, "con_save": 6, "int_save": 0, "wis_save": 1, "cha_save": -1,
		"athletics": 7, "attack": 7, "mail": "кольчуга",
		"abilities": {"str": 18, "dex": 12, "con": 16, "int": 10, "wis": 13, "cha": 8},
		"hit_die": 10, "skills": ["athletics", "perception"], "expertise": [],
	},
	"wizard": {
		"name": "Волшебник", "max_hp": 32, "ac": 13, "str_save": -1, "dex_save": 3, "con_save": 2, "int_save": 7, "wis_save": 4, "cha_save": 0,
		"athletics": -1, "attack": 7,
		"abilities": {"str": 8, "dex": 16, "con": 14, "int": 18, "wis": 12, "cha": 10},
		"hit_die": 6, "skills": ["investigation"], "expertise": ["arcana"],
	},
	"rogue": {
		"name": "Плут", "max_hp": 38, "ac": 16, "str_save": 0, "dex_save": 7, "con_save": 2, "int_save": 4, "wis_save": 1, "cha_save": 0,
		"athletics": 0, "attack": 7,
		"abilities": {"str": 10, "dex": 18, "con": 14, "int": 13, "wis": 12, "cha": 10},
		"hit_die": 8, "skills": ["perception", "acrobatics"], "expertise": ["stealth", "sleight"], "tools": ["sleight"],
	},
	"priest": {
		"name": "Жрец", "max_hp": 43, "ac": 18, "str_save": 0, "dex_save": 2, "con_save": 3, "int_save": -1, "wis_save": 7, "cha_save": 4,
		"athletics": 0, "attack": 3,
		"abilities": {"str": 10, "dex": 14, "con": 16, "int": 8, "wis": 18, "cha": 12},
		"hit_die": 8, "skills": ["medicine", "persuasion"], "expertise": [],
	},
	"barbarian": {
		"name": "Варвар", "max_hp": 55, "ac": 15, "str_save": 7, "dex_save": 2, "con_save": 6, "int_save": -1, "wis_save": 1, "cha_save": 0,
		"athletics": 7, "attack": 7,
		"abilities": {"str": 18, "dex": 14, "con": 16, "int": 8, "wis": 12, "cha": 10},
		"hit_die": 12, "skills": ["athletics", "intimidation", "survival"], "expertise": [],
	},
	"bard": {
		"name": "Бард", "max_hp": 38, "ac": 14, "str_save": -1, "dex_save": 5, "con_save": 2, "int_save": 0, "wis_save": 1, "cha_save": 7,
		"athletics": 0, "attack": 5,
		"abilities": {"str": 8, "dex": 15, "con": 14, "int": 10, "wis": 12, "cha": 18},
		"hit_die": 8, "skills": ["deception", "insight", "arcana", "history", "investigation"], "expertise": ["performance", "persuasion"], "jack": true, "tools": ["performance"],
	},
	"druid": {
		"name": "Друид", "max_hp": 38, "ac": 15, "str_save": 0, "dex_save": 2, "con_save": 2, "int_save": 4, "wis_save": 7, "cha_save": -1,
		"athletics": 0, "attack": 7,
		"abilities": {"str": 10, "dex": 14, "con": 14, "int": 12, "wis": 18, "cha": 8},
		"hit_die": 8, "skills": ["nature", "animals", "perception", "survival"], "expertise": [], "lore": ["arcana", "nature"],
	},
	"monk": {
		"name": "Монах", "max_hp": 38, "ac": 17, "str_save": 3, "dex_save": 7, "con_save": 2, "int_save": 0, "wis_save": 3, "cha_save": -1,
		"athletics": 0, "attack": 7,
		"abilities": {"str": 10, "dex": 18, "con": 14, "int": 10, "wis": 16, "cha": 8},
		"hit_die": 8, "skills": ["acrobatics", "stealth", "insight", "religion"], "expertise": [],
	},
	"paladin": {
		"name": "Паладин", "max_hp": 44, "ac": 19, "str_save": 4, "dex_save": 0, "con_save": 2, "int_save": -1, "wis_save": 3, "cha_save": 6,
		"athletics": 7, "attack": 7, "mail": "кольчуга",
		"abilities": {"str": 18, "dex": 10, "con": 14, "int": 8, "wis": 10, "cha": 16},
		"hit_die": 10, "skills": ["athletics", "persuasion", "insight", "religion"], "expertise": [],
	},
	"ranger": {
		"name": "Следопыт", "max_hp": 44, "ac": 16, "str_save": 3, "dex_save": 7, "con_save": 2, "int_save": 0, "wis_save": 3, "cha_save": -1,
		"athletics": 3, "attack": 7,
		"abilities": {"str": 10, "dex": 18, "con": 14, "int": 10, "wis": 16, "cha": 8},
		"hit_die": 10, "skills": ["athletics", "perception", "stealth", "animals"], "expertise": ["survival"],
	},
	"sorcerer": {
		"name": "Чародей", "max_hp": 37, "ac": 16, "str_save": -1, "dex_save": 2, "con_save": 5, "int_save": 1, "wis_save": 0, "cha_save": 7,
		"athletics": -1, "attack": 7,
		"abilities": {"str": 8, "dex": 14, "con": 14, "int": 13, "wis": 10, "cha": 18},
		"hit_die": 6, "skills": ["arcana", "insight", "intimidation", "religion"], "expertise": [],
	},
	"warlock": {
		"name": "Колдун", "max_hp": 38, "ac": 14, "str_save": -1, "dex_save": 2, "con_save": 2, "int_save": 0, "wis_save": 4, "cha_save": 7,
		"athletics": -1, "attack": 7,
		"abilities": {"str": 8, "dex": 14, "con": 14, "int": 10, "wis": 13, "cha": 18},
		"hit_die": 8, "skills": ["deception", "history", "investigation", "intimidation"], "expertise": [],
	},
}
const CLASS_HINTS := {
	"fighter": "держит строй мечом и щитом",
	"wizard": "бьёт издалека, взрывает и замораживает",
	"rogue": "лук, скрытность и точные удары",
	"priest": "лечит, благословляет и жжёт светом",
	"barbarian": "врывается с секирой, в ярости держит удар",
	"bard": "вдохновляет, сбивает врагов с толку, лечит",
	"druid": "оборачивается зверем, опутывает и зовёт молнию",
	"monk": "быстрые руки и ноги: оглушает, валит, возвращает удар",
	"paladin": "карает мечом, лечит касанием, бережёт стоящих рядом",
	"ranger": "метит добычу, бьёт из длинного лука, читает следы, ходит с собакой",
	"sorcerer": "меняет стихию и саму форму заклинаний, дышит как дракон",
	"warlock": "лучи в разные цели, сглаз и тьма, в которой видит только он",
}

## What R offers each class; the first entry is the default. The third part is what the creature answers
## with in this setting: the words sim/reactions.gd and the files of the classes ask by.
const REACTIONS := {
	"fighter": [["all", "прикрыть или ударить уходящего", ["protect", "leaving"]], ["protect", "только прикрывать", ["protect"]], ["attack", "только бить уходящих", ["leaving"]], ["off", "выключена", []]],
	"wizard": [["save", "Щит, если спасёт", ["shield"]], ["first", "Щит при первом попадании", ["shield"]], ["off", "выключена", []]],
	"rogue": [["all", "уклониться или ударить уходящего", ["dodge", "leaving"]], ["dodge", "только уклоняться", ["dodge"]], ["attack", "только бить уходящих", ["leaving"]], ["off", "выключена", []]],
	"priest": [["off", "булава на поясе", []], ["on", "булава в руке: бить уходящих", ["leaving"]]],
	"barbarian": [["all", "ударить уходящего", ["leaving"]], ["off", "выключена", []]],
	"bard": [["save", "острое слово, если отведёт удар", ["cut_save"]], ["damage", "острое слово против урона", ["cut_damage"]], ["attack", "кинжал: бить уходящих", ["leaving"]], ["off", "выключена", []]],
	"druid": [["all", "ударить уходящего посохом или зубами", ["leaving"]], ["off", "выключена", []]],
	"monk": [["all", "отвести и вернуть удар или бить уходящего", ["deflect", "give_back", "leaving"]], ["deflect", "только отводить, сосредоточение беречь", ["deflect"]], ["attack", "только бить уходящих", ["leaving"]], ["off", "выключена", []]],
	"paladin": [["all", "ударить уходящего", ["leaving"]], ["off", "выключена", []]],
	"ranger": [["all", "ударить уходящего, пока в руках клинки", ["leaving"]], ["off", "выключена", []]],
	"sorcerer": [["save", "Щит, если спасёт", ["shield"]], ["first", "Щит при первом попадании", ["shield"]], ["off", "выключена", []]],
	"warlock": [["low", "возмездие, когда HP меньше половины", ["rebuke"]], ["first", "возмездие за первый же урон", ["rebuke"]], ["attack", "клинок: бить уходящих", ["leaving"]], ["off", "выключена", []]],
}
## In these settings nothing is spent on an answer that is not worth it.
const REACTIONS_CAREFUL := ["save", "low"]
## Reactions that no setting names, they come with a thing, a kind or a spell. false: silent only while
## the setting is "off". true: answer even then, they have a switch of their own.
const REACTIONS_ANY := {"evade": false, "feather": false, "soft_landing": false, "endure": true, "kin_answer": true}

const SPELL_DC := 15
const BLADES := ["fighter", "rogue", "barbarian", "bard", "druid", "monk", "paladin", "ranger", "sorcerer", "warlock"] # who can cut a rope: a sickle, a dagger or teeth count too
const CASTERS := ["wizard", "priest", "bard", "druid", "paladin", "ranger", "sorcerer", "warlock"]
const BONUS_TICKS := ROUND
const REACTION_TICKS := ROUND
const SLOT_LOCK_TICKS := ROUND
const ROGUE_INTERVAL := 42
const PRIEST_INTERVAL := 45
const SURGE_INTERVAL := 12
const SWAP_TICKS := 9
const SHIELD_TICKS := ROUND
const SHIELD_AC := 5
const FAITH_AC := 2
const FAITH_TICKS := 10 * MINUTE
const BLESS_TICKS := MINUTE
const BLESS_RANGE := 9.0
const HEAL_RANGE := 18.0
const SNEAK_TICKS := ROUND
const VEX_TICKS := 2 * ROUND
const HIDE_DC := 15
const AID_DC := 10
const CUNNING_TICKS := ROUND / 2 # a dash or a disengage: the rest of the turn
const FIREBALL_RANGE := 45.0
const FIREBALL_RADIUS := 6.0
const MISTY_RANGE := 9.0
const ICE_LENGTH := 9.0
const ICE_WIDTH := 3.0
const ICE_TICKS := 2 * ROUND
const BURN_TICKS := ROUND
const FALL_TICKS := 90
const GRIP_AC := 2 # what the shield on the back no longer gives
const FIST_DC := 15 # 8 + Strength + proficiency: shoving and grappling
const ESCAPE_TICKS := ROUND
const TRICK_DC := 15 # Cunning Strike
const POISON_TICKS := MINUTE
const WITHDRAW_TICKS := ROUND / 4 # half the pace, half the time
const STEP_BACK_TICKS := ROUND / 6 # Tactical Shift of the second wind
const SURGE_TICKS := ROUND / 2 # Action Surge: the extra action is for this turn only
const SPARK_RANGE := 9.0
const MISSILE_RANGE := 36.0
const KEY_TICKS := 30
const TRICKS := [["", "обычный"], ["trip", "подсечка"], ["withdraw", "отскок"], ["poison", "яд"]]
const FALL_DICE := [1, 6]
const AXE_INTERVAL := 45 # heavier than a sword
const RAGE_TICKS := 2 * ROUND # to the end of the next round, prolonged by every attack on a foe
const RAGE_LONGEST := 10 * MINUTE
const RAGE_BONUS := 2 # to damage with Strength; Frenzy throws as many d6
const RECKLESS_TICKS := ROUND
const LIGHT_FEET := 4.0 / 3.0 # Fast Movement: 40 feet instead of 30
const BARD_INTERVAL := 45
const BARD_RANGE := 18.0
const BARDIC_DIE := 8
const BARDIC_LASTS := HOUR
const MOCK_TICKS := 2 * ROUND # to the end of its next turn
const FLEE_RANGE := 9.0
const PATTERN_RANGE := 36.0
const PATTERN_SIZE := 9.0
const PATTERN_TICKS := MINUTE
const DRUID_INTERVAL := 45
const WISP_TICKS := 2 * ROUND # to the end of the druid's next turn
const SHAPE_LASTS := 2 * HOUR # two hours, half the level
const SHAPE_TEMP_HP := 5
const CLAW_GAP := 12 # between the two blows of a pair
const TRIP_TICKS := ROUND # a bite fells once a round
const ENTANGLE_RANGE := 27.0
const ENTANGLE_SIZE := 6.0
const ENTANGLE_TICKS := MINUTE
const STORM_RANGE := 36.0
const STORM_RADIUS := 18.0 # the cloud
const BOLT_RADIUS := 1.5 # one lightning
const STORM_TICKS := 10 * MINUTE
const LAND_RANGE := 18.0
const LAND_RADIUS := 3.0
const MONK_INTERVAL := 36
const MONK_DC := 14 # 8 + Wisdom + proficiency
const FIST_DIE := 8
const FLURRY_GAP := 10 # between the two blows
const HAND_PUSH := 4.5
const DEFLECT := 9 # Dexterity and the level, added to 1d10
const RETURN_RANGE := 18.0
const SLOW_FALL := 25
const STYLES := [["topple", "сбить с ног"], ["push", "оттолкнуть"], ["addle", "сбить с толку"]]
const PALADIN_DC := 14 # 8 + Charisma + proficiency
const SMITES := { # circle: the lowest slot that pays for it
	"divine": {"name": "Божественная кара", "short": "божественная", "circle": 1, "die": 8, "harm": "radiant"},
	"searing": {"name": "Жгучая кара", "short": "жгучая", "circle": 1, "die": 6, "harm": "fire"},
	"shining": {"name": "Сияющая кара", "short": "сияющая", "circle": 2, "die": 6, "harm": "radiant"},
}
const SMITE_TICKS := MINUTE
const LAY_CURE := 5
const PORTIONS := [10, 25, 5] # what one touch gives at most
const BLADE_BONUS := 3
const BLADE_TICKS := 10 * MINUTE
const COMMAND_RANGE := 18.0
const SENSE_RANGE := 18.0
const AURA_RADIUS := 3.0
const AURA_BONUS := 3 # Charisma

const RANGER_DC := 14 # 8 + Wisdom + proficiency
const RANGER_INTERVAL := 40
const ARCHERY := 2 # the fighting style: every shot is truer
const NICK_GAP := 10 # the light blade in the other hand follows, once a round
const MARK_RANGE := 27.0
const MARK_TICKS := HOUR
const PREY := [["colossus", "Убийца колоссов", "раз в раунд +1d8 по раненому врагу"], ["horde", "Сокрушитель орды", "раз в раунд ещё удар по врагу рядом с целью"]]
const PREY_NEAR := 1.5
const SNARE_TICKS := MINUTE
const SPIKE_RANGE := 45.0
const SPIKE_RADIUS := 6.0
const SPIKE_TICKS := 10 * MINUTE
const SPIKE_STEP := 1.5 # every five feet cost 2d4
const TRACKLESS_TICKS := HOUR
const TRACKLESS_RADIUS := 9.0
const TRACKLESS_BONUS := 10
const STRIDE_TICKS := HOUR
const HASTE_TICKS := MINUTE
const HASTE_RANGE := 9.0
const HASTE_AC := 2
const HASTE_GAP := 14 # the extra blow follows the usual one, not together with it
const HEELS_TICKS := MINUTE # one click of the boots of speed
const REVIVE_TICKS := MINUTE # dead for no more than a minute
const BLOWS := ["fighter", "rogue", "barbarian", "paladin", "monk", "ranger"] # whose left button is the Attack action
const TWICE := ["fighter", "barbarian", "monk", "paladin", "ranger"] # Extra Attack: two blows for one such action
const TRACK_DC := 10
const TRACK_REACH := 8.0 # how far from the hero a trail may pass to be found
const TRACK_STEP := 0.9
const TRACK_KEEP := 90

const CHARISMA := 4 # the sorcerer's modifier: how many dice, companions and bursts it allows
const SORCERER_INTERVAL := 45
const INNATE_TICKS := MINUTE
const ORB_RANGE := 27.0
const ORB_LEAP := 9.0
const TOUCH_FAR := 9.0 # Distant Spell on a spell with a range of touch
const BREATH_LENGTH := 4.5
const BREATH_TICKS := MINUTE
const DREAD_LENGTH := 9.0
const DREAD_TICKS := MINUTE
const DREAD_RUN := 18.0 # the Dash of whoever flees

const WARLOCK_CHARISMA := 4
const WARLOCK_INTERVAL := 75 # an action is a whole volley, so it takes longer than one bolt
const BLAST_RANGE := 36.0
const BLAST_PUSH := 3.0
const BEAM_LEAST := 6 # between two beams that are aimed one after the other
const BEAM_GAP := 15 # when the next one leaves by itself, for the same target
const BEAM_HOLD := 90 # a beam whose target fell waits this long for a new one
const HEX_RANGE := 27.0
const HEX_TICKS := 8 * HOUR # eight hours with a slot of circle III
const GLOOM_RANGE := 18.0
const GLOOM_RADIUS := 4.5
const GLOOM_TICKS := 10 * MINUTE
const DEVIL_SIGHT := 36.0
const SUGGEST_RANGE := 9.0
const HOLD_RANGE := 18.0
const HOLD_TICKS := MINUTE
const REBUKE_RANGE := 18.0
const REBUKE_DICE := 4 # d10: two, and one more for every circle above the first
const DOOM_DICE := 4 # d8 of Eldritch Smite: one and one more for every circle of the slot
const BOON := 9 # Dark One's Blessing: Charisma and the level
const BOON_NEAR := 3.0
const VIGOR := 12 # False Life with its dice at their best
const SHADOW_AC := 15
const SPARE_RANGE := 9.0
const RITE_TICKS := MINUTE

const KIN_LINE := 9.0 # the breath of a dragonborn drawn out into a stripe
const KIN_LINE_HALF := 0.75
const KIN_LARGE_TICKS := 10 * MINUTE
const KIN_TREMOR_RANGE := 18.0
const KIN_TREMOR_TICKS := 10 * MINUTE
const KIN_ENDURE_FROM := 5 # a goliath does not spend its endurance on scratches
const KIN_SOUND_RANGE := 9.0
const KIN_SOUND_TICKS := MINUTE
const KIN_HEARD := 18.0 # how far a false sound calls
const KIN_TOYS := 3

const HOUND_ID := 50 # the hound of seat 3 is actor 53
const HOUND := { # SRD 5.2.1, page 357: Mastiff
	"name": "Собака", "title": "Сторожевая собака", "type": "beast", "max_hp": 5, "ac": 12, "str_save": 1, "dex_save": 2, "con_save": 1, "int_save": -4, "wis_save": 3, "cha_save": -2,
	"athletics": 1, "attack": 3, "dice": [1, 6, 1], "interval": 150, "sight": 18.0,
	"abilities": {"str": 13, "dex": 14, "con": 12, "int": 3, "wis": 12, "cha": 7}, "hit_die": 8, "skills": [], "expertise": [],
	"radius": 0.32, "height": 0.8, "eyes": 0.65, "speed": WALK_SPEED * 4.0 / 3.0,
}
const HOUND_NAMES := {"trail": "Искра", "heron": "Рыжик", "ice": "Буран"}
const MONSTER_LIMIT := 8

## Whom a monster would rather strike: how many metres farther than he is each of these seems to it. A dog is a nuisance, its
## master is the danger; a bird is hardly worth a blow. Who seems nearer: "mirror" and "grudge" below.
const NUISANCE := {"hound": 4.0, "familiar": 9.0, "steed": 2.0, "zombie": 1.0, "skeleton": 1.0}

## radius and speed describe the body, stature how high it looks to a shot of the new way when that is
## not the height of a man; memory: ticks it looks for whoever it has lost from sight;
## boss: in the new way of fighting it is not thrown down nor held so easily, see core/boss.gd;
## mirror: how many metres nearer whoever works at a mirror seems to it in the second phase;
## grudge: the same of whoever has wounded it last, in the new way of fighting, while it remembers that.
## moves: what it can do. "attack" is the ordinary blow, the one the master's attack key and the
## blow at whoever walks away use too; the others are named by whoever asks for them. In a move:
##   name for the attack roll in the log, harm the type of damage, dice [count, sides, bonus],
##   windup: ticks between the first sign of it and the blow; the new way of fighting makes a short one longer,
##     and that of a "heavy" blow longer still, see WINDUPS in core/hand.gd;
##   warns: the shape everybody sees on the floor while it winds up, the kind of a hazard. "sector"
##     strikes all in it, "aim" the first on the line, "wave" all in the strip, who save against
##     dc, "leap" all in the circle where the monster comes down, "harpoon" the first in the strip ("thing": what the words call it, "stands": not at whoever goes away), who is
##     hauled to it; these two only in the new way of fighting.
##     Without it the blow is for one body, and for nobody else;
##   length: metres it goes, for a blow and a sector plus the radius of the body struck;
##   angle: degrees of the whole arc for a blow and a sector; width: metres of a line or a strip, and from the middle of a circle;
##   lock: ticks before the end when the shape stops following its target; of a leap before it takes off;
##   flight: ticks in the air after the windup; short: how far before the middle of the circle it comes down itself; rise: how
##     much higher it gets, in metres;
##   decide: [from, to] metres to the target at which the monster begins; without it, as soon as
##     the blow reaches. stand: [the distance a shooter likes best, the one beyond which it comes
##     closer between two shots];
##   by_hand: how far and in what arc the master's attack key looks for a target;
##   every, first: ticks between two of them and before the first one; push: metres, pull: the same towards itself;
##   apart: no wave sooner than so many ticks after it.
const MONSTERS := {
	"guard": {
		"name": "Страж цепи", "type": "humanoid", "max_hp": 44, "ac": 15, "str_save": 3, "dex_save": 2, "con_save": 1, "int_save": 0, "wis_save": 1, "cha_save": 0, "athletics": 3,
		"perception": 3, "attack": 5, "interval": GUARD_INTERVAL,
		"radius": 0.4, "speed": WALK_SPEED, "sight": GUARD_SIGHT, "memory": 4 * TPS, "grudge": 3.0,
		"moves": {
			"attack": {"name": "Удар стража", "harm": "bludgeoning", "dice": [1, 8, 3], "windup": GUARD_WINDUP, "length": REACH, "angle": 120.0,
				"by_hand": {"length": REACH + 1.0, "angle": 150.0}},
			"leap": {"name": "Прыжок стража", "harm": "bludgeoning", "dice": [1, 8, 3], "windup": 24, "warns": "leap", "length": 11.0, "width": 1.2, "short": 0.9, "rise": 1.2,
				"lock": 9, "flight": 9, "decide": [4.0, 7.0], "every": LEAP_EVERY, "by_hand": {"length": 10.0, "angle": 60.0}},
			"harpoon": {"name": "Рывок цепью", "thing": "цепь", "stands": true, "harm": "bludgeoning", "dice": [1, 6, 3], "windup": 24, "warns": "harpoon", "length": 5.0, "width": 0.8, "lock": 13,
				"decide": [2.4, 4.5], "every": CHAIN_EVERY, "apart": 0, "pull": 3.0, "by_hand": {"length": 5.0, "angle": 60.0}},
		},
	},
	"lookout": {
		"name": "Дозорный", "type": "humanoid", "max_hp": 26, "ac": 13, "str_save": 0, "dex_save": 3, "con_save": 1, "int_save": 0, "wis_save": 2, "cha_save": 0, "athletics": 0,
		"perception": 4, "attack": 5, "interval": 90,
		"radius": 0.4, "speed": 4.0, "sight": 20.0, "memory": 4 * TPS, "grudge": 3.0,
		"moves": {
			"attack": {"name": "Стрела", "harm": "piercing", "dice": [1, 6, 3], "windup": 27, "warns": "aim", "length": 30.0, "width": 1.4, "lock": 12,
				"decide": [5.0, 18.0], "stand": [11.0, 16.0], "by_hand": {"length": 25.0, "angle": 30.0}},
		},
	},
	"keeper": { # core/finale.gd puts health, interval and might over this by the size of the party
		"name": "Смотритель отлива", "type": "construct", "max_hp": 130, "ac": 16, "str_save": 5, "dex_save": 2, "con_save": 4, "int_save": 1, "wis_save": 3, "cha_save": 2,
		"athletics": 5, "perception": 5, "attack": 6, "interval": 90,
		"boss": true, "radius": 0.7, "stature": 3.0, "speed": 3.0, "sight": 30.0, "memory": 4 * TPS, "grudge": 3.0, "mirror": 12.0,
		"resist": ["cold"], "immune": ["poison"], # it has stood in the winter sea for years and does not breathe
		"moves": {
			"attack": {"name": "Якорь", "harm": "bludgeoning", "dice": [2, 6, 3], "windup": 33, "heavy": true, "warns": "sector", "length": 2.6, "angle": 100.0,
				"decide": [0.0, 2.3], "by_hand": {"length": REACH + 1.0, "angle": 150.0}},
			"wave": {"harm": "bludgeoning", "dice": [3, 6, 0], "dc": WAVE_DC, "windup": WAVE_WARNING, "heavy": true, "warns": "wave", "length": WAVE_LENGTH, "width": WAVE_WIDTH,
				"lock": WAVE_LOCK, "every": WAVE_EVERY, "first": 240, "push": WAVE_PUSH},
			"harpoon": {"name": "Гарпун", "harm": "piercing", "dice": [1, 8, 3], "windup": 33, "heavy": true, "warns": "harpoon", "length": 9.0, "width": 1.0, "lock": 13,
				"decide": [3.0, 9.0], "every": 360, "apart": 60, "pull": 3.0, "by_hand": {"length": 9.0, "angle": 60.0}},
		},
	},
}

# --- looks ---------------------------------------------------------------
# Appearance only: a look never changes armour, reach, speed or the size of a body.
# The first of each class is the safe default. File names match tools/figures/build.py.
const LOOKS := {
	"fighter": [["channel", "Страж фарватера"], ["veteran", "Абордажный ветеран"], ["beacon", "Хранитель маяка"]],
	"wizard": [["stars", "Звездочёт"], ["storm", "Повелитель шторма"], ["charts", "Хранитель карт"]],
	"rogue": [["shadow", "Ночной лаз"], ["smuggler", "Контрабандист"], ["scout", "Следопыт отмелей"]],
	"priest": [["lantern", "Несущий свет"], ["tide", "Жрец прилива"], ["pilgrim", "Паломник"]],
	"barbarian": [["whaler", "Китобой"], ["drifter", "Ледовый скиталец"], ["breaker", "Волнолом"]],
	"bard": [["minstrel", "Портовый менестрель"], ["herald", "Глашатай гильдии"], ["skald", "Морской скальд"]],
	"druid": [["kelp", "Хранитель водорослей"], ["antler", "Рогатый отшельник"], ["thorn", "Терновый знахарь"]],
	"monk": [["silence", "Послушник тишины"], ["pier", "Причальный борец"], ["heron", "Белая цапля"]],
	"paladin": [["dawn", "Рыцарь рассвета"], ["harbor", "Щитоносец гавани"], ["vow", "Молчаливый обет"]],
	"ranger": [["trail", "Смотритель троп"], ["heron", "Птицелов дюн"], ["ice", "Охотник льдов"]],
	"sorcerer": [["tideborn", "Дитя прилива"], ["ember", "Искра маяка"], ["mist", "Туманная кровь"]],
	"warlock": [["bell", "Звонарь глубины"], ["eye", "Око бездны"], ["anchor", "Должник якоря"]],
}


static func has_look(kind: String, look: String) -> bool:
	return LOOKS.has(kind) and LOOKS[kind].any(func(entry: Array) -> bool: return entry[0] == look)


static func look_or_default(kind: String, look: String) -> String:
	if not LOOKS.has(kind):
		return ""
	return look if has_look(kind, look) else str(LOOKS[kind][0][0])
