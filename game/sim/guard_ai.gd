extends RefCounted
## Autonomous guard. Sees only what a clear line of sight gives it.

const C := preload("res://core/config.gd")
const Actor := preload("res://sim/actor.gd")

var target_id := 0
var held_since := 0
var intent := "ждёт"
var last_seen := Vector3.ZERO
var search_until := 0


func reset() -> void:
	target_id = 0
	intent = "ждёт"
	search_until = 0


## Choose a visible hero; keep the current one unless another is clearly better.
func choose_target(match_node: Node, guard: Actor, tick: int) -> void:
	var best: Actor = null
	var best_score := -INF
	var current_score := -INF
	for actor: Actor in match_node.actors.values():
		if not actor.is_hero() or not actor.can_act():
			continue
		if guard.flat_distance(actor.position) > C.GUARD_SIGHT or not match_node.line_clear(guard.eye(), actor.eye()):
			continue
		var score := -guard.flat_distance(actor.position)
		if actor.id == target_id:
			current_score = score
		if score > best_score:
			best_score = score
			best = actor
	if best == null:
		target_id = 0
		return
	if current_score != -INF:
		if tick - held_since < C.GUARD_KEEP_TARGET or best_score < current_score + maxf(0.3, absf(current_score) * 0.2):
			return
	if best.id != target_id:
		target_id = best.id
		held_since = tick


func think(match_node: Node, guard: Actor, tick: int, holding: bool, agent: NavigationAgent3D) -> void:
	guard.wish = Vector3.ZERO
	guard.running = false
	if not guard.can_act() or guard.windup_until > tick:
		return
	if tick % 6 == 0:
		choose_target(match_node, guard, tick)
	var target: Actor = match_node.actors.get(target_id)
	if target != null and (not target.can_act() or not match_node.line_clear(guard.eye(), target.eye())):
		target = null
		target_id = 0
	if guard.prone:
		intent = "поднимается"
		match_node.stand_up(guard)
		return
	var goal := Vector3.ZERO
	if target != null:
		last_seen = target.position
		search_until = tick + 4 * C.TPS
		guard.face_towards(target.position)
		if match_node.in_reach(guard, target.position, C.ACTOR_RADIUS):
			intent = "бьёт: %s" % target.stats["name"]
			if tick >= guard.attack_ready_at:
				match_node.start_swing(guard, target)
			return
		goal = target.position
		intent = "идёт к цели: %s" % target.stats["name"]
	elif tick < search_until:
		goal = last_seen
		intent = "проверяет, где видел героя"
	else:
		goal = C.SPAWN_GUARD
		intent = "возвращается на пост"
	if holding:
		intent = "стоит по приказу"
		return
	if guard.flat_distance(goal) < 0.4:
		if target == null:
			intent = "ждёт"
		return
	if agent.target_position.distance_to(goal) > 0.3:
		agent.target_position = goal
	var next := agent.get_next_path_position()
	var step := Vector3(next.x - guard.position.x, 0, next.z - guard.position.z)
	if step.length() > 0.05:
		guard.wish = step.normalized()
		if target == null:
			guard.face_towards(next)
