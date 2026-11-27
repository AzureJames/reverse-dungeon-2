extends TestBase

## Headless check for the Souls count-up. A run-end award rolls the HUD plate
## from the pre-award total up to the new one; explicit updates snap and cancel
## any in-flight roll. Only the label text animates — the total is already banked.
## Run: godot --headless --path . --script res://tests/test_souls_roll_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	var hud = ctx.hud
	if state == null or dungeon == null or hud == null:
		_finish()
		return

	var label: Label = hud.souls_label
	_check(label != null, "the HUD owns the Souls plate label")
	if label == null:
		_finish()
		return

	# An explicit Souls update snaps with no animation.
	hud.set_souls(10)
	_check(label.text == "SOULS · 10", "set_souls snaps to the total")
	_check(hud._souls_roll_tween == null, "set_souls starts no roll")

	# A roll climbs from the old total to the new one, then clears its tween.
	hud.roll_souls(10, 18)
	_check(hud._souls_roll_tween != null and hud._souls_roll_tween.is_valid(), "a roll starts a tween")
	_check(label.text == "SOULS · 10", "the roll begins at the old total")
	await create_timer(hud.SOULS_ROLL_SECONDS * 0.3).timeout
	await process_frame
	var mid: int = _souls_shown(label.text)
	_check(mid > 10 and mid < 18, "the total rolls upward over time")
	await create_timer(hud.SOULS_ROLL_SECONDS + 0.1).timeout
	await process_frame
	_check(label.text == "SOULS · 18", "the roll lands exactly on the new total")
	_check(hud._souls_roll_tween == null, "the roll tween is cleared on finish")

	# A refresh that repeats the already-banked target must not cut the roll
	# short while the run-end beat is still on screen.
	state._set_phase(state.Phase.RUN_END)
	hud.set_souls(18)
	hud.roll_souls(10, 18)
	await create_timer(hud.SOULS_ROLL_SECONDS * 0.25).timeout
	await process_frame
	hud.set_souls(18)
	_check(hud._souls_roll_tween != null and hud._souls_roll_tween.is_valid(), "a matching refresh keeps the roll alive")
	var mid_after_refresh: int = _souls_shown(label.text)
	_check(mid_after_refresh > 10 and mid_after_refresh < 18, "a matching refresh does not snap the plate")
	await create_timer(hud.SOULS_ROLL_SECONDS + 0.1).timeout
	await process_frame
	_check(label.text == "SOULS · 18", "the preserved roll still lands on the total")
	state._set_phase(state.Phase.BUILD)

	# An explicit update cancels an in-flight roll and cannot be overwritten by it.
	hud.roll_souls(18, 40)
	hud.set_souls(25)
	_check(label.text == "SOULS · 25", "set_souls snaps even mid-roll")
	_check(hud._souls_roll_tween == null, "set_souls kills the in-flight roll")
	await create_timer(hud.SOULS_ROLL_SECONDS + 0.1).timeout
	await process_frame
	_check(label.text == "SOULS · 25", "the killed roll never overwrites the snapped total")

	# A decrease never rolls (awards only).
	hud.roll_souls(25, 10)
	_check(hud._souls_roll_tween == null and label.text == "SOULS · 25", "a downward change snaps")

	# Wiring: the run-end handler rolls from (total - award) up to the total.
	state.last_souls_award = 7
	state.run.souls = 20
	state.end_reason = "hoard_empty"
	state._set_phase(state.Phase.RUN_END)
	var controller: Node = dungeon
	controller._on_raid_ended({})
	_check(hud._souls_roll_tween != null and hud._souls_roll_tween.is_valid(), "run end starts the roll")
	_check(label.text == "SOULS · 13", "the roll starts at the pre-award total")
	await create_timer(hud.SOULS_ROLL_SECONDS + 0.1).timeout
	await process_frame
	_check(label.text == "SOULS · 20", "the run-end roll lands on the awarded total")
	_check(state.run.souls == 20, "the animation never changes the banked Souls")
	_check(state.phase == state.Phase.RUN_END, "the animation leaves the phase alone")
	_finish("Souls count-up checks passed (roll, snap cancel, no down-roll, run-end wiring).")


func _souls_shown(text: String) -> int:
	var parts: PackedStringArray = text.split("·")
	if parts.size() < 2:
		return -1
	return int(parts[1].strip_edges())
