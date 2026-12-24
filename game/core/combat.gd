extends RefCounted
## The two ways of fighting. The master picks one in the room before the scene, everybody sees
## which, and it is saved with the game. A rule that differs asks the match: combat == NEW.

const OLD := "old"
const NEW := "new"

## note: what the players have to know before they agree to it.
const ALL := {
	OLD: {"name": "Старый бой", "note": ""},
	NEW: {"name": "Новый бой (в работе)", "note": "удар и выстрел решает прицел, а не кубик, и заранее видно, как выйдет. От удара врага отходите или отбивайте его правой кнопкой в конце замаха. Увидели над прицелом вопрос с клавишей — жмите её: это реакция или удар вслед. Клавиша ухода — перекат: первый миг ничто не ранит, дыхания хватает на два; держать на бегу — рывок. Клавиша отхода: коротко — уйти от врага без удара вслед, держать — уклоняться, пока не ударите сами; каждое стоит действия. Другое плечо — держать клавишу вида из глаз. Остальное пока как в старом"},
}


## The line for the whole table.
static func title(mode: String) -> String:
	return ALL[mode]["name"] + ("" if ALL[mode]["note"] == "" else ": " + ALL[mode]["note"])


## A file from before the switch says nothing: it is the old way.
static func of_save(data: Dictionary) -> String:
	var mode := str(data.get("combat", OLD))
	return mode if ALL.has(mode) else OLD
