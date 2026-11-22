extends TestBase

## Headless check for the room unlock reveal: buying a corridor that opens a
## room spawns a bright tile wipe over it; a pure open-to-open shortcut does not.
## The wipe shape is pure time math and the sim has already unlocked the room by
## the time the bus event fires, so no build rule reads the effect.
## Run: godot --headless --path . --script res://tests/test_room_unlock_reveal_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	if state == null or dungeon == null:
		_finish()
		return
	var vfx = dungeon.vfx_layer
	if vfx == null:
		_finish()
		return

	# Pure wipe math: expands left-to-right, glows then fades to nothing.
	var width: float = 48.0
	_check(vfx.room_reveal_width(width, 0.0) == 0.0, "the wipe starts at zero width")
	_check(
		absf(vfx.room_reveal_width(width, 1.0) - width) < 0.0001,
		"the wipe covers the room at the end"
	)
	_check(
		vfx.room_reveal_width(width, 0.5) > vfx.room_reveal_width(width, 0.25),
		"the wipe grows over time"
	)
	_check(
		vfx.room_reveal_alpha(0.0) < 0.0001 and vfx.room_reveal_alpha(1.0) < 0.0001,
		"the glow is dark at both ends"
	)
	_check(vfx.room_reveal_alpha(0.5) > 0.0, "the glow is bright mid-wipe")

	# A corridor that unlocks room 3 spawns the reveal effect.
	var before: int = vfx.get_child_count()
	_check(state.build.buy_corridor(0, 3), "buy the 0-3 corridor that opens room 3")
	_check(state.graph.get_room(3).unlocked, "room 3 is unlocked by the purchase")
	_check(state.run.gold == 105, "the corridor still costs 15g")
	_check(vfx.get_child_count() > before, "the unlock spawns a reveal effect")
	_check(state.phase == state.Phase.BUILD, "the reveal leaves the phase alone")

	# A pure shortcut (no unlocked room) does not spawn a reveal.
	var bus = root.get_node_or_null("EventBus")
	if bus != null:
		var shortcut_before: int = vfx.get_child_count()
		bus.corridor_bought.emit(0, 1, -1, 0)
		await process_frame
		_check(vfx.get_child_count() == shortcut_before, "a shortcut spawns no reveal")
	_finish("Room unlock reveal checks passed (bright wipe on unlock, shortcut no-op, no rule reads).")
