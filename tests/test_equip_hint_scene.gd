extends TestBase

## Headless check for the BUILD EQUIP hint. With an item card armed, hovering a
## placed monster arms a hint that targets that exact monster, and clicking it
## buys + equips through BuildSystem. A held item disables the hint, another
## stock kind never arms it, and the hint clears outside BUILD.
## Run: godot --headless --path . --script res://tests/test_equip_hint_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(29)
	var state = ctx.state
	var dungeon = ctx.dungeon
	var hud = ctx.hud
	if state == null or dungeon == null or hud == null:
		_finish()
		return
	dungeon.set_process(false)
	var unit_view = dungeon.get_node_or_null("UnitView")
	if unit_view == null:
		_finish()
		return
	var controller: Node = dungeon

	_check(state.build.place_monster(1, "skeleton"), "a skeleton is placed in room 1")
	var room = state.graph.get_room(1)
	if room == null or room.monsters.is_empty():
		_finish()
		return
	var skeleton: MonsterState = room.monsters[0]
	var skeleton_id: int = skeleton.instance_id
	var token: Vector2 = unit_view.monster_position(skeleton_id)
	# Top up so the purchase flow has funds regardless of the starting Hoard.
	state.run.earn(60)
	var gold_before: int = state.run.gold

	# No item card: hovering the token shows only the existing SELL affordance.
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == -1, "no item card means no EQUIP hint")

	# Arming an item and hovering that monster targets that exact monster.
	controller.select_stock(hud.SELECT_ITEM, "whetstone")
	controller._update_hover_at(token)
	_check(unit_view.item_armed, "an armed item card suppresses SELL/MOVE popups")
	_check(unit_view._active_sell_target().is_empty(), "no SELL affordance draws while an item is armed")
	_check(unit_view.sell_button_target_at_position(token).is_empty(), "the SELL button is inert while an item is armed")
	_check(unit_view.move_button_target_at_position(token) == -1, "the MOVE button is inert while an item is armed")
	_check(unit_view.equip_hint_monster_id == skeleton_id, "the hovered monster owns the hint")
	_check(unit_view.equip_hint_valid, "BuildSystem reports a legal equip")
	var button: Rect2 = unit_view.equip_button_rect(skeleton_id)
	_check(
		unit_view.equip_button_target_at_position(button.get_center()) == skeleton_id,
		"the hint targets that exact monster"
	)
	controller._update_hover_at(button.get_center())
	_check(
		unit_view.hovered_monster_id == skeleton_id
		and unit_view.equip_hint_monster_id == skeleton_id,
		"hovering the EQUIP button keeps the monster and its hint live"
	)
	_check(
		state.run.gold == gold_before and skeleton.item_id.is_empty(),
		"showing the hint spends no gold and equips nothing"
	)

	# Clicking the hint takes the exact-token equip path, not a room fallback.
	controller._handle_click_at(button.get_center())
	_check(skeleton.item_id == "whetstone", "clicking the hint equips on that monster")
	_check(state.run.gold < gold_before, "clicking the hint spends gold once")
	_check(
		not unit_view.equip_hint_valid
		and unit_view.equip_button_target_at_position(button.get_center()) == -1,
		"a monster holding an item disables the hint"
	)

	# Other stock kinds never arm EQUIP, and it clears outside BUILD.
	controller.clear_stock_selection()
	controller.select_stock(hud.SELECT_MONSTER, "slime")
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == -1, "a monster pick shows no EQUIP hint")
	# Clicking a monster without an armed item pins its popups until a button is
	# clicked or another selection clears the pin.
	controller.clear_stock_selection()
	_check(unit_view.pinned_monster_id == -1, "selecting a stock card clears the monster pin")
	controller._update_hover_at(token)
	controller._handle_click_at(token)
	_check(unit_view.pinned_monster_id == skeleton_id, "clicking a monster pins its popups")
	controller._update_hover_at(state.graph.room_center_px(1))
	_check(
		unit_view.sell_button_target_at_position(
			unit_view.sell_button_rect(skeleton_id).get_center()
		).get("id", -1) == skeleton_id
		and unit_view.move_button_target_at_position(
			unit_view.move_button_rect(skeleton_id).get_center()
		) == skeleton_id,
		"pinned SELL/UNEQUIP and MOVE stay clickable while hovering elsewhere"
	)
	controller.select_stock(hud.SELECT_ITEM, "whetstone")
	_check(unit_view.pinned_monster_id == -1, "picking a stock card clears the pin")
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == skeleton_id, "the hint is live again in BUILD")
	# Phase ints come from the live state: naming GameState.Phase in a headless
	# --script test would compile the autoload script outside the project context.
	var build_phase: int = state.phase
	state.phase = build_phase + 1
	controller._update_build_ghost()
	_check(unit_view.equip_hint_monster_id == -1, "the hint clears outside BUILD")
	state.phase = build_phase

	_finish("EQUIP hint checks passed (exact target, BuildSystem authority, no rule reads).")
