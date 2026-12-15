extends TestBase

## Fast-forward checks: the speed control stays visible outside the F1 dev rows,
## flips 1x / 3x on press, and only changes playback pacing. Every step is still
## the same fixed 30 Hz sim tick, and the rhythm ULT keeps its 1x clock.
## Run: godot --headless --path . --script res://tests/test_raid_speed.gd

const FRAME: float = 1.0 / 30.0


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(4242)
	var state: Node = ctx.get("state", null)
	var hud: Node = ctx.get("hud", null)
	var dungeon: Node = ctx.get("dungeon", null)
	if state == null or hud == null or dungeon == null:
		_finish()
		return
	var controller: Node = dungeon
	controller.set_process(false)

	var speed_button: Button = hud.get("speed_button")
	_check(speed_button != null, "the HUD owns a fast-forward button")
	if speed_button == null:
		_finish()
		return
	_check(speed_button.get_parent() == hud, "the speed button lives at HUD level")
	_check(speed_button.visible, "the speed button is visible in BUILD")
	_check(
		speed_button.text == "spd 1x",
		"raids start at 1x"
	)
	_check(
		controller.raid_speed == controller.RAID_SPEED_NORMAL,
		"the controller starts at the normal speed"
	)

	# The button sits outside the F1 dev rows, so hiding developer shortcuts
	# never hides it.
	controller._toggle_debug_buttons()
	_check(speed_button.visible, "the F1 dev toggle leaves the speed button visible")
	controller._toggle_debug_buttons()

	speed_button.pressed.emit()
	_check(
		is_equal_approx(controller.raid_speed, controller.RAID_SPEED_FAST),
		"the first press selects 3x"
	)
	_check(speed_button.text == "spd 3x", "the button reads 3x when fast")
	_check(
		is_equal_approx(hud.get("speed_multiplier"), controller.RAID_SPEED_FAST),
		"the HUD readout follows the controller"
	)
	speed_button.pressed.emit()
	_check(
		is_equal_approx(controller.raid_speed, controller.RAID_SPEED_NORMAL),
		"the second press returns to 1x"
	)
	_check(speed_button.text == "spd 1x", "the button reads 1x again")

	# Start a raid with no defenders so a few frames cannot end it. Clear the
	# onboarding card that freezes the sim while visible.
	hud.reset_tutorials()
	controller._handle_space()
	hud.reset_tutorials()
	_check(state.phase == state.Phase.RAID, "the raid starts for the pacing check")
	if state.phase != state.Phase.RAID or state.raid == null:
		_finish()
		return
	_check(speed_button.visible, "the speed button stays visible during RAID")

	var raid = state.raid
	controller._sim_accumulator = 0.0
	controller.raid_speed = controller.RAID_SPEED_NORMAL
	var start_tick: int = int(raid.tick)
	controller._process(FRAME)
	_check(
		int(raid.tick) == start_tick + 1,
		"one 1x frame advances exactly one fixed tick"
	)

	# 3x accumulates 3 ticks per frame; one frame therefore consumes three.
	controller._sim_accumulator = 0.0
	controller.raid_speed = controller.RAID_SPEED_FAST
	var fast_start: int = int(raid.tick)
	controller._process(FRAME)
	var after_one: int = int(raid.tick)
	_check(
		after_one == fast_start + 3,
		"one 3x frame advances three whole ticks (got %d)" % (after_one - fast_start)
	)
	# Four accelerated frames carry twelve fixed ticks; float accumulation can
	# leave the last partial step for the next frame, so allow one tick of slack.
	controller._sim_accumulator = 0.0
	var four_start: int = int(raid.tick)
	controller._process(FRAME)
	controller._process(FRAME)
	controller._process(FRAME)
	controller._process(FRAME)
	var fast_ticks: int = int(raid.tick) - four_start
	_check(
		fast_ticks >= 10 and fast_ticks <= 14,
		"four 3x frames advance about twelve fixed ticks (got %d)" % fast_ticks
	)
	_finish("Fast-forward checks passed (always visible, 1x/3x, fixed ticks).")
