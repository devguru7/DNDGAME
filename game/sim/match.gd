extends Node3D
## Authoritative simulation: time, movement, rules, dice, cargo and monster control.
## It knows nothing about sockets or screens; it takes commands and emits events.

const C := preload("res://core/config.gd")
const Rules := preload("res://core/rules.gd")
const Dice := preload("res://core/dice.gd")
const Arena := preload("res://sim/arena.gd")
const Actor := preload("res://sim/actor.gd")
const GuardAI := preload("res://sim/guard_ai.gd")
const Proposals := preload("res://sim/proposals.gd")

const GUARD_ID := 100

var dice := Dice.new()
var actors: Dictionary = {}
var guard_ai := GuardAI.new()
var proposals := Proposals.new()
var agent: NavigationAgent3D
var events: Array[Dictionary] = []

var tick := 0
var epoch := 1
var ctrl_ver := 1 # pause and new epoch: stale input of everyone is void
var guard_ver := 0 # the guard's body changed hands: only the master's input is void
var phase := "lobby"
var paused := false
var result := ""
var cargo := "intact"
var rope_hp := C.ROPE_HP
var cargo_hit_at := 0
var settle_at := 0
var guard_owner := "ai"
var guard_order := ""

# Scenario knobs used by automated checks.
var guard_spawn := C.SPAWN_GUARD
var guard_attacks := true

var _next_event := 1
var _seats: Dictionary = {} # seat -> {"cls", "name"}
var _effects: Array[Dictionary] = [] # approved consequences, applied at the next unpaused tick


func _ready() -> void:
	var arena := Arena.new()
	add_child(arena)
	arena.build()
	arena.build_navigation()
	_spawn_guard()


# --- session -------------------------------------------------------------

func _spawn_guard() -> void:
	var guard := Actor.new()
	guard.setup(GUARD_ID, "guard", C.GUARD, guard_spawn)
	guard.face_towards(C.SPAWN_FIGHTER)
	actors[GUARD_ID] = guard
	add_child(guard)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.4
	agent.path_height_offset = 0.5 # the baked surface sits above the soles
	guard.add_child(agent)


func add_hero(seat: int, hero_class: String, hero_name: String = "") -> Actor:
	_seats[seat] = {"cls": hero_class, "name": hero_name}
	var hero := Actor.new()
	var base: Vector3 = C.SPAWN_WIZARD if hero_class == "wizard" else C.SPAWN_FIGHTER
	var same := 0
	for other: Actor in actors.values():
		if other.kind == hero_class:
			same += 1
	var data: Dictionary = C.HEROES[hero_class].duplicate()
	data["title"] = data["name"]
	if hero_name != "":
		data["name"] = hero_name
	hero.setup(seat, hero_class, data, base + Vector3(0, 0, same * 1.1))
	hero.seat = seat
	hero.face_towards(C.CARGO_CENTER)
	actors[seat] = hero
	add_child(hero)
	emit("join", {"actor": seat, "name": hero.stats["name"]})
	return hero


func remove_hero(seat: int) -> void:
	_seats.erase(seat)
	var hero: Actor = actors.get(seat)
	if hero != null:
		actors.erase(seat)
		remove_child(hero)
		hero.queue_free()


## A new epoch: fresh bodies, intact rope, no leftover timers or commands.
func reset(next_phase: String) -> void:
	for actor: Actor in actors.values():
		remove_child(actor)
		actor.queue_free()
	actors.clear()
	epoch += 1
	ctrl_ver += 1
	tick = 0
	phase = next_phase
	paused = false
	result = ""
	cargo = "intact"
	rope_hp = C.ROPE_HP
	cargo_hit_at = 0
	settle_at = 0
	guard_owner = "ai"
	guard_order = ""
	guard_ai.reset()
	proposals.clear()
	_effects.clear()
	_spawn_guard()
	var seats := _seats.keys()
	seats.sort()
	for seat: int in seats:
		add_hero(seat, _seats[seat]["cls"], _seats[seat]["name"])
	emit("phase", {"phase": phase})


## "only" limits an event to the listed seats; the game master always receives it.
func emit(kind: String, data: Dictionary = {}, only: Variant = null) -> void:
	var guard: Actor = actors.get(GUARD_ID)
	data["guard_hp"] = guard.hp if guard != null else 0
	var event := {"id": _next_event, "tick": tick, "epoch": epoch, "kind": kind, "data": data}
	if only != null:
		event["only"] = only
	events.append(event)
	_next_event += 1


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


# --- geometry ------------------------------------------------------------

func line_clear(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, C.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func in_reach(source: Actor, point: Vector3, radius: float) -> bool:
	return source.flat_distance(point) <= C.REACH + radius


func _in_front(source: Actor, point: Vector3, degrees: float) -> bool:
	var to := Vector3(point.x - source.position.x, 0, point.z - source.position.z)
	return to.length() < 0.05 or rad_to_deg(source.forward().angle_to(to.normalized())) <= degrees


# --- commands --------------------------------------------------------------

func set_input(actor_id: int, move: Vector2, yaw: float, running: bool) -> void:
	var actor: Actor = actors.get(actor_id)
	if actor == null or paused or phase == "ended" or (actor_id == GUARD_ID and guard_owner != "gm"):
		return
	move = move.limit_length(1.0)
	actor.wish = Vector3(move.x, 0, move.y)
	if actor.windup_until <= tick:
		actor.yaw = wrapf(yaw, -PI, PI)
	actor.running = running
	actor.input_until = tick + 8


## Returns "" when accepted, otherwise the reason shown to the sender.
func game_master(kind: String, data: Dictionary) -> String:
	var guard: Actor = actors[GUARD_ID]
	match kind:
		"start":
			if phase != "lobby":
				return "Сцена уже идёт"
			phase = "running"
			emit("phase", {"phase": phase})
		"pause":
			if phase != "running":
				return "Сцена не запущена"
			paused = not paused
			ctrl_ver += 1
			for actor: Actor in actors.values():
				actor.wish = Vector3.ZERO
				actor.buffered = {}
			emit("pause", {"paused": paused})
		"take":
			if guard.dead:
				return "Страж выбыл"
			if guard_owner == "gm":
				return "Вы уже управляете"
			guard_owner = "gm"
			guard_ver += 1
			guard.wish = Vector3.ZERO
			emit("gm_take", {})
		"release":
			if guard_owner != "gm":
				return "Страж и так у ИИ"
			guard_owner = "ai"
			guard_ver += 1
			guard.wish = Vector3.ZERO
			emit("ai_resume", {"order": guard_order})
		"order":
			var order := str(data.get("order", ""))
			if order != "" and order != "hold":
				return "Неизвестный приказ"
			guard_order = order
			emit("order", {"order": order}, [])
		"release_cargo":
			if phase != "running":
				return "Сцена не запущена"
			if paused:
				return "Сначала снимите паузу"
			if not break_rope("мастер"):
				return "Груз уже освобождён"
		"allow", "reject", "check", "apply", "cancel":
			return proposals.judge(self, kind, data)
		"replay":
			reset("running")
		"lobby":
			reset("lobby")
		_:
			return "Неизвестная команда"
	return ""


func command(actor_id: int, kind: String, data: Dictionary) -> String:
	var actor: Actor = actors.get(actor_id)
	if actor == null or not actor.can_act():
		return "Герой не может действовать"
	if kind == "propose": # talking to the master is fine on pause
		if phase != "running" or not actor.is_hero():
			return "Сцена не запущена"
		return proposals.add(self, actor_id, str(data.get("about", "")), str(data.get("text", "")))
	if paused:
		return "Пауза"
	if phase != "running":
		return "Сцена не запущена"
	if actor_id == GUARD_ID and guard_owner != "gm":
		return "Стражем управляет ИИ"
	match kind:
		"attack":
			return _attack_command(actor, data)
		"shove":
			return _shove(actor, int(data.get("target", 0)), bool(data.get("knock", false)))
		"dodge":
			return _dodge(actor, data.get("dir", Vector2.ZERO))
		"cut":
			return _start_cut(actor)
		"break":
			return _break_by_force(actor)
		"stand":
			if not actor.prone:
				return "Вы и так на ногах"
			stand_up(actor)
			return ""
	return "Неизвестная команда"


func stand_up(actor: Actor) -> void:
	if actor.prone and actor.stands_at == 0:
		actor.stands_at = tick + C.STAND_UP_TICKS


func _dodge(actor: Actor, dir: Variant) -> String:
	if tick < actor.dodge_ready_at:
		return "Уход ещё не восстановился"
	if actor.prone:
		return "Лёжа нельзя уйти рывком"
	var planar: Vector2 = dir if dir is Vector2 and (dir as Vector2).is_finite() else Vector2.ZERO
	actor.dodge_dir = Vector3(planar.x, 0, planar.y).normalized() if planar.length() > 0.1 else -actor.forward()
	actor.dodge_until = tick + C.DODGE_TICKS
	actor.dodge_ready_at = tick + C.DODGE_COOLDOWN
	actor.channel_until = 0
	return ""


func _attack_command(actor: Actor, data: Dictionary) -> String:
	if actor.id == GUARD_ID:
		var victim := _nearest_hero_in_front(actor)
		if tick < actor.attack_ready_at or actor.windup_until > tick:
			return "Атака ещё не восстановилась"
		start_swing(actor, victim)
		return ""
	if tick < actor.attack_ready_at:
		# One press shortly before recovery is remembered.
		if actor.attack_ready_at - tick <= C.INPUT_BUFFER_TICKS:
			actor.buffered = data.duplicate()
			return ""
		return "Атака ещё не восстановилась"
	var to_rope := bool(data.get("rope", false))
	var target: Actor = actors.get(int(data.get("target", 0)))
	if target != null and (target.is_hero() or target.dead):
		target = null
	var aim: Variant = data.get("aim", Vector3.ZERO)
	var aim_point: Vector3 = aim if aim is Vector3 and (aim as Vector3).is_finite() else actor.eye() + actor.forward() * 5.0
	if actor.kind == "fighter":
		return _sword(actor, target, to_rope)
	return _firebolt(actor, target, to_rope, aim_point)


func _sword(actor: Actor, target: Actor, to_rope: bool) -> String:
	actor.attack_ready_at = tick + C.SWORD_INTERVAL
	actor.channel_until = 0
	if to_rope and cargo == "intact" and in_reach(actor, C.ROPE_POINT, 0.2) and line_clear(actor.eye(), C.ROPE_POINT):
		_hit_rope(actor, "Меч", 1, 8, 4)
		return ""
	if target != null and in_reach(actor, target.position, C.ACTOR_RADIUS) and _in_front(actor, target.position, 75.0) and line_clear(actor.eye(), target.eye()):
		var outcome := _roll_attack(actor, target, "Меч", 1, 8, 4, false)
		if outcome and not target.dead:
			target.sapped_until = tick + C.SAP_TICKS
		return ""
	emit("whiff", {"actor": actor.id})
	return ""


func _firebolt(actor: Actor, target: Actor, to_rope: bool, aim_point: Vector3) -> String:
	var goal := aim_point
	if to_rope:
		goal = C.ROPE_POINT
	elif target != null:
		goal = target.eye()
	if actor.eye().distance_to(goal) > C.FIREBOLT_RANGE:
		return "Слишком далеко"
	actor.attack_ready_at = tick + C.FIREBOLT_INTERVAL
	var query := PhysicsRayQueryParameters3D.create(actor.eye(), goal, C.LAYER_WORLD)
	var blocked := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = goal if blocked.is_empty() else blocked["position"]
	emit("bolt", {"actor": actor.id, "from": actor.eye(), "to": end})
	if not blocked.is_empty():
		emit("wall", {"at": end})
		return ""
	if to_rope and cargo == "intact":
		_hit_rope(actor, "Огненный снаряд", 2, 10, 0)
	elif target != null:
		_roll_attack(actor, target, "Огненный снаряд", 2, 10, 0, true)
	return ""


func _hostile_adjacent(actor: Actor) -> bool:
	for other: Actor in actors.values():
		if other.is_hero() == actor.is_hero() or not other.can_act():
			continue
		if actor.flat_distance(other.position) <= C.REACH + C.ACTOR_RADIUS and line_clear(other.eye(), actor.eye()):
			return true
	return false


func _roll_attack(source: Actor, target: Actor, weapon: String, count: int, sides: int, bonus: int, ranged: bool) -> bool:
	var near := source.flat_distance(target.position) <= C.REACH + C.ACTOR_RADIUS
	var advantage := target.hp <= 0 or (target.prone and near)
	var disadvantage := source.prone or (target.prone and not near) or (ranged and _hostile_adjacent(source))
	if source.sapped_until > tick:
		disadvantage = true
		source.sapped_until = 0
	var face := Rules.d20(dice, advantage, disadvantage)
	var to_hit := int(source.stats["attack"])
	var armor := int(target.stats["ac"])
	var hit := Rules.attack_hits(face, to_hit, armor)
	var critical := hit and (face == 20 or (target.hp <= 0 and near))
	var data := {
		"actor": source.id, "target": target.id, "weapon": weapon, "face": face, "bonus": to_hit,
		"ac": armor, "hit": hit, "crit": critical, "adv": advantage, "dis": disadvantage,
	}
	if hit:
		var rolled := Rules.damage(dice, count, sides, bonus, critical)
		data["faces"] = rolled["faces"]
		data["damage_bonus"] = bonus
		data["sides"] = sides
		data["damage"] = rolled["total"]
		hurt(target, int(rolled["total"]), critical)
	emit("attack", data)
	return hit


func hurt(target: Actor, amount: int, critical: bool) -> void:
	if target.dead or amount <= 0:
		return
	target.channel_until = 0
	if not target.is_hero():
		target.hp = maxi(0, target.hp - amount)
		if target.hp == 0:
			target.set_dead()
			emit("death", {"actor": target.id})
		return
	if target.hp <= 0:
		if amount >= target.max_hp:
			_die(target)
			return
		target.stable = false
		target.dying = true
		target.tally["failures"] += 2 if critical else 1
		if int(target.tally["failures"]) >= 3:
			_die(target)
		elif target.next_death_save <= tick:
			target.next_death_save = tick + C.DEATH_SAVE_TICKS
		return
	match Rules.hero_damage_outcome(target.hp, target.max_hp, amount):
		"up":
			target.hp -= amount
		"dead":
			_die(target)
		"dying":
			target.hp = 0
			target.dying = true
			target.tally = {"successes": 0, "failures": 0}
			target.next_death_save = tick + C.DEATH_SAVE_TICKS
			target.fall_out()
			emit("down", {"actor": target.id})


func _die(actor: Actor) -> void:
	actor.set_dead()
	emit("death", {"actor": actor.id})


func _shove(actor: Actor, target_id: int, knock: bool) -> String:
	if actor.kind != "fighter":
		return "Умение воина"
	if tick < actor.attack_ready_at:
		return "Атака ещё не восстановилась"
	var target: Actor = actors.get(target_id)
	if target == null or target.is_hero() or not target.can_act() or not in_reach(actor, target.position, C.ACTOR_RADIUS) or not line_clear(actor.eye(), target.eye()):
		return "Нет цели рядом"
	actor.attack_ready_at = tick + C.SWORD_INTERVAL
	actor.channel_until = 0
	actor.face_towards(target.position)
	var use_strength := int(target.stats["str_save"]) >= int(target.stats["dex_save"])
	var bonus := int(target.stats["str_save" if use_strength else "dex_save"])
	var face := dice.roll(20)
	var saved := face + bonus >= 15
	emit("shove", {
		"actor": actor.id, "target": target.id, "face": face, "bonus": bonus, "dc": 15,
		"ability": "СИЛ" if use_strength else "ЛОВ", "saved": saved, "knock": knock,
	})
	if saved:
		return ""
	if knock:
		target.fall_out()
		target.stands_at = 0
	else:
		var away := Vector3(target.position.x - actor.position.x, 0, target.position.z - actor.position.z)
		if away.length() < 0.01:
			away = actor.forward()
		target.move_and_collide(away.normalized() * C.REACH) # stops at the first obstacle
		target.position.y = 0.0
	return ""


func _start_cut(actor: Actor) -> String:
	if actor.kind != "fighter":
		return "Нужен клинок в руке"
	if cargo != "intact":
		return "Верёвка уже порвана"
	if not in_reach(actor, C.ROPE_POINT, 0.2) or not line_clear(actor.eye(), C.ROPE_POINT):
		return "Подойдите к верёвке"
	if actor.channel_until <= tick:
		actor.channel_until = tick + C.CUT_TICKS
		actor.wish = Vector3.ZERO
		emit("cutting", {"actor": actor.id})
	return ""


func _break_by_force(actor: Actor) -> String:
	if cargo != "intact":
		return "Верёвка уже порвана"
	if not in_reach(actor, C.ROPE_POINT, 0.2) or not line_clear(actor.eye(), C.ROPE_POINT):
		return "Подойдите к верёвке"
	if tick < actor.attack_ready_at:
		return "Подождите"
	actor.attack_ready_at = tick + C.SWORD_INTERVAL
	var face := dice.roll(20)
	var bonus := int(actor.stats["athletics"])
	var success := face + bonus >= C.ROPE_BREAK_DC
	emit("check", {"actor": actor.id, "skill": "Сила (Атлетика)", "face": face, "bonus": bonus, "dc": C.ROPE_BREAK_DC, "success": success})
	if success:
		break_rope(str(actor.stats["name"]))
	return ""


func _hit_rope(actor: Actor, weapon: String, count: int, sides: int, bonus: int) -> void:
	var face := Rules.d20(dice, false, actor.kind == "wizard" and _hostile_adjacent(actor))
	var to_hit := int(actor.stats["attack"])
	var hit := Rules.attack_hits(face, to_hit, C.ROPE_AC)
	var data := {"actor": actor.id, "target": "rope", "weapon": weapon, "face": face, "bonus": to_hit, "ac": C.ROPE_AC, "hit": hit, "crit": face == 20}
	if hit:
		var rolled := Rules.damage(dice, count, sides, bonus, face == 20)
		data["faces"] = rolled["faces"]
		data["damage_bonus"] = bonus
		data["sides"] = sides
		data["damage"] = rolled["total"]
		rope_hp = maxi(0, rope_hp - int(rolled["total"]))
	emit("attack", data)
	if rope_hp == 0:
		break_rope(str(actor.stats["name"]))


## The single way the cargo starts falling, whoever caused it.
func break_rope(by: String) -> bool:
	if cargo != "intact":
		return false
	cargo = "released"
	rope_hp = 0
	cargo_hit_at = tick + C.CARGO_FALL_TICKS
	emit("rope_cut", {"by": by, "hit_at": cargo_hit_at})
	return true


func _cargo_impact() -> void:
	cargo = "landed"
	settle_at = tick + 15
	var rolled := Rules.damage(dice, 3, 6, 0, false)
	var full := int(rolled["total"])
	var victims: Array[Dictionary] = []
	var ids := actors.keys()
	ids.sort()
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if actor.dead or actor.flat_distance(C.CARGO_CENTER) > C.CARGO_RADIUS:
			continue
		var bonus := int(actor.stats["dex_save"])
		var face := 0
		var saved := false
		if actor.hp > 0: # the unconscious fail Dexterity saves automatically
			face = dice.roll(20)
			saved = face + bonus >= C.CARGO_SAVE_DC
		var amount := Rules.half(full) if saved else full
		hurt(actor, amount, false)
		victims.append({"actor": actor.id, "face": face, "bonus": bonus, "saved": saved, "damage": amount})
	emit("cargo_hit", {"faces": rolled["faces"], "total": full, "dc": C.CARGO_SAVE_DC, "victims": victims})


# --- monsters ----------------------------------------------------------------

func _nearest_hero_in_front(guard: Actor) -> Actor:
	var best: Actor = null
	for actor: Actor in actors.values():
		if actor.is_hero() and actor.can_act() and in_reach(guard, actor.position, C.ACTOR_RADIUS) and _in_front(guard, actor.position, 75.0):
			if best == null or guard.flat_distance(actor.position) < guard.flat_distance(best.position):
				best = actor
	return best


func start_swing(guard: Actor, target: Actor) -> void:
	if tick < guard.attack_ready_at or guard.windup_until > tick or guard.prone:
		return
	if target != null:
		guard.face_towards(target.position)
	guard.attack_ready_at = tick + C.GUARD_INTERVAL
	guard.windup_until = tick + C.GUARD_WINDUP
	guard.windup_target = target.id if target != null else 0
	emit("windup", {"actor": guard.id, "until": guard.windup_until})


func _resolve_swing(guard: Actor) -> void:
	guard.windup_until = 0
	var target: Actor = actors.get(guard.windup_target)
	if target == null or target.dead or not in_reach(guard, target.position, C.ACTOR_RADIUS) or not _in_front(guard, target.position, 60.0) or not line_clear(guard.eye(), target.eye()):
		emit("whiff", {"actor": guard.id})
		return
	if guard_attacks:
		_roll_attack(guard, target, "Удар стража", 1, 8, 3, false)


## An input gap: stand still until the next one arrives.
func idle(actor_id: int) -> void:
	var actor: Actor = actors.get(actor_id)
	if actor != null:
		actor.wish = Vector3.ZERO


func queue_effect(effect: Dictionary) -> void:
	_effects.append(effect)


func queued_effect(kind: String) -> bool:
	return _effects.any(func(effect: Dictionary) -> bool: return effect["effect"] == kind)


func _apply_effects() -> void:
	var queued := _effects
	_effects = []
	for effect in queued:
		var guard: Actor = actors[GUARD_ID]
		var hero: Actor = actors.get(effect["seat"])
		match effect["effect"]:
			"release_cargo":
				break_rope(str(effect["by"]))
			"prone_guard":
				guard.fall_out()
				guard.stands_at = 0
			"prone_hero":
				if hero != null and hero.can_act():
					hero.fall_out()
					hero.stands_at = 0
			"damage_guard":
				_effect_damage(guard)
			"damage_hero":
				if hero != null:
					_effect_damage(hero)
			"surrender":
				if not guard.dead:
					_finish("surrender")


func _effect_damage(target: Actor) -> void:
	var amount := dice.roll(6)
	emit("harm", {"actor": target.id, "damage": amount})
	hurt(target, amount, false)


# --- clock -------------------------------------------------------------------

func step() -> void:
	if paused or phase == "ended":
		return
	tick += 1
	var ids := actors.keys()
	ids.sort()
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if actor.stands_at > 0 and tick >= actor.stands_at and actor.can_act():
			actor.prone = false
			actor.stands_at = 0
		if actor.input_until < tick and (actor.is_hero() or guard_owner == "gm"):
			actor.wish = Vector3.ZERO
		if actor.channel_until > tick and actor.wish.length() > 0.1:
			actor.channel_until = 0
		actor.move_tick(tick)
	if phase != "running":
		return
	_apply_effects()
	if phase != "running":
		return

	var guard: Actor = actors[GUARD_ID]
	if guard.windup_until > 0 and tick >= guard.windup_until and guard.can_act():
		_resolve_swing(guard)
	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if not actor.buffered.is_empty() and tick >= actor.attack_ready_at and actor.can_act():
			var pending := actor.buffered
			actor.buffered = {}
			_attack_command(actor, pending)

	if cargo == "released" and tick > cargo_hit_at - C.CARGO_FALL_TICKS:
		cargo = "falling"
	if cargo == "falling" and tick >= cargo_hit_at:
		_cargo_impact()
	if settle_at > 0 and tick >= settle_at:
		settle_at = 0
		emit("settled", {})

	for actor_id: int in ids:
		var actor: Actor = actors[actor_id]
		if actor.channel_until > 0 and tick >= actor.channel_until:
			actor.channel_until = 0
			if actor.can_act() and in_reach(actor, C.ROPE_POINT, 0.2):
				break_rope(str(actor.stats["name"]))
		if actor.dying and tick >= actor.next_death_save:
			_death_save(actor)

	_check_outcome()
	if phase == "running" and guard_owner == "ai":
		guard_ai.think(self, guard, tick, guard_order == "hold", agent)


func _death_save(actor: Actor) -> void:
	var face := dice.roll(20)
	var outcome := Rules.death_save(actor.tally, face)
	actor.next_death_save = tick + C.DEATH_SAVE_TICKS
	emit("death_save", {"actor": actor.id, "face": face, "outcome": outcome, "successes": actor.tally["successes"], "failures": actor.tally["failures"]})
	match outcome:
		"revived":
			actor.hp = 1
			actor.dying = false
			actor.tally = {"successes": 0, "failures": 0}
		"stable":
			actor.dying = false
			actor.stable = true
			actor.tally = {"successes": 0, "failures": 0}
		"dead":
			_die(actor)


func _check_outcome() -> void:
	var guard: Actor = actors[GUARD_ID]
	if guard.dead and settle_at == 0 and cargo != "falling" and cargo != "released":
		_finish("victory")
		return
	var heroes := 0
	var hopeful := 0
	for actor: Actor in actors.values():
		if actor.is_hero():
			heroes += 1
			if actor.can_act() or actor.dying:
				hopeful += 1
	if heroes > 0 and hopeful == 0:
		_finish("defeat")


func _finish(outcome: String) -> void:
	phase = "ended"
	result = outcome
	emit("result", {"result": outcome})


# --- views -------------------------------------------------------------------

## Control version a participant has to quote with every input.
func ctl_for(for_master: bool) -> int:
	return ctrl_ver * 1000 + guard_ver if for_master else ctrl_ver

func snapshot(for_master: bool, seat: int = -1) -> Dictionary:
	var list: Array[Dictionary] = []
	var ids := actors.keys()
	ids.sort()
	for actor_id: int in ids:
		list.append((actors[actor_id] as Actor).state())
	var snap := {
		"epoch": epoch, "ctl": ctl_for(for_master), "tick": tick, "phase": phase, "paused": paused, "result": result,
		"cargo": cargo, "cargo_hit_at": cargo_hit_at, "actors": list,
	}
	if for_master: # secrets are filtered on the server, not hidden on the client
		snap["gm"] = {"owner": guard_owner, "order": guard_order, "intent": guard_ai.intent}
		snap["proposals"] = proposals.pending()
	elif seat > 0:
		var mine := proposals.latest_of(seat)
		if not mine.is_empty():
			snap["mine"] = {"text": mine["text"], "state": "open" if mine["state"] == "rolled" else mine["state"]}
	return snap
