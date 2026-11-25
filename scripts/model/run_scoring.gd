class_name RunScoring
extends RefCounted

## Pure run-end scoring helpers (§11 PLAN.md).
##
## `GameState` and the balance harness both report the flagged Souls formula and
## the count of rooms opened beyond the free starting L, so the arithmetic lives
## here and neither layer re-implements it.

const WIN_REASON: String = "win"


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


## First-pass Souls award: cleared levels + opened rooms + kills + fielded
## monsters. Numbers are flagged for balance tuning; Souls buy options, not power.
static func souls_award(
	level: int,
	reason: String,
	graph: DungeonGraph,
	heroes_killed: int,
	monsters_fielded: int
) -> int:
	return (
		cleared_levels(level, reason)
		+ rooms_opened(graph)
		+ maxi(0, heroes_killed)
		+ maxi(0, monsters_fielded)
	)
