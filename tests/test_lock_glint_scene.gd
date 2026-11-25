extends TestBase

## Headless check for the lock glint. The closed gate bar breathes faintly red
## and a short shine sweeps the padlock; both are pure functions of the overlay's
## _time clock. The open lock is steady gold. No lock, board, or build rule reads
## the animation.
## Run: godot --headless --path . --script res://tests/test_lock_glint_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	var overlay = dungeon.get_node_or_null("BuildOverlay") if dungeon != null else null
	if state == null or dungeon == null or overlay == null:
		_finish()
		return

	# The closed gate pulse breathes between its min and max alpha.
	var lo: float = overlay.lock_gate_pulse(overlay.LOCK_PULSE_PERIOD_SECONDS * 0.75)
	var hi: float = overlay.lock_gate_pulse(overlay.LOCK_PULSE_PERIOD_SECONDS * 0.25)
	_check(TestHelpers.approx(lo, overlay.LOCK_PULSE_MIN_ALPHA, 0.001), "the gate pulse dims to its minimum")
	_check(TestHelpers.approx(hi, overlay.LOCK_PULSE_MAX_ALPHA, 0.001), "the gate pulse brightens to its maximum")
	_check(lo < hi, "the closed gate visibly breathes")

	# The open lock is steady: no pulse tint, exactly the open color.
	var open_gate: Color = overlay.lock_gate_color(true, 0.3)
	_check(open_gate.is_equal_approx(overlay.LOCK_OPEN_COLOR), "an open gate keeps its gold color")
	var closed_a: Color = overlay.lock_gate_color(false, 0.0)
	var closed_b: Color = overlay.lock_gate_color(false, overlay.LOCK_PULSE_PERIOD_SECONDS * 0.25)
	_check(
		is_equal_approx(closed_a.r, overlay.LOCK_CLOSED_COLOR.r)
		and is_equal_approx(closed_a.g, overlay.LOCK_CLOSED_COLOR.g)
		and is_equal_approx(closed_a.b, overlay.LOCK_CLOSED_COLOR.b),
		"the closed gate stays red"
	)
	_check(closed_b.a > closed_a.a, "the closed gate's alpha changes over time")
	_check(closed_a.a <= 1.0 and closed_b.a <= 1.0, "the pulse never exceeds full alpha")

	# The glint sweep stays in [0,1), advances, and wraps cleanly.
	var start: float = overlay.lock_glint_progress(0.0)
	var mid: float = overlay.lock_glint_progress(overlay.LOCK_GLINT_PERIOD_SECONDS * 0.5)
	var wrapped: float = overlay.lock_glint_progress(overlay.LOCK_GLINT_PERIOD_SECONDS + 0.1)
	_check(TestHelpers.approx(start, 0.0, 0.001), "the glint starts at the left edge")
	_check(TestHelpers.approx(mid, 0.5, 0.001), "the glint crosses the padlock")
	_check(wrapped > 0.0 and wrapped < 0.1, "the glint wraps to a fresh sweep")
	_check(
		overlay.lock_glint_progress(overlay.LOCK_GLINT_PERIOD_SECONDS * 0.5 + 0.01) > mid,
		"the glint travels left to right"
	)

	# Its brightness fades at both ends so the wrap is invisible.
	var fade_in: float = overlay.lock_glint_alpha(0.0)
	var peak: float = overlay.lock_glint_alpha(overlay.LOCK_GLINT_PERIOD_SECONDS * 0.5)
	var fade_out: float = overlay.lock_glint_alpha(overlay.LOCK_GLINT_PERIOD_SECONDS)
	_check(TestHelpers.approx(fade_in, 0.0, 0.001) and TestHelpers.approx(fade_out, 0.0, 0.001), "the glint fades at both ends")
	_check(TestHelpers.approx(peak, overlay.LOCK_GLINT_ALPHA, 0.001), "the glint peaks mid-sweep")

	# The driver is live in BUILD: _time advances, so the drawn glint changes.
	var gold_before: int = state.run.gold
	_check(state.graph.set_lock(4, 5, 1), "a lock can be installed for the glint")
	var edge_before: Vector2i = state.graph.lock_edge
	var open_before: bool = state.graph.lock_open
	var time_before: float = overlay._time
	var pulse_before: float = overlay.lock_gate_pulse(time_before)
	var glint_before: float = overlay.lock_glint_progress(time_before)
	await create_timer(0.12).timeout
	await process_frame
	_check(overlay._time > time_before, "the overlay clock advances in BUILD")
	_check(
		not TestHelpers.approx(overlay.lock_gate_pulse(overlay._time), pulse_before, 0.001),
		"the drawn gate pulse changes as the clock advances"
	)
	_check(
		not TestHelpers.approx(overlay.lock_glint_progress(overlay._time), glint_before, 0.001),
		"the drawn glint changes as the clock advances"
	)
	_check(state.run.gold == gold_before, "the glint spends no gold")
	_check(state.graph.lock_edge == edge_before, "the glint leaves the lock edge alone")
	_check(state.graph.lock_open == open_before, "the glint never opens the door")
	_check(state.phase == state.Phase.BUILD, "the glint leaves the phase alone")
	_finish("Lock glint checks passed (gate breath, steady open lock, glint sweep/fade, live driver).")
