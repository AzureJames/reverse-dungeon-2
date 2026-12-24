extends TestBase

## Headless check for the BUILD MOVE button beside SELL: hovering a placed
## monster shows a forged MOVE button, clicking it disables that monster and
## arms a room-pick move, invalid rooms are refused while the move stays armed,
## a valid room relocates the monster for free (keeping id/item/stats), and
## CANCEL / stock picks / leaving BUILD clear the mode.
## Run: godot --headless --path . --script res://tests/test_move_monster_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(31)
	var state = ctx.state
	var hud = ctx.hud
	var dungeon = ctx.dungeon
	if state == null or dungeon == null or hud == null:
		_finish()
		return
	dungeon.set_process(false)
	var unit_view = dungeon.get_node_or_null("UnitView")
	if unit_view == null:
		_finish()
		return
	var controller: Node = dungeon
	state.run.earn(5000)

	var moves: Array = []
	state.build.monster_moved.connect(
		func(monster_id: int, from_room_id: int, to_room_id: int) -> void:
			moves.append([monster_id, from_room_id, to_room_id])
	)

	# --- Geometry and arming -------------------------------------------------
	_check(state.build.place_monster(1, "skeleton"), "a skeleton is placed in room 1")
	var room_one: RoomState = state.graph.get_room(1)
	if room_one.monsters.is_empty():
		_finish()
		return
	var skeleton: MonsterState = room_one.monsters[0]
	var skeleton_id: int = skeleton.instance_id
	_check(state.build.buy_item(skeleton_id, "whetstone"), "the skeleton equips a whetstone")
	var base_attack: int = skeleton.attack
	var base_max_hp: int = skeleton.max_hp
	var base_interval: float = skeleton.attack_interval_s
	_check(
		not state.build.can_move_monster(skeleton_id, 1).is_empty(),
		"the source room refuses a move to itself"
	)
	_check(
		not state.build.can_move_monster_to_anywhere(-1),
		"a missing monster has no legal destination"
	)
	_check(not state.build.move_monster(-1, 5), "move_monster refuses a missing monster")

	var token: Vector2 = unit_view.monster_position(skeleton_id)
	controller._update_hover_at(token)
	_check(unit_view.active_sell_monster_id() == skeleton_id, "hovering arms the monster pair")
	var sell_rect: Rect2 = unit_view.sell_button_rect(skeleton_id)
	var move_rect: Rect2 = unit_view.move_button_rect(skeleton_id)
	_check(
		move_rect.position.x == sell_rect.end.x + unit_view.FORGED_BUTTON_GAP
		and is_equal_approx(move_rect.position.y, sell_rect.position.y)
		and is_equal_approx(move_rect.size.y, sell_rect.size.y),
		"the MOVE button sits beside SELL with the same height"
	)
	_check(
		unit_view.move_button_target_at_position(move_rect.get_center()) == skeleton_id,
		"the hovered monster's MOVE button is clickable"
	)
	_check(unit_view.monster_move_enabled(skeleton_id), "the skeleton has a legal destination")
	_check(
		unit_view.sell_button_at_position(sell_rect.get_center()) == skeleton_id,
		"the SELL button remains reachable beside MOVE"
	)
	_check(
		unit_view._monster_move_label(skeleton_id) == unit_view.MOVE_LABEL,
		"the idle label reads MOVE"
	)

	var gold_before_arm: int = state.run.gold
	controller._handle_click_at(move_rect.get_center())
	_check(controller.pending_move_monster_id == skeleton_id, "clicking MOVE arms the move")
	_check(unit_view.moving_monster_id == skeleton_id, "UnitView marks the moving monster")
	_check(unit_view.is_monster_disabled_for_move(skeleton_id), "the monster draws disabled")
	_check(
		unit_view._monster_move_label(skeleton_id) == unit_view.CANCEL_MOVE_LABEL,
		"the armed button flips to CANCEL"
	)
	_check(
		unit_view.sell_button_target_at_position(sell_rect.get_center()).is_empty(),
		"SELL is inert while a move is armed"
	)
	_check(
		unit_view.move_button_target_at_position(
			unit_view.move_button_rect(skeleton_id).get_center()
		) == skeleton_id,
		"the CANCEL button is live while armed"
	)
	_check(
		String(hud.help_label.text).contains("MOVE")
		and String(hud.status_label.text).contains("disabled"),
		"the help and status strips explain the armed move"
	)
	_check(
		state.run.gold == gold_before_arm and room_one.monsters.size() == 1,
		"arming a move spends no gold and relocates nothing"
	)

	# --- Invalid room clicks keep the move armed -----------------------------
	_check(state.build.place_trap(5, "spike_pit"), "a spike pit guards room 5")
	for index in 4:
		_check(
			state.build.place_monster(6, "slime"),
			"room 6 fills monster slot %d" % (index + 1)
		)
	var gold_before_refusals: int = state.run.gold
	var counts_before: Array[int] = []
	for room_id in state.graph.room_ids():
		counts_before.append(state.graph.get_room(room_id).monsters.size())
	for bad_room in [1, 2, 0, 5, 6]:
		controller._handle_click_at(state.graph.room_center_px(bad_room))
		_check(
			controller.pending_move_monster_id == skeleton_id,
			"refusing room %d keeps the move armed" % bad_room
		)
		_check(
			not state.build.last_error.is_empty(),
			"refusing room %d reports a reason" % bad_room
		)
		var counts_after: Array[int] = []
		for room_id in state.graph.room_ids():
			counts_after.append(state.graph.get_room(room_id).monsters.size())
		_check(
			counts_after == counts_before,
			"refusing room %d leaves the board unchanged" % bad_room
		)
	controller._handle_click_at(Vector2(-80.0, -80.0))
	_check(
		controller.pending_move_monster_id == skeleton_id,
		"clicking outside the board keeps the move armed"
	)
	_check(
		state.run.gold == gold_before_refusals and room_one.monsters.size() == 1,
		"refused move clicks spend no gold and never move the monster"
	)

	# --- A valid room relocates the monster for free -------------------------
	var room_ten: RoomState = state.graph.get_room(10)
	var gold_before_move: int = state.run.gold
	controller._handle_click_at(state.graph.room_center_px(10))
	_check(controller.pending_move_monster_id == -1, "a valid room resolves the move")
	_check(unit_view.moving_monster_id == -1, "UnitView clears the moving state")
	_check(not unit_view.is_monster_disabled_for_move(skeleton_id), "the token re-enables")
	_check(room_one.monsters.is_empty(), "the source room is emptied")
	_check(
		room_ten.monsters.size() == 1 and room_ten.monsters[0] == skeleton,
		"the same monster instance lands in the target room"
	)
	_check(
		skeleton.instance_id == skeleton_id
		and skeleton.item_id == "whetstone"
		and skeleton.attack == base_attack
		and skeleton.max_hp == base_max_hp
		and is_equal_approx(skeleton.attack_interval_s, base_interval),
		"the move preserves id, item, and stats"
	)
	_check(
		skeleton.room_id == 10 and skeleton.home_room_id == 10
		and skeleton.position_px == state.graph.room_center_px(10),
		"the move retargets room, home, and position"
	)
	_check(state.run.gold == gold_before_move, "moving is free")
	_check(
		moves.size() == 1 and moves[0] == [skeleton_id, 1, 10],
		"monster_moved fires once with the source and target"
	)
	_check(
		String(hud.status_label.text).contains(room_ten.display_name()),
		"the status strip reports the destination room"
	)

	# --- Roamers retarget their home and clear transient roam fields ---------
	_check(state.build.place_monster(11, "bat"), "a bat is placed in room 11")
	var room_eleven: RoomState = state.graph.get_room(11)
	if room_eleven.monsters.is_empty():
		_finish()
		return
	var bat: MonsterState = room_eleven.monsters[0]
	var bat_id: int = bat.instance_id
	controller._update_hover_at(unit_view.monster_position(bat_id))
	controller._handle_click_at(unit_view.move_button_rect(bat_id).get_center())
	_check(controller.pending_move_monster_id == bat_id, "the bat's move is armed")
	bat.roam_target_room = 5
	bat.roam_last_room = 6
	bat.roam_pause_ticks = 9
	controller._handle_click_at(state.graph.room_center_px(1))
	_check(
		room_one.monsters.size() == 1 and room_one.monsters[0] == bat
		and room_eleven.monsters.is_empty(),
		"the bat relocates to room 1"
	)
	_check(
		bat.room_id == 1 and bat.home_room_id == 1
		and bat.roam_target_room == -1 and bat.roam_last_room == -1
		and bat.roam_pause_ticks == 0,
		"moving a roamer updates its lair and clears roam state"
	)
	_check(
		moves.size() == 2 and moves[1] == [bat_id, 11, 1],
		"the bat move emits monster_moved"
	)

	# --- CANCEL stops without moving -----------------------------------------
	_check(state.build.place_monster(11, "slime"), "a slime is placed in room 11")
	var slime: MonsterState = room_eleven.monsters[0]
	var slime_id: int = slime.instance_id
	controller._update_hover_at(unit_view.monster_position(slime_id))
	controller._handle_click_at(unit_view.move_button_rect(slime_id).get_center())
	_check(controller.pending_move_monster_id == slime_id, "the slime's move is armed")
	var cancel_center: Vector2 = unit_view.move_button_rect(slime_id).get_center()
	var gold_before_cancel: int = state.run.gold
	controller._handle_click_at(cancel_center)
	_check(controller.pending_move_monster_id == -1, "CANCEL clears the armed move")
	_check(unit_view.moving_monster_id == -1, "CANCEL re-enables the token")
	_check(
		room_eleven.monsters.size() == 1 and room_eleven.monsters[0] == slime,
		"CANCEL leaves the monster in place"
	)
	_check(
		state.run.gold == gold_before_cancel and moves.size() == 2,
		"CANCEL spends no gold and emits no move"
	)

	# --- A stock pick clears the armed move ----------------------------------
	controller.select_stock(hud.SELECT_MONSTER, "bat")
	controller._update_hover_at(unit_view.monster_position(slime_id))
	controller._handle_click_at(unit_view.move_button_rect(slime_id).get_center())
	_check(controller.pending_move_monster_id == slime_id, "the slime move arms again")
	_check(
		controller.selected_kind == hud.SELECT_NONE,
		"arming MOVE clears any stock rail pick"
	)
	controller.select_stock(hud.SELECT_MONSTER, "bat")
	_check(controller.pending_move_monster_id == -1, "picking stock cancels the armed move")
	_check(unit_view.moving_monster_id == -1, "picking stock clears the moving view state")
	controller.clear_stock_selection()

	# --- No legal destination grays out MOVE ---------------------------------
	for index in 3:
		_check(state.build.place_monster(1, "slime"), "room 1 fills slot %d" % (index + 2))
		_check(state.build.place_monster(10, "slime"), "room 10 fills slot %d" % (index + 2))
	_check(
		not state.build.can_move_monster_to_anywhere(slime_id),
		"a full/trapped board leaves no legal destination"
	)
	_check(
		not unit_view.monster_move_enabled(slime_id),
		"the MOVE button is disabled without a destination"
	)
	controller._update_hover_at(unit_view.monster_position(slime_id))
	var dead_move_rect: Rect2 = unit_view.move_button_rect(slime_id)
	_check(
		unit_view.move_button_target_at_position(dead_move_rect.get_center()) == -1,
		"the disabled MOVE button is inert"
	)
	controller._handle_click_at(dead_move_rect.get_center())
	_check(controller.pending_move_monster_id == -1, "clicking the disabled MOVE button does nothing")
	_check(
		room_eleven.monsters.size() == 1 and room_eleven.monsters[0] == slime,
		"the refused arm leaves the monster in place"
	)

	# --- Leaving BUILD clears the armed move ---------------------------------
	_check(state.build.sell_trap(5), "selling the room 5 trap reopens a destination")
	controller._update_hover_at(unit_view.monster_position(slime_id))
	_check(unit_view.monster_move_enabled(slime_id), "MOVE is live again with a destination")
	controller._handle_click_at(unit_view.move_button_rect(slime_id).get_center())
	_check(controller.pending_move_monster_id == slime_id, "the slime move is armed before the raid")
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the raid starts")
	_check(controller.pending_move_monster_id == -1, "starting a raid clears the armed move")
	_check(unit_view.moving_monster_id == -1, "starting a raid clears the moving view state")
	_check(
		room_eleven.monsters.size() == 1 and room_eleven.monsters[0] == slime,
		"unresolved moves never relocate during RAID"
	)

	dungeon.queue_free()
	_finish("MOVE monster checks passed (forged button, disabled token, refusals, free move, roamer, cancel, phase clear).")
