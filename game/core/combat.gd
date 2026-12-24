extends RefCounted
## The two ways of fighting. The master picks one in the room before the scene, everybody sees
## which, and it is saved with the game. A rule that differs asks the match: combat == NEW.

const OLD := "old"
const NEW := "new"

## note: what the players have to know before they agree to it.
const ALL := {
	OLD: {"name": "Старый бой", "note": ""},
	NEW: {"name": "Новый бой (в работе)", "note": "удар вблизи, выстрел, бросок и летящее заклинание решает прицел, а не кубик, и видно заранее, как выйдет: с клавиши — пока она нажата; клинок идёт за мышью, вдали стрела падает, рядом с врагом рука дрожит; стрела дозорного задевает только на красной полосе; враг кубик не бросает: не отошли — удар попал, а броня, укрытие и помеха делают его слабее; удар рукой можно отбить целиком: правая кнопка в самом конце замаха, лицом к врагу, стрелу — только со щитом; остальное пока как в старом"},
}


## The line for the whole table.
static func title(mode: String) -> String:
	return ALL[mode]["name"] + ("" if ALL[mode]["note"] == "" else ": " + ALL[mode]["note"])


## A file from before the switch says nothing: it is the old way.
static func of_save(data: Dictionary) -> String:
	var mode := str(data.get("combat", OLD))
	return mode if ALL.has(mode) else OLD
