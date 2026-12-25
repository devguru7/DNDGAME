extends RefCounted
## Autonomous monster. Sees only what a clear line of sight gives it and never reads
## future dice, key presses or hidden positions.

const C := preload("res://core/config.gd")
const Map := preload("res://core/map.gd")
const Reach := preload("res://core/reach.gd")
const Rules := preload("res://core/rules.gd")
const Actor := preload("res://sim/actor.gd")
const Tempo := preload("res://sim/tempo.gd")
const Ailments := preload("res://sim/ailments.gd")
const Shelter := preload("res://sim/shelter.gd")
const Senses := preload("res://sim/senses.gd")

## A dog is a nuisance, its master is the danger; a bird is hardly worth a blow. In metres.
const NUISANCE := {"hound": 4.0, "familiar": 9.0, "steed": 2.0, "zombie": 1.0, "skeleton": 1.0}


var target_id := 0
var held_since := 0
var intent := "ждёт"
var last_seen := Vector3.ZERO
var search_until := 0
var home := Vector3.ZERO
var post := Vector3.INF # the lookout's claimed firing spot
var wave_at := 0
var guard_point := Vector3.ZERO
var retreat_to := Vector3.ZERO
var _searched: Dictionary = {} # hero id -> hide_serial already searched for
var lulled_until := 0 # the roll call was answered: nothing to worry about
var errand_until := 0 # sent away by a false order
var errand_to := Vector3.ZERO
var listens_until := 0 # the keeper thinks of its vow
var _shunned: Dictionary = {} # hero id -> until when a sanctuary keeps this monster off
# The new way of fighting, for sim/senses.gd.
var known: Dictionary = {} # hero id -> until when it is remembered where this one is, whichever way the eyes are turned
var pricked_until := 0 # stands and listens before it goes to look
var noticed_at := 0
var gaze := 0.0 # the side it watches on its post

var _path := PackedVector3Array()
var _path_goal := Vector3.INF
var _path_index := 0
var _repath_at := 0


func _score(match_node: Node, body: Actor, actor: Actor) -> float:
	var score := -body.flat_distance(actor.position) - absf(body.position.y - actor.position.y) * 2.0
	# In its second phase the keeper goes after whoever works at a mirror.
	if body.stats.has("mirror") and match_node.mission.phase2 and match_node.mission.near_mirror(actor):
		score += float(body.stats["mirror"])
	return score - float(NUISANCE.get(actor.kind, 0.0))


func take_order(match_node: Node, body: Actor, order: String) -> void:
	if order == "guard":
		guard_point = body.position
		home = body.position
		gaze = body.yaw
	elif order == "retreat":
		retreat_to = home
		var farthest := -INF
		for spot: Vector3 in Map.posts(body.position.y > 2.0):
			var nearest := INF
			for actor: Actor in match_node.actors.values():
				if actor.is_hero() and actor.in_fight():
					nearest = minf(nearest, actor.position.distance_to(spot))
			if nearest < INF and nearest > farthest:
				farthest = nearest
				retreat_to = spot


## A sanctuary has turned the blow away: somebody else, for a round.
func shun(hero: int, until: int) -> void:
	_shunned[hero] = until
	if target_id == hero:
		target_id = 0


func send_off(match_node: Node, body: Actor, to: Vector3, ticks: int) -> void:
	errand_to = to
	errand_until = match_node.tick + ticks
	target_id = 0
	search_until = 0
	body.windup_until = 0


## Pain ends every illusion.
func wake() -> void:
	lulled_until = 0
	errand_until = 0
	listens_until = 0


## How far this hero is noticed: by ear alone when the eyes do not help, and hardly at all
## by somebody who is busy with an errand or sure that everything is in order.
func _senses(body: Actor, hero: Actor, tick: int) -> float:
	return dulled(float(body.stats["sight"]) if Ailments.sees(body, hero) else C.EARSHOT, tick)


func dulled(far: float, tick: int) -> float:
	if errand_until > tick:
		return minf(far, C.ERRAND_SIGHT)
	return minf(far, C.LULL_SIGHT) if lulled_until > tick else far


## A hidden hero in the open is found by being close, by a sharp eye, or by one search.
func notice(match_node: Node, body: Actor, tick: int) -> void:
	for hero: Actor in match_node.actors.values():
		if not hero.is_hero() or hero.hidden == 0 or not hero.in_fight():
			continue
		var distance := body.flat_distance(hero.position)
		if not Senses.searches(match_node, body, hero) if Senses.leads(match_node) else distance > _senses(body, hero, tick) or not match_node.line_clear(body.eye(), hero.eye()):
			continue
		var sense := int(body.stats["perception"])
		var found := distance <= 2.0 or 10 + sense >= hero.hidden
		if not found and tick < search_until and distance <= 8.0 and _searched.get(hero.id, -1) != hero.hide_serial:
			_searched[hero.id] = hero.hide_serial
			var face := Rules.d20(match_node.dice, false, Ailments.weak(match_node, body, "wis"))
			found = face + sense - Ailments.burden(body) >= hero.hidden
			match_node.emit("search", {"actor": body.id, "face": face, "bonus": sense, "dc": hero.hidden, "success": found}, [])
		if found:
			hero.hidden = 0
			match_node.emit("found", {"actor": hero.id, "by": body.id})


## Whether this one is to be fought at all, seen or not.
func may_choose(match_node: Node, body: Actor, actor: Actor) -> bool:
	return not (actor.is_foe() or not actor.in_fight() or actor.hidden > 0 or actor.stray or actor.rider != 0 or Shelter.passed_over(match_node, actor) or Ailments.charmed_by(body, actor) or _shunned.get(actor.id, 0) > match_node.tick)


## Choose a visible hero; keep the current one unless another is clearly better. Returns all it could choose from.
func choose_target(match_node: Node, body: Actor, tick: int) -> Array[Actor]:
	var seen: Array[Actor] = []
	var best: Actor = null
	var best_score := -INF
	var current_score := -INF
	for actor: Actor in match_node.actors.values():
		if not may_choose(match_node, body, actor):
			continue
		if not Senses.finds(match_node, body, actor) if Senses.leads(match_node) else body.flat_distance(actor.position) > _senses(body, actor, tick) or not match_node.line_clear(body.eye(), actor.eye()):
			continue
		seen.append(actor)
		var score := _score(match_node, body, actor)
		if actor.id == target_id:
			current_score = score
		if score > best_score:
			best_score = score
			best = actor
	if best == null:
		target_id = 0
		return seen
	if current_score != -INF:
		if tick - held_since < C.GUARD_KEEP_TARGET or best_score < current_score + maxf(0.3, absf(current_score) * 0.2):
			return seen
	if best.id != target_id:
		target_id = best.id
		held_since = tick
	return seen


## Follows the navigation mesh. Height is ignored: the body finds its own floor.
func steer(match_node: Node, body: Actor, goal: Vector3, tick: int) -> void:
	if goal.distance_to(_path_goal) > 0.5 or tick >= _repath_at:
		_path = NavigationServer3D.map_get_path(match_node.get_world_3d().navigation_map, body.position, goal, true)
		_path_goal = goal
		_path_index = 0
		_repath_at = tick + 45
	while _path_index < _path.size() and body.flat_distance(_path[_path_index]) < 0.45:
		_path_index += 1
	var next := goal if _path_index >= _path.size() else _path[_path_index]
	var step := Vector3(next.x - body.position.x, 0, next.z - body.position.z)
	if step.length() > 0.05:
		body.wish = step.normalized()
		if target_id == 0:
			body.face_towards(next)


func think(match_node: Node, body: Actor, tick: int) -> void:
	body.wish = Vector3.ZERO
	body.running = false
	if not body.can_act() or body.windup_until > tick:
		return
	if body.flee_until > tick:
		intent = "бежит прочь"
		target_id = 0
		if body.flat_distance(body.flee_to) > 0.5:
			steer(match_node, body, body.flee_to, tick)
		else:
			body.flee_until = 0
		return
	if listens_until > tick:
		intent = "слушает и вспоминает"
		return
	if tick % 6 == body.id % 6:
		notice(match_node, body, tick)
		var idle := target_id == 0
		var seen := choose_target(match_node, body, tick)
		if Senses.leads(match_node) and errand_until <= tick:
			Senses.looked(match_node, body, seen, idle)
	var target: Actor = match_node.actors.get(target_id)
	if target != null and (not target.in_fight() or target.hidden > 0 or target.stray or Shelter.passed_over(match_node, target) or Ailments.charmed_by(body, target) or not match_node.line_clear(body.eye(), target.eye())):
		target = null
		target_id = 0
	if body.prone:
		intent = "поднимается"
		match_node.stand_up(body)
		return
	# Out of the fire, the web or the swarm, unless there is somebody to hit right here.
	if not body.under("still") and (target == null or body.kind == "lookout" or not Reach.within(body.position, target.position, target.radius)):
		var way: Vector3 = match_node.Grimoire.way_out(match_node, body.position)
		if way.is_finite() and body.order != "hold":
			intent = "выбирается из-под заклинания"
			steer(match_node, body, way, tick)
			return
	if target != null:
		last_seen = target.position
		search_until = tick + int(body.stats["memory"])
		body.face_towards(target.position)
		errand_until = 0
	elif errand_until > tick:
		intent = "ушёл по ложному приказу"
		_walk(match_node, body, errand_to, tick, true)
		return
	var persuaded := Ailments.spellbound(body, "suggestion")
	if body.order == "retreat" or persuaded:
		intent = "отступает по приказу" if not persuaded else "уходит: так ему внушили"
		target_id = 0
		if body.flat_distance(retreat_to) > 0.5:
			steer(match_node, body, retreat_to, tick)
		return
	# A dreaming colleague is worth an action, unless a hero stands closer.
	var dreamer: Actor = match_node.Bard.dreamer_beside(match_node, body, 6.0)
	if dreamer != null and (target == null or body.flat_distance(target.position) > body.flat_distance(dreamer.position)):
		intent = "будит: %s" % dreamer.stats["name"]
		if not Reach.within(body.position, dreamer.position, dreamer.radius):
			_walk(match_node, body, dreamer.position, tick, false)
		elif Tempo.main_ready(match_node, body):
			match_node.Bard.shake(match_node, body, dreamer)
		return
	if target == null and pricked_until > tick:
		intent = "прислушивается"
		Senses.stands(match_node, body)
		return
	match body.kind:
		"lookout":
			_lookout(match_node, body, target, tick)
		"keeper":
			_keeper(match_node, body, target, tick)
		_:
			_guard(match_node, body, target, tick)
	if target == null and body.wish == Vector3.ZERO and Senses.leads(match_node):
		Senses.stands(match_node, body)


## Whether it begins its ordinary blow from here.
static func in_range(body: Actor, target: Actor) -> bool:
	var move := body.move("attack")
	var distance := body.flat_distance(target.position)
	if move.has("decide"):
		return distance >= move["decide"][0] and distance <= move["decide"][1]
	return distance <= float(move["length"]) + target.radius


func _guard(match_node: Node, body: Actor, target: Actor, tick: int) -> void:
	var goal := home
	if target != null:
		if in_range(body, target):
			intent = "бьёт: %s" % target.stats["name"]
			if Tempo.main_ready(match_node, body):
				match_node.Threats.start_swing(match_node, body, target)
			return
		goal = target.position
		intent = "идёт к цели: %s" % target.stats["name"]
	elif tick < search_until:
		goal = last_seen
		intent = "проверяет, где видел героя"
	else:
		intent = "возвращается на пост"
	_walk(match_node, body, goal, tick, target == null)


func _walk(match_node: Node, body: Actor, goal: Vector3, tick: int, idle_there: bool) -> void:
	if body.order == "hold":
		intent = "стоит по приказу"
		return
	if body.under("still"):
		intent = "не может сойти с места"
		if match_node.Druid.struggle(match_node, body) == "":
			intent = "рвёт корни"
		return
	for point in body.fears:
		if body.position.distance_to(goal) > 0.6 and Vector2(goal.x - point.x, goal.z - point.z).length() < body.flat_distance(point) - 0.3:
			intent = "боится подойти"
			return
	if body.order == "guard" and goal.distance_to(guard_point) > 6.0:
		goal = guard_point
		intent = "держит точку по приказу"
	if body.flat_distance(goal) < 0.4:
		if idle_there:
			intent = "ждёт"
		return
	steer(match_node, body, goal, tick)


## A spot with a view of the focus, about as far as this shooter likes, not already taken by a colleague.
func choose_post(match_node: Node, body: Actor, focus: Vector3) -> Vector3:
	var best := body.position
	var best_score := -INF
	var liked: float = body.move("attack")["stand"][0]
	for spot: Vector3 in Map.posts(body.position.y > 2.0):
		if not match_node.line_clear(spot + Vector3(0, 1.5, 0), focus + Vector3(0, 1.5, 0)) or match_node.Threats.post_taken(match_node, body.id, spot) or match_node.Grimoire.harmful(match_node, spot):
			continue
		var distance := Vector2(spot.x - focus.x, spot.z - focus.z).length()
		var score := -absf(distance - liked) - body.flat_distance(spot) * 0.3
		if score > best_score:
			best_score = score
			best = spot
	return best


func _lookout(match_node: Node, body: Actor, target: Actor, tick: int) -> void:
	if target != null:
		var distance := body.flat_distance(target.position)
		var move := body.move("attack")
		if in_range(body, target) and Tempo.main_ready(match_node, body):
			intent = "целится: %s" % target.stats["name"]
			post = body.position
			match_node.Threats.start_aim(match_node, body, target)
			return
		if distance < move["decide"][0] or distance > move["stand"][1]:
			if not post.is_finite() or body.flat_distance(post) < 0.5 or tick % 30 == 0:
				post = choose_post(match_node, body, target.position)
			intent = "меняет позицию"
			_walk(match_node, body, post, tick, false)
			return
		intent = "выжидает выстрел"
	elif tick < search_until:
		if not post.is_finite() or tick % 30 == 0:
			post = choose_post(match_node, body, last_seen)
		intent = "ищет прострел"
		_walk(match_node, body, post, tick, false)
	else:
		post = Vector3.INF
		intent = "возвращается на пост"
		_walk(match_node, body, home, tick, true)


func _keeper(match_node: Node, body: Actor, target: Actor, tick: int) -> void:
	if match_node.Threats.hazard_of(match_node, body.id, "wave"):
		intent = "поднимает волну"
		return
	if target == null:
		intent = "ищет героев"
		_walk(match_node, body, last_seen if tick < search_until else home, tick, true)
		return
	if tick >= wave_at and match_node.mission.wave_allowed(tick):
		wave_at = tick + int(body.move("wave")["every"])
		intent = "поднимает волну"
		match_node.Threats.start_wave(match_node, body, target.position - body.position, target.id)
		return
	if in_range(body, target) and Reach.level(body.position.y, target.position.y):
		intent = "замахивается якорем: %s" % target.stats["name"]
		if Tempo.main_ready(match_node, body):
			match_node.Threats.start_swing(match_node, body, target)
		return
	intent = "идёт к цели: %s" % target.stats["name"]
	_walk(match_node, body, target.position, tick, false)
