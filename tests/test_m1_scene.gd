extends SceneTree

## Headless M1 scene check: Space starts a raid, the controller plays it out,
## the hero's theft hits the Hoard, and the results phase returns to build.
## Run: godot --headless --path . --script res://tests/test_m1_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var scene: Node = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	var controller: Node = scene
	controller.set_process(false)
	var hud = scene.get_node_or_null("UI/HUD")
	_check(hud != null, "the HUD is a contained scene node")
	if hud == null:
		scene.queue_free()
		_finish()
		return
	var raid_view: Node = scene.get_node_or_null("RaidView")
	_check(hud.gold_label != null and hud.status_label != null and hud.help_label != null, "HUD widgets exist")
	_check(raid_view != null, "RaidView exists")
	_check(scene.get_node_or_null("Camera2D") != null, "Camera2D exists")
	if hud.gold_label == null or hud.status_label == null or hud.help_label == null or raid_view == null:
		scene.queue_free()
		_finish()
		return
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null, "the store sidebar exists")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the store sidebar starts visible in build")

	_check(state.phase == state.Phase.BUILD, "the scene starts in build")
	_check(state.raid == null, "no raid is active at boot")
	var fresh_gold: int = state.run.gold

	var waves := [0]
	var bus = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	if bus == null:
		scene.queue_free()
		_finish()
		return
	bus.wave_spawned.connect(func(_count: int) -> void: waves[0] += 1)
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "Space starts the raid")
	_check(state.raid != null, "starting a raid creates the sim")
	_check(waves[0] == 1, "the wave-spawned signal fires once")
	_check(hud.action_button.disabled, "the action button locks during a raid")
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the store sidebar hides during a raid")
	var gold_at_raid_start: int = state.run.gold
	if state.raid == null:
		scene.queue_free()
		_finish()
		return
	_check(not state.raid.heroes.is_empty(), "the L1 wave fields heroes")
	var hero = state.raid.heroes[0]
	_check(not hero.route.is_empty(), "the hero has a route through the board")

	controller.hovered_room = 4
	controller._handle_click()
	_check(not state.graph.get_room(4).unlocked, "clicks cannot buy during a raid")
	_check(state.run.gold == gold_at_raid_start, "a blocked click costs nothing")

	var guard: int = 0
	while not state.raid.is_finished() and guard < 2000:
		state.raid.step()
		guard += 1
	_check(guard < 2000, "the raid ends")
	_check(state.phase == state.Phase.RESULTS, "the raid ends in results")
	_check(state.run.gold < gold_at_raid_start, "the raid's theft hits the hoard")
	_check(int(state.last_raid_summary.get("theft", 0)) > 0, "the summary records the theft")
	_check(
		hud.results_prompt_label != null and hud.results_prompt_label.visible,
		"the results panel asks for a click"
	)
	_check(not hud.action_button.is_visible_in_tree(), "results have no action/continue button")
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the store sidebar stays hidden for results")

	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the fade overlay exists")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RESULTS, "results stay until a click")
	controller._handle_click_at(Vector2.ZERO)
	_check(not hud.results_prompt_label.visible, "the click clears the wait prompt")
	_check(state.phase == state.Phase.RESULTS, "the click starts the fade without changing phase")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the fade hands results straight back to build")
	_check(state.raid == null, "the finished raid is cleared for the build board")
	_check(state.run.level == 2, "leaving results advances the run")
	_check(not controller.get("_results_exiting"), "the results exit is finished")
	_check(hud.store_level_label.visible, "the next-raid line is visible in build")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar is visible again in build")

	var gold_at_second_raid: int = state.run.gold
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "a second raid can start")
	_check(state.raid != null and not state.raid.heroes.is_empty(), "a second raid fields heroes")
	_check(state.raid.heroes[0].level == state.run.level, "heroes carry the current run level for theft")
	var frames: int = 0
	while state.phase == state.Phase.RAID and frames < 600:
		controller._process(0.1)
		frames += 1
	_check(state.phase == state.Phase.RESULTS, "the controller steps the raid at 30 Hz")
	_check(state.run.gold < gold_at_second_raid, "the second raid's theft hits the hoard")
	controller._handle_space()
	_check(not hud.results_prompt_label.visible, "Space also confirms the results hold")
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the second results screen returns directly to build")
	_check(state.run.level == 3, "the run reaches level 3")

	state.graph.corridors.clear()
	state.graph.get_room(15).unlocked = false
	controller._handle_space()
	_check(state.phase == state.Phase.BUILD, "a broken board cannot start a raid")
	_check(not state.last_error.is_empty(), "the refusal carries a reason")
	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "a new run returns to build")
	_check(state.run.gold == fresh_gold, "a new run restores the hoard")
	_check(state.run.level == 1, "a new run restarts at level 1")
	_check(state.graph.corridor_count() == 6, "a new run restores the starting zigzag")

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the restarted run can raid again")
	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "a new run cancels an active raid")
	_check(state.raid == null, "cancelling clears the raid")
	_check(state.run.gold == fresh_gold, "cancelling restores the hoard")

	scene.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M1 scene checks passed (raid start, theft, level advance, results, reset).")
		quit(0)
	else:
		push_error("M1 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
