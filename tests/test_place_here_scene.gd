extends TestBase

## Headless check for the BUILD PLACE HERE popup. With a Buy Monster or Buy Egg
## card armed, hovering a room shows a forged popup that reuses the SELL button
## style and mirrors placement legality (green/grey via ghost_valid). It is
## presentation only: clicking the popup is still an ordinary room click, so
## BuildSystem owns the purchase and no other stock kind arms the affordance.
## Run: godot --headless --path . --script res://tests/test_place_here_scene.gd

func _run() -> void:
	var ctx: Dictionary = await boot_dungeon(31)
	var state = ctx.state
	var dungeon = ctx.dungeon
	var hud = ctx.hud
	if state == null or dungeon == null or hud == null:
		_finish()
		return
	var controller: Node = dungeon
	controller.set_process(false)
	var overlay = dungeon.get_node_or_null("BuildOverlay")
	var unit_view = dungeon.get_node_or_null("UnitView")
	if overlay == null or unit_view == null:
		_finish()
		return

	var graph = state.graph
	var room = graph.get_room(1)
	var center: Vector2 = graph.room_center_px(1)
	var gold_before: int = state.run.gold

	# No stock picked: hovering a room must not show the affordance.
	controller._update_hover_at(center)
	_check(unit_view.place_here_room == -1, "hovering with no stock shows no popup")

	# Buying a monster mirrors the selected ghost into a PLACE HERE popup.
	controller.select_stock(hud.SELECT_MONSTER, "slime")
	controller._update_hover_at(center)
	_check(overlay.ghost_kind == hud.SELECT_MONSTER, "the monster ghost is armed")
	_check(unit_view.place_here_room == 1, "the hovered room owns the popup")
	_check(unit_view.place_here_valid, "a legal room shows the enabled style")
	var button: Rect2 = unit_view.place_here_button_rect(1)
	var anchor: Vector2 = overlay.ghost_anchor(graph, room)
	_check(button.size.x > 0.0 and button.size.y > 0.0, "the popup uses the forged SELL button shape")
	_check(absf(button.get_center().x - anchor.x) < 0.001, "the popup is centred on the ghost slot")
	_check(button.get_center().y < anchor.y, "the popup floats above the ghost")
	_check(
		state.run.gold == gold_before and room.monsters.is_empty(),
		"showing the popup spends no gold and places nothing"
	)

	# The popup is not a click target: the click still goes through the normal
	# room path, so BuildSystem remains the only place that spends gold.
	controller._handle_click_at(button.get_center())
	_check(room.monsters.size() == 1, "clicking the popup places a monster in that room")
	_check(state.run.gold == gold_before - 26, "the normal room purchase spends the roster price")

	# An illegal room still shows the popup, but with the grey disabled style.
	controller.clear_stock_selection()
	controller.select_stock(hud.SELECT_MONSTER, "slime")
	var sealed_center: Vector2 = graph.room_center_px(3)
	controller._update_hover_at(sealed_center)
	_check(unit_view.place_here_room == 3, "a sealed room still shows the popup")
	_check(not unit_view.place_here_valid, "a sealed room uses the disabled style")
	var sealed_button: Rect2 = unit_view.place_here_button_rect(3)
	_check(sealed_button.size.x > 0.0, "the disabled popup keeps its hit shape")
	var sealed_gold: int = state.run.gold
	controller._handle_click_at(sealed_center)
	_check(
		state.run.gold == sealed_gold and graph.get_room(3).monsters.is_empty(),
		"the disabled popup never bypasses BuildSystem"
	)

	# Buy Egg reuses the same popup, anchored to its room-centre ghost.
	controller.select_stock(hud.SELECT_EGG, "slime_egg")
	var egg_center: Vector2 = graph.room_center_px(2)
	controller._update_hover_at(egg_center)
	_check(unit_view.place_here_room == 2, "a Buy Egg pick shows the popup")
	_check(unit_view.place_here_is_egg, "the popup is anchored to the egg ghost")
	_check(unit_view.place_here_valid, "an open room with a free slot is legal for an egg")
	var egg_button: Rect2 = unit_view.place_here_button_rect(2)
	_check(
		absf(egg_button.get_center().x - egg_center.x) < 0.001,
		"the egg popup stays on the room centre"
	)

	# Traps and every other selection keep the popup hidden.
	controller.select_stock(hud.SELECT_TRAP, "spike_pit")
	controller._update_hover_at(egg_center)
	_check(unit_view.place_here_room == -1, "a trap pick shows no popup")
	controller.clear_stock_selection()
	controller._update_hover_at(egg_center)
	_check(unit_view.place_here_room == -1, "clearing the pick hides the popup")

	# The affordance is BUILD-only.
	controller.select_stock(hud.SELECT_MONSTER, "slime")
	controller._update_hover_at(center)
	_check(unit_view.place_here_room == 1, "the popup is live in BUILD")
	# Phase ints come from the live autoload: naming GameState.Phase in a headless
	# --script test would compile the autoload script outside the project context.
	var build_phase: int = state.phase
	state.phase = build_phase + 1
	controller._update_build_ghost()
	_check(unit_view.place_here_room == -1, "the popup clears outside BUILD")
	state.phase = build_phase

	_finish("PLACE HERE popup checks passed (forged style, legality, no rule reads).")
