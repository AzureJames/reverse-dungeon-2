extends SceneTree

## Headless M3 scene check: the run-ending rules on the live board. An empty
## Hoard ends the run at any level; the breach rule is currently disabled, so
## even a level-3+ majority escape resolves into RESULTS; RUN_END never fades
## back into build; R starts a fresh run. Bounty income is checked in
## `test_m3.gd`.
## Run: godot --headless --path . --script res://tests/test_m3_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	var bus = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	var ended_reasons: Array = []
	if bus != null:
		bus.run_ended.connect(
			func(reason: String, _summary: Dictionary) -> void: ended_reasons.append(reason)
		)
	state.new_run()
	var fresh_gold: int = state.run.gold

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
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the dungeon has a fade overlay")

	# A: an empty Hoard loses the run at level 1, even though the breach rule is
	# not lethal there. The peasants take the last of the Hoard.
	_check(state.run.spend(state.run.gold - 1), "the hoard is nearly empty")
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-1 raid starts")
	var l1_heroes: int = state.raid.heroes.size()
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.end_reason == "hoard_empty", "the run reports the empty hoard")
	_check(state.run.gold == 0, "the hoard is emptied")
	_check(
		int(state.last_raid_summary.get("escaped", 0)) == l1_heroes,
		"the whole wave escapes"
	)
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the sidebar hides on a loss")
	_check(not hud.action_button.is_visible_in_tree(), "the loss hides the action button")
	_check(not controller.get("_results_exiting"), "the loss never starts the results fade")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RUN_END, "the loss never fades back into build")
	_check(ended_reasons == ["hoard_empty"], "the run-ended signal fires once")

	# B: R starts a fresh run.
	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R returns to build")
	_check(state.run.level == 1, "the new run starts at level 1")
	_check(state.run.gold == fresh_gold, "the new run restores the hoard")
	_check(state.end_reason == "", "the run-end reason clears")

	# C: levels 1-2 are safe from the (disabled) breach rule. Three level-2
	# peasants all escape, but the level still resolves into RESULTS.
	state.run.level = 2
	var gold_before_level_2: int = state.run.gold
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-2 raid starts")
	var l2_heroes: int = state.raid.heroes.size()
	_check(l2_heroes > 0, "level 2 fields a wave")
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RESULTS, "a level-2 majority escape is not lethal")
	_check(state.run.gold < gold_before_level_2, "escaped heroes loot the hoard")
	_check(
		int(state.last_raid_summary.get("escaped", 0)) == l2_heroes,
		"the whole wave escapes"
	)
	_check(ended_reasons == ["hoard_empty"], "the safe breach does not end the run")
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the safe level returns straight to build")
	_check(state.run.level == 3, "the safe level advances the run")

	# D: the breach rule is disabled by directive, so a level-3 majority
	# escape no longer ends the run; the level resolves into RESULTS and can
	# still advance through the post-raid build.
	controller._start_new_run()
	state.run.level = 3
	var gold_before_level_3: int = state.run.gold
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-3 raid starts")
	var l3_heroes: int = state.raid.heroes.size()
	_check(l3_heroes > 0, "level 3 fields a wave")
	TestHelpers.step_raid_to_end(state)
	_check(state.phase == state.Phase.RESULTS, "a level-3 majority escape is not lethal now")
	_check(state.end_reason == "", "the disabled breach never sets a run-end reason")
	_check(state.run.gold < gold_before_level_3, "escaped heroes loot the hoard")
	_check(
		int(state.last_raid_summary.get("escaped", 0)) == l3_heroes,
		"the whole level-3 wave escapes"
	)
	_check(ended_reasons == ["hoard_empty"], "the disabled breach emits no run-ended signal")
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the level-3 majority returns straight to build")
	_check(state.run.level == 4, "the level-3 majority still advances the run")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "a fresh run can follow a majority escape")
	_check(state.run.gold == fresh_gold and state.run.level == 1, "the restart resets gold and level")

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M3 scene checks passed (hoard-empty loss, breach disabled at L2/L3, R restart).")
		quit(0)
	else:
		push_error("M3 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
