class_name RoomValidator
extends RefCounted

## The single owner of board invariants (§4.1 PLAN.md, §6 CODE_PLAN.md).
##
## Methods return an empty string when the action is legal, otherwise a
## player-facing reason. BuildSystem calls these before every purchase, so the
## UI never decides legality itself.
##
## M0 covers the board-level rules (starting layout, corridor adjacency, fixed
## rooms, 12-room cap, hoard reachability). M2 adds room contents: <=4 monster
## slots XOR exactly 1 trap, and no placeable content in the fixed rooms. M5
## eggs use the same four monster slots as guards.

const MESSAGE_NO_BOARD: String = "The board is not ready."
const MESSAGE_NO_KEY_ROOM: String = "No room on the entrance side can hold the key."
const CONTENT_MONSTER: String = "monster"
const CONTENT_TRAP: String = "trap"
const CONTENT_EGG: String = "egg"
## Monster slots per room. Raised from 2 by directive; traps still take the
## room's only trap slot, so the XOR rule is unchanged.
const MONSTER_CAP: int = 4
## Undetectable (`stealth+`) traps per dungeon. Raised from 1 to 2 by directive.
const STEALTH_TRAP_CAP: int = 2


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


## Empty string when the corridor between [param room_a] and [param room_b] can
## be sold during BUILD. A corridor carrying the one locked door cannot be sold
## until its lock is sold first. Removing the link must leave the Entrance on a
## path to the Hoard; when a lock exists, the Key Room must also stay reachable
## without crossing the door.
static func corridor_sale_error(graph: DungeonGraph, room_a: int, room_b: int) -> String:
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
	if not graph.has_corridor(room_a, room_b):
		return "No corridor links %s and %s." % [a.display_name(), b.display_name()]
	if graph.is_lock_edge(room_a, room_b):
		return "Sell the locked door's lock before selling its corridor."
	var edge := Vector2i(mini(room_a, room_b), maxi(room_a, room_b))
	var blocked: Array[Vector2i] = [edge]
	if not _reachable_without_edges(
		graph, DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID, blocked
	):
		return "That corridor is the only path to the Hoard."
	if graph.has_lock() and graph.key_room_id >= 0:
		var key_blocked: Array[Vector2i] = [edge, graph.lock_edge]
		if not _reachable_without_edges(
			graph, DungeonGraph.ENTRANCE_ID, graph.key_room_id, key_blocked
		):
			return "That corridor is the only path to the Key Room."
	return ""


## Empty string when the corridor between [param room_a] and [param room_b] can
## carry the run's one lock. The door must sit on an already-built corridor, the
## run must not already have a lock, and a legal Key Room must be placeable on
## the entrance side. The player then clicks that room for the key (§4.1).
static func lock_error(graph: DungeonGraph, room_a: int, room_b: int) -> String:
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
	if graph.has_lock():
		return "The dungeon already has its one lock."
	if not graph.has_corridor(room_a, room_b):
		return "Buy the corridor between %s and %s first." % [
			a.display_name(), b.display_name()
		]
	if key_room_for_lock(graph, room_a, room_b) < 0:
		return MESSAGE_NO_KEY_ROOM
	return ""


## Chooses the Key Room for a candidate lock: the eligible unlocked, non-fixed
## room nearest the entrance on the entrance side without crossing the door
## (fewest corridor hops, ties to the lowest room id). That is farthest from the
## lock, so the key run re-walks every room before the door. The key is a free
## marker, so a crowded room or a trap room can still hold it. Returns -1 when
## none is legal.
static func key_room_for_lock(graph: DungeonGraph, room_a: int, room_b: int) -> int:
	if graph == null or not graph.are_adjacent(room_a, room_b):
		return -1
	var distances: Dictionary = _entrance_hops_without_edge(
		graph, Vector2i(mini(room_a, room_b), maxi(room_a, room_b))
	)
	var best_id: int = -1
	var best_hops: int = 1 << 30
	for room_id in distances:
		if int(room_id) == DungeonGraph.ENTRANCE_ID:
			continue
		if not is_key_room_candidate(graph.get_room(int(room_id))):
			continue
		var hops: int = int(distances[room_id])
		if hops < best_hops or (hops == best_hops and int(room_id) < best_id):
			best_hops = hops
			best_id = int(room_id)
	return best_id


## Empty string when [param room_id] can hold the key for a lock on
## [param room_a]-[param room_b]. The room must be open, non-fixed, and reachable
## from the Entrance without crossing that lock, so the hero's key run stays on
## the entrance side. Contents never matter: the key is a free marker (§4.1).
static func key_room_error(
	graph: DungeonGraph, room_a: int, room_b: int, room_id: int
) -> String:
	if graph == null:
		return MESSAGE_NO_BOARD
	if not graph.are_adjacent(room_a, room_b):
		var a: RoomState = graph.get_room(room_a)
		var b: RoomState = graph.get_room(room_b)
		if a == null or b == null:
			return "There is no room there."
		return "%s and %s are not adjacent." % [a.display_name(), b.display_name()]
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return "There is no room %d." % room_id
	if not room.unlocked:
		return "Open that room before hiding the key."
	if room.is_fixed():
		return "The key cannot go in the Entrance or Hoard."
	var distances: Dictionary = _entrance_hops_without_edge(
		graph, Vector2i(mini(room_a, room_b), maxi(room_a, room_b))
	)
	if not distances.has(room_id):
		return "The key room must stay on the entrance side of the lock."
	return ""


## True when a room can hold the key: open and normal. Contents never matter;
## the key does not use a monster or trap slot.
static func is_key_room_candidate(room: RoomState) -> bool:
	return room != null and room.unlocked and not room.is_fixed()


## Corridor-hop distance from the entrance to every room reachable without
## crossing [param edge]. Used to keep the Key Room on the entrance side.
static func _entrance_hops_without_edge(
	graph: DungeonGraph, edge: Vector2i
) -> Dictionary:
	var distances: Dictionary = {DungeonGraph.ENTRANCE_ID: 0}
	var frontier: Array[int] = [DungeonGraph.ENTRANCE_ID]
	var head: int = 0
	while head < frontier.size():
		var current: int = frontier[head]
		head += 1
		for next_id in graph.corridor_neighbors(current):
			var pair := Vector2i(mini(current, next_id), maxi(current, next_id))
			if pair == edge or distances.has(next_id):
				continue
			distances[next_id] = int(distances[current]) + 1
			frontier.append(next_id)
	return distances


## True when [param to_id] is reachable from [param from_id] while every edge in
## [param blocked] is treated as missing.
static func _reachable_without_edges(
	graph: DungeonGraph,
	from_id: int,
	to_id: int,
	blocked: Array[Vector2i]
) -> bool:
	if from_id == to_id:
		return true
	var seen: Dictionary = {from_id: true}
	var frontier: Array[int] = [from_id]
	var head: int = 0
	while head < frontier.size():
		var current: int = frontier[head]
		head += 1
		for next_id in graph.corridor_neighbors(current):
			var pair := Vector2i(mini(current, next_id), maxi(current, next_id))
			if blocked.has(pair) or seen.has(next_id):
				continue
			if next_id == to_id:
				return true
			seen[next_id] = true
			frontier.append(next_id)
	return false


## Empty string when [param room_id] has at least one built corridor. A room can
## stay unlocked after its last corridor is sold, but an isolated room has no way
## for heroes to reach its contents, so it cannot take new content or items.
static func connection_error(graph: DungeonGraph, room_id: int) -> String:
	if graph == null:
		return MESSAGE_NO_BOARD
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return "There is no room %d." % room_id
	if graph.corridor_neighbors(room_id).is_empty():
		return "Buy a corridor to %s first." % room.display_name()
	return ""


## Empty string when [param content] can be placed in [param room_id].
## Content is [constant CONTENT_MONSTER], [constant CONTENT_EGG], or
## [constant CONTENT_TRAP]. Guards and eggs share the four monster slots.
static func content_error(graph: DungeonGraph, room_id: int, content: String) -> String:
	if graph == null:
		return MESSAGE_NO_BOARD
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return "There is no room %d." % room_id
	if not room.unlocked:
		return "Buy a corridor to %s first." % room.display_name()
	if room.is_fixed():
		return "%s cannot hold monsters, eggs, or traps." % room.display_name()
	var link_error: String = connection_error(graph, room_id)
	if not link_error.is_empty():
		return link_error
	if content == CONTENT_TRAP:
		if room.has_trap():
			return "%s already holds a trap." % room.display_name()
		if not room.monsters.is_empty():
			return "%s already holds monsters." % room.display_name()
		if not room.eggs.is_empty():
			return "%s already holds eggs." % room.display_name()
		return ""
	if content != CONTENT_MONSTER and content != CONTENT_EGG:
		return "Unknown room content '%s'." % content
	if room.has_trap():
		return "%s already holds a trap." % room.display_name()
	if room.content_slot_count() >= MONSTER_CAP:
		return "%s already holds %d monster slots." % [
			room.display_name(), MONSTER_CAP
		]
	return ""


## Empty string when another undetectable (`stealth+`) trap may be placed. The
## premium flag is capped per dungeon (§9, §16.1 PLAN.md); every other trap row
## stays uncapped. Ordinary traps return an empty string immediately.
static func stealth_trap_error(graph: DungeonGraph, def: TrapDef) -> String:
	if graph == null or def == null or not def.undetectable:
		return ""
	var stealth_traps: int = 0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null or room.trap == null or room.trap.def == null:
			continue
		if room.trap.def.undetectable:
			stealth_traps += 1
	if stealth_traps >= STEALTH_TRAP_CAP:
		return "Only %d undetectable traps can guard the dungeon." % STEALTH_TRAP_CAP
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
	# Starting corridors are sellable like any other link; only the rooms are
	# permanent. Reachability below keeps a sale from cutting the Hoard off.
	if not graph.is_reachable(DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID):
		errors.append("Hoard is not reachable from the entrance.")
	_append_lock_errors(graph, errors)
	var seen: Dictionary = {}
	for edge in graph.corridors:
		if seen.has(edge):
			errors.append("Duplicate corridor %d-%d." % [edge.x, edge.y])
		seen[edge] = true
		if not graph.are_adjacent(edge.x, edge.y):
			errors.append("Corridor %d-%d does not join adjacent rooms." % [edge.x, edge.y])
	_append_content_errors(graph, errors)
	return errors


## Lock invariants: at most one door, on a built corridor, with one lawful Key
## Room on the entrance side (§4.1). No lock fields set means no mechanic.
static func _append_lock_errors(graph: DungeonGraph, errors: PackedStringArray) -> void:
	if not graph.has_lock():
		if graph.key_room_id >= 0:
			errors.append("A Key Room exists without a lock.")
		return
	if graph.key_room_id < 0:
		errors.append("The lock has no Key Room.")
		return
	if not graph.are_adjacent(graph.lock_edge.x, graph.lock_edge.y):
		errors.append("The lock is not on an adjacent-room gap.")
	if not graph.has_corridor(graph.lock_edge.x, graph.lock_edge.y):
		errors.append("The lock is not on a built corridor.")
	var key_room: RoomState = graph.get_room(graph.key_room_id)
	if key_room == null:
		errors.append("The Key Room %d is missing." % graph.key_room_id)
		return
	if not key_room.unlocked:
		errors.append("The Key Room is sealed.")
	if key_room.is_fixed():
		errors.append("The Key Room cannot be the entrance or hoard.")
	var distances: Dictionary = _entrance_hops_without_edge(graph, graph.lock_edge)
	if not distances.has(graph.key_room_id):
		errors.append("The Key Room is not reachable without crossing the lock.")


## Room-content invariants: fixed rooms stay empty, locked rooms hold nothing,
## and every room is either <=4 monster slots (guards + eggs) OR one trap. The
## Key Room follows the same content rules; the key itself takes no slot.
static func _append_content_errors(graph: DungeonGraph, errors: PackedStringArray) -> void:
	var seen_units: Dictionary = {}
	var seen_eggs: Dictionary = {}
	var stealth_traps: int = 0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		if room.content_slot_count() > MONSTER_CAP:
			errors.append("%s holds %d monster slots (cap %d)." % [
				room.display_name(), room.content_slot_count(), MONSTER_CAP
			])
		if room.content_slot_count() > 0 and room.has_trap():
			errors.append("%s holds both monster slots and a trap." % room.display_name())
		if room.trap != null:
			if room.trap.def == null or room.trap.def_id.is_empty():
				errors.append("%s holds a trap without a definition." % room.display_name())
			if room.trap.room_id != room.id:
				errors.append("%s holds a trap assigned to room %d." % [
					room.display_name(), room.trap.room_id
				])
			if room.trap.def != null and room.trap.def.undetectable:
				stealth_traps += 1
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
		for egg in room.eggs:
			if egg == null:
				errors.append("%s has an empty egg slot." % room.display_name())
				continue
			if egg.def == null or egg.def.monster_id.is_empty():
				errors.append("%s holds an egg without a definition." % room.display_name())
			if egg.room_id != room.id:
				errors.append("%s holds an egg assigned to room %d." % [
					room.display_name(), egg.room_id
				])
			if egg.raids_left <= 0:
				errors.append("%s holds a hatched egg." % room.display_name())
			if seen_eggs.has(egg.instance_id):
				errors.append("Duplicate egg instance %d." % egg.instance_id)
			seen_eggs[egg.instance_id] = true
	if stealth_traps > STEALTH_TRAP_CAP:
		errors.append("Dungeon holds %d undetectable traps (cap %d)." % [
			stealth_traps, STEALTH_TRAP_CAP
		])
