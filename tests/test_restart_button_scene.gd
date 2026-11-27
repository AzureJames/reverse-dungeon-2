extends TestBase

## Headless check for the run-end restart button. The button lives on the HUD
## (not the sidebar, which hides at RUN_END), appears on both a loss and a win,
## starts a fresh run through the existing new_run signal, and hides again on
## the returned BUILD board. R remains a keyboard shortcut. Purely presentational:
## no phase, gold, or seed rules are changed here.
## Run: godot --headless --path . --script res://tests/test_restart_button_scene.gd


func _run() -> void:
	var ctx: Dictionary = await boot_dungeon()
	var state = ctx.state
	var hud = ctx.hud
	var dungeon = ctx.dungeon
	if state == null or hud == null or dungeon == null:
		_finish()
		return
	var controller: Node = dungeon
	controller.set_process(false)

	# A: the button is built once at HUD level and stays off the build board.
	var restart: Button = hud.new_run_button
	_check(restart != null, "the HUD owns a restart button")
	_check(restart != null and restart.get_parent() == hud, "the restart button is not inside the sidebar")
	if restart == null:
		_finish()
		return
	_check(not restart.visible, "the restart button is hidden in BUILD")
	_check(restart.text == "NEW RUN", "the restart button reads NEW RUN")
	_check(not restart.disabled, "the restart button is enabled")
	_check(
		restart.focus_mode == Control.FOCUS_NONE,
		"the restart button never steals keyboard focus from R"
	)

	# B: a loss with a zero Souls award still shows the button and a +0 award
	# card. This is why the button is a HUD sibling instead of a child of the card.
	_check(state.run.spend(state.run.gold - 10), "the hoard is set to 10g")
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-1 raid starts")
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.end_reason == "hoard_empty", "the run reports the empty hoard")
	_check(int(state.last_souls_award) == 0, "this loss pays no Souls")
	_check(hud.award_panel.visible, "a zero-payout loss still confirms the award")
	_check(hud.award_label.text == "RUN OVER · +0 SOULS", "the zero award card reads +0 SOULS")
	_check(restart.visible, "the restart button appears on a loss with no award")
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the sidebar stays hidden on RUN_END")
	_check(not hud.action_button.is_visible_in_tree(), "START NEXT WAVE stays hidden on RUN_END")
	_check("NEW RUN" in hud.help_label.text, "the help points at the new button")

	# C: clicking it starts a fresh run through the same signal as R.
	var old_seed: int = state.run.run_seed
	restart.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "the restart returns to BUILD")
	_check(state.run.gold == 95, "the restart restores starting gold")
	_check(state.graph.corridor_count() == 5, "the restart restores the starting L")
	_check(state.run.run_seed != old_seed, "the restart rolls a fresh seed")
	_check(not restart.visible, "the restart button hides again on the build board")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar returns with the board")
	_check(hud.action_button.is_visible_in_tree(), "START NEXT WAVE returns with the board")

	# D: the restart button shares the primary-button press squash.
	await _check_squash(restart)

	# E: the same button shows on a win too (the HUD branch keys on RUN_END, not
	# the ending reason), and hides as soon as BUILD comes back.
	hud.set_phase(state.Phase.RUN_END, 20, true)
	_check(restart.visible, "the restart button also appears on VICTORY")
	_check("VICTORY" in hud.phase_label.text, "the win phase chip reads VICTORY")
	hud.set_phase(state.Phase.BUILD, 1)
	_check(not restart.visible, "the restart button hides when BUILD returns")

	_finish("Restart button checks passed (build hidden, run-end visible, fresh run, squash).")


func _check_squash(button: Button) -> void:
	_check(at_rest(button), "the restart button starts at rest")
	button.button_down.emit()
	await create_timer(0.08).timeout
	await process_frame
	_check(
		button.scale.x < 0.99 and button.scale.y < 0.99,
		"the restart button compresses on press"
	)
	button.button_up.emit()
	await create_timer(0.14).timeout
	await process_frame
	_check(at_rest(button), "the restart button springs back on release")
