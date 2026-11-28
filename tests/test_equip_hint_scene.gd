extends TestBase

## Headless check for the BUILD EQUIP hint. With an item card armed, hovering a
## placed monster shows a forged EQUIP button beside that token, reusing the
## SELL style. It targets the exact monster and greys out when BuildSystem
## refuses the buy; hovering with another stock kind never arms it.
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
	# The 93g skeleton leaves too little of the 95g start for a 30g Whetstone.
	state.run.earn(60)
	var gold_before: int = state.run.gold

	# No item card: hovering the token shows only the existing SELL affordance.
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == -1, "no item card means no EQUIP hint")

	# Arming an item and hovering that monster shows the forged EQUIP button.
	controller.select_stock(hud.SELECT_ITEM, "whetstone")
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == skeleton_id, "the hovered monster owns the hint")
	_check(unit_view.equip_hint_valid, "a legal equip shows the enabled style")
	var button: Rect2 = unit_view.equip_button_rect(skeleton_id)
	_check(button.size.x > 0.0 and button.size.y > 0.0, "the hint has a forged hit shape")
	_check(button.get_center().x > token.x, "the hint sits beside the token")
	_check(absf(button.get_center().y - token.y) < 0.001, "the hint stays on the token row")
	_check(
		unit_view.equip_button_target_at_position(button.get_center()) == skeleton_id,
		"the hint targets that exact monster"
	)
	_check(
		state.run.gold == gold_before and skeleton.item_id.is_empty(),
		"showing the hint spends no gold and equips nothing"
	)

	# Clicking the hint takes the exact-token equip path, not a room fallback.
	controller._handle_click_at(button.get_center())
	_check(skeleton.item_id == "whetstone", "clicking EQUIP equips on that monster")
	_check(state.run.gold == gold_before - 30, "the item price is charged once")
	_check(
		not unit_view.equip_hint_valid
		and unit_view.equip_button_target_at_position(button.get_center()) == -1,
		"a monster that already holds an item greys and disables the hint"
	)

	# Other stock kinds never arm EQUIP, and it clears outside BUILD.
	controller.clear_stock_selection()
	controller.select_stock(hud.SELECT_MONSTER, "slime")
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == -1, "a monster pick shows no EQUIP hint")
	controller.select_stock(hud.SELECT_ITEM, "whetstone")
	controller._update_hover_at(token)
	_check(unit_view.equip_hint_monster_id == skeleton_id, "the hint is live again in BUILD")
	# Phase ints come from the live state: naming GameState.Phase in a headless
	# --script test would compile the autoload script outside the project context.
	var build_phase: int = state.phase
	state.phase = build_phase + 1
	controller._update_build_ghost()
	_check(unit_view.equip_hint_monster_id == -1, "the hint clears outside BUILD")
	state.phase = build_phase

	_finish("EQUIP hint checks passed (forged style, exact target, no rule reads).")
