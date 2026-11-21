extends TestBase

## Headless check for the incubation pip tick. The HUD pulses the egg count line
## when a raid hatches eggs; a plain count update never pulses. Only the label's
## pivot/scale animate, so counts, gold, phase, and selection stay untouched.
## Run: godot --headless --path . --script res://tests/test_egg_status_pulse_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var data = ctx.data
	var dungeon = ctx.dungeon
	var hud = ctx.hud
	if state == null or data == null or dungeon == null or hud == null:
		_finish()
		return

	var label: Label = hud.egg_status_label
	_check(label != null, "the HUD owns the incubation line")
	if label == null:
		_finish()
		return

	# A direct pulse swells the line and settles it back to normal scale.
	hud.set_egg_status(2, 1)
	_check(label.text == "2 incubating · 1 reserve", "the line reports the current counts")
	_check(at_rest(label), "the line starts at rest scale")
	hud.pulse_egg_status()
	_check(
		hud._egg_status_pulse_tween != null and hud._egg_status_pulse_tween.is_valid(),
		"a pulse starts a tween"
	)
	await create_timer(hud.EGG_STATUS_PULSE_SECONDS * 0.25).timeout
	await process_frame
	_check(label.scale.x > 1.0, "the line swells during the pulse")
	_check(label.pivot_offset.x == 0.0, "the pulse pivots from the label's left edge")
	await create_timer(hud.EGG_STATUS_PULSE_SECONDS + 0.1).timeout
	await process_frame
	_check(at_rest(label), "the line settles back to normal scale")
	_check(hud._egg_status_pulse_tween == null, "the pulse tween is cleared on finish")

	# A plain count refresh (a purchase, not a hatch) never pulses.
	hud.set_egg_status(1, 2)
	_check(at_rest(label) and hud._egg_status_pulse_tween == null, "a plain count update does not pulse")

	# Wiring: a hatched egg at RESULTS -> BUILD fires the pulse through the controller.
	var egg_def = data.get_egg_def("slime_egg")
	_check(egg_def != null, "the slime egg def loads")
	if egg_def == null:
		_finish()
		return
	var egg := EggState.new(egg_def, 1, 9101)
	var room: RoomState = state.graph.get_room(1)
	_check(room != null, "a content room exists for the egg")
	if room == null:
		_finish()
		return
	room.eggs.append(egg)
	state._set_phase(state.Phase.RESULTS)
	var controller: Node = dungeon
	controller._finish_results()
	_check(not state.last_hatched.is_empty(), "the completed raid hatches the egg")
	_check(state.build.reserve.size() == 1, "the hatch joins the reserve")
	_check(label.text == "0 incubating · 1 reserve", "the line reflects the new counts")
	_check(
		hud._egg_status_pulse_tween != null and hud._egg_status_pulse_tween.is_valid(),
		"the hatch fires the incubation pulse"
	)
	await create_timer(hud.EGG_STATUS_PULSE_SECONDS + 0.1).timeout
	await process_frame
	_check(at_rest(label), "the hatch pulse settles back to normal scale")

	_check(hud._selected_kind == hud.SELECT_NONE, "the pulse selects no stock")
	_check(state.phase == state.Phase.BUILD, "the pulse leaves the phase alone")
	_check(state.run.gold == 120, "the pulse spends no gold")
	_finish("Incubation pip tick checks passed (swell/restore, no plain-count pulse, hatch wiring).")
