extends Camera2D

## Presentation-only camera. BUILD/RESULTS frame the whole 12-room board; a raid
## zooms in to roughly half the board and follows the active party's centre. When
## the party splits far enough that heroes would leave that frame, the raid eases
## out to a just-fits full-board zoom instead of losing half the dungeon.
## Nothing here touches the simulation, so replays and fixed-step tests are
## unaffected.

const BUILD_ZOOM: float = 1.15
## Roughly half the 12-room board: about 3 columns by 2.5 rows at 1152x648.
const RAID_ZOOM: float = 2.0
## Store/BUILD framing nudge so the board sits better against the sidebar.
const STORE_VIEW_OFFSET: Vector2 = Vector2(55.0, -20.0)
## Any two living heroes this far apart trigger the full-board zoom-out.
const PARTY_SPREAD_ZOOM_PX: float = 400.0
const FOLLOW_RATE: float = 8.0
const BOARD_MARGIN_PX: float = 16.0
## Tiny screen-space kick on kill blows; a larger one for boss spawns and a
## perfect ULT. Drives `offset` only, so follow/clamp state stays untouched.
const HIT_SHAKE_PX: float = 1.6
const EVENT_SHAKE_PX: float = 3.0
const SHAKE_SECONDS: float = 0.18
const SHAKE_RATE: float = 42.0

var _board_rect: Rect2 = Rect2()
var _shake_time: float = 0.0
var _shake_duration: float = 0.0
var _shake_amplitude: float = 0.0


func _ready() -> void:
	_board_rect = board_rect_px()
	EventBus.phase_changed.connect(_on_phase_changed)
	EventBus.hero_downed.connect(_on_hero_downed)
	EventBus.unit_downed.connect(_on_unit_downed)
	EventBus.wave_spawned.connect(_on_wave_spawned)
	EventBus.ultimate_resolved.connect(_on_ultimate_resolved)
	_snap_to_phase()


func _process(delta: float) -> void:
	var raiding: bool = GameState.phase == GameState.Phase.RAID
	var target_zoom: float = _target_zoom(raiding)
	var target_position: Vector2 = _party_center() if raiding else _board_rect.get_center() + STORE_VIEW_OFFSET
	var blend: float = 1.0 - exp(-FOLLOW_RATE * delta)
	zoom = zoom.lerp(Vector2(target_zoom, target_zoom), blend)
	position = _clamp_to_board(position.lerp(target_position, blend), zoom.x)
	_apply_shake(delta)


## Full-board framing in BUILD/RESULTS, party framing in RAID. Called on every
## phase change so tests and the first raid frame do not wait for interpolation.
func _on_phase_changed(_from_phase: int, _to_phase: int) -> void:
	_snap_to_phase()


func _snap_to_phase() -> void:
	var raiding: bool = GameState.phase == GameState.Phase.RAID
	var target_zoom: float = _target_zoom(raiding)
	var target_position: Vector2 = _party_center() if raiding else _board_rect.get_center() + STORE_VIEW_OFFSET
	zoom = Vector2(target_zoom, target_zoom)
	position = _clamp_to_board(target_position, target_zoom)
	_clear_shake()


func _target_zoom(raiding: bool) -> float:
	if not raiding:
		return BUILD_ZOOM
	if _party_spread_px() >= PARTY_SPREAD_ZOOM_PX:
		return full_board_zoom()
	return RAID_ZOOM


## Just enough zoom to fit the board (plus its usual wall margin) in the current
## viewport. Capped at the normal RAID zoom so a large window never zooms in.
func full_board_zoom() -> float:
	return fit_zoom(get_viewport_rect().size, _board_rect)


static func fit_zoom(viewport_size: Vector2, board: Rect2) -> float:
	var frame: Rect2 = board.grow(BOARD_MARGIN_PX)
	var fitted: float = minf(
		viewport_size.x / maxf(frame.size.x, 1.0),
		viewport_size.y / maxf(frame.size.y, 1.0)
	)
	return clampf(fitted, 0.1, RAID_ZOOM)


## Kicks `offset` only. The followed `position` and zoom keep their own smooth
## path, so a shake can never change framing, routing, or sim timing.
func shake(amplitude: float) -> void:
	var active: bool = _shake_duration > 0.0 and _shake_time < _shake_duration
	_shake_duration = SHAKE_SECONDS
	_shake_time = 0.0
	_shake_amplitude = maxf(amplitude, _shake_amplitude) if active else amplitude


func _apply_shake(delta: float) -> void:
	if _shake_duration <= 0.0:
		return
	_shake_time += maxf(delta, 0.0)
	if _shake_time >= _shake_duration:
		_clear_shake()
		return
	var decay: float = 1.0 - _shake_time / _shake_duration
	var phase: float = _shake_time * SHAKE_RATE
	offset = Vector2(
		sin(phase * 1.7), cos(phase * 2.3)
	) * _shake_amplitude * decay


func _clear_shake() -> void:
	_shake_time = 0.0
	_shake_duration = 0.0
	_shake_amplitude = 0.0
	offset = Vector2.ZERO


func _on_hero_downed(_hero_id: int, _room_id: int) -> void:
	_raid_shake(HIT_SHAKE_PX)


func _on_unit_downed(_unit_id: int, _room_id: int) -> void:
	_raid_shake(HIT_SHAKE_PX)


func _on_ultimate_resolved(_room_id: int, band: String, _damage: int) -> void:
	if band == RhythmUltimate.BAND_PERFECT or band == RhythmUltimate.BAND_CRITICAL:
		_raid_shake(EVENT_SHAKE_PX)


## Only boss entries get the larger kick. GameState sets the RAID phase before
## emitting this, so the camera has already snapped to the new framing.
func _on_wave_spawned(_count: int) -> void:
	if GameState.phase != GameState.Phase.RAID:
		return
	var raid: RaidSim = GameState.raid
	if raid == null:
		return
	for hero in raid.heroes:
		if hero != null and hero.is_boss:
			shake(EVENT_SHAKE_PX)
			return


func _raid_shake(amplitude: float) -> void:
	if GameState.phase == GameState.Phase.RAID:
		shake(amplitude)


## Centre of every living, non-exiting hero. If the party is gone, hold the
## current frame so the camera does not jump away on the last tick.
func _party_center() -> Vector2:
	var positions: Array[Vector2] = _active_hero_positions()
	if positions.is_empty():
		return position
	var total := Vector2.ZERO
	for point in positions:
		total += point
	return total / float(positions.size())


func _active_hero_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var raid: RaidSim = GameState.raid
	if raid == null:
		return positions
	for hero in raid.heroes:
		if hero != null and hero.is_active():
			positions.append(hero.position_px)
	return positions


func _party_spread_px() -> float:
	return spread_px(_active_hero_positions())


## Largest gap between any two heroes. Pure so the 400px zoom trigger can be
## checked without a live raid; one hero (or none) has zero spread.
static func spread_px(positions: Array[Vector2]) -> float:
	var widest: float = 0.0
	for index in range(positions.size() - 1):
		for other in range(index + 1, positions.size()):
			widest = maxf(widest, positions[index].distance_to(positions[other]))
	return widest


## Keeps the frame inside the board (plus a small wall margin). When the board
## is narrower than the viewport at this zoom, keep it on-screen but honour the
## target offset (e.g. the BUILD store nudge) instead of hard-centering.
func _clamp_to_board(target: Vector2, zoom_value: float) -> Vector2:
	var frame: Rect2 = _board_rect.grow(BOARD_MARGIN_PX)
	var half: Vector2 = get_viewport_rect().size / (2.0 * zoom_value)
	var result: Vector2 = target
	var min_x: float = frame.end.x - half.x
	var max_x: float = frame.position.x + half.x
	if frame.size.x <= half.x * 2.0:
		result.x = clampf(target.x, minf(min_x, max_x), maxf(min_x, max_x))
	else:
		result.x = clampf(target.x, frame.position.x + half.x, frame.end.x - half.x)
	var min_y: float = frame.end.y - half.y
	var max_y: float = frame.position.y + half.y
	if frame.size.y <= half.y * 2.0:
		result.y = clampf(target.y, minf(min_y, max_y), maxf(min_y, max_y))
	else:
		result.y = clampf(target.y, frame.position.y + half.y, frame.end.y - half.y)
	return result


## Pixel bounds of the full 12-room lattice, including room floors only.
static func board_rect_px() -> Rect2:
	var max_tile := DungeonGraph.ROOM_ORIGIN + Vector2i(
		(DungeonGraph.COLUMNS - 1) * DungeonGraph.ROOM_STEP.x + DungeonGraph.ROOM_SIZE.x,
		(DungeonGraph.ROWS - 1) * DungeonGraph.ROOM_STEP.y + DungeonGraph.ROOM_SIZE.y
	)
	var size_tiles: Vector2i = max_tile - DungeonGraph.ROOM_ORIGIN
	return Rect2(
		Vector2(DungeonGraph.ROOM_ORIGIN) * DungeonGraph.TILE_SIZE,
		Vector2(size_tiles) * DungeonGraph.TILE_SIZE
	)
