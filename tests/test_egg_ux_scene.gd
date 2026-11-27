extends SceneTree

## Headless egg UX check: the Buy Egg row expands on hover with the fragile
## defender gamble, its tooltip says the same thing after a phase refresh, and a
## hovered room holding eggs gets the matching BUILD tooltip/help copy. Eggs are
## still non-sellable defenders rather than refundable monsters.
## Run: godot --headless --path . --script res://tests/test_egg_ux_scene.gd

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
	_check(state != null and data != null, "autoloads exist")
	if state == null or data == null:
		_finish()
		return
	state.new_run(5)
	_check(not data.has_errors(), "DataDB loads without errors")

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
	var hud = dungeon.get_node_or_null("UI/HUD")
	var overlay = dungeon.get_node_or_null("BuildOverlay")
	var unit_view = dungeon.get_node_or_null("UnitView")
	_check(hud != null and overlay != null and unit_view != null, "the scene owns the egg UX views")
	if hud == null or overlay == null or unit_view == null:
		dungeon.queue_free()
		_finish()
		return

	var warnings: Array[String] = [
		"FRAGILE DEFENDER", "NO REFUND", "DESTROYED = NO HATCH"
	]
	var egg_buttons: Dictionary = hud.monster_egg_buttons
	var details: Dictionary = hud.monster_egg_details
	var egg_defs: Dictionary = data.get_egg_defs()
	_check(
		egg_buttons.size() == 14 and details.size() == 14,
		"all 14 roster rows have a Buy Egg button and hover detail"
	)
	for def_id in egg_buttons:
		# Two late roster additions have no pool row yet, so they get a disabled
		# button with "NO EGG ROW" copy instead of the fragile-egg warning.
		if not egg_defs.has("%s_egg" % str(def_id)):
			continue
		var button: Button = egg_buttons[def_id]
		var detail: Label = details[def_id]
		_check(detail != null and not detail.visible, "%s detail starts collapsed" % def_id)
		for term in warnings:
			_check(term in button.tooltip_text, "%s tooltip says %s" % [def_id, term])
			_check(term in detail.text, "%s hover detail says %s" % [def_id, term])

	var slime_button: Button = egg_buttons["slime"]
	var slime_detail: Label = details["slime"]
	var slime_row: Panel = hud.monster_rows["slime"]
	_check(
		slime_detail.text.begins_with("1 DAY TILL HATCH"),
		"the hover detail leads with days till hatch"
	)
	_check(
		details["zombie"].text.begins_with("2 DAYS TILL HATCH"),
		"a two-raid egg shows two days till hatch"
	)
	_check(
		is_equal_approx(slime_row.custom_minimum_size.y, hud.MONSTER_ROW_HEIGHT),
		"the collapsed row keeps the card height plus its description footer"
	)
	slime_button.mouse_entered.emit()
	_check(slime_detail.visible, "hovering Buy Egg expands the row description")
	_check(
		slime_row.custom_minimum_size.y > hud.MONSTER_ROW_HEIGHT,
		"the hovered row asks for extra height"
	)
	await process_frame
	_check(
		slime_row.size.y > hud.MONSTER_ROW_HEIGHT,
		"the row actually grows to fit the description"
	)
	slime_button.mouse_exited.emit()
	_check(not slime_detail.visible, "leaving Buy Egg collapses it again")
	_check(
		is_equal_approx(slime_row.custom_minimum_size.y, hud.MONSTER_ROW_HEIGHT),
		"collapsing restores the card height"
	)

	# The refresh path rebuilds tooltips after a level gate changes.
	state.run.level = 12
	controller._refresh()
	var whelp_tip: String = egg_buttons["dragon_whelp"].tooltip_text
	for term in warnings:
		_check(term in whelp_tip, "the refreshed whelp tooltip still says %s" % term)
	state.run.level = 5
	controller._refresh()

	# Hovering a room with an egg shows the same warning on the board and in help.
	var room: RoomState = state.graph.get_room(1)
	var room_center: Vector2 = state.graph.room_center_px(1)
	slime_button.pressed.emit()
	_check(controller.selected_kind == hud.SELECT_EGG, "Buy Egg still selects the egg")
	controller._update_hover_at(room_center)
	controller._handle_click_at(room_center)
	_check(room.eggs.size() == 1, "an egg is placed for the room tooltip")
	_check(overlay.hovered_room == 1, "the room hover reaches the overlay")
	var room_tip: String = overlay.room_tooltip(1)
	for term in warnings:
		_check(term in room_tip, "the room tooltip says %s" % term)
	var room_tip_rect: Rect2 = overlay.room_tooltip_rect(1)
	_check(room_tip_rect.size.x > 0.0 and room_tip_rect.size.y > 0.0, "the room tooltip has a drawn box")
	_check(room_tip_rect.size.x < state.graph.room_rect_px(1).size.x, "the tooltip fits inside the room")
	var help_text: String = hud.help_label.text
	_check("fragile defenders" in help_text, "the help strip names fragile defenders")
	_check("no refund" in help_text and "destroyed = no hatch" in help_text, "the help strip repeats the gamble")

	controller._update_hover_at(state.graph.room_center_px(2))
	_check(overlay.room_tooltip(2).is_empty(), "an empty room has no egg tooltip")
	_check(hud.help_label.text.strip_edges().is_empty(), "the help strip clears off egg rooms")

	# The copy is a warning, not a refund affordance.
	var egg_position: Vector2 = Vector2.ZERO
	for info in unit_view._room_slot_infos(state.graph, room):
		if info["kind"] == "egg":
			egg_position = info["position"]
	_check(egg_position != Vector2.ZERO, "the egg token has a board position")
	_check(unit_view.monster_at_position(egg_position) == null, "an egg is not a monster sell target")
	controller._update_hover_at(egg_position)
	_check(not unit_view.has_sell_button(), "hovering an egg never arms SELL")

	# Hiding the sidebar clears any expanded row description.
	slime_button.mouse_entered.emit()
	_check(slime_detail.visible, "the row detail can be re-expanded")
	controller._handle_space()
	_check(state.phase == state.Phase.RAID, "the wave starts")
	_check(not slime_detail.visible, "RAID collapses the hover description")

	dungeon.queue_free()
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("Egg UX scene checks passed (Buy Egg hover, tooltips, room copy, no sell).")
		quit(0)
	else:
		push_error("Egg UX scene checks failed: %d" % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
