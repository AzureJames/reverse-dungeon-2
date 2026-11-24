extends SceneTree

## Headless check for the centre-screen onboarding banner. The HUD owns the
## widget and one-shot keys; the controller fires a key when its rule first
## matters (no stock pick, corridor gaps, eggs, locks, routing, ultimate, traps,
## low Hoard). The banner is presentation-only and never eats board clicks.
## Run: godot --headless --path . --script res://tests/test_tutorial_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1152, 648)
	var state = root.get_node_or_null("GameState")
	_check(state != null, "GameState autoload exists")
	if state == null:
		_finish()
		return
	state.new_run(17)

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
	_check(hud != null, "the HUD exists")
	if hud == null:
		_finish()
		return
	var panel: Panel = hud.tutorial_panel
	_check(panel != null, "the HUD owns a tutorial banner")
	if panel == null:
		_finish()
		return
	_check(panel.visible, "the welcome hint opens on the first BUILD board")
	_check(hud.tutorial_title.text == "YOU ARE THE DUNGEONKEEPER", "the welcome hint explains the no-player rule")
	_check("Protect your hoard!" in hud.tutorial_body.text, "the welcome hint names the Hoard as health")
	_check(
		panel.get_global_rect().get_center().distance_to(Vector2(root.size) * 0.5) < 1.0,
		"the tutorial banner sits at screen centre"
	)
	_check(
		panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"the tutorial banner never steals board clicks"
	)

	# A key fires once until reset; repeat triggers must not replace live copy.
	_check(
		not hud.show_tutorial("welcome", "SECOND WELCOME", "should be ignored"),
		"the same tutorial key is one-shot"
	)
	_check(hud.tutorial_title.text == "YOU ARE THE DUNGEONKEEPER", "a repeat trigger keeps the first card")

	# A trigger while a card is live waits its turn instead of replacing the
	# copy mid-read; a click (or Space) advances one card at a time.
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(hud.tutorial_title.text == "YOU ARE THE DUNGEONKEEPER", "a trigger during a live card does not cut it off")
	_check(hud._tutorial_queue.size() == 1, "the new hint waits in the queue")
	_check(hud.dismiss_tutorial(), "a click dismisses the live card")
	_check(hud.dismiss_tutorial(), "the queued card pops in")
	_check(hud.tutorial_title.text == "PICK A MONSTER FIRST", "a blind room click explains stock picking")

	# Controller triggers, in the order a confused player would hit them.
	controller._update_hover_at(state.graph.edge_rect_px(4, 5).get_center())
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "CONNECTING ROOMS", "hovering an unbought gap explains corridors")

	hud.monster_egg_buttons["slime"].pressed.emit()
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "EGGS ARE FRAGILE", "picking an egg explains the hatch gamble")

	hud.lock_button.pressed.emit()
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "LOCK + KEY NEEDS A BUILT CORRIDOR", "picking the lock explains the built-gap requirement")

	controller._on_ultimate_ready(1)
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "ULTIMATES", "the ULT window explains the circle and bar bands")
	_check(
		"two phase ult attack" in hud.tutorial_body.text
			and "middle target zone" in hud.tutorial_body.text,
		"the ULT hint keeps the user's two-phase copy"
	)

	controller._on_trap_revealed(1, "spike_pit", 0)
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "DWARVES MAY DETECT TRAPS", "trap detection explains dwarf detection")

	controller._on_lock_blocked(0, 1)
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "ONLY WIZARDS PICK THE LOCK", "a blocked hero explains the wizard-only key run")

	state.run.gold = 15
	controller._on_hoard_changed(15)
	_advance_tutorial(hud)
	_check(hud.tutorial_title.text == "THE HOARD IS YOUR HEALTH", "a low Hoard explains the loss condition")

	# The card fades itself out after its duration.
	for _i in range(24):
		if not hud.dismiss_tutorial():
			break
	_check(not panel.visible, "dismissing drains the whole queue")
	_check(hud.show_tutorial("timed", "TIMED HINT", "fades out", 0.1), "a fresh key shows")
	await create_timer(0.7).timeout
	_check(not panel.visible, "the tutorial card hides after its duration")
	_check(is_zero_approx(panel.modulate.a), "the hidden card resets its alpha")

	# Timing: a queued hint must not pop over the live ULT circle. The activation
	# Space/click dismisses the live card, which would otherwise schedule the
	# next one 0.35 s later — right on top of the ring's 0.5 s lead-in.
	_check(hud.show_tutorial("pause_live", "FIRST HINT", "live"), "a live hint opens")
	_check(hud.show_tutorial("pause_queued", "QUEUED HINT", "waits"), "a second hint queues")
	_check(hud.tutorial_title.text == "FIRST HINT", "the first hint is live")
	hud.set_tutorials_paused(true)
	_check(not panel.visible, "the ULT pause hides the centre-screen card")
	_check(not hud.dismiss_tutorial(), "Space during the ULT cannot pop the queue")
	await create_timer(0.5).timeout
	_check(not panel.visible, "the queued hint stays hidden through the ring")
	_check(hud._tutorial_queue.size() == 1, "the queued hint is preserved, not dropped")
	hud.set_tutorials_paused(false)
	await create_timer(0.5).timeout
	_check(panel.visible, "the hint returns after the ULT resolves")
	_check(hud.tutorial_title.text == "QUEUED HINT", "the waiting hint resumes in order")

	# A fresh run re-arms the keys and drops any pending cards.
	hud.reset_tutorials()
	_check(
		hud.show_tutorial("welcome", "YOU ARE THE DUNGEONKEEPER", "again"),
		"reset re-arms tutorial keys for a fresh run"
	)
	_check(panel.visible, "a re-armed tutorial shows again")

	_finish()


func _advance_tutorial(hud) -> void:
	# Hide the live card, then pop the queued one without waiting the gap.
	hud.dismiss_tutorial()
	hud.dismiss_tutorial()


func _finish() -> void:
	if _failures == 0:
		print("Tutorial banner checks passed (centre card, one-shot keys, triggers, fade, reset).")
		quit(0)
	else:
		push_error("Tutorial banner checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
