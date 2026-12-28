extends RefCounted
## The lessons of the practice yard in the new way of fighting (view/practice.gd shows them and keeps the yard), and the usual error of the
## player: after a few small games it says how early or late the presses are and how strict the games should be for such a hand.

const Abilities := preload("res://core/abilities.gd")
const Ease := preload("res://core/games/ease.gd")
const Deck := preload("res://core/games/deck.gd")
const Settings := preload("res://view/settings.gd")

const GAMES := 3 # so many tell the usual error
const KEEPS := 12 # the last presses that count
const LEAN := 40.0 # ms: more than this to one side is the machine or a habit, not a miss
const STRIKES := ["attack", "flame", "mock", "burst"] # what the left button of a class comes to

## As the rows of LESSONS in view/practice.gd, and a word: "blows": the guard strikes whoever stands by him, "hurt": the hero is wounded.
const BASICS := [
	["Походите: %w. Герой смотрит на курсор", "", "walked", ""],
	["Наведите на стража и нажмите ЛКМ; мечом — подойдя вплотную. %g", "", "strike", "guard"],
	["Встаньте вплотную к стражу. Он замахнётся: ПКМ, когда полоска почти кончилась", "", "blocked", "kept", "blows"],
	["Он бьёт снова: в самом конце полоски — перекат, %d и клавиша в сторону", "", "slipped", "", "blows"],
	["Главное бонусное действие: %q — «%n»", "", "quick", "", "hurt"],
	["Встаньте вплотную к Асе и наведите на неё: %e — помочь, её следующий удар станет точнее", "", "aid", "friend"],
]
const GAME := ["Сыграйте ударом три раза, и двор покажет вашу обычную ошибку", "", "graded", ""]
const OF_CLASS := {
	"fighter": [
		["Встречный блок: вместе с ПКМ дёрните мышь туда, откуда замах страж", "", "blocked", "counter", "blows"],
		["После встречного блока страж открыт: ударьте сразу, пока он не закрылся, игра не нужна", "", "open", "", "blows"],
	],
	"wizard": [
		["Живая книга: %1 открывает первый лист", "", "leaf", ""],
		["Щёлкните карту заклинания; если под ней руны — наберите их цифрами по порядку", "", "laid", ""],
		["Наведите и держите ЛКМ; отпустите, когда круг сойдётся. Жёлтое кольцо — заденет своего", "", "thrown", ""],
		["%k — разворот книги: что подготовлено и на каком листе лежит", "", "halt", ""],
	],
}

var offs: Array[float] = [] # ms, early below nought
var played := 0


## first: he has not been through the basics yet. games: whether the left button of this class has a game now.
static func lessons(kind: String, first: bool, games: bool, more: Array) -> Array:
	return (BASICS if first else []) + ([GAME] if games else []) + OF_CLASS.get(kind, []) + more


static func spelled(line: String, kind: String) -> String:
	return line.replace("%g", "Держите ЛКМ и отпустите, когда круг сойдётся" if kind == "wizard" else "Откроется игра — жмите ЛКМ, когда метка в светлой зоне").replace("%w", " ".join(PackedStringArray(["forward", "left", "back", "right"].map(func(action: String) -> String: return Settings.key_name(action))))) \
		.replace("%d", Settings.key_name("dodge")).replace("%q", Settings.key_name("quick")).replace("%n", Abilities.ALL[Abilities.quick(kind)]["name"]).replace("%k", Settings.key_name("book"))


## The keys a novice is shown; all the rest are on the ring.
static func keys(kind: String) -> String:
	var out := PackedStringArray([spelled("%w ходить", kind), "ЛКМ удар", "ПКМ блок", spelled("%d перекат", kind), Settings.key_name("react") + " ответить", spelled("%q %n", kind), Settings.key_name("use") + " действие"])
	for n in [1, 2]:
		var id := Abilities.by_key(kind, n)
		if id != "" and id != Abilities.quick(kind):
			out.append("%s %s" % [Settings.key_name("skill%d" % n), Abilities.ALL[id]["name"]])
	return "    ".join(out) + "\nДержать %s — всё остальное" % Settings.key_name("ring")


## A game has been played by hand.
func saw(engine: String, game: Dictionary, inputs: Array) -> void:
	played += 1
	if engine in ["ring", "sling", "assign"]:
		offs.append_array(Deck.engine(engine).offs(game, inputs))
		offs = offs.slice(-KEEPS)


## How the hand usually errs and what suits it; "" while there is too little to say.
func advice() -> String:
	if offs.size() < GAMES:
		return ""
	var row := offs.duplicate()
	row.sort()
	var middle: float = (row[(row.size() - 1) / 2] + row[row.size() / 2]) / 2.0
	var mean: float = offs.reduce(func(sum: float, one: float) -> float: return sum + absf(one), 0.0) / offs.size()
	var out := "Обычно вы жмёте %s, промах в среднем %d мс. Вам подойдёт «%s»: Esc, «Настройки»" % ["вовремя" if absf(middle) < 10.0 else "%s на %d мс" % ["рано" if middle < 0.0 else "поздно", roundi(absf(middle))], roundi(mean), Ease.FEEL_NAMES[Ease.advised(mean)]]
	return out + (". Там же — проверка задержки" if absf(middle) > LEAN else "")
