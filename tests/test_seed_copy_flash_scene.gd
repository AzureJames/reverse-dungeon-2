extends TestBase

## Headless check for the seed copy flash. Pressing COPY flashes the button and
## briefly shows COPIED on the card, then restores both. Only the button/card
## visuals animate — the seed, clipboard, and run state stay untouched.
## Run: godot --headless --path . --script res://tests/test_seed_copy_flash_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var dungeon = ctx.dungeon
	var hud = ctx.hud
	if state == null or dungeon == null or hud == null:
		_finish()
		return

	var button: Button = hud.seed_copy_button
	var label: Label = hud.seed_card_label
	_check(button != null and label != null, "the HUD owns the seed card and COPY button")
	if button == null or label == null:
		_finish()
		return

	var seed_text: String = "SEED · %d" % state.run.run_seed
	_check(label.text == seed_text, "the card starts on the seed text")
	_check(button.text == "COPY", "the button starts as COPY")

	# A flash dims toward white and shows COPIED on both widgets.
	button.modulate = Color.WHITE * 0.5
	hud.flash_seed_copy()
	_check(hud._seed_copy_tween != null and hud._seed_copy_tween.is_valid(), "a flash starts a tween")
	_check(hud._seed_copy_active, "the flash marks the label as owned")
	_check(button.text == "COPIED" and label.text == "COPIED", "the button and card read COPIED")
	_check(button.modulate.a > 0.5, "the button flashes immediately")
	await create_timer(hud.SEED_COPY_FLASH_SECONDS * 0.4).timeout
	await process_frame
	_check(button.modulate.a > 0.5, "the button is still brightening mid-flash")

	# A refresh during the flash must not stomp the COPIED text.
	hud.set_soul_vault(
		state.soul_vault, state.run.souls, state.run.run_seed,
		state.end_reason, state.last_souls_award
	)
	_check(label.text == "COPIED", "a refresh does not overwrite COPIED mid-flash")

	await create_timer(hud.SEED_COPY_FLASH_SECONDS + 0.1).timeout
	await process_frame
	_check(button.text == "COPY", "the button restores to COPY")
	_check(label.text == seed_text, "the card restores to the seed text")
	_check(button.modulate.is_equal_approx(Color.WHITE), "the button restores to normal tint")
	_check(not hud._seed_copy_active, "the flash releases the label")
	_check(hud._seed_copy_tween == null, "the flash tween is cleared on finish")

	# A second flash cancels and restarts the first without lingering.
	hud.flash_seed_copy()
	await create_timer(hud.SEED_COPY_FLASH_SECONDS * 0.2).timeout
	hud.flash_seed_copy()
	_check(label.text == "COPIED", "a re-flash keeps COPIED showing")
	await create_timer(hud.SEED_COPY_FLASH_SECONDS + 0.1).timeout
	await process_frame
	_check(button.text == "COPY" and label.text == seed_text, "the restarted flash settles cleanly")

	# Wiring: pressing the button through the controller fires the flash, and the
	# seed/clipboard/phase/gold are unchanged.
	var old_seed: int = state.run.run_seed
	var old_gold: int = state.run.gold
	button.pressed.emit()
	_check(hud._seed_copy_active, "the COPY press fires the flash through the controller")
	_check(state.run.run_seed == old_seed, "the flash never rewrites the seed")
	_check(state.run.gold == old_gold, "the flash spends no gold")
	_check(state.phase == state.Phase.BUILD, "the flash leaves the phase alone")
	await create_timer(hud.SEED_COPY_FLASH_SECONDS + 0.1).timeout
	await process_frame
	_check(button.text == "COPY" and label.text == seed_text, "the button-triggered flash settles")

	# A fresh run mid-flash restores the copied seed, not the newer run seed that
	# the stale LAST RUN card would not describe.
	var copied_seed_text: String = "SEED · %d" % state.run.run_seed
	hud.flash_seed_copy()
	state.new_run(state.run.run_seed + 777)
	await create_timer(hud.SEED_COPY_FLASH_SECONDS + 0.1).timeout
	await process_frame
	_check(label.text == copied_seed_text, "a new run mid-flash keeps the copied seed on the card")
	_finish("Seed copy flash checks passed (flash/restore, refresh guard, re-flash, button wiring, new run).")
