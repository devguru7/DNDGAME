extends RefCounted
## The cards of the engine "balance", see core/games/balance.gd for the params and docs/2d/MINIGAMES.md for the whole list.

const CARDS := [
	{"id": "spell_thread", "name": "Нить заклинания", "verb": "ДЕРЖИ НИТЬ", "slots": ["conc"], "passive": false, "params": {"ms": 1700, "after": 200, "wide": 0.3, "drift": 1.0, "look": "thread"}},
	{"id": "thread_of_life", "name": "Нить", "verb": "ДЕРЖИ РОВНО", "slots": ["death"], "passive": false, "params": {"ms": 1600, "wide": 0.3, "drift": 0.9, "look": "thread"}},
	{"id": "keep_steady", "name": "Не поплыви", "verb": "ДЕРЖИ РОВНО", "slots": ["save.con"], "passive": false, "params": {"ms": 1600, "wide": 0.3, "drift": 1.1, "look": "scales"}},
	{"id": "do_not_blink", "name": "Не моргни", "verb": "СМОТРИ", "slots": ["save.wis"], "passive": false, "params": {"ms": 1600, "wide": 0.3, "drift": 1.0, "look": "scales"}},
]
