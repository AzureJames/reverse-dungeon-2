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

var hovered_monster_id: int = -1
var pinned_monster_id: int = -1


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
					_draw_monster(slot_info["position"], slot_info["slot"])
				else:
					_draw_egg(slot_info["position"], slot_info["slot"])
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


func active_sell_monster_id() -> int:
	if GameState.phase != GameState.Phase.BUILD:
		return -1
	if hovered_monster_id > 0 and not _find_monster_info(hovered_monster_id).is_empty():
		return hovered_monster_id
	if pinned_monster_id > 0 and not _find_monster_info(pinned_monster_id).is_empty():
		return pinned_monster_id
	return -1


func has_sell_button() -> bool:
	return active_sell_monster_id() > 0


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


func sell_button_rect(monster_id: int) -> Rect2:
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return Rect2()
	var monster: MonsterState = info["slot"]
	var label: String = _sell_label(monster)
	var text_size: Vector2 = SELL_FONT.get_string_size(
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, SELL_FONT_SIZE
	)
	var width: float = maxf(SELL_BUTTON_MIN_WIDTH, text_size.x + SELL_BUTTON_PAD_X)
	var center: Vector2 = info["position"] + Vector2(
		0.0, -TOKEN_RADIUS - SELL_BUTTON_GAP - SELL_BUTTON_HEIGHT * 0.5
	)
	return Rect2(
		center - Vector2(width * 0.5, SELL_BUTTON_HEIGHT * 0.5),
		Vector2(width, SELL_BUTTON_HEIGHT)
	)


func sell_button_at_position(position: Vector2) -> int:
	if not has_sell_button():
		return -1
	var ids: Array[int] = []
	for monster_id in [active_sell_monster_id(), pinned_monster_id, hovered_monster_id]:
		if monster_id > 0 and not ids.has(monster_id):
			ids.append(monster_id)
	for monster_id in ids:
		if sell_button_rect(monster_id).has_point(position):
			return monster_id
	return -1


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


func _sell_label(monster: MonsterState) -> String:
	return "SELL %dg" % monster.sell_refund()


func _draw_sell_affordance() -> void:
	var monster_id: int = active_sell_monster_id()
	if monster_id <= 0:
		return
	var info: Dictionary = _find_monster_info(monster_id)
	if info.is_empty():
		return
	var position: Vector2 = info["position"]
	draw_arc(position, TOKEN_RADIUS + 3.0, 0.0, TAU, 18, SELL_RING, 1.5, true)
	_draw_sell_button(sell_button_rect(monster_id), info["slot"])


func _draw_sell_button(button: Rect2, monster: MonsterState) -> void:
	if button.size == Vector2.ZERO:
		return
	draw_rect(button.grow(2.0), Color(SELL_GLOW.r, SELL_GLOW.g, SELL_GLOW.b, 0.22), false, 1.0)
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size),
		Color(0.0, 0.0, 0.0, 0.6),
		true
	)
	draw_rect(button, SELL_FACE_DARK, true)
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), Vector2(button.size.x - 4.0, button.size.y * 0.5 - 2.0)),
		SELL_FACE,
		true
	)
	draw_rect(
		Rect2(button.position + Vector2(2.0, 2.0), button.size - Vector2(4.0, 4.0)),
		Color(SELL_GLOW.r, SELL_GLOW.g, SELL_GLOW.b, 0.18),
		true
	)
	draw_rect(button, SELL_EDGE, false, 1.0)
	var top_left: Vector2 = button.position + Vector2(1.0, 1.0)
	var top_right: Vector2 = Vector2(button.end.x - 1.0, button.position.y + 1.0)
	var bottom_left: Vector2 = Vector2(button.position.x + 1.0, button.end.y - 1.0)
	var bottom_right: Vector2 = button.end - Vector2(1.0, 1.0)
	draw_line(top_left, top_right, SELL_GLOW, 1.0)
	draw_line(top_left, bottom_left, SELL_GLOW, 1.0)
	draw_line(bottom_left, bottom_right, SELL_EDGE, 1.0)
	draw_line(top_right, bottom_right, SELL_EDGE, 1.0)
	var label: String = _sell_label(monster)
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
		SELL_FONT_SIZE, SELL_GLOW
	)


## One fragile egg: a cream oval speckled in the hatch monster's colour, with
## one dark pip per completed raid still required. Heroes can damage it during a
## raid, so it also shows an HP bar; a gold ring means it hatches at the next
## RESULTS -> BUILD transition if it survives.
func _draw_egg(position: Vector2, egg: EggState) -> void:
	var outline := _ellipse_points(position, EGG_RADIUS_X + 1.4, EGG_RADIUS_Y + 1.4, 18)
	draw_colored_polygon(outline, OUTLINE)
	var shell := _ellipse_points(position, EGG_RADIUS_X, EGG_RADIUS_Y, 18)
	draw_colored_polygon(shell, EGG_SHELL)
	var speck_color: Color = _monster_color(egg.monster_id())
	speck_color.a = 0.9
	draw_circle(position + Vector2(-1.3, -2.2), 1.2, speck_color)
	draw_circle(position + Vector2(1.6, 0.4), 1.0, speck_color)
	draw_circle(position + Vector2(-0.6, 2.4), 0.9, speck_color)
	if GameState.phase == GameState.Phase.RAID or GameState.phase == GameState.Phase.RESULTS:
		_draw_hp_bar(position, egg.hp, egg.max_hp)
	var pips: int = egg.raids_left
	if pips <= 0:
		var ring := _ellipse_points(position, EGG_RADIUS_X + 2.6, EGG_RADIUS_Y + 2.6, 18)
		ring.append(ring[0])
		draw_polyline(ring, EGG_READY, 1.2, true)
		return
	var start_x: float = -float(pips - 1) * 1.8
	for index in pips:
		draw_circle(position + Vector2(start_x + float(index) * 3.6, EGG_RADIUS_Y + 3.0), 1.1, EGG_PIP)


func _ellipse_points(
	center: Vector2, radius_x: float, radius_y: float, segments: int
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in segments:
		var angle: float = TAU * float(index) / float(segments)
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points


func _draw_monster(position: Vector2, monster: MonsterState) -> void:
	_draw_token(position, monster)
	if not monster.item_id.is_empty():
		_draw_item_mark(position)
	if GameState.phase == GameState.Phase.RAID or GameState.phase == GameState.Phase.RESULTS:
		_draw_hp_bar(position, monster.hp, monster.max_hp)
	if not monster.is_alive():
		_draw_downed_mark(position)


## Small gold pip marks an equipped item; the item slot rides the token.
func _draw_item_mark(position: Vector2) -> void:
	draw_circle(position + Vector2(TOKEN_RADIUS - 1.0, -TOKEN_RADIUS + 1.0), 2.4, OUTLINE)
	draw_circle(position + Vector2(TOKEN_RADIUS - 1.0, -TOKEN_RADIUS + 1.0), 1.6, ITEM_GOLD)


## A trap room shows one glyph: red while armed, grey when its masterwork uses
## are spent, cyan once the party has revealed it. Unrevealed traps stay dim
## during the raid so they read as silent.
func _draw_trap(graph: DungeonGraph, room: RoomState) -> void:
	var trap: TrapState = room.trap
	var center: Vector2 = graph.room_center_px(room.id) + Vector2(0.0, TOKEN_OFFSET_Y)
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


func _draw_token(position: Vector2, monster: MonsterState) -> void:
	var color: Color = DOWNED_COLOR if not monster.is_alive() else _monster_color(monster.def_id)
	draw_circle(position, TOKEN_RADIUS + 1.5, OUTLINE)
	draw_circle(position, TOKEN_RADIUS, color)


func _draw_hp_bar(position: Vector2, hp: int, max_hp: int) -> void:
	if max_hp <= 0:
		return
	var ratio: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
	var top_left := position + Vector2(-HP_WIDTH * 0.5, -TOKEN_RADIUS - 8.0)
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH, HP_HEIGHT)), HP_BACK, true)
	if ratio <= 0.0:
		return
	var fill_color: Color = HP_GOOD
	if ratio <= 0.3:
		fill_color = HP_LOW
	elif ratio <= 0.6:
		fill_color = HP_HURT
	draw_rect(Rect2(top_left, Vector2(HP_WIDTH * ratio, HP_HEIGHT)), fill_color, true)


func _draw_downed_mark(position: Vector2) -> void:
	draw_line(
		position + Vector2(-3.0, -3.0),
		position + Vector2(3.0, 3.0),
		OUTLINE,
		1.5
	)
	draw_line(
		position + Vector2(3.0, -3.0),
		position + Vector2(-3.0, 3.0),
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
