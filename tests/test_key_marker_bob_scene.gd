extends TestBase

## Headless check for the Key Room marker gold bob. The key glyph floats with a
## gentle sine bob and sits in a soft pulsing halo; both are pure functions of
## time advanced by the overlay's _process. No board, lock, or build rule reads
## the animation.
## Run: godot --headless --path . --script res://tests/test_key_marker_bob_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	var overlay = dungeon.get_node_or_null("BuildOverlay") if dungeon != null else null
	if state == null or dungeon == null or overlay == null:
		_finish()
		return

	var rect: Rect2 = state.graph.room_rect_px(1)
	_check(rect.size != Vector2.ZERO, "a room rect exists for the marker")

	# The bob oscillates symmetrically around zero, stays within its amplitude,
	# and repeats every period.
	_check(absf(overlay.key_marker_bob(0.0)) < 0.001, "the bob starts at rest")
	var saw_up: bool = false
	var saw_down: bool = false
	var peak: float = 0.0
	for step in 24:
		var value: float = overlay.key_marker_bob(
			float(step) / 24.0 * overlay.KEY_BOB_PERIOD_SECONDS
		)
		saw_up = saw_up or value > 0.1
		saw_down = saw_down or value < -0.1
		peak = maxf(peak, absf(value))
	_check(saw_up and saw_down, "the bob rises and falls over one period")
	_check(
		peak <= overlay.KEY_BOB_AMPLITUDE + 0.001
		and _approx(peak, overlay.KEY_BOB_AMPLITUDE, 0.05),
		"the bob reaches but does not exceed its amplitude"
	)
	_check(
		_approx(
			overlay.key_marker_bob(0.3),
			overlay.key_marker_bob(0.3 + overlay.KEY_BOB_PERIOD_SECONDS),
			0.0001
		),
		"the bob loops on its period"
	)

	# The halo breathes between its min and max alpha, in step with the bob.
	var lo: float = overlay.key_marker_glow_alpha(overlay.KEY_BOB_PERIOD_SECONDS * 0.75)
	var hi: float = overlay.key_marker_glow_alpha(overlay.KEY_BOB_PERIOD_SECONDS * 0.25)
	_check(
		_approx(lo, overlay.KEY_GLOW_MIN_ALPHA, 0.001),
		"the halo dims to its minimum alpha"
	)
	_check(
		_approx(hi, overlay.KEY_GLOW_MAX_ALPHA, 0.001),
		"the halo brightens to its maximum alpha"
	)
	_check(lo < hi, "the halo visibly pulses")

	# The glyph position applies the bob to its resting spot and stays in-room.
	var resting: Vector2 = overlay.key_marker_position(rect, 0.0)
	var phase_a: Vector2 = overlay.key_marker_position(
		rect, overlay.KEY_BOB_PERIOD_SECONDS * 0.25
	)
	var phase_b: Vector2 = overlay.key_marker_position(
		rect, overlay.KEY_BOB_PERIOD_SECONDS * 0.75
	)
	_check(
		phase_a.y > resting.y and phase_b.y < resting.y,
		"the glyph floats to either side of its resting height"
	)
	_check(
		phase_a.x == resting.x and phase_b.x == resting.x,
		"the bob is vertical only"
	)
	_check(
		rect.has_point(phase_a) and rect.has_point(phase_b),
		"the marker stays inside the room"
	)

	# The driver is live in BUILD: _time advances, so the drawn bob changes.
	var gold_before: int = state.run.gold
	_check(state.graph.set_lock(4, 5, 1), "a lock/key pair can be installed for the marker")
	var key_before: int = state.graph.key_room_id
	var lock_before: Vector2i = state.graph.lock_edge
	_check(state.graph.is_key_room(1), "the room is marked as the Key Room")
	var time_before: float = overlay._time
	var bob_before: float = overlay.key_marker_bob(time_before)
	await create_timer(0.12).timeout
	await process_frame
	_check(overlay._time > time_before, "the overlay clock advances in BUILD")
	_check(
		not _approx(overlay.key_marker_bob(overlay._time), bob_before, 0.001),
		"the drawn bob changes as the clock advances"
	)
	_check(state.run.gold == gold_before, "the bob spends no gold")
	_check(state.graph.key_room_id == key_before, "the bob leaves the key room alone")
	_check(state.graph.lock_edge == lock_before, "the bob leaves the lock alone")
	_check(state.phase == state.Phase.BUILD, "the bob leaves the phase alone")
	_finish("Key Room marker bob checks passed (sine bob, pulsing halo, in-room position, live driver).")


func _approx(a: float, b: float, tolerance: float) -> bool:
	return absf(a - b) <= tolerance
