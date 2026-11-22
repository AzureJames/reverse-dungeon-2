extends TestBase

## Headless check for the room hover rim light. An open room gets a warm gold
## rim; a sealed/fixed room gets a cool locked rim. The soft fill glow breathes
## gently from the overlay's _time clock. All helpers are pure, so no board,
## corridor, gold, or phase rule reads the animation.
## Run: godot --headless --path . --script res://tests/test_room_hover_rim_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	var overlay = dungeon.get_node_or_null("BuildOverlay") if dungeon != null else null
	if state == null or dungeon == null or overlay == null:
		_finish()
		return

	# An unlocked room reads warm; a sealed room reads cool.
	var gold_before: int = state.run.gold
	var open_room: RoomState = state.graph.get_room(0)
	var sealed_room: RoomState = state.graph.get_room(3)
	_check(open_room != null and sealed_room != null, "open and sealed rooms exist")
	if open_room != null and sealed_room != null:
		_check(open_room.unlocked, "the entrance-side room is open")
		_check(not sealed_room.unlocked, "the far room starts sealed")
		_check(
			overlay.room_hover_rim(open_room).is_equal_approx(overlay.ROOM_HOVER_OPEN_COLOR),
			"an open room's hover rim is warm gold"
		)
		_check(
			overlay.room_hover_rim(sealed_room).is_equal_approx(overlay.ROOM_HOVER_SEALED_COLOR),
			"a sealed room's hover rim is cool locked blue"
		)
		_check(
			not overlay.room_hover_rim(open_room).is_equal_approx(
				overlay.room_hover_rim(sealed_room)
			),
			"open and sealed rims are visually distinct"
		)
		# Flipping the room's unlocked flag flips the rim; the board itself is untouched.
		var open_before: bool = sealed_room.unlocked
		sealed_room.unlocked = true
		_check(
			overlay.room_hover_rim(sealed_room).is_equal_approx(overlay.ROOM_HOVER_OPEN_COLOR),
			"unlocking a room switches its rim to warm"
		)
		sealed_room.unlocked = open_before
		_check(state.run.gold == gold_before, "the rim flip spends no gold")

	# The glow breathes between its min and max alpha, looped on its period.
	var lo: float = overlay.room_hover_glow_alpha(overlay.ROOM_HOVER_PULSE_PERIOD_SECONDS * 0.75)
	var hi: float = overlay.room_hover_glow_alpha(overlay.ROOM_HOVER_PULSE_PERIOD_SECONDS * 0.25)
	_check(lo < hi, "the hover glow pulses")
	_check(hi <= overlay.ROOM_HOVER_GLOW_ALPHA + 0.0001, "the glow never exceeds its cap")
	_check(lo > 0.0, "the glow never vanishes")

	# Hover state is presentation-only: setting it leaves phase/gold/board intact.
	var phase_before = state.phase
	overlay.hovered_room = 3
	await process_frame
	_check(overlay.hovered_room == 3, "the hovered room is tracked")
	_check(state.phase == phase_before, "the hover leaves the phase alone")
	_check(state.run.gold == gold_before, "the hover leaves gold alone")
	_finish("Room hover rim checks passed (warm/cool rims, breathing glow, no rule reads).")
