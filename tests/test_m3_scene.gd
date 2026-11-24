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
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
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
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the dungeon has a fade overlay")

	# A: an empty Hoard loses the run at level 1, even though the breach rule is
	# not lethal there. The two peasants steal the last 10g.
	_check(state.run.spend(state.run.gold - 10), "the hoard is set to 10g")
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-1 raid starts")
	_step_raid_to_end(state)
	_check(state.phase == state.Phase.RUN_END, "an empty hoard ends the run")
	_check(state.end_reason == "hoard_empty", "the run reports the empty hoard")
	_check(state.phase == state.Phase.RUN_END and state.end_reason == "hoard_empty", "the run-end state lives in phase and end_reason")
	_check(state.run.gold == 0, "the peasants take the last of the hoard")
	_check(int(state.last_raid_summary.get("escaped", 0)) == 2, "both peasants escape")
	_check(
		"hoard is empty" in status_label.text,
		"the status explains the empty hoard"
	)
	_check("press R" in help_label.text, "the help offers a fresh run")
	_check(phase_label.text == "RUN OVER · 1", "the phase chip reads RUN OVER")
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the sidebar hides on a loss")
	_check(not hud.action_button.is_visible_in_tree(), "the loss hides the action button")
	_check(not controller.get("_results_exiting"), "the loss never starts the results fade")
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.RUN_END, "the loss never fades back into build")
	_check(fade != null and is_zero_approx(fade.color.a), "the loss leaves the board visible")
	_check(ended_reasons == ["hoard_empty"], "the run-ended signal fires once")

	# B: R starts a fresh run.
	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R returns to build")
	_check(state.run.level == 1, "the new run starts at level 1")
	_check(state.run.gold == 120, "the new run restores the hoard")
	_check(state.end_reason == "", "the run-end reason clears")

	# C: levels 1-2 are safe from the (disabled) breach rule. Three level-2
	# peasants all escape, but the level still resolves into RESULTS.
	state.run.level = 2
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-2 raid starts")
	_check(state.raid != null and state.raid.heroes.size() == 3, "level 2 fields three peasants")
	_step_raid_to_end(state)
	_check(state.phase == state.Phase.RESULTS, "a level-2 majority escape is not lethal")
	_check(state.run.gold == 78, "three level-2 peasants steal 42g")
	_check(int(state.last_raid_summary.get("escaped", 0)) == 3, "the whole wave escapes")
	_check(ended_reasons == ["hoard_empty"], "the safe breach does not end the run")
	controller._advance_results_exit(3.0)
	_check(state.phase == state.Phase.BUILD, "the safe level returns straight to build")
	_check(state.run.level == 3, "the safe level advances the run")

	# D: the breach rule is disabled by directive, so a level-3 majority
	# escape no longer ends the run; the level resolves into RESULTS and can
	# still advance through the post-raid build.
	controller._start_new_run()
	state.run.level = 3
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the level-3 raid starts")
	_check(state.raid != null and state.raid.heroes.size() == 2, "level 3 fields dwarf + peasant")
	_step_raid_to_end(state)
	_check(state.phase == state.Phase.RESULTS, "a level-3 majority escape is not lethal now")
	_check(state.end_reason == "", "the disabled breach never sets a run-end reason")
	_check(state.run.gold == 78, "the two level-3 heroes steal 42g")
	_check(
		int(state.last_raid_summary.get("escaped", 0)) == 2,
		"both level-3 heroes escape"
	)
	_check(ended_reasons == ["hoard_empty"], "the disabled breach emits no run-ended signal")
	controller._advance_results_exit(3.0)
	_check(state.phase == state.Phase.BUILD, "the level-3 majority returns straight to build")
	_check(state.run.level == 4, "the level-3 majority still advances the run")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "a fresh run can follow a majority escape")
	_check(state.run.gold == 120 and state.run.level == 1, "the restart resets gold and level")

	_finish()


func _step_raid_to_end(state: Node) -> void:
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 6000:
		state.raid.step()
		guard += 1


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
