extends Camera2D

## Presentation-only camera. BUILD/RESULTS frame the whole 12-room board; a raid
## zooms in to roughly half the board and follows the active party's centre.
## Nothing here touches the simulation, so replays and fixed-step tests are
## unaffected.

const BUILD_ZOOM: float = 1.2
## Roughly half the 12-room board: about 3 columns by 2.5 rows at 1152x648.
const RAID_ZOOM: float = 2.0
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
	var target_zoom: float = RAID_ZOOM if raiding else BUILD_ZOOM
	var target_position: Vector2 = _party_center() if raiding else _board_rect.get_center()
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
	var target_zoom: float = RAID_ZOOM if raiding else BUILD_ZOOM
	var target_position: Vector2 = _party_center() if raiding else _board_rect.get_center()
	zoom = Vector2(target_zoom, target_zoom)
	position = _clamp_to_board(target_position, target_zoom)
	_clear_shake()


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
	if band == RhythmUltimate.BAND_PERFECT:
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
	var raid: RaidSim = GameState.raid
	if raid == null:
		return position
	var total := Vector2.ZERO
	var count: int = 0
	for hero in raid.heroes:
		if hero == null or not hero.is_active():
			continue
		total += hero.position_px
		count += 1
	if count == 0:
		return position
	return total / float(count)


## Keeps the frame inside the board (plus a small wall margin). When the board
## is narrower than the viewport at this zoom, centre that axis instead.
func _clamp_to_board(target: Vector2, zoom_value: float) -> Vector2:
	var frame: Rect2 = _board_rect.grow(BOARD_MARGIN_PX)
	var half: Vector2 = get_viewport_rect().size / (2.0 * zoom_value)
	var result: Vector2 = target
	if frame.size.x <= half.x * 2.0:
		result.x = frame.get_center().x
	else:
		result.x = clampf(target.x, frame.position.x + half.x, frame.end.x - half.x)
	if frame.size.y <= half.y * 2.0:
		result.y = frame.get_center().y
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
