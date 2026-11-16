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

var _board_rect: Rect2 = Rect2()


func _ready() -> void:
	_board_rect = board_rect_px()
	EventBus.phase_changed.connect(_on_phase_changed)
	_snap_to_phase()


func _process(delta: float) -> void:
	var raiding: bool = GameState.phase == GameState.Phase.RAID
	var target_zoom: float = RAID_ZOOM if raiding else BUILD_ZOOM
	var target_position: Vector2 = _party_center() if raiding else _board_rect.get_center()
	var blend: float = 1.0 - exp(-FOLLOW_RATE * delta)
	zoom = zoom.lerp(Vector2(target_zoom, target_zoom), blend)
	position = _clamp_to_board(position.lerp(target_position, blend), zoom.x)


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
