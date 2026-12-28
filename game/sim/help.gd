extends RefCounted
## The new way of fighting: a hero helps. Beside a foe he gets in its way, and the next blow of anybody else of the party at it has
## advantage; beside a friend he makes room for him, and it is the friend's own next blow. It takes the whole action and lasts a turn.
## What would help nobody is refused and costs nothing. A familiar does the same by itself: Pets.helper.
## Every function takes the match.

const C := preload("res://core/config.gd")
const Combat := preload("res://core/combat.gd")
const HandRules := preload("res://core/hand.gd")
const Actor := preload("res://sim/actor.gd")
const Ailments := preload("res://sim/ailments.gd")
const Tempo := preload("res://sim/tempo.gd")


static func lend(m: Node, hero: Actor, target_id: int) -> String:
	if m.combat != Combat.NEW:
		return "Такое есть только в новом бою"
	if not hero.is_hero():
		return "Это могут герои"
	var target: Actor = m.actors.get(target_id)
	if target == null or target == hero or not target.in_fight() or not (target.is_foe() or target.is_hero()) or not m.can_touch(hero, target):
		return "Рядом некому и нечем помочь"
	if target.is_foe() and Ailments.charmed_by(hero, target):
		return "Вы очарованы им и вредить не станете"
	if target.is_foe() and not m._heroes().any(func(other: Actor) -> bool: return other != hero and other.can_act()):
		return "Помогать некому: рядом нет товарищей"
	if target.is_hero() and not target.can_act():
		return "Он сейчас не может действовать"
	if target.aided_until > m.tick:
		return "Его уже отвлекли" if target.is_foe() else "Ему уже помогли"
	var why := Tempo.main_refusal(m, hero)
	if why != "":
		return why
	Tempo.spend_main(m, hero, HandRules.STANCE_PAUSE)
	hero.channel_until = 0
	hero.face_towards(target.position)
	target.aided_by = hero.id
	target.aided_until = m.tick + C.ROUND
	m.emit("aid", {"actor": hero.id, "target": target.id})
	return ""


## Whether this blow has advantage of somebody's help.
static func given(m: Node, source: Actor, target: Actor) -> bool:
	return not source.is_foe() and (source.aided_until > m.tick or _busy(m, source, target))


## The blow is struck: one help is spent on it.
static func spend(m: Node, source: Actor, target: Actor) -> void:
	if source.is_foe():
		return
	if _busy(m, source, target):
		target.aided_until = 0
	elif source.aided_until > m.tick:
		source.aided_until = 0


static func _busy(m: Node, source: Actor, target: Actor) -> bool:
	return target.is_foe() and target.aided_until > m.tick and target.aided_by != source.id
