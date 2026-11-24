extends SceneTree

## Headless M7 run-loop check: default runs roll a fresh seed while explicit
## seeds replay deterministically, L20 only wins when the final boss is downed,
## a failed L20 raid returns to build and can be retried, victory pays Souls and
## skips the results fade, Souls carry into the next run, and an empty-Hoard loss
## pays/carries Souls too.
## Run: godot --headless --path . --script res://tests/test_m7_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	state.new_run()
	var first_seed: int = state.run.run_seed
	_check(first_seed > 0, "the first run gets a positive seed")
	state.new_run(12345)
	_check(state.run.run_seed == 12345, "an explicit seed stays deterministic")
	state.new_run()
	_check(state.run.run_seed != first_seed, "each default run rolls a fresh seed")

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await process_frame

	var controller: Node = dungeon
	controller.set_process(false)
	var hud = dungeon.get_node_or_null("UI/HUD")
	_check(hud != null, "the dungeon HUD exists")
	if hud == null:
		_finish()
		return
	var status_label: Label = hud.status_label
	var help_label: Label = hud.help_label
	var phase_label: Label = hud.phase_label
	var souls_label: Label = hud.souls_label
	var hoard_panel: Panel = hud.get_node_or_null("HoardPanel")
	var fade: ColorRect = controller.get("fade_rect")
	_check(souls_label != null, "the HUD has a Souls readout")
	_check(hoard_panel != null, "the top-left Hoard plate exists")
	_check(fade != null, "the dungeon has a fade overlay")
	if souls_label == null or hoard_panel == null or fade == null:
		_finish()
		return
	_check(
		souls_label.get_parent() == hoard_panel and hud.gold_label.get_parent() == hoard_panel,
		"Hoard and Souls share one top-left panel"
	)
	_check(
		souls_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
		"the Souls readout is right justified"
	)
	_check(souls_label.text == "SOULS · 0", "a fresh run starts with no Souls")

	# A: reaching L20 and letting the final boss escape is not a win. The boss
	# still loots, RESULTS fades straight back to build, and the run stays at
	# level 20 so the final raid can be retried.
	state.run.level = 20
	state.run.gold = 1000
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the L20 raid starts")
	_check(state.raid != null and state.raid.heroes.size() == 7, "L20 fields the final party")
	for hero in state.raid.heroes:
		if not hero.is_boss:
			state.raid._down_hero(hero)
	_step_raid_to_end(state)
	_check(state.phase == state.Phase.RESULTS, "an escaped final boss is not a win")
	_check(state.end_reason == "", "a boss escape sets no run-end reason")
	_check(state.last_souls_award == 0, "Souls are paid only when the run ends")
	_check(
		int(state.last_raid_summary.get("theft", 0)) == 140,
		"the escaped boss still loots 140g"
	)
	_check(
		int(state.last_raid_summary.get("escaped", 0)) == 1,
		"only the final boss escapes"
	)
	controller._advance_results_exit(3.0)
	_check(state.phase == state.Phase.BUILD, "the failed L20 raid returns straight to build")
	_check(state.run.level == 20, "the final level stays at 20")
	_check(state.raid == null, "the escaped-boss raid is cleared for a retry")

	# B: downing the whole retried L20 party (including the boss) wins the run.
	var souls_before: int = state.run.souls
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the retried L20 raid starts")
	for hero in state.raid.heroes:
		state.raid._down_hero(hero)
	_step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "a downed final boss wins the run")
	_check(state.end_reason == "win", "the run reports the win")
	_check(state.phase == state.Phase.RUN_END and state.end_reason == "win", "the win lives in phase and end_reason")
	_check(state.last_souls_award > 0, "the win pays Souls")
	_check(
		state.run.souls == souls_before + state.last_souls_award,
		"the win adds its award to the Souls total"
	)
	_check("VICTORY" in status_label.text, "the status announces victory")
	_check(
		"%d Souls" % state.last_souls_award in status_label.text,
		"the victory line names the Souls award"
	)
	_check(phase_label.text == "VICTORY · 20", "the phase chip reads VICTORY")
	_check("Victory" in help_label.text, "the help points at R after a win")
	_check(
		souls_label.text == "SOULS · %d" % state.run.souls
			or (hud._souls_roll_tween != null and hud._soul_balance == state.run.souls),
		"the HUD shows (or is rolling toward) the new Souls total"
	)
	_check(not controller.get("_results_exiting"), "victory never starts the results fade")
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.RUN_END, "victory never fades back into build")
	_check(is_zero_approx(fade.color.a), "victory leaves the board visible")

	# C: R starts a fresh run and carries the Souls total forward.
	var total_souls: int = state.run.souls
	var seed_before_restart: int = state.run.run_seed
	controller._start_new_run()
	_check(state.run.run_seed != seed_before_restart, "R rolls a fresh run seed")
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run after victory")
	_check(state.run.level == 1 and state.run.gold == 120, "the new run resets level and hoard")
	_check(state.run.souls == total_souls, "Souls carry into the new run")
	_check(state.last_souls_award == 0, "the new run clears the last award")
	_check(
		souls_label.text == "SOULS · %d" % total_souls,
		"the HUD keeps the carried Souls total"
	)

	# D: a loss pays Souls too, then carries them into the next run.
	_check(state.build.place_monster(1, "slime"), "the loss test fields one slime")
	_check(state.run.monsters_spawned == 1, "the run counts the fielded monster")
	state.run.gold = 0
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the loss raid starts")
	# Set the wave down without bounties so the empty Hoard stays empty (bounty
	# income is checked separately in test_m3).
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	_step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an empty hoard still ends the run")
	_check(state.end_reason == "hoard_empty", "the loss reports the empty hoard")
	_check(state.last_souls_award >= 1, "the loss pays Souls for progress")
	var loss_award: int = state.last_souls_award
	_check(
		state.run.souls == total_souls + loss_award,
		"the loss adds its award to the Souls total"
	)
	_check("Souls" in status_label.text, "the loss line names the Souls award")
	controller._start_new_run()
	_check(
		state.run.souls == total_souls + loss_award,
		"the loss's Souls carry into the next run"
	)

	_finish()


func _step_raid_to_end(state: Node) -> void:
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 6000:
		state.raid.step()
		guard += 1


func _finish() -> void:
	if _failures == 0:
		print("M7 scene checks passed (L20 win on boss down, retry on escape, Souls award/carry).")
		quit(0)
	else:
		push_error("M7 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
