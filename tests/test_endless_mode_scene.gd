extends TestBase

## Win-screen ENDLESS MODE button checks: it is victory-only, lives on the HUD
## beside NEW RUN, and continues the same board/Hoard/Souls at level 21 through
## the controller. The next wave is a six-hero endless raid and a later endless
## loss still pays only the capped L20 Souls award.
## Run: godot --headless --path . --script res://tests/test_endless_mode_scene.gd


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

	var endless: Button = hud.get("endless_button")
	var restart: Button = hud.get("new_run_button")
	_check(endless != null, "the HUD owns an ENDLESS MODE button")
	if endless == null:
		_finish()
		return
	_check(endless.get_parent() == hud, "the endless button is a HUD sibling of the sidebar")
	_check(endless.text == "ENDLESS MODE", "the button reads ENDLESS MODE")
	_check(not endless.visible, "the endless button is hidden in BUILD")
	_check(endless.focus_mode == Control.FOCUS_NONE, "the endless button never steals keyboard focus")
	_check(restart != null and restart.visible == false, "NEW RUN is hidden in BUILD too")

	# A loss keeps only NEW RUN; the endless button is victory-only.
	state.run.gold = 0
	controller._handle_space()
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END and str(state.end_reason) == "hoard_empty", "the loss ends the run")
	_check(not endless.visible, "the endless button stays hidden on a loss")
	_check(restart.visible, "NEW RUN remains on the loss screen")

	# Restart cleanly, then reach the real L20 victory.
	controller._start_new_run()
	state.run.level = DungeonRun.MAX_LEVEL
	state.run.gold = 1000
	controller._handle_space()
	for hero in state.raid.heroes:
		state.raid._down_hero(hero)
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END and str(state.end_reason) == "win", "the L20 boss is downed")
	_check(endless.visible, "the endless button appears on VICTORY")
	_check(restart.visible, "NEW RUN stays on VICTORY")
	_check("ENDLESS MODE" in hud.help_label.text, "the victory help names ENDLESS MODE")
	_check("ENDLESS MODE" in hud.status_label.text, "the victory status names ENDLESS MODE")

	# Clicking it keeps the run's board, seed, Hoard, and banked Souls.
	var gold_at_win: int = int(state.run.gold)
	var souls_at_win: int = int(state.run.souls)
	var seed_at_win: int = int(state.run.run_seed)
	endless.pressed.emit()
	_check(state.phase == state.Phase.BUILD, "the button returns to the same BUILD phase")
	_check(int(state.run.level) == DungeonRun.ENDLESS_START_LEVEL, "the phase chip follows level 21")
	_check(hud.phase_label.text == "BUILD · 21", "the phase chip reads BUILD · 21")
	_check(state.run.endless, "the run is marked endless")
	_check(int(state.run.gold) == gold_at_win, "the Hoard is not reset")
	_check(int(state.run.souls) == souls_at_win, "the win Souls are not paid twice")
	_check(int(state.run.run_seed) == seed_at_win, "the run seed is not rerolled")
	_check(int(state.last_souls_award) == 0, "continuing clears the last award")
	_check(str(state.end_reason) == "", "continuing clears the run-end reason")
	_check(state.raid == null, "the win raid is cleared")
	_check(not endless.visible and not restart.visible, "both run-end buttons hide on BUILD")

	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the four-tab sidebar returns with the board")
	_check(hud.action_button.is_visible_in_tree(), "START NEXT WAVE returns with the board")
	_check("Endless" in hud.status_label.text, "the status names the endless continuation")

	# The next wave is the six-hero endless party, not another L20 boss wave.
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the endless wave starts")
	_check(state.raid != null and state.raid.heroes.size() == WaveSpawner.ENDLESS_PARTY_SIZE, "six heroes spawn")
	_check(TestHelpers.all_at_level(state.raid.heroes, DungeonRun.ENDLESS_START_LEVEL), "they carry level 21")

	# A later endless loss is capped at the L20 payout.
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	state.run.gold = 0
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "the endless loss ends the run")
	_check(int(state.last_souls_award) == 19, "the endless loss pays the capped award")
	_check(not endless.visible, "the endless button does not appear on that loss")

	_finish("Endless mode scene checks passed (victory-only button, same-run continuation, capped loss).")
