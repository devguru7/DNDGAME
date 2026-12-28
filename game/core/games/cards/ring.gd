extends RefCounted
## The cards of the engine "ring", see core/games/ring.gd for the params and docs/2d/MINIGAMES.md for the whole list.
## "slots": where a card may be dealt; a slot nobody asks for yet does no harm.

const CARDS := [
	{"id": "judgment_ring", "name": "Кольцо приговора", "verb": "ЖМИ", "slots": ["strike.melee"], "passive": false, "params": {"zones": 1, "speed": 1.0, "look": "dial"}},
	{"id": "strike_bar", "name": "Полоса удара", "verb": "ЖМИ", "slots": ["strike.melee"], "passive": false, "params": {"zones": 1, "speed": 0.8, "look": "bar"}},
	{"id": "ledges", "name": "Уступы", "verb": "ПРЫГАЙ", "slots": ["check.acrobatics"], "passive": false, "params": {"zones": 3, "speed": 0.7, "look": "bar"}},
	{"id": "under_chain", "name": "Кувырок под цепью", "verb": "КАТИСЬ", "slots": ["check.acrobatics"], "passive": false, "params": {"zones": 1, "speed": 1.1, "look": "dial"}},
	{"id": "lock_pins", "name": "Штифты", "verb": "ЖМИ", "slots": ["check.sleight"], "passive": false, "params": {"zones": 1, "speed": 0.8, "look": "bar"}},
	{"id": "pet_the_dog", "name": "Погладь", "verb": "ГЛАДЬ", "slots": ["check.animals"], "passive": false, "params": {"zones": 1, "speed": 0.7, "look": "dial"}},
	{"id": "meat_on_fire", "name": "Мясо на костре", "verb": "СНИМАЙ", "slots": ["check.survival"], "passive": false, "params": {"zones": 1, "speed": 0.7, "look": "close"}},
	{"id": "flint", "name": "Огниво", "verb": "ЧИРКАЙ", "slots": ["check.survival"], "passive": false, "params": {"zones": 1, "speed": 1.2, "look": "bar"}},
	{"id": "wheel_of_favour", "name": "Колесо расположения", "verb": "КРУТИ", "slots": ["check.persuasion"], "passive": false, "params": {"zones": 1, "speed": 0.8, "look": "dial"}},
	{"id": "knife_in_table", "name": "Нож в стол", "verb": "БЕЙ", "slots": ["check.intimidation"], "passive": false, "params": {"zones": 1, "speed": 0.9, "look": "close"}},
	{"id": "out_from_under", "name": "Из-под удара", "verb": "КАТИСЬ", "slots": ["save.dex"], "passive": false, "params": {"zones": 1, "speed": 1.0, "look": "close"}},
]
