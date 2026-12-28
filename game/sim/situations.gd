extends RefCounted
## Plays the situations of core/situations.gd on the server: who may try what, the master's
## say, the roll, and what the world looks like afterwards. State lives in the mission:
## deeds (what is settled), tried (who had a go since the last rest) and notes (who knows what).

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")
const Rules := preload("res://core/rules.gd")
const Skills := preload("res://core/skills.gd")
const S := preload("res://core/situations.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Senses := preload("res://sim/senses.gd")

const FAR := "Подойдите ближе"
const THREAD_X := 8.4


# --- who may try what ----------------------------------------------------------------

static func state(m: Node, id: String) -> String:
	return m.mission.deeds.get(id, {}).get("state", "")


static func won(m: Node, id: String) -> bool:
	return state(m, id) == "won"


static func knows(m: Node, id: String, seat: int) -> bool:
	return m.mission.notes.any(func(note: Dictionary) -> bool: return note["id"] == id and seat in note["seats"])


## Nothing is left to do here for this hero.
static func settled(m: Node, id: String, seat: int) -> bool:
	var entry: Dictionary = S.ALL[id]
	if entry.has("again"):
		return false
	return state(m, id) == "lost" or (knows(m, id, seat) if entry.has("personal") else won(m, id))


## The person a situation is about: the nearest one of that kind the hero can see. Whoever
## the master plays answers in the master's own words, not by a roll.
static func listener(m: Node, actor: Actor, id: String) -> Actor:
	var who: String = S.ALL[id].get("who", "")
	var best: Actor = null
	var far := S.reach(id)
	for foe: Actor in (m.actors.values() if who not in ["", "mechanic"] else []):
		if not foe.is_foe() or not foe.in_fight() or not m.brains.has(foe.id) or foe.id == m.gm_body or foe.falling_until > 0 or (foe.kind != who if who != "foe" else foe.kind == "keeper"):
			continue
		var away := actor.position.distance_to(foe.position)
		if away <= far and (best == null or away < actor.position.distance_to(best.position)) and _suits(m, id, foe) and m.line_clear(actor.eye(), foe.eye()):
			best = foe
	return best


## What has to be true of the other side.
static func _suits(m: Node, id: String, foe: Actor) -> bool:
	match id:
		"order": # a wounded one has no doubts left
			return foe.hp == foe.max_hp and m.brains[foe.id].errand_until <= m.tick
		"aside":
			return foe.flee_until <= m.tick
		"yield": # badly hurt and held between two heroes, or all but finished
			if foe.hp * 2 > foe.max_hp:
				return false
			var around := 0
			for hero: Actor in m._heroes():
				around += int(hero.in_fight() and hero.position.distance_to(foe.position) <= S.TOGETHER)
			return around >= 2 or foe.hp * 4 <= foe.max_hp
	return true


static func beside(actor: Actor, id: String) -> bool:
	for point: Vector3 in S.ALL[id].get("at", [Map.MECHANIC]):
		if actor.flat_distance(point) <= S.reach(id) + S.FEEL and Reach.level(actor.position.y, point.y):
			return true
	return false


## "" when the hero may try it here and now, otherwise why not.
static func refusal(m: Node, actor: Actor, id: String) -> String:
	if not S.ALL.has(id) or S.ALL[id].has("built"):
		return "Такого дела нет"
	var entry: Dictionary = S.ALL[id]
	if m.mission.scene not in S.scenes(id) or (entry.has("stages") and m.mission.stage not in entry["stages"]):
		return "Сейчас это невозможно"
	if settled(m, id, actor.id):
		return "Здесь уже всё решено"
	if entry.has("at") or entry["who"] == "mechanic":
		if not beside(actor, id):
			return FAR
	elif listener(m, actor, id) == null:
		return "Некого: никто подходящий вас не слышит"
	if actor.id in m.mission.tried.get(id, []) and not entry.has("again"):
		return "Вы уже пробовали: пусть попробует другой, или вернитесь после отдыха"
	if actor.form != "" and not entry.has("paws"):
		return m.Druid.PAWS
	if actor.has("blinded") and entry["skill"] in ["investigation", "perception", "history", "nature", "survival", "arcana"] and id != "chain":
		return "Вы ничего не видите"
	match id:
		"patrol", "crates":
			if actor.hidden > 0:
				return "Вы уже скрыты"
			if actor.mount != 0:
				return m.Pets.Table.reins(actor.mount, "hide")
			if m.Powers.seen_by_foe(m, actor) if id == "patrol" else _over_the_crate(m, actor):
				return (Senses.EXPOSED if Senses.leads(m) else "Вас видят: уйдите за полное укрытие") if id == "patrol" else "Вас видят: пусть ящик будет между вами и врагом"
		"chain":
			if m.cargo != "intact":
				return "Груз уже упал"
		"talk":
			if m.mission.talk != "" or m.mission.stance == "refuse":
				return "Механик уже всё сказал" if m.mission.talk == "told" else "Он не станет говорить"
		"fear":
			if m.mission.talk != "":
				return "Разговор уже окончен"
		"mirage":
			if m.mission.turned.size() == Map.MIRRORS.size():
				return "Зеркала уже развёрнуты"
		"figure":
			if m.actors.has(m.EXTRA_ID):
				return "За стеклом никого"
	return ""


## The crate hides only those who crouch: it is lower than a hero's eyes.
static func _over_the_crate(m: Node, actor: Actor) -> bool:
	return m.actors.values().any(func(foe: Actor) -> bool:
		return foe.is_foe() and foe.can_act() and (Senses.heeds(m, foe, actor) if Senses.leads(m) else Ailments.sees(foe, actor)) and m.line_clear(foe.eye(), actor.at_height(0.5)))


static func options(m: Node, actor: Actor) -> Array[String]:
	var out: Array[String] = []
	if m.phase != "running" or not actor.is_hero() or not actor.can_act() or not m.proposals.open_of(actor.id).is_empty():
		return out
	for id: String in S.ALL:
		if not S.ALL[id].has("built") and refusal(m, actor, id) == "":
			out.append(id)
	return out


## Everybody close enough to see, hear and lend a hand, the hero included.
static func present(m: Node, actor: Actor) -> Array:
	return m._heroes().filter(func(hero: Actor) -> bool:
		return hero == actor or (hero.can_act() and hero.position.distance_to(actor.position) <= S.TOGETHER and m.line_clear(hero.eye(), actor.eye())))


## A trained friend at one's elbow: the Help action. Lies, threats and hiding are done alone.
static func helper(m: Node, actor: Actor, id: String) -> Actor:
	var skill: String = S.ALL[id]["skill"]
	if skill in ["stealth", "deception", "intimidation", "insight", "acrobatics"]:
		return null
	for hero: Actor in m._heroes():
		if hero != actor and hero.can_act() and hero.form == "" and hero.position.distance_to(actor.position) <= S.HELPING and hero.channel_until <= m.tick \
				and (skill in hero.stats.get("skills", []) or skill in hero.stats.get("expertise", [])):
			return hero
	return null


## 1 advantage, -1 disadvantage: any of one and any of the other cancel out.
static func odds(m: Node, actor: Actor, id: String) -> int:
	var skill: String = S.ALL[id]["skill"]
	var better: bool = helper(m, actor, id) != null or (skill != "performance" and Skills.handy(actor.stats, skill))
	var worse := false
	var leans: int = m.mission.leaning(id, actor.id)
	better = better or leans > 0
	worse = worse or leans < 0
	return int(better) - int(worse)


# --- from the key to the roll ----------------------------------------------------------

static func begin(m: Node, actor: Actor, id: String) -> String:
	var reason := refusal(m, actor, id)
	if reason != "":
		return reason
	if not m.proposals.open_of(actor.id).is_empty():
		return "Мастер ещё не ответил на прошлое предложение"
	var entry: Dictionary = S.ALL[id]
	if entry.has("action"):
		reason = Tempo.main_refusal(m, actor)
		if reason != "":
			return reason
		Tempo.spend_main(m, actor, C.ROUND)
		actor.channel_until = 0
	if entry.has("ticks"):
		m.mission._channel(m, actor, "sit:" + id, entry["ticks"])
	else:
		ask(m, actor, id)
	return ""


## Hands and eyes have done their part. The master decides, or the plan is followed at once.
static func ask(m: Node, actor: Actor, id: String) -> void:
	if refusal(m, actor, id) != "":
		return
	if m.attended and not m.hands_off:
		m.proposals.add_situation(m, actor, id)
	else:
		resolve(m, actor, id, {})


## ruling: what the master changed about the plan. A hidden one is always the die.
static func resolve(m: Node, actor: Actor, id: String, ruling: Dictionary) -> void:
	var entry: Dictionary = S.ALL[id]
	var skill: String = ruling.get("skill", entry["skill"])
	var dc: int = ruling.get("dc", entry["dc"])
	var friend := helper(m, actor, id)
	var mode: int = clampi(int(ruling.get("mode", 0)) + odds(m, actor, id), -1, 1)
	var hidden: bool = ruling.get("hidden", false)
	if not hidden and m.Trials.asks(m, actor, "check." + skill, dc, m.Powers.tilt(m, actor, skill, mode, listener(m, actor, id)), entry["title"], func() -> void: resolve(m, actor, id, ruling)):
		return
	var roll: Dictionary = m.Powers.check(m, actor, skill, dc, mode, listener(m, actor, id))
	m.emit("check", {"actor": actor.id, "skill": Skills.title(skill), "face": roll["face"], "bonus": roll["bonus"], "dc": dc, "success": roll["success"],
		"mode": mode, "helper": friend.id if friend != null else 0, "situation": id}.merged(roll["why"]), [] if hidden else null)
	settle(m, actor, id, roll["success"], str(ruling.get("note", "")), roll["face"] + roll["bonus"])


# --- what comes of it ----------------------------------------------------------------------

static func settle(m: Node, actor: Actor, id: String, success: bool, note := "", total := 0) -> void:
	var entry: Dictionary = S.ALL[id]
	var mission: RefCounted = m.mission
	var foe := listener(m, actor, id)
	var near := present(m, actor)
	var seats := near.map(func(hero: Actor) -> int: return hero.id)
	if success or entry.has("again"):
		if success:
			mission.deeds[id] = {"state": "won", "by": actor.id}
	else:
		var had: Array = mission.tried.get_or_add(id, [])
		if actor.id not in had:
			had.append(actor.id)
	var text: String = entry["win" if success else "lose"]
	m.emit("deed", {"actor": actor.id, "id": id, "success": success, "text": text + ("" if note == "" else " " + note), "at": actor.position},
		seats if entry.has("personal") else null)
	if success and entry.has("note"):
		learn(m, id, entry["note"], seats)
	if success:
		_succeed(m, actor, id, foe, near, total)
	else:
		_fail(m, actor, id, foe)


## A note belongs to those who were there. The same note never appears twice in a journal.
static func learn(m: Node, id: String, text: String, seats: Array) -> void:
	for note: Dictionary in m.mission.notes:
		if note["id"] == id:
			for seat: int in seats:
				if seat not in note["seats"]:
					note["seats"].append(seat)
					m.emit("clue", {"text": text}, [seat])
			return
	m.mission.notes.append({"id": id, "text": text, "seats": seats.duplicate()})
	m.emit("clue", {"text": text}, seats)


static func _succeed(m: Node, actor: Actor, id: String, foe: Actor, near: Array, total: int) -> void:
	match id:
		"sailor":
			actor.potions += 1
		"crane":
			_cross(m, actor)
		"patrol":
			for hero: Actor in near:
				if hero.mount != 0:
					m.Pets.tell(m, hero, hero.mount, m.Pets.Table.reins(hero.mount, "hide"))
				elif not m.Powers.seen_by_foe(m, hero):
					hero.hidden = maxi(total, S.ALL[id]["dc"])
					hero.hide_serial += 1
		"crates":
			actor.hidden = maxi(total, S.ALL[id]["dc"])
			actor.hide_serial += 1
		"vow":
			foe.windup_until = 0
			m.Threats.drop_hazards(m, foe.id, "sector")
			m.Threats.drop_hazards(m, foe.id, "wave")
			m.brains[foe.id].listens_until = m.tick + C.VOW_TICKS
		"order":
			m.brains[foe.id].send_off(m, foe, Vector3(-22.5, 0, 0), C.ERRAND_TICKS)
		"aside":
			foe.windup_until = 0
			m.Threats.drop_hazards(m, foe.id, "aim")
			if not m.Bard.run_from(m, foe, actor, 14.0): # nowhere to go: he drops the bow and thinks
				Tempo.spend_main(m, foe, C.ROUND)
		"yield":
			m.give_up(foe)
		"call":
			for foe_id: int in m.brains:
				m.brains[foe_id].lulled_until = m.tick + C.LULL_TICKS
		"talk":
			m.mission._tell(m)


static func _fail(m: Node, actor: Actor, id: String, foe: Actor) -> void:
	match id:
		"sailor":
			_bruise(m, actor, 1, 6, "bludgeoning")
			actor.slow_until = maxi(actor.slow_until, m.tick + 6 * C.TPS)
		"crane":
			var amount: int = m.Monk.soft_landing(m, actor, m.Powers.soak(m, actor, Rules.total(m.dice.rolls(1, 6)), "bludgeoning"))
			actor.fall_out()
			actor.stands_at = 0
			_hurt(m, actor, amount)
			m.alert(Vector3(-11.0, 0, -2.0))
		"thread":
			ring(m, actor)
		"patrol":
			m.alert(Vector3(-12.0, 0, 0))
		"call", "chain":
			m.alert(actor.position)
		"mirage":
			Ailments.afflict(m, actor, "blinded", 0, 4 * C.TPS)
		"foam":
			_bruise(m, actor, 1, 4, "cold")
			actor.slow_until = maxi(actor.slow_until, m.tick + 8 * C.TPS)
		"bells":
			Ailments.afflict(m, actor, "deafened", 0, 20 * C.TPS)
		"bird":
			_bruise(m, actor, 1, 1, "piercing")
		"vow":
			m.brains[foe.id].wave_at = m.tick
			Tempo.hurry_main(m, foe)
		"order", "aside", "yield": # it goes for whoever has spoken, and at once
			var brain: RefCounted = m.brains[foe.id]
			brain.target_id = actor.id
			brain.held_since = m.tick
			Tempo.hurry_main(m, foe)
		"figure":
			m.mission.deeds[id] = {"state": "lost", "by": actor.id}
			m.spawn_reinforcement()
		"talk":
			m.mission.talk = "failed"
			m.mission.stance = "doubt"
			m.mission._say(m, "Механик", "Нет. И не просите.")


static func _bruise(m: Node, actor: Actor, count: int, sides: int, type: String) -> void:
	_hurt(m, actor, m.Powers.soak(m, actor, Rules.total(m.dice.rolls(count, sides)), type))


## A mishap never kills outright: it leaves at least one hit point.
static func _hurt(m: Node, actor: Actor, amount: int) -> void:
	amount = mini(amount, actor.hp + actor.temp_hp - 1)
	if amount > 0:
		m.emit("mishap", {"actor": actor.id, "damage": amount})
		m.hurt(actor, amount, false)


## Over the wall by the swinging boom, behind whoever watches the gate.
static func _cross(m: Node, actor: Actor) -> void:
	for spot: Vector3 in [Vector3(-10.4, 0, -6.6), Vector3(-9.4, 0, -7.4), Vector3(-10.4, 0, -5.4), Vector3(-8.6, 0, -6.2), Vector3(-11.2, 0, -7.8), Vector3(-7.6, 0, -7.4)]:
		if m.room_at(actor, spot):
			m.Powers.release(m, actor)
			actor.position = spot
			m.ctrl_ver += 1
			return


# --- the world reacts by itself -------------------------------------------------------------

## The bell on the thread: heard once, by everybody who can hear.
static func ring(m: Node, actor: Actor) -> void:
	m.mission.deeds["thread"] = {"state": "lost", "by": actor.id}
	m.emit("thread", {"actor": actor.id})
	m.alert(Vector3(THREAD_X, 0, -12.0))


static func _stumble(m: Node) -> void:
	if state(m, "thread") != "":
		return
	for hero: Actor in m._heroes():
		if hero.in_fight() and hero.moving and hero.hidden == 0 and hero.form != "cat" and absf(hero.position.x - THREAD_X) <= 0.2 \
				and hero.position.z < Map.CORRIDOR_NEAR and hero.position.y < 0.6:
			ring(m, hero)
			return


static func step(m: Node) -> void:
	if m.mission.active():
		_stumble(m)
	for item: Dictionary in m.proposals.pending():
		if not item.has("sit") or item["state"] != "open":
			continue
		var actor: Actor = m.actors.get(item["seat"])
		if actor == null or not actor.can_act() or refusal(m, actor, item["sit"]) != "":
			# He may come back while the master thinks, but not after the time is out.
			if actor == null or settled(m, item["sit"], actor.id) or m.tick >= int(item["answer_by"]):
				m.proposals.close(m, item, "время ушло" if actor == null or not settled(m, item["sit"], actor.id) else "уже решено без вас")
		elif m.tick >= int(item["answer_by"]) or m.hands_off or not m.attended:
			item["state"] = "done"
			resolve(m, actor, item["sit"], {})
