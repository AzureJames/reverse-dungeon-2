class_name Pathfinder
extends RefCounted

## Deterministic priority-weighted A* over the corridor graph (§7.3
## CODE_PLAN.md).
##
## Rooms are nodes, corridors are edges. Entering a room adds `STEP_COST` minus
## that room's content priority, so heroes prefer baited monster rooms (+0.2)
## and avoid monster rooms (-1). Empty and trap rooms share the -0.1 baseline:
## trap avoidance stays local and never reroutes the graph. Priorities are
## stored in tenths to keep A* integer and bit-for-bit deterministic.
##
## Equal-cost routes resolve to the lowest room id, so the same board always
## yields the same path. Returns an empty array when the target is unreachable.

const NO_PATH: Array[int] = []

## Content priorities in tenths (PLAN.md §10): monster -1, nothing -0.1,
## trap -0.1, baited monster +0.2.
const PRIORITY_MONSTER: int = -10
const PRIORITY_EMPTY: int = -1
const PRIORITY_TRAP: int = -1
const PRIORITY_BAITED_MONSTER: int = 2

## Base cost of entering a room, in tenths. Step cost = STEP_COST - priority.
const STEP_COST: int = 10
## Cheapest possible entry (a baited monster room), used by the A* heuristic.
const MIN_STEP_COST: int = STEP_COST - PRIORITY_BAITED_MONSTER


static func find_path(
	graph: DungeonGraph,
	from_id: int,
	to_id: int,
	blocked_edge: Vector2i = DungeonGraph.INVALID_EDGE
) -> Array[int]:
	if graph == null:
		return NO_PATH.duplicate()
	var start: RoomState = graph.get_room(from_id)
	var goal: RoomState = graph.get_room(to_id)
	if start == null or goal == null:
		return NO_PATH.duplicate()
	if from_id == to_id:
		return [from_id]

	var open: Array[int] = [from_id]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {from_id: 0}
	var f_score: Dictionary = {from_id: _heuristic(start, goal)}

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
			var tentative_g: int = current_g + step_cost_for(next_room)
			if tentative_g >= int(g_score.get(next_id, 1 << 30)):
				continue
			came_from[next_id] = current
			g_score[next_id] = tentative_g
			f_score[next_id] = tentative_g + _heuristic(next_room, goal)
			if not open.has(next_id):
				open.append(next_id)
	return NO_PATH.duplicate()


## Content priority for one room, in tenths (§10). A living baited monster
## overrides the monster penalty: the lure is the routing signal, not the guard.
static func priority_for(room: RoomState) -> int:
	if room == null:
		return PRIORITY_EMPTY
	if room.has_baited_monster():
		return PRIORITY_BAITED_MONSTER
	if room.has_living_monsters():
		return PRIORITY_MONSTER
	if room.has_trap():
		return PRIORITY_TRAP
	return PRIORITY_EMPTY


## Cost of entering [param room], in tenths. The start room is never charged.
static func step_cost_for(room: RoomState) -> int:
	return STEP_COST - priority_for(room)


## Manhattan room-grid distance times the cheapest entry cost. Admissible and
## consistent because no room costs less than [constant MIN_STEP_COST].
static func _heuristic(room: RoomState, goal: RoomState) -> int:
	return MIN_STEP_COST * (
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
