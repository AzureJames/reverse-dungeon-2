class_name DungeonGraph
extends RefCounted

## The fixed 16-room board decoded from `dungeon.tscn` (A13.1 PLAN.md).
##
## Rooms sit in a 4-column x 4-row lattice. The void gaps between them are
## where purchased corridors sit; every room is orthogonally adjacent to its
## lattice neighbours. Room ids are `row * COLUMNS + column`, sorted left to
## right, top to bottom: 0 is the Entrance, 15 is the Hoard. The starting
## layout opens a free zigzag stair-step from Entrance to Hoard (right, down,
## right, down, right, down); the other nine rooms wait for purchased corridors.

const TILE_SIZE: int = 16
const COLUMNS: int = 4
const ROWS: int = 4
const ROOM_SIZE: Vector2i = Vector2i(9, 6)
const ROOM_ORIGIN: Vector2i = Vector2i(7, 8)
const ROOM_STEP: Vector2i = Vector2i(11, 7)
const ROOM_COUNT: int = COLUMNS * ROWS
const ENTRANCE_ID: int = 0
const HOARD_ID: int = 15
const INVALID_EDGE: Vector2i = Vector2i(-1, -1)

## Starting layout: a free zigzag stair-step from Entrance to Hoard, starting
## one room right then alternating down/right. The path runs Entrance -> Hoard.
const STARTING_ROOM_IDS: Array[int] = [0, 1, 5, 6, 10, 11, 15]
const STARTING_CORRIDORS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(1, 5), Vector2i(5, 6), Vector2i(6, 10), Vector2i(10, 11), Vector2i(11, 15)
]

## Room id -> [RoomState].
var rooms: Dictionary = {}

## Links (starting L + purchased), stored as sorted (low id, high id) pairs.
var corridors: Array[Vector2i] = []

## The one lock/key pair for the run (Â§4.1). [member lock_edge] is the corridor
## carrying the locked door; [member key_room_id] is the room where the key
## waits. The lock is closed at the start of every raid and stays open for the
## rest of that raid once picked or keyed. [member key_taken] flips true when a
## hero physically grabs the key, so the Key Room marker can hide for that raid.
var lock_edge: Vector2i = INVALID_EDGE
var key_room_id: int = -1
var lock_open: bool = false
var key_taken: bool = false


func _init() -> void:
	for row in ROWS:
		for column in COLUMNS:
			var id: int = row * COLUMNS + column
			var kind: int = RoomState.Kind.NORMAL
			if id == ENTRANCE_ID:
				kind = RoomState.Kind.ENTRANCE
			elif id == HOARD_ID:
				kind = RoomState.Kind.HOARD
			var offset: Vector2i = Vector2i(column, row) * ROOM_STEP
			var tile_rect := Rect2i(ROOM_ORIGIN + offset, ROOM_SIZE)
			var room := RoomState.new(id, Vector2i(column, row), tile_rect, kind)
			rooms[id] = room
	# Room slots exist from the start; the starting L is open + connected.
	for room_id in STARTING_ROOM_IDS:
		var starting_room: RoomState = get_room(room_id)
		if starting_room == null:
			push_error("DungeonGraph: starting room %d is missing." % room_id)
			continue
		starting_room.unlocked = true
	for edge in STARTING_CORRIDORS:
		add_corridor(edge.x, edge.y)


func get_room(room_id: int) -> RoomState:
	var room: Variant = rooms.get(room_id, null)
	if room is RoomState:
		return room
	return null


func room_ids() -> Array[int]:
	var ids: Array[int] = []
	for key in rooms.keys():
		ids.append(int(key))
	ids.sort()
	return ids


## Orthogonal lattice neighbours, sorted by room id.
func neighbors(room_id: int) -> Array[int]:
	var result: Array[int] = []
	var room: RoomState = get_room(room_id)
	if room == null:
		return result
	var directions: Array[Vector2i] = [
		Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT
	]
	for direction in directions:
		var cell: Vector2i = room.cell + direction
		if cell.x < 0 or cell.x >= COLUMNS or cell.y < 0 or cell.y >= ROWS:
			continue
		result.append(cell.y * COLUMNS + cell.x)
	result.sort()
	return result


func are_adjacent(a: int, b: int) -> bool:
	return neighbors(a).has(b)


func has_corridor(a: int, b: int) -> bool:
	return corridors.has(_edge(a, b))


## Adds a purchasable link. Returns false when that link already exists.
func add_corridor(a: int, b: int) -> bool:
	var edge: Vector2i = _edge(a, b)
	if corridors.has(edge):
		return false
	corridors.append(edge)
	return true


## Removes a built link (BUILD sale). Returns false when no corridor links the
## two rooms. Rooms stay open; only the link disappears.
func remove_corridor(a: int, b: int) -> bool:
	var index: int = corridors.find(_edge(a, b))
	if index < 0:
		return false
	corridors.remove_at(index)
	return true


func corridor_count() -> int:
	return corridors.size()


## Rooms linked to [param room_id] by an existing corridor, sorted by room id.
func corridor_neighbors(room_id: int) -> Array[int]:
	var result: Array[int] = []
	for edge in corridors:
		if edge.x == room_id:
			result.append(edge.y)
		elif edge.y == room_id:
			result.append(edge.x)
	result.sort()
	return result


func has_lock() -> bool:
	return lock_edge != INVALID_EDGE


func is_lock_edge(room_a: int, room_b: int) -> bool:
	return has_lock() and lock_edge == _edge(room_a, room_b)


func is_key_room(room_id: int) -> bool:
	return has_lock() and key_room_id == room_id


## The room on the other side of the locked corridor, or -1.
func lock_other_room(room_id: int) -> int:
	if not has_lock():
		return -1
	if lock_edge.x == room_id:
		return lock_edge.y
	if lock_edge.y == room_id:
		return lock_edge.x
	return -1


## Installs the one lock/key pair. The caller has already validated the edge
## and chosen a key room on the entrance side.
func set_lock(room_a: int, room_b: int, p_key_room_id: int) -> bool:
	if has_lock() or room_a == room_b:
		return false
	lock_edge = _edge(room_a, room_b)
	key_room_id = p_key_room_id
	lock_open = false
	key_taken = false
	return true


## Re-locks the door for a new raid (Â§4.1); the key room stays designated.
func reset_lock() -> void:
	lock_open = false
	key_taken = false


func clear_lock() -> void:
	lock_edge = INVALID_EDGE
	key_room_id = -1
	lock_open = false
	key_taken = false


## The wall gap between two adjacent rooms, in tiles. Used for corridor
## purchase hover; empty when the rooms are not orthogonal lattice neighbours.
func edge_rect(room_a: int, room_b: int) -> Rect2i:
	var a: RoomState = get_room(room_a)
	var b: RoomState = get_room(room_b)
	if a == null or b == null or not are_adjacent(room_a, room_b):
		return Rect2i()
	if a.cell.y == b.cell.y:
		var x0: int = mini(a.rect.end.x, b.rect.end.x)
		var x1: int = maxi(a.rect.position.x, b.rect.position.x)
		return Rect2i(Vector2i(x0, a.rect.position.y), Vector2i(x1 - x0, a.rect.size.y))
	var y0: int = mini(a.rect.end.y, b.rect.end.y)
	var y1: int = maxi(a.rect.position.y, b.rect.position.y)
	return Rect2i(Vector2i(a.rect.position.x, y0), Vector2i(a.rect.size.x, y1 - y0))


func edge_rect_px(room_a: int, room_b: int) -> Rect2:
	var rect: Rect2i = edge_rect(room_a, room_b)
	return Rect2(Vector2(rect.position) * TILE_SIZE, Vector2(rect.size) * TILE_SIZE)


## The adjacent-room pair whose shared gap contains [param tile], or
## [constant INVALID_EDGE]. Room tiles return invalid; callers check rooms first.
func edge_at_tile(tile: Vector2i) -> Vector2i:
	for room_id in room_ids():
		for neighbor_id in neighbors(room_id):
			if neighbor_id < room_id:
				continue
			if edge_rect(room_id, neighbor_id).has_point(tile):
				return _edge(room_id, neighbor_id)
	return INVALID_EDGE


## True when the two rooms sit side by side (the gap runs vertically).
func edge_is_horizontal(room_a: int, room_b: int) -> bool:
	var a: RoomState = get_room(room_a)
	var b: RoomState = get_room(room_b)
	if a == null or b == null:
		return false
	return a.cell.y == b.cell.y


## True when the corridor graph forms a path between two rooms.
func is_reachable(from_id: int, to_id: int) -> bool:
	if from_id == to_id:
		return true
	var seen: Dictionary = {from_id: true}
	var frontier: Array[int] = [from_id]
	while not frontier.is_empty():
		var current: int = frontier.pop_back()
		for next_id in corridor_neighbors(current):
			if next_id == to_id:
				return true
			if seen.has(next_id):
				continue
			seen[next_id] = true
			frontier.append(next_id)
	return false


## Room id containing [param tile], or -1 when the tile is wall or corridor.
func room_at_tile(tile: Vector2i) -> int:
	for room_id in room_ids():
		var room: RoomState = get_room(room_id)
		if room != null and room.rect.has_point(tile):
			return room_id
	return -1


func room_rect_px(room_id: int) -> Rect2:
	var room: RoomState = get_room(room_id)
	if room == null:
		return Rect2()
	return Rect2(Vector2(room.rect.position) * TILE_SIZE, Vector2(room.rect.size) * TILE_SIZE)


func room_center_px(room_id: int) -> Vector2:
	return room_rect_px(room_id).get_center()


func _edge(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
