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


func _draw() -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		if not room.monsters.is_empty() or not room.eggs.is_empty():
			_draw_room_contents(graph, room)
		if room.trap != null:
			_draw_trap(graph, room)


func _draw_room_contents(graph: DungeonGraph, room: RoomState) -> void:
	# A bat in flight is drawn at its interpolated point; settled monsters and
	# incubating eggs share the room's token layout, so guards and eggs never
	# overlap and a landed roamer never hides a guard.
	var settled: Array[MonsterState] = []
	for monster in room.monsters:
		if monster == null:
			continue
		if monster.is_roaming():
			var flight_position: Vector2 = monster.position_px
			if flight_position == Vector2.ZERO:
				flight_position = graph.room_center_px(room.id)
			_draw_monster(flight_position + Vector2(0.0, TOKEN_OFFSET_Y), monster)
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
		if slot is MonsterState:
			_draw_monster(position, slot)
		else:
			_draw_egg(position, slot)


## One inert egg: a cream oval speckled in the hatch monster's colour, with one
## dark pip per completed raid still required. A gold ring means it hatches at
## the next RESULTS -> STORE transition.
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
		_draw_hp_bar(position, monster)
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


func _draw_hp_bar(position: Vector2, monster: MonsterState) -> void:
	if monster.max_hp <= 0:
		return
	var ratio: float = clampf(float(monster.hp) / float(monster.max_hp), 0.0, 1.0)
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
