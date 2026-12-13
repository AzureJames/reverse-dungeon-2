extends SceneTree

## Headless M7 run-loop check: default runs roll a fresh seed while explicit
## seeds replay deterministically, any completed L20 raid wins (escaped boss
## included), that win outranks an empty Hoard, victory pays Souls and skips the
## results fade, Souls carry into the next run, and an empty-Hoard loss before
## L20 pays/carries Souls too.
## Run: godot --headless --path . --script res://tests/test_m7_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
	var souls_label: Label = hud.souls_label
	var bus = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	var end_statuses: Array[String] = []
	if bus != null:
		bus.run_ended.connect(func(_reason: String, _summary: Dictionary) -> void:
			end_statuses.append(status_label.text)
		)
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
		souls_label.text.contains(str(state.run.souls)),
		"the HUD starts at the run's Souls total"
	)

	# A: reaching L20 and letting the final boss escape is still a win. The boss
	# loots, VICTORY shows at once, and the run can continue into endless mode.
	state.run.level = DungeonRun.MAX_LEVEL
	state.run.gold = 1000
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the L20 raid starts")
	_check(state.raid != null and not state.raid.heroes.is_empty(), "L20 fields the final party")
	if state.raid == null:
		_finish()
		return
	_check(
		state.raid.spawn_hold_active(),
		"the L20 boss wave holds the party for its six-second intro"
	)
	_check(
		controller.get("_music_mode") == "boss",
		"boss music is selected as soon as the boss wave spawns"
	)
	# Fast-forward must not shorten the intro: the six seconds are real time so
	# the boss track has its full window. One accelerated frame still advances
	# exactly one fixed tick while the party is held.
	hud.reset_tutorials()
	var intro_tick_before: int = int(state.raid.tick)
	controller.raid_speed = controller.RAID_SPEED_FAST
	controller._sim_accumulator = 0.0
	controller._process(1.0 / 30.0)
	_check(
		int(state.raid.tick) == intro_tick_before + 1,
		"fast-forward keeps the boss intro at 1x (one tick per frame)"
	)
	controller.raid_speed = controller.RAID_SPEED_NORMAL
	var final_boss_present: bool = false
	var final_boss_count: int = 0
	for hero in state.raid.heroes:
		if hero.is_boss:
			final_boss_present = true
			final_boss_count += 1
		else:
			state.raid._down_hero(hero)
	_check(final_boss_present, "the final wave includes the boss")
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an escaped final boss wins the run")
	_check(state.end_reason == "win", "a boss escape reports VICTORY")
	_check(state.last_souls_award > 0, "the escaped-boss win pays Souls")
	_check(
		int(state.last_raid_summary.get("theft", 0)) > 0,
		"the escaped boss still loots gold"
	)
	_check(
		int(state.last_raid_summary.get("escaped", 0)) == final_boss_count,
		"only the final boss escapes"
	)
	_check(controller.get("_results_exiting") == false, "victory never starts the results fade")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RUN_END, "victory never fades back into build")
	_check(state.continue_endless(), "an escaped-boss victory offers endless mode")
	_check(state.run.endless and state.run.level == 21, "endless continues at L21")

	# B: the L20 win also outranks an empty Hoard when the boss is downed. The
	# heroes are marked down directly so no bounty can refill the pile.
	controller._start_new_run()
	state.run.level = DungeonRun.MAX_LEVEL
	state.run.gold = 0
	var souls_before: int = state.run.souls
	var status_before_win: String = status_label.text
	end_statuses.clear()
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the empty-Hoard L20 raid starts")
	if state.raid == null:
		_finish()
		return
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	TestHelpers.step_raid_to_end(state)
	_check(state.run.gold == 0, "no bounty refilled the empty Hoard")
	_check(state.phase == state.Phase.RUN_END, "the completed L20 raid ends the run")
	_check(state.end_reason == "win", "VICTORY takes priority over an empty Hoard")
	_check(state.last_souls_award > 0, "the win pays Souls")
	_check(
		state.run.souls == souls_before + state.last_souls_award,
		"the win adds its award to the Souls total"
	)
	_check(
		not end_statuses.is_empty() and end_statuses[-1] != status_before_win,
		"the victory status is populated"
	)
	_check(controller.get("_results_exiting") == false, "victory never starts the results fade")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RUN_END, "victory never fades back into build")

	# C: R starts a fresh run and carries the Souls total forward.
	var total_souls: int = state.run.souls
	var seed_before_restart: int = state.run.run_seed
	controller._start_new_run()
	_check(state.run.run_seed != seed_before_restart, "R rolls a fresh run seed")
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run after victory")
	_check(state.run.level == 1 and state.run.gold > 0, "the new run resets level and funds the hoard")
	_check(state.run.souls == total_souls, "Souls carry into the new run")
	_check(state.last_souls_award == 0, "the new run clears the last award")

	# D: a loss pays Souls, then carries them into the next run.
	var status_before_loss: String = status_label.text
	end_statuses.clear()
	state.run.level = 4
	_check(state.build.place_monster(1, "slime"), "the loss test fields one slime")
	_check(state.run.monsters_spawned == 1, "the run counts the fielded monster")
	state.run.gold = 0
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the loss raid starts")
	# Set the wave down without bounties so the empty Hoard stays empty (bounty
	# income is checked separately in test_m3).
	for hero in state.raid.heroes:
		hero.state = HeroState.State.DOWNED
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an empty hoard still ends the run")
	_check(state.end_reason == "hoard_empty", "the loss reports the empty hoard")
	_check(state.last_souls_award > 0, "an empty-Hoard loss pays Souls")
	var loss_award: int = state.last_souls_award
	_check(
		state.run.souls == total_souls + loss_award,
		"the loss adds its award to the Souls total"
	)
	_check(
		not end_statuses.is_empty() and end_statuses[-1] != status_before_loss,
		"the loss status is populated"
	)
	controller._start_new_run()
	_check(
		state.run.souls == total_souls + loss_award,
		"the loss's Souls carry into the next run"
	)

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M7 scene checks passed (L20 win on escape and empty Hoard, Souls award/carry).")
		quit(0)
	else:
		push_error("M7 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
