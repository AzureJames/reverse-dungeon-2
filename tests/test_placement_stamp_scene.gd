extends TestBase

## Headless check for the BUILD placement stamp: a freshly placed token lands
## flat, overshoots tall, then settles, and a short dust ring expands+fades at
## its spot. The controller triggers both only after a successful buy. All shape
## math is pure, so no build/gold/phase rule reads the animation.
## Run: godot --headless --path . --script res://tests/test_placement_stamp_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	if state == null or dungeon == null:
		_finish()
		return
	var view = dungeon.get_node_or_null("UnitView")
	var vfx = dungeon.vfx_layer
	if view == null or vfx == null:
		_finish()
		return

	# Token squash: rest -> flat on landing -> tall overshoot -> settle.
	var total: float = view.PLACEMENT_STAMP_SECONDS
	_check(view.placement_squash(0.0) == 1.0, "an unstamped token rests at scale 1")
	_check(
		absf(view.placement_squash(total) - view.PLACEMENT_SQUASH_FLAT) < 0.0001,
		"a fresh token lands flat"
	)
	_check(
		absf(view.placement_squash(total * 0.55) - view.PLACEMENT_SQUASH_TALL) < 0.0001,
		"the token overshoots tall"
	)
	_check(
		absf(view.placement_squash(total * 0.05) - 1.0) < 0.05,
		"the token settles back to 1"
	)

	# Dust ring: grows from min to max radius and fades to nothing.
	_check(
		vfx.placement_ring_radius(0.0) == vfx.PLACEMENT_RING_MIN_RADIUS
		and absf(vfx.placement_ring_radius(1.0) - vfx.PLACEMENT_RING_MAX_RADIUS) < 0.0001,
		"the dust ring expands from min to max radius"
	)
	_check(vfx.placement_ring_radius(0.5) > vfx.placement_ring_radius(0.25), "the ring eases outward")
	_check(
		vfx.placement_ring_alpha(0.0) > vfx.placement_ring_alpha(0.5)
		and vfx.placement_ring_alpha(1.0) == 0.0,
		"the dust ring fades out"
	)

	# A successful placement stamps the token and spawns a dust ring.
	dungeon.select_stock("monster", "skeleton")
	var room: RoomState = state.graph.get_room(1)
	var gold_before: int = state.run.gold
	var children_before: int = vfx.get_child_count()
	dungeon._place_selected_monster(room)
	_check(room.monsters.size() == 1, "the skeleton is placed")
	if room.monsters.is_empty():
		_finish()
		return
	var monster_id: int = room.monsters[0].instance_id
	_check(view._placement_stamps.has(monster_id), "the new token is stamped")
	_check(vfx.get_child_count() > children_before, "a dust ring is spawned")
	_check(state.run.gold == gold_before - 60, "the monster still costs 60g")
	_check(state.phase == state.Phase.BUILD, "the stamp leaves the phase alone")

	# The stamp decays away, leaving no permanent animation state.
	view._process(view.PLACEMENT_STAMP_SECONDS + 0.05)
	_check(not view._placement_stamps.has(monster_id), "the stamp clears when it finishes")
	_finish("Placement stamp checks passed (squash, dust ring, success-only trigger, no economy reads).")
