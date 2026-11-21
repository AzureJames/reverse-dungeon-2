extends SceneTree

## Headless check for the reusable bought-corridor sprite. The starting L's
## connectors are baked into the tilemap and get no sprite; each purchased link
## spawns one square-tile sprite at its gap, snapped to the same tile grid.
## Side-by-side gaps reuse the baked 3-row art; stacked gaps add a top lintel
## row so the connector is not short. A gold purchase streak fades out on spawn.
## Sales and new runs remove the sprites so they never drift from the graph.
## Run: godot --headless --path . --script res://tests/test_corridor_sprite_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	state.new_run(23)

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await _settle()

	var layer: Node = dungeon.get_node_or_null("CorridorSprites")
	_check(layer != null, "the scene owns a CorridorSprites layer")
	if layer == null:
		_finish()
		return
	_check(layer.get_child_count() == 0, "the free starting L adds no sprites")

	# Side-by-side rooms use the 3-row connector, snapped to the baked tile rows.
	_check(
		state.build.buy_corridor(4, 5), "buy the 4-5 shortcut"
	)
	await _settle()
	_check(layer.get_child_count() == 1, "one sprite spawns for the bought corridor")
	var sprite = layer.get_child(0)
	var wide_edge: Vector2i = Vector2i(4, 5)
	_check(sprite.edge == wide_edge, "the sprite tracks the bought edge")
	var atlas: AtlasTexture = sprite.texture as AtlasTexture
	_check(atlas != null, "the sprite reuses the tile-sheet atlas")
	if atlas != null:
		_check(
			atlas.region.size == Vector2(16.0, 48.0),
			"side-by-side corridors use the baked 3-row square-tile connector"
		)
	var right_tile = sprite.get_node_or_null("RightTile")
	_check(right_tile != null, "the connector draws both baked tile halves")
	if right_tile != null:
		var right_atlas: AtlasTexture = right_tile.texture as AtlasTexture
		_check(
			right_atlas != null and right_atlas.region.size == Vector2(16.0, 48.0),
			"the right half uses the same baked connector rows"
		)
		_check(
			is_equal_approx(right_tile.position.y, sprite.offset.y),
			"both connector halves share the tile-grid row offset"
		)
		_check(
			is_equal_approx(right_tile.position.x, 8.0),
			"the right half sits one tile to the right"
		)
	var gap: Rect2 = state.graph.edge_rect_px(wide_edge.x, wide_edge.y)
	_check(
		sprite.position.is_equal_approx(gap.get_center()),
		"the sprite sits at the gap centre"
	)
	var wide_top: float = sprite.position.y + sprite.offset.y - 24.0
	_check(
		is_equal_approx(wide_top, gap.position.y + 32.0),
		"the side-by-side connector snaps to the starting L's tile rows"
	)

	var trail: Line2D = sprite.get_node_or_null("PurchaseTrail") as Line2D
	_check(trail != null, "the purchase spawns a gold gap streak")
	if trail != null:
		_check(trail.points.size() == 2, "the streak runs the length of the gap")
		_check(
			trail.default_color.r > 0.9
				and trail.default_color.g > 0.8
				and trail.default_color.b < 0.5,
			"the streak uses the warm purchase palette"
		)
	await create_timer(0.5).timeout
	_check(
		sprite.get_node_or_null("PurchaseTrail") == null,
		"the purchase streak fades out and cleans itself up"
	)
	_check(
		is_instance_valid(sprite) and sprite.modulate.a > 0.99,
		"the connector stays visible after the streak clears"
	)

	# Stacked rooms add a lintel row above the one-tile gap.
	_check(state.build.buy_corridor(0, 3), "buy the 0-3 vertical unlock")
	await _settle()
	_check(layer.get_child_count() == 2, "a second bought corridor adds a second sprite")
	var flat_sprite = null
	for child in layer.get_children():
		if child.edge == Vector2i(0, 3):
			flat_sprite = child
	_check(flat_sprite != null, "the stacked corridor has its own sprite")
	if flat_sprite != null:
		var flat_atlas: AtlasTexture = flat_sprite.texture as AtlasTexture
		_check(
			flat_atlas != null and flat_atlas.region.size == Vector2(16.0, 32.0),
			"stacked corridors add a top row to the baked one-row connector"
		)
		var flat_right: AtlasTexture = (
			flat_sprite.get_node_or_null("RightTile").texture as AtlasTexture
		)
		_check(
			flat_right != null and flat_right.region.size == Vector2(16.0, 32.0),
			"the stacked connector's right half matches the lintel art"
		)
		_check(
			is_equal_approx(flat_sprite.offset.y, -8.0),
			"the stacked connector grows upward, keeping its bottom in the gap"
		)
		var flat_gap: Rect2 = state.graph.edge_rect_px(0, 3)
		var flat_top: float = flat_sprite.position.y + flat_sprite.offset.y - 16.0
		_check(
			is_equal_approx(flat_top, flat_gap.position.y - 16.0),
			"the lintel sits one tile above the stacked-room gap"
		)

	# Selling removes exactly that sprite; starting links keep none.
	_check(state.build.sell_corridor(4, 5), "sell the 4-5 corridor")
	await _settle()
	_check(layer.get_child_count() == 1, "the sold corridor loses its sprite")
	var remaining = layer.get_child(0)
	_check(remaining.edge == Vector2i(0, 3), "the other bought corridor keeps its sprite")

	# A fresh board replaces the graph; old sprites must clear with it.
	state.new_run(24)
	await _settle()
	_check(layer.get_child_count() == 0, "a new run clears all bought-corridor sprites")

	_finish()


func _settle() -> void:
	## Let the presentation layer's _process() reconcile after a graph change.
	await process_frame
	await process_frame


func _finish() -> void:
	if _failures == 0:
		print("Bought-corridor sprite checks passed (spawn, variants, trail, sale, new run).")
		quit(0)
	else:
		push_error("Bought-corridor sprite checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
