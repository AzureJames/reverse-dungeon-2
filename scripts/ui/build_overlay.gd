class_name BuildOverlay
extends Node2D


class _RoomLabelNode extends Node2D:
	var overlay: Node2D = null

	func _draw() -> void:
		if overlay != null and overlay.has_method("_draw_label_layer"):
			overlay.call("_draw_label_layer", self)

## M0 build affordances drawn above the tilemap: room ownership tints (BUILD
## only), purchased corridor links, purchasable corridor gaps, and the hovered
## room/edge outlines. Reads GameState directly; the controller only requests
## redraws and sets [member hovered_room] / [member hovered_edge]. In BUILD, a
## hovered room holding eggs also gets a short fragile/incubation/no-refund tooltip.

## All visible board copy follows the shared 12px visible-text floor.
const UI_TEXT := preload("res://scripts/ui/ui_text.gd")
const ROOM_LABEL_SIZE: int = UI_TEXT.MIN_SIZE
const STATE_LABEL_SIZE: int = UI_TEXT.MIN_SIZE
const CORRIDOR_COLOR: Color = Color(0.86, 0.66, 0.32, 0.14)
const OFFER_UNLOCK_COLOR: Color = Color(0.98, 0.76, 0.34, 0.72)
const OFFER_SHORTCUT_COLOR: Color = Color(0.52, 0.82, 1.0, 0.62)
const OFFER_HOVER_COLOR: Color = Color(1.0, 0.94, 0.62, 0.98)
## Legal gaps also get a soft tinted fill, so they read as clickable slots before
## the player hovers or sees the tutorial hint.
const OFFER_UNLOCK_FILL: Color = Color(0.98, 0.76, 0.34, 0.16)
const OFFER_SHORTCUT_FILL: Color = Color(0.52, 0.82, 1.0, 0.12)
## Every legal purchase gap carries its own price plate, so the cost sits on the
## gap instead of repeating inside each sealed room's state line.
const OFFER_LABEL_SIZE: int = UI_TEXT.MIN_SIZE
const OFFER_LABEL_FILL: Color = Color(0.03, 0.02, 0.01, 0.86)
const OFFER_LABEL_TEXT: Color = Color(1.0, 0.90, 0.62, 0.96)
const OFFER_LABEL_HOVER_TEXT: Color = Color(1.0, 0.98, 0.84, 1.0)
const LOCK_CLOSED_COLOR: Color = Color(0.96, 0.34, 0.26, 1.0)
const LOCK_OPEN_COLOR: Color = Color(1.0, 0.84, 0.34, 0.95)
const KEY_COLOR: Color = Color(1.0, 0.86, 0.36, 1.0)
const LOCK_SHADOW: Color = Color(0.02, 0.02, 0.03, 0.62)
## Key Room marker: the gold key floats with a gentle vertical bob and a soft
## pulsing halo. Both are driven by _time; no board or lock rule reads them.
const KEY_BOB_AMPLITUDE: float = 2.5
const KEY_BOB_PERIOD_SECONDS: float = 1.6
const KEY_GLOW_RADIUS: float = 9.0
const KEY_GLOW_MIN_ALPHA: float = 0.08
const KEY_GLOW_MAX_ALPHA: float = 0.20
## Lock glint: a slow shine sweeps the padlock and the closed gate bar breathes
## faintly red. Both come from _time; the lock's board state is never read by them.
const LOCK_GLINT_PERIOD_SECONDS: float = 2.4
const LOCK_GLINT_ALPHA: float = 0.85
const LOCK_PULSE_PERIOD_SECONDS: float = 1.3
const LOCK_PULSE_MIN_ALPHA: float = 0.55
const LOCK_PULSE_MAX_ALPHA: float = 1.0
## Room hover rim light: an open room glows warm gold; a sealed/fixed room shows
## a cool locked rim. The glow breathes from _time; no room rule reads any of it.
const ROOM_HOVER_OPEN_COLOR: Color = Color(1.0, 0.86, 0.42, 0.95)
const ROOM_HOVER_SEALED_COLOR: Color = Color(0.52, 0.72, 1.0, 0.9)
const ROOM_HOVER_GLOW_ALPHA: float = 0.16
const ROOM_HOVER_PULSE_PERIOD_SECONDS: float = 1.8
## Invalid placement shake: a short red wobble on a room that rejected a body
## (full monster slots or trap-XOR). Driven by _time; no build rule reads it.
const INVALID_SHAKE_SECONDS: float = 0.36
const INVALID_SHAKE_COLOR: Color = Color(1.0, 0.32, 0.26, 0.95)
const INVALID_SHAKE_AMPLITUDE: float = 2.5
const INVALID_SHAKE_FREQUENCY: float = 9.0
const EGG_TOOLTIP_FONT_SIZE: int = UI_TEXT.MIN_SIZE
const EGG_TOOLTIP_HEIGHT: float = 52.0
const EGG_TOOLTIP_LINE_STEP: float = EGG_TOOLTIP_FONT_SIZE + 2.0
const EGG_TOOLTIP_INSET: float = 4.0
## Monster ghost slot; UnitView mirrors these constants for its PLACE HERE popup.
const GHOST_OFFSET: Vector2 = Vector2(0.0, 8.0)
const GHOST_OCCUPIED_OFFSET_X: float = 8.0
const GHOST_RADIUS: float = 6.0
const EGG_TOOLTIP_FILL: Color = Color(0.03, 0.02, 0.01, 0.92)
const EGG_TOOLTIP_EDGE: Color = Color(1.0, 0.82, 0.30, 0.95)
const EGG_TOOLTIP_TEXT: Color = Color(1.0, 0.90, 0.62, 1.0)
## BUILD-only route guard overlay: the gold Entrance -> Hoard path protected by
## the corridor-sale check and a paler Entrance -> Key Room path around the
## locked door. Both are view-only; no sale, placement, or sim rule reads them.
const VALIDATION_HOARD_COLOR: Color = Color(1.0, 0.78, 0.24, 0.72)
const VALIDATION_KEY_COLOR: Color = Color(1.0, 0.94, 0.62, 0.55)
const VALIDATION_ROUTE_WIDTH: float = 4.0
const VALIDATION_ROUTE_NODE_RADIUS: float = 3.0
## Hero-detected trap cue: a cool blue border breathes around the room so a
## revealed trap reads at a glance against the raw raid tilemap. Driven by
## _time and read-only `room.trap.revealed`; no pathing or sim rule reads it.
const REVEALED_TRAP_BORDER_COLOR: Color = Color(0.34, 0.78, 1.0, 1.0)
const REVEALED_TRAP_BORDER_WIDTH: float = 2.5
const REVEALED_TRAP_BORDER_MIN_ALPHA: float = 0.45
const REVEALED_TRAP_BORDER_MAX_ALPHA: float = 0.95
const REVEALED_TRAP_PULSE_PERIOD_SECONDS: float = 1.2

## View-only Hoard/Key route guard overlay. Hidden by default; enabling it only
## draws the validated paths and never changes gold, corridors, or board rules.
@export var validation_routes_visible: bool = false

var hovered_room: int = -1
var hovered_edge: Vector2i = DungeonGraph.INVALID_EDGE
## Staged corridor from the controller's two-click lock flow. Drives the in-room
## key placement tooltip and the staged-corridor copy; the controller still owns
## the click and purchase.
var armed_lock_edge: Vector2i = DungeonGraph.INVALID_EDGE
## Mirrors the controller's armed LOCK + KEY card so the corridor hover can show
## the PLACE LOCK step. Presentation-only; placement rules stay in BuildSystem.
var lock_selected: bool = false

var _time: float = 0.0
var _shake_room_id: int = -1
var _shake_start: float = -1.0
var ghost_kind: String = ""
var ghost_id: String = ""
var ghost_valid: bool = false
var _label_node: _RoomLabelNode = null


func _ready() -> void:
	BoardFont.oversample_default_sans()
	_label_node = _RoomLabelNode.new()
	_label_node.overlay = self
	_label_node.name = "RoomLabels"
	_label_node.z_as_relative = false
	_label_node.z_index = 4
	add_child(_label_node)


func _process(delta: float) -> void:
	_time += maxf(delta, 0.0)
	if _shake_room_id >= 0 and _time - _shake_start >= INVALID_SHAKE_SECONDS:
		_shake_room_id = -1
		_shake_start = -1.0
	if GameState == null:
		return
	# Animate purchasable-gap shimmer and ghost feedback in BUILD, plus the blue
	# revealed-trap border for as long as a party knows about a trap in RAID.
	if GameState.phase == GameState.Phase.BUILD or has_revealed_trap(GameState.graph):
		queue_redraw()


func _draw() -> void:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		if _label_node != null:
			_label_node.queue_redraw()
		return
	# Room fills are a BUILD affordance. Hide the tint during raids so combat
	# reads against the raw tilemap, then restore it when the build phase returns.
	var show_room_fills: bool = GameState.phase == GameState.Phase.BUILD
	_draw_corridors(graph)
	_draw_lock(graph, _time)
	if show_room_fills:
		_draw_corridor_offers(graph)
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		var rect: Rect2 = graph.room_rect_px(room_id)
		if show_room_fills:
			draw_rect(rect, _room_fill(room), true)
			draw_rect(rect, Color(0.0, 0.0, 0.0, 0.55), false, 1.0)
		if graph.is_key_room(room_id):
			# Keep the key marker visible during RAID until it is taken; hide the
			# room filter/border treatment outside BUILD.
			if not graph.key_taken:
				if show_room_fills:
					draw_rect(rect, Color(KEY_COLOR, 0.55), false, 1.5)
				_draw_key_marker(rect, _time)
		if room.trap != null and room.trap.revealed:
			_draw_revealed_trap_border(rect, _time)
		if room_id == hovered_room:
			_draw_room_hover_rim(rect, room, _time)
		# Room content/name labels are drawn by _label_node (higher z) so units
		# do not cover them.
		if room_id == hovered_room and show_room_fills:
			_draw_ghost_preview(graph, room_id)
			_draw_room_egg_tooltip(room_id)
			_draw_room_key_tooltip(room_id)
		if room_id == _shake_room_id:
			_draw_invalid_shake(rect, _time - _shake_start)
	if show_room_fills:
		_draw_lock_edge_tooltip()
	if validation_routes_visible and show_room_fills:
		_draw_validation_routes(graph)
	if _label_node != null:
		_label_node.queue_redraw()


func _draw_corridors(graph: DungeonGraph) -> void:
	for edge in graph.corridors:
		var from: Vector2 = graph.room_center_px(edge.x)
		var to: Vector2 = graph.room_center_px(edge.y)
		draw_line(from, to, CORRIDOR_COLOR, 8.0, true)


## Draws the two paths the sale guard protects. The Hoard route ignores only
## sold corridors; the Key Room route also treats the locked door as closed,
## matching RoomValidator.corridor_sale_error() without touching its rules.
func _draw_validation_routes(graph: DungeonGraph) -> void:
	var hoard_route: Array[int] = validation_route(graph, DungeonGraph.HOARD_ID)
	if hoard_route.size() > 1:
		_draw_validation_path(graph, hoard_route, VALIDATION_HOARD_COLOR)
	if graph.has_lock() and graph.key_room_id >= 0:
		var key_route: Array[int] = validation_route(
			graph, graph.key_room_id, graph.lock_edge
		)
		if key_route.size() > 1:
			_draw_validation_path(graph, key_route, VALIDATION_KEY_COLOR)


func _draw_validation_path(
	graph: DungeonGraph, route: Array[int], color: Color
) -> void:
	for index in range(1, route.size()):
		var from: Vector2 = graph.room_center_px(route[index - 1])
		var to: Vector2 = graph.room_center_px(route[index])
		draw_line(from, to, color, VALIDATION_ROUTE_WIDTH, true)
		draw_circle(from, VALIDATION_ROUTE_NODE_RADIUS, color)
	draw_circle(graph.room_center_px(route[route.size() - 1]), VALIDATION_ROUTE_NODE_RADIUS, color)


## Shortest existing-corridor path from the Entrance to [param to_id], skipping
## [param blocked_edge] when supplied. Ties resolve to the lowest room id so a
## headless check can assert the exact validated route.
static func validation_route(
	graph: DungeonGraph,
	to_id: int,
	blocked_edge: Vector2i = DungeonGraph.INVALID_EDGE
) -> Array[int]:
	if graph == null or graph.get_room(to_id) == null:
		return []
	var from_id: int = DungeonGraph.ENTRANCE_ID
	if from_id == to_id:
		return [from_id]
	var came_from: Dictionary = {}
	var visited: Dictionary = {from_id: true}
	var queue: Array[int] = [from_id]
	var index: int = 0
	while index < queue.size():
		var current: int = queue[index]
		index += 1
		for next_id in graph.corridor_neighbors(current):
			if visited.has(next_id):
				continue
			if blocked_edge != DungeonGraph.INVALID_EDGE:
				var pair := Vector2i(mini(current, next_id), maxi(current, next_id))
				if pair == blocked_edge:
					continue
			visited[next_id] = true
			came_from[next_id] = current
			if next_id == to_id:
				var route: Array[int] = [to_id]
				var step: int = to_id
				while step != from_id:
					step = int(came_from[step])
					route.append(step)
				route.reverse()
				return route
			queue.append(next_id)
	return []


## Warm rim for an open room, cool locked rim for a sealed/fixed one. Pure so a
## headless check can verify the colour without inspecting Canvas draw calls.
func room_hover_rim(room: RoomState) -> Color:
	return ROOM_HOVER_OPEN_COLOR if room.unlocked else ROOM_HOVER_SEALED_COLOR


func room_hover_glow_alpha(time: float) -> float:
	var wave: float = 0.5 + 0.5 * sin(time * TAU / ROOM_HOVER_PULSE_PERIOD_SECONDS)
	return ROOM_HOVER_GLOW_ALPHA * (0.6 + 0.4 * wave)


## Pure raid-only blue border pulse for a room whose trap a hero has spotted.
static func revealed_trap_border_alpha(time: float) -> float:
	var wave: float = 0.5 + 0.5 * sin(time * TAU / REVEALED_TRAP_PULSE_PERIOD_SECONDS)
	return lerpf(REVEALED_TRAP_BORDER_MIN_ALPHA, REVEALED_TRAP_BORDER_MAX_ALPHA, wave)


static func has_revealed_trap(graph: DungeonGraph) -> bool:
	if graph == null:
		return false
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room != null and room.trap != null and room.trap.revealed:
			return true
	return false


func _draw_revealed_trap_border(rect: Rect2, time: float) -> void:
	var alpha: float = revealed_trap_border_alpha(time)
	var rim: Color = Color(
		REVEALED_TRAP_BORDER_COLOR.r, REVEALED_TRAP_BORDER_COLOR.g,
		REVEALED_TRAP_BORDER_COLOR.b, alpha
	)
	draw_rect(rect, Color(rim.r, rim.g, rim.b, alpha * 0.12), true)
	draw_rect(rect, rim, false, REVEALED_TRAP_BORDER_WIDTH)


func _draw_room_hover_rim(rect: Rect2, room: RoomState, time: float) -> void:
	var rim: Color = room_hover_rim(room)
	var glow: Color = Color(rim.r, rim.g, rim.b, room_hover_glow_alpha(time))
	draw_rect(rect, glow, true)
	draw_rect(rect, rim, false, 2.0)


## Fired by the controller only when a placement was actually refused. The
## wobble is pure elapsed-time math so it is trivial to verify headlessly.
func shake_room(room_id: int) -> void:
	_shake_room_id = room_id
	_shake_start = _time
	queue_redraw()


func invalid_shake_active(elapsed: float) -> bool:
	return elapsed >= 0.0 and elapsed < INVALID_SHAKE_SECONDS


func invalid_shake_progress(elapsed: float) -> float:
	return clampf(elapsed / INVALID_SHAKE_SECONDS, 0.0, 1.0)


## A small damped sine jiggle that dies out over the shake window.
func invalid_shake_offset(elapsed: float, phase: float = 0.0) -> float:
	if not invalid_shake_active(elapsed):
		return 0.0
	var damp: float = 1.0 - invalid_shake_progress(elapsed)
	return sin(elapsed * TAU * INVALID_SHAKE_FREQUENCY + phase) * INVALID_SHAKE_AMPLITUDE * damp


func invalid_shake_color(elapsed: float) -> Color:
	var fade: float = 1.0 - invalid_shake_progress(elapsed)
	return Color(
		INVALID_SHAKE_COLOR.r, INVALID_SHAKE_COLOR.g, INVALID_SHAKE_COLOR.b,
		INVALID_SHAKE_COLOR.a * fade
	)


func _draw_invalid_shake(rect: Rect2, elapsed: float) -> void:
	if not invalid_shake_active(elapsed):
		return
	var color: Color = invalid_shake_color(elapsed)
	var dx: float = invalid_shake_offset(elapsed)
	var dy: float = invalid_shake_offset(elapsed, PI * 0.5)
	var jittered := Rect2(rect.position + Vector2(dx, dy), rect.size)
	draw_rect(jittered, Color(color.r, color.g, color.b, color.a * 0.22), true)
	draw_rect(jittered, color, false, 2.0)


## The one locked door: a gate bar across the corridor gap plus a padlock. Red
## while the raid must pick or fetch the key; gold once the door is open.
## While closed, the bar breathes faintly and a shine sweeps the padlock.
func lock_gate_pulse(time: float) -> float:
	var wave: float = 0.5 + 0.5 * sin(time * TAU / LOCK_PULSE_PERIOD_SECONDS)
	return LOCK_PULSE_MIN_ALPHA + (LOCK_PULSE_MAX_ALPHA - LOCK_PULSE_MIN_ALPHA) * wave


func lock_gate_color(open: bool, time: float) -> Color:
	if open:
		return LOCK_OPEN_COLOR
	return Color(
		LOCK_CLOSED_COLOR.r, LOCK_CLOSED_COLOR.g, LOCK_CLOSED_COLOR.b,
		LOCK_CLOSED_COLOR.a * lock_gate_pulse(time)
	)


## A short slash travels left-to-right across the padlock, fading at both ends
## so the wrap back to the start is invisible.
func lock_glint_progress(time: float) -> float:
	return FxMath.loop_progress(time, LOCK_GLINT_PERIOD_SECONDS)


func lock_glint_alpha(time: float) -> float:
	return FxMath.pulse_alpha(lock_glint_progress(time)) * LOCK_GLINT_ALPHA


func _draw_lock(graph: DungeonGraph, time: float) -> void:
	if not graph.has_lock():
		return
	var edge: Vector2i = graph.lock_edge
	var gap: Rect2 = graph.edge_rect_px(edge.x, edge.y)
	if gap.size == Vector2.ZERO:
		return
	var center: Vector2 = gap.get_center()
	var color: Color = LOCK_OPEN_COLOR if graph.lock_open else LOCK_CLOSED_COLOR
	var gate_color: Color = lock_gate_color(graph.lock_open, time)
	if graph.edge_is_horizontal(edge.x, edge.y):
		draw_line(
			Vector2(center.x, gap.position.y),
			Vector2(center.x, gap.end.y),
			gate_color, 3.0, true
		)
	else:
		draw_line(
			Vector2(gap.position.x, center.y),
			Vector2(gap.end.x, center.y),
			gate_color, 3.0, true
		)
	_draw_padlock(center, color, graph.lock_open, time)


func _draw_padlock(center: Vector2, color: Color, open: bool, time: float) -> void:
	draw_circle(center, 8.0, LOCK_SHADOW)
	var body := Rect2(center - Vector2(4.0, 1.0), Vector2(8.0, 6.0))
	draw_rect(body, Color(0.05, 0.04, 0.03, 0.95), true)
	draw_rect(body, color, false, 1.5)
	var shackle_center: Vector2 = center + Vector2(0.0, -4.0)
	if open:
		shackle_center.x += 2.5
	draw_arc(shackle_center, 3.0, PI, TAU, 8, color, 1.5, true)
	draw_circle(center + Vector2(0.0, 2.0), 1.0, color)
	if not open:
		var progress: float = lock_glint_progress(time)
		var alpha: float = lock_glint_alpha(time)
		if alpha > 0.01:
			var glint_x: float = body.position.x - 2.0 + progress * (body.size.x + 4.0)
			draw_line(
				Vector2(glint_x - 1.5, body.end.y - 1.0),
				Vector2(glint_x + 1.5, body.position.y + 1.0),
				Color(1.0, 1.0, 1.0, alpha), 1.2, true
			)


## The Key Room marker: a small gold key in the room's bottom-right corner.
## It floats with a gentle sine bob and sits in a soft pulsing halo so the free
## key marker reads at a glance. All three helpers are pure functions of time,
## so the bob is presentation-only and trivially checkable.
func key_marker_bob(time: float) -> float:
	return sin(time * TAU / KEY_BOB_PERIOD_SECONDS) * KEY_BOB_AMPLITUDE


func key_marker_glow_alpha(time: float) -> float:
	var wave: float = 0.5 + 0.5 * sin(time * TAU / KEY_BOB_PERIOD_SECONDS)
	return KEY_GLOW_MIN_ALPHA + (KEY_GLOW_MAX_ALPHA - KEY_GLOW_MIN_ALPHA) * wave


func key_marker_position(rect: Rect2, time: float) -> Vector2:
	var base := Vector2(rect.end.x - 13.0, rect.end.y - 9.0)
	return base + Vector2(0.0, key_marker_bob(time))


func _draw_key_marker(rect: Rect2, time: float) -> void:
	var position: Vector2 = key_marker_position(rect, time)
	# Soft gold halo behind the glyph, breathing in step with the bob.
	draw_circle(
		position, KEY_GLOW_RADIUS,
		Color(KEY_COLOR.r, KEY_COLOR.g, KEY_COLOR.b, key_marker_glow_alpha(time))
	)
	draw_circle(position, 6.0, LOCK_SHADOW)
	draw_arc(position + Vector2(-2.0, 0.0), 3.0, 0.0, TAU, 12, KEY_COLOR, 1.6, true)
	draw_line(
		position + Vector2(1.0, 0.0), position + Vector2(7.0, 0.0), KEY_COLOR, 1.6, true
	)
	draw_line(
		position + Vector2(5.0, 0.0), position + Vector2(5.0, 4.0), KEY_COLOR, 1.6, true
	)


## Faint marks in every legal purchase gap. Gold buys an unlock (one endpoint
## sealed); blue is an open-to-open routing shortcut. The hovered gap is bright.
func _draw_corridor_offers(graph: DungeonGraph) -> void:
	var pulse: float = 0.55 + 0.45 * (0.5 + 0.5 * sin(_time * 4.0))
	for room_id in graph.room_ids():
		for neighbor_id in graph.neighbors(room_id):
			if neighbor_id < room_id:
				continue
			if not RoomValidator.corridor_error(graph, room_id, neighbor_id).is_empty():
				continue
			var both_open: bool = (
				graph.get_room(room_id).unlocked and graph.get_room(neighbor_id).unlocked
			)
			var color: Color = OFFER_SHORTCUT_COLOR if both_open else OFFER_UNLOCK_COLOR
			var fill: Color = OFFER_SHORTCUT_FILL if both_open else OFFER_UNLOCK_FILL
			var width: float = 6.0
			var dash: float = 5.0
			var hovered: bool = Vector2i(room_id, neighbor_id) == hovered_edge
			if hovered:
				color = OFFER_HOVER_COLOR
				width = 8.0
				dash = 3.0
			color.a *= pulse
			fill.a *= pulse
			_draw_gap_offer_fill(graph, room_id, neighbor_id, fill)
			_draw_gap_segment(graph, room_id, neighbor_id, color, width, dash)
			_draw_gap_price_label(graph, room_id, neighbor_id, color, hovered)


## Soft tint inside a legal purchase gap. Drawn under the dashes so the gap reads
## as a slot the player can click, not just a line of faint marks.
func _draw_gap_offer_fill(
	graph: DungeonGraph, room_a: int, room_b: int, color: Color
) -> void:
	var gap: Rect2 = graph.edge_rect_px(room_a, room_b)
	if gap.size == Vector2.ZERO:
		return
	draw_rect(gap.grow(-1.0), color, true)


func _draw_gap_segment(
	graph: DungeonGraph, room_a: int, room_b: int, color: Color, width: float, dash: float = 6.0
) -> void:
	var gap: Rect2 = graph.edge_rect_px(room_a, room_b)
	if gap.size == Vector2.ZERO:
		return
	var center: Vector2 = gap.get_center()
	if graph.edge_is_horizontal(room_a, room_b):
		draw_dashed_line(
			Vector2(gap.position.x - 2.0, center.y),
			Vector2(gap.end.x + 2.0, center.y),
			color, width, dash, true, true
		)
	else:
		draw_dashed_line(
			Vector2(center.x, gap.position.y - 2.0),
			Vector2(center.x, gap.end.y + 2.0),
			color, width, dash, true, true
		)


## The corridor price sits directly on every legal gap: a tiny dark plate keeps
## "+15g" readable over the shimmer, the room fill, and the corridor dashes.
func _draw_gap_price_label(
	graph: DungeonGraph, room_a: int, room_b: int, offer_color: Color, hovered: bool
) -> void:
	var gap: Rect2 = graph.edge_rect_px(room_a, room_b)
	if gap.size == Vector2.ZERO:
		return
	var font: Font = ThemeDB.fallback_font
	var text: String = corridor_price_text()
	var text_size: Vector2 = font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, OFFER_LABEL_SIZE
	)
	var center: Vector2 = gap.get_center()
	var plate := Rect2(
		center - text_size * 0.5 - Vector2(3.0, 2.0),
		text_size + Vector2(6.0, 4.0)
	)
	draw_rect(plate, OFFER_LABEL_FILL, true)
	var edge := Color(
		offer_color.r, offer_color.g, offer_color.b, 0.95 if hovered else 0.70
	)
	draw_rect(plate, edge, false, 1.0)
	var baseline := Vector2(
		center.x - text_size.x * 0.5,
		center.y + (
			font.get_ascent(OFFER_LABEL_SIZE) - font.get_descent(OFFER_LABEL_SIZE)
		) * 0.5
	)
	draw_string(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		OFFER_LABEL_SIZE, OFFER_LABEL_HOVER_TEXT if hovered else OFFER_LABEL_TEXT
	)


## Shared price copy for the gap plates; pure read so a headless check can assert
## the label without inspecting Canvas draw calls. The leading "+" marks the gap
## as a purchase before the player has read the tutorial.
func corridor_price_text() -> String:
	return "+%dg" % DataDB.get_cost("corridor")


## Room-name/status copy is a BUILD affordance. During a RAID, both lines are
## dropped ("Room 2", "open", content labels, "· key") so combat reads against
## the tile art; the key glyph hides once a hero grabs the key, and the lock gate
## still draws. RESULTS restores them.
func _draw_label_layer(canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return
	# Labels are a BUILD affordance (room_label_texts also hides during RAID).
	if GameState.phase != GameState.Phase.BUILD:
		return
	for room_id in graph.room_ids():
		var room: RoomState = graph.get_room(room_id)
		if room == null:
			continue
		_draw_room_labels(canvas, graph.room_rect_px(room_id), room)


func room_label_texts(room: RoomState, phase: int) -> PackedStringArray:
	if phase == GameState.Phase.RAID:
		return PackedStringArray()
	return PackedStringArray([room.display_name(), _state_text(room)])


func _draw_room_labels(canvas: CanvasItem, rect: Rect2, room: RoomState) -> void:
	var labels: PackedStringArray = room_label_texts(room, GameState.phase)
	if labels.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	var name_text: String = labels[0]
	var state_text: String = labels[1]
	var name_size: Vector2 = font.get_string_size(
		name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ROOM_LABEL_SIZE
	)
	var state_size: Vector2 = font.get_string_size(
		state_text, HORIZONTAL_ALIGNMENT_LEFT, -1, STATE_LABEL_SIZE
	)
	var center: Vector2 = rect.get_center()
	var name_baseline: float = rect.position.y + 14.0
	var name_position := Vector2(center.x - name_size.x * 0.5, name_baseline)
	var state_position := Vector2(
		center.x - state_size.x * 0.5, name_baseline + STATE_LABEL_SIZE + 3.0
	)
	canvas.draw_string(
		font, name_position, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		ROOM_LABEL_SIZE, _name_color(room)
	)
	canvas.draw_string(
		font, state_position, state_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		STATE_LABEL_SIZE, Color(0.92, 0.92, 0.92, 0.86)
	)


## BUILD hover copy for a room holding incubating eggs. It answers the same
## questions as the Buy Egg hover label, right where the egg sits.
func room_tooltip(room_id: int) -> String:
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return ""
	var room: RoomState = graph.get_room(room_id)
	if room == null or room.eggs.is_empty():
		return ""
	return "FRAGILE. INCUBATES FOR 1–2 RAIDS.\nNO REFUND\nDESTROYED = NO HATCH"


## BUILD hover copy for a room under the staged lock card. It mirrors the Buy
## Egg warning: the player sees where the key can land. Placed key rooms do not
## show a hover rect/tooltip (the key glyph and HUD help already mark them).
func key_room_tooltip(room_id: int) -> String:
	if GameState.phase != GameState.Phase.BUILD or GameState.graph == null:
		return ""
	if GameState.graph.is_key_room(room_id):
		return ""
	if armed_lock_edge == DungeonGraph.INVALID_EDGE or GameState.build == null:
		return ""
	var error: String = GameState.build.can_buy_lock(
		armed_lock_edge.x, armed_lock_edge.y, room_id
	)
	if not error.is_empty():
		return ""
	return "PLACE KEY IN ROOM"


## BUILD hover copy for both halves of the LOCK + KEY flow and for the placed
## door. An armed card gets PLACE LOCK on a built corridor; after staging, the
## eligible room gets PLACE KEY HERE via key_room_tooltip(). Once bought, the
## padlock adds the wizard-pick/backtrack consequence.
func lock_edge_tooltip() -> String:
	if (
		GameState.phase != GameState.Phase.BUILD
		or GameState.graph == null
		or hovered_edge == DungeonGraph.INVALID_EDGE
	):
		return ""
	if (
		lock_selected
		and not GameState.graph.has_lock()
		and GameState.graph.has_corridor(hovered_edge.x, hovered_edge.y)
	):
		if armed_lock_edge == hovered_edge:
			return "LOCK STAGED\nNOW PLACE THE KEY"
		if armed_lock_edge == DungeonGraph.INVALID_EDGE:
			return "PLACE LOCK HERE"
	if GameState.graph.is_lock_edge(hovered_edge.x, hovered_edge.y):
		var refund: int = DataDB.get_cost("lock_and_key")
		if GameState.build != null:
			refund = GameState.build.lock_sell_refund()
		return "LOCKED DOOR\nWIZARDS MAY PICK · OTHERS USE KEY\nSELL LOCK +%dg · RE-ARM CARD" % refund
	return ""


## One shared anchor keeps the monster ghost and UnitView's PLACE HERE popup on
## the same token slot, including the small offset for an occupied room.
static func ghost_anchor(graph: DungeonGraph, room: RoomState) -> Vector2:
	var anchor: Vector2 = graph.room_center_px(room.id) + GHOST_OFFSET
	if not room.monsters.is_empty() or not room.eggs.is_empty():
		anchor.x += GHOST_OCCUPIED_OFFSET_X
	return anchor


## Translucent placement preview for the hovered room. The controller keeps the
## selection and validity in sync; this is presentation-only.
func _draw_ghost_preview(graph: DungeonGraph, room_id: int) -> void:
	if ghost_kind.is_empty() or ghost_id.is_empty():
		return
	if ghost_kind == HUD.SELECT_RESERVE or ghost_kind == HUD.SELECT_LOCK:
		return
	var room: RoomState = graph.get_room(room_id)
	if room == null:
		return
	var center: Vector2 = graph.room_center_px(room_id)
	var color: Color = Color(0.35, 0.95, 0.45, 0.55) if ghost_valid else Color(0.95, 0.35, 0.3, 0.55)
	var edge: Color = color.lightened(0.25)
	edge.a = 0.9
	match ghost_kind:
		HUD.SELECT_TRAP:
			draw_circle(center, 7.5, color)
			draw_arc(center, 7.5, 0.0, TAU, 16, edge, 1.5, true)
		HUD.SELECT_EGG:
			var shell := PackedVector2Array([
				center + Vector2(0.0, -8.0),
				center + Vector2(5.0, -3.0),
				center + Vector2(4.0, 4.0),
				center + Vector2(0.0, 7.0),
				center + Vector2(-4.0, 4.0),
				center + Vector2(-5.0, -3.0),
			])
			draw_colored_polygon(shell, color)
			draw_polyline(shell, edge, 1.2, true)
		HUD.SELECT_MONSTER:
			var anchor: Vector2 = ghost_anchor(graph, room)
			draw_circle(anchor, GHOST_RADIUS, color)
			draw_arc(anchor, GHOST_RADIUS, 0.0, TAU, 16, edge, 1.5, true)
		_:
			return
	if ghost_kind == HUD.SELECT_MONSTER or ghost_kind == HUD.SELECT_EGG or ghost_kind == HUD.SELECT_TRAP:
		var rect: Rect2 = graph.room_rect_px(room_id)
		draw_rect(rect, Color(color.r, color.g, color.b, 0.10), true)


func room_tooltip_rect(room_id: int) -> Rect2:
	return _tooltip_rect(room_id, room_tooltip(room_id))


func key_room_tooltip_rect(room_id: int) -> Rect2:
	return _tooltip_rect(room_id, key_room_tooltip(room_id))


func lock_edge_tooltip_rect() -> Rect2:
	var text: String = lock_edge_tooltip()
	if text.is_empty() or GameState.graph == null:
		return Rect2()
	var gap: Rect2 = GameState.graph.edge_rect_px(hovered_edge.x, hovered_edge.y)
	if gap.size == Vector2.ZERO:
		return Rect2()
	var width: float = maxf(gap.size.x, 150.0)
	if (
		hovered_edge != DungeonGraph.INVALID_EDGE
		and GameState.graph != null
		and GameState.graph.is_lock_edge(hovered_edge.x, hovered_edge.y)
	):
		width = maxf(width, 230.0)
	var size := Vector2(width, EGG_TOOLTIP_HEIGHT)
	return Rect2(gap.get_center() - size * 0.5, size)


func _tooltip_rect(room_id: int, text: String) -> Rect2:
	if text.is_empty():
		return Rect2()
	var graph: DungeonGraph = GameState.graph
	if graph == null:
		return Rect2()
	var rect: Rect2 = graph.room_rect_px(room_id)
	if rect.size == Vector2.ZERO:
		return Rect2()
	var size := Vector2(
		rect.size.x - EGG_TOOLTIP_INSET * 2.0, EGG_TOOLTIP_HEIGHT
	)
	return Rect2(
		Vector2(
			rect.position.x + EGG_TOOLTIP_INSET,
			rect.end.y - size.y - EGG_TOOLTIP_INSET
		),
		size
	)


func _draw_room_egg_tooltip(room_id: int) -> void:
	_draw_room_tooltip(room_id, room_tooltip(room_id))


func _draw_room_key_tooltip(room_id: int) -> void:
	_draw_room_tooltip(room_id, key_room_tooltip(room_id))


func _draw_lock_edge_tooltip() -> void:
	_draw_tooltip_box(lock_edge_tooltip_rect(), lock_edge_tooltip())


func _draw_room_tooltip(room_id: int, text: String) -> void:
	_draw_tooltip_box(_tooltip_rect(room_id, text), text)


func _draw_tooltip_box(box: Rect2, text: String) -> void:
	if text.is_empty() or box.size == Vector2.ZERO:
		return
	draw_rect(box, EGG_TOOLTIP_FILL, true)
	draw_rect(box, EGG_TOOLTIP_EDGE, false, 1.0)
	var font: Font = ThemeDB.fallback_font
	var lines: PackedStringArray = text.split("\n")
	for index in lines.size():
		var baseline := Vector2(
			box.position.x + 5.0,
			box.position.y + 12.0 + float(index) * EGG_TOOLTIP_LINE_STEP
		)
		draw_string(
			font, baseline, lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1,
			EGG_TOOLTIP_FONT_SIZE, EGG_TOOLTIP_TEXT
		)


func _state_text(room: RoomState) -> String:
	var text: String
	if room.kind == RoomState.Kind.ENTRANCE:
		text = "spawn"
	elif room.kind == RoomState.Kind.HOARD:
		text = "loot" if room.unlocked else "available"
	elif not room.unlocked:
		text = "available"
	else:
		var content: String = room.content_label()
		text = "open" if content.is_empty() else content
	if GameState.graph != null and GameState.graph.is_key_room(room.id):
		text += " · key"
	return text


func _room_fill(room: RoomState) -> Color:
	if room.kind == RoomState.Kind.ENTRANCE:
		return Color(0.25, 0.5, 0.95, 0.14)
	if room.kind == RoomState.Kind.HOARD:
		return Color(1.0, 0.78, 0.2, 0.14)
	if not room.unlocked:
		return Color(0.01, 0.02, 0.04, 0.48)
	return Color(0.3, 0.8, 0.45, 0.14)


func _name_color(room: RoomState) -> Color:
	if room.kind == RoomState.Kind.ENTRANCE:
		return Color(0.75, 0.88, 1.0, 1.0)
	if room.kind == RoomState.Kind.HOARD:
		return Color(1.0, 0.9, 0.55, 1.0)
	if not room.unlocked:
		return Color(0.66, 0.68, 0.72, 0.9)
	return Color(1.0, 1.0, 1.0, 0.95)
