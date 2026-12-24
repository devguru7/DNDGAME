extends RefCounted
## The games of the hands in the new way of fighting: what the player does so that a blow or a
## spell comes out clean. Nothing plays them yet, this is only which ability is to have which:
## docs/redesign/2_classes.md and 3_spells.md. The old way never asks. The numbers of a game
## (how long a window is, how many notes) come into its line together with the game.

const Abilities := preload("res://core/abilities.gd")
const Grimoire := preload("res://core/grimoire.gd")

const ALL := {
	"none": {"name": "Сразу", "note": "нажали — сработало"},
	"aim": {"name": "Прицел", "note": "чем точнее навели удар, выстрел или луч, тем он сильнее"},
	"draw": {"name": "Натяжение", "note": "держать, пока тетива не натянута, и отпустить, пока рука не дрожит"},
	"window": {"name": "Миг", "note": "нажать в короткое окно: на замах врага или сразу после попадания"},
	"rhythm": {"name": "Ритм", "note": "не сбиваться с такта"},
	"notes": {"name": "Ноты", "note": "сыграть клавишами 1–4 в такт"},
	"hold": {"name": "Удержание", "note": "держать клавишу, пока наполняется кольцо"},
	"word": {"name": "Слово", "note": "сказать в микрофон или нажать клавишу"},
	"book": {"name": "Живая книга", "note": "открыть нужную страницу и прочесть или набрать руны"},
	"recall": {"name": "По памяти", "note": "клавиша, потом слово, и подсказки нет"},
	"sign": {"name": "Знак", "note": "нарисовать мышью: чем ровнее, тем сильнее"},
}

## How a class casts what has no game of its own. The papers give the druid, the paladin and the
## ranger none, so their spells are only aimed until stages 4 and 5 of the redesign say otherwise.
const CASTS := {"wizard": "book", "sorcerer": "recall", "warlock": "sign", "bard": "notes", "priest": "hold", "druid": "none", "paladin": "none", "ranger": "none"}


## The game of an ability, or of a spell of the book in the hands of this class.
static func of(id: String, kind: String) -> String:
	var line: Dictionary = Abilities.ALL[id] if Abilities.ALL.has(id) else Grimoire.ALL[id]
	return line["play"] if line.has("play") else CASTS.get(kind, "")


## Problems in either table; an empty list means every ability has a game that is known.
static func faults(abilities: Dictionary = Abilities.ALL, book: Dictionary = Grimoire.ALL, casts: Dictionary = CASTS) -> PackedStringArray:
	var out := PackedStringArray()
	for kind: String in Grimoire.ROOM:
		if not casts.has(kind):
			out.append("%s: чем колдует" % kind)
	for kind: String in casts:
		if not ALL.has(casts[kind]):
			out.append("%s: неизвестная мини-игра «%s»" % [kind, casts[kind]])
	for table: Dictionary in [abilities, book]:
		for id: String in table:
			var line: Dictionary = table[id]
			var hands: Array = line["who"] if line.has("who") else [line["class"]]
			if line.has("play"):
				if not ALL.has(line["play"]):
					out.append("%s: неизвестная мини-игра «%s»" % [id, line["play"]])
				elif (line.has("circle") or line.has("who")) and hands.all(func(kind: String) -> bool: return casts.get(kind, "") == line["play"]):
					out.append("%s: мини-игра и так такая у класса" % id)
			elif not line.has("circle") or not hands.all(func(kind: String) -> bool: return casts.has(kind)):
				out.append("%s: нет мини-игры" % id)
	return out
