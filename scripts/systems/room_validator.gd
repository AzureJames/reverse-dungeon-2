class_name RoomValidator
extends RefCounted

## The single owner of board invariants (§4.1 PLAN.md, §6 CODE_PLAN.md).
##
## Methods return an empty string when the action is legal, otherwise a
## player-facing reason. BuildSystem calls these before every purchase, so the
## UI never decides legality itself.
##
## M0 covers the board-level rules (starting layout, corridor adjacency, fixed
## rooms, 12-room cap, hoard reachability). M2 adds room contents: <=4 monsters
## XOR exactly 1 trap, and no placeable content in the fixed rooms.

const MESSAGE_NO_BOARD: String = "The board is not ready."
const CONTENT_MONSTER: String = "monster"
const CONTENT_TRAP: String = "trap"
## Monster slots per room. Raised from 2 by directive; traps still take the
## room's only trap slot, so the XOR rule is unchanged.
const MONSTER_CAP: int = 4


## Empty string when the corridor across the [param room_a]-[param room_b] gap
## can be bought. The edge must be an orthogonal lattice link with no corridor
## yet, and at least one endpoint must already be open; the other endpoint (when
## sealed) unlocks on purchase. Two open endpoints buy a routing shortcut.
static func corridor_error(graph: DungeonGraph, room_a: int, room_b: int) -> String:
	if graph == null:
		return MESSAGE_NO_BOARD
	var a: RoomState = graph.get_room(room_a)
	if a == null:
		return "There is no room %d." % room_a
	var b: RoomState = graph.get_room(room_b)
	if b == null:
		return "There is no room %d." % room_b
	if room_a == room_b:
		return "Pick two different rooms."
	if not graph.are_adjacent(room_a, room_b):
		return "%s and %s are not adjacent." % [a.display_name(), b.display_name()]
	if graph.has_corridor(room_a, room_b):
		return "A corridor already links %s and %s." % [
			a.display_name(), b.display_name()
		]
	if not a.unlocked and not b.unlocked:
		return "Neither %s nor %s is open. Connect one of them first." % [
			a.display_name(), b.display_name()
		]
	return ""


## Empty string when [param content] can be placed in [param room_id].
## Content is [constant CONTENT_MONSTER] or [constant CONTENT_TRAP].
static func content_error(graph: DungeonGraph, room_id: int, content: String) -> String:
	if graph == null:
		return MESSAGE_NO_BOARD
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return "There is no room %d." % room_id
	if not room.unlocked:
		return "Buy a corridor to %s first." % room.display_name()
	if room.is_fixed():
		return "%s cannot hold monsters or traps." % room.display_name()
	if content == CONTENT_TRAP:
		if room.has_trap():
			return "%s already holds a trap." % room.display_name()
		if not room.monsters.is_empty():
			return "%s already holds monsters." % room.display_name()
		return ""
	if content != CONTENT_MONSTER:
		return "Unknown room content '%s'." % content
	if room.has_trap():
		return "%s already holds a trap." % room.display_name()
	if room.monsters.size() >= MONSTER_CAP:
		return "%s already holds %d monsters." % [room.display_name(), MONSTER_CAP]
	return ""


## Whole-board sanity check. Expected to be empty at every build step.
static func board_errors(graph: DungeonGraph) -> PackedStringArray:
	var errors := PackedStringArray()
	if graph == null:
		errors.append("The board is missing.")
		return errors
	if graph.rooms.size() != DungeonGraph.ROOM_COUNT:
		errors.append("Board has %d rooms, expected %d." % [
			graph.rooms.size(), DungeonGraph.ROOM_COUNT
		])
	var entrance: RoomState = graph.get_room(DungeonGraph.ENTRANCE_ID)
	if entrance == null or entrance.kind != RoomState.Kind.ENTRANCE:
		errors.append("Board has no entrance at room %d." % DungeonGraph.ENTRANCE_ID)
	elif not entrance.unlocked:
		errors.append("Entrance must start open.")
	var hoard: RoomState = graph.get_room(DungeonGraph.HOARD_ID)
	if hoard == null or hoard.kind != RoomState.Kind.HOARD:
		errors.append("Board has no hoard at room %d." % DungeonGraph.HOARD_ID)
	for room_id in DungeonGraph.STARTING_ROOM_IDS:
		var starting_room: RoomState = graph.get_room(room_id)
		if starting_room == null:
			errors.append("Starting room %d is missing." % room_id)
		elif not starting_room.unlocked:
			errors.append("Starting room %d must be open." % room_id)
	for edge in DungeonGraph.STARTING_CORRIDORS:
		if not graph.has_corridor(edge.x, edge.y):
			errors.append("Starting corridor %d-%d is missing." % [edge.x, edge.y])
	if not graph.is_reachable(DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID):
		errors.append("Hoard is not reachable from the entrance.")
	var seen: Dictionary = {}
	for edge in graph.corridors:
		if seen.has(edge):
			errors.append("Duplicate corridor %d-%d." % [edge.x, edge.y])
		seen[edge] = true
		if not graph.are_adjacent(edge.x, edge.y):
			errors.append("Corridor %d-%d does not join adjacent rooms." % [edge.x, edge.y])
	_append_content_errors(graph, errors)
	return errors


## Room-content invariants: fixed rooms stay empty, locked rooms hold nothing,
## and every room is either <=4 monsters OR one trap, never both.
static func _append_content_errors(graph: DungeonGraph, errors: PackedStringArray) -> void:
	var seen_units: Dictionary = {}
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		if room.monsters.size() > MONSTER_CAP:
			errors.append("%s holds %d monsters (cap %d)." % [
				room.display_name(), room.monsters.size(), MONSTER_CAP
			])
		if not room.monsters.is_empty() and room.has_trap():
			errors.append("%s holds both monsters and a trap." % room.display_name())
		if room.trap != null:
			if room.trap.def == null or room.trap.def_id.is_empty():
				errors.append("%s holds a trap without a definition." % room.display_name())
			if room.trap.room_id != room.id:
				errors.append("%s holds a trap assigned to room %d." % [
					room.display_name(), room.trap.room_id
				])
		if room.is_fixed() and not room.is_content_empty():
			errors.append("%s is fixed and cannot hold content." % room.display_name())
		if not room.unlocked and not room.is_content_empty():
			errors.append("%s is sealed but holds content." % room.display_name())
		for monster in room.monsters:
			if monster == null:
				errors.append("%s has an empty monster slot." % room.display_name())
				continue
			if monster.room_id != room.id:
				errors.append("%s holds a monster assigned to room %d." % [
					room.display_name(), monster.room_id
				])
			if seen_units.has(monster.instance_id):
				errors.append("Duplicate monster instance %d." % monster.instance_id)
			seen_units[monster.instance_id] = true
