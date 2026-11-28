extends TestBase

## Headless BUILD check for the two-click item flow:
##   1. click a placed monster (it gets a gold ring + its SELL button), then
##      click an item card — that item is bought and equipped on that monster;
##   2. click an item card first, then the placed monster — same purchase.
## A room click still equips the first empty holder, selection clears on phase
## changes/sales/new runs, and the item card stays armed for repeat buys.
## Run: godot --headless --path . --script res://tests/test_item_equip_scene.gd


func _run() -> void:
	var boot: Dictionary = await boot_dungeon(29)
	var state = boot.get("state")
	var data = boot.get("data")
	var dungeon: Node = boot.get("dungeon")
	var hud = boot.get("hud")
	if state == null or data == null or dungeon == null or hud == null:
		_finish()
		return
	dungeon.set_process(false)
	var unit_view = dungeon.get_node_or_null("UnitView")
	_check(unit_view != null, "the scene owns UnitView")
	if unit_view == null:
		_finish()
		return
	var controller: Node = dungeon
	var items: Dictionary = hud.item_buttons
	_check(items.has("whetstone") and items.has("hero_bait"), "item cards exist")

	# --- Monster -> item -----------------------------------------------------
	_check(state.build.place_monster(1, "skeleton"), "a skeleton is placed in room 1")
	var room: RoomState = state.graph.get_room(1)
	_check(room.monsters.size() == 1, "room 1 holds the skeleton")
	if room.monsters.is_empty():
		_finish()
		return
	var skeleton: MonsterState = room.monsters[0]
	var skeleton_id: int = skeleton.instance_id
	var token: Vector2 = unit_view.monster_position(skeleton_id)
	# The rescaled 93g skeleton leaves too little of the 95g start for a 30g
	# Whetstone, so top up before checking the purchase flow.
	state.run.earn(60)
	var gold_before: int = state.run.gold

	controller._update_hover_at(token)
	controller._handle_click_at(token)
	_check(
		controller.selected_placed_monster == skeleton_id,
		"clicking a placed monster selects it"
	)
	_check(
		unit_view.selected_monster_id == skeleton_id,
		"the view draws the selection ring on that monster"
	)
	_check(
		unit_view.pinned_monster_id == skeleton_id and unit_view.has_sell_button(),
		"the picked monster keeps its SELL button reachable"
	)
	_check(skeleton.item_id.is_empty(), "selecting alone buys nothing")
	_check(state.run.gold == gold_before, "selecting alone spends no gold")

	var whetstone: Button = items.get("whetstone", null)
	_check(whetstone != null, "the Whetstone card exists")
	if whetstone == null:
		_finish()
		return
	whetstone.pressed.emit()
	_check(skeleton.item_id == "whetstone", "monster -> item buys and equips")
	_check(state.run.gold == gold_before - 30, "the Whetstone price is charged once")
	_check(
		controller.selected_placed_monster == -1,
		"a successful equip clears the placed-monster pick"
	)
	_check(
		unit_view.selected_monster_id == -1,
		"the selection ring clears after the equip"
	)
	_check(
		hud._selected_item_id == "whetstone",
		"the item card stays armed for repeat purchases"
	)

	# An armed item on a monster that already holds one refuses cleanly.
	var gold_after: int = state.run.gold
	var totem: Button = items.get("vitality_totem", null)
	_check(totem != null, "the Vitality Totem card exists")
	if totem != null:
		totem.pressed.emit()
		controller._update_hover_at(token)
		controller._handle_click_at(token)
		_check(skeleton.item_id == "whetstone", "a second item is refused")
		_check(state.run.gold == gold_after, "the refused second item spends nothing")
		_check(
			"already holds an item" in hud.status_label.text,
			"the status explains the one-item limit"
		)

	# --- Item -> monster -----------------------------------------------------
	state.new_run(37)
	controller.clear_stock_selection()
	unit_view.clear_sell_target()
	_check(state.build.place_monster(1, "slime"), "a slime is placed in room 1")
	var bait_room: RoomState = state.graph.get_room(1)
	if bait_room.monsters.is_empty():
		_finish()
		return
	var slime: MonsterState = bait_room.monsters[0]
	var slime_token: Vector2 = unit_view.monster_position(slime.instance_id)
	var bait_gold: int = state.run.gold

	var bait: Button = items.get("hero_bait", null)
	_check(bait != null, "the Hero Bait card exists")
	if bait == null:
		_finish()
		return
	bait.pressed.emit()
	_check(
		controller.selected_kind == hud.SELECT_ITEM
		and hud._selected_item_id == "hero_bait",
		"clicking an item arms it without a target"
	)
	_check(slime.item_id.is_empty(), "arming an item alone buys nothing")
	_check(state.run.gold == bait_gold, "arming an item alone spends no gold")

	controller._update_hover_at(slime_token)
	controller._handle_click_at(slime_token)
	_check(slime.item_id == "hero_bait", "item -> monster buys and equips")
	_check(state.run.gold == bait_gold - 20, "the Hero Bait price is charged once")
	_check(
		controller.selected_placed_monster == -1,
		"the item -> monster flow leaves no stale pick"
	)

	# The armed card can equip another monster in one more click. Top up for the
	# 35g bat + 20g bait after the first purchase.
	state.run.earn(30)
	_check(state.build.place_monster(2, "bat"), "a bat is placed in room 2")
	var bat_room: RoomState = state.graph.get_room(2)
	if not bat_room.monsters.is_empty():
		var bat: MonsterState = bat_room.monsters[0]
		controller._update_hover_at(unit_view.monster_position(bat.instance_id))
		controller._handle_click_at(unit_view.monster_position(bat.instance_id))
		_check(bat.item_id == "hero_bait", "the armed card equips a second monster")

	# --- Room-click fallback still works ------------------------------------
	state.new_run(41)
	controller.clear_stock_selection()
	unit_view.clear_sell_target()
	_check(state.build.place_monster(1, "slime"), "a fallback slime is placed")
	var fallback_room: RoomState = state.graph.get_room(1)
	var fallback: MonsterState = fallback_room.monsters[0]
	items["whetstone"].pressed.emit()
	controller._update_hover_at(state.graph.room_center_px(1))
	controller._handle_click_at(state.graph.room_center_px(1))
	_check(
		fallback.item_id == "whetstone",
		"an armed item still equips via a room click"
	)

	# --- Clearing on phase change and new run -------------------------------
	state.new_run(43)
	controller.clear_stock_selection()
	_check(state.build.place_monster(1, "slime"), "a phase-change slime is placed")
	var phase_room: RoomState = state.graph.get_room(1)
	var phase_monster: MonsterState = phase_room.monsters[0]
	controller._update_hover_at(unit_view.monster_position(phase_monster.instance_id))
	controller._handle_click_at(unit_view.monster_position(phase_monster.instance_id))
	_check(controller.selected_placed_monster == phase_monster.instance_id, "pick is live")
	controller._on_phase_changed(state.Phase.BUILD, state.Phase.RAID)
	_check(
		controller.selected_placed_monster == -1
		and unit_view.selected_monster_id == -1,
		"leaving BUILD clears the placed-monster pick"
	)

	_finish("Item two-click flow checks passed.")
