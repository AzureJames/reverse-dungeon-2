class_name CombatLayout
extends RefCounted

## Shared room skirmish layout. Settled defenders stand in one token row below
## the room centre, and both the raid sim and [UnitView] read this one geometry:
## the sim starts monsters here and measures melee range against those points,
## while the view draws the same bodies so a stepping attacker never drifts off
## its token. Presentation-only spacing lives here too, but combat only uses the
## world points; no rule reads the draw calls.

const TOKEN_GAP: float = 18.0
## Settled monsters and eggs sit slightly south of the hero formation (the hero
## anchor row is the room centre). 16px keeps taller sprite frames centred in the
## room while still reading as a separate defender row.
const TOKEN_OFFSET_Y: float = 16.0


## Centre-to-centre spacing for settled monsters and eggs.
static func defender_center_spacing() -> float:
	return TOKEN_GAP * 2.0


## The row origin a settled defender occupies, before the per-slot x offset.
static func row_center(graph: DungeonGraph, room_id: int) -> Vector2:
	if graph == null:
		return Vector2.ZERO
	return graph.room_center_px(room_id) + Vector2(0.0, TOKEN_OFFSET_Y)


## World-space point for settled slot `index` of `count`. One helper keeps the
## sim's range checks and [UnitView]'s draw pass on the exact same points.
static func slot_position(
	graph: DungeonGraph, room_id: int, index: int, count: int
) -> Vector2:
	var center: Vector2 = row_center(graph, room_id)
	if count <= 1:
		return center
	var x_offset: float = (
		(float(index) - float(count - 1) * 0.5) * defender_center_spacing()
	)
	return center + Vector2(x_offset, 0.0)


## Settled defenders in draw/target order: every non-flying monster in room
## order, then eggs. In-flight roamers stay out because the view interpolates
## those between room centres. Each entry is `{kind, slot}`; the caller derives
## an index and total count from the array.
static func settled_slots(room: RoomState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if room == null:
		return result
	for monster in room.monsters:
		if monster == null or monster.is_roaming():
			continue
		result.append({"kind": "monster", "slot": monster})
	for egg in room.eggs:
		if egg != null:
			result.append({"kind": "egg", "slot": egg})
	return result


## Point for one settled defender. Falls back to the room centre when the slot
## is not in the room's current list (e.g. a stale VFX id after a sale).
static func defender_position(
	graph: DungeonGraph, room: RoomState, target: Variant
) -> Vector2:
	if room == null:
		return Vector2.ZERO
	var entries: Array[Dictionary] = settled_slots(room)
	for index in entries.size():
		if entries[index]["slot"] == target:
			return slot_position(graph, room.id, index, entries.size())
	if graph != null:
		return graph.room_center_px(room.id)
	return Vector2.ZERO


## Raid-start stamp: every non-roaming monster starts on its token slot. Roamer
## types are skipped (the sim already places them at the room centre), and eggs
## never move, so they are not stamped. [MonsterState.restore] clears the
## position for BUILD, where the view falls back to the same slot row.
static func stamp_settled_positions(graph: DungeonGraph, room: RoomState) -> void:
	if graph == null or room == null:
		return
	var entries: Array[Dictionary] = settled_slots(room)
	var count: int = entries.size()
	for index in count:
		var entry: Dictionary = entries[index]
		if str(entry["kind"]) != "monster":
			continue
		var monster: MonsterState = entry["slot"]
		if monster.roams_between_rooms:
			continue
		monster.position_px = slot_position(graph, room.id, index, count)
