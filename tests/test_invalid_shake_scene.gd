extends TestBase

## Headless check for the invalid-placement shake: a refused placement (full
## monster slots or trap-XOR) gives the room a short damped red wobble. The
## wobble is pure elapsed-time math and never touches gold, slots, or phase.
## Run: godot --headless --path . --script res://tests/test_invalid_shake_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	if state == null or dungeon == null:
		_finish()
		return
	var overlay = dungeon.get_node_or_null("BuildOverlay")
	if overlay == null:
		_finish()
		return

	# Pure shake shape: active only in-window, damped, fades to transparent.
	var total: float = overlay.INVALID_SHAKE_SECONDS
	_check(overlay.invalid_shake_active(0.0), "the shake starts active")
	_check(overlay.invalid_shake_active(total * 0.5), "the shake runs mid-window")
	_check(not overlay.invalid_shake_active(total + 0.01), "the shake ends on time")
	_check(not overlay.invalid_shake_active(-0.1), "a negative elapsed is inactive")
	_check(overlay.invalid_shake_progress(total * 0.5) == 0.5, "progress tracks elapsed")
	_check(overlay.invalid_shake_progress(total * 2.0) == 1.0, "progress clamps at 1")
	var early: float = absf(overlay.invalid_shake_offset(total * 0.05))
	var late: float = absf(overlay.invalid_shake_offset(total * 0.85))
	_check(early > 0.0, "the wobble moves early on")
	_check(early > late, "the wobble damps out over the window")
	_check(overlay.invalid_shake_offset(total + 0.01) == 0.0, "no wobble outside the window")
	_check(
		overlay.invalid_shake_color(0.0).a > overlay.invalid_shake_color(total * 0.8).a,
		"the red shake fades"
	)

	# A full room refuses a fifth monster and shakes. Top up for four slimes at
	# their rescaled 26g price (the 95g start no longer covers all four).
	var room: RoomState = state.graph.get_room(1)
	state.run.earn(50)
	for i in 4:
		_check(state.build.place_monster(1, "slime"), "fill room 1 with slime %d" % (i + 1))
	_check(room.monsters.size() == 4, "room 1 holds four monsters")
	var gold_before: int = state.run.gold
	dungeon.select_stock("monster", "slime")
	var fail_room: RoomState = state.graph.get_room(1)
	dungeon._place_selected_monster(fail_room)
	_check(room.monsters.size() == 4, "the fifth monster is refused")
	_check(state.run.gold == gold_before, "the refusal spends no gold")
	_check(overlay._shake_room_id == 1, "the full room shakes")
	_check(state.phase == state.Phase.BUILD, "the shake leaves the phase alone")

	# The shake clears itself once its window elapses.
	overlay._process(total + 0.05)
	_check(overlay._shake_room_id == -1, "the shake clears after its window")

	# Trap-XOR also refuses a monster and shakes that room. Reset the Hoard so
	# the 25g trap is affordable here.
	state.run.gold = 50
	var trap_room: RoomState = state.graph.get_room(2)
	_check(state.build.place_trap(2, "spike_pit"), "place a trap in room 2")
	_check(trap_room.monsters.is_empty(), "the trap room holds no monsters")
	dungeon.select_stock("monster", "slime")
	dungeon._place_selected_monster(trap_room)
	_check(trap_room.monsters.is_empty(), "trap-XOR refuses the monster")
	_check(overlay._shake_room_id == 2, "the trap room shakes too")
	_finish("Invalid placement shake checks passed (damped red wobble, full + trap-XOR triggers, no rule reads).")
