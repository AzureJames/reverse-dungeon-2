class_name UnitView
extends Node2D

## Draws placed monsters above the build overlay in every phase. The view reads
## GameState directly; the controller owns redraws. Downed monsters stay visible
## (grey) until the next build phase restores them.

const TOKEN_RADIUS: float = 6.0
const TOKEN_GAP: float = 11.0
const TOKEN_OFFSET_Y: float = 8.0
const OUTLINE: Color = Color(0.02, 0.03, 0.05, 0.95)
const DOWNED_COLOR: Color = Color(0.42, 0.44, 0.48, 0.9)
const HP_BACK: Color = Color(0.02, 0.03, 0.05, 0.9)
const HP_GOOD: Color = Color(0.35, 0.9, 0.45, 1.0)
const HP_HURT: Color = Color(0.95, 0.72, 0.2, 1.0)
const HP_LOW: Color = Color(0.95, 0.28, 0.22, 1.0)
const HP_WIDTH: float = 16.0
const HP_HEIGHT: float = 3.0
const TRAP_RADIUS: float = 7.0
const TRAP_ARMED: Color = Color(0.92, 0.34, 0.22, 1.0)
const TRAP_SPENT: Color = Color(0.42, 0.42, 0.46, 0.9)
const TRAP_REVEALED: Color = Color(0.35, 0.92, 0.95, 1.0)
const ITEM_GOLD: Color = Color(1.0, 0.84, 0.32, 1.0)
const EGG_SHELL: Color = Color(0.94, 0.89, 0.74, 1.0)
const EGG_SPECK: Color = Color(0.55, 0.45, 0.3, 0.9)
const EGG_PIP: Color = Color(0.2, 0.16, 0.12, 0.95)
const EGG_READY: Color = Color(1.0, 0.84, 0.32, 1.0)
const EGG_RADIUS_X: float = 5.0
const EGG_RADIUS_Y: float = 7.0

## BUILD sell affordance: the same forged-button language as the RAID ULT
## button, but gold and anchored to the hovered/pinned monster token.
const SELL_FONT = preload("res://MedievalSharp-Regular.ttf")
const SELL_FONT_SIZE: int = 12
const SELL_BUTTON_HEIGHT: float = 20.0
const SELL_BUTTON_MIN_WIDTH: float = 58.0
const SELL_BUTTON_PAD_X: float = 14.0
const SELL_BUTTON_GAP: float = 10.0
const SELL_GLOW: Color = Color(1.0, 0.81, 0.32, 1.0)
const SELL_EDGE: Color = Color(0.04, 0.03, 0.02, 0.98)
const SELL_FACE: Color = Color(0.18, 0.13, 0.05, 0.97)
const SELL_FACE_DARK: Color = Color(0.07, 0.05, 0.02, 0.97)
const SELL_RING: Color = Color(1.0, 0.84, 0.34, 0.95)
const SELL_DISABLED_GLOW: Color = Color(0.62, 0.64, 0.68, 0.9)
const SELL_DISABLED_FACE: Color = Color(0.14, 0.14, 0.15, 0.97)
const SELL_DISABLED_EDGE: Color = Color(0.28, 0.29, 0.31, 0.95)

## Hit feedback: a short white flash and a brief squash/stretch punch. Timers
## are presentation-only and decay in _process.
const HIT_FLASH_SECONDS: float = 0.1
const HIT_PUNCH_SECONDS: float = 0.14
const HIT_PUNCH_SCALE: float = 1.28

var hovered_monster_id: int = -1
var pinned_monster_id: int = -1
## One trap per room, so the room id is its sell identity.
var hovered_trap_room: int = -1
var pinned_trap_room: int = -1
## Built corridor gaps are sold as an edge (low id, high id). A disabled sale
## still draws a grey button so the hover explains why it cannot be sold.
var hovered_corridor: Vector2i = DungeonGraph.INVALID_EDGE
var pinned_corridor: Vector2i = DungeonGraph.INVALID_EDGE
var _monster_hits: Dictionary = {}
var _egg_hits: Dictionary = {}


func _ready() -> void:
	set_process(true)
	var bus = get_node_or_null("/root/EventBus")
	if bus != null:
		bus.unit_damaged.connect(_on_unit_damaged)


func _process(delta: float) -> void:
	var active: bool = _decay_hits(_monster_hits, delta)
	active = _decay_hits(_egg_hits, delta) or active
	if active or not _monster_hits.is_empty() or not _egg_hits.is_empty():
		queue_redraw()


func _decay_hits(store: Dictionary, delta: float) -> bool:
	if store.is_empty():
		return false
	var changed: bool = false
	for id in store.keys():
		var entry: Dictionary = store[id]
		var flash: float = maxf(0.0, float(entry.get("flash", 0.0)) - delta)
		var punch: float = maxf(0.0, float(entry.get("punch", 0.0)) - delta)
		if flash <= 0.0 and punch <= 0.0:
			store.erase(id)
		else:
			store[id] = {"flash": flash, "punch": punch}
		changed = true
	return changed


func _on_unit_damaged(unit_id: int, _room_id: int, _damage: int, _source: String) -> void:
	if _find_egg(unit_id) != null:
		_egg_hits[unit_id] = {"flash": HIT_FLASH_SECONDS, "punch": HIT_PUNCH_SECONDS}
	else:
		_monster_hits[unit_id] = {"flash": HIT_FLASH_SECONDS, "punch": HIT_PUNCH_SECONDS}
	queue_redraw()


func _find_egg(egg_id: int) -> EggState:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return null
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for egg in room.eggs:
			if egg != null and egg.instance_id == egg_id:
				return egg
	return null


func _hit_scale(entry: Dictionary) -> float:
	var punch: float = float(entry.get("punch", 0.0))
	if punch <= 0.0:
		return 1.0
	var t: float = punch / HIT_PUNCH_SECONDS
	return 1.0 + (HIT_PUNCH_SCALE - 1.0) * t


func _draw() -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		if not room.monsters.is_empty() or not room.eggs.is_empty():
			for slot_info in _room_slot_infos(graph, room):
				if slot_info["kind"] == "monster":
					var monster: MonsterState = slot_info["slot"]
					_draw_monster(slot_info["position"], monster, _monster_hits.get(monster.instance_id, {}))
				else:
					var egg: EggState = slot_info["slot"]
					_draw_egg(slot_info["position"], egg, _egg_hits.get(egg.instance_id, {}))
		if room.trap != null:
			_draw_trap(graph, room)
	_draw_sell_affordance()


## One shared layout pass for drawing and hit-testing. A bat in flight uses its
## interpolated point; settled monsters and eggs use the room's token row.
func _room_slot_infos(graph: DungeonGraph, room: RoomState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var settled: Array[MonsterState] = []
	for monster in room.monsters:
		if monster == null:
			continue
		if monster.is_roaming():
			var flight_position: Vector2 = monster.position_px
			if flight_position == Vector2.ZERO:
				flight_position = graph.room_center_px(room.id)
			result.append({
				"kind": "monster",
				"slot": monster,
				"position": flight_position + Vector2(0.0, TOKEN_OFFSET_Y),
			})
		else:
			settled.append(monster)
	var slots: Array = []
	for monster in settled:
		slots.append(monster)
	for egg in room.eggs:
		if egg != null:
			slots.append(egg)
	var count: int = slots.size()
	var center: Vector2 = graph.room_center_px(room.id) + Vector2(0.0, TOKEN_OFFSET_Y)
	for index in count:
		var x_offset: float = 0.0
		if count > 1:
			x_offset = (float(index) - float(count - 1) * 0.5) * TOKEN_GAP * 2.0
		var position: Vector2 = center + Vector2(x_offset, 0.0)
		var slot: Variant = slots[index]
		result.append({
			"kind": "monster" if slot is MonsterState else "egg",
			"slot": slot,
			"position": position,
		})
	return result


# --- BUILD sell affordance --------------------------------------------------


func clear_sell_target() -> void:
	hovered_monster_id = -1
	pinned_monster_id = -1
	hovered_trap_room = -1
	pinned_trap_room = -1
	hovered_corridor = DungeonGraph.INVALID_EDGE
	pinned_corridor = DungeonGraph.INVALID_EDGE
	queue_redraw()


func set_hovered_monster(monster_id: int) -> void:
	if monster_id == hovered_monster_id:
		return
	hovered_monster_id = monster_id
	queue_redraw()


func set_pinned_monster(monster_id: int) -> void:
	if monster_id == pinned_monster_id:
		return
	pinned_monster_id = monster_id
	queue_redraw()


func set_hovered_trap(room_id: int) -> void:
	if room_id == hovered_trap_room:
		return
	hovered_trap_room = room_id
	queue_redraw()


func set_pinned_trap(room_id: int) -> void:
	if room_id == pinned_trap_room:
		return
	pinned_trap_room = room_id
	queue_redraw()


func set_hovered_corridor(edge: Vector2i) -> void:
	if edge == hovered_corridor:
		return
	hovered_corridor = edge
	queue_redraw()


func set_pinned_corridor(edge: Vector2i) -> void:
	if edge == pinned_corridor:
		return
	pinned_corridor = edge
	queue_redraw()


## Hover wins over pin, and a hovered monster/trap displaces a pinned one so
## only one forged button is ever live.
func _active_sell_target() -> Dictionary:
	if GameState.phase != GameState.Phase.BUILD:
		return {}
	if hovered_monster_id > 0 and not _find_monster_info(hovered_monster_id).is_empty():
		return {"kind": "monster", "id": hovered_monster_id}
	if hovered_trap_room >= 0 and not _find_trap_info(hovered_trap_room).is_empty():
		return {"kind": "trap", "id": hovered_trap_room}
	if (
		hovered_corridor != DungeonGraph.INVALID_EDGE
		and not _find_corridor_info(hovered_corridor).is_empty()
	):
		return {"kind": "corridor", "edge": hovered_corridor}
	if pinned_monster_id > 0 and not _find_monster_info(pinned_monster_id).is_empty():
		return {"kind": "monster", "id": pinned_monster_id}
	if pinned_trap_room >= 0 and not _find_trap_info(pinned_trap_room).is_empty():
		return {"kind": "trap", "id": pinned_trap_room}
	if (
		pinned_corridor != DungeonGraph.INVALID_EDGE
		and not _find_corridor_info(pinned_corridor).is_empty()
	):
		return {"kind": "corridor", "edge": pinned_corridor}
	return {}


func active_sell_monster_id() -> int:
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) != "monster":
		return -1
	return int(target.get("id", -1))


func active_sell_trap_room() -> int:
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) != "trap":
		return -1
	return int(target.get("id", -1))


func active_sell_corridor_edge() -> Vector2i:
	var target: Dictionary = _active_sell_target()
	if str(target.get("kind", "")) != "corridor":
		return DungeonGraph.INVALID_EDGE
	return target.get("edge", DungeonGraph.INVALID_EDGE)


func has_sell_button() -> bool:
	return not _active_sell_target().is_empty()


func monster_position(monster_id: int) -> Vector2:
	var info: Dictionary = _find_monster_info(monster_id)
	return Vector2.ZERO if info.is_empty() else info["position"]


func sell_refund(monster_id: int) -> int:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return 0
	var monster: MonsterState = info["slot"]
	return monster.sell_refund()


func monster_at_position(position: Vector2) -> MonsterState:
	if GameState.phase != GameState.Phase.BUILD or GameState.graph == null:
		return null
	var graph: DungeonGraph = GameState.graph
	var best: MonsterState = null
	var best_distance: float = TOKEN_RADIUS + 4.0
	for info in _all_monster_infos(graph):
		var distance: float = info["position"].distance_to(position)
		if distance <= best_distance:
			best = info["slot"]
			best_distance = distance
	return best


## The built corridor whose wall gap contains [param position], or
## [constant DungeonGraph.INVALID_EDGE]. Bare gaps are purchase targets, not
## sale targets, so they are ignored here.
func corridor_at_position(position: Vector2) -> Vector2i:
	if GameState.phase != GameState.Phase.BUILD or GameState.graph == null:
		return DungeonGraph.INVALID_EDGE
	var graph: DungeonGraph = GameState.graph
	var tile := Vector2i(
		floori(position.x / DungeonGraph.TILE_SIZE),
		floori(position.y / DungeonGraph.TILE_SIZE)
	)
	var edge: Vector2i = graph.edge_at_tile(tile)
	if edge == DungeonGraph.INVALID_EDGE:
		return DungeonGraph.INVALID_EDGE
	if not graph.has_corridor(edge.x, edge.y):
		return DungeonGraph.INVALID_EDGE
	return edge


func corridor_position(edge: Vector2i) -> Vector2:
	var info: Dictionary = _find_corridor_info(edge)
	return Vector2.ZERO if info.is_empty() else info["position"]


func corridor_sell_refund(edge: Vector2i) -> int:
	if _find_corridor_info(edge).is_empty() or GameState.build == null:
		return 0
	return GameState.build.corridor_sell_refund()


## The player-facing reason the corridor cannot be sold, or "" when it can.
func corridor_sell_error(edge: Vector2i) -> String:
	if _find_corridor_info(edge).is_empty():
		return "There is no corridor to sell."
	return RoomValidator.corridor_sale_error(GameState.graph, edge.x, edge.y)


func corridor_sell_enabled(edge: Vector2i) -> bool:
	return (
		not _find_corridor_info(edge).is_empty()
		and corridor_sell_error(edge).is_empty()
	)


func corridor_sell_button_rect(edge: Vector2i) -> Rect2:
	var info: Dictionary = _find_corridor_info(edge)
	if info.is_empty():
		return Rect2()
	return _sell_button_rect(
		_sell_text(corridor_sell_refund(edge)), info["position"], 0.0
	)


func sell_button_rect(monster_id: int) -> Rect2:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return Rect2()
	var monster: MonsterState = info["slot"]
	return _sell_button_rect(_sell_text(monster.sell_refund()), info["position"], TOKEN_RADIUS)


## Returns {"kind": "monster"/"trap"/"corridor", ...} when the pointer is on the
## live forged button, else {}. A corridor whose sale would break the Hoard path
## (or the locked door) still draws a grey button but never returns a target.
func sell_button_target_at_position(position: Vector2) -> Dictionary:
	var target: Dictionary = _active_sell_target()
	if target.is_empty():
		return {}
	var kind: String = str(target["kind"])
	var button: Rect2 = Rect2()
	if kind == "monster":
		button = sell_button_rect(int(target["id"]))
	elif kind == "trap":
		button = trap_sell_button_rect(int(target["id"]))
	else:
		var edge: Vector2i = target["edge"]
		if not corridor_sell_enabled(edge):
			return {}
		button = corridor_sell_button_rect(edge)
	return target if button.has_point(position) else {}


func sell_button_at_position(position: Vector2) -> int:
	var target: Dictionary = sell_button_target_at_position(position)
	if str(target.get("kind", "")) != "monster":
		return -1
	return int(target.get("id", -1))


func _sell_button_rect(label: String, anchor: Vector2, radius: float) -> Rect2:
	var text_size: Vector2 = SELL_FONT.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, SELL_FONT_SIZE
	)
	var width: float = maxf(SELL_BUTTON_MIN_WIDTH, text_size.x + SELL_BUTTON_PAD_X)
	var center: Vector2 = anchor + Vector2(
		0.0, -radius - SELL_BUTTON_GAP - SELL_BUTTON_HEIGHT * 0.5
	)
	return Rect2(
		center - Vector2(width * 0.5, SELL_BUTTON_HEIGHT * 0.5),
		Vector2(width, SELL_BUTTON_HEIGHT)
	)


func trap_at_position(position: Vector2) -> TrapState:
	if GameState.phase != GameState.Phase.BUILD or GameState.graph == null:
		return null
	var graph: DungeonGraph = GameState.graph
	var best: TrapState = null
	var best_distance: float = TRAP_RADIUS + 4.0
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null or room.trap == null:
			continue
		var distance: float = _trap_position(graph, room).distance_to(position)
		if distance <= best_distance:
			best = room.trap
			best_distance = distance
	return best


func trap_position(room_id: int) -> Vector2:
	var info: Dictionary = _find_trap_info(room_id)
	return Vector2.ZERO if info.is_empty() else info["position"]


func trap_sell_refund(room_id: int) -> int:
	var info: Dictionary = _find_trap_info(room_id)
	return 0 if info.is_empty() else (info["slot"] as TrapState).sell_refund()


func trap_sell_button_rect(room_id: int) -> Rect2:
	var info: Dictionary = _find_trap_info(room_id)
	if info.is_empty():
		return Rect2()
	var trap: TrapState = info["slot"]
	return _sell_button_rect(_sell_text(trap.sell_refund()), info["position"], TRAP_RADIUS)


func _all_monster_infos(graph: DungeonGraph) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		for info in _room_slot_infos(graph, room):
			if info["kind"] == "monster":
				result.append(info)
	return result


func _find_monster_info(monster_id: int) -> Dictionary:
	if GameState.graph == null or monster_id <= 0:
		return {}
	for info in _all_monster_infos(GameState.graph):
		var monster: MonsterState = info["slot"]
		if monster.instance_id == monster_id:
			return info
	return {}


func _find_trap_info(room_id: int) -> Dictionary:
	if GameState.graph == null or room_id < 0:
		return {}
	var room: RoomState = GameState.graph.get_room(room_id)
	if room == null or room.trap == null:
		return {}
	return {
		"kind": "trap",
		"slot": room.trap,
		"position": _trap_position(GameState.graph, room),
	}


func _find_corridor_info(edge: Vector2i) -> Dictionary:
	if GameState.graph == null or edge == DungeonGraph.INVALID_EDGE:
		return {}
	if not GameState.graph.has_corridor(edge.x, edge.y):
		return {}
	var gap: Rect2 = GameState.graph.edge_rect_px(edge.x, edge.y)
	if gap.size == Vector2.ZERO:
		return {}
	return {
		"kind": "corridor",
		"edge": edge,
		"position": gap.get_center(),
	}


func _trap_position(graph: DungeonGraph, room: RoomState) -> Vector2:
	return graph.room_center_px(room.id) + Vector2(0.0, TOKEN_OFFSET_Y)


func _sell_text(refund: int) -> String:
	return "SELL %dg" % refund


func _draw_sell_affordance() -> void:
	var target: Dictionary = _active_sell_target()
	if target.is_empty():
		return
	var kind: String = str(target["kind"])
	if kind == "monster":
		var info: Dictionary = _find_monster_info(int(target["id"]))
		if info.is_empty():
			return
		var position: Vector2 = info["position"]
		draw_arc(position, TOKEN_RADIUS + 3.0, 0.0, TAU, 18, SELL_RING, 1.5, true)
		var monster: MonsterState = info["slot"]
		_draw_sell_button(sell_button_rect(int(target["id"])), _sell_text(monster.sell_refund()))
		return
	if kind == "corridor":
		var edge: Vector2i = target["edge"]
		var corridor_info: Dictionary = _find_corridor_info(edge)
		if corridor_info.is_empty():
			return
		var gap: Rect2 = GameState.graph.edge_rect_px(edge.x, edge.y)
		draw_rect(gap, SELL_RING, false, 1.5)
		var enabled: bool = corridor_sell_enabled(edge)
		_draw_sell_button(
			corridor_sell_button_rect(edge), _sell_text(corridor_sell_refund(edge)), enabled
		)
		return
	var trap_info: Dictionary = _find_trap_info(int(target["id"]))
	if trap_info.is_empty():
		return
	var trap_position_px: Vector2 = trap_info["position"]
	draw_arc(trap_position_px, TRAP_RADIUS + 3.0, 0.0, TAU, 18, SELL_RING, 1.5, true)
	var trap: TrapState = trap_info["slot"]
	_draw_sell_button(trap_sell_button_rect(int(target["id"])), _sell_text(trap.sell_refund()))


func _draw_sell_button(button: Rect2, label: String, enabled: bool = true) -> void:
	if button.size == Vector2.ZERO:
		return
	var glow: Color = SELL_GLOW if enabled else SELL_DISABLED_GLOW
	var face: Color = SELL_FACE if enabled else SELL_DISABLED_FACE
	var edge_color: Color = SELL_EDGE if enabled else SELL_DISABLED_EDGE
	draw_rect(button.grow(2.0), Color(glow.r, glow.g, glow.b, 0.22), false, 1.0)
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size),
		Color(0.0, 0.0, 0.0, 0.6),
		true
	)
	draw_rect(button, SELL_FACE_DARK, true)
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), Vector2(button.size.x - 4.0, button.size.y * 0.5 - 2.0)),
		face,
		true
	)
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size - Vector2(4.0, 4.0)),
		Color(glow.r, glow.g, glow.b, 0.18),
		true
	)
	draw_rect(button, edge_color, false, 1.0)
	var top_left: Vector2 = button.position + Vector2(1.0, 1.0)
	var top_right: Vector2 = Vector2(button.end.x - 1.0, button.position.y + 1.0)
	var bottom_left: Vector2 = Vector2(button.position.x + 1.0, button.end.y - 1.0)
	var bottom_right: Vector2 = button.end - Vector2(1.0, 1.0)
	draw_line(top_left, top_right, glow, 1.0)
	draw_line(top_left, bottom_left, glow, 1.0)
	draw_line(bottom_left, bottom_right, edge_color, 1.0)
	draw_line(top_right, bottom_right, edge_color, 1.0)
	var label_size: Vector2 = SELL_FONT.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, SELL_FONT_SIZE
	)
	var baseline: float = button.get_center().y + (
		SELL_FONT.get_ascent(SELL_FONT_SIZE) - SELL_FONT.get_descent(SELL_FONT_SIZE)
	) * 0.5
	var text_position := Vector2(button.get_center().x - label_size.x * 0.5, baseline)
	draw_string_outline(
		SELL_FONT, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		SELL_FONT_SIZE, 3, Color(0.02, 0.01, 0.0, 0.95)
	)
	draw_string(
		SELL_FONT, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
		SELL_FONT_SIZE, glow
	)


## One fragile egg: a cream oval speckled in the hatch monster's colour, with
## one dark pip per completed raid still required. Heroes can damage it during a
## raid, so it also shows an HP bar; a gold ring means it hatches at the next
## RESULTS -> BUILD transition if it survives.
func _draw_egg(position: Vector2, egg: EggState, hit: Dictionary = {}) -> void:
	var scale: float = _hit_scale(hit)
	var flash: float = clampf(float(hit.get("flash", 0.0)) / HIT_FLASH_SECONDS, 0.0, 1.0)
	var rx: float = EGG_RADIUS_X * scale
	var ry: float = EGG_RADIUS_Y * scale
	var outline := _ellipse_points(position, rx + 1.4, ry + 1.4, 18)
	draw_colored_polygon(outline, OUTLINE)
	var shell := _ellipse_points(position, rx, ry, 18)
	draw_colored_polygon(shell, EGG_SHELL.lerp(Color.WHITE, flash))
	var speck_color: Color = _monster_color(egg.monster_id()).lerp(Color.WHITE, flash)
	speck_color.a = 0.9
	draw_circle(position + Vector2(-1.3, -2.2) * scale, 1.2 * scale, speck_color)
	draw_circle(position + Vector2(1.6, 0.4) * scale, 1.0 * scale, speck_color)
	draw_circle(position + Vector2(-0.6, 2.4) * scale, 0.9 * scale, speck_color)
	if GameState.phase == GameState.Phase.RAID or GameState.phase == GameState.Phase.RESULTS:
		_draw_hp_bar(position, egg.hp, egg.max_hp, ry)
	var pips: int = egg.raids_left
	if pips <= 0:
		var ring := _ellipse_points(position, rx + 2.6, ry + 2.6, 18)
		ring.append(ring[0])
		draw_polyline(ring, EGG_READY, 1.2, true)
		return
	var start_x: float = -float(pips - 1) * 1.8
	for index in pips:
		draw_circle(position + Vector2(start_x + float(index) * 3.6, ry + 3.0), 1.1, EGG_PIP)


func _ellipse_points(
	center: Vector2, radius_x: float, radius_y: float, segments: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in segments:
		var angle: float = TAU * float(index) / float(segments)
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points


func _draw_monster(position: Vector2, monster: MonsterState, hit: Dictionary = {}) -> void:
	var scale: float = _hit_scale(hit)
	var flash: float = clampf(float(hit.get("flash", 0.0)) / HIT_FLASH_SECONDS, 0.0, 1.0)
	_draw_token(position, monster, scale, flash)
	if not monster.item_id.is_empty():
		_draw_item_mark(position, scale)
	if GameState.phase == GameState.Phase.RAID or GameState.phase == GameState.Phase.RESULTS:
		_draw_hp_bar(position, monster.hp, monster.max_hp, TOKEN_RADIUS * scale)
	if not monster.is_alive():
		_draw_downed_mark(position, scale)


## Small gold pip marks an equipped item; the item slot rides the token.
func _draw_item_mark(position: Vector2, scale: float = 1.0) -> void:
	var r: float = TOKEN_RADIUS * scale
	draw_circle(position + Vector2(r - 1.0, -r + 1.0), 2.4 * scale, OUTLINE)
	draw_circle(position + Vector2(r - 1.0, -r + 1.0), 1.6 * scale, ITEM_GOLD)


## A trap room shows one glyph: red while armed, grey when its masterwork uses
## are spent, cyan once the party has revealed it. Unrevealed traps stay dim
## during the raid so they read as silent.
func _draw_trap(graph: DungeonGraph, room: RoomState) -> void:
	var trap: TrapState = room.trap
	var center: Vector2 = _trap_position(graph, room)
	var color: Color = TRAP_SPENT if trap.is_exhausted() else TRAP_ARMED
	if trap.revealed:
		color = TRAP_REVEALED
	elif GameState.phase == GameState.Phase.RAID:
		color.a = 0.55
	var points := PackedVector2Array([
		center + Vector2(0.0, -TRAP_RADIUS),
		center + Vector2(TRAP_RADIUS, 0.0),
		center + Vector2(0.0, TRAP_RADIUS),
		center + Vector2(-TRAP_RADIUS, 0.0),
	])
	draw_colored_polygon(points, color)
	draw_polyline(points, OUTLINE, 1.5, true)


func _draw_token(
	position: Vector2, monster: MonsterState, scale: float = 1.0, flash: float = 0.0
) -> void:
	var color: Color = DOWNED_COLOR if not monster.is_alive() else _monster_color(monster.def_id)
	color = color.lerp(Color.WHITE, clampf(flash, 0.0, 1.0))
	var r: float = TOKEN_RADIUS * scale
	draw_circle(position, r + 1.5, OUTLINE)
	draw_circle(position, r, color)


func _draw_hp_bar(position: Vector2, hp: int, max_hp: int, radius: float = TOKEN_RADIUS) -> void:
	if max_hp <= 0:
		return
	var ratio: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
	var top_left := position + Vector2(-HP_WIDTH * 0.5, -radius - 8.0)
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH, HP_HEIGHT)), HP_BACK, true)
	if ratio <= 0.0:
		return
	var fill_color: Color = HP_GOOD
	if ratio <= 0.3:
		fill_color = HP_LOW
	elif ratio <= 0.6:
		fill_color = HP_HURT
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH * ratio, HP_HEIGHT)), fill_color, true)


func _draw_downed_mark(position: Vector2, scale: float = 1.0) -> void:
	var d: float = 3.0 * scale
	draw_line(
		position + Vector2(-d, -d),
		position + Vector2(d, d),
		OUTLINE,
		1.5
	)
	draw_line(
		position + Vector2(d, -d),
		position + Vector2(-d, d),
		OUTLINE,
		1.5
	)


func _monster_color(def_id: String) -> Color:
	match def_id:
		"slime":
			return Color(0.42, 0.85, 0.42, 1.0)
		"bat":
			return Color(0.7, 0.48, 0.95, 1.0)
		"skeleton":
			return Color(0.88, 0.86, 0.74, 1.0)
		"goblin":
			return Color(0.62, 0.76, 0.3, 1.0)
		"spider":
			return Color(0.72, 0.3, 0.32, 1.0)
		"zombie":
			return Color(0.42, 0.68, 0.56, 1.0)
		"wraith":
			return Color(0.66, 0.52, 0.95, 1.0)
		"golem":
			return Color(0.65, 0.52, 0.36, 1.0)
		"mimic":
			return Color(0.9, 0.72, 0.25, 1.0)
		"dragon_whelp":
			return Color(0.95, 0.5, 0.22, 1.0)
		"shaman":
			return Color(0.35, 0.9, 0.68, 1.0)
		"imp":
			return Color(0.95, 0.3, 0.3, 1.0)
		_:
			return Color(0.8, 0.8, 0.86, 1.0)
