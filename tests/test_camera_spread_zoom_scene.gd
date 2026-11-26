extends TestBase

## Headless check for the presentation-only split-party zoom. A raid starts at
## the normal 2.0x follow zoom; when any two living heroes are ~400px apart the
## camera eases to a just-fits full-board zoom and centres the board. Regrouping
## restores the close framing. No raid or build rule reads camera state.
## Run: godot --headless --path . --script res://tests/test_camera_spread_zoom_scene.gd


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(17)
	var state = ctx.state
	var dungeon = ctx.dungeon
	var camera = dungeon.get_node_or_null("Camera2D") if dungeon != null else null
	if state == null or camera == null:
		_finish("Split-party zoom checks failed (no camera).")
		return
	camera.set_process(false)  # drive snaps directly for deterministic checks

	_check(state.start_raid(), "a level-1 raid starts for the zoom check")
	var raid = state.raid
	if raid == null:
		_finish("Split-party zoom checks failed (no raid).")
		return
	var heroes: Array = []
	for hero in raid.heroes:
		if hero != null and hero.is_active():
			heroes.append(hero)
	_check(heroes.size() >= 2, "the wave has at least two heroes to split")

	var pair: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(400.0, 0.0)]
	var spread: float = float(camera.call("spread_px", pair))
	_check(is_equal_approx(spread, 400.0), "the spread helper measures the largest hero gap")
	pair[1] = Vector2(399.0, 0.0)
	_check(
		float(camera.call("spread_px", pair)) < 400.0,
		"a gap just under the trigger stays below it"
	)
	var empty: Array[Vector2] = []
	_check(
		float(camera.call("spread_px", empty)) == 0.0,
		"one hero or none has zero spread"
	)

	var center: Vector2 = camera.board_rect_px().get_center()
	var full_zoom: float = float(camera.call("full_board_zoom"))
	_check(
		full_zoom < float(camera.RAID_ZOOM) and full_zoom > 0.0,
		"the full-board zoom is wider than the normal raid framing"
	)

	# Just under 400px keeps the close raid camera.
	heroes[0].position_px = center + Vector2(-199.0, 0.0)
	heroes[1].position_px = center + Vector2(199.0, 0.0)
	camera._snap_to_phase()
	_check(
		is_equal_approx(camera.zoom.x, float(camera.RAID_ZOOM)),
		"a party under 400px apart keeps the close raid zoom"
	)

	# At roughly 400px the camera pulls back just enough to frame the board.
	heroes[0].position_px = center + Vector2(-200.0, 0.0)
	heroes[1].position_px = center + Vector2(200.0, 0.0)
	camera._snap_to_phase()
	_check(
		is_equal_approx(camera.zoom.x, full_zoom),
		"a 400px split zooms out to the just-fits full-board framing"
	)
	_check(
		camera.position.distance_to(center) < 0.5,
		"the full-board frame centres the dungeon"
	)

	# Regrouping restores the close framing without touching the sim.
	var ticks_before: int = int(raid.tick)
	heroes[1].position_px = center + Vector2(20.0, 0.0)
	camera._snap_to_phase()
	_check(
		is_equal_approx(camera.zoom.x, float(camera.RAID_ZOOM)),
		"regrouping restores the close raid zoom"
	)
	_check(
		int(raid.tick) == ticks_before,
		"camera reframing never steps the raid"
	)

	_finish("Split-party zoom checks passed (400px trigger, full-board fit, no sim changes).")
