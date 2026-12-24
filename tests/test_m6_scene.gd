extends SceneTree

## Headless M6 scene check: the LOCK + KEY card in the Traps tab, the two-click
## built-corridor then player-chosen Key Room flow, the entrance-side key rule and
## its normal content rules, the raid status feed for blocked/keyed doors,
## regeneration at RESULTS -> BUILD, the 100% lock sale re-arming the card, and the
## card resetting on R.
## Run: godot --headless --path . --script res://tests/test_m6_scene.gd

const RoomValidatorScript = preload("res://scripts/systems/room_validator.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
	var overlay: Node = dungeon.get_node_or_null("BuildOverlay")
	_check(overlay != null, "the build overlay exists")
	if overlay == null:
		dungeon.queue_free()
		_finish()
		return
	var unit_view = dungeon.get_node_or_null("UnitView")
	_check(unit_view != null, "the UnitView exists")
	var status_label: Label = hud.status_label
	var lock_button: Button = hud.lock_button
	_check(status_label != null, "the HUD status strip exists")
	_check(lock_button != null, "the Traps tab has the lock card")
	if status_label == null or lock_button == null:
		dungeon.queue_free()
		_finish()
		return
	var bus = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload exists")
	var lock_statuses: Array[String] = []
	var key_statuses: Array[String] = []
	if bus != null:
		bus.lock_blocked.connect(func(_hero_id: int, _room_id: int) -> void:
			lock_statuses.append(status_label.text)
		)
		bus.key_retrieved.connect(func(_hero_id: int, _room_id: int) -> void:
			key_statuses.append(status_label.text)
		)
	_check(lock_button.get_parent() == hud.trap_list, "the lock card sits in the Traps tab")

	var status_before: String = status_label.text
	var traps_tab: Button = hud.tab_buttons.get("traps", null)
	_check(traps_tab != null, "the Traps tab exists")
	if traps_tab != null:
		traps_tab.pressed.emit()
		_check(hud.trap_list.is_visible_in_tree(), "the Traps tab shows its stock")
		_check(lock_button.is_visible_in_tree(), "the lock card is visible in the Traps tab")

	# Select the lock, then try a bare gap: the corridor must be bought first.
	var gold_before_press: int = state.run.gold
	var lock_cost: int = data.get_cost("lock_and_key")
	lock_button.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_LOCK, "the lock card arms the lock placement")
	_check(
		state.run.gold == gold_before_press - lock_cost,
		"pressing the lock card reserves its gold immediately"
	)
	_check(_status_changed(status_label, status_before), "the lock selection updates the status feed")
	status_before = status_label.text
	controller.hovered_edge = Vector2i(11, 15)
	overlay.hovered_edge = Vector2i(11, 15)
	_check(
		"PLACE LOCK HERE" in overlay.lock_edge_tooltip(),
		"an armed lock card gives a built-corridor hover tooltip"
	)
	controller.hovered_room = 5
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(not state.graph.has_lock(), "a room click cannot place the lock")
	_check(_status_changed(status_label, status_before), "a room click reports why the lock cannot go there")
	status_before = status_label.text
	_check(controller.selected_kind == hud.SELECT_LOCK, "the lock card stays armed after a room click")
	var gold_before: int = state.run.gold
	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(0, 4)
	controller._handle_click()
	_check(not state.graph.has_lock(), "a bare gap cannot take the lock")
	_check(_status_changed(status_label, status_before), "the HUD asks for the corridor before the lock")
	status_before = status_label.text
	_check(state.run.gold == gold_before, "the refused lock costs no extra gold")

	# The starting 11-15 corridor is already built. The first click stages it;
	# the key is not bought until the player clicks an eligible room.
	gold_before = state.run.gold
	controller.hovered_edge = Vector2i(11, 15)
	controller.hovered_room = -1
	controller._handle_click()
	_check(not state.graph.has_lock(), "staging a corridor does not buy the lock yet")
	_check(controller.pending_lock_edge == Vector2i(11, 15), "the corridor is staged for the key click")
	_check(state.run.gold == gold_before, "staging the lock costs no extra gold")
	_check(_status_changed(status_label, status_before), "the HUD asks for the key room")
	_check(
		"PLACE KEY IN ROOM" in overlay.key_room_tooltip(1),
		"a staged key room gets a board tooltip like the Buy Egg warning"
	)
	status_before = status_label.text

	# A fixed room cannot hold the key; the staged corridor survives the refusal.
	controller.hovered_room = 0
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(not state.graph.has_lock(), "the Entrance cannot hold the key")
	_check(state.run.gold == gold_before, "a refused key room costs no extra gold")
	_check(controller.pending_lock_edge == Vector2i(11, 15), "the staged corridor survives a refused key room")
	_check(_status_changed(status_label, status_before), "the HUD reports why that room cannot hold the key")
	status_before = status_label.text

	# Room 1 is open, non-fixed, and reachable without crossing the staged door.
	controller.hovered_room = 1
	controller._handle_click()
	_check(state.graph.has_lock(), "a staged corridor plus a key room buys the one lock")
	_check(state.graph.lock_edge == Vector2i(11, 15), "the chosen lock edge is recorded")
	_check(state.graph.key_room_id == 1, "the clicked room holds the key")
	_check(
		controller.pending_lock_edge == DungeonGraph.INVALID_EDGE,
		"the staged corridor clears after the purchase"
	)
	_check(state.run.gold == gold_before, "placing the lock spends no extra gold after reservation")
	_check(_status_changed(status_label, status_before), "the HUD reports the Key Room after the purchase")
	status_before = status_label.text
	_check(
		controller.selected_kind == hud.SELECT_NONE,
		"the card clears after the purchase instead of arming a default monster"
	)
	_check(lock_button.disabled, "the used lock card is disabled")
	_check(RoomValidatorScript.board_errors(state.graph).is_empty(), "the bought pair is board-legal")

	# Placed lock hover echoes the pick/backtrack help. Key rooms show help in
	# the HUD strip but no brown hover rect on the board.
	controller.hovered_edge = state.graph.lock_edge
	controller.hovered_room = -1
	overlay.hovered_edge = state.graph.lock_edge
	overlay.hovered_room = -1
	controller._refresh()
	_check(
		"LOCKED DOOR" in hud.help_label.text.to_upper(),
		"hovering the placed lock explains the pick and backtrack rules"
	)
	_check("LOCKED DOOR" in overlay.lock_edge_tooltip(), "the placed lock draws a board tooltip")
	_check(overlay.lock_edge_tooltip_rect().size != Vector2.ZERO, "that tooltip has a board box")
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller.hovered_room = state.graph.key_room_id
	overlay.hovered_edge = DungeonGraph.INVALID_EDGE
	overlay.hovered_room = state.graph.key_room_id
	controller._refresh()
	_check(
		"KEY ROOM" in hud.help_label.text.to_upper(),
		"hovering the placed Key Room explains the free marker"
	)
	_check(
		overlay.key_room_tooltip(state.graph.key_room_id).is_empty(),
		"a placed Key Room shows no hover tooltip rect"
	)
	_check(
		overlay.key_room_tooltip_rect(state.graph.key_room_id).size == Vector2.ZERO,
		"a placed Key Room has no hover tooltip box"
	)
	# Fund the content checks without depending on exact price values.
	state.run.gold = 1000
	controller._select_lock()
	_check(_status_changed(status_label, status_before), "a second lock is refused in the HUD")
	status_before = status_label.text

	# The key is a free marker: the Key Room keeps the normal content rules.
	var key_room: RoomState = state.graph.get_room(1)
	gold_before = state.run.gold
	controller._select_trap("spike_pit")
	controller.hovered_room = 1
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller._handle_click()
	_check(key_room.trap != null, "the Key Room takes a trap; the key uses no trap slot")
	_check(state.run.gold < gold_before, "the Key Room trap spends gold")
	gold_before = state.run.gold
	_check(state.build.sell_trap(1), "the test trap sells back out of the Key Room")
	_check(state.run.gold > gold_before, "the trap sale returns gold")

	gold_before = state.run.gold
	controller._select_monster("slime")
	controller._handle_click()
	_check(key_room.monsters.size() == 1, "the Key Room takes a guard")
	_check(state.run.gold < gold_before, "the guard spends gold")
	gold_before = state.run.gold
	controller._select_monster("slime")
	controller._handle_click()
	_check(key_room.monsters.size() == 2, "the Key Room takes a second guard; the key uses no monster slot")
	_check(state.run.gold < gold_before, "the second guard spends gold")
	gold_before = state.run.gold
	_check(state.build.sell_monster(key_room.monsters[1].instance_id), "the extra guard sells back")
	_check(state.run.gold > gold_before, "the guard sale returns gold")

	gold_before = state.run.gold
	controller._select_trap("spike_pit")
	status_before = status_label.text
	controller._handle_click()
	_check(key_room.trap == null, "a monster-filled Key Room still refuses a trap")
	_check(_status_changed(status_label, status_before), "the normal room XOR rule reaches the status feed")
	status_before = status_label.text
	_check(state.run.gold == gold_before, "the refused trap costs nothing")

	# Clear the guard so the raid is guaranteed to reach the door and fetch the key.
	gold_before = state.run.gold
	_check(state.build.sell_monster(key_room.monsters[0].instance_id), "the last guard sells before the raid")
	_check(state.run.gold > gold_before, "the last guard sale returns gold")

	# A peasant raid must hit the door, backtrack for the key, and re-walk to the
	# Hoard. Signals drive the status strip while the sim steps.
	var raid_status_before: String = status_label.text
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "START NEXT WAVE enters the raid")
	_check(state.raid != null, "the raid sim exists")
	if state.raid == null:
		dungeon.queue_free()
		_finish()
		return
	var guard: int = 0
	while state.phase == state.Phase.RAID and guard < 8000:
		state.raid.step()
		guard += 1
	_check(guard < 8000, "the locked raid terminates")
	_check(state.phase == state.Phase.RESULTS, "the locked raid reaches results")
	_check(
		not lock_statuses.is_empty() and lock_statuses[0] != raid_status_before,
		"the HUD reports the locked door"
	)
	_check(
		not key_statuses.is_empty() and key_statuses[0] != raid_status_before,
		"the HUD reports the key retrieval"
	)
	_check(state.raid.lock_blocks_total >= 1, "at least one hero hit the door")
	_check(state.raid.lock_picks_total == 0, "the L1 peasants never pick the lock")
	_check(state.raid.keys_fetched_total == 1, "one key run opens the door")
	_check(state.graph.lock_open, "the door stays open for the rest of the raid")

	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.RESULTS, "results wait for a click before the fade")
	controller._handle_click_at(Vector2.ZERO)
	controller._advance_results_exit(999.0)
	_check(state.phase == state.Phase.BUILD, "the fade returns to the same build board")
	_check(not state.graph.lock_open, "RESULTS -> BUILD re-locks the door")
	_check(state.graph.has_lock(), "the lock pair survives the post-raid transition")
	_check(state.run.level == 2, "the post-raid build advances the level")
	_check(lock_button.disabled, "the build board keeps the used lock card disabled")

	controller._start_new_run()
	_check(state.phase == state.Phase.BUILD, "R starts a fresh run")
	_check(state.run.gold > 0, "the fresh hoard is funded")
	_check(not state.graph.has_lock(), "the fresh run has no lock")
	_check(not lock_button.disabled, "the fresh lock card is clickable again")

	# Selling the placed lock refunds 100%, keeps its corridor, and re-arms
	# LOCK + KEY so the player can place the pair somewhere else.
	state.run.earn(500)
	_check(state.build.buy_corridor(4, 5), "buy a corridor for the lock sale check")
	_check(state.build.buy_lock(4, 5, 1), "place a lock on 4-5 with its key in room 1")
	var gold_before_lock_sale: int = state.run.gold
	var lock_gap: Vector2 = state.graph.edge_rect_px(4, 5).get_center()
	controller._update_hover_at(lock_gap)
	_check(
		unit_view.corridor_sell_sells_lock(Vector2i(4, 5)),
		"the locked corridor offers the lock sale"
	)
	_check(
		unit_view.corridor_sell_refund(Vector2i(4, 5)) == lock_cost,
		"the locked corridor quotes the 100% lock refund"
	)
	status_before = status_label.text
	var lock_button_rect: Rect2 = unit_view.corridor_sell_button_rect(Vector2i(4, 5))
	controller._update_hover_at(lock_button_rect.get_center())
	controller._handle_click_at(lock_button_rect.get_center())
	_check(
		not state.graph.has_lock() and state.graph.key_room_id == -1,
		"the lock sale clears the lock and key marker"
	)
	_check(state.graph.has_corridor(4, 5), "the lock sale keeps the corridor built")
	_check(controller.selected_kind == hud.SELECT_LOCK, "the lock sale auto-arms LOCK + KEY")
	_check(not lock_button.disabled, "the re-armed lock card is enabled")
	_check(_status_changed(status_label, status_before), "the lock sale updates the status feed")
	_check(
		state.run.gold == gold_before_lock_sale,
		"the 100% refund is immediately reserved by the re-armed card"
	)
	controller._clear_stock_pick()
	_check(
		state.run.gold == gold_before_lock_sale + lock_cost,
		"canceling the re-armed card returns the full lock refund"
	)

	# Re-buy the pair on a different corridor and key room.
	_check(state.build.buy_corridor(0, 4), "buy the 0-4 corridor for the relocated lock")
	_check(not state.graph.has_lock(), "no lock remains before the re-buy")
	lock_button.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_LOCK, "the lock card arms again for a new placement")
	controller.hovered_room = -1
	controller.hovered_edge = Vector2i(0, 4)
	controller._handle_click()
	_check(controller.pending_lock_edge == Vector2i(0, 4), "the new corridor is staged")
	controller.hovered_edge = DungeonGraph.INVALID_EDGE
	controller.hovered_room = 5
	controller._handle_click()
	_check(
		state.graph.lock_edge == Vector2i(0, 4) and state.graph.key_room_id == 5,
		"the relocated lock and key land on the new corridor and room"
	)
	_check(
		state.graph.has_corridor(4, 5)
			and RoomValidatorScript.board_errors(state.graph).is_empty(),
		"the old corridor stays and the relocated pair is board-legal"
	)

	dungeon.queue_free()
	_finish()


func _status_changed(status_label: Label, previous: String) -> bool:
	return status_label != null and not status_label.text.is_empty() and status_label.text != previous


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

