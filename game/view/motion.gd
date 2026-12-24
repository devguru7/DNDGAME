extends RefCounted
## Moves the joints of one figure. Feet stay where they were put while they carry the
## body, knees and elbows bend, and short clips play over the walk. Nothing here is known
## to the server: the pose never changes where a hero stands or what can be hit.
##
## A positive turn about X brings the end of a limb forward, about Z to the right.

const Map := preload("res://core/map.gd")

const HIP := 0.76
const ANKLE := 0.11
const THIGH := 0.33
const SHIN := 0.32
const PACE := 0.36 # how far a planted foot travels from the hip, each way

const REST := {
	"sorcerer": {"LeftArm": Vector3(0.12, 0, -0.22), "LeftForearm": Vector3(1.2, 0, 0), "RightArm": Vector3(0.12, 0, 0.22), "RightForearm": Vector3(1.2, 0, 0), "Torso": Vector3(0.03, 0, 0)},
	"warlock": {"LeftArm": Vector3(0.35, 0, -0.16), "LeftForearm": Vector3(1.15, 0, 0), "RightArm": Vector3(0.15, 0, 0.16), "RightForearm": Vector3(0.75, 0, 0), "RightItem": Vector3(-0.3, 0, 0), "Head": Vector3(-0.05, 0, 0)},
	"fighter": {"LeftArm": Vector3(0.28, 0.0, -0.05), "LeftForearm": Vector3(0.55, 0.0, 0.0), "RightArm": Vector3(0.05, 0, 0.12), "RightForearm": Vector3(0.45, 0, 0), "RightItem": Vector3(-0.25, 0, 0)},
	"wizard": {"LeftArm": Vector3(0.3, 0, -0.08), "LeftForearm": Vector3(1.2, 0, 0), "RightArm": Vector3(0.35, 0, 0.12), "RightForearm": Vector3(0.75, 0, 0)},
	"rogue": {"LeftArm": Vector3(0.1, 0, -0.12), "LeftForearm": Vector3(0.45, 0, 0), "RightArm": Vector3(0.0, 0, 0.12), "RightForearm": Vector3(0.5, 0, 0), "Torso": Vector3(-0.1, 0, 0), "Head": Vector3(0.08, 0, 0)},
	"priest": {"LeftArm": Vector3(0.22, 0, -0.05), "LeftForearm": Vector3(0.5, 0, 0), "RightArm": Vector3(0.1, 0, 0.1), "RightForearm": Vector3(0.5, 0, 0)},
	"barbarian": {"LeftArm": Vector3(0.45, 0, 0.35), "LeftForearm": Vector3(0.95, 0, 0), "RightArm": Vector3(0.3, 0, 0.05), "RightForearm": Vector3(0.75, 0, 0), "RightItem": Vector3(0.35, 0, 0), "Torso": Vector3(-0.1, 0, 0), "Head": Vector3(0.08, 0, 0)},
	"bard": {"LeftArm": Vector3(0.4, 0, -0.1), "LeftForearm": Vector3(1.35, 0, 0), "RightArm": Vector3(0.3, 0, -0.35), "RightForearm": Vector3(1.05, 0.75, 0)},
	"druid": {"LeftArm": Vector3(0.22, 0, -0.05), "LeftForearm": Vector3(0.5, 0, 0), "RightArm": Vector3(0.35, 0, 0.12), "RightForearm": Vector3(0.75, 0, 0)},
	"monk": {"LeftArm": Vector3(0.75, 0, 0.12), "LeftForearm": Vector3(1.25, 0, 0), "RightArm": Vector3(0.3, 0, 0.02), "RightForearm": Vector3(1.75, 0, 0), "Torso": Vector3(-0.08, -0.22, 0), "Head": Vector3(0.05, 0.22, 0)},
	"paladin": {"LeftArm": Vector3(0.3, 0.0, -0.02), "LeftForearm": Vector3(0.6, 0.0, 0.0), "RightArm": Vector3(0.0, 0, 0.14), "RightForearm": Vector3(0.7, 0, 0), "RightItem": Vector3(0.35, 0, 0), "Torso": Vector3(0.03, 0, 0)},
	"ranger": {"LeftArm": Vector3(0.18, 0, -0.1), "LeftForearm": Vector3(0.7, 0, 0), "RightArm": Vector3(0.05, 0, 0.14), "RightForearm": Vector3(0.7, 0, 0), "Torso": Vector3(-0.06, -0.12, 0), "Head": Vector3(0.05, 0.12, 0)},
	"guard": {"LeftArm": Vector3(0.0, 0, -0.18), "LeftForearm": Vector3(0.45, 0, 0), "RightArm": Vector3(0.0, 0, 0.18), "RightForearm": Vector3(0.5, 0, 0), "RightItem": Vector3(0.1, 0, 0), "Torso": Vector3(-0.08, 0, 0), "Head": Vector3(0.06, 0, 0)},
	"lookout": {"LeftArm": Vector3(0.2, 0, -0.1), "LeftForearm": Vector3(0.5, 0, 0), "RightArm": Vector3(0.0, 0, 0.12), "RightForearm": Vector3(0.6, 0, 0), "Torso": Vector3(-0.08, 0, 0)},
	"keeper": {"LeftArm": Vector3(0.05, 0, -0.2), "LeftForearm": Vector3(0.5, 0, 0), "RightArm": Vector3(-0.05, 0, 0.2), "RightForearm": Vector3(0.45, 0, 0), "Torso": Vector3(-0.1, 0, 0), "Head": Vector3(0.08, 0, 0)},
	"zombie": {"LeftArm": Vector3(0.95, 0, -0.08), "LeftForearm": Vector3(0.3, 0, 0), "RightArm": Vector3(0.5, 0, 0.14), "RightForearm": Vector3(0.65, 0, 0), "Torso": Vector3(-0.2, 0.12, 0.07), "Head": Vector3(0.06, 0, 0.3)},
	"skeleton": {"LeftArm": Vector3(0.3, 0, -0.14), "LeftForearm": Vector3(0.55, 0, 0), "RightArm": Vector3(0.1, 0, 0.2), "RightForearm": Vector3(0.75, 0, 0), "Torso": Vector3(-0.12, -0.1, 0), "Head": Vector3(-0.05, 0.1, 0.08)},
	"mechanic": {"LeftArm": Vector3(0.0, 0, -0.1), "LeftForearm": Vector3(0.7, 0.4, 0), "RightArm": Vector3(0.05, 0, 0.1), "RightForearm": Vector3(0.7, -0.2, 0)},
}

## [time, {joint: turn}]; joints not named keep walking. The first pose is reached almost
## at once: the server reports a hit together with the blow.
const CLIPS := {
	"slash": [[0.0, {"RightArm": Vector3(2.5, 0, 0.55), "RightForearm": Vector3(0.9, 0, 0), "RightItem": Vector3(-0.2, 0, 0), "Torso": Vector3(0.05, -0.55, 0)}],
		[0.09, {"RightArm": Vector3(1.35, 0, 0.1), "RightForearm": Vector3(0.25, 0, 0), "RightItem": Vector3(-1.45, 0, 0), "Torso": Vector3(-0.18, 0.25, 0)}],
		[0.17, {"RightArm": Vector3(0.75, 0, -0.75), "RightForearm": Vector3(0.25, 0, 0), "RightItem": Vector3(-1.2, 0, 0), "Torso": Vector3(-0.22, 0.6, 0)}],
		[0.3, {"RightArm": Vector3(0.45, 0, -0.5), "RightForearm": Vector3(0.6, 0, 0), "RightItem": Vector3(-0.8, 0, 0), "Torso": Vector3(-0.08, 0.35, 0)}],
		[0.46, {}]],
	"backslash": [[0.0, {"RightArm": Vector3(1.5, 0, -0.9), "RightForearm": Vector3(1.3, 0, 0), "RightItem": Vector3(-0.6, 0, 0), "Torso": Vector3(-0.05, 0.6, 0)}],
		[0.09, {"RightArm": Vector3(1.35, 0, 0.0), "RightForearm": Vector3(0.2, 0, 0), "RightItem": Vector3(-1.45, 0, 0), "Torso": Vector3(-0.15, 0.0, 0)}],
		[0.17, {"RightArm": Vector3(1.2, 0, 0.9), "RightForearm": Vector3(0.2, 0, 0), "RightItem": Vector3(-1.3, 0, 0), "Torso": Vector3(-0.1, -0.55, 0)}],
		[0.3, {"RightArm": Vector3(0.6, 0, 0.6), "RightForearm": Vector3(0.6, 0, 0), "RightItem": Vector3(-0.7, 0, 0), "Torso": Vector3(-0.05, -0.3, 0)}],
		[0.46, {}]],
	"smash": [[0.0, {"RightArm": Vector3(2.7, 0, 0.15), "RightForearm": Vector3(0.7, 0, 0), "LeftArm": Vector3(2.2, 0, 0.3), "LeftForearm": Vector3(0.9, 0, 0), "Torso": Vector3(0.2, -0.2, 0)}],
		[0.1, {"RightArm": Vector3(1.1, 0, -0.1), "RightForearm": Vector3(0.15, 0, 0), "RightItem": Vector3(-1.5, 0, 0), "LeftArm": Vector3(0.9, 0, 0.35), "LeftForearm": Vector3(0.5, 0, 0), "Torso": Vector3(-0.5, 0.2, 0)}],
		[0.28, {"RightArm": Vector3(0.8, 0, -0.1), "RightForearm": Vector3(0.2, 0, 0), "RightItem": Vector3(-1.3, 0, 0), "LeftArm": Vector3(0.6, 0, 0.3), "LeftForearm": Vector3(0.5, 0, 0), "Torso": Vector3(-0.45, 0.2, 0)}],
		[0.6, {}]],
	"slam": [[0.0, {"RightArm": Vector3(2.4, 0, 0.25), "RightForearm": Vector3(0.5, 0, 0), "LeftArm": Vector3(2.5, 0, -0.25), "LeftForearm": Vector3(0.4, 0, 0), "Torso": Vector3(0.22, 0, 0), "Head": Vector3(0.3, 0, 0)}],
		[0.13, {"RightArm": Vector3(1.0, 0, -0.1), "RightForearm": Vector3(0.1, 0, 0), "LeftArm": Vector3(1.1, 0, 0.1), "LeftForearm": Vector3(0.1, 0, 0), "Torso": Vector3(-0.6, 0, 0), "Head": Vector3(0.35, 0, 0.2)}],
		[0.32, {"RightArm": Vector3(0.7, 0, -0.1), "RightForearm": Vector3(0.2, 0, 0), "LeftArm": Vector3(0.8, 0, 0.1), "LeftForearm": Vector3(0.2, 0, 0), "Torso": Vector3(-0.55, 0, 0.1), "Head": Vector3(0.1, 0, 0.3)}],
		[0.8, {}]],
	"thrust": [[0.0, {"RightArm": Vector3(-0.5, 0, 0.25), "RightForearm": Vector3(1.7, 0, 0), "RightItem": Vector3(-1.1, 0, 0), "Torso": Vector3(-0.1, -0.5, 0)}],
		[0.09, {"RightArm": Vector3(1.25, 0, -0.1), "RightForearm": Vector3(0.2, 0, 0), "RightItem": Vector3(-1.45, 0, 0), "Torso": Vector3(-0.3, 0.55, 0)}],
		[0.2, {"RightArm": Vector3(1.15, 0, -0.1), "RightForearm": Vector3(0.3, 0, 0), "RightItem": Vector3(-1.4, 0, 0), "Torso": Vector3(-0.25, 0.45, 0)}],
		[0.42, {}]],
	"bash": [[0.0, {"LeftArm": Vector3(0.1, 0, -0.1), "LeftForearm": Vector3(1.2, 0, 0), "LeftItem": Vector3(0, -0.6, 0), "Torso": Vector3(0.0, 0.45, 0)}],
		[0.1, {"LeftArm": Vector3(1.0, 0, 0.3), "LeftForearm": Vector3(0.45, 0, 0), "LeftItem": Vector3(0, 0.1, 0), "Torso": Vector3(-0.35, -0.55, 0)}],
		[0.24, {"LeftArm": Vector3(0.95, 0, 0.3), "LeftForearm": Vector3(0.5, 0, 0), "LeftItem": Vector3(0, 0.1, 0), "Torso": Vector3(-0.3, -0.45, 0)}],
		[0.5, {}]],
	"shoot": [[0.0, {"LeftArm": Vector3(1.5, 0, 0.12), "LeftForearm": Vector3(0.07, 0, 0), "RightArm": Vector3(1.3, 0, 0.75), "RightForearm": Vector3(2.1, 0.9, 0), "Torso": Vector3(0.0, -0.35, 0), "Head": Vector3(0.0, 0.35, 0)}],
		[0.07, {"LeftArm": Vector3(1.53, 0, 0.12), "LeftForearm": Vector3(0.05, 0, 0), "RightArm": Vector3(1.0, 0, 1.15), "RightForearm": Vector3(1.8, 0.4, 0), "Torso": Vector3(0.05, -0.45, 0), "Head": Vector3(0.0, 0.45, 0)}],
		[0.35, {"LeftArm": Vector3(1.4, 0, 0.1), "LeftForearm": Vector3(0.1, 0, 0), "RightArm": Vector3(0.6, 0, 0.7), "RightForearm": Vector3(1.2, 0, 0), "Torso": Vector3(0, -0.3, 0), "Head": Vector3(0, 0.3, 0)}],
		[0.6, {}]],
	"staff": [[0.0, {"RightArm": Vector3(0.9, 0, 0.1), "RightForearm": Vector3(1.3, 0, 0), "LeftArm": Vector3(0.6, 0, 0.0), "LeftForearm": Vector3(1.15, 0, 0), "Torso": Vector3(0.12, -0.3, 0)}],
		[0.09, {"RightArm": Vector3(1.45, 0, -0.05), "RightForearm": Vector3(0.15, 0, 0), "LeftArm": Vector3(0.45, 0, -0.1), "LeftForearm": Vector3(1.25, 0, 0), "Torso": Vector3(-0.2, 0.35, 0)}],
		[0.26, {"RightArm": Vector3(1.35, 0, -0.05), "RightForearm": Vector3(0.25, 0, 0), "LeftArm": Vector3(0.4, 0, -0.1), "LeftForearm": Vector3(1.25, 0, 0), "Torso": Vector3(-0.15, 0.25, 0)}],
		[0.5, {}]],
	"cast": [[0.0, {"RightArm": Vector3(2.1, 0, 0.45), "RightForearm": Vector3(0.8, 0, 0), "LeftArm": Vector3(0.8, 0, 0.05), "LeftForearm": Vector3(1.15, 0, 0), "Torso": Vector3(0.18, -0.15, 0), "Head": Vector3(0.12, 0.1, 0)}],
		[0.2, {"RightArm": Vector3(1.55, 0, 0.05), "RightForearm": Vector3(0.2, 0, 0), "LeftArm": Vector3(0.55, 0, 0.0), "LeftForearm": Vector3(1.2, 0, 0), "Torso": Vector3(-0.15, 0.2, 0)}],
		[0.45, {"RightArm": Vector3(1.3, 0, 0.1), "RightForearm": Vector3(0.4, 0, 0), "LeftArm": Vector3(0.45, 0, -0.05), "LeftForearm": Vector3(1.2, 0, 0), "Torso": Vector3(-0.1, 0.1, 0)}],
		[0.7, {}]],
	# The sorcerer throws with the open palm, one hand after the other; the orb is lifted by both.
	"fling": [[0.0, {"RightArm": Vector3(0.55, 0, 0.3), "RightForearm": Vector3(2.0, 0, 0), "LeftArm": Vector3(0.5, 0, -0.1), "LeftForearm": Vector3(1.0, 0, 0), "Torso": Vector3(0.05, -0.5, 0), "Head": Vector3(0, 0.35, 0)}],
		[0.08, {"RightArm": Vector3(1.55, 0, -0.08), "RightForearm": Vector3(0.12, 0, 0), "LeftArm": Vector3(0.0, 0, -0.35), "LeftForearm": Vector3(1.3, 0, 0), "Torso": Vector3(-0.16, 0.42, 0), "Head": Vector3(0.05, -0.3, 0)}],
		[0.24, {"RightArm": Vector3(1.5, 0, -0.05), "RightForearm": Vector3(0.2, 0, 0), "LeftArm": Vector3(0.0, 0, -0.35), "LeftForearm": Vector3(1.3, 0, 0), "Torso": Vector3(-0.12, 0.35, 0), "Head": Vector3(0.05, -0.25, 0)}],
		[0.5, {}]],
	"fling_left": [[0.0, {"LeftArm": Vector3(0.55, 0, -0.3), "LeftForearm": Vector3(2.0, 0, 0), "RightArm": Vector3(0.5, 0, 0.1), "RightForearm": Vector3(1.0, 0, 0), "Torso": Vector3(0.05, 0.5, 0), "Head": Vector3(0, -0.35, 0)}],
		[0.08, {"LeftArm": Vector3(1.55, 0, 0.08), "LeftForearm": Vector3(0.12, 0, 0), "RightArm": Vector3(0.0, 0, 0.35), "RightForearm": Vector3(1.3, 0, 0), "Torso": Vector3(-0.16, -0.42, 0), "Head": Vector3(0.05, 0.3, 0)}],
		[0.24, {"LeftArm": Vector3(1.5, 0, 0.05), "LeftForearm": Vector3(0.2, 0, 0), "RightArm": Vector3(0.0, 0, 0.35), "RightForearm": Vector3(1.3, 0, 0), "Torso": Vector3(-0.12, -0.35, 0), "Head": Vector3(0.05, 0.25, 0)}],
		[0.5, {}]],
	"launch": [[0.0, {"RightArm": Vector3(2.35, 0, -0.1), "RightForearm": Vector3(0.75, 0, 0), "LeftArm": Vector3(2.35, 0, 0.1), "LeftForearm": Vector3(0.75, 0, 0), "Torso": Vector3(0.3, 0, 0), "Head": Vector3(0.2, 0, 0)}],
		[0.13, {"RightArm": Vector3(1.5, 0, -0.12), "RightForearm": Vector3(0.15, 0, 0), "LeftArm": Vector3(1.5, 0, 0.12), "LeftForearm": Vector3(0.15, 0, 0), "Torso": Vector3(-0.3, 0, 0), "Head": Vector3(0.15, 0, 0)}],
		[0.36, {"RightArm": Vector3(1.4, 0, -0.05), "RightForearm": Vector3(0.25, 0, 0), "LeftArm": Vector3(1.4, 0, 0.05), "LeftForearm": Vector3(0.25, 0, 0), "Torso": Vector3(-0.22, 0, 0), "Head": Vector3(0.12, 0, 0)}],
		[0.65, {}]],
	# The warlock points with two fingers: the arm does not swing, the space does.
	"beam": [[0.0, {"RightArm": Vector3(0.95, 0, 0.35), "RightForearm": Vector3(1.7, 0, 0), "Torso": Vector3(0.06, -0.35, 0), "Head": Vector3(0, 0.25, 0)}],
		[0.07, {"RightArm": Vector3(1.55, 0, -0.05), "RightForearm": Vector3(0.05, 0, 0), "Torso": Vector3(-0.06, 0.3, 0), "Head": Vector3(0.02, -0.22, 0)}],
		[0.3, {"RightArm": Vector3(1.72, 0, -0.02), "RightForearm": Vector3(0.15, 0, 0), "Torso": Vector3(0.05, 0.22, 0), "Head": Vector3(0.05, -0.18, 0)}],
		[0.6, {}]],
	"ray": [[0.0, {"RightArm": Vector3(1.5, 0, 0.55), "RightForearm": Vector3(0.9, 0, 0), "Torso": Vector3(0.0, -0.25, 0)}],
		[0.08, {"RightArm": Vector3(1.55, 0, -0.35), "RightForearm": Vector3(0.1, 0, 0), "Torso": Vector3(-0.04, 0.25, 0), "Head": Vector3(0, -0.15, 0)}],
		[0.24, {"RightArm": Vector3(1.6, 0, -0.45), "RightForearm": Vector3(0.2, 0, 0), "Torso": Vector3(-0.02, 0.3, 0), "Head": Vector3(0, -0.2, 0)}],
		[0.5, {}]],
	"curse": [[0.0, {"LeftArm": Vector3(1.0, 0, -0.1), "LeftForearm": Vector3(1.3, 0, 0), "Head": Vector3(-0.1, 0, 0)}],
		[0.16, {"LeftArm": Vector3(1.75, 0, 0.1), "LeftForearm": Vector3(0.35, 0, 0), "Torso": Vector3(-0.08, -0.3, 0), "Head": Vector3(-0.12, 0.25, 0.12)}],
		[0.5, {"LeftArm": Vector3(1.7, 0, 0.12), "LeftForearm": Vector3(0.4, 0, 0), "Torso": Vector3(-0.08, -0.28, 0), "Head": Vector3(-0.12, 0.25, 0.12)}],
		[0.85, {}]],
	"smother": [[0.0, {"LeftArm": Vector3(2.3, 0, -0.5), "LeftForearm": Vector3(0.4, 0, 0), "RightArm": Vector3(2.3, 0, 0.5), "RightForearm": Vector3(0.4, 0, 0), "Torso": Vector3(0.22, 0, 0), "Head": Vector3(0.2, 0, 0)}],
		[0.3, {"LeftArm": Vector3(2.5, 0, -0.65), "LeftForearm": Vector3(0.3, 0, 0), "RightArm": Vector3(2.5, 0, 0.65), "RightForearm": Vector3(0.3, 0, 0), "Torso": Vector3(0.25, 0, 0), "Head": Vector3(0.25, 0, 0)}],
		[0.5, {"LeftArm": Vector3(1.2, 0, -0.2), "LeftForearm": Vector3(0.2, 0, 0), "RightArm": Vector3(1.2, 0, 0.2), "RightForearm": Vector3(0.2, 0, 0), "Torso": Vector3(-0.3, 0, 0), "Head": Vector3(-0.25, 0, 0)}],
		[0.75, {"LeftArm": Vector3(1.1, 0, -0.2), "LeftForearm": Vector3(0.25, 0, 0), "RightArm": Vector3(1.1, 0, 0.2), "RightForearm": Vector3(0.25, 0, 0), "Torso": Vector3(-0.28, 0, 0), "Head": Vector3(-0.2, 0, 0)}],
		[1.1, {}]],
	"tempt": [[0.0, {}], [0.2, {"RightArm": Vector3(1.35, 0, 0.1), "RightForearm": Vector3(0.6, 0, 0), "Torso": Vector3(-0.16, 0.1, 0), "Head": Vector3(-0.1, 0, 0.18)}],
		[0.45, {"RightArm": Vector3(1.25, 0, 0.2), "RightForearm": Vector3(1.25, 0, 0), "Torso": Vector3(-0.16, 0.1, 0), "Head": Vector3(-0.1, 0, 0.2)}],
		[0.7, {"RightArm": Vector3(1.35, 0, 0.1), "RightForearm": Vector3(0.5, 0, 0), "Torso": Vector3(-0.14, 0.08, 0), "Head": Vector3(-0.08, 0, 0.18)}],
		[1.05, {}]],
	"clench": [[0.0, {"RightArm": Vector3(1.5, 0, 0.3), "RightForearm": Vector3(0.3, 0, 0), "LeftArm": Vector3(1.4, 0, -0.3), "LeftForearm": Vector3(0.4, 0, 0), "Torso": Vector3(-0.05, 0, 0)}],
		[0.28, {"RightArm": Vector3(1.15, 0, 0.0), "RightForearm": Vector3(1.55, 0, 0), "LeftArm": Vector3(1.05, 0, 0.0), "LeftForearm": Vector3(1.55, 0, 0), "Torso": Vector3(0.12, 0, 0), "Head": Vector3(-0.15, 0, 0)}],
		[0.65, {"RightArm": Vector3(1.1, 0, 0.0), "RightForearm": Vector3(1.6, 0, 0), "LeftArm": Vector3(1.0, 0, 0.0), "LeftForearm": Vector3(1.6, 0, 0), "Torso": Vector3(0.12, 0, 0), "Head": Vector3(-0.15, 0, 0)}],
		[1.0, {}]],
	"draw_blade": [[0.0, {"RightArm": Vector3(0.3, 0, 0.5), "RightForearm": Vector3(1.8, 0, 0), "RightItem": Vector3(-1.6, 0, 0), "Torso": Vector3(-0.1, -0.4, 0)}],
		[0.35, {"RightArm": Vector3(1.7, 0, 0.45), "RightForearm": Vector3(0.3, 0, 0), "RightItem": Vector3(0.5, 0, 0), "Torso": Vector3(0.08, 0.3, 0), "Head": Vector3(0.1, -0.2, 0)}],
		[0.6, {"RightArm": Vector3(1.6, 0, 0.45), "RightForearm": Vector3(0.4, 0, 0), "RightItem": Vector3(0.4, 0, 0), "Torso": Vector3(0.08, 0.28, 0), "Head": Vector3(0.1, -0.2, 0)}],
		[0.95, {}]],
	# Refusing to fall: down, then up with the whole chest, fists at the sides.
	"defy": [[0.0, {"Torso": Vector3(-0.55, 0, 0), "Head": Vector3(-0.4, 0, 0), "LeftArm": Vector3(0.5, 0, 0.1), "LeftForearm": Vector3(0.6, 0, 0), "RightArm": Vector3(0.5, 0, -0.1), "RightForearm": Vector3(0.6, 0, 0)}],
		[0.28, {"Torso": Vector3(-0.6, 0, 0), "Head": Vector3(-0.45, 0, 0), "LeftArm": Vector3(0.6, 0, 0.1), "LeftForearm": Vector3(0.9, 0, 0), "RightArm": Vector3(0.6, 0, -0.1), "RightForearm": Vector3(0.9, 0, 0)}],
		[0.5, {"Torso": Vector3(0.26, 0, 0), "Head": Vector3(0.42, 0, 0), "LeftArm": Vector3(-0.25, 0, -0.6), "LeftForearm": Vector3(1.0, 0, 0), "RightArm": Vector3(-0.25, 0, 0.6), "RightForearm": Vector3(1.0, 0, 0)}],
		[0.9, {"Torso": Vector3(0.2, 0, 0), "Head": Vector3(0.36, 0, 0), "LeftArm": Vector3(-0.2, 0, -0.55), "LeftForearm": Vector3(1.0, 0, 0), "RightArm": Vector3(-0.2, 0, 0.55), "RightForearm": Vector3(1.0, 0, 0)}],
		[1.25, {}]],
	"exhale": [[0.0, {"Torso": Vector3(0.28, 0, 0), "Head": Vector3(0.4, 0, 0)}],
		[0.12, {"Torso": Vector3(-0.42, 0, 0), "Head": Vector3(0.34, 0, 0)}],
		[0.6, {"Torso": Vector3(-0.38, 0, 0), "Head": Vector3(0.3, 0, 0)}],
		[0.9, {}]],
	"exhale_wide": [[0.0, {"Torso": Vector3(0.28, 0, 0), "Head": Vector3(0.4, 0, 0), "LeftArm": Vector3(0.3, 0, -0.5), "LeftForearm": Vector3(0.9, 0, 0), "RightArm": Vector3(0.3, 0, 0.5), "RightForearm": Vector3(0.9, 0, 0)}],
		[0.12, {"Torso": Vector3(-0.42, 0, 0), "Head": Vector3(0.34, 0, 0), "LeftArm": Vector3(-0.35, 0, -0.75), "LeftForearm": Vector3(0.4, 0, 0), "RightArm": Vector3(-0.35, 0, 0.75), "RightForearm": Vector3(0.4, 0, 0)}],
		[0.6, {"Torso": Vector3(-0.38, 0, 0), "Head": Vector3(0.3, 0, 0), "LeftArm": Vector3(-0.35, 0, -0.75), "LeftForearm": Vector3(0.4, 0, 0), "RightArm": Vector3(-0.35, 0, 0.75), "RightForearm": Vector3(0.4, 0, 0)}],
		[0.9, {}]],
	"unleash": [[0.0, {"Torso": Vector3(-0.5, 0, 0), "Head": Vector3(-0.35, 0, 0), "LeftArm": Vector3(0.6, 0, 0.5), "LeftForearm": Vector3(1.9, 0, 0), "RightArm": Vector3(0.6, 0, -0.5), "RightForearm": Vector3(1.9, 0, 0)}],
		[0.2, {"Torso": Vector3(-0.55, 0, 0), "Head": Vector3(-0.4, 0, 0), "LeftArm": Vector3(0.6, 0, 0.5), "LeftForearm": Vector3(2.0, 0, 0), "RightArm": Vector3(0.6, 0, -0.5), "RightForearm": Vector3(2.0, 0, 0)}],
		[0.34, {"Torso": Vector3(0.3, 0, 0), "Head": Vector3(0.45, 0, 0), "LeftArm": Vector3(0.1, 0, -1.25), "LeftForearm": Vector3(0.25, 0, 0), "RightArm": Vector3(0.1, 0, 1.25), "RightForearm": Vector3(0.25, 0, 0)}],
		[0.85, {"Torso": Vector3(0.26, 0, 0), "Head": Vector3(0.4, 0, 0), "LeftArm": Vector3(0.1, 0, -1.2), "LeftForearm": Vector3(0.3, 0, 0), "RightArm": Vector3(0.1, 0, 1.2), "RightForearm": Vector3(0.3, 0, 0)}],
		[1.2, {}]],
	"dread": [[0.0, {"LeftArm": Vector3(0.9, 0, -0.9), "LeftForearm": Vector3(1.6, 0, 0), "RightArm": Vector3(0.9, 0, 0.9), "RightForearm": Vector3(1.6, 0, 0), "Torso": Vector3(0.2, 0, 0), "Head": Vector3(-0.25, 0, 0)}],
		[0.16, {"LeftArm": Vector3(2.1, 0, -0.75), "LeftForearm": Vector3(0.7, 0, 0), "RightArm": Vector3(2.1, 0, 0.75), "RightForearm": Vector3(0.7, 0, 0), "Torso": Vector3(-0.2, 0, 0), "Head": Vector3(0.1, 0, 0)}],
		[0.7, {"LeftArm": Vector3(1.75, 0, -0.55), "LeftForearm": Vector3(0.9, 0, 0), "RightArm": Vector3(1.75, 0, 0.55), "RightForearm": Vector3(0.9, 0, 0), "Torso": Vector3(-0.3, 0, 0), "Head": Vector3(0.15, 0, 0)}],
		[1.0, {}]],
	"press": [[0.0, {"LeftArm": Vector3(0.75, 0, -0.3), "LeftForearm": Vector3(1.3, 0, 0), "RightArm": Vector3(0.75, 0, 0.3), "RightForearm": Vector3(1.3, 0, 0)}],
		[0.2, {"LeftArm": Vector3(0.75, 0, 0.42), "LeftForearm": Vector3(1.45, 0, 0), "RightArm": Vector3(0.75, 0, -0.42), "RightForearm": Vector3(1.45, 0, 0), "Head": Vector3(-0.25, 0, 0)}],
		[0.5, {"LeftArm": Vector3(0.75, 0, 0.42), "LeftForearm": Vector3(1.45, 0, 0), "RightArm": Vector3(0.75, 0, -0.42), "RightForearm": Vector3(1.45, 0, 0), "Head": Vector3(-0.25, 0, 0)}],
		[0.8, {}]],
	"raise": [[0.0, {"RightArm": Vector3(2.2, 0, 0.35), "RightForearm": Vector3(0.6, 0, 0), "Torso": Vector3(0.12, -0.15, 0), "Head": Vector3(0.18, 0, 0)}],
		[0.35, {"RightArm": Vector3(2.1, 0, 0.3), "RightForearm": Vector3(0.4, 0, 0), "Torso": Vector3(0.05, -0.1, 0), "Head": Vector3(0.1, 0, 0)}],
		[0.6, {}]],
	"guard": [[0.0, {"LeftArm": Vector3(0.62, 0, 0.42), "LeftForearm": Vector3(0.65, 0, 0), "LeftItem": Vector3(0, -0.1, 0), "Torso": Vector3(-0.12, -0.3, 0), "Head": Vector3(0.05, 0.25, 0)}],
		[0.4, {"LeftArm": Vector3(0.62, 0, 0.42), "LeftForearm": Vector3(0.65, 0, 0), "LeftItem": Vector3(0, -0.1, 0), "Torso": Vector3(-0.15, -0.3, 0), "Head": Vector3(0.05, 0.25, 0)}],
		[0.65, {}]],
	"ward": [[0.0, {"LeftArm": Vector3(1.2, 0, 0.1), "LeftForearm": Vector3(0.7, 0, 0), "Torso": Vector3(0.05, -0.2, 0), "Head": Vector3(0.0, 0.2, 0)}],
		[0.4, {"LeftArm": Vector3(1.2, 0, 0.1), "LeftForearm": Vector3(0.7, 0, 0), "Torso": Vector3(0.05, -0.2, 0)}],
		[0.65, {}]],
	"answer": [[0.0, {}], [0.25, {"LeftArm": Vector3(0.55, 0, -0.35), "LeftForearm": Vector3(1.3, -0.3, 0), "Head": Vector3(-0.15, 0.1, 0)}],
		[0.55, {"LeftArm": Vector3(0.7, 0, -0.55), "LeftForearm": Vector3(1.0, -0.5, 0), "Head": Vector3(0.12, -0.08, 0.05)}],
		[0.9, {"LeftArm": Vector3(0.55, 0, -0.35), "LeftForearm": Vector3(1.35, -0.3, 0), "Head": Vector3(-0.12, 0, 0)}],
		[1.3, {}]],
	"nod": [[0.0, {}], [0.2, {"Head": Vector3(-0.32, 0.0, 0), "Torso": Vector3(-0.1, 0.0, 0), "RightForearm": Vector3(1.0, 0, 0), "RightItem": Vector3(0.3, 0, 0)}],
		[0.45, {"Head": Vector3(0.12, 0.1, 0.04), "Torso": Vector3(0.05, 0.1, 0), "RightForearm": Vector3(1.25, 0, 0), "RightItem": Vector3(0.45, 0, 0)}],
		[0.75, {"Head": Vector3(-0.22, 0, 0), "RightForearm": Vector3(1.1, 0, 0), "RightItem": Vector3(0.3, 0, 0)}],
		[1.1, {}]],
	"chop": [[0.0, {"RightArm": Vector3(2.75, 0, 0.0), "RightForearm": Vector3(0.75, 0, 0), "RightItem": Vector3(0.1, 0, 0), "LeftArm": Vector3(2.6, 0, 0.45), "LeftForearm": Vector3(0.7, 0, 0), "Torso": Vector3(0.3, -0.25, 0)}],
		[0.12, {"RightArm": Vector3(1.15, 0, -0.2), "RightForearm": Vector3(0.15, 0, 0), "RightItem": Vector3(-1.4, 0, 0), "LeftArm": Vector3(1.0, 0, 0.5), "LeftForearm": Vector3(0.35, 0, 0), "Torso": Vector3(-0.5, 0.2, 0)}],
		[0.3, {"RightArm": Vector3(0.75, 0, -0.25), "RightForearm": Vector3(0.2, 0, 0), "RightItem": Vector3(-1.25, 0, 0), "LeftArm": Vector3(0.65, 0, 0.5), "LeftForearm": Vector3(0.4, 0, 0), "Torso": Vector3(-0.52, 0.22, 0)}],
		[0.72, {}]],
	"mow": [[0.0, {"RightArm": Vector3(1.35, 0, 1.1), "RightForearm": Vector3(0.6, 0, 0), "RightItem": Vector3(-0.8, 0, 0), "LeftArm": Vector3(1.3, 0, 0.9), "LeftForearm": Vector3(0.8, 0, 0), "Torso": Vector3(0.0, -0.95, 0), "Head": Vector3(0, 0.7, 0)}],
		[0.13, {"RightArm": Vector3(1.35, 0, 0.0), "RightForearm": Vector3(0.15, 0, 0), "RightItem": Vector3(-1.45, 0, 0), "LeftArm": Vector3(1.2, 0, 0.4), "LeftForearm": Vector3(0.4, 0, 0), "Torso": Vector3(-0.2, 0.15, 0)}],
		[0.24, {"RightArm": Vector3(1.2, 0, -0.8), "RightForearm": Vector3(0.25, 0, 0), "RightItem": Vector3(-1.3, 0, 0), "LeftArm": Vector3(1.0, 0, -0.2), "LeftForearm": Vector3(0.6, 0, 0), "Torso": Vector3(-0.2, 0.95, 0), "Head": Vector3(0, -0.6, 0)}],
		[0.72, {}]],
	"heave": [[0.0, {"RightArm": Vector3(0.5, 0, 0.0), "RightForearm": Vector3(1.6, 0, 0), "RightItem": Vector3(-0.6, 0, 1.2), "LeftArm": Vector3(0.5, 0, 0.1), "LeftForearm": Vector3(1.6, 0, 0), "Torso": Vector3(0.15, 0, 0)}],
		[0.1, {"RightArm": Vector3(1.4, 0, -0.1), "RightForearm": Vector3(0.15, 0, 0), "RightItem": Vector3(-0.1, 0, 1.4), "LeftArm": Vector3(1.4, 0, 0.1), "LeftForearm": Vector3(0.15, 0, 0), "Torso": Vector3(-0.45, 0, 0)}],
		[0.28, {"RightArm": Vector3(1.3, 0, -0.1), "RightForearm": Vector3(0.2, 0, 0), "RightItem": Vector3(-0.1, 0, 1.3), "LeftArm": Vector3(1.3, 0, 0.1), "LeftForearm": Vector3(0.2, 0, 0), "Torso": Vector3(-0.4, 0, 0)}],
		[0.55, {}]],
	"hurl": [[0.0, {"LeftArm": Vector3(2.6, 0, -0.35), "LeftForearm": Vector3(1.1, 0, 0), "RightArm": Vector3(0.35, 0, 0.3), "RightForearm": Vector3(0.4, 0, 0), "Torso": Vector3(0.15, 0.6, 0), "Head": Vector3(0, -0.4, 0)}],
		[0.1, {"LeftArm": Vector3(1.4, 0, 0.1), "LeftForearm": Vector3(0.1, 0, 0), "RightArm": Vector3(0.1, 0, 0.4), "RightForearm": Vector3(0.4, 0, 0), "Torso": Vector3(-0.3, -0.45, 0)}],
		[0.25, {"LeftArm": Vector3(0.8, 0, 0.3), "LeftForearm": Vector3(0.2, 0, 0), "RightArm": Vector3(0.1, 0, 0.4), "RightForearm": Vector3(0.4, 0, 0), "Torso": Vector3(-0.35, -0.5, 0)}],
		[0.55, {}]],
	"roar": [[0.0, {}], [0.16, {"RightArm": Vector3(1.5, 0, 0.75), "RightForearm": Vector3(0.9, 0, 0), "RightItem": Vector3(-0.9, 0, 0), "LeftArm": Vector3(0.5, 0, -1.0), "LeftForearm": Vector3(1.5, 0, 0), "Torso": Vector3(0.3, 0, 0), "Head": Vector3(0.45, 0, 0)}],
		[0.6, {"RightArm": Vector3(1.55, 0, 0.8), "RightForearm": Vector3(0.95, 0, 0), "RightItem": Vector3(-0.95, 0, 0), "LeftArm": Vector3(0.4, 0, -1.05), "LeftForearm": Vector3(1.6, 0, 0), "Torso": Vector3(0.24, 0.05, 0), "Head": Vector3(0.4, 0, 0)}],
		[0.95, {}]],
	# The right hand on the strings: three beats, one long sweep, and a pointed finger.
	"strum": [[0.0, {"RightForearm": Vector3(1.35, 0.75, 0), "Head": Vector3(0.06, 0.1, 0.05)}],
		[0.11, {"RightForearm": Vector3(0.85, 0.75, 0), "Torso": Vector3(-0.05, 0.08, 0)}],
		[0.24, {"RightForearm": Vector3(1.35, 0.75, 0), "Head": Vector3(-0.05, -0.1, -0.05)}],
		[0.33, {"RightForearm": Vector3(0.85, 0.75, 0), "Torso": Vector3(-0.05, -0.06, 0)}],
		[0.5, {"RightForearm": Vector3(1.4, 0.75, 0), "RightArm": Vector3(0.45, 0, -0.35)}],
		[0.62, {"RightForearm": Vector3(0.8, 0.75, 0), "Head": Vector3(0.1, 0, 0)}],
		[0.95, {}]],
	"sweep": [[0.0, {"RightArm": Vector3(1.9, 0, 0.35), "RightForearm": Vector3(0.7, 0, 0), "Torso": Vector3(0.16, -0.25, 0), "Head": Vector3(0.15, 0, 0), "LeftItem": Vector3(0, 0, 0.18)}],
		[0.16, {"RightArm": Vector3(0.4, 0, -0.45), "RightForearm": Vector3(0.7, 0.75, 0), "Torso": Vector3(-0.2, 0.2, 0), "Head": Vector3(-0.1, 0, 0), "LeftItem": Vector3(0, 0, -0.05)}],
		[0.34, {"RightArm": Vector3(0.9, 0, 0.75), "RightForearm": Vector3(0.45, 0, 0), "Torso": Vector3(-0.05, -0.1, 0), "LeftItem": Vector3(0, 0, 0.1)}],
		[0.6, {"RightArm": Vector3(0.95, 0, 0.85), "RightForearm": Vector3(0.4, 0, 0), "LeftItem": Vector3(0, 0, 0.1)}],
		[0.95, {}]],
	"jeer": [[0.0, {"RightArm": Vector3(0.9, 0, 0.1), "RightForearm": Vector3(1.5, 0, 0), "Torso": Vector3(0.12, 0.2, 0), "Head": Vector3(0.22, 0, -0.12)}],
		[0.1, {"RightArm": Vector3(1.5, 0, 0.0), "RightForearm": Vector3(0.1, 0, 0), "Torso": Vector3(-0.2, 0.35, 0), "Head": Vector3(-0.12, -0.2, 0.08)}],
		[0.22, {"RightArm": Vector3(1.6, 0, 0.12), "RightForearm": Vector3(0.35, 0, 0), "Torso": Vector3(-0.12, 0.3, 0), "Head": Vector3(0.12, -0.2, -0.1)}],
		[0.34, {"RightArm": Vector3(1.5, 0, 0.0), "RightForearm": Vector3(0.1, 0, 0), "Torso": Vector3(-0.18, 0.3, 0), "Head": Vector3(-0.08, -0.2, 0.08)}],
		[0.62, {}]],
	# The druid: the staff goes into the ground, calls the sky, and an open hand sows.
	"plant": [[0.0, {"RightArm": Vector3(1.9, 0, 0.1), "RightForearm": Vector3(1.1, 0, 0), "LeftArm": Vector3(0.9, 0, -0.35), "Torso": Vector3(0.16, 0, 0), "Head": Vector3(0.1, 0, 0)}],
		[0.13, {"RightArm": Vector3(0.75, 0, 0.0), "RightForearm": Vector3(0.7, 0, 0), "LeftArm": Vector3(0.5, 0, -0.5), "Torso": Vector3(-0.38, 0.1, 0), "Head": Vector3(-0.15, 0, 0)}],
		[0.5, {"RightArm": Vector3(0.78, 0, 0.0), "RightForearm": Vector3(0.75, 0, 0), "LeftArm": Vector3(0.6, 0, -0.55), "Torso": Vector3(-0.33, 0.1, 0), "Head": Vector3(0.05, 0, 0)}],
		[0.85, {}]],
	"summon": [[0.0, {"RightArm": Vector3(2.6, 0, 0.3), "RightForearm": Vector3(0.45, 0, 0), "LeftArm": Vector3(1.0, 0, -0.6), "LeftForearm": Vector3(0.6, 0, 0), "Torso": Vector3(0.24, -0.1, 0), "Head": Vector3(0.4, 0, 0)}],
		[0.28, {"RightArm": Vector3(2.75, 0, 0.25), "RightForearm": Vector3(0.25, 0, 0), "LeftArm": Vector3(1.1, 0, -0.7), "LeftForearm": Vector3(0.5, 0, 0), "Torso": Vector3(0.26, -0.1, 0), "Head": Vector3(0.42, 0, 0)}],
		[0.4, {"RightArm": Vector3(1.5, 0, 0.0), "RightForearm": Vector3(0.3, 0, 0), "LeftArm": Vector3(0.4, 0, -0.3), "Torso": Vector3(-0.25, 0.25, 0), "Head": Vector3(-0.1, -0.1, 0)}],
		[0.8, {}]],
	"sow": [[0.0, {"LeftArm": Vector3(0.6, 0, 0.5), "LeftForearm": Vector3(1.4, 0, 0), "Torso": Vector3(-0.05, -0.45, 0)}],
		[0.18, {"LeftArm": Vector3(1.25, 0, 0.0), "LeftForearm": Vector3(0.3, 0, 0), "Torso": Vector3(-0.2, 0.05, 0)}],
		[0.36, {"LeftArm": Vector3(1.2, 0, -0.75), "LeftForearm": Vector3(0.2, 0, 0), "Torso": Vector3(-0.15, 0.45, 0), "Head": Vector3(0, -0.25, 0)}],
		[0.75, {}]],
	# The paladin: a blow that falls like a sentence, a hand laid on a friend, a sword that
	# points at the ground a foe should kneel on, and a salute under which the steel lights up.
	"judge": [[0.0, {"RightArm": Vector3(2.85, 0, 0.05), "RightForearm": Vector3(0.75, 0, 0), "RightItem": Vector3(0.2, 0, 0), "LeftArm": Vector3(0.2, 0, -0.45), "Torso": Vector3(0.24, -0.2, 0), "Head": Vector3(0.1, 0, 0)}],
		[0.13, {"RightArm": Vector3(1.2, 0, -0.12), "RightForearm": Vector3(0.12, 0, 0), "RightItem": Vector3(-1.45, 0, 0), "LeftArm": Vector3(0.3, 0, -0.55), "Torso": Vector3(-0.42, 0.18, 0), "Head": Vector3(0.12, 0, 0)}],
		[0.34, {"RightArm": Vector3(0.95, 0, -0.15), "RightForearm": Vector3(0.18, 0, 0), "RightItem": Vector3(-1.35, 0, 0), "LeftArm": Vector3(0.3, 0, -0.5), "Torso": Vector3(-0.4, 0.2, 0), "Head": Vector3(0.12, 0, 0)}],
		[0.66, {}]],
	"lay": [[0.0, {"RightArm": Vector3(0.5, 0, 0.35), "RightForearm": Vector3(0.9, 0, 0), "RightItem": Vector3(-2.2, 0, 0), "Torso": Vector3(-0.1, -0.1, 0)}],
		[0.2, {"RightArm": Vector3(1.3, 0, -0.05), "RightForearm": Vector3(0.3, 0, 0), "RightItem": Vector3(-2.75, 0, 0), "LeftArm": Vector3(0.1, 0, -0.4), "Torso": Vector3(-0.38, 0.25, 0), "Head": Vector3(-0.15, 0, 0)}],
		[0.62, {"RightArm": Vector3(1.25, 0, -0.05), "RightForearm": Vector3(0.35, 0, 0), "RightItem": Vector3(-2.75, 0, 0), "LeftArm": Vector3(0.1, 0, -0.4), "Torso": Vector3(-0.4, 0.25, 0), "Head": Vector3(-0.2, 0, 0)}],
		[0.95, {}]],
	"bid": [[0.0, {"RightArm": Vector3(2.1, 0, 0.25), "RightForearm": Vector3(0.4, 0, 0), "RightItem": Vector3(-0.3, 0, 0), "Torso": Vector3(0.14, -0.2, 0), "Head": Vector3(0.12, 0, 0)}],
		[0.16, {"RightArm": Vector3(1.5, 0, 0.0), "RightForearm": Vector3(0.08, 0, 0), "RightItem": Vector3(-1.5, 0, 0), "Torso": Vector3(-0.08, 0.2, 0)}],
		[0.36, {"RightArm": Vector3(0.75, 0, 0.0), "RightForearm": Vector3(0.12, 0, 0), "RightItem": Vector3(-1.4, 0, 0), "Torso": Vector3(-0.2, 0.2, 0), "Head": Vector3(-0.12, 0, 0)}],
		[0.8, {}]],
	"salute": [[0.0, {"RightArm": Vector3(0.75, 0, -0.45), "RightForearm": Vector3(1.75, 0, 0), "RightItem": Vector3(-0.95, 0, 0), "Head": Vector3(-0.15, 0, 0)}],
		[0.3, {"RightArm": Vector3(0.8, 0, -0.45), "RightForearm": Vector3(1.8, 0, 0), "RightItem": Vector3(-0.95, 0, 0), "Head": Vector3(-0.2, 0, 0)}],
		[0.5, {"RightArm": Vector3(2.5, 0, 0.2), "RightForearm": Vector3(0.35, 0, 0), "RightItem": Vector3(-1.25, 0, 0), "Torso": Vector3(0.14, -0.1, 0), "Head": Vector3(0.25, 0, 0)}],
		[0.8, {"RightArm": Vector3(2.5, 0, 0.2), "RightForearm": Vector3(0.35, 0, 0), "RightItem": Vector3(-1.25, 0, 0), "Torso": Vector3(0.12, -0.1, 0), "Head": Vector3(0.25, 0, 0)}],
		[1.1, {}]],
	# The monk: a straight fist, the heel of the other palm, a foot; both hands turning a
	# blow aside; a low step; hands together before the breath comes back.
	"punch": [[0.0, {"RightArm": Vector3(0.15, 0, 0.3), "RightForearm": Vector3(2.0, 0, 0), "LeftArm": Vector3(1.2, 0, 0.1), "LeftForearm": Vector3(0.7, 0, 0), "Torso": Vector3(-0.05, -0.6, 0), "Head": Vector3(0, 0.5, 0)}],
		[0.08, {"RightArm": Vector3(1.62, 0, -0.18), "RightForearm": Vector3(0.05, 0, 0), "LeftArm": Vector3(0.35, 0, 0.15), "LeftForearm": Vector3(1.9, 0, 0), "Torso": Vector3(-0.22, 0.6, 0), "Head": Vector3(0.12, -0.45, 0)}],
		[0.17, {"RightArm": Vector3(1.55, 0, -0.18), "RightForearm": Vector3(0.12, 0, 0), "LeftArm": Vector3(0.35, 0, 0.15), "LeftForearm": Vector3(1.9, 0, 0), "Torso": Vector3(-0.2, 0.52, 0), "Head": Vector3(0.12, -0.4, 0)}],
		[0.38, {}]],
	"palm": [[0.0, {"LeftArm": Vector3(0.35, 0, -0.35), "LeftForearm": Vector3(2.1, 0, 0), "RightArm": Vector3(0.7, 0, 0.1), "RightForearm": Vector3(1.4, 0, 0), "Torso": Vector3(0.0, 0.5, 0), "Head": Vector3(0, -0.35, 0)}],
		[0.08, {"LeftArm": Vector3(1.75, 0, 0.18), "LeftForearm": Vector3(0.05, 0, 0), "RightArm": Vector3(0.05, 0, 0.2), "RightForearm": Vector3(2.0, 0, 0), "Torso": Vector3(-0.26, -0.7, 0), "Head": Vector3(0.12, 0.55, 0)}],
		[0.19, {"LeftArm": Vector3(1.65, 0, 0.18), "LeftForearm": Vector3(0.12, 0, 0), "RightArm": Vector3(0.05, 0, 0.2), "RightForearm": Vector3(2.0, 0, 0), "Torso": Vector3(-0.24, -0.6, 0), "Head": Vector3(0.12, 0.5, 0)}],
		[0.42, {}]],
	"kick": [[0.0, {"RightLeg": Vector3(1.35, 0, 0.1), "RightShin": Vector3(-1.9, 0, 0), "RightFoot": Vector3(-0.3, 0, 0), "LeftArm": Vector3(0.9, 0, 0.1), "LeftForearm": Vector3(1.4, 0, 0), "RightArm": Vector3(-0.2, 0, 0.5), "RightForearm": Vector3(0.9, 0, 0), "Torso": Vector3(0.18, -0.2, 0)}],
		[0.09, {"RightLeg": Vector3(1.75, 0, 0.0), "RightShin": Vector3(-0.05, 0, 0), "RightFoot": Vector3(0.35, 0, 0), "LeftArm": Vector3(0.6, 0, -0.4), "LeftForearm": Vector3(1.0, 0, 0), "RightArm": Vector3(-0.5, 0, 0.6), "RightForearm": Vector3(0.6, 0, 0), "Torso": Vector3(0.48, 0.25, 0), "Head": Vector3(-0.35, -0.2, 0)}],
		[0.2, {"RightLeg": Vector3(1.68, 0, 0.0), "RightShin": Vector3(-0.12, 0, 0), "RightFoot": Vector3(0.35, 0, 0), "LeftArm": Vector3(0.6, 0, -0.4), "LeftForearm": Vector3(1.0, 0, 0), "RightArm": Vector3(-0.5, 0, 0.6), "RightForearm": Vector3(0.6, 0, 0), "Torso": Vector3(0.44, 0.22, 0), "Head": Vector3(-0.32, -0.18, 0)}],
		[0.33, {"RightLeg": Vector3(1.1, 0, 0.0), "RightShin": Vector3(-1.5, 0, 0), "Torso": Vector3(0.1, 0, 0)}],
		[0.5, {}]],
	"parry": [[0.0, {"LeftArm": Vector3(1.45, 0, 0.55), "LeftForearm": Vector3(1.0, 0, 0), "RightArm": Vector3(1.0, 0, -0.35), "RightForearm": Vector3(1.3, 0, 0), "Torso": Vector3(0.0, 0.55, 0), "Head": Vector3(0, -0.45, 0)}],
		[0.12, {"LeftArm": Vector3(1.35, 0, -0.65), "LeftForearm": Vector3(0.6, 0, 0), "RightArm": Vector3(1.25, 0, -0.1), "RightForearm": Vector3(0.9, 0, 0), "Torso": Vector3(-0.08, -0.5, 0), "Head": Vector3(0, 0.4, 0)}],
		[0.3, {"LeftArm": Vector3(1.2, 0, -0.7), "LeftForearm": Vector3(0.7, 0, 0), "RightArm": Vector3(1.3, 0, 0.0), "RightForearm": Vector3(0.5, 0, 0), "Torso": Vector3(-0.1, -0.4, 0), "Head": Vector3(0, 0.35, 0)}],
		[0.55, {}]],
	"glide": [[0.0, {"LeftArm": Vector3(-0.7, 0, -0.35), "LeftForearm": Vector3(0.25, 0, 0), "RightArm": Vector3(-0.7, 0, 0.35), "RightForearm": Vector3(0.25, 0, 0), "Torso": Vector3(-0.5, 0, 0), "Head": Vector3(0.4, 0, 0)}],
		[0.45, {"LeftArm": Vector3(-0.8, 0, -0.3), "LeftForearm": Vector3(0.2, 0, 0), "RightArm": Vector3(-0.8, 0, 0.3), "RightForearm": Vector3(0.2, 0, 0), "Torso": Vector3(-0.42, 0, 0), "Head": Vector3(0.35, 0, 0)}],
		[0.75, {}]],
	"breathe": [[0.0, {}], [0.16, {"LeftArm": Vector3(0.85, 0, 0.55), "LeftForearm": Vector3(1.55, 0, 0), "RightArm": Vector3(0.85, 0, -0.55), "RightForearm": Vector3(1.55, 0, 0), "Torso": Vector3(-0.22, 0, 0), "Head": Vector3(-0.35, 0, 0)}],
		[0.55, {"LeftArm": Vector3(0.9, 0, 0.55), "LeftForearm": Vector3(1.6, 0, 0), "RightArm": Vector3(0.9, 0, -0.55), "RightForearm": Vector3(1.6, 0, 0), "Torso": Vector3(-0.2, 0, 0), "Head": Vector3(-0.3, 0, 0)}],
		[0.8, {"LeftArm": Vector3(2.2, 0, -0.5), "LeftForearm": Vector3(0.3, 0, 0), "RightArm": Vector3(2.2, 0, 0.5), "RightForearm": Vector3(0.3, 0, 0), "Torso": Vector3(0.18, 0, 0), "Head": Vector3(0.25, 0, 0)}],
		[1.2, {}]],
	# The ranger: a full draw to the ear, the straight blade in and the curved one across,
	# two fingers at the lips, an arm that points the prey out, a hand on the ground.
	"loose": [[0.0, {"LeftArm": Vector3(1.55, 0, 0.16), "LeftForearm": Vector3(0.02, 0, 0), "RightArm": Vector3(1.55, 0, 0.95), "RightForearm": Vector3(2.35, 0.95, 0), "Torso": Vector3(0.08, -0.62, 0), "Head": Vector3(-0.02, 0.6, 0.06)}],
		[0.06, {"LeftArm": Vector3(1.62, 0, 0.14), "LeftForearm": Vector3(0.0, 0, 0), "RightArm": Vector3(0.95, 0, 1.5), "RightForearm": Vector3(1.5, 0.2, 0), "Torso": Vector3(0.1, -0.78, 0), "Head": Vector3(-0.02, 0.72, 0.04)}],
		[0.24, {"LeftArm": Vector3(1.5, 0, 0.12), "LeftForearm": Vector3(0.05, 0, 0), "RightArm": Vector3(0.7, 0, 1.2), "RightForearm": Vector3(1.0, 0, 0), "Torso": Vector3(0.05, -0.6, 0), "Head": Vector3(0, 0.55, 0)}],
		[0.38, {"LeftArm": Vector3(1.1, 0, 0.05), "LeftForearm": Vector3(0.3, 0, 0), "RightArm": Vector3(2.3, 0, 0.5), "RightForearm": Vector3(2.0, 0, 0), "Torso": Vector3(-0.05, -0.2, 0), "Head": Vector3(-0.05, 0.2, 0)}],
		[0.62, {}]],
	"stab": [[0.0, {"LeftArm": Vector3(-0.45, 0, -0.3), "LeftForearm": Vector3(1.75, 0, 0), "OffItem": Vector3(-1.15, 0, 0), "RightArm": Vector3(0.9, 0, 0.2), "RightForearm": Vector3(1.1, 0, 0), "Torso": Vector3(-0.08, 0.55, 0), "Head": Vector3(0, -0.4, 0)}],
		[0.08, {"LeftArm": Vector3(1.35, 0, 0.12), "LeftForearm": Vector3(0.12, 0, 0), "OffItem": Vector3(-1.45, 0, 0), "RightArm": Vector3(0.1, 0, 0.55), "RightForearm": Vector3(1.4, 0, 0), "Torso": Vector3(-0.34, -0.6, 0), "Head": Vector3(0.18, 0.45, 0)}],
		[0.18, {"LeftArm": Vector3(1.25, 0, 0.12), "LeftForearm": Vector3(0.2, 0, 0), "OffItem": Vector3(-1.4, 0, 0), "RightArm": Vector3(0.1, 0, 0.55), "RightForearm": Vector3(1.4, 0, 0), "Torso": Vector3(-0.3, -0.5, 0), "Head": Vector3(0.15, 0.4, 0)}],
		[0.4, {}]],
	"reap": [[0.0, {"RightArm": Vector3(2.1, 0, 0.95), "RightForearm": Vector3(1.0, 0, 0), "RightItem": Vector3(-0.3, 0, 0.3), "LeftArm": Vector3(0.7, 0, 0.2), "LeftForearm": Vector3(1.3, 0, 0), "Torso": Vector3(0.05, -0.75, 0), "Head": Vector3(0, 0.55, 0)}],
		[0.08, {"RightArm": Vector3(1.45, 0, 0.15), "RightForearm": Vector3(0.18, 0, 0), "RightItem": Vector3(-1.4, 0, 0.5), "LeftArm": Vector3(0.2, 0, -0.35), "LeftForearm": Vector3(1.5, 0, 0), "Torso": Vector3(-0.2, 0.15, 0), "Head": Vector3(0.1, -0.1, 0)}],
		[0.16, {"RightArm": Vector3(0.8, 0, -0.85), "RightForearm": Vector3(0.3, 0, 0), "RightItem": Vector3(-1.1, 0, 0.8), "LeftArm": Vector3(-0.1, 0, -0.6), "LeftForearm": Vector3(1.4, 0, 0), "Torso": Vector3(-0.25, 0.8, 0), "Head": Vector3(0.1, -0.55, 0)}],
		[0.4, {}]],
	"whistle": [[0.0, {}], [0.1, {"RightArm": Vector3(0.95, 0, -0.5), "RightForearm": Vector3(2.3, 0, 0), "RightItem": Vector3(-2.2, 0, 0), "Torso": Vector3(-0.05, 0.1, 0), "Head": Vector3(0.1, -0.08, 0)}],
		[0.42, {"RightArm": Vector3(0.98, 0, -0.5), "RightForearm": Vector3(2.35, 0, 0), "RightItem": Vector3(-2.2, 0, 0), "Torso": Vector3(0.05, 0.1, 0), "Head": Vector3(0.22, -0.08, 0)}],
		[0.7, {}]],
	"point": [[0.0, {"RightArm": Vector3(0.9, 0, 0.2), "RightForearm": Vector3(1.5, 0, 0), "Torso": Vector3(0, -0.25, 0)}],
		[0.12, {"RightArm": Vector3(1.6, 0, 0.0), "RightForearm": Vector3(0.03, 0, 0), "RightItem": Vector3(-1.5, 0, 0), "Torso": Vector3(-0.08, 0.35, 0), "Head": Vector3(0.05, -0.3, 0)}],
		[0.42, {"RightArm": Vector3(1.58, 0, 0.0), "RightForearm": Vector3(0.06, 0, 0), "RightItem": Vector3(-1.5, 0, 0), "Torso": Vector3(-0.08, 0.32, 0), "Head": Vector3(0.05, -0.28, 0)}],
		[0.75, {}]],
	"track": [[0.0, {}], [0.22, {"Torso": Vector3(-0.85, 0.25, 0), "Head": Vector3(0.1, -0.1, 0), "RightArm": Vector3(1.15, 0, -0.05), "RightForearm": Vector3(0.1, 0, 0), "RightItem": Vector3(-2.4, 0, 0), "LeftArm": Vector3(0.6, 0, -0.45), "LeftForearm": Vector3(1.0, 0, 0)}],
		[0.75, {"Torso": Vector3(-0.88, 0.1, 0), "Head": Vector3(0.15, 0.1, 0), "RightArm": Vector3(1.1, 0, 0.2), "RightForearm": Vector3(0.15, 0, 0), "RightItem": Vector3(-2.4, 0, 0), "LeftArm": Vector3(0.6, 0, -0.45), "LeftForearm": Vector3(1.0, 0, 0)}],
		[1.1, {"Torso": Vector3(-0.55, 0, 0), "Head": Vector3(0.6, 0, 0), "RightArm": Vector3(0.9, 0, 0.1), "RightForearm": Vector3(0.6, 0, 0), "LeftArm": Vector3(0.5, 0, -0.35), "LeftForearm": Vector3(1.0, 0, 0)}],
		[1.45, {}]],
	"flinch": [[0.0, {"Torso": Vector3(0.38, 0.2, 0), "Head": Vector3(-0.3, 0, 0.1)}], [0.12, {"Torso": Vector3(0.25, 0.15, 0), "Head": Vector3(-0.2, 0, 0.05)}], [0.34, {}]],
}

## Held as long as the state lasts.
const HOLD := {
	"windup": {"RightArm": Vector3(2.55, 0, 0.35), "RightForearm": Vector3(0.75, 0, 0), "RightItem": Vector3(0.1, 0, 0), "LeftArm": Vector3(0.6, 0, -0.1), "LeftForearm": Vector3(0.8, 0, 0), "Torso": Vector3(0.18, -0.4, 0), "Head": Vector3(-0.1, 0.35, 0)},
	"draw": {"LeftArm": Vector3(1.5, 0, 0.12), "LeftForearm": Vector3(0.07, 0, 0), "RightArm": Vector3(1.3, 0, 0.75), "RightForearm": Vector3(2.1, 0.9, 0), "Torso": Vector3(0.0, -0.35, 0), "Head": Vector3(0.0, 0.35, 0)},
	"work": {"LeftArm": Vector3(0.95, 0, 0.15), "LeftForearm": Vector3(0.75, 0, 0), "RightArm": Vector3(0.95, 0, -0.1), "RightForearm": Vector3(0.8, 0, 0), "RightItem": Vector3(-1.3, 0, 0), "Torso": Vector3(-0.35, 0, 0), "Head": Vector3(-0.15, 0, 0)},
	"down": {"LeftArm": Vector3(0.35, 0, -0.8), "LeftForearm": Vector3(0.5, 0, 0), "RightArm": Vector3(0.15, 0, 0.7), "RightForearm": Vector3(0.3, 0, 0), "RightItem": Vector3(-1.5, 0, 0), "Head": Vector3(0, 0.35, 0)},
	"two": {"RightArm": Vector3(0.55, 0, -0.3), "RightForearm": Vector3(1.0, 0, 0), "RightItem": Vector3(-0.55, 0, 0), "LeftArm": Vector3(0.6, 0, 0.5), "LeftForearm": Vector3(0.95, 0, 0), "Torso": Vector3(-0.05, 0.12, 0)},
	"haft": {"RightArm": Vector3(0.5, 0, -0.2), "RightForearm": Vector3(0.95, 0, 0), "RightItem": Vector3(0.15, 0, 0.55), "LeftArm": Vector3(0.35, 0, 0.45), "LeftForearm": Vector3(1.15, 0, 0), "Torso": Vector3(-0.1, 0.1, 0)},
	"grip": {"LeftArm": Vector3(1.35, 0, 0.1), "LeftForearm": Vector3(0.25, 0, 0), "RightArm": Vector3(0.1, 0, 0.35), "RightForearm": Vector3(0.9, 0, 0), "Torso": Vector3(-0.12, -0.3, 0)},
	"calm": {"LeftArm": Vector3(1.3, 0, 0.05), "LeftForearm": Vector3(0.75, 0, 0), "RightArm": Vector3(0.1, 0, 0.05), "RightForearm": Vector3(1.85, 0, 0), "Torso": Vector3(0.02, -0.5, 0), "Head": Vector3(0.0, 0.48, 0)},
	"sneak": {"Torso": Vector3(-0.38, 0, 0), "Head": Vector3(0.3, 0, 0)},
}

var joints: Dictionary = {}
var kind := ""
var long_legs := 1.0 # against the outfit, see physique.gd
var neck := 0.0
var jointed := false # the carved models bend; the plain figure swings its limbs
var on_map := true # follow the floor of the lighthouse
var first_person := false
var dazed := false # stunned: head hanging, swaying
var riding := false # in a saddle: the legs hold the sides, the back follows the gait
var angry := false # a rage: heavier breath, head down, shoulders up
var focus := false # preparing a spell: the wizard's book is raised, the sorcerer's hands close in

var _turns: Dictionary = {} # joint -> current angles
var _clip := ""
var _other_hand := false
var _clip_at := 0.0
var _flinch_at := 1.0
var _phase := 0.0
var _ride := 0.0 # the beat of the horse, in strides
var _going := 0.0 # 0 standing … 1 moving
var _speed := 0.0
var _heading := 0.0 # where the feet go, relative to the chest
var _last := Vector3.INF
var _last_yaw := 0.0
var _clock := randf() * 10.0
var _sink := 0.0
var _flap := 0.0
var _raise := 0.0 # the book: 0 at the belt … 1 before the eyes
var _shut := 0.0 # 0 open … 1 closed and carried along the leg
var _rune := 0.0
var _rune_left := 0.0


func setup(figure_kind: String, parts: Dictionary, carved: bool) -> void:
	kind = figure_kind
	joints = parts
	jointed = carved
	for name: String in joints:
		_turns[name] = Vector3.ZERO


## other_hand: the same clip with left and right changed over.
func play(clip: String, other_hand := false) -> void:
	_clip = clip
	_other_hand = other_hand
	_clip_at = 0.0
	if clip in ["staff", "cast", "ward"]:
		_rune_left = 0.45


func hit() -> void:
	_flinch_at = 0.0


func playing() -> String:
	return _clip


static func _sample(clip: String, at: float) -> Array:
	var frames: Array = CLIPS[clip]
	for i in range(1, frames.size()):
		if at < frames[i][0]:
			return [frames[i - 1][1], frames[i][1], (at - frames[i - 1][0]) / (frames[i][0] - frames[i - 1][0])]
	return []


static func _mirrored(frame: Dictionary) -> Dictionary:
	var out := {}
	for name: String in frame:
		var turn: Vector3 = frame[name]
		var there := name.replace("Left", "Right") if name.begins_with("Left") else name.replace("Right", "Left")
		out["OffItem" if name == "RightItem" else there] = Vector3(turn.x, -turn.y, -turn.z)
	return out


## Lays a clip over the pose. A joint a frame does not name returns to the pose below.
func _lay(pose: Dictionary, clip: String, at: float) -> bool:
	var found := _sample(clip, at)
	if found.is_empty():
		return false
	var from: Dictionary = found[0]
	var to: Dictionary = found[1]
	if _other_hand and clip == _clip:
		from = _mirrored(from)
		to = _mirrored(to)
	var k := smoothstep(0.0, 1.0, found[2])
	for name: String in from.keys() + to.keys():
		var base: Vector3 = pose.get(name, Vector3.ZERO)
		pose[name] = (from.get(name, base) as Vector3).lerp(to.get(name, base), k)
	return true


## at and yaw: where the figure is drawn now. hold: a HOLD pose or "".
func step(delta: float, at: Vector3, yaw: float, hold: String, scale_up: float) -> void:
	_clock += delta
	if _last == Vector3.INF or _last.distance_to(at) > 1.5: # placed or teleported
		_last = at
		_last_yaw = yaw
	var moved := Vector3(at.x - _last.x, 0, at.z - _last.z) / scale_up
	var turned := absf(angle_difference(_last_yaw, yaw))
	_last = at
	_last_yaw = yaw
	var lying := hold == "down"
	var pace := moved.length() / maxf(delta, 0.0001)
	_speed = lerpf(_speed, minf(pace, 12.0), 1.0 - exp(-delta * 14.0))
	_going = move_toward(_going, 1.0 if _speed > 0.35 and not lying and not riding else 0.0, delta * 7.0)
	_ride = fposmod(_ride + moved.length() / 2.6, 1.0)
	if pace > 0.35:
		var local := moved.rotated(Vector3.UP, -yaw)
		_heading = lerp_angle(_heading, atan2(-local.x, -local.z), 1.0 - exp(-delta * 14.0))
	# Beyond a right angle the hips face the other way and the feet run backwards.
	var back := absf(_heading) > 1.75
	var hips_yaw := clampf(angle_difference(PI, _heading) if back else _heading, -1.0, 1.0) * _going
	var stride := clampf(0.9 + _speed * 0.3, 1.0, 2.8)
	_phase = fposmod(_phase + (moved.length() / stride * (-1.0 if back else 1.0)) + (turned * 0.22 if _going < 0.3 else 0.0), 1.0)

	var pose: Dictionary = (REST.get(kind, {}) as Dictionary).duplicate()
	var breath := sin(_clock * 1.9)
	var sway := sin(_phase * TAU) * _going
	_add(pose, "Torso", Vector3(0.012 * breath - 0.05 * _going * clampf(_speed / 4.5, 0.0, 1.4) * (-1.0 if back else 1.0), -0.13 * sway, 0))
	_add(pose, "Head", Vector3(0.012 * breath, 0.13 * sway, 0))
	_add(pose, "LeftArm", Vector3((-0.15 if kind in ["fighter", "priest", "druid", "paladin"] else -0.42 if kind != "bard" else -0.08) * sway + 0.015 * breath, 0, 0))
	_add(pose, "RightArm", Vector3((0.42 if kind != "bard" else 0.2) * sway - 0.015 * breath, 0, 0))
	_add(pose, "LeftForearm", Vector3(0.3 * _going if kind != "bard" else 0.0, 0, 0))
	_add(pose, "RightForearm", Vector3(0.3 * _going, 0, 0))
	if kind == "bard" and _going < 0.4: # quietly trying a tune
		_add(pose, "RightForearm", Vector3(0.11 * sin(_clock * 6.3) * maxf(0.0, sin(_clock * 0.9)), 0, 0))
	if neck != 0.0:
		_add(pose, "Torso", Vector3(minf(neck, 0.0), 0, 0))
		_add(pose, "Head", Vector3(neck if neck > 0.0 else -neck * 0.6, 0, 0))
	if kind == "zombie": # the weight falls from one leg on the other
		_add(pose, "Torso", Vector3(0.05 * absf(sway), 0, 0.13 * sway))
		_add(pose, "Head", Vector3(-0.06 * absf(sway), 0, -0.1 * sway))
	if riding:
		var beat := sin(_ride * TAU) * clampf(_speed / 6.0, 0.0, 1.0)
		_add(pose, "Torso", Vector3(-0.06 - 0.09 * clampf(_speed / 9.0, 0.0, 1.0) + 0.06 * beat, 0, 0))
		_add(pose, "Head", Vector3(0.05 - 0.05 * beat, 0, 0))
	if joints.has("Tail"): # it lags behind the hips and never quite rests
		var wag := 0.16 * sin(_clock * 1.4) - 0.3 * clampf(turned / maxf(delta, 0.0001) * 0.1, 0.0, 1.0)
		pose["Tail"] = Vector3(0.1 + 0.25 * _going, wag, 0)
		pose["Tail2"] = Vector3(0.12 * sin(_clock * 1.1), wag * 1.3 + 0.1 * sway, 0)
		pose["Tail3"] = Vector3(0.18 * sin(_clock * 1.7 + 0.8), 0.2 * sin(_clock * 1.4 - 0.9), 0)
	if joints.has("Jaw") and _clip in ["exhale", "exhale_wide"]:
		pose["Jaw"] = Vector3(-0.5, 0, 0)
	if kind in ["guard", "lookout", "keeper"] and _going < 0.1: # the watch looks around
		_add(pose, "Head", Vector3(0, 0.35 * sin(_clock * 0.55), 0))
	if hold != "":
		for name: String in HOLD[hold]:
			pose[name] = HOLD[hold][name] if hold != "sneak" else (pose.get(name, Vector3.ZERO) as Vector3) + HOLD[hold][name]
	if dazed and not lying:
		_add(pose, "Head", Vector3(-0.35 + 0.1 * sin(_clock * 2.0), 0, 0.22 * sin(_clock * 1.3)))
		_add(pose, "Torso", Vector3(-0.1, 0, 0.07 * sin(_clock * 1.3 + 0.6)))
	if hold == "calm": # the hands never stop, slow as water
		_add(pose, "LeftArm", Vector3(0.14 * sin(_clock * 1.7), 0, 0.12 * cos(_clock * 1.7)))
		_add(pose, "RightForearm", Vector3(0.16 * sin(_clock * 1.7 + 1.2), 0, 0))
	if angry and not lying:
		_add(pose, "Torso", Vector3(-0.14 + 0.05 * sin(_clock * 6.5), 0, 0))
		_add(pose, "Head", Vector3(0.1, 0, 0))
		_add(pose, "LeftArm", Vector3(0, 0, -0.1 - 0.03 * sin(_clock * 6.5)))
	if joints.has("Leaf"):
		_book(pose, delta, hold)
	var fast := false
	if _clip != "":
		_clip_at += delta
		fast = true
		if not _lay(pose, _clip, _clip_at):
			_clip = ""
	if _flinch_at < 1.0:
		_flinch_at += delta
		_lay(pose, "flinch", _flinch_at)
		fast = true
	if kind == "sorcerer" and focus and _clip == "" and hold == "" and not lying: # the hands come together around what gathers
		_add(pose, "LeftArm", Vector3(0.45, 0, 0.42))
		_add(pose, "RightArm", Vector3(0.45, 0, -0.42))
	if first_person and _clip in ["point", "bid", "lay", "track", "sow", "fling", "fling_left", "launch", "dread", "beam", "ray", "curse", "tempt", "clench", "smother"]: # a straight arm would show its cut end: the elbow stays under the view
		for side: String in ["Left", "Right"]:
			var over: float = maxf(0.0, (pose[side + "Arm"] as Vector3).x - 0.85)
			_add(pose, side + "Arm", Vector3(-over, 0, 0))
			_add(pose, side + "Forearm", Vector3(over, 0, 0))
	if first_person and _clip == "": # hands a little higher, where the eyes can see them
		_add(pose, "LeftArm", Vector3(0.22, 0, 0))
		_add(pose, "RightArm", Vector3(0.22, 0, 0))
	var chest: Vector3 = pose.get("Torso", Vector3.ZERO)
	pose["Torso"] = chest + Vector3(0, -hips_yaw, 0)
	pose["Hips"] = Vector3(0, hips_yaw, 0)
	if kind in ["wizard", "druid"] and not lying: # the staff stays upright unless a clip points it
		var tilt := 0.0 if _clip in ["staff", "cast"] else 1.0
		pose["RightItem"] = Vector3(-(chest.x + pose["RightArm"].x + pose["RightForearm"].x) - (1.0 - tilt) * 1.15, 0, 0)
	if kind == "warlock" and not lying: # the relic hangs by its chain, the open book lies level
		var arm: float = chest.x + pose["LeftArm"].x + pose["LeftForearm"].x
		pose["LeftItem"] = Vector3(-arm + 0.12 * sin(_clock * 1.7), 0, -float(pose["LeftArm"].z) + 0.05 * sin(_clock * 1.1))
		pose["OffItem"] = Vector3(-arm + 0.45, 0, 0)
	if joints.has("Leaf") and not lying: # the pages face the reader however the arm bends
		var slope := lerpf(lerpf(0.5, 0.85, _raise), 1.45, _shut) + (0.7 if _clip == "ward" else 0.0)
		pose["LeftItem"] = Vector3(-(chest.x + pose["LeftArm"].x + pose["LeftForearm"].x) + slope, 0, 0)
	if kind == "bard" and not lying: # the neck of the instrument stays level in the hand
		var held: Vector3 = pose.get("LeftItem", Vector3.ZERO)
		pose["LeftItem"] = Vector3(-(chest.x + pose["LeftArm"].x + pose["LeftForearm"].x) + held.x, held.y, held.z)
	if kind == "ranger" and not lying: # a long bow stands along the leg and comes upright by itself as the arm rises
		var arm_up: float = chest.x + pose["LeftArm"].x + pose["LeftForearm"].x
		pose["LeftItem"] = Vector3((PI / 2 - arm_up) * 0.8, 0, 0)
	if kind in ["fighter", "priest", "druid", "paladin"] and not lying: # a shield hangs upright however the arm bends
		var turn: float = (pose.get("LeftItem", Vector3.ZERO) as Vector3).y
		pose["LeftItem"] = Vector3(-(chest.x + pose["LeftArm"].x + pose["LeftForearm"].x) * 0.9, turn, 0)
	var ease := 1.0 - exp(-delta * (42.0 if fast else 14.0))
	for name: String in joints:
		if name in ["root", "Cape", "SkirtFront", "SkirtBack"] or name.ends_with("Leg") or name.ends_with("Shin") or name.ends_with("Foot"):
			continue
		_turns[name] = (_turns[name] as Vector3).lerp(pose.get(name, Vector3.ZERO), ease)
		joints[name].rotation = _turns[name]
	_legs(delta, at, yaw, hips_yaw, stride, turned / maxf(delta, 0.0001), lying, 0.34 if _clip == "track" and _clip_at < 1.15 else (0.16 if hold in ["sneak", "calm"] else 0.025), scale_up)
	if _clip != "" and not lying:
		_lift()


## Knees out, shins along the ribs; the hem lies over the thighs.
func _astride() -> void:
	joints["Hips"].position.y = 0.8 - (HIP - ANKLE) * (1.0 - long_legs) + 0.035 * sin(_ride * TAU) * clampf(_speed / 5.0, 0.0, 1.0)
	for side: String in ["Left", "Right"]:
		var out := -1.0 if side == "Left" else 1.0
		joints[side + "Leg"].basis = Basis(Vector3.BACK, 0.62 * out) * Basis(Vector3.RIGHT, 0.95)
		joints[side + "Shin"].rotation.x = -1.0
		joints[side + "Foot"].rotation.x = 0.2
	if joints.has("SkirtFront"):
		joints["SkirtFront"].rotation.x = 0.8
	if joints.has("SkirtBack"):
		joints["SkirtBack"].rotation.x = -0.45


## A clip may take the leg that would otherwise be walking.
func _lift() -> void:
	var found := _sample(_clip, _clip_at)
	if found.is_empty():
		return
	var k := smoothstep(0.0, 1.0, found[2])
	for name: String in ["LeftLeg", "LeftShin", "LeftFoot", "RightLeg", "RightShin", "RightFoot"]:
		if not joints.has(name) or not (found[0].has(name) or found[1].has(name)):
			continue
		var walking: Quaternion = joints[name].quaternion
		var from: Quaternion = Quaternion.from_euler(found[0][name]) if found[0].has(name) else walking
		var to: Quaternion = Quaternion.from_euler(found[1][name]) if found[1].has(name) else walking
		joints[name].quaternion = from.slerp(to, k)
	if joints.has("SkirtFront"): # the hem goes up with the knee
		joints["SkirtFront"].rotation.x = maxf(joints["SkirtFront"].rotation.x, joints["RightLeg"].rotation.x * 0.62)


## The wizard's book: lowered and shut on the run, raised with a lifted page and a rune
## while a spell is being prepared, turned over when the spell goes.
func _book(pose: Dictionary, delta: float, hold: String) -> void:
	var away := hold in ["work", "down"] or (_speed > 4.6 and _going > 0.5 and not focus)
	_shut = move_toward(_shut, 1.0 if away else 0.0, delta * 5.0)
	_raise = move_toward(_raise, 1.0 if focus and not away else 0.0, delta * 6.0)
	_rune_left = maxf(0.0, _rune_left - delta)
	_rune = move_toward(_rune, 1.0 if (focus or _rune_left > 0.0) and not away else 0.0, delta * 9.0)
	if hold == "":
		var arm := (pose["LeftArm"] as Vector3).lerp(Vector3(0.62, 0, 0.02), _raise)
		var fore := Vector3(1.2, 0, 0).lerp(Vector3(1.12, 0, 0), _raise)
		var swing: float = pose["LeftArm"].x - REST["wizard"]["LeftArm"].x
		pose["LeftArm"] = Vector3(arm.x - swing * 0.8 * (1.0 - _shut), arm.y, arm.z).lerp(Vector3(0.02 + swing * 0.6, 0, -0.16), _shut)
		pose["LeftForearm"] = fore.lerp(Vector3(0.3, 0, 0), _shut)
	pose["Leaf"] = Vector3(0, 0, lerpf(0.12, PI - 0.02, _shut))
	var page := lerpf(0.16, 0.85 + 0.07 * sin(_clock * 8.0), _raise)
	if _rune_left > 0.0 and not focus:
		page = lerpf(0.16, 2.4, sin(clampf(_rune_left / 0.45, 0.0, 1.0) * PI))
	pose["Page"] = Vector3(0, 0, lerpf(page, PI * 0.98, _shut))
	joints["Rune"].visible = _rune > 0.02
	joints["Rune"].scale = Vector3.ONE * maxf(0.02, _rune * (1.0 + 0.06 * sin(_clock * 11.0)))


func _add(pose: Dictionary, name: String, turn: Vector3) -> void:
	pose[name] = (pose.get(name, Vector3.ZERO) as Vector3) + turn


func _legs(delta: float, at: Vector3, yaw: float, hips_yaw: float, stride: float, spin: float, lying: bool, low: float, scale_up: float) -> void:
	var pace := PACE * long_legs
	var duty := clampf(2.0 * pace / stride, 0.25, 0.6) # the share of a step the foot carries the body
	var stepping := maxf(_going, clampf((spin - 1.0) * 0.4, 0.0, 0.7) if not lying else 0.0)
	var skew := angle_difference(hips_yaw, _heading if absf(_heading) <= 1.75 else angle_difference(PI, _heading)) * _going
	var robed: bool = kind in ["wizard", "priest", "druid", "keeper"] # low, short steps under a long hem
	var feet := {}
	var lowest := 0.0
	for side: String in ["Left", "Right"]:
		var p := fposmod(_phase + (0.0 if side == "Left" else 0.5), 1.0)
		var along := 0.0
		var lift := 0.0
		var pitch := 0.0
		if p < duty:
			along = lerpf(pace, -pace, p / duty)
			pitch = -0.35 * maxf(0.0, p / duty - 0.6) / 0.4
		else:
			var u := (p - duty) / (1.0 - duty)
			along = lerpf(-pace, pace, smoothstep(0.0, 1.0, u))
			lift = sin(u * PI) * (0.1 + 0.022 * minf(_speed, 7.0))
			pitch = lerpf(-0.8, 0.25, u)
		if robed:
			lift *= 0.4
			along *= 0.8
		along *= _going
		lift *= stepping
		pitch *= _going
		var out := (-1.0 if side == "Left" else 1.0)
		var stance := 0.05 * (1.0 - _going) # standing feet are set apart, one ahead
		var foot := Vector3(sin(-skew) * along + out * stance, lift, along - out * stance * 1.4)
		var ground := 0.0
		if on_map and not lying:
			var spot := Vector3(out * 0.14 + foot.x, 0, -foot.z).rotated(Vector3.UP, yaw + hips_yaw) * scale_up + at
			ground = clampf((Map.height_at(spot.x, spot.z) - at.y) / scale_up, -0.3, 0.3)
		lowest = minf(lowest, ground)
		feet[side] = [foot, ground, pitch]
	var bend := low + 0.05 * _going + 0.03 * _going * absf(sin(_phase * TAU))
	_sink = lerpf(_sink, bend - lowest if not lying else 0.0, 1.0 - exp(-delta * 16.0))
	joints["Hips"].position.y = 0.8 - (HIP - ANKLE) * (1.0 - long_legs) - _sink
	if riding and not lying:
		_astride()
		_drape(delta, lying)
		return
	var swing_most := 0.0
	var swing_least := 0.0
	for side: String in ["Left", "Right"]:
		var foot: Vector3 = feet[side][0]
		var down: float = (HIP - ANKLE) * long_legs - _sink - foot.y - float(feet[side][1])
		var out := (-1.0 if side == "Left" else 1.0)
		var thigh := 0.0
		var knee := 0.0
		var roll := atan2(foot.x, maxf(down, 0.1))
		if lying:
			roll = 0.12 * out
			thigh = 0.35 if side == "Left" else 0.05
			knee = 0.6 if side == "Left" else 0.1
		else:
			var tall := Vector2(foot.x, down).length()
			var aim := atan2(foot.z, tall)
			if jointed:
				var upper := THIGH * long_legs
				var lower := SHIN * long_legs
				var reach := clampf(Vector2(tall, foot.z).length(), 0.25 * long_legs, upper + lower - 0.002)
				thigh = aim + acos(clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0))
				knee = PI - acos(clampf((upper * upper + lower * lower - reach * reach) / (2.0 * upper * lower), -1.0, 1.0))
			else:
				thigh = aim
		joints[side + "Leg"].basis = Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, thigh)
		joints[side + "Shin"].rotation.x = -knee
		joints[side + "Foot"].rotation.x = (knee - thigh if not lying else 0.0) + float(feet[side][2])
		swing_most = maxf(swing_most, thigh - knee * (0.1 if robed else 0.35))
		swing_least = minf(swing_least, thigh - knee * 0.75)
	if joints.has("SkirtFront"):
		joints["SkirtFront"].rotation.x = lerpf(joints["SkirtFront"].rotation.x, swing_most * 0.75, 1.0 - exp(-delta * 22.0))
	if joints.has("SkirtBack"):
		joints["SkirtBack"].rotation.x = lerpf(joints["SkirtBack"].rotation.x, swing_least * 0.75, 1.0 - exp(-delta * 22.0))
	_drape(delta, lying)


func _drape(delta: float, lying: bool) -> void:
	if joints.has("Cape"):
		var drag := 0.0 if lying else clampf(_speed * 0.085, 0.0, 0.62) * (0.15 if absf(_heading) > 1.75 else 1.0)
		_flap = lerpf(_flap, drag, 1.0 - exp(-delta * 6.0))
		joints["Cape"].rotation.x = minf(0.0, -_flap - 0.03 * sin(_clock * 2.3) - 0.05 * _going * sin(_clock * 11.0) - _turns["Torso"].x * 0.6) - 0.02
