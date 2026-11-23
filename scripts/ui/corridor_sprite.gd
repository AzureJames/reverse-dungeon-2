class_name CorridorSprite
extends Sprite2D

## Reusable square corridor-floor sprite. One instance is spawned per corridor
## in the graph — both the free starting L and later purchases — now that the
## tilemap-baked connectors are gone (§4.3 PLAN.md). The art is lifted straight
## from the same `dungeon_tiles.png` atlas; this is presentation only — the graph
## owns the real link and the sim never sees the sprite.
##
## The old baked connectors used atlas columns 2 and 4 (column 3 is the middle
## filler for wider runs), so the reusable piece draws both halves as one centred
## unit. Side-by-side gaps take rows 10-12; stacked-room gaps only have one tile
## of height, so they take rows 10-11: the extra top row is the lintel, and the
## bottom stays anchored to the gap.

const TILE_SIZE: int = DungeonGraph.TILE_SIZE
const TILE_SHEET: Texture2D = preload("res://dungeon_tiles.png")
const CONNECTOR_LEFT_COLUMN: int = 2
const CONNECTOR_RIGHT_COLUMN: int = 4
const CONNECTOR_TOP_ROW: int = 10
const SIDE_BY_SIDE_ROWS: int = 3
const STACKED_ROWS: int = 2
## Textures stay centred on the gap; these offsets snap them to the same tile
## grid as the baked art instead of leaving a half-tile seam.
const SIDE_BY_SIDE_Y_OFFSET: float = float(TILE_SIZE) * 0.5
const STACKED_Y_OFFSET: float = -float(TILE_SIZE) * 0.5

const SPAWN_FADE_SECONDS: float = 0.18
const TRAIL_FADE_SECONDS: float = 0.38
const TRAIL_COLOR: Color = Color(1.0, 0.86, 0.36, 0.95)
const TRAIL_WIDTH: float = 2.0

var edge: Vector2i = DungeonGraph.INVALID_EDGE
var _right_tile: Sprite2D = null


## Places the sprite in the gap between [param room_a] and [param room_b] and
## picks the side-by-side or stacked connector variant to match the board.
func configure(p_edge: Vector2i, graph: DungeonGraph) -> void:
	edge = p_edge
	var gap: Rect2 = graph.edge_rect_px(edge.x, edge.y)
	if gap.size == Vector2.ZERO:
		visible = false
		return
	var side_by_side: bool = graph.edge_is_horizontal(edge.x, edge.y)
	var rows: int = SIDE_BY_SIDE_ROWS if side_by_side else STACKED_ROWS
	var y_offset: float = SIDE_BY_SIDE_Y_OFFSET if side_by_side else STACKED_Y_OFFSET
	var half_tile: float = float(TILE_SIZE) * 0.5
	centered = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture = _tile_texture(CONNECTOR_LEFT_COLUMN, CONNECTOR_TOP_ROW, rows)
	offset = Vector2(-half_tile, y_offset)
	if _right_tile == null:
		_right_tile = Sprite2D.new()
		_right_tile.name = "RightTile"
		_right_tile.centered = true
		_right_tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_right_tile)
	_right_tile.position = Vector2(half_tile, y_offset)
	_right_tile.texture = _tile_texture(CONNECTOR_RIGHT_COLUMN, CONNECTOR_TOP_ROW, rows)
	position = gap.get_center()
	_setup_trail(gap, side_by_side, y_offset)
	visible = true


## Brief fade plus a gold streak along the gap so a fresh purchase reads at a
## glance. Starting links rely on the fade alone (no purchase streak); both are
## transient, and the graph still owns the link.
func play_spawn(with_trail: bool = true) -> void:
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, SPAWN_FADE_SECONDS)
	var trail: Line2D = get_node_or_null("PurchaseTrail") as Line2D
	if not with_trail:
		if trail != null:
			trail.queue_free()
		return
	if trail != null:
		var trail_tween := create_tween()
		trail_tween.tween_property(
			trail, "modulate:a", 0.0, TRAIL_FADE_SECONDS
		).set_ease(Tween.EASE_IN)
		trail_tween.tween_callback(trail.queue_free)


func _tile_texture(column: int, top_row: int, rows: int) -> AtlasTexture:
	var tile := AtlasTexture.new()
	tile.atlas = TILE_SHEET
	tile.region = Rect2(
		Vector2(column * TILE_SIZE, top_row * TILE_SIZE),
		Vector2(TILE_SIZE, rows * TILE_SIZE)
	)
	return tile


func _setup_trail(gap: Rect2, side_by_side: bool, y_offset: float) -> void:
	var stale: Node = get_node_or_null("PurchaseTrail")
	if stale != null:
		stale.queue_free()
	var trail := Line2D.new()
	trail.name = "PurchaseTrail"
	trail.width = TRAIL_WIDTH
	trail.default_color = TRAIL_COLOR
	var center := Vector2(0.0, y_offset)
	if side_by_side:
		trail.points = PackedVector2Array([
			center + Vector2(0.0, -gap.size.y * 0.5),
			center + Vector2(0.0, gap.size.y * 0.5),
		])
	else:
		trail.points = PackedVector2Array([
			center + Vector2(-gap.size.x * 0.5, 0.0),
			center + Vector2(gap.size.x * 0.5, 0.0),
		])
	add_child(trail)
