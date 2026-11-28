extends SceneTree

## Headless M6 scene check: the LOCK + KEY card in the Traps tab, the
## built-corridor purchase flow, the entrance-side Key Room farthest from the
## lock and its one-monster cap, the raid status feed for blocked/picked/keyed
## doors, regeneration at RESULTS -> BUILD, and the card resetting on R.
## Run: godot --headless --path . --script res://tests/test_m6_scene.gd

const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 1152)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	)
	var state = root.get_node_or_null("GameState")
	var data = root.get_node_or_null("DataDB")
	_check(state != null, "GameState autoload exists")
	_check(data != null, "DataDB autoload exists")
	if state == null or data == null:
		_finish()
		return
	state.new_run()
	_check(not data.has_errors(), "DataDB loads without errors")

	var packed: PackedScene = load("res://dungeon.tscn")
	_check(packed != null, "dungeon.tscn loads")
	if packed == null:
		_finish()
		return
	var dungeon: Node = packed.instantiate()
	root.add_child(dungeon)
	await process_frame
	var controller: Node = dungeon
	controller.set_process(false)
	var hud = dungeon.get_node_or_null("UI/HUD")
	_check(hud != null, "the dungeon HUD exists")
	if hud == null:
		dungeon.queue_free()
		_finish()
		return
	var status_label: Label = hud.status_label
	var lock_button: Button = hud.lock_button
	_check(status_label != null, "the HUD status strip exists")
	_check(lock_button != null, "the Traps tab has the lock card")
	_check(hud.trap_buttons.size() == 6, "the six trap cards still exist")
	if status_label == null or lock_button == null:
		dungeon.queue_free()
		_finish()
		return
	_check(lock_button.get_parent() == hud.trap_list, "the lock card sits in the Traps tab")
	_check(lock_button.get_node("Name").text == "LOCK + KEY", "the card names the pair")
	_check(lock_button.get_node("Price").text == "60g", "the card shows the 60g price")
	_check(
		"one per dungeon" in lock_button.get_node("SubtitleClip/Subtitle").text,
		"the card says there is one per dungeon"
	)

	var traps_tab: Button = hud.tab_buttons.get("traps", null)
	_check(traps_tab != null, "the Traps tab exists")
	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(hud.trap_list.is_visible_in_tree(), "the Traps tab shows its stock")
		_check(lock_button.is_visible_in_tree(), "the lock card is visible in the Traps tab")

	# Select the lock, then try a bare gap: the corridor must be bought first.
	lock_button.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_LOCK, "the lock card arms the lock placement")
	_check("Lock + key — 60g" in status_label.text, "the HUD explains the lock selection")
	controller.hovered_room = 2
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(not state.graph.has_lock(), "a room click cannot place the lock")
	_check("built corridor gap" in status_label.text, "the HUD asks for a built corridor gap")
	_check(controller.selected_kind == hud.SELECT_LOCK, "the lock card stays armed after a room click")
	_check(state.run.gold == 95, "the refused room click costs nothing")
	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(0, 3)
	var gold_before: int = state.run.gold
	controller._handle_click()
	_check(not state.graph.has_lock(), "a bare gap cannot take the lock")
	_check("Buy the corridor" in status_label.text, "the HUD asks for the corridor first")
	_check(state.run.gold == gold_before, "the refused lock costs nothing")

	# The starting 8-11 corridor is already built; the lock's key waits deep.
	controller.hovered_edge = Vector2i(8, 11)
	controller._handle_click()
	_check(state.graph.has_lock(), "a built corridor takes the one lock")
	_check(state.graph.lock_edge == Vector2i(8, 11), "the chosen lock edge is recorded")
	_check(state.graph.key_room_id == 1, "the key waits farthest from the lock, beside the entrance")
	_check(state.run.gold == 35, "the lock + key pair costs 60g")
	_check("Key waits in Room 2" in status_label.text, "the HUD names the Key Room")
	_check(
		controller.selected_kind == hud.SELECT_NONE,
		"the card clears after the purchase instead of arming a default monster"
	)
	_check(lock_button.disabled, "the used lock card is disabled")
	_check(lock_button.get_node("Name").text == "LOCK PLACED", "the card becomes a readout")
	_check(lock_button.get_node("Price").text == "—", "the used card has no price")
	_check(
		lock_button.get_node("SubtitleClip/Subtitle").text == "regenerates every raid",
		"the used card explains regeneration"
	)
	_check(RoomValidatorScript.board_errors(state.graph).is_empty(), "the bought pair is board-legal")
	# Top up to the original content-check budget; the 95g start no longer funds
	# the trap + two guards below after the 60g lock purchase.
	state.run.gold = 100
	controller._select_lock()
	_check("already has its one lock" in status_label.text, "a second lock is refused in the HUD")

	# The key is a free marker: the Key Room keeps the normal content rules.
	var key_room: RoomState = state.graph.get_room(1)
	controller._select_trap("spike_pit")
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(key_room.trap != null, "the Key Room takes a trap; the key uses no trap slot")
	_check(state.run.gold == 75, "the trap costs 25g")
	_check(state.build.sell_trap(1), "the test trap sells back out of the Key Room")
	_check(state.run.gold == 87, "the trap refunds 12g")
	controller._select_monster("slime")
	controller._handle_click()
	_check(key_room.monsters.size() == 1, "the Key Room takes a guard")
	_check(state.run.gold == 61, "the guard costs 26g")
	controller._select_monster("slime")
	controller._handle_click()
	_check(key_room.monsters.size() == 2, "the Key Room takes a second guard; the key uses no monster slot")
	_check(state.run.gold == 35, "the second guard costs 26g")
	_check(state.build.sell_monster(key_room.monsters[1].instance_id), "the extra guard sells back")
	_check(state.run.gold == 48, "the guard refunds 13g")
	controller._select_trap("spike_pit")
	controller._handle_click()
	_check(key_room.trap == null, "a monster-filled Key Room still refuses a trap")
	_check("already holds monsters" in status_label.text, "the normal room XOR rule is explained")
	_check(state.run.gold == 48, "the refused trap costs nothing")

	# The new slime statline can hold the Key Room against two peasants; clear the
	# guard so the raid is guaranteed to reach the door and fetch the key.
	_check(state.build.sell_monster(key_room.monsters[0].instance_id), "the last guard sells before the raid")
	_check(state.run.gold == 61, "the last guard refunds 13g")

	# A peasant raid must hit the door, backtrack for the key, and re-walk to the
	# Hoard. Signals drive the status strip while the sim steps.
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "START NEXT WAVE enters the raid")
	_check(state.raid != null, "the raid sim exists")
	if state.raid == null:
		dungeon.queue_free()
		_finish()
		return
	var saw_block: bool = false
	var saw_key: bool = false
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 8000:
		state.raid.step()
		if state.raid.lock_blocks_total > 0 and "locked door" in status_label.text:
			saw_block = true
		if state.raid.keys_fetched_total > 0 and "grabs the key" in status_label.text:
			saw_key = true
		guard += 1
	_check(guard < 8000, "the locked raid terminates")
	_check(state.phase == state.Phase.RESULTS, "the locked raid reaches results")
	_check(saw_block, "the HUD reports the locked door")
	_check(saw_key, "the HUD reports the key retrieval")
	_check(state.raid.lock_blocks_total >= 1, "at least one hero hit the door")
	_check(state.raid.lock_picks_total == 0, "the L1 peasants never pick the lock")
	_check(state.raid.keys_fetched_total == 1, "one key run opens the door")
	_check("Lock opened (1 key run)" in status_label.text, "the results line reports the key run")
	_check(state.graph.lock_open, "the door stays open for the rest of the raid")

	controller._advance_results_exit(10.0)
	_check(state.phase == state.Phase.RESULTS, "results wait for a click before the fade")
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(2.0)
	_check(state.phase == state.Phase.BUILD, "the fade returns to the same build board")
	_check(not state.graph.lock_open, "RESULTS -> BUILD re-locks the door")
	_check(state.graph.has_lock(), "the lock pair survives the post-raid transition")
	_check(state.run.level == 2, "the post-raid build advances the level")
	_check(lock_button.disabled, "the build board keeps the used lock card disabled")
	_check(lock_button.get_node("Name").text == "LOCK PLACED", "the lock card stays a readout")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run")
	_check(state.run.gold == 95, "the fresh hoard is full")
	_check(not state.graph.has_lock(), "the fresh run has no lock")
	_check(not lock_button.disabled, "the fresh lock card is clickable again")
	_check(lock_button.get_node("Name").text == "LOCK + KEY", "the fresh card gets its name back")
	_check(lock_button.get_node("Price").text == "60g", "the fresh card gets its price back")
	_check(
		"one per dungeon" in lock_button.get_node("SubtitleClip/Subtitle").text,
		"the fresh card gets its subtitle back"
	)

	dungeon.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("M6 scene checks passed (lock card, corridor purchase, Key Room content rules, raid status, post-raid re-lock, R reset).")
		quit(0)
	else:
		push_error("M6 scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
