class_name RunScoring
extends RefCounted

## Pure run-end scoring helpers (§11 PLAN.md).
##
## `GameState` uses the flat Souls award; `RunScoring` also exposes the rooms
## opened count the balance harness reports.

const WIN_REASON: String = "win"
const WIN_SOULS: int = 21


## Cleared levels for a run ending with [param reason]. A win counts the L20
## clear; any other outcome leaves the current level uncleared.
static func cleared_levels(level: int, reason: String) -> int:
	return level if reason == WIN_REASON else maxi(level - 1, 0)


## Rooms bought beyond the free starting top-row/right-column L.
static func rooms_opened(graph: DungeonGraph) -> int:
	if graph == null:
		return 0
	var unlocked: int = 0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.unlocked:
			unlocked += 1
	return maxi(0, unlocked - DungeonGraph.STARTING_ROOM_IDS.size())


## Flat Souls award: a win pays [constant WIN_SOULS]; any loss pays `level - 1`,
## floored at zero so a level-1 loss pays nothing. Rooms opened, heroes killed,
## and monsters fielded are still reported by the harness but no longer affect
## the payout.
static func souls_award(level: int, reason: String) -> int:
	if reason == WIN_REASON:
		return WIN_SOULS
	return maxi(level - 1, 0)
