extends TestBase

## Headless check for button press squash. Buy Monster, Buy Egg, and START NEXT
## WAVE compress on button_down and spring back on button_up. Only scale/pivot are
## animated; the existing pressed() handlers still own every build/raid rule.
## Run: godot --headless --path . --script res://tests/test_button_press_squash_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var hud = ctx.hud
	if state == null or hud == null:
		_finish()
		return

	await _check_squash(hud.action_button, "START NEXT WAVE")
	await _check_squash(hud.monster_buttons.get("slime", null), "Buy Monster")
	await _check_squash(hud.monster_egg_buttons.get("slime", null), "Buy Egg")

	# A disabled Buy Monster button (egg-only row) never squashes.
	var disabled: Button = hud.monster_buttons.get("dragon_whelp", null)
	_check(disabled != null and disabled.disabled, "Dragon Whelp's Buy Monster is disabled")
	if disabled != null:
		disabled.button_down.emit()
		await create_timer(0.08).timeout
		await process_frame
		_check(at_rest(disabled), "a disabled Buy Monster button does not squash")
		disabled.button_up.emit()

	_check(hud._selected_kind == hud.SELECT_NONE, "press visuals select no stock")
	_check(state.phase == state.Phase.BUILD, "press visuals leave the phase alone")
	_check(state.run.gold == 120, "press visuals spend no gold")
	_finish("Button press squash checks passed (three actions, release, disabled no-op).")


func _check_squash(button: Button, label: String) -> void:
	_check(button != null, "%s exists" % label)
	if button == null:
		return
	_check(at_rest(button), "%s starts at rest" % label)
	button.button_down.emit()
	await create_timer(0.08).timeout
	await process_frame
	_check(
		button.scale.x < 0.99 and button.scale.y < 0.99,
		"%s compresses on press" % label
	)
	_check(button.pivot_offset.y > 0.0, "%s pivots near its baseline" % label)
	button.button_up.emit()
	await create_timer(0.14).timeout
	await process_frame
	_check(at_rest(button), "%s springs back on release" % label)
