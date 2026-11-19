extends SceneTree

## Headless BUILD-sell check: hovering a placed monster pops a forged SELL button,
## clicking the token pins it so the button stays reachable, and clicking the
## button refunds 50% of the roster price (rounded down, 1g floor). Equipped items
## are lost, eggs are not sellable, and the affordance is disabled during RAID.
## Run: godot --headless --path . --script res://tests/test_sell_scene.gd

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
	var bus = root.get_node_or_null("EventBus")
	_check(state != null and data != null and bus != null, "autoloads exist")
	if state == null or data == null or bus == null:
		_finish()
		return
	state.new_run(23)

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
	var unit_view = dungeon.get_node_or_null("UnitView")
	var hud = dungeon.get_node_or_null("UI/HUD")
	_check(unit_view != null and hud != null, "the scene owns UnitView and HUD")
	if unit_view == null or hud == null:
		_finish()
		return

	# The shared refund rule uses the roster price, never item-upgraded stats.
	var slime_probe: MonsterState = MonsterState.new(data.get_monster_def("slime"), 0, -1)
	var skeleton_probe: MonsterState = MonsterState.new(
		data.get_monster_def("skeleton"), 0, -2
	)
	_check(slime_probe.sell_refund() == 7, "a 15g slime refunds 7g")
	_check(skeleton_probe.sell_refund() == 17, "a 35g skeleton refunds 17g")

	var sold: Array = []
	var refunded: Array = []
	bus.monster_sold.connect(func(monster_id: int, room_id: int, amount: int) -> void:
		sold.append([monster_id, room_id, amount])
	)
	bus.purchase_refunded.connect(func(kind: String, room_id: int, amount: int) -> void:
		refunded.append([kind, room_id, amount])
	)

	controller.select_stock("monster", "skeleton")
	var room: RoomState = state.graph.get_room(1)
	var room_center: Vector2 = state.graph.room_center_px(1)
	controller._update_hover_at(room_center)
	controller._handle_click_at(room_center)
	_check(room.monsters.size() == 1, "a skeleton is placed in room 1")
	_check(state.run.gold == 85, "the skeleton costs 35g")
	if room.monsters.is_empty():
		_finish()
		return
	var monster: MonsterState = room.monsters[0]
	var monster_id: int = monster.instance_id
	var token: Vector2 = unit_view.monster_position(monster_id)
	_check(unit_view.monster_at_position(token) == monster, "the token is hit-testable")
	_check(not unit_view.has_sell_button(), "no sell button shows before hover")

	controller._update_hover_at(token)
	_check(unit_view.has_sell_button(), "hovering the token arms the sell button")
	_check(unit_view.active_sell_monster_id() == monster_id, "the hovered monster owns it")
	_check(unit_view.sell_refund(monster_id) == 17, "the button quotes a 17g refund")
	var button: Rect2 = unit_view.sell_button_rect(monster_id)
	_check(button.size.x > 0.0 and button.size.y > 0.0, "the sell button has a hitbox")
	_check(button.get_center().y < token.y, "the button floats above the token")
	_check(
		room.monsters.size() == 1 and state.run.gold == 85,
		"hovering only shows the button; it does not sell"
	)

	controller._handle_click_at(token)
	_check(unit_view.pinned_monster_id == monster_id, "clicking the token pins the button")
	_check("SELL 17g" in hud.status_label.text, "the status quotes the pinned sell price")
	_check(
		room.monsters.size() == 1 and state.run.gold == 85,
		"clicking the token pins; it does not sell yet"
	)

	var button_center: Vector2 = button.get_center()
	controller._update_hover_at(button_center)
	_check(unit_view.active_sell_monster_id() == monster_id, "the pinned button survives the pointer move")
	_check(unit_view.sell_button_at_position(button_center) == monster_id, "the button is clicked")
	controller._handle_click_at(button_center)
	_check(room.monsters.is_empty(), "clicking the button removes the monster")
	_check(state.run.gold == 102, "the hoard gains the 17g refund")
	_check(hud.gold_label.text == "102g", "the HUD shows the refund")
	_check("+17g" in hud.status_label.text, "the status confirms the refund")
	_check(not unit_view.has_sell_button(), "the button clears once the token is gone")
	_check(unit_view.pinned_monster_id == -1, "the pin clears after a sale")
	_check(sold.size() == 1 and sold[0] == [monster_id, 1, 17], "monster_sold fires once")
	_check(
		refunded.size() == 1 and refunded[0] == ["monster", 1, 17],
		"purchase_refunded fires once"
	)
	_check(not state.build.sell_monster(monster_id), "a sold monster cannot be sold twice")
	_check(state.run.gold == 102, "the failed resale pays nothing")

	# Items are lost with the body: the refund stays at the base roster price.
	controller.select_stock("monster", "skeleton")
	var equipped_room: RoomState = state.graph.get_room(2)
	var equipped_center: Vector2 = state.graph.room_center_px(2)
	controller._update_hover_at(equipped_center)
	controller._handle_click_at(equipped_center)
	_check(equipped_room.monsters.size() == 1, "a second skeleton is placed")
	if equipped_room.monsters.is_empty():
		_finish()
		return
	var equipped: MonsterState = equipped_room.monsters[0]
	var equipped_id: int = equipped.instance_id
	var gold_after_place: int = state.run.gold
	_check(state.build.buy_item(equipped_id, "whetstone"), "the skeleton buys a whetstone")
	_check(equipped.item_id == "whetstone", "the item is equipped")
	controller._update_hover_at(unit_view.monster_position(equipped_id))
	controller._handle_click_at(unit_view.monster_position(equipped_id))
	var equipped_button: Vector2 = unit_view.sell_button_rect(equipped_id).get_center()
	controller._update_hover_at(equipped_button)
	controller._handle_click_at(equipped_button)
	_check(equipped_room.monsters.is_empty(), "the equipped skeleton is sold")
	_check(state.run.gold == gold_after_place - 30 + 17, "the item is lost; only 17g comes back")
	_check(sold.size() == 2 and sold[1][2] == 17, "the equipped sale still refunds 17g")

	# Eggs use monster slots but are not monsters and have no sell affordance.
	controller.select_stock("monster", "slime")
	var egg_room: RoomState = state.graph.get_room(5)
	var egg_room_center: Vector2 = state.graph.room_center_px(5)
	var place_away_from_token: Vector2 = egg_room_center + Vector2(28.0, -24.0)
	controller._update_hover_at(place_away_from_token)
	controller._handle_click_at(place_away_from_token)
	_check(egg_room.monsters.size() == 1, "a slime is placed beside the egg test")
	controller.select_stock("egg", "slime_egg")
	controller._update_hover_at(place_away_from_token)
	controller._handle_click_at(place_away_from_token)
	_check(egg_room.eggs.size() == 1, "a slime egg is placed in the same room")
	if egg_room.eggs.is_empty():
		_finish()
		return
	var egg = egg_room.eggs[0]
	var egg_position: Vector2 = Vector2.ZERO
	for info in unit_view._room_slot_infos(state.graph, egg_room):
		if info["kind"] == "egg":
			egg_position = info["position"]
	_check(egg_position != Vector2.ZERO, "the egg has a token position")
	_check(unit_view.monster_at_position(egg_position) == null, "the egg is not a monster target")
	unit_view.set_hovered_monster(egg.instance_id)
	_check(not unit_view.has_sell_button(), "hovering an egg never arms a sell button")
	var gold_before_egg_sale: int = state.run.gold
	_check(not state.build.sell_monster(egg.instance_id), "BuildSystem refuses to sell an egg")
	_check(state.run.gold == gold_before_egg_sale, "the refused egg sale pays nothing")
	_check(egg_room.eggs.size() == 1, "the egg stays in its slot")

	# The affordance belongs to BUILD only.
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the raid starts")
	var raid_token: Vector2 = unit_view.monster_position(egg_room.monsters[0].instance_id)
	controller._update_hover_at(raid_token)
	_check(not unit_view.has_sell_button(), "the sell button is hidden during RAID")
	var gold_before_raid_click: int = state.run.gold
	controller._handle_click_at(raid_token)
	_check(state.run.gold == gold_before_raid_click, "a raid click cannot sell a monster")
	_check(not unit_view.has_sell_button(), "the sell button stays hidden during RAID")

	dungeon.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Sell scene checks passed (hover, pin, refund, item loss, eggs, RAID).")
		quit(0)
	else:
		push_error("Sell scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
