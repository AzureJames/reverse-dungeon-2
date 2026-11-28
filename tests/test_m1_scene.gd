extends SceneTree

## Headless M1 scene check: Space starts a raid, the controller plays it out,
## the hero's theft hits the Hoard, and the results phase returns to build.
## Run: godot --headless --path . --script res://tests/test_m1_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Headless starts with a square viewport; match the project's default window
	# so the camera's follow/clamp math is exercised at the shipped aspect.
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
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
	var gold_label: Label = hud.gold_label
	var status_label: Label = hud.status_label
	var help_label: Label = hud.help_label
	var raid_view: Node = scene.get_node_or_null("RaidView")
	var camera: Camera2D = scene.get_node_or_null("Camera2D")
	_check(gold_label != null and status_label != null and help_label != null, "HUD widgets exist")
	_check(raid_view != null, "RaidView exists")
	_check(camera != null, "Camera2D exists")
	if gold_label == null or status_label == null or help_label == null or raid_view == null:
		scene.queue_free()
		_finish()
		return
	_check(
		camera != null and is_equal_approx(camera.zoom.x, 1.2),
		"build camera frames the whole board"
	)
	_check(
		camera != null and camera.position.is_equal_approx(Vector2(360.0, 344.0)),
		"build camera centers the board"
	)
	var sidebar: Control = hud.get_node_or_null("Sidebar")
	_check(sidebar != null, "the store sidebar exists")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the store sidebar starts visible in build")

	_check(state.phase == state.Phase.BUILD, "the scene starts in build")
	_check(state.raid == null, "no raid is active at boot")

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
	_check(help_label.text.strip_edges().is_empty(), "the help bar clears during a raid")
	_check("peasant" in status_label.text, "the status names the raider")
	_check(hud.action_button.disabled, "the action button locks during a raid")
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the store sidebar hides during a raid")
	_check(
		camera != null and is_equal_approx(camera.zoom.x, 2.0),
		"raid camera zooms in to about half the board"
	)
	_check(
		camera != null and camera.position.y < 344.0,
		"raid camera moves toward the party"
	)
	if camera != null and state.raid != null:
		var start_camera_y: float = camera.position.y
		var saved_positions: Array[Vector2] = []
		for hero in state.raid.heroes:
			saved_positions.append(hero.position_px)
			hero.position_px = state.graph.room_center_px(11)
		camera._process(1.0)
		_check(camera.position.y > start_camera_y, "camera follows party movement")
		for index in state.raid.heroes.size():
			state.raid.heroes[index].position_px = saved_positions[index]
		camera._snap_to_phase()
	if state.raid == null:
		scene.queue_free()
		_finish()
		return
	_check(state.raid.heroes.size() == 2, "M2 sends the L1 two-peasant wave")
	var hero = state.raid.heroes[0]
	_check(hero.route == [0, 1, 2, 5, 8, 11], "the hero routes through the starting L")

	controller.hovered_room = 3
	controller._handle_click()
	_check(not state.graph.get_room(3).unlocked, "clicks cannot buy during a raid")
	_check(state.run.gold == 95, "a blocked click costs nothing")
	_check("ULT" in status_label.text, "the HUD explains why the raid click failed")

	var guard: int = 0
	while not state.raid.is_finished() and guard < 2000:
		state.raid.step()
		guard += 1
	_check(guard < 2000, "the raid ends")
	_check(state.phase == state.Phase.RESULTS, "the raid ends in results")
	_check(
		camera != null and is_equal_approx(camera.zoom.x, 1.2),
		"results camera zooms back out"
	)
	_check(state.run.gold == 81, "both peasants steal 7g each")
	_check(gold_label.text == "81g", "the HUD follows the stolen gold")
	_check(int(state.last_raid_summary.get("theft", -1)) == 14, "the summary records the theft")
	_check("looted 14g" in status_label.text, "the status reports the theft")
	_check("Space" not in help_label.text, "the help bar has no continue prompt")
	_check(help_label.text.strip_edges().is_empty(), "the results help stays quiet")
	_check(
		hud.results_prompt_label != null and hud.results_prompt_label.visible,
		"the results panel asks for a click"
	)
	_check(not hud.action_button.is_visible_in_tree(), "results have no action/continue button")
	_check(hud.action_button.text != "CONTINUE", "the continue label is gone")
	_check(sidebar != null and not sidebar.is_visible_in_tree(), "the store sidebar stays hidden for results")

	var fade: ColorRect = controller.get("fade_rect")
	_check(fade != null, "the fade overlay exists")
	controller._advance_results_exit(10.0)
	_check(state.phase == state.Phase.RESULTS, "results stay until a click")
	_check(fade != null and is_zero_approx(fade.color.a), "the fade has not started before the click")
	controller._handle_click_at(Vector2.ZERO)
	_check(not hud.results_prompt_label.visible, "the click clears the wait prompt")
	_check(state.phase == state.Phase.RESULTS, "the click starts the fade without changing phase")
	controller._advance_results_exit(1.0)
	_check(state.phase == state.Phase.RESULTS, "results remain visible halfway through the fade")
	_check(fade != null and is_equal_approx(fade.color.a, 0.5), "the screen is half faded")
	controller._advance_results_exit(1.0)
	_check(state.phase == state.Phase.BUILD, "the fade hands results straight back to build")
	_check(state.raid == null, "the finished raid is cleared for the build board")
	_check(state.run.level == 2, "leaving results advances the run")
	_check(
		fade != null and is_zero_approx(fade.color.a),
		"the build board returns with the fade cleared"
	)
	_check(not controller.get("_results_exiting"), "the results exit is finished")
	_check(hud.store_level_label.visible, "the next-raid line is visible in build")
	_check(
		hud.store_level_label.text == "NEXT RAID · LEVEL 2",
		"the next-raid line names the new wave"
	)
	_check(hud.phase_label.text == "BUILD · 2", "the phase chip shows the new level")
	_check(help_label.text.strip_edges().is_empty(), "the build help returns")
	_check(sidebar != null and sidebar.is_visible_in_tree(), "the sidebar is visible again in build")

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "a second raid can start")
	_check(state.raid != null and state.raid.heroes.size() == 3, "the L2 raid fields three peasants")
	_check(state.raid.heroes[0].level == 2, "the L2 heroes carry level 2 for theft")
	var frames: int = 0
	while state.phase == state.Phase.RAID and frames < 600:
		controller._process(0.1)
		frames += 1
	_check(state.phase == state.Phase.RESULTS, "the controller steps the raid at 30 Hz")
	_check(state.run.gold == 39, "the second raid steals 14g per level-2 peasant")
	controller._handle_space()
	_check(not hud.results_prompt_label.visible, "Space also confirms the results hold")
	controller._advance_results_exit(3.0)
	_check(state.phase == state.Phase.BUILD, "the second results screen returns directly to build")
	_check(state.run.level == 3, "the run reaches level 3")
	_check(hud.phase_label.text == "BUILD · 3", "the phase chip shows the second new level")

	state.graph.corridors.clear()
	state.graph.get_room(11).unlocked = false
	controller._handle_space()
	_check(state.phase == state.Phase.BUILD, "a broken board cannot start a raid")
	_check(not state.last_error.is_empty(), "the refusal carries a reason")
	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "a new run returns to build")
	_check(state.run.gold == 95, "a new run restores the hoard")
	_check(state.run.level == 1, "a new run restarts at level 1")
	_check(hud.phase_label.text == "BUILD · 1", "a new run restores the phase chip level")
	_check(state.graph.corridor_count() == 5, "a new run restores the starting L")

	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the restarted run can raid again")
	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "a new run cancels an active raid")
	_check(state.raid == null, "cancelling clears the raid")
	_check(state.run.gold == 95, "cancelling restores the hoard")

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
