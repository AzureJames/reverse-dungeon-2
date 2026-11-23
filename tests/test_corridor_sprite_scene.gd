extends SceneTree

## Headless check for the reusable corridor sprite. Every graph corridor gets
## one: the five free starting links (no purchase streak) and any bought links
## (with a streak). The starting L's baked tilemap art is gone, so this also
## checks those connector tiles are erased while the entrance still reaches the
## Hoard. Side-by-side gaps reuse the old 3-row art; stacked gaps add a top
## lintel row. Sales and new runs remove only the sprites that no longer exist.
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

	# The baked connectors are gone, but the starting graph still reaches the exit.
	var main: TileMapLayer = dungeon.get_node_or_null("TileMapLayer") as TileMapLayer
	_check(main != null, "the main tilemap layer exists")
	var baked: int = 0
	if main != null:
		for c in main.get_used_cells():
			var a: Vector2i = main.get_cell_atlas_coords(c)
			if (a.x == 2 or a.x == 4) and (a.y == 10 or a.y == 11):
				baked += 1
	_check(baked == 0, "no tilemap-baked starting connector tiles remain")
	_check(
		state.graph.is_reachable(DungeonGraph.ENTRANCE_ID, DungeonGraph.HOARD_ID),
		"the Hoard is still reachable from the entrance without baked art"
	)
	_check(
		layer.get_child_count() == DungeonGraph.STARTING_CORRIDORS.size(),
		"each free starting corridor gets a sprite"
	)
	for edge in DungeonGraph.STARTING_CORRIDORS:
		_check(_sprite_for(layer, edge) != null, "starting corridor %s has a sprite" % str(edge))
		_check(
			_sprite_for(layer, edge) != null
			and _sprite_for(layer, edge).get_node_or_null("PurchaseTrail") == null,
			"a free starting link has no gold purchase streak"
		)

	# Side-by-side rooms use the 3-row connector, snapped to the old tile rows.
	_check(
		state.build.buy_corridor(4, 5), "buy the 4-5 shortcut"
	)
	await _settle()
	_check(layer.get_child_count() == DungeonGraph.STARTING_CORRIDORS.size() + 1,
		"a bought corridor adds one sprite")
	var sprite = _sprite_for(layer, Vector2i(4, 5))
	_check(sprite != null, "the bought sprite tracks its edge")
	if sprite == null:
		_finish()
		return
	var wide_edge: Vector2i = Vector2i(4, 5)
	var atlas: AtlasTexture = sprite.texture as AtlasTexture
	_check(atlas != null, "the sprite reuses the tile-sheet atlas")
	if atlas != null:
		_check(
			atlas.region.size == Vector2(16.0, 48.0),
			"side-by-side corridors use the 3-row square-tile connector"
		)
	var right_tile = sprite.get_node_or_null("RightTile")
	_check(right_tile != null, "the connector draws both tile halves")
	if right_tile != null:
		var right_atlas: AtlasTexture = right_tile.texture as AtlasTexture
		_check(
			right_atlas != null and right_atlas.region.size == Vector2(16.0, 48.0),
			"the right half uses the same connector rows"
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
		"the side-by-side connector snaps to the tile rows"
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
	_check(layer.get_child_count() == DungeonGraph.STARTING_CORRIDORS.size() + 2,
		"a second bought corridor adds a second sprite")
	var flat_sprite = _sprite_for(layer, Vector2i(0, 3))
	_check(flat_sprite != null, "the stacked corridor has its own sprite")
	if flat_sprite != null:
		var flat_atlas: AtlasTexture = flat_sprite.texture as AtlasTexture
		_check(
			flat_atlas != null and flat_atlas.region.size == Vector2(16.0, 32.0),
			"stacked corridors add a top row to the one-row connector"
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

	# Selling removes exactly that sprite; starting links keep theirs.
	_check(state.build.sell_corridor(4, 5), "sell the 4-5 corridor")
	await _settle()
	_check(layer.get_child_count() == DungeonGraph.STARTING_CORRIDORS.size() + 1,
		"the sold corridor loses its sprite")
	_check(_sprite_for(layer, Vector2i(4, 5)) == null, "the 4-5 sprite is gone")
	_check(_sprite_for(layer, Vector2i(0, 3)) != null, "the other bought sprite stays")
	for edge in DungeonGraph.STARTING_CORRIDORS:
		_check(_sprite_for(layer, edge) != null, "starting corridor %s keeps its sprite" % str(edge))

	# A fresh board replaces the graph; old sprites must clear with it.
	state.new_run(24)
	await _settle()
	_check(layer.get_child_count() == DungeonGraph.STARTING_CORRIDORS.size(),
		"a new run clears bought sprites and restores the starting L")
	for edge in DungeonGraph.STARTING_CORRIDORS:
		_check(_sprite_for(layer, edge) != null, "new-run starting corridor %s has a sprite" % str(edge))

	_finish()


func _sprite_for(layer: Node, edge: Vector2i):
	for child in layer.get_children():
		if child.edge == edge:
			return child
	return null


func _settle() -> void:
	## Let the presentation layer's _process() reconcile after a graph change.
	await process_frame
	await process_frame


func _finish() -> void:
	if _failures == 0:
		print("Corridor sprite checks passed (starting L, bought variants, trail, sale, new run).")
		quit(0)
	else:
		push_error("Corridor sprite checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
