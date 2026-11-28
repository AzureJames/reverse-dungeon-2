extends SceneTree

## Headless BUILD-sell check: hovering a placed monster, trap, or built corridor
## pops a forged SELL button, clicking the token/glyph/gap pins it so the button
## stays reachable, and clicking the button refunds 50% of the base price
## (rounded down, 1g floor). A corridor that is the only Hoard path draws a
## disabled button. Equipped items are lost, eggs are not sellable, and all
## affordances are disabled during RAID.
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
	_check(slime_probe.sell_refund() == 13, "a 26g slime refunds 13g")
	_check(skeleton_probe.sell_refund() == 46, "a 93g skeleton refunds 46g")
	var spike_probe: TrapState = TrapState.new(data.get_trap_def("spike_pit"), 0)
	var boulder_probe: TrapState = TrapState.new(data.get_trap_def("boulder"), 0)
	var gas_probe: TrapState = TrapState.new(data.get_trap_def("gas_vent"), 0)
	_check(spike_probe.sell_refund() == 12, "a 25g spike pit refunds 12g")
	_check(boulder_probe.sell_refund() == 44, "an 89g boulder refunds 44g")
	_check(gas_probe.sell_refund() == 36, "a 73g gas vent refunds 36g")

	var sold: Array = []
	var refunded: Array = []
	var traps_sold: Array = []
	var corridors_sold: Array = []
	bus.monster_sold.connect(func(monster_id: int, room_id: int, amount: int) -> void:
		sold.append([monster_id, room_id, amount])
	)
	bus.trap_sold.connect(func(room_id: int, amount: int) -> void:
		traps_sold.append([room_id, amount])
	)
	bus.corridor_sold.connect(func(room_a: int, room_b: int, amount: int) -> void:
		corridors_sold.append([room_a, room_b, amount])
	)
	bus.purchase_refunded.connect(func(kind: String, room_id: int, amount: int) -> void:
		refunded.append([kind, room_id, amount])
	)

	# Corridors use the same forged SELL affordance. A shortcut can be sold for
	# 7g; a cut edge is greyed because the Hoard has no other route.
	_check(state.build.corridor_sell_refund() == 7, "a 15g corridor refunds 7g")
	var short_edge := Vector2i(4, 5)
	_check(state.build.buy_corridor(4, 5), "buy the 4-5 shortcut for the corridor test")
	_check(state.run.gold == 80, "the shortcut costs 15g")
	var short_gap: Vector2 = state.graph.edge_rect_px(4, 5).get_center()
	_check(unit_view.corridor_at_position(short_gap) == short_edge, "the built gap is hit-testable")
	controller._update_hover_at(short_gap)
	_check(unit_view.has_sell_button(), "hovering a built corridor arms the sell button")
	_check(unit_view.active_sell_corridor_edge() == short_edge, "the hovered corridor owns it")
	_check(unit_view.corridor_sell_refund(short_edge) == 7, "the corridor button quotes a 7g refund")
	_check(unit_view.corridor_sell_enabled(short_edge), "a shortcut can be sold")
	var short_button: Rect2 = unit_view.corridor_sell_button_rect(short_edge)
	_check(
		short_button.size.x > 0.0 and short_button.size.y > 0.0,
		"the corridor sell button has a hitbox"
	)
	_check(short_button.get_center().y < short_gap.y, "the corridor button floats above the gap")
	_check(
		state.graph.has_corridor(4, 5) and state.run.gold == 80,
		"hovering only shows the corridor button"
	)
	controller._handle_click_at(short_gap)
	_check(unit_view.pinned_corridor == short_edge, "clicking the gap pins the corridor button")
	_check("SELL 7g" in hud.status_label.text, "the status quotes the corridor refund")
	controller._update_hover_at(short_button.get_center())
	_check(
		unit_view.active_sell_corridor_edge() == short_edge,
		"the pinned corridor button survives the pointer move"
	)
	_check(
		unit_view.sell_button_target_at_position(short_button.get_center()).get("kind", "") == "corridor",
		"the corridor target is routed as a corridor"
	)
	controller._handle_click_at(short_button.get_center())
	_check(not state.graph.has_corridor(4, 5), "clicking the button removes the corridor")
	_check(state.run.gold == 87, "the hoard gains the 7g corridor refund")
	_check("+7g" in hud.status_label.text, "the status confirms the corridor refund")
	_check(not unit_view.has_sell_button(), "the corridor button clears once the gap is bare")
	_check(
		unit_view.pinned_corridor == DungeonGraph.INVALID_EDGE,
		"the corridor pin clears after a sale"
	)
	_check(
		corridors_sold.size() == 1 and corridors_sold[0] == [4, 5, 7],
		"corridor_sold fires once"
	)
	_check(refunded[-1] == ["corridor", 4, 7], "purchase_refunded reports the corridor sale")
	_check(not state.build.sell_corridor(4, 5), "a sold corridor cannot be sold twice")
	_check(state.run.gold == 87, "the failed corridor resale pays nothing")

	# A starting cut edge still draws a button, but it is disabled and inert.
	var cut_edge := Vector2i(0, 1)
	var cut_gap: Vector2 = state.graph.edge_rect_px(0, 1).get_center()
	controller._update_hover_at(cut_gap)
	_check(unit_view.active_sell_corridor_edge() == cut_edge, "the cut corridor still shows its button")
	_check(not unit_view.corridor_sell_enabled(cut_edge), "the only Hoard path is disabled")
	_check(
		"only path to the Hoard" in unit_view.corridor_sell_error(cut_edge),
		"the refusal explains the Hoard path"
	)
	var cut_button: Rect2 = unit_view.corridor_sell_button_rect(cut_edge)
	_check(cut_button.size.x > 0.0, "the disabled corridor button still draws")
	_check(
		unit_view.sell_button_target_at_position(cut_button.get_center()).is_empty(),
		"the disabled corridor button is not clickable"
	)
	var gold_before_cut: int = state.run.gold
	controller._handle_click_at(cut_gap)
	_check(
		"only path to the Hoard" in hud.status_label.text,
		"clicking the cut gap explains the refusal"
	)
	_check(
		unit_view.pinned_corridor == DungeonGraph.INVALID_EDGE,
		"a disabled corridor does not pin"
	)
	_check(
		state.graph.has_corridor(0, 1) and state.run.gold == gold_before_cut,
		"the cut corridor stays"
	)
	_check(not state.build.sell_corridor(0, 1), "BuildSystem refuses the cut corridor")

	# Reset the board for the monster/trap refund checks below.
	refunded.clear()
	corridors_sold.clear()
	state.new_run(23)
	state.run.gold = 128
	unit_view.clear_sell_target()
	controller.select_stock("monster", "skeleton")
	var room: RoomState = state.graph.get_room(1)
	var room_center: Vector2 = state.graph.room_center_px(1)
	controller._update_hover_at(room_center)
	controller._handle_click_at(room_center)
	_check(room.monsters.size() == 1, "a skeleton is placed in room 1")
	_check(state.run.gold == 35, "the skeleton costs 93g")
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
	_check(unit_view.sell_refund(monster_id) == 46, "the button quotes a 46g refund")
	var button: Rect2 = unit_view.sell_button_rect(monster_id)
	_check(button.size.x > 0.0 and button.size.y > 0.0, "the sell button has a hitbox")
	_check(button.get_center().y < token.y, "the button floats above the token")
	_check(
		room.monsters.size() == 1 and state.run.gold == 35,
		"hovering only shows the button; it does not sell"
	)

	controller._handle_click_at(token)
	_check(unit_view.pinned_monster_id == monster_id, "clicking the token pins the button")
	_check("SELL 46g" in hud.status_label.text, "the status quotes the pinned sell price")
	_check(
		room.monsters.size() == 1 and state.run.gold == 35,
		"clicking the token pins; it does not sell yet"
	)

	var button_center: Vector2 = button.get_center()
	controller._update_hover_at(button_center)
	_check(unit_view.active_sell_monster_id() == monster_id, "the pinned button survives the pointer move")
	_check(unit_view.sell_button_at_position(button_center) == monster_id, "the button is clicked")
	controller._handle_click_at(button_center)
	_check(room.monsters.is_empty(), "clicking the button removes the monster")
	_check(state.run.gold == 81, "the hoard gains the 46g refund")
	_check(hud.gold_label.text == "81g", "the HUD shows the refund")
	_check("+46g" in hud.status_label.text, "the status confirms the refund")
	_check(not unit_view.has_sell_button(), "the button clears once the token is gone")
	_check(unit_view.pinned_monster_id == -1, "the pin clears after a sale")
	_check(sold.size() == 1 and sold[0] == [monster_id, 1, 46], "monster_sold fires once")
	_check(
		refunded.size() == 1 and refunded[0] == ["monster", 1, 46],
		"purchase_refunded fires once"
	)
	_check(not state.build.sell_monster(monster_id), "a sold monster cannot be sold twice")
	_check(state.run.gold == 81, "the failed resale pays nothing")

	# Items are lost with the body: the refund stays at the base roster price.
	# Top up so both the 93g skeleton and its 30g whetstone fit.
	state.run.gold = 153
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
	_check(state.run.gold == gold_after_place - 30 + 46, "the item is lost; only 46g comes back")
	_check(sold.size() == 2 and sold[1][2] == 46, "the equipped sale still refunds 46g")

	# The §5 roster is expensive; top up so the egg and both trap checks stay funded.
	state.run.gold = 85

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

	# Traps mirror the monster affordance: one trap per room, so the room id is
	# the sale identity and the refund is 50% of the base trap price.
	controller.select_stock("trap", "spike_pit")
	var trap_room: RoomState = state.graph.get_room(8)
	var trap_room_center: Vector2 = state.graph.room_center_px(8)
	var gold_before_trap: int = state.run.gold
	controller._update_hover_at(trap_room_center)
	controller._handle_click_at(trap_room_center)
	_check(trap_room.trap != null, "a spike pit is placed in room 8")
	_check(state.run.gold == gold_before_trap - 25, "the spike pit costs 25g")
	if trap_room.trap == null:
		_finish()
		return
	var trap_spot: Vector2 = unit_view.trap_position(8)
	_check(trap_spot != Vector2.ZERO, "the trap has a glyph position")
	_check(unit_view.trap_at_position(trap_spot) == trap_room.trap, "the trap glyph is hit-testable")
	_check(not unit_view.has_sell_button(), "no trap sell button shows before hover")

	controller._update_hover_at(trap_spot)
	_check(unit_view.has_sell_button(), "hovering the trap arms the sell button")
	_check(unit_view.active_sell_trap_room() == 8, "the hovered trap owns it")
	_check(unit_view.trap_sell_refund(8) == 12, "the trap button quotes a 12g refund")
	var trap_button: Rect2 = unit_view.trap_sell_button_rect(8)
	_check(
		trap_button.size.x > 0.0 and trap_button.size.y > 0.0,
		"the trap sell button has a hitbox"
	)
	_check(trap_button.get_center().y < trap_spot.y, "the trap button floats above the glyph")
	_check(
		trap_room.trap != null and state.run.gold == gold_before_trap - 25,
		"hovering the trap only shows the button"
	)

	controller._handle_click_at(trap_spot)
	_check(unit_view.pinned_trap_room == 8, "clicking the trap glyph pins the button")
	_check("SELL 12g" in hud.status_label.text, "the status quotes the pinned trap price")
	controller._update_hover_at(trap_button.get_center())
	_check(unit_view.active_sell_trap_room() == 8, "the pinned trap button survives the pointer move")
	_check(
		unit_view.sell_button_target_at_position(trap_button.get_center()).get("kind", "") == "trap",
		"the trap target is routed as a trap"
	)
	var gold_before_trap_sale: int = state.run.gold
	controller._handle_click_at(trap_button.get_center())
	_check(trap_room.trap == null, "clicking the button removes the trap")
	_check(state.run.gold == gold_before_trap_sale + 12, "the hoard gains the 12g trap refund")
	_check("+12g" in hud.status_label.text, "the status confirms the trap refund")
	_check(not unit_view.has_sell_button(), "the trap button clears once the glyph is gone")
	_check(unit_view.pinned_trap_room == -1, "the trap pin clears after a sale")
	_check(traps_sold.size() == 1 and traps_sold[0] == [8, 12], "trap_sold fires once")
	_check(
		refunded[-1] == ["trap", 8, 12],
		"purchase_refunded reports the trap sale"
	)
	_check(not state.build.sell_trap(8), "a room without a trap cannot be sold")
	_check(state.run.gold == gold_before_trap_sale + 12, "the failed trap resale pays nothing")

	# Leave a trap in place to prove RAID hides and blocks the affordance.
	# Top up for the rescaled 36g choke vent after the spike-pit sale.
	state.run.gold = 50
	controller.select_stock("trap", "choke_vent")
	controller._update_hover_at(trap_room_center)
	controller._handle_click_at(trap_room_center)
	_check(trap_room.trap != null, "a choke vent is placed for the RAID check")
	var raid_trap_spot: Vector2 = unit_view.trap_position(8)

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
	controller._update_hover_at(raid_trap_spot)
	_check(not unit_view.has_sell_button(), "the trap sell button is hidden during RAID")
	var gold_before_trap_raid_click: int = state.run.gold
	controller._handle_click_at(raid_trap_spot)
	_check(state.run.gold == gold_before_trap_raid_click, "a raid click cannot sell a trap")
	var raid_gap: Vector2 = state.graph.edge_rect_px(0, 1).get_center()
	controller._update_hover_at(raid_gap)
	_check(not unit_view.has_sell_button(), "the corridor sell button is hidden during RAID")
	var gold_before_corridor_raid_click: int = state.run.gold
	controller._handle_click_at(raid_gap)
	_check(
		state.run.gold == gold_before_corridor_raid_click
		and state.graph.has_corridor(0, 1),
		"a raid click cannot sell a corridor"
	)

	dungeon.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Sell scene checks passed (monster + trap + corridor hover, pin, refund, disabled path, item loss, eggs, RAID).")
		quit(0)
	else:
		push_error("Sell scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
