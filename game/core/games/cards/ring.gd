extends RefCounted
## The cards of the engine "ring", see core/games/ring.gd for the params and docs/2d/MINIGAMES.md for the whole list.
## "slots": where a card may be dealt; a slot nobody asks for yet does no harm.

const CARDS := [
	{"id": "judgment_ring", "name": "Кольцо приговора", "verb": "ЖМИ", "slots": ["strike.melee"], "passive": false, "params": {"zones": 1, "speed": 1.0, "look": "dial"}},
	{"id": "strike_bar", "name": "Полоса удара", "verb": "ЖМИ", "slots": ["strike.melee"], "passive": false, "params": {"zones": 1, "speed": 0.8, "look": "bar"}},
]
