class_name Pathfinder
extends RefCounted

## Deterministic priority-weighted A* over the corridor graph (§7.3
## CODE_PLAN.md), plus the per-archetype routing strategies of §10 PLAN.md.
##
## Rooms are nodes, corridors are edges. Entering a room adds `STEP_COST` minus
## that room's content priority, so heroes prefer baited monster rooms (+0.2) —
## including a Mimic's innate chest lure — and avoid monster rooms (-1). Empty
## and trap rooms share the -0.1 baseline:
## trap avoidance stays local and never reroutes the graph. Priorities are
## stored in tenths to keep A* integer and bit-for-bit deterministic.
##
## The strategy flips those weights: `seek` (fighters) makes monster rooms the
## cheapest entry, `random` (wizards) takes a seeded random walk, and `follow`
## (clerics) copies a party member's route in RaidSim. The default `avoid`
## strategy is the peasant/dwarf route and the plain graph query.
##
## Equal-cost routes resolve to the lowest room id, so the same board always
## yields the same path. Returns an empty array when the target is unreachable.

const NO_PATH: Array[int] = []

## Content priorities in tenths (PLAN.md §10). A living baited monster —
## item-baited or an innate Mimic — overrides the monster row: the lure is the
## routing signal, not the guard. Default/random heroes treat a guard as a mild
## lure (cost 10 vs 11 for an empty room) so a plain monster build actually
## fights the wave; only `avoid` heroes (Dwarf/Turtle Knight) still dodge guards,
## and `seek` (Fighter) treats any guard as a free-entry lure.
const PRIORITY_MONSTER: int = 0
const PRIORITY_AVOID_MONSTER: int = -4
const PRIORITY_EMPTY: int = -1
const PRIORITY_TRAP: int = -1
const PRIORITY_BAITED_MONSTER: int = 2
## Innate Mimic lure is intentionally stronger than a bait item.
const PRIORITY_INNATE_LURE: int = 8
const PRIORITY_SEEK_MONSTER: int = 10

## Base cost of entering a room, in tenths. Step cost = STEP_COST - priority.
const STEP_COST: int = 10
## Cheapest possible entry (an innate-lure room), used by the A* heuristic.
const MIN_STEP_COST: int = STEP_COST - PRIORITY_INNATE_LURE
## A random route may wander this many rooms past the shortest route before it
## finishes on the direct path, so a wizard takes a detour without stalling.
const RANDOM_DETOUR_ROOMS: int = 4


static func find_path(
	graph: DungeonGraph,
	from_id: int,
	to_id: int,
	blocked_edge: Vector2i = DungeonGraph.INVALID_EDGE,
	strategy: String = HeroState.STRATEGY_AVOID
) -> Array[int]:
	if graph == null:
		return NO_PATH.duplicate()
	var start: RoomState = graph.get_room(from_id)
	var goal: RoomState = graph.get_room(to_id)
	if start == null or goal == null:
		return NO_PATH.duplicate()
	if from_id == to_id:
		return [from_id]

	var min_cost: int = min_step_cost_for(strategy)
	var open: Array[int] = [from_id]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {from_id: 0}
	var f_score: Dictionary = {from_id: _heuristic(start, goal, min_cost)}

	while not open.is_empty():
		var current: int = _pop_lowest(open, f_score)
		if current == to_id:
			return _reconstruct(came_from, current)
		var current_g: int = int(g_score.get(current, 0))
		for next_id in graph.corridor_neighbors(current):
			if blocked_edge != DungeonGraph.INVALID_EDGE:
				var pair := Vector2i(mini(current, next_id), maxi(current, next_id))
				if pair == blocked_edge:
					continue
			var next_room: RoomState = graph.get_room(next_id)
			if next_room == null:
				continue
			var tentative_g: int = current_g + step_cost_for(next_room, strategy)
			if tentative_g >= int(g_score.get(next_id, 1 << 30)):
				continue
			came_from[next_id] = current
			g_score[next_id] = tentative_g
			f_score[next_id] = tentative_g + _heuristic(next_room, goal, min_cost)
			if not open.has(next_id):
				open.append(next_id)
	return NO_PATH.duplicate()


## Seeded random route from [param from_id] to [param to_id]: a random walk over
## corridor links that can still reach the goal, capped at the shortest route
## plus [constant RANDOM_DETOUR_ROOMS], then finished on the direct path. The
## wizard's §10 strategy. Falls back to the shortest route when [param rng] is
## null, the goal is adjacent, or no route exists.
static func find_random_path(
	graph: DungeonGraph,
	from_id: int,
	to_id: int,
	rng: RandomNumberGenerator,
	blocked_edge: Vector2i = DungeonGraph.INVALID_EDGE,
	strategy: String = HeroState.STRATEGY_RANDOM
) -> Array[int]:
	var shortest: Array[int] = find_path(graph, from_id, to_id, blocked_edge, strategy)
	if rng == null or shortest.size() <= 2:
		return shortest
	var budget: int = shortest.size() + RANDOM_DETOUR_ROOMS
	var path: Array[int] = [from_id]
	var current: int = from_id
	while current != to_id:
		# Stop wandering once even the direct finish would fill the detour budget.
		var remaining: Array[int] = find_path(
			graph, current, to_id, blocked_edge, strategy
		)
		if remaining.is_empty():
			return NO_PATH.duplicate()
		if path.size() - 1 + remaining.size() >= budget:
			break
		var options: Array[int] = []
		for next_id in graph.corridor_neighbors(current):
			if blocked_edge != DungeonGraph.INVALID_EDGE:
				var pair := Vector2i(mini(current, next_id), maxi(current, next_id))
				if pair == blocked_edge:
					continue
			if not _can_reach(graph, next_id, to_id, blocked_edge):
				continue
			options.append(next_id)
		if options.is_empty():
			break
		var previous: int = int(path[path.size() - 2]) if path.size() >= 2 else -1
		if previous >= 0 and options.size() > 1:
			var forward: Array[int] = []
			for option in options:
				if option != previous:
					forward.append(option)
			if not forward.is_empty():
				options = forward
		current = _pick_weighted_room(graph, options, strategy, rng)
		path.append(current)
	if current != to_id:
		var tail: Array[int] = find_path(
		graph, current, to_id, blocked_edge, strategy
	)
		if tail.is_empty():
			return NO_PATH.duplicate()
		for index in range(1, tail.size()):
			path.append(tail[index])
	return path


## Content priority for one room, in tenths (§10). A living baited monster —
## item-baited or an innate Mimic — overrides the guard row: the lure is the
## routing signal, not the guard. `avoid` heroes (Dwarf/Turtle Knight) still pay
## the bigger dodge penalty; everyone else treats a guard as a mild lure so
## baseline monsters actually see combat. A `seek` hero treats any living guard
## as a free-entry lure instead.
static func priority_for(
	room: RoomState, strategy: String = HeroState.STRATEGY_AVOID
) -> int:
	if room == null:
		return PRIORITY_EMPTY
	if strategy == HeroState.STRATEGY_SEEK:
		if room.has_living_monsters() or room.has_baited_monster():
			return PRIORITY_SEEK_MONSTER
		if room.has_trap():
			return PRIORITY_TRAP
		return PRIORITY_EMPTY
	if room.has_innate_lure_monster():
		return PRIORITY_INNATE_LURE
	if room.has_baited_monster():
		return PRIORITY_BAITED_MONSTER
	if room.has_living_monsters():
		if strategy == HeroState.STRATEGY_AVOID:
			return PRIORITY_AVOID_MONSTER
		return PRIORITY_MONSTER
	if room.has_trap():
		return PRIORITY_TRAP
	return PRIORITY_EMPTY


## Cost of entering [param room], in tenths. The start room is never charged.
static func step_cost_for(
	room: RoomState, strategy: String = HeroState.STRATEGY_AVOID
) -> int:
	return STEP_COST - priority_for(room, strategy)


## Cheapest entry for a strategy, used by the A* heuristic. A seeker can enter a
## monster room for free, so its heuristic collapses to plain Dijkstra.
static func min_step_cost_for(strategy: String = HeroState.STRATEGY_AVOID) -> int:
	if strategy == HeroState.STRATEGY_SEEK:
		return STEP_COST - PRIORITY_SEEK_MONSTER
	return MIN_STEP_COST


## Weighted room pick for random routes: lure rooms are strongly preferred but
## choice stays seeded/random.
static func _pick_weighted_room(
	graph: DungeonGraph,
	options: Array[int],
	strategy: String,
	rng: RandomNumberGenerator
) -> int:
	var total: int = 0
	var weights: Array[int] = []
	for option in options:
		var room: RoomState = graph.get_room(int(option)) if graph != null else null
		var weight: int = maxi(1, 2 + priority_for(room, strategy))
		# Extra pull so active Mimic lures feel unmistakable on random routes.
		if room != null and room.has_innate_lure_monster():
			weight += 12
		weights.append(weight)
		total += weight
	var roll: int = rng.randi_range(1, maxi(1, total))
	var running: int = 0
	for index in range(options.size()):
		running += int(weights[index])
		if roll <= running:
			return int(options[index])
	return int(options[options.size() - 1])


## True when [param from_id] can still reach [param to_id] over corridor links,
## respecting the one blocked edge. Keeps the random walk out of dead ends.
static func _can_reach(
	graph: DungeonGraph, from_id: int, to_id: int, blocked_edge: Vector2i
) -> bool:
	if from_id == to_id:
		return true
	var seen: Dictionary = {from_id: true}
	var queue: Array[int] = [from_id]
	while not queue.is_empty():
		var current: int = queue.pop_front()
		for next_id in graph.corridor_neighbors(current):
			if blocked_edge != DungeonGraph.INVALID_EDGE:
				var pair := Vector2i(mini(current, next_id), maxi(current, next_id))
				if pair == blocked_edge:
					continue
			if next_id == to_id:
				return true
			if seen.has(next_id):
				continue
			seen[next_id] = true
			queue.append(next_id)
	return false


## Manhattan room-grid distance times the cheapest entry cost. Admissible and
## consistent because no room costs less than the strategy's minimum.
static func _heuristic(room: RoomState, goal: RoomState, min_cost: int) -> int:
	return min_cost * (
		absi(room.cell.x - goal.cell.x) + absi(room.cell.y - goal.cell.y)
	)


## Removes and returns the open node with the lowest f-score; ties go to the
## lowest room id so paths stay deterministic.
static func _pop_lowest(open: Array[int], f_score: Dictionary) -> int:
	var best_index: int = 0
	var best_id: int = open[0]
	var best_f: int = int(f_score.get(best_id, 1 << 30))
	for index in range(1, open.size()):
		var candidate_id: int = open[index]
		var candidate_f: int = int(f_score.get(candidate_id, 1 << 30))
		if candidate_f < best_f or (candidate_f == best_f and candidate_id < best_id):
			best_index = index
			best_id = candidate_id
			best_f = candidate_f
	open.remove_at(best_index)
	return best_id


static func _reconstruct(came_from: Dictionary, current: int) -> Array[int]:
	var path: Array[int] = [current]
	while came_from.has(current):
		current = int(came_from[current])
		path.insert(0, current)
	return path
