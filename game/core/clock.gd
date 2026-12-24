extends RefCounted
## How a span of the rules is told on the screen: in the real time it takes with the round of
## core/config.gd (C.ROUND_SECONDS). Whatever a player reads about rounds and minutes comes from here,
## so that another length of the round needs no text to be rewritten. What does not hang on the round
## (a wind-up, a lock, a bell, the network) writes its own seconds.

const C := preload("res://core/config.gd")

# Constants, because the tables of core/ are constants too. The words in the brackets: at six seconds.
const ROUND := "%d с" % C.ROUND_SECONDS # 6 с
const TWO_ROUNDS := "%d с" % (2 * C.ROUND_SECONDS) # 12 с
const HALF_ROUND := ("%d с" % (C.ROUND_SECONDS / 2)) if C.ROUND_SECONDS % 2 == 0 else ("%d,5 с" % (C.ROUND_SECONDS / 2)) # 3 с
const _MINUTE := 10 * C.ROUND_SECONDS
const MINUTE := "минута" if _MINUTE == 60 else "%d с" % _MINUTE # it lasts …
const A_MINUTE := "минуту" if _MINUTE == 60 else "%d с" % _MINUTE # for …
const OF_MINUTE := "минуты" if _MINUTE == 60 else "%d с" % _MINUTE # up to …, less than …
const TEN_MINUTES := ("%d минут" % (_MINUTE / 6)) if _MINUTE % 6 == 0 else ("%d мин %d с" % [_MINUTE / 6, _MINUTE % 6 * 10]) # 10 минут


## "6 с", "1 мин", "10 мин", "8 ч"; with another round "40 с", "6 мин 40 с".
static func span(ticks: int) -> String:
	var seconds := ticks / C.TPS
	var out := PackedStringArray()
	for part: Array in [[seconds / 3600, "ч"], [seconds / 60 % 60, "мин"], [seconds % 60, "с"]]:
		if part[0] > 0:
			out.append("%d %s" % part)
	return "0 мин" if out.is_empty() else " ".join(out)


## "6 секунд", "минуту": how long something is done or laid on, in words.
static func during(ticks: int) -> String:
	var seconds := ticks / C.TPS
	if seconds == 60:
		return "минуту"
	var few := seconds % 10 in [2, 3, 4] and seconds / 10 % 10 != 1
	return "%d %s" % [seconds, "секунды" if few else "секунду" if seconds % 10 == 1 and seconds % 100 != 11 else "секунд"]


## How the tables of spells write a span of the rules, after "до " or without it.
const BOOK := {"1 мин": C.MINUTE, "10 мин": 10 * C.MINUTE, "1 ч": C.HOUR, "8 ч": 8 * C.HOUR, "24 ч": 24 * C.HOUR}


## The same words as ticks; -1 for what the book does not measure: "мгновенно", "действие", "10 дн.".
static func ticks_of(term: String) -> int:
	return BOOK.get(term.trim_prefix("до "), -1)


## The same words for the screen: "до 10 мин" stays itself while a round is six seconds long.
static func told(term: String) -> String:
	return term if ticks_of(term) < 0 else ("до " if term.begins_with("до ") else "") + span(ticks_of(term))
