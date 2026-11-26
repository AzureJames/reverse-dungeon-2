extends SceneTree

## Headless check for presentation-only VFX: trap activation bursts and the
## ULT circle/preview view feeds. Trap effects are driven by the existing
## EventBus.trap_activated signal; the sim never reads the layer. Progress helpers
## on RhythmUltimate feed RaidView's ring and parked preview hold (covered in test_m2).
## Run: godot --headless --path . --script res://tests/test_vfx_scene.gd

const RhythmUltimateScript = preload("res://scripts/systems/rhythm_ultimate.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var state = root.get_node_or_null("GameState")
	var bus = root.get_node_or_null("EventBus")
	_check(state != null and bus != null, "GameState and EventBus autoloads exist")
	if state == null or bus == null:
		_finish()
		return
	state.new_run(17)

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame
	dungeon.set_process(false)

	var vfx = dungeon.get_node_or_null("VfxLayer")
	_check(vfx != null, "the runtime VfxLayer exists")
	if vfx == null:
		_finish()
		return

	# Trap bursts map to three silhouettes without touching trap rules.
	var center := Vector2(140.0, 180.0)
	var expected := {
		"spike_pit": "spikes",
		"silent_maw": "spikes",
		"skullsplitter": "spikes",
		"choke_vent": "gas",
		"gas_vent": "gas",
		"boulder": "dust",
		"unknown_trap": "spikes",
	}
	for trap_id in expected.keys():
		vfx.spawn_trap_effect(center, trap_id)
		var fx: Node = vfx.get_child(vfx.get_child_count() - 1)
		_check(str(fx.get("trap_id")) == trap_id, "%s keeps its trap id" % trap_id)
		_check(
			str(fx.get("kind")) == str(expected[trap_id]),
			"%s uses the %s silhouette" % [trap_id, expected[trap_id]]
		)
		_check(fx.position == center, "%s anchors at the world position" % trap_id)

	# The controller maps the existing bus event to the new effect.
	var before: int = _trap_fx_count(vfx)
	bus.emit_signal("trap_activated", 1, "gas_vent")
	_check(_trap_fx_count(vfx) == before + 1, "trap_activated spawns one trap effect")
	var signal_fx: Node = vfx.get_child(vfx.get_child_count() - 1)
	_check(
		signal_fx.position == state.graph.room_center_px(1),
		"the bus effect anchors at the firing room"
	)

	# The transient effects clean themselves up after their short lifetime.
	await create_timer(0.7).timeout
	_check(_trap_fx_count(vfx) == 0, "trap effects free themselves after the burst")

	# Circle feedback: the fill fades in, then better bands grow a larger target
	# while the zone colours stay keyed to the sim's multiplier thresholds. The
	# script comes from the live node so this SceneTree test does not compile the
	# autoload-dependent RaidView script before the autoloads are registered.
	var raid_view_node: Node2D = dungeon.get_node("RaidView") as Node2D
	var raid_view_script: Script = raid_view_node.get_script()
	_check(raid_view_script != null, "the RaidView script is available for pure checks")
	if raid_view_script == null:
		_finish()
		return
	# The ring/bar draw at the same screen-centre anchor as the result stamps, and
	# that anchor re-resolves as the RAID camera moves.
	var anchor_before: Vector2 = raid_view_node.call("ult_center_local")
	_check(
		anchor_before.is_equal_approx(VfxLayer.center_local(raid_view_node)),
		"the ULT minigame uses the shared viewport-centre anchor"
	)
	var camera: Camera2D = dungeon.get_node("Camera2D") as Camera2D
	if camera != null:
		camera.set_process(false)
		camera.position += Vector2(32.0, 0.0)
		await process_frame
		var anchor_after: Vector2 = raid_view_node.call("ult_center_local")
		_check(
			not is_equal_approx(anchor_after.x, anchor_before.x),
			"the ULT anchor follows the RAID camera"
		)
		camera.set_process(true)
	var circle_constants: Dictionary = raid_view_script.get_script_constant_map()
	_check(
		is_equal_approx(
			float(circle_constants.get("CIRCLE_FILL_ALPHA", -1.0)), 1.0
		)
			and is_equal_approx(raid_view_script.call("circle_fill_alpha", 0.0), 1.0),
		"the circle fill is opaque from the start"
	)
	_check(
		is_equal_approx(raid_view_script.call("circle_fill_alpha", 0.95), 1.0)
			and is_equal_approx(raid_view_script.call("circle_fill_alpha", 1.0), 1.0),
		"the circle fill stays opaque through the peak and overshoot"
	)
	_check(
		is_equal_approx(float(circle_constants.get("CIRCLE_TRACK_ALPHA", -1.0)), 1.0)
			and is_equal_approx(
				float(circle_constants.get("CIRCLE_BACK_COLOR", Color()).a), 1.0
			),
		"the colour track and ring backing are opaque"
	)
	var shadow_offsets: Array = circle_constants.get("CIRCLE_TEXT_SHADOW_OFFSETS", [])
	_check(
		is_equal_approx(
			float(circle_constants.get("CIRCLE_TEXT_SHADOW_OFFSET", 0.0)), 2.0
		)
			and is_equal_approx(
				float(circle_constants.get("CIRCLE_TEXT_SHADOW", Color()).a), 1.0
			)
			and shadow_offsets.size() == 8
			and shadow_offsets.has(Vector2(2.0, 2.0))
			and shadow_offsets.has(Vector2(-2.0, -2.0)),
		"circle labels use a hard 2px opaque font shadow"
	)
	_check(
		not circle_constants.has("CIRCLE_LABEL_PAD_X")
			and not circle_constants.has("CIRCLE_LABEL_PAD_Y"),
		"there is no rectangle plate behind the circle labels"
	)
	_check(
		int(circle_constants.get("METER_LABEL_FONT_SIZE", -1)) == 14
			and is_equal_approx(
				float(circle_constants.get("METER_LABEL_COLOR", Color()).a), 1.0
			)
			and is_equal_approx(
				float(circle_constants.get("METER_LABEL_PREVIEW_COLOR", Color()).a), 1.0
			),
		"the bar prompt shares the circle's opaque shadowed font style"
	)
	_check(
		raid_view_script.call("circle_fill_width", RhythmUltimate.CIRCLE_PEAK)
			> raid_view_script.call("circle_fill_width", RhythmUltimate.CIRCLE_STRONG)
			and raid_view_script.call("circle_fill_width", RhythmUltimate.CIRCLE_STRONG)
			> raid_view_script.call("circle_fill_width", RhythmUltimate.CIRCLE_STEADY)
			and raid_view_script.call("circle_fill_width", RhythmUltimate.CIRCLE_STEADY)
			> raid_view_script.call("circle_fill_width", RhythmUltimate.CIRCLE_EARLY),
		"better bands draw a thicker circle target"
	)
	_check(
		raid_view_script.call("circle_draw_radius", RhythmUltimate.CIRCLE_PEAK)
			> raid_view_script.call("circle_draw_radius", RhythmUltimate.CIRCLE_EARLY)
			and raid_view_script.call("circle_draw_radius", RhythmUltimate.CIRCLE_LATE)
			== raid_view_script.call("circle_draw_radius", RhythmUltimate.CIRCLE_EARLY),
		"the peak arc bulges outward while a late tap stays on the base ring"
	)
	# Band colours: red first half, yellow next, lime strong, bright-green peak,
	# and a maroon too-late overshoot on the last sliver.
	var early_color: Color = raid_view_script.call(
		"circle_band_color", RhythmUltimate.CIRCLE_EARLY
	)
	var steady_color: Color = raid_view_script.call(
		"circle_band_color", RhythmUltimate.CIRCLE_STEADY
	)
	var strong_color: Color = raid_view_script.call(
		"circle_band_color", RhythmUltimate.CIRCLE_STRONG
	)
	var peak_color: Color = raid_view_script.call(
		"circle_band_color", RhythmUltimate.CIRCLE_PEAK
	)
	var late_color: Color = raid_view_script.call(
		"circle_band_color", RhythmUltimate.CIRCLE_LATE
	)
	_check(
		early_color.r > 0.8 and early_color.g < 0.3 and early_color.b < 0.3,
		"the first half of the circle reads red"
	)
	_check(
		steady_color.r > 0.9 and steady_color.g > 0.8 and steady_color.b < 0.3,
		"the next part reads yellow"
	)
	_check(
		strong_color.g > 0.9 and strong_color.r > 0.3 and strong_color.r < 0.8
			and strong_color.b < 0.4,
		"the strong band reads lime"
	)
	_check(
		peak_color.g > 0.9 and peak_color.r < 0.3 and peak_color.b < 0.5,
		"the peak band reads bright green"
	)
	_check(
		late_color.r > 0.4 and late_color.r < 0.8 and late_color.g < 0.2
			and late_color.b < 0.3,
		"the last few pixels read maroon as the too-late overshoot"
	)
	# Preview hold: the marker pulses in place and only starts moving once the
	# one real sweep begins, so the bar never appears to run twice.
	var pulse_start: float = raid_view_script.call("preview_marker_pulse", 0.0)
	var pulse_mid: float = raid_view_script.call("preview_marker_pulse", 0.5)
	var pulse_end: float = raid_view_script.call("preview_marker_pulse", 1.0)
	_check(
		pulse_mid > pulse_start and is_equal_approx(pulse_start, pulse_end),
		"the parked preview marker pulses in place during the hold"
	)
	var spans: Dictionary = circle_constants.get("CIRCLE_BAND_SPANS", {})
	var late_start: float = RhythmUltimate.CIRCLE_LATE_START
	var tail_end: float = float(raid_view_script.call("circle_overshoot_tail_end"))
	_check(
		not circle_constants.has("CIRCLE_VIEW_OVERSHOOT_START")
			and float(spans[RhythmUltimate.CIRCLE_EARLY][1]) == RhythmUltimate.CIRCLE_STEADY_START
			and float(spans[RhythmUltimate.CIRCLE_STEADY][0]) == RhythmUltimate.CIRCLE_STEADY_START
			and float(spans[RhythmUltimate.CIRCLE_STEADY][1]) == RhythmUltimate.CIRCLE_STRONG_START
			and float(spans[RhythmUltimate.CIRCLE_STRONG][0]) == RhythmUltimate.CIRCLE_STRONG_START
			and float(spans[RhythmUltimate.CIRCLE_STRONG][1]) == RhythmUltimate.CIRCLE_PEAK_START
			and float(spans[RhythmUltimate.CIRCLE_PEAK][0]) == RhythmUltimate.CIRCLE_PEAK_START
			and float(spans[RhythmUltimate.CIRCLE_PEAK][1]) == late_start
			and float(spans[RhythmUltimate.CIRCLE_LATE][0]) == late_start
			and float(spans[RhythmUltimate.CIRCLE_LATE][1]) == tail_end,
		"green pays x2.5 until the sim's late boundary; maroon starts exactly there"
	)
	# The too-late cue is a thick dark-outlined maroon cap of 5px past 100%.
	# No paid boundary moves, and no maroon is drawn before the late boundary.
	var tail_px: float = float(raid_view_script.call("circle_overshoot_tail_px"))
	var tail_constant: float = float(circle_constants.get("CIRCLE_OVERSHOOT_TAIL_PX", -1.0))
	var radius: float = float(circle_constants.get("CIRCLE_RADIUS", -1.0))
	_check(
		is_equal_approx(tail_constant, 5.0)
			and is_equal_approx(tail_px, 5.0)
			and tail_end > late_start
			and is_equal_approx((tail_end - late_start) * TAU * radius, 5.0),
		"the too-late cap runs 5px past the 100% endpoint and starts there"
	)
	_check(
		late_color.a == 1.0
			and is_equal_approx(
				float(circle_constants.get("CIRCLE_BACK_COLOR", Color()).a), 1.0
			)
			and float(circle_constants.get("CIRCLE_TARGET_WIDTH", 0.0)) > 0.0,
		"the overshoot cap uses opaque maroon over a dark backing"
	)

	_finish()


func _trap_fx_count(vfx: Node) -> int:
	var count: int = 0
	for child in vfx.get_children():
		if child.has_method("setup"):
			count += 1
	return count


func _finish() -> void:
	if _failures == 0:
		print("VFX checks passed (trap bursts, bus wiring, cleanup, circle fill cues).")
		quit(0)
	else:
		push_error("VFX checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
