extends SceneTree

## Headless BUILD-sell check: hovering a placed monster, trap, or built corridor
## arms a forged SELL button, clicking the token/glyph/gap pins it, and clicking
## the button refunds half the base price through BuildSystem and emits the sale
## signals. The only Hoard path is disabled; the locked door's button sells its
## lock + key pair at 100% and re-arms LOCK + KEY; an equipped monster can either
## UNEQUIP its item for half the item price or SELL with the item for half of
## both, eggs are not sellable, and all affordances are BUILD-only.
## Run: godot --headless --path . --script res://tests/test_sell_scene.gd

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _half_refund(refund: int, base_price: int) -> bool:
	return (
		base_price > 0 and refund > 0
		and absf(float(refund) - float(base_price) * 0.5) < 1.0
	)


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
	state.run.earn(500)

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

	# The shared refund rule reads the base price, never item-upgraded stats.
	var slime_probe: MonsterState = MonsterState.new(data.get_monster_def("slime"), 0, -1)
	var skeleton_probe: MonsterState = MonsterState.new(
		data.get_monster_def("skeleton"), 0, -2
	)
	_check(
		_half_refund(slime_probe.sell_refund(), data.get_monster_def("slime").cost),
		"a monster refunds half its roster price"
	)
	_check(
		_half_refund(skeleton_probe.sell_refund(), data.get_monster_def("skeleton").cost),
		"a second monster refund follows the same rule"
	)
	for trap_id in ["spike_pit", "boulder", "gas_vent"]:
		var probe: TrapState = TrapState.new(data.get_trap_def(trap_id), 0)
		_check(
			_half_refund(probe.sell_refund(), data.get_trap_price(trap_id)),
			"%s refunds half its base price" % trap_id
		)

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

	# Corridors use the same forged SELL affordance. A shortcut can be sold; a
	# cut edge is greyed because the Hoard/key has no route, while the locked
	# corridor offers the 100% lock sale below.
	var corridor_price: int = data.get_cost("corridor")
	var corridor_refund: int = state.build.corridor_sell_refund()
	_check(
		_half_refund(corridor_refund, corridor_price),
		"the corridor sell value is half its purchase price"
	)
	var short_edge := Vector2i(4, 5)
	var gold_before_corridor: int = state.run.gold
	_check(state.build.buy_corridor(4, 5), "buy the 4-5 shortcut for the corridor test")
	_check(
		state.run.gold == gold_before_corridor - corridor_price,
		"buying the shortcut charges its data price"
	)
	var short_gap: Vector2 = state.graph.edge_rect_px(4, 5).get_center()
	_check(unit_view.corridor_at_position(short_gap) == short_edge, "the built gap is hit-testable")
	controller._update_hover_at(short_gap)
	_check(unit_view.has_sell_button(), "hovering a built corridor arms the sell button")
	_check(unit_view.active_sell_corridor_edge() == short_edge, "the hovered corridor owns it")
	_check(
		unit_view.corridor_sell_refund(short_edge) == corridor_refund,
		"the corridor button quotes the BuildSystem refund"
	)
	_check(unit_view.corridor_sell_enabled(short_edge), "a shortcut can be sold")
	_check(
		state.graph.has_corridor(4, 5) and state.run.gold == gold_before_corridor - corridor_price,
		"hovering only shows the corridor button"
	)
	controller._handle_click_at(short_gap)
	_check(unit_view.pinned_corridor == short_edge, "clicking the gap pins the corridor button")
	var short_button: Rect2 = unit_view.corridor_sell_button_rect(short_edge)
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
	_check(
		state.run.gold == gold_before_corridor - corridor_price + corridor_refund,
		"the hoard gains the quoted corridor refund"
	)
	_check(not unit_view.has_sell_button(), "the corridor button clears once the gap is bare")
	_check(
		unit_view.pinned_corridor == DungeonGraph.INVALID_EDGE,
		"the corridor pin clears after a sale"
	)
	_check(
		corridors_sold.size() == 1 and corridors_sold[0] == [4, 5, corridor_refund],
		"corridor_sold fires once"
	)
	_check(refunded[-1] == ["corridor", 4, corridor_refund], "purchase_refunded reports the corridor sale")
	_check(not state.build.sell_corridor(4, 5), "a sold corridor cannot be sold twice")
	_check(state.run.gold == gold_before_corridor - corridor_price + corridor_refund, "the failed corridor resale pays nothing")

	# A starting cut edge still draws a button, but it is disabled and inert.
	var cut_edge := Vector2i(0, 1)
	var cut_gap: Vector2 = state.graph.edge_rect_px(0, 1).get_center()
	controller._update_hover_at(cut_gap)
	_check(unit_view.active_sell_corridor_edge() == cut_edge, "the cut corridor still shows its button")
	_check(not unit_view.corridor_sell_enabled(cut_edge), "the only Hoard path is disabled")
	var cut_button: Rect2 = unit_view.corridor_sell_button_rect(cut_edge)
	_check(
		unit_view.sell_button_target_at_position(cut_button.get_center()).is_empty(),
		"the disabled corridor button is not clickable"
	)
	var gold_before_cut: int = state.run.gold
	controller._handle_click_at(cut_gap)
	_check(
		unit_view.pinned_corridor == DungeonGraph.INVALID_EDGE,
		"a disabled corridor does not pin"
	)
	_check(
		state.graph.has_corridor(0, 1) and state.run.gold == gold_before_cut,
		"the cut corridor stays"
	)
	_check(not state.build.sell_corridor(0, 1), "BuildSystem refuses the cut corridor")

	# The locked door's forged button sells its lock + key pair back at 100%
	# instead of removing the corridor, and immediately re-arms LOCK + KEY.
	_check(state.build.buy_corridor(4, 5), "rebuild the shortcut for the lock test")
	_check(state.build.buy_lock(4, 5), "the built corridor can hold the lock")
	var lock_cost: int = data.get_cost("lock_and_key")
	var lock_gap: Vector2 = state.graph.edge_rect_px(4, 5).get_center()
	controller._update_hover_at(lock_gap)
	_check(unit_view.active_sell_corridor_edge() == short_edge, "the locked corridor still shows its button")
	_check(unit_view.corridor_sell_enabled(short_edge), "the locked door offers the lock sale")
	_check(unit_view.corridor_sell_sells_lock(short_edge), "the locked corridor button is a lock sale")
	_check(
		unit_view.corridor_sell_refund(short_edge) == lock_cost,
		"the locked door quotes the full 100% lock refund"
	)
	var lock_button: Rect2 = unit_view.corridor_sell_button_rect(short_edge)
	var gold_before_lock_sale: int = state.run.gold
	var corridor_sales_before_lock: int = corridors_sold.size()
	controller._handle_click_at(lock_gap)
	_check(unit_view.pinned_corridor == short_edge, "clicking the locked gap pins its button")
	_check(
		state.graph.has_lock() and state.graph.has_corridor(4, 5)
			and state.run.gold == gold_before_lock_sale,
		"pinning the locked door does not sell it yet"
	)
	controller._update_hover_at(lock_button.get_center())
	_check(
		unit_view.sell_button_target_at_position(lock_button.get_center()).get("kind", "") == "corridor",
		"the locked-door button routes through the corridor target"
	)
	controller._handle_click_at(lock_button.get_center())
	_check(
		not state.graph.has_lock() and state.graph.key_room_id == -1,
		"clicking SELL LOCK removes the lock + key pair"
	)
	_check(state.graph.has_corridor(4, 5), "selling the lock keeps the corridor built")
	_check(controller.selected_kind == hud.SELECT_LOCK, "selling the lock re-arms the LOCK + KEY card")
	_check(not hud.lock_button.disabled, "the lock card is clickable again after the sale")
	_check(state.build.reserved_lock_cost == lock_cost, "the re-armed card reserves the lock price again")
	_check(refunded[-1] == ["lock", 4, lock_cost], "purchase_refunded reports the 100% lock refund")
	_check(corridors_sold.size() == corridor_sales_before_lock, "selling the lock emits no corridor sale")
	_check(
		unit_view.corridor_sell_refund(short_edge) == corridor_refund
			and not unit_view.corridor_sell_sells_lock(short_edge),
		"the freed corridor now quotes the ordinary 50% corridor refund"
	)
	_check(
		"re-armed" in hud.status_label.text.to_lower(),
		"the status strip says the lock card is ready to place again"
	)
	# Cancel the pending re-arm reservation so the gold math is exact.
	controller._clear_stock_pick()
	_check(
		state.run.gold == gold_before_lock_sale + lock_cost
			and not state.build.has_reserved_lock_gold(),
		"canceling the re-armed card returns the full lock refund"
	)
	_check(not state.build.sell_lock(), "the sold lock cannot be sold twice")

	# Reset the board for the monster/trap sale checks below.
	refunded.clear()
	corridors_sold.clear()
	state.new_run(23)
	state.run.earn(500)
	unit_view.clear_sell_target()
	controller.select_stock("monster", "skeleton")
	var room: RoomState = state.graph.get_room(1)
	var room_center: Vector2 = state.graph.room_center_px(1)
	var skeleton_price: int = data.get_monster_def("skeleton").cost
	var gold_before_monster: int = state.run.gold
	controller._update_hover_at(room_center)
	controller._handle_click_at(room_center)
	_check(room.monsters.size() == 1, "a skeleton is placed in room 1")
	_check(
		state.run.gold == gold_before_monster - skeleton_price,
		"placement charges the roster price"
	)
	if room.monsters.is_empty():
		_finish()
		return
	var monster: MonsterState = room.monsters[0]
	var monster_id: int = monster.instance_id
	var token: Vector2 = unit_view.monster_position(monster_id)
	_check(unit_view.monster_at_position(token) == monster, "the token is hit-testable")
	_check(not unit_view.has_sell_button(), "no sell button shows before hover")

	controller._set_status("normal feed")
	controller._update_hover_at(token)
	_check(unit_view.has_sell_button(), "hovering the token arms the sell button")
	_check(unit_view.active_sell_monster_id() == monster_id, "the hovered monster owns it")
	var reload_text: String = String.num(monster.attack_interval_s, 1).trim_suffix(".0")
	var expected_stats: String = "%s: ATK %d HP %d Reload %ss Value %dg Item: none" % [
		monster.display_name, monster.attack, monster.max_hp, reload_text, monster.cost
	]
	_check(
		hud.status_label.text == expected_stats,
		"hovering a monster shows its live stats in the bottom-left console"
	)
	controller._update_hover_at(Vector2(-100.0, -100.0))
	_check(
		hud.status_label.text == "normal feed",
		"leaving the monster restores the normal console line"
	)
	controller._update_hover_at(token)
	var monster_refund: int = unit_view.sell_refund(monster_id)
	_check(
		_half_refund(monster_refund, skeleton_price),
		"the button quotes half the monster's base price"
	)
	var button: Rect2 = unit_view.sell_button_rect(monster_id)
	_check(
		room.monsters.size() == 1 and state.run.gold == gold_before_monster - skeleton_price,
		"hovering only shows the button; it does not sell"
	)

	controller._handle_click_at(token)
	_check(unit_view.pinned_monster_id == monster_id, "clicking the token pins the button")
	_check(
		room.monsters.size() == 1 and state.run.gold == gold_before_monster - skeleton_price,
		"clicking the token pins; it does not sell yet"
	)

	var button_center: Vector2 = button.get_center()
	controller._update_hover_at(button_center)
	_check(unit_view.active_sell_monster_id() == monster_id, "the pinned button survives the pointer move")
	_check(unit_view.sell_button_at_position(button_center) == monster_id, "the button is clicked")
	controller._handle_click_at(button_center)
	_check(room.monsters.is_empty(), "clicking the button removes the monster")
	_check(
		hud.status_label.text == "Monster sold — +%dg refunded (50%%)." % monster_refund,
		"selling the hovered monster clears its stale console stat line"
	)
	_check(
		state.run.gold == gold_before_monster - skeleton_price + monster_refund,
		"the hoard gains the quoted monster refund"
	)
	_check(not unit_view.has_sell_button(), "the button clears once the token is gone")
	_check(unit_view.pinned_monster_id == -1, "the pin clears after a sale")
	_check(
		sold.size() == 1 and sold[0] == [monster_id, room.id, monster_refund],
		"monster_sold fires once for that monster"
	)
	_check(
		refunded.size() == 1 and refunded[0] == ["monster", room.id, monster_refund],
		"purchase_refunded fires once for that room"
	)
	_check(not state.build.sell_monster(monster_id), "a sold monster cannot be sold twice")
	_check(state.run.gold == gold_before_monster - skeleton_price + monster_refund, "the failed resale pays nothing")

	# An equipped monster offers UNEQUIP + SELL (monster + half item) + MOVE.
	state.run.earn(500)
	var item_price: int = data.get_item_def("whetstone").price
	controller.select_stock("monster", "skeleton")
	var equipped_room: RoomState = state.graph.get_room(6)
	var equipped_center: Vector2 = state.graph.room_center_px(6)
	controller._update_hover_at(equipped_center)
	controller._handle_click_at(equipped_center)
	_check(equipped_room.monsters.size() == 1, "a second skeleton is placed")
	if equipped_room.monsters.is_empty():
		_finish()
		return
	var equipped: MonsterState = equipped_room.monsters[0]
	var equipped_id: int = equipped.instance_id
	var gold_before_item: int = state.run.gold
	_check(state.build.buy_item(equipped_id, "whetstone"), "the skeleton buys a whetstone")
	_check(equipped.item_id == "whetstone", "the item is equipped")
	var gold_after_item: int = state.run.gold
	_check(gold_after_item == gold_before_item - item_price, "equipping spends the item price")
	var base_refund: int = equipped.sell_refund()
	var item_refund_amount: int = unit_view.item_sell_refund(equipped_id)
	var combined_refund: int = base_refund + item_refund_amount
	var equipped_reload: String = String.num(equipped.attack_interval_s, 1).trim_suffix(".0")
	var item_def = data.get_item_def(equipped.item_id)
	var boosted_stats: String = "%s: ATK %d HP %d Reload %ss Value %dg Item: %s" % [
		equipped.display_name, equipped.attack, equipped.max_hp, equipped_reload,
		equipped.cost, item_def.display_name
	]
	controller._update_hover_at(unit_view.monster_position(equipped_id))
	_check(
		hud.status_label.text == boosted_stats,
		"the hover line reports item-boosted stats and the equipped item"
	)
	_check(unit_view.sell_refund(equipped_id) == combined_refund, "equipped SELL quotes monster + half item")
	_check(
		state.build.monster_sell_refund(equipped_id) == combined_refund,
		"BuildSystem agrees with the combined refund"
	)
	_check(
		unit_view._monster_sell_label(equipped) == "SELL %dg" % combined_refund,
		"the equipped monster's SELL button shows the combined refund"
	)
	# Clicking the monster body pins its popups; hovering elsewhere never steals
	# them, and UNEQUIP / SELL / MOVE each keep their own hit target.
	var unequip_button: Vector2 = unit_view.unequip_button_rect(equipped_id).get_center()
	var equipped_button: Vector2 = unit_view.sell_button_rect(equipped_id).get_center()
	var move_button: Vector2 = unit_view.move_button_rect(equipped_id).get_center()
	_check(
		not unit_view.unequip_button_rect(equipped_id).size.is_zero_approx()
		and not unequip_button.is_equal_approx(equipped_button)
		and not equipped_button.is_equal_approx(move_button),
		"UNEQUIP, SELL, and MOVE are separate forged buttons"
	)
	controller._update_hover_at(unit_view.monster_position(equipped_id))
	controller._handle_click_at(unit_view.monster_position(equipped_id))
	controller._update_hover_at(equipped_center)
	_check(unit_view.pinned_monster_id == equipped_id, "clicking a monster keeps its popups pinned")
	_check(
		unit_view.sell_button_target_at_position(unequip_button).get("action", "") == "unequip"
		and unit_view.sell_button_target_at_position(unequip_button).get("id", -1) == equipped_id,
		"the pinned UNEQUIP button stays clickable while hovering elsewhere"
	)
	_check(
		unit_view.sell_button_target_at_position(equipped_button).get("action", "") == "sell"
		and unit_view.sell_button_target_at_position(equipped_button).get("id", -1) == equipped_id,
		"the pinned combined SELL button stays clickable while hovering elsewhere"
	)
	controller._update_hover_at(unequip_button)
	controller._handle_click_at(unequip_button)
	_check(equipped_room.monsters.size() == 1, "unequip keeps the monster placed")
	_check(equipped.item_id == "", "unequip removes the item")
	_check(
		state.run.gold == gold_after_item + item_refund_amount,
		"unequip refunds 50% of the item price"
	)
	_check(
		refunded.size() == 2 and refunded[1] == ["item", equipped_room.id, item_refund_amount],
		"unequip fires an item refund signal"
	)
	_check(unit_view.unequip_button_rect(equipped_id).size.is_zero_approx(), "UNEQUIP clears once the item is gone")
	# After unequip the same affordance should sell the monster for its base half.
	_check(
		unit_view.sell_refund(equipped_id) == base_refund,
		"an unequipped monster quotes only its base refund"
	)
	var unequipped_button: Vector2 = unit_view.sell_button_rect(equipped_id).get_center()
	controller._update_hover_at(unequipped_button)
	controller._handle_click_at(unequipped_button)
	_check(equipped_room.monsters.is_empty(), "the unequipped skeleton is sold")
	_check(
		state.run.gold == gold_after_item + item_refund_amount + base_refund,
		"monster sale refunds base price after unequip"
	)
	_check(
		sold.size() == 2 and sold[1] == [equipped_id, equipped_room.id, base_refund],
		"the monster sale fires one refund signal for that monster"
	)
	_check(
		refunded.size() == 3 and refunded[2] == ["monster", equipped_room.id, base_refund],
		"the monster sale reports the generic refund too"
	)

	# Selling an equipped monster directly refunds half its price plus half the item.
	state.run.earn(500)
	controller.select_stock("monster", "skeleton")
	controller._update_hover_at(equipped_center)
	controller._handle_click_at(equipped_center)
	_check(equipped_room.monsters.size() == 1, "a third skeleton is placed")
	if equipped_room.monsters.is_empty():
		_finish()
		return
	var direct: MonsterState = equipped_room.monsters[0]
	var direct_id: int = direct.instance_id
	var gold_before_direct_item: int = state.run.gold
	_check(state.build.buy_item(direct_id, "whetstone"), "the third skeleton buys a whetstone")
	var direct_combined: int = direct.sell_refund() + unit_view.item_sell_refund(direct_id)
	var direct_button: Vector2 = unit_view.sell_button_rect(direct_id).get_center()
	controller._update_hover_at(unit_view.monster_position(direct_id))
	controller._handle_click_at(direct_button)
	_check(equipped_room.monsters.is_empty(), "the equipped skeleton is sold directly")
	_check(
		state.run.gold == gold_before_direct_item - item_price + direct_combined,
		"direct sale refunds half the monster plus half the item"
	)
	_check(
		sold.size() == 3 and sold[2] == [direct_id, equipped_room.id, direct_combined],
		"the combined sale fires one monster_sold signal"
	)
	_check(
		refunded.size() == 4 and refunded[3] == ["monster", equipped_room.id, direct_combined],
		"the combined sale reports the generic refund once"
	)
	_check(
		"Monster + item sold" in hud.status_label.text,
		"the status strip reports the combined monster + item sale"
	)

	# Eggs use monster slots but are not monsters and have no sell affordance.
	state.run.earn(500)
	controller.select_stock("monster", "slime")
	var egg_room: RoomState = state.graph.get_room(5)
	var egg_room_center: Vector2 = state.graph.room_center_px(5)
	controller._update_hover_at(egg_room_center)
	controller._handle_click_at(egg_room_center)
	_check(egg_room.monsters.size() == 1, "a slime is placed beside the egg test")
	var place_away_from_token: Vector2 = egg_room_center
	if not egg_room.monsters.is_empty():
		place_away_from_token = (
			unit_view.monster_position(egg_room.monsters[0].instance_id)
			+ Vector2(unit_view.defender_center_spacing(), 0.0)
		)
	controller.select_stock("egg", "bat_egg")
	controller._update_hover_at(place_away_from_token)
	controller._handle_click_at(place_away_from_token)
	_check(egg_room.eggs.size() == 1, "a bat egg is placed in the same room")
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
	# the sale identity and the refund uses the trap's base price.
	state.run.earn(500)
	controller.select_stock("trap", "spike_pit")
	var trap_room: RoomState = state.graph.get_room(10)
	var trap_room_center: Vector2 = state.graph.room_center_px(10)
	var spike_price: int = data.get_trap_price("spike_pit")
	var gold_before_trap: int = state.run.gold
	controller._update_hover_at(trap_room_center)
	controller._handle_click_at(trap_room_center)
	_check(trap_room.trap != null, "a spike pit is placed in room 10")
	_check(state.run.gold == gold_before_trap - spike_price, "placement charges the trap's data price")
	if trap_room.trap == null:
		_finish()
		return
	var trap_spot: Vector2 = unit_view.trap_position(10)
	_check(trap_spot != Vector2.ZERO, "the trap has a glyph position")
	_check(unit_view.trap_at_position(trap_spot) == trap_room.trap, "the trap glyph is hit-testable")
	_check(not unit_view.has_sell_button(), "no trap sell button shows before hover")

	controller._update_hover_at(trap_spot)
	_check(unit_view.has_sell_button(), "hovering the trap arms the sell button")
	_check(unit_view.active_sell_trap_room() == 10, "the hovered trap owns it")
	var trap_refund: int = unit_view.trap_sell_refund(10)
	_check(_half_refund(trap_refund, spike_price), "the trap button quotes half its base price")
	var trap_button: Rect2 = unit_view.trap_sell_button_rect(10)
	_check(
		trap_room.trap != null and state.run.gold == gold_before_trap - spike_price,
		"hovering the trap only shows the button"
	)

	controller._handle_click_at(trap_spot)
	_check(unit_view.pinned_trap_room == 10, "clicking the trap glyph pins the button")
	controller._update_hover_at(trap_button.get_center())
	_check(unit_view.active_sell_trap_room() == 10, "the pinned trap button survives the pointer move")
	_check(
		unit_view.sell_button_target_at_position(trap_button.get_center()).get("kind", "") == "trap",
		"the trap target is routed as a trap"
	)
	var gold_before_trap_sale: int = state.run.gold
	controller._handle_click_at(trap_button.get_center())
	_check(trap_room.trap == null, "clicking the button removes the trap")
	_check(state.run.gold == gold_before_trap_sale + trap_refund, "the hoard gains the quoted trap refund")
	_check(not unit_view.has_sell_button(), "the trap button clears once the glyph is gone")
	_check(unit_view.pinned_trap_room == -1, "the trap pin clears after a sale")
	_check(traps_sold.size() == 1 and traps_sold[0] == [10, trap_refund], "trap_sold fires once")
	_check(refunded[-1] == ["trap", 10, trap_refund], "purchase_refunded reports the trap sale")
	_check(not state.build.sell_trap(10), "a room without a trap cannot be sold")
	_check(state.run.gold == gold_before_trap_sale + trap_refund, "the failed trap resale pays nothing")

	# Leave a trap in place to prove RAID hides and blocks the affordance.
	state.run.earn(500)
	controller.select_stock("trap", "choke_vent")
	controller._update_hover_at(trap_room_center)
	controller._handle_click_at(trap_room_center)
	_check(
		trap_room.trap != null and trap_room.trap.def_id == "choke_vent",
		"a choke vent is placed for the RAID check"
	)
	var raid_trap_spot: Vector2 = unit_view.trap_position(10)

	# The affordance belongs to BUILD only.
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the raid starts")
	_check(not egg_room.monsters.is_empty(), "a defender survives for the RAID click check")
	var raid_token: Vector2 = unit_view.monster_position(egg_room.monsters[0].instance_id)
	controller._update_hover_at(raid_token)
	_check(not unit_view.has_sell_button(), "the sell button is hidden during RAID")
	var gold_before_raid_click: int = state.run.gold
	controller._handle_click_at(raid_token)
	_check(state.run.gold == gold_before_raid_click, "a raid click cannot sell a monster")
	_check(not egg_room.monsters.is_empty(), "the raid click leaves the defender in place")
	_check(not unit_view.has_sell_button(), "the sell button stays hidden during RAID")
	controller._update_hover_at(raid_trap_spot)
	_check(not unit_view.has_sell_button(), "the trap sell button is hidden during RAID")
	var gold_before_trap_raid_click: int = state.run.gold
	controller._handle_click_at(raid_trap_spot)
	_check(state.run.gold == gold_before_trap_raid_click, "a raid click cannot sell a trap")
	_check(trap_room.trap != null, "the raid click leaves the trap in place")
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
		print("Sell scene checks passed (monster + trap + corridor hover, pin, refund authority, disabled paths, UNEQUIP, combined equipped sale, eggs, RAID).")
		quit(0)
	else:
		push_error("Sell scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)

